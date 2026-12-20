class_name ControlsHelp
extends PanelContainer
## All the controls on one card. F1 or the button in the top corner opens and
## closes it. Nothing else explains the keys all the time: the cursor says what a
## click will do (OrderTag) and the buttons say their keys.

const SECTIONS := [
	["Select", [
		["Click", "an operator, with their team (Alt: just them)"],
		["Drag", "a box round several"],
		["1-0", "by number, twice for their team"],
		["Tab", "everyone"],
		["Shift", "add to the selection"],
	]],
	["Right-click to send them", [
		["a door", "go in through it"],
		["a room", "clear it"],
		["a hallway", "clear that stretch"],
		["a teammate", "stack up behind them"],
		["twice", "go to that exact spot"],
		["hold and drag", "go there and face that way"],
		["Shift", "add it after the current order"],
		["Ctrl", "just move, don't clear"],
	]],
	["Orders", [
		["X", "quiet / loud"],
		["C", "methodical / rush"],
		["H", "stop and hold here"],
		["V", "form up on the point man"],
		["Backspace", "take back the last waypoint"],
		["G / U", "make a team / split up"],
	]],
	["View", [
		["Space", "pause (orders still work)"],
		["WASD", "pan, or drag with the middle button"],
		["Q / E", "rotate"],
		["Wheel", "zoom"],
	]],
]
const KEY_COLOR := Color(1.0, 0.82, 0.4)
const TEXT_COLOR := Color(0.85, 0.88, 0.9)

var button: Button


## `extra` are more lines for the last section: [key, what].
func _init(extra: Array = []) -> void:
	z_index = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_theme_stylebox_override(&"panel", Hud.box(Color(0.04, 0.05, 0.06, 0.94), 20.0))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 40)
	add_child(columns)
	var sides: Array[VBoxContainer] = []
	for i in 2:
		var side := VBoxContainer.new()
		side.add_theme_constant_override(&"separation", 5)
		columns.add_child(side)
		sides.append(side)
	for i in SECTIONS.size():
		var lines: Array = SECTIONS[i][1]
		_add_section(sides[i / 2], SECTIONS[i][0], lines + extra if i == SECTIONS.size() - 1 else lines)
	button = Button.new()
	button.text = "Controls  [F1]"
	button.process_mode = Node.PROCESS_MODE_ALWAYS
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 17)
	for state: StringName in [&"normal", &"hover", &"pressed"]:
		button.add_theme_stylebox_override(state, Hud.box(Color(0.05, 0.06, 0.07, 0.8 if state == &"normal" else 0.95), 8.0))
	button.pressed.connect(toggle)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	get_parent().add_child.call_deferred(button)
	button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hide()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		toggle()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed(&"ui_cancel"):
		# Esc closes the card rather than leaving the mission.
		hide()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	visible = not visible


func _add_section(side: VBoxContainer, title: String, lines: Array) -> void:
	if side.get_child_count() > 0:
		var gap := Control.new()
		gap.custom_minimum_size.y = 10
		side.add_child(gap)
	side.add_child(_label(title, 20, Color.WHITE))
	for line: Array in lines:
		var row := HBoxContainer.new()
		var key := _label(line[0], 17, KEY_COLOR)
		key.custom_minimum_size.x = 130
		row.add_child(key)
		row.add_child(_label(line[1], 17, TEXT_COLOR))
		side.add_child(row)


func _label(text: String, size_: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size_)
	label.add_theme_color_override(&"font_color", color)
	return label
