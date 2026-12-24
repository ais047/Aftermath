class_name DeadCheckAction
extends AIAction
## Dead check (operators): with nothing else going on, a trained operator walks
## over to a dead hostile near him, kicks the gun away from the body and calls it.
## One operator per body; never with danger about (no enemy to fight in view, not
## under fire) or a room entry on. Below Unit.TRAINED Tactics nobody bothers.

const SCORE := Scores.DEAD_CHECK
## Bodies this far (m, walking) at most.
const RANGE := 10.0
## Within this (m) of him to do it, and how long (s) it takes.
const REACH := 1.1
const CHECK_TIME := 1.0
## Danger this recently (s) puts it off.
const CALM_FOR := 3.0
## Someone has his back: a teammate this close to him, or this close to the body
## and able to see it.
const COVER_NEAR := 4.0
const COVER_RANGE := 10.0

var _body: Unit
var _checking := 0.0


func _init(p_unit: Unit) -> void:
	super(p_unit)
	needs = Needs.WALK
	label = "Dead check"


func score() -> float:
	if not unit.is_trained() or unit.holding or not unit.cqb_task.is_empty() or unit.perception.has_visible_enemy() \
			or unit.time - unit.last_shot_at_time < CALM_FOR:
		return 0.0
	if unit.brain.current == self and is_instance_valid(_body) and not _body.dead_checked:
		return SCORE
	return SCORE if _pick() != null else 0.0


func enter() -> void:
	_next()


## On to the nearest body still to check.
func _next() -> void:
	if is_instance_valid(_body) and _body.has_meta(&"checker") and _body.get_meta(&"checker") == unit:
		_body.remove_meta(&"checker")
	_body = _pick()
	_checking = 0.0
	if _body:
		_body.set_meta(&"checker", unit)
		unit.go_to(_body.floor_beside())


func tick(delta: float) -> void:
	if not is_instance_valid(_body) or _body.dead_checked:
		_next()
		if _body == null:
			return
	unit.look_at_point(_body.global_position)
	if unit.global_position.distance_to(_body.global_position) > REACH + 0.4:
		if unit.has_arrived():
			unit.go_to(_body.floor_beside())
		label = "Dead check"
		return
	unit.stop()
	label = "Checking the body"
	_checking += delta
	if _checking >= CHECK_TIME:
		_body.model.drop_guns()
		_body.dead_checked = true
		Sfx.play(unit, &"hit_wall", _body.global_position)
		unit.shout("He's dead. Gun's clear.", SpeechLayer.Priority.CHATTER)
		_next()
		unit.brain.think_now()


func exit() -> void:
	if is_instance_valid(_body) and _body.has_meta(&"checker") and _body.get_meta(&"checker") == unit:
		_body.remove_meta(&"checker")
	unit.clear_look()


## The nearest unchecked body nobody else is on, in reach.
## A teammate within COVER_NEAR of him, or within COVER_RANGE of the body
## with a line to it; or nobody left to cover him.
func _covered(body: Unit) -> bool:
	var anyone := false
	for mate in unit.teammates():
		if mate.is_dead or mate.dormant or mate.is_unavailable():
			continue
		anyone = true
		if Flat.distance(mate.global_position, unit.global_position) <= COVER_NEAR:
			return true
		if Flat.distance(mate.global_position, body.global_position) <= COVER_RANGE \
				and mate.perception.has_line_of_sight(mate.eye_position(), body.global_position + Vector3.UP * 0.4):
			return true
	# The last man standing has nobody to wait for.
	return not anyone


func _pick() -> Unit:
	var best: Unit = null
	var nearest := RANGE
	for node in unit.get_tree().get_nodes_in_group(&"bodies"):
		var body := node as Unit
		if body == null or body.dead_checked or unit.global_position.distance_to(body.global_position) > RANGE:
			continue
		var checker: Variant = body.get_meta(&"checker") if body.has_meta(&"checker") else null
		if checker != null and checker != unit and is_instance_valid(checker):
			continue
		# Not out to a body with nobody watching his back: a teammate close by,
		# or one who can see it.
		if not _covered(body):
			continue
		var walk := Nav.walk(unit, unit.global_position, body.floor_beside())
		if walk < nearest:
			nearest = walk
			best = body
	return best


func ties_up() -> bool:
	return _checking > 0.0
