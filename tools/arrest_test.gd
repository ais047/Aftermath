extends SceneTree
## Nobody left on his knees: over MOUT runs under the AI commander, every man
## who gives up should be cuffed soon after, not left while the team clears on.
## Prints, for each surrender, how long it took to cuff him and how much of that
## an armed enemy was in sight of any operator (when waiting is right).
##   godot4 --headless --fixed-fps 60 -s tools/arrest_test.gd -- [runs] [hostiles] [level 0-4] [first seed]

const LIMIT := 200.0
## Seconds he may wait with nobody fighting before it counts as left.
const QUIET_WAIT := 25.0

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := int(args[0]) if args.size() > 0 else 3
	var hostiles := int(args[1]) if args.size() > 1 else 5
	var level := int(args[2]) if args.size() > 2 else 3
	var first := int(args[3]) if args.size() > 3 else 1
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.tactics_level = level
	practice.squad_size = 4
	practice.hostile_count = hostiles
	practice.enemy_level = 0
	var surrenders := 0
	var left := 0
	for run in runs:
		practice.seed_override = first + run
		seed(first + run)
		var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
		root.add_child(mission)
		await mission.started
		# The last run's ending paused the tree.
		paused = false
		var since := {}  # hostile -> when he gave up
		var quiet := {}  # hostile -> seconds waiting with no armed enemy in sight
		var clock := 0.0
		while clock < LIMIT and not mission._finished:
			await physics_frame
			clock += 1.0 / 60.0
			var fighting: bool = mission.operators.any(func(o): return not o.is_dead and o.perception.has_visible_enemy())
			for man in mission.hostiles:
				if man.is_dead:
					since.erase(man)
					continue
				if man.custody == 1:
					if not since.has(man):
						since[man] = clock
						quiet[man] = 0.0
					if not fighting:
						quiet[man] += 1.0 / 60.0
				elif since.has(man):
					print("  ARREST seed %d: %s %s after %.1f s (%.1f s of it quiet)" % [first + run, man.data.callsign,
						"cuffed" if man.custody == 4 else "custody %d" % man.custody, clock - since[man], quiet[man]])
					surrenders += 1
					if quiet[man] > QUIET_WAIT:
						left += 1
					since.erase(man)
		for man in since:
			print("  ARREST seed %d: %s NEVER cuffed: on his knees %.1f s (%.1f s quiet); run %s at %.0f s" % [first + run, man.data.callsign,
				clock - since[man], quiet[man], "finished" if mission._finished else "unfinished", clock])
			surrenders += 1
			left += 1
		mission.queue_free()
		await process_frame
	print("ARREST %d runs: %d gave up, %d left waiting over %.0f quiet seconds" % [runs, surrenders, left, QUIET_WAIT])
	_expect(left == 0, "nobody who gives up is left unsecured while it's quiet")
	print("ARREST TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
