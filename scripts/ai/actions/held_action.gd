class_name HeldAction
extends AIAction
## Tied up by an enemy (GrappleAction): struggling, no shooting, no moving, until
## he's let go, breaks free, gives up or is shot.


func _init(p_unit: Unit) -> void:
	super(p_unit)
	needs = Needs.NOTHING
	label = "Held"


func score() -> float:
	return Scores.HELD if unit.is_held() else 0.0


func enter() -> void:
	unit.stop()
	unit.model.pose = UnitModel.Pose.HELD


func tick(_delta: float) -> void:
	unit.stop()
	if unit.held_by:
		unit.look_at_point(unit.held_by.global_position)
	unit.model.pose = UnitModel.Pose.HURT if unit.pinned else UnitModel.Pose.HELD
	label = "Pinned" if unit.pinned else "Held"


func exit() -> void:
	unit.clear_look()
	if unit.is_captive():
		unit.model.pose = UnitModel.Pose.CUFFED if unit.custody == Unit.Custody.IN_CUSTODY else UnitModel.Pose.SURRENDER
	else:
		unit.model.pose = UnitModel.Pose.CROUCH if unit.crouching else UnitModel.Pose.STAND
