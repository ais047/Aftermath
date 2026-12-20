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
##   knows they're here ...... go after them / lie in wait / slip away
##
## Active shooters only use the panic branch (they run) and fugitives have their
## own way of deciding (FugitiveAction). Role players never give up.

## This many more of them than of us in sight is hopeless.
const OUTGUNNED := 2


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
	if enemies > 0:
		var options := {Plan.FIGHT: 0.4 + nerve * 0.6, Plan.FALL_BACK: 0.4 + judgment() * 0.15}
		if _is_badly_hurt():
			_may_give_up(options, 0.6 - nerve * 0.4)
			return _branch_of("badly hurt, in a fight", 3, options)
		if enemies >= mates + 1 + OUTGUNNED:
			_may_give_up(options, 0.5 - nerve * 0.5)
			return _branch_of("outgunned", 3, options)
		if unit.nerve.stage == Nerve.Stage.RATTLED:
			return _branch_of("rattled, in a fight", 2, {Plan.FIGHT: 0.35 + nerve * 0.6, Plan.HOLD_GROUND: 0.5})
		return _branch_of("in a fight", 2, {Plan.FIGHT: 1.0})
	if unit.perception.latest_unseen_contact():
		# Bold ones come looking; the clever ones let the squad come to them.
		return _branch_of("knows they're here", 1, {
			Plan.HUNT: 0.35 + nerve * 0.5,
			Plan.AMBUSH: 0.35 + judgment() * 0.3,
			Plan.SLIP_AWAY: 0.25 + judgment() * 0.3 + (0.1 if mates == 0 else 0.0),
		})
	return _branch_of("nothing going on", 0, {Plan.CARRY_ON: 1.0})


func _may_give_up(options: Dictionary, value: float) -> void:
	if not unit.training:
		options[Plan.GIVE_UP] = value
