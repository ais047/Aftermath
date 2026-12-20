extends SceneTree
## How long people take to turn, and that nobody beats the limit while a squad
## clears a house.
##   godot4 --headless --fixed-fps 60 -s tools/turn_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7)
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	for hostile in mission.hostiles:
		hostile.set_dormant(true)
	var one = mission.operators[0]
	one.set_physics_process(false)
	var took := {}
	for fight in [false, true]:
		for reflexes in [0, 50, 100]:
			one.data.reflexes = reflexes
			one.last_shot_at_time = one.time if fight else -1000.0
			for degrees in [45, 90, 180]:
				var spent := _turn(one, degrees)
				took["%s %d %d" % [fight, reflexes, degrees]] = spent
		print("%s: 45/90/180 degrees in %s" % ["fighting" if fight else "calm", [0, 50, 100].map(func(r):
			return [45, 90, 180].map(func(d): return snappedf(took["%s %d %d" % [fight, r, d]], 0.01))) ])
	_expect(took["false 50 180"] > 1.1 and took["false 50 180"] < 1.8, "looking behind takes over a second")
	_expect(took["true 100 180"] > 0.55, "not even the quickest snaps round")
	_expect(took["true 0 180"] < 1.3, "nor is the slowest helpless")
	_expect(took["true 100 180"] < took["true 0 180"] - 0.2, "Reflexes show")
	one.set_physics_process(true)
	one.last_shot_at_time = -1000.0
	# The real thing: the front door, then the first room.
	var squad = mission.squad_command
	squad.select(mission.operators)
	var fastest := 0.0
	var flips := 0
	var before := {}
	var big := {}
	var frames := 0
	for at in [Vector3(-4.5, 0, 6), Vector3(-3, 0, 2)]:
		for doorway in get_nodes_in_group("doorways"):
			if doorway.global_position.distance_to(at) < 0.6:
				squad.order_through(doorway, false, 2)
		for frame in 2400:
			await physics_frame
			frames += 1
			for unit in mission.operators:
				var yaw: float = unit.visual.rotation.y
				if before.has(unit):
					var step := rad_to_deg(absf(angle_difference(before[unit], yaw))) * 60.0
					fastest = maxf(fastest, step)
					if step > unit.turn_limit() + 1.0 and step > unit.FIGHT_TURN_MAX:
						_expect(false, "nobody turns faster than they can")
				before[unit] = yaw
				# Swinging far one way and straight back the other.
				var swing: Dictionary = big.get_or_add(unit, {way = 0.0, sum = 0.0, at = -1000})
				var rate: float = unit._turn_rate
				if absf(rate) > 0.2:
					if signf(rate) != swing.way:
						if swing.sum > 90.0:
							swing.at = frames
						swing.way = signf(rate)
						swing.sum = 0.0
					swing.sum += rad_to_deg(absf(rate)) / 60.0
					if swing.sum > 90.0 and frames - swing.at < 90:
						flips += 1
						print("  swing ", unit.data.callsign, " ", unit.brain.current_label(), " at ", snappedf(frames / 60.0, 0.1), " ", unit.global_position.snappedf(0.1), " toward ", unit._look_target.snappedf(0.1))
						swing.at = -1000
			if frame > 60 and mission.operators.all(func(m): return m.cqb_task.is_empty() and not m.has_order):
				break
	print("clearing: fastest turn %.0f degrees/s, %d swings there and back in %.0f s" % [fastest, flips, frames / 60.0])
	_expect(flips <= 8, "they don't keep swinging back and forth")
	print("TURN %s" % ("FAILED" if _failed else "OK"))
	quit(1 if _failed else 0)


## Seconds until `unit` has come round by this much, and no overshoot.
func _turn(unit, degrees: int) -> float:
	unit.face_direction(Vector3.FORWARD, true)
	var goal := deg_to_rad(degrees)
	for frame in 600:
		unit._turn_toward(goal, 1.0 / 60.0)
		var off := rad_to_deg(angle_difference(unit.visual.rotation.y, goal))
		if degrees < 180 and off < -1.0:
			_expect(false, "swung past the mark")
		if absf(off) < 1.0:
			return (frame + 1) / 60.0
	_expect(false, "never got there")
	return INF


func _expect(ok: bool, what: String) -> void:
	if not ok:
		if not _failed:
			print("WRONG: ", what)
		_failed = true
