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
## - **Sway and recoil** (aim_offset): the muzzle never sits still. It drifts
##   (SWAY_LOW to SWAY_HIGH by Aim, wider with stress, moving, wounds and
##   lethargy), and every shot kicks it up and to a side (WeaponData.recoil,
##   RECOIL_LOW_AIM to RECOIL_HIGH_AIM by Aim) and it settles back
##   (SETTLE_LOW to SETTLE_HIGH /s). A round the dice say is good goes to the
##   middle of what shows of the target, off by that much: into his head over
##   cover, into the cover, or over him. Trained shooters wait for the muzzle to
##   come back down before the next shot (SETTLE_WAIT); the rest just keep pulling.

## The weapon in hand changed (the figure swaps its gun).
signal weapon_changed(weapon: WeaponData)
## A round just left the gun.
signal fired(weapon: WeaponData)

## Hold fire below this chance to hit: close the distance instead.
const MIN_HIT_CHANCE := 0.09
## In a gunfight a round finds its mark this much as often as a calm, aimed one
## would: people are moving, ducking and shooting back, so it takes a string of
## rounds to put a man down and both sides throw a lot of lead (and use up
## their magazines). Not the drop, nor an aimed shot at a man on the floor.
const FIGHT_HIT := 0.6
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
## A trained man topping off with an angle to watch first asks for it to be
## taken ("Cover me"), and waits up to this long (s) for a teammate's gun on it.
const ASK_COVER_WAIT := 3.0
## A squadmate this near (m) the line of fire blocks the shot, worst Tactics to
## best, and what nerves leave of that. Right up close it's less: they're beside us.
## The best stop at a shoulder's width, not more: a trained shooter threads past
## a teammate's shoulder (0.7 had Elite stacks waiting on a shot with the man in
## sight, more than they spent aiming: tools/odds_test.gd BLOCK lines).
const CLEAR_MIN := 0.3
const CLEAR_MAX := 0.45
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
## Coming through a door, a teammate this near (m) and this close to the line of the
## gun (degrees) keeps it down.
const AHEAD_RANGE := 4.0
const AHEAD_DEGREES := 25.0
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
## Rounds left in the spare magazines for each gun (Loadout.primary_mags...).
var _reserve: Array[int] = [0, 0]
## Said he's out, so he doesn't keep saying it.
var _said_dry := false


## Not a round left in any gun or magazine.
func is_dry() -> bool:
	return _mags[0] + _mags[1] + _reserve[0] + _reserve[1] <= 0


## Rounds left in the spare magazines for the gun in `of`.
func spare_rounds(of: Slot) -> int:
	return _reserve[of]


## Rounds in the gun in `of` (in hand or not).
func rounds(of: Slot) -> int:
	return _mags[of]
var _cooldown := 0.0
## The muzzle kicked off the aim by recent shots (radians: x right, y up).
var _recoil := Vector2.ZERO
## Where the drift is (aim_offset): its clock and four phases (from the unit's
## id, so it leaves the game's dice alone: setup()).
var _sway_clock := 0.0
var _sway_phase: Array[float] = [0.0, 0.0, 0.0, 0.0]
## When he last fired at someone (Unit.time).
var last_shot_at := -1000.0
var _reload_left := 0.0
var _reload_total := 1.0
var _switch_left := 0.0
var _switch_total := 1.0
var _switch_to := Slot.PRIMARY
var _switched_midway := false
var _aim_target: Unit
var _aim_time := 0.0
## Shooting someone who hasn't seen and reacted to us yet (_surprise).
const SURPRISE_AIM := 1.5
## The drop: inside this range (m) a shot at an unaware man who's standing
## still hits at least this often (worst Aim to best).
const DROP_RANGE := 10.0
const DROP_HIT_MIN := 0.6
const DROP_HIT_MAX := 0.9
## And this share of those go at the head (worst Aim to best).
const DROP_HEAD_MIN := 0.2
const DROP_HEAD_MAX := 0.5
var _quiet_time := 0.0
## The angle he asked to have covered before topping off (_covered_to_reload).
var _cover_asked := Vector3.INF
var _carry_scan := 0.0
var _exposure := 1.0
var _exposure_of: Unit
var _exposure_at := -1.0

