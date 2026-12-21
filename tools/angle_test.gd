extends SceneTree
## Getting guns into the fight (GetAngleAction): A is shooting at a man that B,
## a few metres off, can't see. B moves to where he can, without stepping into
## A's line of fire, and gets his gun on him. A Tactics 20 operator doesn't do
## this (he may still walk at the man, InvestigateAction). With
## nothing cleared, a Tactics 80 operator only picks ground the team has seen; a
## Tactics 40 one may not.
##   godot4 --headless --fixed-fps 60 -s tools/angle_test.gd

const LIMIT := 600

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(11)
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	var a = mission.operators[0]
	var b = mission.operators[1]
	for op in mission.operators.slice(2):
		op.set_dormant(true)
	for coordinator_team in mission.coordinator.teams.duplicate():
		mission.coordinator.ungroup(coordinator_team.members.duplicate())
	var hostile = mission.hostiles[0]
	for other in mission.hostiles.slice(1):
		other.set_dormant(true)
	# A man who can't hurt anyone or go down: the fight goes on as long as needed.
	hostile.weapon.disarm()
	hostile.set_custody(3)
	hostile.min_health = 1.0
	hostile.health = 100000.0
	hostile.max_health = 100000.0
	hostile.process_mode = Node.PROCESS_MODE_DISABLED
	b.data.tactics = 70
	var clearance = mission.clearance
	clearance._cleared.fill(1)
	clearance._room_remaining.fill(0)
	var setup: Array = _find_setup(mission, a, b, hostile)
	_expect(not setup.is_empty(), "a place where A sees him and B doesn't, with an angle near B")
	if setup.is_empty():
		_done()
		return
	var result: Array = await _go(mission, a, b, hostile, setup, 70)
	print("tactics 70: sees him %s after %.1f s, moved %.1f m, nearest A's line %.2f m, hurt %.0f, did %s" % result)
	_expect(result[0], "B gets eyes on him")
	_expect(result[3] > 0.5, "without stepping into A's line of fire")
	_expect(result[4] == 0.0, "nobody of ours hit")
	_expect("Getting an angle" in result[5], "by getting an angle")
	var low: Array = await _go(mission, a, b, hostile, setup, 20)
	print("tactics 20: sees him %s after %.1f s, moved %.1f m, did %s" % [low[0], low[1], low[2], low[5]])
	_expect("Getting an angle" not in low[5], "a Tactics 20 operator doesn't work out an angle")

	# Nothing cleared.
	clearance._cleared.fill(0)
	var action = b.brain.actions.filter(func(x): return x.has_method("find_spot"))[0]
	b.global_position = setup[2]
	b.data.tactics = 80
	var careful: Vector3 = action.find_spot(hostile)
	b.data.tactics = 40
	var loose: Vector3 = action.find_spot(hostile)
	print("nothing cleared: tactics 80 picks %s (seen ground %s), tactics 40 picks %s (seen ground %s)" % [careful, careful == Vector3.INF or clearance.is_checked(careful),
		loose, loose == Vector3.INF or clearance.is_checked(loose)])
	_expect(careful == Vector3.INF or clearance.is_checked(careful), "Tactics 80 won't go onto ground nobody has seen")
	_done()


func _done() -> void:
	print("ANGLE TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


## [hostile spot, A's spot, B's spot]: A sees him, B doesn't, and B (Tactics 70)
## has a spot to go to.
func _find_setup(mission, a, b, hostile) -> Array:
	var map = mission.get_world_3d().navigation_map
	var action = b.brain.actions.filter(func(x): return x.has_method("find_spot"))[0]
	var spawns: Array = mission.hostile_spawns.get_children()
	for spawn in spawns:
		var h: Vector3 = NavigationServer3D.map_get_closest_point(map, spawn.global_position)
		hostile.global_position = h
		for i in 16:
			var pa: Vector3 = NavigationServer3D.map_get_closest_point(map, h + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * 4.5)
			if Flat.distance(pa, h) < 3.0 or not a.perception.has_line_of_sight(pa + Vector3.UP * 1.5, h + Vector3.UP * 1.2):
				continue
			for j in 24:
				var pb: Vector3 = NavigationServer3D.map_get_closest_point(map, pa + Vector3.FORWARD.rotated(Vector3.UP, TAU * j / 24.0) * (2.0 + (j % 3)))
				if Flat.distance(pb, pa) < 1.5 or b.perception.has_line_of_sight(pb + Vector3.UP * 1.5, h + Vector3.UP * 1.2):
					continue
				a.global_position = pa
				b.global_position = pb
				a.perception.contacts.clear()
				a.perception.report_contact(hostile, h)
				var contact = a.perception.contacts[hostile]
				contact.visible = true
				if action.find_spot(hostile) != Vector3.INF:
					return [h, pa, pb]
	return []


## Puts everyone in place and lets it run: [B sees him, seconds, metres B moved,
## B's nearest to A's line of fire while moving, damage to operators, B's actions].
func _go(mission, a, b, hostile, setup: Array, tactics: int) -> Array:
	b.data.tactics = tactics
	hostile.global_position = setup[0]
	a.global_position = setup[1]
	b.global_position = setup[2]
	for op in [a, b]:
		op.stop()
		op.perception.contacts.clear()
		op.weapon.ammo = 999
		op.min_health = 1.0
		op.health = op.max_health
	a.face_direction(setup[0] - setup[1], true)
	b.face_direction(setup[0] - setup[2], true)
	var hurt := [0.0]
	var on_hurt := func(amount, _source) -> void: hurt[0] += amount
	a.damaged.connect(on_hurt)
	b.damaged.connect(on_hurt)
	var sees := false
	var frames := 0
	var nearest := INF
	# Whatever he was doing on the last go is over.
	b.brain.think_now()
	await physics_frame
	await physics_frame
	b.global_position = setup[2]
	b.stop()
	var start: Vector3 = b.global_position
	var did := []
	for i in LIMIT:
		await physics_frame
		frames = i
		if not b.brain.current_label() in did:
			did.append(b.brain.current_label())
		# A keeps knowing where he is (he's shooting at him).
		mission.coordinator.share_contact(hostile)
		if b.global_position.distance_to(start) > 0.3:
			nearest = minf(nearest, _off_line(b.global_position, a.global_position, hostile.global_position))
		var contact = b.perception.contacts.get(hostile)
		if contact and contact.visible:
			sees = true
			break
	a.damaged.disconnect(on_hurt)
	b.damaged.disconnect(on_hurt)
	return [sees, frames / 60.0, Flat.distance(b.global_position, start), nearest, hurt[0], did]


## How far `point` is from the line between `from` and `to` (INF past either end).
func _off_line(point: Vector3, from: Vector3, to: Vector3) -> float:
	var a := Flat.of(from)
	var b := Flat.of(to)
	var p := Flat.of(point)
	var along := (p - a).dot((b - a).normalized())
	if along < 0.3 or along > a.distance_to(b):
		return INF
	return Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p)


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
