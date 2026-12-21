extends SceneTree
## Knocked on their backside (Wounds): a chest hit can knock the wind out of
## them, by the round and the armor (a pistol round never does through a vest,
## rifle rounds and buckshot can through plates); a hip hit sits them down for
## good: winded first, then they fight from the spot but can't leave it.
##   godot4 --headless --fixed-fps 60 -s tools/knockdown_test.gd

const TRIALS := 400

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var WOUNDS = load("res://scripts/ai/wounds.gd")
	seed(5)
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	var target = mission.operators[0]
	for op in mission.operators.slice(1):
		op.set_dormant(true)
	for coordinator_team in mission.coordinator.teams.duplicate():
		mission.coordinator.ungroup(coordinator_team.members.duplicate())
	var shooter = mission.hostiles[0]
	for other in mission.hostiles.slice(1):
		other.set_dormant(true)
	shooter.process_mode = Node.PROCESS_MODE_DISABLED
	target.data.composure = 50
	var pistol = load("res://resources/items/pistol.tres")
	var carbine = load("res://resources/items/carbine.tres")
	var shotgun = load("res://resources/items/shotgun.tres")
	# Full coverage: every chest hit lands on the armor.
	var soft = load("res://resources/items/soft_armor.tres").duplicate()
	soft.coverage = 1.0
	var plates = load("res://resources/items/plate_carrier.tres").duplicate()
	plates.coverage = 1.0
	var rates := {}
	for case in [["pistol, bare", pistol, null], ["pistol, soft armor", pistol, soft], ["pistol, plates", pistol, plates],
			["buckshot, plates", shotgun, plates], ["rifle, soft armor", carbine, soft], ["rifle, plates", carbine, plates], ["rifle, bare", carbine, null]]:
		shooter.weapon.weapon = case[1]
		target.loadout.armor = case[2]
		var knocked := 0
		for i in TRIALS:
			target.wounds = WOUNDS.new()
			target.health = 100000.0
			target.take_hit(1.0, 1, shooter)
			if target.wounds.is_winded():
				knocked += 1
		rates[case[0]] = float(knocked) / TRIALS
		print("chest hit, %s: knocked down %d%%" % [case[0], roundi(100.0 * knocked / TRIALS)])
	_expect(rates["pistol, soft armor"] == 0.0 and rates["pistol, plates"] == 0.0, "a pistol round never knocks anyone down through a vest")
	_expect(rates["pistol, bare"] > 0.05, "a pistol round in a bare chest sometimes does")
	_expect(rates["rifle, plates"] > 0.2 and rates["buckshot, plates"] > 0.15, "rifle rounds and buckshot still do through plates")
	_expect(rates["rifle, soft armor"] > rates["rifle, plates"], "soft armor helps less than plates against a rifle")

	# The hip: down at once, winded, then fighting from where he sits.
	target.wounds = WOUNDS.new()
	target.health = target.max_health
	target.loadout.armor = plates
	shooter.weapon.weapon = carbine
	var map = mission.get_world_3d().navigation_map
	var spot: Vector3 = target.global_position
	var there := _facing_spot(mission, target, spot)
	_expect(there != Vector3.INF, "a place for the hostile in sight of him")
	if there == Vector3.INF:
		_done()
		return
	shooter.global_position = there
	target.face_direction(shooter.global_position - spot, true)
	target.take_hit(20.0, 4, shooter)
	_expect(target.wounds.is_sitting() and target.wounds.is_winded(), "a hip hit sits him down, winded")
	var winded_for := 0.0
	var labels := []
	while target.wounds.is_winded() and winded_for < 10.0:
		await physics_frame
		winded_for += 1.0 / 60.0
		var label: String = target.brain.current.label if target.brain.current else ""
		if label not in labels:
			labels.append(label)
	print("winded %.1f s, doing %s" % [winded_for, labels])
	_expect("Winded" in labels, "can't do anything while winded")
	_expect(target.wounds.is_sitting() and not target.wounds.is_winded(), "then still sitting, but over it")
	# Told to go somewhere: he can't.
	var start: Vector3 = target.global_position
	target.go_to(NavigationServer3D.map_get_closest_point(map, start + (start - shooter.global_position).normalized() * 3.0))
	for i in 90:
		await physics_frame
	_expect(Flat.distance(target.global_position, start) < 0.2, "can't leave the spot (moved %.2f m)" % Flat.distance(target.global_position, start))
	# A man in front of him: he shoots from where he sits.
	# Armed, but frozen: he never fires back.
	shooter.hostile_role = 0
	shooter.min_health = 1.0
	shooter.health = 100000.0
	var shots := [0]
	target.weapon.fired.connect(func(_w) -> void: shots[0] += 1)
	target.weapon.ammo = 999
	for i in 300:
		await physics_frame
	print("shots from the floor: %d, sitting %s, moved %.2f m" % [shots[0], target.wounds.is_sitting(), Flat.distance(target.global_position, start)])
	_expect(shots[0] > 0, "fights from the floor")
	var rig = target.model._rig
	var floor_y: float = target.global_position.y
	var seat: float = rig.hips.global_position.y - floor_y
	var feet: Array = [rig.foot[0].global_position.y - floor_y, rig.foot[1].global_position.y - floor_y]
	var knees: Array = [rig.knee[0].global_position.y - floor_y, rig.knee[1].global_position.y - floor_y]
	var head: float = rig.head.global_position.y - floor_y
	print("sitting figure: hips %.2f m, knees %.2f / %.2f, ankles %.2f / %.2f, head %.2f" % [seat, knees[0], knees[1], feet[0], feet[1], head])
	_expect(seat < 0.35 and head > 0.7 and head < 1.2 and feet.all(func(y): return y > 0.0 and y < 0.3) and knees.all(func(y): return y > 0.05 and y < 0.5),
		"the figure sits on the floor, legs out, head up")
	_expect(Flat.distance(target.global_position, start) < 0.2, "and stays put")
	_done()


## Somewhere 4-7 m from `at` with a clear line to it.
func _facing_spot(mission, target, at: Vector3) -> Vector3:
	var map = mission.get_world_3d().navigation_map
	for r in [5.0, 4.0, 6.0, 7.0]:
		for i in 16:
			var p: Vector3 = NavigationServer3D.map_get_closest_point(map, at + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * r)
			if Flat.distance(p, at) > 3.5 and target.perception.has_line_of_sight(p + Vector3.UP * 1.5, at + Vector3.UP * 1.2):
				return p
	return Vector3.INF


func _done() -> void:
	print("KNOCKDOWN TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
