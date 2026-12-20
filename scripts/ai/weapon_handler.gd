class_name WeaponHandler
extends Node
## The unit's weapons and how it works them: aiming time, fire rate, the hit
## roll, and weapon manipulation.
##
## - Carries a primary and a secondary, each with its own magazine.
## - **Transition:** when the primary runs dry (or is early in a reload) with a
##   target close, it draws the pistol instead: faster than a reload. Draw
##   time comes from Reflexes.
## - **Tactical reload:** in a lull (no enemy in sight for LULL_TIME) it stows
##   the pistol, then tops the primary off. Tactics decides how empty a
##   magazine has to be before it's worth the time.
## - **Emergency reload:** empty with nothing to transition to. Under fire,
##   low Composure fumbles it (up to 60% slower).
## - **Muzzle discipline:** never fires through a squadmate. `muzzle_blocked`
##   tells the figure to dip the muzzle when a friend is just in front.

## The weapon in hand changed (the figure swaps its gun).
signal weapon_changed(weapon: WeaponData)

const MUZZLE_HEIGHT := 1.3
## Hold fire below this chance to hit: close the distance instead.
const MIN_HIT_CHANCE := 0.15
## Draw the pistol rather than reload when the target is this close.
const TRANSITION_RANGE := 10.0
## A reload this far along is finished rather than abandoned for the pistol.
const TRANSITION_RELOAD_CUTOFF := 0.5
## Seconds without an enemy in sight before stowing the pistol or topping off.
const LULL_TIME := 1.5
## Top off below this fraction of a magazine: low Tactics waits longer.
const TOP_OFF_LOW_TACTICS := 0.4
const TOP_OFF_HIGH_TACTICS := 0.85
## A squadmate this close to the line of fire blocks the shot.
const FRIENDLY_CLEARANCE := 0.45
## A squadmate within this distance and angle in front: the muzzle dips.
const MUZZLE_SWEEP_DISTANCE := 2.0
const MUZZLE_SWEEP_DEGREES := 22.0

## Entry tasks during which nobody starts a reload or a weapon change.
const DOOR_TASKS: Array[String] = ["breach", "flash", "enter"]

enum Slot { PRIMARY, SECONDARY }

var primary: WeaponData
var secondary: WeaponData
## The weapon in hand.
var weapon: WeaponData
var slot := Slot.PRIMARY
## Rounds in the weapon in hand.
var ammo: int:
	get:
		return _mags[slot]
	set(value):
		_mags[slot] = value
## A squadmate is right in front of the muzzle (the figure lowers it).
var muzzle_blocked := false
## The last shot was refused because a squadmate was in the line of fire.
var line_blocked := false

var _mags: Array[int] = [0, 0]
var _cooldown := 0.0
var _reload_left := 0.0
var _reload_total := 1.0
var _switch_left := 0.0
var _switch_total := 1.0
var _switch_to := Slot.PRIMARY
var _switched_midway := false
var _aim_target: Unit
var _aim_time := 0.0
var _quiet_time := 0.0
var _muzzle_scan := 0.0

@onready var unit: Unit = get_parent()


func setup(p_primary: WeaponData, p_secondary: WeaponData) -> void:
	primary = p_primary
	secondary = p_secondary
	_mags = [primary.magazine_size if primary else 0, secondary.magazine_size if secondary else 0]
	slot = Slot.PRIMARY if primary else Slot.SECONDARY
	weapon = primary if primary else secondary


func _physics_process(delta: float) -> void:
	if unit.is_dead:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			ammo = weapon.magazine_size
	if _switch_left > 0.0:
		_switch_left -= delta
		# Halfway: the old gun is away and the new one comes up.
		if not _switched_midway and _switch_left <= _switch_total * 0.5:
			_switched_midway = true
			slot = _switch_to
			weapon = primary if slot == Slot.PRIMARY else secondary
			_aim_time = 0.0
			weapon_changed.emit(weapon)
	_muzzle_scan -= delta
	if _muzzle_scan <= 0.0:
		_muzzle_scan = 0.1
		muzzle_blocked = _friend_in_front() != null
	_manage_lull(delta)


