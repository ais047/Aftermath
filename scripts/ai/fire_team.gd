class_name FireTeam
extends RefCounted
## A group of operators that moves and clears together. The player orders
## the team; its leader (the first living member, the point man) takes the
## order, and the others follow in file along the leader's trail, the way a
## team moves through a building. When the leader reaches a door, the whole
## team stacks and enters with it (CqbCoordinator joins teammates).
##
## Followers face out as they go: alternating to either side of the
## direction of travel, and the last one covers the rear. Passing a door to a
## room nobody has checked, a follower stops and holds it until those behind him
## are past, then falls in at the back.

const NAMES := ["Alpha", "Bravo", "Charlie", "Delta", "Echo"]
const COLORS := [
	Color(0.35, 0.6, 1.0),
	Color(1.0, 0.7, 0.25),
	Color(0.4, 0.9, 0.45),
	Color(0.8, 0.5, 1.0),
	Color(1.0, 0.45, 0.45),
]
## Gap between people in the file (m).
const SPACING := 0.8
const TRAINED_GAP := 1.5
## Time per bound, with a short overlap on a dynamic approach.
const BOUND_TIME := 1.25
const QUICK_BOUND := 0.6
## The leader's trail is sampled this often (m).
const TRAIL_STEP := 0.25
const MAX_TRAIL := 400
## A follower left behind heads for the trail this far (m) ahead of it, not
## straight for its place, so it goes the way the leader went.
const CATCH_UP := 4.0
## A follower re-paths once its spot has moved this far.
const REPLAN_DISTANCE := 0.5
## Someone this much (m) nearer to where they're going takes point.
const TAKE_POINT := 1.5
## Bounding is for long approaches: not within this far (m) of the goal.
const BOUND_MIN := 8.0
## A door this close (m) is held while the file passes, for this long (s) at most,
## and the others are past once this much (m) further along.
const HOLD_RANGE := 2.6
const HOLD_LIMIT := 8.0
const PAST := 0.8
## A smaller team than this has nobody to leave on a door.
const HOLD_TEAM := 4

var name := ""
var color := Color.WHITE
var members: Array[Unit] = []
## The team has a move order of its own: followers trail the leader.
var moving := false

var _guard: Unit
var _guard_door: Doorway
var _guard_until := 0.0
## Doors this order has already held.
var _held: Array[Doorway] = []
var _trail: Array[Vector3] = []
var _leader: Unit
## The team's order, so a new leader can take it over if the first falls.
var _destination := Vector3.INF
var _facing := Vector3.ZERO
var _room: Room
## The hallway point a clearing order is around (INF: the whole room).
var _area := Vector3.INF


func _init(p_name: String, p_color: Color) -> void:
	name = p_name
	color = p_color


func leader() -> Unit:
	for member in members:
		if not member.is_dead:
			return member
	return null


func alive_members() -> Array[Unit]:
	var result: Array[Unit] = []
	for member in members:
		if not member.is_dead:
			result.append(member)
	return result


func add(unit: Unit) -> void:
	if unit.fire_team:
		unit.fire_team.remove(unit)
	members.append(unit)
	unit.fire_team = self
	unit.set_disc_color(color)


func remove(unit: Unit) -> void:
	members.erase(unit)
	if unit.fire_team == self:
		unit.fire_team = null
		unit.following = false
		unit.set_disc_color(Unit.TEAM_COLORS[unit.team])


## Puts someone in the file right behind another member (and anyone already
## put there by the same order, `place`).
func fall_in(unit: Unit, behind: Unit, place := 0) -> void:
	add(unit)
	members.erase(unit)
	members.insert(members.find(behind) + 1 + place, unit)


## Everyone lines up behind the leader where they stand, or catches up if the
## team is on the move.
func form_up() -> void:
	var lead := leader()
	if lead == null:
		return
	if lead.following:
		lead.following = false
		lead.clear_orders()
	var file := alive_members()
	file.erase(lead)
	for member in file:
		if not moving or not member.following:
			member.follow_team()
	if moving or file.is_empty():
		return
	_leader = lead
	# Straight back from the way the leader faces if there's room. Otherwise
	# along the way the first of them comes from, which is never through a wall.
	var map := lead.get_world_3d().navigation_map
	var here := Flat.of(lead.global_position)
	var length := file.size() * TRAINED_GAP + 0.5
	var back := here - Flat.of(lead.facing()).normalized() * length
	var path := NavigationServer3D.map_get_path(map, back, here, true)
	var walk := 0.0
	for i in range(1, path.size()):
		walk += Flat.of(path[i]).distance_to(Flat.of(path[i - 1]))
	if path.is_empty() or Flat.of(path[0]).distance_to(back) > 0.4 or walk > length * 1.2:
		path = NavigationServer3D.map_get_path(map, file[0].global_position, here, true)
	_trail.assign(Array(path))
	_trail.append(lead.global_position)


