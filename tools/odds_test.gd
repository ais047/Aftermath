extends SceneTree
## Who wins at the MOUT house (live fire): one run of a squad of a given Tactics
## level against a number of gunmen, the AI commander in charge. Prints the
## result; run it over a few seeds to see the odds. Also how each side fought
## (FIGHT, PAIRS, FOUND lines, below), for comparing levels on the same seeds.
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
	# How each side fights (FIGHT lines): seconds with an enemy in sight, and of
	# those, frozen (down, winded, reeling, flinching, stunned), gun busy, gun
	# off him, shaken (pinned or broken); rounds and hits. Per pair who saw the
	# other first and who hit first (PAIRS). What operators were doing when a
	# fight found them (FOUND).
	var sides := {ops = _side(), foes = _side()}
	var pairs := {}  # "a|b" -> {saw, hit}
	var found := {}
	var in_contact := {}
	var seen_at := {}  # "a>b" -> when a first saw b
	var shot_at := {}  # "a>b" -> a's first round with b his target
	var target_at := {}  # "a>b" -> when b first became a's target (reaction done, cleared to fire)
	var on_at := {}  # "a>b" -> when a's gun first came within 10 degrees of b
	# Between having him as the target and the first round at him: which of
	# try_fire's gates held it up, in seconds (BLOCK lines).
	var blocks := {ops = {}, foes = {}}
	var held := {ops = 0.0, foes = 0.0}  # s holding fire on an armed man in sight, past reaction
	for unit in mission.operators + mission.hostiles:
		var side: Dictionary = sides.ops if unit in mission.operators else sides.foes
		unit.weapon.fired.connect(func(_w) -> void:
			side.fired += 1
			var target = unit.perception.best_target()
			if target != null:
				var key := "%s>%s" % [unit.get_instance_id(), target.get_instance_id()]
				if not shot_at.has(key):
					shot_at[key] = unit.time)
		unit.damaged.connect(func(_amount, source) -> void:
			if source == null or not is_instance_valid(source) or source.team == unit.team:
				return
			(sides.ops if source in mission.operators else sides.foes).hits += 1
			var key := _pair(source, unit, mission)
			if not pairs.has(key):
				pairs[key] = {saw = "", hit = ""}
			if pairs[key].hit == "":
				pairs[key].hit = "ops" if source in mission.operators else "foes")
	var clock := 0.0
	var dt := 1.0 / 60.0
	while clock < 300.0 and not mission._finished:
		await physics_frame
		clock += dt
		for unit in mission.operators + mission.hostiles:
			if unit.is_dead or not unit.in_play():
				continue
			var ours: bool = unit in mission.operators
			var side: Dictionary = sides.ops if ours else sides.foes
			for contact in unit.perception.contacts.values():
				if contact.visible and is_instance_valid(contact.unit) and not contact.unit.is_dead:
					var key := _pair(unit, contact.unit, mission)
					if not pairs.has(key):
						pairs[key] = {saw = "", hit = ""}
					if pairs[key].saw == "":
						pairs[key].saw = "ops" if ours else "foes"
					var mine := "%s>%s" % [unit.get_instance_id(), contact.unit.get_instance_id()]
					if not seen_at.has(mine):
						seen_at[mine] = unit.time
					if not on_at.has(mine) and unit.is_facing(contact.unit.global_position, 10.0):
						on_at[mine] = unit.time
					if unit.time - contact.first_seen >= unit.perception.reaction_to(contact) and unit.perception.counts(contact.unit) \
							and not unit.perception._may_engage(contact):
						held["ops" if ours else "foes"] += dt
			var aimed = unit.perception.best_target()
			if aimed != null:
				var picked := "%s>%s" % [unit.get_instance_id(), aimed.get_instance_id()]
				if not target_at.has(picked):
					target_at[picked] = unit.time
				if not shot_at.has(picked):
					var gate := _gate(unit, aimed)
					var book: Dictionary = blocks["ops" if ours else "foes"]
					book[gate] = book.get(gate, 0.0) + dt
			var enemy = unit.perception.nearest_visible_enemy()
			var sees: bool = enemy != null
			if ours and sees and not in_contact.get(unit, false):
				var doing: String = unit.brain.current_label()
				found[doing] = found.get(doing, 0) + 1
			in_contact[unit] = sees
			if not sees:
				continue
			side.contact += dt
			if unit.is_down():
				side.down += dt
			elif unit.wounds.is_winded():
				side.winded += dt
			elif unit.wounds.is_reeling():
				side.reel += dt
			elif unit.is_stunned():
				side.stunned += dt
			elif unit.nerve.stagger > 0.0:
				side.stagger += dt
			elif unit.weapon.is_busy():
				side.busy += dt
			elif not unit.is_facing(enemy.global_position, 30.0):
				side.off += dt
			if unit.nerve.stage >= 2:
				side.shaken += dt
	var won: bool = mission.alive_hostiles() == 0
	print("ODDS %s vs %s enemies %dv%d seed %d: %s in %.0f s, operators lost %d, hostiles left %d" % [practice.TACTICS_LEVELS[practice.tactics_level].name,
		practice.TACTICS_LEVELS[practice.enemy_level].name, mission.operators.size(), mission.hostiles.size(), practice.seed_override, "WON" if won else "LOST" if mission._finished else "UNFINISHED",
		clock, mission.operators.filter(func(u): return u.is_dead).size(), mission.alive_hostiles()])
	for name in sides:
		var side: Dictionary = sides[name]
		print("FIGHT %s contact %.1f down %.1f winded %.1f reel %.1f stunned %.1f stagger %.1f busy %.1f off %.1f shaken %.1f fired %d hits %d" % [name,
			side.contact, side.down, side.winded, side.reel, side.stunned, side.stagger, side.busy, side.off, side.shaken, side.fired, side.hits])
	var tally := {ops_saw = 0, foes_saw = 0, ops_hit = 0, foes_hit = 0}
	for key in pairs:
		if pairs[key].saw != "":
			tally[pairs[key].saw + "_saw"] += 1
		if pairs[key].hit != "":
			tally[pairs[key].hit + "_hit"] += 1
	print("PAIRS saw first: ops %d foes %d  hit first: ops %d foes %d" % [tally.ops_saw, tally.foes_saw, tally.ops_hit, tally.foes_hit])
	print("FOUND %s" % found)
	# Seeing him to the first round at him, for pairs where it came to that.
	var delays := {ops = [], foes = []}
	var parts := {ops = [0.0, 0.0, 0.0, 0], foes = [0.0, 0.0, 0.0, 0]}  # to target, to gun on, to shot (from seen), count
	for key in shot_at:
		if seen_at.has(key):
			var shooter_id := int(key.split(">")[0])
			var side_name := "ops" if mission.operators.any(func(u): return u.get_instance_id() == shooter_id) else "foes"
			delays[side_name].append(shot_at[key] - seen_at[key])
			if target_at.has(key) and on_at.has(key):
				parts[side_name][0] += target_at[key] - seen_at[key]
				parts[side_name][1] += on_at[key] - seen_at[key]
				parts[side_name][2] += shot_at[key] - seen_at[key]
				parts[side_name][3] += 1
	for name in blocks:
		var book: Dictionary = blocks[name]
		print("BLOCK %s %s" % [name, " ".join(book.keys().map(func(k): return "%s=%.1f" % [k, book[k]]))])
	for name in parts:
		var n: int = maxi(parts[name][3], 1)
		print("PARTS %s n %d target %.2f gun_on %.2f shot %.2f" % [name, parts[name][3], parts[name][0] / n, parts[name][1] / n, parts[name][2] / n])
	for name in delays:
		var list: Array = delays[name]
		list.sort()
		var total := 0.0
		for d in list:
			total += d
		print("DELAY %s n %d mean %.2f median %.2f held %.1f" % [name, list.size(), total / maxf(list.size(), 1), list[list.size() / 2] if not list.is_empty() else 0.0, held[name]])
	quit(0)