@onready var unit: Unit = get_parent()


func setup(p_primary: WeaponData, p_secondary: WeaponData, primary_mags := 3, secondary_mags := 2) -> void:
	primary = p_primary
	secondary = p_secondary
	_mags = [primary.magazine_size if primary else 0, secondary.magazine_size if secondary else 0]
	for i in 4:
		_sway_phase[i] = fposmod(float(hash([get_instance_id(), i])), 1000.0) / 1000.0 * TAU
	_reserve = [primary.magazine_size * primary_mags if primary else 0, secondary.magazine_size * secondary_mags if secondary else 0]
	slot = Slot.PRIMARY if primary else Slot.SECONDARY
	weapon = primary if primary else secondary


func _physics_process(delta: float) -> void:
	if unit.is_dead:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	_sway_clock += delta
	_recoil *= exp(-delta * lerpf(SETTLE_LOW, SETTLE_HIGH, unit.data.aim / 100.0))
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			var taken := mini(weapon.magazine_size - ammo, _reserve[slot])
			_reserve[slot] -= taken
			ammo += taken
			Sfx.play(unit, &"mag_in")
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
		_cover_asked = Vector3.INF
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
	elif needs_reload() and not _mate_is_reloading() and _covered_to_reload():
		start_reload()


## Topping off ties him up: a trained man with something to watch asks a
## teammate to take it first (Unit.asking_cover_until makes him count as tied
## up, so they do) and reloads once one has, or after ASK_COVER_WAIT. Alone, or
## with nothing to watch, he just does it.
func _covered_to_reload() -> bool:
	var angle := unit.perception.angle_point
	var clearance := ClearanceMap.of(unit)
	if not unit.is_trained() or clearance == null or unit.teammates().is_empty():
		return true
	if _cover_asked == Vector3.INF:
		if angle == Vector3.INF:
			return true
		_cover_asked = angle
		unit.asking_cover_until = unit.time + ASK_COVER_WAIT
		unit.call_out([Callouts.Call.COVER_ME])
		return false
	if unit.time < unit.asking_cover_until and not clearance.angles.someone_else_on(unit, _cover_asked):
		return false
	_cover_asked = Vector3.INF
	unit.asking_cover_until = -INF
	return true


## One at a time: a teammate close by has his gun down, and there's enough left to
## wait for him. Untrained people don't think of it.
func _mate_is_reloading() -> bool:
	if not unit.is_trained() or ammo < weapon.magazine_size * TURN_AMMO or _quiet_time > TURN_TIME:
		return false
	return unit.teammates().any(func(mate: Unit) -> bool:
		return (mate.weapon.is_busy() or mate.time < mate.asking_cover_until) \
				and mate.global_position.distance_to(unit.global_position) < TURN_RANGE)


func is_reloading() -> bool:
	return _reload_left > 0.0


func is_switching() -> bool:
	return _switch_left > 0.0


## A gun he had hidden comes out (Unit.draw_hidden_gun): it's his pistol now,
## full, and it takes `seconds` to get it up.
func reveal(gun: WeaponData, seconds: float) -> void:
	secondary = gun
	slot = Slot.SECONDARY
	weapon = gun
	_mags[Slot.SECONDARY] = gun.magazine_size
	weapon_changed.emit(gun)
	pick_up(seconds)


## Snatching the gun up off the floor (RearmAction): like a switch to the gun
## he had, `seconds` before he can shoot, and it comes up from low.
func pick_up(seconds: float) -> void:
	_switch_to = slot
	_switch_total = seconds
	_switch_left = seconds
	_switched_midway = false
	readiness = 0.0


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
	if weapon == null or _reserve[slot] <= 0:
		return false
	var threshold := lerpf(TOP_OFF_LOW_TACTICS, TOP_OFF_HIGH_TACTICS, unit.data.tactics / 100.0)
	return ammo < ceili(weapon.magazine_size * threshold)


