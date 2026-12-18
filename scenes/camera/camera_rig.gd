class_name CameraRig
extends Node3D
## Isometric camera rig. The rig follows a target on the ground plane; the
## child Camera3D sits on a boom at a fixed isometric angle, orthographic.

@export var target: Node3D
@export var follow_speed := 8.0

@export_group("Angle")
## Rotation around the vertical axis. 45 gives the classic diamond view.
@export_range(-180.0, 180.0) var yaw_degrees := 45.0:
	set(value):
		yaw_degrees = value
		_apply_angles()
## Downward tilt. 35.264 is true isometric; 30 is the common "game" isometric.
@export_range(10.0, 90.0) var pitch_degrees := 35.264:
	set(value):
		pitch_degrees = value
		_apply_angles()
@export var boom_length := 40.0:
	set(value):
		boom_length = value
		_apply_angles()

@export_group("Zoom")
@export var zoom := 18.0
@export var min_zoom := 8.0
@export var max_zoom := 40.0
@export var zoom_step := 2.0
@export var zoom_speed := 10.0

@onready var camera: Camera3D = $Camera3D

var _target_zoom := zoom


func _ready() -> void:
	_target_zoom = zoom
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = zoom
	_apply_angles()
	if target:
		global_position = target.global_position


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_zoom_in"):
		_target_zoom = clampf(_target_zoom - zoom_step, min_zoom, max_zoom)
	elif event.is_action_pressed("camera_zoom_out"):
		_target_zoom = clampf(_target_zoom + zoom_step, min_zoom, max_zoom)


func _process(delta: float) -> void:
	if target:
		var weight := 1.0 - exp(-follow_speed * delta)
		global_position = global_position.lerp(target.global_position, weight)
	camera.size = lerpf(camera.size, _target_zoom, 1.0 - exp(-zoom_speed * delta))


## Converts a 2D input vector (x = right, y = down) into a world-space
## direction on the ground plane, relative to the camera's yaw.
func screen_to_world_direction(input: Vector2) -> Vector3:
	return Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, deg_to_rad(yaw_degrees))


func _apply_angles() -> void:
	if not is_node_ready():
		return
	rotation_degrees = Vector3(0.0, yaw_degrees, 0.0)
	camera.rotation_degrees = Vector3(-pitch_degrees, 0.0, 0.0)
	var pitch := deg_to_rad(pitch_degrees)
	camera.position = Vector3(0.0, sin(pitch), cos(pitch)) * boom_length
