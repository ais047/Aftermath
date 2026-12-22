extends SceneTree
## The AI commander plays a mission on its own, with the HUD up as a player
## would have it: does it clear the place, and how long does it take?
##   godot4 --headless --fixed-fps 60 -s tools/commander_test.gd -- [mout|raid|map|takeover] [operators or map index] [hostiles]
## mout: the MOUT test house (practice run). raid: the first contract's map.
## map N: a full squad on gang_suppression's map N (1: the chop shop, whose
## Store can't be cleared all the way, so the commander has to give up on it).
## takeover: the MOUT house; the player gives an order at once, so the AI stands
## down and nobody clears anything for 40 s; then Y hands it back.
## house SIZE JOB SEED: a generated MOUT house (HouseBlueprints.Size, the
## PracticeRun.Job index), four operators, as many people as the job brings.

const LIMIT := 300.0

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var where: String = args[0] if args.size() > 0 else "mout"
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	gs.tutorial_done = true
	var scene := "res://scenes/mission/maps/mout_house.tscn"
	if where == "mout" or where == "takeover":
		var practice = load("res://scenes/mission/practice_run.gd")
		practice.squad_size = int(args[1]) if args.size() > 1 else 4
		practice.hostile_count = int(args[2]) if args.size() > 2 else 3
	elif where == "house":
		var practice = load("res://scenes/mission/practice_run.gd")
		practice.squad_size = 4
		practice.hostile_count = 0
		practice.map_kind = 1
		practice.map_size = int(args[1]) if args.size() > 1 else 1
		practice.job = int(args[2]) if args.size() > 2 else 0
		practice.map_seed = int(args[3]) if args.size() > 3 else 1
		practice.seed_override = practice.map_seed
	elif where == "solo":
		# One operator alone on the chop shop (a squad that has lost everyone else).
		gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
		gs.funds = 100000
		gs.recruit()
		gs.squad.clear()
		gs.squad.append(gs.roster[0])
		scene = load("res://resources/contracts/gang_suppression.tres").maps[1]
	elif where == "map":
		# A full squad on one of gang_suppression's maps (args: its index).
		gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
		while gs.mission_squad().size() < gs.DEFAULT_SQUAD_SIZE:
			gs.funds = 100000
			gs.recruit()
		var contract = load("res://resources/contracts/gang_suppression.tres")
		scene = contract.maps[(int(args[1]) if args.size() > 1 else 0) % contract.maps.size()]
	else:
		gs.sign_contract(load("res://resources/contracts/county_narcotics.tres"))
		while gs.mission_squad().size() < gs.DEFAULT_SQUAD_SIZE:
			gs.funds = 100000
			gs.recruit()
		scene = gs.current_map()
	var mission = load(scene).instantiate()
	root.add_child(mission)
	await mission.started
	_expect(mission.commander != null, "the AI is in command")
	var clock := 0.0
	if where == "takeover":
		mission.squad_command.order_issued.emit(false)
		_expect(not mission.commander.active, "an order from the player puts the AI on hold")
		for i in 40 * 60:
			await physics_frame
		_expect(mission.clearance.progress() < 0.3 and not mission._finished, "and it gives no orders while on hold")
		print("  after 40 s on hold: cleared %d%%" % roundi(mission.clearance.progress() * 100.0))
		mission.commander.set_active(true)
	while clock < LIMIT and not mission._finished:
		await physics_frame
		clock += 1.0 / 60.0
		if where == "map" and int(clock * 60) % 600 == 0:
			var op = mission.operators[0]
			print("  t%.0f %s at %s: %s, order %s, teams %d, cleared %d%%, hostiles %s" % [clock, scene.get_file(), op.global_position.snapped(Vector3.ONE * 0.1), op.activity(), op.has_order,
				mission.coordinator.teams.size(), roundi(mission.clearance.progress() * 100.0), mission.hostiles.map(func(h): return "%s%s" % [h.global_position.snapped(Vector3.ONE), " z" if h.dormant else ""])])
		if where == "mout" and args.size() > 3 and int(clock * 60) % 300 == 0:
			print("  t%.0f %s teams %s" % [clock, mission.cqb.describe(), mission.coordinator.teams.map(func(t): return "%s:%s" % [t.name, t.leader().activity() if t.leader() else "-"])])
	if where == "house":
		print("  %s, %d people, %s" % [mission.location_name, mission.hostiles.size(), mission.hostiles.map(func(h): return "%s %s" % [h.data.callsign, "cuffed" if h.custody == 4 else "dead" if h.is_dead else str(h.custody)])])
	var left: int = mission.alive_hostiles()
	if not mission._finished:
		var c = mission.commander
		print("  commander active %s, rooms left %d %s, known %d, jobs %s" % [c.active, c._rooms_left(), c._rooms.filter(func(r): return not mission.clearance.is_clear(r)).map(func(r): return "%s %d%% floor %s" % [r.name, roundi(mission.clearance.room_progress(r) * 100), r.floor_point(mission.get_world_3d().navigation_map)]), c._known_hostiles().size(), c._jobs.values()])
	print("COMMANDER %s: finished %s at %.0fs, hostiles left %d of %d, operators out %d of %d, teams %d" % [where, mission._finished, clock, left, mission.hostiles.size(),
		mission.operators.filter(func(u): return u.is_dead).size(), mission.operators.size(), mission.coordinator.teams.size()])
	_expect(mission._finished, "it plays the mission to the end without help")
	print("COMMANDER TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		print("WRONG: " + what)
		_failed = true
