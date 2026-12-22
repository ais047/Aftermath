class_name BodyCam
extends PanelContainer
## A first-person feed from an operator's body camera, top right: what he sees,
## from his eyes, the way he's facing. B steps it through small, large and off.
## On AUTO (the default) it cuts to whoever is likeliest to see what matters
## (interest()); N pins it to the next operator, and past the last one goes back
## to AUTO. Selecting an operator pins it to him too. The mission camera follows
## whoever it's watching (watching). Rendered only while it's showing.

## The operator it's now on (null: no one left).
signal watching(unit: Unit)

const SIZES: Array[Vector2i] = [Vector2i(400, 225), Vector2i(880, 495)]
## Field of view (degrees), and how far in front of the eyes the lens sits so
## his own head isn't in the way.
const FOV := 78.0
const LENS_FORWARD := 0.22
## Looking a little down, as a chest or helmet camera does.
const PITCH := -6.0
## Turning follows the head at this rate (1/s), so the picture doesn't snap.
const TURN_RATE := 14.0

var _command: SquadCommand
var _operators: Array[Unit] = []
var _unit: Unit
var _size := 0
var _viewport: SubViewport
var _frame := 0
var _camera: Camera3D
var _caption: Label
var _doing: Label
var _look := Vector3.FORWARD
var _clock := 0.0
## Picking the feed itself (the director), not pinned to one operator.
var auto := true
var _picked_at := -1000.0
var _judged_at := -1000.0

## The director looks again this often (s), stays on a pick at least this long
## (s) unless he goes down, and cuts only to someone this much more
## interesting.
const JUDGE_EVERY := 0.4
const HOLD := 3.5
const CUT_MARGIN := 3.0
## What makes a feed worth watching (interest()).
const SEES_ENEMY := 10.0
const UNDER_FIRE := 8.0
const SHOOTING := 6.0
const FIRST_IN := 6.0
const ENTERING := 4.0
const HANDS_ON := 5.0
const ON_POINT := 2.0
const STAYING := 2.0


func setup(command: SquadCommand, operators: Array[Unit]) -> void:
	_command = command
	_operators = operators
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override(&"panel", Hud.box(Color(0.02, 0.02, 0.02, 0.92), 4))
	var stack := Control.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)
	var container := SubViewportContainer.new()
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_child(container)
	_viewport = SubViewport.new()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	container.add_child(_viewport)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.near = 0.08
	_camera.far = 60.0
	_viewport.add_child(_camera)
	_caption = _overlay_label(stack, 15, Color(1, 1, 1, 0.92))
	_caption.position = Vector2(10, 6)
	_doing = _overlay_label(stack, 14, Color(1, 1, 1, 0.8))
	_doing.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_doing.position += Vector2(10, -26)
	command.selection_changed.connect(func() -> void:
		if not command.selected.is_empty() and not command.selected[0].is_dead:
			auto = false
			_watch(command.selected[0]))
	_watch(_first_alive(0))
	_apply_size()


func _overlay_label(parent: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"outline_size", 4)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	parent.add_child(label)
	return label


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_B:
			get_viewport().set_input_as_handled()
			_size = (_size + 1) % (SIZES.size() + 1)
			_apply_size()
		KEY_N:
			get_viewport().set_input_as_handled()
			# AUTO, then each operator in turn, then AUTO again.
			var at := -1 if auto else _operators.find(_unit)
			var next := _first_alive(at + 1)
			if not auto and next and _operators.find(next) <= at:
				auto = true
				_picked_at = -1000.0
				_direct()
			else:
				auto = false
				_watch(next)
			if _size == SIZES.size():
				_size = 0
				_apply_size()


## Small, large, or hidden (and not rendered).
func _apply_size() -> void:
	var showing := _size < SIZES.size()
	visible = showing
	# Drawn on every other frame (_process), never with the feed hidden.
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if not showing:
		return
	var view: Vector2i = SIZES[_size]
	custom_minimum_size = Vector2(view)
	get_child(0).custom_minimum_size = Vector2(view)
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	position.y = 64.0


func _watch(unit: Unit) -> void:
	var changed := unit != _unit
	_unit = unit
	_picked_at = _clock
	if unit:
		_look = Flat.of(unit.facing()).normalized()
	if changed:
		watching.emit(unit)


## How likely what this operator sees is to matter right now: enemies in his
## sight, rounds coming his way or going out, being first through a door, hands
## on someone.
static func interest(unit: Unit) -> float:
	if unit.is_dead:
		return -INF
	var score := 0.0
	for contact: Perception.Contact in unit.perception.contacts.values():
		if contact.visible and is_instance_valid(contact.unit) and contact.unit.is_threat():
			score += SEES_ENEMY / (1.0 + unit.global_position.distance_to(contact.unit.global_position) / 8.0)
	if unit.is_under_fire():
		score += UNDER_FIRE
	if unit.time - unit.last_fired < 1.5:
		score += SHOOTING
	if unit.cqb_task.get("kind", "") == "enter":
		score += ENTERING
	if unit.holding or unit.held_by:
		score += HANDS_ON
	if unit.on_point():
		score += ON_POINT + (FIRST_IN - ENTERING if unit.cqb_task.get("kind", "") == "enter" else 0.0)
	if unit.is_down():
		score *= 0.3
	return score


## On AUTO: cut to the most interesting feed, not too often.
func _direct() -> void:
	_judged_at = _clock
	var best: Unit = null
	var best_score := -INF
	for unit in _operators:
		var score := interest(unit) + (STAYING if unit == _unit else 0.0)
		if score > best_score:
			best = unit
			best_score = score
	if best == null or best == _unit:
		return
	var lost := _unit == null or _unit.is_dead or _unit.is_down()
	if lost or _clock - _picked_at >= HOLD and best_score > interest(_unit) + STAYING + CUT_MARGIN:
		_watch(best)


## The first operator still alive from `start` on, wrapping round.
func _first_alive(start: int) -> Unit:
	for i in _operators.size():
		var unit := _operators[(start + i) % _operators.size()]
		if not unit.is_dead:
			return unit
	return null


func _process(delta: float) -> void:
	_clock += delta
	# The director works even with the feed off: the mission camera follows it.
	if auto and _clock - _judged_at >= JUDGE_EVERY:
		_direct()
	if not visible:
		return
	if _unit == null or _unit.is_dead:
		var next := _first_alive(0 if _unit == null else _operators.find(_unit) + 1)
		if next != _unit:
			_watch(next)
	if _unit == null:
		_caption.text = "NO SIGNAL"
		_doing.text = ""
		return
	var facing := Flat.of(_unit.facing()).normalized()
	if facing.length_squared() > 0.5:
		_look = _look.slerp(facing, clampf(delta * TURN_RATE, 0.0, 1.0)).normalized()
	var eye := _unit.eye_position() + _look * LENS_FORWARD
	var ahead := _look.rotated(_look.cross(Vector3.UP).normalized(), deg_to_rad(PITCH))
	_camera.global_position = eye
	_camera.look_at(eye + ahead, Vector3.UP)
	# Half the frame rate is plenty for a small feed, and halves its cost: it draws
	# the whole scene again.
	_frame += 1
	if _frame % 2 == 0:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var stamp := Time.get_time_string_from_system()
	var dot := "●" if int(_clock * 2.0) % 2 == 0 else "  "
	_caption.text = "%s REC   BODY CAM %02d · %s   %s%s" % [dot, _unit.squad_number, _unit.data.callsign.to_upper(), stamp, "   AUTO" if auto else ""]
	_doing.text = _unit.activity() if not _unit.is_down() else "DOWN"
