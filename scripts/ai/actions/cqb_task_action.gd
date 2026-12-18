class_name CqbTaskAction
extends AIAction
## Carries out the unit's part in a room entry (see CqbCoordinator): move to
## a stack slot or a point of domination, face the room, and cover unchecked
## space. Outranks plain movement, but shooting still comes first.

const LABELS := {"stack": "Stack", "enter": "Entry", "hold": "Hold room", "breach": "Breach", "flash": "Flashbang", "clear": "Clear corners"}
const ARRIVE_DISTANCE := 0.35
## Give up trying to reach the exact spot after this long.
const REACH_TIMEOUT := 4.0

var _point := Vector3.INF
var _time := 0.0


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
		_point = task.point
		_time = 0.0
		unit.go_to(_point)
	if unit.door_job.is_empty():
		_time += delta
	if is_at_point() or _time > REACH_TIMEOUT:
		unit.stop()
		unit.face_direction(task.face)
	unit.watch_threats()


func is_at_point() -> bool:
	var to := _point - unit.global_position
	to.y = 0.0
	return to.length() < ARRIVE_DISTANCE or unit.has_arrived()


func exit() -> void:
	unit.stop()
	unit.clear_look()
