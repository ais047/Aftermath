class_name Perception
extends Node
## What a unit knows about enemies: who it can see right now, and where it
## last saw (or was told about) the ones it can't.

signal contact_spotted(enemy: Unit)

## Collision layers that block sight. Units don't block each other's view.
const SIGHT_MASK := 1


class Contact:
	var unit: Unit
	## When it most recently came into view. Used for reaction time.
	var first_seen := 0.0
	var last_seen := 0.0
	## Last time actually in sight (reports and sounds don't count).
	var last_sighted := -1000.0
	var last_position := Vector3.ZERO
	var visible := false


@export var view_distance := 30.0
@export var fov_degrees := 130.0
## Within this distance enemies are noticed in any direction.
@export var awareness_radius := 2.5
@export var scan_interval := 0.1
## Seconds an unseen contact is remembered.
@export var memory_duration := 12.0
## Gunfire within this distance is heard, through walls (see Hearing).
@export var hearing_range := 35.0

## A contact out of sight for less than this keeps its reaction time on reacquire.
const REACQUIRE_GRACE := 0.6

var contacts := {}  # Unit -> Contact
## Nearest unchecked space in sight (operators only, from ClearanceMap).
var has_threat := false
var threat_point := Vector3.ZERO

var _scan_timer := 0.0
var _clearance_timer := 0.0
var _clearance: ClearanceMap

## Seconds between clearance scans; they cost more than enemy scans.
@export var clearance_interval := 0.2

@onready var unit: Unit = get_parent()


func _physics_process(delta: float) -> void:
	if unit.is_dead:
		if _clearance:
			_clearance.release(unit)
		return
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = scan_interval
		_scan()
	if unit.team == Unit.Team.OPERATORS:
		_clearance_timer -= delta
		if _clearance_timer <= 0.0:
			_clearance_timer = clearance_interval
			_scan_clearance()


func _scan_clearance() -> void:
	if _clearance == null:
		_clearance = get_tree().get_first_node_in_group(&"clearance_map") as ClearanceMap
		if _clearance == null:
			return
	var point := _clearance.scan(unit)
	has_threat = point != Vector3.INF
	if has_threat:
		threat_point = point


func _scan() -> void:
	var now := unit.time
	for node in get_tree().get_nodes_in_group(&"units"):
		var other := node as Unit
		if other == null or other == unit or not unit.is_enemy(other):
			continue
		var contact: Contact = contacts.get(other)
		if can_see(other):
			if contact == null:
				contact = _add_contact(other)
			if not contact.visible:
				contact.visible = true
				# Lost from view only a moment ago: still recognised, no new reaction delay.
				if now - contact.last_sighted > REACQUIRE_GRACE:
					contact.first_seen = now
					contact_spotted.emit(other)
			contact.last_seen = now
			contact.last_sighted = now
			contact.last_position = other.global_position
		elif contact:
			contact.visible = false
	for other: Unit in contacts.keys():
		var contact: Contact = contacts[other]
		if not is_instance_valid(other) or other.is_dead or now - contact.last_seen > memory_duration:
			contacts.erase(other)


func can_see(other: Unit) -> bool:
	var to := other.global_position - unit.global_position
	to.y = 0.0
	var distance := to.length()
	if distance > view_distance:
		return false
	if distance > awareness_radius:
		var forward := unit.facing()
		forward.y = 0.0
		if forward.normalized().angle_to(to.normalized()) > deg_to_rad(fov_degrees * 0.5):
			return false
	return has_line_of_sight(unit.eye_position(), other.eye_position())


func has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, SIGHT_MASK)
	return unit.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Tells this unit about an enemy it can't see itself (a squadmate's callout,
## or being shot at).
func report_contact(enemy: Unit, position: Vector3) -> void:
	if enemy.is_dead:
		return
	var contact: Contact = contacts.get(enemy)
	if contact == null:
		contact = _add_contact(enemy)
	if not contact.visible:
		contact.last_position = position
		contact.last_seen = unit.time


func forget(enemy: Unit) -> void:
	contacts.erase(enemy)


## The nearest visible enemy this unit has had time to react to.
func best_target() -> Unit:
	var best: Unit = null
	var best_distance := INF
	var reaction := unit.data.reaction_time()
	for contact: Contact in contacts.values():
		if not contact.visible or contact.unit.is_dead or unit.time - contact.first_seen < reaction:
			continue
		var distance := unit.global_position.distance_squared_to(contact.unit.global_position)
		if distance < best_distance:
			best = contact.unit
			best_distance = distance
	return best


func nearest_visible_enemy() -> Unit:
	var best: Unit = null
	var best_distance := INF
	for contact: Contact in contacts.values():
		if contact.visible and not contact.unit.is_dead:
			var distance := unit.global_position.distance_squared_to(contact.unit.global_position)
			if distance < best_distance:
				best = contact.unit
				best_distance = distance
	return best


func has_visible_enemy() -> bool:
	for contact: Contact in contacts.values():
		if contact.visible:
			return true
	return false


## The most recently updated contact that isn't in sight right now.
func latest_unseen_contact() -> Contact:
	var latest: Contact = null
	for contact: Contact in contacts.values():
		if contact.visible or contact.unit.is_dead:
			continue
		if latest == null or contact.last_seen > latest.last_seen:
			latest = contact
	return latest


func _add_contact(enemy: Unit) -> Contact:
	var contact := Contact.new()
	contact.unit = enemy
	contacts[enemy] = contact
	return contact
