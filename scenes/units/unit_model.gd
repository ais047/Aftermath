class_name UnitModel
extends Node3D
## Human figure: one skinned mesh per outfit (tools/models) that follows a set of
## joints: legs with knees, torso, arms that hold the weapon, head. Sized for the 60° top-down camera: what reads
## from above is the head (helmet or hair), the shoulders and the gun.
##
## A Unit builds one for itself (look from its team and kit) and drives it:
## walk cycle from speed, weapon raised when an enemy is in sight, lowered
## otherwise. It can also stand alone in a level (e.g. the scared school
## officer): set `preset` and `pose` in the inspector.
##
## Weapon handling is animated from the unit's WeaponHandler: reloads (gun
## canted, support hand to the vest and back), weapon changes (the gun drops
## away, the other comes up; the rifle slings across the back), and the
## muzzle dipping when a squadmate is in front.
##
## Faces -Z, origin at the feet.

enum Preset { OPERATOR, PLAIN_CLOTHES, HOSTILE, OFFICER }
## STAND walks and holds the gun; CROUCH kneels behind cover with the gun
## up (hidden suspects); COWER is the scared officer; SURRENDER kneels with
## hands on the head, gun away; DOWN has dropped to the floor
## for good (see go_down); HURT lies curled up, and can get back up.
enum Pose { STAND, COWER, CROUCH, SURRENDER, DOWN, HURT }

const HIP_HEIGHT := 0.92
## Hip to knee, and knee to the sole.
const THIGH := 0.44
const SHIN := 0.48
## Seconds to hit the floor.
const FALL_TIME := 0.45
## Seconds to get back up.
const RISE_TIME := 0.8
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
const WOMEN: Array[String] = ["op_none", "op_soft", "op_plate", "thug_a", "thug_c"]

## For a standalone figure (no Unit). A Unit overrides these.
## Optional fixed look for a staged figure, e.g. the title squad.
@export var appearance_id := -1
@export var preset := Preset.OPERATOR
@export var pose := Pose.STAND
## Which way a cowering figure glances: +1 to its left, -1 to its right.
@export var glance_side := 1.0

## Driven by the owning unit, if any.
var unit: Unit
## When >= 0, animates as if moving at this speed (scripted moves while paused).
var forced_speed := -1.0
## Which way forced_speed goes, in the model's space.
var forced_direction := Vector3.FORWARD
## Fleeing in a panic: arms up and flailing, glancing back over the shoulder.
var panicked := false
## Gun up at the shoulder regardless (scripted figures, e.g. deputies).
var aim_override := false

var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _shoulder_l: Node3D
var _shoulder_r: Node3D
var _elbow_l: Node3D
var _elbow_r: Node3D
var _hip_l: Node3D
var _hip_r: Node3D
var _knee_l: Node3D
var _knee_r: Node3D
var _skeleton: Skeleton3D
## Bone name -> joint. A joint's parent always comes before it.
var _joints := {}
var _gun: Node3D
## Palm centres measured on the weapon meshes in their local coordinates.
const SUPPORT_POINTS := {
	&"carbine": Vector3(0, 0.029, -0.25),
	&"shotgun": Vector3(0, 0.014, -0.27),
	&"smg": Vector3(0, 0.023, -0.20),
}
var _support_point := Vector3.ZERO
var _long_gun := false
## The primary on the back while the pistol is out, and the empty holster's
## pistol while the primary is out (only with both weapons).
var _slung: Node3D
var _holstered: Node3D
var _kit: Loadout
## Where in the walk cycle, 0–1, and the smoothed velocity it's walking at, in
## the model's space (people back up and sidestep while they aim).
var _phase := 0.0
var _gait := Vector3.ZERO
## How far into the fall, 0–1, and +1 onto the back, -1 onto the face.
var _fall := 0.0
var _fall_way := 1.0
var _raise := 0.0
var _marks := 0
static var _blue: StandardMaterial3D
## Muzzle up because there's a wall right in front, 0–1 (see _wall_ahead).
var _tuck := 0.0
var _time := 0.0
var _built := false
var _shake_until := -1.0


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


