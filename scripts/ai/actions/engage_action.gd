class_name EngageAction
extends AIAction
## Turn to the target and shoot. Starts as soon as an enemy registers
## (Perception.noticed) and fires once the unit has had time to react
## (Perception.best_target). If he ducks out of sight the gun stays on the spot
## for a moment before the unit carries on.
##
## - **On the move:** a unit pushing through a doorway to its point of
##   domination keeps going while it fires, slowed to a shooting glide:
##   never freeze in the fatal funnel. Anyone else who is in an open doorway into
##   an unchecked room glides out of it too: on to his task's point, or a step
##   out on the enemy's side (through the door, not back behind the wall, where
##   he'd lose the fight he's in), or his own side if there's no enemy to see.
## - **Standing:** anyone else stops and takes aimed shots (moving costs
##   accuracy; see WeaponHandler.hit_chance), then carries on.
## - **Muzzle discipline:** if a squadmate is in the line of fire, a standing
##   shooter steps to whichever side gives a clear line.
## - **Enough guns on him:** trained people leave an enemy to the two or three
##   already shooting and keep their own angle (_keeps_his_angle).
## - **Hopeless shot:** too far or too shaky to hit: move closer instead of
##   standing there.
## - **Active threat, or a rush:** a unit out of its weapon's range keeps
##   pushing (toward its order, or the target if it has none) instead of
##   stopping to trade long shots.

const SCORE := Scores.ENGAGE
## Nobody leaves an enemy to the others who is this close (m) or aiming this
## near him (degrees), or for an angle less than this far (degrees) from him.
const TOO_CLOSE := 2.5
const AIMED_AT_US := 12.0
const ANOTHER_WAY := 40.0
## Walking pace while closing in: slower than a sprint, so shots still land.
const CLOSE_IN_SPEED := 0.6
## Close in until the target is this fraction of the weapon's range away.
const CLOSE_IN_RANGE := 0.8
## Pace while firing on the way through a doorway.
const GLIDE_SPEED := 0.45
## Blocked by a squadmate this long before stepping aside.
const BLOCKED_TIME := 0.25
const SIDESTEPS := [0.9, -0.9, 1.6, -1.6]
## Keep the gun on where he was for this long (s) after losing sight of him.
const LINGER := 0.6
## Keeping the rounds going in: a target who drops out of sight while being shot at
## gets this long (s) more fire at where he went, if he was fired at this recently.
## Hostiles keep spraying at where he went for longer (PRESS_HOSTILE); operators put
## a pair or two through the cover and get on with it.
const PRESS := 0.9
const PRESS_HOSTILE := 1.6
const PRESS_AFTER := 0.4
## A shot this long (s) hopeless: close in.
const HOPELESS_TIME := 0.6
## Nearer than this (m) to the wall of a doorway into an unchecked room is in its funnel;
## stepping out of it goes FUNNEL_BACK m to one side of the wall.
const FUNNEL := 1.0
const FUNNEL_BACK := 1.2

var _closing := false
var _close_point := Vector3.INF
var _goal := Vector3.INF
var _blocked_for := 0.0
var _sidestepping := false
var _hopeless_for := 0.0
var _last_target: Unit
var _lost_at := -1000.0


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Engage"


func score() -> float:
	# A fugitive only shoots once he has decided to fight.
	if not unit.is_threat():
		return 0.0
	# Out of ammo: nothing to fight with (TakeCover gets him out of sight).
	if unit.weapon.weapon and unit.weapon.is_dry():
		return 0.0
	if unit.perception.noticed():
		return 0.0 if _keeps_his_angle() else SCORE
	return SCORE if unit.brain.current == self and _is_lingering() else 0.0


## Enough of the others are shooting at everyone he can see, nobody is after him
## and there's another way they could be hit: he keeps the gun on that. They
## think one at a time, so the spare ones drop out and the rest stay on.
func _keeps_his_angle() -> bool:
	if unit.team != Unit.Team.OPERATORS or not unit.is_trained() \
			or unit.is_under_fire() or unit.posture == Posture.Kind.ACTIVE_THREAT or unit.cqb_task.get("kind", "") == "enter":
		return false
	var angle := unit.perception.angle_point
	if angle == Vector3.INF:
		return false
	for contact: Perception.Contact in unit.perception.contacts.values():
		if not contact.visible or not contact.unit.is_threat():
			continue
		var to := contact.unit.global_position - unit.global_position
		if to.length() < TOO_CLOSE or contact.unit.is_facing(unit.global_position, AIMED_AT_US) \
				or rad_to_deg(Flat.of(to).angle_to(Flat.of(angle - unit.global_position))) < ANOTHER_WAY \
				or not unit.perception.leaves_to_others(contact.unit, contact.last_position):
			return false
	return true


func enter() -> void:
	_closing = false
	_sidestepping = false
	_blocked_for = 0.0
	_hopeless_for = 0.0
	_last_target = null
	_goal = Vector3.INF
	label = "Engage"
	_update_goal()
	if _goal == Vector3.INF:
		unit.stop()


