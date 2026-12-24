extends SceneTree
## Plays raids the way a player does, sending the whole team from room to room,
## and measures how good the CQB is. Same seeds every time, so changes can be
## compared.
##   godot4 --headless --fixed-fps 60 -s tools/cqb_audit.gd -- gang_bar gang_suppression 3 [first seed] [quiet|loud|rush] [tactics]
## One CQB line per raid and a TOTAL with:
## - lost, hurt: operators killed, damage taken
## - funnel: seconds somebody stood still in a doorway into an unchecked room
## - through: seconds from a metre short of the door to 0.8 m past it, going in
## - door hits: rounds taken in that stretch, per raid
## - gap: seconds from the first man in to the second
## - alone: seconds somebody was the only one in an unchecked room
## - open: share of the time that a dangerous angle in view had no gun on it
## - left: seconds such an angle had been open for over LEFT_AFTER: not just a turn
##   in progress, nobody was seeing to it
## - ready: how far up the gun was (0-1) as people came through the door, those taking
##   a corner (one and two, going in loud) / everyone else. "-": nobody did
## - first: share of fights in which we fired first
## - bunched: seconds two people stood closer than 0.6 m (door: of it, with one
##   of them within 1.5 m of a doorway). With AUDIT_TRACE_BUNCH set in the
##   environment, each new pair is printed: who, doing what, heading where.
## - crossed: seconds a gun up pointed at a teammate within 4 m
## - ours: rounds that hit a teammate

const APPROACHES := {"quiet": 1, "loud": 2, "rush": 3}
const LIMIT := 60 * 300
const LEFT_AFTER := 1.2

var _sum := {}
## What they were doing meanwhile: measure -> { doing: times }.
var _why := {}
## Pairs bunched at the last sample (AUDIT_TRACE_BUNCH: each new one is printed).
var _bunching := {}
## Doorway -> how long nobody has had a gun on it.
var _open_for := {}
## Unit -> when he came within a metre of the door he's going in by.
var _at_door := {}


func _initialize() -> void:
	_run.call_deferred()


func _add(key: String, amount: float) -> void:
	_sum[key] = _sum.get(key, 0.0) + amount


func _ready(which: String) -> String:
	var count: float = _sum.get("readies" + which, 0.0)
	return "%.2f" % (_sum["ready" + which] / count) if count > 0.0 else "-"


func _because(key: String, units: Array) -> void:
	for unit in units:
		var doing: String = unit.brain.current_label()
		_why.get_or_add(key, {})[doing] = _why[key].get(doing, 0) + 1


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var gs := root.get_node("GameState")
	var contract = load("res://resources/contracts/%s.tres" % args[1])
	var first := int(args[3]) if args.size() > 3 else 0
	var approach: int = APPROACHES[args[4]] if args.size() > 4 else 2
	for trial in range(first, first + int(args[2])):
		seed(2000 + trial)
		gs.new_campaign()
		gs.rng.seed = 2000 + trial
		gs.autoplay = false
		gs.contracts_completed = 1
		gs.tier = contract.required_tier
		gs.sign_contract(contract)
		while gs.roster.size() < 4:
			gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
		for op in gs.roster:
			op.set_stat(&"tactics", int(args[5]) if args.size() > 5 else 60)
		var mission = load("res://scenes/mission/maps/%s.tscn" % args[0]).instantiate()
		var won := []
		mission.finished.connect(func(success: bool) -> void: won.append(success))
		root.add_child(mission)
		await mission.started
		await _play(mission, approach, won, args[0], trial)
		paused = false
		mission.queue_free()
		await process_frame
	var runs: float = _sum.runs
	print("TOTAL %s %s won %d/%d lost %d hurt %.0f time %.0f | funnel %.1f through %.2f door hits %.1f gap %.2f alone %.1f open %.0f%% left %.1f ready %s/%s first %.0f%% bunched %.1f (door %.1f) crossed %.1f ours %d" % [args[0],
		args[4] if args.size() > 4 else "loud", _sum.get("won", 0), runs, _sum.get("lost", 0), _sum.get("hurt", 0) / runs, _sum.time / runs,
		_sum.get("funnel", 0) / runs, _sum.get("through", 0) / maxf(1, _sum.get("throughs", 0)), _sum.get("door hits", 0) / runs, _sum.get("gap", 0) / maxf(1, _sum.get("gaps", 0)), _sum.get("alone", 0) / runs,
		100.0 * _sum.get("open", 0) / maxf(1, _sum.get("near", 0)), _sum.get("left", 0) / runs, _ready("0"), _ready("1"), 100.0 * _sum.get("ours", 0) / maxf(1, _sum.get("fights", 0)),
		_sum.get("bunched", 0) / runs, _sum.get("door bunched", 0) / runs, _sum.get("crossed", 0) / runs, _sum.get("blue", 0)])
	for key in _why:
		var doing: Array = _why[key].keys()
		doing.sort_custom(func(a, b) -> bool: return _why[key][a] > _why[key][b])
		print("WHY %s %s: %s" % [args[0], key, ", ".join(doing.slice(0, 9).map(func(d): return "%s %d" % [d, _why[key][d]]))])
	quit()


