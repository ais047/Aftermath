extends SceneTree
## Hands on in a gunfight: a good grappler right on top of an armed guard ties him
## up, the guard can't shoot while held, and gives up if nobody shoots him first.
## On the floor he's disarmed, so nobody shoots him: he's cuffed, giving up or
## not. A hold that breaks without cuffs sends the grappler to cover.
## A trained teammate close by doesn't shoot: he comes in and cuffs the man
## while he's held (CuffHeldAction), and the grappler lets go.
##   godot4 --headless --fixed-fps 60 -s tools/grapple_test.gd

const TRIALS := 6

var _failed := false
var _mission
var _ops: Array = []
## The guard from the first part: cuffed or worse by now.
var _first = null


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

	# A teammate close by cuffs him in the hold.
	var assist := await _assist(grappler)
	print("assisted: cuffed %s, by the teammate %s, %.1f s after the grab, grappler let go %s" % assist)
	_expect(assist[0] and assist[1], "a trained teammate close by cuffs the held man")
	_expect(assist[3], "the grappler lets go once he's cuffed")

	# On the floor and disarmed, he's arrested, not shot.
	var arrest := await _arrest(grappler)
	print("arrests: shooter fired %d, grappler fired %d; %d of %d taken down ended in cuffs, %d cuffed still fighting" % [arrest[0], arrest[1], arrest[2], arrest[3], arrest[4]])
	_expect(arrest[0] == 0 and arrest[1] == 0, "nobody shoots a disarmed man on the floor")
	_expect(arrest[3] > 0 and arrest[2] * 2 >= arrest[3], "most holds on the floor end in cuffs")
	_expect(arrest[4] > 0, "one who won't give up is cuffed anyway")

	# A hold that ends without cuffs: reset to cover.
	var reset := await _reset(grappler)
	print("got loose: %s, grappler reset to cover: %s" % reset)
	_expect(reset[0] and reset[1], "when the hold breaks, the grappler resets to cover from the armed man")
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


## A fresh guard in the grappler's hold, a trained teammate 3 m off: he cuffs
## him in the hold. [cuffed, by the teammate, seconds from the grab, grappler let go].
func _assist(grappler) -> Array:
	var mate = _ops[2]
	mate.data.position = 0
	mate.loadout.utility = mate.loadout.utility.filter(func(item) -> bool: return item.id != &"medkit")
	_stats(mate, 60, 70, 40)
	var guard = null
	for hostile in _mission.hostiles:
		if not hostile.is_dead and hostile != _first:
			guard = hostile
	guard.set_dormant(false)
	guard.min_health = 1.0
	guard.weapon.setup(load("res://resources/items/smg.tres"), null)
	_stats(guard, 60, 30, 5)
	guard.data.composure = 100
	for attempt in 3:
		await _clinch(grappler, guard)
		if guard.is_held():
			break
	if not guard.is_held():
		return [false, false, 0.0, false]
	var axis: Vector3 = Vector3(guard.global_position.x - grappler.global_position.x, 0.0, guard.global_position.z - grappler.global_position.z).normalized()
	mate.global_position = NavigationServer3D.map_get_closest_point(mate.get_world_3d().navigation_map, guard.global_position + axis.cross(Vector3.UP) * 3.0)
	mate.perception.report_contact(guard, guard.global_position)
	var start: float = guard.time
	var by_mate := false
	for i in 600:
		await physics_frame
		if mate.brain.current_label() in ["Cuffing him", "Cuff him"]:
			by_mate = true
		if guard.custody == 4 or not guard.is_held() and guard.custody != 4:
			break
	var took: float = guard.time - start
	for i in 10:
		await physics_frame
	var result := [guard.custody == 4, by_mate, took, grappler.holding == null]
	mate.global_position = grappler.global_position + Vector3(20.0, 0.0, 20.0)
	return result


