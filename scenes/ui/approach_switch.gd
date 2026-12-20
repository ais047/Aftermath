class_name ApproachSwitch
extends PanelContainer
## The QUIET / LOUD switch at the bottom of the screen: how every door and room
## from now on is done, until it's changed. Click a side or press X. Works while
## paused. SquadCommand.manner holds the choice.

const CHOICES := [
	[Posture.Approach.QUIET, "QUIET", "Slow and silent: try the handle and open it, pick the lock if it's locked (someone needs a lockpick), no flashbang.", Color(0.45, 0.9, 1.0)],
	[Posture.Approach.BREACH, "LOUD", "Fast: try the handle and kick it in. A locked door takes a breaching tool. Then a flashbang.", Color(1.0, 0.62, 0.3)],
]
const MARGIN := 12.0

var _command: SquadCommand
var _buttons := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_theme_stylebox_override(&"panel", _box(Color(0.05, 0.06, 0.07, 0.85), 6.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	add_child(row)
	for choice: Array in CHOICES:
		var button := Button.new()
		button.text = choice[1]
		button.tooltip_text = "%s  [X] switches." % choice[2]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		# On the press, not the release: things move while you click.
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.custom_minimum_size = Vector2(130, 46)
		button.add_theme_font_size_override(&"font_size", 22)
		for state: StringName in [&"normal", &"hover"]:
			button.add_theme_stylebox_override(state, _box(Color(0.14, 0.16, 0.18, 0.9), 4.0))
		for state: StringName in [&"pressed", &"hover_pressed"]:
			button.add_theme_stylebox_override(state, _box(choice[3], 4.0))
		button.add_theme_color_override(&"font_color", Color(0.6, 0.64, 0.68))
		for state: StringName in [&"font_pressed_color", &"font_hover_pressed_color"]:
			button.add_theme_color_override(state, Color(0.04, 0.05, 0.06))
		button.pressed.connect(func() -> void: _command.set_manner(choice[0]))
		row.add_child(button)
		_buttons[choice[0]] = button
	var key := Label.new()
	key.text = "[X]"
	key.add_theme_color_override(&"font_color", Color(0.6, 0.64, 0.68))
	row.add_child(key)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN


func setup(command: SquadCommand) -> void:
	_command = command
	command.manner_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	for approach: Posture.Approach in _buttons:
		(_buttons[approach] as Button).set_pressed_no_signal(approach == _command.manner)


func _box(color: Color, margin: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(4)
	style.set_content_margin_all(margin)
	return style