func start_reload() -> void:
	if weapon == null or is_busy() or ammo >= weapon.magazine_size:
		return
	if _reserve[slot] <= 0:
		# Nothing to reload with: the other gun, if it has any, else he's out.
		var other := Slot.SECONDARY if slot == Slot.PRIMARY else Slot.PRIMARY
		var other_gun := secondary if other == Slot.SECONDARY else primary
		if other_gun and _mags[other] + _reserve[other] > 0 and not is_switching():
			_start_switch(other)
		elif is_dry() and not _said_dry:
			_said_dry = true
			unit.shout("I'm out! I'm out of ammo!", SpeechLayer.Priority.DANGER, 2.0)
		return
	var fumble := lerpf(1.6, 1.0, unit.data.composure / 100.0) if unit.is_under_fire() else 1.0
	_reload_total = weapon.reload_time * fumble * unit.wounds.reload_drag()
	_reload_left = _reload_total
	Sfx.play(unit, &"mag_out")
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
		_aim_time = minf(_aim_time, ready_time() * unit.data.composure / 100.0)


## Call every physics tick while engaging. Returns true if a shot was fired.
func try_fire(target: Unit, delta: float) -> bool:
	line_blocked = false
	if not unit.is_threat() or not target.is_threat() or unit.nerve.stagger > 0.0 or unit.is_stunned() or unit.is_down() or weapon == null \
			or unit.is_held() or unit.holding:
		return false
	var close := unit.global_position.distance_to(target.global_position) <= TRANSITION_RANGE
	# Out mid-fight: draw the pistol if it's close enough to matter.
	if slot == Slot.PRIMARY and close and _secondary_ready() and not is_switching():
		if ammo <= 0 or unit.wounds.arms > 0 or (is_reloading() and reload_progress() < TRANSITION_RELOAD_CUTOFF):
			_start_switch(Slot.SECONDARY)
	if target != _aim_target:
		_aim_target = target
		# The gun was up and on the spot already: that's what holding an angle is for.
		_aim_time = ready_time() * remap(unit.data.tactics, Unit.TRAINED, 100.0, PREAIMED_MIN, PREAIMED_MAX) if _is_preaimed(target) else 0.0
	_aim_time += delta
	if is_busy() or _cooldown > 0.0 or _aim_time < ready_time() + _careful_aim(target):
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
	if _holding_fire(target):
		return false
	# Trained or not, nobody empties a magazine at a hopeless shot.
	if is_hopeless(target):
		return false
	if not unit.nerve.stage == Nerve.Stage.BROKEN and friend_in_line(target.global_position):
		line_blocked = true
		return false
	if not is_up():
		return false
	# Good hands bring the muzzle back on before the next one.
	if unit.is_trained() and _recoil.length() * unit.global_position.distance_to(target.global_position) > SETTLE_WAIT:
		return false
	_fire(target)
	return true


## A teammate has hold of him: the good ones slow down for one aimed shot at the
## head (Aim and Tactics); everyone else just shoots, and a miss can find the man
## holding him.
func is_careful_shot(target: Unit) -> bool:
	return target.is_held() and not unit.is_enemy(target.held_by) and unit.is_trained() and unit.data.aim >= CAREFUL_AIM_SKILL


## He's down and nothing is pressing (operators): not under fire, steady, and no
## other enemy on his feet in view. Time for aimed shots, at the head, rather than
## rounds into the floor around him. In the thick of it they shoot as before.
func is_finishing_shot(target: Unit) -> bool:
	if not target.is_down() or unit.team != Unit.Team.OPERATORS or unit.is_under_fire() \
			or unit.nerve.stage != Nerve.Stage.STEADY:
		return false
	for contact: Perception.Contact in unit.perception.contacts.values():
		if contact.visible and contact.unit != target and is_instance_valid(contact.unit) \
				and contact.unit.is_threat() and not contact.unit.is_down():
			return false
	return true


## Shit's hitting the fan, and a man on the floor gets shot rather than secured:
## this operator is under fire, rattled (Nerve past STEADY), at Active threat
## tempo, or someone else is up and armed in view. Untrained people (below
## Unit.TRAINED Tactics) always keep shooting. Otherwise a downed hostile isn't
## a target: someone walks up, kicks his gun away and cuffs him (ApprehendAction).
## Hostiles always shoot.
func lethal_on_downed() -> bool:
	if unit.team != Unit.Team.OPERATORS or not unit.is_trained() or unit.posture == Posture.Kind.ACTIVE_THREAT \
			or unit.is_under_fire() or unit.nerve.stage != Nerve.Stage.STEADY:
		return true
	for contact: Perception.Contact in unit.perception.contacts.values():
		if contact.visible and is_instance_valid(contact.unit) and contact.unit.is_threat() and not contact.unit.is_down():
			return true
	return false


