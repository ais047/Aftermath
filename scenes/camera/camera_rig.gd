class_name CameraRig
extends Node3D
## Isometric camera rig. The rig sits on the ground; the child Camera3D is on a
## boom at a fixed isometric tilt, orthographic. WASD or a middle-mouse drag pans, Q/E rotate in
## steps, mouse wheel zooms. If a target is set, the rig follows it until the
## player pans. Runs while the game is paused.

@export var target: Node3D
## Follows the middle of these instead (the selected units), skipping the
## dead, while `target` is empty. Panning stops following.
var targets: Array[Node3D] = []
@export var follow_speed := 8.0
@export var pan_speed := 14.0

@export_group("Angle")
## Starting rotation around the vertical axis. 45 gives the classic diamond view.
@export var yaw_degrees := 45.0
## Downward tilt. 35.264 is true isometric; higher looks more top-down
## (90 is straight down). 60 keeps the diamond view but reads rooms clearly.
@export_range(10.0, 90.0) var pitch_degrees := 60.0
@export var boom_length := 40.0
@export var rotate_step_degrees := 90.0
@export var rotate_speed := 10.0

@export_group("Zoom")
@export var zoom := 18.0
@export var min_zoom := 8.0
@export var max_zoom := 40.0
@export var zoom_step := 2.0
@export var zoom_speed := 10.0

var _target_zoom := 0.0
## Middle mouse held: the ground follows the cursor.
var _dragging := false
var _yaw := 0.0
var _target_yaw := 0.0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_target_zoom = zoom
	_yaw = deg_to_rad(yaw_degrees)
	_target_yaw = _yaw
	rotation.y = _yaw
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = zoom
	camera.rotation_degrees = Vector3(-pitch_degrees, 0.0, 0.0)
	var pitch := deg_to_rad(pitch_degrees)
	camera.position = Vector3(0.0, sin(pitch), cos(pitch)) * boom_length
	if target:
		global_position = target.global_position
	# Sounds are heard from the middle of the screen, on the ground.
	var ears := AudioListener3D.new()
	add_child(ears)
	ears.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		_dragging = event.pressed
		if _dragging:
			stop_following()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _dragging:
		_drag(event.relative)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("camera_zoom_in"):
		_target_zoom = clampf(_target_zoom - zoom_step, min_zoom, max_zoom)
	elif event.is_action_pressed("camera_zoom_out"):
		_target_zoom = clampf(_target_zoom + zoom_step, min_zoom, max_zoom)
	elif event.is_action_pressed("camera_rotate_left"):
		_target_yaw -= deg_to_rad(rotate_step_degrees)
	elif event.is_action_pressed("camera_rotate_right"):
		_target_yaw += deg_to_rad(rotate_step_degrees)


func _process(delta: float) -> void:
	var input := Input.get_vector("camera_pan_left", "camera_pan_right", "camera_pan_up", "camera_pan_down")
	if input != Vector2.ZERO:
		stop_following()
		global_position += screen_to_world_direction(input) * pan_speed * Settings.option(&"pan_speed") * (camera.size / zoom) * delta
	else:
		var point := _follow_point()
		if point != Vector3.INF:
			global_position = global_position.lerp(point, 1.0 - exp(-follow_speed * delta))
	_yaw = lerp_angle(_yaw, _target_yaw, 1.0 - exp(-rotate_speed * delta))
	rotation.y = _yaw
	camera.size = lerpf(camera.size, _target_zoom, 1.0 - exp(-zoom_speed * delta))


## Follows the middle of these nodes (empty stops).
func follow(nodes: Array) -> void:
	target = null
	targets.clear()
	for node in nodes:
		targets.append(node)


func stop_following() -> void:
	target = null
	targets.clear()


func _follow_point() -> Vector3:
	if target and is_instance_valid(target):
		return target.global_position
	var sum := Vector3.ZERO
	var count := 0
	for node in targets:
		if is_instance_valid(node) and not (node is Unit and (node as Unit).is_dead):
			sum += node.global_position
			count += 1
	return sum / count if count > 0 else Vector3.INF


## Moves the rig so the ground under the cursor stays under it.
func _drag(relative: Vector2) -> void:
	var units_per_pixel := camera.size / get_viewport().get_visible_rect().size.y
	# Vertical screen motion covers more ground because the view is tilted.
	var ground := Vector2(-relative.x, -relative.y / sin(deg_to_rad(pitch_degrees)))
	global_position += screen_to_world_direction(ground) * units_per_pixel


## Converts a 2D screen direction (x = right, y = down) into a world direction
## on the ground plane, relative to the camera's current rotation.
func screen_to_world_direction(input: Vector2) -> Vector3:
	return Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _yaw)
