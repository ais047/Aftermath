extends SceneTree
## Cover that hides: an operator in a gunman's sight asks for cover (Cover.find),
## is put on the spot (kneeling if it's low cover), and the gunman's own shot
## check (Ballistics.exposed) looks for anything to aim at: legs, hips, arm,
## chest, head. "Edge" counts spots where a ray a hand's width either side of
## the chest or head still gets through (a shoulder round a corner).
## Standard MOUT house and generated houses, random places.
##   godot4 --headless --fixed-fps 60 -s tools/cover_test.gd [-- trials]

const ZONES := [3, 4, 2, 1, 0]  # Wounds.Zone: LEG, HIP, ARM, CHEST, HEAD
var _failed := false
var _nav: GDScript
var _ballistics: GDScript
var _cover: GDScript


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_nav = load("res://scripts/ai/nav.gd")
	_ballistics = load("res://scripts/ai/ballistics.gd")
	_cover = load("res://scripts/ai/cover.gd")
	var args := OS.get_cmdline_user_args()
	var trials := int(args[0]) if args.size() > 0 else 60
	var practice: GDScript = load("res://scenes/mission/practice_run.gd")
	practice.hostile_count = 1
	practice.squad_size = 1
	var totals := {found = 0, exposed = 0, edge = 0, tried = 0}
	# [map kind, size, seed]
	for map in [[0, 1, 1], [1, 0, 7], [1, 1, 8], [1, 2, 9]]:
		practice.map_kind = map[0]
		practice.map_size = map[1]
		practice.map_seed = map[2]
		practice.seed_override = map[2]
		var mission: Node3D = (load("res://scenes/mission/maps/mout_house.tscn") as PackedScene).instantiate()
		root.add_child(mission)
		await mission.started
		var result := await _trials(mission, trials, map[2])
		print("  %s: %d tries, cover found %d, shootable there %d, edge showing %d" % [mission.location_name, result.tried, result.found, result.exposed, result.edge])
		for key in totals:
			totals[key] += result[key]
		mission.queue_free()
		await process_frame
		await process_frame
	practice.map_kind = 0
	var share := float(totals.exposed) / maxf(totals.found, 1.0)
	var edge := float(totals.edge) / maxf(totals.found, 1.0)
	print("Cover found in %d of %d, shootable there %.0f%%, edge showing %.0f%%" % [totals.found, totals.tried, share * 100.0, edge * 100.0])
	_failed = totals.found < totals.tried * 0.25 or share > 0.05 or edge > 0.1
	print("COVER TEST %s" % ("FAILED" if _failed else "OK"))
	quit(1 if _failed else 0)


func _trials(mission: Node3D, trials: int, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + seed_value
	var op: Node3D = mission.operators[0]
	var gunman: Node3D = mission.hostiles[0]
	for unit in [op, gunman]:
		unit.process_mode = Node.PROCESS_MODE_DISABLED
	var rooms: Array = mission.get_tree().get_nodes_in_group(&"rooms")
	var result := {found = 0, exposed = 0, edge = 0, tried = 0}
	var space := mission.get_world_3d().direct_space_state
	var attempts := 0
	while result.tried < trials and attempts < trials * 40:
		attempts += 1
		var a := _floor_in(mission, rooms[rng.randi() % rooms.size()], rng)
		var b := _floor_in(mission, rooms[rng.randi() % rooms.size()], rng)
		if a == Vector3.INF or b == Vector3.INF or a.distance_to(b) < 3.0 or a.distance_to(b) > 12.0:
			continue
		gunman.global_position = a
		op.global_position = b
		op.crouching = false
		await physics_frame
		if _ballistics.exposed(gunman, op, 1) < 0:
			continue
		result.tried += 1
		var threats: Array[Vector3] = [gunman.eye_position()]
		var spot: Dictionary = _cover.find(op, threats, 4.5)
		if spot.is_empty():
			continue
		result.found += 1
		op.global_position = spot.point
		op.crouching = spot.low
		await physics_frame
		var open := ZONES.filter(func(zone: int) -> bool: return _ballistics.exposed(gunman, op, zone) == zone)
		if not open.is_empty():
			result.exposed += 1
		var from: Vector3 = _ballistics.origin(gunman)
		var to: Vector3 = op.global_position - from
		var side := Vector3(to.x, 0, to.z).normalized().cross(Vector3.UP)
		var edge := false
		for zone in [1, 0]:
			var at: Vector3 = _ballistics.aim_point(op, zone)
			for offset: float in [-0.2, 0.2]:
				var query := PhysicsRayQueryParameters3D.create(from, at + side * offset, 1)
				if space.intersect_ray(query).is_empty():
					edge = true
		if edge:
			result.edge += 1
		if (edge or not open.is_empty()) and OS.get_cmdline_user_args().has("trace"):
			print("    gunman %s, cover %s%s: open %s edge %s" % [a.snapped(Vector3.ONE * 0.1), spot.point.snapped(Vector3.ONE * 0.1), " low" if spot.low else "", open, edge])
	return result


func _floor_in(mission: Node3D, room: Node3D, rng: RandomNumberGenerator) -> Vector3:
	var box: AABB = room.get_aabb()
	var at := room.global_position + box.position + Vector3(rng.randf() * box.size.x, 0, rng.randf() * box.size.z)
	at.y = 0.0
	return _nav.floor_at(mission, at, 0.2)
