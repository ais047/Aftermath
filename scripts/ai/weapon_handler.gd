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
## - **Rounds hit whatever is in the way** (Ballistics), teammates too, so:
## - **Ready positions** (Carry): the gun is up only when there's something to
##   point it at and no teammate in front of it. Otherwise it's at low ready, or
##   high ready (muzzle up) right behind someone. It comes down before it would
##   sweep across a teammate, and it has to be up again to shoot.
## - **Line of fire:** nobody fires with a teammate in or near the line
##   (friend_in_line). Wild panic fire doesn't look.

## The weapon in hand changed (the figure swaps its gun).
signal weapon_changed(weapon: WeaponData)
## A round just left the gun.
signal fired(weapon: WeaponData)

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
## Topping off in turns: wait for a teammate this near (m), unless there's less than
## this share of the magazine left or it's been quiet this long (s).
const TURN_RANGE := 8.0
const TURN_AMMO := 0.25
const TURN_TIME := 7.0
## A squadmate this near (m) the line of fire blocks the shot, worst Tactics to
## best, and what nerves leave of that. Right up close it's less: they're beside us.
const CLEAR_MIN := 0.3
const CLEAR_MAX := 0.7
const RATTLED_CLEAR := 0.6
## Trained people hold off for someone this near the line, this far behind the target.
const BEHIND_CLEAR := 0.4
const BEHIND_RANGE := 8.0
## How far off (m) they mind pointing a gun at a squadmate, worst Tactics to
## best, and how wide of him (m, and at least this many degrees) it has to point.
const FLAG_MIN := 1.5
const FLAG_MAX := 7.0
const FLAG_WIDTH := 0.45
const FLAG_DEGREES := 8.0
## Turning further than this (degrees), what's on the way counts too.
const SWEEP_DEGREES := 20.0
## Behind someone closer than this (m), the muzzle goes up instead of down.
const HIGH_READY_DISTANCE := 1.4
## The gun comes up once an angle is this nearly (degrees) in front.
const UP_DEGREES := 50.0
## From ready to up (s), worst Reflexes to best.
const RAISE_MAX := 0.35
const RAISE_MIN := 0.16
const CARRY_INTERVAL := 0.06
## Trained, with the gun up and this near him (degrees) when it's time to shoot, this
## share of the aiming is done already, from just trained to the best Tactics.
const PREAIMED_DEGREES := 8.0
const PREAIMED_MIN := 0.4
const PREAIMED_MAX := 0.9
const CEASE_FIRE := 1.2
## Hit chance on someone who only shows his head.
const HEAD_ONLY := 0.5
const EXPOSURE_INTERVAL := 0.2

## Entry tasks during which nobody starts a reload or a weapon change.
const DOOR_TASKS: Array[String] = ["breach", "flash", "enter"]

enum Slot { PRIMARY, SECONDARY }
## Low ready: muzzle down. High ready: muzzle up, in close. Up: on the shoulder, aimed.
enum Carry { LOW, HIGH, UP }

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
## How the gun is held, and how far up it is, 0-1 (UnitModel shows both).
var carry := Carry.LOW
var readiness := 0.0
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
var _carry_scan := 0.0
var _exposure := 1.0
var _exposure_of: Unit
var _exposure_at := -1.0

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
	_carry_scan -= delta
	if _carry_scan <= 0.0:
		_carry_scan = CARRY_INTERVAL
		carry = _choose_carry()
	readiness = move_toward(readiness, 1.0 if carry == Carry.UP else 0.0, delta / lerpf(RAISE_MAX, RAISE_MIN, unit.data.reflexes / 100.0))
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
	elif needs_reload() and not _mate_is_reloading():
		start_reload()


