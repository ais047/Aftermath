class_name DialogBox
extends Control
## Story scenes, shown cinematically: black bars slide in, lines type out,
## and each kind of line has its own look:
##
## - narration (no speaker): a centred caption
## - a character: name plate with a portrait badge in their colour
## - "phone": a phone screen with chat bubbles (yours on the right)
## - "radio": green radio chatter with a channel header
##
## Space, Enter or a click finishes the line, then advances. Esc skips the
## whole scene. Works while the game is paused.
##
##   await dialog.play(StoryText.SOME_LINES)
##
## Lines are [speaker, text] or [speaker, text, style] or
## [speaker, text, style, cue]. A cue is emitted as `cue` when the line shows,
## so a scene can move the camera to what's being talked about.

signal next_pressed
## A line with a cue just appeared (e.g. "officer": look at the officer).
signal cue(name: String)
## A line with the SHOUT style: shown over the speaker in the world by the
## scene, not in the bottom bar (which is for storytelling).
signal shout(speaker: String, text: String)
## Every line, before its cue: the scene can clear the last shout bubble.
signal line_started

const CHARS_PER_SECOND := 60.0
const BAR_TOP := 92.0
const BAR_BOTTOM := 230.0
const NARRATION_COLOR := Color(0.88, 0.88, 0.85)
const RADIO_COLOR := Color(0.55, 1.0, 0.6)

var playing := false
## When the last scene closed: Space presses just after are swallowed, so
## hammering through a scene doesn't also unpause the game.
var _closed_at := -1000

var _typing := false
var _skip := false
var _top_bar: ColorRect
var _bottom_bar: ColorRect
var _caption: RichTextLabel
var _line_row: HBoxContainer
var _portrait: PanelContainer
var _portrait_label: Label
var _name_label: Label
var _text_label: RichTextLabel
var _advance_hint: Label
var _phone: PanelContainer
var _phone_header: Label
var _phone_list: VBoxContainer
var _radio_header: Label
var _blink := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group(&"dialog")
	_build()
	hide()


## Plays a scene of lines and returns when the player has read (or skipped)
## them all.
func play(lines: Array) -> void:
	playing = true
	_skip = false
	show()
	_phone.hide()
	_set_line_visible(false)
	await _bars(true)
	for line: Array in lines:
		if _skip:
			break
		var speaker: String = line[0]
		var text: String = line[1]
		var style: String = line[2] if line.size() > 2 else ""
		line_started.emit()
		if line.size() > 3 and line[3] != "":
			cue.emit(line[3])
		await _show_line(speaker, text, style)
		if _skip:
			break
		_advance_hint.show()
		await next_pressed
		_advance_hint.hide()
	_phone.hide()
	_set_line_visible(false)
	line_started.emit()
	await _bars(false)
	hide()
	playing = false
	_closed_at = Time.get_ticks_msec()


func _input(event: InputEvent) -> void:
	if not playing:
		if event.is_action_pressed("pause") and Time.get_ticks_msec() - _closed_at < 500:
			get_viewport().set_input_as_handled()
		return
	var advance: bool = event.is_action_pressed("ui_accept") \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if advance:
		if _typing:
			_typing = false
		else:
			next_pressed.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		_skip = true
		_typing = false
		next_pressed.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		# Space is for reading here, not for the game clock.
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _advance_hint.visible:
		_blink += delta
		_advance_hint.modulate.a = 0.45 + 0.45 * sin(_blink * 4.0)


# --- Lines ---------------------------------------------------------------------

func _show_line(speaker: String, text: String, style: String) -> void:
	match style:
		"phone":
			_set_line_visible(false)
			await _phone_message(speaker, text)
		"shout":
			_phone.hide()
			_set_line_visible(false)
			_caption.hide()
			shout.emit(speaker, text)
		"radio":
			_phone.hide()
			_show_speaker_line(speaker, text, true)
			await _type(_text_label)
		_:
			_phone.hide()
			if speaker.is_empty():
				_set_line_visible(false)
				_caption.show()
				_caption.text = "[center][i]%s[/i][/center]" % text
				await _type(_caption)
			else:
				_show_speaker_line(speaker, text, false)
				await _type(_text_label)


