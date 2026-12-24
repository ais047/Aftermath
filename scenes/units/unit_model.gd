class_name UnitModel
extends Node3D
## Human figure: one skinned mesh per person (tools/models), in plain clothes and
## without gear (that will be separate models). FigureRig is the skeleton; this says
## how the body moves. Sized for the 60° top-down camera: what reads from above is the
## head, the shoulders and the gun.
##
## A Unit builds one for itself (look from its team and kit) and drives it. It can also
## stand alone in a level (e.g. the scared school officer): set `preset` and `pose` in
## the inspector.
##
## Nothing is a recorded animation. Feet stay where they're put until they have to
## step, the hips go where the feet let them, the chest keeps the gun steady over that,
## and springs add the weight: leaning into a start or a stop, recoil, being hit. The
## hands follow the gun through reloads and weapon changes (see WeaponHandler).
##
## Faces -Z, origin at the feet.

enum Preset { OPERATOR, PLAIN_CLOTHES, HOSTILE, OFFICER }
## STAND walks and holds the gun; CROUCH kneels behind cover with the gun
## up (hidden suspects); COWER is the scared officer; SURRENDER kneels with
## hands on the head, gun away; DOWN has dropped to the floor
## for good (see go_down); HURT lies curled up, and can get back up; DAZED is flashed,
## swaying with a hand over the eyes; REEL is doubled over a wound, on one knee if
## it's the leg.
## CLINCH: has hold of someone (GrappleAction); HELD: being held, struggling.
## CUFFED: in custody, kneeling with the wrists cuffed behind the back, head down.
## CRAWL: dragging himself along the floor on his forearms, legs trailing (a man
## shot through the hip going to a teammate: CrawlAction).
## Where the cuffs hold the wrists (chest space: behind the small of the back),
## and how far each wrist is from the middle.
const CUFFS := Vector3(0.0, 0.06, 0.16)
const CUFF_GAP := 0.02

enum Pose { STAND, COWER, CROUCH, SURRENDER, DOWN, HURT, DAZED, REEL, CLINCH, HELD, CUFFED, CRAWL }

## How far a foot tips as it lands and as it pushes off, and how far the toes point out (radians).
const HEEL_STRIKE := 0.32
const PUSH_OFF := 0.72
const TOES_OUT := 0.12
## Standing: a foot this far (m) or this turned (radians) from where it belongs takes
## a step, which lasts STEP_TIME seconds.
const STEP_OFF := 0.09
const STEP_TURN := 0.5
const STEP_TIME := 0.26
## Walking, how far (m) a planted foot may end up from where the stride wants it.
const ASTRAY := 0.2
## Slower than this (m/s) is standing.
const WALKING := 0.22
## Seconds to go from one pose to another (kneeling, surrendering...).
const POSE_TIME := 0.38
## Middle to shoulder joint, as the bodies are built (`Body.side` in tools/models/people.py).
const SHOULDER_MAN := 0.16
const SHOULDER_WOMAN := 0.142
## Size of a woman's hands (WOMAN's `hand`).
const HANDS_WOMAN := 0.88
## Seconds to hit the floor.
const FALL_TIME := 0.62
## Getting back up: how far along (0-1) they're on hands and knees, then on one knee.
const ON_ALL_FOURS := 0.36
const ON_A_KNEE := 0.7
## Seconds a flinch takes to wear off.
const WINCE_TIME := 0.5
const TRAINING_BLUE := Color(0.05, 0.3, 0.95)
const MAX_MARKS := 14
const SKIN_TONES: Array[Color] = [
	Color(0.96, 0.8, 0.69), Color(0.87, 0.68, 0.53), Color(0.72, 0.53, 0.38),
	Color(0.55, 0.38, 0.26), Color(0.38, 0.26, 0.18),
]
## Skin colour baked into the character textures (see BakedModel.material).
const BAKED_SKIN := Color(0.88, 0.65, 0.55)
const HOSTILE_LOOKS: Array[String] = ["thug_a", "thug_b", "thug_c"]
## Looks that also come as a woman ("<look>_f").
const WOMEN: Array[String] = ["op_a", "op_b", "thug_a", "thug_c"]
## Blond hair is too near skin colour to tell apart in the texture, so these only
## come in the fair tones, the first two.
const FAIR: Array[String] = ["op_b", "thug_a_f"]
const OPERATOR_LOOKS: Array[String] = ["op_a", "op_b"]

## For a standalone figure (no Unit). A Unit overrides these.
## Optional fixed look for a staged figure, e.g. the title squad.
@export var appearance_id := -1
@export var preset := Preset.OPERATOR
## Once a unit has died, nothing gets it up again: an action ending as it
## falls (StunnedAction.exit and the like) mustn't stand the body back up.
@export var pose := Pose.STAND:
	set(value):
		if pose == Pose.DOWN and value != Pose.DOWN and unit and unit.is_dead:
			return
		pose = value
## Which way a cowering figure glances: +1 to its left, -1 to its right.
@export var glance_side := 1.0

## Driven by the owning unit, if any.
var unit: Unit
## The skin tone it was built with (a replay puppet is built with the same:
## skin_override, used when its alpha isn't 0).
var skin := Color.WHITE
var skin_override := Color(0, 0, 0, 0)
## For a figure with no unit (a replay puppet): trainer-blue guns, and where the
## muzzle points off the aim (WeaponHandler.aim_offset, radians).
var blue_guns := false
var shown_aim_offset := Vector2.ZERO
## When >= 0, animates as if moving at this speed (scripted moves while paused).
var forced_speed := -1.0
## Which way forced_speed goes, in the model's space.
var forced_direction := Vector3.FORWARD
## Fleeing in a panic: arms up and flailing, glancing back over the shoulder.
var panicked := false
## Gun up at the shoulder regardless (scripted figures, e.g. deputies).
var aim_override := false
## Both hands busy at this point in the world (cuffing a man, working on a
## wound): the gun goes on the sling or in the holster, he kneels if it's low,
## leans in and works at it. INF when the hands are free. Set through work_at()
## every tick it applies: it lets go by itself once that stops.
var hands_at := Vector3.INF
## What the hands do there: cuffs, a wound, a lock (kneeling), a pry bar, a
## charge set on a door.
enum Work { CUFF, TREAT, PICK, PRY, PLACE }
var work := Work.CUFF
## Being cuffed, 0-1 (-1 when not): from SURRENDER, one hand comes down off
## the head and round behind the back, then the other.
var cuffed_by := -1.0
## Seconds after the last work_at() / being_cuffed() before they let go.
const WORK_LAPSE := 0.25
var _work_until := -INF
var _cuffed_until := -INF
## Working a door (door_work): how (Breach.Method, -1 for none), whether it's
## only the handle being tried, where the handle is and the seconds left of
## this attempt (the kick lands as it runs out).
var _door_method := -1
var _door_trying := false
var _door_handle := Vector3.ZERO
var _door_left := 0.0
var _door_until := -INF
## The kick (chambered knee, then the leg driven out) and the shotgun's muzzle
## on the lock, eased in and out (0-1).
var _kick_chamber := 0.0
var _kick_out := 0.0
var _muzzle_down := 0.0
## Kick: seconds left when the knee starts coming up, and when the foot goes out.
const KICK_CHAMBER := 0.6
const KICK_STRIKE := 0.2

var reference_slot := -1
var _rig: FigureRig
var _gun: Node3D
## The middle of what the support hand holds, on each gun, and half its thickness.
const SUPPORT_POINTS := {
	&"carbine": Vector3(0, 0.051, -0.25),
	&"shotgun": Vector3(0, 0.027, -0.235),
	&"smg": Vector3(0, 0.043, -0.2),
}
const GUARD_THICK := 0.024
## The middle of a pistol grip, and which way its front leans.
const GRIP_AT := Vector3(0, -0.032, 0.032)
const GRIP_LEAN := 0.26
var _support_point := Vector3.ZERO
var _long_gun := false
## The primary on the back while the pistol is out, and the empty holster's
## pistol while the primary is out (only with both weapons).
var _slung: Node3D
var _holstered: Node3D
var _kit: Loadout
## Which baked character the body is (characters/<this>), for the armor that fits it.
var _body := ""
var _body_material: ShaderMaterial
## Where in the walk cycle, 0–1, and the smoothed velocity it's walking at, in
## the model's space (people back up and sidestep while they aim).
var _phase := 0.0
var _gait := Vector3.ZERO
## How far into the fall, 0–1, and +1 onto the back, -1 onto the face.
var _fall := 0.0
var _fall_way := 1.0
var _raise := 0.0
## How far the muzzle points down at low ready and up at high ready (radians).
## Steep enough to tell apart from above.
const LOW_READY := 0.9
const HIGH_READY := 1.15
## A long gun: where the butt sits (from between the shoulders, not turned with the
## chest), how far the stock is below the sights' line, and how far the chest turns
## side on (radians).
const STOCK_AT := Vector3(0.115, 0.05, -0.07)
## The same with the muzzle down, and how far the gun then lies across the body, at a
## walk and more at a run (radians).
const STOCK_LOW := Vector3(0.125, -0.035, -0.1)
const ACROSS := 0.3
const ACROSS_RUN := 0.35
const STOCK_DROP := 0.02
const BLADE := 0.42
const BETWEEN_SHOULDERS := Vector3(0.0, 0.5, 0.0)
## Grip to butt of the gun in hand.
var _stock := 0.0
var _marks := 0
static var _blue: StandardMaterial3D
## Muzzle up because there's a wall right in front, 0–1 (see _wall_ahead).
var _tuck := 0.0
var _time := 0.0
var _built := false
var _shake_until := -1.0

# Feet, left first. Where each is planted (world) and which way it points, and the
# step it's taking while standing: 0–1, or -1 for none, and where that began.
var _foot_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _foot_yaw: Array[float] = [0.0, 0.0]
var _step: Array[float] = [-1.0, -1.0]
var _step_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _step_yaw: Array[float] = [0.0, 0.0]
var _feet_placed := false
## Walking: whether each foot is on the floor, and how far off its path it left it.
var _down: Array[bool] = [true, true]
var _slip: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _slip_yaw: Array[float] = [0.0, 0.0]
## From standing into the walk cycle, 0–1.
var _pace := 0.0
## Hip height, and how fast things settle this frame, 0–1.
var _height := 0.0
var _ease := 1.0

