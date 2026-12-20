class_name Car
extends Node3D
## A parked car from a baked model (tools/models), with a driver's door that can swing open. Faces +X; the driver's side is -Z.
## Place it under Level so the navmesh treats it as an obstacle (its meshes are
## baked) and units collide with it.

@export var color := Color(0.3, 0.34, 0.4)
## Sheriff's cruiser: white with black doors and a light bar.
@export var police := false
## Whether the light bar is flashing (off: parked, dark).
@export var lights_on := false
@export var length := 4.4
@export var width := 1.9

## Paint colour baked into the sedan's texture.
const BAKED_PAINT := Color(0.74, 0.76, 0.78)
const HEIGHT := 1.5
## The model's box includes the mirrors; `width` is the body.
const MIRRORS := 1.12
const LIGHT_BAR := Vector2(-0.32, 1.48)

var _door_hinge: Node3D
var _light_red: StandardMaterial3D
var _light_blue: StandardMaterial3D
var _time := 0.0


func _ready() -> void:
	var path := "vehicles/cruiser" if police else "vehicles/sedan"
	var parts := BakedModel.parts(path)
	var material := BakedModel.material(path, color, BAKED_PAINT, 0.5)
	# The model fills a unit box facing -Z.
	var fit := Basis(Vector3.UP, -PI / 2.0) * Basis.from_scale(Vector3(width * MIRRORS, HEIGHT, length))
	BakedModel.add(self, parts["Body"], material).basis = fit
	# Seen through the open door.
	_box(Vector3(length * 0.42, 0.5, width * 0.72), Vector3(-length * 0.04, 0.62, 0), Color(0.07, 0.07, 0.08))
	if police:
		_light_red = _material(Color(0.9, 0.1, 0.1) if lights_on else Color(0.4, 0.1, 0.1), lights_on)
		_light_blue = _material(Color(0.15, 0.3, 1.0) if lights_on else Color(0.1, 0.13, 0.35), lights_on)
		_box_with(Vector3(0.3, 0.13, width * 0.34), Vector3(LIGHT_BAR.x, LIGHT_BAR.y, width * 0.17), _light_red)
		_box_with(Vector3(0.3, 0.13, width * 0.34), Vector3(LIGHT_BAR.x, LIGHT_BAR.y, -width * 0.17), _light_blue)
	# Driver's door, cut from the model, on a hinge at its front edge.
	_door_hinge = Node3D.new()
	_door_hinge.position = Vector3(length * 0.13, 0.0, -width * 0.47)
	add_child(_door_hinge)
	var door := BakedModel.add(_door_hinge, parts["Door"], material)
	door.transform = Transform3D(fit, -_door_hinge.position)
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
