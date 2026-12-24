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
## An enemy got into a room that had been cleared: it has to be done again.
signal room_reopened(room: Room, enemy: Unit)

const SIGHT_MASK := 1
## Points sit about where a crouched suspect's head would be, so space
## behind furniture stays unchecked until someone gets an angle on it.
const POINT_HEIGHT := 0.75
## Navmesh this far above a zone's floor is a furniture top, not floor.
const FLOOR_TOLERANCE := 0.25
## Another operator's claimed point covers this radius.
const CLAIM_RADIUS := 2.5
## Threats further than this are ignored for aiming.
const THREAT_RANGE := 14.0

## A room at least this checked is called clear.
const ROOM_CLEAR := 0.9
## An enemy out of everyone's sight this long (s) is somewhere in the room he
## was last seen or heard in.
const LOST_AFTER := 1.5
## The same room isn't reopened again within this long (s).
const REOPEN_INTERVAL := 15.0
const LOST_CHECK := 0.25
## A cleared room nobody has been in for this long (s) may have company again.
const STALE_AFTER := 12.0

@export var spacing := 1.0

## Who covers which door, corner or lost enemy.
var angles := AngleWatch.new(self)

var _points := PackedVector3Array()
var _cleared := PackedByteArray()
var _remaining := 0
var _claims := {}  # Unit -> Vector3
## Room per point (index into _rooms, -1 for none), and per-room counts.
var _point_room := PackedInt32Array()
var _rooms: Array[Room] = []
var _room_total := PackedInt32Array()
var _room_remaining := PackedInt32Array()
## When one of ours was last in each room, and when it was last reopened.
var _room_visited := PackedFloat32Array()
var _room_reopened := PackedFloat32Array()
var _time := 0.0
var _lost_timer := 0.0
var _lost_handled := {}  # enemy Unit -> last_seen already dealt with


## The one in `node`'s scene, or null (no mission running).
static func of(node: Node) -> ClearanceMap:
	return node.get_tree().get_first_node_in_group(&"clearance_map") as ClearanceMap


func _ready() -> void:
	add_to_group(&"clearance_map")


## Samples points. Call once the navigation map has synced.
func build(map: RID) -> void:
	_points.clear()
	var space := get_viewport().find_world_3d().direct_space_state
	var inside := PhysicsPointQueryParameters3D.new()
	inside.collision_mask = SIGHT_MASK
	for node in get_tree().get_nodes_in_group(&"clearance_zone"):
		var box: AABB = (node as ClearanceZone).get_aabb()
		var x := box.position.x + spacing * 0.5
		while x < box.end.x:
			var z := box.position.z + spacing * 0.5
			while z < box.end.z:
				var sample := Vector3(x, box.position.y + 0.5, z)
				var on_mesh := NavigationServer3D.map_get_closest_point(map, sample)
				var point := Vector3(x, on_mesh.y + POINT_HEIGHT, z)
				inside.position = point
				# Next to the navmesh, and not inside furniture (nobody can
				# ever see a point inside a shelf, so it could never clear).
				# (On the floor: the navmesh also covers table and counter tops.)
				if Vector2(on_mesh.x - x, on_mesh.z - z).length() < spacing * 0.5 \
						and on_mesh.y - box.position.y < FLOOR_TOLERANCE \
						and space.intersect_point(inside, 1).is_empty():
					_points.append(point)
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
	_room_visited.resize(_rooms.size())
	_room_visited.fill(0.0)
	_room_reopened.resize(_rooms.size())
	_room_reopened.fill(-INF)


func _physics_process(delta: float) -> void:
	_time += delta
	_lost_timer -= delta
	if _lost_timer <= 0.0:
		_lost_timer = LOST_CHECK
		_check_lost()