## Stow the pistol and top off when nothing is in sight.
func _manage_lull(delta: float) -> void:
	if unit.perception.has_visible_enemy() or unit.is_stunned() or unit.is_down():
		_quiet_time = 0.0
		return
	_quiet_time += delta
	if _quiet_time < LULL_TIME or is_busy() or weapon == null:
		return
	# Not while going through a door: that's what the stack is for.
	if unit.cqb_task.get("kind", "") in DOOR_TASKS:
		return
	# With a shot arm the pistol stays out.
	if slot == Slot.SECONDARY and primary and (unit.wounds.arms == 0 or _mags[Slot.SECONDARY] == 0):
		_start_switch(Slot.PRIMARY)
	elif needs_reload():
		start_reload()


func is_reloading() -> bool:
	return _reload_left > 0.0


func is_switching() -> bool:
	return _switch_left > 0.0


## Reloading or changing weapons: can't shoot right now.
func is_busy() -> bool:
	return is_reloading() or is_switching()


## 0–1 through the current reload, or -1 when not reloading (the figure's animation).
func reload_progress() -> float:
	return 1.0 - _reload_left / _reload_total if is_reloading() else -1.0


## 0–1 through the current weapon change, or -1.
func switch_progress() -> float:
	return 1.0 - _switch_left / _switch_total if is_switching() else -1.0


## Drawing the pistol (as opposed to stowing it); only while switching.
func is_drawing_secondary() -> bool:
	return is_switching() and _switch_to == Slot.SECONDARY


## Worth topping off: below the unit's top-off threshold (from Tactics).
func needs_reload() -> bool:
	if weapon == null:
		return false
	var threshold := lerpf(TOP_OFF_LOW_TACTICS, TOP_OFF_HIGH_TACTICS, unit.data.tactics / 100.0)
	return ammo < ceili(weapon.magazine_size * threshold)


func start_reload() -> void:
	if weapon == null or is_busy() or ammo >= weapon.magazine_size:
		return
	var fumble := lerpf(1.6, 1.0, unit.data.composure / 100.0) if unit.is_under_fire() else 1.0
	_reload_total = weapon.reload_time * fumble * unit.wounds.reload_drag()
	_reload_left = _reload_total


## Seconds to change weapons: Reflexes.
func switch_time() -> float:
	return lerpf(1.0, 0.45, unit.data.reflexes / 100.0)


func _start_switch(to: Slot) -> void:
	if to == slot or is_switching():
		return
	if (to == Slot.PRIMARY and primary == null) or (to == Slot.SECONDARY and secondary == null):
		return
	_reload_left = 0.0
	_switch_to = to
	_switch_total = switch_time()
	_switch_left = _switch_total
	_switched_midway = false


## Taking a hit spoils the aim: the weapon must be brought back on target.
## Composure decides how much: a steady operator barely flinches.
func flinch() -> void:
	if weapon:
		_aim_time = minf(_aim_time, weapon.ready_time * unit.data.composure / 100.0)


## Call every physics tick while engaging. Returns true if a shot was fired.
func try_fire(target: Unit, delta: float) -> bool:
	line_blocked = false
	if not unit.is_threat() or not target.is_threat() or unit.nerve.stagger > 0.0 or unit.is_stunned() or unit.is_down() or weapon == null:
		return false
	var close := unit.global_position.distance_to(target.global_position) <= TRANSITION_RANGE
	# Out mid-fight: draw the pistol if it's close enough to matter.
	if slot == Slot.PRIMARY and close and _secondary_ready() and not is_switching():
		if ammo <= 0 or unit.wounds.arms > 0 or (is_reloading() and reload_progress() < TRANSITION_RELOAD_CUTOFF):
			_start_switch(Slot.SECONDARY)
	if target != _aim_target:
		_aim_target = target
		_aim_time = 0.0
	_aim_time += delta
	if is_busy() or _cooldown > 0.0 or _aim_time < weapon.ready_time:
		return false
	if ammo <= 0:
		# The pistol's dry too: back to the rifle if it has rounds, else reload.
		if slot == Slot.SECONDARY and primary and _mags[Slot.PRIMARY] > 0:
			_start_switch(Slot.PRIMARY)
		else:
			start_reload()
		return false
	if not unit.is_facing(target.global_position, 12.0):
		return false
	# Trained or not, nobody empties a magazine at a hopeless shot.
	if is_hopeless(target):
		return false
	if friend_in_line(target.global_position):
		line_blocked = true
		return false
	_fire(target)
	return true


## Too far or too shaky to bother.
func is_hopeless(target: Unit) -> bool:
	return hit_chance(target) < MIN_HIT_CHANCE


