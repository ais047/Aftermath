extends SceneTree
## Plays raids and counts the dumb things units do, so AI changes can be
## compared. Same seeds every time.
##   godot4 --headless --fixed-fps 60 -s tools/ai_audit.gd -- gang_bar gang_suppression 3 [first seed] [tactics for the whole squad]
## Prints one AUDIT line per raid, a DEATH line per operator lost, and a TOTAL
## with, for each side:
## - dither: went back to the action it left less than a second ago (per minute)
## - retarget: swapped a target it could still see for another (per minute)
## - unwatched: seconds an enemy in view had nobody on him while two or more
##   were on another
## - stuck: seconds wanting to move and not moving, by what they were doing
## - idle: seconds with an enemy in view and no shot, by why

const STEP := 6
const STUCK_AFTER := 1.5

var _totals := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var gs := root.get_node("GameState")
	var contract = load("res://resources/contracts/%s.tres" % args[1])
	var summary := {wins = 0, dead = 0, hurt = 0.0, seconds = 0.0, runs = 0}
	var first := int(args[3]) if args.size() > 3 else 0
	for trial in range(first, first + int(args[2])):
		seed(1000 + trial)
		gs.new_campaign()
		gs.rng.seed = 1000 + trial
		gs.autoplay = true
		gs.contracts_completed = 1
		gs.tier = contract.required_tier
		if not gs.sign_contract(contract):
			print("AUDIT contract refused")
			break
		while gs.roster.size() < 4:
			gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
		if args.size() > 4:
			for op in gs.roster:
				op.set_stat(&"tactics", int(args[4]))
		var mission = load("res://scenes/mission/maps/%s.tscn" % args[0]).instantiate()
		var won := [false]
		mission.finished.connect(func(success: bool) -> void: won[0] = success)
		root.add_child(mission)
		await mission.started
		var all: Array = mission.operators + mission.hostiles
		var memory := {}
		for unit in all:
			memory[unit] = {label = "", left = "", left_at = -10.0, target = null, still = 0.0, shots = unit.weapon.ammo}
			if unit.team == 0:
				unit.died.connect(_on_death.bind(args[0], trial))
		var frames := 0
		while not mission._finished and frames < 14400:
			await physics_frame
			frames += 1
			if frames % STEP == 0:
				_sample(all, memory, STEP / 60.0)
		var dead: int = mission.operators.filter(func(u) -> bool: return u.is_dead).size()
		var hurt := 0.0
		for unit in mission.operators:
			hurt += 100.0 - maxf(unit.health, 0.0)
		summary.runs += 1
		summary.wins += int(won[0])
		summary.dead += dead
		summary.hurt += hurt
		summary.seconds += frames / 60.0
		print("AUDIT %s %d %s %ds lost %d damage %d" % [args[0], trial, "won" if won[0] else "FAILED" if mission._finished else "STALL", frames / 60, dead, hurt])
		if not mission._finished:
			for unit in all:
				if not unit.is_dead:
					print("  STALLED ", unit.team, " ", unit.data.callsign, " ", unit.brain.current_label(), " ", unit.global_position.snappedf(0.1), " custody ", unit.custody)
		paused = false
		mission.queue_free()
		await process_frame
	print("TOTAL ", JSON.stringify({map = args[0], summary = summary, sides = _totals}))
	quit()


func _on_death(unit, killer, map: String, trial: int) -> void:
	if killer == null:
		return
	var seen: bool = unit.perception.contacts.has(killer) and unit.perception.contacts[killer].visible
	print("DEATH %s %d %s doing %s, killer %s %.1f m, %s, facing %d deg off, hit in %s, shots left %d%s" % [map, trial, unit.data.callsign,
		unit.brain.current_label(), killer.brain.current_label(), unit.global_position.distance_to(killer.global_position),
		"in view %.1fs" % (unit.time - unit.perception.contacts[killer].first_seen) if seen else "NOT SEEN",
		rad_to_deg(unit.facing().angle_to((killer.global_position - unit.global_position) * Vector3(1, 0, 1))),
		unit.wounds.summary(), unit.weapon.ammo, " reloading" if unit.weapon.is_busy() else ""])


func _add(team: int, kind: String, key: String, amount: float) -> void:
	var side: String = "ops" if team == 0 else "hostiles"
	if not _totals.has(side):
		_totals[side] = {}
	if not _totals[side].has(kind):
		_totals[side][kind] = {}
	_totals[side][kind][key] = snappedf(_totals[side][kind].get(key, 0.0) + amount, 0.01)


func _sample(all: Array, memory: Dictionary, step: float) -> void:
	var on := {}
	for unit in all:
		if unit.is_dead or unit.dormant or not unit.in_play() or not unit.is_threat():
			continue
		var own: Dictionary = memory[unit]
		var label: String = unit.brain.current.get_script().get_global_name() if unit.brain.current else "-"
		_add(unit.team, "time", "alive", step)
		if label != own.label:
			# (Hold between two waypoints of the route is fine.)
			if label == own.left and unit.time - own.left_at < 1.0 and not (own.label == "HoldAction" and label == "FollowOrderAction"):
				_add(unit.team, "dither", "%s<>%s" % [own.label, label], 1)
			own.left = own.label
			own.left_at = unit.time
			own.label = label
		if unit.brain.get("mind") and unit.brain.mind.reason != own.get("reason", ""):
			own.reason = unit.brain.mind.reason
			if " > " in own.reason:
				var who := RegEx.create_from_string("^\\S+ is down").sub(own.reason, "mate is down")
				_add(unit.team, "decided", who, 1)
		# Wants to move, and isn't.
		var pausing: bool = unit.nerve.stagger > 0.0 or unit.nerve.hesitate > 0.0 or unit.is_down() or unit.is_stunned() \
			or not unit.door_job.is_empty() or unit.is_waiting_on_weapon()
		if not unit.has_arrived() and not pausing and unit.get_real_velocity().length() < 0.2:
			own.still += step
			if own.still >= STUCK_AFTER:
				_add(unit.team, "stuck", unit.brain.current_label(), step)
		else:
			own.still = 0.0
		var target = unit.perception.best_target()
		if target:
			var old = own.target
			if old and is_instance_valid(old) and old != target and old.is_threat() and unit.perception.contacts.has(old) \
					and unit.perception.contacts[old].visible:
				_add(unit.team, "retarget", "n", 1)
			own.target = target
			if not on.has(target):
				on[target] = []
			on[target].append(unit)
			var weapon = unit.weapon
			var why := ""
			if label != "EngageAction":
				why = "doing " + label
			elif weapon.is_busy():
				why = "reload or switch"
			elif weapon.line_blocked:
				why = "teammate in line"
			elif unit.nerve.stagger > 0.0:
				why = "staggered"
			elif not unit.is_facing(target.global_position, 12.0):
				why = "turning"
			elif weapon._aim_time < weapon.weapon.ready_time:
				why = "raising gun"
			elif weapon.hit_chance(target) < weapon.MIN_HIT_CHANCE:
				why = "hopeless shot"
			_add(unit.team, "idle", why if why else "shooting", step)
		elif unit.perception.has_visible_enemy():
			_add(unit.team, "idle", "reacting", step)
	for target in on:
		if on[target].size() < 2:
			continue
		for other in all:
			if other.team != target.team or other == target or on.has(other) or not other.is_threat():
				continue
			if on[target].any(func(u) -> bool: return u.perception.contacts.has(other) and u.perception.contacts[other].visible):
				_add(1 - target.team, "unwatched", "s", step)
