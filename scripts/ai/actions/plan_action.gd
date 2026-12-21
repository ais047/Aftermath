class_name PlanAction
extends AIAction
## Carries out the Mind's plans that no other action covers: holding here, falling
## back, standing over a teammate, waiting for one, and lying in wait. They come
## before orders and entries. Shooting whoever is in sight still comes first,
## except when falling back or getting into cover, which shoot on the move.

const SCORE := 0.75
const MOVING_SCORE := 0.95
const COVER_RADIUS := 3.5
const BACK_RADIUS := 6.0
const BACK_DISTANCE := 5.0
const MATE_RANGE := 20.0
## How far out from a teammate on the floor to stand.
const GUARD_DISTANCE := 1.1
const PACE := 1.2
const BACK_PACE := 0.8

const MOVES_SHOOTING := [Mind.Plan.FALL_BACK, Mind.Plan.HOLD_GROUND]
const PLANS := [Mind.Plan.HOLD_GROUND, Mind.Plan.FALL_BACK, Mind.Plan.COVER_MATE, Mind.Plan.WAIT_FOR_MATE, Mind.Plan.AMBUSH]

var _plan := Mind.Plan.CARRY_ON
var _threat := Vector3.INF
var _low := false
var _knelt := false


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Plan"


func score() -> float:
	var plan: Mind.Plan = unit.brain.mind.plan
	if not plan in PLANS or not unit.is_threat():
		return 0.0
	return MOVING_SCORE if plan in MOVES_SHOOTING else SCORE


func enter() -> void:
	_begin()


func tick(delta: float) -> void:
	if unit.brain.mind.plan != _plan:
		_begin()
	if unit.has_arrived():
		unit.stop()
		if _low and not unit.crouching:
			unit.crouching = true
			_knelt = true
	if _plan in MOVES_SHOOTING:
		var target := unit.perception.best_target()
		if target:
			unit.look_at_point(target.global_position)
			unit.weapon.try_fire(target, delta)
			return
	if _plan == Mind.Plan.WAIT_FOR_MATE or _threat == Vector3.INF:
		unit.watch_threats()
	else:
		unit.look_at_point(_threat)


func exit() -> void:
	_stand()
	let_go()


func _begin() -> void:
	_stand()
	var mind := unit.brain.mind
	_plan = mind.plan
	_threat = _where_from()
	_low = false
	unit.stop()
	unit.tempo_override = PACE
	match _plan:
		Mind.Plan.HOLD_GROUND:
			label = "Hold here"
			_take_cover(COVER_RADIUS)
			_say("Taking fire! Holding here!")
		Mind.Plan.AMBUSH:
			label = "Lie in wait"
			var spot := Ambush.spot(unit, _threat)
			if spot.is_empty():
				_take_cover(COVER_RADIUS)
			else:
				_threat = spot.watch
				_low = spot.low
				unit.go_to(spot.point)
		Mind.Plan.WAIT_FOR_MATE:
			label = "Wait for backup"
			_say("I'm not going in there alone!")
		Mind.Plan.COVER_MATE:
			label = "Cover %s" % mind.mate.data.callsign
			_low = true
			var side := _threat - mind.mate.global_position if _threat != Vector3.INF else unit.global_position - mind.mate.global_position
			side.y = 0.0
			unit.go_to(_on_floor(mind.mate.global_position + side.normalized() * GUARD_DISTANCE))
			_say("%s's down! I've got you!" % mind.mate.data.callsign)
		Mind.Plan.FALL_BACK:
			label = "Fall back"
			unit.tempo_override = BACK_PACE
			_fall_back()
			_say("I'm pulling back! Cover me!")


func _fall_back() -> void:
	if _take_cover(BACK_RADIUS):
		return
	# To a teammate, unless that's towards them.
	var best: Unit = null
	var nearest := MATE_RANGE
	for other in unit.teammates():
		if not other.is_threat() or other.is_down():
			continue
		var distance := unit.global_position.distance_to(other.global_position)
		if distance < nearest and (_threat == Vector3.INF or other.global_position.distance_to(_threat) > unit.global_position.distance_to(_threat)):
			best = other
			nearest = distance
	if best:
		unit.go_to(_on_floor(best.global_position))
		return
	var away := unit.global_position - _threat if _threat != Vector3.INF else -unit.facing()
	away.y = 0.0
	unit.go_to(_on_floor(unit.global_position + away.normalized() * BACK_DISTANCE))


func _take_cover(radius: float) -> bool:
	if _threat == Vector3.INF:
		return false
	var spot := Cover.find(unit, [_threat + Vector3.UP * Unit.EYE_HEIGHT] as Array[Vector3], radius)
	if spot.is_empty():
		return false
	_low = spot.low
	unit.go_to(spot.point)
	return true


## Where the danger is: whoever is in sight, the last one known, or where the
## last shot came from. On the floor, or INF.
func _where_from() -> Vector3:
	var seen := unit.perception.nearest_visible_enemy()
	if seen:
		return seen.global_position
	var contact := unit.perception.latest_unseen_contact()
	if contact and contact.unit.is_threat():
		return contact.last_position
	var source := unit.nerve.source
	return Vector3(source.x, unit.global_position.y, source.z) if source != Vector3.INF else Vector3.INF


func _on_floor(point: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(unit.get_world_3d().navigation_map, point)


func _stand() -> void:
	if _knelt:
		_knelt = false
		unit.crouching = false


func _say(text: String) -> void:
	if unit.team == Unit.Team.OPERATORS:
		unit.shout(text, SpeechLayer.Priority.DANGER, 2.0)
