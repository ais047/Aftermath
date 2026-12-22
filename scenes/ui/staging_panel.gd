class_name StagingPanel
extends PanelContainer
## Before the mission starts: the squad is still in the vans and time is frozen.
## The player sets up the raid here: QUIET / LOUD and METHODICAL / RUSH on the
## switches below (ApproachSwitch), AI or their own command, and can plan
## orders already (they're carried out once the squad is out).
## EXECUTE or Space starts it (executed); the Mission unpauses and the squad
## climbs out (Mission._dismount).

signal executed

var _command: SquadCommand
var _commander: AiCommander
var _command_button: Button
var _done := false


func setup(command: SquadCommand, commander: AiCommander, location: String, posture_name: String, operators: int, vans: int) -> void:
	_command = command
	_commander = commander
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The pause sign stays off: this owns the pause (PauseOverlay).
	add_to_group(&"modal")
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 70)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	add_child(box)
	var title := Label.new()
	title.text = "STAGING"
	title.add_theme_font_size_override(&"font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var about := Label.new()
	about.text = "%s · %s\n%d operator%s in %d van%s, waiting on your word." % [location if location else "On site", posture_name,
		operators, "" if operators == 1 else "s", vans, "" if vans == 1 else "s"]
	about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(about)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 10)
	box.add_child(row)
	if commander:
		_command_button = Button.new()
		_command_button.tooltip_text = "Let the AI run the raid (you can still step in at any time), or give every order yourself. Y switches in the mission too."
		_command_button.pressed.connect(func() -> void:
			_commander.set_active(not _commander.active)
			_refresh())
		row.add_child(_command_button)
	var hint := Label.new()
	hint.text = "Quiet or loud, methodical or rush: the switches at the bottom (X, C).\nOrders given now are carried out once they're out of the vans."
	hint.add_theme_color_override(&"font_color", Color(0.75, 0.75, 0.75))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	var go := Button.new()
	go.text = "EXECUTE  (Space)"
	go.add_theme_font_size_override(&"font_size", 22)
	go.custom_minimum_size = Vector2(260, 48)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.pressed.connect(execute)
	box.add_child(go)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		execute()


## Starts the mission: the squad gets out.
func execute() -> void:
	if _done:
		return
	_done = true
	executed.emit()
	queue_free()


func _refresh() -> void:
	if _command_button:
		_command_button.text = "Command: AI" if _commander.active else "Command: you"