# Springs: value and speed. The lean into speeding up or slowing down, the gun's kick,
# and the jolt of being hit (a turn, in the model's space).
var _slow_gait := Vector3.ZERO
var _lean := Vector3.ZERO
var _lean_speed := Vector3.ZERO
var _kick := 0.0
var _kick_speed := 0.0
var _jolt := Vector3.ZERO
var _jolt_speed := Vector3.ZERO
## Flinching from a hit: how much is left, 1 down to 0, where it landed, which side
## it's on and which way the round went (the model's space).
var _wince := 0.0
var _wince_zone := Wounds.Zone.CHEST
var _wince_side := 1.0
var _wince_way := Vector3.ZERO
## Where the head is turned (radians), ahead of the body in a turn.
var _look := 0.0
## Own dice for looks, so they never change what happens in a mission.
var _dice := RandomNumberGenerator.new()
## Three numbers (-1 to 1) that make each person's idling and falling their own.
var _own := Vector3.ZERO
## The pose being shown, and the joints as they were when it changed.
var _shown := -1
## Added to _shown while sitting, so going down onto it or getting up fades.
const SITTING_SHOWN := 100
## Kneeling to work on something low (hands_at under KNEEL_BELOW m), shown as
## its own pose so getting down eases in.
const WORKING_SHOWN := 200
const KNEEL_BELOW := 0.75
## How far ahead of the hands the body stays when working (m), and how hard
## the hands work (m of motion).
const WORK_REACH := 0.45
const WORK_MOTION := 0.025
## Forearm crawl: metres the body moves for one pull of each arm, the share
## of it the hand is planted, and how high it comes up going forward.
const CRAWL_STRIDE := 0.62
const CRAWL_PLANTED := 0.65
const CRAWL_LIFT := 0.09

var _fade := 1.0
var _faded_from: Array[Transform3D] = []
## Gun put away for hands work or a crawl, and what was showing before.
var _put_away := false
var _was_slung := false
var _was_holstered := false
var _crawl_phase := 0.0


## Lights the figure up under the cursor. Transparent turns it off.
func highlight(color: Color) -> void:
	var glow: StandardMaterial3D = null
	if color.a > 0.0:
		glow = StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.albedo_color = Color(color, 0.45)
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = glow


## Shakes the head no for a moment (cowering figures look up while doing it).
func shake_head(duration := 1.6) -> void:
	_shake_until = _time + duration


func _ready() -> void:
	if not _built and unit == null:
		build(preset, null)


## Builds the figure. `kit` decides the guns (null: none).
func build(p_preset: Preset, kit: Loadout, body_look := "") -> void:
	_built = true
	preset = p_preset
	for child in get_children():
		child.queue_free()
	_gun = null
	_slung = null
	_holstered = null
	_feet_placed = false
	_shown = -1
	_rig = FigureRig.new(self)
	_build_body(body_look)
	_kit = kit
	_put_on_armor(kit)
	var weapon: WeaponData = kit.main_weapon() if kit else null
	if weapon:
		_gun = _pivot(_rig.torso, Vector3(0.06, 0.4, -0.32))
		_set_held_weapon(weapon)
		if kit.primary and kit.secondary:
			# Rifle slung across the back, muzzle down; pistol on the right thigh.
			_slung = _pivot(_rig.torso, Vector3(0.05, 0.3, 0.17))
			_slung.rotation = Vector3(-1.35, 0.0, 0.55)
			_build_gun(_slung, kit.primary)
			_slung.visible = false
			_holstered = _pivot(_rig.thigh[FigureRig.R], Vector3(0.09, -0.12, 0.02))
			_holstered.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
			_build_gun(_holstered, kit.secondary)
	_apply_pose()


## Dresses the joints in a baked character. Skin and sex go by callsign, so
## someone looks the same on every mission.
func _build_body(body_look: String) -> void:
	# Who it is: skin, sex and hair all follow from this.
	var id := randi()
	var slot := unit.practice_slot if unit else reference_slot
	if unit and unit.data and preset == Preset.OPERATOR:
		id = unit.data.callsign.hash()
	elif unit == null and appearance_id >= 0:
		id = appearance_id
	var tone := SKIN_TONES[id % SKIN_TONES.size()]
	var staged := unit == null and appearance_id >= 0
	var look: String
	var cast := unit != null and unit.data != null and preset == Preset.OPERATOR and not unit.data.look.is_empty()
	if not body_look.is_empty():
		look = body_look
	elif cast:
		look = unit.data.look
		if unit.data.skin >= 0:
			tone = SKIN_TONES[unit.data.skin % SKIN_TONES.size()]
	elif preset == Preset.OPERATOR or slot >= 0:
		look = operator_look(id, slot, staged)
	else:
		look = _pick_look(id / (SKIN_TONES.size() * 3))
		var woman := id % 2 == 1 if staged else (id / SKIN_TONES.size()) % 3 == 0
		if woman and look in WOMEN:
			look += "_f"
	if look in FAIR and not cast:
		tone = SKIN_TONES[id % 2]
	if skin_override.a > 0.0:
		tone = skin_override
	skin = tone
	look = "characters/" + look
	_dice.seed = id
	_own = Vector3(_dice.randf_range(-1.0, 1.0), _dice.randf_range(-1.0, 1.0), _dice.randf_range(-1.0, 1.0))
	if look.ends_with("_f"):
		_rig.shoulder_at = SHOULDER_WOMAN
		_rig.hand_size = HANDS_WOMAN
	else:
		_rig.shoulder_at = SHOULDER_MAN
	_body = look.trim_prefix("characters/")
	_body_material = BakedModel.material(look, tone, BAKED_SKIN)
	_rig.dress(self, BakedModel.parts(look)["Body"], _body_material)


## Body armor and helmet over the clothes (tools/models/gear.py): a vest made to
## fit this look, a helmet for a man's or a woman's head. Skinned to the same
## bones, so they move with the body. Training kit is armor too.
func _put_on_armor(kit: Loadout) -> void:
	if kit == null:
		return
	var woman := _body.ends_with("_f")
	if kit.armor:
		_wear("characters/gear/%s_%s" % [_body, kit.armor.id])
	if kit.helmet:
		# The hair it covers isn't drawn (tools/models/people.py under_helmet).
		_body_material.set_shader_parameter(&"hide_marked", true)
		_wear("characters/gear/%s%s" % [kit.helmet.id, "_f" if woman else ""])


func _wear(path: String) -> void:
	if not ResourceLoader.exists("res://assets/models/%s.glb" % path):
		return
	_rig.wear(BakedModel.parts(path)["Gear"], BakedModel.material(path, Color.WHITE, BAKED_SKIN))


func uses_female_voice() -> bool:
	return _body.ends_with("_f")


## Shared by the dressed figure and its dialogue portrait.
static func operator_look(id: int, slot := -1, staged := false) -> String:
	var pick := slot / 2 if slot >= 0 else id / (SKIN_TONES.size() * 3)
	var woman := (id / SKIN_TONES.size()) % 3 == 0
	if slot >= 0:
		woman = slot % 2 == 1
	elif staged:
		woman = id % 2 == 1
	return OPERATOR_LOOKS[pick % OPERATOR_LOOKS.size()] + ("_f" if woman else "")


## Which baked character to be; `pick` chooses among several.
func _pick_look(pick: int) -> String:
	match preset:
		Preset.PLAIN_CLOTHES:
			return "plain"
		Preset.OFFICER:
			return "officer"
	var looks := unit.looks if unit and not unit.looks.is_empty() else HOSTILE_LOOKS
	return looks[pick % looks.size()]


## Puts `weapon` in the hands (WeaponHandler.weapon_changed): the other gun
## goes on the back or in the holster.
func show_weapon(weapon: WeaponData) -> void:
	if _gun == null or weapon == null:
		return
	for child in _gun.get_children():
		child.queue_free()
	_set_held_weapon(weapon)
	if _kit and _slung:
		var pistol_out := weapon == _kit.secondary and weapon != _kit.primary
		_slung.visible = pistol_out
		_holstered.visible = not pistol_out


func _process(delta: float) -> void:
	_time += delta
	if pose != Pose.DOWN:
		_fall = move_toward(_fall, 1.0 if pose == Pose.HURT else 0.0, delta / (FALL_TIME if pose == Pose.HURT else Wounds.RISE_TIME))
	else:
		_fall = minf(_fall + delta / FALL_TIME, 1.0)
		_apply_pose(delta)
		if _fall >= 1.0:
			set_process(false)
		return
	var velocity := forced_direction * maxf(forced_speed, 0.0)
	var aiming := false
	if unit:
		if forced_speed < 0.0:
			velocity = global_basis.inverse() * unit.get_real_velocity()
			velocity.y = 0.0
		aiming = unit.perception.has_visible_enemy() or unit.perception.angle_point != Vector3.INF
	_ease = 1.0 - exp(-22.0 * delta)
	_gait = _gait.lerp(velocity, 1.0 - exp(-12.0 * delta))
	var high := false
	if unit and not aim_override:
		_raise = unit.weapon.readiness
		high = unit.weapon.carry == WeaponHandler.Carry.HIGH
	else:
		_raise = move_toward(_raise, 1.0 if aiming or aim_override else 0.0, delta * 5.0)
	_wince = move_toward(_wince, 0.0, delta / WINCE_TIME)
	if _time > _work_until:
		hands_at = Vector3.INF
	if _time > _cuffed_until:
		cuffed_by = -1.0
	if _time > _door_until:
		_door_method = -1
	var kicking := _door_method == Breach.Method.KICK and not _door_trying
	var chamber := 1.0 - smoothstep(KICK_STRIKE, KICK_CHAMBER, _door_left) if kicking else 0.0
	var out := 1.0 - smoothstep(0.0, KICK_STRIKE, _door_left) if kicking else 0.0
	_kick_chamber = lerpf(_kick_chamber, chamber, 1.0 - exp(-18.0 * delta))
	_kick_out = lerpf(_kick_out, out, 1.0 - exp(-30.0 * delta))
	_muzzle_down = move_toward(_muzzle_down, 1.0 if _door_method == Breach.Method.SHOTGUN and not _door_trying else 0.0, delta * 4.0)
	_tuck = move_toward(_tuck, 1.0 if _gun and unit and not _is_dazed() and (high or _wall_ahead()) else 0.0, delta * 6.0)
	# The stride keeps up with the body while it's still getting going.
	_phase = fposmod(_phase + delta * maxf(_gait.length(), velocity.length()) / _cycle_length(), 1.0)
	_fade = minf(_fade + delta / POSE_TIME, 1.0)
	_spring(minf(delta, 1.0 / 30.0))
	if is_visible_in_tree():
		_apply_pose(delta)
	else:
		_feet_placed = false


