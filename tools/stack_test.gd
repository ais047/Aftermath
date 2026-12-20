extends SceneTree
## Stacking up on a teammate, with real right-clicks.
##   godot4 --headless --fixed-fps 60 -s tools/stack_test.gd -- file|wall|moving|lead
## file: three operators join one standing in the open. wall: he has his back
## to a wall. moving: he's on his way somewhere. lead: the team's leader is
## told to stack up on one of his own, and falls in right behind him.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mode: String = OS.get_cmdline_user_args()[0]
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	mission.hostiles[0].set_dormant(true)
	var squad = mission.squad_command
	var team = mission.operators
	var target = team[2]
	if mode == "lead":
		squad.select(team.slice(0, 1))
	else:
		mission.squad_command.squad.ungroup(team)
		squad.select(team.filter(func(u): return u != target))
	var start: Vector3 = target.global_position
	for i in 4:
		if team[i] != target:
			team[i].global_position = start + Vector3(-3.0 + i, 0, 3.0)
	if mode == "wall":
		# Facing away from the nearest wall, right up against it.
		var map = mission.get_world_3d().navigation_map
		var porch: Vector3 = mission.get_node("Level/Doorways/Porch").global_position
		var normal: Vector3 = mission.get_node("Level/Doorways/Porch").normal()
		if normal.dot(start - porch) < 0.0:
			normal = -normal
		target.global_position = NavigationServer3D.map_get_closest_point(map, porch + normal * 0.6 + normal.cross(Vector3.UP) * 2.5)
		target.visual.rotation.y = atan2(-normal.x, -normal.z)
	if mode == "moving":
		target.give_order(start + Vector3(0, 0, 8))
	mission.camera_rig.follow([])
	mission.camera_rig.global_position = target.global_position
	for settle in 40:
		await physics_frame
	var screen: Vector2 = root.get_camera_3d().unproject_position(target.global_position + Vector3.UP)
	# Headless has no cursor for the hover to follow: point it by hand.
	squad._hover_on(squad._person_at(screen))
	var found = squad._person_at(screen)
	var hint: String = squad.person_hint(found) if found else ""
	var lit: bool = target.find_children("*", "MeshInstance3D", true, false).any(func(m): return m.material_overlay != null)
	await _mouse(screen, MOUSE_BUTTON_RIGHT)
	await _mouse(screen, MOUSE_BUTTON_RIGHT)
	squad._hover_on(null)
	var dark: bool = not target.find_children("*", "MeshInstance3D", true, false).any(func(m): return m.material_overlay != null)
	var fire_team = target.fire_team
	var joined: bool = fire_team != null and fire_team.members.size() == 4 and (fire_team.leader() == target \
		if mode != "lead" else fire_team.members[fire_team.members.find(target) + 1] == team[0]) and squad.selected.size() == 4
	var seconds := 0.0
	var still := 0
	while seconds < 25.0 and still < 60:
		await physics_frame
		seconds += 1.0 / 60.0
		still = still + 1 if team.all(func(u): return u.velocity.length() < 0.1) and not target.has_order else 0
	var gaps := []
	var close := true
	for i in range(1, 4):
		var gap: float = fire_team.members[i].global_position.distance_to(fire_team.members[i - 1].global_position)
		gaps.append(snappedf(gap, 0.1))
		close = close and gap > 0.45 and gap < 3.0
	# From there they go as one team.
	squad.order_through(mission.get_node("Level/Doorways/Porch"))
	var together := false
	for frame in 1500:
		await physics_frame
		if team.all(func(u): return u.cqb_task.get("kind", "") in ["stack", "breach", "enter", "clear"]):
			together = true
			break
	var ok: bool = hint == "Stack up on %s" % target.data.callsign and lit and dark and joined and close and together and still >= 60
	print("STACK %s %s hint '%s' lit %s off again %s joined %s lined up in %.1fs gaps %s then stacked on a door together %s" % [
		mode, "OK" if ok else "WRONG", hint, lit, dark, joined, seconds - 1.0, gaps, together])
	quit(0 if ok else 1)


func _mouse(at: Vector2, button: int) -> void:
	at = root.get_final_transform() * at
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	await process_frame
	await process_frame
	for down in ([true, false] if button else []):
		var press := InputEventMouseButton.new()
		press.button_index = button
		press.pressed = down
		press.position = at
		press.global_position = at
		Input.parse_input_event(press)
		await process_frame
