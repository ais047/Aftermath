class_name ApprehendAction
extends AIAction
## Bringing a fugitive in (FugitiveAction). The two operators nearest to a
## fugitive they know about take this on; the rest keep their orders.
##
## - **Surrendered:** the nearest walks up and cuffs him (Grappling makes
##   it quicker); the second covers from a couple of metres off, round the
##   side, so they aren't in each other's way. If there's a door nobody else is
##   watching, his gun goes there.
##   Given up in a doorway into a room nobody has checked (the fatal funnel), he's
##   called out first: he walks CALL_BACK m out to the cuffer's side.
## - **Running:** both chase, faster than a walk, to where he is or was last
##   seen. In reach, they try a tackle: Grappling and Strength, his against
##   theirs, decide whether it lands. A miss costs a stumble and gives him a second wind.
##   With no teammate close by to help hold him, a tackle is far less likely
##   to stick: solo arrests are hit or miss. A tackled fugitive gives up.
##   Mobility gets them into reach; Cardio keeps them there.
## - **Down and still armed** (shot, on the floor, while nothing else is going
##   on: WeaponHandler.lethal_on_downed): rather than shoot him, the nearest
##   walks up with his gun on him and kicks the gun away (KICK_TIME), and he gives
##   up; then cuffs as above, the second covering. No waiting for the room to be
##   cleared: he'll be back up in a few seconds. If he gets up first, armed, it's
##   a fight again.

const SCORE := 0.8
const CHASERS := 2
const CUFF_REACH := 1.1
const CUFF_TIME_LOW := 3.5
const CUFF_TIME_HIGH := 1.5
const COVER_DISTANCE := 2.5
## The one covering stands this far round (degrees) from the one doing the cuffing.
const COVER_SIDE := 80.0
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
## Nor while the team is still clearing the room he's in, for this long (s) at
## most: deal with the threat, then secure him. Taking a new room doesn't put it
## off (the team would chain entries and leave him on his knees).
const ROOM_FIRST := 8.0
## Given up nearer than this (m) to a doorway into an unchecked room: he's called
## out CALL_BACK m to our side first, for CALL_LIMIT s at most.
const FUNNEL := 1.0
const CALL_BACK := 2.0
const CALL_LIMIT := 6.0
## Kicking a downed man's gun away takes this long (s).
const KICK_TIME := 0.6

var _target: Unit
var _cuffing := 0.0
var _blocked_for := 0.0
var _stumble_until := -1000.0
var _repath := 0.0
var _role_timer := 0.0
var _cuffer := false
var _chasing_for := 0.0
var _cover_spot := Vector3.INF
## When he was told to walk out of the doorway, and whom.
var _called_at := -INF
var _called: Unit
var _kicking := 0.0


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Pursue"


func score() -> float:
	if unit.wounds.is_grounded():
		return 0.0
	return SCORE if _find_target() else 0.0


func enter() -> void:
	_cuffing = 0.0
	_blocked_for = 0.0
	_repath = 0.0
	_role_timer = 0.0
	_chasing_for = 0.0
	_cover_spot = Vector3.INF


func tick(delta: float) -> void:
	_target = _find_target()
	if _target == null:
		return
	if _target.custody == Unit.Custody.SURRENDERED or _target.is_down():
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
		# Cover the one doing the cuffing; one still armed gets the gun on him.
		label = "Cover suspect"
		if _target.custody == Unit.Custody.SURRENDERED:
			_watch_door()
		if _cover_spot == Vector3.INF or Flat.distance(_cover_spot, _target.global_position) > COVER_DISTANCE + 1.0:
			_cover_spot = _pick_cover_spot()
		if distance > COVER_DISTANCE + 3.0 or Flat.distance(unit.global_position, _cover_spot) > 0.4 and not unit.has_arrived():
			_move_to(_cover_spot, delta)
		else:
			unit.stop()
		return
	if not _target.is_down() and _call_out():
		return
	# He may be tucked behind furniture, off the floor we can walk: get as
	# close as the floor allows.
	var spot := _target.floor_beside()
	var off_floor := Vector2(spot.x - _target.global_position.x, spot.z - _target.global_position.z).length()
	var still := unit.get_real_velocity().length() < 0.2
	_blocked_for = _blocked_for + delta if still and distance < REACH_ROUND_DISTANCE else 0.0
	var in_reach := distance <= CUFF_REACH + off_floor \
		and unit.perception.has_line_of_sight(unit.eye_position(), _target.eye_position())
	var armed := _target.custody != Unit.Custody.SURRENDERED
	if not in_reach and _blocked_for < REACH_ROUND_TIME:
		label = "Secure him" if armed else "Arrest"
		_kicking = 0.0
		if distance > COVER_DISTANCE:
			_watch_door()
		_cuffing = 0.0
		_move_to(spot, delta)
		return
	unit.stop()
	if armed:
		# On the floor with his gun still by him: kick it away first.
		label = "Kicking the gun away"
		_kicking += delta
		if _kicking >= KICK_TIME:
			_kicking = 0.0
			_target.weapon.disarm()
			_target.set_custody(Unit.Custody.SURRENDERED)
			Sfx.play(unit, &"hit_wall", _target.global_position)
			unit.shout("Gun's clear! Don't move!", SpeechLayer.Priority.COMMAND)
		return
	if _cuffing == 0.0:
		unit.shout("You're under arrest. Don't move.", SpeechLayer.Priority.CHATTER)
	label = "Cuffing"
	_cuffing += delta
	if _cuffing >= lerpf(CUFF_TIME_LOW, CUFF_TIME_HIGH, unit.data.grappling / 100.0):
		_target.set_custody(Unit.Custody.IN_CUSTODY)
		unit.call_out([Callouts.Call.CUFFED])
		Sfx.play(unit, &"cuffs")
		_cuffing = 0.0


