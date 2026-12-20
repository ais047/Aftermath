class_name Phone
extends Control
## John's phone, showing a chat: a drawn handset with a status bar, the
## contact at the top, bubbles that stack up from the bottom and a message
## field. Their messages come after typing dots; his are typed in the field
## first, then sent. DialogBox plays the "phone" lines on it.

const HANDSET := Vector2(356, 724)
const BEZEL := 10.0
## The part of the screen the messages scroll through.
const CHAT := Rect2(24, 146, 308, 492)
const FIELD := Rect2(64, 648, 268, 38)
const BUBBLE_TEXT_WIDTH := 212.0
const FONT_SIZE := 19

const METAL := Color(0.46, 0.47, 0.5)
const SCREEN := Color(0.045, 0.048, 0.055)
const HEADER := Color(0.1, 0.105, 0.12)
const MINE := Color(0.13, 0.46, 0.98)
const THEIRS := Color(0.2, 0.205, 0.23)
const TINT := Color(0.3, 0.6, 1.0)
const FAINT := Color(1, 1, 1, 0.45)

const DOTS_TIME := 0.8
const KEYS_PER_SECOND := 32.0
const SLIDE_TIME := 0.4

var contact := ""

var _avatar: Label
var _name: Label
var _list: VBoxContainer
var _field: Label
var _receipt: Label
var _last: PanelContainer
var _last_mine := false


## Three dots bobbing while the other side types.
class TypingDots:
	extends Control
	var _time := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(40, 22)

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		for i in 3:
			var lift := maxf(0.0, sin(_time * 7.0 - i * 0.9))
			draw_circle(Vector2(7 + i * 13, 13 - lift * 4.0), 4.0, Color(1, 1, 1, 0.4 + lift * 0.4), true, -1.0, true)


func _ready() -> void:
	custom_minimum_size = HANDSET
	size = HANDSET
	mouse_filter = MOUSE_FILTER_IGNORE
	_text("3:02", Rect2(34, 22, 70, 24), 16, Color.WHITE)
	_avatar = _text("", Rect2(156, 60, 44, 44), 17, Color.WHITE)
	_name = _text("", Rect2(70, 106, 216, 22), 15, Color.WHITE)
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var chat := Control.new()
	chat.position = CHAT.position
	chat.size = CHAT.size
	chat.clip_contents = true
	chat.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(chat)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 5)
	_list.mouse_filter = MOUSE_FILTER_IGNORE
	# Hangs from the bottom: new messages push the old ones up and out.
	_list.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_list.grow_vertical = GROW_DIRECTION_BEGIN
	chat.add_child(_list)
	_field = _text("", Rect2(FIELD.position + Vector2(14, 0), FIELD.size - Vector2(54, 0)), 16, Color.WHITE)
	_field.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_field.clip_text = true
	hide()


## Brings the phone up with an empty chat.
func open(p_contact: String) -> void:
	contact = p_contact
	_avatar.text = StoryText.initials(contact).left(2)
	_name.text = contact
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_last = null
	_receipt = null
	_set_field("")
	_note("Today 3:02 PM", HORIZONTAL_ALIGNMENT_CENTER)
	show()
	queue_redraw()
	var rest := position.y
	position.y = rest + 500.0
	modulate.a = 0.0
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, ^"position:y", rest, SLIDE_TIME)
	tween.tween_property(self, ^"modulate:a", 1.0, SLIDE_TIME * 0.6)
	await tween.finished


## Their message: dots, then the bubble. `hurried` returning true skips ahead.
func receive(text: String, hurried: Callable) -> void:
	var dots := _add_bubble(TypingDots.new(), false)
	var waited := 0.0
	while waited < DOTS_TIME and not hurried.call():
		await get_tree().process_frame
		waited += get_process_delta_time()
	_last = null
	dots.queue_free()
	_list.remove_child(dots)
	_add_bubble(_message(text), false)


## Your message: typed in the field, then sent.
func send(text: String, hurried: Callable) -> void:
	var typed := 0.0
	while typed < text.length() and not hurried.call():
		await get_tree().process_frame
		typed += get_process_delta_time() * KEYS_PER_SECOND
		_set_field(text.left(int(typed)))
	_set_field("")
	_add_bubble(_message(text), true)
	_receipt = _note("Delivered", HORIZONTAL_ALIGNMENT_RIGHT)


func bubbles() -> Array[Control]:
	var result: Array[Control] = []
	for row in _list.get_children():
		if row is HBoxContainer:
			result.append(row.get_child(0))
	return result


func _set_field(text: String) -> void:
	# The end of a long message stays in view while typing.
	_field.text = text if text != "" else "Message"
	_field.add_theme_color_override(&"font_color", Color.WHITE if text != "" else FAINT)
	if text.length() > 24:
		_field.text = "…" + text.right(23)
	queue_redraw()