## Everything with weight: pulled to where it belongs, overshooting a little.
func _spring(delta: float) -> void:
	_slow_gait = _slow_gait.lerp(_gait, 1.0 - exp(-5.0 * delta))
	_lean_speed += ((_gait - _slow_gait - _lean) * 90.0 - _lean_speed * 13.0) * delta
	_lean += _lean_speed * delta
	_kick_speed += (-_kick * 420.0 - _kick_speed * 28.0) * delta
	_kick += _kick_speed * delta
	_jolt_speed += (-_jolt * 110.0 - _jolt_speed * 13.0) * delta
	_jolt += _jolt_speed * delta
	# The head gets there first in a turn. With nothing going on it looks about.
	var look := 0.0
	if unit:
		look = clampf(unit.turn_left(), -0.95, 0.95)
	if _raise < 0.3:
		look += 0.2 * sin(_time * 0.55 + _own.x * 9.0) * sin(_time * 0.31 + _own.y * 9.0) * (1.0 - _raise / 0.3)
	_look = lerpf(_look, look, 1.0 - exp(-9.0 * delta))


## A shot: the gun comes back and up (WeaponHandler.fired).
## The aim's real wander and kick (WeaponHandler.aim_offset) shown on the gun, a
## little larger so it reads from the camera's height.
const AIM_SHOWN := 1.5


func recoil(weapon: WeaponData) -> void:
	_kick_speed += 26.0 if weapon.id == &"shotgun" else 13.0 if weapon.slot == ItemData.Slot.SECONDARY else 10.0


## Knocked by a round from `source` that landed on `zone`, and stays on their feet: a
## body hit folds them, an arm hit spins that shoulder back, a leg hit buckles the knee.
func flinch(amount: float, zone: Wounds.Zone, source: Unit) -> void:
	_wince = 1.0
	_wince_zone = zone
	_wince_side = 1.0 if _dice.randf() < 0.5 else -1.0
	_wince_way = Vector3.ZERO
	if source == null:
		return
	var push := global_basis.inverse() * (global_position - source.global_position)
	push.y = 0.0
	_wince_way = push.normalized()
	_jolt_speed += Vector3.UP.cross(push.normalized()) * clampf(amount / 12.0, 1.2, 4.5) + Vector3.UP * _own.z * 1.5


## Drops to the floor: shot, or out of a training run. `onto_back` when hit
## from the front. Finishes even if the game pauses.
func go_down(onto_back: bool) -> void:
	# Already lying there: no need to fall again.
	if pose != Pose.HURT:
		_fall = 0.0
	_faded_from = _joints_now() if _rig else []
	pose = Pose.DOWN
	_fall_way = 1.0 if onto_back else -1.0
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)


## Gun down and the support hand busy: dazed, reeling, or in a clinch.
func _is_dazed() -> bool:
	return pose in [Pose.DAZED, Pose.REEL, Pose.CLINCH, Pose.HELD]


## The flinch now, 0-1: there at once, and eased off.
func _winced() -> float:
	return smoothstep(0.0, 0.85, _wince)


func _apply_pose(delta := 0.0) -> void:
	_move_joints(delta)
	_rig.follow()


func _move_joints(delta: float) -> void:
	if pose == Pose.DOWN:
		_pose_down()
		return
	var kneeling := pose == Pose.CROUCH and _gait.length() < WALKING
	if _is_dazed():
		kneeling = unit != null and unit.crouching or pose == Pose.REEL and _wince_zone == Wounds.Zone.LEG
	var low_work := _working() and _gait.length() < WALKING and ((hands_at - global_position).y < KNEEL_BELOW or work == Work.PICK)
	if low_work and pose in [Pose.STAND, Pose.CROUCH]:
		kneeling = true
	var sitting := _sitting() and pose != Pose.CRAWL
	if sitting:
		kneeling = false
	var showing: int = pose if kneeling or pose in [Pose.COWER, Pose.SURRENDER, Pose.CUFFED, Pose.DAZED, Pose.REEL, Pose.CLINCH, Pose.HELD, Pose.CRAWL] else Pose.STAND
	if sitting:
		showing += SITTING_SHOWN
	elif low_work and kneeling:
		showing += WORKING_SHOWN
	if showing != _shown:
		if _shown >= 0 and is_inside_tree():
			_faded_from = _joints_now()
			_fade = 0.0
		_shown = showing
	_pose_upright(delta, kneeling)
	if _fade < 1.0:
		_mix_from(_faded_from, smoothstep(0.0, 1.0, _fade))
	if _fall <= 0.0:
		return
	if pose != Pose.HURT:
		_pose_rising()
		return
	# Part of the way to the floor.
	var upright := _joints_now()
	_pose_hurt()
	_mix_from(upright, smoothstep(0.0, 1.0, _fall))


func _joints_now() -> Array[Transform3D]:
	var now: Array[Transform3D] = []
	for joint in _rig.joints:
		now.append(joint.transform)
	if _gun:
		now.append(_gun.transform)
	return now


## Leaves the joints `weight` of the way from `from` to where they are.
func _mix_from(from: Array[Transform3D], weight: float) -> void:
	for k in _rig.joints.size():
		_rig.joints[k].transform = from[k].interpolate_with(_rig.joints[k].transform, weight)
	if _gun and from.size() > _rig.joints.size():
		_gun.transform = from[-1].interpolate_with(_gun.transform, weight)


func _pose_upright(delta: float, kneeling: bool) -> void:
	var torso := _rig.torso
	_rig.hips.rotation = Vector3.ZERO
	torso.rotation = Vector3.ZERO
	if pose == Pose.COWER:
		_pose_cower()
		return
	_stow_gun(_working() or pose == Pose.CRAWL)
	if _gun:
		_gun.visible = pose != Pose.SURRENDER and pose != Pose.CUFFED and (pose != Pose.HURT or _fall < 0.5) and not _put_away
	if pose == Pose.CRAWL:
		_pose_crawl(delta)
		return
	var breath := sin(_time * (1.7 + _own.x * 0.2) + _own.y * 9.0)
	if pose == Pose.SURRENDER:
		if _sitting():
			_pose_seated()
		else:
			_pose_kneel()
		torso.rotation = Vector3(0.05 + breath * 0.015, 0.0, 0.0)
		_rig.settle_spine()
		_rig.head.rotation = Vector3(-0.22, 0, 0)
		# Hands on the back of the head, elbows out; being cuffed, brought down
		# and round behind the back one at a time.
		for i in 2:
			var side := FigureRig.side_of(i)
			var on_head := Vector3(side * 0.06, 0.83, 0.03)
			var head_way := FigureRig.hand_way(i, Vector3(-side, 0.35, 0.25), Vector3(0, -0.75, -0.5))
			var down := _brought_down(i)
			if down <= 0.0:
				_rig.hold(i, on_head, head_way, 0.0, Vector3(side, 0.1, -0.25))
				_rig.close_hand(i, FigureRig.Grip.FLAT, 0.3)
				continue
			var cuffed := CUFFS + Vector3(side * CUFF_GAP, 0.0, 0.0)
			var cuffed_way := FigureRig.hand_way(i, Vector3(-side * 0.4, -0.9, 0.1), Vector3(side * 0.2, 0.0, 1.0))
			# Out round the side, not through the body.
			var point := on_head.lerp(cuffed, down) + Vector3(side * 0.22, -0.05, 0.1) * sin(down * PI)
			var way := Basis(head_way.get_rotation_quaternion().slerp(cuffed_way.get_rotation_quaternion(), down))
			_rig.hold(i, point, way, 0.0, Vector3(side, 0.1, -0.25).lerp(Vector3(side, 0.0, 0.8), down))
			_rig.close_hand(i, FigureRig.Grip.RELAXED, 0.3)
		return
	if pose == Pose.CUFFED:
		_pose_cuffed(breath)
		return
	var speed := _gait.length()
	var stride := clampf(speed / 3.0, 0.0, 1.0)
	if _sitting():
		_pose_seated()
		stride = 0.0
	elif kneeling:
		_pose_kneel()
		torso.rotation = Vector3(-0.07, 0.0, 0.0)
	else:
		_legs(delta, speed)
		# Weight over the front foot, more so behind a raised gun or at a run.
		torso.rotation.x += -0.03 - 0.04 * _raise - (0.08 * stride + 0.2 * clampf((speed - 2.3) / 1.5, 0.0, 1.0)) * maxf(0.0, -_gait.normalized().z)
		if _kick_chamber > 0.01:
			_kick_leg()
	# Leaning in over a shotgun on the lock.
	torso.rotation.x -= 0.18 * _muzzle_down
	# Into a start, against a stop, and away from a hit.
	torso.rotation.x += clampf(_lean.z * 0.09, -0.2, 0.2)
	torso.rotation.z += clampf(-_lean.x * 0.08, -0.16, 0.16)
	torso.rotation.x += breath * 0.012 + _kick * 0.05
	var winced := _winced()
	match _wince_zone:
		Wounds.Zone.ARM:
			torso.rotation += Vector3(-0.1, -_wince_side * 0.5, -_wince_side * 0.2) * winced
		Wounds.Zone.LEG:
			torso.rotation += Vector3(-0.24, 0.0, -_wince_side * 0.12) * winced
		_:
			torso.rotation.x -= 0.42 * winced
	if pose == Pose.CLINCH:
		# Leaning into him, working to keep him tied up.
		torso.rotation += Vector3(-0.3, 0.12 * sin(_time * 4.1), 0.08 * sin(_time * 5.3))
	elif pose == Pose.HELD:
		# Pushed back, twisting to get loose.
		torso.rotation += Vector3(0.16, 0.3 * sin(_time * 6.0 + _own.x), 0.12 * sin(_time * 4.4))
	elif _is_dazed():
		# Bent over it, and not steady.
		torso.rotation += Vector3(-0.5 if pose == Pose.REEL else -0.26, 0.1 * sin(_time * 1.7), 0.09 * sin(_time * 2.6 + _own.x * 3.0))
	if not _jolt.is_zero_approx():
		torso.basis = Basis(_jolt.normalized(), minf(_jolt.length(), 0.7)) * torso.basis
	if _working() and not _is_dazed():
		_work_hands()
		return
	if _gun and not _put_away:
		_hold_gun(breath)
		return
	_rig.settle_spine()
	if _is_dazed():
		_face_dazed()
		_rig.swing_arm(1, 0.35 - torso.rotation.x, 0.5, 0.1)
		_rig.close_hand(1, FigureRig.Grip.RELAXED, 0.2)
		_free_hand()
		return
	if panicked:
		var flail := sin(_time * 11.0)
		_rig.swing_arm(0, 1.1 + flail * 0.5, 1.3, -0.35)
		_rig.swing_arm(1, 1.1 - flail * 0.5, 1.3, -0.35)
		# Looks back at the building every so often.
		_face(smoothstep(0.6, 1.0, sin(_time * 2.3)) * 1.3, 0.05, 0.0)
		return
	# Arms swing opposite the legs, from the shoulder and then the elbow, hanging a
	# little away from the hips.
	for i in 2:
		var ahead := sin(_phase * TAU + (PI if i == 0 else 0.0)) * minf(stride * 1.6, 1.0)
		var late := sin(_phase * TAU - 0.5 + (PI if i == 0 else 0.0)) * minf(stride * 1.6, 1.0)
		_rig.swing_arm(i, ahead * lerpf(0.34, 0.6, stride) - 0.02 + breath * 0.01, 0.2 + 1.0 * stride * stride + maxf(0.0, late) * 0.35, 0.08 + breath * 0.008)
		_rig.close_hand(i, FigureRig.Grip.FIST if speed > 2.6 else FigureRig.Grip.RELAXED, 0.15)
	_face(_look, 0.02, 0.0)


