extends SceneTree
## Hands on in a gunfight: a good grappler right on top of an armed guard ties him
## up, the guard can't shoot while held, and gives up if nobody shoots him first.
## Pinned and still fighting, he can be shot: a careful shooter gives him a moment
## to give up and hits the man on top of him less often than a sloppy one.
##   godot4 --headless --fixed-fps 60 -s tools/grapple_test.gd

const TRIALS := 6

var _failed := false
var _mission
var _ops: Array = []
## The guard from the first part: cuffed or worse by now.
var _first = null
## Seconds from the takedown to a shooter's first shot, per trial.
var _first_shot: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(5)
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	gs.contracts_completed = 1
	gs.tier = 1
	gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
	while gs.roster.size() < 4:
		gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
	_mission = load("res://scenes/mission/maps/gang_bar.tscn").instantiate()
	root.add_child(_mission)
	await _mission.started
	paused = false
	_ops = _mission.operators
	var guard = null
	for hostile in _mission.hostiles:
		if guard == null and hostile.hostile_role == 0:
			guard = hostile
		else:
			hostile.set_dormant(true)
	for i in 10:
		await physics_frame
	_first = guard
	var grappler = _ops[0]
	# A long gun: with a pistol he'd shoot rather than grab (GrappleAction.can_shoot).
	grappler.loadout.primary = load("res://resources/items/smg.tres")
	grappler.weapon.setup(grappler.loadout.primary, grappler.loadout.secondary)
	# Story-safe: hits are counted, nobody dies of them.
	grappler.min_health = 1.0
	_stats(grappler, 90, 80, 60)
	_stats(guard, 60, 30, 20)
	guard.loadout.armor = null

	# The grab, and the hold.
	# The grab is a roll: a few goes at it.
	for attempt in 3:
		await _clinch(grappler, guard)
		if guard.is_held():
			break
	print("grab: holding %s, guard held %s, doing %s / %s" % [grappler.holding == guard, guard.is_held(), grappler.brain.current_label(), guard.brain.current_label()])
	_expect(grappler.holding == guard and guard.is_held(), "a good grappler on top of him grabs him")
	var shots := [0]
	guard.weapon.fired.connect(func(_w) -> void: shots[0] += 1)
	var pinned := false
	var disarmed := false
	var ended := ""
	for i in 900:
		await physics_frame
		if guard.pinned:
			pinned = true
			disarmed = guard.weapon.weapon == null
		if guard.custody == 4:
			ended = "cuffed"
			break
		if guard.is_dead:
			ended = "shot"
			break
		if not guard.is_held():
			ended = "broke free"
			break
	print("held: guard fired %d, taken down %s, disarmed %s, then %s" % [shots[0], pinned, disarmed, ended])
	_expect(shots[0] == 0, "held, he can't shoot")
	_expect(pinned and disarmed or ended == "broke free", "his gun is tied up and he goes down disarmed")
	_expect(ended != "", "it ends: cuffed, shot or loose")

	# A fight in a doorway into an unchecked room is taken out of it.
	var drag: GDScript = load("res://scripts/ai/actions/grapple_action.gd")
	var clearance = get_first_node_in_group("clearance_map")
	var funnel = null
	for doorway in get_nodes_in_group("doorways"):
		if doorway.has_closed_door():
			continue
		for side in [doorway.room_positive, doorway.room_negative]:
			if side and not clearance.is_clear(side):
				funnel = doorway
	if funnel:
		grappler.global_position = funnel.global_position
		var action = drag.new(grappler)
		var spot: Vector3 = action._safer_spot(guard)
		var away := 0.0 if spot == Vector3.INF else Vector2(spot.x - funnel.global_position.x, spot.z - funnel.global_position.z).length()
		print("in a doorway into an unchecked room: drags him %.1f m from it" % away)
		_expect(away >= 1.5, "he takes the fight out of the doorway")

	# Shooting a man in a clinch: careful and sloppy.
	var careful := await _shoot(grappler, 90, 80)
	var careful_first: Array = _first_shot.duplicate()
	_first_shot.clear()
	var sloppy := await _shoot(grappler, 25, 35)
	var sloppy_first: Array = _first_shot.duplicate()
	print("first shot after the takedown: careful %s, sloppy %s" % [careful_first.map(func(x): return snappedf(x, 0.1)), sloppy_first.map(func(x): return snappedf(x, 0.1))])
	_expect(careful_first.all(func(x): return x >= 1.9), "the trained give a pinned man a moment to give up")
	print("careful shooter: %d shots, %d into the grappler; sloppy: %d shots, %d into the grappler" % [careful[0], careful[1], sloppy[0], sloppy[1]])
	_expect(careful[1] <= sloppy[1], "the careful shooter hits his teammate no more than the sloppy one")
	_expect(careful[0] > 0 and sloppy[0] > 0, "both take shots")
	_end()


