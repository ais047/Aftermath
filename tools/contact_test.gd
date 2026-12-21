extends SceneTree
## Four operators in a room with an enemy: how many turn to him, trained and
## untrained. Once with him in plain sight, once just out of sight. Then a real
## double right-click: the selected one goes to that exact spot, running only on RUSH.
##   godot4 --headless --fixed-fps 60 -s tools/contact_test.gd

const SPOTS := [Vector3(-1.5, 0, 3.8), Vector3(-0.3, 0, 3.0), Vector3(-1.5, 0, 1.8), Vector3(0.2, 0, 1.6)]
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
	var enemy = mission.hostiles[0]
	var guns := {}
	for seen in [true, false]:
		for tactics in [20, 95]:
			guns["%s %d" % [seen, tactics]] = await _face(mission, enemy, tactics, seen)
	_expect(guns["true 20"] >= 3.0, "untrained: nearly everyone turns to him")
	_expect(guns["true 95"] >= 1.5 and guns["true 95"] <= 2.8, "trained: a couple take him, the rest keep their angles")
	_expect(guns["false 20"] > guns["false 95"] + 0.8, "trained: not everyone watches where he went")
	await _double_click(mission)
	print("CONTACT TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


## The average number of guns pointing at him over the first couple of seconds.
func _face(mission, enemy, tactics: int, seen: bool) -> float:
	var room = mission.squad_command._room_at(SPOTS[0])
	var map: RID = enemy.get_world_3d().navigation_map
	for i in 4:
		var unit = mission.operators[i]
		for stat in unit.data.STATS:
			unit.data.set_stat(stat, 60)
		unit.data.level = 3
		unit.data.tactics = tactics
		unit.clear_orders()
		unit.global_position = NavigationServer3D.map_get_closest_point(map, SPOTS[i])
		unit.perception.contacts.clear()
		unit.last_shot_at_time = -1000.0
		unit.nerve.stress = 0.0
		unit.nerve.stage = 0
		unit.brain.mind.drop()
	enemy.set_dormant(false)
	enemy.brain.set_physics_process(false)
	# He can't be put down, and looks the other way.
	enemy.min_health = 1.0
	enemy.guard_direction = Vector3.RIGHT
	enemy.clear_look()
	enemy.global_position = NavigationServer3D.map_get_closest_point(map, Vector3(2.3, 0, 4.6) if seen else Vector3(3.2, 0, -3.5))
	enemy.visual.rotation.y = -PI / 2.0
	var total := 0
	var frames := 0
	var doing := {}
	for frame in 130:
		enemy.custody = 0
		enemy.wounds = enemy.wounds.get_script().new()
		enemy.status.clear()
		enemy.health = enemy.max_health
		# He's been shooting (rules of engagement: no waiting to see what he does).
		enemy.last_fired = enemy.time
		if not seen:
			for unit in mission.operators:
				unit.perception.report_contact(enemy, enemy.global_position)
		# Only about where they point: nobody loses his nerve here.
		for unit in mission.operators:
			unit.nerve.stress = 0.0
		await physics_frame
		if frame < 50:
			continue
		frames += 1
		for unit in mission.operators:
			doing[unit.activity()] = doing.get(unit.activity(), 0) + 1
			if unit.is_facing(enemy.global_position, 25.0):
				total += 1
	var average := float(total) / frames
	for unit in mission.operators:
		var to: Vector3 = (enemy.global_position - unit.global_position) * Vector3(1, 0, 1)
		var angle: Vector3 = unit.perception.angle_point
		print("  %s %s  %.0f deg off him  angle %s  sees him %s" % [unit.data.callsign, unit.activity(), rad_to_deg(unit.facing().angle_to(to)),
			"-" if angle == Vector3.INF else "%.0f deg from him" % rad_to_deg(((angle - unit.global_position) * Vector3(1, 0, 1)).angle_to(to)),
			unit.perception.contacts.has(enemy) and unit.perception.contacts[enemy].visible])
	print("CONTACT %s tactics %d: %.1f of 4 on him  %s in %s" % ["in sight" if seen else "out of sight", tactics, average, doing, room.display_name])
	enemy.global_position = Vector3(0, 0, 60)
	enemy.set_dormant(true)
	return average


func _double_click(mission) -> void:
	var squad = mission.squad_command
	var one = mission.operators[1]
	squad.select(mission.operators.slice(1, 2))
	for unit in mission.operators:
		unit.perception.contacts.clear()
	var spot := NavigationServer3D.map_get_closest_point(one.get_world_3d().navigation_map, Vector3(-4.5, 0, -2))
	mission.camera_rig.global_position = spot
	for i in 5:
		await process_frame
	var at: Vector2 = root.get_camera_3d().unproject_position(spot)
	var others: Array = mission.operators.filter(func(u): return u != one).map(func(u): return u.global_position)
	squad._click_order(at, false, false)
	squad._click_order(at, false, false)
	_expect(one.order_room == null and not one.rushing, "it's a walk to the spot, not a room clear")
	squad.set_hurry(true)
	_expect(one.rushing, "and a run once told to rush")
	squad.set_hurry(false)
	for frame in 900:
		await physics_frame
		if frame > 20 and not one.has_order:
			break
	var off: float = one.global_position.distance_to(spot)
	var strays: Array = mission.operators.filter(func(u): return u != one and u.has_order)
	print("DOUBLE CLICK ended %.1f m from the spot, others ordered %d" % [off, strays.size()])
	_expect(off < 0.8, "he ends up exactly there")
	_expect(strays.is_empty(), "nobody else was sent")


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
