class_name EngageAction
extends AIAction
## Turn to the target and shoot. Only scores once the unit has had time to
## react (see Perception.best_target).
##
## - **On the move:** a unit with somewhere to be (an entry point of
##   domination, a stack slot, an order) keeps going while it fires, slowed
##   to a shooting glide so the shots land. Never freeze in a doorway.
## - **Standing:** one with nowhere to be stands its ground.
## - **Muzzle discipline:** if a squadmate is in the line of fire, a standing
##   shooter side-steps to get a clear line instead of shooting past them.
## - **Active threat:** an unordered unit out of its weapon's range closes the
##   distance instead of trading long shots (push, don't wait).

## Walking pace while closing in: slower than a sprint, so shots still land.
const CLOSE_IN_SPEED := 0.6
## Close in until the target is this fraction of the weapon's range away.
const CLOSE_IN_RANGE := 0.8
## Pace while firing on the way to an ordered spot.
const GLIDE_SPEED := 0.45
## Blocked by a squadmate this long before stepping aside.
const BLOCKED_TIME := 0.25
const SIDESTEP := 0.9

var _closing := false
var _close_point := Vector3.INF
var _goal := Vector3.INF
var _blocked_for := 0.0
var _sidestepping := false


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Engage"


func score() -> float:
	return 0.9 if unit.perception.best_target() else 0.0


func enter() -> void:
	_closing = false
	_sidestepping = false
	_blocked_for = 0.0
	_goal = Vector3.INF
	label = "Engage"
	_update_goal()
	if _goal == Vector3.INF:
		unit.stop()


func tick(delta: float) -> void:
	var target := unit.perception.best_target()
	if target == null:
		return
	_update_goal()
	_update_closing(target)
	unit.look_at_point(target.global_position)
	unit.weapon.try_fire(target, delta)
	_update_sidestep(target, delta)


func exit() -> void:
	unit.tempo_override = 0.0
	if _closing or _goal != Vector3.INF or _sidestepping:
		unit.stop()
	_closing = false
	_sidestepping = false
	unit.clear_look()


## Where the unit was going before the shooting started: keep going.
func _update_goal() -> void:
	var goal := Vector3.INF
	if not unit.cqb_task.is_empty():
		goal = unit.cqb_task.point
	elif unit.has_order:
		goal = unit.order_position
	if goal == _goal:
		return
	_goal = goal
	if _goal == Vector3.INF:
		return
	_sidestepping = false
	label = "Engage on the move"
	unit.tempo_override = GLIDE_SPEED
	unit.go_to(_goal)


func _update_sidestep(target: Unit, delta: float) -> void:
	if _goal != Vector3.INF or _closing:
		return
	if _sidestepping:
		if unit.has_arrived():
			_sidestepping = false
		return
	_blocked_for = _blocked_for + delta if unit.weapon.line_blocked else 0.0
	if _blocked_for < BLOCKED_TIME:
		return
	var friend := unit.weapon.friend_in_line(target.global_position)
	if friend == null:
		return
	# Step to the side of the line the friend isn't on.
	var to_target := target.global_position - unit.global_position
	to_target.y = 0.0
	var side := to_target.normalized().cross(Vector3.UP)
	if side.dot(friend.global_position - unit.global_position) > 0.0:
		side = -side
	var map := unit.get_world_3d().navigation_map
	var point := NavigationServer3D.map_get_closest_point(map, unit.global_position + side * SIDESTEP)
	_blocked_for = 0.0
	_sidestepping = true
	label = "Clear line"
	unit.go_to(point)


func _update_closing(target: Unit) -> void:
	if _goal != Vector3.INF or not Posture.settings(unit.posture).move_to_contact or unit.weapon.weapon == null:
		return
	var too_far := unit.global_position.distance_to(target.global_position) > unit.weapon.weapon.effective_range * CLOSE_IN_RANGE
	if too_far:
		if not _closing:
			_closing = true
			_sidestepping = false
			_close_point = Vector3.INF
			label = "Close in"
			unit.tempo_override = CLOSE_IN_SPEED
		# Re-plan only when the target has moved, not every frame.
		if _close_point.distance_to(target.global_position) > 1.0:
			_close_point = target.global_position
			unit.go_to(_close_point)
	elif _closing:
		_closing = false
		label = "Engage"
		unit.tempo_override = 0.0
		unit.stop()
