class_name CoverTeamAction
extends AIAction
## Nothing to do (no order, no CQB task, no fight): a trained operator asks
## himself where he'd best cover the team from, and goes there. Where: the spot
## near him with the best line on what could hurt them (AngleWatch.best_post:
## doors into unchecked rooms, unseen floor, where an enemy was last seen, each
## worth more the more teammates it could shoot at, less if one already has it),
## out of the doorways and his teammates' lines of fire. He goes only for a
## clearly better spot (GAIN), keeps it a while (KEEP) and holds the threat he
## took it for, so nobody wanders between two near-equal places.
##
## Tactics: from MIN_TACTICS; better ones look further for a spot (REACH) and
## weigh their teammates' exposure more (AngleWatch.EXPOSED_MIN..MAX).

const MIN_TACTICS := Unit.TRAINED
## How far (m) he'll go for a better spot, at MIN_TACTICS and at 100.
const REACH_LOW := 2.0
const REACH_HIGH := 5.0
## A spot is worth moving to if it beats where he is by this share and this much.
const GAIN := 0.3
const GAIN_MIN := 0.15
## How often (s) he looks for a spot, and the least time at one before looking again.
const LOOK_EVERY := 1.5
const KEEP := 4.0

var _post := Vector3.INF
var _threat := Vector3.INF
## Staggered (and a little uneven) so the squad doesn't all look on one frame.
var _next_look := randf() * LOOK_EVERY
var _since := -INF


func _init(p_unit: Unit) -> void:
	super(p_unit)
	needs = Needs.WALK
	label = "Covering"


func score() -> float:
	if unit.data.tactics < MIN_TACTICS or unit.has_order or not unit.cqb_task.is_empty() or not unit.door_job.is_empty() \
			or unit.holding or unit.is_unavailable() or unit.perception.has_visible_enemy() or unit.is_pinned_down():
		_drop()
		return 0.0
	var mine := unit.brain.current == self
	if unit.time >= _next_look and (not mine or unit.time - _since >= KEEP or _post == Vector3.INF):
		_next_look = unit.time + LOOK_EVERY * randf_range(0.8, 1.2)
		_look()
	return Scores.COVER_TEAM if _post != Vector3.INF else 0.0


func enter() -> void:
	unit.go_to(_post)


func tick(_delta: float) -> void:
	if _post == Vector3.INF:
		return
	if Flat.distance(unit.global_position, _post) > 0.3 and Flat.distance(unit.nav_agent.target_position, _post) > 0.2:
		unit.go_to(_post)
	elif unit.has_arrived():
		unit.stop()
	unit.watch_threats()


func exit() -> void:
	let_go()


## Somewhere clearly better than here, or stay put. A spot where he stands is
## kept as long as it has something to cover.
func _look() -> void:
	var angles := ClearanceMap.of(unit).angles if ClearanceMap.of(unit) else null
	if angles == null:
		_drop()
		return
	var skill := clampf((unit.data.tactics - MIN_TACTICS) / (100.0 - MIN_TACTICS), 0.0, 1.0)
	var best := angles.best_post(unit, unit.global_position, lerpf(REACH_LOW, REACH_HIGH, skill))
	if best.is_empty():
		_drop()
		return
	var here: float = best.here
	var moving: bool = Flat.distance(best.point, unit.global_position) > 0.3 \
			and best.value > here * (1.0 + GAIN) + GAIN_MIN
	if not moving and here <= 0.0:
		# Nothing in view from here and nowhere much better: just hold.
		_drop()
		return
	var post: Vector3 = best.point if moving else unit.global_position
	if _post == Vector3.INF or Flat.distance(post, _post) > 0.3:
		_since = unit.time
	_post = post
	_threat = best.threat
	angles.keep_post(unit, _threat)
	if unit.brain.current == self and moving:
		unit.go_to(_post)


func _drop() -> void:
	if _post != Vector3.INF:
		var clearance := ClearanceMap.of(unit)
		if clearance:
			clearance.angles.keep_post(unit, Vector3.INF)
	_post = Vector3.INF
	_threat = Vector3.INF
