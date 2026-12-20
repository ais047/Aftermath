class_name ApprehendAction
extends AIAction
## Bringing a fugitive in (FugitiveAction). The two operators nearest to a
## fugitive they know about take this on; the rest keep their orders.
##
## - **Surrendered:** the nearest walks up and cuffs him (Grappling makes
##   it quicker); the second covers from a couple of metres off.
## - **Running:** both chase, faster than a walk, to where he is or was last
##   seen. In reach, they try a tackle: Grappling and Strength, his against
##   theirs, decide whether it lands. A miss costs a stumble and gives him a second wind.
##   With no teammate close by to help hold him, a tackle is far less likely
##   to stick: solo arrests are hit or miss. A tackled fugitive gives up.
##   Mobility gets them into reach; Cardio keeps them there.

const SCORE := 0.8
const CHASERS := 2
const CUFF_REACH := 1.1
const CUFF_TIME_LOW := 3.5
const CUFF_TIME_HIGH := 1.5
const COVER_DISTANCE := 2.5
## As close as the floor allows but something's in the way (he gave up behind
## a car): after this long, reach round it. Only from this near.
const REACH_ROUND_TIME := 2.0
const REACH_ROUND_DISTANCE := 3.0
const PURSUIT_SPEED := 1.25
## Pace this long into a chase, low to high Cardio.
const PURSUIT_FADE_TIME := 15.0
const PURSUIT_WINDED_LOW := 0.75
const PURSUIT_WINDED_HIGH := 1.2
const TACKLE_REACH := 1.3
const TACKLE_LOW := 0.35
const TACKLE_HIGH := 0.95
## Taken off the chance against a target with top Grappling.
const TACKLE_RESIST := 0.25
const STUMBLE_TIME := 0.9
## Nobody this close to help: he can wriggle out, and a miss costs more.
## Skill makes up for a good part of it (low to high takedown()).
const HELP_DISTANCE := 5.0
const ALONE_TACKLE_LOW := 0.0
const ALONE_TACKLE_HIGH := 0.7
const ALONE_STUMBLE_LOW := 3.5
const ALONE_STUMBLE_HIGH := 1.3
const REPATH := 0.25
const ROLE_INTERVAL := 0.3
## No cuffing while an armed enemy was about this recently (s), this near (m).
const DANGER_TIME := 4.0
const DANGER_RANGE := 12.0
## Nor while the team is still clearing the room he's in, or the one this unit
## is in, for this long (s) at most.
const ROOM_FIRST := 20.0

var _target: Unit
var _cuffing := 0.0
var _blocked_for := 0.0
var _stumble_until := -1000.0
var _repath := 0.0
var _role_timer := 0.0
var _cuffer := false
var _chasing_for := 0.0


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Pursue"


func score() -> float:
	return SCORE if _find_target() else 0.0


func enter() -> void:
	_cuffing = 0.0
	_blocked_for = 0.0
	_repath = 0.0
	_role_timer = 0.0
	_chasing_for = 0.0


func tick(delta: float) -> void:
	_target = _find_target()
	if _target == null:
		return
	if _target.custody == Unit.Custody.SURRENDERED:
		_tick_arrest(delta)
	else:
		_tick_pursuit(delta)


func exit() -> void:
	let_go()
	_cuffing = 0.0


func _tick_arrest(delta: float) -> void:
	unit.tempo_override = 0.0
	unit.look_at_point(_target.global_position)
	var distance := unit.global_position.distance_to(_target.global_position)
	if not _is_cuffer(delta):
		# Cover the one doing the cuffing.
		label = "Cover"
		if distance > COVER_DISTANCE + 0.5:
			_move_to(_target.global_position, delta)
		else:
			unit.stop()
		return
	# He may be tucked behind furniture, off the floor we can walk: get as
	# close as the floor allows.
	var spot := _target.floor_beside()
	var off_floor := Vector2(spot.x - _target.global_position.x, spot.z - _target.global_position.z).length()
	var still := unit.get_real_velocity().length() < 0.2
	_blocked_for = _blocked_for + delta if still and distance < REACH_ROUND_DISTANCE else 0.0
	var in_reach := distance <= CUFF_REACH + off_floor \
		and unit.perception.has_line_of_sight(unit.eye_position(), _target.eye_position())
	if not in_reach and _blocked_for < REACH_ROUND_TIME:
		label = "Arrest"
		_cuffing = 0.0
		_move_to(spot, delta)
		return
	unit.stop()
	if _cuffing == 0.0:
		unit.shout("You're under arrest. Don't move.", SpeechLayer.Priority.CHATTER)
	label = "Cuffing"
	_cuffing += delta
	if _cuffing >= lerpf(CUFF_TIME_LOW, CUFF_TIME_HIGH, unit.data.grappling / 100.0):
		_target.set_custody(Unit.Custody.IN_CUSTODY)
		unit.call_out([Callouts.Call.CUFFED])
		_cuffing = 0.0


