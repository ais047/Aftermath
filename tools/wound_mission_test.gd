extends SceneTree
## Plays a raid and puts people on the floor by force: a guard who freaks out
## has to give up lying down and end up in cuffs; an operator who does has to
## stay put, get back up and carry on; one who only reels stays on his feet.
##   godot4 --headless --fixed-fps 60 -s tools/wound_mission_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = true
	gs.contracts_completed = 1
	gs.tier = 1
	gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
	while gs.roster.size() < 4:
		gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
	var mission = load("res://scenes/mission/maps/gang_bar.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	for i in 180:
		await physics_frame
	var guard = mission.hostiles[0]
	_floor(guard, 8.0)
	_expect(guard.custody == 1, "the guard gives up")
	_expect(guard.model.pose == 5, "he stays on the floor")
	_expect(not guard.is_threat(), "he's no longer a threat")
	var dazed = mission.operators[0]
	dazed.wounds.reel = 1.0
	dazed.brain.think_now()
	for i in 10:
		await physics_frame
	_expect(dazed.is_dead or (dazed.model.pose == 7 and dazed.is_stunned() and not dazed.is_down()), "a hit leaves him reeling, not on the floor")
	for i in 90:
		await physics_frame
	_expect(dazed.is_dead or not dazed.wounds.is_reeling() and dazed.model.pose != 7, "he shakes it off")
	# Killed while reeling, or while getting up: he goes down and stays down.
	for rising in [false, true]:
		var victim = mission.hostiles[1 + int(rising)]
		if rising:
			victim.wounds.down = 1.0
		else:
			victim.wounds.reel = 1.0
		victim.brain.think_now()
		for i in 10:
			await physics_frame
		victim.die(null)
		for i in 30:
			await physics_frame
		_expect(victim.model.pose == 4, "killed %s, he stays on the floor (pose %d)" % ["getting up" if rising else "reeling", victim.model.pose])
	var op = mission.operators[1]
	op.wounds.legs = 1
	_floor(op, 4.0)
	for i in 30:
		await physics_frame
	var spot: Vector3 = op.global_position
	_expect(op.brain.current_label() == "Freaking out", "the operator is freaking out, not '%s'" % op.brain.current_label())
	for i in 60:
		await physics_frame
	_expect(op.is_dead or op.global_position.distance_to(spot) < 0.3, "he stays where he fell")
	var walked := 0.0
	var last: Vector3 = op.global_position
	for i in 10800:
		if mission._finished:
			break
		await physics_frame
		walked += op.global_position.distance_to(last)
		last = op.global_position
	_expect(op.is_dead or (not op.is_down() and walked > 3.0), "he gets up and carries on")
	_expect(mission._finished, "the mission ends")
	_expect(guard.custody == 4 or guard.is_dead, "the guard is cuffed")
	print("guard custody %d dead %s, operator walked %.1f m after, dead %s" % [guard.custody, guard.is_dead, walked, op.is_dead])
	print("WOUND MISSION TEST ", "FAILED" if _failed else "OK")
	paused = false
	quit(1 if _failed else 0)


func _floor(unit, seconds: float) -> void:
	unit.wounds.freaked = true
	unit.wounds.down = seconds
	unit._go_down()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
