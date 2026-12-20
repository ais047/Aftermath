class_name DownedAction
extends AIAction
## On the floor after being shot (Wounds): knocked over for a moment, or
## freaking out. No moving or shooting; whoever is in view has to be taken in
## afresh afterwards.


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Knocked down"


func score() -> float:
	return 2.2 if unit.is_down() and unit.custody != Unit.Custody.SURRENDERED else 0.0


func enter() -> void:
	label = "Freaking out" if unit.wounds.freaked else "Knocked down"
	unit.stop()
	unit.clear_look()
	unit.model.pose = UnitModel.Pose.HURT


func tick(_delta: float) -> void:
	label = "Freaking out" if unit.wounds.freaked else "Knocked down"
	for contact: Perception.Contact in unit.perception.contacts.values():
		contact.first_seen = unit.time


func exit() -> void:
	if unit.is_dead or unit.custody == Unit.Custody.SURRENDERED or unit.custody == Unit.Custody.IN_CUSTODY:
		return
	unit.model.pose = UnitModel.Pose.CROUCH if unit.crouching else UnitModel.Pose.STAND
