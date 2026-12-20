class_name RoomEntry
extends RefCounted
## One team going through one doorway into one room, or sweeping a room they're
## already in (`sweep`): who is in it, how far along it is, and where each of
## them stands. The CqbCoordinator runs it; RoomClear does the search at the end.

enum Phase { STACK, BREACH, SLICE, REGROUP, ENTER, HOLD }

## How much of a room the team must see before it's done: from the worst
## Tactics to the best.
const THOROUGHNESS_MIN := 0.8
const THOROUGHNESS_MAX := 1.0
## Hallway orders clear this far around the clicked point, and this much of
## it (from the worst Tactics to the best).
const AREA_RADIUS := 5.0
const STACK_OFFSET := 0.55
const STACK_START := 1.15
const STACK_SPACING := 0.75
const SLOT_ARRIVED := 0.5
## This many, from the front of the stack, do the door and the clearing. Only
## those behind them are spared to hold angles.
const FRONT := 2
## A loud entry: the front two go for the corners, up to this far (m) from the
## door, and are given this long (s) to get there before they start searching.
const CORNER_REACH := 6.0
const CORNER_GAP := 0.8
const CORNER_TIME := 3.5
## A side with less room than this (m) beside the door has no corner to take.
const CORNER_MIN := 1.2
## Speed when they go in hard.
const VIOLENT_SPEED := 1.15
## Taking fire at the door, what speaks for going in anyway (Mind values): the
## door just went in, they're stunned in there, one of ours is already inside.
const MOMENTUM := 0.35
const MOMENTUM_FLASH := 0.15
const MOMENTUM_INSIDE := 0.5

var doorway: Doorway
var room: Room
## Flat unit vector across the doorway into the room.
var into := Vector3.FORWARD
## Which side of the door the stack is on, along the doorway's tangent.
var side := 1.0
var members: Array[Unit] = []
var phase := Phase.STACK
var age := 0.0
var phase_time := 0.0
var released := 0
var regrouped := false
var called_at := -1000.0
var settled := 0.0
## Breach: who is working the door, how, the stage ("check", "breach",
## "flash", "bang") and the work left on the current attempt.
var breacher: Unit
var method := Breach.Method.OPEN
var stage := ""
var work_left := 0.0
var flash_done := false
## They opened the door themselves. And how long (s) they've fought from its edge.
var forced := false
var fought := 0.0
## Staying silent: pick locks, no flashbang (see is_quiet).
var quiet := false
## How the player wants it done.
var approach := Posture.Approach.AUTO
## Part of a rush: a fast look is enough.
var hasty := false
## Share of the room this team has to see (from its Tactics).
var thoroughness := 0.9
## Clearing: the point index each member is working toward, how long
## they've been at it, and spots given up on.
var spots := {}
var spot_time := {}
var skipped: Array[int] = []
## Unit -> the Doorway it's holding while the others clear.
var overwatch := {}
## Unit -> the teammate it's covering while he checks a dead angle, and the
## dead angle each is working on (where someone would step out).
var covers := {}
var edges := {}
## A sweep (clear order, no door entry): no doorway, starts in HOLD.
var sweep := false
## Hallway sweeps clear only around this point (INF: the whole room).
var area := Vector3.INF
## The mission's tempo, for when the player hasn't said how.
var mission_posture := Posture.Kind.DYNAMIC


## The tempo this runs at: the player's choice, else the mission's.
func pace() -> Posture.Kind:
	return Posture.APPROACH_KIND.get(approach, mission_posture)


func set_phase(next: Phase) -> void:
	phase = next
	phase_time = 0.0
	settled = 0.0


func average_tactics() -> float:
	var total := 0.0
	for unit in members:
		total += unit.data.tactics
	return total / maxf(1.0, members.size()) / 100.0


## Someone is still on his way to his corner.
func is_crossing() -> bool:
	return phase_time < CORNER_TIME and members.any(func(unit: Unit) -> bool:
		return unit.cqb_task.get("kind", "") == "enter" and unit.cqb_task.corner != Vector3.INF \
				and Flat.distance(unit.global_position, unit.cqb_task.point) > SLOT_ARRIVED)


func momentum() -> float:
	var total := 0.0
	if not quiet and not doorway.has_closed_door():
		total += MOMENTUM
	if flash_done:
		total += MOMENTUM_FLASH
	for member in members:
		if room.contains_point(member.global_position):
			return total + MOMENTUM_INSIDE
	return total


func assign_stack_slots() -> void:
	for i in members.size():
		assign_stack_slot(i)


## The front two work the door: they watch it and nothing else. Everyone behind
## them covers the team: other doors, dead angles, and the way they came, the
## last one straight back. A team of two has nobody to spare for that.
func assign_stack_slot(index: int) -> void:
	var task := {
		kind = "stack",
		point = stack_slot(index),
		face = into,
		speed = Posture.settings(pace()).cautious_speed,
		doorway = doorway,
	}
	if index < FRONT:
		task.watch = doorway.global_position
	else:
		task.label = "Cover stack"
		task.guard = -into if index == members.size() - 1 else doorway.tangent() * side
	members[index].cqb_task = task


