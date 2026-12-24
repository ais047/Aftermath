class_name GrappleAction
extends AIAction
## Hands on: an armed enemy is within arm's reach and shooting him is a bad idea.
## Shooting comes first (can_shoot): a pistol comes round fast and fires from the
## chest, so it's a bad idea only practically touching him or with him well off
## to the side; a long gun is a bad idea inside its length (he can grab the
## barrel, or it's past him), with him more than a little off the muzzle, or with
## the gun down. Either way a teammate in the line, a reload or an empty gun
## makes it one. A trained operator good enough at Grappling grabs him instead.
## In three steps:
## 1. **Tie up his gun** (CLINCH). Held, the enemy can't shoot or move (HeldAction).
##    Meanwhile the grappler drags the fight somewhere safer (`_safer_spot`): out
##    of a doorway into unchecked rooms, into ground that's been cleared, out of
##    his teammates' lines of fire and out of sight of other enemies.
## 2. **Take him down** (PIN): once there and he's tied up long enough, he goes to
##    the floor disarmed, the grappler kneeling on him with his gun on him.
## 3. Then **he's arrested**: he gives up and is cuffed on the spot, or, still
##    fighting after CUFF_ANYWAY s, is cuffed anyway (slower, CUFF_RESISTING, and
##    he can still get loose). He's unarmed now, so nobody shoots him
##    (Perception._may_engage); a teammate close by may do the cuffing
##    (CuffHeldAction).
## Another armed man in the fight ends it: with a gun on him (or about to be), a
## man on his knees over a prisoner is a target, so he lets go (shoves him off)
## (`_another_gun`). Any hold that ends without cuffs (that, getting loose,
## being pulled apart) resets him: he gets to cover from any armed man for
## RESET_COVER s (Unit.reset_cover_until, TakeCoverAction) before going again.
## Every second he may break free (the better grappler wins more often; much less
## from the floor). The grab: his takedown() against the enemy's, easier on someone
## reeling or flashed; a miss leaves him off balance for a moment.

enum Step { NONE, CLINCH, PIN, CUFF }

## Arm's reach (m).
const REACH := 1.3
## Too close to shoot (m), and how far off the muzzle (degrees) he can be and
## still get a shot in quicker than a grab: a pistol, a long gun.
const TOO_CLOSE_PISTOL := 0.45
const TOO_CLOSE_LONG := 1.1
const OFF_PISTOL := 75.0
const OFF_LONG := 30.0
## A long gun this far down (WeaponHandler.readiness) won't come up in time.
const LONG_READY := 0.5
## Grappling it takes to think of it in a gunfight (and Tactics: trained).
const MIN_GRAPPLING := 55
## Chance the grab sticks, worst to best takedown(), less this times his.
const GRAB_LOW := 0.35
const GRAB_HIGH := 0.9
const GRAB_RESIST := 0.4
## Grabbing someone who's reeling or blinded is easier by this much.
const GRAB_STUNNED := 0.2
## After a missed grab: off balance (s), and no trying again for (s).
const MISSED_STAGGER := 0.6
const RETRY := 2.0
## Seconds of tying up his gun before he can be taken down, worst to best takedown(),
## and at most this long spent dragging him somewhere better.
const TIE_UP_LOW := 2.5
const TIE_UP_HIGH := 0.9
const DRAG_MAX := 4.0
## Dragging him: how far (m) he looks for somewhere better, how slow (share of full
## pace), and how far in front of him the other man is held.
const DRAG_RINGS: Array[float] = [1.5, 2.5, 3.5]
const DRAG_DIRECTIONS := 12
const DRAG_PACE := 0.3
const HELD_AT := 0.62
## How much a weight of danger on the map (TacticalGrid) takes off a spot.
const MAP_DANGER := 2.5
## An open doorway into unchecked rooms is this dangerous within this far (m),
## in its line or not. A teammate's line of fire this wide (m).
const DOOR_DANGER := 2.0
const LINE_WIDTH := 1.0
## Chance a second he breaks free from an even match, standing; the difference in
## takedown() moves it this much, within these limits. On the floor, this share of it.
const ESCAPE_EVEN := 0.12
const ESCAPE_EDGE := 0.6
const ESCAPE_MIN := 0.02
const ESCAPE_MAX := 0.45
const ESCAPE_PINNED := 0.35
## Pinned, the chance a second he gives up: some at once, more the longer it goes
## on and the better the grappler; less with Composure.
const GIVE_UP := 0.12
const GIVE_UP_RISE := 0.1
## Pinned and still fighting after this long (s), he's cuffed anyway: this much
## slower than a man who's given up.
const CUFF_ANYWAY := 2.5
const CUFF_RESISTING := 1.6
## Seconds in cover from armed men after a hold ends without cuffs.
const RESET_COVER := 2.5
## Seconds to get the cuffs on, worst to best Grappling.
const CUFF_LOW := 4.0
const CUFF_HIGH := 1.5
## Further apart than this (m) and the hold is broken.
const BROKEN_AT := 1.7
const SCORE := Scores.GRAPPLE
## A teammate coming to cuff him (CuffHeldAction) this close (m): the drag stops.
const CUFFER_NEAR := 3.0

