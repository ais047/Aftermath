extends Node
## Options from the title page, kept in user://settings.cfg and applied when
## the game starts. Change one with set_option().

const PATH := "user://settings.cfg"
const DEFAULTS := {
	&"fullscreen": false,
	&"vsync": true,
	## A Viewport.MSAA value: off, 2x, 4x, 8x.
	&"antialiasing": 2,
	&"show_fps": false,
	## Multiplies how fast the keys move the camera.
	&"pan_speed": 1.0,
	## 0-1, all sound.
	&"volume": 0.8,
	&"music": 0.8,
	&"voices": 1.0,
}

var _options := DEFAULTS.duplicate()
var _fps: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fps = Label.new()
	_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps.add_theme_font_size_override(&"font_size", 20)
	_fps.add_theme_constant_override(&"outline_size", 6)
	_fps.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fps)
	# Every button clicks.
	get_tree().node_added.connect(func(node: Node) -> void:
		if node is BaseButton:
			(node as BaseButton).pressed.connect(func() -> void: Sfx.ui(get_tree(), &"ui_click")))
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for option: StringName in DEFAULTS:
			var value: Variant = file.get_value("settings", option, DEFAULTS[option])
			if typeof(value) == typeof(DEFAULTS[option]):
				_options[option] = value
	for option: StringName in DEFAULTS:
		# A window opened some other way (a launch option) is left alone.
		if option != &"fullscreen" or _options.fullscreen:
			_apply(option)


func _process(_delta: float) -> void:
	_fps.text = "%d FPS" % Engine.get_frames_per_second()


func option(key: StringName) -> Variant:
	return _options[key]


func set_option(key: StringName, value: Variant) -> void:
	_options[key] = value
	_apply(key)
	var file := ConfigFile.new()
	for each: StringName in _options:
		file.set_value("settings", each, _options[each])
	if file.save(PATH) != OK:
		push_warning("The settings couldn't be saved")


func _apply(key: StringName) -> void:
	match key:
		&"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if _options.fullscreen
				else DisplayServer.WINDOW_MODE_WINDOWED)
		&"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _options.vsync
				else DisplayServer.VSYNC_DISABLED)
		&"antialiasing":
			get_tree().root.msaa_3d = clampi(_options.antialiasing, 0, 3) as Viewport.MSAA
		&"volume":
			AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(_options.volume), 0.0001)))
		&"music", &"voices":
			var bus := AudioServer.get_bus_index(String(key).capitalize())
			AudioServer.set_bus_mute(bus, _options[key] <= 0.0)
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(0.0001, _options[key])))
		&"show_fps":
			_fps.visible = _options.show_fps
			set_process(_options.show_fps)
