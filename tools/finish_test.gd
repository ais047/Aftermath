extends SceneTree
## A man down on the floor who is still in the fight, his gun by him. With
## nothing pressing, a trained operator doesn't shoot: he walks up, kicks the gun
## away and cuffs him. Under fire (shit's hitting the fan) he shoots. An untrained
## one shoots either way, aimed shots at the head when calm, so it's over in a
## few rounds.
##   godot4 --headless --fixed-fps 60 -s tools/finish_test.gd

const TRIALS := 3
## Frames to put him out before giving up on a trial.
const LIMIT := 1200

var _failed := false
var _mission


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(3)
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	gs.contracts_completed = 1
	gs.tier = 1
	gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
	while gs.roster.size() < 4:
		gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
	_mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	_mission.practice_hostiles = Vector2i(7, 7)
	root.add_child(_mission)
	await _mission.started
	paused = false
	var shooter = _mission.operators[0]
	for op in _mission.operators.slice(1):
		op.set_dormant(true)
	# A fresh role player for each go (story-safe units can't be shot in the head);
	# one more is the unseen shooter for the "under fire" goes.
	var targets: Array = _mission.hostiles.duplicate()
	var source = targets.pop_back()
	for hostile in _mission.hostiles:
		hostile.set_dormant(true)
	var trials := mini(TRIALS, targets.size() / 2)
	print("%d hostiles: %d goes each" % [_mission.hostiles.size(), trials])
	for i in 10:
		await physics_frame
	shooter.data.aim = 70
	shooter.data.composure = 60
	shooter.data.tactics = 70
	shooter.min_health = 1.0
	# First a dead one near him (before the mission can end): he walks over and
	# checks the body.
	shooter.data.tactics = 70
	var body = targets.pop_front()
	for i in 600:
		if not shooter.is_under_fire():
			break
		await physics_frame
	var map = shooter.get_world_3d().navigation_map
	var place: Vector3 = shooter.global_position
	for i in 16:
		var point: Vector3 = NavigationServer3D.map_get_closest_point(map, shooter.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * 4.0)
		if Flat.distance(point, shooter.global_position) > 2.5 and shooter.perception.has_line_of_sight(shooter.eye_position(), point + Vector3.UP * 0.25):
			place = point
			break
	body.set_dormant(false)
	body.global_position = place
	body.die(null)
	var checked_after := -1.0
	for i in 900:
		await physics_frame
		if body.dead_checked:
			checked_after = i / 60.0
			break
	print("dead check after %.1f s" % checked_after)
	_expect(checked_after > 0.0, "a dead man nearby gets a dead check")
	var calm := []
	var pressed := []
	var green := []
	for trial in trials * 3:
		var kind := trial % 3
		shooter.data.tactics = 30 if kind == 2 else 70
		var target = targets[trial] if trial < targets.size() else null
		if target == null:
			break
		var result: Array = await _put_out(shooter, target, source, kind == 1)
		[calm, pressed, green][kind].append(result)
	var avg := func(list: Array, i: int) -> float:
		var done := list.filter(func(r): return r[2])
		return done.reduce(func(sum, r): return sum + r[i], 0.0) / maxf(1, done.size())
	print("calm, trained: %s (rounds, seconds, killed, secured)" % [calm])
	print("under fire: %s" % [pressed])
	print("calm, untrained: %s" % [green])
	_expect(trials >= 2 and not green.is_empty(), "enough hostiles to test with")
	_expect(calm.all(func(r): return r[3] and r[0] == 0), "calm and trained: secured, not a round fired")
	_expect(pressed.all(func(r): return r[2]), "under fire: he's shot")
	# Recoil walks a poor shot's rounds up off a man on the floor: a few more.
	_expect(green.all(func(r): return r[2]) and avg.call(green, 0) <= 8.0, "untrained: shot, in a few rounds")
	print("FINISH TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


## Lays him down 3.5-6 m from the shooter where he can see him, still fighting, and counts rounds and
## seconds until he's dealt with: [rounds, seconds, killed, secured (disarmed and cuffed)].
func _put_out(shooter, target, source, under_fire: bool) -> Array:
	var map = shooter.get_world_3d().navigation_map
	# Settled again after the last go.
	for i in 1200:
		if not shooter.is_under_fire() and shooter.nerve.stage == 0:
			break
		await physics_frame
	var spot: Vector3 = shooter.global_position
	for i in 16:
		var point: Vector3 = NavigationServer3D.map_get_closest_point(map, shooter.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * 5.0)
		var away: float = Vector2(point.x - shooter.global_position.x, point.z - shooter.global_position.z).length()
		if away > 3.5 and away < 6.0 and shooter.perception.has_line_of_sight(shooter.eye_position(), point + Vector3.UP * 0.25):
			spot = point
			break
	target.set_dormant(false)
	target.global_position = spot
	target.training = true
	target.custody = 0
	target.health = 100.0
	target.loadout.armor = null
	target.wounds = target.wounds.get_script().new()
	target.wounds.down = 60.0
	target.wounds.freaked = true
	target.model.pose = 5
	shooter.perception.contacts.clear()
	shooter.perception.report_contact(target, target.global_position)
	var rounds := [0]
	var count := func(_w) -> void: rounds[0] += 1
	shooter.weapon.fired.connect(count)
	shooter.weapon.ammo = 99
	var frames := 0
	for i in LIMIT:
		await physics_frame
		frames = i
		if under_fire and i % 20 == 0:
			shooter.notice_shot(source)
		if target.is_dead or target.custody == 4:
			break
	shooter.weapon.fired.disconnect(count)
	var out: bool = target.is_dead
	var secured: bool = target.custody == 4 and target.weapon.weapon == null
	if not out and not secured:
		target.set_dormant(true)
	# Let him put his gun back up before the next go.
	for i in 30:
		await physics_frame
	return [rounds[0], snappedf(frames / 60.0, 0.1), out, secured]


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
