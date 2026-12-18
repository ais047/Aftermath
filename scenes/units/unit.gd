class_name Unit
extends CharacterBody3D
## A soldier in a mission, operator or hostile. This script is the body:
## movement, facing, health. Decisions live in UnitBrain, senses in
## Perception, shooting in WeaponHandler.

signal died(unit: Unit, killer: Unit)

enum Team { OPERATORS, HOSTILES }
## How a hostile behaves when it can't see anyone. GUARD holds its post;
## ACTIVE_SHOOTER moves between rooms firing (heard, never shown).
enum HostileRole { GUARD, ACTIVE_SHOOTER }

const BASE_SPEED := 4.0
const EYE_HEIGHT := 1.5
## Eye height crouched behind cover: low furniture hides the unit, and it
## can't see over it either.
const CROUCH_EYE_HEIGHT := 0.95
const UNDER_FIRE_WINDOW := 1.5
const TEAM_COLORS := {
	Team.OPERATORS: Color(0.25, 0.5, 0.85),
	Team.HOSTILES: Color(0.8, 0.25, 0.2),
}
const LAYER_WORLD := 1
const LAYER_OPERATORS := 2
const LAYER_HOSTILES := 4

@export var team := Team.OPERATORS
@export var hostile_role := HostileRole.GUARD
## Mission tempo (see Posture). Set by the mission before spawning.
@export var posture := Posture.Kind.DYNAMIC
@export var turn_speed := 10.0
@export var show_debug := true

var data: OperatorData
var loadout: Loadout
var max_health := 100.0
var health := 100.0
var is_dead := false
var kills := 0
## Seconds this unit has been alive in the mission. Pauses with the game.
var time := 0.0
var last_damaged_time := -1000.0
## Took damage (after armor). For stats and tutorial beats.
signal damaged(amount: float, source: Unit)

## Story-safe: health never drops below this (the prologue's player).
var min_health := 0.0
## Out of play: hidden, not thinking, not seen or heard (see set_dormant).
var dormant := false

## Seconds of panic left after breaking under fire, and where it came from.
var panic_until := -1000.0
var panic_source := Vector3.ZERO
## Last time a shot hit or passed close by: suppression (see is_under_fire).
var last_shot_at_time := -1000.0

## Queued move orders (from the player or the squad coordinator), and which
## way to face on reaching each.
var orders: Array[Vector3] = []
var order_facings: Array[Vector3] = []
var has_order: bool:
	get:
		return not orders.is_empty()
var order_position: Vector3:
	get:
		return orders[0] if not orders.is_empty() else global_position
## Direction to face when nothing else needs attention.
var guard_direction := Vector3.FORWARD
## Room-entry task from the CqbCoordinator: { kind, point, face, speed }.
## kind is "stack", "enter" or "hold". Empty when not part of an entry.
var cqb_task: Dictionary = {}
## Speed multiplier set by an action (e.g. a shooter's walk); 0 = none.
var tempo_override := 0.0

## The fire team this operator belongs to, if any (see FireTeam).
var fire_team: FireTeam
## Following the team leader's trail instead of an order of its own.
var following := false
## The room a "clear this room" order is for: the unit stays at its point of
## domination once the entry into it is done (CqbCoordinator).
var order_room: Room
## Number on the squad bar and the 1–0 keys (operators only; 0 = none).
var squad_number := 0

## Working a closed door in the way: { door, method, left, stage }. stage is
## "check" (trying the handle), "open" or "breach". Empty when not.
var door_job: Dictionary = {}
var _door_scan := 0.0
## Stunned by a flashbang or charge until this time (see stun).
var stunned_until := -1000.0
## Hiding crouched behind cover (suspects placed at hide spots): doesn't
## leave the spot to investigate, and stands up only if it has to move.
var crouching := false:
	set(value):
		crouching = value
		if model:
			model.pose = UnitModel.Pose.CROUCH if value else UnitModel.Pose.STAND

var _moving := false
var _has_look_target := false
var _look_target := Vector3.ZERO
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

@onready var visual: Node3D = $Visual
## The figure (built in _ready from team and kit).
var model: UnitModel
## Civilian clothes instead of a uniform (the player in the prologue).
var plain_clothes := false
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var perception: Perception = $Perception
@onready var weapon: WeaponHandler = $WeaponHandler
@onready var brain: UnitBrain = $UnitBrain
@onready var debug_label: Label3D = $DebugLabel
@onready var selection_ring: MeshInstance3D = $SelectionRing


## Call before adding to the tree.
func setup(p_data: OperatorData, p_loadout: Loadout, p_team: Team) -> void:
	data = p_data
	loadout = p_loadout
	team = p_team


