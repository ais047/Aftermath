class_name HostileMind
extends Mind
## What a hostile guard does about his situation. The same tree as an operator's
## with different goals: nobody gives him orders and he doesn't care about the
## mission, only about getting the better of whoever came in, or getting out of
## it alive. Giving up is always on the table once it goes badly.
##
##   panicking ............... give up / get in cover / run / shoot wildly
##   pinned down ............. fight back / get in cover
##   badly hurt, in a fight .. fight / fall back / give up
##   outgunned ............... fight / fall back / give up
##   rattled, in a fight ..... fight / get to cover shooting
##   knows it's a raid ....... go after them / lie in wait / slip away
##   heard something ......... go and look / lie in wait
##
## Active shooters only use the panic branch (they run) and fugitives have their
## own way of deciding (FugitiveAction). Role players never give up.

## This many more of them than of us in sight is hopeless.
const OUTGUNNED := 2
## This many of them coming in on him at once, before a shot's fired.
const SWAMPED := 3


func read() -> Dictionary:
	if unit.hostile_role == Unit.HostileRole.ACTIVE_SHOOTER:
		return _branch_of("panicking", 5, {Plan.RUN: 1.0}) if _is_broken() else super()
	var nerve := grit()
	if _is_broken():
		var options := {Plan.DUCK: 0.4 + judgment() * 0.2, Plan.RUN: 0.4, Plan.SPRAY: 0.35}
		_may_give_up(options, 0.62 - nerve * 0.3)
		return _branch_of("panicking", 5, options)
	if _is_pinned():
		return _branch_of("pinned down", 4, _pinned_options(nerve))
	var enemies := _enemies_in_sight()
	var mates := _mates_near()
	if enemies > 0 and not unit.is_armed():
		# Nothing in his hands: give up or run, or, with a gun tucked away and
		# the nerve for it, pull it (DrawAction).
		var options := {Plan.RUN: 0.3 + judgment() * 0.2 + (0.15 if mates == 0 else 0.0)}
		_may_give_up(options, 0.65 - nerve * 0.3)
		if unit.hidden_gun:
			options[Plan.FIGHT] = 0.1 + nerve * 0.55
		return _branch_of("unarmed, they're here", 3, options)
	if enemies > 0:
		var options := {Plan.FIGHT: 0.4 + nerve * 0.6, Plan.FALL_BACK: 0.4 + judgment() * 0.15}
		if _is_badly_hurt():
			_may_give_up(options, 0.6 - nerve * 0.4)
			return _branch_of("badly hurt, in a fight", 3, options)
		if _guns_on_me() >= SWAMPED and not unit.is_under_fire() and unit.time - unit.last_fired > 3.0:
			# Several of them on him at once, guns up and yelling: hands up now
			# or never.
			_may_give_up(options, 0.75 - nerve * 0.6)
			return _branch_of("swamped", 3, options)
		if enemies >= mates + 1 + OUTGUNNED:
			_may_give_up(options, 0.5 - nerve * 0.5)
			return _branch_of("outgunned", 3, options)
		if unit.nerve.stage == Nerve.Stage.RATTLED:
			return _branch_of("rattled, in a fight", 2, {Plan.FIGHT: 0.35 + nerve * 0.6, Plan.HOLD_GROUND: 0.5})
		return _branch_of("in a fight", 2, {Plan.FIGHT: 1.0})
	if unit.perception.latest_unseen_contact():
		if unit.raided:
			# Bold ones come looking; the clever ones set up on the door and let
			# the squad come to them.
			return _branch_of("knows it's a raid", 1, {
				Plan.HUNT: 0.3 + nerve * 0.4,
				Plan.AMBUSH: 0.3 + judgment() * 0.6,
				Plan.SLIP_AWAY: 0.2 + judgment() * 0.3 + (0.1 if mates == 0 else 0.0),
			})
		# A footstep, a door, a voice: most go and see what it was.
		return _branch_of("heard something", 1, {Plan.HUNT: 0.6, Plan.AMBUSH: 0.1 + judgment() * 0.3})
	return _branch_of("nothing going on", 0, {Plan.CARRY_ON: 1.0})


## Giving up takes a moment of calm: nobody puts his gun down with rounds
## coming at him in the open. He does it once he's behind something, or on the
## spot when a stack of them comes through the door on him before it's gone loud
## (SWAMPED or more in sight, nobody shooting yet).
func _may_give_up(options: Dictionary, value: float) -> void:
	# Just went back for his gun: he's not folding again straight away.
	if unit.training or unit.time - unit.rearmed_at < RearmAction.NO_GIVE_UP:
		return
	if unit.is_under_fire() and not _in_cover():
		return
	options[Plan.GIVE_UP] = value


## Of them in sight, how many have their guns on him.
func _guns_on_me() -> int:
	var count := 0
	for contact: Perception.Contact in unit.perception.contacts.values():
		if contact.visible and is_instance_valid(contact.unit) and contact.unit.is_threat() \
				and contact.unit.is_facing(unit.global_position, 25.0):
			count += 1
	return count


## Nobody he can see has a clear shot at his chest.
func _in_cover() -> bool:
	for contact: Perception.Contact in unit.perception.contacts.values():
		if contact.visible and is_instance_valid(contact.unit) and contact.unit.is_threat() \
				and Ballistics.exposed(contact.unit, unit, Wounds.Zone.CHEST) == Wounds.Zone.CHEST:
			return false
	return true
