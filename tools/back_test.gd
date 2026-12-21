extends SceneTree
## Backs to the unknown: over MOUT runs under the AI commander, how long
## operators spend with unchecked floor they have a line to within REACH m
## behind them (more than BEHIND degrees off their gun) and nobody else's gun on
## it. Totals by what they were doing at the time (action, task, activity), worst
## first, so the behaviour that turns backs shows up.
##   godot4 --headless --fixed-fps 60 -s tools/back_test.gd -- [level 0-4] [runs] [hostiles] [first seed] [limit per op-second]

const REACH := 10.0
const BEHIND := 110.0
const COVERED := 35.0
const EVERY := 15
const LIMIT := 150.0

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var level := int(args[0]) if args.size() > 0 else 4
	var runs := int(args[1]) if args.size() > 1 else 3
	var hostiles := int(args[2]) if args.size() > 2 else 3
	var first := int(args[3]) if args.size() > 3 else 1
	var allowed := float(args[4]) if args.size() > 4 else -1.0
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.tactics_level = level
	practice.squad_size = 4
	practice.hostile_count = hostiles
	practice.enemy_level = 0
	var causes := {}
	var exposed := 0.0
	var watched := 0.0
	for run in runs:
		practice.seed_override = first + run
		seed(first + run)
		var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
		root.add_child(mission)
		await mission.started
		# The last run's ending paused the tree.
		paused = false
		var map = mission.get_tree().get_first_node_in_group(&"clearance_map")
		var frame := 0
		var clock := 0.0
		while clock < LIMIT and not mission._finished:
			await physics_frame
			clock += 1.0 / 60.0
			frame += 1
			if frame % EVERY != 0:
				continue
			var step := EVERY / 60.0
			for unit in mission.operators:
				if unit.is_dead or unit.is_down() or not unit.is_threat():
					continue
				watched += step
				var behind := _exposed_point(unit, mission.operators, map)
				if behind == Vector3.INF:
					continue
				exposed += step
				var what := "%s | %s | %s" % [unit.brain.current.get_script().get_global_name() if unit.brain.current else "-",
					unit.cqb_task.get("kind", "-"), unit.activity()]
				causes[what] = causes.get(what, 0.0) + step
		mission.queue_free()
		await process_frame
	var share := exposed / maxf(watched, 0.01)
	print("BACKS level %d, %d runs: back to unchecked space %.1f s of %.1f operator-seconds (%.1f%%)" % [level, runs, exposed, watched, share * 100.0])
	var keys := causes.keys()
	keys.sort_custom(func(a, b): return causes[a] > causes[b])
	for key in keys.slice(0, 12):
		print("  %5.1f s  %s" % [causes[key], key])
	if allowed >= 0.0:
		_expect(share <= allowed, "backs to unchecked space at most %.0f%% of the time" % (allowed * 100.0))
		print("BACK TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


## A point of unchecked floor, or a doorway into a room nobody has cleared,
## within REACH that he can see from his eyes, behind him, with no teammate's gun
## on it; INF if none.
func _exposed_point(unit, squad: Array, map) -> Vector3:
	var eye: Vector3 = unit.eye_position()
	var facing: Vector3 = unit.facing()
	var forward := Vector2(facing.x, facing.z).normalized()
	var spots: Array[Vector3] = []
	for i in map._points.size():
		if not map._cleared[i]:
			spots.append(map._points[i])
	for doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
		if map.angles.leads_to_danger(doorway, unit.global_position):
			spots.append(doorway.global_position)
	for point: Vector3 in spots:
		var flat := Vector2(point.x - eye.x, point.z - eye.z)
		if flat.length() > REACH or flat.length() < 0.8:
			continue
		if rad_to_deg(absf(forward.angle_to(flat))) < BEHIND:
			continue
		if not unit.perception.has_line_of_sight(eye, point + Vector3.UP * 0.9):
			continue
		var covered := false
		for mate in squad:
			if mate == unit or mate.is_dead or mate.is_down() or mate.is_stunned():
				continue
			if mate.is_facing(point, COVERED) and mate.perception.has_line_of_sight(mate.eye_position(), point + Vector3.UP * 0.9):
				covered = true
				break
		if not covered:
			return point
	return Vector3.INF


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
