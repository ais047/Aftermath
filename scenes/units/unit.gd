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
## Set off for somewhere new (go_to), more than DESTINATION_STEP from where he
## was heading. For tools/move_audit.gd.
signal destination_changed(point: Vector3)
const DESTINATION_STEP := 0.75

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
## Going in quiet (a picked lock, a door eased open, no flashbang, nobody
## inside the wiser) takes footwork and nerve a green team doesn't have: this
## much Tactics and this level (missions behind them), for everyone on the
## team. Below it they go in loud and announce themselves (CqbCoordinator).
const QUIET_TACTICS := 60
## Moving together into unchecked space: a trained man ahead of fire-team mates
## who are coming slows to LEASH_PACE once the nearest is this far back, from
## LEASH_LOOSE (just trained) to LEASH_TIGHT (Tactics 100), and stops at twice it.
const LEASH_LOOSE := 6.0
const LEASH_TIGHT := 3.5
const LEASH_PACE := 0.35
const QUIET_LEVEL := 3
const UNDER_FIRE_WINDOW := 1.5
## Rounds coming in fade from the count over this long (s); this many still
## counted is heavy fire, the kind that pins a stack down (incoming_fire).
const INCOMING_FADE := 1.5
const HEAVY_FIRE := 2.5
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
## Seconds someone stays turned away after "Flash out!".
const BRACE_TIME := 1.6
## Told a flashbang is coming, he acts on it if he's within this of where it
## lands (m): further off it can't hurt him. He starts after a beat, from this
## long at Tactics 0 down to none at 100 (s), so a green man may still be
## looking when it goes.
const BRACE_REACH := 9.0
const BRACE_LATE := 0.6
## Seconds with no unchecked space in sight before he picks up to open pace.
const PACE_SETTLE := 1.0
## The fatal funnel: this close (m) to an open doorway into a room that isn't
## clear, checked this often (s), crossed at this pace (Tactics 50 to 100).
const FUNNEL_NEAR := 1.1
const FUNNEL_SCAN := 0.1
const FUNNEL_PACE_MIN := 1.0
const FUNNEL_PACE_MAX := 1.25
## Footsteps are heard every so often (s).
const FOOTSTEP_EVERY := 0.5
## Hostiles pass on that a raid is on to others this near (m).
const WARN_RANGE := 12.0
## What they yell. Hostiles with this much Tactics keep quiet about it this often,
## passing it on with a look to those who can see them.
const WARNINGS: Array[String] = [
	"They're here!", "Cops!", "They're coming in!", "Get ready!",
	"Everybody up!", "We got company!", "Get down!", "Grab your stuff! Move!",
]
const SILENT_TACTICS := 85
## A noise he can't place (a door going in, a bang, shots further off): "What was
## that?", and he goes to look. He works out it's a raid this long after, from
## the slowest (mentality 0: Composure and Tactics) to the quickest; gunfire is
## plainer (GUNFIRE_PLAINER of the time), and each new noise while he wonders
## takes NOISE_AGAIN off what's left.
const REALISE_SLOW := 6.0
const REALISE_FAST := 0.7
const GUNFIRE_PLAINER := 0.5
const NOISE_AGAIN := 0.5
const WONDERING: Array[String] = ["What was that?", "The hell was that?", "You hear that?", "Yo... what was that?", "Who's there?"]
const SILENT_CHANCE := 0.5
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
## Losing blood (lethargy): from this share of health, fully at this share, and
## what fully drained does to pace, readying the gun, reaction and aim.
## Pulling a hidden handgun takes this long (s), worst Reflexes to best.
const DRAW_TIME_SLOW := 1.4
const DRAW_TIME_FAST := 0.7
## A teammate hit or killed this close (m) shakes you even out of sight.
const MATE_HEARD := 5.0
const LETHARGIC_FROM := 0.6
const LETHARGIC_FULL := 0.15
const LETHARGIC_PACE := 0.6
const LETHARGIC_READY := 1.8
const LETHARGIC_REACT := 1.5
const LETHARGIC_AIM := 0.75
## Shot by someone he can't see: how far off (m) his idea of where from can be,
## at no Tactics (a quarter of that at 100).
const UNSEEN_SHOT_ERROR := 3.0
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
## Dead, and an operator has been over to him and kicked his gun away
## (DeadCheckAction). Dead hostiles are in the "bodies" group.
var dead_checked := false

var nerve := Nerve.new()
## Where they've been hit (see Wounds).
var wounds := Wounds.new()
## Last time a shot hit or passed close by: suppression (see is_under_fire).
var last_shot_at_time := -1000.0
## Fading count of rounds in, and when it was last added to (incoming_fire).
var _incoming := 0.0
var _incoming_at := 0.0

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
## Dragging himself along the floor (CrawlAction): a man who can't stand
## (Wounds.is_grounded) moves after all, at crawl_speed().
var crawling := false
## Crawling pace (m/s), weakest to strongest.
const CRAWL_SLOW := 0.3
const CRAWL_FAST := 0.55
## Story: an active shooter who stays put and silent until the scene needs him.
var staged := false
## Number on the squad bar and the 1–0 keys (operators only; 0 = none).
var squad_number := 0
## Assigned before spawning a MOUT operator; it picks their look. -1: by callsign.
var practice_slot := -1

