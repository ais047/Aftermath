class_name SuppressAction
extends AIAction
## Suppressive fire (hostiles): someone was just there and ducked out of sight,
## round a door frame or behind something. A steady gunman keeps rounds going
## at where he was for a few seconds (WeaponHandler.fire_blind) so he can't
## come back out: anyone who steps into it is hit, and every round past him
## keeps his head down (Unit.incoming_fire). Then a breather, and again.
##
## Composure decides it: below MIN_COMPOSURE they don't, and the steadier keep
## it up for longer. Seeing someone (Engage) comes first.

const SCORE := 0.88
## Seconds since a man was last in sight for his spot to be worth shooting at.
const MEMORY := 8.0
const MIN_COMPOSURE := 35
## A burst lasts this long (s), Composure low to high; then this long off.
const BURST_MIN := 1.5
const BURST_MAX := 4.5
const REST_MIN := 3.5
const REST_MAX := 1.5
## Not at a spot further than this (m).
const RANGE := 20.0
## Rounds go this high (m) at the spot: chest height.
const HEIGHT := 1.1

var _spot := Vector3.INF
var _until := -1000.0
var _rest_until := -1000.0


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Suppressing"


func score() -> float:
	if unit.team != Unit.Team.HOSTILES or not unit.is_threat() or not unit.raided or unit.weapon.weapon == null \
			or unit.is_down() or unit.is_stunned() or unit.is_held() or unit.holding \
			or unit.data.composure < MIN_COMPOSURE or unit.perception.has_visible_enemy() or unit.time < _rest_until:
		return 0.0
	if unit.brain.current == self and unit.time < _until and _spot != Vector3.INF:
		return SCORE
	return SCORE if _pick_spot() != Vector3.INF else 0.0


func enter() -> void:
	_spot = _pick_spot()
	var steady := unit.data.composure / 100.0
	_until = unit.time + lerpf(BURST_MIN, BURST_MAX, steady)
	label = "Suppressing"
	unit.stop()


func tick(_delta: float) -> void:
	if _spot == Vector3.INF:
		return
	unit.look_at_point(_spot + Vector3.UP * HEIGHT)
	var weapon := unit.weapon
	if weapon.ammo <= 0:
		weapon.start_reload()
		_rest()
		return
	if unit.is_facing(_spot, 12.0):
		weapon.fire_blind(_spot + Vector3.UP * HEIGHT)
	if unit.time >= _until:
		_rest()


func exit() -> void:
	unit.clear_look()


func _rest() -> void:
	_rest_until = unit.time + lerpf(REST_MIN, REST_MAX, unit.data.composure / 100.0)
	_until = -1000.0
	unit.brain.think_now()


## Where the most recently seen enemy who's out of sight was, if the rounds can
## get there from here; INF if nowhere.
func _pick_spot() -> Vector3:
	var best := Vector3.INF
	var latest := -INF
	var eye := unit.eye_position()
	for contact: Perception.Contact in unit.perception.contacts.values():
		if contact.visible or not is_instance_valid(contact.unit) or not contact.unit.is_threat() \
				or unit.time - contact.last_sighted > MEMORY or contact.last_sighted <= latest:
			continue
		var spot := contact.last_position
		if eye.distance_to(spot) > RANGE or not unit.perception.has_line_of_sight(eye, spot + Vector3.UP * HEIGHT):
			continue
		best = spot
		latest = contact.last_sighted
	return best