## Builds the figure. `kit` decides the look and the gun (null: none).
func build(p_preset: Preset, kit: Loadout) -> void:
	_built = true
	preset = p_preset
	for child in get_children():
		child.queue_free()
	_gun = null
	_slung = null
	_holstered = null
	_hips = _pivot(self, Vector3(0, HIP_HEIGHT, 0))
	_torso = _pivot(_hips, Vector3.ZERO)
	_head = _pivot(_torso, Vector3(0, 0.66, 0))
	_hip_l = _pivot(_hips, Vector3(-0.1, 0, 0))
	_hip_r = _pivot(_hips, Vector3(0.1, 0, 0))
	_knee_l = _pivot(_hip_l, Vector3(0, -0.44, 0))
	_knee_r = _pivot(_hip_r, Vector3(0, -0.44, 0))
	_shoulder_l = _pivot(_torso, Vector3(-0.22, 0.5, 0))
	_shoulder_r = _pivot(_torso, Vector3(0.22, 0.5, 0))
	_elbow_l = _pivot(_shoulder_l, Vector3(0, -0.28, 0))
	_elbow_r = _pivot(_shoulder_r, Vector3(0, -0.28, 0))
	_build_body(kit)

	_kit = kit
	var weapon: WeaponData = kit.main_weapon() if kit else null
	if weapon:
		# Held in front of the chest; the arms reach for it (see _reach).
		_gun = _pivot(_torso, Vector3(0.06, 0.4, -0.32))
		_set_held_weapon(weapon)
		if kit.primary and kit.secondary:
			# Rifle slung across the back, muzzle down; pistol on the right thigh.
			_slung = _pivot(_torso, Vector3(0.05, 0.3, 0.17))
			_slung.rotation = Vector3(-1.35, 0.0, 0.55)
			_build_gun(_slung, kit.primary)
			_slung.visible = false
			_holstered = _pivot(_hips, Vector3(0.19, -0.12, 0.02))
			_holstered.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
			_build_gun(_holstered, kit.secondary)
	_apply_pose()


## Dresses the joints in a baked character. Skin and sex go by callsign, so
## someone looks the same on every mission.
func _build_body(kit: Loadout) -> void:
	var skin: Color = SKIN_TONES.pick_random()
	var woman := randf() < 0.3
	if unit and unit.data and preset == Preset.OPERATOR:
		var id := unit.data.callsign.hash()
		skin = SKIN_TONES[id % SKIN_TONES.size()]
		woman = (id / SKIN_TONES.size()) % 3 == 0
	if unit == null and appearance_id >= 0:
		skin = SKIN_TONES[appearance_id % SKIN_TONES.size()]
		woman = appearance_id % 2 == 1
	var look := _look(kit)
	if woman and look in WOMEN:
		look += "_f"
	look = "characters/" + look
	_joints = {
		"Hips": _hips, "Torso": _torso, "Head": _head,
		"ThighL": _hip_l, "ShinL": _knee_l, "UpperArmL": _shoulder_l, "ForearmL": _elbow_l,
		"ThighR": _hip_r, "ShinR": _knee_r, "UpperArmR": _shoulder_r, "ForearmR": _elbow_r,
	}
	var material := BakedModel.material(look, skin, BAKED_SKIN)
	_skeleton = BakedModel.add_skinned(self, BakedModel.parts(look)["Body"], material, _joints.keys())


## Moves the skinned body to where the joints are.
func _follow_joints() -> void:
	var placed := {self: Transform3D.IDENTITY}
	var bone := 0
	for joint: Node3D in _joints.values():
		placed[joint] = placed[joint.get_parent()] * joint.transform
		_skeleton.set_bone_pose(bone, placed[joint])
		bone += 1


