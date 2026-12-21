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

## Limit detours to a single forward bound at a time.
const BOUND_RADIUS := 4.0
const BOUND_INTERVAL := 1.5
const CORNER_RANGE := 1.9
const CORNER_TIME := 0.42
## Holding a door from closer than this (m) is standing in its fatal funnel: he
## steps back HOLD_BACK and HOLD_ASIDE to one side and covers it on a diagonal.
const FUNNEL := 1.0
const HOLD_BACK := 1.4
const HOLD_ASIDE := 0.6

var _holding := false
var _detour := false
var _next_bound := 0.0
var _last_corner := Vector3.INF
var _slice_until := 0.0
var _across := Vector3.ZERO
var _target := Vector3.INF
var _stuck_time := 0.0
var _repaths := 0
## The door being held and the spot to hold it from (INF: where he stands).
var _held_door: Doorway
var _hold_at := Vector3.INF


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Move"


func score() -> float:
	return 0.5 if unit.has_order else 0.0


func enter() -> void:
	_holding = false
	_held_door = null
	_detour = false
	label = "Move"
	_target = unit.order_position
	_stuck_time = 0.0
	_repaths = 0
	unit.go_to(_target)


func tick(delta: float) -> void:
	if not unit.has_order:
		return
	if unit.order_position != _target:
		enter()
	var door := unit.fire_team.holding(unit) if unit.fire_team else null
	if door:
		_holding = true
		label = "Hold angle"
		if door != _held_door:
			_held_door = door
			_hold_at = _hold_spot(door)
			if _hold_at != Vector3.INF:
				unit.go_to(_hold_at)
		if _hold_at == Vector3.INF or Flat.distance(unit.global_position, _hold_at) < 0.3 or unit.has_arrived():
			unit.stop()
		unit.look_at_point(door.global_position)
		return
	_held_door = null
	if unit.fire_team and unit.fire_team.covering(unit) and _exposed():
		unit.stop()
		_holding = true
		label = "Cover team"
		_watch_sector()
		return
	if _holding or (_detour and (unit.has_arrived() or unit.time >= _next_bound)):
		_holding = false
		_detour = false
		unit.go_to(_target)
	_stay_protected()
	if not _detour and (unit.has_arrived() or _is_stuck(delta)):
		unit.complete_order()
		return
	if not _slice_corner():
		_watch_sector()


func _exposed() -> bool:
	if unit.is_under_fire() or unit.perception.has_threat:
		return true
	return unit.order_position.distance_to(unit.global_position) > BOUND_RADIUS and unit.room_at() == null


func _watch_sector() -> void:
	if unit.perception.angle_point != Vector3.INF or unit.perception.latest_unseen_contact():
		unit.watch_threats()
	elif unit.following and unit.is_trained() and not unit.order_facings.is_empty():
		unit.look_at_point(unit.global_position + unit.order_facings[0])
	else:
		unit.clear_look()


func _stay_protected() -> void:
	label = "Bound" if _detour else "Move"
	if unit.posture == Posture.Kind.ACTIVE_THREAT or not unit.is_trained():
		return
	if unit.time < _next_bound or not unit.is_under_fire() or unit.nerve.source == Vector3.INF:
		return
	_next_bound = unit.time + BOUND_INTERVAL
	var threats: Array[Vector3] = [unit.nerve.source]
	var spot := Cover.find(unit, threats, BOUND_RADIUS, _target)
	if not spot.is_empty():
		_detour = true
		unit.go_to(spot.point)


## Slow at a sharp nav path turn and sweep the new sector before rounding it.
func _slice_corner() -> bool:
	if unit.posture == Posture.Kind.ACTIVE_THREAT or not unit.is_trained():
		return false
	if unit.time < _slice_until:
		label = "Check corner"
		unit.look_at_point(_last_corner + _across)
		unit.tempo_override = 0.35
		return true
	unit.tempo_override = 0.0
	var path := unit.nav_agent.get_current_navigation_path()
	var i := unit.nav_agent.get_current_navigation_path_index()
	if i < 0 or i + 1 >= path.size() or unit.global_position.distance_to(path[i]) > CORNER_RANGE:
		return false
	var next := (path[i+1] - path[i]).normalized()
	if path[i].distance_to(_last_corner) > 1.0 and next.dot((path[i]-unit.global_position).normalized()) < 0.7:
		_last_corner = path[i]
		_across = next * CORNER_RANGE
		_slice_until = unit.time + CORNER_TIME * (0.5 if unit.posture == Posture.Kind.DYNAMIC else 1.0)
	return false


func exit() -> void:
	let_go()


func _is_stuck(delta: float) -> bool:
	# Standing at a door while it's opened, or while reloading, isn't being stuck.
	if not unit.door_job.is_empty() or unit.is_waiting_on_weapon():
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


## Where to hold this door from: INF if he's already clear of its funnel. Back
## from the doorway on his own side, and to whichever side he's on already.
func _hold_spot(door: Doorway) -> Vector3:
	if not door.in_funnel(unit.global_position, FUNNEL):
		return Vector3.INF
	var to := Flat.of(unit.global_position - door.global_position)
	var normal := Flat.of(door.normal()).normalized()
	var back := normal if to.dot(normal) >= 0.0 else -normal
	var aside := back.cross(Vector3.UP)
	if to.dot(aside) < 0.0:
		aside = -aside
	var map := unit.get_world_3d().navigation_map
	for offset: Vector3 in [back * HOLD_BACK + aside * HOLD_ASIDE, back * HOLD_BACK - aside * HOLD_ASIDE, back * HOLD_BACK]:
		var wanted := door.global_position + offset
		var spot := NavigationServer3D.map_get_closest_point(map, wanted)
		if Flat.distance(spot, wanted) < 0.3:
			return spot
	return Vector3.INF
