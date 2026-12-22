class_name FugitiveAction
extends AIAction
## A fugitive (bounty work): hides where he is until an operator finds him.
## The operator yells a challenge; a beat later he decides:
##
## - **Surrender** (the usual): hands on his head, waits to be cuffed. The
##   challenger's Composure (the steadiest voice in sight) makes this likelier;
##   so does being flashed.
## - **Run:** bursts for the nearest way out the operators aren't holding,
##   then keeps going across open ground. He gets away (mission failed) once
##   nobody has seen or heard him for ESCAPE_TIME, or he's far enough clear.
##   Operators chase and tackle (ApprehendAction).
## - **Fight** (rare): becomes a threat, and operators may shoot.
##
## A runner (Unit.runner, a chase job) bolts as soon as he sees an operator,
## at any range, unless he's still seeing spots from a flashbang.
##
## A surrendered fugitive left alone for long enough may bolt once. One who
## fights may give up when hit.

const CHALLENGE_RANGE := 12.0
## Seconds between the challenge and his decision.
const REACT_TIME := 0.8
const SURRENDER_LOW_COMPOSURE := 0.3
const SURRENDER_HIGH_COMPOSURE := 0.75
const SURRENDER_STUNNED_BONUS := 0.3
## Seconds after a stun wears off that it still counts.
const STUNNED_MEMORY := 3.0
const FIGHT_CHANCE := 0.1
## Unseen and unheard by every operator this long while running: gone.
const ESCAPE_TIME := 6.0
## Or outside, with every operator this far behind, for this long.
const CLEAR_DISTANCE := 10.0
const CLEAR_TIME := 1.0
## The longest a chase lasts. One pursuer loses him; with a team still on
## him he drops to his knees, out of breath.
const MAX_CHASE := 45.0
## Running footsteps and banging doors carry this far, through walls.
const FOOTSTEP_RANGE := 8.0
## Pace: adrenaline first, then whatever his legs have left.
const BURST_SPEED := 1.45
const BURST_TIME := 2.5
const FLEE_SPEED := 1.15
## Out of breath by this long into the run, so a chase always ends.
const WINDED_TIME := 18.0
const WINDED_SPEED := 0.7
## Metres of detour he'll take rather than use a way out an operator can
## get to first.
const HELD_EXIT_PENALTY := 15.0
const FLEE_REPLAN := 3.0
## Left alone (no operator this close) this long after giving up: may bolt.
const BOLT_DISTANCE := 5.0
const BOLT_TIME := 6.0
const BOLT_CHANCE := 0.35
var _challenged_at := -1.0
var _challenger_composure := 0.0
var _last_seen_by_operators := 0.0
var _replan := 0.0
var _fled_at := 0.0
var _burst_until := 0.0
var _clear_for := 0.0
var _alone_for := 0.0
var _bolt_rolled := false


func _init(p_unit: Unit) -> void:
	super(p_unit)
	needs = Needs.NOTHING
	label = "Hiding"
	unit.broke_free.connect(_on_broke_free)


func score() -> float:
	match unit.custody:
		Unit.Custody.FREE:
			return Scores.FUGITIVE if _challenged_at >= 0.0 else Scores.FUGITIVE_HIDING
		Unit.Custody.SURRENDERED, Unit.Custody.FLEEING:
			return Scores.FUGITIVE
	return 0.0


func enter() -> void:
	_replan = 0.0


func tick(delta: float) -> void:
	var watcher := _watching_operator()
	if watcher:
		_last_seen_by_operators = unit.time
	match unit.custody:
		Unit.Custody.FREE:
			label = "Hiding"
			_tick_free(watcher)
		Unit.Custody.FLEEING:
			label = "Fleeing"
			_tick_fleeing(delta)
		Unit.Custody.SURRENDERED:
			label = "Hands up"
			_tick_surrendered(delta)


func exit() -> void:
	unit.tempo_override = 0.0
	unit.clear_look()