## Which baked character to wear: the armor is part of the model.
func _look(kit: Loadout) -> String:
	var armor: StringName = kit.armor.id if kit and kit.armor else &""
	var worn := "none" if armor == &"" else "plate" if armor == &"plate_carrier" else "soft"
	match preset:
		Preset.OPERATOR:
			return "op_" + worn
		Preset.PLAIN_CLOTHES:
			return "plain"
		Preset.OFFICER:
			return "officer"
	var looks := unit.looks if unit and not unit.looks.is_empty() else HOSTILE_LOOKS
	return looks.pick_random() if worn == "none" else "thug_" + worn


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
		_fall = move_toward(_fall, 1.0 if pose == Pose.HURT else 0.0, delta / (FALL_TIME if pose == Pose.HURT else RISE_TIME))
	else:
		_fall = minf(_fall + delta / FALL_TIME, 1.0)
		_apply_pose()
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
	_gait = _gait.lerp(velocity, 1.0 - exp(-12.0 * delta))
	var raise_to := 1.0 if aiming or aim_override else 0.0
	# Muzzle discipline: dip it rather than sweep a squadmate.
	if unit and unit.weapon.muzzle_blocked:
		raise_to = minf(raise_to, 0.25)
	_raise = move_toward(_raise, raise_to, delta * 5.0)
	_tuck = move_toward(_tuck, 1.0 if _gun and unit and _wall_ahead() else 0.0, delta * 6.0)
	_phase = fposmod(_phase + delta * _gait.length() / _cycle_length(), 1.0)
	_apply_pose()


## Drops to the floor: shot, or out of a training run. `onto_back` when hit
## from the front. Finishes even if the game pauses.
func go_down(onto_back: bool) -> void:
	# Already lying there: no need to fall again.
	if pose != Pose.HURT:
		_fall = 0.0
	pose = Pose.DOWN
	_fall_way = 1.0 if onto_back else -1.0
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)


func _apply_pose() -> void:
	_move_joints()
	_follow_joints()


func _move_joints() -> void:
	if pose == Pose.DOWN:
		_pose_down()
		return
	_pose_upright()
	if _fall <= 0.0:
		return
	# Part of the way to or from the floor.
	var upright := {}
	for joint: Node3D in _joints.values():
		upright[joint] = joint.transform
	_pose_hurt()
	var weight := smoothstep(0.0, 1.0, _fall)
	for joint: Node3D in upright:
		joint.transform = (upright[joint] as Transform3D).interpolate_with(joint.transform, weight)


func _pose_upright() -> void:
	_hips.rotation = Vector3.ZERO
	_torso.rotation = Vector3.ZERO
	if pose == Pose.COWER:
		_pose_cower()
		return
	if _gun:
		_gun.visible = pose != Pose.SURRENDER and (pose != Pose.HURT or _fall < 0.5)
	if pose == Pose.SURRENDER:
		_pose_kneel()
		_torso.rotation.x = 0.05
		_head.rotation = Vector3(0.25, 0, 0)
		# Hands on the head, elbows out.
		_set_arm(_shoulder_l, _elbow_l, 2.7, 2.2, 0.6)
		_set_arm(_shoulder_r, _elbow_r, 2.7, 2.2, -0.6)
		return
	var speed := _gait.length()
	if pose == Pose.CROUCH and speed < 0.15:
		_pose_kneel()
		_torso.rotation.x = -0.12
		_head.rotation = Vector3(0.05, 0, 0)
		_torso.rotation.z = 0.0
		_hold_gun()
		return
	var stride := clampf(speed / 3.0, 0.0, 1.0)
	_walk(speed)
	_torso.rotation.x = -0.06 - 0.1 * stride * -_gait.normalized().z
	_head.rotation = Vector3(0.05 + 0.08 * stride, 0.0, 0.0)
	var swing := sin(_phase * TAU) * 0.55 * stride
	if _gun == null:
		if panicked:
			var flail := sin(_time * 11.0)
			_set_arm(_shoulder_l, _elbow_l, 1.1 + flail * 0.5, 1.3, 0.35)
			_set_arm(_shoulder_r, _elbow_r, 1.1 - flail * 0.5, 1.3, -0.35)
			_torso.rotation.x = -0.3
			# Looks back at the building every so often.
			_head.rotation.y = smoothstep(0.6, 1.0, sin(_time * 2.3)) * 1.3
			return
		# Unarmed: arms swing opposite the legs.
		_set_arm(_shoulder_l, _elbow_l, -swing * 0.8, 0.25, 0.1)
		_set_arm(_shoulder_r, _elbow_r, swing * 0.8, 0.25, -0.1)
		return
	_hold_gun()


