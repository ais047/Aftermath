class_name Unit
extends CharacterBody3D
## A soldier in a mission, operator or hostile. This script is the body:
## movement, facing, health. Decisions live in UnitBrain, senses in
## Perception, shooting in WeaponHandler.

signal died(unit: Unit, killer: Unit)
## A suspect surrendered, ran, fought, was cuffed or got away.
signal custody_changed(unit: Unit)
## A fugitive slipped a tackle.
signal broke_free

enum Team { OPERATORS, HOSTILES }
## How a hostile behaves when it can't see anyone. GUARD holds its post;
## ACTIVE_SHOOTER moves between rooms firing (heard, never shown);
## FUGITIVE hides, and when found surrenders, runs or (rarely) fights
## (FugitiveAction).
enum HostileRole { GUARD, ACTIVE_SHOOTER, FUGITIVE }
## A fugitive's situation. Only FIGHTING makes one a threat: operators don't
## shoot someone who is running or has given up.
enum Custody { FREE, SURRENDERED, FLEEING, FIGHTING, IN_CUSTODY, ESCAPED }

## Metres a second at full pace, for everyone. Methodical teams walk at well
## under this (Posture); only a rush goes over it.
const BASE_SPEED := 2.7
## How fast people get going and pull up (m/s²).
const SPEED_UP := 7.0
const SLOW_DOWN := 14.0
## How fast a body with a gun up comes round (degrees/s), worst Reflexes to best:
## looking about, and with an enemy in sight or shooting at them. Getting the
## turn going and stopping it takes time too (degrees/s²).
const TURN_MIN := 130.0
const TURN_MAX := 190.0
const FIGHT_TURN_MIN := 180.0
const FIGHT_TURN_MAX := 400.0
const TURN_UP := 1000.0
## Past this far off (degrees) a turn under way carries on round the way it's going.
const ROUND_ANYWAY := 150.0
const EYE_HEIGHT := 1.5
## Eye height crouched behind cover: low furniture hides the unit, and it
## can't see over it either.
const CROUCH_EYE_HEIGHT := 0.95
const DOWN_EYE_HEIGHT := 0.45
## Tactics from which they work as a team: bounds, held doors, split angles.
const TRAINED := 50
const UNDER_FIRE_WINDOW := 1.5
## Rushing pace in the open, from the worst Cardio to the best.
const SPRINT_MIN := 1.15
const SPRINT_MAX := 1.4
## This close to a known enemy a rush slows to a fast walk, weapon up.
const RUSH_CLOSE := 5.0
const RUSH_CLOSE_PACE := 0.95
## Reloading on the run instead of stopping.
const RUSH_RELOAD_PACE := 0.65
## Seconds to shoulder through an unlocked door, or find it's locked, at a run.
const RUSH_DOOR_TIME := 0.12
## Close enough to be handed a tool (m).
const TOOL_REACH := 3.5
## The same for lockpicks in a quiet rush: the others are strung out behind him.
const PICK_REACH := 9.0
const TEAM_COLORS := {
	Team.OPERATORS: Color(0.25, 0.5, 0.85),
	Team.HOSTILES: Color(0.8, 0.25, 0.2),
}
## Teammates closer than this (m) shuffle apart; standing ones put up with a
## little less, so a stack doesn't fidget.
const ELBOW_ROOM := 0.65
const ELBOW_ROOM_STANDING := 0.6
## Just standing about, with no place in a stack or an entry to keep.
const ELBOW_ROOM_IDLE := 0.85
## This much too close (m) is a full push.
const ELBOW_PRESS := 0.3
## How fast they step aside, and the most it slows someone behind a teammate
## going the same way (share of their pace).
const STEP_ASIDE := 1.8
const FILE_BRAKE := 0.6
## Caught on a corner this long (s): plan the path again from here.
const SNAG_TIME := 0.3
## A teammate's line of fire this close ahead (m) is waited for, this long (s) at
## most, unless he's already this near it (m).
const LANE_AHEAD := 0.9
const LANE_WIDTH := 0.4
const LANE_WAIT := 2.0
const LAYER_WORLD := 1
const LAYER_OPERATORS := 2
const LAYER_HOSTILES := 4

