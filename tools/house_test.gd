extends SceneTree
## Generated MOUT houses (HouseGenerator) and the practice run's mission types.
## - Every plan fits together at the middle of its ranges, and across many seeds
##   each house has every room reachable from the front door through doors,
##   enough places to find people and four squad spots.
## - Built into the MOUT scene: the navmesh reaches every hostile spot and both
##   sides of every doorway from the squad's spot.
## - Mission types: a chase makes runners (fugitives who bolt), unknown
##   suspects are called suspects, a full raid has a stash room.
##   godot4 --headless --fixed-fps 60 -s tools/house_test.gd [-- seeds]

var _failed := false
var _generator: GDScript
var _blueprints: GDScript
var _practice: GDScript
var _nav: GDScript


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, what: String) -> void:
	if not ok or OS.get_cmdline_user_args().has("verbose"):
		print("  %s %s" % ["ok    " if ok else "WRONG:", what])
	_failed = _failed or not ok


func _run() -> void:
	_generator = load("res://scripts/level/house_generator.gd")
	_blueprints = load("res://scripts/level/house_blueprints.gd")
	_practice = load("res://scenes/mission/practice_run.gd")
	_nav = load("res://scripts/ai/nav.gd")
	var args := OS.get_cmdline_user_args()
	var seeds := int(args[0]) if args.size() > 0 and args[0].is_valid_int() else 40
	print("Plans at the middle of their ranges:")
	for size in 3:
		for blueprint: Dictionary in _blueprints.of_size(size):
			var rng := RandomNumberGenerator.new()
			var house: Dictionary = _generator.generate_from(blueprint, rng, false, true)
			_expect(not house.is_empty(), "%s fits together" % blueprint.name)
	print("Houses across %d seeds a size:" % seeds)
	var plans := {}
	for size in 3:
		var rooms := 0
		for seed_value in seeds:
			var house: Dictionary = _generator.generate(seed_value, size, seed_value % 3 == 0)
			if house.is_empty():
				_expect(false, "size %d seed %d made a house" % [size, seed_value])
				continue
			plans[house.blueprint] = plans.get(house.blueprint, 0) + 1
			rooms += house.plan.rooms.size()
			_check_house(house, "size %d seed %d (%s)" % [size, seed_value, house.blueprint])
		print("  %s: %.1f rooms on average" % [_blueprints.SIZE_NAMES[size], float(rooms) / seeds])
	print("  plans used: %s" % plans)
	_expect(plans.size() == 9, "all nine plans come up")
	print("Built into the MOUT house:")
	_practice.map_kind = 1
	_practice.hostile_count = 7
	for size in 3:
		for seed_value in [3, 11]:
			_practice.map_size = size
			_practice.map_seed = seed_value
			_practice.seed_override = seed_value
			_practice.job = 0
			var mission := await _load()
			if mission:
				_check_scene(mission, "size %d seed %d" % [size, seed_value])
				await _unload(mission)
	print("Mission types:")
	_practice.map_size = 1
	_practice.map_seed = 5
	_practice.hostile_count = 0
	_practice.job = 2
	var chase := await _load()
	if chase:
		var hostiles: Array = chase.hostiles
		_expect(hostiles.size() == 1, "a chase has one man: %d" % hostiles.size())
		_expect(hostiles.all(func(u: Node) -> bool: return u.runner and u.hostile_role == 2), "he's a runner (a fugitive who bolts)")
		_expect(chase.fugitives_job, "his getting away fails it")
		await _unload(chase)
	_practice.job = 3
	var unknown := await _load()
	if unknown:
		var hostiles: Array = unknown.hostiles
		_expect(hostiles.size() >= 2 and hostiles.size() <= 5, "two to five unknown suspects: %d" % hostiles.size())
		_expect(hostiles.all(func(u: Node) -> bool: return u.data.callsign == "Suspect" and not u.runner), "called suspects")
		_expect(unknown.posture == 0, "a deliberate tempo")
		await _unload(unknown)
	_practice.job = 4
	var hostile := await _load()
	if hostile:
		var kinds: Array = hostile.get_tree().get_nodes_in_group(&"rooms").map(func(r: Node) -> String: return r.get_meta(&"kind", ""))
		_expect("stash" in kinds, "a full raid has a stash room: %s" % [kinds])
		_expect(hostile.hostiles.size() >= 4, "four or more of them: %d" % hostile.hostiles.size())
		await _unload(hostile)
	_practice.map_kind = 0
	_practice.job = 0
	print("HOUSE TEST %s" % ("FAILED" if _failed else "OK"))
	quit(1 if _failed else 0)