## Puts the guard right in front of the grappler, facing him, and waits for the grab.
func _clinch(grappler, guard) -> void:
	for op in _ops:
		if op != grappler:
			op.global_position = grappler.global_position + Vector3(20.0, 0.0, 20.0)
	guard.custody = 0
	guard.held_by = null
	grappler.holding = null
	var ahead: Vector3 = grappler.facing()
	guard.global_position = grappler.global_position + ahead * 0.75
	# Slow to react and caught with an empty gun, so the grab comes first; it's the grab and what follows that's
	# being tested, not who's quicker.
	guard.data.reflexes = 0
	guard.weapon.ammo = 0
	guard.perception.contacts.clear()
	grappler.wounds = grappler.wounds.get_script().new()
	grappler.stunned_until = -1000.0
	grappler.nerve.stagger = 0.0
	grappler.brain.think_now()
	for i in 400:
		await physics_frame
		if grappler.holding == guard:
			return


## A fresh guard held by the grappler, a shooter of this Aim and Tactics 3.5 m off
## to the side: [shots at the guard, rounds into the grappler] over TRIALS holds.
func _shoot(grappler, aim: int, tactics: int) -> Array:
	var shooter = _ops[1]
	# A rifleman: a medic would go and see to someone.
	shooter.data.position = 0
	shooter.loadout.utility = shooter.loadout.utility.filter(func(item) -> bool: return item.id != &"medkit")
	_stats(shooter, 30, tactics, 30)
	shooter.data.aim = aim
	var shots := 0
	var into := 0
	var guard = null
	for hostile in _mission.hostiles:
		if not hostile.is_dead and hostile != _first:
			guard = hostile
	# Can't be killed: the shooter keeps shooting for the whole trial.
	guard.min_health = 1.0
	guard.set_dormant(false)
	for trial in TRIALS:
		guard.set_custody(0)
		guard.custody = 0
		# Cuffed last time: back in play.
		if not guard.is_in_group(&"units"):
			guard.add_to_group(&"units")
		guard.collision_layer = 4
		guard.model.pose = 0
		guard.health = 100.0
		guard.wounds = guard.wounds.get_script().new()
		_stats(guard, 60, 30, 5)
		# Steady: slow to give up, so there's a shot to take.
		guard.data.composure = 100
		# Armed again for each go: the last one took his gun.
		guard.weapon.setup(load("res://resources/items/smg.tres"), null)
		grappler.health = 100.0
		# The grab is a roll: a few goes at it.
		for attempt in 3:
			await _clinch(grappler, guard)
			if guard.is_held():
				break
		if not guard.is_held():
			print("  trial %d: no grab" % trial)
			continue
		# Down on the floor first: that's where the shot is taken.
		for i in 360:
			if guard.pinned or not guard.is_held():
				break
			await physics_frame
		if not guard.pinned:
			print("  trial %d: not taken down" % trial)
			grappler.release_hold()
			continue
		# Off to the side of the two of them, facing him.
		var axis: Vector3 = Vector3(guard.global_position.x - grappler.global_position.x, 0.0, guard.global_position.z - grappler.global_position.z).normalized()
		var spot: Vector3 = guard.global_position + axis.cross(Vector3.UP) * 3.0
		shooter.global_position = NavigationServer3D.map_get_closest_point(shooter.get_world_3d().navigation_map, spot)
		shooter.visual.rotation.y = atan2(-(guard.global_position.x - shooter.global_position.x), -(guard.global_position.z - shooter.global_position.z))
		shooter.perception.report_contact(guard, guard.global_position)
		var pinned_at: float = guard.pinned_at
		var first := [-1.0]
		var fired := [0]
		var hit := [0]
		var on_fire := func(_w) -> void:
			fired[0] += 1
			if first[0] < 0.0:
				first[0] = guard.time - pinned_at
		var on_hit := func(_amount, source) -> void:
			if source == shooter:
				hit[0] += 1
		shooter.weapon.fired.connect(on_fire)
		grappler.damaged.connect(on_hit)
		for i in 300:
			await physics_frame
			if not guard.is_held() or grappler.is_dead or guard.custody != 0:
				break
		if first[0] >= 0.0:
			_first_shot.append(first[0])
		shooter.weapon.fired.disconnect(on_fire)
		grappler.damaged.disconnect(on_hit)
		shots += fired[0]
		into += hit[0]
		grappler.release_hold()
		if grappler.is_dead:
			break
	return [shots, into]


func _stats(unit, grappling: int, tactics: int, strength: int) -> void:
	unit.data.grappling = grappling
	unit.data.tactics = tactics
	unit.data.strength = strength


func _end() -> void:
	print("GRAPPLE TEST ", "FAILED" if _failed else "OK")
	paused = false
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
