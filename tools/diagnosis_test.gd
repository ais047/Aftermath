extends SceneTree
## The MOUT diagnosis panel and its overlay (DiagnosisPanel, DiagnosisOverlay):
## with the AI playing the MOUT house, the panel lists what each operator is
## assessing, and the overlay draws unchecked floor, labelled dangers and who
## covers what. Prints a sample of each. Then a man heard behind a wall: the
## danger is the way into his room, not the wall (AngleWatch.ways_to).
##   godot4 --headless --fixed-fps 60 -s tools/diagnosis_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	gs.tutorial_done = true
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.squad_size = 4
	practice.hostile_count = 3
	practice.seed_override = 2
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	var panel = null
	for node in mission.get_node("UI").get_children():
		if node.get_script() == load("res://scenes/ui/diagnosis_panel.gd"):
			panel = node
	_expect(panel != null, "the MOUT house has a diagnosis panel")
	if panel == null:
		_end()
		return
	panel.visible = true
	var drew := {floor = 0, labels = 0, kinds = {}}
	var assessing := 0
	var sample := ""
	for i in 12 * 60:
		await physics_frame
		if i % 60 != 59 or mission._finished:
			continue
		var overlay = panel._overlay
		var labels: Array = overlay._labels.filter(func(l) -> bool: return l.visible)
		drew.labels = maxi(drew.labels, labels.size())
		drew.floor = maxi(drew.floor, mission.clearance.unchecked_points().size())
		for label in labels:
			var kind: String = label.text.split(" ")[0]
			drew.kinds[kind] = true
		var text: String = panel._text.text
		var count := text.count("assessing:")
		if count > assessing:
			assessing = count
			var at := text.find("assessing:")
			sample = text.substr(at, 260)
	print("panel: %d operators with an assessing line; e.g. %s" % [assessing, sample])
	print("overlay: up to %d unchecked squares, up to %d danger labels, kinds %s" % [drew.floor, drew.labels, drew.kinds.keys()])
	_expect(assessing == mission.operators.size(), "every operator has an assessing line")
	_expect(drew.labels > 0, "the overlay labels dangers")
	await _heard(mission)
	panel.visible = false
	panel._unhandled_key_input(_key(KEY_I))
	_expect(panel.visible and panel._overlay.visible, "I shows the panel and the overlay together")
	panel._unhandled_key_input(_key(KEY_I))
	_expect(not panel.visible and not panel._overlay.visible, "and hides both")
	_end()


## An operator who hears a gunman: in Room A with him in Room B, the doorway
## between them; in the Hall, where no way into Room B is in view, nothing;
## in the same room, the spot itself.
func _heard(mission) -> void:
	var op = mission.operators[0]
	var foe = null
	for hostile in mission.hostiles:
		if not hostile.is_dead and hostile.is_threat():
			foe = hostile
	if foe == null:
		print("heard: no gunman left to hear, skipped")
		return
	var angles = mission.clearance.angles
	var heard_at := Vector3(1.0, 0.0, -5.0)
	var cases := [["in Room A, him in Room B", Vector3(1.0, 0.0, 3.0), heard_at], ["in the Hall, him in Room B", Vector3(-4.5, 0.0, -4.0), heard_at],
			["in Room A, him in Room A", Vector3(1.0, 0.0, 4.0), Vector3(1.0, 0.0, 1.0)]]
	var found := []
	for case in cases:
		op.global_position = NavigationServer3D.map_get_closest_point(op.get_world_3d().navigation_map, case[1])
		op.perception.contacts.clear()
		op.perception.report_contact(foe, case[2])
		await physics_frame
		var kinds := []
		var at_spot := false
		for danger in angles.assess(op):
			if danger.kind in ["door to contact", "heard", "last seen"]:
				kinds.append(danger.kind)
				at_spot = at_spot or Vector2(danger.point.x - case[2].x, danger.point.z - case[2].z).length() < 0.3
		print("heard, %s: %s%s" % [case[0], kinds, " (at the spot)" if at_spot else ""])
		found.append([kinds, at_spot])
	_expect(found[0][0].has("door to contact") and not found[0][1], "behind the wall, the doorway into his room, not the wall")
	_expect(found[1][0].is_empty(), "with no way into his room in view, nothing to aim at")
	_expect(found[2][1], "in the same room, the spot itself")


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func _end() -> void:
	print("DIAGNOSIS TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