func _tick_free(watcher: Unit) -> void:
	if _challenged_at < 0.0:
		var near := watcher != null \
			and watcher.global_position.distance_to(unit.global_position) <= CHALLENGE_RANGE
		# Or he sees them coming up on him.
		var seen := unit.perception.nearest_visible_enemy()
		if seen and (unit.runner or seen.global_position.distance_to(unit.global_position) <= CHALLENGE_RANGE * 0.5):
			near = true
			watcher = watcher if watcher else seen
		if not near:
			return
		_challenged_at = unit.time
		_challenger_composure = _steadiest_composure(watcher)
		watcher.shout("Bail enforcement! Show me your hands!")
		unit.look_at_point(watcher.global_position)
		return
	if unit.time - _challenged_at < REACT_TIME:
		return
	var surrender := lerpf(SURRENDER_LOW_COMPOSURE, SURRENDER_HIGH_COMPOSURE, _challenger_composure / 100.0)
	# Still seeing spots from a flashbang.
	if unit.time < unit.stunned_until + STUNNED_MEMORY:
		surrender += SURRENDER_STUNNED_BONUS
	var roll := randf()
	# A runner runs, unless the flashbang still has him.
	if unit.runner and unit.time >= unit.stunned_until + STUNNED_MEMORY:
		_start_fleeing()
	elif roll < surrender:
		unit.set_custody(Unit.Custody.SURRENDERED)
		unit.shout("Okay! Okay! Don't shoot!", SpeechLayer.Priority.SUSPECT)
	elif roll < surrender + FIGHT_CHANCE and (unit.is_armed() or unit.hidden_gun):
		# Nothing showing but a gun tucked away: it comes out (DrawAction).
		unit.shout("You ain't taking me!", SpeechLayer.Priority.DANGER)
		unit.set_custody(Unit.Custody.FIGHTING)
	else:
		_start_fleeing()


## Off right away (Unit.bolt: an unarmed man running from a raid).
func run_now() -> void:
	_challenged_at = unit.time
	_start_fleeing()


func _start_fleeing() -> void:
	_last_seen_by_operators = unit.time
	_fled_at = unit.time
	_clear_for = 0.0
	_replan = 0.0
	unit.shout("Hell no!", SpeechLayer.Priority.SUSPECT, 1.5)
	unit.set_custody(Unit.Custody.FLEEING)
	# Everyone hears it: he's running.
	for operator in _operators():
		operator.perception.report_contact(unit, unit.global_position)


func _tick_fleeing(delta: float) -> void:
	# Keep both chasers on the last position the squad could actually see or hear.
	var squad := _operators()
	var heard := _nearest_operator_distance() <= FOOTSTEP_RANGE
	if heard or _watching_operator():
		for operator in squad:
			operator.perception.report_contact(unit, unit.global_position)
			_last_seen_by_operators = unit.time
	var outside := _is_outside(unit.global_position)
	_clear_for = _clear_for + delta if outside and _nearest_operator_distance() > CLEAR_DISTANCE else 0.0
	var spent := unit.time - _fled_at > MAX_CHASE
	if spent and _operators().size() > 1:
		unit.set_custody(Unit.Custody.SURRENDERED)
		unit.shout("Okay... okay... I'm done.", SpeechLayer.Priority.SUSPECT)
		return
	if _clear_for > CLEAR_TIME or spent or unit.time - _last_seen_by_operators > ESCAPE_TIME:
		unit.set_custody(Unit.Custody.ESCAPED)
		return
	unit.tempo_override = _pace(unit.time - _fled_at)
	unit.clear_look()
	_replan -= delta
	if _replan <= 0.0 or unit.has_arrived():
		_replan = FLEE_REPLAN
		var exit := Vector3.INF if outside else _best_exit()
		unit.go_to(exit if exit != Vector3.INF else _flee_point(outside))


