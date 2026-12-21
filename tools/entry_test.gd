extends SceneTree
## A team of two, three or four clears the MOUT house loudly with nobody home.
## Checks that the front two mirror each other into the corners, that dead
## angles are taken most dangerous first, that only those behind them cover, and
## that a flash and a hit wear off.
##   godot4 --headless --fixed-fps 60 -s tools/entry_test.gd -- [people 2-4] [pro]
## With "pro" the team has top Tactics (RoomEntry.PRO): number two sets up across a
## shut door when that side is safe, three and four stay put inside and cover.

## RoomEntry.Phase.HOLD. Naming the class here would compile it before the autoloads.
const HOLD := 5

var _failed := false
var _ranked := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var people := int(args[0]) if not args.is_empty() else 4
	var pro := args.size() > 1 and args[1] == "pro"
	var splits := 0
	var anchored := 0
	seed(7)
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	for hostile in mission.hostiles:
		hostile.set_dormant(true)
	for member in mission.operators:
		for stat in member.data.STATS:
			member.data.set_stat(stat, 60)
		if pro:
			member.data.set_stat(&"tactics", 90)
	if people == 4:
		await _check_status(mission)
	for extra in mission.operators.slice(people):
		extra.die(null)
	var team: Array = mission.operators.slice(0, people)
	var squad = mission.squad_command
	squad.select(team)
	var doors := {}
	for doorway in get_nodes_in_group("doorways"):
		doors[doorway.global_position.snapped(Vector3.ONE * 0.5)] = doorway
	for at in [Vector3(-4.5, 0, 6), Vector3.ZERO, Vector3(-3, 0, 2), Vector3(3, 0, -1)]:
		if at == Vector3.ZERO:
			# Professionals have kept up and are past that door already.
			if people == 4 and not pro:
				await _check_passing(mission)
			continue
		var doorway = doors[at]
		squad.order_through(doorway, false, 2)
		var goals := {}
		var was_split := false
		var strayed := {}
		var apart_for := 0
		var nearest := {}
		var seen := {}
		for frame in 3600:
			await physics_frame
			for entry in mission.cqb.entries:
				was_split = was_split or entry.split
				if entry.phase == HOLD and not entry.sweep:
					for unit in entry.members.slice(2):
						if unit.cqb_task.get("kind", "") == "clear":
							strayed[unit] = true
			var gaps: Array = team.map(func(m): return team.map(func(o): return INF if o == m else m.global_position.distance_to(o.global_position)).min())
			apart_for += int(gaps.max() > 8.0)
			for unit in team:
				seen[unit.activity()] = true
				if unit.cqb_task.get("kind", "") == "enter" and unit.cqb_task.corner != Vector3.INF:
					goals[unit] = unit.cqb_task.point
				if goals.has(unit):
					nearest[unit] = minf(nearest.get(unit, INF), unit.global_position.distance_to(goals[unit]))
				if people == 4 and not _ranked and unit.cqb_task.get("kind", "") in ["enter", "clear"]:
					_check_ranking(mission, unit)
				if unit.cqb_task.get("kind", "") == "clear" and mission.clearance.angles._assigned.has(unit):
					seen["angles"] = true
			if frame > 30 and team.all(func(m): return m.cqb_task.is_empty() and not m.has_order):
				break
		var apart := -INF
		if goals.size() == 2:
			var ways: Array = goals.values().map(func(p): return (p - doorway.global_position).normalized())
			apart = rad_to_deg(ways[0].angle_to(ways[1]))
		print("ENTRY %s corners %s reached %s apart %.0f deg  %s" % [at, goals.values().map(func(p): return p.snapped(Vector3.ONE * 0.1)),
			nearest.values().map(func(d): return snappedf(d, 0.1)), apart, seen.keys()])
		splits += int(was_split)
		if pro:
			print("PRO split ", was_split, ", went searching from behind: ", strayed.size(), ", strung out %.1f s" % (apart_for / 60.0))
			_expect(apart_for < 90, "nobody is left behind")
			anchored += int(seen.has("Hold centre") or seen.has("Cover") or seen.has("Hold angle"))
			_expect(strayed.size() <= 1, "number four stays put and covers")
		# The entrance hall is too narrow to have corners.
		if at.x > -4.0:
			_expect(goals.size() == 2, "the front two have a corner each")
			_expect(apart > 60.0, "they go opposite ways")
		_expect(nearest.values().all(func(d): return d < 0.8), "they get there")
		if people == 2:
			_expect(not seen.has("Hold angle") and not seen.has("Cover") and not seen.has("Cover stack"), "a pair just does the entry")
		else:
			_expect(seen.has("Cover stack"), "whoever is behind covers the stack")
	if people == 4:
		_expect(_ranked, "there was a choice of dead angles")
	if pro:
		_expect(splits > 0, "number two sets up across the door")
		_expect(anchored > 0, "those behind cover from just inside")
	print("ENTRY TEST %d %s" % [people, "FAILED" if _failed else "OK"])
	quit(1 if _failed else 0)


