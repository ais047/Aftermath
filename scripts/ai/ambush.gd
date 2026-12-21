class_name Ambush
extends RefCounted
## Where a hostile who knows the squad is coming waits for them: in his room, with
## the gun on the doorway they'll come through, but off to the side of it and back
## from it, so whoever comes in has to turn to find him. Low cover helps; the clever
## kneel behind it.

## Rings round the door (m) and directions per ring.
const RINGS: Array[float] = [2.2, 3.2, 4.4, 5.6]
const DIRECTIONS := 14
## The best spots are this far off the line straight in (degrees) and this far
## (m) from the door.
const BEST_ANGLE := 60.0
const BEST_DISTANCE := 3.4
## Nearer a teammate than this (m) is crowding him.
const SPACING := 1.5
## Spots must see this far (m) inside the doorway, short of the door itself.
const DOOR_INSIDE := 0.35


## { point, watch (the door), low } or empty if there's nowhere.
static func spot(unit: Unit, threat: Vector3) -> Dictionary:
	if threat == Vector3.INF:
		return {}
	var room := unit.room_at()
	if room == null:
		return {}
	var doorway := _door_they_come_by(unit, room, threat)
	if doorway == null:
		return {}
	var into := doorway.normal() * signf((room.center() - doorway.global_position).dot(doorway.normal()))
	var map := unit.get_world_3d().navigation_map
	var space := unit.get_world_3d().direct_space_state
	# Just inside the doorway: a shut door mustn't hide itself from every spot.
	var door := doorway.global_position + into * DOOR_INSIDE + Vector3.UP * 1.2
	var mates := unit.teammates()
	var skill := unit.brain.mind.judgment()
	var best := {}
	var best_score := -INF
	for r in RINGS:
		for i in DIRECTIONS:
			var angle := PI * (float(i) + 0.5) / DIRECTIONS - PI * 0.5
			var way := into.rotated(Vector3.UP, angle)
			var wanted := doorway.global_position + way * r
			var point := NavigationServer3D.map_get_closest_point(map, wanted)
			if Flat.distance(point, wanted) > 0.35 or not room.contains_point(point + Vector3.UP * 0.2):
				continue
			var eye := point + Vector3.UP * Unit.EYE_HEIGHT
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, door, Unit.LAYER_WORLD)).is_empty():
				continue
			if mates.any(func(mate: Unit) -> bool: return mate.global_position.distance_to(point) < SPACING):
				continue
			var off := absf(rad_to_deg(angle))
			var low := _behind_low_cover(space, point, door)
			# Off the line in and back from the door, the clever ones more so.
			var score := -absf(off - BEST_ANGLE) / 30.0 * skill - absf(r - BEST_DISTANCE) / 2.0 + (1.0 if low else 0.0) * skill + randf() * (1.0 - skill)
			if score > best_score:
				best_score = score
				best = {point = point, watch = doorway.global_position, low = low or skill > 0.6}
	return best


## Of the ways into his room, the one nearest where they are.
static func _door_they_come_by(unit: Unit, room: Room, threat: Vector3) -> Doorway:
	var best: Doorway = null
	var nearest := INF
	for node in unit.get_tree().get_nodes_in_group(&"doorways"):
		var doorway := node as Doorway
		if doorway.room_positive != room and doorway.room_negative != room:
			continue
		var distance := Flat.distance(doorway.global_position, threat)
		if distance < nearest:
			nearest = distance
			best = doorway
	return best


## Something waist high between this spot and the door: kneeling, he's hidden.
static func _behind_low_cover(space: PhysicsDirectSpaceState3D, point: Vector3, door: Vector3) -> bool:
	var low := point + Vector3.UP * 0.7
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(low, Vector3(door.x, 0.7, door.z), Unit.LAYER_WORLD)).is_empty()