func tick(delta: float) -> void:
	var target := unit.perception.best_target()
	_update_goal()
	if target == null:
		var seen := unit.perception.noticed()
		if seen:
			# Still sinking in: bring the gun round.
			unit.look_at_point(seen.global_position)
		elif _is_lingering() and unit.perception.contacts.has(_last_target):
			var gone: Vector3 = unit.perception.contacts[_last_target].last_position
			unit.look_at_point(gone)
			# He ducked while we were on him: keep putting rounds where he went.
			if unit.time - _lost_at < _press() and unit.time - unit.weapon.last_shot_at < PRESS_AFTER + (unit.time - _lost_at) \
					and not _last_target.is_down():
				unit.weapon.fire_blind(gone + Vector3.UP * 1.1)
		return
	_last_target = target
	_lost_at = unit.time
	_hopeless_for = _hopeless_for + delta if unit.weapon.weapon and unit.weapon.is_hopeless(target) else 0.0
	_update_closing(target)
	unit.look_at_point(target.global_position)
	unit.weapon.try_fire(target, delta)
	_update_sidestep(target, delta)


func _is_lingering() -> bool:
	return is_instance_valid(_last_target) and _last_target.is_threat() and unit.time - _lost_at < maxf(LINGER, _press())


## How long (s) he keeps firing at where a target he was shooting went.
func _press() -> float:
	return PRESS if unit.team == Unit.Team.OPERATORS else PRESS_HOSTILE


func exit() -> void:
	unit.tempo_override = 0.0
	if _closing or _goal != Vector3.INF or _sidestepping:
		unit.stop()
	_closing = false
	_sidestepping = false
	unit.clear_look()


## Pushing through a doorway when the shooting started: keep going.
func _update_goal() -> void:
	var goal := Vector3.INF
	if unit.cqb_task.get("kind", "") in ["enter", "withdraw"]:
		goal = unit.cqb_task.point
	elif unit.team == Unit.Team.OPERATORS:
		goal = _out_of_funnel()
	if goal == _goal:
		return
	_goal = goal
	if _goal == Vector3.INF:
		unit.stop()
		unit.tempo_override = 0.0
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
	# The side the friend isn't on first, then the other, then further out.
	var to_target := target.global_position - unit.global_position
	to_target.y = 0.0
	var side := to_target.normalized().cross(Vector3.UP)
	if side.dot(friend.global_position - unit.global_position) > 0.0:
		side = -side
	_blocked_for = 0.0
	var eye := unit.eye_position() - unit.global_position
	for step: float in SIDESTEPS:
		var wanted := unit.global_position + side * step
		var point := Nav.floor_at(unit, wanted)
		if point == Vector3.INF or unit.weapon.friend_in_line(target.global_position, point) \
				or not unit.perception.has_line_of_sight(point + eye, target.eye_position()):
			continue
		_sidestepping = true
		label = "Clear line"
		unit.go_to(point)
		return


func _update_closing(target: Unit) -> void:
	if _goal != Vector3.INF or unit.weapon.weapon == null:
		return
	var hopeless := _hopeless_for > HOPELESS_TIME and not unit.orders_only and not unit.crouching
	if not Posture.settings(unit.posture).move_to_contact and not hopeless and not _closing:
		return
	var too_far := hopeless or unit.global_position.distance_to(target.global_position) > unit.weapon.weapon.effective_range * CLOSE_IN_RANGE
	if too_far:
		if not _closing:
			_closing = true
			_sidestepping = false
			_close_point = Vector3.INF
			label = "Close in"
			unit.tempo_override = CLOSE_IN_SPEED
		# Re-plan only when the target has moved, not every frame.
		var toward := unit.order_position if unit.has_order else target.global_position
		if _close_point.distance_to(toward) > 1.0:
			_close_point = toward
			unit.go_to(_close_point)
	elif _closing:
		_closing = false
		label = "Engage"
		unit.tempo_override = 0.0
		unit.stop()


## Where to go to get out of the doorway he's standing in, or INF if he's in none.
func _out_of_funnel() -> Vector3:
	var clearance := ClearanceMap.of(unit)
	if clearance == null:
		return Vector3.INF
	for door: Doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
		if not door.in_funnel(unit.global_position, FUNNEL) or not door.leads_unchecked(clearance):
			continue
		var to := Flat.of(unit.global_position - door.global_position)
		var point: Vector3 = unit.cqb_task.get("point", Vector3.INF)
		if point != Vector3.INF and not door.in_funnel(point, FUNNEL + 0.3):
			return point
		var normal := Flat.of(door.normal()).normalized()
		var threat := unit.perception.best_target()
		if threat == null:
			threat = unit.perception.noticed()
		var toward := Flat.of(threat.global_position - door.global_position) if threat else to
		var side := normal if toward.dot(normal) >= 0.0 else -normal
		return Nav.closest(unit, door.global_position + side * FUNNEL_BACK)
	return Vector3.INF
