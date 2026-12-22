extends SceneTree
## The MOUT setup's Equipment grid: picks made through its drop-downs reach the
## squad that spawns, "Default kit" puts the default mix back, and matched
## enemy gear follows the picks.
##   godot4 --headless --fixed-fps 60 -s tools/practice_kit_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok    " if ok else "WRONG:", what])
	_failed = _failed or not ok


func _run() -> void:
	var practice_script: GDScript = load("res://scenes/mission/practice_run.gd")
	practice_script.kit_picks = {}
	practice_script.squad_size = 4
	var mission: Node3D = (load("res://scenes/mission/maps/mout_house.tscn") as PackedScene).instantiate()
	root.add_child(mission)
	await process_frame
	var practice: Node = mission._practice
	var panel: Control = practice.make_setup()
	root.add_child(panel)
	await process_frame
	var grid: GridContainer = _find(panel, "GridContainer")
	_expect(grid != null and grid.get_child_count() == 9 * 5, "a header and a row of nine per operator")
	# Row 1 (the first operator): long gun none, pistol, suppressed off,
	# plates, helmet, 3 flashbangs, tools: tick the medkit.
	var row := 9
	_pick(grid.get_child(row + 1), "none")
	(grid.get_child(row + 3) as CheckBox).button_pressed = false
	_pick(grid.get_child(row + 4), "Plate")
	_pick(grid.get_child(row + 5), "Ballistic")
	_pick(grid.get_child(row + 6), "3")
	var tools: MenuButton = grid.get_child(row + 8)
	var popup := tools.get_popup()
	for i in popup.item_count:
		if popup.get_item_text(i).to_lower().contains("trauma"):
			popup.index_pressed.emit(i)
	var kit: Loadout = practice_script.loadout_for(0)
	_expect(kit.primary == null and kit.secondary != null, "no long gun, the pistol only: %s" % kit.secondary)
	_expect(kit.armor != null and kit.armor.id == &"plate_carrier", "plates: %s" % kit.armor)
	_expect(kit.helmet != null, "a helmet")
	_expect(kit.utility.filter(func(u): return u.id == &"flashbang").size() == 3, "three flashbangs")
	_expect(kit.utility.any(func(u): return u.id == &"medkit"), "the medkit ticked on")
	_expect(not kit.is_suppressed(ItemData.Slot.SECONDARY), "suppressor off")
	_pick(grid.get_child(row + 7), "6")
	_expect(practice_script.loadout_for(0).secondary_mags == 6, "six spare pistol mags picked: %d" % practice_script.loadout_for(0).secondary_mags)
	# Both guns off: he still gets the pistol.
	_pick(grid.get_child(row + 2), "none")
	_expect(practice_script.loadout_for(0).secondary != null, "both guns off still leaves the pistol")
	_pick(grid.get_child(row + 1), "Carbine")
	# The run spawns with it.
	practice_script.matched_gear = true
	panel.queue_free()
	practice.start()
	await create_timer(1.0).timeout
	var first = mission.operators[0]
	_expect(first.data.loadout.primary != null and first.data.loadout.primary.id == &"carbine" and first.data.loadout.helmet != null,
		"the first operator went in with the carbine and the helmet")
	_expect(practice.matched_kit(0).armor.id == &"plate_carrier", "matched enemy gear follows the picks")
	practice_script.matched_gear = false
	# Default kit puts it back.
	panel = practice.make_setup()
	root.add_child(panel)
	await process_frame
	var reset: Button = _find_text(panel, "Default kit")
	reset.pressed.emit()
	_expect(practice_script.kit_picks.is_empty() and practice_script.loadout_for(0).primary != null and practice_script.loadout_for(0).primary.id == &"smg",
		"Default kit puts the default mix back")
	print("PRACTICE KIT TEST %s" % ("FAILED" if _failed else "OK"))
	quit()


func _pick(drop: OptionButton, text: String) -> void:
	for i in drop.item_count:
		if drop.get_item_text(i).to_lower().begins_with(text.to_lower()):
			drop.select(i)
			drop.item_selected.emit(i)
			return
	print("  no '%s' in %s" % [text, range(drop.item_count).map(func(i): return drop.get_item_text(i))])
	_failed = true


func _find(node: Node, type: String) -> Node:
	if node.get_class() == type:
		return node
	for child in node.get_children():
		var found := _find(child, type)
		if found:
			return found
	return null


func _find_text(node: Node, text: String) -> Node:
	if node is Button and (node as Button).text == text:
		return node
	for child in node.get_children():
		var found := _find_text(child, text)
		if found:
			return found
	return null
