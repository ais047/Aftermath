extends SceneTree
## Sends the squad in through the house's back door the way a click does, and
## checks they use that door and go in the right way for the situation.
##   godot4 --headless --fixed-fps 60 -s tools/door_test.gd -- quiet|picked|blown|loud|raid|rush|quietrush|switch|single|askquiet|nopick|notools|hard|clicks|bothways|inside|menu|arrest|school_quiet|school_hard|school_auto|school_menu [trace every n frames]

var _mode := "quiet"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_mode = args[0]
	if _mode.begins_with("school"):
		await _check_school()
		return
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	mission.hostiles[0].set_dormant(true)
	var squad = mission.squad_command
	# Seasoned enough to go in quiet (Unit.QUIET_TACTICS, QUIET_LEVEL).
	for member in mission.operators:
		member.data.tactics = maxi(member.data.tactics, 80)
		member.data.level = maxi(member.data.level, 3)
	if _mode == "menu":
		await _check_menu(mission)
		return
	if _mode == "arrest":
		await _check_arrest(mission)
		return
	if _mode == "bothways":
		mission.queue_free()
		await process_frame
		await _check_both_ways()
		return
	if _mode == "inside":
		await _check_inside(mission)
		return
	if _mode == "clicks":
		await _check_clicks(mission)
		return
	var doorway = mission.get_node("Level/Doorways/Yard")
	var front = mission.get_node("Level/Doorways/Porch")
	var room = mission.get_node("Level/Rooms/Twinbedroom")
	for member in mission.operators:
		member.data.tactics = 80
		member.loadout.utility.clear()
		member.loadout.utility.append(load("res://resources/items/flashbang.tres"))
	if _mode not in ["nopick", "notools"]:
		mission.operators[3].loadout.utility.append(load("res://resources/items/lockpick.tres"))
	if _mode != "notools":
		mission.operators[2].loadout.utility.append(load("res://resources/items/haligan.tres"))
	for member in mission.operators:
		# No shotgun: this is about the other ways in.
		member.loadout.primary = load("res://resources/items/smg.tres")
	if _mode == "raid":
		mission.cqb.posture = 1
		for member in mission.operators:
			member.posture = 1
	doorway.door_node.locked = _mode in ["picked", "askquiet", "blown", "loud", "rush", "quietrush", "nopick", "notools"]
	squad.select(mission.operators.slice(0, 1 if _mode == "single" else 4))
	print("HINT ", squad.door_hint(doorway))
	squad.order_through(doorway, false, {"rush": 3, "quietrush": 4, "switch": 2, "askquiet": 1, "nopick": 1, "hard": 2, "notools": 2}.get(_mode, 0))
	if _mode == "askquiet":
		# Shooting somewhere else doesn't change a quiet entry that was asked for.
		mission.cqb.notice_noise()
	if _mode == "loud":
		mission.cqb.notice_noise()
	var hurried := false
	var seen := {}
	var opened := -1
	var led := false
	var strayed := false
	# While someone works the closed door, another has his gun up on it, with
	# the one working it out of his line.
	var working := 0
	var covered := 0
	for frame in 5400:
		await physics_frame
		for member in mission.operators:
			seen[member.activity()] = true
		if args.size() > 1 and frame % int(args[1]) == 0:
			for member in mission.operators:
				print("TRACE %5.1f %s %s at %v orders %s door %s room %s rush %s %s" % [frame / 60.0, member.squad_number,
					member.activity(), member.global_position.snapped(Vector3.ONE * 0.1), member.orders, member.order_door,
					member.order_room.name if member.order_room else "-", member.rushing, mission.cqb.describe()])
		# Found out halfway through picking the lock.
		if _mode == "blown" and seen.has("Pick lock") and not seen.has("found out"):
			seen["found out"] = true
			mission.cqb.notice_noise()
		# Told to rush while they're lined up on the door.
		if _mode == "switch" and not hurried and mission.operators[0].cqb_task.get("kind", "") == "stack":
			hurried = true
			squad.set_hurry(true)
			seen.clear()
			continue
		led = led or mission.operators[0].cqb_task.get("kind", "") in ["stack", "breach"]
		if not doorway.door_node.is_open:
			var worker = null
			for member in mission.operators:
				if member.activity() in ["Check door", "Pick lock", "Pry door", "Kick door", "Set charge"]:
					worker = member
			if worker:
				working += 1
				for member in mission.operators:
					if member != worker and member.activity().begins_with("Cover door") and member.weapon.readiness > 0.8 \
							and Geometry3D.get_closest_point_to_segment(worker.global_position, member.global_position, doorway.global_position).distance_to(worker.global_position) > 0.5:
						covered += 1
						break
		# Nobody may be inside before the chosen door is open.
		if opened < 0:
			for member in mission.operators:
				for inside in get_nodes_in_group("rooms"):
					strayed = strayed or inside.contains_point(member.global_position)
		if opened < 0 and doorway.door_node.is_open:
			opened = frame
		var lead = mission.operators[0].fire_team.leader() if mission.operators[0].fire_team else mission.operators[0]
		if opened >= 0 and not lead.has_order and lead.cqb_task.is_empty() and mission.clearance.room_progress(room) >= 0.7:
			var flashes := 0
			for member in mission.operators:
				flashes += 0 if member.loadout.utility.any(func(u): return u.id == &"flashbang") else 1
			var ok: bool = not front.door_node.is_open
			match _mode:
				"quiet", "single": ok = ok and flashes == 0 and not seen.has("Pick lock")
				"picked": ok = ok and flashes == 0 and seen.has("Pick lock") and not seen.has("Kick door")
				"blown": ok = ok and seen.has("Pick lock") and seen.has("Pry door") and flashes == 1
				"nopick": ok = ok and seen.has("Check door") and seen.has("Pry door") and not seen.has("Pick lock")
				"notools": ok = ok and seen.has("Check door") and seen.has("Kick door")
				"askquiet": ok = ok and flashes == 0 and seen.has("Pick lock") and not seen.has("Kick door")
				"hard": ok = ok and flashes == 1 and seen.has("Check door") and seen.has("Kick door")
				"loud": ok = ok and seen.has("Check door") and seen.has("Pry door") and not seen.has("Kick door") and flashes == 1
				"raid": ok = ok and flashes == 1
				"rush": ok = ok and flashes == 0 and not seen.has("Stack")
				"quietrush": ok = ok and flashes == 0 and not seen.has("Stack") and seen.has("Pick lock") and not seen.has("Kick door")
				"switch": ok = ok and hurried and flashes == 0 and not seen.has("Stack")
			if _mode not in ["single", "rush", "quietrush", "switch"] and working > 30 and covered < working * 0.6:
				ok = false
				print("door covered %d of %d frames while worked" % [covered, working])
			if strayed or led == (_mode in ["rush", "quietrush", "switch"]):
				ok = false
				print("strayed ", strayed, ", leader stacked ", led)
			# The team's own update ends the rush a frame later, and whoever is
			# still running in keeps rushing until they're there.
			for settle in 300:
				await physics_frame
				if settle >= 5 and not mission.operators.any(func(m): return m.has_order):
					break
			if mission.operators.any(func(m): return m.approach != 0):
				ok = false
				print("still on the old approach after the order ended")
			print("DOOR %s %s open %.1fs done %.1fs flashes %d door covered %d%% of the work %s" % [_mode, "OK" if ok else "WRONG",
				opened / 60.0, frame / 60.0, flashes, roundi(100.0 * covered / maxf(working, 1)), seen.keys()])
			quit(0 if ok else 1)
			return
	print("DOOR %s TIMEOUT opened %d orders %s %s" % [_mode, opened, mission.operators[0].orders, seen.keys()])
	quit(1)