## Extra seconds on the sights for a careful shot: less once he's on the floor and
## the man on top of him is out of the way.
func _careful_aim(target: Unit) -> float:
	if is_finishing_shot(target):
		return FINISH_AIM
	if not is_careful_shot(target):
		return 0.0
	return CAREFUL_AIM * (PINNED_AIM if target.pinned else 1.0)


## Pinned, disarmed, under a teammate: the trained give him a moment to give up.
func _holding_fire(target: Unit) -> bool:
	return target.pinned and target.is_held() and not unit.is_enemy(target.held_by) and unit.is_trained() \
			and target.time - target.pinned_at < PINNED_GRACE


## Seconds to bring the gun in hand onto a target: a suppressor makes it a little longer.
func ready_time() -> float:
	return (weapon.ready_time + (SUPPRESSOR_SWING if is_suppressed() else 0.0)) * lerpf(1.0, Unit.LETHARGIC_READY, unit.lethargy())


## Taken off him in a fight (GrappleAction): no guns at all from here on.
func disarm() -> void:
	primary = null
	secondary = null
	weapon = null
	ammo = 0
	_reload_left = 0.0
	_switch_left = 0.0
	unit.model.drop_guns()


## One round into a man pinned under him (GrappleAction). False if he can't.
func point_blank(enemy: Unit) -> bool:
	if weapon == null or ammo <= 0 or is_busy() or _cooldown > 0.0:
		return false
	ammo -= 1
	_cooldown = 1.0 / weapon.fire_rate
	fired.emit(weapon)
	var quiet := is_suppressed()
	Sfx.play(unit, Sfx.gun_name(weapon, unit.training, quiet))
	Hearing.gunfire(unit, SUPPRESSED_HEARD.get(weapon.id, 0.5) if quiet else 1.0)
	enemy.take_hit(weapon.damage, Wounds.Zone.CHEST, unit)
	return true


## A suppressor on the gun in hand.
func is_suppressed() -> bool:
	return weapon != null and unit.loadout != null and unit.loadout.is_suppressed(weapon.slot)


func _is_preaimed(target: Unit) -> bool:
	return weapon != null and unit.is_trained() and is_up() and unit.is_facing(target.global_position, PREAIMED_DEGREES)


## Too far or too shaky to bother.
## Judged on the shot, not the shooter: a poor shot fires wherever a good one
## would, and just misses more.
func is_hopeless(target: Unit) -> bool:
	return hit_chance(target) < MIN_HIT_CHANCE * aim_skill()


## What his Aim makes of any shot: poor shots are really poor (a second factor,
## LOW_AIM at Aim 0 and gone at 100, halves the bottom end), the best keep it all.
func aim_skill() -> float:
	return lerpf(0.25, 1.0, unit.data.aim / 100.0) * lerpf(LOW_AIM, 1.0, unit.data.aim / 100.0)


func _secondary_ready() -> bool:
	return secondary != null and _mags[Slot.SECONDARY] > 0


