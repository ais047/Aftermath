extends SceneTree
## Flashbangs (Flashbang, FlashReactAction): a man standing on one is flashed,
## and one just round a corner from it still gets the bang. Someone who sees one
## come in may know it and turn away in time: often if he's sharp, quick and
## steady, seldom if he's green and slow, never once he's broken, and not at
## all if he's looking the other way and too far off to hear it land. Turning
## away saves him most of it.
##
##   godot4 --headless --fixed-fps 60 -s tools/flash_react_test.gd

const TRIALS := 60

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7)
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	for coordinator_team in mission.coordinator.teams.duplicate():
		mission.coordinator.ungroup(coordinator_team.members.duplicate())
	var thrower = mission.operators[0]
	var watcher = mission.hostiles[0]
	for unit in mission.operators.slice(1) + mission.hostiles.slice(1):
		unit.set_dormant(true)
	# Frozen where they're put: only the flash and the timers it starts run.
	for unit in [thrower, watcher]:
		unit.process_mode = Node.PROCESS_MODE_DISABLED
	var land := _open_spot(mission, thrower.global_position)
	_expect(land != Vector3.INF, "open ground to throw onto")
	if land == Vector3.INF:
		_finish()
		return
	var from: Vector3 = land + Vector3.BACK * 4.0
	var via: Vector3 = land + Vector3.BACK * 2.0
	thrower.global_position = from
	_turn(thrower, land)

	# Standing on it, not warned: flashed outright.
	var stun := await _bang(mission, thrower, watcher, via, land, land + Vector3.RIGHT * 0.3, land + Vector3.RIGHT * 4.0, {tactics = 50, reflexes = 50}, 1)
	print("standing on it: stunned %.2f s" % stun[0])
	_expect(stun[0] > 1.0, "a man standing on it is flashed")

	var sharp := await _bang(mission, thrower, watcher, via, land, land + Vector3.RIGHT * 4.0, land, {tactics = 95, reflexes = 95}, TRIALS)
	var green := await _bang(mission, thrower, watcher, via, land, land + Vector3.RIGHT * 4.0, land, {tactics = 10, reflexes = 10}, TRIALS)
	var broken := await _bang(mission, thrower, watcher, via, land, land + Vector3.RIGHT * 4.0, land, {tactics = 95, reflexes = 95, broken = true}, TRIALS)
	var away := await _bang(mission, thrower, watcher, via, land, land + Vector3.RIGHT * 5.0, land + Vector3.RIGHT * 10.0, {tactics = 95, reflexes = 95}, TRIALS)
	for row in [["sharp and quick", sharp], ["green and slow", green], ["broken", broken], ["looking away, 5 m off", away]]:
		print("%-22s reacted %3d%%, stunned %.2f s on average" % [row[0], roundi(row[1][1] * 100.0), row[1][0]])
	_expect(sharp[1] > 0.6, "a sharp, quick man mostly knows it and turns away")
	_expect(green[1] < sharp[1] * 0.4, "a green, slow one seldom does")
	_expect(broken[1] == 0.0, "a broken man never does")
	_expect(away[1] == 0.0, "nor does one looking the other way out of earshot")
	_expect(sharp[0] < green[0] * 0.7, "turning away saves him most of it")
	_finish()


## Throws `trials` flashbangs from `thrower` through `via` onto `land`, with the
## watcher at `at` looking at `look`. Returns [average stun (s), share who reacted].
func _bang(mission: Node, thrower: Node3D, watcher: Node3D, via: Vector3, land: Vector3, at: Vector3, look: Vector3, stats: Dictionary, trials: int) -> Array:
	var stunned := 0.0
	var reacted := 0
	for i in trials:
		watcher.global_position = at
		_turn(watcher, look)
		watcher.data.tactics = stats.tactics
		watcher.data.reflexes = stats.reflexes
		watcher.data.composure = 50
		watcher.raided = true
		# Nerve.Stage: BROKEN or STEADY.
		watcher.nerve.stage = 3 if stats.get("broken", false) else 0
		watcher.stunned_until = -1000.0
		watcher.braced_until = -1000.0
		watcher.flash_due = -1000.0
		var bang = load("res://scripts/fx/flashbang.gd").throw(thrower, via, land, null)
		await bang.exploded
		stunned += maxf(watcher.stunned_until - watcher.time, 0.0)
		reacted += int(watcher.flash_due > -1000.0)
		await physics_frame
	return [stunned / trials, float(reacted) / trials]


func _turn(unit: Node3D, toward: Vector3) -> void:
	var way: Vector3 = toward - unit.global_position
	way.y = 0.0
	if way.length_squared() > 0.0001:
		unit.get("visual").global_basis = Basis.looking_at(way.normalized(), Vector3.UP)


## A spot with clear floor and nothing in the way for several metres around.
func _open_spot(mission: Node, near: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = mission.get_world_3d().direct_space_state
	for ring in range(0, 30):
		for k in 12:
			var spot := near + Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 12.0) * ring
			var clear := true
			for way: Vector3 in [Vector3.BACK * 4.0, Vector3.RIGHT * 10.0, Vector3.RIGHT * 4.0 + Vector3.BACK * 2.0]:
				var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.2, spot + way + Vector3.UP * 1.2, 1)
				if not space.intersect_ray(ray).is_empty():
					clear = false
			if clear:
				return spot
	return Vector3.INF


func _finish() -> void:
	print("FLASH REACT TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok   " if ok else "WRONG", what])
	if not ok:
		_failed = true