func _message(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	label.add_theme_color_override(&"font_color", Color.WHITE)
	var width := label.get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	if width > BUBBLE_TEXT_WIDTH:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = BUBBLE_TEXT_WIDTH
	return label


func _add_bubble(content: Control, mine: bool) -> Control:
	if _receipt:
		_list.remove_child(_receipt)
		_receipt.queue_free()
		_receipt = null
	# Only the last of several in a row has the tail.
	if is_instance_valid(_last) and _last_mine == mine:
		_shape(_last, mine, false)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END if mine else BoxContainer.ALIGNMENT_BEGIN
	var panel := PanelContainer.new()
	_shape(panel, mine, true)
	panel.add_child(content)
	row.add_child(panel)
	_list.add_child(row)
	row.modulate.a = 0.0
	create_tween().tween_property(row, ^"modulate:a", 1.0, 0.12)
	_last = panel
	_last_mine = mine
	return row


func _shape(panel: PanelContainer, mine: bool, tail: bool) -> void:
	var style := _box(MINE if mine else THEIRS, 18)
	if tail and mine:
		style.corner_radius_bottom_right = 4
	elif tail:
		style.corner_radius_bottom_left = 4
	style.content_margin_left = 13
	style.content_margin_right = 13
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	panel.add_theme_stylebox_override(&"panel", style)


## Small grey text between messages.
func _note(text: String, alignment: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = alignment
	label.add_theme_font_size_override(&"font_size", 12)
	label.add_theme_color_override(&"font_color", FAINT)
	_list.add_child(label)
	return label


func _text(text: String, rect: Rect2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = rect.position
	label.size = rect.size
	add_child(label)
	return label


func _box(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.corner_detail = 12
	return style


func _draw() -> void:
	# Side buttons, then the metal edge, the black bezel and the screen.
	for button: Rect2 in [Rect2(-3, 150, 5, 30), Rect2(-3, 200, 5, 56), Rect2(-3, 268, 5, 56), Rect2(HANDSET.x - 2, 220, 5, 86)]:
		draw_style_box(_box(METAL.darkened(0.25), 2), button)
	var body := _box(Color.BLACK, 54)
	body.border_color = METAL
	body.set_border_width_all(3)
	body.shadow_color = Color(0, 0, 0, 0.5)
	body.shadow_size = 24
	draw_style_box(body, Rect2(Vector2.ZERO, HANDSET))
	var screen := Rect2(Vector2.ZERO, HANDSET).grow(-BEZEL)
	draw_style_box(_box(SCREEN, 45), screen)
	var header := _box(HEADER, 0)
	header.corner_radius_top_left = 45
	header.corner_radius_top_right = 45
	draw_style_box(header, Rect2(screen.position, Vector2(screen.size.x, 126)))
	draw_line(Vector2(screen.position.x, 136), Vector2(screen.end.x, 136), Color(1, 1, 1, 0.1), 1.0)
	# The camera pill.
	draw_style_box(_box(Color.BLACK, 13), Rect2(HANDSET.x * 0.5 - 46, 21, 92, 26))
	draw_circle(Vector2(HANDSET.x * 0.5 + 31, 34), 5.0, Color(0.07, 0.08, 0.13), true, -1.0, true)
	_draw_status(Vector2(252, 40))
	_draw_header_icons()
	# The message field, with the send button once there's something to send.
	draw_circle(Vector2(41, FIELD.get_center().y), 16.0, THEIRS, true, -1.0, true)
	for arm: Vector2 in [Vector2(6, 0), Vector2(0, 6)]:
		draw_line(Vector2(41, FIELD.get_center().y) - arm, Vector2(41, FIELD.get_center().y) + arm, Color(1, 1, 1, 0.7), 2.0, true)
	var field := _box(SCREEN, 19)
	field.border_color = Color(1, 1, 1, 0.2)
	field.set_border_width_all(1)
	draw_style_box(field, FIELD)
	if _field and _field.text != "Message":
		var at := Vector2(FIELD.end.x - 19, FIELD.get_center().y)
		draw_circle(at, 14.0, MINE, true, -1.0, true)
		draw_polyline([at + Vector2(-5, -1), at + Vector2(0, -6), at + Vector2(5, -1)], Color.WHITE, 2.0, true)
		draw_line(at + Vector2(0, -6), at + Vector2(0, 7), Color.WHITE, 2.0, true)
	# The home bar.
	draw_style_box(_box(Color(1, 1, 1, 0.8), 2), Rect2(HANDSET.x * 0.5 - 60, 700, 120, 5))


## Signal, wifi and battery; `at` is the bottom left.
func _draw_status(at: Vector2) -> void:
	for i in 4:
		var height := 4.0 + i * 2.5
		draw_rect(Rect2(at.x + i * 5, at.y - height, 3.5, height), Color(1, 1, 1, 0.3 if i == 3 else 1.0))
	var wifi := at + Vector2(33, -1)
	for radius: float in [5.0, 9.0]:
		draw_arc(wifi, radius, -PI * 0.75, -PI * 0.25, 12, Color.WHITE, 2.0, true)
	draw_circle(wifi, 1.8, Color.WHITE, true, -1.0, true)
	var battery := Rect2(at + Vector2(48, -12), Vector2(24, 12))
	var shell := _box(Color.TRANSPARENT, 4)
	shell.border_color = Color(1, 1, 1, 0.5)
	shell.set_border_width_all(1)
	draw_style_box(shell, battery)
	draw_style_box(_box(Color.WHITE, 2), Rect2(battery.position + Vector2(2, 2), Vector2(13, 8)))
	draw_rect(Rect2(battery.end.x + 1, battery.get_center().y - 2, 2, 4), Color(1, 1, 1, 0.5))


## Back arrow, the contact's picture and the video call button.
func _draw_header_icons() -> void:
	draw_polyline([Vector2(38, 74), Vector2(29, 83), Vector2(38, 92)], TINT, 2.5, true)
	draw_circle(Vector2(178, 82), 22.0, StoryText.speaker_color(contact).darkened(0.45), true, -1.0, true)
	draw_style_box(_box(TINT, 4), Rect2(300, 75, 17, 15))
	draw_colored_polygon([Vector2(319, 82.5), Vector2(327, 76), Vector2(327, 89)], TINT)