func hit_chance(target: Unit) -> float:
	var distance := unit.global_position.distance_to(target.global_position)
	var range_factor := clampf(1.0 - maxf(0.0, distance - weapon.effective_range) / weapon.effective_range, 0.1, 1.0)
	var skill := aim_skill()
	var nerve := lerpf(0.55, 1.0, unit.data.composure / 100.0) if unit.is_under_fire() else 1.0
	if unit.nerve.stage == Nerve.Stage.BROKEN:
		nerve *= PanicAction.FIRE_PENALTY
	elif unit.nerve.stage != Nerve.Stage.STEADY:
		nerve *= Nerve.RATTLED_AIM
	nerve *= unit.nerve.aim()
	# Standing is steadiest; a slow, deliberate walk costs a little; a sprint a lot.
	var speed := unit.get_real_velocity().length()
	var steadiness := 1.0 if speed < 0.3 else lerpf(0.9, 0.6, clampf((speed - 1.0) / 2.2, 0.0, 1.0))
	# Speed is security: a target moving fast is harder to hit.
	var evasion := lerpf(1.0, 0.75, clampf(target.get_real_velocity().length() / 3.5, 0.0, 1.0))
	var hurt := unit.wounds.aim(weapon.slot == ItemData.Slot.PRIMARY)
	# Flat on the floor there's less to hit.
	var low := (FINISH_TARGET if is_finishing_shot(target) else DOWN_TARGET) if target.is_down() else 1.0
	# A marksman who's done it a lot makes the long shots.
	var reach := lerpf(1.0, MARKSMAN_AIM, unit.data.position_skill(OperatorData.Position.MARKSMAN)) if distance > MARKSMAN_RANGE else 1.0
	var drained := lerpf(1.0, Unit.LETHARGIC_AIM, unit.lethargy())
	var chance := weapon.accuracy * skill * range_factor * nerve * steadiness * evasion * hurt * low * reach * drained * _surprise(target) * unit.status.aim() * _showing(target)
	if not is_finishing_shot(target):
		chance *= FIGHT_HIT
	# A man who doesn't know you're there, close and standing still, is all but
	# a sure thing whoever you are: no one's shooting back yet.
	if is_drop_shot(target):
		# Still his own state: flashed, hurt, shaken or drained, he misses anyway.
		chance = maxf(chance, lerpf(DROP_HIT_MIN, DROP_HIT_MAX, unit.data.aim / 100.0) * range_factor * _showing(target) \
				* nerve * hurt * drained * unit.status.aim())
	return clampf(chance, 0.02, 0.98)


## He hasn't seen and reacted to us yet: a shot into someone who doesn't know
## we're there, or has his back to us, goes where it's meant to (SURPRISE_AIM).
## Either side: the man with the drop has the edge.
func _surprise(target: Unit) -> float:
	var contact: Perception.Contact = target.perception.contacts.get(unit)
	if contact and contact.visible and target.time - contact.first_seen >= target.perception.reaction_to(contact):
		return 1.0
	return SURPRISE_AIM


## Close, unaware and keeping still: the drop (DROP_RANGE).
func is_drop_shot(target: Unit) -> bool:
	return _surprise(target) > 1.0 and unit.global_position.distance_to(target.global_position) < DROP_RANGE \
			and target.get_real_velocity().length() < 1.0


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
	if unit.brain.current is SuppressAction:
		return Carry.UP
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
	if fighting or unit.perception.has_visible_enemy() or _going_in():
		return Carry.UP
	var angle := unit.perception.angle_point
	return Carry.UP if angle != Vector3.INF and unit.is_facing(angle, UP_DEGREES) else Carry.LOW


## Going through a door, or about to: trained people have the gun up before they
## see anyone, all the way to where they're going.
func _going_in() -> bool:
	if not unit.is_trained():
		return false
	var task := unit.cqb_task
	match task.get("kind", ""):
		"enter":
			return not _mate_ahead()
		"slice":
			return true
		"stack":
			# The front two, once the door is open; the man covering a door
			# being breached, before.
			return task.has("watch") and (task.get("cover_door", false) or not (task.doorway as Doorway).has_closed_door()) \
					and Flat.distance(unit.global_position, task.point) < RoomEntry.SLOT_ARRIVED
	return false


