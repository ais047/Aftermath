class_name InvestigateAction
extends AIAction
## Go to where an enemy was last seen or reported. Forget it on arrival if
## nothing is there. A trained operator doesn't follow one into a room nobody
## has cleared (he's just been shot at from there, or saw him go in): he goes as
## far as seeing its doorway and holds on it (`_hold_on_room`); clearing it is
## a team's job (AiCommander sends one).

## Late-contract guards coordinate briefly before investigating alone.
const PAIR_LEVEL := 6
const PAIR_RANGE := 10.0
const HOLD_TIME := 1.4
const SEARCH_PAIR := 2
const AHEAD_DEGREES := 60.0
## Once after one man, he stays after him: another report only takes him off
## it if that one is this much nearer (share of the distance), or his own man's
## trail has gone this cold (s). Otherwise reports of two men in turn send him
## one way, then the other.
const SWITCH_NEARER := 0.6
const COLD := 8.0

var _hold_until := 0.0
var weight := 0.3
var _contact: Perception.Contact
var _destination := Vector3.INF


func _init(p_unit: Unit, p_weight := 0.3) -> void:
	super(p_unit)
	needs = Needs.WALK
	label = "Investigate"
	weight = p_weight


func score() -> float:
	# Hiders stay hidden and let the searchers come to them.
	if unit.crouching or unit.orders_only or not unit.is_threat():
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
	var contact := _target()
	if contact == null:
		return
	if unit.time < _hold_until:
		label = "Cover partner"
		unit.stop()
		unit.look_at_point(contact.last_position)
		return
	label = "Investigate"
	if _hold_on_room(contact):
		return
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


## The contact is in a room that isn't clear and he isn't in it: walk on till
## he sees a doorway into it, then stop and cover that. True while holding.
func _hold_on_room(contact: Perception.Contact) -> bool:
	if unit.team != Unit.Team.OPERATORS or not unit.is_trained() or unit.posture == Posture.Kind.ACTIVE_THREAT:
		return false
	var clearance := ClearanceMap.of(unit)
	if clearance == null:
		return false
	var room := Room.find_at(unit.get_tree().get_nodes_in_group(&"rooms"), contact.last_position + Vector3.UP * 0.2)
	if room == null or clearance.is_clear(room) or room.contains_point(unit.global_position):
		return false
	var eye := unit.eye_position()
	for doorway: Doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
		if (doorway.room_positive != room and doorway.room_negative != room) or doorway.has_closed_door():
			continue
		var opening := doorway.global_position + Vector3.UP * 1.2
		if eye.distance_to(opening) < 12.0 and unit.perception.has_line_of_sight(eye, opening):
			label = "Holding on %s" % (room.display_name if room.display_name else "the room")
			unit.stop()
			_destination = Vector3.INF
			_contact = null
			var seen := unit.perception.nearest_visible_enemy()
			unit.look_at_point(seen.global_position if seen else doorway.global_position + Vector3.UP * 1.2)
			return true
	return false


## Who he's after: the one he already was, while that's still a lead, unless a
## much nearer one turns up (SWITCH_NEARER) or the trail has gone cold (COLD).
func _target() -> Perception.Contact:
	var latest := unit.perception.latest_unseen_contact()
	var mine := _contact
	if mine == null or mine.visible or mine.unit.is_dead or unit.perception.contacts.get(mine.unit) != mine:
		return latest
	if latest == null or latest == mine or unit.time - mine.last_seen > COLD:
		return latest if latest else mine
	var here := unit.global_position
	if here.distance_to(latest.last_position) < here.distance_to(mine.last_position) * SWITCH_NEARER:
		return latest
	return mine


## An angle on the way to him, not one that means turning his back on him.
func _is_ahead(angle: Vector3, enemy: Vector3) -> bool:
	if angle == Vector3.INF:
		return false
	var here := Flat.of(unit.global_position)
	return rad_to_deg((Flat.of(angle) - here).angle_to(Flat.of(enemy) - here)) < AHEAD_DEGREES


func exit() -> void:
	unit.stop()
	unit.clear_look()
