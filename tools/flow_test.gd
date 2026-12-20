extends SceneTree
## Walks a team through the MOUT test house room by room the way a player
## orders it, with nobody home, and reports how smoothly it goes: seconds for
## each leg, and how long people were blocked, and by what.
##   godot4 --headless --fixed-fps 60 -s tools/flow_test.gd -- quiet|loud|rush [tactics 0-100] [trace every n frames] [direct|early]
## direct: one click on the far room from outside. early: the next order comes
## as soon as the first two are inside, without waiting for the room.

const LEG_LIMIT := 60 * 60
## Moving at less than this share of the pace they want counts as blocked.
const BLOCKED := 0.35
const APPROACHES := {"quiet": 1, "loud": 2, "rush": 3}

# Game classes are never named here: they need the autoloads, which a -s
# script compiles before.
var _blocked := {}
var _moving := 0
var _overlap := 0
var _closest := INF
## Frames a door into unchecked space was near and in view of someone, and how
## many of those nobody had a gun on it. The same for unseen floor in view.
var _doors_near := 0
var _doors_open := 0
var _doorways := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if not args.is_empty() else "loud"
	var tactics := int(args[1]) if args.size() > 1 else 60
	var trace := int(args[2]) if args.size() > 2 else 0
	var style: String = args[3] if args.size() > 3 else ""
	seed(7)
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	for hostile in mission.hostiles:
		hostile.set_dormant(true)
	for member in mission.operators:
		for stat in member.data.STATS:
			member.data.set_stat(stat, 50)
		member.data.set_stat(&"tactics", tactics)
	var squad = mission.squad_command
	squad.select(mission.operators)
	var doors := {}
	_doorways = get_nodes_in_group("doorways")
	for doorway in _doorways:
		doors[doorway.global_position.snapped(Vector3.ONE * 0.5)] = doorway
	var legs := [["front door", Vector3(-4.5, 0, 6)], ["room A", Vector3(-3, 0, 2)], ["room B", Vector3(3, 0, -1)],
		["hall end", null]]
	if style == "direct":
		legs = [["B direct", Vector3(1, 0, -4)]]
	var total := 0
	var ok := true
	for leg in legs:
		_blocked = {}
		_moving = 0
		var approach: int = APPROACHES[mode]
		if style == "direct":
			var target = squad._room_at(leg[1])
			mission.operators[0].fire_team.order(target.floor_point(squad.get_world_3d().navigation_map), Vector3.ZERO,
				false, target, Vector3.INF, approach)
		elif leg[1] != null:
			squad.order_through(doors[leg[1]], false, approach)
		else:
			mission.operators[0].fire_team.order(Vector3(-4.5, 0, -5), Vector3.ZERO, false,
				squad._room_at(Vector3(-4.5, 0, -5)), Vector3(-4.5, 0, -5), approach)
		var frame := 0
		var labels := {}
		while frame < LEG_LIMIT:
			await physics_frame
			frame += 1
			_measure(mission.operators)
			_measure_doors(mission)
			for member in mission.operators:
				labels[member.activity()] = labels.get(member.activity(), 0) + 1
			if trace and frame % trace == 0:
				print("  ", mission.cqb.describe())
				for member in mission.operators:
					print("  %5.1f %d %-14s %v task %s order %s v%.1f" % [frame / 60.0, member.squad_number, member.activity(),
						member.global_position.snapped(Vector3.ONE * 0.1), member.cqb_task.get("point", "-"),
						member.orders, member.get_real_velocity().length()])
			if frame > 30 and mission.operators.all(func(m): return m.cqb_task.is_empty() and not m.has_order and m.door_job.is_empty()):
				break
			if style == "early" and leg != legs.back() and mission.cqb.entries.any(
					func(e): return e.phase == 5 and e.doorway and e.doorway == doors.get(leg[1])):
				break
		total += frame
		if frame >= LEG_LIMIT:
			ok = false
		var why := []
		for cause in _blocked:
			why.append("%s %.1f" % [cause, _blocked[cause] / 60.0])
		var spent := []
		for label in labels:
			spent.append("%s %.0f" % [label, labels[label] / 60.0])
		print("LEG %-10s %5.1fs  moving %5.1f  blocked: %s" % [leg[0], frame / 60.0, _moving / 60.0, ", ".join(why)])
		print("    ", ", ".join(spent))
	print("FLOW %s tactics %d %s total %.1fs  bodies overlapping %.1fs, closest %.2f m  doors uncovered %.0f%% of %.0fs" % [
		mode + " " + style, tactics, "OK" if ok else "STUCK", total / 60.0, _overlap / 60.0, _closest,
		100.0 * _doors_open / maxf(1.0, _doors_near), _doors_near / 60.0])
	quit(0 if ok else 1)


func _measure(members: Array) -> void:
	for i in members.size():
		var unit = members[i]
		for j in range(i + 1, members.size()):
			var gap: float = Vector2(unit.global_position.x - members[j].global_position.x, unit.global_position.z - members[j].global_position.z).length()
			_closest = minf(_closest, gap)
			if gap < 0.5:
				_overlap += 1
		var wanted: float = unit.move_speed()
		if not unit._moving or not unit.door_job.is_empty() or wanted < 0.3 or unit.nav_agent.is_navigation_finished():
			continue
		_moving += 1
		if unit.get_real_velocity().length() > wanted * BLOCKED:
			continue
		var cause := "nothing"
		for hit in unit.get_slide_collision_count():
			var collider = unit.get_slide_collision(hit).get_collider()
			if unit.get_slide_collision(hit).get_normal().y > 0.7:
				continue
			if collider.is_in_group("units"):
				cause = "teammate"
				break
			cause = "door" if collider.get_parent().is_in_group("doors") else "%s/%s" % [collider.get_parent().name, collider.name]
		_blocked[cause] = _blocked.get(cause, 0) + 1


## A door counts as covered while someone who can see it aims within 25° of it.
func _measure_doors(mission) -> void:
	for doorway in _doorways:
		var near := false
		var covered := false
		for unit in mission.operators:
			for room in [doorway.room_positive, doorway.room_negative]:
				if room == null or mission.clearance.room_progress(room) >= 0.9 or room.contains_point(unit.global_position):
					continue
				var to: Vector3 = doorway.global_position - unit.global_position
				to.y = 0.0
				if to.length() > 8.0 or to.length() < 0.6:
					continue
				var eye: Vector3 = unit.eye_position()
				var seen: Vector3 = doorway.global_position + Vector3.UP * 1.2 - to.normalized() * 0.4
				if not unit.perception.has_line_of_sight(eye, seen):
					continue
				near = true
				if unit.facing().angle_to(to) < deg_to_rad(25.0):
					covered = true
		if near:
			_doors_near += 1
			if not covered:
				_doors_open += 1