@export var team := Team.OPERATORS
@export var hostile_role := HostileRole.GUARD
## Mission tempo (see Posture). Set by the mission before spawning. An order
## with an approach of its own overrides it until it's done.
@export var posture := Posture.Kind.DYNAMIC:
	get:
		return Posture.APPROACH_KIND.get(approach, posture)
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
## Has run a 1:1 mockup of this raid: less wary of what's round the corner.
var rehearsed := false
## Fugitives and surrendered guards.
var custody := Custody.FREE

var nerve := Nerve.new()
## Where they've been hit (see Wounds).
var wounds := Wounds.new()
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
## For a hallway order: clear only around this point (INF: the whole room).
var order_area := Vector3.INF
## The doorway the player picked to go in through, until the entry starts.
var order_door: Doorway
## How the player wants the current order done (Posture.Approach).
var approach := Posture.Approach.AUTO
## Ordered to rush (the RUSH switch, or a double right-click): sprint, no
## stacking, straight in.
var rushing: bool:
	get:
		return Posture.is_rush(approach)
## Story: only goes where it's told, never to the gunfire by itself.
var orders_only := false
## Story: an active shooter who stays put and silent until the scene needs him.
var staged := false
## Number on the squad bar and the 1–0 keys (operators only; 0 = none).
var squad_number := 0
## Assigned before spawning a MOUT operator; it picks their look. -1: by callsign.
var practice_slot := -1

## Working a closed door in the way: { door, method, left, stage }. stage is
## "check" (trying the handle), "open" or "breach". Empty when not.
var door_job: Dictionary = {}
var _door_scan := 0.0
var _snagged := 0.0
var _lane_wait := 0.0
## Stunned by a flashbang or charge until this time (see stun).
var stunned_until := -1000.0
## Flashed, hit, startled: passing effects still wearing off.
var status := Status.new()
var _status_label: Label3D
## Where the last shot at this unit came from.
var _shot_from := Vector3.INF
var _shot_by: Unit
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
## How fast the body is turning now (radians/s, with its direction).
var _turn_rate := 0.0
## Where the body is turning to (yaw).
var _turn_goal := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

@onready var visual: Node3D = $Visual
## The figure (built in _ready from team and kit).
var model: UnitModel
## Civilian clothes instead of a uniform (the player in the prologue).
var plain_clothes := false
## What a hostile may look like (HostileTypeData.looks); empty for anyone.
var looks: Array[String] = []
## Blue gun and paint rounds. Enough hits and they're out: they play dead where
## they are.
var training := false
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
	# Teammates aren't solid to each other: one standing in a doorway would
	# hold up everyone behind. They make room instead (_make_room).
	collision_mask = LAYER_WORLD | (LAYER_HOSTILES if team == Team.OPERATORS else LAYER_OPERATORS)
	_build_model()
	debug_label.visible = show_debug
	_make_status_label()
	if team == Team.HOSTILES and hostile_role == HostileRole.GUARD:
		# Guards only react to fighting close by; they don't leave posts for distant shots.
		perception.hearing_range = 12.0
	weapon.setup(loadout.primary, loadout.secondary)
	weapon.weapon_changed.connect(model.show_weapon)
	weapon.fired.connect(model.recoil)
	damaged.connect(model.flinch)
	if team == Team.OPERATORS:
		perception.contact_spotted.connect(_call_contact)
	nerve.setup(data)
	brain.setup()