## Metres covered by one step of each foot: longer the faster they go.
func _cycle_length() -> float:
	return lerpf(0.85, 2.3, clampf((_gait.length() - 0.8) / 4.2, 0.0, 1.0))


## Puts the feet down. A foot on the floor stays where it is while the body
## passes over it, then lifts and swings ahead, whichever way they're going.
## The hips turn part of the way to a sidestep; the chest stays on target.
func _walk(speed: float) -> void:
	var walking := clampf(speed / 0.7, 0.0, 1.0)
	var run := clampf((speed - 1.8) / 2.5, 0.0, 1.0)
	var way := _gait / speed if speed > 0.01 else Vector3.ZERO
	var turn := 0.0
	if walking > 0.0:
		# Backing up, the hips line up with the opposite of the way they go.
		var ahead := way if way.z < 0.35 else -way
		turn = clampf(atan2(-ahead.x, -ahead.z), -0.7, 0.7) * walking
	_hips.rotation.y = turn
	_torso.rotation.y = -turn
	# Both feet are off the floor for a moment in a run.
	var planted := lerpf(0.62, 0.36, run)
	var reach := _cycle_length() * planted * 0.5
	_hips.position = Vector3(0.0, HIP_HEIGHT - 0.035 - 0.03 * walking - 0.02 * run + cos(_phase * TAU * 2.0) * 0.018 * walking, 0.0)
	if unit and unit.wounds.legs > 0:
		# A limp: dips and leans onto the bad leg's step.
		var bad := maxf(0.0, sin(_phase * TAU)) * walking
		_hips.position.y -= 0.07 * bad
		_torso.rotation.z = 0.14 * bad
	# Standing, one foot leads a little, more so behind a raised gun.
	var lead := 0.05 + 0.1 * _raise if _gun else 0.02
	for side: float in [-1.0, 1.0]:
		var t := fposmod(_phase + (0.0 if side < 0.0 else 0.5), 1.0)
		var along: float
		var lift := 0.0
		if t < planted:
			along = lerpf(reach, -reach, t / planted)
		else:
			var swing := (t - planted) / (1.0 - planted)
			along = lerpf(-reach, reach, swing * swing * (3.0 - 2.0 * swing))
			lift = sin(swing * PI) * lerpf(0.09, 0.24, run)
		var stand := Vector3(side * 0.12, 0.0, side * lead)
		var step := Vector3(side * lerpf(0.1, 0.07, run), lift, 0.0) + way * along
		_place_foot(_hip_l if side < 0.0 else _hip_r, _knee_l if side < 0.0 else _knee_r, stand.lerp(step, walking))


## Two-bone leg IK: the sole goes to `target` (model space), the knee bends forward.
func _place_foot(hip: Node3D, knee: Node3D, target: Vector3) -> void:
	var to := _hips.transform.affine_inverse() * target - hip.position
	var distance := clampf(to.length(), 0.2, THIGH + SHIN - 0.004)
	var direction := to.normalized()
	var cos_angle := clampf((THIGH * THIGH + distance * distance - SHIN * SHIN) / (2.0 * THIGH * distance), -1.0, 1.0)
	var bend := (Vector3.FORWARD - direction * direction.dot(Vector3.FORWARD)).normalized()
	var upper := direction * cos_angle + bend * sqrt(1.0 - cos_angle * cos_angle)
	hip.basis = _turn_to(upper)
	knee.basis = _turn_to(hip.basis.inverse() * (direction * distance - upper * THIGH))