var step := Step.NONE
var _next_try := -INF
var _time := 0.0
var _roll := 0.0
var _spot := Vector3.INF
## When the spot was picked (-INF: not yet).
var _spot_at := -INF
## Cuffing a man who hasn't given up.
var _resisting := false


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Grappling"


func score() -> float:
	if _holding():
		return 0.0 if _another_gun() else SCORE + Scores.GRAPPLE_HOLDING
	if unit.wounds.is_grounded():
		return 0.0
	return SCORE if target() != null else 0.0


## Whom he'd grab right now, or null.
func target() -> Unit:
	if unit.data.grappling < MIN_GRAPPLING or not unit.is_trained() or unit.time < _next_try \
			or not unit.is_threat() or unit.is_held() or unit.is_down() or unit.is_stunned() or unit.nerve.stagger > 0.0:
		return null
	var enemy := unit.perception.nearest_visible_enemy()
	if enemy == null or not enemy.is_threat() or enemy.is_held() or enemy.is_down() or enemy.weapon.weapon == null:
		return null
	var distance := Flat.distance(unit.global_position, enemy.global_position)
	if distance > REACH:
		return null
	return null if can_shoot(enemy) else enemy


## A shot at `enemy` (in arm's reach) quicker than a grab?
func can_shoot(enemy: Unit) -> bool:
	var weapon := unit.weapon
	if weapon.weapon == null or weapon.is_busy() or weapon.ammo <= 0 or weapon.friend_in_line(enemy.global_position) != null:
		return false
	var distance := Flat.distance(unit.global_position, enemy.global_position)
	var long_gun := weapon.weapon.slot == ItemData.Slot.PRIMARY
	if long_gun:
		return distance >= TOO_CLOSE_LONG and weapon.readiness >= LONG_READY and unit.is_facing(enemy.global_position, OFF_LONG)
	return distance >= TOO_CLOSE_PISTOL and unit.is_facing(enemy.global_position, OFF_PISTOL)


## Someone else armed and still fighting in sight (not the man he holds, not
## held, down or giving up).
func _another_gun() -> bool:
	for contact: Perception.Contact in unit.perception.contacts.values():
		var other := contact.unit
		if not contact.visible or other == unit.holding or not is_instance_valid(other) or other.is_dead:
			continue
		if other.is_threat() and other.weapon.weapon != null and not other.is_held() and not other.is_down() and not other.is_captive():
			return true
	return false


func _holding() -> bool:
	return unit.holding != null and is_instance_valid(unit.holding) and not unit.holding.is_dead \
			and unit.holding.held_by == unit and unit.holding.in_play()


func enter() -> void:
	unit.stop()
	_time = 0.0
	_roll = 0.0
	_spot = Vector3.INF
	_spot_at = -INF
	if _holding():
		return
	_try_grab()


## Reach for the nearest armed man in reach. Also from tick: the action can stay
## current after a hold ends, with the next man already in reach.
func _try_grab() -> void:
	step = Step.NONE
	label = "Grappling"
	if unit.crouching:
		unit.crouching = false
	var enemy := target()
	if enemy == null:
		return
	unit.look_at_point(enemy.global_position)
	var chance := lerpf(GRAB_LOW, GRAB_HIGH, unit.data.takedown()) - GRAB_RESIST * enemy.data.takedown()
	if enemy.is_stunned():
		chance += GRAB_STUNNED
	if randf() < clampf(chance, 0.05, 0.95):
		unit.hold(enemy)
		step = Step.CLINCH
		label = "Tying up his gun"
		unit.call_out([Callouts.Call.GRAPPLE])
		# Those who hear it know where to look.
		for mate in unit.teammates():
			if mate.global_position.distance_to(unit.global_position) < Callouts.EARSHOT:
				mate.perception.report_contact(enemy, enemy.global_position)
	else:
		_next_try = unit.time + RETRY
		unit.nerve.stagger = MISSED_STAGGER
		unit.brain.think_now()


