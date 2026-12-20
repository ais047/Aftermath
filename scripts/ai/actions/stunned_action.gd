class_name StunnedAction
extends AIAction
## Flashed or caught by a breaching charge: crouched, hands up, no shooting,
## no moving, until the stun wears off (Unit.stun). Afterwards everything in
## view has to be reacted to afresh.


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Stunned"


func score() -> float:
	return 2.0 if unit.is_stunned() else 0.0


func enter() -> void:
	unit.stop()
	unit.clear_look()
	unit.model.pose = UnitModel.Pose.COWER


func tick(_delta: float) -> void:
	# Still dazed: whoever is in view is a new sight once it wears off.
	for contact: Perception.Contact in unit.perception.contacts.values():
		contact.first_seen = unit.time


func exit() -> void:
	if unit.custody == Unit.Custody.SURRENDERED or unit.custody == Unit.Custody.IN_CUSTODY:
		unit.model.pose = UnitModel.Pose.SURRENDER
	else:
		unit.model.pose = UnitModel.Pose.CROUCH if unit.crouching else UnitModel.Pose.STAND
