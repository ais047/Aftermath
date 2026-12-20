extends SceneTree
## The player's controls through real mouse and key events: a box selects, a drag
## with the right button sets the facing, hold and form up, what the cursor says,
## and the controls card.
##   godot4 --headless --fixed-fps 60 -s tools/controls_test.gd

var _failed := false
var _squad


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(5)
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	for hostile in mission.hostiles:
		hostile.set_dormant(true)
	_squad = mission.squad_command
	for settle in 40:
		await physics_frame
	var ops: Array = mission.operators
	var camera := root.get_camera_3d()
	var spots: Array = ops.map(func(u): return camera.unproject_position(u.global_position + Vector3.UP))
	var box := Rect2(spots[0], Vector2.ZERO)
	for spot in spots:
		box = box.expand(spot)
	box = box.grow(60.0)
	await _press(MOUSE_BUTTON_LEFT, box.position, box.end)
	_expect(_squad.selected.size() == ops.size(), "a box selects everyone in it")
	await _press(MOUSE_BUTTON_LEFT, box.position - Vector2(40, 40), box.position - Vector2(38, 40))
	_expect(_squad.selected.is_empty(), "a click on nothing deselects")
	await _press(MOUSE_BUTTON_LEFT, spots[0], spots[0])
	_expect(_squad.selected.size() == ops.size(), "a click takes the team")
	# Out in the open: an exact spot, facing the way it was dragged.
	var lead = ops[0].fire_team.leader()
	var goal: Vector3 = lead.global_position + Vector3(0, 0, 3)
	var toward := Vector3(1, 0, 0)
	for settle in 60:
		await physics_frame
	await _press(MOUSE_BUTTON_RIGHT, camera.unproject_position(goal), camera.unproject_position(goal + toward * 2.5))
	lead = ops[0].fire_team.leader()
	_expect(lead.has_order and lead.order_room == null and lead.order_position.distance_to(goal) < 0.8, "a drag goes to that exact spot")
	_expect(not lead.order_facings.is_empty() and rad_to_deg(lead.order_facings[0].angle_to(toward)) < 12.0, "and faces the way it was dragged")
	for frame in 900:
		await physics_frame
		if not lead.has_order:
			break
	_expect(rad_to_deg(lead.guard_direction.angle_to(toward)) < 12.0, "he ends up facing that way")
	# On the way somewhere: hold.
	_squad.order_through(get_nodes_in_group("doorways")[0], false, 2)
	for frame in 60:
		await physics_frame
	_expect(_squad.can(&"hold"), "there is something to stop")
	await _key(KEY_H)
	for frame in 20:
		await physics_frame
	_expect(ops.all(func(u): return not u.has_order and u.cqb_task.is_empty() and u.get_real_velocity().length() < 0.4), "H stops them where they are")
	_expect(not _squad.can(&"hold"), "and then there is nothing to stop")
	await _key(KEY_V)
	_expect(ops.slice(1).any(func(u): return u.following), "V forms them up")
	var hall = get_nodes_in_group("rooms").filter(func(r): return r.hallway)
	var rooms = get_nodes_in_group("rooms").filter(func(r): return not r.hallway)
	_squad.set_manner(1)
	_expect("quietly" in _squad.room_hint(rooms[0]), "the cursor says quietly")
	_squad.set_hurry(true)
	_expect(_squad.room_hint(rooms[0]).begins_with("Rush"), "and rush")
	_expect("stretch" in _squad.room_hint(hall[0]), "a hallway is a stretch")
	_expect(_squad.room_hint(null) == "Move here", "outside is a move")
	var card = mission.get_node("UI").get_children().filter(func(n): return n is ControlsHelp)[0]
	_expect(not card.visible, "the controls are out of the way")
	await _key(KEY_F1)
	_expect(card.visible, "F1 shows them")
	await _key(KEY_ESCAPE)
	_expect(not card.visible and is_instance_valid(mission) and mission.is_inside_tree(), "Esc closes them and stays in the mission")
	print("CONTROLS TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _press(button: int, from: Vector2, to: Vector2) -> void:
	for step in 3:
		# Events come in window pixels; headless the window is tiny.
		var at: Vector2 = root.get_final_transform() * (from if step == 0 else to)
		if step == 1:
			var move := InputEventMouseMotion.new()
			move.position = at
			move.global_position = at
			Input.parse_input_event(move)
		else:
			var press := InputEventMouseButton.new()
			press.button_index = button
			press.pressed = step == 0
			press.position = at
			press.global_position = at
			Input.parse_input_event(press)
		for wait in 2:
			await process_frame


func _key(code: int) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		Input.parse_input_event(key)
		for wait in 2:
			await process_frame


func _expect(ok: bool, what: String) -> void:
	if not ok:
		print("WRONG: ", what)
		_failed = true
