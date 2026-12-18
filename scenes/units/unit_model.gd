class_name UnitModel
extends Node3D
## Low-poly human figure built from primitives: legs with knees, torso, arms
## that hold the weapon, head. Sized for the 60° top-down camera: what reads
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
## hands on the head, gun away.
enum Pose { STAND, COWER, CROUCH, SURRENDER }

const HIP_HEIGHT := 0.92
const SKIN_TONES: Array[Color] = [
	Color(0.96, 0.8, 0.69), Color(0.87, 0.68, 0.53), Color(0.72, 0.53, 0.38),
	Color(0.55, 0.38, 0.26), Color(0.38, 0.26, 0.18),
]
const HAIR_COLORS: Array[Color] = [
	Color(0.1, 0.08, 0.06), Color(0.25, 0.16, 0.09), Color(0.45, 0.3, 0.15), Color(0.6, 0.5, 0.35),
]
const CIVILIAN_TOPS: Array[Color] = [
	Color(0.55, 0.15, 0.13), Color(0.3, 0.3, 0.32), Color(0.42, 0.33, 0.2),
	Color(0.15, 0.25, 0.2), Color(0.6, 0.55, 0.45), Color(0.12, 0.12, 0.14),
]
const CIVILIAN_BOTTOMS: Array[Color] = [
	Color(0.2, 0.26, 0.4), Color(0.15, 0.15, 0.17), Color(0.35, 0.3, 0.22), Color(0.3, 0.32, 0.35),
]

## For a standalone figure (no Unit). A Unit overrides these.
@export var preset := Preset.OPERATOR
@export var pose := Pose.STAND
## Which way a cowering figure glances: +1 to its left, -1 to its right.
@export var glance_side := 1.0

## Driven by the owning unit, if any.
var unit: Unit
## When >= 0, animates as if moving at this speed (scripted moves while paused).
var forced_speed := -1.0
## Fleeing in a panic: arms up and flailing, glancing back over the shoulder.
var panicked := false
## Gun up at the shoulder regardless (scripted figures, e.g. deputies).
var aim_override := false

var _materials := {}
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
var _gun: Node3D
var _long_gun := false
## The primary on the back while the pistol is out, and the empty holster's
## pistol while the primary is out (only with both weapons).
var _slung: Node3D
var _holstered: Node3D
var _kit: Loadout
var _phase := 0.0
var _raise := 0.0
var _time := 0.0
var _built := false
var _shake_until := -1.0


## Shakes the head no for a moment (cowering figures look up while doing it).
func shake_head(duration := 1.6) -> void:
	_shake_until = _time + duration


func _ready() -> void:
	if not _built:
		build(preset, null)


