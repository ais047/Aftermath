class_name DrawAction
extends AIAction
## A hostile with a handgun hidden on him (Unit.hidden_gun) who has decided to
## fight pulls it: on his feet and not held, with one of them in sight, and
## either set on fighting (Mind.Plan.FIGHT) or already fighting (a fugitive who
## won't come quietly). Once it's out he fights like anyone else.
##
## And a guard with nothing in his hands who has decided to run (Mind.Plan.RUN)
## bolts (Unit.bolt): from then on he's a runner, chased like a fugitive.

const SCORE := 1.3


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Pulling a gun"


func score() -> float:
	if _bolts():
		return SCORE
	if unit.hidden_gun == null or unit.is_down() or unit.is_held() or unit.is_stunned() or unit.training \
			or unit.custody == Unit.Custody.SURRENDERED or unit.custody == Unit.Custody.IN_CUSTODY:
		return 0.0
	if not unit.perception.has_visible_enemy():
		return 0.0
	var fighting := unit.custody == Unit.Custody.FIGHTING or unit.brain.mind != null and unit.brain.mind.plan == Mind.Plan.FIGHT
	return SCORE if fighting else 0.0


func _bolts() -> bool:
	return unit.team == Unit.Team.HOSTILES and unit.hostile_role == Unit.HostileRole.GUARD and unit.custody == Unit.Custody.FREE \
			and not unit.is_armed() and not unit.is_down() and not unit.is_held() and not unit.wounds.is_grounded() \
			and unit.brain.mind != null and unit.brain.mind.plan == Mind.Plan.RUN


func tick(_delta: float) -> void:
	if _bolts():
		unit.bolt()
		unit.brain.think_now()
		return
	if unit.custody == Unit.Custody.FLEEING:
		unit.set_custody(Unit.Custody.FIGHTING)
	unit.draw_hidden_gun()
	unit.brain.think_now()
