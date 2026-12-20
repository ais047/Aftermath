class_name OrderTag
extends PanelContainer
## A small tag beside the cursor saying what a right-click does there
## (SquadCommand.hint). Stays away from buttons, and out of the way when nobody is
## selected.

const OFFSET := Vector2(20, 22)

var _command: SquadCommand
var _label := Label.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override(&"font_size", 17)
	add_child(_label)
	var style := Hud.box(Hud.DARK, 4.0)
	style.content_margin_left = 9.0
	style.content_margin_right = 9.0
	add_theme_stylebox_override(&"panel", style)
	hide()


func setup(command: SquadCommand) -> void:
	_command = command


func _process(_delta: float) -> void:
	var text := _command.hint if _command and _command.toggle_pause_enabled else ""
	# Over a button, the button is what a click is for.
	visible = text != "" and get_viewport().gui_get_hovered_control() == null
	if not visible:
		return
	if _label.text != text:
		_label.text = text
		reset_size()
	_label.add_theme_color_override(&"font_color", _command.hint_color)
	var room := get_viewport_rect().size - size
	position = (get_global_mouse_position() + OFFSET).clamp(Vector2.ZERO, room)