## Hands on `point` for a moment (call it every tick the work goes on).
func work_at(point: Vector3, kind := Work.CUFF) -> void:
	hands_at = point
	work = kind
	_work_until = _time + WORK_LAPSE


## Working a door this tick (call it every tick the work goes on): trying the
## handle or opening it (the support hand on the handle), picking (kneeling at
## the lock), prying, setting a charge (both hands, gun stowed), kicking (as
## `left` runs out the knee comes up and the foot goes in) or a shotgun breach
## (muzzle down on the lock).
func door_work(method: Breach.Method, trying: bool, handle: Vector3, left: float) -> void:
	_door_method = method
	_door_trying = trying
	_door_handle = handle
	_door_left = left
	_door_until = _time + WORK_LAPSE
	if trying:
		return
	match method:
		Breach.Method.PICK:
			work_at(handle, Work.PICK)
		Breach.Method.PRY:
			work_at(handle, Work.PRY)
		Breach.Method.CHARGE:
			work_at(handle + Vector3.UP * 0.15, Work.PLACE)


## On the handle with the support hand: trying it, or opening the door.
func _on_handle() -> bool:
	return _door_method >= 0 and (_door_trying or _door_method == Breach.Method.OPEN)


## Being cuffed, `progress` 0-1 of the way (call it every tick it goes on).
func being_cuffed(progress: float) -> void:
	cuffed_by = clampf(progress, 0.0, 1.0)
	_cuffed_until = _time + WORK_LAPSE


## Where his wrists are, in the world: what a cuffer reaches for.
func wrists() -> Vector3:
	if _rig == null:
		return global_position + Vector3.UP * 0.6
	return (_rig.hand[0].global_position + _rig.hand[1].global_position) * 0.5


## The front of his chest, in the world: where a wound gets worked on.
func chest_point() -> Vector3:
	if _rig == null:
		return global_position + Vector3.UP * 1.1
	return global_transform * (_rig.chest() * Vector3(0.0, 0.22, -0.14))


func _working() -> bool:
	return hands_at != Vector3.INF and _rig != null and is_inside_tree()


## How far (0-1) hand `i` has come down off the head while being cuffed: the
## first hand in the first half, the other after it.
func _brought_down(i: int) -> float:
	if cuffed_by < 0.0:
		return 0.0
	var start := 0.05 if i == 1 else 0.45
	return smoothstep(start, start + 0.45, cuffed_by)


## Puts the gun away (on the sling, in the holster, or out of sight if that's
## all he has) for hands work or a crawl, and back as it was afterwards.
func _stow_gun(away: bool) -> void:
	if away == _put_away:
		return
	_put_away = away
	if _slung == null:
		return
	if away:
		_was_slung = _slung.visible
		_was_holstered = _holstered.visible
		_slung.visible = true
		_holstered.visible = true
	else:
		_slung.visible = _was_slung
		_holstered.visible = _was_holstered


## The kick: the right knee comes up as the attempt runs out, then the foot is
## driven out flat into the door beside the handle, leaning back against it.
func _kick_leg() -> void:
	var leg := FigureRig.R
	_rig.thigh[leg].rotation = Vector3(lerpf(0.0, 1.55, _kick_chamber) - 0.25 * _kick_out, 0.0, 0.05)
	_rig.knee[leg].rotation = Vector3(lerpf(-0.1, -2.0, _kick_chamber) * (1.0 - 0.9 * _kick_out), 0.0, 0.0)
	_rig.foot[leg].rotation = Vector3(-0.5 * _kick_out, 0.0, 0.0)
	_rig.toe[leg] = 0.0
	_rig.torso.rotation.x += 0.12 * _kick_chamber + 0.18 * _kick_out


## The support hand on the handle, turning it back and forth (trying it) or
## turning it and pushing (opening), the gun held in the other.
func _hand_on_handle() -> void:
	var here := global_transform.affine_inverse() * _door_handle
	var chest := _rig.chest().affine_inverse()
	var twist := sin(_time * 9.0) * 0.45 if _door_trying else 0.6
	var push := 0.0 if _door_trying else 0.08 * (1.0 - smoothstep(0.0, 0.4, _door_left))
	var toward := Vector3(here.x, 0.0, here.z).normalized() if Vector2(here.x, here.z).length() > 0.05 else Vector3.FORWARD
	var way := Basis(toward, twist) * FigureRig.hand_way(0, toward + Vector3.DOWN * 0.2, Vector3.RIGHT)
	_rig.hold(0, chest * (here + toward * push), chest.basis * way, 0.012, chest.basis * Vector3(-0.8, -0.6, 0.2))
	_rig.close_hand(0, FigureRig.Grip.GRIP, 0.4)


## Both hands at hands_at: leaning in, working at it (cuffs: closing on the
## wrists in turn; a wound: pressing down on it), eyes on the hands.
func _work_hands() -> void:
	var torso := _rig.torso
	var here := global_transform.affine_inverse() * hands_at
	var ahead := Vector2(here.x, here.z).length()
	# Leans over what's in front, more the lower and further it is.
	var low := clampf((1.1 - here.y) / 0.9, 0.0, 1.0)
	torso.rotation.x -= clampf(0.2 + 0.5 * low + 0.6 * maxf(0.0, ahead - WORK_REACH), 0.0, 0.95)
	_rig.settle_spine()
	var chest := _rig.chest().affine_inverse()
	# Prying: heaving back on the bar in pulls.
	var heave := maxf(0.0, sin(_time * 3.2)) if work == Work.PRY else 0.0
	torso.rotation.x += 0.35 * heave
	if work == Work.PRY:
		_rig.settle_spine()
		chest = _rig.chest().affine_inverse()
	var toward := Vector3(here.x, 0.0, here.z).normalized() if ahead > 0.05 else Vector3.FORWARD
	for i in 2:
		var side := FigureRig.side_of(i)
		var point := here
		var way := FigureRig.hand_way(i, Vector3(-side * 0.3, -0.7, -0.6), Vector3.DOWN)
		var grip := FigureRig.Grip.GRIP
		match work:
			Work.CUFF, Work.TREAT:
				var phase := _time * (6.5 if work == Work.CUFF else 3.0) + (PI if i == 0 else 0.0)
				var motion := Vector3(sin(phase) * WORK_MOTION, absf(cos(phase)) * WORK_MOTION * (1.5 if work == Work.TREAT else 0.6), 0.0)
				point += Vector3(side * (0.05 if work == Work.CUFF else 0.07), 0.02, 0.0) + motion
				grip = FigureRig.Grip.GRIP if work == Work.CUFF else FigureRig.Grip.FLAT
			Work.PICK:
				# Tension wrench steady in one hand, the pick working in the other.
				point += Vector3(side * 0.035, -0.02 * float(i == 0), 0.0) - toward * 0.06
				if i == 1:
					point += Vector3(sin(_time * 17.0) * 0.006, cos(_time * 13.0) * 0.008, 0.0)
				way = FigureRig.hand_way(i, toward, Vector3(-side, 0.0, 0.0))
				grip = FigureRig.Grip.TRIGGER
			Work.PRY:
				# One hand over the other on the bar, pulled back with each heave.
				point += Vector3(0.0, 0.18 if i == 1 else -0.12, 0.0) - toward * (0.25 + 0.12 * heave)
				way = FigureRig.hand_way(i, Vector3(-side, 0.0, 0.0), -toward)
			Work.PLACE:
				# Flat on the door, pressing the charge on.
				point += Vector3(side * 0.12, 0.0, 0.0) - toward * 0.04 + toward * 0.01 * sin(_time * 5.0)
				way = FigureRig.hand_way(i, Vector3.UP, toward)
				grip = FigureRig.Grip.FLAT
		_rig.hold(i, chest * point, chest.basis * way, 0.0, chest.basis * Vector3(side, -0.6, 0.3))
		_rig.close_hand(i, grip, 0.35)
	var look := here - (_rig.chest() * _rig.head.position)
	_face(atan2(-look.x, -look.z) * 0.6, atan2(look.y, Vector2(look.x, look.z).length()), 0.0)


## Flat on the floor, up on the forearms, legs trailing: each arm reaches out,
## plants and pulls him up to it while the other comes forward. The body rolls
## a little with each pull; stopped, he rests on both forearms looking ahead.
func _pose_crawl(delta: float) -> void:
	_feet_placed = false
	_height = 0.0
	var speed := _gait.length()
	_crawl_phase = fposmod(_crawl_phase + delta * speed / CRAWL_STRIDE, 1.0)
	var going := clampf(speed / 0.25, 0.0, 1.0)
	var roll := sin(_crawl_phase * TAU) * 0.12 * going
	_rig.hips.position = Vector3(0.0, 0.17, 0.32)
	_rig.hips.basis = Basis(Vector3.RIGHT, -PI / 2.0 + 0.08) * Basis(Vector3.UP, roll)
	# Chest up off the floor on the elbows, head up to see where he's going.
	_rig.torso.rotation = Vector3(0.32, -roll * 0.6, 0.0)
	_rig.settle_spine()
	_face(0.0, 0.05, -roll * 0.5)
	for i in 2:
		var side := FigureRig.side_of(i)
		# The hip that's hurt: the legs just drag, a little apart.
		_rig.thigh[i].rotation = Vector3(0.08, 0.0, side * 0.1)
		_rig.knee[i].rotation = Vector3(-0.18 - 0.1 * float(i), 0.0, 0.0)
		_rig.foot[i].rotation = Vector3(-1.1, 0.0, side * 0.2)
		_rig.toe[i] = 0.0
	var chest := _rig.chest().affine_inverse()
	for i in 2:
		var side := FigureRig.side_of(i)
		var t := fposmod(_crawl_phase + (0.5 if i == 0 else 0.0), 1.0)
		var reach := -0.64
		var pulled := -0.64 + CRAWL_STRIDE * CRAWL_PLANTED
		var z: float
		var lift := 0.0
		if t < CRAWL_PLANTED:
			z = lerpf(reach, pulled, t / CRAWL_PLANTED)
		else:
			var back := (t - CRAWL_PLANTED) / (1.0 - CRAWL_PLANTED)
			z = lerpf(pulled, reach, smoothstep(0.0, 1.0, back))
			lift = sin(back * PI) * CRAWL_LIFT
		z = lerpf(-0.48, z, going)
		var point := Vector3(side * 0.2, 0.025 + lift * going, z)
		_rig.hold(i, chest * point, chest.basis * FigureRig.hand_way(i, Vector3(-side * 0.25, 0.0, -1.0), Vector3.DOWN), 0.0, chest.basis * Vector3(side * 0.8, -1.0, 0.2))
		_rig.close_hand(i, FigureRig.Grip.FLAT if lift < 0.02 else FigureRig.Grip.RELAXED, 0.3)


