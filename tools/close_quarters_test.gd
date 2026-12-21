extends SceneTree
## Shoot or grab (GrappleAction.can_shoot), with a man in arm's reach: a pistol
## shoots unless practically touching or he's well off to the side; a long gun
## grabs inside its length, with him off the muzzle, or with the gun down.
##   godot4 --headless --fixed-fps 60 -s tools/close_quarters_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	var op = mission.operators[0]
	var man = mission.hostiles[0]
	for other in mission.operators.slice(1):
		other.set_dormant(true)
	op.process_mode = Node.PROCESS_MODE_DISABLED
	man.process_mode = Node.PROCESS_MODE_DISABLED
	var grapple = op.brain.actions.filter(func(a): return a.has_method("can_shoot"))[0]
	var pistol = load("res://resources/items/pistol.tres")
	var carbine = load("res://resources/items/carbine.tres")
	var base: Vector3 = op.global_position
	# [what, gun, distance, degrees off the muzzle, readiness, should shoot]
	for case in [["pistol, 0.8 m, on him", pistol, 0.8, 0.0, 1.0, true],
			["pistol, 0.8 m, 60 degrees off", pistol, 0.8, 60.0, 0.2, true],
			["pistol, touching", pistol, 0.3, 0.0, 1.0, false],
			["pistol, 1 m, behind his shoulder", pistol, 1.0, 120.0, 1.0, false],
			["long gun, 1.2 m, on him", carbine, 1.2, 0.0, 1.0, true],
			["long gun, 0.8 m, on him", carbine, 0.8, 0.0, 1.0, false],
			["long gun, 1.2 m, 50 degrees off", carbine, 1.2, 50.0, 1.0, false],
			["long gun, 1.2 m, gun down", carbine, 1.2, 0.0, 0.2, false]]:
		op.weapon.weapon = case[1]
		op.weapon.ammo = 10
		op.weapon.readiness = case[4]
		op.global_position = base
		op.face_direction(Vector3.FORWARD, true)
		man.global_position = base + Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(case[3])) * case[2]
		var shoots: bool = grapple.can_shoot(man)
		_expect(shoots == case[5], "%s: %s" % [case[0], "shoots" if shoots else "grabs"])
	print("CLOSE QUARTERS TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
