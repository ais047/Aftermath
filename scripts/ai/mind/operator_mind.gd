class_name OperatorMind
extends Mind
## What an operator does about his situation. Carrying out orders is the normal
## case; the tree decides when something else is the better idea, and he goes
## back to the orders afterwards. Only panic ignores them altogether.
##
##   panicking ............... get in cover / run / freeze / shoot wildly
##   pinned down ............. fight back / get in cover
##   under fire at the door .. go in / hold here
##   badly hurt, in a fight .. fight / fall back
##   alone and outnumbered ... fight / fall back
##   rattled, in a fight ..... fight / get to cover shooting
##   teammate down close by .. cover him / carry on
##   shot at from out of sight hold here / carry on
##   shaken and going in alone wait for someone / carry on
##
## Orders are part of the situation: with lives at stake (Active threat) or on a
## rush, pressing on is worth far more, and nobody stops in a doorway. So are
## teammates: with the others in a fight or going in, hanging back leaves them
## short a gun.

const PRESS_ON := 0.6
const TEAM_NEEDS_ME := 0.4
## A teammate this near (m) gets help, if he'll be down for a while (s).
const HELP_RANGE := 9.0
const HELP_TIME := 1.5


func read() -> Dictionary:
	var nerve := grit()
	var press := PRESS_ON if unit.posture == Posture.Kind.ACTIVE_THREAT or unit.rushing else 0.0
	if _is_broken():
		return _branch_of("panicking", 5, {
			Plan.DUCK: 0.45 + judgment() * 0.3,
			Plan.RUN: 0.5,
			Plan.FREEZE: 0.55 - nerve,
			Plan.SPRAY: 0.25,
		})
	if _is_pinned():
		return _branch_of("pinned down", 4, _pinned_options(nerve))
	# Mid-entry there is no better place than through the door.
	if unit.cqb_task.get("kind", "") == "enter" and unit.is_under_fire() and not _is_through(unit.cqb_task):
		# Last chance not to: once he's in the doorway he's going through.
		return _branch_of("under fire at the door", 3, {
			Plan.CARRY_ON: 0.35 + nerve * 0.6 + press + float(unit.cqb_task.momentum), Plan.HOLD_GROUND: 0.5})
	if unit.cqb_task.get("kind", "") in ["enter", "withdraw"]:
		return _branch_of("going through the door", 4, {Plan.CARRY_ON: 1.0})
	var enemies := _enemies_in_sight()
	var mates := _mates_near()
	if enemies > 0:
		var stand := 0.3 + nerve * 0.6 + press
		if _is_badly_hurt():
			return _branch_of("badly hurt, in a fight", 3, {
				Plan.FIGHT: stand, Plan.FALL_BACK: 0.45 + minf(mates, 2) * 0.1})
		if enemies > mates + 1:
			return _branch_of("outnumbered", 3, {Plan.FIGHT: stand, Plan.FALL_BACK: 0.5})
		if unit.nerve.stage == Nerve.Stage.RATTLED:
			return _branch_of("rattled, in a fight", 2, {Plan.FIGHT: stand, Plan.HOLD_GROUND: 0.5})
		return _branch_of("in a fight", 2, {Plan.FIGHT: 1.0})
	if _team_is_in_it():
		press += TEAM_NEEDS_ME
	var down := _mate_down()
	if down:
		mate = down
		return _branch_of("%s is down" % down.data.callsign, 2, {
			Plan.COVER_MATE: 0.65 + judgment() * 0.2, Plan.CARRY_ON: 0.4 + press})
	if unit.is_under_fire() and unit.nerve.source != Vector3.INF:
		return _branch_of("shot at from out of sight", 1, {
			Plan.HOLD_GROUND: 0.5 + judgment() * 0.1, Plan.CARRY_ON: 0.25 + nerve * 0.7 + press})
	if unit.order_room and mates == 0 and unit.nerve.stage != Nerve.Stage.STEADY and _has_mates():
		return _branch_of("shaken, going in alone", 1, {
			Plan.WAIT_FOR_MATE: 0.6, Plan.CARRY_ON: 0.3 + nerve * 0.7 + press})
	return _branch_of("following orders" if unit.has_order else "nothing to do", 0, {Plan.CARRY_ON: 1.0})


## The point man's call when his stack takes fire: go in (true) or back off?
## `momentum` and `pressure` are what speaks for and against it
## (CqbCoordinator). The inexperienced misjudge it.
func goes_in(momentum: float, pressure: float) -> bool:
	if not _thinks_for_himself():
		return true
	var luck := lerpf(LUCK_MAX, LUCK_MIN, judgment())
	var press := PRESS_ON if unit.posture == Posture.Kind.ACTIVE_THREAT or unit.rushing else 0.0
	return 0.2 + grit() * 0.6 + press + momentum + randf_range(-luck, luck) > 0.35 + pressure


func _is_through(task: Dictionary) -> bool:
	return (unit.global_position - (task.doorway as Doorway).global_position).dot(task.into) > -0.7


## Teammates close by are in a fight or on the way through a door.
func _team_is_in_it() -> bool:
	if not unit.cqb_task.is_empty():
		return true
	for other in unit.teammates():
		if other.is_threat() and not other.is_down() \
				and unit.global_position.distance_to(other.global_position) <= TOGETHER \
				and (other.perception.has_visible_enemy() or other.cqb_task.get("kind", "") == "enter"):
			return true
	return false


func _is_done() -> bool:
	match plan:
		Plan.COVER_MATE:
			return not is_instance_valid(mate) or mate.is_dead or not mate.is_down()
		Plan.WAIT_FOR_MATE:
			return _mates_near(5.0) > 0
	return false


## A teammate on the floor near enough to help, whom nobody nearer is free for.
func _mate_down() -> Unit:
	var best: Unit = null
	var nearest := HELP_RANGE
	for other in unit.teammates():
		if other.wounds.down < HELP_TIME:
			continue
		var distance := unit.global_position.distance_to(other.global_position)
		if distance < nearest and not _has_helper(other, distance):
			best = other
			nearest = distance
	return best


func _has_helper(casualty: Unit, my_distance: float) -> bool:
	for other in unit.teammates():
		if other == casualty or other.is_down():
			continue
		var theirs := other.brain.mind
		if theirs.plan == Plan.COVER_MATE and theirs.mate == casualty:
			return true
		if theirs.plan == Plan.CARRY_ON and other.nerve.stage == Nerve.Stage.STEADY and unit.nerve.stage != Nerve.Stage.STEADY \
				and other.global_position.distance_to(casualty.global_position) < my_distance:
			return true
	return false
