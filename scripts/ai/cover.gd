class_name Cover
extends RefCounted
## Finds a spot near a unit that breaks line of sight to its threats: full
## cover (hides a standing unit) or low cover (hides it kneeling, e.g. behind
## a counter). Samples rings of points on the navmesh and checks each against
## every threat with rays.

## Ring step and directions per ring.
const STEP := 1.0
const DIRECTIONS := 12
## A spot further than this times its ring radius by path isn't "near".
const MAX_DETOUR := 1.7
## Keep this far from squadmates' spots.
const FRIEND_SPACING := 0.8


## The best spot within `radius` (by nav path) hidden from every threat eye
## position. Returns { point, low } or an empty dictionary if there's none.
static func find(unit: Unit, threats: Array[Vector3], radius: float) -> Dictionary:
	if threats.is_empty() or radius < STEP:
		return {}
	var map := unit.get_world_3d().navigation_map
	var space := unit.get_world_3d().direct_space_state
	var origin := unit.global_position
	var friends := _friend_positions(unit)
	var best := {}
	var best_cost := INF
	var r := STEP
	while r <= radius + 0.01:
		for i in DIRECTIONS:
			var angle := TAU * (float(i) + 0.5 * fmod(r, 2.0)) / DIRECTIONS
			var wanted := origin + Vector3(cos(angle), 0.0, sin(angle)) * r
			var point := NavigationServer3D.map_get_closest_point(map, wanted)
			if Vector2(point.x - wanted.x, point.z - wanted.z).length() > 0.4:
				continue
			if _near_any(point, friends):
				continue
			var cover := _cover_at(space, point, threats)
			if cover < 0:
				continue
			var path := NavigationServer3D.map_get_path(map, origin, point, true)
			var length := _path_length(path)
			if path.is_empty() or length > r * MAX_DETOUR + 0.5:
				continue
			# Full cover beats low cover; nearer beats farther.
			var cost := length + (1.5 if cover == 1 else 0.0)
			if cost < best_cost:
				best_cost = cost
				best = {point = point, low = cover == 1}
		if not best.is_empty() and best_cost < r:
			break
		r += STEP
	return best


## How well `point` hides from the threats: 0 full, 1 low (kneeling), -1 exposed.
static func level(unit: Unit, point: Vector3, threats: Array[Vector3]) -> int:
	return _cover_at(unit.get_world_3d().direct_space_state, point, threats)


## 0 = full cover, 1 = low cover (hidden only kneeling), -1 = exposed.
static func _cover_at(space: PhysicsDirectSpaceState3D, point: Vector3, threats: Array[Vector3]) -> int:
	var low := false
	for threat in threats:
		if _clear(space, threat, point + Vector3.UP * Unit.EYE_HEIGHT):
			if _clear(space, threat, point + Vector3.UP * Unit.CROUCH_EYE_HEIGHT):
				return -1
			low = true
	return 1 if low else 0


static func _clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, Perception.SIGHT_MASK)
	return space.intersect_ray(query).is_empty()


static func _friend_positions(unit: Unit) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for node in unit.get_tree().get_nodes_in_group(&"units"):
		var other := node as Unit
		if other and other != unit and other.team == unit.team:
			result.append(other.global_position)
	return result


static func _near_any(point: Vector3, positions: Array[Vector3]) -> bool:
	for p in positions:
		if Vector2(point.x - p.x, point.z - p.z).length() < FRIEND_SPACING:
			return true
	return false


static func _path_length(path: PackedVector3Array) -> float:
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length