## Lines the file up for a new destination: nearest first, so nobody walks back
## past the others to lead. The point man keeps his place unless someone is
## clearly nearer.
func nearest_first(destination: Vector3) -> void:
	var lead := leader()
	if lead == null or members.size() < 2:
		return
	var map := lead.get_world_3d().navigation_map
	var away := {}
	for member in members:
		var length := INF
		if not member.is_dead:
			var path := NavigationServer3D.map_get_path(map, member.global_position, destination, true)
			length = 0.0 if not path.is_empty() else INF
			for i in range(1, path.size()):
				length += path[i].distance_to(path[i - 1])
		away[member] = length
	away[lead] = away[lead] - TAKE_POINT
	members.sort_custom(func(a: Unit, b: Unit) -> bool: return away[a] < away[b])


## Sends the team somewhere. `room` makes it a clearing order: the team
## clears the room (or, with `area`, the stretch of hallway around that
## point) and holds there. `approach` is how they do it.
func order(point: Vector3, facing_direction: Vector3, queued: bool, room: Room, area := Vector3.INF, approach := Posture.Approach.AUTO) -> void:
	var lead := leader()
	if lead == null:
		return
	var manner := lead.approach if queued and lead.has_order else approach
	lead.give_order(point, facing_direction, queued)
	lead.order_room = room
	lead.order_area = area
	for member in alive_members():
		if member != lead:
			member.follow_team()
			member.order_room = room
			member.order_area = area
	for member in alive_members():
		member.approach = manner
	_held.clear()
	_guard = null
	if not queued or not moving:
		_trail = [lead.global_position]
	moving = true
	_leader = lead
	_destination = point
	_facing = facing_direction
	_room = room
	_area = area


## The leader was sent somewhere alone: the rest stay where they are.
func halt() -> void:
	moving = false
	for member in members:
		if member.following:
			member.following = false
			member.clear_orders()


## Called every physics frame by the SquadCoordinator.
func update() -> void:
	var lead := leader()
	if lead == null:
		return
	if lead != _leader:
		# The leader fell: the next one takes the order on.
		_leader = lead
		if moving and _destination != Vector3.INF and not lead.has_order:
			lead.give_order(_destination, _facing)
			lead.order_room = _room
			lead.order_area = _area
	if _trail.is_empty() or Flat.of(lead.global_position).distance_to(Flat.of(_trail.back())) > TRAIL_STEP:
		_trail.append(lead.global_position)
		if _trail.size() > MAX_TRAIL:
			_trail.pop_front()
	if moving and not lead.has_order and lead.cqb_task.is_empty():
		moving = false
	if not moving:
		# The order is done for anyone still catching up, too.
		for member in members:
			# Those still catching up finish the way they started: a rush that
			# reverted halfway sent them back out to stack on an open door.
			if member.following and not member.has_order:
				member.approach = Posture.Approach.AUTO
	var heading := lead.facing() if lead.velocity.length() < 0.2 else lead.velocity
	heading.y = 0.0
	heading = heading.normalized() if heading.length_squared() > 0.01 else Vector3.FORWARD
	_hold_doors(lead)
	var followers := alive_members()
	followers.erase(lead)
	for i in followers.size():
		var member := followers[i]
		if not member.following or not member.cqb_task.is_empty() or not member.door_job.is_empty():
			continue
		var gap := lerpf(SPACING, TRAINED_GAP, member.data.tactics / 100.0)
		var spot := _trail_point(maxf((i + 1) * gap, _behind(member) - CATCH_UP))
		if spot == Vector3.INF:
			continue
		if member.has_order and Flat.of(member.order_position).distance_to(Flat.of(spot)) < REPLAN_DISTANCE:
			continue
		if not member.has_order and Flat.of(member.global_position).distance_to(Flat.of(spot)) < REPLAN_DISTANCE * 2.0:
			continue
		var direction := _cover_direction(heading, i, followers.size()) if member.is_trained() else heading
		member.follow_point(spot, direction)


## The door `unit` is holding while the file passes it, or null.
func holding(unit: Unit) -> Doorway:
	return _guard_door if unit == _guard else null