## Builds the figure. `kit` decides the vest and the gun (null: none).
func build(p_preset: Preset, kit: Loadout) -> void:
	_built = true
	preset = p_preset
	for child in get_children():
		child.queue_free()
	var skin: Color = SKIN_TONES.pick_random()
	var hair: Color = HAIR_COLORS.pick_random()
	var top: Color
	var bottom: Color
	match preset:
		Preset.OPERATOR:
			top = Color(0.16, 0.19, 0.26)
			bottom = Color(0.2, 0.23, 0.3)
		Preset.PLAIN_CLOTHES:
			top = Color(0.28, 0.3, 0.27)  # canvas jacket
			bottom = Color(0.2, 0.27, 0.42)  # jeans
		Preset.OFFICER:
			top = Color(0.62, 0.55, 0.4)  # khaki uniform shirt
			bottom = Color(0.18, 0.18, 0.2)
		_:
			top = CIVILIAN_TOPS.pick_random()
			bottom = CIVILIAN_BOTTOMS.pick_random()
	var boots := Color(0.1, 0.09, 0.08)

	_hips = _pivot(self, Vector3(0, HIP_HEIGHT, 0))
	_box(_hips, Vector3(0.32, 0.16, 0.19), Vector3(0, 0.02, 0), bottom)
	# Legs: thigh, knee, shin, boot.
	for side in [-1.0, 1.0]:
		var hip := _pivot(_hips, Vector3(0.1 * side, 0, 0))
		_capsule(hip, 0.08, 0.5, Vector3(0, -0.22, 0), bottom)
		var knee := _pivot(hip, Vector3(0, -0.44, 0))
		_capsule(knee, 0.068, 0.46, Vector3(0, -0.21, 0), bottom)
		_box(knee, Vector3(0.11, 0.08, 0.24), Vector3(0, -0.44, -0.05), boots)
		if side < 0.0:
			_hip_l = hip
			_knee_l = knee
		else:
			_hip_r = hip
			_knee_r = knee

	_torso = _pivot(_hips, Vector3.ZERO)
	_box(_torso, Vector3(0.36, 0.5, 0.2), Vector3(0, 0.3, 0), top)
	var armored := kit != null and kit.armor != null
	if preset == Preset.OPERATOR or armored or preset == Preset.OFFICER:
		var vest_color := Color(0.22, 0.24, 0.2) if preset == Preset.OPERATOR else Color(0.12, 0.12, 0.13)
		if armored and kit.armor.id == &"plate_carrier":
			_box(_torso, Vector3(0.41, 0.38, 0.29), Vector3(0, 0.33, 0), vest_color)
			_box(_torso, Vector3(0.3, 0.1, 0.06), Vector3(0, 0.24, -0.16), vest_color.darkened(0.2))  # pouches
		elif armored or preset == Preset.OFFICER:
			_box(_torso, Vector3(0.39, 0.34, 0.25), Vector3(0, 0.33, 0), vest_color)
	if preset == Preset.OFFICER:
		_box(_torso, Vector3(0.06, 0.06, 0.02), Vector3(-0.09, 0.42, -0.13), Color(0.85, 0.7, 0.25))  # badge
		_box(_torso, Vector3(0.06, 0.14, 0.08), Vector3(0.2, -0.02, 0.0), Color(0.08, 0.08, 0.08))  # holster
	# Neck and head.
	_capsule(_torso, 0.055, 0.14, Vector3(0, 0.58, 0), skin)
	_head = _pivot(_torso, Vector3(0, 0.66, 0))
	_sphere(_head, 0.115, Vector3(0, 0.1, 0), skin)
	match preset:
		Preset.OPERATOR:
			_sphere(_head, 0.135, Vector3(0, 0.14, 0.01), Color(0.17, 0.2, 0.17), 0.75)  # helmet
		Preset.OFFICER:
			_sphere(_head, 0.12, Vector3(0, 0.15, 0.01), Color(0.15, 0.15, 0.17), 0.6)
			_box(_head, Vector3(0.18, 0.02, 0.1), Vector3(0, 0.17, -0.11), Color(0.15, 0.15, 0.17))  # cap brim
		Preset.HOSTILE:
			if randf() < 0.4:
				_sphere(_head, 0.122, Vector3(0, 0.14, 0.0), CIVILIAN_TOPS.pick_random(), 0.65)  # beanie
			else:
				_sphere(_head, 0.118, Vector3(0, 0.13, 0.015), hair, 0.6)
		_:
			_sphere(_head, 0.118, Vector3(0, 0.13, 0.015), hair, 0.6)
	# Arms: upper arm, elbow, forearm, hand.
	for side in [-1.0, 1.0]:
		var shoulder := _pivot(_torso, Vector3(0.22 * side, 0.5, 0))
		_capsule(shoulder, 0.06, 0.32, Vector3(0, -0.14, 0), top)
		var elbow := _pivot(shoulder, Vector3(0, -0.28, 0))
		_capsule(elbow, 0.052, 0.3, Vector3(0, -0.13, 0), top if preset != Preset.HOSTILE else skin)
		_sphere(elbow, 0.048, Vector3(0, -0.28, 0), skin)
		if side < 0.0:
			_shoulder_l = shoulder
			_elbow_l = elbow
		else:
			_shoulder_r = shoulder
			_elbow_r = elbow

	_kit = kit
	var weapon: WeaponData = kit.main_weapon() if kit else null
	if weapon:
		# Held in front of the chest; the arms reach for it (see _reach).
		_gun = _pivot(_torso, Vector3(0.06, 0.4, -0.32))
		_long_gun = _build_gun(_gun, weapon)
		if kit.primary and kit.secondary:
			# Rifle slung across the back, muzzle down; pistol on the right thigh.
			_slung = _pivot(_torso, Vector3(0.05, 0.3, 0.17))
			_slung.rotation = Vector3(-1.35, 0.0, 0.55)
			_build_gun(_slung, kit.primary)
			_slung.visible = false
			_holstered = _pivot(_hips, Vector3(0.19, -0.12, 0.02))
			_holstered.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
			_build_gun(_holstered, kit.secondary)
	_apply_pose(0.0)


