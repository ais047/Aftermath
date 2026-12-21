class_name SpeechLayer
extends Control
## Everything yelled on scene, as bubbles over the speakers' heads. One layer
## handles all of it so bubbles never cover each other:
##
## - The most important line gets the spot over its speaker's head and is
##   drawn in front. Less important ones move to the nearest free spot (above,
##   if there's room) and keep a line down to whoever said them.
## - One line per speaker, MAX_SHOWN at once. The least important go first.
## - Bubbles stay on screen and off the HUD (see avoid), and in a scripted
##   talk off the people in it (see figures).

## How much a line matters. Equal ones rank newest first.
enum Priority {
	CHATTER,  ## Procedure: "You're under arrest."
	COMMAND,  ## Orders to a suspect.
	SUSPECT,  ## What he decides: giving up or running.
	DANGER,  ## He's going to fight.
	STORY,  ## Scripted scenes.
}

## How it's said, which shows in the bubble: a shout is bigger, a whisper small
## and faint, a radio call tagged.
enum Voice { TALK, SHOUT, WHISPER, RADIO }
const VOICE_TAGS := {Voice.WHISPER: "whisper", Voice.RADIO: "radio"}
const RADIO_COLOR := Color(0.55, 0.85, 1.0)

const MAX_SHOWN := 3
const GAP := 8.0
const MARGIN := 12.0
const MAX_WIDTH := 300.0
## Bottom of a bubble, above the speaker's feet: clear of the name label.
const HEAD_HEIGHT := 2.7
const FIGURE_RADIUS := 0.5
## Screen kept clear for the black bars of a story scene.
const BARS_TOP := 90.0
const BARS_BOTTOM := 200.0


class Line:
	var speaker: Node3D
	var priority: Priority
	## Seconds left. INF stays until cleared.
	var left := 0.0
	var order := 0
	var panel: PanelContainer
	var color: Color
	## The speaker's head on screen, where the line points to.
	var anchor := Vector2.ZERO


## HUD parts bubbles keep off.
var avoid: Array[Control] = []
## People bubbles don't cover, so it's clear who is talking when two stand
## close together.
var figures: Array[Node3D] = []

var _lines: Array[Line] = []
var _count := 0


func _ready() -> void:
	add_to_group(&"speech")
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Puts a line over a speaker, replacing what they were saying, unless it's only
## chatter and that mattered more.
func say(speaker: Node3D, text: String, color: Color, priority: Priority, seconds := 2.5, voice := Voice.TALK) -> void:
	if priority == Priority.CHATTER and _lines.any(func(line: Line) -> bool:
			return line.speaker == speaker and line.priority > priority):
		return
	hush(speaker)
	var line := Line.new()
	line.speaker = speaker
	line.priority = priority
	line.left = seconds
	line.color = color
	_count += 1
	line.order = _count
	line.panel = _make_panel(text, color, priority, voice)
	add_child(line.panel)
	_lines.append(line)
	_lines.sort_custom(func(a: Line, b: Line) -> bool:
		return a.order > b.order if a.priority == b.priority else a.priority > b.priority)
	while _lines.size() > MAX_SHOWN:
		_remove(_lines.back())
	_layout()


## Drops whatever a speaker is saying.
func hush(speaker: Node3D) -> void:
	for line: Line in _lines.duplicate():
		if line.speaker == speaker:
			_remove(line)


func clear() -> void:
	for line: Line in _lines.duplicate():
		_remove(line)


func _process(delta: float) -> void:
	for line: Line in _lines.duplicate():
		if not get_tree().paused:
			line.left -= delta
		if line.left <= 0.0 or not is_instance_valid(line.speaker):
			_remove(line)
	_layout()


func _layout() -> void:
	queue_redraw()
	var camera := get_viewport().get_camera_3d()
	var shown: Array[Line] = []
	var wanted: Array[Rect2] = []
	for line in _lines:
		# Out of sight in the fog: nothing to point at.
		line.panel.visible = camera != null and line.speaker.is_inside_tree() \
			and line.speaker.is_visible_in_tree()
		if not line.panel.visible:
			continue
		line.anchor = camera.unproject_position(line.speaker.global_position + Vector3.UP * HEAD_HEIGHT)
		var extent := line.panel.get_combined_minimum_size()
		line.panel.size = extent
		shown.append(line)
		wanted.append(Rect2(line.anchor - Vector2(extent.x * 0.5, extent.y + GAP), extent))
	var blocked: Array[Rect2] = []
	for control in avoid:
		if is_instance_valid(control) and control.is_visible_in_tree():
			blocked.append(control.get_global_rect())
	for figure in figures:
		if camera and is_instance_valid(figure) and figure.is_visible_in_tree():
			blocked.append(figure_rect(figure, camera))
	var placed := arrange(wanted, _area(), blocked)
	for i in shown.size():
		shown[i].panel.visible = placed[i].has_area()
		shown[i].panel.position = placed[i].position
		shown[i].panel.z_index = shown.size() - i