func _show_speaker_line(speaker: String, text: String, radio: bool) -> void:
	_caption.hide()
	_line_row.show()
	_radio_header.visible = radio
	_portrait.visible = not radio
	var color: Color = RADIO_COLOR if radio else StoryText.speaker_color(speaker)
	_name_label.text = speaker.to_upper() if radio else speaker
	_name_label.add_theme_color_override(&"font_color", color)
	_portrait_label.text = StoryText.initials(speaker)
	var style: StyleBoxFlat = _portrait.get_theme_stylebox(&"panel")
	style.border_color = color
	style.bg_color = color.darkened(0.75)
	_portrait_label.add_theme_color_override(&"font_color", color.lightened(0.3))
	if radio:
		_text_label.text = "[color=#%s][code]%s[/code][/color]" % [RADIO_COLOR.to_html(false), text]
	else:
		_text_label.text = text


func _set_line_visible(on: bool) -> void:
	_caption.visible = on
	_line_row.visible = on
	_advance_hint.hide()


## Reveals the label's text a character at a time; a press finishes it.
func _type(label: RichTextLabel) -> void:
	label.visible_characters = 0
	_typing = true
	var total := label.get_total_character_count()
	var shown := 0.0
	while _typing and shown < total:
		await get_tree().process_frame
		shown += get_process_delta_time() * CHARS_PER_SECOND
		label.visible_characters = int(shown)
	label.visible_characters = -1
	_typing = false


func _phone_message(speaker: String, text: String) -> void:
	var outgoing := speaker == StoryText.PLAYER
	if not _phone.visible:
		for child in _phone_list.get_children():
			child.queue_free()
		_phone_header.text = speaker if not outgoing else "Messages"
		_phone.show()
	if not outgoing:
		var dots := _bubble("•  •  •", false)
		var waited := 0.0
		while waited < 0.7 and not _skip:
			await get_tree().process_frame
			waited += get_process_delta_time()
		dots.queue_free()
	var bubble := _bubble(text, outgoing)
	var label: RichTextLabel = bubble.get_child(0).get_child(0)
	await _type(label)


func _bubble(text: String, outgoing: bool) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END if outgoing else BoxContainer.ALIGNMENT_BEGIN
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.45, 0.95) if outgoing else Color(0.27, 0.28, 0.31)
	style.set_corner_radius_all(16)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	panel.add_theme_stylebox_override(&"panel", style)
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.custom_minimum_size.x = 250
	label.add_theme_font_size_override(&"normal_font_size", 22)
	label.add_theme_font_size_override(&"italics_font_size", 22)
	label.text = text
	panel.add_child(label)
	row.add_child(panel)
	_phone_list.add_child(row)
	return row


func _bars(on: bool) -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_top_bar, ^"custom_minimum_size:y", BAR_TOP if on else 0.0, 0.35)
	tween.tween_property(_bottom_bar, ^"custom_minimum_size:y", BAR_BOTTOM if on else 0.0, 0.35)
	tween.tween_property(self, ^"modulate:a", 1.0 if on else 0.0, 0.35)
	await tween.finished


# --- Layout --------------------------------------------------------------------

