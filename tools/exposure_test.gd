extends SceneTree
## How exposed the stack is while it waits at an open door, and how long from
## the door opening to the first man in. Exposure: the share of the room (points
## on a grid) that can see a man's chest, added up over the time he's waiting
## (not going in): room-seconds.
##   godot4 --headless --fixed-fps 60 -s tools/exposure_test.gd -- flash|dynamic|opendyn [trace]
## flash: kicked, then a flashbang: they wait for it back along the wall.
## dynamic: kicked, no flashbang: straight in. opendyn: the door was open
## already, going in dynamic without a flashbang: no pie, straight in.

## Grid spacing (m) for the room's points, and the height a man inside sees from.
const GRID := 0.5
const EYE := 1.5
const CHEST := 1.2

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mode: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "flash"
	seed(4)
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	mission.hostiles[0].set_dormant(true)
	var squad = mission.squad_command
	var doorway = mission.get_node("Level/Doorways/Yard")
	var room = mission.get_node("Level/Rooms/Twinbedroom")
	for member in mission.operators:
		member.data.tactics = 80
		member.loadout.utility.clear()
		member.loadout.primary = load("res://resources/items/smg.tres")
		if mode == "flash":
			member.loadout.utility.append(load("res://resources/items/flashbang.tres"))
	doorway.door_node.locked = false
	var outward: Vector3 = (doorway.global_position - room.center()) * Vector3(1, 0, 1)
	if mode == "opendyn":
		doorway.door_node.open(doorway.global_position + outward.normalized())
		# Already along the wall by the door: it's what they do there that counts.
		var map = mission.get_world_3d().navigation_map
		var i := 0
		for member in mission.operators:
			member.global_position = NavigationServer3D.map_get_closest_point(map, doorway.global_position + outward.normalized() * 0.6 + doorway.tangent() * (doorway.width * 0.5 + 0.8 + i * 0.9))
			i += 1
		for frame in 10:
			await physics_frame
	squad.select(mission.operators.slice(0, 4))
	squad.order_through(doorway, false, 2)
	mission.cqb.notice_noise()
	var points := _room_points(mission, room)
	var sliced := false
	var opened := -1.0
	var first_in := -1.0
	var clock := 0.0
	var exposure := {}
	var doing := {}
	for frame in 3600:
		await physics_frame
		clock += 1.0 / 60.0
		if opened < 0.0 and (doorway.door_node == null or doorway.door_node.is_open) \
				and (mode != "opendyn" or mission.operators.any(func(m): return m.cqb_task.get("kind", "") != "")):
			opened = clock
		if opened < 0.0:
			continue
		for member in mission.operators:
			if room.contains_point(member.global_position + Vector3.UP * 0.2):
				if first_in < 0.0:
					first_in = clock
		if first_in >= 0.0:
			break
		if mission.operators.any(func(m): return m.cqb_task.get("kind", "") == "slice"):
			sliced = true
		if frame % 6 == 0:
			for member in mission.operators:
				if member.cqb_task.get("kind", "") == "enter":
					continue
				var seen := 0
				for point in points:
					if member.perception.has_line_of_sight(point, member.global_position + Vector3.UP * CHEST):
						seen += 1
				var share := float(seen) / maxf(1, points.size())
				exposure[member.data.callsign] = exposure.get(member.data.callsign, 0.0) + share * 0.1
				doing.get_or_add(member.data.callsign, {})[member.brain.current_label()] = true
				if OS.get_cmdline_user_args().size() > 1:
					var rel: Vector3 = member.global_position - doorway.global_position
					var inward: Vector3 = (room.center() - doorway.global_position) * Vector3(1, 0, 1)
					var n: Vector3 = doorway.normal() if doorway.normal().dot(inward) > 0.0 else -doorway.normal()
					print("  %.1f %s along %.2f out %.2f see %.2f %s" % [clock - opened, member.data.callsign, rel.dot(doorway.tangent()), -rel.dot(n), share, member.brain.current_label()])
	var worst := 0.0
	for key in exposure:
		worst = maxf(worst, exposure[key])
	var lines := []
	for member in mission.operators:
		var key: String = member.data.callsign
		lines.append("%s %.2f %s" % [key, exposure.get(key, 0.0), doing.get(key, {}).keys()])
	var took := first_in - opened if first_in >= 0.0 else INF
	print("EXPOSURE %s: open at %.1fs, first in %.1fs after, sliced %s, worst %.2f room-s waiting | %s" % [mode, opened, took, sliced, worst, ", ".join(lines)])
	match mode:
		"flash":
			_expect(worst <= 0.3, "waiting for the bang, nobody stands where the room can see him")
		"dynamic":
			_expect(took <= 1.2, "kicked in with no flashbang, straight in")
		"opendyn":
			_expect(not sliced and took <= 2.5, "an open door, going in dynamic with no flashbang: no pie, straight in")
	print("EXPOSURE TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)


## Points on a grid inside the room, at a standing man's eye height.
func _room_points(mission, room) -> Array:
	var box: AABB = room.get_aabb()
	var points := []
	var x := box.position.x + GRID * 0.5
	while x < box.end.x:
		var z := box.position.z + GRID * 0.5
		while z < box.end.z:
			var point := Vector3(x, 0.2, z)
			if room.contains_point(point):
				points.append(Vector3(x, EYE, z))
			z += GRID
		x += GRID
	return points
