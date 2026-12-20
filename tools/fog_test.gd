extends SceneTree
## Checks that a hostile shows only while someone faces him, leaves a "?" when
## they turn away, and that the cleared room he was lost in has to be done again.
##   godot4 --headless --fixed-fps 60 -s tools/fog_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	mission.practice_hostiles = Vector2i(1, 1)
	root.add_child(mission)
	await mission.started
	var fog = mission.fog
	var map = mission.clearance
	var op = mission.operators[0]
	await _wait(5)
	var inside := get_nodes_in_group("doorways").filter(func(d) -> bool: return d.room_positive and d.room_negative)
	_expect(get_nodes_in_group("rooms").all(func(r) -> bool: return not fog.knows_room(r)), "no room is known from outside")
	_expect(not inside.is_empty() and inside.all(func(d) -> bool: return not fog.knows_door(d)), "no inside door is known from outside")
	_expect(get_nodes_in_group("doorways").any(func(d) -> bool: return fog.knows_door(d)), "the way in is known")
	var foe = mission.hostiles[0]
	for unit in mission.operators + mission.hostiles:
		unit.brain.set_physics_process(false)
		unit.clear_look()
	op.global_position = Vector3(-1, 0, -3.4)
	foe.global_position = Vector3(3.2, 0, -3.4)
	var reopened := []
	map.room_reopened.connect(func(room, _enemy) -> void: reopened.append(room))
	op.face_direction(Vector3.RIGHT, true)
	await _wait(60)
	_expect(foe.visible, "he shows while faced")
	var room = Room.find_at(map._rooms, foe.global_position)
	_expect(fog.knows_room(room), "a room is known once seen")
	# Call the whole house clear.
	for i in map._points.size():
		map._cleared[i] = 1
	map._remaining = 0
	map._room_remaining.fill(0)
	op.face_direction(Vector3.LEFT, true)
	await _wait(6)
	_expect(foe.visible, "he doesn't flicker off at once")
	await _wait(40)
	_expect(not foe.visible, "he's hidden behind their backs")
	_expect(fog._marks.has(foe), "a ? marks where he was")
	_expect(reopened.is_empty(), "the room isn't reopened at once")
	await _wait(90)
	_expect(reopened == [room], "the room he was lost in is reopened")
	_expect(map.room_progress(room) < 0.9, "it has to be cleared again")
	# He moves off while nobody looks; the old spot turns out empty.
	foe.global_position = Vector3(30, 0, 30)
	op.face_direction(Vector3.RIGHT, true)
	await _wait(10)
	_expect(not fog._marks.has(foe), "looking at the spot clears the ?")
	print("FOG TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