## Turns the head `yaw` from straight ahead and `pitch` up, in the model's space: it
## stays level whatever the chest does.
func _face(yaw: float, pitch: float, tilt: float) -> void:
	var jolt := Basis.from_euler(_jolt * 0.5)
	_rig.head.basis = (_rig.hips.basis * _rig.torso.basis).inverse() * jolt * Basis.from_euler(Vector3(pitch, yaw, tilt))


## Flashed: head down, shaking it off. Shot: chin in, looking at it.
func _face_dazed() -> void:
	if pose == Pose.CLINCH or pose == Pose.HELD:
		_face(0.1 * sin(_time * 3.0), -0.15, 0.0)
	elif pose == Pose.REEL:
		_face(0.12 * sin(_time * 5.0), -0.5, 0.1 * sin(_time * 3.1))
	else:
		_face(0.22 * sin(_time * 7.0) * maxf(0.0, sin(_time * 1.9)), -0.38, 0.12 * sin(_time * 2.2))


## The support hand: over the eyes when flashed, on the wound when shot.
func _free_hand() -> void:
	if pose == Pose.CLINCH:
		# Fist in his collar, forearm across him.
		_rig.hold(0, Vector3(0.02, 0.28 + 0.03 * sin(_time * 4.0), -0.52), FigureRig.hand_way(0, Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0)), 0.0, Vector3(-0.8, -0.5, 0.0))
		_rig.close_hand(0, FigureRig.Grip.FIST, 0.3)
		return
	if pose == Pose.HELD:
		# Shoving at the man holding him.
		_rig.hold(0, Vector3(0.0, 0.25 + 0.05 * sin(_time * 6.0), -0.4), FigureRig.hand_way(0, Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0)), 0.0, Vector3(-0.8, -0.6, 0.0))
		_rig.close_hand(0, FigureRig.Grip.FLAT, 0.3)
		return
	if pose == Pose.DAZED:
		var head := _rig.head.transform
		_rig.hold(0, head * Vector3(0.0, 0.13, -0.15), head.basis * FigureRig.hand_way(0, Vector3(1.0, 0.25, 0.0), Vector3(0.0, 0.0, 1.0)), 0.0, Vector3(-0.8, -0.8, -0.3))
		_rig.close_hand(0, FigureRig.Grip.FLAT, 0.3)
		return
	if _wince_zone == Wounds.Zone.LEG:
		# On the thigh that's up in front.
		var thigh := _rig.torso.transform.affine_inverse() * _rig.thigh[0].transform
		_rig.hold(0, thigh * Vector3(0.0, -0.24, -0.09), thigh.basis * FigureRig.hand_way(0, Vector3(0.7, -0.7, 0.0), Vector3(0.0, 0.0, 1.0)), 0.0, Vector3(-1.0, -0.2, 0.3))
	else:
		_rig.hold(0, Vector3(0.0, 0.22, -0.13), FigureRig.hand_way(0, Vector3(1.0, -0.15, -0.1), Vector3(0.0, 0.0, 1.0)), 0.0, Vector3(-0.9, -0.6, 0.1))
	_rig.close_hand(0, FigureRig.Grip.WRAP, 0.3)


## Metres covered by one step of each foot: longer the faster they go.
func _cycle_length() -> float:
	return lerpf(0.85, 2.6, clampf((_gait.length() - 0.8) / 3.4, 0.0, 1.0))


# --- Legs ----------------------------------------------------------------------

## Places both feet, then the hips over them. Walking, a foot on the floor stays where
## it is while the body passes over it, then swings ahead, whichever way they're going.
## Standing, feet stay planted and step one at a time when the body has turned or moved
## off them.
func _legs(delta: float, speed: float) -> void:
	var soles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var yaws: Array[float] = [0.0, 0.0]
	var tips: Array[float] = [0.0, 0.0]
	var up: Array[float] = [0.0, 0.0]
	var place := global_transform if is_inside_tree() else transform
	var facing := place.basis.get_euler().y
	var hips := _rig.hips
	var run := clampf((speed - 2.3) / 1.5, 0.0, 1.0)
	# Standing easy the legs are straight; with a gun the knees give a little, more so with it up.
	var height := FigureRig.HIP_HEIGHT - (0.0005 if _gun == null else 0.002 + 0.015 * _raise)
	var shift := Vector3.ZERO
	var limp := 0.0
	if speed < WALKING:
		_pace = 0.0
		_stand(delta, place, facing)
		for i in 2:
			soles[i] = place.affine_inverse() * _foot_at[i]
			yaws[i] = angle_difference(facing, _foot_yaw[i])
			if _step[i] >= 0.0:
				up[i] = sin(_step[i] * PI)
				tips[i] = -0.3 * up[i]
		# The hips stay between the feet, and settle on one and then the other.
		var middle := (soles[0] + soles[1]) * 0.5
		shift = Vector3(middle.x, 0.0, middle.z) * 0.7 + Vector3(0.0, 0.0, -0.02 * _raise if _gun else 0.0) + Vector3((up[0] - up[1]) * 0.035 + 0.012 * sin(_time * 0.6 + _own.z * 9.0), 0.0, 0.0)
		hips.rotation.y = clampf((yaws[0] + yaws[1]) * 0.35, -0.6, 0.6) - 0.14 * _raise * float(_long_gun and _gun != null)
		hips.rotation.z = (up[0] - up[1]) * 0.05
	else:
		var way := _gait / speed
		# The hips turn part of the way to a sidestep. Backing up, they line up with the
		# opposite of the way they go.
		var ahead := way if way.z < 0.35 else -way
		var turn := clampf(atan2(-ahead.x, -ahead.z), -0.7, 0.7)
		# Both feet are off the floor for a moment in a run.
		var planted := lerpf(0.62, 0.36, run)
		var reach := _cycle_length() * planted * 0.5
		var fresh := not _feet_placed or delta <= 0.0
		if _pace <= 0.0 and not fresh:
			_set_off(place.affine_inverse(), way, planted, reach)
		_pace = 1.0 if fresh else minf(_pace + delta / 0.22, 1.0)
		var into := smoothstep(0.0, 1.0, _pace)
		# Feet only roll heel to toe going forwards.
		var roll := maxf(0.0, -way.z)
		var along: Array[float] = [0.0, 0.0]
		for i in 2:
			var side := FigureRig.side_of(i)
			var t := fposmod(_phase + 0.5 * i, 1.0)
			var toe := 0.0
			var beside := Vector3(side * lerpf(0.095, 0.06, run), 0.0, 0.0)
			var yaw := -side * TOES_OUT + turn * 0.5
			if t < planted:
				# Lands on the heel, rolls flat, and pushes off with the toes.
				var on := t / planted
				var push := smoothstep(0.5, 1.0, on) * lerpf(PUSH_OFF, 1.0, run)
				tips[i] = lerpf(HEEL_STRIKE * (1.0 - 0.7 * run), 0.0, smoothstep(0.0, 0.2, on)) - push
				toe = push
				along[i] = lerpf(reach, -reach, on)
				var due := beside + way * along[i]
				if fresh or not _down[i]:
					_foot_at[i] = place * due
					_foot_yaw[i] = facing + yaw
				_down[i] = true
				# It stays where it landed, unless the body has gone somewhere else entirely.
				soles[i] = place.affine_inverse() * _foot_at[i]
				soles[i].y = 0.0
				var astray := soles[i] - due
				if astray.length() > ASTRAY:
					soles[i] = due + astray.limit_length(ASTRAY)
				yaws[i] = yaw + clampf(angle_difference(yaw, angle_difference(facing, _foot_yaw[i])), -0.7, 0.7)
			else:
				var swing := (t - planted) / (1.0 - planted)
				along[i] = _swing(swing, reach, -2.0 * reach / planted * (1.0 - planted))
				var due := beside + way * along[i]
				if _down[i] and not fresh:
					_slip[i] = place.affine_inverse() * _foot_at[i] - due
					_slip_yaw[i] = angle_difference(yaw, angle_difference(facing, _foot_yaw[i]))
				elif fresh:
					_slip[i] = Vector3.ZERO
					_slip_yaw[i] = 0.0
				_down[i] = false
				var left := 1.0 - smoothstep(0.0, 0.9, swing)
				up[i] = sin(swing * PI)
				soles[i] = due + _slip[i] * left
				# Running, the heel kicks up behind before the leg comes through.
				soles[i].y = pow(up[i], 1.3) * 0.06 * (1.0 - run) + sin(pow(swing, 0.7) * PI) * 0.3 * run
				yaws[i] = yaw + _slip_yaw[i] * left
				tips[i] = lerpf(-lerpf(PUSH_OFF, 1.0, run), HEEL_STRIKE * (1.0 - 0.7 * run), smoothstep(0.0, 0.85, swing))
				toe = maxf(0.0, -tips[i]) * (1.0 - smoothstep(0.0, 0.3, swing))
			tips[i] *= roll * into
			_rig.toe[i] = toe * roll * into
			_foot_at[i] = place * soles[i]
			_foot_yaw[i] = facing + yaws[i]
		_feet_placed = true
		# The pelvis goes with the leading leg, drops on the side that's in the air and
		# rides over the foot that isn't.
		var lead := clampf((along[1] - along[0]) / (2.0 * reach), -1.0, 1.0) * into
		hips.rotation = Vector3(-0.05 * run, turn * into + 0.13 * lead * roll, (up[0] - up[1]) * 0.055 * into)
		shift = Vector3((up[0] - up[1]) * 0.022 * into, 0.0, 0.0)
		# Long strides stay lower, so they don't bob.
		height -= (0.006 + 0.016 * clampf((speed - 0.8) / 1.6, 0.0, 1.0)) * into
		if unit and unit.wounds.legs > 0:
			# A limp: dips and leans onto the bad leg's step.
			limp = maxf(0.0, sin(_phase * TAU)) * into
	# A hit drops them onto their knees' give, most of all in the leg.
	var winced := _winced()
	var leg_hit := _wince_zone == Wounds.Zone.LEG
	height -= (0.13 if leg_hit else 0.045) * winced
	shift += _wince_way * 0.06 * winced
	if leg_hit:
		hips.rotation.z -= _wince_side * 0.14 * winced
	if _is_dazed():
		height -= 0.1 if pose == Pose.REEL else 0.08 if pose == Pose.CLINCH else 0.06
		shift += Vector3(0.03 * sin(_time * 2.6 + _own.x * 3.0), 0.0, 0.02 * sin(_time * 1.7))
	# The chest undoes most of what the hips do, so the gun and the eyes stay on target.
	var counter := hips.rotation
	_rig.torso.rotation = Vector3(-counter.x, -counter.y * lerpf(1.25, 1.0, _raise), -counter.z * 1.1 + 0.14 * limp)
	var ankles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for i in 2:
		ankles[i] = _ankle_over(soles[i], yaws[i], tips[i])
		# As tall as the legs allow with the feet where they are.
		var joint := hips.basis * _rig.thigh[i].position + shift
		var apart := Vector2(ankles[i].x - joint.x, ankles[i].z - joint.z).length_squared()
		height = minf(height, ankles[i].y - joint.y + sqrt(maxf(FigureRig.LEG * FigureRig.LEG - apart, 0.3)))
	# They rise gently, but go down at once: a leg that can't reach drags its foot.
	_height = height if _height <= 0.0 or delta <= 0.0 else minf(height, lerpf(_height, height, _ease))
	hips.position = shift + Vector3.UP * (_height - 0.07 * limp)
	for i in 2:
		var flat := Basis(Vector3.UP, yaws[i])
		if speed < WALKING:
			_rig.toe[i] = maxf(0.0, -tips[i])
		_rig.place_leg(i, ankles[i], flat * Basis(Vector3.RIGHT, tips[i]), flat * Vector3.FORWARD)


