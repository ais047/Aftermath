class_name FollowOrderAction
extends AIAction
## Move to the ordered position (player or squad coordinator), waypoint by
## waypoint. While moving, aim at unchecked space and known threats (see
## Unit.watch_threats). If blocked (usually by a squadmate standing on the
## spot), accept a nearby position; if blocked further away, re-plan the
## path a couple of times before skipping the waypoint.
## Below this real speed the unit counts as not making progress.
const STUCK_SPEED := 0.2
## Blocked this long within CLOSE_ENOUGH of the spot: call it arrived.
const STUCK_NEAR_TIME := 1.0
const CLOSE_ENOUGH := 1.5
## Blocked this long away from the spot: re-plan the path from here.
const STUCK_REPATH_TIME := 1.5
## Re-plans before giving up on this waypoint.
const MAX_REPATHS := 2

var _target := Vector3.INF
var _stuck_time := 0.0
var _repaths := 0


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Move"


func score() -> float:
	return 0.5 if unit.has_order else 0.0


func enter() -> void:
	_target = unit.order_position
	_stuck_time = 0.0
	_repaths = 0
	unit.go_to(_target)


func tick(delta: float) -> void:
	if not unit.has_order:
		return
	if unit.order_position != _target:
		enter()
	if unit.has_arrived() or _is_stuck(delta):
		unit.complete_order()
		return
	unit.watch_threats()


func exit() -> void:
	unit.stop()
	unit.clear_look()


func _is_stuck(delta: float) -> bool:
	# Standing at a door while it's opened isn't being stuck.
	if not unit.door_job.is_empty():
		_stuck_time = 0.0
		return false
	if unit.get_real_velocity().length() < STUCK_SPEED:
		_stuck_time += delta
	else:
		_stuck_time = 0.0
	var to_target := _target - unit.global_position
	to_target.y = 0.0
	if _stuck_time > STUCK_NEAR_TIME and to_target.length() < CLOSE_ENOUGH:
		return true
	if _stuck_time > STUCK_REPATH_TIME:
		if _repaths >= MAX_REPATHS:
			return true
		_repaths += 1
		_stuck_time = 0.0
		# Step back from whatever we're caught on, then path again.
		unit.go_to(unit.global_position - unit.facing() * 0.3)
		unit.go_to.call_deferred(_target)
	return false