## Working a closed door in the way: { door, method, left, stage }. stage is
## "check" (trying the handle), "open" or "breach". Empty when not.
var door_job: Dictionary = {}
## About to tie himself up (a top-off reload) and waiting until then for a
## teammate to take his angle (is_tied_up).
var asking_cover_until := -INF
## Until then he gets to cover from armed men (TakeCoverAction): a hold that
## ended without cuffs (GrappleAction) resets him before he goes again.
var reset_cover_until := -INF
var _door_scan := 0.0
var _snagged := 0.0
var _lane_wait := 0.0
## Stunned by a flashbang or charge until this time (see stun).
var stunned_until := -1000.0
## Turned away for a flashbang about to go off, until this time.
var braced_until := -1000.0
## A flashbang he saw coming and knew for one (react_to_flash), or one of
## ours he was told about (brace_for_flash): where it is, and when it goes off.
## FlashReactAction runs from flash_from until then. flash_door is the doorway
## it goes through (ours only): he gets out of its line.
var flash_at := Vector3.ZERO
var flash_due := -1000.0
var flash_from := -1000.0
var flash_door: Doorway
## Set on a thrower just before he calls "Flash out!": where his flashbang will
## land, the doorway it goes through and when it goes off, for those who hear.
var throw_target := Vector3.INF
var throw_door: Doorway
var throw_due := -1000.0
## Hostiles: they know a raid is on (gunfire, a breach, a flashbang, they've seen
## one of them), not just that somebody is about.
var raided := false
var _footsteps := 0.0
## When this unit last fired.
var last_fired := -1000.0
## In a clinch (GrappleAction): the enemy this unit has hold of, and the one holding it.
var holding: Unit
var held_by: Unit
## A handgun tucked in his waistband: nobody sees it, and he has no gun in his
## hands, until he pulls it (draw_hidden_gun). Found when he's cuffed.
var hidden_gun: WeaponData
## A fugitive who runs the moment he sees the squad, wherever they are
## (FugitiveAction; the practice run's chase job).
var runner := false
## How he died, in a sentence ("" while alive): where he was hit, by whom and
## with what, or what he bled out from. The diagnosis panel and the after-action
## report show it.
var cause_of_death := ""
## When he'll have worked out the noise was a raid (hear_alarm); -1: not wondering.
var _realise_at := -1.0
## Held down on the floor, disarmed, and since when.
var pinned := false
## When he last went back for his gun after giving up (RearmAction).
var rearmed_at := -1000.0
var pinned_at := -1000.0
## Somewhere in a doorway into a room that isn't clear, checked every so often.
var _funnel := false
var _funnel_scan := 0.0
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
## A detour round danger nobody's covering (SafeRoute), followed point by point
## instead of the agent's path; empty: the agent's path. The agent keeps the
## real destination, so has_arrived and everything that reads it are unchanged.
var _route := PackedVector3Array()
var _route_at := 0
var _route_check := 0.0
## Seconds between second looks at the way (a danger covered, a new one).
const ROUTE_EVERY := 1.5
## A route point this close (m) is passed.
const ROUTE_PASSED := 0.5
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
	weapon.setup(loadout.primary, loadout.secondary, loadout.primary_mags, loadout.secondary_mags)
	weapon.weapon_changed.connect(model.show_weapon)
	weapon.fired.connect(model.recoil)
	weapon.fired.connect(func(_weapon: WeaponData) -> void: last_fired = time)
	if team == Team.OPERATORS:
		perception.contact_spotted.connect(_call_contact)
	nerve.setup(data)
	brain.setup()


func _physics_process(delta: float) -> void:
	time += delta
	# Cuffed: nothing left to do but bleed (or not).
	if custody == Custody.IN_CUSTODY:
		_bleed(delta)
		return
	if _realise_at >= 0.0 and time >= _realise_at:
		_realise_at = -1.0
		notice_raid()
	nerve.update(self, delta)
	status.recover(delta, nerve.supported)
	_update_status_label()
	_bleed(delta)
	if wounds.recover(delta, nerve.supported):
		brain.think_now()
	_make_footsteps(delta)
	_funnel_scan -= delta
	if _funnel_scan <= 0.0:
		_funnel_scan = FUNNEL_SCAN
		_funnel = _find_funnel()
	# A near miss dips the shoulders. A hit is UnitModel.flinch.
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
			var to_next := _next_step(delta) - global_position
			to_next.y = 0.0
			# Off the navmesh (a hide spot tucked behind furniture): step back
			# onto it first, or the path never gets going.
			var onto := floor_beside() - global_position
			onto.y = 0.0
			if onto.length_squared() > 0.3 * 0.3:
				to_next = onto
			if to_next.length_squared() > 0.0001:
				horizontal = to_next.normalized() * move_speed()
	if nerve.stagger > 0.0 or nerve.hesitate > 0.0 or is_down() or wounds.is_reeling() or wounds.is_grounded() and not crawling or _waits_for_shooter(horizontal, delta):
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

