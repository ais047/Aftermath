class_name PauseOverlay
extends Control
## Makes frozen time obvious: a frame around the screen and a banner saying
## orders still work. Hidden while a story scene is playing.

var _banner: PanelContainer
var _frame: Panel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame = Panel.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border := StyleBoxFlat.new()
	border.draw_center = false
	border.set_border_width_all(6)
	border.border_color = Color(0.55, 0.8, 1.0, 0.55)
	_frame.add_theme_stylebox_override(&"panel", border)
	add_child(_frame)
	_banner = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.12, 0.85)
	style.set_corner_radius_all(4)
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	_banner.add_theme_stylebox_override(&"panel", style)
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_font_size_override(&"normal_font_size", 22)
	label.add_theme_font_size_override(&"bold_font_size", 22)
	label.text = "[b]❚❚  PAUSED[/b]   orders still work  ·  %s to resume" % ObjectivePanel.key("Space")
	_banner.add_child(label)
	add_child(_banner)


func _process(_delta: float) -> void:
	var dialog := get_tree().get_first_node_in_group(&"dialog") as DialogBox
	# Hidden behind story scenes and full-screen cards: they own the pause.
	visible = get_tree().paused and not (dialog and dialog.playing) \
			and get_tree().get_first_node_in_group(&"modal") == null
	if visible:
		_banner.position = Vector2((size.x - _banner.size.x) * 0.5, size.y - _banner.size.y - 70.0)
		_frame.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() / 400.0)
