extends SceneTree
## Observe live responses on ordinary raids. Each trial starts with fresh recruits.
var counts := [0,0,0,0]
var arrests := 0
var longest := 0
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs := root.get_node("GameState")
	for map in ["drug_house", "farmhouse", "gang_bar", "chop_shop"]:
		gs.new_campaign()
		gs.autoplay = true
		gs.contracts_completed = 1
		gs.tier = 1
		gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
		for i in 4:
			gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
		var mission = load("res://scenes/mission/maps/%s.tscn" % map).instantiate()
		root.add_child(mission)
		await mission.started
		var interruptions := {}
		for frame in 10800:
			await physics_frame
			for unit in mission.hostiles + mission.operators:
				if not unit.is_threat():
					continue
				var stage: int = unit.nerve.stage
				counts[stage] += 1
				interruptions[unit] = interruptions.get(unit, 0) + 1 if stage >= 2 else 0
				longest = maxi(longest, interruptions[unit])
			if mission._finished:
				break
		if not mission._finished:
			for member in mission.operators + mission.hostiles:
				print(member.global_position, " ", member.activity(), " custody ", member.custody, " goal ", member.nav_agent.target_position)
			push_error("Stall in " + map)
			failed = true
		for unit in mission.hostiles:
			arrests += int(unit.custody == unit.Custody.IN_CUSTODY)
		paused = false
		mission.queue_free()
		await process_frame
	print("Stage frames ",counts," longest interruption ",longest/60.0," guard arrests ",arrests)
	quit(1 if failed or longest > 182 else 0)
