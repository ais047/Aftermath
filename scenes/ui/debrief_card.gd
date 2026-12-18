class_name DebriefCard
extends Control
## A centred after-action card: title, rows of label/value, a closing line and
## Continue (or Enter / Space). Works while paused.
##
##   await card.present("Ashford Elementary", "After action", [["Shots", "12"]], "...")

signal closed

const ACCENT := Color(1.0, 0.78, 0.35)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func present(title: String, subtitle: String, rows: Array, footer: String) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.07, 0.96)
	style.border_width_top = 4
	style.border_color = ACCENT
	style.content_margin_left = 40
	style.content_margin_right = 40
	style.content_margin_top = 30
	style.content_margin_bottom = 30
	panel.add_theme_stylebox_override(&"panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 10)
	panel.add_child(box)
	box.add_child(_label(subtitle.to_upper(), 18, ACCENT))
	box.add_child(_label(title, 34, Color.WHITE))
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 1
	rule.color = Color(1, 1, 1, 0.15)
	box.add_child(rule)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 40)
	grid.add_theme_constant_override(&"v_separation", 8)
	for row: Array in rows:
		grid.add_child(_label(row[0], 22, Color(0.75, 0.75, 0.75)))
		var value := _label(row[1], 22, Color.WHITE)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(value)
	box.add_child(grid)
	var note := _label(footer, 20, Color(0.85, 0.85, 0.8))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	var button := Button.new()
	button.text = "Continue  (Enter)"
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.add_theme_font_size_override(&"font_size", 20)
	button.pressed.connect(closed.emit)
	box.add_child(button)
	modulate.a = 0.0
	create_tween().tween_property(self, ^"modulate:a", 1.0, 0.3)
	await closed


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	return label