func _hold_doors(lead: Unit) -> void:
	var file: Array = alive_members().filter(func(mate: Unit) -> bool: return not mate.is_unavailable())
	if _guard:
		var gone := not moving or _guard not in file or not _guard.cqb_task.is_empty() or not _guard.following
		if not gone and lead.time < _guard_until:
			var mark := _back(_guard) - PAST
			if file.any(func(mate: Unit) -> bool: return mate != _guard and mate.following and _back(mate) > mark):
				return
		if not gone:
			members.erase(_guard)
			members.append(_guard)
		_guard = null
		return
	if not moving or file.size() < HOLD_TEAM or lead.posture == Posture.Kind.ACTIVE_THREAT or not lead.cqb_task.is_empty():
		return
	var clearance := lead.get_tree().get_first_node_in_group(&"clearance_map") as ClearanceMap
	var cqb := lead.get_tree().get_first_node_in_group(&"cqb_coordinator") as CqbCoordinator
	if clearance == null or cqb == null:
		return
	for unit: Unit in file.slice(1):
		# There has to be someone to hold it for: further back, whatever their
		# place in the file.
		var back := _back(unit)
		if not file.any(func(mate: Unit) -> bool: return mate != unit and mate.following and _back(mate) > back + PAST):
			continue
		if not unit.following or not unit.is_trained() or not unit.cqb_task.is_empty() or not unit.door_job.is_empty():
			continue
		for doorway: Doorway in lead.get_tree().get_nodes_in_group(&"doorways"):
			if Flat.of(doorway.global_position).distance_to(Flat.of(unit.global_position)) > HOLD_RANGE or doorway in _held \
					or doorway == lead.order_door or cqb.is_handling(doorway) or _goes_through(lead, doorway) \
					or not clearance.angles.leads_to_danger(doorway, unit.global_position) \
					or not clearance.angles.sees_door(unit, unit.eye_position(), doorway):
				continue
			_held.append(doorway)
			_guard = unit
			_guard_door = doorway
			_guard_until = lead.time + HOLD_LIMIT
			unit.call_out([Callouts.Call.HOLDING_DOOR])
			return


## The way the leader is going, or has come, leads through this doorway.
func _goes_through(lead: Unit, doorway: Doorway) -> bool:
	for points: Array in [Array(lead.nav_agent.get_current_navigation_path()), _trail]:
		for i in range(1, points.size()):
			if Geometry3D.get_closest_point_to_segment(Flat.of(doorway.global_position), Flat.of(points[i - 1]), Flat.of(points[i])) \
					.distance_to(Flat.of(doorway.global_position)) < 0.6:
				return true
	return false


## A point `distance` back along the leader's trail, or INF if the trail is
## shorter than that (the follower waits where it is).
func _trail_point(distance: float) -> Vector3:
	var left := distance
	for i in range(_trail.size() - 1, 0, -1):
		var step := Flat.of(_trail[i]).distance_to(Flat.of(_trail[i - 1]))
		if step >= left:
			return _trail[i].lerp(_trail[i - 1], left / step)
		left -= step
	return Vector3.INF


## How far back along the trail this follower is (m).
func _behind(member: Unit) -> float:
	var here := Flat.of(member.global_position)
	var best := INF
	var result := 0.0
	var back := 0.0
	for i in range(_trail.size() - 1, -1, -1):
		if i < _trail.size() - 1:
			back += Flat.of(_trail[i]).distance_to(Flat.of(_trail[i + 1]))
		var distance := Flat.of(_trail[i]).distance_squared_to(here)
		if distance < best:
			best = distance
			result = back
	return result


## The same, for those who haven't reached the start of the trail yet too.
func _back(member: Unit) -> float:
	var start := Flat.of(_trail[0])
	var here := Flat.of(member.global_position)
	var off := start.distance_to(here)
	for point in _trail:
		if Flat.of(point).distance_to(here) < off - 0.01:
			return _behind(member)
	return _behind(member) + off


## Rear security for the last in file; the rest look out to alternating sides.
func _cover_direction(heading: Vector3, index: int, count: int) -> Vector3:
	if count >= 2 and index == count - 1:
		return -heading
	var side := 1.0 if index % 2 == 0 else -1.0
	return heading.rotated(Vector3.UP, side * PI / 3.0)


## Alternate pairs in open terrain. A lone member, door workers and anyone
## falling behind the file keep moving.
func covering(unit: Unit) -> bool:
	if not moving or not unit.is_trained() or unit.posture == Posture.Kind.ACTIVE_THREAT:
		return false
	if not unit.door_job.is_empty() or not unit.cqb_task.is_empty():
		return false
	var squad := alive_members()
	if squad[0].global_position.distance_to(squad[0].order_position) < BOUND_MIN:
		return false
	if squad.size() < 2 or unit.global_position.distance_to(squad[0].global_position) > 6.0:
		return false
	var duration := BOUND_TIME if unit.posture == Posture.Kind.DELIBERATE else QUICK_BOUND
	var index := squad.find(unit)
	return index >= 0 and int(squad[0].time / duration) % 2 != index % 2