## One at a time: a teammate close by has his gun down, and there's enough left to
## wait for him. Untrained people don't think of it.
func _mate_is_reloading() -> bool:
	if not unit.is_trained() or ammo < weapon.magazine_size * TURN_AMMO or _quiet_time > TURN_TIME:
		return false
	return unit.teammates().any(func(mate: Unit) -> bool:
		return mate.weapon.is_busy() and mate.global_position.distance_to(unit.global_position) < TURN_RANGE)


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
	# Topping off in a lull is nobody's business.
	if unit.is_under_fire() or unit.perception.has_visible_enemy():
		unit.call_out([Callouts.Call.RELOADING])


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
	if to == Slot.SECONDARY and unit.perception.has_visible_enemy():
		unit.call_out([Callouts.Call.PISTOL])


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
		# The gun was up and on the spot already: that's what holding an angle is for.
		_aim_time = weapon.ready_time * remap(unit.data.tactics, Unit.TRAINED, 100.0, PREAIMED_MIN, PREAIMED_MAX) if _is_preaimed(target) else 0.0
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
	if not unit.nerve.stage == Nerve.Stage.BROKEN and friend_in_line(target.global_position):
		line_blocked = true
		return false
	if not is_up():
		return false
	_fire(target)
	return true


func _is_preaimed(target: Unit) -> bool:
	return weapon != null and unit.is_trained() and is_up() and unit.is_facing(target.global_position, PREAIMED_DEGREES)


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
	var steadiness := 1.0 if speed < 0.3 else lerpf(0.9, 0.6, clampf((speed - 1.0) / 2.2, 0.0, 1.0))
	# Speed is security: a target moving fast is harder to hit.
	var evasion := lerpf(1.0, 0.75, clampf(target.get_real_velocity().length() / 3.5, 0.0, 1.0))
	var hurt := unit.wounds.aim(weapon.slot == ItemData.Slot.PRIMARY)
	# Flat on the floor there's less to hit.
	var low := DOWN_TARGET if target.is_down() else 1.0
	return clampf(weapon.accuracy * skill * range_factor * nerve * steadiness * evasion * hurt * low * unit.status.aim() * _showing(target), 0.02, 0.98)


## How much of him there is to hit over what's in the way: all, just the head, or
## nothing at all.
func _showing(target: Unit) -> float:
	if target != _exposure_of or unit.time - _exposure_at > EXPOSURE_INTERVAL:
		_exposure_of = target
		_exposure_at = unit.time
		match Ballistics.exposed(unit, target, Wounds.Zone.CHEST):
			Wounds.Zone.CHEST: _exposure = 1.0
			Wounds.Zone.HEAD: _exposure = HEAD_ONLY
			_: _exposure = 0.0
	return _exposure


## The squadmate a round fired at `point` could hit, or null: standing in the way,
## or so near the line that a miss might find them. Shooting from where the unit
## is, or from `standing_at`. Trained people keep wider of their mates and mind
## who is behind the target too. Nerves narrow it.
func friend_in_line(point: Vector3, standing_at := Vector3.INF) -> Unit:
	var from := Flat.of(unit.global_position if standing_at == Vector3.INF else standing_at)
	var to := Flat.of(point)
	var length := from.distance_to(to)
	if length < 0.01:
		return null
	var direction := (to - from) / length
	var clearance := lerpf(CLEAR_MIN, CLEAR_MAX, unit.data.tactics / 100.0) * (RATTLED_CLEAR if unit.nerve.stage != Nerve.Stage.STEADY else 1.0)
	for other in unit.teammates():
		# Rounds go over someone on the floor.
		if other.is_down():
			continue
		var at := Flat.of(other.global_position) - from
		var along := at.dot(direction)
		if along < 0.2:
			continue
		var off := (at - direction * along).length()
		if along < length:
			if off < minf(clearance, 0.3 + along * 0.2):
				return other
		elif unit.is_trained() and off < BEHIND_CLEAR and along < length + BEHIND_RANGE \
				and unit.perception.has_line_of_sight(point + Vector3.UP * 1.3, other.global_position + Vector3.UP * 1.3):
			return other
	return null


# --- Ready positions ----------------------------------------------------------------