## Reopens the cleared room an enemy was last known to be in, once nobody has
## eyes on him. Goes only by what the squad has seen or heard.
func _check_lost() -> void:
	var latest := {}  # enemy -> Perception.Contact
	var in_sight := {}
	var now := 0.0
	for unit: Unit in get_tree().get_nodes_in_group(&"units"):
		if unit.team != Unit.Team.OPERATORS or unit.is_dead:
			continue
		now = maxf(now, unit.time)
		for contact: Perception.Contact in unit.perception.contacts.values():
			if not is_instance_valid(contact.unit) or not contact.unit.is_threat():
				continue
			if contact.visible:
				in_sight[contact.unit] = true
			if not latest.has(contact.unit) or contact.last_seen > latest[contact.unit].last_seen:
				latest[contact.unit] = contact
	for enemy: Unit in latest:
		var contact: Perception.Contact = latest[enemy]
		if in_sight.has(enemy) or now - contact.last_seen < LOST_AFTER or contact.last_seen <= _lost_handled.get(enemy, -INF):
			continue
		_lost_handled[enemy] = contact.last_seen
		var room := Room.find_at(_rooms, contact.last_position)
		if room and is_clear(room) and _time - _room_reopened[_rooms.find(room)] > REOPEN_INTERVAL:
			_reopen(room, enemy)


func _reopen(room: Room, enemy: Unit) -> void:
	var index := _rooms.find(room)
	_room_reopened[index] = _time
	for i in _points.size():
		if _point_room[i] == index and _cleared[i]:
			_cleared[i] = 0
			_remaining += 1
			_room_remaining[index] += 1
	room_reopened.emit(room, enemy)


## Cleared, but left alone long enough that someone could have slipped back in.
func is_stale(room: Room) -> bool:
	var index := _rooms.find(room)
	return index >= 0 and is_clear(room) and _time - _room_visited[index] > STALE_AFTER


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


## Checked well enough to call it clear.
func is_clear(room: Room) -> bool:
	return room_progress(room) >= ROOM_CLEAR


## Fraction of the part of a room within `radius` of `center` that's been
## checked, 0–1 (a hallway cleared near where the player clicked). Counts
## as clear if there are no points there.
func area_progress(room: Room, center: Vector3, radius: float) -> float:
	var room_index := _rooms.find(room)
	var total := 0
	var seen := 0
	var radius_sq := radius * radius
	for i in _points.size():
		if _point_room[i] != room_index:
			continue
		if Vector2(_points[i].x - center.x, _points[i].z - center.z).length_squared() > radius_sq:
			continue
		total += 1
		seen += _cleared[i]
	return float(seen) / total if total > 0 else 1.0


## Fraction of the building checked, 0–1.
func progress() -> float:
	return 1.0 - float(_remaining) / _points.size() if not _points.is_empty() else 1.0


## Clears what the unit can see and returns its nearest threat point, or
## Vector3.INF if there is none in range.
func scan(unit: Unit) -> Vector3:
	var here := _rooms.find(Room.find_at(_rooms, unit.global_position))
	if here >= 0:
		_room_visited[here] = _time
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
## already headed) and indices in `skip`. With `area_radius` > 0, only points
## within that distance of `area_center`. Returns the index, or -1.
func nearest_unchecked(room: Room, from: Vector3, avoid: Array[Vector3], skip: Array[int], spacing_from := 2.0,
		area_center := Vector3.ZERO, area_radius := 0.0) -> int:
	var room_index := _rooms.find(room)
	if room_index < 0:
		return -1
	var best := -1
	var best_distance := INF
	var area_sq := area_radius * area_radius
	for i in _points.size():
		if _cleared[i] or _point_room[i] != room_index or i in skip:
			continue
		var point := _points[i]
		if area_radius > 0.0 and Vector2(point.x - area_center.x, point.z - area_center.z).length_squared() > area_sq:
			continue
		var taken := false
		for other in avoid:
			if Flat.distance(other, point) < spacing_from:
				taken = true
				break
		if taken:
			continue
		var distance := Vector2(point.x - from.x, point.z - from.z).length_squared()
		if distance < best_distance:
			best = i
			best_distance = distance
	return best