func _play(mission, approach: int, won: Array, map: String, trial: int) -> void:
	var ops: Array = mission.operators
	var squad = mission.squad_command
	squad.select(ops)
	var rooms := get_nodes_in_group("rooms")
	var doorways := get_nodes_in_group("doorways")
	var tried := {}
	var entered := {}  # room -> time the first man went in, then -1 once the second has
	var fight := {at = -100.0}
	var clock := [0.0]
	var on_shot := func(shooter) -> void:
		if clock[0] - fight.at > 5.0:
			_add("fights", 1)
			_add("ours", float(shooter.team == 0))
			if shooter.team != 0:
				_on_caught(shooter, map, trial)
		fight.at = clock[0]
	root.get_node("Events").gunfire.connect(on_shot)
	for unit in ops:
		unit.died.connect(_on_death.bind(unit, map, trial))
		unit.damaged.connect(func(amount, source) -> void:
			if _at_door.has(unit):
				_add("door hits", 1)
			if source and source.team == 0:
				_add("blue", 1)
				print("BLUE %s %d by %s doing %s nerve %d, %.0f damage" % [map, trial, source.data.callsign, source.brain.current_label(), source.nerve.stage, amount]))
	var idle := 0
	var frame := 0
	while won.is_empty() and frame < LIMIT:
		await physics_frame
		frame += 1
		clock[0] = frame / 60.0
		var up: Array = ops.filter(func(u): return not u.is_dead)
		if up.all(func(u): return u.cqb_task.is_empty() and not u.has_order and u.door_job.is_empty() and not u.perception.has_visible_enemy()):
			idle += 1
		else:
			idle = 0
		if idle > 45 and not up.is_empty():
			idle = 0
			_next(mission, up, rooms, tried, approach)
		if frame % 6 == 0:
			_sample(mission, up, rooms, doorways, entered, clock[0])
	root.get_node("Events").gunfire.disconnect(on_shot)
	if won.is_empty():
		print("  entries ", mission.cqb.describe(), " not clear ", rooms.filter(func(r): return not mission.clearance.is_clear(r)).map(func(r): return "%s %.2f" % [r.display_name, mission.clearance.room_progress(r)]))
		for unit in ops + mission.hostiles:
			if unit.in_play():
				print("  STUCK? ", unit.team, " ", unit.data.callsign, " ", unit.brain.current_label(), " ", unit.global_position.snappedf(0.1), " order ", unit.has_order, " task ", unit.cqb_task.get("kind", ""),
					" ", unit.cqb_task.get("point", Vector3.INF), " custody ", unit.custody, " room ", unit.room_at().display_name if unit.room_at() else "-", " door job ", not unit.door_job.is_empty(), " v ", snappedf(unit.get_real_velocity().length(), 0.01))
	var dead: int = ops.filter(func(u): return u.is_dead).size()
	var hurt := 0.0
	for unit in ops:
		hurt += 100.0 - maxf(unit.health, 0.0)
	_add("runs", 1)
	_add("won", float(won == [true]))
	_add("lost", dead)
	_add("hurt", hurt)
	_add("time", frame / 60.0)
	print("CQB %s %d %s %.0fs lost %d damage %.0f" % [map, trial, "won" if won == [true] else "LOST" if won else "UNFINISHED", frame / 60.0, dead, hurt])