## Hands free and the suspect no trouble: he can watch something else meanwhile.
func can_look_away() -> bool:
	return is_instance_valid(_target) and _target.custody == Unit.Custody.SURRENDERED and not _target.is_down() \
			and label in ["Cover suspect", "Arrest"]


func _watch_door() -> void:
	if unit.perception.duty_point != Vector3.INF:
		unit.look_at_point(unit.perception.duty_point)


## Off to one side of whoever is doing the cuffing, with a line to the suspect and
## out of the doorways. Failing that, straight up to him.
func _pick_cover_spot() -> Vector3:
	var nav := unit.get_world_3d().navigation_map
	var at := _target.global_position
	var from := unit.global_position
	for mate in unit.teammates():
		var action := mate.brain.current as ApprehendAction
		if action and action._target == _target and action._cuffer:
			from = mate.global_position
	var way := (from - at) * Vector3(1, 0, 1)
	if way.length_squared() < 0.01:
		way = Vector3.FORWARD
	var best := at
	var shortest := INF
	for turn: float in [COVER_SIDE, -COVER_SIDE, COVER_SIDE * 0.6, -COVER_SIDE * 0.6, COVER_SIDE * 1.5, -COVER_SIDE * 1.5]:
		for range_: float in [COVER_DISTANCE, COVER_DISTANCE * 0.7]:
			var wanted := at + way.normalized().rotated(Vector3.UP, deg_to_rad(turn)) * range_
			var point := NavigationServer3D.map_get_closest_point(nav, wanted)
			if Flat.distance(point, wanted) > 0.5 or unit.room_at(point) != unit.room_at(at) \
					or not unit.perception.has_line_of_sight(point + Vector3.UP * Unit.EYE_HEIGHT, _target.eye_position()) \
					or unit.get_tree().get_nodes_in_group(&"doorways").any(func(door: Doorway) -> bool:
						return Flat.distance(door.global_position, point) < AngleWatch.DOOR_CLEAR):
				continue
			var walk := _walk(unit, point)
			if walk < shortest:
				shortest = walk
				best = point
	return best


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
		or other.custody == Unit.Custody.FLEEING \
		or (unit.team == Unit.Team.OPERATORS and other.team == Unit.Team.HOSTILES and other.is_down() and other.is_threat()
			and not unit.weapon.lethal_on_downed()))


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
		# Only those who know he's there and can go: someone nearer who never
		# saw him, or is stunned or down, doesn't take it off this one.
		if not other.perception.contacts.has(fugitive) or other.is_stunned() or other.is_down() or other.wounds.is_grounded():
			continue
		if other.global_position.distance_squared_to(fugitive.global_position) < mine:
			closer += 1
	return closer


## Someone who has given up can wait on his knees a moment: a man still going
## through a door to his spot finishes that, and nobody puts his gun away while
## the room the suspect is in is still being cleared (ROOM_FIRST at most). Then
## he gets secured before the team moves on.
func _room_first(other: Unit) -> bool:
	if other.custody != Unit.Custody.SURRENDERED or other.is_down():
		return false
	var task := unit.cqb_task
	if task.get("kind", "") == "enter" and not task.has("checked"):
		return true
	var cqb := unit.get_tree().get_first_node_in_group(&"cqb_coordinator") as CqbCoordinator
	return cqb != null and cqb.is_clearing_room_of(other, ROOM_FIRST)


## Hands stay on the gun while anyone else is still fighting close by.
func _is_dangerous() -> bool:
	for contact: Perception.Contact in unit.perception.contacts.values():
		if unit.perception.counts(contact.unit) and unit.time - contact.last_seen < DANGER_TIME \
				and unit.global_position.distance_to(contact.last_position) < DANGER_RANGE:
			return true
	return false


## He gave up in a fatal funnel: tell him to walk out to us, and cover him while
## he does. False once he's out (or won't come).
func _call_out() -> bool:
	var door := _funnel_door(_target)
	if door == null:
		return false
	if _called != _target:
		_called = _target
		_called_at = unit.time
		var normal := Flat.of(door.normal()).normalized()
		var side := normal if Flat.of(unit.global_position - door.global_position).dot(normal) >= 0.0 else -normal
		var spot := NavigationServer3D.map_get_closest_point(unit.get_world_3d().navigation_map, door.global_position + side * CALL_BACK)
		unit.shout("Walk to me! Hands where I can see them!", SpeechLayer.Priority.COMMAND)
		_target.tempo_override = 0.5
		_target.go_to(spot)
	if unit.time - _called_at > CALL_LIMIT:
		return false
	unit.stop()
	label = "Calling him out"
	_cuffing = 0.0
	return true


## The open doorway into an unchecked room he's standing in, or null.
func _funnel_door(suspect: Unit) -> Doorway:
	var clearance := unit.get_tree().get_first_node_in_group(&"clearance_map") as ClearanceMap
	if clearance == null:
		return null
	for door: Doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
		if door.in_funnel(suspect.global_position, FUNNEL) and door.leads_unchecked(clearance):
			return door
	return null