## One of ours is in front and moving about: the gun waits until he's out of the way.
func _mate_ahead() -> bool:
	var forward := Flat.of(unit.facing())
	for other in unit.teammates():
		var to := Flat.of(other.global_position - unit.global_position)
		if to.length() < AHEAD_RANGE and rad_to_deg(forward.angle_to(to)) < AHEAD_DEGREES and not other.is_down():
			return true
	return false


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
## Past this range (m) a marksman of rank 5 hits this many times as often; each
## hit that far is marksman XP.
const MARKSMAN_RANGE := 12.0
## A suppressor: seconds more to swing the gun, and how far its shots are heard
## (share of an open shot) by gun. The carbine's round still cracks, and nothing
## quiets a shotgun much.
const SUPPRESSOR_SWING := 0.03
const SUPPRESSED_HEARD := {&"pistol": 0.25, &"smg": 0.25, &"carbine": 0.5, &"shotgun": 0.6}
const MARKSMAN_AIM := 1.4
## A careful shot at a man in a teammate's clinch: this much longer on the sights,
## this much likelier to hit, and at least this long between shots. Aim it takes.
const CAREFUL_AIM := 0.45
const CAREFUL_HIT := 1.3
## What the worst Aim keeps of the hit chance it had before (hit_chance): the
## skill factor runs 0.125 at Aim 0, 0.385 at 40, 0.765 at 80, 1 at 100.
const LOW_AIM := 0.5
## Muzzle drift (radians) at Aim 0 and 100, and how much more with full stress,
## on the move, and worn out.
const SWAY_LOW := 0.03
const SWAY_HIGH := 0.006
const SWAY_STRESS := 1.0
const SWAY_MOVING := 1.8
const SWAY_LETHARGIC := 1.6
## WeaponData.recoil times this at Aim 0 and 100; it settles back at
## SETTLE_LOW to SETTLE_HIGH (1/s).
const RECOIL_LOW_AIM := 1.8
const RECOIL_HIGH_AIM := 0.5
const SETTLE_LOW := 4.0
const SETTLE_HIGH := 12.0
## A trained shooter holds the next shot while the kick would put it more than
## this (m) off at the target's range.
const SETTLE_WAIT := 0.22
## Scatter (m) round the point of aim on top of that.
const SCATTER := 0.04
const CAREFUL_GAP := 0.5
const CAREFUL_AIM_SKILL := 60
## On the floor under a teammate: this share of the careful aim, and the trained hold
## fire this long (s) to let him give up.
const PINNED_AIM := 0.4
const PINNED_GRACE := 2.0
## Hit chance against someone lying down.
const DOWN_TARGET := 0.6
## Suppressive fire (fire_blind): this share of the gun's rate, spread this far
## (m) either side of the spot.
const SUPPRESS_RATE := 0.5
const SUPPRESS_SPREAD := 0.6
## Down, and nothing pressing (is_finishing_shot): this hit chance against him
## instead, this long more on the sights and between shots, and this share of
## rounds aimed at the head (worst Aim to best).
const FINISH_TARGET := 1.0
const FINISH_AIM := 0.4
const FINISH_GAP := 0.6
const FINISH_HEAD_MIN := 0.35
const FINISH_HEAD_MAX := 0.85


func _fire(target: Unit) -> void:
	last_shot_at = unit.time
	ammo -= 1
	_cooldown = 1.0 / weapon.fire_rate
	fired.emit(weapon)
	var quiet := is_suppressed()
	Sfx.play(unit, Sfx.gun_name(weapon, unit.training, quiet))
	var careful := is_careful_shot(target)
	var finishing := is_finishing_shot(target)
	if careful:
		_cooldown = maxf(_cooldown, CAREFUL_GAP)
		_aim_time = ready_time()
	if finishing:
		_cooldown = maxf(_cooldown, FINISH_GAP)
		_aim_time = ready_time()
	var hit := randf() < minf(hit_chance(target) * (CAREFUL_HIT if careful else 1.0), 0.98)
	var head := careful or finishing and randf() < lerpf(FINISH_HEAD_MIN, FINISH_HEAD_MAX, unit.data.aim / 100.0) \
			or is_drop_shot(target) and randf() < lerpf(DROP_HEAD_MIN, DROP_HEAD_MAX, unit.data.aim / 100.0)
	var showing := Ballistics.exposed(unit, target, Wounds.Zone.HEAD if head else Wounds.roll(unit, target))
	var zone := showing as Wounds.Zone if showing >= 0 else Wounds.Zone.CHEST
	var from := Ballistics.origin(unit)
	# The dice say whether it's good. Where it goes from there is where the muzzle
	# really points (sway and recoil) and what's in the way: the part it reaches
	# is the part it hits.
	var landed := Ballistics.trace(unit, from, _off_aim(from, Ballistics.aim_point(target, zone))) if hit \
			else Ballistics.trace(unit, from, Ballistics.wide(unit, target), target)
	_kick()
	_release(from, landed, target, quiet)