## The nearest room that isn't clear, the way a right-click sends them.
func _next(mission, up: Array, rooms: Array, tried: Dictionary, approach: int) -> void:
	var squad = mission.squad_command
	var lead = up[0].fire_team.leader() if up[0].fire_team else up[0]
	var best = null
	var least := INF
	for room in rooms:
		if mission.clearance.is_clear(room):
			continue
		var length: float = squad._path_length(squad._path(lead.global_position, room.floor_point(squad.get_world_3d().navigation_map))) + 30.0 * tried.get(room, 0)
		if length < least:
			least = length
			best = room
	if best == null:
		best = rooms.pick_random()
	tried[best] = tried.get(best, 0) + 1
	squad.select(up)
	var map: RID = squad.get_world_3d().navigation_map
	var point: Vector3 = best.floor_point(map)
	for group in squad._order_groups():
		squad._give(group, [point] as Array[Vector3], false, best, point if best.hallway else Vector3.INF, null, approach)


func _sample(mission, up: Array, rooms: Array, doorways: Array, entered: Dictionary, now: float) -> void:
	for room in rooms:
		if mission.clearance.is_clear(room):
			entered.erase(room)
			continue
		var inside: int = up.filter(func(u): return room.contains_point(u.global_position)).size()
		if inside == 0:
			if entered.get(room, 0.0) != -1.0:
				entered.erase(room)
			continue
		if not entered.has(room):
			entered[room] = now
		if inside == 1 and entered[room] != -1.0 and up.size() > 1:
			_add("alone", 0.1)
			_because("alone", up)
		elif inside > 1 and entered[room] >= 0.0:
			_add("gap", now - entered[room])
			_add("gaps", 1)
			entered[room] = -1.0
	var now_bunched := {}
	for i in up.size():
		var unit = up[i]
		for j in range(i + 1, up.size()):
			if unit.global_position.distance_to(up[j].global_position) < 0.6:
				_add("bunched", 0.1)
				_because("bunched", [unit, up[j]])
				for doorway in doorways:
					if Flat.distance(unit.global_position, doorway.global_position) < 1.5 or Flat.distance(up[j].global_position, doorway.global_position) < 1.5:
						_add("door bunched", 0.1)
						_note("door bunched how", "%s %s" % [unit.brain.current_label(), up[j].brain.current_label()])
						break
				var still: bool = unit.get_real_velocity().length() < 0.2 and up[j].get_real_velocity().length() < 0.2
				var pair := [unit.brain.current_label(), up[j].brain.current_label()]
				pair.sort()
				_note("bunched how", "%s %s" % [" + ".join(pair), "standing" if still else "moving"])
				var key := "%d-%d" % [unit.get_instance_id(), up[j].get_instance_id()]
				if OS.has_environment("AUDIT_TRACE_BUNCH") and not _bunching.has(key):
					print("BUNCH t%.1f %s (%s, to %s, v%.1f) + %s (%s, to %s, v%.1f) at %s, %.2f m" % [now, unit.data.callsign, unit.brain.current_label(), _goal(unit), unit.get_real_velocity().length(),
							up[j].data.callsign, up[j].brain.current_label(), _goal(up[j]), up[j].get_real_velocity().length(), unit.global_position.snapped(Vector3.ONE * 0.1), unit.global_position.distance_to(up[j].global_position)])
				now_bunched[key] = true
		var task: Dictionary = unit.cqb_task
		if task.get("kind", "") == "enter" and not task.has("through"):
			var past: float = (unit.global_position - task.doorway.global_position).dot(task.into)
			if past > -1.0 and not _at_door.has(unit):
				_at_door[unit] = now
			elif past > 0.8 and _at_door.has(unit):
				task.through = true
				_add("through", now - _at_door[unit])
				_add("throughs", 1)
				_at_door.erase(unit)
		elif _at_door.has(unit):
			_at_door.erase(unit)
		if task.get("kind", "") == "enter" and not task.has("audited") and (unit.global_position - task.doorway.global_position).dot(task.into) > 0.0:
			task.audited = true
			var which := "0" if task.corner != Vector3.INF else "1"
			_add("ready" + which, unit.weapon.readiness)
			_add("readies" + which, 1)
		if unit.weapon.readiness > 0.6:
			for mate in up:
				if mate != unit and mate.global_position.distance_to(unit.global_position) < 4.0 and unit.is_facing(mate.global_position, 7.0):
					_add("crossed", 0.1)
	_bunching = now_bunched
	var seen := {}
	for doorway in doorways:
		for unit in up:
			if doorway.global_position.distance_to(unit.global_position) < 0.75 and not doorway.has_closed_door() and unit.get_real_velocity().length() < 0.3:
				if [doorway.room_positive, doorway.room_negative].any(func(r): return r and not mission.clearance.is_clear(r)):
					_add("funnel", 0.1)
					_because("funnel", [unit])
			var angles = mission.clearance.angles
			if doorway.global_position.distance_to(unit.global_position) < 7.0 and angles.leads_to_danger(doorway, unit.global_position) \
					and angles.sees_door(unit, unit.eye_position(), doorway):
				seen[doorway] = true
	for doorway in doorways:
		if not seen.has(doorway):
			_open_for.erase(doorway)
	for doorway in seen:
		_add("near", 1)
		if not up.any(func(u): return u.is_facing(doorway.global_position, 20.0) and mission.clearance.angles.sees_door(u, u.eye_position(), doorway)):
			_add("open", 1)
			var could: Array = up.filter(func(u): return mission.clearance.angles.sees_door(u, u.eye_position(), doorway))
			_because("open", could)
			_open_for[doorway] = _open_for.get(doorway, 0.0) + 0.1
			if _open_for[doorway] > LEFT_AFTER:
				_add("left", 0.1)
				for unit in could:
					_note("left", "%s, %s" % [unit.brain.current_label(), _excuse(unit, doorway)])
		else:
			_open_for.erase(doorway)