## Puts `weapon` in the hands (WeaponHandler.weapon_changed): the other gun
## goes on the back or in the holster.
func show_weapon(weapon: WeaponData) -> void:
	if _gun == null or weapon == null:
		return
	for child in _gun.get_children():
		child.queue_free()
	_long_gun = _build_gun(_gun, weapon)
	if _kit and _slung:
		var pistol_out := weapon == _kit.secondary and weapon != _kit.primary
		_slung.visible = pistol_out
		_holstered.visible = not pistol_out


func _process(delta: float) -> void:
	_time += delta
	var speed := maxf(forced_speed, 0.0)
	var aiming := false
	if unit:
		if unit.is_dead:
			set_process(false)
			return
		speed = unit.get_real_velocity().length() if forced_speed < 0.0 else forced_speed
		aiming = unit.perception.has_visible_enemy() or unit.perception.has_threat
	var raise_to := 1.0 if aiming or aim_override else 0.0
	# Muzzle discipline: dip it rather than sweep a squadmate.
	if unit and unit.weapon.muzzle_blocked:
		raise_to = minf(raise_to, 0.25)
	_raise = move_toward(_raise, raise_to, delta * 5.0)
	_phase = fmod(_phase + delta * speed * 2.6, TAU)
	_apply_pose(clampf(speed / 3.0, 0.0, 1.0))


func _apply_pose(stride: float) -> void:
	if pose == Pose.COWER:
		_pose_cower()
		return
	if _gun:
		_gun.visible = pose != Pose.SURRENDER
	if pose == Pose.SURRENDER:
		_pose_kneel()
		_torso.rotation.x = 0.05
		_head.rotation = Vector3(0.25, 0, 0)
		# Hands on the head, elbows out.
		_set_arm(_shoulder_l, _elbow_l, 2.7, 2.2, 0.6)
		_set_arm(_shoulder_r, _elbow_r, 2.7, 2.2, -0.6)
		return
	if pose == Pose.CROUCH and stride < 0.05:
		_pose_kneel()
		_torso.rotation.x = -0.12
		_head.rotation = Vector3(0.05, 0, 0)
		_torso.rotation.z = 0.0
		_hold_gun()
		return
	# Legs: swing with the walk cycle, knee bends on the back swing.
	var swing := sin(_phase) * 0.55 * stride
	# Full rotations, so nothing carries over from another pose (e.g. cowering).
	_hip_l.rotation = Vector3(swing + 0.08, 0, 0)
	_hip_r.rotation = Vector3(-swing + 0.08, 0, 0)
	_hips.position.x = 0.0
	_hips.position.z = 0.0
	_head.rotation = Vector3.ZERO
	_knee_l.rotation.x = -(maxf(0.0, -sin(_phase)) * 0.9 * stride + 0.12)
	_knee_r.rotation.x = -(maxf(0.0, sin(_phase)) * 0.9 * stride + 0.12)
	_hips.position.y = HIP_HEIGHT - 0.03 - absf(cos(_phase)) * 0.04 * stride
	_torso.rotation.x = -0.06 - 0.1 * stride
	_head.rotation.x = 0.05 + 0.08 * stride
	_torso.rotation.z = 0.0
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