## A drilled team that knows each other moves this much faster at most
## (cohesion_pace).
const COHESION_PACE := 0.25


## How well he knows the men he's working with, 0-1: his familiarity with the
## rest of his fire team (or the squad, with no team). Operators only.
func cohesion() -> float:
	if team != Team.OPERATORS:
		return 0.0
	var mates: Array[Unit] = fire_team.alive_members() if fire_team else teammates()
	var total := 0.0
	var count := 0
	for mate in mates:
		if mate != self and not mate.is_dead:
			total += data.familiarity(mate.data)
			count += 1
	return total / count if count > 0 else 0.0


## Speed from a drilled team that knows each other (OperatorData.drill x
## cohesion): up to COHESION_PACE more. Elite people only; everyone else 1.
func cohesion_pace() -> float:
	var drilled := data.drill()
	return 1.0 + COHESION_PACE * drilled * cohesion() if drilled > 0.0 else 1.0


## How drained he is by losing blood, 0-1: none above LETHARGIC_FROM of his
## health, all of it at LETHARGIC_FULL and below. Slower to move (LETHARGIC_PACE),
## to bring the gun up (LETHARGIC_READY), to react (LETHARGIC_REACT), and his
## aim drifts (LETHARGIC_AIM). Bleeding keeps taking him further down it.
func lethargy() -> float:
	if min_health > 0.0 or training:
		return 0.0
	var share := health / max_health
	return clampf((LETHARGIC_FROM - share) / (LETHARGIC_FROM - LETHARGIC_FULL), 0.0, 1.0)


func move_speed() -> float:
	if crawling:
		return crawl_speed()
	var skill := lerpf(0.8, 1.2, data.mobility / 100.0) * cohesion_pace()
	var burden := clampf(1.0 - loadout.total_weight() * 0.02 * lerpf(1.2, 0.6, data.strength / 100.0), 0.5, 1.0)
	var hurt := minf(lerpf(1.0, LETHARGIC_PACE, lethargy()), wounds.pace())
	return BASE_SPEED * skill * burden * tempo() * hurt * (status.pace() if min_health <= 0.0 else 1.0)


## How fast he drags himself along the floor: Strength.
func crawl_speed() -> float:
	return lerpf(CRAWL_SLOW, CRAWL_FAST, data.strength / 100.0)


## Speed multiplier from the situation: an entry task's pace, or the
## posture's cautious pace near unchecked space, or its open pace.
func tempo() -> float:
	if in_funnel():
		return maxf(funnel_pace(), cqb_task.get("speed", 0.0))
	if tempo_override > 0.0:
		return tempo_override
	if is_waiting_on_weapon():
		return 0.0
	if not cqb_task.is_empty():
		return cqb_task.speed
	if posture == Posture.Kind.ACTIVE_THREAT:
		return rush_pace()
	var settings := Posture.settings(posture)
	var together := _leash()
	if together < 1.0:
		return settings.cautious_speed * together
	# Open ground only once it has stayed open a moment: a gap that comes and
	# goes as he walks shouldn't have him speed up and slow down.
	if not perception.has_threat and perception.clear_for() > PACE_SETTLE:
		return settings.open_speed
	return lerpf(settings.cautious_speed, settings.open_speed, 0.5) if rehearsed else settings.cautious_speed


## How much of his pace a trained man keeps so his fire team stays with him in
## unchecked space: 1 with a mate close enough (or nobody coming), LEASH_PACE
## once the nearest mate who's moving is a leash length behind, 0 at twice it.
## Mates holding still (posted, holding a door) aren't waited for.
func _leash() -> float:
	if not is_trained() or fire_team == null or not _moving:
		return 1.0
	# Open ground: no need to keep tight.
	if not perception.has_threat and perception.clear_for() > PACE_SETTLE:
		return 1.0
	var goal := nav_agent.target_position
	var mine := Flat.distance(global_position, goal)
	var nearest := INF
	var coming := false
	for mate in fire_team.members:
		if mate == self or mate.is_dead or mate.is_unavailable():
			continue
		var gap := Flat.distance(mate.global_position, global_position)
		nearest = minf(nearest, gap)
		# Coming along behind him: moving, and further from where he's going.
		if mate._moving and Flat.distance(mate.global_position, goal) > mine:
			coming = true
	if not coming:
		return 1.0
	var leash := lerpf(LEASH_LOOSE, LEASH_TIGHT, clampf((data.tactics - TRAINED) / float(100 - TRAINED), 0.0, 1.0))
	if nearest <= leash:
		return 1.0
	return lerpf(LEASH_PACE, 0.0, clampf((nearest - leash) / leash, 0.0, 1.0))