## Where he's heading: his CQB task's point, else his path's end.
func _goal(unit) -> String:
	var at: Vector3 = unit.cqb_task.get("point", unit.nav_agent.target_position)
	return "%s%s" % [at.snapped(Vector3.ONE * 0.1), " slot %d" % unit.cqb_task.slot if unit.cqb_task.has("slot") else ""]


func _note(key: String, what: String) -> void:
	_why.get_or_add(key, {})[what] = _why[key].get(what, 0) + 1


## What someone who could watch this door has instead.
func _excuse(unit, doorway) -> String:
	if unit.perception.has_visible_enemy():
		return "enemy in sight"
	var point: Vector3 = unit.perception.angle_point
	if point == Vector3.INF:
		return "no angle"
	if point.distance_to(doorway.global_position) < 1.3:
		return "picked it, not aiming there"
	if unit.is_facing(point, 20.0):
		return "on another angle"
	return "looking elsewhere"


## A hostile opened a fight: what the man he shot at was doing.
func _on_caught(shooter, map: String, trial: int) -> void:
	var who = shooter.perception.best_target()
	if who == null:
		return
	var contacts: Dictionary = who.perception.contacts
	var seen: bool = contacts.has(shooter) and contacts[shooter].visible
	print("CAUGHT %s %d %s doing %s, shooter %s lvl %d at %.1f m, %s of %.2fs, facing %d off, gun %.1f%s, he'd seen him for %.2f" % [map, trial, who.data.callsign,
		who.brain.current_label(), shooter.brain.current_label(), shooter.data.level, who.global_position.distance_to(shooter.global_position),
		"seen for %.2fs" % (who.time - contacts[shooter].first_seen) if seen else "NOT SEEN", who.data.reaction_time(),
		rad_to_deg(who.facing().angle_to((shooter.global_position - who.global_position) * Vector3(1, 0, 1))), who.weapon.readiness, " busy" if who.weapon.is_busy() else "",
		shooter.time - shooter.perception.contacts[who].first_seen])


func _on_death(unit, killer, who, map: String, trial: int) -> void:
	if killer == null or who == null:
		return
	var contacts: Dictionary = who.perception.contacts
	var seen: bool = contacts.has(killer) and contacts[killer].visible
	print("DEATH %s %d %s doing %s, killer %s at %.1f m, %s, facing %d off, hit %s, ammo %d%s" % [map, trial, who.data.callsign, who.brain.current_label(),
		killer.brain.current_label(), who.global_position.distance_to(killer.global_position),
		"seen for %.1fs" % (who.time - contacts[killer].first_seen) if seen else "NOT SEEN",
		rad_to_deg(who.facing().angle_to((killer.global_position - who.global_position) * Vector3(1, 0, 1))), who.wounds.summary(), who.weapon.ammo, " busy" if who.weapon.is_busy() else ""])
