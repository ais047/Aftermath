extends SceneTree
## The body cam's director (BodyCam AUTO): over a raid of the MOUT house under
## the AI commander, how often the feed is on someone who can see an enemy
## while there's one to see, how often it cuts, and that the mission camera
## follows the feed.
##   godot4 --headless --fixed-fps 60 -s tools/director_test.gd -- [seed]

const LIMIT := 150.0

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.tactics_level = 3
	practice.squad_size = 4
	practice.hostile_count = 4
	practice.seed_override = int(args[0]) if args.size() > 0 else 3
	seed(practice.seed_override)
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	var cam = mission.get_node("UI").get_children().filter(func(n): return n.get_script() and n.get_script().get_global_name() == &"BodyCam")
	if cam.is_empty():
		print("DIRECTOR no body cam")
		quit(1)
		return
	cam = cam[0]
	var clock := 0.0
	var fighting := 0
	var on_action := 0
	var followed := 0
	var samples := 0
	var cuts := 0
	var last = cam._unit
	while clock < LIMIT and not mission._finished:
		await physics_frame
		clock += 1.0 / 60.0
		if cam._unit != last:
			cuts += 1
			last = cam._unit
		if int(clock * 60.0) % 15 != 0 or cam._unit == null:
			continue
		samples += 1
		if mission.camera_rig.targets.has(cam._unit):
			followed += 1
		var seeing: Array = mission.operators.filter(func(u): return not u.is_dead and _sees_enemy(u))
		if seeing.is_empty():
			continue
		fighting += 1
		# Picks take a moment (it holds a shot a few seconds): close enough if
		# he can see it too, or is the one with most going on.
		if seeing.has(cam._unit):
			on_action += 1
	var share := float(on_action) / maxf(fighting, 1.0)
	print("DIRECTOR %.0f s: on the action %d of %d fighting samples (%.0f%%), %d cuts, camera following the feed %d of %d" % [clock, on_action, fighting, share * 100.0, cuts, followed, samples])
	_expect(fighting == 0 or share >= 0.6, "while there's a fight, the feed is mostly on someone who sees it")
	_expect(cuts >= 1 and cuts <= clock / 2.0, "it cuts, but not every moment")
	_expect(followed >= samples * 0.9, "the camera follows the feed")
	print("DIRECTOR TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _sees_enemy(unit) -> bool:
	for contact in unit.perception.contacts.values():
		if contact.visible and is_instance_valid(contact.unit) and contact.unit.is_threat():
			return true
	return false


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
