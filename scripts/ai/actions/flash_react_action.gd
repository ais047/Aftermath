class_name FlashReactAction
extends AIAction
## A flashbang about to go off near him: one he saw coming and knew for one
## (Flashbang._spot, Unit.react_to_flash), or one of ours he heard called
## (Unit.brace_for_flash). Standing in the line of the doorway it goes through,
## he first gets out of it, beside the door and back from the bang
## (CONCUSS_CLEAR). Right on top of it, he steps clear. Then he turns his back
## on it (and, if it's in the room with him, gets down) until it has gone off.
## Turned away and braced, the flash itself mostly misses him
## (Flashbang._explode); the bang still dazes him if he's in the room with it
## or right beside it.

## Above everything but being stunned (StunnedAction 2.0).
const SCORE := Scores.FLASH_REACT
## This close to it (m), he gets clear rather than just turning away.
const STEP_FROM := Flashbang.CLOSE + 0.4
## How far he goes (m).
const STEP := 1.8
## In the doorway's line: within this of the door's edges either side (m), and
## up to LINE_DEPTH back from it.
const LINE_MARGIN := 0.45
const LINE_DEPTH := 6.0
## Where he goes instead: this far past the door's edge (m), and far enough
## back that the bang is at least this far off (m).
const ASIDE := 0.75
const CONCUSS_CLEAR := Flashbang.CONCUSS_RANGE + 0.2

var _was_crouching := false
var _stepping := false


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Flash!"


func score() -> float:
	if unit.time > unit.flash_due or unit.time < unit.flash_from or unit.is_captive():
		return 0.0
	return SCORE


func enter() -> void:
	_was_crouching = unit.crouching
	var away := _away()
	_stepping = false
	label = "Flash!"
	if unit.wounds.is_grounded():
		unit.stop()
	elif _in_line():
		label = "Out of the door"
		_stepping = true
		unit.go_to(_aside())
	elif unit.global_position.distance_to(unit.flash_at) < STEP_FROM:
		_stepping = true
		unit.go_to(unit.global_position + away * STEP)
	else:
		unit.stop()
		unit.crouching = _with_it()
	unit.look_at_point(unit.eye_position() + away * 3.0)


func tick(_delta: float) -> void:
	unit.look_at_point(unit.eye_position() + _away() * 3.0)
	if _stepping and unit.has_arrived():
		_stepping = false
		unit.stop()
		unit.crouching = _with_it()


func exit() -> void:
	unit.crouching = _was_crouching
	unit.clear_look()


## Flat direction from the bang to him.
func _away() -> Vector3:
	var away := Flat.of(unit.global_position - unit.flash_at)
	if away.length_squared() < 0.0001:
		away = -Flat.of(unit.facing())
	return away.normalized()


## Gets down as well as turning away: in the room it lands in, or close to it.
## One he saw coming (no doorway known), always.
func _with_it() -> bool:
	if not _has_door():
		return true
	return unit.global_position.distance_to(unit.flash_at) < CONCUSS_CLEAR \
			or _into().dot(unit.global_position - unit.flash_door.global_position) > 0.0


func _has_door() -> bool:
	return unit.flash_door != null and is_instance_valid(unit.flash_door)


## The doorway's normal, pointing into the room it's going into.
func _into() -> Vector3:
	var door := unit.flash_door
	return door.normal() * signf(door.normal().dot(unit.flash_at - door.global_position))


## Outside the room, in front of the doorway it goes through.
func _in_line() -> bool:
	if not _has_door():
		return false
	var door := unit.flash_door
	var to := Flat.of(unit.global_position - door.global_position)
	var back := to.dot(-_into())
	return back > -0.2 and back < LINE_DEPTH and absf(to.dot(door.tangent())) < door.width * 0.5 + LINE_MARGIN


## Beside the door on his side of it (the other if that's no good), against
## the wall and back far enough that the bang is CONCUSS_CLEAR off.
func _aside() -> Vector3:
	var door := unit.flash_door
	var origin := door.global_position
	var into := _into()
	var along := door.tangent()
	var to := Flat.of(unit.global_position - origin)
	var side := signf(to.dot(along))
	if side == 0.0:
		side = 1.0
	var lateral := door.width * 0.5 + ASIDE
	var fallback := Vector3.INF
	for sign: float in [side, -side]:
		var back := maxf(to.dot(-into), 0.6)
		while back < LINE_DEPTH:
			var point := Nav.closest(unit, origin - into * back + along * sign * lateral)
			var off := Flat.of(point - origin)
			if absf(off.dot(along)) >= door.width * 0.5 + LINE_MARGIN and off.dot(into) < 0.0:
				if fallback == Vector3.INF:
					fallback = point
				if point.distance_to(unit.flash_at) >= CONCUSS_CLEAR:
					return point
			back += 0.4
	return fallback if fallback != Vector3.INF else unit.global_position + _away() * STEP