## On one knee (right knee down), upright.
func _pose_kneel() -> void:
	_hips.position = Vector3(0.0, 0.5, 0.0)
	_hip_l.rotation = Vector3(1.45, 0, 0)
	_knee_l.rotation.x = -1.5
	_hip_r.rotation = Vector3(0.15, 0, 0)
	_knee_r.rotation.x = -1.95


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
		_gun.position = Vector3(0.09 + drop * 0.08, 0.47 - lower * 0.16 - drop * 0.2, -0.2 + lower * 0.02)
	else:
		_gun.position = Vector3(0.02 + drop * 0.14, 0.45 - lower * 0.2 - drop * 0.25, -0.42 + lower * 0.14 + drop * 0.2)
	_gun.rotation = Vector3(-_torso.rotation.x - lower * 0.55, 0.0, 0.0)
	var grip := _gun.transform * Vector3(0, -0.03, 0.02)
	var support := _gun.transform * (Vector3(0, -0.01, -0.32) if _long_gun else Vector3(-0.03, -0.03, 0.0))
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
	_reach(_shoulder_r, _elbow_r, grip, 1.0)
	_reach(_shoulder_l, _elbow_l, support, -1.0)


## Crouched low against cover, head tucked, hands up near the face clutching
## a radio, trembling. Only for a standalone figure.
func _pose_cower() -> void:
	var tremble := sin(_time * 31.0) * 0.012 + sin(_time * 17.0) * 0.008
	_hips.position = Vector3(tremble, 0.42, 0.05)
	_hip_l.rotation = Vector3(1.75, 0, -0.18)
	_hip_r.rotation = Vector3(1.75, 0, 0.18)
	_knee_l.rotation.x = -2.35
	_knee_r.rotation.x = -2.35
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
	var upper_basis := _basis_along(upper_dir)
	shoulder.basis = upper_basis
	elbow.basis = upper_basis.inverse() * _basis_along(lower_dir)


## A basis whose -Y points along `direction` (limbs hang along -Y).
func _basis_along(direction: Vector3) -> Basis:
	var y := -direction
	var x := Vector3.FORWARD.cross(y)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT
	x = x.normalized()
	return Basis(x, y, x.cross(y).normalized())


func _set_arm(shoulder: Node3D, elbow: Node3D, raise: float, bend: float, inward: float) -> void:
	shoulder.rotation = Vector3(raise, 0, inward)
	elbow.rotation = Vector3(bend, 0, 0)


## Builds a gun model under `parent`. Returns true for a long gun (held
## with the support hand forward on the handguard).
func _build_gun(parent: Node3D, weapon: WeaponData) -> bool:
	var dark := Color(0.08, 0.08, 0.09)
	match weapon.id:
		&"pistol":
			_box(parent, Vector3(0.04, 0.05, 0.2), Vector3(0, 0.04, -0.06), dark)
			_box(parent, Vector3(0.035, 0.1, 0.05), Vector3(0, -0.01, 0.01), dark)
			return false
		&"smg":
			_box(parent, Vector3(0.06, 0.09, 0.42), Vector3(0, 0.03, -0.12), dark)
			_box(parent, Vector3(0.04, 0.16, 0.05), Vector3(0, -0.07, -0.16), dark)
		&"shotgun":
			_box(parent, Vector3(0.06, 0.07, 0.85), Vector3(0, 0.03, -0.3), Color(0.12, 0.1, 0.08))
			_box(parent, Vector3(0.05, 0.05, 0.25), Vector3(0, -0.02, -0.42), dark)
		_:
			_box(parent, Vector3(0.06, 0.09, 0.8), Vector3(0, 0.03, -0.26), dark)
			_box(parent, Vector3(0.045, 0.17, 0.07), Vector3(0, -0.07, -0.25), dark)
			_box(parent, Vector3(0.05, 0.05, 0.08), Vector3(0, 0.1, -0.2), dark)  # optic
	return true


# --- Building blocks -----------------------------------------------------------

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node


func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(parent, mesh, at, color)


func _capsule(parent: Node3D, radius: float, height: float, at: Vector3, color: Color) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 2
	_add(parent, mesh, at, color)


## A sphere; `fill` < 1 cuts it off at the bottom (helmets, caps, hair).
func _sphere(parent: Node3D, radius: float, at: Vector3, color: Color, fill := 1.0) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	if fill < 1.0:
		mesh.is_hemisphere = true
		mesh.height = radius * 2.0 * fill
	_add(parent, mesh, at, color)


func _add(parent: Node3D, mesh: Mesh, at: Vector3, color: Color) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.material_override = _material(color)
	parent.add_child(instance)


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.85
		_materials[color] = material
	return _materials[color]