## A fresh, steady guard (slow to give up) held by the grappler, a shooter 3 m
## off to the side, each of TRIALS holds: [rounds the shooter fired, rounds the
## grappler fired, holds ending in cuffs, holds that got to the floor, holds
## where he was cuffed still fighting].
func _arrest(grappler) -> Array:
	var shooter = _ops[1]
	# A rifleman: a medic would go and see to someone.
	shooter.data.position = 0
	shooter.loadout.utility = shooter.loadout.utility.filter(func(item) -> bool: return item.id != &"medkit")
	_stats(shooter, 30, 80, 30)
	var result := [0, 0, 0, 0, 0]
	var guard = _fresh_guard()
	var count_shooter := func(_w) -> void: result[0] += 1
	var count_grappler := func(_w) -> void: result[1] += 1
	for trial in TRIALS:
		# Cuffing the last guard in play ends the mission, and its result pauses the game.
		paused = false
		_reset_guard(guard)
		grappler.health = 100.0
		# The grab is a roll: a few goes at it.
		for attempt in 3:
			await _clinch(grappler, guard)
			if guard.is_held():
				break
		if not guard.is_held():
			print("  trial %d: no grab" % trial)
			continue
		for i in 360:
			if guard.pinned or not guard.is_held():
				break
			await physics_frame
		if not guard.pinned:
			print("  trial %d: not taken down" % trial)
			grappler.release_hold()
			continue
		result[3] += 1
		# Off to the side of the two of them, facing him. Someone else is on
		# the cuffs (CuffHeldAction takes one cuffer a man), so this one only
		# watches: he's unarmed now, so nobody shoots.
		var axis: Vector3 = Vector3(guard.global_position.x - grappler.global_position.x, 0.0, guard.global_position.z - grappler.global_position.z).normalized()
		guard.set_meta(&"cuffer", _ops[3])
		shooter.global_position = NavigationServer3D.map_get_closest_point(shooter.get_world_3d().navigation_map, guard.global_position + axis.cross(Vector3.UP) * 3.0)
		shooter.visual.rotation.y = atan2(-(guard.global_position.x - shooter.global_position.x), -(guard.global_position.z - shooter.global_position.z))
		shooter.perception.report_contact(guard, guard.global_position)
		shooter.weapon.fired.connect(count_shooter)
		grappler.weapon.fired.connect(count_grappler)
		var fighting := false
		for i in 600:
			await physics_frame
			if grappler.brain.current_label() == "Cuffing him (fighting)":
				fighting = true
			if not guard.is_held() or guard.custody == 4:
				break
		shooter.weapon.fired.disconnect(count_shooter)
		grappler.weapon.fired.disconnect(count_grappler)
		guard.remove_meta(&"cuffer")
		if guard.custody == 4:
			result[2] += 1
			result[4] += 1 if fighting else 0
		grappler.release_hold()
	shooter.global_position = grappler.global_position + Vector3(20.0, 0.0, 20.0)
	return result


## A guard who gets loose from the clinch (the hold broken as if he'd won the
## roll), his gun still on him: the grappler resets to cover from him.
## [got loose, reset to cover].
func _reset(grappler) -> Array:
	paused = false
	var guard = _fresh_guard()
	_reset_guard(guard)
	for attempt in 3:
		await _clinch(grappler, guard)
		if guard.is_held():
			break
	if not guard.is_held() or guard.pinned:
		return [false, false]
	guard.weapon.ammo = 0
	# He wins the struggle: the grapple ends the way _breaks_free ends it.
	grappler.brain.current._let_him_go(true)
	var loose: bool = not guard.is_held() and guard.is_armed()
	var reset := false
	var labels := []
	for i in 120:
		await physics_frame
		if grappler.brain.current_label() == "Reset to cover":
			reset = true
			break
		if not labels.has(grappler.brain.current_label()):
			labels.append(grappler.brain.current_label())
	if not reset:
		print("  after he got loose: %s; guard %s, armed %s" % [labels, guard.brain.current_label(), guard.is_armed()])
	return [loose, reset]


func _fresh_guard():
	for hostile in _mission.hostiles:
		if not hostile.is_dead and hostile != _first:
			hostile.min_health = 1.0
			hostile.set_dormant(false)
			return hostile
	return null


## Back in play, unhurt, armed, steady and a poor grappler.
func _reset_guard(guard) -> void:
	guard.set_custody(0)
	guard.custody = 0
	if not guard.is_in_group(&"units"):
		guard.add_to_group(&"units")
	guard.collision_layer = 4
	guard.model.pose = 0
	guard.health = 100.0
	guard.wounds = guard.wounds.get_script().new()
	_stats(guard, 60, 30, 5)
	guard.data.composure = 100
	guard.weapon.setup(load("res://resources/items/smg.tres"), null)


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