## Dead space: unseen floor of `room` the unit has no line to, nearest first, in
## patches of about CLAIM_RADIUS: { index, point, size }. Only what's within
## `reach` (m), not in `skip`, and with `area_radius` > 0 that close to
## `area_center`.
func dead_space(unit: Unit, room: Room, reach := INF, skip: Array[int] = [], area_center := Vector3.ZERO, area_radius := 0.0) -> Array[Dictionary]:
	var patches: Array[Dictionary] = []
	var room_index := _rooms.find(room)
	if room_index < 0 or _room_remaining[room_index] == 0:
		return patches
	var here := unit.global_position
	var eye := unit.eye_position()
	var near: Array[int] = []
	for i in _points.size():
		if _cleared[i] or _point_room[i] != room_index or i in skip or _points[i].distance_to(here) > reach:
			continue
		if area_radius > 0.0 and Vector2(_points[i].x - area_center.x, _points[i].z - area_center.z).length() > area_radius:
			continue
		if not unit.perception.has_line_of_sight(eye, _points[i]):
			near.append(i)
	near.sort_custom(func(a: int, b: int) -> bool:
		return _points[a].distance_squared_to(here) < _points[b].distance_squared_to(here))
	for i in near:
		var known := false
		for patch in patches:
			if (patch.point as Vector3).distance_to(_points[i]) < CLAIM_RADIUS:
				patch.size += 1
				known = true
				break
		if not known:
			patches.append({index = i, point = _points[i], size = 1})
	return patches


## Unchecked floor within `radius` (m) of `center`, in patches of about
## CLAIM_RADIUS, nearest first: { point, size }. Whether anyone can see it from
## here doesn't matter: this is for choosing where to stand (AngleWatch.best_post).
func unchecked_patches(center: Vector3, radius: float) -> Array[Dictionary]:
	var patches: Array[Dictionary] = []
	if _remaining == 0:
		return patches
	var near: Array[int] = []
	for i in _points.size():
		if not _cleared[i] and Flat.distance(_points[i], center) <= radius:
			near.append(i)
	near.sort_custom(func(a: int, b: int) -> bool:
		return Flat.distance(_points[a], center) < Flat.distance(_points[b], center))
	for i in near:
		var known := false
		for patch in patches:
			if (patch.point as Vector3).distance_to(_points[i]) < CLAIM_RADIUS:
				patch.size += 1
				known = true
				break
		if not known:
			patches.append({point = _points[i], size = 1})
	return patches


## How much of a room nobody has seen lies to this side of a line: the unseen
## points further than `margin` (m) from `origin` along `direction`.
func unseen_beyond(room: Room, origin: Vector3, direction: Vector3, margin := 0.5) -> int:
	var room_index := _rooms.find(room)
	var count := 0
	for i in _points.size():
		if _point_room[i] == room_index and not _cleared[i] and (_points[i] - origin).dot(direction) > margin:
			count += 1
	return count


## Whether the team has seen the ground at `point`: the nearest grid point is
## cleared. Ground with no point near it (outside every zone) counts as seen.
## Every sampled point nobody has seen yet (for the MOUT diagnosis overlay).
func unchecked_points() -> PackedVector3Array:
	var result := PackedVector3Array()
	for i in _points.size():
		if not _cleared[i]:
			result.append(_points[i])
	return result


func is_checked(point: Vector3) -> bool:
	var best := -1
	var nearest := spacing * spacing
	for i in _points.size():
		var p := _points[i]
		var d := (p.x - point.x) * (p.x - point.x) + (p.z - point.z) * (p.z - point.z)
		if d < nearest:
			nearest = d
			best = i
	return best < 0 or _cleared[best] == 1


func point_at(index: int) -> Vector3:
	return _points[index]


func is_cleared(index: int) -> bool:
	return index >= 0 and _cleared[index] == 1


func release(unit: Unit) -> void:
	angles.release(unit)
	_claims.erase(unit)


func _claimed_by_other(unit: Unit, point: Vector3) -> bool:
	for other: Unit in _claims:
		if other != unit and is_instance_valid(other) and not other.is_dead \
				and (_claims[other] as Vector3).distance_to(point) < CLAIM_RADIUS:
			return true
	return false