func _ready() -> void:
	if data == null:
		data = OperatorData.new()
	if loadout == null:
		loadout = ItemCatalog.starter_loadout()
	add_to_group(&"units")
	collision_layer = LAYER_OPERATORS if team == Team.OPERATORS else LAYER_HOSTILES
	collision_mask = LAYER_WORLD | LAYER_OPERATORS | LAYER_HOSTILES
	_build_model()
	debug_label.visible = show_debug
	if team == Team.HOSTILES and hostile_role == HostileRole.GUARD:
		# Guards only react to fighting close by; they don't leave posts for distant shots.
		perception.hearing_range = 12.0
	weapon.setup(loadout.primary, loadout.secondary)
	weapon.weapon_changed.connect(model.show_weapon)
	brain.setup()


func _physics_process(delta: float) -> void:
	time += delta
	var horizontal := Vector3.ZERO
	if not door_job.is_empty():
		_work_door(delta)
	elif _moving:
		_door_scan -= delta
		if _door_scan <= 0.0:
			_door_scan = 0.1
			var door := _door_in_path()
			if door and not _team_on_door(door):
				_start_door_job(door)
	if crouching and _moving:
		crouching = false
	if _moving and door_job.is_empty():
		if nav_agent.is_navigation_finished():
			_moving = false
		else:
			var to_next := nav_agent.get_next_path_position() - global_position
			to_next.y = 0.0
			if to_next.length_squared() > 0.0001:
				horizontal = to_next.normalized() * move_speed()
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()
	_update_facing(delta, horizontal)
	if show_debug:
		# Just who it is; what they're doing is on the squad bar.
		debug_label.text = data.callsign if squad_number == 0 else "%d %s" % [squad_number % 10, data.callsign]


# --- Movement and facing --------------------------------------------------------

func move_speed() -> float:
	var skill := lerpf(0.8, 1.2, data.mobility / 100.0)
	var burden := clampf(1.0 - loadout.total_weight() * 0.02 * lerpf(1.2, 0.6, data.mobility / 100.0), 0.5, 1.0)
	return BASE_SPEED * skill * burden * tempo()


## Speed multiplier from the situation: an entry task's pace, or the
## posture's cautious pace near unchecked space, or its open pace.
func tempo() -> float:
	if tempo_override > 0.0:
		return tempo_override
	if not cqb_task.is_empty():
		return cqb_task.speed
	var settings := Posture.settings(posture)
	return settings.cautious_speed if perception.has_threat else settings.open_speed


func go_to(point: Vector3) -> void:
	# Somewhere else now: the door in the old path may not be in the new one.
	if not door_job.is_empty() and nav_agent.target_position.distance_to(point) > 0.5:
		door_job = {}
	nav_agent.target_position = point
	_moving = true


func stop() -> void:
	_moving = false
	door_job = {}


func has_arrived() -> bool:
	return not _moving or nav_agent.is_navigation_finished()


func look_at_point(point: Vector3) -> void:
	_look_target = point
	_has_look_target = true


func clear_look() -> void:
	_has_look_target = false


## Turns the body to face a world direction; instant skips the turn animation.
func face_direction(direction: Vector3, instant := false) -> void:
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	guard_direction = direction.normalized()
	if instant:
		visual.rotation.y = atan2(-direction.x, -direction.z)


func facing() -> Vector3:
	return -visual.global_basis.z


func is_facing(point: Vector3, tolerance_degrees: float) -> bool:
	var to := point - global_position
	to.y = 0.0
	var forward := facing()
	forward.y = 0.0
	if to.length_squared() < 0.0001:
		return true
	return forward.normalized().angle_to(to.normalized()) <= deg_to_rad(tolerance_degrees)


func _update_facing(delta: float, horizontal: Vector3) -> void:
	var direction: Vector3
	if not door_job.is_empty():
		direction = (door_job.door as Door).global_position - global_position
	elif _has_look_target:
		direction = _look_target - global_position
	elif horizontal.length_squared() > 0.01:
		direction = horizontal
	else:
		direction = guard_direction
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	var yaw := atan2(-direction.x, -direction.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, yaw, 1.0 - exp(-turn_speed * delta))


# --- Orders ---------------------------------------------------------------------

## Sends the unit to a point. queued adds it after the existing orders instead
## of replacing them. facing_direction is the way to face on arrival; zero
## means "the way you were heading".
func give_order(point: Vector3, facing_direction := Vector3.ZERO, queued := false) -> void:
	following = false
	if not queued:
		orders.clear()
		order_facings.clear()
		order_room = null
		# A new order from the player overrides any room entry in progress.
		cqb_task = {}
	if facing_direction == Vector3.ZERO:
		var from: Vector3 = orders.back() if not orders.is_empty() else global_position
		facing_direction = point - from
	orders.append(point)
	order_facings.append(facing_direction)