## Falling, then flat on the floor with the gun beside them.
func _pose_down() -> void:
	var t := _fall * _fall
	var loose := smoothstep(0.0, 0.8, _fall)
	_hips.position = Vector3(0.0, lerpf(HIP_HEIGHT, 0.17, t), 0.0)
	_hips.rotation = Vector3(_fall_way * PI / 2.0 * t, 0.0, 0.0)
	_torso.rotation = Vector3(0.0, 0.0, 0.08 * loose)
	_head.rotation = Vector3(0.0, 0.5 * loose, 0.0)
	# Knees give way first, then the legs sprawl.
	var buckle := sin(_fall * PI) * 0.7
	_hip_l.rotation = Vector3(buckle, 0.0, -0.16 * loose)
	_hip_r.rotation = Vector3(buckle + (0.35 * loose if _fall_way > 0.0 else 0.0), 0.0, 0.28 * loose)
	_knee_l.rotation = Vector3(-buckle * 1.6, 0.0, 0.0)
	_knee_r.rotation = Vector3(-buckle * 1.6 - (0.75 * loose if _fall_way > 0.0 else 0.0), 0.0, 0.0)
	_set_arm(_shoulder_l, _elbow_l, 0.0, 0.0, -1.15 * loose)
	_set_arm(_shoulder_r, _elbow_r, 0.0, 0.0, 0.75 * loose)
	_elbow_l.rotation.z = -0.6 * loose
	_elbow_r.rotation.z = 0.5 * loose
	if _gun:
		_gun.visible = true
		_gun.position = Vector3(0.06, 0.4, -0.32).lerp(Vector3(0.62, 0.2, 0.12 * _fall_way), loose)
		_gun.basis = Basis.IDENTITY.slerp(Basis(Vector3.RIGHT, PI / 2.0) * Basis(Vector3.FORWARD, PI / 2.0), loose)


## Curled up on one side, knees in, holding where it hurts and rocking.
func _pose_hurt() -> void:
	var rock := sin(_time * 3.0) * 0.06 + sin(_time * 23.0) * 0.012
	_hips.position = Vector3(0.0, 0.24, 0.1)
	_hips.basis = Basis(Vector3.BACK, -PI / 2.0 + 0.06) * Basis(Vector3.RIGHT, rock)
	_torso.rotation = Vector3(-0.45 + rock, 0.0, 0.0)
	_head.rotation = Vector3(-0.35, rock * 2.0, 0.0)
	_hip_l.rotation = Vector3(1.35 + rock, 0.0, 0.0)
	_hip_r.rotation = Vector3(0.95 - rock, 0.0, 0.0)
	_knee_l.rotation = Vector3(-1.7, 0.0, 0.0)
	_knee_r.rotation = Vector3(-1.4, 0.0, 0.0)
	# Hands to the leg if that's it, otherwise to the body.
	var low: bool = unit != null and unit.wounds.legs > 0
	_reach(_shoulder_l, _elbow_l, Vector3(-0.02, 0.02 if low else 0.28, -0.34 if low else -0.2), -1.0)
	_reach(_shoulder_r, _elbow_r, Vector3(0.06, 0.05 if low else 0.22, -0.32 if low else -0.2), 1.0)


## Something solid (a wall, a shut door) where the barrel would be.
func _wall_ahead() -> bool:
	var chest := unit.global_position + Vector3.UP * 1.3
	var reach := 0.9 if _long_gun else 0.65
	var ray := PhysicsRayQueryParameters3D.create(chest, chest + unit.facing() * reach, Unit.LAYER_WORLD)
	return not unit.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## On one knee (right knee down), upright.
