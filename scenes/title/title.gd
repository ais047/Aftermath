extends Control
## Title page: start, continue, save and load a campaign, change settings, or
## drop into the MOUT test house. The campaign stays in memory while this page
## is open, so Continue picks it up where it was.

const HUB_SCENE := "res://scenes/hub/hub.tscn"
const MOUT_SCENE := "res://scenes/mission/maps/mout_house.tscn"
const MENU_WIDTH := 620.0
const QUIET := Color(0.68, 0.72, 0.78)
## Replays listed on the Replays page, newest first.
const REPLAYS_SHOWN := 8

## The one page on show: the main menu, a slot list, settings or a question.
var _page: VBoxContainer
## The page Esc and Back return to from here.
var _back := Callable()


func _ready() -> void:
	get_tree().paused = false
	var shade := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.02, 0.03, 0.045, 0.96))
	gradient.set_color(1, Color(0.02, 0.03, 0.045, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.anchor_right = 0.62
	shade.anchor_bottom = 1.0
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 8)
	add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = 110.0
	column.offset_right = 110.0 + MENU_WIDTH
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := _label(str(ProjectSettings.get_setting("application/config/name")).to_upper(), 64)
	title.add_theme_constant_override(&"line_spacing", 0)
	column.add_child(title)
	_page = VBoxContainer.new()
	_page.add_theme_constant_override(&"separation", 10)
	# Tall enough for every page, so the title stays put between them.
	_page.custom_minimum_size = Vector2(MENU_WIDTH, 600)
	column.add_child(_page)
	_show_main()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and _back.is_valid():
		get_viewport().set_input_as_handled()
		_back.call()


# --- Pages -------------------------------------------------------------------

func _show_main(note := "") -> void:
	var running := SaveGame.can_save()
	var newest := SaveGame.newest()
	_open("", Callable())
	var resume := _button("Continue", _continue)
	resume.disabled = not running and newest.is_empty()
	if running:
		resume.text = "Continue: %s" % GameState.company_name
	elif not newest.is_empty():
		resume.text = "Continue: %s" % SaveGame.read(newest).get("company_name", "")
	var start := _button("New game", _on_new_game)
	_button("Load game", _show_load)
	var save := _button("Save game", _show_save)
	save.disabled = not running
	save.tooltip_text = "" if running else "Start or load a campaign first"
	_button("Settings", _show_settings)
	_button("Character viewer", func() -> void: get_tree().change_scene_to_file("res://scenes/title/character_viewer.tscn"))
	_button("MOUT diagnosis test", func() -> void: get_tree().change_scene_to_file(MOUT_SCENE))
	_button("Replays", _show_replays)
	_button("Quit", GameAudio.quit_game)
	_text(note)
	(start if resume.disabled else resume).grab_focus()


func _show_load(note := "") -> void:
	_open("Load game", _show_main)
	for slot: String in [SaveGame.AUTO] + SaveGame.SLOTS:
		var button := _slot_button(slot, _on_load.bind(slot))
		button.disabled = SaveGame.read(slot).is_empty()
	_button("Back", _show_main).grab_focus()
	_text(note)


func _show_save(note := "") -> void:
	_open("Save game", _show_main)
	for slot in SaveGame.SLOTS:
		_slot_button(slot, _on_save.bind(slot))
	_button("Back", _show_main).grab_focus()
	_text(note if not note.is_empty() else "The game also saves itself at the base.")


## The newest saved replays (Replay.list); one opens in its level.
func _show_replays() -> void:
	_open("Replays", _show_main)
	var all := Replay.list()
	for entry: Dictionary in all.slice(0, REPLAYS_SHOWN):
		var meta: Dictionary = entry.meta
		var notes := FileAccess.file_exists(Replay.folder().path_join(String(entry.id) + ".notes.json"))
		var button := _button("%s  ·  %s  ·  %s%s" % [meta.get("date", "?"), meta.get("title", "Mission"),
			Replay.clock(float(meta.get("duration", 0.0))), "  ·  notes" if notes else ""], _watch.bind(String(entry.id)))
		button.add_theme_font_size_override(&"font_size", 18)
	_button("Back", _show_main).grab_focus()
	_text("No replays yet: every mission is recorded." if all.is_empty() else "Saved in %s (with a write-up of each, notes and all)." % Replay.folder())


func _watch(id: String) -> void:
	var replay := Replay.load_id(id)
	if replay == null:
		_show_replays()
		return
	Replay.watching = replay
	Replay.return_scene = scene_file_path
	get_tree().change_scene_to_file(String(replay.meta.scene))


func _show_settings() -> void:
	_open("Settings", _show_main)
	_check("Fullscreen", &"fullscreen")
	_check("VSync", &"vsync")
	_check("Show frame rate", &"show_fps")
	var smoothing := OptionButton.new()
	for text: String in ["Off", "2x", "4x", "8x"]:
		smoothing.add_item(text)
	smoothing.select(clampi(Settings.option(&"antialiasing"), 0, 3))
	smoothing.item_selected.connect(func(index: int) -> void: Settings.set_option(&"antialiasing", index))
	_row("Anti-aliasing", smoothing)
	var speed := HSlider.new()
	speed.min_value = 0.5
	speed.max_value = 2.0
	speed.step = 0.1
	speed.value = Settings.option(&"pan_speed")
	speed.value_changed.connect(func(value: float) -> void: Settings.set_option(&"pan_speed", value))
	_row("Camera speed (WASD)", speed)
	_volume_row("Volume", &"volume")
	_volume_row("Music", &"music")
	_volume_row("Voices", &"voices")
	_button("Back", _show_main).grab_focus()


func _volume_row(label: String, key: StringName) -> void:
	var volume := HSlider.new()
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = Settings.option(key)
	volume.value_changed.connect(func(value: float) -> void: Settings.set_option(key, value))
	_row(label, volume)


## Asks before something that can't be undone. `back` is where No leads.
func _ask(heading: String, text: String, yes: String, action: Callable, back: Callable) -> void:
	_open(heading, back)
	_text(text)
	_button(yes, action)
	_button("Cancel", back).grab_focus()


# --- Actions -----------------------------------------------------------------

func _continue() -> void:
	if not SaveGame.can_save() and not SaveGame.load_slot(SaveGame.newest()):
		_show_main("That save couldn't be read.")
		return
	get_tree().change_scene_to_file(HUB_SCENE)


func _on_new_game() -> void:
	if SaveGame.can_save() or SaveGame.exists(SaveGame.AUTO):
		_ask("New game", "A new campaign replaces the current one and, once you name the company, its autosave. Saves in slots 1 to 3 are kept.",
			"Start a new campaign", _start_new, _show_main)
	else:
		_start_new()


func _start_new() -> void:
	GameState.new_campaign()
	get_tree().change_scene_to_file(HUB_SCENE)


func _on_load(slot: String) -> void:
	if SaveGame.can_save():
		_ask("Load game", "Load %s? Anything in the current campaign you haven't saved is lost." % SaveGame.slot_name(slot).to_lower(),
			"Load", _load.bind(slot), _show_load)
	else:
		_load(slot)


func _load(slot: String) -> void:
	if SaveGame.load_slot(slot):
		get_tree().change_scene_to_file(HUB_SCENE)
	else:
		_show_load("That save couldn't be read.")


func _on_save(slot: String) -> void:
	if SaveGame.exists(slot):
		_ask("Save game", "Replace what's in %s?\n%s" % [SaveGame.slot_name(slot).to_lower(), SaveGame.describe(slot)],
			"Replace", _save.bind(slot), _show_save)
	else:
		_save(slot)


func _save(slot: String) -> void:
	_show_save("Saved to %s." % SaveGame.slot_name(slot).to_lower() if SaveGame.save(slot)
		else "The save couldn't be written. Check that the disk isn't full.")


# --- Building blocks ----------------------------------------------------------

func _open(heading: String, back: Callable) -> void:
	_back = back
	for child in _page.get_children():
		_page.remove_child(child)
		child.queue_free()
	if not heading.is_empty():
		_page.add_child(_label(heading, 34))


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	return label


func _text(text: String) -> void:
	if text.is_empty():
		return
	var label := _label(text, 20)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override(&"font_color", QUIET)
	_page.add_child(label)


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.custom_minimum_size = Vector2(0, 58)
	button.add_theme_font_size_override(&"font_size", 26)
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		var box := StyleBoxFlat.new()
		box.content_margin_left = 20.0
		box.content_margin_right = 20.0
		box.bg_color = Color(0.1, 0.13, 0.17, 0.75)
		match state:
			&"hover":
				box.bg_color = Color(0.2, 0.26, 0.33, 0.9)
			&"pressed":
				box.bg_color = Color(0.28, 0.35, 0.43, 0.95)
			&"disabled":
				box.bg_color.a = 0.3
			&"focus":
				box.draw_center = false
				box.border_color = Color(1.0, 0.8, 0.35)
				box.set_border_width_all(2)
		button.add_theme_stylebox_override(state, box)
	button.pressed.connect(action)
	_page.add_child(button)
	return button


func _slot_button(slot: String, action: Callable) -> Button:
	var button := _button("%s:  %s" % [SaveGame.slot_name(slot), SaveGame.describe(slot)], action)
	button.add_theme_font_size_override(&"font_size", 20)
	button.tooltip_text = SaveGame.describe(slot)
	return button


func _check(text: String, key: StringName) -> void:
	var toggle := CheckButton.new()
	toggle.button_pressed = Settings.option(key)
	toggle.toggled.connect(func(on: bool) -> void: Settings.set_option(key, on))
	_row(text, toggle)


func _row(text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 52
	var label := _label(text, 24)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	control.custom_minimum_size.x = 220
	control.size_flags_horizontal = Control.SIZE_SHRINK_END
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if control is OptionButton:
		control.add_theme_font_size_override(&"font_size", 22)
	row.add_child(control)
	_page.add_child(row)
