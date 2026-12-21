extends SceneTree
## Caught from behind: four operators lined up, facing away, and one gunman
## behind them who has seen them and starts shooting. He has the drop, so it
## costs them: one man, and on average more than one of them is down before
## the rest get him. That's the tragedy of being caught like that.
##   godot4 --headless --fixed-fps 60 -s tools/drop_test.gd -- [trials] [gunman level 0-4]

const LIMIT := 20.0

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var trials := int(args[0]) if args.size() > 0 else 4
	var level := int(args[1]) if args.size() > 1 else 0
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.tactics_level = 3
	practice.squad_size = 4
	practice.hostile_count = 1
	practice.enemy_level = level
	var gunman_won := 0
	var lost := 0
	var hit := 0
	for trial in trials:
		practice.seed_override = 50 + trial
		seed(50 + trial)
		var result: Array = await _trial()
		print("DROP trial %d: %s, operators lost %d, hit %d, gunman %s" % [trial, "gunman won" if result[0] else "squad won", result[1], result[2], result[3]])
		gunman_won += int(result[0])
		lost += result[1]
		hit += result[2]
	print("DROP total over %d: gunman won %d, operators lost %d, hit %d" % [trials, gunman_won, lost, hit])
	_expect(lost * 2 >= trials * 3, "the man with the drop puts 1.5 or more of them down a time")
	_expect(hit >= trials * 2, "and hits several of them")
	print("DROP TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


## [the gunman won, operators dead or down, operators hit, the gunman's fate]
func _trial() -> Array:
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	mission._finished = true
	var man = mission.hostiles[0]
	var map = mission.get_world_3d().navigation_map
	# A line of four in the open part of the yard, facing away from him.
	var ops: Array = mission.operators
	var start: Vector3 = ops[0].global_position
	var away := Vector3.FORWARD
	var hit := [0]
	for i in ops.size():
		ops[i].global_position = NavigationServer3D.map_get_closest_point(map, start + Vector3.RIGHT * (i - 1.5) * 0.9)
		ops[i].face_direction(away, true)
		ops[i].stop()
		ops[i].damaged.connect(func(_a, _s) -> void: hit[0] += 1, CONNECT_ONE_SHOT)
	man.global_position = NavigationServer3D.map_get_closest_point(map, start - away * 6.0)
	man.face_direction(away, true)
	man.weapon.ammo = man.weapon.weapon.magazine_size
	man.raided = true
	for op in ops:
		man.perception.report_contact(op, op.global_position)
	var clock := 0.0
	while clock < LIMIT:
		await physics_frame
		clock += 1.0 / 60.0
		if not man.is_threat() or ops.all(func(o): return o.is_dead or o.is_down()):
			break
	var lost: int = ops.filter(func(o): return o.is_dead or o.is_down()).size()
	var won: bool = man.is_threat() and lost >= 2
	var fate: String = "dead" if man.is_dead else "gave up" if man.custody == 1 else "down" if man.is_down() else "standing"
	mission.queue_free()
	await process_frame
	return [won, lost, hit[0], fate]


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