func _physics_process(delta: float) -> void:
	time += delta
	nerve.update(self, delta)
	status.recover(delta, nerve.supported)
	_update_status_label()
	if wounds.recover(delta, nerve.supported):
		brain.think_now()
	# A hit rocks the body back. A near miss only dips the shoulders.
	visual.rotation.x = -0.38 * nerve.stagger / Nerve.STAGGER
	visual.position.y = -0.22 * nerve.hesitate / Nerve.DUCK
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
			# Off the navmesh (a hide spot tucked behind furniture): step back
			# onto it first, or the path never gets going.
			var onto := floor_beside() - global_position
			onto.y = 0.0
			if onto.length_squared() > 0.3 * 0.3:
				to_next = onto
			if to_next.length_squared() > 0.0001:
				horizontal = to_next.normalized() * move_speed()
	if nerve.stagger > 0.0 or nerve.hesitate > 0.0 or is_down() or _waits_for_shooter(horizontal, delta):
		horizontal = Vector3.ZERO
	else:
		horizontal = _make_room(horizontal)
		var now := Vector3(velocity.x, 0.0, velocity.z)
		var change := SPEED_UP if horizontal.length() > now.length() else SLOW_DOWN
		horizontal = now.move_toward(horizontal, change * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()
	if _moving and is_on_wall() and horizontal.length() > 0.5 and get_real_velocity().length() < horizontal.length() * 0.3:
		_snagged += delta
		if _snagged > SNAG_TIME:
			_snagged = 0.0
			nav_agent.target_position = nav_agent.target_position
	else:
		_snagged = 0.0
	_update_facing(delta, horizontal if _moving else Vector3.ZERO)
	if show_debug:
		# Just who it is; what they're doing is on the squad bar.
		debug_label.text = data.callsign if squad_number == 0 else "%d %s" % [squad_number % 10, data.callsign]
		if Mind.show and brain.mind and brain.mind.reason:
			debug_label.text += "\n" + brain.mind.reason


## A small tag above the name. As its child it's hidden whenever the name is.
func _make_status_label() -> void:
	_status_label = Label3D.new()
	_status_label.position.y = 0.28
	_status_label.pixel_size = debug_label.pixel_size
	_status_label.billboard = debug_label.billboard
	_status_label.no_depth_test = true
	_status_label.font_size = 18
	_status_label.outline_size = 6
	debug_label.add_child(_status_label)


func _update_status_label() -> void:
	var kind := status.worst()
	if is_dead or kind < 0:
		_status_label.text = ""
		return
	_status_label.text = Status.NAMES[kind]
	var fade := 0.35 + 0.65 * status.strength(kind as Status.Kind)
	_status_label.modulate = Color(Status.COLORS[kind], fade)
	_status_label.outline_modulate = Color(0.0, 0.0, 0.0, fade)


## Adjusts a step so teammates don't end up inside each other. Someone walking
## goes round and is never stopped; someone standing is nudged out of the way.
func _make_room(step: Vector3) -> Vector3:
	var walking := step.length_squared() > 0.01
	var ahead := step.normalized()
	var reach := ELBOW_ROOM if walking else ELBOW_ROOM_STANDING if not cqb_task.is_empty() or not door_job.is_empty() or brain.current is ApprehendAction else ELBOW_ROOM_IDLE
	var push := Vector3.ZERO
	var brake := 0.0
	for other in teammates():
		var away := global_position - other.global_position
		away.y = 0.0
		var gap := away.length()
		if gap >= reach:
			continue
		# Right on top of each other: any direction, opposite for each.
		away = away / gap if gap > 0.01 else Vector3.RIGHT * (1.0 if get_index() > other.get_index() else -1.0)
		var press := minf((reach - gap) / ELBOW_PRESS, 1.0)
		if walking and away.dot(ahead) < 0.0:
			if other.velocity.dot(ahead) > 0.5:
				# In file: ease off rather than walk into their back.
				brake = maxf(brake, press)
			# Past them on the side there's already more room (right if neither).
			var side := away - ahead * away.dot(ahead)
			away = side.normalized() if side.length() > 0.05 else ahead.cross(Vector3.UP)
		push += away * press
	if push == Vector3.ZERO:
		return step
	push = push.limit_length(1.0) * STEP_ASIDE
	if not walking:
		return push
	return (step * (1.0 - brake * FILE_BRAKE) + push).limit_length(step.length())


## The next step would take him across a teammate's line of fire: trained people
## wait, for a moment. Not in a doorway or when he's being shot at himself.
func _waits_for_shooter(step: Vector3, delta: float) -> bool:
	if step.length_squared() < 0.01 or not is_trained() or is_under_fire() or rushing \
			or cqb_task.get("kind", "") in ["enter", "withdraw"]:
		_lane_wait = maxf(_lane_wait - delta, 0.0)
		return false
	var here := Vector2(global_position.x, global_position.z)
	var ahead := here + Vector2(step.x, step.z).normalized() * LANE_AHEAD
	for mate in teammates():
		var target := mate.perception.best_target() if mate.brain.current is EngageAction else null
		if target == null:
			continue
		var from := Vector2(mate.global_position.x, mate.global_position.z)
		var to := Vector2(target.global_position.x, target.global_position.z)
		if here.distance_to(Geometry2D.get_closest_point_to_segment(here, from, to)) > LANE_WIDTH \
				and Geometry2D.segment_intersects_segment(here, ahead, from, to) != null:
			_lane_wait += delta
			return _lane_wait < LANE_WAIT
	_lane_wait = maxf(_lane_wait - delta * 0.5, 0.0)
	return false


# --- Movement and facing --------------------------------------------------------

func move_speed() -> float:
	var skill := lerpf(0.8, 1.2, data.mobility / 100.0)
	var burden := clampf(1.0 - loadout.total_weight() * 0.02 * lerpf(1.2, 0.6, data.strength / 100.0), 0.5, 1.0)
	var wounded := health < max_health * Nerve.WOUND_THRESHOLD and min_health <= 0.0
	var hurt := minf(Nerve.WOUND_PACE if wounded else 1.0, wounds.pace())
	return BASE_SPEED * skill * burden * tempo() * hurt * (status.pace() if min_health <= 0.0 else 1.0)


## Speed multiplier from the situation: an entry task's pace, or the
## posture's cautious pace near unchecked space, or its open pace.
func tempo() -> float:
	if tempo_override > 0.0:
		return tempo_override
	if is_waiting_on_weapon():
		return 0.0
	if not cqb_task.is_empty():
		return cqb_task.speed
	if posture == Posture.Kind.ACTIVE_THREAT:
		return rush_pace()
	var settings := Posture.settings(posture)
	if not perception.has_threat:
		return settings.open_speed
	return lerpf(settings.cautious_speed, settings.open_speed, 0.5) if rehearsed else settings.cautious_speed


## Sprint to the trouble, then slow enough to shoot on the last few metres.
func rush_pace() -> float:
	if weapon.is_busy():
		return RUSH_RELOAD_PACE
	var contact := perception.latest_unseen_contact()
	if perception.has_visible_enemy() or (contact and global_position.distance_to(contact.last_position) < RUSH_CLOSE):
		return RUSH_CLOSE_PACE
	# Nobody sprints on a shot leg.
	return 1.0 if wounds.legs else lerpf(SPRINT_MIN, SPRINT_MAX, data.cardio / 100.0)


## Reloading or changing weapons with nothing in sight: hold where you are
## rather than walk into unchecked space with the weapon down. A push
## through a doorway doesn't stop (never freeze in the fatal funnel), and
## actions that set tempo_override (cover, a fight on the move) keep going.
## A rush doesn't stop either: it reloads on the run.
func is_waiting_on_weapon() -> bool:
	if not weapon.is_busy() or perception.has_visible_enemy() or posture == Posture.Kind.ACTIVE_THREAT:
		return false
	return cqb_task.is_empty() or cqb_task.kind in ["stack", "clear"]


func go_to(point: Vector3) -> void:
	# Somewhere else now: the door in the old path may not be in the new one.
	if not door_job.is_empty() and nav_agent.target_position.distance_to(point) > 0.5:
		door_job = {}
	nav_agent.target_position = point
	_moving = true


## The nearest walkable floor this unit can step straight out to: its own
## position, unless it is tucked behind furniture off the navmesh. The plain
## closest navmesh point can be on the far side of a wall.
func floor_beside() -> Vector3:
	var map := nav_agent.get_navigation_map()
	var closest := NavigationServer3D.map_get_closest_point(map, global_position)
	if Vector2(closest.x - global_position.x, closest.z - global_position.z).length() <= 0.3:
		return closest
	var best := closest
	var best_distance := INF
	var knee := Vector3.UP * 0.4
	for ring in [0.8, 1.4, 2.0, 2.6]:
		for i in 16:
			var offset := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * float(ring)
			var point := NavigationServer3D.map_get_closest_point(map, global_position + offset)
			var distance := Vector2(point.x - global_position.x, point.z - global_position.z).length()
			if distance < best_distance and perception.has_line_of_sight(
					global_position + knee, Vector3(point.x, global_position.y, point.z) + knee):
				best = point
				best_distance = distance
		if best_distance < INF:
			break
	return best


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
		_turn_rate = 0.0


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
	elif _is_turning_to_fire():
		direction = _shot_from - global_position
	elif _has_look_target:
		direction = _look_target - global_position
	elif horizontal.length_squared() > 0.01:
		direction = horizontal
	else:
		direction = guard_direction
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		_turn_rate = 0.0
		_turn_goal = visual.rotation.y
		return
	_turn_goal = atan2(-direction.x, -direction.z)
	_turn_toward(_turn_goal, delta)


## How far round it still is to where the body is turning (radians, signed).
func turn_left() -> float:
	return angle_difference(visual.rotation.y, _turn_goal)


## The fastest this unit can turn right now (degrees/s).
func turn_limit() -> float:
	var skill := data.reflexes / 100.0
	if is_under_fire() or perception.has_visible_enemy():
		return lerpf(FIGHT_TURN_MIN, FIGHT_TURN_MAX, skill)
	return lerpf(TURN_MIN, TURN_MAX, skill)


## One step of the turn: winds up, and slows in time to stop on the mark.
func _turn_toward(yaw: float, delta: float) -> void:
	var off := angle_difference(visual.rotation.y, yaw)
	if absf(off) > deg_to_rad(ROUND_ANYWAY) and _turn_rate * off < 0.0:
		off -= signf(off) * TAU
	var gain := deg_to_rad(TURN_UP)
	var limit := deg_to_rad(turn_limit())
	var wanted := signf(off) * minf(limit, sqrt(2.0 * gain * absf(off)))
	# Slowing down may take a little more than speeding up, or they'd swing past.
	var easing := absf(wanted) < absf(_turn_rate)
	_turn_rate = move_toward(_turn_rate, wanted, gain * (1.6 if easing else 1.0) * delta)
	var turn := _turn_rate * delta
	if turn * off > 0.0 and absf(turn) >= absf(off):
		turn = off
		_turn_rate = off / delta
	visual.rotation.y = wrapf(visual.rotation.y + turn, -PI, PI)


## Being shot at by someone he can't see comes before whatever he was covering,
## however far off it is. Not for those who have lost it.
func _is_turning_to_fire() -> bool:
	if is_instance_valid(_shot_by) and perception.leaves_to_others(_shot_by, _shot_from):
		return false
	return _shot_from != Vector3.INF and is_under_fire() and min_health <= 0.0 and not orders_only and is_threat() \
			and not is_down() and not is_stunned() and not brain.current is PanicAction and not perception.has_visible_enemy()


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
		order_area = Vector3.INF
		order_door = null
		approach = Posture.Approach.AUTO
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
	order_area = Vector3.INF
	order_door = null
	approach = Posture.Approach.AUTO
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
	order_door = null
	approach = Posture.Approach.AUTO
	cqb_task = {}
	stop()


## Drops the order it's on and moves to the next one, if any.
func remove_first_order() -> void:
	orders.pop_front()
	order_facings.pop_front()


## Removes the last queued waypoint (undo). Stops if none are left.
func remove_last_order() -> void:
	if orders.is_empty():
		return
	orders.pop_back()
	order_facings.pop_back()
	if orders.is_empty():
		order_door = null
		approach = Posture.Approach.AUTO
		cqb_task = {}
		stop()


## Called on reaching (or giving up on) the current order.
func complete_order() -> void:
	if orders.is_empty():
		return
	orders.pop_front()
	var facing_direction: Vector3 = order_facings.pop_front()
	if orders.is_empty():
		# A follower reaches a point on the trail all the time: FireTeam ends
		# its rush when the whole team is there.
		if not following:
			approach = Posture.Approach.AUTO
		stop()
		face_direction(facing_direction)


## What the unit is doing, for the squad bar: its action, or the door job.
func activity() -> String:
	if is_down():
		return "Freaking out" if wounds.freaked else "Knocked down"
	if nerve.stagger > 0:
		return "Staggered"
	if nerve.stage != Nerve.Stage.STEADY:
		return "%s · %s" % [Nerve.LABELS[nerve.stage], brain.current_label()]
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
	# Off the entry to make an arrest or check a contact: don't wait for a
	# stack that may be standing here for the same reason.
	if brain.current is ApprehendAction or brain.current is InvestigateAction:
		return false
	var cqb := get_tree().get_first_node_in_group(&"cqb_coordinator") as CqbCoordinator
	return cqb != null and cqb.is_handling(door.doorway)


func _start_door_job(door: Door) -> void:
	# Hostiles have the keys; operators always try the handle before deciding.
	if team == Team.HOSTILES:
		door_job = {door = door, method = Breach.Method.OPEN, left = Breach.WORK_TIME[Breach.Method.OPEN], stage = "open"}
	else:
		door_job = {door = door, method = Breach.Method.OPEN, left = Breach.CHECK_TIME, stage = "check"}
	if team == Team.OPERATORS and posture == Posture.Kind.ACTIVE_THREAT:
		door_job.left = RUSH_DOOR_TIME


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
			door_job.stage = "breach"
			door.tried = true
			if door.locked:
				var alone: Array[Unit] = [self]
				door_job.method = Breach.force(alone, _keeping_quiet(), posture)[1]
				if _keeping_quiet() and _tool_beside(UtilityData.Kind.LOCKPICK, PICK_REACH):
					door_job.method = Breach.Method.PICK
				elif door_job.method == Breach.Method.KICK and _tool_beside(UtilityData.Kind.HALIGAN):
					door_job.method = Breach.Method.PRY
				door_job.left = Breach.work_time(self, door_job.method)
				call_out([Callouts.Call.LOCKED, Callouts.METHODS[door_job.method]])
			else:
				door_job.method = Breach.Method.KICK if approach in [Posture.Approach.BREACH, Posture.Approach.RUSH] else Breach.Method.OPEN
				door_job.left = RUSH_DOOR_TIME if posture == Posture.Kind.ACTIVE_THREAT \
						else Breach.WORK_TIME[door_job.method] - Breach.CHECK_TIME
				if not rushing:
					call_out([Callouts.Call.UNLOCKED, Callouts.METHODS[door_job.method]])
		_:
			if Breach.perform(self, door, door_job.method):
				door_job = {}
			else:
				door_job.left = Breach.WORK_TIME[door_job.method]


## A teammate at his elbow has one to pass him.
func _tool_beside(kind: UtilityData.Kind, reach := TOOL_REACH) -> bool:
	return teammates().any(func(other: Unit) -> bool:
		return other.global_position.distance_to(global_position) < reach and Breach.has_utility(other, kind))


func _keeping_quiet() -> bool:
	if approach != Posture.Approach.AUTO:
		return Posture.is_quiet(approach)
	var cqb := get_tree().get_first_node_in_group(&"cqb_coordinator") as CqbCoordinator
	return cqb != null and cqb.is_quiet()


# --- Stun -----------------------------------------------------------------------

## Flashed or caught by a charge: can't fight or move for a while. Composure
## shortens it.
func stun(seconds: float) -> void:
	if is_dead:
		return
	feel(Nerve.Event.FLASH)
	var duration := seconds * lerpf(1.3, 0.6, data.composure / 100.0)
	stunned_until = maxf(stunned_until, time + duration)
	status.add(Status.Kind.FLASHED, data, duration)
	brain.think_now()


func is_stunned() -> bool:
	return time < stunned_until


## Aim at what most needs watching when not shooting: for operators the angle
## they're covering (AngleWatch), else a known enemy's last position.
func watch_threats() -> void:
	if perception.angle_point != Vector3.INF:
		look_at_point(perception.angle_point)
		return
	var contact := perception.latest_unseen_contact()
	if contact and global_position.distance_to(contact.last_position) < 12.0:
		look_at_point(contact.last_position)
	else:
		clear_look()


# --- Combat ---------------------------------------------------------------------

## Everyone on `side` who is still in play, except this unit.
func others_on(side: Team) -> Array[Unit]:
	var result: Array[Unit] = []
	for node in get_tree().get_nodes_in_group(&"units"):
		var other := node as Unit
		if other and other != self and other.team == side and not other.is_dead:
			result.append(other)
	return result


func teammates() -> Array[Unit]:
	return others_on(team)


func is_trained() -> bool:
	return data.tactics >= TRAINED


## The room a point is in, or the one this unit is in. Null outside.
func room_at(point := Vector3.INF) -> Room:
	return Room.find_at(get_tree().get_nodes_in_group(&"rooms"), global_position if point == Vector3.INF else point)


func eye_position() -> Vector3:
	if is_down():
		return global_position + Vector3.UP * DOWN_EYE_HEIGHT
	return global_position + Vector3.UP * (CROUCH_EYE_HEIGHT if crouching else EYE_HEIGHT)


func is_enemy(other: Unit) -> bool:
	return other.team != team


## A surrendered guard is safe to approach for cuffing.
func is_threat() -> bool:
	return in_play() and (custody == Custody.FIGHTING or (custody == Custody.FREE and hostile_role != HostileRole.FUGITIVE))


## Still to be dealt with: alive, and not cuffed or gone.
func in_play() -> bool:
	return not is_dead and custody != Custody.IN_CUSTODY and custody != Custody.ESCAPED


# --- Fugitives ------------------------------------------------------------------

func set_custody(value: Custody) -> void:
	if custody == value or is_dead:
		return
	custody = value
	# Whatever he was yelling a moment ago no longer fits.
	if value in [Custody.SURRENDERED, Custody.IN_CUSTODY]:
		get_tree().call_group(&"speech", &"hush", self)
	match value:
		Custody.SURRENDERED:
			stop()
			nerve.stagger = 0.0
			nerve.hesitate = 0.0
			if hostile_role == HostileRole.GUARD:
				# A guard can kneel in a doorway while others still need to cross.
				collision_layer = 0
				collision_mask = LAYER_WORLD
			crouching = false
			model.pose = UnitModel.Pose.SURRENDER
		Custody.FLEEING, Custody.FIGHTING:
			crouching = false
			model.pose = UnitModel.Pose.STAND
		Custody.IN_CUSTODY:
			stop()
			model.pose = UnitModel.Pose.SURRENDER
			# Out of the fight: nobody targets, hears or chases him now.
			remove_from_group(&"units")
			collision_layer = 0
			collision_mask = LAYER_WORLD
			brain.stop_thinking()
			debug_label.text = "%s\nIn custody" % data.callsign
			status.clear()
			_update_status_label()
			set_physics_process(false)
		Custody.ESCAPED:
			set_dormant(true)
	custody_changed.emit(self)
	brain.think_now()


## Yells a line, shown over the unit for a few seconds. SpeechLayer keeps the
## bubbles apart and the important ones in front.
func shout(text: String, priority := SpeechLayer.Priority.COMMAND, seconds := 2.5) -> void:
	get_tree().call_group(&"speech", &"say", self, text, TEAM_COLORS[team].lightened(0.55), priority, seconds)


## Tells the team something (Callouts decides if and how it's said). Several
## calls go in one breath. `detail` fills in a name, a room or a direction.
func call_out(calls: Array, detail := "") -> void:
	var cqb := get_tree().get_first_node_in_group(&"cqb_coordinator") as CqbCoordinator
	if cqb and team == Team.OPERATORS:
		cqb.callouts.say(self, calls, detail, _keeping_quiet() and cqb.can_whisper())


func _call_contact(enemy: Unit) -> void:
	if enemy.is_threat() and not enemy.is_down():
		call_out([Callouts.Call.CONTACT], Callouts.direction(self, enemy.global_position))


## Hit or near-missed recently. Composure decides how much this costs in
## accuracy (WeaponHandler.hit_chance).
func is_under_fire() -> bool:
	return time - last_shot_at_time < UNDER_FIRE_WINDOW


func is_shooting_at(enemy: Unit) -> bool:
	return brain.current is EngageAction and perception.is_targeting(enemy)



## A shot at this unit, hit or miss: suppresses it, and lets it hear where
## the shot came from.
func notice_shot(source: Unit, missed := true) -> void:
	if missed:
		feel(Nerve.Event.MISS, source)
	last_shot_at_time = time
	if source and not is_dead and is_enemy(source):
		_shot_from = source.global_position
		_shot_by = source
		perception.report_contact(source, source.global_position)


## Shot by `source` with a round worth `amount`, landing on `zone`.
func take_hit(amount: float, zone: Wounds.Zone, source: Unit) -> void:
	if is_dead:
		return
	var story_safe := min_health > 0.0
	if story_safe and zone == Wounds.Zone.HEAD:
		zone = Wounds.Zone.CHEST
	var taken := Wounds.damage(amount, zone, loadout.armor.protection if loadout.armor else 0.0)
	if zone == Wounds.Zone.HEAD:
		taken = maxf(taken, health)
	if story_safe:
		taken = minf(taken, maxf(health - min_health, 0.0))
	health -= taken
	damaged.emit(taken, source)
	last_damaged_time = time
	last_shot_at_time = time
	# A hit throws off your aim: re-acquire before the next shot.
	weapon.flinch()
	feel(Nerve.Event.HIT, source)
	var ours := source != null and not is_enemy(source)
	if source and not ours:
		perception.report_contact(source, source.global_position)
	if health <= 0.0:
		die(source)
	elif not story_safe and not dormant and custody != Custody.SURRENDERED:
		status.add(Status.Kind.HIT, data)
		var was_down := is_down()
		if wounds.add(zone, taken, data, nerve.supported):
			_go_down()
		elif not was_down:
			shout("Check your fire!" if ours else Wounds.CRIES[zone], SpeechLayer.Priority.DANGER, 1.5)


## Off their feet. A suspect who has lost it is done fighting, unless he's an
## active shooter or only playing one.
func _go_down() -> void:
	door_job = {}
	if wounds.freaked and team == Team.HOSTILES and hostile_role != HostileRole.ACTIVE_SHOOTER and not training:
		shout("I'm hit! Don't shoot!", SpeechLayer.Priority.SUSPECT)
		set_custody(Custody.SURRENDERED)
		model.pose = UnitModel.Pose.HURT
		return
	shout("I'm hit! I'm hit!" if wounds.freaked else "I'm down!", SpeechLayer.Priority.DANGER, 1.5)
	brain.think_now()


## On the floor from a wound: can't move or shoot.
func is_down() -> bool:
	return wounds.is_down()


## Can't or won't take part in what the squad is doing right now.
func is_unavailable() -> bool:
	return is_down() or brain.mind.defies_orders()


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


## Dormant actors, noncombatants and the story-safe player keep their scripted behaviour.
func feel(event: Nerve.Event, source: Unit = null) -> void:
	if min_health <= 0.0 and not dormant and is_threat():
		nerve.add(event, source.eye_position() if source else Vector3.INF)


func die(killer: Unit) -> void:
	for friend in teammates():
		if friend.perception.can_see(self):
			friend.feel(Nerve.Event.LOSS, killer)
	is_dead = true
	health = 0.0
	stop()
	set_selected(false)
	remove_from_group(&"units")
	collision_layer = 0
	collision_mask = LAYER_WORLD
	set_physics_process(false)
	visual.rotation.x = 0.0
	visual.position.y = 0.0
	model.go_down(killer == null or facing().dot(killer.global_position - global_position) >= 0.0)
	$TeamDisc.hide()
	debug_label.text = "%s\n%s" % [data.callsign, "Out" if training else "KIA"]
	status.clear()
	_update_status_label()
	if killer and is_enemy(killer):
		killer.kills += 1
	died.emit(self, killer)
	Events.unit_killed.emit(self, killer)