func _pose_kneel() -> void:
	_hips.position = Vector3(0.0, 0.5, 0.0)
	_hip_l.rotation = Vector3(1.45, 0, 0)
	_knee_l.rotation = Vector3(-1.5, 0, 0)
	_hip_r.rotation = Vector3(0.15, 0, 0)
	_knee_r.rotation = Vector3(-1.95, 0, 0)


## Two-handed hold: up at the shoulder when there's something to aim at,
## muzzle down at low ready otherwise. Counters the torso's lean so the
## raised gun stays level.
func _hold_gun() -> void:
	if _gun == null:
		return
	var lower := 1.0 - _raise
	var reload := unit.weapon.reload_progress() if unit else -1.0
	var change := unit.weapon.switch_progress() if unit else -1.0
	# Changing guns: the old one drops away to the side, the new one comes up.
	var drop := sin(change * PI) if change >= 0.0 else 0.0
	lower = maxf(lower, drop)
	if _long_gun:
		_gun.position = Vector3(0.065 + drop * 0.08, 0.47 - lower * 0.16 - drop * 0.2, -0.16 + lower * 0.03)
	else:
		_gun.position = Vector3(0.02 + drop * 0.14, 0.45 - lower * 0.2 - drop * 0.25, -0.42 + lower * 0.14 + drop * 0.2)
	# No room for the barrel: gun in close, muzzle up.
	_gun.position += Vector3(0.0, -0.1, 0.1) * _tuck
	_gun.rotation = Vector3(-_torso.rotation.x - lower * 0.55 * (1.0 - _tuck) + 1.3 * _tuck, 0.0, 0.0)
	var support := _gun.transform * _support_point
	if reload >= 0.0:
		# Reload: gun pulled in and canted, support hand strips the magazine,
		# goes to the vest for a fresh one, and seats it.
		var work := sin(reload * PI)
		_gun.position += Vector3(-0.04, -0.08, 0.1) * work
		_gun.rotation.x = -_torso.rotation.x - 0.25
		_gun.rotation.z = 0.5 * work
		var mag_well := _gun.transform * Vector3(0, -0.1, -0.14 if _long_gun else 0.0)
		var pouch := Vector3(-0.08, 0.22, -0.2)
		support = mag_well.lerp(pouch, smoothstep(0.15, 0.45, reload) * (1.0 - smoothstep(0.55, 0.85, reload)))
	elif drop > 0.0:
		# Support hand off the gun while changing.
		support = Vector3(-0.18, 0.15, -0.12)
	var grip := _gun.transform * Vector3(0, -0.03, 0.02)
	_reach(_shoulder_r, _elbow_r, grip, 1.0)
	if unit and unit.wounds.arms > 0 and reload < 0.0:
		# Shot in the arm: it hangs, held in against the body.
		_set_arm(_shoulder_l, _elbow_l, 0.15 - _torso.rotation.x, 0.75, 0.12)
		return
	_reach(_shoulder_l, _elbow_l, support, -1.0)


## Crouched low against cover, head tucked, hands up near the face clutching
## a radio, trembling. Only for a standalone figure.
func _pose_cower() -> void:
	var tremble := sin(_time * 31.0) * 0.012 + sin(_time * 17.0) * 0.008
	_hips.position = Vector3(tremble, 0.42, 0.05)
	_hip_l.rotation = Vector3(1.75, 0, -0.18)
	_hip_r.rotation = Vector3(1.75, 0, 0.18)
	_knee_l.rotation = Vector3(-2.35, 0, 0)
	_knee_r.rotation = Vector3(-2.35, 0, 0)
	_torso.rotation.x = -0.55 + tremble
	# Glances at the doorway now and then, then ducks again.
	var look := smoothstep(0.85, 1.0, sin(_time * 0.7)) * 0.9
	_head.rotation = Vector3(-0.45 + look * 0.4, look * glance_side, 0)
	if _time < _shake_until:
		_head.rotation = Vector3(-0.1, sin(_time * 13.0) * 0.55, 0)
	_set_arm(_shoulder_l, _elbow_l, 1.0, 1.9, 0.35)
	_set_arm(_shoulder_r, _elbow_r, 1.0, 1.9, -0.35)


