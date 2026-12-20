class_name ObjectivePanel
extends PanelContainer
## Tutorial tracker, top right: one short task at a time with keycaps. It
## ticks itself off when done. A tip goes on "Got it" or Enter, or by itself once
## the player has carried on.
## Works while paused.
##
##   await panel.task("Select yourself", "%s yourself." % ObjectivePanel.key("Left-click"), done)
##   await panel.tip("How the AI moves", "...", moved_on)
##   panel.status("Find the shooters", "Shooters remaining: 2")

signal acknowledged

const ACCENT := Color(1.0, 0.78, 0.35)
const DONE_COLOR := Color(0.45, 0.95, 0.5)

var _title: Label
var _body: RichTextLabel
var _button: Button
var _check: Label
var _style: StyleBoxFlat
## "Got it" was pressed on the tip that's up.
var _got_it := false
var _fade: Tween


## Bbcode for a key or mouse button drawn as a keycap.
static func key(name: String) -> String:
	return "[bgcolor=#3a3f48][color=#ffe2a8] %s [/color][/bgcolor]" % name


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	custom_minimum_size = Vector2(470, 0)
	position = Vector2(get_viewport_rect().size.x - 470 - 24, 76)
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.05, 0.06, 0.07, 0.88)
	_style.border_width_left = 4
	_style.border_color = ACCENT
	_style.set_corner_radius_all(4)
	_style.content_margin_left = 22
	_style.content_margin_right = 20
	_style.content_margin_top = 14
	_style.content_margin_bottom = 16
	add_theme_stylebox_override(&"panel", _style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override(&"font_size", 20)
	_title.add_theme_color_override(&"font_color", ACCENT)
	header.add_child(_title)
	_check = Label.new()
	_check.text = "✓"
	_check.add_theme_font_size_override(&"font_size", 26)
	_check.add_theme_color_override(&"font_color", DONE_COLOR)
	_check.hide()
	header.add_child(_check)
	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.fit_content = true
	_body.add_theme_font_size_override(&"normal_font_size", 21)
	_body.add_theme_font_size_override(&"bold_font_size", 21)
	_body.add_theme_font_size_override(&"italics_font_size", 21)
	_body.add_theme_constant_override(&"line_separation", 6)
	box.add_child(_body)
	_button = Button.new()
	_button.text = "Got it  (Enter)"
	_button.focus_mode = Control.FOCUS_NONE
	_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_button.add_theme_font_size_override(&"font_size", 18)
	_button.pressed.connect(acknowledged.emit)
	acknowledged.connect(func() -> void: _got_it = true)
	box.add_child(_button)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and _button.visible and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		acknowledged.emit()
		get_viewport().set_input_as_handled()


## Shows a task and waits until done() returns true (or stop() does). One that's
## done already isn't shown.
func task(title: String, text: String, done: Callable, stop := Callable()) -> void:
	if done.call():
		return
	_present("OBJECTIVE  ·  " + title, text, false)
	while not done.call() and not (stop.is_valid() and stop.call()):
		await get_tree().process_frame
	await _complete()


## Shows a tip until "Got it", or until moved_on() returns true. `dismissed` is
## called right then, before the tick and the fade.
func tip(title: String, text: String, moved_on: Callable, dismissed: Callable) -> void:
	_present("TIP  ·  " + title, text, true)
	_got_it = false
	while not _got_it and not moved_on.call():
		await get_tree().process_frame
	dismissed.call()
	await _complete()


## A standing objective with no completion (updated by the caller).
func status(title: String, text: String) -> void:
	title = "OBJECTIVE  ·  " + title
	if not visible or _title.text != title:
		_present(title, text, false)
	elif _body.text != text:
		_body.text = text


func _present(title: String, text: String, with_button: bool) -> void:
	_title.text = title
	_body.text = text
	_button.visible = with_button
	_check.hide()
	_style.border_color = ACCENT
	_stop_fade()
	modulate.a = 0.0
	show()
	_fade = create_tween()
	_fade.tween_property(self, ^"modulate:a", 1.0, 0.2)


func _stop_fade() -> void:
	if _fade:
		_fade.kill()


func _complete() -> void:
	_check.show()
	_button.hide()
	_style.border_color = DONE_COLOR
	_stop_fade()
	modulate.a = 1.0
	_fade = create_tween()
	_fade.tween_interval(0.5)
	_fade.tween_property(self, ^"modulate:a", 0.0, 0.2)
	await _fade.finished
	hide()
