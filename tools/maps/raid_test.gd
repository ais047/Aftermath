extends SceneTree
## -- map contract runs. Contract "practice" for maps that set themselves up (mout_house).
## Use zero runs to check paths and spawn visibility only.
const MAX_RUNS := 20
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var gs := root.get_node("GameState")
	var count := clampi(int(args[2]), 0, MAX_RUNS) if args.size() > 2 else MAX_RUNS
	var scene := load("res://scenes/mission/maps/%s.tscn" % args[0]) as PackedScene
	var practice: bool = args[1] == "practice"
	var contract = null if practice else load("res://resources/contracts/%s.tres" % args[1])
	for trial in maxi(count,1):
		gs.new_campaign()
		gs.autoplay = true
		gs.contracts_completed = 1
		gs.tier = 1
		if not practice and not gs.sign_contract(contract):
			push_error("Contract rejected")
			quit(1)
			return
		while gs.roster.size() < 4:
			gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
		var mission = scene.instantiate()
		var won := [false]
		mission.finished.connect(func(success: bool) -> void: won[0] = success)
		root.add_child(mission)
		await mission.started
		await physics_frame
		if trial == 0:
			_check(mission)
		if count == 0 or failed:
			break
		for frame in 10800:
			if mission._finished:
				break
			await physics_frame
		var deaths := 0
		for unit in mission.operators:
			deaths += int(unit.is_dead)
		var result := "SUCCESS" if won[0] else "FAILED"
		if not mission._finished:
			failed = true
			result = "STALL"
			print("Waypoint ",mission.coordinator._index)
			for unit in mission.operators + mission.hostiles:
				print(unit.global_position, " ", unit.brain.current_label())
		print("RAID ",args[0]," ",args[1]," ",result," ",deaths," hostiles ",mission.hostiles.size())
		paused = false
		mission.queue_free()
		await process_frame
	print("Checked ",args[0])
	quit(1 if failed else 0)


func _check(mission: Node3D) -> void:
	var map := mission.get_world_3d().navigation_map
	var start: Vector3 = mission.get_node("OperatorSpawns").get_child(0).global_position
	var points := get_nodes_in_group("rooms") + get_nodes_in_group("doorways")
	for group in ["OperatorSpawns", "HostileSpawns", "Route"]:
		points.append_array(mission.get_node(group).get_children())
	for node in points:
		var goal: Vector3 = node.floor_point(map) if node.is_in_group("rooms") else node.global_position
		var path := NavigationServer3D.map_get_path(map,start,goal,true)
		if path.is_empty() or path[-1].distance_to(goal) > .3 or goal.y > .25:
			push_error("Unreachable %s %s" % [node.get_path(),goal])
			failed = true
	for guard in mission.get_node("HostileSpawns").get_children():
		for op in mission.get_node("OperatorSpawns").get_children():
			var ray := PhysicsRayQueryParameters3D.create(guard.global_position + Vector3.UP*1.5,op.global_position + Vector3.UP*1.5,1)
			if mission.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				push_error("Exposed %s to %s" % [op.name,guard.global_position])
				failed = true