## How the gun should be held right now.
func _choose_carry() -> Carry:
	var fighting := _aim_target != null and is_instance_valid(_aim_target) and unit.brain.current is EngageAction \
			and unit.perception.is_targeting(_aim_target)
	var mate: Unit
	if fighting and unit.is_facing(_aim_target.global_position, 15.0):
		# On target: only the line to him counts.
		mate = friend_in_line(_aim_target.global_position)
	else:
		mate = _flagged()
	if mate:
		return Carry.HIGH if Flat.distance(mate.global_position, unit.global_position) < HIGH_READY_DISTANCE else Carry.LOW
	if fighting or unit.perception.has_visible_enemy():
		return Carry.UP
	var angle := unit.perception.angle_point
	return Carry.UP if angle != Vector3.INF and unit.is_facing(angle, UP_DEGREES) else Carry.LOW


## The squadmate the muzzle points at, or would sweep across on the way round to
## where the unit is turning. Tactics decides how far off they mind.
func _flagged() -> Unit:
	var notice := lerpf(FLAG_MIN, FLAG_MAX, unit.data.tactics / 100.0)
	var forward := Flat.of(unit.facing())
	var turn := rad_to_deg(unit.turn_left())
	if absf(turn) < SWEEP_DEGREES:
		turn = 0.0
	for other in unit.teammates():
		var to := Flat.of(other.global_position - unit.global_position)
		var distance := to.length()
		if distance < 0.05 or distance > notice or other.is_down():
			continue
		var width := maxf(rad_to_deg(atan(FLAG_WIDTH / distance)), FLAG_DEGREES)
		var off := rad_to_deg(forward.signed_angle_to(to, Vector3.UP))
		var swept := turn != 0.0 and signf(off) == signf(turn) and absf(off) < absf(turn) + width
		if (absf(off) < width or swept) and (distance < 1.5 or unit.perception.has_line_of_sight(unit.eye_position(), other.eye_position())):
			return other
	return null


## Up and steady enough to shoot.
func is_up() -> bool:
	return readiness >= 0.95


## Shot one of our own: finger off the trigger for a moment.
func cease_fire() -> void:
	_cooldown = maxf(_cooldown, CEASE_FIRE)


## Metres from the round's path to the bystander.
const MISS_RADIUS := 1.05
## Hit chance against someone lying down.
const DOWN_TARGET := 0.6


func _fire(target: Unit) -> void:
	ammo -= 1
	_cooldown = 1.0 / weapon.fire_rate
	fired.emit(weapon)
	var hit := randf() < hit_chance(target)
	var showing := Ballistics.exposed(unit, target, Wounds.roll(unit, target))
	var zone := showing as Wounds.Zone if showing >= 0 else Wounds.Zone.CHEST
	var from := Ballistics.origin(unit)
	# The dice say whether it's good. Where it goes from there is up to what's in the way.
	var landed := Ballistics.trace(unit, from, Ballistics.aim_point(target, zone)) if hit \
			else Ballistics.trace(unit, from, Ballistics.wide(unit, target), target)
	var struck: Unit = landed.body
	if struck == target:
		landed.zone = zone
	var muzzle := from + unit.facing() * 0.6
	var end: Vector3 = landed.point
	if unit.training:
		Paintball.spawn(unit, muzzle, landed)
	else:
		Tracer.spawn(unit.get_parent(), muzzle, end)
		Impact.show_at(unit.get_parent(), landed)
	Hearing.gunfire(unit)
	target.notice_shot(unit, struck != target)
	for other: Unit in unit.get_tree().get_nodes_in_group(&"units"):
		if other == unit or other == target or other == struck:
			continue
		var chest := other.eye_position() - Vector3.UP * 0.3
		var near := Geometry3D.get_closest_point_to_segment(chest, muzzle, end)
		if near.distance_to(chest) <= MISS_RADIUS and unit.perception.has_line_of_sight(near, chest):
			other.notice_shot(unit)
	if struck:
		if struck != target:
			struck.notice_shot(unit, false)
		struck.take_hit(weapon.damage, landed.zone, unit)
		if not unit.is_enemy(struck):
			cease_fire()