func _tick_surrendered(delta: float) -> void:
	unit.stop()
	# Kneeling in plain view: the whole squad knows where he is.
	for operator in _operators():
		operator.perception.report_contact(unit, unit.global_position)
	if _bolt_rolled:
		return
	if _nearest_operator_distance() > BOLT_DISTANCE:
		_alone_for += delta
	else:
		_alone_for = 0.0
	if _alone_for >= BOLT_TIME:
		_bolt_rolled = true
		if randf() < BOLT_CHANCE:
			_start_fleeing()


## Slipped a tackle: a second burst, but he's still getting tired.
func _on_broke_free() -> void:
	_burst_until = unit.time + BURST_TIME
	_replan = 0.0


func _pace(running_for: float) -> float:
	if running_for < BURST_TIME or unit.time < _burst_until:
		return BURST_SPEED
	return remap(minf(running_for, WINDED_TIME), BURST_TIME, WINDED_TIME, FLEE_SPEED, WINDED_SPEED)


## Just outside the way out that's quickest to reach, counting one an
## operator would get to first as much further. INF if there is none.
func _best_exit() -> Vector3:
	var best := Vector3.INF
	var best_cost := INF
	for node in unit.get_tree().get_nodes_in_group(&"doorways"):
		var doorway := node as Doorway
		if (doorway.room_positive == null) == (doorway.room_negative == null):
			continue
		var side := 1.0 if doorway.room_positive == null else -1.0
		var point := Nav.closest(unit, doorway.global_position + doorway.normal() * side * 2.0)
		var path := Nav.path(unit, unit.global_position, point)
		if path.is_empty() or path[-1].distance_to(point) > 1.0:
			continue
		var cost := 0.0
		for i in path.size() - 1:
			cost += path[i].distance_to(path[i + 1])
		if _nearest_operator_distance(point) < cost:
			cost += HELD_EXIT_PENALTY
		if cost < best_cost:
			best = point
			best_cost = cost
	return best


func _is_outside(point: Vector3) -> bool:
	return unit.room_at(point) == null


## Open floor away from the operators: the best of a few random points. Once
## outside he doesn't go back in.
func _flee_point(outside: bool) -> Vector3:
	var map := unit.get_world_3d().navigation_map
	var best := unit.global_position
	var best_score := -INF
	for i in 12:
		var point := NavigationServer3D.map_get_random_point(map, 1, true)
		if point.distance_to(unit.global_position) > 25.0 or (outside and not _is_outside(point)):
			continue
		var score_value := _nearest_operator_distance(point)
		# Don't run through them to get there.
		score_value -= 0.5 * maxf(0.0, 6.0 - _operator_distance_to_line(unit.global_position, point))
		if score_value > best_score:
			best_score = score_value
			best = point
	return best


## An operator who can see him right now, nearest first.
func _watching_operator() -> Unit:
	var best: Unit = null
	var best_distance := INF
	for operator in _operators():
		var contact: Perception.Contact = operator.perception.contacts.get(unit)
		if contact and contact.visible:
			var distance := operator.global_position.distance_to(unit.global_position)
			if distance < best_distance:
				best = operator
				best_distance = distance
	return best


## The highest Composure among operators who can see him: the one doing
## the talking.
func _steadiest_composure(challenger: Unit) -> float:
	var best: float = challenger.data.composure
	for operator in _operators():
		var contact: Perception.Contact = operator.perception.contacts.get(unit)
		if contact and contact.visible:
			best = maxf(best, operator.data.composure)
	return best


func _nearest_operator_distance(from := Vector3.INF) -> float:
	if from == Vector3.INF:
		from = unit.global_position
	var best := INF
	for operator in _operators():
		best = minf(best, operator.global_position.distance_to(from))
	return best


func _operator_distance_to_line(a: Vector3, b: Vector3) -> float:
	var best := INF
	for operator in _operators():
		var closest := Geometry3D.get_closest_point_to_segment(operator.global_position, a, b)
		best = minf(best, closest.distance_to(operator.global_position))
	return best


func _operators() -> Array[Unit]:
	return unit.others_on(Unit.Team.OPERATORS)