## Starts the walk cycle where the feet are: the one further ahead carries them while the
## other swings.
func _set_off(to_model: Transform3D, way: Vector3, planted: float, reach: float) -> void:
	var front := 0 if (to_model * _foot_at[0]).dot(way) >= (to_model * _foot_at[1]).dot(way) else 1
	# Already in the air: that one swings.
	for i in 2:
		if _step[i] >= 0.0:
			front = 1 - i
	var on := clampf(0.5 - (to_model * _foot_at[front]).dot(way) / (2.0 * reach), 0.25, 0.7)
	_phase = fposmod(on * planted - 0.5 * front, 1.0)
	for i in 2:
		_step[i] = -1.0
		_down[i] = true


## The swing of a foot from -reach to reach, leaving and landing at the floor's speed
## `pull` so it neither snaps off nor skids.
func _swing(t: float, reach: float, pull: float) -> float:
	var a := t * t * (3.0 - 2.0 * t)
	return lerpf(-reach, reach, a) + pull * 0.6 * (t * (1.0 - t) * (1.0 - t) - t * t * (1.0 - t))


## Keeps the planted feet, and steps with whichever is furthest from where it belongs.
func _stand(delta: float, place: Transform3D, facing: float) -> void:
	# Behind a raised gun the feet go well apart, one ahead, with the legs nearly straight.
	var spread := 0.15 + 0.03 * _raise if _gun else 0.135
	var lead := 0.06 + 0.1 * _raise if _gun else 0.015
	var homes: Array[Vector3] = []
	var turns: Array[float] = []
	var off: Array[float] = [0.0, 0.0]
	for i in 2:
		var side := FigureRig.side_of(i)
		homes.append(place * Vector3(side * spread, 0.0, side * lead))
		# The back foot of a shooter's stance points further out.
		turns.append(facing - side * (TOES_OUT + ((0.45 if side > 0.0 else 0.08) * _raise if _gun else 0.0)))
		off[i] = _foot_at[i].distance_to(homes[i])
		if not _feet_placed or off[i] > 0.9 or delta <= 0.0:
			_foot_at[i] = homes[i]
			_foot_yaw[i] = turns[i]
			_step[i] = -1.0
			off[i] = 0.0
		else:
			off[i] = maxf(off[i] / STEP_OFF, absf(angle_difference(_foot_yaw[i], turns[i])) / STEP_TURN)
	_feet_placed = true
	for i in 2:
		if _step[i] < 0.0:
			var other := _step[1 - i]
			var hanging := _foot_at[i].y - place.origin.y > 0.02
			if hanging or (off[i] > 1.0 and (other < 0.0 or other > 0.75) and (off[i] >= off[1 - i] or other >= 0.0)):
				_step[i] = 0.0
				_step_from[i] = _foot_at[i]
				_step_yaw[i] = _foot_yaw[i]
			continue
		_step[i] = minf(_step[i] + delta / STEP_TIME, 1.0)
		var t := smoothstep(0.0, 1.0, _step[i])
		_foot_at[i] = _step_from[i].lerp(homes[i], t) + Vector3.UP * 0.05 * sin(_step[i] * PI)
		_foot_yaw[i] = lerp_angle(_step_yaw[i], turns[i], t)
		if _step[i] >= 1.0:
			_step[i] = -1.0


## Where the ankle is with the sole at `sole` (model space) pointing `yaw` and tipped by
## `tip` (toes up is positive) over the heel or the ball of the foot.
func _ankle_over(sole: Vector3, yaw: float, tip: float) -> Vector3:
	var edge := FigureRig.HEEL if tip > 0.0 else FigureRig.BALL
	return sole + Vector3.UP * FigureRig.ANKLE + Basis(Vector3.UP, yaw) * (edge - Basis(Vector3.RIGHT, tip) * edge)


# --- Off their feet --------------------------------------------------------------

## The knees give, the body goes over, and the floor stops it. Ends flat with the gun
## beside them.
func _pose_down() -> void:
	var give := smoothstep(0.0, 0.5, _fall)
	var over := pow(clampf((_fall - 0.12) / 0.74, 0.0, 1.0), 2.0)
	var bounce := sin(clampf((_fall - 0.86) / 0.14, 0.0, 1.0) * PI)
	var loose := smoothstep(0.2, 0.95, _fall)
	var back := _fall_way > 0.0
	var hips := _rig.hips
	hips.position = Vector3(0.0, lerpf(lerpf(FigureRig.HIP_HEIGHT, 0.6, give), 0.17, over) + bounce * 0.025, 0.0)
	hips.basis = Basis(Vector3.UP, _own.x * 0.5 * loose) * Basis(Vector3.RIGHT, _fall_way * PI / 2.0 * over) * Basis(Vector3.UP, _own.y * 0.22 * loose)
	# The chest and head whip after the hips.
	var whip := sin(_fall * PI) * -_fall_way
	_rig.torso.rotation = Vector3(whip * 0.4 + bounce * 0.05, _own.z * 0.2 * loose, 0.12 * _own.x * loose)
	_rig.settle_spine()
	_rig.head.rotation = Vector3(whip * 0.45, (0.55 if _own.y > 0.0 else -0.55) * loose, 0.1 * _own.z * loose)
	var buckle := sin(minf(_fall / 0.85, 1.0) * PI) * 0.85
	for i in 2:
		var side := FigureRig.side_of(i)
		# One leg ends up bent under or out, the other straight.
		var bent := (0.75 if (i == 1) == (_own.z > 0.0) else 0.12) * loose
		var out := side * (0.14 + bent * 0.35) * loose
		_rig.thigh[i].rotation = Vector3(buckle + (bent * 0.45 if back else bent * 0.1), -side * bent * 0.5, out)
		_rig.knee[i].rotation = Vector3(-buckle * 2.0 - bent * (1.0 if back else 0.5), 0.0, 0.0)
		_rig.foot[i].rotation = Vector3(buckle - 0.5 * loose, 0.0, 0.0)
		_rig.toe[i] = 0.0
		# The arms fly up a little and land wherever.
		var rest := 0.7 + 0.45 * (_own.y if i == 0 else _own.x)
		_rig.swing_arm(i, sin(_fall * PI) * 0.7 * (1.0 if back else 1.4), 0.15 + 0.25 * loose * float(not back), rest * loose + 0.1)
		_rig.elbow[i].basis = _rig.elbow[i].basis * Basis(Vector3.BACK, side * 0.6 * loose)
		_rig.close_hand(i, FigureRig.Grip.RELAXED, 0.2)
	_rest_on_floor()
	if _gun:
		# Dropped: falls flat on its side next to them.
		_gun.visible = true
		var lying := Transform3D(Basis(Vector3.UP, 0.5 + _own.z * 0.9) * Basis(Vector3.BACK, PI / 2.0), Vector3(0.6 + _own.x * 0.08, 0.035, 0.35 * _fall_way + _own.y * 0.1))
		var falling := Transform3D(Basis.IDENTITY, Vector3(0.12, 1.2, -0.35))
		_gun.transform = _rig.chest().affine_inverse() * falling.interpolate_with(lying, smoothstep(0.1, 0.8, _fall))
	if _fall < 0.4 and _faded_from.size() == _joints_now().size():
		_mix_from(_faded_from, smoothstep(0.0, 0.4, _fall))


## Lifts the body until nothing is through the floor, then bends each arm that still is.
func _rest_on_floor() -> void:
	var hips := _rig.hips
	var chest := _rig.chest()
	var lowest := minf(hips.position.y - 0.12, (chest * Vector3(0.0, 0.42, 0.0)).y - 0.13)
	lowest = minf(lowest, (chest * _rig.head.transform * Vector3(0.0, 0.1, -0.02)).y - 0.1)
	for i in 2:
		lowest = minf(lowest, (chest * _rig.shoulder[i].position).y - 0.07)
		var knee := hips.transform * _rig.thigh[i].transform * _rig.knee[i].transform
		var foot := knee * _rig.foot[i].transform
		lowest = minf(lowest, knee.origin.y - 0.06)
		for point: Vector3 in [FigureRig.BALL, FigureRig.HEEL, FigureRig.BALL + Vector3.FORWARD * 0.07]:
			lowest = minf(lowest, (foot * point).y)
	if lowest < 0.0:
		hips.position.y -= lowest
		chest = _rig.chest()
	for i in 2:
		var wrist := chest * _rig.shoulder[i].transform * _rig.elbow[i].transform * Vector3(0.0, -FigureRig.FOREARM, 0.0)
		var elbow := chest * _rig.shoulder[i].transform * Vector3(0.0, -FigureRig.UPPER_ARM, 0.0)
		if wrist.y < 0.04 or elbow.y < 0.05:
			wrist.y = maxf(wrist.y, 0.04)
			_rig.reach(i, chest.affine_inverse() * wrist, chest.basis.inverse() * Vector3(FigureRig.side_of(i), 0.6, 0.0))


