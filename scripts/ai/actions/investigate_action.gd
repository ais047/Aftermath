class_name InvestigateAction
extends AIAction
## Go to where an enemy was last seen or reported. Forget it on arrival if
## nothing is there.

var weight := 0.3
var _contact: Perception.Contact
var _destination := Vector3.INF


func _init(p_unit: Unit, p_weight := 0.3) -> void:
	super(p_unit)
	label = "Investigate"
	weight = p_weight


func score() -> float:
	# Hiders stay hidden and let the searchers come to them.
	if unit.crouching:
		return 0.0
	return weight if unit.perception.latest_unseen_contact() else 0.0


func enter() -> void:
	_contact = null
	_destination = Vector3.INF


func tick(_delta: float) -> void:
	var contact := unit.perception.latest_unseen_contact()
	if contact == null:
		return
	# Re-plan only for a new contact or one that has moved: gunfire reports
	# update positions constantly, and re-pathing every frame jitters in place.
	if contact != _contact or _destination.distance_to(contact.last_position) > 1.0:
		_contact = contact
		_destination = contact.last_position
		unit.go_to(_destination)
	# An enemy in sight matters more than where we're headed.
	var seen := unit.perception.nearest_visible_enemy()
	unit.look_at_point(seen.global_position if seen else contact.last_position)
	if unit.has_arrived():
		unit.perception.forget(contact.unit)


func exit() -> void:
	unit.stop()
	unit.clear_look()
