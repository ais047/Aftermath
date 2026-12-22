extends SceneTree
## The squad arrives in vans: one for four, two for more; they wait inside through
## staging (time frozen) and climb out on Execute, each to his own spot, and get
## on with the job.
##   godot4 --headless --fixed-fps 60 -s tools/van_test.gd [-- maps]
## With "maps", also parks eight men on every campaign map.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  WRONG ") + what)
	if not ok:
		_failed = true


func _run() -> void:
	load("res://scripts/level/van_drop.gd").headless_too = true
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.tutorial_done = true
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.squad_size = 6
	practice.hostile_count = 3
	practice.seed_override = 3
	practice.skip_setup = true
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	await process_frame
	var vans: Array = mission._vans.vans if mission._vans else []
	_expect(vans.size() == 2, "six men come in two vans (%d)" % vans.size())
	var panel: Node = mission.get_node("UI").get_children().filter(func(n): return n.get_script() and n.get_script().get_global_name() == &"StagingPanel").front() \
		if mission.get_node("UI").get_children().any(func(n): return n.get_script() and n.get_script().get_global_name() == &"StagingPanel") else null
	_expect(panel != null, "staging waits for the word")
	_expect(paused, "time is frozen while staging")
	_expect(mission.operators.all(func(u): return u.dormant and not u.visible), "everyone is still in the vans")
	for i in 30:
		await process_frame
	_expect(mission.operators.all(func(u): return u.dormant), "and stays there until Execute")
	if panel:
		panel.execute()
	await process_frame
	_expect(not paused, "Execute starts it")
	var out_at := {}
	var clock := 0.0
	while clock < 3.0:
		await physics_frame
		clock += 1.0 / 60.0
		for u in mission.operators:
			if not u.dormant and not out_at.has(u):
				out_at[u] = clock
	_expect(out_at.size() == mission.operators.size(), "all out within 3 s (%d of %d)" % [out_at.size(), mission.operators.size()])
	var times: Array = out_at.values()
	times.sort()
	print("  out at: ", times.map(func(t): return snappedf(t, 0.05)))
	_expect(times.size() > 1 and times[-1] - times[0] > 0.8, "one after another, not all at once")
	var close := 0
	for a in mission.operators:
		for b in mission.operators:
			if a != b and a.global_position.distance_to(b.global_position) < 0.5:
				close += 1
	_expect(close == 0, "each to his own spot")
	var map: RID = mission.get_world_3d().navigation_map
	_expect(mission.operators.all(func(u): return u.global_position.distance_to(NavigationServer3D.map_get_closest_point(map, u.global_position)) < 0.6),
		"standing on the navmesh")
	var start := {}
	for u in mission.operators:
		start[u] = u.global_position
	clock = 0.0
	while clock < 25.0 and not mission._finished:
		await physics_frame
		clock += 1.0 / 60.0
	var moved: int = mission.operators.filter(func(u): return u.global_position.distance_to(start[u]) > 3.0).size()
	_expect(moved >= mission.operators.size() - 1, "they get on with it (%d of %d moved off)" % [moved, mission.operators.size()])
	mission.queue_free()
	paused = false
	await process_frame
	if "maps" in OS.get_cmdline_user_args():
		await _maps(gs)
	print("VAN TEST " + ("FAILED" if _failed else "OK"))
	quit(1 if _failed else 0)


## Eight men on every campaign map: two vans, each man somewhere he can walk from.
func _maps(gs) -> void:
	load("res://scenes/mission/practice_run.gd").skip_setup = false
	gs.squad.clear()
	while gs.roster.size() < 8:
		gs.roster.append(gs._generate_unique(load("res://scripts/systems/progression.gd").recruit_quality(gs.rng, gs.tier)))
	for op in gs.roster.slice(0, 8):
		gs.toggle_squad(op)
	gs.autoplay = true
	gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
	for path in ["chop_shop", "drug_house", "farmhouse", "gang_bar", "house", "motel", "trailer"]:
		var mission = load("res://scenes/mission/maps/%s.tscn" % path).instantiate()
		root.add_child(mission)
		await mission.started
		var vans: int = mission._vans.vans.size() if mission._vans else 0
		var map: RID = mission.get_world_3d().navigation_map
		var off: int = mission.operators.filter(func(u): return u.global_position.distance_to(NavigationServer3D.map_get_closest_point(map, u.global_position)) > 0.6).size()
		_expect(vans == 2 and mission.operators.size() == 8 and off == 0, "%s: %d vans, %d men, %d off the navmesh" % [path, vans, mission.operators.size(), off])
		mission.queue_free()
		paused = false
		await process_frame
	gs.autoplay = false