## `point` moved by where the muzzle really points (aim_offset), plus a little
## scatter, at that range.
func _off_aim(from: Vector3, point: Vector3) -> Vector3:
	var to := point - from
	var flat := Flat.of(to).normalized()
	var right := flat.cross(Vector3.UP)
	var off := aim_offset()
	var reach := to.length()
	return point + (right * off.x + Vector3.UP * off.y) * reach \
			+ (right * randfn(0.0, 1.0) + Vector3.UP * randfn(0.0, 1.0)) * SCATTER


## Each shot throws the muzzle up and to a side; how far, Aim decides.
func _kick() -> void:
	var kick := weapon.recoil * lerpf(RECOIL_LOW_AIM, RECOIL_HIGH_AIM, unit.data.aim / 100.0)
	_recoil += Vector2(randf_range(-0.5, 0.5) * kick, kick)


## Where the muzzle points off the aim right now (radians: x right, y up): the
## drift plus what recent shots kicked it. The figure shows it too.
func aim_offset() -> Vector2:
	var t := _sway_clock
	var drift := Vector2(sin(t * 1.3 + _sway_phase[0]) + 0.5 * sin(t * 2.9 + _sway_phase[1]),
			sin(t * 1.1 + _sway_phase[2]) + 0.5 * sin(t * 3.3 + _sway_phase[3])) / 1.5
	return drift * sway_size() + _recoil


## How far (radians) the muzzle drifts: Aim, then stress, moving, wounds and lethargy.
func sway_size() -> float:
	var size := lerpf(SWAY_LOW, SWAY_HIGH, unit.data.aim / 100.0)
	size *= 1.0 + unit.nerve.stress / 100.0 * SWAY_STRESS
	if unit.get_real_velocity().length() > 0.3:
		size *= SWAY_MOVING
	size /= maxf(unit.wounds.aim(weapon == null or weapon.slot == ItemData.Slot.PRIMARY), 0.3)
	return size * lerpf(1.0, SWAY_LETHARGIC, unit.lethargy())


## What a round does once it's on its way: the tracer or paint, the noise, the
## near misses it suppresses and whoever it hits. `target` is who it was meant
## for (null: a spot, SuppressAction).
func _release(from: Vector3, landed: Dictionary, target: Unit, quiet: bool) -> void:
	var struck: Unit = landed.body
	var muzzle := from + unit.facing() * 0.6
	var end: Vector3 = landed.point
	ReplayRecorder.shot(unit, muzzle, end, struck, landed.get("zone", 0))
	if unit.training:
		Paintball.spawn(unit, muzzle, landed)
	else:
		Tracer.spawn(unit.get_parent(), muzzle, end)
		Impact.show_at(unit.get_parent(), landed)
		if landed.body or landed.object:
			Sfx.play(unit, &"hit_body" if landed.body else &"hit_wall", landed.point)
	Hearing.gunfire(unit, SUPPRESSED_HEARD.get(weapon.id, 0.5) if quiet else 1.0)
	for door: Doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
		door.note_round(muzzle, end)
	if target:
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
		if target and struck == target and unit.global_position.distance_to(target.global_position) > MARKSMAN_RANGE:
			unit.earn(OperatorData.Position.MARKSMAN, 1)
		if not unit.is_enemy(struck):
			cease_fire()


## A round sent at a spot, not a man (SuppressAction): somewhere around `point`,
## SUPPRESS_SPREAD m either way. It goes on past it and finds whoever is in the
## way; near misses keep heads down. False if the gun isn't ready.
func fire_blind(point: Vector3) -> bool:
	if weapon == null or ammo <= 0 or is_busy() or _cooldown > 0.0 or not is_up() \
			or unit.is_held() or unit.holding or unit.is_stunned() or unit.is_down() or friend_in_line(point) != null:
		return false
	ammo -= 1
	_cooldown = 1.0 / (weapon.fire_rate * SUPPRESS_RATE)
	fired.emit(weapon)
	var quiet := is_suppressed()
	Sfx.play(unit, Sfx.gun_name(weapon, unit.training, quiet))
	var from := Ballistics.origin(unit)
	var across := Flat.of(point - from).normalized().cross(Vector3.UP)
	var aim := point + across * randf_range(-SUPPRESS_SPREAD, SUPPRESS_SPREAD) + Vector3.UP * randf_range(-0.4, 0.4)
	_release(from, Ballistics.trace(unit, from, aim), null, quiet)
	return true
