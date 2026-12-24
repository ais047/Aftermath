extends SceneTree
## Going back for the gun (RearmAction): a sharp man who has given up waits
## while someone has a gun on him, and goes for his own once nobody's watching;
## a dull one never does, but runs for it instead (Unit.bolt). Covered, nobody
## runs either.
##   godot4 --headless --fixed-fps 60 -s tools/rearm_test.gd

const WAIT := 20.0

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(3)
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.squad_size = 1
	practice.hostile_count = 1
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	var op = mission.operators[0]
	var man = mission.hostiles[0]
	op.process_mode = Node.PROCESS_MODE_DISABLED
	var spot := _facing_spot(mission, op)
	_expect(spot != Vector3.INF, "a spot in sight of the operator")
	if spot == Vector3.INF:
		_done()
		return
	var results := {}
	for case in [["sharp, covered", 90, true], ["sharp, nobody watching", 90, false], ["dull, nobody watching", 35, false]]:
		man.data.composure = case[1]
		man.data.tactics = case[1]
		man.global_position = spot
		man.set_custody(1)
		man.process_mode = Node.PROCESS_MODE_INHERIT
		var to_man: Vector3 = man.global_position - op.global_position
		op.face_direction(to_man if case[2] else -to_man, true)
		var gun = man.weapon.weapon
		var went := -1.0
		var did := "stayed put"
		for i in int(WAIT * 60):
			await physics_frame
			if man.custody == 3 or man.custody == 2:  # FIGHTING, FLEEING
				went = i / 60.0
				did = ("went for it" if man.custody == 3 else "ran for it") + " after %.1f s" % went
				break
		results[case[0]] = did
		print("%s: %s" % [case[0], did])
		# Back to square one for the next case.
		man.process_mode = Node.PROCESS_MODE_DISABLED
		man.custody = 0
		if man.hostile_role != 0:
			# He bolted: a guard again, without the runner's action.
			man.hostile_role = 0
			man.brain.actions = man.brain.actions.filter(func(a) -> bool: return not a.has_method("run_now"))
		if man.weapon.weapon == null:
			man.weapon.setup(gun, null)
	_expect(results["sharp, covered"] == "stayed put", "with a gun on him, he stays put")
	_expect(results["sharp, nobody watching"].begins_with("went"), "nobody watching, a sharp one goes for his gun")
	_expect(not results["dull, nobody watching"].begins_with("went"), "a dull one never does")
	_expect(results["dull, nobody watching"].begins_with("ran"), "he runs for it instead")
	_done()


## Somewhere 5-8 m from the operator with a clear line.
func _facing_spot(mission, op) -> Vector3:
	var map = mission.get_world_3d().navigation_map
	var at: Vector3 = op.global_position
	for r in [5.0, 6.0, 7.0, 8.0]:
		for i in 16:
			var p: Vector3 = NavigationServer3D.map_get_closest_point(map, at + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * r)
			if Flat.distance(p, at) > 4.0 and op.perception.has_line_of_sight(op.eye_position(), p + Vector3.UP * 1.5):
				return p
	return Vector3.INF


func _done() -> void:
	print("REARM TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
