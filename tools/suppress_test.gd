extends SceneTree
## Two gunmen in a room laying fire through its open doorway at the stack: the
## team gets off the door, then flashes them (if it has a flashbang) or waits for
## the fire to die down, and goes in.
##   godot4 --headless --fixed-fps 60 -s tools/suppress_test.gd -- flash|noflash [trials] [trace]
## The door is already open. When the stack gets near they hear it and know
## where it will come from: the doorway, which they keep under fire.

## Seconds a trial may run.
const LIMIT := 90.0

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if not args.is_empty() else "flash"
	var trials := int(args[1]) if args.size() > 1 else 2
	var totals := {}
	for trial in trials:
		var result: Dictionary = await _trial(mode, trial)
		print("SUPPRESS %s %d: %s" % [mode, trial, result])
		for key in result:
			if result[key] is bool:
				totals[key] = totals.get(key, 0) + (1 if result[key] else 0)
			else:
				totals[key] = totals.get(key, 0.0) + result[key]
	print("SUPPRESS %s total over %d: %s" % [mode, trials, totals])
	_expect(totals.get("blind", 0.0) > 0.0, "the gunmen lay fire at where they last saw us")
	_expect(totals.get("backed_off", 0) == trials if mode == "flash" else totals.get("backed_off", 0) * 2 > trials, "under heavy fire at the door, the stack gets off it")
	if mode == "flash":
		_expect(totals.get("flashed_after", 0) == trials, "and flashes the room before going in")
	# Without a flash it's still a fight with two men who know they're coming.
	_expect(totals.get("taken", 0) == trials if mode == "flash" else totals.get("taken", 0) * 2 > trials, "and takes the room")
	print("SUPPRESS TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _trial(mode: String, trial: int) -> Dictionary:
	seed(40 + trial)
	# A fresh company each time: the dead of the last go are off the roster.
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	while gs.roster.size() < 4:
		gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	for hostile in mission.hostiles:
		hostile.set_dormant(true)
	var doorway = mission.get_node("Level/Doorways/Yard")
	var room = mission.get_node("Level/Rooms/Twinbedroom")
	var into: Vector3 = ((room.center() - doorway.global_position) * Vector3(1, 0, 1)).normalized()
	if into.dot(doorway.normal()) * doorway.normal().dot(into) < 0.0:
		into = -into
	var across: Vector3 = doorway.tangent()
	var map = mission.get_world_3d().navigation_map
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + trial
	var gunmen := []
	for side in [-0.9, 0.9]:
		var marker := Marker3D.new()
		mission.add_child(marker)
		# Back in the room, laying fire at the doorway rather than waiting on top of it.
		marker.global_position = NavigationServer3D.map_get_closest_point(map, doorway.global_position + into * 4.5 + across * side)
		var data = Recruitment.generate_hostile(rng, 0.6)
		data.composure = 75
		data.tactics = 60
		data.aim = 30
		var loadout = Recruitment.hostile_loadout(rng, 0.6)
		loadout.primary = load("res://resources/items/smg.tres")
		var unit = mission._spawn_unit(data, loadout, 1, marker)
		mission.hostiles.append(unit)
		unit.custody_changed.connect(mission._on_custody_changed)
		gunmen.append(unit)
	for frame in 5:
		await physics_frame
	for unit in gunmen:
		unit.notice_raid()
		unit.look_at_point(doorway.global_position)
	var heard := false
	for member in mission.operators:
		member.data.tactics = 70
		member.data.composure = 60
		member.loadout.primary = load("res://resources/items/smg.tres")
		member.loadout.utility.clear()
		if mode == "flash":
			member.loadout.utility.append(load("res://resources/items/flashbang.tres"))
	doorway.door_node.locked = false
	doorway.door_node.open(doorway.global_position + into)
	var squad = mission.squad_command
	squad.select(mission.operators.slice(0, 4))
	squad.order_through(doorway, false, 2)
	mission.cqb.notice_noise()
	var counts := {rounds = 0, blind = 0}
	for unit in gunmen:
		unit.weapon.fired.connect(func(_w) -> void:
			counts.rounds += 1
			if not unit.perception.has_visible_enemy():
				counts.blind += 1)
	var hurt := [0.0]
	for member in mission.operators:
		member.damaged.connect(func(amount, _source) -> void: hurt[0] += amount)
	var backed_off := false
	var first_fire := -1.0
	var flashed_after := false
	var clock := 0.0
	var flashes := 0
	while clock < LIMIT:
		await physics_frame
		clock += 1.0 / 60.0
		if first_fire < 0.0 and counts.rounds > 0:
			first_fire = clock
		if OS.get_cmdline_user_args().size() > 2 and int(clock * 60) % 60 == 0:
			print("  t%.0f %s | %s | %s" % [clock, mission.cqb.describe(), mission.operators.map(func(m): return "%s %s/%s d%.1f in%.1f" % [m.data.callsign.left(4), m.brain.current_label(), m.cqb_task.get("kind", ""), Flat.distance(m.global_position, doorway.global_position), m.incoming_fire()]), gunmen.map(func(g): return "%s see%s door%.1f" % [g.brain.current_label(), g.perception.has_visible_enemy(), doorway.fire_through()])])
		for member in mission.operators:
			if member.cqb_task.get("kind", "") == "withdraw":
				backed_off = true
			if not heard and member.in_play() and Flat.distance(member.global_position, doorway.global_position) < 3.0:
				# Footsteps outside: they know where he'll come from.
				heard = true
				for unit in gunmen:
					unit.perception.report_contact(member, doorway.global_position)
					unit.perception.contacts[member].last_sighted = unit.time
		for child in mission.operators[0].get_parent().get_children():
			if child.get_script() == load("res://scripts/fx/flashbang.gd") and not child.has_meta("counted"):
				child.set_meta("counted", true)
				flashes += 1
				if backed_off:
					flashed_after = true
		if gunmen.all(func(g): return not g.is_threat()):
			break
	var lost: int = mission.operators.filter(func(m): return m.is_dead).size()
	var result := {
		taken = gunmen.all(func(g): return not g.is_threat()),
		seconds = snappedf(clock, 0.1),
		rounds = counts.rounds,
		blind = counts.blind,
		hurt = snappedf(hurt[0], 1.0),
		lost = lost,
		backed_off = backed_off,
		flashes = flashes,
		flashed_after = flashed_after,
	}
	mission.queue_free()
	for frame in 3:
		await process_frame
	return result


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
