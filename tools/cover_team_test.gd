extends SceneTree
## Covering the team. Over MOUT runs under the AI commander, at Elite and at Low
## Tactics, counts:
## - hands on in unchecked space: cuffing a man who could have walked (not
##   down) in a room less than UNCHECKED checked (trained men call him out);
## - open angles while cuffing: of the time someone is cuffing, how much there's
##   an angle in an operator's view (unseen floor, a door to an unchecked room)
##   that nobody's gun is on;
## - "Covering": how often idle men took up a post to cover the team.
## Then a staged call-out: two operators in the hall, one man who has given up in
## Room B (reached only through Room A, neither checked). Trained men call him
## out and cuff him without setting foot in a room less than UNCHECKED checked.
##   godot4 --headless --fixed-fps 60 -s tools/cover_team_test.gd -- [runs per level] [hostiles] [first seed] [trace]

const LIMIT := 200.0
## A room less checked than this is unchecked for going hands-on.
const UNCHECKED := 0.75
const LEVELS := [4, 1]

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := int(args[0]) if args.size() > 0 else 3
	var hostiles := int(args[1]) if args.size() > 1 else 5
	var first := int(args[2]) if args.size() > 2 else 1
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.squad_size = 4
	practice.hostile_count = hostiles
	practice.enemy_level = 0
	var result := {}
	for level in LEVELS:
		practice.tactics_level = level
		var stats := {cuffs = 0, unchecked = 0, cuffing = 0.0, open = 0.0, posts = 0, calls = 0}
		for run in runs:
			practice.seed_override = first + run
			seed(first + run)
			var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
			root.add_child(mission)
			await mission.started
			paused = false
			var clearance = mission.clearance
			var cuffing_now := {}
			var was := {}
			var clock := 0.0
			while clock < LIMIT and not mission._finished:
				await physics_frame
				clock += 1.0 / 60.0
				var alive: Array = mission.operators.filter(func(o): return not o.is_dead)
				var someone_cuffing := false
				for op in alive:
					var doing: String = op.brain.current_label()
					if doing == "Covering" and was.get(op, "") != "Covering":
						stats.posts += 1
					if doing == "Calling him out" and was.get(op, "") != "Calling him out":
						stats.calls += 1
					was[op] = doing
					if doing == "Cuffing":
						someone_cuffing = true
						var action = op.brain.current
						if not cuffing_now.has(op) and action._target:
							cuffing_now[op] = true
							stats.cuffs += 1
							var room = op.room_at(action._target.global_position)
							# One who could have walked out to us, from a room mostly unseen.
							if room and not room.hallway and clearance.room_progress(room) < UNCHECKED \
									and not action._target.is_down():
								stats.unchecked += 1
								if OS.get_cmdline_user_args().has("trace"):
									var cqb = mission.get_tree().get_first_node_in_group(&"cqb_coordinator")
									print("  UNCHECKED t%.1f %s cuffing in %s (%.0f%% checked; he's in %s; clearing it: %s) others: %s" % [clock, op.data.callsign, room.name,
										100.0 * clearance.room_progress(room), op.room_at().name if op.room_at() else "-", cqb.is_clearing_room_of(action._target, 999.0),
										alive.filter(func(o): return o != op).map(func(o): return "%s %s task %s" % [o.data.callsign, o.brain.current_label(), o.cqb_task.get("kind", "-")])])
					else:
						cuffing_now.erase(op)
				if someone_cuffing:
					stats.cuffing += 1.0 / 60.0
					if _angle_open(alive):
						stats.open += 1.0 / 60.0
						if OS.get_cmdline_user_args().has("trace") and int(clock * 60.0) % 30 == 0:
							print("  OPEN t%.1f: %s" % [clock, alive.map(func(o): return "%s %s angle %s facing it %s" % [o.data.callsign, o.brain.current_label(),
								o.perception.angle_point.snapped(Vector3.ONE * 0.1) if o.perception.angle_point != Vector3.INF else "-",
								o.perception.angle_point != Vector3.INF and o.is_facing(o.perception.angle_point, 40.0)])])
			mission.queue_free()
			await process_frame
		result[level] = stats
		print("COVER level %d: %d cuffings, %d hands on in an unchecked room, %d called out; open angle %.0f%% of %.0f s cuffing; %d posts taken" % [
			level, stats.cuffs, stats.unchecked, stats.calls, 100.0 * stats.open / maxf(stats.cuffing, 0.01), stats.cuffing, stats.posts])
	load("res://scripts/ai/ai_commander.gd").headless_too = false
	var called := {}
	for level in LEVELS:
		called[level] = await _call_out(practice, level)
	var elite: Dictionary = result[LEVELS[0]]
	var low: Dictionary = result[LEVELS[1]]
	_expect(elite.unchecked == 0, "Elite: nobody goes hands on in a room nobody has checked")
	_expect(elite.posts > 0 and low.posts == 0, "trained men take up posts to cover the team; the untrained don't")
	_expect(called[LEVELS[0]].cuffed and not called[LEVELS[0]].went_in, "Elite call the man out of the unchecked rooms and cuff him outside them")
	_expect(called[LEVELS[1]].went_in, "Low walk in after him")
	_expect(elite.cuffing == 0.0 or elite.open / elite.cuffing <= low.open / maxf(low.cuffing, 0.01) + 0.05,
		"Elite leave angles open while cuffing no more than Low")
	print("COVER TEAM TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


## Two operators in the hall by Room A's door (opened), a guard who has given up
## in Room B, everyone else out of play. Whether he was cuffed in time, and
## whether anyone went into a room nobody had checked before that.
func _call_out(practice, level: int) -> Dictionary:
	practice.tactics_level = level
	practice.squad_size = 2
	practice.seed_override = 7
	seed(7)
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	paused = false
	var clearance = mission.clearance
	for door in get_nodes_in_group(&"doorways"):
		if Vector2(door.global_position.x + 3.0, door.global_position.z - 2.0).length() < 0.5:
			door.door_node.set_open(1.0)
	var suspect = null
	for man in mission.hostiles:
		if suspect == null:
			suspect = man
		else:
			man.set_dormant(true)
	suspect.global_position = Vector3(1.5, 0.0, -4.0)
	suspect.data.composure = 100
	suspect.set_custody(1)
	suspect.model.pose = 3  # UnitModel.Pose.SURRENDER
	var spots := [Vector3(-4.3, 0.0, 3.2), Vector3(-4.3, 0.0, 0.8)]
	for i in mission.operators.size():
		var op = mission.operators[i]
		op.global_position = spots[i]
		op.perception.report_contact(suspect, suspect.global_position)
	var went_in := false
	var calls := 0
	var was := ""
	var clock := 0.0
	while clock < 60.0 and suspect.custody != 4 and not suspect.is_dead:
		await physics_frame
		clock += 1.0 / 60.0
		for op in mission.operators:
			var room = op.room_at()
			if room and not room.hallway and clearance.room_progress(room) < UNCHECKED:
				went_in = true
			var doing: String = op.brain.current_label()
			if doing == "Calling him out" and was != doing:
				calls += 1
			was = doing if doing == "Calling him out" else was
		if OS.get_cmdline_user_args().has("trace") and int(clock * 60.0) % 60 == 0:
			print("  t%.0f A %.0f%% B %.0f%% suspect %s at %s (target %s) | %s" % [clock, 100.0 * clearance.room_progress(_room(&"Room A")), 100.0 * clearance.room_progress(_room(&"Room B")), suspect.brain.current_label(), suspect.global_position.snapped(Vector3.ONE * 0.1),
				suspect.nav_agent.target_position.snapped(Vector3.ONE * 0.1), mission.operators.map(func(o): return "%s %s at %s" % [o.data.callsign, o.brain.current_label(), o.global_position.snapped(Vector3.ONE * 0.1)])])
	var where = suspect.room_at()
	var cuffed: bool = suspect.custody == 4
	print("CALL OUT level %d: %s after %.1f s, %d calls, he was in %s; someone went into an unchecked room: %s" % [level,
		"cuffed" if suspect.custody == 4 else "not cuffed", clock, calls, where.name if where else "-", went_in])
	mission.queue_free()
	await process_frame
	return {cuffed = cuffed, went_in = went_in}


## An angle someone has in view that nobody is facing (within 40 degrees).
func _angle_open(alive: Array) -> bool:
	for op in alive:
		var angle: Vector3 = op.perception.angle_point
		if angle == Vector3.INF:
			continue
		if not alive.any(func(o): return not o.is_down() and o.is_facing(angle, 40.0)):
			return true
	return false


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true


func _room(name: StringName) -> Node:
	for room in get_nodes_in_group(&"rooms"):
		if room.name == name:
			return room
	return null
