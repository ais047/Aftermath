class_name InvestigateAction
extends AIAction
## Go to where an enemy was last seen or reported. Forget it on arrival if
## nothing is there.

## Late-contract guards coordinate briefly before investigating alone.
const PAIR_LEVEL := 6
const PAIR_RANGE := 10.0
const HOLD_TIME := 1.4
const SEARCH_PAIR := 2
const AHEAD_DEGREES := 60.0

var _hold_until := 0.0
var weight := 0.3
var _contact: Perception.Contact
var _destination := Vector3.INF


func _init(p_unit: Unit, p_weight := 0.3) -> void:
	super(p_unit)
	label = "Investigate"
	weight = p_weight


func score() -> float:
	# Hiders stay hidden and let the searchers come to them.
	if unit.crouching or unit.orders_only or not unit.is_threat() or unit.wounds.is_grounded():
		return 0.0
	if unit.team == Unit.Team.HOSTILES and unit.brain.mind.plan not in [Mind.Plan.HUNT, Mind.Plan.FIGHT]:
		return 0.0
	if _enough_going():
		return 0.0
	# Coming into view isn't a reason to drop it: Engage takes over in a moment.
	if unit.perception.latest_unseen_contact() or unit.brain.current == self and unit.perception.has_visible_enemy():
		return weight
	return 0.0


## Trained operators don't all go after one man: two go (or are shooting at him), the rest stay on their
## angles. With lives at stake everybody goes.
func _enough_going() -> bool:
	if unit.team != Unit.Team.OPERATORS or not unit.is_trained() \
			or unit.posture == Posture.Kind.ACTIVE_THREAT:
		return false
	var contact := unit.perception.latest_unseen_contact()
	var going := 0
	for mate in unit.teammates():
		if mate.brain.current is InvestigateAction or contact and mate.is_shooting_at(contact.unit):
			going += 1
	return going >= SEARCH_PAIR


func enter() -> void:
	_contact = null
	_destination = Vector3.INF
	_hold_until = 0.0
	if unit.team == Unit.Team.HOSTILES and unit.data.level >= PAIR_LEVEL:
		var contact := unit.perception.latest_unseen_contact()
		if contact:
			for mate in unit.teammates():
				if not mate.is_threat() or mate.data.level < PAIR_LEVEL:
					continue
				if mate.global_position.distance_to(unit.global_position) > PAIR_RANGE:
					continue
				mate.perception.report_contact(contact.unit, contact.last_position)
				if unit.get_instance_id() > mate.get_instance_id():
					_hold_until = unit.time + HOLD_TIME
				break


func tick(_delta: float) -> void:
	var contact := unit.perception.latest_unseen_contact()
	if contact == null:
		return
	if unit.time < _hold_until:
		label = "Cover partner"
		unit.stop()
		unit.look_at_point(contact.last_position)
		return
	label = "Investigate"
	# Re-plan only for a new contact or one that has moved: gunfire reports
	# update positions constantly, and re-pathing every frame jitters in place.
	if contact != _contact or _destination.distance_to(contact.last_position) > 1.0:
		_contact = contact
		_destination = contact.last_position
		unit.go_to(_destination)
	# An enemy in sight matters more than where we're headed.
	var seen := unit.perception.nearest_visible_enemy()
	if seen == null and unit.team == Unit.Team.OPERATORS and unit.is_trained() and _is_ahead(unit.perception.angle_point, contact.last_position) \
			and not unit.perception.has_line_of_sight(unit.eye_position(), contact.last_position + Vector3.UP * 1.2):
		# Not there yet: the doors and corners on the way come first.
		unit.look_at_point(unit.perception.angle_point)
	else:
		unit.look_at_point(seen.global_position if seen else contact.last_position)
	if unit.has_arrived():
		unit.perception.forget(contact.unit)


## An angle on the way to him, not one that means turning his back on him.
func _is_ahead(angle: Vector3, enemy: Vector3) -> bool:
	if angle == Vector3.INF:
		return false
	var here := Flat.of(unit.global_position)
	return rad_to_deg((Flat.of(angle) - here).angle_to(Flat.of(enemy) - here)) < AHEAD_DEGREES


func exit() -> void:
	unit.stop()
	unit.clear_look()
