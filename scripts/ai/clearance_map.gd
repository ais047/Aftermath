class_name ClearanceMap
extends Node
## Which parts of the building the operators have checked.
##
## Points are sampled on a grid over the navmesh inside every ClearanceZone.
## A point is cleared once any operator has it in view (inside their vision
## cone, with line of sight). An uncleared point that an operator has line of
## sight to, but isn't looking at, is a threat: open space where someone could
## be. Operators aim at their nearest threat. That one rule makes them check
## doorways and corners as they come into view (slicing the pie), cover the
## far side of a room, and split sectors, because a point another operator
## has claimed is skipped while there are others to cover.

signal point_cleared(remaining: int)

const SIGHT_MASK := 1
## Points sit about where a crouched suspect's head would be, so space
## behind furniture stays unchecked until someone gets an angle on it.
const POINT_HEIGHT := 0.75
## Another operator's claimed point covers this radius.
const CLAIM_RADIUS := 2.5
## Threats further than this are ignored for aiming.
const THREAT_RANGE := 14.0

@export var spacing := 1.0

var _points := PackedVector3Array()
var _cleared := PackedByteArray()
var _remaining := 0
var _claims := {}  # Unit -> Vector3
## Room per point (index into _rooms, -1 for none), and per-room counts.
var _point_room := PackedInt32Array()
var _rooms: Array[Room] = []
var _room_total := PackedInt32Array()
var _room_remaining := PackedInt32Array()


func _ready() -> void:
	add_to_group(&"clearance_map")


## Samples points. Call once the navigation map has synced.
func build(map: RID) -> void:
	_points.clear()
	for node in get_tree().get_nodes_in_group(&"clearance_zone"):
		var box: AABB = (node as ClearanceZone).get_aabb()
		var x := box.position.x + spacing * 0.5
		while x < box.end.x:
			var z := box.position.z + spacing * 0.5
			while z < box.end.z:
				var sample := Vector3(x, box.position.y + 0.5, z)
				var on_mesh := NavigationServer3D.map_get_closest_point(map, sample)
				if Vector2(on_mesh.x - x, on_mesh.z - z).length() < spacing * 0.5:
					_points.append(Vector3(x, on_mesh.y + POINT_HEIGHT, z))
				z += spacing
			x += spacing
	_cleared.resize(_points.size())
	_cleared.fill(0)
	_remaining = _points.size()
	_rooms.clear()
	for node in get_tree().get_nodes_in_group(&"rooms"):
		_rooms.append(node as Room)
	_point_room.resize(_points.size())
	_room_total.resize(_rooms.size())
	_room_total.fill(0)
	for i in _points.size():
		var room := Room.find_at(_rooms, _points[i])
		_point_room[i] = _rooms.find(room) if room else -1
		if room:
			_room_total[_point_room[i]] += 1
	_room_remaining = _room_total.duplicate()


func remaining() -> int:
	return _remaining


func total() -> int:
	return _points.size()


## Fraction of a room checked, 0–1. A room with no points counts as clear.
func room_progress(room: Room) -> float:
	var index := _rooms.find(room)
	if index < 0 or _room_total[index] == 0:
		return 1.0
	return 1.0 - float(_room_remaining[index]) / _room_total[index]


## Fraction of the building checked, 0–1.
func progress() -> float:
	return 1.0 - float(_remaining) / _points.size() if not _points.is_empty() else 1.0


## Clears what the unit can see and returns its nearest threat point, or
## Vector3.INF if there is none in range.
func scan(unit: Unit) -> Vector3:
	if _remaining == 0:
		_claims.erase(unit)
		return Vector3.INF
	var eye := unit.eye_position()
	var forward := unit.facing()
	forward.y = 0.0
	forward = forward.normalized()
	var half_fov := deg_to_rad(unit.perception.fov_degrees * 0.5)
	var view_sq := unit.perception.view_distance * unit.perception.view_distance
	var threat_sq := THREAT_RANGE * THREAT_RANGE
	var space := unit.get_world_3d().direct_space_state
	var best := Vector3.INF
	var best_distance := INF
	var fallback := Vector3.INF
	var fallback_distance := INF
	for i in _points.size():
		if _cleared[i]:
			continue
		var point := _points[i]
		var flat := Vector3(point.x - eye.x, 0.0, point.z - eye.z)
		var distance := flat.length_squared()
		if distance > view_sq:
			continue
		var query := PhysicsRayQueryParameters3D.create(eye, point, SIGHT_MASK)
		if not space.intersect_ray(query).is_empty():
			continue
		if distance < 1.0 or forward.angle_to(flat.normalized()) <= half_fov:
			_cleared[i] = 1
			_remaining -= 1
			if _point_room[i] >= 0:
				_room_remaining[_point_room[i]] -= 1
			continue
		if distance > threat_sq:
			continue
		if distance < fallback_distance:
			fallback = point
			fallback_distance = distance
		if distance < best_distance and not _claimed_by_other(unit, point):
			best = point
			best_distance = distance
	if best == Vector3.INF:
		best = fallback
	if best == Vector3.INF:
		_claims.erase(unit)
	else:
		_claims[unit] = best
	point_cleared.emit(_remaining)
	return best


## The unchecked point in a room nearest to `from` (flat distance), skipping
## points within `spacing_from` of any in `avoid` (where squadmates are
## already headed) and indices in `skip`. Returns the index, or -1.
func nearest_unchecked(room: Room, from: Vector3, avoid: Array[Vector3], skip: Array[int], spacing_from := 2.0) -> int:
	var room_index := _rooms.find(room)
	if room_index < 0:
		return -1
	var best := -1
	var best_distance := INF
	for i in _points.size():
		if _cleared[i] or _point_room[i] != room_index or i in skip:
			continue
		var point := _points[i]
		var taken := false
		for other in avoid:
			if Vector2(other.x - point.x, other.z - point.z).length() < spacing_from:
				taken = true
				break
		if taken:
			continue
		var distance := Vector2(point.x - from.x, point.z - from.z).length_squared()
		if distance < best_distance:
			best = i
			best_distance = distance
	return best


func point_at(index: int) -> Vector3:
	return _points[index]


func is_cleared(index: int) -> bool:
	return index >= 0 and _cleared[index] == 1


func release(unit: Unit) -> void:
	_claims.erase(unit)


func _claimed_by_other(unit: Unit, point: Vector3) -> bool:
	for other: Unit in _claims:
		if other != unit and is_instance_valid(other) and not other.is_dead \
				and (_claims[other] as Vector3).distance_to(point) < CLAIM_RADIUS:
			return true
	return false
