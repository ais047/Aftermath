class_name SlipAwayAction
extends AIAction
## A guard whose plan is to slip away (HostileMind) slips off to another room, by a way that keeps clear of them, and
## waits there with his gun on the door. Often that's a room they have already
## cleared. He doesn't know which are.
## Each guard does it a couple of times at most.

## Just above Investigate.
const SCORE := 0.65
const TIMES := 2
## Longest walk (m), and how near a known enemy it may pass.
const MAX_WALK := 30.0
const KEEP_CLEAR := 4.0
const PACE := 1.3
## Seconds he waits in ambush there, and gives up walking after.
const WAIT := 20.0
const MAX_TIME := 40.0

var _times := 0
var _goal := Vector3.INF
var _until := 0.0
var _waiting := false


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Slip away"


func score() -> float:
	var mind := unit.brain.mind
	if mind.plan != Mind.Plan.SLIP_AWAY or not unit.is_threat() or unit.wounds.is_grounded():
		_goal = Vector3.INF
		return 0.0
	if _goal == Vector3.INF:
		_goal = _pick_room() if _times < TIMES else Vector3.INF
		if _goal == Vector3.INF:
			# No way out of here: think of something else.
			mind.drop()
			return 0.0
		_times += 1
		_waiting = false
		_until = unit.time + MAX_TIME
	elif unit.time >= _until:
		mind.drop()
		return 0.0
	return SCORE


func enter() -> void:
	label = "Wait in ambush" if _waiting else "Slip away"
	unit.tempo_override = PACE
	if not _waiting:
		unit.go_to(_goal)


func tick(_delta: float) -> void:
	if _waiting:
		_watch_door()
		return
	unit.clear_look()
	if unit.has_arrived():
		unit.stop()
		_waiting = true
		_until = unit.time + WAIT
		label = "Wait in ambush"


func exit() -> void:
	let_go()


## Another room he can reach without walking into anyone he knows of.
func _pick_room() -> Vector3:
	var map := unit.get_world_3d().navigation_map
	var threats: Array[Vector3] = []
	for contact: Perception.Contact in unit.perception.contacts.values():
		if not contact.unit.is_dead:
			threats.append(contact.last_position)
	var rooms := unit.get_tree().get_nodes_in_group(&"rooms")
	rooms.shuffle()
	for room: Room in rooms:
		if room.hallway or room.contains_point(unit.global_position):
			continue
		var goal := room.floor_point(map)
		var path := NavigationServer3D.map_get_path(map, unit.global_position, goal, true)
		if path.size() > 1 and path[-1].distance_to(goal) < 0.5 and _is_safe(path, threats):
			return goal
	return Vector3.INF


func _is_safe(path: PackedVector3Array, threats: Array[Vector3]) -> bool:
	var walked := 0.0
	for i in range(1, path.size()):
		walked += path[i - 1].distance_to(path[i])
		if walked > MAX_WALK:
			return false
		for threat in threats:
			if Geometry3D.get_closest_point_to_segment(threat, path[i - 1], path[i]).distance_to(threat) < KEEP_CLEAR:
				return false
	return true


func _watch_door() -> void:
	var nearest := INF
	for door: Doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
		var distance := unit.global_position.distance_squared_to(door.global_position)
		if distance < nearest:
			nearest = distance
			unit.look_at_point(door.global_position)
