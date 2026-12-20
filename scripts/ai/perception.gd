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
	## The gun was already on the spot when he came into view.
	var expected := false
	## He was first seen out of the corner of the eye.
	var sideways := false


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
## Reaction time left when he steps into an angle being held (this close to
## where the gun points), worst Tactics to best, and the share of it before starting to turn.
const EXPECTED_MIN := 0.9
const EXPECTED_MAX := 0.5
const EXPECTED_DEGREES := 12.0
## Going into a room he's ready for someone anywhere in front of him.
const ENTERING_DEGREES := 35.0
const READY_TASKS: Array[String] = ["enter", "slice"]
## Out of the corner of the eye: this far round to each side (degrees), up to this
## far off (m), and it takes this much longer to sink in, worst Tactics to best.
const CORNER_OF_EYE := 105.0
const CORNER_RANGE := 11.0
const CORNER_SLOW_MAX := 2.2
const CORNER_SLOW_MIN := 1.4
const NOTICED := 0.4
## best_target() is worked out this often (s), and what weighs in it (m).
const TARGET_INTERVAL := 0.05
const STICK := 2.5
const AIMED_AT_US := 2.0
const BLOCKED_LINE := 6.0
const TAKEN := 4.0

var contacts := {}  # Unit -> Contact
## Nearest unchecked space in sight (operators only, from ClearanceMap).
var has_threat := false
var threat_point := Vector3.ZERO
## The angle this operator is covering (AngleWatch), or INF.
var angle_point := Vector3.INF

var _target: Unit
var _target_time := -1.0
var _was_ready := false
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
	# Act the moment it has sunk in, not at the next scheduled thought.
	var ready := noticed() != null
	if ready and not _was_ready:
		unit.brain.think_now()
	_was_ready = ready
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
	angle_point = _clearance.angles.pick(unit, point)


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
					var ready: bool = unit.cqb_task.get("kind", "") in READY_TASKS and unit.is_trained()
					contact.expected = unit.is_facing(other.global_position, ENTERING_DEGREES if ready else EXPECTED_DEGREES)
					contact.sideways = degrees_off(other) > fov_degrees * 0.5
					contact_spotted.emit(other)
			contact.last_seen = now
			contact.last_sighted = now
			contact.last_position = other.global_position
		elif contact:
			contact.visible = false
	for other: Unit in contacts.keys():
		var contact: Contact = contacts[other]
		# Out of the "units" group: dead, cuffed or gone.
		if not is_instance_valid(other) or other.is_dead or not other.is_in_group(&"units") \
				or now - contact.last_seen > memory_duration:
			contacts.erase(other)


func can_see(other: Unit) -> bool:
	var to := other.global_position - unit.global_position
	to.y = 0.0
	var distance := to.length()
	if distance > view_distance:
		return false
	if distance > awareness_radius:
		if degrees_off(other) > (CORNER_OF_EYE if distance < CORNER_RANGE else fov_degrees * 0.5):
			return false
	return has_line_of_sight(unit.eye_position(), other.eye_position())


## How far round from where the unit faces someone is (degrees).
func degrees_off(other: Unit) -> float:
	return rad_to_deg(Flat.of(unit.facing()).angle_to(Flat.of(other.global_position - unit.global_position)))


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


## The enemy to shoot: in sight for longer than it takes this unit to react.
## Nearest first, but whoever is on their feet before whoever is down, a target
## already being aimed at before a marginally better one (swapping costs the
## aim), and one that's pointing a gun this way sooner. Tactics adds teamwork:
## leave a target a teammate has if there's another, and prefer one with no
## teammate in the line of fire.
func best_target() -> Unit:
	if unit.time - _target_time < TARGET_INTERVAL and is_instance_valid(_target) and _target.is_threat() \
			and contacts.has(_target) and contacts[_target].visible:
		return _target
	_target_time = unit.time
	var ready: Array[Unit] = []
	for contact: Contact in contacts.values():
		if contact.visible and contact.unit.is_threat() and unit.time - contact.first_seen >= reaction_to(contact):
			ready.append(contact.unit)
	# A hostile doesn't waste rounds on someone on the floor while he knows of
	# others still up. (Operators do keep shooting until he stops being a threat.)
	if unit.team == Unit.Team.HOSTILES and contacts.values().any(func(c: Contact) -> bool:
			return is_instance_valid(c.unit) and c.unit.is_threat() and not c.unit.is_down()):
		ready = ready.filter(func(enemy: Unit) -> bool: return not enemy.is_down())
	var best: Unit = null
	var best_cost := INF
	for enemy in ready:
		var cost := _target_cost(enemy) if ready.size() > 1 else 0.0
		if cost < best_cost:
			best = enemy
			best_cost = cost
	_target = best
	return best


func is_targeting(enemy: Unit) -> bool:
	return _target == enemy


## Enough teammates have this enemy already (AngleWatch.is_spoken_for).
func leaves_to_others(enemy: Unit, at: Vector3) -> bool:
	return unit.team == Unit.Team.OPERATORS and _clearance != null and _clearance.angles.is_spoken_for(unit, enemy, at)


## Metres, adjusted: lower is better.
func _target_cost(enemy: Unit) -> float:
	var cost := unit.global_position.distance_to(enemy.global_position)
	if enemy.is_down():
		cost += 100.0
	if enemy == _target:
		cost -= STICK
	if enemy.is_facing(unit.global_position, 20.0):
		cost -= AIMED_AT_US
	var teamwork := unit.data.tactics / 100.0
	if unit.weapon.friend_in_line(enemy.global_position):
		cost += BLOCKED_LINE * teamwork
	for mate in unit.teammates():
		if mate.perception._target == enemy:
			cost += TAKEN * teamwork
	return cost


## Seconds from an enemy coming into view to being able to act on him. Less if
## the gun was already pointing there: that's what holding an angle is for.
func reaction_to(contact: Contact) -> float:
	var slow := lerpf(CORNER_SLOW_MAX, CORNER_SLOW_MIN, unit.data.tactics / 100.0) if contact.sideways else 1.0
	return unit.data.reaction_time() * unit.status.slowness() * slow * (lerpf(EXPECTED_MIN, EXPECTED_MAX, unit.data.tactics / 100.0) if contact.expected else 1.0)


## Someone has come into view and it's sinking in: time to turn to him, though
## not yet to shoot.
func noticed() -> Unit:
	var best: Unit = null
	var nearest := INF
	for contact: Contact in contacts.values():
		if contact.visible and contact.unit.is_threat() and unit.time - contact.first_seen >= reaction_to(contact) * NOTICED:
			var distance := unit.global_position.distance_squared_to(contact.unit.global_position)
			if distance < nearest:
				best = contact.unit
				nearest = distance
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


## An armed threat in sight (a fugitive who isn't fighting doesn't count).
func has_visible_enemy() -> bool:
	for contact: Contact in contacts.values():
		if contact.visible and contact.unit.is_threat():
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
