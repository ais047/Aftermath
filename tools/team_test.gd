extends SceneTree
## Issue a player-style team clear order instead of the simulator's individual moves.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	mission.hostiles[0].set_dormant(true)
	var team = mission.operators[0].fire_team
	var room = mission.get_node("Level/Rooms/Livingroom")
	for member in mission.operators:
		member.data.tactics = 90
		member.loadout.utility.clear()
	team.order(room.floor_point(mission.get_world_3d().navigation_map), Vector3.FORWARD, false, room)
	var actions := {}
	for frame in 3600:
		await physics_frame
		for member in mission.operators:
			actions[member.brain.current_label()] = true
		if not team.leader().has_order and team.leader().cqb_task.is_empty():
			print("Team clear finished at ", frame, " actions ", actions.keys())
			quit(0 if actions.has("Check doorway") else 1)
			return
	push_error("Clear timed out " + str(actions.keys()))
	quit(1)
