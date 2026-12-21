extends SceneTree
## Who wins at the MOUT house (live fire): one run of a squad of a given Tactics
## level against a number of gunmen, the AI commander in charge. Prints the
## result; run it over a few seeds to see the odds.
##   godot4 --headless --fixed-fps 60 -s tools/odds_test.gd -- [level 0-4] [operators] [hostiles] [seed] [enemy level 0-4] [matched]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.tactics_level = int(args[0]) if args.size() > 0 else 0
	practice.squad_size = int(args[1]) if args.size() > 1 else 4
	practice.hostile_count = int(args[2]) if args.size() > 2 else 7
	practice.seed_override = int(args[3]) if args.size() > 3 else 1
	practice.enemy_level = int(args[4]) if args.size() > 4 else 0
	practice.matched_gear = args.size() > 5 and args[5] == "matched"
	seed(practice.seed_override)
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	# Why each operator died: where the shot came from against where he and
	# his mates were looking, what he was doing.
	for op in mission.operators:
		op.died.connect(func(dead, killer) -> void:
			if killer == null or not is_instance_valid(killer):
				print("  DEATH %s: no killer (bled out?)  %s" % [dead.data.callsign, dead.activity()])
				return
			var off := rad_to_deg(Vector2(dead.facing().x, dead.facing().z).angle_to(Vector2(killer.global_position.x - dead.global_position.x, killer.global_position.z - dead.global_position.z)))
			var covered: int = mission.operators.filter(func(m): return m != dead and not m.is_dead and m.is_facing(killer.global_position, 25.0) and m.perception.has_line_of_sight(m.eye_position(), killer.eye_position())).size()
			var seen = dead.perception.contacts.get(killer)
			var saw := "never saw him" if seen == null else "saw him %.1f s (visible %s)" % [dead.time - seen.first_seen, seen.visible]
			var angle: Vector3 = dead.perception.angle_point
			var watching := "-" if angle == Vector3.INF else "%.0f deg off" % rad_to_deg(Vector2(angle.x - dead.global_position.x, angle.z - dead.global_position.z).angle_to(Vector2(killer.global_position.x - dead.global_position.x, killer.global_position.z - dead.global_position.z)))
			print("    %s, angle pick %s the killer, room cleared %s" % [saw, watching, killer.room_at().name + " %.0f%%" % (100.0 * mission.get_tree().get_first_node_in_group(&"clearance_map").room_progress(killer.room_at())) if killer.room_at() else "-"])
			var room = dead.room_at()
			var where = killer.room_at()
			print("  DEATH %s (%s, task %s, in %s) by %s %.1f m away in %s: %.0f deg off his gun, %d mates on the killer, killer hidden %s, still %s" % [dead.data.callsign, dead.activity(), dead.cqb_task.get("kind", "-"),
				room.name if room else "-", killer.data.callsign, dead.global_position.distance_to(killer.global_position), where.name if where else "-", absf(off), covered,
				killer.crouching, killer.get_real_velocity().length() < 0.3]))
	var clock := 0.0
	while clock < 300.0 and not mission._finished:
		await physics_frame
		clock += 1.0 / 60.0
	var won: bool = mission.alive_hostiles() == 0
	print("ODDS %s vs %s enemies %dv%d seed %d: %s in %.0f s, operators lost %d, hostiles left %d" % [practice.TACTICS_LEVELS[practice.tactics_level].name,
		practice.TACTICS_LEVELS[practice.enemy_level].name, mission.operators.size(), mission.hostiles.size(), practice.seed_override, "WON" if won else "LOST" if mission._finished else "UNFINISHED",
		clock, mission.operators.filter(func(u): return u.is_dead).size(), mission.alive_hostiles()])
	quit(0)