func tick(delta: float) -> void:
	if not _holding():
		if unit.holding:
			# Cuffed by a teammate (CuffHeldAction), or otherwise out of it: let go.
			_let_him_go()
			return
		if unit.time >= _next_try:
			_try_grab()
		return
	var enemy := unit.holding
	if Flat.distance(unit.global_position, enemy.global_position) > BROKEN_AT:
		# Pulled apart (shoved, knocked back): the hold is gone.
		_let_him_go(true)
		return
	_time += delta
	_roll += delta
	Sfx.now_and_then(unit, &"scuffle", 1.2 if step == Step.CLINCH else 2.0)
	match step:
		Step.CLINCH:
			_clinch(enemy, delta)
		Step.PIN:
			_pin(enemy)
		Step.CUFF:
			_cuff(enemy)


## Tying up his gun, and taking him somewhere better to put him down.
func _clinch(enemy: Unit, _delta: float) -> void:
	unit.look_at_point(enemy.global_position)
	if _roll >= 1.0:
		_roll -= 1.0
		if _breaks_free(enemy, 1.0):
			return
	# Where to take him is picked once, as the clinch starts.
	if _spot_at < 0.0:
		_spot_at = unit.time
		_spot = _safer_spot(enemy)
	# A teammate coming in to cuff him: hold still for him.
	var cuffer: Variant = enemy.get_meta(&"cuffer") if enemy.has_meta(&"cuffer") else null
	var helped := cuffer != null and is_instance_valid(cuffer) and Flat.distance((cuffer as Unit).global_position, enemy.global_position) < CUFFER_NEAR
	var there := helped or _spot == Vector3.INF or Flat.distance(unit.global_position, _spot) < 0.35
	if there:
		unit.stop()
		unit.tempo_override = 0.0
	else:
		unit.tempo_override = DRAG_PACE
		unit.go_to(_spot)
	# He comes along, held out in front.
	var toward := Flat.of(enemy.global_position - unit.global_position)
	if toward.length() < 0.05:
		toward = unit.facing()
	enemy.global_position = unit.global_position + toward.normalized() * HELD_AT
	enemy.stop()
	var tied := _time >= lerpf(TIE_UP_LOW, TIE_UP_HIGH, unit.data.takedown())
	if tied and (there or _time >= DRAG_MAX):
		_take_down(enemy)


## Onto the floor, his gun gone.
func _take_down(enemy: Unit) -> void:
	step = Step.PIN
	_time = 0.0
	_roll = 0.0
	unit.stop()
	unit.tempo_override = 0.0
	enemy.weapon.disarm()
	enemy.pinned = true
	enemy.pinned_at = enemy.time
	enemy.model.pose = UnitModel.Pose.HURT
	unit.crouching = true
	label = "Pinning him"
	Sfx.play(enemy, &"body_fall")
	enemy.shout("Get off me!", SpeechLayer.Priority.DANGER, 1.2)


## On the floor: he gives up, keeps fighting, or gets loose.
func _pin(enemy: Unit) -> void:
	unit.stop()
	unit.look_at_point(enemy.global_position)
	enemy.global_position = enemy.global_position.lerp(unit.global_position + Flat.of(enemy.global_position - unit.global_position).normalized() * HELD_AT, 0.2)
	if _roll < 1.0:
		return
	_roll -= 1.0
	if _breaks_free(enemy, ESCAPE_PINNED):
		return
	var give_up := (GIVE_UP + GIVE_UP_RISE * _time * unit.data.takedown()) * lerpf(1.3, 0.5, enemy.data.composure / 100.0)
	if enemy.training:
		give_up = 0.0
	if randf() < give_up:
		enemy.shout("Okay! Okay! I give up!", SpeechLayer.Priority.SUSPECT)
		enemy.set_custody(Unit.Custody.SURRENDERED)
		_start_cuffing(false)
		return
	if _time >= CUFF_ANYWAY:
		# He's got nothing in his hands: arrest him, giving up or not.
		_start_cuffing(true)


func _start_cuffing(resisting: bool) -> void:
	step = Step.CUFF
	_time = 0.0
	_roll = 0.0
	_resisting = resisting
	label = "Cuffing him" + (" (fighting)" if resisting else "")


func _cuff(enemy: Unit) -> void:
	unit.stop()
	unit.look_at_point(enemy.global_position)
	if _resisting:
		if enemy.custody == Unit.Custody.SURRENDERED:
			_resisting = false
		elif _roll >= 1.0:
			_roll -= 1.0
			if _breaks_free(enemy, ESCAPE_PINNED):
				return
	var time := lerpf(CUFF_LOW, CUFF_HIGH, unit.data.grappling / 100.0) * (CUFF_RESISTING if _resisting else 1.0)
	if _time < time:
		return
	enemy.set_custody(Unit.Custody.IN_CUSTODY)
	unit.call_out([Callouts.Call.CUFFED])
	Sfx.play(unit, &"cuffs")
	_let_him_go()