## Starts trailing the team leader (FireTeam sets the points).
func follow_team() -> void:
	orders.clear()
	order_facings.clear()
	cqb_task = {}
	order_room = null
	following = true


## The team's next spot for this follower. Keeps any room entry in progress.
func follow_point(point: Vector3, facing_direction: Vector3) -> void:
	orders.clear()
	order_facings.clear()
	orders.append(point)
	order_facings.append(facing_direction)


func clear_orders() -> void:
	orders.clear()
	order_facings.clear()
	cqb_task = {}
	stop()


## Removes the last queued waypoint (undo). Stops if none are left.
func remove_last_order() -> void:
	if orders.is_empty():
		return
	orders.pop_back()
	order_facings.pop_back()
	if orders.is_empty():
		cqb_task = {}
		stop()


## Called on reaching (or giving up on) the current order.
func complete_order() -> void:
	if orders.is_empty():
		return
	orders.pop_front()
	var facing_direction: Vector3 = order_facings.pop_front()
	if orders.is_empty():
		stop()
		face_direction(facing_direction)


## What the unit is doing, for the squad bar: its action, or the door job.
func activity() -> String:
	if not door_job.is_empty():
		return Breach.LABELS[door_job.method] if door_job.stage != "check" else "Check door"
	var doing := brain.current_label()
	if weapon.is_switching():
		return "%s · %s" % [doing, "Pistol!" if weapon.is_drawing_secondary() else "Sling pistol"]
	if weapon.is_reloading() and not doing.begins_with("Reload"):
		return "%s · Reloading" % doing
	return doing


func set_selected(selected: bool) -> void:
	selection_ring.visible = selected


## Tints the disc under the unit (fire team colour, or the side's colour).
func set_disc_color(color: Color) -> void:
	var disc := get_node_or_null(^"TeamDisc") as MeshInstance3D
	if disc:
		(disc.material_override as StandardMaterial3D).albedo_color = Color(color, 0.45)


# --- Doors ----------------------------------------------------------------------

## The first closed door the path crosses within reach, or null.
func _door_in_path() -> Door:
	var doors := get_tree().get_nodes_in_group(&"doors")
	if doors.is_empty():
		return null
	var points: Array[Vector3] = [global_position]
	var path := nav_agent.get_current_navigation_path()
	for i in range(nav_agent.get_current_navigation_path_index(), path.size()):
		points.append(path[i])
	var reach := 1.3
	for i in points.size() - 1:
		var a := Vector3(points[i].x, 0.0, points[i].z)
		var b := Vector3(points[i + 1].x, 0.0, points[i + 1].z)
		var length := a.distance_to(b)
		if length > reach:
			b = a + (b - a) * (reach / length)
		for node in doors:
			var door := node as Door
			if not door.is_open and door.doorway.crossing_side(a, b) != 0.0:
				return door
		reach -= length
		if reach <= 0.0:
			break
	return null


## A room entry is already working this door: leave it to them.
func _team_on_door(door: Door) -> bool:
	if team != Team.OPERATORS:
		return false
	var cqb := get_tree().get_first_node_in_group(&"cqb_coordinator") as CqbCoordinator
	return cqb != null and cqb.is_handling(door.doorway)


func _start_door_job(door: Door) -> void:
	# Hostiles have the keys; operators try the handle before deciding.
	if team == Team.HOSTILES or not door.locked:
		door_job = {door = door, method = Breach.Method.OPEN, left = Breach.WORK_TIME[Breach.Method.OPEN], stage = "open"}
	else:
		door_job = {door = door, method = Breach.Method.OPEN, left = Breach.CHECK_TIME, stage = "check"}


func _work_door(delta: float) -> void:
	var door: Door = door_job.door
	if not is_instance_valid(door) or door.is_open:
		door_job = {}
		return
	door_job.left -= delta
	if door_job.left > 0.0:
		return
	match door_job.stage:
		"check":
			var choice := Breach.choose([self] as Array[Unit], posture)
			door_job.method = choice[1]
			door_job.stage = "breach"
			door_job.left = Breach.WORK_TIME[door_job.method]
		_:
			if Breach.perform(self, door, door_job.method):
				door_job = {}
			else:
				door_job.left = Breach.WORK_TIME[door_job.method]


# --- Stun -----------------------------------------------------------------------

