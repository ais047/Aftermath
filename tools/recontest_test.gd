extends SceneTree
## Plays raids and counts how often a hostile walks into a room the squad had
## already cleared, and whether the squad notices (the room is reopened).
##   godot4 --headless --fixed-fps 60 -s tools/recontest_test.gd -- gang_bar 3

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var gs := root.get_node("GameState")
	for trial in int(args[1]):
		gs.new_campaign()
		gs.autoplay = true
		gs.contracts_completed = 1
		gs.tier = 1
		gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
		while gs.roster.size() < 4:
			gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
		var mission = load("res://scenes/mission/maps/%s.tscn" % args[0]).instantiate()
		root.add_child(mission)
		await mission.started
		var map = mission.clearance
		var reopened := [0]
		if map.has_signal("room_reopened"):
			map.room_reopened.connect(func(_room, _enemy) -> void: reopened[0] += 1)
		var was := {}
		var entered := 0
		var moved := {}
		var start := {}
		for hostile in mission.hostiles:
			start[hostile] = hostile.global_position
		var frames := 0
		while not mission._finished and frames < 14400:
			await physics_frame
			frames += 1
			if frames % 10:
				continue
			for hostile in mission.hostiles:
				if hostile.is_dead or not hostile.is_threat():
					continue
				if hostile.global_position.distance_to(start[hostile]) > 3.0:
					moved[hostile] = true
				var room = Room.find_at(map._rooms, hostile.global_position)
				if room and was.has(hostile) and room != was[hostile] and map.room_progress(room) >= 0.9:
					entered += 1
				was[hostile] = room
		var lost: int = mission.operators.filter(func(u) -> bool: return u.is_dead).size()
		print("RECONTEST %s %s %ds hostiles %d left their spot %d entered cleared rooms %d reopened %d, operators lost %d" % [args[0],
			"done" if mission._finished else "STALL", frames / 60, mission.hostiles.size(), moved.size(), entered, reopened[0], lost])
		paused = false
		mission.queue_free()
		await process_frame
	quit()