## In a doorway into a room nobody has cleared yet, going through it: the fatal
## funnel. Trained people don't hang about in it.
func in_funnel() -> bool:
	return _funnel and is_trained() and _moving and not is_waiting_on_weapon()


## How fast through the fatal funnel: briskly when trained, hard at the top.
func funnel_pace() -> float:
	return lerpf(FUNNEL_PACE_MIN, FUNNEL_PACE_MAX, clampf((data.tactics - TRAINED) / (100.0 - TRAINED), 0.0, 1.0))


func _find_funnel() -> bool:
	if team != Team.OPERATORS or not _moving:
		return false
	var clearance := ClearanceMap.of(self)
	for node in get_tree().get_nodes_in_group(&"doorways"):
		var doorway := node as Doorway
		if Flat.distance(global_position, doorway.global_position) > FUNNEL_NEAR or doorway.has_closed_door():
			continue
		var ahead := doorway.room_on_side(signf((nav_agent.target_position - doorway.global_position).dot(doorway.normal())))
		if ahead and (clearance == null or not clearance.is_clear(ahead)):
			return true
	return false


## Operators are heard by the hostiles: more at a run, less on a quiet approach and
## with good Mobility.
func _make_footsteps(delta: float) -> void:
	_footsteps -= delta
	if _footsteps > 0.0 or team != Team.OPERATORS:
		return
	_footsteps = FOOTSTEP_EVERY
	var speed := get_real_velocity().length()
	if speed < 0.3:
		return
	var range := lerpf(Hearing.STEPS_WALK, Hearing.STEPS_RUN, clampf((speed - 1.2) / 2.5, 0.0, 1.0))
	range *= lerpf(1.25, 0.75, data.mobility / 100.0) * (0.6 if _keeping_quiet() else 1.0)
	Hearing.sound(self, range)
	Sfx.play(self, &"step", Vector3.INF, (range - Hearing.STEPS_WALK) * 1.2)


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
	# Sitting on the floor: going nowhere, and "there" already (unless he crawls).
	if wounds.is_grounded() and not crawling:
		_moving = false
		return
	# Somewhere else now: the door in the old path may not be in the new one.
	if not door_job.is_empty() and nav_agent.target_position.distance_to(point) > 0.5:
		door_job = {}
	var new_way := not _moving or nav_agent.target_position.distance_to(point) > DESTINATION_STEP
	if new_way:
		destination_changed.emit(point)
	nav_agent.target_position = point
	_moving = true
	if new_way:
		_plan_route(point)


## A safer way to `point`, if one is worth it (SafeRoute). `keep_going`: a
## second look on the way, where the rest of the route he's on is kept unless
## something's clearly better.
func _plan_route(point: Vector3, keep_going := false) -> void:
	var rest := PackedVector3Array()
	if keep_going and _route_at < _route.size():
		rest.append(global_position)
		rest.append_array(_route.slice(_route_at))
	var was_on_route := not _route.is_empty()
	_route = SafeRoute.plan(self, point, rest)
	_route_at = 1
	_route_check = ROUTE_EVERY
	if was_on_route and _route.is_empty():
		# Back to the agent's path: a fresh one from here, not from where the detour left it.
		nav_agent.target_position = point


## Where to step next: along the detour while there is one, else the agent's path.
func _next_step(delta: float) -> Vector3:
	if team == Team.OPERATORS and is_trained():
		_route_check -= delta
		if _route_check <= 0.0:
			_plan_route(nav_agent.target_position, true)
	while _route_at < _route.size() and Flat.distance(global_position, _route[_route_at]) < ROUTE_PASSED:
		_route_at += 1
	if _route_at < _route.size():
		return _route[_route_at]
	if not _route.is_empty():
		_route = PackedVector3Array()
		# The agent's path still starts back where the detour left it: a fresh one from here.
		nav_agent.target_position = nav_agent.target_position
	return nav_agent.get_next_path_position()


## The nearest walkable floor this unit can step straight out to: its own
## position, unless it is tucked behind furniture off the navmesh. The plain
## closest navmesh point can be on the far side of a wall.
func floor_beside() -> Vector3:
	var map := nav_agent.get_navigation_map()
	var closest := NavigationServer3D.map_get_closest_point(map, global_position)
	if Flat.distance(closest, global_position) <= 0.3:
		return closest
	var best := closest
	var best_distance := INF
	var knee := Vector3.UP * 0.4
	for ring in [0.8, 1.4, 2.0, 2.6]:
		for i in 16:
			var offset := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * float(ring)
			var point := NavigationServer3D.map_get_closest_point(map, global_position + offset)
			var distance := Flat.distance(point, global_position)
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
	_route = PackedVector3Array()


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
		return "Getting up" if wounds.is_rising() else "Freaking out"
	if wounds.is_reeling():
		return "Reeling"
	if wounds.is_winded():
		return "Winded"
	if nerve.stagger > 0:
		return "Flinching"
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
	var cqb := CqbCoordinator.of(self)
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
	model.door_work(door_job.method, door_job.stage == "check", door.handle_point(global_position), door_job.left)
	if door_job.stage == "breach" and door_job.method == Breach.Method.PICK:
		Sfx.now_and_then(self, &"pick", 0.5)
	if door_job.left > 0.0:
		return
	match door_job.stage:
		"check":
			door_job.stage = "breach"
			door.tried = true
			if door.locked and team == Team.HOSTILES:
				# From inside it's a deadbolt: he just turns it.
				door.locked = false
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