## Where someone stands on screen, name label included by default.
static func figure_rect(figure: Node3D, camera: Camera3D, height := HEAD_HEIGHT) -> Rect2:
	var feet := camera.unproject_position(figure.global_position)
	var head := camera.unproject_position(figure.global_position + Vector3.UP * height)
	var side := camera.unproject_position(figure.global_position + camera.global_basis.x * FIGURE_RADIUS)
	return Rect2(head, Vector2.ZERO).expand(feet).grow_individual(
		side.distance_to(feet), 0.0, side.distance_to(feet), 0.0)


func _area() -> Rect2:
	var area := Rect2(Vector2.ZERO, size).grow(-MARGIN)
	var dialog := get_tree().get_first_node_in_group(&"dialog") as DialogBox
	if dialog and dialog.playing:
		area = area.grow_individual(0.0, -BARS_TOP, 0.0, -BARS_BOTTOM)
	return area


## Places rectangles, most important first, so none overlap: each takes the
## free spot nearest to where it wants to be, upward for preference. One that
## fits nowhere comes back empty.
static func arrange(wanted: Array[Rect2], area: Rect2, blocked: Array[Rect2]) -> Array[Rect2]:
	var taken := blocked.duplicate()
	var result: Array[Rect2] = []
	for rect in wanted:
		var home := _fit(rect, area)
		# Worth trying: home, and every edge of what's in the way.
		var xs: Array[float] = [home.position.x]
		var ys: Array[float] = [home.position.y]
		for other in taken:
			xs.append_array([other.position.x - rect.size.x - GAP, other.end.x + GAP])
			ys.append_array([other.position.y - rect.size.y - GAP, other.end.y + GAP])
		var best := Rect2()
		var best_cost := INF
		for x in xs:
			for y in ys:
				var spot := Rect2(Vector2(x, y), rect.size)
				if not area.encloses(spot) or taken.any(func(other: Rect2) -> bool:
						return other.grow(GAP * 0.5).intersects(spot)):
					continue
				var move := spot.position - home.position
				var cost := absf(move.x) * 1.5 + absf(move.y) * (1.0 if move.y < 0.0 else 2.0)
				if cost < best_cost:
					best = spot
					best_cost = cost
		result.append(best)
		if best.has_area():
			taken.append(best)
	return result


static func _fit(rect: Rect2, area: Rect2) -> Rect2:
	var most := (area.end - rect.size).max(area.position)
	return Rect2(rect.position.clamp(area.position, most), rect.size)


## The line from each bubble to its speaker.
func _draw() -> void:
	for line in _lines:
		if not line.panel.visible:
			continue
		var rect := Rect2(line.panel.position, line.panel.size)
		var from := line.anchor.clamp(rect.position, rect.end)
		draw_line(from, line.anchor, Color(line.color, 0.8), 2.0, true)


func _make_panel(text: String, color: Color, priority: Priority, voice := Voice.TALK) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var important := priority >= Priority.SUSPECT
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.1, 0.92)
	style.border_color = Color(RADIO_COLOR if voice == Voice.RADIO else color, 1.0 if important or voice == Voice.SHOUT else 0.45)
	if voice == Voice.WHISPER:
		style.bg_color.a = 0.6
	style.set_border_width_all(2 if important or voice != Voice.TALK else 1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	panel.add_theme_stylebox_override(&"panel", style)
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", Color(color, 0.7) if voice == Voice.WHISPER else color)
	var font_size := 22 if important or voice == Voice.SHOUT else 15 if voice == Voice.WHISPER else 18
	label.add_theme_font_size_override(&"font_size", font_size)
	# Wrap only what's too long for one line.
	if label.get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > MAX_WIDTH:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = MAX_WIDTH
	if not VOICE_TAGS.has(voice):
		panel.add_child(label)
		return panel
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag := Label.new()
	tag.text = VOICE_TAGS[voice]
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override(&"font_size", 11)
	tag.add_theme_color_override(&"font_color", Color(RADIO_COLOR if voice == Voice.RADIO else color, 0.7))
	box.add_child(tag)
	box.add_child(label)
	panel.add_child(box)
	return panel


func _remove(line: Line) -> void:
	_lines.erase(line)
	line.panel.queue_free()