## Two-bone arm IK in torso space: shoulder and elbow turn so the hand lands
## on `target`, elbow bending down and out to `side` (+1 right, -1 left).
func _reach(shoulder: Node3D, elbow: Node3D, target: Vector3, side: float) -> void:
	const UPPER := 0.28
	const LOWER := 0.28
	var to_target := target - shoulder.position
	var distance := clampf(to_target.length(), 0.05, UPPER + LOWER - 0.001)
	var direction := to_target.normalized()
	var cos_angle := clampf((UPPER * UPPER + distance * distance - LOWER * LOWER) / (2.0 * UPPER * distance), -1.0, 1.0)
	var pole := Vector3(side * 0.7, -1.0, 0.3)
	var perpendicular := (pole - direction * pole.dot(direction)).normalized()
	var upper_dir := direction * cos_angle + perpendicular * sqrt(1.0 - cos_angle * cos_angle)
	var elbow_point := shoulder.position + upper_dir * UPPER
	var lower_dir := (shoulder.position + direction * distance - elbow_point).normalized()
	# The shortest turns there, so the sleeves don't wring.
	shoulder.basis = _turn_to(upper_dir)
	elbow.basis = _turn_to(shoulder.basis.inverse() * lower_dir)


## Turns a limb (they hang along -Y) to point along `direction`.
func _turn_to(direction: Vector3) -> Basis:
	if direction.y > 0.999:
		return Basis(Vector3.RIGHT, PI)
	return Basis(Quaternion(Vector3.DOWN, direction.normalized()))


func _set_arm(shoulder: Node3D, elbow: Node3D, raise: float, bend: float, inward: float) -> void:
	shoulder.rotation = Vector3(raise, 0, inward)
	elbow.rotation = Vector3(bend, 0, 0)


func _set_held_weapon(weapon: WeaponData) -> void:
	_long_gun = _build_gun(_gun, weapon)
	_support_point = SUPPORT_POINTS.get(weapon.id, Vector3(0, 0.02, -0.25)) if _long_gun else Vector3(-0.03, -0.03, 0.0)


## Puts `weapon`'s model under `parent` (tools/models/guns.py, named by item
## id). Returns true for a long gun (support hand forward on the handguard).
func _build_gun(parent: Node3D, weapon: WeaponData) -> bool:
	BakedModel.add(parent, BakedModel.parts("weapons/" + weapon.id)["Gun"], _blue_gun() if unit and unit.training else null)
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
	if _torso == null or _marks >= MAX_MARKS:
		return
	_marks += 1
	var way := _torso.to_local(Vector3(from.x, _torso.global_position.y, from.z))
	way.y = 0.0
	way = way.normalized().rotated(Vector3.UP, randf_range(-0.6, 0.6))
	var splat := Paintball.splat(color, randf_range(0.06, 0.09))
	match zone:
		Wounds.Zone.HEAD:
			_head.add_child(splat)
			splat.position = way * 0.13 + Vector3.UP * 0.15
		Wounds.Zone.ARM:
			(_shoulder_l if way.x < 0.0 else _shoulder_r).add_child(splat)
			splat.position = way * 0.07 + Vector3.DOWN * randf_range(0.08, 0.24)
		Wounds.Zone.LEG:
			(_hip_l if way.x < 0.0 else _hip_r).add_child(splat)
			splat.position = way * 0.09 + Vector3.DOWN * randf_range(0.12, 0.36)
		_:
			_torso.add_child(splat)
			splat.position = Vector3(way.x * 0.2, randf_range(0.1, 0.5), way.z * 0.16)


# --- Building blocks -----------------------------------------------------------

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node