## Trained and seasoned enough to go in quiet (QUIET_TACTICS, QUIET_LEVEL).
func can_go_quiet() -> bool:
	return data.tactics >= QUIET_TACTICS and data.level >= QUIET_LEVEL


func _keeping_quiet() -> bool:
	if not can_go_quiet():
		return false
	if approach != Posture.Approach.AUTO:
		return Posture.is_quiet(approach)
	var cqb := CqbCoordinator.of(self)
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


## Flashed, or reeling from a hit: on their feet but can't act.
func is_stunned() -> bool:
	return time < stunned_until or wounds.is_reeling() or wounds.is_winded()


## Heard "Flash out!" for a flashbang landing at `at` through `door`, going
## off at `due`. Within BRACE_REACH he gets out of the doorway's line and turns
## his back on it (FlashReactAction), after a beat (BRACE_LATE by Tactics).
func brace_for_flash(at: Vector3, door: Doorway, due: float) -> void:
	braced_until = maxf(time + BRACE_TIME, due + 0.2)
	if at == Vector3.INF or global_position.distance_to(at) > BRACE_REACH or is_captive():
		return
	flash_at = at
	flash_due = due
	flash_door = door
	flash_from = time + BRACE_LATE * (1.0 - data.tactics / 100.0)
	brain.think_now()


func is_braced() -> bool:
	return time < braced_until


## Saw a flashbang coming and knew it (Flashbang._spot): yells it, turns his
## back on it and gets down (FlashReactAction) until it goes off at `due`.
func react_to_flash(at: Vector3, due: float) -> void:
	if is_dead or is_stunned():
		return
	flash_at = at
	flash_due = due
	flash_from = time
	flash_door = null
	braced_until = maxf(braced_until, due + 0.2)
	shout("Flash!", SpeechLayer.Priority.DANGER, 1.2)
	notice_raid()
	brain.think_now()


## A hostile learns a raid is on. He shouts it to those near him, who learn it too.
## Heard something he can't place: wonders aloud and goes to look (the contact
## Hearing gave him), and works out it's a raid after a while (REALISE_SLOW to
## REALISE_FAST by mentality, quicker for gunfire and for every noise after).
func hear_alarm(gunfire := false) -> void:
	if raided or team != Team.HOSTILES or not is_threat():
		return
	if _realise_at >= 0.0:
		_realise_at = time + (_realise_at - time) * NOISE_AGAIN
		return
	var mind := (data.composure + data.tactics) / 200.0
	_realise_at = time + lerpf(REALISE_SLOW, REALISE_FAST, clampf(mind, 0.0, 1.0)) * (GUNFIRE_PLAINER if gunfire else 1.0)
	if not dormant:
		shout(WONDERING[randi() % WONDERING.size()], SpeechLayer.Priority.SUSPECT, 1.5)
	brain.think_now()


## Heard something and still working out what (hear_alarm).
func is_wondering() -> bool:
	return _realise_at >= 0.0 and not raided


func notice_raid() -> void:
	if raided or team != Team.HOSTILES or not is_threat():
		return
	raided = true
	_realise_at = -1.0
	# Knowing it's a raid winds him up: shakier hands, jumpier (Nerve.on_edge).
	nerve.on_edge()
	brain.think_now()
	if hostile_role != HostileRole.GUARD or training:
		return
	# The very best keep quiet and set up; the rest yell it, and the squad may hear.
	var silent := data.tactics >= SILENT_TACTICS and randf() < SILENT_CHANCE
	if not silent:
		var warning := WARNINGS[randi() % WARNINGS.size()]
		shout(warning, SpeechLayer.Priority.SUSPECT, 1.5)
		if Hearing.yell(self, Hearing.VOICE):
			GameAudio.hostile_shout(self, warning)
	for mate in teammates():
		if mate.global_position.distance_to(global_position) < WARN_RANGE \
				and (not silent or perception.has_line_of_sight(eye_position(), mate.eye_position())):
			mate.notice_raid()


