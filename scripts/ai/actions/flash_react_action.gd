class_name FlashReactAction
extends AIAction
## Saw a flashbang coming and knew it for one (Flashbang._spot, Unit.react_to_flash):
## yells it, turns his back on it and gets down, or, right on top of it, steps
## clear first, until it has gone off. Turned away and braced, the flash itself
## mostly misses him (Flashbang._explode); the bang still dazes him if he's in
## the room with it.

## Above everything but being stunned (StunnedAction 2.0).
const SCORE := Scores.FLASH_REACT
## This close to it (m), he gets clear rather than just turning away.
const STEP_FROM := Flashbang.CLOSE + 0.4
## How far he goes (m).
const STEP := 1.8

var _was_crouching := false
var _stepping := false


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Flash!"


func score() -> float:
	if unit.time > unit.flash_due or unit.is_captive():
		return 0.0
	return SCORE


func enter() -> void:
	_was_crouching = unit.crouching
	var away := Flat.of(unit.global_position - unit.flash_at)
	if away.length_squared() < 0.0001:
		away = -Flat.of(unit.facing())
	away = away.normalized()
	_stepping = unit.global_position.distance_to(unit.flash_at) < STEP_FROM and not unit.wounds.is_grounded()
	if _stepping:
		unit.go_to(unit.global_position + away * STEP)
	else:
		unit.stop()
		unit.crouching = true
	unit.look_at_point(unit.eye_position() + away * 3.0)


func tick(_delta: float) -> void:
	var away := Flat.of(unit.global_position - unit.flash_at).normalized()
	unit.look_at_point(unit.eye_position() + away * 3.0)
	if _stepping and unit.has_arrived():
		_stepping = false
		unit.stop()
		unit.crouching = true


func exit() -> void:
	unit.crouching = _was_crouching
	unit.clear_look()