func _secondary_ready() -> bool:
	return secondary != null and _mags[Slot.SECONDARY] > 0


func hit_chance(target: Unit) -> float:
	var distance := unit.global_position.distance_to(target.global_position)
	var range_factor := clampf(1.0 - maxf(0.0, distance - weapon.effective_range) / weapon.effective_range, 0.1, 1.0)
	var skill := lerpf(0.25, 1.0, unit.data.aim / 100.0)
	var nerve := lerpf(0.55, 1.0, unit.data.composure / 100.0) if unit.is_under_fire() else 1.0
	if unit.nerve.stage == Nerve.Stage.BROKEN:
		nerve *= PanicAction.FIRE_PENALTY
	elif unit.nerve.stage != Nerve.Stage.STEADY:
		nerve *= Nerve.RATTLED_AIM
	# Standing is steadiest; a slow, deliberate walk costs a little; a sprint a lot.
	var speed := unit.get_real_velocity().length()
	var steadiness := 1.0 if speed < 0.3 else lerpf(0.9, 0.6, clampf((speed - 1.5) / 3.0, 0.0, 1.0))
	# Speed is security: a target moving fast is harder to hit.
	var evasion := lerpf(1.0, 0.75, clampf(target.get_real_velocity().length() / 5.0, 0.0, 1.0))
	var hurt := unit.wounds.aim(weapon.slot == ItemData.Slot.PRIMARY)
	# Flat on the floor there's less to hit.
	var low := DOWN_TARGET if target.is_down() else 1.0
	return clampf(weapon.accuracy * skill * range_factor * nerve * steadiness * evasion * hurt * low * unit.status.aim(), 0.02, 0.98)


## The squadmate standing in the line of fire to `point`, or null. Shooting from
## where the unit is, or from `standing_at`.
func friend_in_line(point: Vector3, standing_at := Vector3.INF) -> Unit:
	var at_point := unit.global_position if standing_at == Vector3.INF else standing_at
	var from := Vector3(at_point.x, 0.0, at_point.z)
	var to := Vector3(point.x, 0.0, point.z)
	var length := from.distance_to(to)
	if length < 0.01:
		return null
	var direction := (to - from) / length
	for other in unit.teammates():
		var at := Vector3(other.global_position.x, 0.0, other.global_position.z) - from
		var along := at.dot(direction)
		if along < 0.2 or along > length - 0.3:
			continue
		if (at - direction * along).length() < FRIENDLY_CLEARANCE:
			return other
	return null


## A squadmate close in front of the muzzle.
func _friend_in_front() -> Unit:
	var forward := unit.facing()
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return null
	forward = forward.normalized()
	for other in unit.teammates():
		var to := other.global_position - unit.global_position
		to.y = 0.0
		var distance := to.length()
		if distance < 0.05 or distance > MUZZLE_SWEEP_DISTANCE:
			continue
		if forward.angle_to(to / distance) < deg_to_rad(MUZZLE_SWEEP_DEGREES):
			return other
	return null


## Metres from the actual tracer segment to the bystander.
const MISS_RADIUS := 1.05
## Hit chance against someone lying down.
const DOWN_TARGET := 0.6


func _fire(target: Unit) -> void:
	ammo -= 1
	_cooldown = 1.0 / weapon.fire_rate
	var muzzle := unit.global_position + Vector3.UP * MUZZLE_HEIGHT + unit.facing() * 0.6
	var hit := randf() < hit_chance(target)
	var zone := Wounds.roll(unit, target)
	var aim_point := target.global_position + Vector3.UP * Wounds.height(zone if hit else Wounds.Zone.CHEST, target)
	var end := aim_point
	if not hit:
		end += Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 0.6), randf_range(-1.0, 1.0))
	if unit.training:
		Paintball.spawn(unit, muzzle, end, target if hit else null, zone)
	else:
		Tracer.spawn(unit.get_parent(), muzzle, end)
	Hearing.gunfire(unit)
	target.notice_shot(unit, not hit)
	for other: Unit in unit.get_tree().get_nodes_in_group(&"units"):
		if other == unit or other == target:
			continue
		var chest := other.eye_position() - Vector3.UP * 0.3
		var near := Geometry3D.get_closest_point_to_segment(chest, muzzle, end)
		if near.distance_to(chest) <= MISS_RADIUS and unit.perception.has_line_of_sight(near, chest):
			other.notice_shot(unit)
	if hit:
		target.take_hit(weapon.damage, zone, unit)
