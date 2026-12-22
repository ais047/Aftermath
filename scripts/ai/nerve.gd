class_name Nerve
extends RefCounted
## Per-unit stress. Keep the response clock independent of AI think intervals.
enum Stage { STEADY, RATTLED, PINNED, BROKEN }
enum Event { SHOT, MISS, FLASH, HIT, LOSS, ISOLATED, MATE_HIT }

const LABELS := ["Steady", "Rattled", "Pinned", "Broken"]
## Stress points before Composure, familiarity and support.
const IMPACT := [3.0, 14.0, 26.0, 38.0, 48.0, 51.0, 14.0]
## A teammate hit or killed shakes the green and the soft far more: this many
## times as hard with no training (Tactics and experience) and no mentality
## (Composure), down to SHOCK_STEADY for the best.
const SHOCK_GREEN := 1.7
const SHOCK_STEADY := 0.55
const RATTLE := 22.0
const PIN := 50.0
const BREAK := 78.0
## Hard limit on interruption, followed by time to execute orders.
const MAX_PAUSE := 3.0
const RALLY_TIME := 4.0
const SUPPORT_DISTANCE := 7.0
const CHECK_INTERVAL := 0.35
const STAGGER := 0.32
const DUCK := 0.18
const RATTLED_AIM := 0.88
## Knowing he's being raided (on_edge): stress won't settle below DREAD_HIGH at
## Composure 0 down to DREAD_LOW at 100 (less with experience), and every scare
## after hits up to EDGE_JUMPY harder and his aim costs up to EDGE_AIM. The floor
## stays under RATTLE: knowing alone doesn't rattle him (a rattled hostile holds
## his ground), but a few rounds his way soon do.
const DREAD_HIGH := 18.0
const DREAD_LOW := 4.0
const EDGE_JUMPY := 0.7
const EDGE_AIM := 0.15

var stress := 0.0
var stage := Stage.STEADY
var supported := false
var source := Vector3.INF
var stagger := 0.0
var hesitate := 0.0
var _pause := 0.0
var _rally := 0.0
var _check := 0.0
var _isolated := false
var _resolve := 0.0
var _experience := 0.0
var _training := 0.0
## The floor stress sits on once he knows he's being raided (on_edge); 0: calm.
var dread := 0.0


func setup(data: OperatorData) -> void:
	_resolve = data.composure / 100.0
	_experience = clampf((data.level - 1) / 10.0 + data.missions / 50.0, 0.0, 1.0)
	_training = (data.tactics / 100.0 + _experience) / 2.0


func add(event: Event, origin := Vector3.INF) -> void:
	if origin != Vector3.INF:
		source = origin
	if event == Event.HIT:
		stagger = STAGGER * (1.0 - 0.6 * _resolve)
	var familiar := event == Event.SHOT or event == Event.MISS
	var gain: float = IMPACT[event] * (1.15 - 0.8 * _resolve)
	gain *= 1.0 - _experience * (0.65 if familiar else 0.12)
	if event == Event.LOSS or event == Event.MATE_HIT:
		gain *= lerpf(SHOCK_GREEN, SHOCK_STEADY, (_training + _resolve) / 2.0)
	if supported:
		gain *= 0.72
	gain *= 1.0 + EDGE_JUMPY * _edge()
	stress = minf(100.0, stress + gain)


## He knows the raid is on: stress jumps to a floor (DREAD_HIGH to DREAD_LOW by
## Composure and experience) and won't settle below it.
func on_edge() -> void:
	dread = lerpf(DREAD_HIGH, DREAD_LOW, _resolve) * (1.0 - 0.5 * _experience)
	stress = maxf(stress, dread)


## What being on edge costs his aim: 1 calm, down to 1 - EDGE_AIM at DREAD_HIGH.
func aim() -> float:
	return 1.0 - EDGE_AIM * _edge()


func _edge() -> float:
	return clampf(dread / DREAD_HIGH, 0.0, 1.0)


func advance(delta: float) -> void:
	stagger = maxf(0, stagger - delta)
	hesitate = maxf(0, hesitate - delta)
	_rally = maxf(0, _rally - delta)
	var decay := 6.0 + 9.0 * _resolve + 5.0 * _experience
	stress = maxf(dread, stress - delta * decay * (1.4 if supported else 1.0))
	if stage >= Stage.PINNED:
		_pause += delta
		if _pause >= MAX_PAUSE or stress < PIN:
			_rally = RALLY_TIME
			_pause = 0.0
	if _rally > 0:
		stress = minf(stress, PIN - 1.0)
	if stress >= BREAK:
		stage = Stage.BROKEN
	elif stress >= PIN:
		stage = Stage.PINNED
	elif stress >= RATTLE:
		if stage == Stage.STEADY:
			hesitate = DUCK
		stage = Stage.RATTLED
	else:
		stage = Stage.STEADY


func update(unit: Unit, delta: float) -> void:
	if unit.min_health > 0.0 or not unit.is_threat():
		return
	_check -= delta
	if _check <= 0:
		_check = CHECK_INTERVAL
		_assess(unit)
	var previous := stage
	advance(delta)
	if previous == stage:
		return
	unit.brain.think_now()
	if stage == Stage.RATTLED:
		unit.weapon.flinch()
	if stage == Stage.BROKEN and unit.team == Unit.Team.OPERATORS:
		unit.shout("Falling back!", SpeechLayer.Priority.DANGER)


func _assess(unit: Unit) -> void:
	var friends := 0
	supported = false
	for other in unit.teammates():
		if not other.is_threat():
			continue
		if unit.global_position.distance_to(other.global_position) <= SUPPORT_DISTANCE:
			friends += 1
			if other.nerve.stage == Stage.STEADY:
				supported = true
	var threats := 0
	for contact: Perception.Contact in unit.perception.contacts.values():
		if contact.visible and contact.unit.is_threat():
			threats += 1
	# Count isolation once per firefight. An unseen lone guard stays calm.
	if not unit.is_under_fire():
		if threats == 0 and stress < RATTLE:
			_isolated = false
	elif not _isolated and (friends == 0 or threats > friends + 1):
		_isolated = true
		add(Event.ISOLATED)
