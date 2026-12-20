class_name Status
extends RefCounted
## What has just happened to a unit and hasn't worn off yet: blinded by a flash,
## hit, or startled by a door coming in. Each is worst at first and fades as
## they recover, costing aim, reaction time and pace meanwhile. Composure and
## experience shorten it, and so does a steady teammate close by. (Wounds are
## what stays.)
##
## Shown as a small tag over the unit and on the squad bar.

enum Kind { FLASHED, HIT, STARTLED }

const NAMES := {Kind.FLASHED: "FLASHED", Kind.HIT: "HIT", Kind.STARTLED: "STARTLED"}
const COLORS := {
	Kind.FLASHED: Color(1.0, 0.93, 0.6), Kind.HIT: Color(1.0, 0.45, 0.38), Kind.STARTLED: Color(1.0, 0.7, 0.35),
}
## Seconds to get over it, least tough to toughest (Wounds.toughness).
const TIMES := {Kind.FLASHED: [4.0, 1.4], Kind.HIT: [3.2, 1.0], Kind.STARTLED: [1.8, 0.5]}
## At its worst: what's left of aim and pace, and how much slower they react.
const AIM := {Kind.FLASHED: 0.45, Kind.HIT: 0.75, Kind.STARTLED: 0.7}
const PACE := {Kind.FLASHED: 0.7, Kind.HIT: 0.85, Kind.STARTLED: 0.8}
const REACTION := {Kind.FLASHED: 2.0, Kind.HIT: 1.3, Kind.STARTLED: 2.2}
const SUPPORT := 1.4

var _left := {}  # Kind -> seconds left
var _total := {}  # Kind -> seconds it started with


## `held` is time (s) added in front during which it doesn't fade (a stun).
func add(kind: Kind, data: OperatorData, held := 0.0) -> void:
	var seconds := held + lerpf(TIMES[kind][0], TIMES[kind][1], Wounds.toughness(data))
	if seconds > _left.get(kind, 0.0):
		_left[kind] = seconds
		_total[kind] = seconds - held


func recover(delta: float, supported: bool) -> void:
	for kind: int in _left.keys():
		_left[kind] -= delta * (SUPPORT if supported else 1.0)
		if _left[kind] <= 0.0:
			_left.erase(kind)


func clear() -> void:
	_left.clear()


## How bad it still is, 1 at first down to 0.
func strength(kind: Kind) -> float:
	return clampf(_left[kind] / _total[kind], 0.0, 1.0) if _left.has(kind) else 0.0


func aim() -> float:
	return _effect(AIM)


func pace() -> float:
	return _effect(PACE)


## Multiplies reaction time.
func slowness() -> float:
	return _effect(REACTION)


func _effect(table: Dictionary) -> float:
	var result := 1.0
	for kind: int in _left:
		result *= lerpf(1.0, table[kind], strength(kind as Kind))
	return result


## The worst one at the moment, or -1.
func worst() -> int:
	var best := -1
	for kind: int in _left:
		if best < 0 or strength(kind as Kind) > strength(best as Kind):
			best = kind
	return best


## "FLASHED, HIT", or "".
func summary() -> String:
	return ", ".join(_left.keys().map(func(kind: int) -> String: return NAMES[kind]))
