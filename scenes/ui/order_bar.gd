class_name OrderBar
extends HBoxContainer
## Buttons above the switches for the orders that aren't a click on the map. Each
## does what its key does (SquadCommand). Greyed out when it would do nothing.

## [what it says, key, SquadCommand method, what it does]
const ORDERS := [
	["Everyone", "Tab", &"select_everyone", "Select the whole squad."],
	["Hold", "H", &"hold", "Drop their orders and hold where they are, covering the angles."],
	["Form up", "V", &"form_up", "The team lines up behind its point man."],
	["Undo", "Backspace", &"undo", "Take back the last waypoint."],
	["Merge", "G", &"make_team", "Merge the selected teams into one."],
	["Split", "U", &"split", "Split each selected team in two, alternate men to the new one."],
]

var _command: SquadCommand
var _buttons := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_theme_constant_override(&"separation", 5)
	alignment = BoxContainer.ALIGNMENT_CENTER
	for order: Array in ORDERS:
		var button := Button.new()
		button.text = "%s [%s]" % [order[0], order[1]]
		button.tooltip_text = order[3]
		button.focus_mode = Control.FOCUS_NONE
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.add_theme_font_size_override(&"font_size", 15)
		button.add_theme_stylebox_override(&"normal", Hud.box(Hud.DARK, 7.0))
		button.add_theme_stylebox_override(&"hover", Hud.box(Color(0.16, 0.19, 0.22, 0.95), 7.0))
		button.add_theme_stylebox_override(&"pressed", Hud.box(Color(0.3, 0.36, 0.4, 0.95), 7.0))
		button.add_theme_stylebox_override(&"disabled", Hud.box(Color(0.05, 0.06, 0.07, 0.45), 7.0))
		button.pressed.connect(func() -> void: _command.call(order[2]))
		add_child(button)
		_buttons[order[2]] = button


func setup(command: SquadCommand) -> void:
	_command = command


func _process(_delta: float) -> void:
	if _command == null:
		return
	for order: StringName in _buttons:
		(_buttons[order] as Button).disabled = not _command.can(order)