## Curled up on one side, knees in, holding where it hurts and rocking.
func _pose_hurt() -> void:
	var rock := sin(_time * 3.0) * 0.06 + sin(_time * 23.0) * 0.012
	_rig.hips.position = Vector3(0.0, 0.2, 0.1)
	_rig.hips.basis = Basis(Vector3.BACK, -PI / 2.0 + 0.06) * Basis(Vector3.RIGHT, rock)
	_rig.torso.rotation = Vector3(-0.6 + rock, 0.0, 0.0)
	_rig.settle_spine()
	_rig.head.rotation = Vector3(-0.4, rock * 2.0, 0.0)
	_rig.thigh[0].rotation = Vector3(1.35 + rock, 0.0, 0.0)
	_rig.thigh[1].rotation = Vector3(0.95 - rock, 0.0, 0.0)
	_rig.knee[0].rotation = Vector3(-1.7, 0.0, 0.0)
	_rig.knee[1].rotation = Vector3(-1.4, 0.0, 0.0)
	# Hands to the leg if that's it, otherwise to the body.
	var low: bool = unit != null and unit.wounds.legs > 0
	for i in 2:
		var side := FigureRig.side_of(i)
		_rig.foot[i].rotation = Vector3(-0.3, 0.0, 0.0)
		_rig.toe[i] = 0.0
		var at := Vector3(side * 0.04, 0.05 if low else 0.26 + side * 0.03, -0.3 if low else -0.14)
		_rig.hold(i, at, FigureRig.hand_way(i, Vector3(-side, -0.5, -0.1), Vector3(0.0, -0.2, 1.0)), 0.0, Vector3(side * 0.7, -1.0, 0.1))
		_rig.close_hand(i, FigureRig.Grip.WRAP, 0.2)


## Back up from lying curled: onto hands and knees, a foot under them, then up.
func _pose_rising() -> void:
	var upright := _joints_now()
	var along := 1.0 - _fall
	if _gun:
		_gun.visible = pose != Pose.SURRENDER and pose != Pose.CUFFED and along > 0.5
	if along >= ON_A_KNEE:
		_pose_on_a_knee(upright)
		var knee := _joints_now()
		_set_joints(upright)
		_mix_from(knee, smoothstep(ON_A_KNEE, 1.0, along))
	elif along >= ON_ALL_FOURS:
		_pose_all_fours()
		var fours := _joints_now()
		_pose_on_a_knee(upright)
		_mix_from(fours, smoothstep(ON_ALL_FOURS, ON_A_KNEE, along))
	else:
		_pose_hurt()
		var curled := _joints_now()
		_pose_all_fours()
		_mix_from(curled, smoothstep(0.0, ON_ALL_FOURS, along))
	# Halfway between two poses a foot can end up through the floor: bend that leg more.
	for i in 2:
		var lowest := 0.0
		var foot := _rig.hips.transform * _rig.thigh[i].transform * _rig.knee[i].transform * _rig.foot[i].transform
		for point: Vector3 in [FigureRig.BALL, FigureRig.HEEL, FigureRig.BALL + Vector3.FORWARD * 0.07]:
			lowest = minf(lowest, (foot * point).y)
		if lowest < 0.0:
			_rig.place_leg(i, foot.origin + Vector3.UP * -lowest, foot.basis, Vector3.FORWARD)


func _pose_all_fours() -> void:
	_rig.hips.position = Vector3(0.0, 0.5, 0.12)
	_rig.hips.rotation = Vector3(-1.2, 0.0, 0.0)
	_rig.torso.rotation = Vector3(-0.1, 0.0, 0.0)
	_rig.settle_spine()
	_rig.head.rotation = Vector3(0.25, 0.0, 0.0)
	var chest := _rig.chest().affine_inverse()
	for i in 2:
		var side := FigureRig.side_of(i)
		_rig.thigh[i].rotation = Vector3(1.2, 0.0, side * 0.06)
		_rig.knee[i].rotation = Vector3(-1.5, 0.0, 0.0)
		_rig.foot[i].rotation = Vector3(-0.9, 0.0, 0.0)
		_rig.toe[i] = 0.0
		_rig.hold(i, chest * Vector3(side * 0.2, 0.015, -0.48), chest.basis * FigureRig.hand_way(i, Vector3(-side * 0.15, 0.0, -1.0), Vector3.DOWN), 0.0, Vector3(side, 0.0, 0.4))
		_rig.close_hand(i, FigureRig.Grip.FLAT, 0.4)


## Kneeling and leaning into getting up, with the arms as they'll be when standing.
func _pose_on_a_knee(upright: Array[Transform3D]) -> void:
	_set_joints(upright)
	_pose_kneel()
	_rig.torso.rotation = Vector3(-0.42, 0.12, 0.0)
	_rig.settle_spine()
	_rig.head.rotation = Vector3(0.2, 0.0, 0.0)


func _set_joints(to: Array[Transform3D]) -> void:
	_mix_from(to, 0.0)


## Something solid (a wall, a shut door) where the barrel would be.
func _wall_ahead() -> bool:
	var chest := unit.global_position + Vector3.UP * 1.3
	var reach := 0.9 if _long_gun else 0.65
	var ray := PhysicsRayQueryParameters3D.create(chest, chest + unit.facing() * reach, Unit.LAYER_WORLD)
	return not unit.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## On one knee (right knee down), upright. The front foot is flat, the back one up on
## its toes.
## On the floor on their backside (Wounds.is_sitting): knocked there, or a hip
## wound. Legs out in front, leaning back a little.
func _sitting() -> bool:
	return unit != null and unit.wounds.is_sitting() and not unit.is_down()


func _pose_seated() -> void:
	_feet_placed = false
	_height = 0.0
	var winded := unit != null and unit.wounds.is_winded()
	# Gasping while winded.
	var gasp := sin(_time * 7.0) * 0.04 if winded else 0.0
	_rig.hips.position = Vector3(0.0, 0.13, 0.1)
	_rig.hips.rotation = Vector3(0.12, 0.0, 0.0)
	_rig.torso.rotation = Vector3(-0.05 - gasp, 0.0, 0.0)
	for i in 2:
		var side := FigureRig.side_of(i)
		# One knee up, the other leg out.
		_rig.thigh[i].rotation = Vector3(SEAT_THIGH[i], 0.0, side * 0.16)
		_rig.knee[i].rotation = Vector3(SEAT_KNEE[i], 0.0, 0.0)
		_rig.foot[i].rotation = Vector3(SEAT_FOOT[i], 0.0, side * 0.2)
		_rig.toe[i] = 0.0


const SEAT_THIGH: Array[float] = [1.95, 1.62]
const SEAT_KNEE: Array[float] = [-1.35, -0.5]
const SEAT_FOOT: Array[float] = [0.35, 0.2]


## Knocked onto their backside by `source`'s round (Unit._sit_down).
func sit_down(source: Unit) -> void:
	_wince = 1.0
	_wince_zone = Wounds.Zone.CHEST
	if source:
		var push := global_basis.inverse() * (global_position - source.global_position)
		push.y = 0.0
		_jolt_speed += Vector3.UP.cross(push.normalized()) * 3.0


## Kneeling, wrists together at the small of the back (the cuffs), shoulders
## pulled back, head down.
func _pose_cuffed(breath: float) -> void:
	if _sitting():
		_pose_seated()
	else:
		_pose_kneel()
	_rig.torso.rotation = Vector3(0.12 + breath * 0.015, 0.0, 0.0)
	_rig.settle_spine()
	_rig.head.rotation = Vector3(0.32, 0, 0)
	for i in 2:
		var side := FigureRig.side_of(i)
		# Fingers down and across, palms out the back; elbows out behind.
		_rig.hold(i, CUFFS + Vector3(side * CUFF_GAP, 0.0, 0.0),
			FigureRig.hand_way(i, Vector3(-side * 0.4, -0.9, 0.1), Vector3(side * 0.2, 0.0, 1.0)), 0.0, Vector3(side, 0.0, 0.8))
		_rig.close_hand(i, FigureRig.Grip.RELAXED, 0.6)


func _pose_kneel() -> void:
	_feet_placed = false
	_height = 0.0
	_rig.hips.position = Vector3(0.0, 0.5, 0.0)
	_rig.hips.rotation = Vector3(0.0, -0.12, 0.0)
	_rig.torso.rotation = Vector3(0.0, 0.12, 0.0)
	_rig.thigh[0].rotation = Vector3(1.5, 0.1, -0.06)
	_rig.knee[0].rotation = Vector3(-1.5, 0, 0)
	_rig.foot[0].rotation = Vector3(0.0, 0, 0)
	_rig.thigh[1].rotation = Vector3(0.1, 0, 0.1)
	_rig.knee[1].rotation = Vector3(-1.68, 0, 0)
	_rig.foot[1].rotation = Vector3(0.28, 0, 0)
	_rig.toe[0] = 0.0
	_rig.toe[1] = 1.0


## Crouched low against cover, head tucked, hands up near the face clutching
## a radio, trembling. Only for a standalone figure.
func _pose_cower() -> void:
	_feet_placed = false
	_height = 0.0
	var tremble := sin(_time * 31.0) * 0.012 + sin(_time * 17.0) * 0.008
	_rig.hips.position = Vector3(tremble, 0.42, 0.05)
	_rig.torso.rotation.x = -0.65 + tremble
	_rig.settle_spine()
	# Glances at the doorway now and then, then ducks again.
	var look := smoothstep(0.85, 1.0, sin(_time * 0.7)) * 0.9
	_rig.head.rotation = Vector3(-0.35 + look * 0.4, look * glance_side, 0)
	if _time < _shake_until:
		_rig.head.rotation = Vector3(0.0, sin(_time * 13.0) * 0.55, 0)
	for i in 2:
		var side := FigureRig.side_of(i)
		_rig.thigh[i].rotation = Vector3(1.75, 0, side * 0.18)
		_rig.knee[i].rotation = Vector3(-2.35, 0, 0)
		_rig.foot[i].rotation = Vector3(0.6, 0, 0)
		_rig.toe[i] = 0.0
		_rig.swing_arm(i, 1.0, 1.9, -0.35)
		_rig.close_hand(i, FigureRig.Grip.FIST, 0.3)


# --- The gun ---------------------------------------------------------------------

