class_name AIAction
extends RefCounted
## One thing a unit can decide to do. UnitBrain asks every action for a score
## (0–1) and runs the highest. Subclass this and override what you need.

var unit: Unit
## Shown in the debug label over the unit.
var label := "Action"


func _init(p_unit: Unit) -> void:
	unit = p_unit


func score() -> float:
	return 0.0


func enter() -> void:
	pass


func tick(_delta: float) -> void:
	pass


func exit() -> void:
	pass


## Stops where it is, at the normal pace and looking wherever: how most end.
func let_go() -> void:
	unit.tempo_override = 0.0
	unit.stop()
	unit.clear_look()
