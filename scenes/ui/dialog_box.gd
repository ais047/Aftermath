class_name DialogBox
extends Control
## Story scenes, shown cinematically: black bars slide in, lines type out,
## and each kind of line has its own look:
##
## - narration (no speaker): a centred caption
## - a character: name plate with a portrait badge in their colour
## - "phone": texts on John's phone (Phone)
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

const PORTRAITS := {
	StoryText.PLAYER: preload("res://assets/portraits/john.webp"),
	StoryText.PLAYER_FULL_NAME: preload("res://assets/portraits/john.webp"),
	StoryText.ADVISOR: preload("res://assets/portraits/ray.webp"),
	StoryText.OFFICER: preload("res://assets/portraits/kemp.webp"),
	StoryText.SHERIFF: preload("res://assets/portraits/haskins.webp"),
	"Lena Park": preload("res://assets/portraits/lena.webp"),
}
const OPERATOR_PORTRAITS := {
	"op_a": preload("res://assets/portraits/op_a.webp"),
	"op_b": preload("res://assets/portraits/op_b.webp"),
	"op_a_f": preload("res://assets/portraits/op_a_f.webp"),
	"op_b_f": preload("res://assets/portraits/op_b_f.webp"),
}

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
var _portrait_art: TextureRect
var _portrait_label: Label
var _name_label: Label
var _text_label: RichTextLabel
var _advance_hint: Label
var _phone: Phone
## Who the texts in this scene are with.
var _phone_contact := ""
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
	_phone_contact = ""
	for line: Array in lines:
		if line.size() > 2 and line[2] == StoryText.PHONE and line[0] != StoryText.PLAYER:
			_phone_contact = line[0]
			break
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
		GameAudio.speak(speaker, text, style)
		await _show_line(speaker, text, style)
		if _skip:
			break
		_advance_hint.show()
		await next_pressed
		_advance_hint.hide()
	GameAudio.stop_story()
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


func _face_for(speaker: String) -> Texture2D:
	if PORTRAITS.has(speaker):
		return PORTRAITS[speaker]
	for op in GameState.roster:
		if op.callsign == speaker:
			return OPERATOR_PORTRAITS.get(UnitModel.operator_look(speaker.hash()))
	return null


func _show_speaker_line(speaker: String, text: String, radio: bool) -> void:
	_caption.hide()
	_line_row.show()
	_radio_header.visible = radio
	_portrait_art.texture = _face_for(speaker)
	_portrait_art.visible = _portrait_art.texture != null
	_portrait_label.visible = not _portrait_art.visible
	_portrait.visible = not radio or _portrait_art.visible
	var color: Color = RADIO_COLOR if radio else StoryText.speaker_color(speaker)
	_name_label.text = speaker.to_upper() if radio else speaker
	_name_label.add_theme_color_override(&"font_color", color)
	_portrait_label.text = StoryText.initials(speaker)
	var style: StyleBoxFlat = _portrait.get_theme_stylebox(&"panel")
	style.set_corner_radius_all(2 if _portrait_art.visible else 52)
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
	_typing = true
	var hurried := func() -> bool: return not _typing or _skip
	if not _phone.visible:
		await _phone.open(_phone_contact)
	if speaker == StoryText.PLAYER:
		await _phone.send(text, hurried)
	else:
		await _phone.receive(text, hurried)
	_typing = false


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
	_portrait_art = TextureRect.new()
	_portrait_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.add_child(_portrait_art)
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
	_phone = Phone.new()
	parent.add_child(_phone)
	_phone.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
