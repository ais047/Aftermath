extends SceneTree
## Run a standalone map until a result or three simulated minutes.
## godot4 --headless --fixed-fps 60 -s tools/maps/play.gd -- [hide_marker] map_name


func _initialize() -> void:
	_play.call_deferred()


func _play() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or args[-1] not in ["house", "trailer", "motel"]:
		push_error("Expected [hide_marker] house|trailer|motel")
		quit(1)
		return
	var mission = load("res://scenes/mission/maps/%s.tscn" % args[-1]).instantiate()
	root.get_node("GameState").autoplay = true
	if args.size() == 2:
		var spawns: Node = mission.get_node("HostileSpawns")
		var chosen := spawns.get_node_or_null(NodePath(args[0]))
		if not chosen or not chosen.get_meta(&"hide", false):
			push_error("Unknown hiding spot: " + args[0])
			mission.free()
			quit(1)
			return
		for marker in spawns.get_children():
			marker.set_meta(&"hide", marker == chosen)
	root.add_child(mission)
	await mission.started
	var hide := mission.hostiles[0].global_position as Vector3
	for frame in 10800:
		await physics_frame
		if mission._finished:
			print("DONE ", hide, " ", frame)
			quit()
			return
	print("STALL ", hide, " step ", mission.coordinator._index)
	for unit in mission.operators + mission.hostiles:
		print(unit.global_position, " ", unit.brain.current_label(), " ", unit.has_order)
	quit(1)
