class_name TakeCoverAction
extends AIAction
## Get out of the line of fire when you can't fight back, then come back out.
##
## - **Weapon down** (reloading or changing weapons) with an enemy who can see
##   you: step to the nearest spot that breaks line of sight, kneel if it's
##   low cover, finish the reload, then re-engage. Outranks shooting
##   (you can't shoot anyway) and orders.
## - **Hit** (hostiles only): duck behind cover for a few seconds, then come
##   back out to fight. Lower Tactics hides longer.
## - **Reset** after a hold that ended without cuffs (Unit.reset_cover_until,
##   GrappleAction): out of sight of the armed men around for a moment, then
##   back at it. An unarmed man who got loose is no reason to hide.
##
## How far a unit will look for cover comes from Tactics: a poorly trained
## one reloads standing in the open.

const SCORE := Scores.TAKE_COVER
## Search radius by Tactics (metres of path).
const RADIUS_LOW_TACTICS := 1.5
const RADIUS_HIGH_TACTICS := 4.5
## Seconds between cover searches while the conditions hold.
const SEARCH_INTERVAL := 0.5
## Hostiles hide this long after being hit (low Tactics to high).
const DUCK_TIME_LOW_TACTICS := 4.0
const DUCK_TIME_HIGH_TACTICS := 1.5
## A contact counts as a threat this long after it was last in sight or fired,
## by Tactics: the trained remember where the shooter was, and stay hidden from there.
const THREAT_MEMORY_LOW := 2.0
const THREAT_MEMORY_HIGH := 6.0
## How close to the spot is "there": right on it, not a step short in the open.
const ON_THE_SPOT := 0.12

var _spot := {}
var _next_search := 0.0
var _duck_until := -1000.0
var _last_hit_seen := -1000.0
var _crouched_here := false
var _arrive_at := -1.0


func _init(p_unit: Unit) -> void:
	super(p_unit)
	needs = Needs.WALK
	label = "Take cover"


func score() -> float:
	if not unit.is_threat() or unit.crouching and not _crouched_here:
		return 0.0
	if not _wants_cover():
		_spot = {}
		return 0.0
	if unit.time >= _next_search and (_spot.is_empty() or not _still_hides()):
		_next_search = unit.time + SEARCH_INTERVAL
		_spot = Cover.find(unit, _threats(), _radius())
	return SCORE if not _spot.is_empty() else 0.0


func enter() -> void:
	_crouched_here = false
	if unit.weapon.is_reloading():
		label = "Reload in cover"
	elif unit.weapon.is_switching():
		label = "Draw"
	elif unit.time >= unit.reset_cover_until:
		label = "Take cover"
	unit.tempo_override = 1.1
	# All the way onto the spot (the agent stops 0.4 m short by default).
	_arrive_at = unit.nav_agent.target_desired_distance
	unit.nav_agent.target_desired_distance = ON_THE_SPOT
	unit.go_to(_spot.point)


func tick(_delta: float) -> void:
	if _spot.is_empty():
		return
	if unit.nav_agent.target_position.distance_to(_spot.point) > 0.3:
		unit.go_to(_spot.point)
	# Back into cover facing the threat.
	var threat := _nearest_threat()
	if threat != Vector3.INF:
		unit.look_at_point(threat)
	if unit.has_arrived():
		unit.stop()
		if _spot.low and not unit.crouching:
			unit.crouching = true
			_crouched_here = true


func exit() -> void:
	unit.tempo_override = 0.0
	if _arrive_at > 0.0:
		unit.nav_agent.target_desired_distance = _arrive_at
		_arrive_at = -1.0
	if _crouched_here:
		unit.crouching = false
		_crouched_here = false
	unit.stop()
	unit.clear_look()
	_spot = {}


func _wants_cover() -> bool:
	var weapon := unit.weapon
	if weapon.weapon == null:
		return false
	if unit.time < unit.reset_cover_until and not _threats().is_empty():
		label = "Reset to cover"
		return true
	var threatened := unit.perception.has_visible_enemy() or unit.is_under_fire()
	if (weapon.is_busy() or weapon.is_dry()) and threatened:
		return true
	if unit.team == Unit.Team.HOSTILES and unit.hostile_role == Unit.HostileRole.GUARD:
		if unit.last_damaged_time > _last_hit_seen:
			_last_hit_seen = unit.last_damaged_time
			_duck_until = unit.time + lerpf(DUCK_TIME_LOW_TACTICS, DUCK_TIME_HIGH_TACTICS, unit.data.tactics / 100.0)
		return unit.time < _duck_until
	return false


func _radius() -> float:
	return lerpf(RADIUS_LOW_TACTICS, RADIUS_HIGH_TACTICS, unit.data.tactics / 100.0)


## Eye positions of enemies in sight or recently shooting at us.
func _threats() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for contact: Perception.Contact in unit.perception.contacts.values():
		if contact.unit.is_dead:
			continue
		# Resetting from a hold: only the armed count.
		if unit.time < unit.reset_cover_until and not (contact.unit.is_threat() and contact.unit.is_armed()):
			continue
		if contact.visible:
			result.append(contact.unit.eye_position())
		elif unit.time - contact.last_seen < lerpf(THREAT_MEMORY_LOW, THREAT_MEMORY_HIGH, unit.data.tactics / 100.0):
			result.append(contact.last_position + Vector3.UP * Unit.EYE_HEIGHT)
	return result


func _nearest_threat() -> Vector3:
	var best := Vector3.INF
	for threat in _threats():
		if best == Vector3.INF or unit.global_position.distance_squared_to(threat) < unit.global_position.distance_squared_to(best):
			best = threat
	return best


func _still_hides() -> bool:
	var cover := Cover.level(unit, _spot.point, _threats())
	return cover == 0 or (cover == 1 and _spot.low)
