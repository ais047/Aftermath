class_name Car
extends Node3D
## A parked car built from primitives: body, glass cabin, roof, wheels, lights
## and a driver's door that can swing open. Faces +X; the driver's side is -Z.
## Place it under Level so the navmesh treats it as an obstacle (its meshes are
## baked) and units collide with it.

@export var color := Color(0.3, 0.34, 0.4)
## Sheriff's cruiser: white with black doors and a light bar.
@export var police := false
## Whether the light bar is flashing (off: parked, dark).
@export var lights_on := false
@export var length := 4.4
@export var width := 1.9

var _door_hinge: Node3D
var _light_red: StandardMaterial3D
var _light_blue: StandardMaterial3D
var _time := 0.0


func _ready() -> void:
	var body_color := Color(0.92, 0.92, 0.9) if police else color
	var trim := Color(0.08, 0.08, 0.09)
	var glass := Color(0.12, 0.15, 0.19)
	# Lower body and hood/trunk.
	_box(Vector3(length, 0.62, width), Vector3(0, 0.62, 0), body_color)
	_box(Vector3(length * 0.98, 0.08, width * 1.01), Vector3(0, 0.34, 0), trim)  # skirt
	# Cabin: glass with a roof on top, set back from the front.
	var cabin_x := -length * 0.06
	_box(Vector3(length * 0.5, 0.48, width * 0.88), Vector3(cabin_x, 1.17, 0), glass)
	_box(Vector3(length * 0.46, 0.07, width * 0.9), Vector3(cabin_x - 0.05, 1.44, 0), body_color)
	# Wheels.
	for x in [length * 0.32, -length * 0.32]:
		for z in [width * 0.5, -width * 0.5]:
			var wheel := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.33
			mesh.bottom_radius = 0.33
			mesh.height = 0.24
			mesh.radial_segments = 12
			wheel.mesh = mesh
			wheel.rotation.x = PI / 2.0
			wheel.position = Vector3(x, 0.33, z)
			wheel.material_override = _material(Color(0.06, 0.06, 0.06))
			add_child(wheel)
	# Lights.
	for z in [width * 0.33, -width * 0.33]:
		_box(Vector3(0.04, 0.12, 0.3), Vector3(length * 0.5, 0.75, z), Color(1.0, 0.95, 0.8))
		_box(Vector3(0.04, 0.12, 0.3), Vector3(-length * 0.5, 0.75, z), Color(0.7, 0.08, 0.06))
	if police:
		# Black doors, light bar and push bar.
		for z in [width * 0.505, -width * 0.505]:
			_box(Vector3(length * 0.42, 0.5, 0.02), Vector3(cabin_x, 0.65, z), trim)
		_box(Vector3(0.1, 0.45, width * 0.7), Vector3(length * 0.52, 0.6, 0), trim)
		_light_red = _material(Color(0.9, 0.1, 0.1) if lights_on else Color(0.4, 0.1, 0.1), lights_on)
		_light_blue = _material(Color(0.15, 0.3, 1.0) if lights_on else Color(0.1, 0.13, 0.35), lights_on)
		var bar_x := cabin_x
		_box_with(Vector3(0.28, 0.12, width * 0.36), Vector3(bar_x, 1.54, width * 0.2), _light_red)
		_box_with(Vector3(0.28, 0.12, width * 0.36), Vector3(bar_x, 1.54, -width * 0.2), _light_blue)
	# Driver's door: a panel on a hinge at its front edge.
	_door_hinge = Node3D.new()
	_door_hinge.position = Vector3(cabin_x + 0.45, 0.8, -width * 0.5 - 0.03)
	add_child(_door_hinge)
	var door := MeshInstance3D.new()
	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(1.0, 0.62, 0.05)
	door.mesh = door_mesh
	door.position = Vector3(-0.5, 0, 0)
	door.material_override = _material(trim if police else body_color.darkened(0.06))
	_door_hinge.add_child(door)
	# Collision for units (the navmesh bakes the meshes).
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(length, 1.45, width)
	shape.shape = box
	shape.position.y = 0.72
	body.add_child(shape)
	add_child(body)
	set_process(police and lights_on)
	if police and lights_on:
		# The lights flash even while the game is paused (story scenes).
		process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	# The light bar flashes, alternating red and blue.
	_time += delta
	var red_on := fmod(_time, 0.6) < 0.3
	_light_red.emission_energy_multiplier = 3.0 if red_on else 0.2
	_light_blue.emission_energy_multiplier = 0.2 if red_on else 3.0


## Where someone getting out of the driver's seat stands.
func driver_exit_point() -> Vector3:
	return to_global(Vector3(_door_hinge.position.x - 0.5, 0, -width * 0.5 - 0.7))


## Swings the driver's door open or shut. Returns the tween.
func open_door(open: bool, duration := 0.35) -> Tween:
	# Not bound to the car: story scenes open doors while the game is paused.
	var tween := get_tree().create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(_door_hinge, ^"rotation:y", -1.15 if open else 0.0, duration)
	return tween


func _box(size: Vector3, at: Vector3, box_color: Color) -> void:
	_box_with(size, at, _material(box_color))


func _box_with(size: Vector3, at: Vector3, material: StandardMaterial3D) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	add_child(instance)


func _material(albedo: Color, glowing := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = albedo
	material.roughness = 0.5
	if glowing:
		material.emission_enabled = true
		material.emission = albedo
	return material
