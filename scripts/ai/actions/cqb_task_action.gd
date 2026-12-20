class_name CqbTaskAction
extends AIAction
## Carries out the unit's part in a room entry (see CqbCoordinator): move to
## a stack slot or a point of domination, face the room, and cover unchecked
## space. Outranks plain movement, but shooting still comes first.

const LABELS := {"stack": "Stack", "enter": "Entry", "hold": "Hold room", "breach": "Breach", "flash": "Flashbang", "clear": "Clear corners", "overwatch": "Hold angle"}
const ARRIVE_DISTANCE := 0.35
## Give up trying to reach the exact spot after this long.
const REACH_TIMEOUT := 6.0
## This far (m) past the door he's out of the fatal funnel and turns to his corner.
const THRESHOLD := 0.25
const CORNER_DEGREES := 15.0

var _point := Vector3.INF
var _time := 0.0
## Entering: the gun has been on his corner.
var _corner_checked := false


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Entry"


func score() -> float:
	return 0.7 if not unit.cqb_task.is_empty() else 0.0


func enter() -> void:
	_point = Vector3.INF


func tick(delta: float) -> void:
	var task := unit.cqb_task
	if task.is_empty():
		return
	label = task.get("label", LABELS.get(task.kind, "Entry"))
	if task.point != _point:
		_corner_checked = false
		_point = task.point
		_time = 0.0
		unit.go_to(_point)
	if unit.door_job.is_empty() and not unit.is_waiting_on_weapon():
		_time += delta
	if is_at_point() or _time > REACH_TIMEOUT:
		unit.stop()
		unit.face_direction(task.face)
	if task.kind in ["slice", "talk"]:
		unit.look_at_point(unit.global_position + task.face)
	elif task.kind == "overwatch":
		unit.look_at_point(task.watch)
	elif task.kind == "enter" and not _corner_checked:
		_look_in(task)
	elif task.kind in ["stack", "breach"] and task.has("watch") and is_at_point():
		# One of the two working the door.
		unit.look_at_point(task.watch)
	elif task.has("guard"):
		# Covering the stack: a door or dead angle if there is one (AngleWatch
		# leaves out what the front two have), else the side he was given.
		var angle := unit.perception.angle_point
		unit.look_at_point(angle if angle != Vector3.INF else unit.global_position + task.guard * 3.0)
	elif unit.perception.angle_point != Vector3.INF:
		unit.watch_threats()
	elif task.get("watch", Vector3.INF) != Vector3.INF and unit.perception.has_line_of_sight(unit.eye_position(), task.watch + Vector3.UP):
		unit.look_at_point(task.watch)
	else:
		unit.watch_threats()


## Straight in while he's in the doorway, then his corner, then the room.
func _look_in(task: Dictionary) -> void:
	var past: float = (unit.global_position - (task.doorway as Doorway).global_position).dot(task.into)
	if past < THRESHOLD:
		unit.look_at_point((task.doorway as Doorway).global_position + task.into * 5.0)
		return
	if task.corner == Vector3.INF or unit.is_facing(task.corner, CORNER_DEGREES):
		_corner_checked = true
		return
	unit.look_at_point(task.corner)


func is_at_point() -> bool:
	var to := _point - unit.global_position
	to.y = 0.0
	return to.length() < ARRIVE_DISTANCE or unit.has_arrived()


func exit() -> void:
	unit.stop()
	unit.clear_look()