## John on his own at the school, with shots going off: the same choices.
func _check_school() -> void:
	var mission = load("res://scenes/mission/school_tutorial.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	for node in mission.get_children():
		if node.has_method("_ask_officer"):
			node.free()
			break
	paused = false
	for hostile in mission.hostiles:
		hostile.set_dormant(true)
	var dialog = mission.get_node("UI/DialogBox")
	dialog.playing = false
	dialog.hide()
	var you = mission.operators[0]
	you.orders_only = true
	if _mode == "school_menu":
		await _check_menu(mission)
		return
	var doorway = mission.get_node("Level/Doorways/" + ("LoungeDoor" if _mode == "school_quiet" else "LibraryDoor"))
	mission.squad_command.select(mission.operators)
	mission.squad_command.order_through(doorway, false, {"school_quiet": 1, "school_hard": 2}.get(_mode, 0))
	var seen := {}
	for frame in 3600:
		await physics_frame
		if frame % 180 == 0:
			mission.cqb.notice_noise()
		seen[you.activity()] = true
		if doorway.door_node.is_open and not you.has_order and you.cqb_task.is_empty():
			var ok := true
			match _mode:
				"school_quiet": ok = seen.has("Check door") and seen.has("Kick door") # he has no tools on him
				"school_hard": ok = seen.has("Check door") and seen.has("Kick door")
				"school_auto": ok = not seen.has("Stack")
			print("DOOR %s %s done %.1fs %s" % [_mode, "OK" if ok else "WRONG", frame / 60.0, seen.keys()])
			quit(0 if ok else 1)
			return
	print("DOOR %s TIMEOUT at %s %s" % [_mode, you.global_position, seen.keys()])
	quit(1)


## Real mouse and key events, with the clock running or frozen: the switch at
## the bottom sets how a click on a door is done, stays set for the next one,
## changes an order already given, a second click keeps the pace, and C rushes.
func _check_menu(mission) -> void:
	var squad = mission.squad_command
	var doorway = mission.get_node("Level/Doorways/" + ("LibraryDoor" if _mode.begins_with("school") else "Porch"))
	# The team leader: teams are put in file by position, so not always the first on the roster.
	var lead = mission.operators[0] if _mode.begins_with("school") or mission.operators[0].fire_team == null else mission.operators[0].fire_team.leader()
	if _mode.begins_with("school"):
		lead.global_position = Vector3(-10, 0, 0.5)
	squad.select(mission.operators)
	var buttons: Dictionary = {}
	for child in mission.get_node("UI").get_children():
		if child.get_script() and child.get_script().get_global_name() == &"ApproachSwitch":
			buttons = child._buttons
	var ok := buttons.size() == 2
	for live in [false, true]:
		for pick in [1, 2]:
			paused = not live
			for settle in 60:
				await process_frame
			# Not a double click on the last one.
			OS.delay_msec(450)
			await _mouse(buttons[pick].get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
			var set_to: bool = squad.manner == pick and buttons[pick].button_pressed and not buttons[3 - pick].button_pressed
			var kept: bool = squad.selected.size() == mission.operators.size()
			await _mouse(root.get_camera_3d().unproject_position(doorway.global_position + Vector3.UP), MOUSE_BUTTON_RIGHT)
			var ordered: bool = lead.order_room != null and lead.approach == pick
			await _key(KEY_X)
			var switched: bool = lead.approach == 3 - pick and squad.manner == 3 - pick and buttons[3 - pick].button_pressed
			print("  %s %s: set %s, selection kept %s, ordered %s, X changes it %s" % ["live" if live else "frozen",
				buttons[pick].text, set_to, kept, ordered, switched])
			ok = ok and set_to and kept and ordered and switched
	paused = true
	OS.delay_msec(450)
	for settle in 60:
		await process_frame
	var door_at: Vector2 = root.get_camera_3d().unproject_position(doorway.global_position + Vector3.UP)
	await _mouse(door_at, MOUSE_BUTTON_RIGHT)
	await _mouse(door_at, MOUSE_BUTTON_RIGHT)
	# Twice is no faster than the switch says.
	var rushed: bool = not lead.rushing
	await _key(KEY_C)
	await _key(KEY_X)
	rushed = rushed and squad.hurry and lead.approach == 3
	OS.delay_msec(450)
	await _mouse(door_at, MOUSE_BUTTON_RIGHT)
	rushed = rushed and lead.approach == 3 and lead.order_door == null
	await _key(KEY_C)
	rushed = rushed and not squad.hurry and lead.approach == 2
	print("DOOR %s %s double click keeps the pace, C rushes %s" % [_mode, "OK" if ok and rushed else "WRONG", rushed])
	quit(0 if ok and rushed else 1)


func _key(code: Key) -> void:
	for down in [true, false]:
		var press := InputEventKey.new()
		press.keycode = code
		press.physical_keycode = code
		press.pressed = down
		Input.parse_input_event(press)
		for held in 3:
			await process_frame


func _mouse(at: Vector2, button: MouseButton) -> void:
	at = root.get_final_transform() * at
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	await process_frame
	for down in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = button
		press.pressed = down
		press.position = at
		press.global_position = at
		Input.parse_input_event(press)
		for held in 3:
			await process_frame


## Someone gives up behind the door while the team is stacking on it: they
## still have to get it open and cuff him.
func _check_arrest(mission) -> void:
	var suspect = mission.hostiles[0]
	suspect.hostile_role = 0
	suspect.global_position = Vector3(4.5, 0, -4.2)
	suspect.crouching = false
	var squad = mission.squad_command
	squad.select(mission.operators)
	squad.order_through(mission.get_node("Level/Doorways/Yard"))
	var asked := -1
	for frame in 5400:
		await physics_frame
		if asked < 0 and mission.operators[0].cqb_task.get("kind", "") == "stack":
			asked = frame
			suspect.set_dormant(false)
			suspect.set_custody(1)
		if asked >= 0:
			for member in mission.operators:
				if suspect.in_play():
					member.perception.report_contact(suspect, suspect.global_position)
			if not suspect.in_play():
				print("DOOR arrest OK cuffed %.1fs after he gave up" % ((frame - asked) / 60.0))
				quit(0)
				return
	print("DOOR arrest STUCK ", mission.cqb.describe())
	for member in mission.operators:
		print("DOOR   ", member.activity(), " at ", member.global_position)
	quit(1)


## Nothing cleared yet, from every room: an order through any door starts on the
## side they get to first, so never by going through it and turning back.
func _check_both_ways() -> void:
	var tried := 0
	var wrong := 0
	for map_name in ["house", "mout_house", "gang_bar", "farmhouse"]:
		var mission = load("res://scenes/mission/maps/%s.tscn" % map_name).instantiate()
		root.add_child(mission)
		await mission.started
		var squad = mission.squad_command
		for doorway in get_nodes_in_group("doorways"):
			for room in get_nodes_in_group("rooms"):
				var from: Vector3 = room.floor_point(squad.get_world_3d().navigation_map)
				var into: Vector3 = squad._way_in(doorway, from)
				var near: Vector3 = doorway.global_position - into * 0.9
				var path = squad._path(from, near)
				tried += 1
				if squad._goes_through(doorway, path) or not squad._way_around(from, near).is_empty() \
						or (squad._room_past(doorway, into) == room):
					wrong += 1
					print("  %s: %s from %s" % [map_name, doorway.name, room.name])
		mission.queue_free()
		await process_frame
	print("DOOR bothways %s tried %d wrong %d" % ["OK" if wrong == 0 else "WRONG", tried, wrong])
	quit(0 if wrong == 0 else 1)


## In by the back, then told to take the front door: through the house, not out
## and round.
func _check_inside(mission) -> void:
	var squad = mission.squad_command
	var front = mission.get_node("Level/Doorways/Porch")
	var start: Vector3 = mission.get_node("Level/Rooms/Twinbedroom").floor_point(squad.get_world_3d().navigation_map)
	for i in mission.operators.size():
		mission.operators[i].global_position = start + Vector3(0.6 * (i % 2), 0, 0.6 * (i / 2))
	await physics_frame
	squad.select(mission.operators)
	print("HINT ", squad.door_hint(front))
	squad.order_through(front, false, 2)
	for frame in 5400:
		await physics_frame
		var out: bool = mission.operators.any(func(m): return squad._room_at(m.global_position) == null \
				and m.global_position.distance_to(front.global_position) > 1.0)
		if front.door_node.is_open or out:
			print("DOOR inside %s front door open %s after %.1fs" % ["OK" if front.door_node.is_open else "WRONG", front.door_node.is_open, frame / 60.0])
			quit(0 if front.door_node.is_open else 1)
			return
	print("DOOR inside TIMEOUT")
	quit(1)


## From every camera angle: clicking a door's face finds that door, or
## something nearer that hides it, and never a different one behind it.
func _check_clicks(mission) -> void:
	var squad = mission.squad_command
	var camera = mission.camera_rig
	mission.set_process(false)
	var right := 0
	var hidden := 0
	var wrong := 0
	for turn in 8:
		camera.rotation.y = TAU * turn / 8.0 + 0.3
		for doorway in get_nodes_in_group("doorways"):
			camera.global_position = doorway.global_position
			await process_frame
			var view: Camera3D = root.get_camera_3d()
			var at: Vector3 = doorway.global_position + Vector3.UP * (1.1 if doorway.has_closed_door() else 0.0)
			var screen := view.unproject_position(at)
			var found = squad._doorway_at(screen, squad._ground_point(screen))
			if found == doorway:
				right += 1
			elif found == null:
				hidden += 1
			else:
				wrong += 1
	print("DOOR clicks %s right %d hidden by a wall %d wrong %d" % ["OK" if wrong == 0 and right > hidden else "WRONG", right, hidden, wrong])
	quit(0 if wrong == 0 and right > hidden else 1)