## Two-handed hold: up at the shoulder when there's something to aim at, muzzle down at
## low ready otherwise. The gun is placed in the model's space, so it stays level and
## on line whatever the body under it does, and the arms reach for it.
func _hold_gun(breath: float) -> void:
	var lower := (1.0 - _raise) * (1.0 - _muzzle_down)
	var reload := unit.weapon.reload_progress() if unit else -1.0
	var change := unit.weapon.switch_progress() if unit else -1.0
	var drop := sin(change * PI) if change >= 0.0 else 0.0
	lower = maxf(lower, maxf(drop, 1.0 if _is_dazed() else 0.45 * _winced()))
	var stride := clampf(_gait.length() / 3.0, 0.0, 1.0)
	if _long_gun:
		# Side on to it: the support shoulder comes forward.
		_rig.torso.rotation.y -= BLADE * (1.0 - 0.5 * lower) * (1.0 - 0.6 * _tuck)
	_rig.settle_spine()
	var chest := _rig.chest()
	var shoulders := chest * BETWEEN_SHOULDERS
	# Swings a little with the steps when it isn't up, and never sits dead still.
	var slack := lerpf(0.25, 1.0, lower) * stride
	var sway := Vector3(sin(_phase * TAU) * 0.018 * slack, -absf(cos(_phase * TAU)) * 0.014 * slack + breath * 0.002, 0.0)
	# Up on a target, the muzzle wanders and kicks as it really does (WeaponHandler.aim_offset).
	var off := (unit.weapon.aim_offset() if unit else shown_aim_offset) * AIM_SHOWN * _raise * (1.0 - _tuck)
	var turned := Basis.from_euler(Vector3(-lower * LOW_READY * (1.0 - _tuck) + HIGH_READY * _tuck + _kick * (0.1 if _long_gun else 0.3) + breath * 0.004 + off.y - 0.5 * _muzzle_down,
			sin(_phase * TAU) * 0.07 * slack - off.x, sin(_phase * TAU) * 0.05 * slack))
	var run := clampf((_gait.length() - 2.3) / 1.5, 0.0, 1.0) * lower * (1.0 - _tuck)
	if _long_gun:
		# Muzzle down it lies across the body; running, it comes up flatter.
		turned = Basis(Vector3.UP, (ACROSS * lower * (1.0 - _tuck) + ACROSS_RUN * run)) * turned * Basis(Vector3.RIGHT, 0.2 * run)
	var held: Transform3D
	if _long_gun:
		# The stock stays in the shoulder whether the muzzle is up or down, except
		# tucked in at high ready.
		held = Transform3D(turned, STOCK_AT.lerp(STOCK_LOW, lower * (1.0 - _tuck)) + turned * Vector3(0.0, STOCK_DROP, -_stock))
		held.origin = held.origin.lerp(Vector3(0.1, -0.3, -0.27), _tuck) + Vector3(drop * 0.08, -drop * 0.2, 0.0)
	else:
		held = Transform3D(turned, Vector3(0.01 + drop * 0.14, lerpf(0.1, -0.38, lower) - drop * 0.1, -0.65 + lower * 0.31 + drop * 0.16))
		held.origin += Vector3(0.0, 0.12, 0.0) * run
		held.origin += Vector3(0.0, -0.1, 0.1) * _tuck
	held.origin += turned * Vector3(0.0, 0.0, _kick * 0.09) + sway
	if reload >= 0.0:
		# Gun pulled in and canted, support hand strips the magazine, goes to the vest
		# for a fresh one, and seats it.
		var work := smoothstep(0.0, 0.18, reload) * (1.0 - smoothstep(0.85, 1.0, reload))
		var seat := exp(-pow((reload - 0.82) / 0.04, 2.0))
		held = held.interpolate_with(Transform3D(Basis.from_euler(Vector3(0.3, 0.12, 0.45)), Vector3(0.08, -0.16 + seat * 0.02, -0.32)), work)
	held.origin += shoulders
	_gun.transform = chest.affine_inverse() * held
	_grip_gun(reload, drop)
	if _on_handle() and reload < 0.0 and is_inside_tree():
		_hand_on_handle()
	if _is_dazed():
		_face_dazed()
		_free_hand()
		return
	# Down to the sights behind a long gun, up to look around otherwise; at the gun to reload.
	var busy := float(reload >= 0.0) * 0.8
	_face(_look * (1.0 - busy) + 0.05 * busy, (-0.1 if _long_gun else -0.03) * _raise - 0.35 * busy, (-0.18 if _long_gun else -0.04) * _raise * (1.0 - busy))


## Both hands onto the gun, or wherever the support hand is busy.
func _grip_gun(reload: float, drop: float) -> void:
	var gun := _gun.transform
	var lean := Basis(Vector3.RIGHT, -GRIP_LEAN)
	var fingers := gun.basis * lean
	_rig.hold(1, gun * GRIP_AT, FigureRig.hand_way(1, fingers * Vector3.FORWARD, fingers * Vector3.LEFT), 0.012, Vector3(0.3, -1.0, 0.3).lerp(Vector3(0.95, -0.55, 0.25) if _long_gun else Vector3(0.6, -0.8, 0.1), _raise))
	_rig.close_hand(1, FigureRig.Grip.TRIGGER if _raise > 0.85 and reload < 0.0 and drop <= 0.0 else FigureRig.Grip.GRIP, 0.35)
	if unit and unit.wounds.arms > 0 and reload < 0.0:
		# Shot in the arm: it hangs, held in against the body.
		_rig.swing_arm(0, 0.15 - _rig.torso.rotation.x, 0.75, -0.12)
		_rig.close_hand(0, FigureRig.Grip.RELAXED, 0.2)
		return
	var at: Vector3
	var turned: Basis
	var thick := GUARD_THICK
	var grip := FigureRig.Grip.GUARD
	var pole := Vector3(-0.35, -1.0, 0.0)
	if _long_gun:
		# Under the handguard from the left, thumb along it.
		at = gun * _support_point
		turned = gun.basis * FigureRig.hand_way(0, Vector3(0.55, -0.41, -0.72), Vector3(0.6, 0.8, 0.0))
	else:
		# Around the other hand.
		at = gun * (GRIP_AT + _support_point)
		turned = gun.basis * lean * FigureRig.hand_way(0, Vector3(0.22, -0.3, -0.93), Vector3(1.0, 0.0, 0.2))
		grip = FigureRig.Grip.WRAP
	var away := 0.0
	var other := Vector3.ZERO
	var other_way := turned
	if reload >= 0.0:
		var well := gun * Vector3(0.0, -0.1, -0.12 if _long_gun else 0.03)
		var pouch := Vector3(-0.1, 0.2, -0.17)
		var fetch := smoothstep(0.22, 0.45, reload) * (1.0 - smoothstep(0.55, 0.78, reload))
		other = well.lerp(pouch, fetch) + Vector3(-0.06, 0.0, -0.05) * sin(fetch * PI)
		other_way = FigureRig.hand_way(0, Vector3(0.45, 0.35 - 0.9 * fetch, -0.8 + 0.5 * fetch), Vector3(0.9, 0.2, 0.5 * fetch))
		away = smoothstep(0.0, 0.14, reload) * (1.0 - smoothstep(0.86, 1.0, reload))
		grip = FigureRig.Grip.WRAP
	elif drop > 0.0:
		# Support hand off the gun while changing.
		other = Vector3(-0.17, 0.2, -0.18)
		other_way = FigureRig.hand_way(0, Vector3(0.3, 0.1, -1.0), Vector3(1.0, -0.3, 0.0))
		away = drop
		grip = FigureRig.Grip.RELAXED
	if away > 0.0:
		at = at.lerp(other, away)
		turned = turned.orthonormalized().slerp(other_way.orthonormalized(), away)
	_rig.hold(0, at, turned, thick, pole)
	_rig.close_hand(0, grip, 0.3)


func _set_held_weapon(weapon: WeaponData) -> void:
	_long_gun = _build_gun(_gun, weapon)
	var gun := BakedModel.parts("weapons/" + weapon.id)["Gun"] as Mesh
	_stock = gun.get_aabb().end.z
	_support_point = SUPPORT_POINTS.get(weapon.id, Vector3(0, 0.04, -0.23)) if _long_gun else Vector3(-0.012, -0.014, -0.012)


## He pulled a gun he had hidden: it's in his hand from now on.
func reveal_gun(weapon: WeaponData) -> void:
	if _gun == null and _rig:
		_gun = _pivot(_rig.torso, Vector3(0.06, 0.4, -0.32))
	show_weapon(weapon)


## Disarmed (WeaponHandler.disarm): every gun he had is gone.
func drop_guns() -> void:
	for gun: Node3D in [_gun, _slung, _holstered]:
		if gun:
			gun.queue_free()
	_gun = null
	_slung = null
	_holstered = null


## Puts `weapon`'s model under `parent` (tools/models/guns.py, named by item
## id). Returns true for a long gun (support hand forward on the handguard).
func _build_gun(parent: Node3D, weapon: WeaponData) -> bool:
	var parts := BakedModel.parts("weapons/" + weapon.id)
	BakedModel.add(parent, parts["Gun"], _blue_gun() if blue_guns or unit and unit.training else null)
	if _kit and _kit.is_suppressed(weapon.slot) and parts.has("Suppressor"):
		BakedModel.add(parent, parts["Suppressor"], _blue_gun() if blue_guns or unit and unit.training else null)
	return weapon.slot == ItemData.Slot.PRIMARY


## Training guns are the same shape in solid blue plastic.
static func _blue_gun() -> Material:
	if _blue == null:
		_blue = StandardMaterial3D.new()
		_blue.albedo_color = TRAINING_BLUE
		_blue.roughness = 0.6
	return _blue


## A paint hit on the body, on the side it came from.
func mark(color: Color, from: Vector3, zone := Wounds.Zone.CHEST) -> void:
	if _rig == null or _marks >= MAX_MARKS:
		return
	_marks += 1
	var way := _rig.torso.to_local(Vector3(from.x, _rig.torso.global_position.y, from.z))
	way.y = 0.0
	way = way.normalized().rotated(Vector3.UP, randf_range(-0.6, 0.6))
	var splat := Paintball.splat(color, randf_range(0.06, 0.09))
	match zone:
		Wounds.Zone.HEAD:
			_rig.head.add_child(splat)
			splat.position = way * 0.13 + Vector3.UP * 0.15
		Wounds.Zone.ARM:
			_rig.shoulder[0 if way.x < 0.0 else 1].add_child(splat)
			splat.position = way * 0.07 + Vector3.DOWN * randf_range(0.08, 0.24)
		Wounds.Zone.LEG:
			_rig.thigh[0 if way.x < 0.0 else 1].add_child(splat)
			splat.position = way * 0.09 + Vector3.DOWN * randf_range(0.12, 0.36)
		_:
			_rig.torso.add_child(splat)
			splat.position = Vector3(way.x * 0.2, randf_range(0.1, 0.5), way.z * 0.16)


# --- Building blocks -----------------------------------------------------------

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node