## The first of WeaponHandler.try_fire's gates that stops him shooting `target`
## now, in its order ("ok": nothing does, it fires this frame or the next).
func _gate(unit, target) -> String:
	var w = unit.weapon
	if unit.nerve.stagger > 0.0 or unit.is_stunned() or unit.is_down() or unit.is_held() or unit.holding:
		return "frozen"
	if w.is_busy():
		return "busy"
	if w._cooldown > 0.0:
		return "cooldown"
	if w._aim_target != target or w._aim_time < w.ready_time() + w._careful_aim(target):
		return "aiming"
	if not unit.is_facing(target.global_position, 12.0):
		return "turning"
	if w._holding_fire(target) or w.is_hopeless(target):
		return "holding"
	if w.friend_in_line(target.global_position):
		return "friend_in_line"
	if not w.is_up():
		return "gun_not_up"
	if unit.is_trained() and w._recoil.length() * unit.global_position.distance_to(target.global_position) > w.SETTLE_WAIT:
		return "recoil"
	return "ok"


func _side() -> Dictionary:
	return {contact = 0.0, down = 0.0, winded = 0.0, reel = 0.0, stunned = 0.0, stagger = 0.0, busy = 0.0, off = 0.0, shaken = 0.0, fired = 0, hits = 0}


## One key per operator-hostile pair, whichever way round.
func _pair(a, b, mission) -> String:
	var op = a if a in mission.operators else b
	var foe = b if op == a else a
	return "%s|%s" % [op.get_instance_id(), foe.get_instance_id()]