## Aim at what most needs watching when not shooting: for operators the angle
## they're covering (AngleWatch), else a known enemy's last position.
func watch_threats() -> void:
	if perception.angle_point != Vector3.INF:
		look_at_point(perception.angle_point)
		return
	var contact := perception.latest_unseen_contact()
	if contact and global_position.distance_to(contact.last_position) < 12.0:
		# Operators: behind a wall in another room, the way he'd come out of
		# it, not the wall (AngleWatch.ways_to).
		var clearance := ClearanceMap.of(self) if team == Team.OPERATORS else null
		var look := contact.last_position
		if clearance:
			var ways := clearance.angles.ways_to(self, contact.last_position)
			look = ways[0] if not ways.is_empty() else Vector3.INF
		if look == Vector3.INF:
			clear_look()
		else:
			look_at_point(look)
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


## His hands and eyes are on a job, not on the angles: reloading or changing
## guns, working a door, or an action that ties him up (AIAction.ties_up). Or
## he's about to and has asked for cover (asking_cover_until). Teammates who
## know it cover what he's open to (AngleWatch.pick), and his own angle doesn't
## count as covered.
func is_tied_up() -> bool:
	if is_dead or is_down():
		return false
	if time < asking_cover_until or weapon.is_busy() or not door_job.is_empty():
		return true
	if cqb_task.get("kind", "") == "breach" and Flat.distance(global_position, cqb_task.point) < RoomEntry.SLOT_ARRIVED:
		return true
	return brain.current != null and brain.current.ties_up()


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
			# Given up on the floor (his gun kicked away): he stays down.
			model.pose = UnitModel.Pose.HURT if wounds.is_down() else UnitModel.Pose.SURRENDER
		Custody.FLEEING, Custody.FIGHTING:
			crouching = false
			model.pose = UnitModel.Pose.STAND
		Custody.IN_CUSTODY:
			stop()
			# Patted down: whatever he had tucked away is found.
			hidden_gun = null
			model.pose = UnitModel.Pose.HURT if wounds.is_down() else UnitModel.Pose.CUFFED
			# Out of the fight: nobody targets, hears or chases him now.
			remove_from_group(&"units")
			collision_layer = 0
			collision_mask = LAYER_WORLD
			brain.stop_thinking()
			debug_label.text = "%s\nIn custody" % data.callsign
			status.clear()
			_update_status_label()
		Custody.ESCAPED:
			set_dormant(true)
	custody_changed.emit(self)
	brain.think_now()


## Yells a line, shown over the unit for a few seconds. SpeechLayer keeps the
## bubbles apart and the important ones in front.
func shout(text: String, priority := SpeechLayer.Priority.COMMAND, seconds := 2.5, voice := SpeechLayer.Voice.SHOUT) -> void:
	# Raid warnings use Hearing.yell instead, including through fog.
	if team == Team.HOSTILES and text not in WARNINGS and is_visible_in_tree():
		GameAudio.hostile_shout(self, text)
	get_tree().call_group(&"speech", &"say", self, text, TEAM_COLORS[team].lightened(0.55), priority, seconds, voice)


## Tells the team something (Callouts decides if and how it's said). Several
## calls go in one breath. `detail` fills in a name, a room or a direction.
func call_out(calls: Array, detail := "") -> void:
	var cqb := CqbCoordinator.of(self)
	if cqb and team == Team.OPERATORS:
		cqb.callouts.say(self, calls, detail, _keeping_quiet() and cqb.can_whisper())


func _call_contact(enemy: Unit) -> void:
	if enemy.is_threat() and not enemy.is_down():
		call_out([Callouts.Call.CONTACT], Callouts.direction(self, enemy.global_position))


## Hit or near-missed recently. Composure decides how much this costs in
## accuracy (WeaponHandler.hit_chance).
func is_under_fire() -> bool:
	return time - last_shot_at_time < UNDER_FIRE_WINDOW


## Rounds that hit or passed close lately, each fading over INCOMING_FADE s.
func incoming_fire() -> float:
	return _incoming * exp(-(time - _incoming_at) / INCOMING_FADE)


## Being shot at hard: not the odd round, but someone keeping it up.
func is_pinned_down() -> bool:
	return incoming_fire() >= HEAVY_FIRE


func is_shooting_at(enemy: Unit) -> bool:
	return brain.current is EngageAction and perception.is_targeting(enemy)



