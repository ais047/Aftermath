class_name StunnedAction
extends AIAction
## Flashed or caught by a breaching charge (Unit.stun), or reeling from a round
## (Wounds.reel), or winded on their backside (Wounds.winded): no shooting, no
## moving, until it wears off. Afterwards everything in
## view has to be reacted to afresh.


func _init(p_unit: Unit) -> void:
	super(p_unit)
	needs = Needs.NOTHING
	label = "Stunned"


func score() -> float:
	return Scores.STUNNED if unit.is_stunned() else 0.0


func enter() -> void:
	unit.stop()
	unit.clear_look()
	_show()


func tick(_delta: float) -> void:
	# Shot while flashed, or the other way round.
	if unit.model.pose in [UnitModel.Pose.DAZED, UnitModel.Pose.REEL]:
		_show()
	# Still dazed: whoever is in view is a new sight once it wears off.
	for contact: Perception.Contact in unit.perception.contacts.values():
		contact.first_seen = unit.time


func exit() -> void:
	if unit.is_captive():
		unit.model.pose = UnitModel.Pose.CUFFED if unit.custody == Unit.Custody.IN_CUSTODY else UnitModel.Pose.SURRENDER
	else:
		unit.model.pose = UnitModel.Pose.CROUCH if unit.crouching else UnitModel.Pose.STAND


func _show() -> void:
	var hit := unit.wounds.is_reeling()
	label = "Reeling" if hit else "Winded" if unit.wounds.is_winded() else "Stunned"
	unit.model.pose = UnitModel.Pose.REEL if hit else UnitModel.Pose.DAZED