## Walking down the hall past the door to a room nobody has checked: someone
## holds it until the rest are past.
func _check_passing(mission) -> void:
	var file = mission.operators[0].fire_team
	var squad = mission.squad_command
	# In file behind the leader, short of the door: where the last entry left them,
	# some may be past it already.
	var map = mission.get_world_3d().navigation_map
	var lead_at: Vector3 = file.leader().global_position
	var place := 1
	for member in file.members:
		if member != file.leader():
			member.global_position = NavigationServer3D.map_get_closest_point(map, lead_at + Vector3(0, 0, 0.9 * place))
			place += 1
	for frame in 30:
		await physics_frame
	print("PASSING from ", mission.operators.map(func(m): return "%s %v %s" % [m.data.callsign, m.global_position.snappedf(0.1), m.brain.current_label()]))
	file.order(Vector3(-4.5, 0, -5), Vector3.ZERO, false, squad._room_at(Vector3(-4.5, 0, -5)), Vector3(-4.5, 0, -5), 2)
	var held := {}
	for frame in 2400:
		await physics_frame
		if file._guard:
			var off := rad_to_deg(file._guard.facing().angle_to((file._guard_door.global_position - file._guard.global_position) * Vector3(1, 0, 1)))
			var key := "%s at %v" % [file._guard.data.callsign, file._guard_door.global_position.snapped(Vector3.ONE * 0.1)]
			if not held.has(key):
				held[key] = [0, off]
			held[key] = [held[key][0] + 1, minf(held[key][1], off)]
		if frame > 60 and mission.operators.all(func(m): return m.cqb_task.is_empty() and not m.has_order):
			break
	print("PASSING held (frames, degrees off at best): ", held)
	_expect(not held.is_empty() and held.values().all(func(h): return h[1] < 20.0), "someone holds the door as they pass")
	_expect(file._guard == null, "and falls in again")


## An enemy last known in the least of the dead angles makes it worse.
func _check_ranking(mission, unit) -> void:
	var room = mission.squad_command._room_at(unit.global_position)
	if room == null:
		return
	var patches = mission.clearance.dead_space(unit, room)
	if patches.size() < 2:
		return
	_ranked = true
	var before: Array = mission.clearance.angles.dead_angles(unit, patches)
	var least: Dictionary = before.back()
	var enemy = mission.hostiles[0]
	unit.perception.report_contact(enemy, least.point)
	var after: Array = mission.clearance.angles.dead_angles(unit, patches)
	unit.perception.forget(enemy)
	var rank := -1
	for i in after.size():
		if after[i].index == least.index:
			rank = i
	print("ANGLES ", before.map(func(a): return "%.2f at %.1f m" % [a.score, a.edge.distance_to(unit.global_position)]), " least dangerous goes to ", rank + 1, " with someone there")
	_expect(rank < before.size() - 1 and after[rank].danger > least.danger * 2.0, "a known enemy makes it more dangerous")


func _check_status(mission) -> void:
	var unit = mission.operators[0]
	var other = mission.operators[1]
	var before: float = unit.weapon.hit_chance(other)
	var reaction: float = unit.status.slowness()
	unit.stun(0.5)
	_expect(unit._status_label.text == "" or unit._status_label.text == "FLASHED", "no tag yet")
	await physics_frame
	await physics_frame
	_expect(unit._status_label.text == "FLASHED", "the tag says FLASHED")
	_expect(unit.weapon.hit_chance(other) < before * 0.7 and unit.status.slowness() > reaction * 1.5, "flashed costs aim and reaction")
	var seconds := 0.0
	while unit.status.summary() and seconds < 20.0:
		await physics_frame
		seconds += 1.0 / 60.0
	await physics_frame
	print("STATUS over a flash after %.1fs" % seconds)
	_expect(seconds < 6.0 and unit._status_label.text == "", "he gets over it and the tag goes")


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