func _breaks_free(enemy: Unit, share: float) -> bool:
	var escape := clampf(ESCAPE_EVEN + ESCAPE_EDGE * (enemy.data.takedown() - unit.data.takedown()), ESCAPE_MIN, ESCAPE_MAX) * share
	if randf() >= escape:
		return false
	_let_him_go(true)
	enemy.shout("Get off me!", SpeechLayer.Priority.DANGER, 1.2)
	unit.nerve.stagger = MISSED_STAGGER
	return true


## Somewhere near to put him down: in cleared ground, out of what the danger
## map says could see them (doors and windows into unchecked rooms, other
## enemies), out of teammates' lines of fire.
## INF: here is as good as anywhere.
func _safer_spot(enemy: Unit) -> Vector3:
	var here := _danger(unit.global_position, enemy)
	var best := Vector3.INF
	var best_score := here - 0.5
	for r in DRAG_RINGS:
		for i in DRAG_DIRECTIONS:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DRAG_DIRECTIONS)
			var point := Nav.floor_at(unit, unit.global_position + way * r)
			if point == Vector3.INF:
				continue
			# Somewhere he can walk to backwards with the man in tow.
			if not unit.perception.has_line_of_sight(unit.global_position + Vector3.UP * 0.5, point + Vector3.UP * 0.5):
				continue
			var value := _danger(point, enemy) - r * 0.25
			if value > best_score:
				best_score = value
				best = point
	return best


## How safe a spot is to fight on the floor (higher is safer).
func _danger(point: Vector3, enemy: Unit) -> float:
	var clearance := ClearanceMap.of(unit)
	var value := 0.0
	var room := unit.room_at(point)
	if room and clearance and clearance.is_clear(room):
		value += 2.0
	elif room:
		value -= 1.5
	# What could see them there (TacticalGrid: doors and windows into unchecked
	# rooms, other enemies, nobody covering them), the man in his hands aside.
	var grid := TacticalGrid.of(unit)
	if grid and grid.is_built():
		value -= MAP_DANGER * maxf(0.0, grid.danger_at(point) - _his_share(grid, enemy, point))
	# Right by an open door into an unchecked room, out of its line or not: whoever
	# comes out of it is on top of them.
	for node in unit.get_tree().get_nodes_in_group(&"doorways"):
		var doorway := node as Doorway
		if Flat.distance(point, doorway.global_position) > DOOR_DANGER or doorway.has_closed_door():
			continue
		for side: Room in [doorway.room_positive, doorway.room_negative]:
			if side and clearance and not clearance.is_clear(side):
				value -= 3.0
				break
	for mate in unit.teammates():
		var aimed := mate.perception.best_target()
		if aimed == null or aimed == enemy:
			continue
		var near := Geometry3D.get_closest_point_to_segment(point, mate.global_position, aimed.global_position)
		if Flat.distance(near, point) < LINE_WIDTH:
			value -= 2.0
	if grid and grid.is_built():
		return value
	for contact: Perception.Contact in unit.perception.contacts.values():
		var other := contact.unit
		if other == enemy or not is_instance_valid(other) or other.is_dead or not other.is_threat():
			continue
		if unit.perception.has_line_of_sight(contact.last_position + Vector3.UP * Unit.EYE_HEIGHT, point + Vector3.UP * 1.0):
			value -= 2.5
	return value


## What the man he's holding adds to the map at `point` (he's a danger in it
## until he's held; a moment after, he may still be).
func _his_share(grid: TacticalGrid, enemy: Unit, point: Vector3) -> float:
	var cell := grid.cell_at(point)
	for source in grid.active:
		if source.key == ["enemy", enemy.get_instance_id()] and cell in source.view:
			return source.weight
	return 0.0


## `interrupted`: the hold ended without cuffs on him, so he resets in cover.
func _let_him_go(interrupted := false) -> void:
	_next_try = unit.time + RETRY
	if interrupted:
		unit.reset_cover_until = unit.time + RESET_COVER
	step = Step.NONE
	_resisting = false
	unit.tempo_override = 0.0
	if unit.crouching:
		unit.crouching = false
	unit.release_hold()
	unit.brain.think_now()


func ties_up() -> bool:
	return _holding()


func exit() -> void:
	if unit.holding:
		# Something else came first (another gun, a hit): still no cuffs on him.
		_let_him_go(unit.holding.custody != Unit.Custody.IN_CUSTODY)
	unit.clear_look()
	label = "Grappling"
