class_name RearmAction
extends AIAction
## A man who has given up but isn't cuffed yet, his gun still at his feet, sees
## a chance and goes for it: nobody has a gun on him (MIN_COVER: facing him
## with a clear line, not reloading or stunned), nobody close enough to stop
## him (TOO_CLOSE), and few of them in sight (FEW), or none at all. Only men with
## the head for it (mentality: Composure and Tactics, from MIND_FROM) try, and the
## sharper they are the likelier they take the chance. He snatches it up
## (PICKUP s, no shooting), fights again, and won't give up again for NO_GIVE_UP
## s. So a surrendered man left uncovered is a risk; one with a gun on him isn't.

const SCORE := 1.6
## Seconds between looks for a chance.
const LOOK_EVERY := 0.5
## Mentality (0-1, the average of Composure and Tactics) from which he'd try,
## and the chance per look at full mentality when it's on.
const MIND_FROM := 0.55
const TRY_MAX := 0.25
## Left alone, nobody in sight at all: that much likelier.
const ALONE := 1.6
## Who counts as covering him: within COVER_RANGE m, facing within COVER_ANGLE
## degrees, a clear line, ready to shoot.
const COVER_RANGE := 15.0
const COVER_ANGLE := 40.0
## Anyone of theirs within this (m) stops him; more than FEW in sight too.
const TOO_CLOSE := 2.0
const FEW := 2
const SIGHT := 20.0
## Seconds to snatch it up; seconds before he'd give up again.
const PICKUP := 0.8
const NO_GIVE_UP := 12.0

var _next_look := 0.0
var _going := false


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Going for his gun"


## His head for it, 0-1.
func mentality() -> float:
	return (unit.data.composure + unit.data.tactics) / 200.0


func score() -> float:
	if _going:
		return SCORE
	if unit.custody != Unit.Custody.SURRENDERED or unit.training or unit.is_down() or unit.is_held() \
			or unit.is_stunned() or unit.weapon.weapon == null and unit.hidden_gun == null or mentality() < MIND_FROM:
		return 0.0
	if unit.time < _next_look:
		return 0.0
	_next_look = unit.time + LOOK_EVERY
	var chance := odds()
	if chance > 0.0 and randf() < chance:
		_going = true
		return SCORE
	return 0.0


## Chance this look that he goes for it (0 if there's no chance at all).
func odds() -> float:
	var in_sight := 0
	var chest := unit.global_position + Vector3.UP * 1.1
	for enemy in unit.others_on(Unit.Team.OPERATORS if unit.team == Unit.Team.HOSTILES else Unit.Team.HOSTILES):
		if enemy.is_dead or enemy.is_down():
			continue
		var distance := enemy.global_position.distance_to(unit.global_position)
		if distance < TOO_CLOSE:
			return 0.0
		if distance > SIGHT or not unit.perception.has_line_of_sight(unit.eye_position(), enemy.eye_position()):
			continue
		in_sight += 1
		if distance < COVER_RANGE and enemy.is_facing(chest, COVER_ANGLE) and not enemy.is_stunned() \
				and not enemy.weapon.is_reloading() and not enemy.weapon.is_switching():
			return 0.0
	if in_sight > FEW:
		return 0.0
	var sharp := (mentality() - MIND_FROM) / (1.0 - MIND_FROM)
	return TRY_MAX * sharp * (ALONE if in_sight == 0 else 1.0)


func enter() -> void:
	_going = false
	unit.rearmed_at = unit.time
	unit.set_custody(Unit.Custody.FIGHTING)
	unit.collision_layer = Unit.LAYER_HOSTILES if unit.team == Unit.Team.HOSTILES else Unit.LAYER_OPERATORS
	unit.collision_mask = Unit.LAYER_WORLD | (Unit.LAYER_HOSTILES if unit.team == Unit.Team.OPERATORS else Unit.LAYER_OPERATORS)
	unit.model.pose = UnitModel.Pose.STAND
	# Calmer now he's decided: not about to fold again.
	unit.nerve.stress = minf(unit.nerve.stress, Nerve.RATTLE)
	unit.nerve.stage = Nerve.Stage.RATTLED
	if unit.hidden_gun:
		# Hands came down from his head with a gun in one.
		unit.draw_hidden_gun()
		unit.brain.think_now()
		return
	unit.weapon.pick_up(PICKUP)
	for enemy in unit.others_on(Unit.Team.OPERATORS if unit.team == Unit.Team.HOSTILES else Unit.Team.HOSTILES):
		if not enemy.is_dead and enemy.perception.has_line_of_sight(enemy.eye_position(), unit.eye_position()):
			enemy.perception.report_contact(unit, unit.global_position)
			enemy.shout("He's going for his gun!", SpeechLayer.Priority.DANGER, 1.5)
			break
	unit.brain.think_now()


func tick(_delta: float) -> void:
	unit.brain.think_now()