## Flashed or caught by a charge: can't fight or move for a while. Composure
## shortens it.
func stun(seconds: float) -> void:
	if is_dead:
		return
	var duration := seconds * lerpf(1.3, 0.6, data.composure / 100.0)
	stunned_until = maxf(stunned_until, time + duration)
	brain.think_now()


func is_stunned() -> bool:
	return time < stunned_until


## Aim at what most needs watching when not shooting: the nearest unchecked
## space in sight (see ClearanceMap), else a known enemy's last position.
func watch_threats() -> void:
	if perception.has_threat:
		look_at_point(perception.threat_point)
		return
	var contact := perception.latest_unseen_contact()
	if contact and global_position.distance_to(contact.last_position) < 12.0:
		look_at_point(contact.last_position)
	else:
		clear_look()


# --- Combat ---------------------------------------------------------------------

func eye_position() -> Vector3:
	return global_position + Vector3.UP * (CROUCH_EYE_HEIGHT if crouching else EYE_HEIGHT)


func is_enemy(other: Unit) -> bool:
	return other.team != team


## Hit or near-missed recently. Composure decides how much this costs in
## accuracy (WeaponHandler.hit_chance).
func is_under_fire() -> bool:
	return time - last_shot_at_time < UNDER_FIRE_WINDOW


## A shot at this unit, hit or miss: suppresses it, and lets it hear where
## the shot came from.
func notice_shot(source: Unit) -> void:
	last_shot_at_time = time
	if source and not is_dead:
		perception.report_contact(source, source.global_position)


func apply_damage(amount: float, source: Unit) -> void:
	if is_dead:
		return
	var protection := loadout.armor.protection if loadout.armor else 0.0
	var taken := amount * (1.0 - protection)
	if min_health > 0.0:
		taken = minf(taken, maxf(health - min_health, 0.0))
	health -= taken
	damaged.emit(taken, source)
	last_damaged_time = time
	last_shot_at_time = time
	# A hit throws off your aim: re-acquire before the next shot.
	weapon.flinch()
	_check_panic(source)
	if source:
		perception.report_contact(source, source.global_position)
	if health <= 0.0:
		die(source)


func _build_model() -> void:
	model = UnitModel.new()
	model.unit = self
	visual.add_child(model)
	var preset := UnitModel.Preset.HOSTILE
	if team == Team.OPERATORS:
		preset = UnitModel.Preset.PLAIN_CLOTHES if plain_clothes else UnitModel.Preset.OPERATOR
	model.build(preset, loadout)
	if crouching:
		model.pose = UnitModel.Pose.CROUCH
	# A faint disc in the team colour, so sides read at a glance from above.
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.42
	mesh.bottom_radius = 0.42
	mesh.height = 0.01
	mesh.radial_segments = 20
	disc.name = "TeamDisc"
	disc.mesh = mesh
	disc.position.y = 0.025
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var color: Color = TEAM_COLORS[team]
	color.a = 0.35
	material.albedo_color = color
	disc.material_override = material
	add_child(disc)


## Takes the unit out of play (or back in): hidden, frozen, and out of the
## "units" group so nobody sees, hears or targets it. A dormant hostile still
## counts as alive, so the mission isn't won while it waits.
func set_dormant(value: bool) -> void:
	dormant = value
	visible = not value
	process_mode = Node.PROCESS_MODE_DISABLED if value else Node.PROCESS_MODE_INHERIT
	if value:
		remove_from_group(&"units")
		collision_layer = 0
	else:
		add_to_group(&"units")
		collision_layer = LAYER_OPERATORS if team == Team.OPERATORS else LAYER_HOSTILES


func is_panicking() -> bool:
	return time < panic_until


## Active shooters may break when hit: the lower their composure, the likelier.
func _check_panic(source: Unit) -> void:
	if hostile_role != HostileRole.ACTIVE_SHOOTER or source == null or is_panicking() or health <= 0.0:
		return
	if randf() < 0.6 * (1.0 - data.composure / 100.0):
		panic_until = time + randf_range(2.5, 4.0)
		panic_source = source.global_position


func die(killer: Unit) -> void:
	is_dead = true
	health = 0.0
	stop()
	set_selected(false)
	remove_from_group(&"units")
	collision_layer = 0
	collision_mask = LAYER_WORLD
	set_physics_process(false)
	visual.rotation.x = -PI / 2.0
	visual.position.y = 0.14
	$TeamDisc.hide()
	debug_label.text = "%s\nKIA" % data.callsign
	if killer:
		killer.kills += 1
	died.emit(self, killer)
	Events.unit_killed.emit(self, killer)
