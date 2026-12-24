class_name CuffHeldAction
extends AIAction
## Cuffing the man a teammate has hold of (GrappleAction): while he's tying up
## the man's gun, dragging him or has him on the floor, a trained operator close
## by goes hands-on and cuffs him there and then, instead of shooting into the
## clinch or waiting for him to give up. One cuffer per man (the "cuffer" meta);
## never with another armed man in sight, nor once the grappler is cuffing him
## himself. Grappling decides how quick; a man being held still fights the cuffs
## a little, so it's slower on one still on his feet.

const SCORE := Scores.CUFF_HELD
## A held man this close (m) to him; once he's going, this far still counts.
const RANGE := 5.0
const KEEP_RANGE := 7.0
## Within this (m) of him to get the cuffs on.
const REACH := 1.0
## Seconds it takes, worst to best Grappling; ×STANDING while he's still upright.
const TIME_LOW := 2.2
const TIME_HIGH := 0.9
const STANDING := 1.3

var _target: Unit
var _cuffing := 0.0


func _init(p_unit: Unit) -> void:
	super(p_unit)
	needs = Needs.WALK
	label = "Cuff him"


func score() -> float:
	if unit.team != Unit.Team.OPERATORS or not unit.is_trained() or unit.holding or unit.is_held():
		return 0.0
	var keep := unit.brain.current == self and _can_cuff(_target, KEEP_RANGE)
	if not keep and _pick() == null:
		return 0.0
	return 0.0 if _another_gun() else SCORE


func enter() -> void:
	_cuffing = 0.0
	if not (_target and _can_cuff(_target, KEEP_RANGE)):
		_target = _pick()
	if _target:
		_target.set_meta(&"cuffer", unit)


func tick(delta: float) -> void:
	if not _can_cuff(_target, KEEP_RANGE):
		unit.brain.think_now()
		return
	var holder := _target.held_by
	if Flat.distance(unit.global_position, _target.global_position) > REACH:
		label = "Cuff him"
		_cuffing = 0.0
		# To the man's side away from the grappler, where the hands are free.
		var away := Flat.of(_target.global_position - holder.global_position)
		var side := away.normalized() * 0.7 if away.length() > 0.05 else Vector3.ZERO
		var spot := Nav.floor_at(unit, _target.global_position + side)
		unit.go_to(spot if spot != Vector3.INF else _target.global_position)
		unit.look_at_point(_target.global_position)
		return
	unit.stop()
	unit.look_at_point(_target.global_position)
	if _cuffing == 0.0:
		unit.shout("Hands behind your back!", SpeechLayer.Priority.COMMAND)
	label = "Cuffing him"
	_cuffing += delta
	var time := lerpf(TIME_LOW, TIME_HIGH, unit.data.grappling / 100.0) * (1.0 if _target.pinned else STANDING)
	unit.model.work_at(_target.model.wrists(), UnitModel.Work.CUFF)
	if _cuffing < time:
		return
	_target.weapon.disarm()
	_target.set_custody(Unit.Custody.IN_CUSTODY)
	unit.call_out([Callouts.Call.CUFFED])
	Sfx.play(unit, &"cuffs")
	_cuffing = 0.0
	# The grappler lets go now he's cuffed (GrappleAction.tick).
	holder.brain.think_now()
	unit.brain.think_now()


func exit() -> void:
	if is_instance_valid(_target) and _target.has_meta(&"cuffer") and _target.get_meta(&"cuffer") == unit:
		_target.remove_meta(&"cuffer")
	_cuffing = 0.0
	unit.clear_look()


func ties_up() -> bool:
	return _cuffing > 0.0


## Held by one of ours in a grapple (not yet being cuffed by him), still in
## play, within `reach`, and nobody else is cuffing him.
func _can_cuff(enemy: Unit, reach: float) -> bool:
	if enemy == null or not is_instance_valid(enemy) or not enemy.in_play() or not enemy.is_held():
		return false
	var holder := enemy.held_by
	if holder == unit or unit.is_enemy(holder) or not holder.brain.current is GrappleAction \
			or (holder.brain.current as GrappleAction).step == GrappleAction.Step.CUFF:
		return false
	var cuffer: Variant = enemy.get_meta(&"cuffer") if enemy.has_meta(&"cuffer") else null
	if cuffer != null and cuffer != unit and is_instance_valid(cuffer) and not (cuffer as Unit).is_dead:
		return false
	return Flat.distance(unit.global_position, enemy.global_position) <= reach


func _pick() -> Unit:
	var best: Unit = null
	var nearest := RANGE
	for mate in unit.teammates():
		var enemy := mate.holding
		if enemy == null or not _can_cuff(enemy, RANGE):
			continue
		var distance := Flat.distance(unit.global_position, enemy.global_position)
		if distance <= nearest:
			nearest = distance
			best = enemy
	return best


## Another armed man still fighting in sight: that's who needs his gun.
func _another_gun() -> bool:
	for contact: Perception.Contact in unit.perception.contacts.values():
		var other := contact.unit
		if not contact.visible or not is_instance_valid(other) or other.is_dead or other == _target or other.is_held():
			continue
		if other.is_threat() and other.weapon.weapon != null and not other.is_down() and not other.is_captive():
			return true
	return false