## A shot at this unit, hit or miss: suppresses it, and lets it hear where
## the shot came from.
func notice_shot(source: Unit, missed := true) -> void:
	if missed:
		feel(Nerve.Event.MISS, source)
	last_shot_at_time = time
	_incoming = incoming_fire() + 1.0
	_incoming_at = time
	if source and is_enemy(source):
		notice_raid()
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
	var gun: WeaponData = source.weapon.weapon if source and source.weapon else null
	var cartridge := gun.cartridge if gun else WeaponData.Cartridge.PISTOL
	var struck := Wounds.strike(amount, zone, loadout, cartridge)
	var taken: float = struck.taken
	# A round to the head kills, unless the helmet stopped it.
	if zone == Wounds.Zone.HEAD and not struck.stopped:
		taken = maxf(taken, health)
	if story_safe:
		taken = minf(taken, maxf(health - min_health, 0.0))
	health -= taken
	damaged.emit(taken, source)
	model.flinch(taken, zone, source)
	last_damaged_time = time
	last_shot_at_time = time
	# A hit throws off your aim: re-acquire before the next shot.
	weapon.flinch()
	feel(Nerve.Event.HIT, source)
	if health > 0.0:
		_shake_mates(Nerve.Event.MATE_HIT, source)
	var ours := source != null and not is_enemy(source)
	if source and not ours:
		# Hit by someone he can't see: he only knows roughly where from.
		var seen: Perception.Contact = perception.contacts.get(source)
		var where := source.global_position
		if seen == null or not seen.visible:
			where += Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf() * lerpf(UNSEEN_SHOT_ERROR, UNSEEN_SHOT_ERROR * 0.25, data.tactics / 100.0)
		perception.report_contact(source, where)
	if health <= 0.0:
		cause_of_death = _shot_dead(zone, source, struck.stopped)
		die(source)
	elif not story_safe and not dormant and custody != Custody.SURRENDERED:
		status.add(Status.Kind.HIT, data)
		var was_down := is_down()
		var was_sitting := wounds.is_sitting()
		if wounds.add(zone, taken, data, nerve.supported, Wounds.knock_chance(cartridge, data), struck.stopped or training, struck.force):
			if is_down():
				_go_down()
			elif wounds.is_sitting() and not was_sitting:
				_sit_down(source)
				return  # The knockdown already has its own cry.
			else:
				door_job = {}
				brain.think_now()
		if not was_down and not is_down():
			shout("Check your fire!" if ours else Wounds.CRIES[zone], SpeechLayer.Priority.DANGER, 1.5)


## Open wounds (Wounds.bleed) cost health every second until a medic stops
## them (MedicAction; anyone can slow them); it can kill. Bleeding, they're in
## the "casualties" group, so whoever gives aid finds suspects in custody too.
func _bleed(delta: float) -> void:
	if is_dead or not wounds.is_bleeding() or dormant:
		return
	if not is_in_group(&"casualties"):
		add_to_group(&"casualties")
	health -= wounds.bleed * delta
	if health <= 0.0:
		var where := wounds.summary().replace(", bleeding", "").replace("bleeding", "")
		var by := _shot_by if is_instance_valid(_shot_by) else null
		cause_of_death = "Bled out%s%s at %s" % [" from a %s wound" % where.replace(", ", " and ") if where else "",
			" (hit by %s %.0f s before)" % [by.data.callsign, time - last_damaged_time] if by else "", _clock_text()]
		die(by)


## "Head shot by Gunman (Compact SMG) at 1:24", and so on: where the killing
## round went, whether armor was there and didn't stop it, and whose it was.
func _shot_dead(zone: Wounds.Zone, source: Unit, stopped: bool) -> String:
	var what: String = ["Head shot", "Shot in the chest", "Shot in the arm", "Shot in the leg", "Shot in the hip"][zone]
	if zone == Wounds.Zone.HEAD and loadout.helmet:
		what += ", through the helmet"
	elif zone == Wounds.Zone.CHEST and loadout.armor:
		what += " past the armor" if not stopped else " (the armor took it, not enough)"
	var by := ""
	if source:
		var gun: WeaponData = source.weapon.weapon if source.weapon else null
		by = (" by his own side, %s" if not is_enemy(source) else " by %s") % source.data.callsign
		if gun:
			by += " (%s)" % gun.display_name
	return "%s%s at %s" % [what, by, _clock_text()]


func _clock_text() -> String:
	return "%d:%02d" % [int(time) / 60, int(time) % 60]


## Knocked onto their backside (a chest hit that knocks the wind out, or a hip
## wound): stops where they are, winded for a moment.
func _sit_down(source: Unit) -> void:
	door_job = {}
	stop()
	model.sit_down(source)
	if not is_down():
		shout(Wounds.CRIES[Wounds.Zone.HIP] if wounds.hips else "Can't breathe!", SpeechLayer.Priority.DANGER, 1.5)
	brain.think_now()


## On the floor. A suspect who has lost it is done fighting, unless he's an
## active shooter or only playing one.
func _go_down() -> void:
	door_job = {}
	if wounds.freaked and team == Team.HOSTILES and hostile_role != HostileRole.ACTIVE_SHOOTER and not training:
		shout("I'm hit! Don't shoot!", SpeechLayer.Priority.SUSPECT)
		set_custody(Custody.SURRENDERED)
		model.pose = UnitModel.Pose.HURT
		return
	shout("I'm hit! I'm hit!", SpeechLayer.Priority.DANGER, 1.5)
	brain.think_now()


## On the floor from a wound: can't move or shoot.
func is_down() -> bool:
	return wounds.is_down()


## Position XP for doing a job for real: not in training.
func earn(position: OperatorData.Position, amount: int) -> void:
	if not training and team == Team.OPERATORS:
		data.add_position_xp(position, amount)