func _build() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override(&"separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)

	_top_bar = ColorRect.new()
	_top_bar.color = Color.BLACK
	column.add_child(_top_bar)
	var skip_hint := Label.new()
	skip_hint.text = "Esc  skip scene"
	skip_hint.add_theme_font_size_override(&"font_size", 18)
	skip_hint.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.4))
	skip_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	skip_hint.position.x -= 40.0
	_top_bar.add_child(skip_hint)

	var middle := Control.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(middle)
	_build_phone(middle)

	_bottom_bar = ColorRect.new()
	_bottom_bar.color = Color.BLACK
	_bottom_bar.clip_contents = true
	column.add_child(_bottom_bar)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 360)
	margin.add_theme_constant_override(&"margin_top", 34)
	margin.add_theme_constant_override(&"margin_bottom", 30)
	_bottom_bar.add_child(margin)
	var stack := Control.new()
	margin.add_child(stack)

	_caption = RichTextLabel.new()
	_caption.bbcode_enabled = true
	_caption.fit_content = true
	_caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_caption.add_theme_font_size_override(&"normal_font_size", 27)
	_caption.add_theme_font_size_override(&"italics_font_size", 27)
	_caption.add_theme_font_size_override(&"bold_italics_font_size", 27)
	_caption.add_theme_color_override(&"default_color", NARRATION_COLOR)
	stack.add_child(_caption)

	_line_row = HBoxContainer.new()
	_line_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_line_row.add_theme_constant_override(&"separation", 26)
	stack.add_child(_line_row)
	_portrait = PanelContainer.new()
	_portrait.custom_minimum_size = Vector2(104, 104)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var badge := StyleBoxFlat.new()
	badge.set_corner_radius_all(52)
	badge.set_border_width_all(3)
	_portrait.add_theme_stylebox_override(&"panel", badge)
	_portrait_label = Label.new()
	_portrait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_portrait_label.add_theme_font_size_override(&"font_size", 38)
	_portrait.add_child(_portrait_label)
	_line_row.add_child(_portrait)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override(&"separation", 6)
	_line_row.add_child(words)
	_radio_header = Label.new()
	_radio_header.text = "▮▮▯  RADIO"
	_radio_header.add_theme_font_size_override(&"font_size", 16)
	_radio_header.add_theme_color_override(&"font_color", RADIO_COLOR.darkened(0.3))
	words.add_child(_radio_header)
	_name_label = Label.new()
	_name_label.add_theme_font_size_override(&"font_size", 24)
	words.add_child(_name_label)
	_text_label = RichTextLabel.new()
	_text_label.bbcode_enabled = true
	_text_label.fit_content = true
	_text_label.add_theme_font_size_override(&"normal_font_size", 26)
	_text_label.add_theme_font_size_override(&"italics_font_size", 26)
	_text_label.add_theme_font_size_override(&"bold_font_size", 26)
	_text_label.add_theme_font_size_override(&"mono_font_size", 24)
	words.add_child(_text_label)

	_advance_hint = Label.new()
	_advance_hint.text = "Space ▸"
	_advance_hint.add_theme_font_size_override(&"font_size", 20)
	_advance_hint.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.8))
	_advance_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_advance_hint.position += Vector2(-120, -46)
	_bottom_bar.add_child(_advance_hint)


func _build_phone(parent: Control) -> void:
	_phone = PanelContainer.new()
	_phone.custom_minimum_size = Vector2(400, 0)
	_phone.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_phone.offset_left = -200
	_phone.offset_right = 200
	_phone.offset_top = -190
	_phone.offset_bottom = 190
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.07, 0.07, 0.08, 0.97)
	frame.border_color = Color(0.25, 0.25, 0.27)
	frame.set_border_width_all(6)
	frame.set_corner_radius_all(34)
	frame.content_margin_left = 22
	frame.content_margin_right = 22
	frame.content_margin_top = 20
	frame.content_margin_bottom = 26
	_phone.add_theme_stylebox_override(&"panel", frame)
	parent.add_child(_phone)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override(&"separation", 14)
	_phone.add_child(inner)
	var status := Label.new()
	status.text = "3:02 PM"
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override(&"font_size", 15)
	status.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.55))
	inner.add_child(status)
	_phone_header = Label.new()
	_phone_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_phone_header.add_theme_font_size_override(&"font_size", 21)
	inner.add_child(_phone_header)
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 1
	rule.color = Color(1, 1, 1, 0.12)
	inner.add_child(rule)
	_phone_list = VBoxContainer.new()
	_phone_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_phone_list.add_theme_constant_override(&"separation", 10)
	inner.add_child(_phone_list)
	_phone.hide()
