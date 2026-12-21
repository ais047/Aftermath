extends SceneTree
## Cohesion and the drilled pace (Unit.cohesion_pace): the MOUT squad at each
## Tactics level, how fast they move and how long the AI takes to clear the
## house. Elite (fit, sharp, and they know each other) clears at about 1.25x;
## High and below at the usual pace. Strangers get none of it.
##   godot4 --headless --fixed-fps 60 -s tools/cohesion_test.gd -- [level 0-4] [hostiles] [seed]

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var level := int(args[0]) if args.size() > 0 else 4
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.tactics_level = level
	practice.seed_override = int(args[2]) if args.size() > 2 else 21
	practice.squad_size = 4
	practice.hostile_count = int(args[1]) if args.size() > 1 else 1
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	var paces: Array = mission.operators.map(func(u): return snappedf(u.cohesion_pace(), 0.01))
	var cohesion: Array = mission.operators.map(func(u): return snappedf(u.cohesion(), 0.01))
	var clock := 0.0
	while clock < 300.0 and not mission._finished:
		await physics_frame
		clock += 1.0 / 60.0
	print("COHESION level %s: pace %s, cohesion %s, cleared %s in %.1f s" % [practice.TACTICS_LEVELS[level].name, paces, cohesion, mission._finished, clock])
	if level == practice.TACTICS_LEVELS.size() - 1:
		_expect(paces.all(func(p): return p >= 1.2), "an elite squad that knows each other moves faster")
		# Strangers: the same people, never worked together.
		for u in mission.operators:
			u.data.worked_with.clear()
		_expect(mission.operators.all(func(u): return is_equal_approx(u.cohesion_pace(), 1.0)), "strangers don't")
	else:
		_expect(paces.all(func(p): return is_equal_approx(p, 1.0)), "below Elite, the usual pace")
	_expect(mission._finished, "they clear the house")
	print("COHESION TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		print("WRONG: " + what)
		_failed = true
