class_name AIAction
extends RefCounted
## One thing a unit can decide to do. UnitBrain asks every action for a score
## (0–1) and runs the highest. Subclass this and override what you need.

## What the unit must be able to do for score() to be asked at all: UnitBrain
## scores the action 0 otherwise, so no action repeats the check.
## - NOTHING: asked whatever state he's in (being held, down, stunned, kneeling).
## - ACT (the default): not held, stunned or down (Unit.is_incapacitated).
## - WALK: that, and on his feet (not sitting with a hip wound).
## The scores themselves are in Scores.
enum Needs { NOTHING, ACT, WALK }

var unit: Unit
## Shown in the debug label over the unit.
var label := "Action"
var needs := Needs.ACT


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


## Doing this ties his hands and eyes up (a patient, cuffs, a body): his gun
## isn't on anything, and teammates cover for him (Unit.is_tied_up).
func ties_up() -> bool:
	return false


## Stops where it is, at the normal pace and looking wherever: how most end.
func let_go() -> void:
	unit.tempo_override = 0.0
	unit.stop()
	unit.clear_look()
