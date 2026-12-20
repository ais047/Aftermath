class_name ApproachSwitch
extends PanelContainer
## The two switches at the bottom of the screen: QUIET / LOUD (X) and METHODICAL /
## RUSH (C). They say how every door and room from now on is done, until they're
## changed. Click a side or press the key. Works while paused. The other orders
## sit above them (OrderBar).
## SquadCommand.manner and SquadCommand.hurry hold the choices.

const CHOICES := [
	[Posture.Approach.QUIET, "QUIET", "Slow and silent: try the handle and open it, pick the lock if it's locked (someone needs a lockpick), no flashbang.", Color(0.45, 0.9, 1.0)],
	[Posture.Approach.BREACH, "LOUD", "Fast: try the handle and kick it in. A locked door takes a breaching tool. Then a flashbang.", Color(1.0, 0.62, 0.3)],
]
const PACES := [
	[false, "METHODICAL", "Stack on every door, go in as a team, and search each room properly.", Color(0.6, 0.95, 0.6)],
	[true, "RUSH", "Run there and go straight in: no stacking, no flashbang, a fast look at each room. Riskier.", Color(1.0, 0.4, 0.35)],
]
const MARGIN := 12.0

var _command: SquadCommand
var _orders: OrderBar
var _buttons := {}
var _pace_buttons := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_theme_stylebox_override(&"panel", _box(Color(0.05, 0.06, 0.07, 0.85), 6.0))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 7)
	add_child(rows)
	_orders = OrderBar.new()
	rows.add_child(_orders)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	rows.add_child(row)
	_add_pair(row, CHOICES, "X", _buttons, func(value: Posture.Approach) -> void: _command.set_manner(value))
	var gap := VSeparator.new()
	gap.add_theme_constant_override(&"separation", 22)
	row.add_child(gap)
	_add_pair(row, PACES, "C", _pace_buttons, func(value: bool) -> void: _command.set_hurry(value))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN


## One switch: its buttons, then the key that flips it.
func _add_pair(row: HBoxContainer, choices: Array, key_name: String, buttons: Dictionary, pick: Callable) -> void:
	for choice: Array in choices:
		var button := Button.new()
		button.text = choice[1]
		button.tooltip_text = "%s  [%s] switches." % [choice[2], key_name]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		# On the press, not the release: things move while you click.
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.custom_minimum_size = Vector2(130, 40)
		button.add_theme_font_size_override(&"font_size", 22)
		for state: StringName in [&"normal", &"hover"]:
			button.add_theme_stylebox_override(state, _box(Color(0.14, 0.16, 0.18, 0.9), 8.0))
		for state: StringName in [&"pressed", &"hover_pressed"]:
			button.add_theme_stylebox_override(state, _box(choice[3], 8.0))
		button.add_theme_color_override(&"font_color", Color(0.6, 0.64, 0.68))
		for state: StringName in [&"font_pressed_color", &"font_hover_pressed_color"]:
			button.add_theme_color_override(state, Color(0.04, 0.05, 0.06))
		button.pressed.connect(func() -> void: pick.call(choice[0]))
		row.add_child(button)
		buttons[choice[0]] = button
	var key := Label.new()
	key.text = "[%s]" % key_name
	key.add_theme_color_override(&"font_color", Color(0.6, 0.64, 0.68))
	row.add_child(key)


func setup(command: SquadCommand) -> void:
	_command = command
	_orders.setup(command)
	command.manner_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	for approach: Posture.Approach in _buttons:
		(_buttons[approach] as Button).set_pressed_no_signal(approach == _command.manner)
	for rush: bool in _pace_buttons:
		(_pace_buttons[rush] as Button).set_pressed_no_signal(rush == _command.hurry)


func _box(color: Color, margin: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(4)
	style.set_content_margin_all(margin)
	return style