func send_in(index: int) -> void:
	var unit := members[index]
	var corner := Vector3.INF
	var point := corner_point(index) if not quiet and index < FRONT else Vector3.INF
	if point == Vector3.INF:
		point = point_of_domination(index)
	else:
		corner = point + (point - doorway.global_position).normalized() * CORNER_GAP
	var face := room.center() - point
	face.y = 0.0
	unit.cqb_task = {
		kind = "enter",
		point = point,
		face = face if face.length_squared() > 0.01 else into,
		speed = Posture.settings(pace()).entry_speed * (1.0 if quiet else VIOLENT_SPEED),
		corner = corner,
		doorway = doorway,
		into = into,
		momentum = momentum(),
	}


## Stack slot i: along the wall beside the door, on the near side.
func stack_slot(index: int) -> Vector3:
	var origin := doorway.global_position
	var along := doorway.tangent() * side
	var point := origin - into * STACK_OFFSET + along * (STACK_START + index * STACK_SPACING * lerpf(0.86, 1.4, average_tactics()))
	var snapped := snap(point)
	if Flat.distance(snapped, point) > 0.4:
		# No room along the wall: line up straight back from the door instead.
		snapped = snap(origin - into * (1.2 + index * 0.8))
	return snapped


## Beside the door on the stack's side, close enough to reach it.
func breach_point() -> Vector3:
	var origin := doorway.global_position
	var along := doorway.tangent() * side
	return snap(origin - into * 0.55 + along * (doorway.width * 0.5 + 0.15))


## Going in hard, the front two take the two corners on the door's wall, so
## between them the whole room is covered and neither is in the other's line.
## Number one crosses to the side away from the stack, or hooks round to the
## stack's side if there's no corner over there; number two mirrors him. With a
## door tucked into a corner, number two goes down the side wall instead. INF if
## furniture leaves no way there.
func corner_point(index: int) -> Vector3:
	var origin := doorway.global_position
	var box := room.get_aabb()
	var base := origin + into * 0.9
	var across := doorway.tangent() * -side
	var first_side := 1.0 if _room_extent(box, base, across) >= CORNER_MIN else -1.0
	if first_side < 0.0 and _room_extent(box, base, -across) < CORNER_MIN:
		# A narrow hallway: no corners either side.
		return Vector3.INF
	var along := across * (first_side if index == 0 else -first_side)
	var reach := _room_extent(box, base, along)
	if reach >= CORNER_MIN:
		return _walk_to(base, along, minf(reach - CORNER_GAP, CORNER_REACH))
	return _walk_to(base, into, minf(_room_extent(box, base, into) - CORNER_GAP, CORNER_REACH))


## The furthest point from `base` toward a corner that can be walked to without
## going a long way round.
func _walk_to(base: Vector3, direction: Vector3, reach: float) -> Vector3:
	var map := room.get_world_3d().navigation_map
	while reach > CORNER_GAP:
		var wanted := base + direction * reach
		var point := snap(wanted)
		if Flat.distance(point, wanted) < 0.5:
			var path := NavigationServer3D.map_get_path(map, snap(base), point, true)
			if not path.is_empty() and Flat.path_length(path) < reach * 1.4 + 0.6:
				return point
		reach -= 0.6
	return Vector3.INF


## Point of domination for the index-th operator through the door. Number one
## crosses to the side away from the stack, number two hooks back to the
## stack side; three and four follow them, deeper and shorter.
func point_of_domination(index: int) -> Vector3:
	var origin := doorway.global_position
	if index >= 4:
		# Extra operators hold just inside the door.
		return snap(origin + into * 0.8)
	var box := room.get_aabb()
	var away := -side if index % 2 == 0 else side
	var along := doorway.tangent() * away
	var depth := 1.0 if index < 2 else 2.0
	depth = minf(depth, maxf(0.5, _room_extent(box, origin, into) - 0.6))
	var base := origin + into * depth
	var reach := _room_extent(box, base, along)
	var lateral := clampf(reach - 0.8, 0.0, 3.5) * (1.0 if index < 2 else 0.5)
	var point := base + along * lateral
	var snapped := snap(point)
	if Flat.distance(snapped, point) > 0.6:
		snapped = snap(base)
	return snapped


## Number two throws if it can (number one is covering the door), else anyone.
func flash_thrower() -> Unit:
	var order := members.duplicate()
	if order.size() > 1:
		order.push_front(order.pop_at(1))
	for unit: Unit in order:
		if Breach.has_utility(unit, UtilityData.Kind.FLASHBANG):
			return unit
	return null


## A few metres into the room, toward its middle.
func flash_target() -> Vector3:
	var origin := doorway.global_position
	var depth := clampf(_room_extent(room.get_aabb(), origin, into) * 0.5, 1.2, 3.5)
	return snap(origin + into * depth)


## Distance from origin along a flat direction to the edge of the box.
func _room_extent(box: AABB, origin: Vector3, direction: Vector3) -> float:
	var best := INF
	if direction.x > 0.001:
		best = minf(best, (box.end.x - origin.x) / direction.x)
	elif direction.x < -0.001:
		best = minf(best, (box.position.x - origin.x) / direction.x)
	if direction.z > 0.001:
		best = minf(best, (box.end.z - origin.z) / direction.z)
	elif direction.z < -0.001:
		best = minf(best, (box.position.z - origin.z) / direction.z)
	return maxf(best, 0.0) if best != INF else 0.0


func snap(point: Vector3) -> Vector3:
	var on_mesh := NavigationServer3D.map_get_closest_point(room.get_world_3d().navigation_map, point)
	return Vector3(on_mesh.x, 0.0, on_mesh.z)
