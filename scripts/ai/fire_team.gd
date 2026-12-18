class_name FireTeam
extends RefCounted
## A group of operators that moves and clears together. The player orders
## the team; its leader (the first living member, the point man) takes the
## order, and the others follow in file along the leader's trail, the way a
## team moves through a building. When the leader reaches a door, the whole
## team stacks and enters with it (CqbCoordinator joins teammates).
##
## Followers face out as they go: alternating to either side of the
## direction of travel, and the last one covers the rear.

const NAMES := ["Alpha", "Bravo", "Charlie", "Delta", "Echo"]
const COLORS := [
	Color(0.35, 0.6, 1.0),
	Color(1.0, 0.7, 0.25),
	Color(0.4, 0.9, 0.45),
	Color(0.8, 0.5, 1.0),
	Color(1.0, 0.45, 0.45),
]
## Gap between people in the file (m).
const SPACING := 1.0
## The leader's trail is sampled this often (m).
const TRAIL_STEP := 0.25
const MAX_TRAIL := 400
## A follower re-paths once its spot has moved this far.
const REPLAN_DISTANCE := 0.5

var name := ""
var color := Color.WHITE
var members: Array[Unit] = []
## The team has a move order of its own: followers trail the leader.
var moving := false

var _trail: Array[Vector3] = []
var _leader: Unit
## The team's order, so a new leader can take it over if the first falls.
var _destination := Vector3.INF
var _facing := Vector3.ZERO
var _room: Room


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


## Sends the team somewhere. `room` makes it a room-clearing order: everyone
## stays at their points of domination once the room is clear.
func order(point: Vector3, facing_direction: Vector3, queued: bool, room: Room) -> void:
	var lead := leader()
	if lead == null:
		return
	lead.give_order(point, facing_direction, queued)
	lead.order_room = room
	for member in alive_members():
		if member != lead:
			member.follow_team()
			member.order_room = room
	if not queued or not moving:
		_trail = [lead.global_position]
	moving = true
	_leader = lead
	_destination = point
	_facing = facing_direction
	_room = room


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
	if _trail.is_empty() or _flat(lead.global_position).distance_to(_flat(_trail.back())) > TRAIL_STEP:
		_trail.append(lead.global_position)
		if _trail.size() > MAX_TRAIL:
			_trail.pop_front()
	if moving and not lead.has_order and lead.cqb_task.is_empty():
		moving = false
	var heading := lead.facing() if lead.velocity.length() < 0.2 else lead.velocity
	heading.y = 0.0
	heading = heading.normalized() if heading.length_squared() > 0.01 else Vector3.FORWARD
	var followers := alive_members()
	followers.erase(lead)
	for i in followers.size():
		var member := followers[i]
		if not member.following or not member.cqb_task.is_empty() or not member.door_job.is_empty():
			continue
		var spot := _trail_point((i + 1) * SPACING)
		if spot == Vector3.INF:
			continue
		if member.has_order and _flat(member.order_position).distance_to(_flat(spot)) < REPLAN_DISTANCE:
			continue
		if not member.has_order and _flat(member.global_position).distance_to(_flat(spot)) < REPLAN_DISTANCE * 2.0:
			continue
		member.follow_point(spot, _cover_direction(heading, i, followers.size()))


## A point `distance` back along the leader's trail, or INF if the trail is
## shorter than that (the follower waits where it is).
func _trail_point(distance: float) -> Vector3:
	var left := distance
	for i in range(_trail.size() - 1, 0, -1):
		var step := _flat(_trail[i]).distance_to(_flat(_trail[i - 1]))
		if step >= left:
			return _trail[i].lerp(_trail[i - 1], left / step)
		left -= step
	return Vector3.INF


## Rear security for the last in file; the rest look out to alternating sides.
func _cover_direction(heading: Vector3, index: int, count: int) -> Vector3:
	if count >= 2 and index == count - 1:
		return -heading
	var side := 1.0 if index % 2 == 0 else -1.0
	return heading.rotated(Vector3.UP, side * PI / 3.0)


func _flat(point: Vector3) -> Vector3:
	return Vector3(point.x, 0.0, point.z)