func _check_house(house: Dictionary, label: String) -> void:
	var plan: Resource = house.plan
	var names: Array = plan.rooms.map(func(r: Dictionary) -> String: return r.name)
	# Rooms joined by doors and passages (windows don't count), from the front.
	var front_room := ""
	var edges := {}
	for gap: Dictionary in plan.openings:
		if gap.kind is String:
			continue
		var touching: Array = []
		for room: Dictionary in plan.rooms:
			var rect: Rect2 = room.rect
			if rect.grow(0.05).has_point(gap.position):
				touching.append(room.name)
		if touching.size() == 1 and front_room == "" and Vector3(gap.position.x, 0, gap.position.y).distance_to(house.front) < 0.01:
			front_room = touching[0]
		for a: String in touching:
			for b: String in touching:
				if a != b:
					edges[a] = edges.get(a, []) + [b]
	var seen := {front_room: true}
	var queue: Array = [front_room]
	while not queue.is_empty():
		for next: String in edges.get(queue.pop_front(), []):
			if not seen.has(next):
				seen[next] = true
				queue.append(next)
	var cut_off := names.filter(func(n: String) -> bool: return not seen.has(n))
	_expect(front_room != "" and cut_off.is_empty(), "%s: every room reached from the front door %s" % [label, cut_off])
	_expect(house.hostile_spots.size() >= 7, "%s: places for 7 people (%d)" % [label, house.hostile_spots.size()])
	_expect(house.operator_spots.size() == 4, "%s: four squad spots" % label)
	_expect(house.furniture.size() >= names.size(), "%s: furnished (%d props)" % [label, house.furniture.size()])


func _check_scene(mission: Node3D, label: String) -> void:
	var start: Vector3 = (mission.operator_spawns.get_child(0) as Node3D).global_position
	_expect(_nav.floor_at(mission, start) != Vector3.INF, "%s: the squad starts on the floor" % label)
	var missed: Array[String] = []
	for marker: Node3D in mission.hostile_spawns.get_children():
		if not _reaches(mission, start, marker.global_position):
			missed.append("spot %s" % marker.name)
	for doorway: Node3D in mission.get_tree().get_nodes_in_group(&"doorways"):
		var normal: Vector3 = doorway.normal()
		for side: float in [1.0, -1.0]:
			var at: Vector3 = doorway.global_position + normal * side * 0.9
			# An outside door's outer side is the yard, also walkable.
			if not _reaches(mission, start, at):
				missed.append("%s side %d" % [doorway.name, side])
	_expect(missed.is_empty(), "%s: the navmesh reaches every spot and doorway %s" % [label, missed])
	# One wall line split in two by float error built its doors twice: a team
	# breached one and flashed through the other, still shut.
	var doubled: Array[String] = []
	var doorways: Array = mission.get_tree().get_nodes_in_group(&"doorways")
	for i in doorways.size():
		for j in range(i + 1, doorways.size()):
			if (doorways[i] as Node3D).global_position.distance_to((doorways[j] as Node3D).global_position) < 0.3:
				doubled.append(str((doorways[i] as Node3D).global_position))
	_expect(doubled.is_empty(), "%s: one doorway in each opening %s" % [label, doubled])
	_expect(mission.hostiles.size() == 7, "%s: seven people placed" % label)


func _reaches(mission: Node3D, from: Vector3, to: Vector3) -> bool:
	var path: PackedVector3Array = _nav.path(mission, from, to)
	return path.size() > 0 and Vector2(path[-1].x, path[-1].z).distance_to(Vector2(to.x, to.z)) < 0.6


func _load() -> Node3D:
	var mission: Node3D = (load("res://scenes/mission/maps/mout_house.tscn") as PackedScene).instantiate()
	var ready := [false]
	mission.started.connect(func() -> void: ready[0] = true)
	root.add_child(mission)
	var deadline := Time.get_ticks_msec() + 20000
	while not ready[0] and Time.get_ticks_msec() < deadline:
		await physics_frame
	if not ready[0]:
		_expect(false, "TIMEOUT: the mission never started")
		mission.queue_free()
		return null
	return mission


func _unload(mission: Node3D) -> void:
	mission.queue_free()
	await process_frame
	await process_frame