## First in his team's file: the point man, whatever his position on paper.
func on_point() -> bool:
	return fire_team != null and fire_team.leader() == self and fire_team.alive_members().size() > 1


## Held, stunned or down: can't do anything but that (AIAction.Needs.ACT).
func is_incapacitated() -> bool:
	return is_held() or is_stunned() or is_down()


## Gave up or in cuffs: taken, whether or not he's still in play.
func is_captive() -> bool:
	return custody == Custody.SURRENDERED or custody == Custody.IN_CUSTODY


## Tied up by an enemy who has hold of him.
func is_held() -> bool:
	return held_by != null and is_instance_valid(held_by) and not held_by.is_dead and held_by.holding == self


## Grabs `enemy` and ties him up.
func hold(enemy: Unit) -> void:
	holding = enemy
	enemy.held_by = self
	enemy.stop()
	enemy.door_job = {}
	# Moved along with the man holding him: nothing for the two to push against.
	enemy.collision_layer = 0
	model.pose = UnitModel.Pose.CLINCH
	enemy.brain.think_now()
	Sfx.play(self, &"scuffle")


func release_hold() -> void:
	if holding and is_instance_valid(holding) and holding.held_by == self:
		holding.held_by = null
		holding.pinned = false
		if not holding.is_dead and holding.in_play():
			holding.collision_layer = LAYER_OPERATORS if holding.team == Team.OPERATORS else LAYER_HOSTILES
		holding.brain.think_now()
	holding = null
	model.pose = UnitModel.Pose.CROUCH if crouching else UnitModel.Pose.STAND


## Can't or won't take part in what the squad is doing right now.
func is_unavailable() -> bool:
	return is_down() or wounds.is_grounded() or brain.mind.defies_orders()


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


## A gun in his hands that others can see.
func is_armed() -> bool:
	return weapon.weapon != null


## Pulls the hidden handgun (DRAW_TIME, quicker with Reflexes): from now on he's
## armed, and anyone of the other side who sees it yells.
func draw_hidden_gun() -> void:
	if hidden_gun == null:
		return
	var gun := hidden_gun
	hidden_gun = null
	loadout.secondary = gun
	weapon.reveal(gun, lerpf(DRAW_TIME_SLOW, DRAW_TIME_FAST, data.reflexes / 100.0))
	model.reveal_gun(gun)
	for enemy in others_on(Team.OPERATORS if team == Team.HOSTILES else Team.HOSTILES):
		if not enemy.is_dead and enemy.perception.can_see(self):
			enemy.perception.report_contact(self, global_position)
			enemy.shout("Gun! He's got a gun!", SpeechLayer.Priority.DANGER, 1.5)
			break


## Unarmed and running from a raid: he's a runner now, like a fugitive
## (FugitiveAction: flees for a way out, chased and tackled; gone if he gets
## clear, which doesn't fail a raid).
## Also from his knees (RearmAction: given up, uncovered, he runs for it).
func bolt() -> void:
	if hostile_role == HostileRole.FUGITIVE or custody not in [Custody.FREE, Custody.SURRENDERED]:
		return
	hostile_role = HostileRole.FUGITIVE
	var runner := FugitiveAction.new(self)
	brain.actions.append(runner)
	runner.run_now()


## Teammates who see it, or are close enough to hear him cry out
## (MATE_HEARD m), feel his hit or death.
func _shake_mates(event: Nerve.Event, source: Unit) -> void:
	for friend in teammates():
		if friend.perception.can_see(self) or friend.global_position.distance_to(global_position) < MATE_HEARD:
			friend.feel(event, source)


## Dormant actors, noncombatants and the story-safe player keep their scripted behaviour.
func feel(event: Nerve.Event, source: Unit = null) -> void:
	if min_health <= 0.0 and not dormant and is_threat():
		nerve.add(event, source.eye_position() if source else Vector3.INF)


func die(killer: Unit) -> void:
	if cause_of_death == "":
		cause_of_death = "Killed%s at %s" % [" by " + killer.data.callsign if killer else "", _clock_text()]
	_shake_mates(Nerve.Event.LOSS, killer)
	is_dead = true
	health = 0.0
	if team == Team.HOSTILES:
		add_to_group(&"bodies")
	if holding:
		release_hold()
	stop()
	set_selected(false)
	remove_from_group(&"units")
	collision_layer = 0
	collision_mask = LAYER_WORLD
	set_physics_process(false)
	visual.rotation.x = 0.0
	visual.position.y = 0.0
	model.go_down(killer == null or facing().dot(killer.global_position - global_position) >= 0.0)
	Sfx.play(self, &"body_fall")
	$TeamDisc.hide()
	debug_label.text = "%s\n%s" % [data.callsign, "Out" if training else "KIA"]
	status.clear()
	_update_status_label()
	if killer and is_enemy(killer):
		killer.kills += 1
	died.emit(self, killer)
	Events.unit_killed.emit(self, killer)
