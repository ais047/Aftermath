class_name VanDrop
extends RefCounted
## The squad arrives in vans: one for up to SEATS operators, a second for more
## (GameState.MAX_SQUAD_SIZE is 8). place() parks them in clear ground near the
## operator spawn markers, back doors towards the building, before the navmesh
## bake so paths go round them. The operators wait inside (Unit.set_dormant)
## through staging and climb out of the back one after another on Execute
## (Mission._dismount), each to his own spot behind his van (exit()).
##
## A map with no room for a van keeps its spawn markers.

const VAN := preload("res://scenes/props/yard/van.tscn")
const SEATS := 4
## Centre to centre of two vans side by side (m).
const SIDE_GAP := 3.3
## Half the van's length (m); its back doors face local +Z.
const HALF_LENGTH := 2.4
## Where the men stand once out, from the middle of the back bumper (local, +Z
## away from the van): two by two.
const EXITS: Array[Vector3] = [Vector3(-0.45, 0, 0.9), Vector3(0.45, 0, 0.9), Vector3(-0.45, 0, 1.8), Vector3(0.45, 0, 1.8)]
## Clear ground wanted behind the doors (m) and round the sides.
const BEHIND := 2.6
const AROUND := 0.4
## Kept this far (m) from any doorway and any room.
const DOOR_CLEAR := 2.0
const ROOM_CLEAR := 0.6
## How far from the spawn markers (m) to look for room, and in what steps.
const SEARCH := 22.0
const STEP := 1.5
## Off in headless runs unless a test asks: the checks were written for the markers.
static var headless_too := false

var vans: Array[Node3D] = []


## Whether vans are wanted in this run at all.
static func wanted() -> bool:
	return headless_too or DisplayServer.get_name() != "headless"


## Parks vans for `count` operators near `spawns` under `level`. False (and no
## vans) if there's nowhere to put them.
func place(level: Node3D, spawns: Array[Node], count: int) -> bool:
	if spawns.is_empty() or count <= 0:
		return false
	var space := level.get_world_3d().direct_space_state
	var anchor := Vector3.ZERO
	for marker in spawns:
		anchor += (marker as Node3D).global_position
	anchor /= spawns.size()
	var toward := _toward_building(level.get_tree(), anchor, spawns[0] as Node3D)
	var needed := 1 if count <= SEATS else 2
	# Nearest first: rings round the markers, the van turned to face the house,
	# then a little either way, then across.
	var radius := 0.0
	while radius <= SEARCH:
		var steps := 1 if radius == 0.0 else int(TAU * radius / STEP)
		for i in steps:
			var spot := anchor + Vector3(cos(TAU * i / steps), 0, sin(TAU * i / steps)) * radius
			for turn in [0.0, 0.4, -0.4, PI / 2, -PI / 2]:
				var facing := toward.rotated(Vector3.UP, turn)
				var placements := _placements(spot, facing, needed)
				if placements.all(func(t: Transform3D) -> bool: return _clear(space, level, t)):
					for t: Transform3D in placements:
						var van: Node3D = VAN.instantiate()
						level.add_child(van)
						van.global_transform = t
						vans.append(van)
					return true
		radius += STEP
	return false


## Where operator `index` gets out (his van's back, his own spot), facing away
## from the van.
func exit(index: int) -> Transform3D:
	var van := vans[mini(index / SEATS, vans.size() - 1)]
	var local := EXITS[index % SEATS] + Vector3(0, 0, HALF_LENGTH)
	var at := van.global_transform * local
	# Facing away from the van (a unit faces its spawn's -Z).
	return Transform3D(van.global_basis.rotated(Vector3.UP, PI), at)


## How many it carries.
func seats() -> int:
	return vans.size() * SEATS


## The vans for this many, standing so their back doors meet `spot` facing `facing`.
func _placements(spot: Vector3, facing: Vector3, needed: int) -> Array[Transform3D]:
	# The van's +Z (its back) points along `facing`; the men stand round `spot`.
	var basis := Basis.looking_at(-facing, Vector3.UP)
	var centre := spot - facing * (HALF_LENGTH + 1.3)
	var result: Array[Transform3D] = []
	var across := basis.x
	if needed == 1:
		result.append(Transform3D(basis, centre))
	else:
		result.append(Transform3D(basis, centre - across * SIDE_GAP * 0.5))
		result.append(Transform3D(basis, centre + across * SIDE_GAP * 0.5))
	return result


## Nothing in the way of the van and the ground behind it, on flat open ground,
## out of every room and clear of every doorway.
func _clear(space: PhysicsDirectSpaceState3D, level: Node3D, at: Transform3D) -> bool:
	var length := HALF_LENGTH * 2.0 + BEHIND
	var middle := at * Vector3(0, 0, BEHIND * 0.5)
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.2 + AROUND * 2.0, 2.0, length + AROUND * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	# Lifted off the ground so the ground itself doesn't count.
	query.transform = Transform3D(at.basis, middle + Vector3.UP * 1.15)
	if not space.intersect_shape(query, 1).is_empty():
		return false
	# Flat ground under every corner, the doors and where the men stand.
	for local in [Vector3(-1.1, 0, -HALF_LENGTH), Vector3(1.1, 0, -HALF_LENGTH), Vector3(-1.1, 0, HALF_LENGTH + BEHIND),
			Vector3(1.1, 0, HALF_LENGTH + BEHIND), Vector3.ZERO]:
		var point: Vector3 = at * local
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2.0, point + Vector3.DOWN * 2.0))
		if hit.is_empty() or absf(hit.position.y - at.origin.y) > 0.25:
			return false
	# Out of every room (the box round the van and its back, turned, is generous).
	var footprint: AABB = at * AABB(Vector3(-1.1, 0.0, -HALF_LENGTH), Vector3(2.2, 2.0, length))
	for zone in level.get_tree().get_nodes_in_group(&"clearance_zone"):
		if (zone as ClearanceZone).get_aabb().grow(ROOM_CLEAR).intersects(footprint):
			return false
	for doorway in level.get_tree().get_nodes_in_group(&"doorways"):
		var door := (doorway as Node3D).global_position
		var inside := at.affine_inverse() * door
		if absf(inside.x) < 1.1 + DOOR_CLEAR and inside.z > -HALF_LENGTH - DOOR_CLEAR and inside.z < HALF_LENGTH + BEHIND + DOOR_CLEAR:
			return false
	return true


## Which way the building is from the markers: the nearest room, else the way the
## first marker faces.
static func _toward_building(tree: SceneTree, from: Vector3, marker: Node3D) -> Vector3:
	var best := Vector3.INF
	for room in tree.get_nodes_in_group(&"rooms"):
		var centre: Vector3 = (room as Room).center()
		if best == Vector3.INF or Flat.distance(from, centre) < Flat.distance(from, best):
			best = centre
	var way := Flat.of(best - from) if best != Vector3.INF else Flat.of(-marker.global_basis.z)
	return way.normalized() if way.length_squared() > 0.01 else Vector3.FORWARD