func _tick_pursuit(delta: float) -> void:
	label = "Pursue"
	if unit.time < _stumble_until:
		label = "Stumbled"
		unit.stop()
		return
	_chasing_for += delta
	var winded := lerpf(PURSUIT_WINDED_LOW, PURSUIT_WINDED_HIGH, unit.data.cardio / 100.0)
	unit.tempo_override = lerpf(PURSUIT_SPEED, winded, minf(_chasing_for / PURSUIT_FADE_TIME, 1.0))
	var contact: Perception.Contact = unit.perception.contacts.get(_target)
	var visible := contact != null and contact.visible
	var goal := _target.global_position if visible else contact.last_position
	unit.look_at_point(goal)
	_move_to(goal, delta)
	var off_floor := 0.0
	if visible:
		var spot := _target.floor_beside()
		off_floor = Vector2(spot.x - goal.x, spot.z - goal.z).length()
	if visible and unit.global_position.distance_to(_target.global_position) <= TACKLE_REACH + off_floor:
		var chance := lerpf(TACKLE_LOW, TACKLE_HIGH, unit.data.takedown()) \
			- TACKLE_RESIST * _target.data.takedown()
		var alone := not _has_help()
		if alone:
			chance *= lerpf(ALONE_TACKLE_LOW, ALONE_TACKLE_HIGH, unit.data.takedown())
		if randf() < chance:
			unit.shout("Get down! Stop resisting!")
			_target.set_custody(Unit.Custody.SURRENDERED)
		else:
			_stumble_until = unit.time + (lerpf(ALONE_STUMBLE_LOW, ALONE_STUMBLE_HIGH, unit.data.takedown())
				if alone else STUMBLE_TIME)
			_target.broke_free.emit()
	elif not visible and unit.has_arrived() and contact.last_position.distance_to(unit.global_position) < 1.0:
		# Lost him: nothing more to go on until someone sees him again.
		unit.perception.forget(_target)


func _move_to(point: Vector3, delta: float) -> void:
	_repath -= delta
	if _repath <= 0.0 or unit.has_arrived():
		_repath = REPATH
		unit.go_to(point)


## The fugitive this operator should deal with: one it knows about who has
## surrendered or is running, if it is among the nearest CHASERS to him.
## Once on it, it stays on it.
func _find_target() -> Unit:
	if unit.is_stunned() or unit.is_down() or _is_dangerous():
		return null
	if unit.brain.current == self and _wanted(_target) and unit.perception.contacts.has(_target) and not _room_first(_target):
		return _target
	for contact: Perception.Contact in unit.perception.contacts.values():
		var other := contact.unit
		if _wanted(other) and _rank(other) < CHASERS and not _room_first(other):
			return other
	return null


func _wanted(other: Unit) -> bool:
	return is_instance_valid(other) and other.in_play() and (other.custody == Unit.Custody.SURRENDERED \
		or (other.hostile_role == Unit.HostileRole.FUGITIVE and other.custody == Unit.Custody.FLEEING))


func _has_help() -> bool:
	for other in unit.teammates():
		if other.global_position.distance_to(unit.global_position) <= HELP_DISTANCE:
			return true
	return false


## Of those on this arrest, the one with the shortest walk does the cuffing:
## straight-line distance picks people on the wrong side of a counter.
func _is_cuffer(delta: float) -> bool:
	_role_timer -= delta
	if _role_timer > 0.0:
		return _cuffer
	_role_timer = ROLE_INTERVAL
	var spot := _target.floor_beside()
	var mine := _walk(unit, spot)
	_cuffer = true
	for other in unit.teammates():
		var action := other.brain.current as ApprehendAction
		if action == null or action._target != _target:
			continue
		var theirs := _walk(other, spot)
		if theirs < mine or (theirs == mine and other.get_instance_id() < unit.get_instance_id()):
			_cuffer = false
	return _cuffer


func _walk(from: Unit, to: Vector3) -> float:
	return Flat.path_length(NavigationServer3D.map_get_path(unit.get_world_3d().navigation_map, from.global_position, to, true))


## How many other operators are closer to the fugitive than this one.
func _rank(fugitive: Unit) -> int:
	var mine := unit.global_position.distance_squared_to(fugitive.global_position)
	var closer := 0
	for other in unit.teammates():
		if other.global_position.distance_squared_to(fugitive.global_position) < mine:
			closer += 1
	return closer


## Someone who has given up can wait on his knees: the room gets cleared before
## anyone puts his gun away to cuff him.
func _room_first(other: Unit) -> bool:
	if other.custody != Unit.Custody.SURRENDERED:
		return false
	var cqb := unit.get_tree().get_first_node_in_group(&"cqb_coordinator") as CqbCoordinator
	return cqb != null and cqb.is_clearing(unit, other, ROOM_FIRST)


## Hands stay on the gun while anyone else is still fighting close by.
func _is_dangerous() -> bool:
	for contact: Perception.Contact in unit.perception.contacts.values():
		if is_instance_valid(contact.unit) and contact.unit.is_threat() and unit.time - contact.last_seen < DANGER_TIME \
				and unit.global_position.distance_to(contact.last_position) < DANGER_RANGE:
			return true
	return false
