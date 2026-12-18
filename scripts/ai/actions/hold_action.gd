class_name HoldAction
extends AIAction
## Default: stand still. Watch unchecked space if there is any in sight,
## otherwise the guard direction.


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Hold"


func score() -> float:
	return 0.1


func enter() -> void:
	unit.stop()
	unit.clear_look()


func tick(_delta: float) -> void:
	unit.watch_threats()
