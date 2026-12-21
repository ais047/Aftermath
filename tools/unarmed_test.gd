extends SceneTree
## Men with no gun showing, at the MOUT house under the AI commander.
##   bare: nothing on them. Nobody shoots a man with nothing in his hands; each
##         one gives up (and is cuffed) or runs (and is chased).
##   hidden: a handgun tucked away. Some pull it; then it's a gunfight.
##   godot4 --headless --fixed-fps 60 -s tools/unarmed_test.gd -- [bare|hidden] [runs] [hostiles] [first seed]

const LIMIT := 180.0

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if args.size() > 0 else "bare"
	var runs := int(args[1]) if args.size() > 1 else 2
	var count := int(args[2]) if args.size() > 2 else 3
	var first := int(args[3]) if args.size() > 3 else 1
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.tactics_level = 3
	practice.squad_size = 4
	practice.hostile_count = count
	practice.enemy_level = 0
	practice.matched_gear = false
	var shot_unarmed := 0
	var fates := {}
	var drawn := 0
	var finished := 0
	for run in runs:
		practice.seed_override = first + run
		seed(first + run)
		var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
		var kind = mission.hostile_type.duplicate()
		kind.unarmed = 1.0
		kind.concealed = 1.0 if mode == "hidden" else 0.0
		mission.hostile_type = kind
		root.add_child(mission)
		await mission.started
		# The last run's ending paused the tree.
		paused = false
		mission._finished = false
		var had_gun := {}
		for man in mission.hostiles:
			had_gun[man] = man.hidden_gun != null
			man.damaged.connect(func(_amount, source) -> void:
				if source and source.team == 0 and not man.is_armed() and man.hidden_gun == null and not had_gun[man]:
					shot_unarmed += 1)
		var clock := 0.0
		while clock < LIMIT and not mission._finished:
			await physics_frame
			clock += 1.0 / 60.0
		finished += int(mission._finished)
		for man in mission.hostiles:
			if man.in_play() and man.custody == 0:
				var known: int = mission.operators.filter(func(o): return o.perception.contacts.has(man)).size()
				var seeing: int = mission.operators.filter(func(o): return o.perception.contacts.has(man) and o.perception.contacts[man].visible).size()
				print("  STILL FREE %s: %s, plan %s (%s), sees %d of them, raided %s, known to %d operators, seen by %d, in %s, nearest op %.1f m (%s)" % [man.data.callsign, man.activity(),
					man.brain.mind.plan, man.brain.mind.reason, man.brain.mind._enemies_in_sight(), man.raided, known, seeing, man.room_at().name if man.room_at() else "-",
					mission.operators.map(func(o): return o.global_position.distance_to(man.global_position)).min(),
					mission.operators.map(func(o): return o.activity())])
		for man in mission.hostiles:
			var fate: String = "dead" if man.is_dead else ["free", "gave up", "fleeing", "fighting", "cuffed", "escaped"][man.custody]
			if had_gun[man] and man.is_armed():
				drawn += 1
				fate += " (pulled his gun)"
			fates[fate] = fates.get(fate, 0) + 1
		print("UNARMED %s seed %d: %s at %.0f s, operators lost %d" % [mode, first + run, "finished" if mission._finished else "unfinished",
			clock, mission.operators.filter(func(o): return o.is_dead).size()])
		mission.queue_free()
		await process_frame
	print("UNARMED %s: %d runs, %d finished, how they ended %s, guns pulled %d, unarmed men shot by operators %d" % [mode, runs, finished, fates, drawn, shot_unarmed])
	_expect(shot_unarmed == 0, "nobody shoots a man with nothing in his hands")
	if mode == "bare":
		_expect(not fates.has("free") and not fates.has("fighting"), "every one is dealt with: cuffed, gave up or got away")
	elif runs >= 3:
		_expect(drawn > 0, "some pull the gun they had hidden")
	print("UNARMED TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
