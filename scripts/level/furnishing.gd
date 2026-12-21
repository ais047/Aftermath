@tool
class_name Furnishing
extends StaticBody3D
## A piece of furniture with a plain box as its collider: what blocks people,
## sight and bullets is exactly `size`, whatever the model looks like. Centred
## on the box. The raid maps use Prop scenes; this is for the maps laid out in
## boxes (tools/maps/build.py, the school and the test mission).

## Name of the model in assets/models/props.
@export var model := "":
	set(value):
		model = value
		_rebuild()
@export var size := Vector3.ONE:
	set(value):
		size = value
		_rebuild()
## Which way the front looks, in degrees: 0 is -Z, 90 is -X, 180 is +Z, 270 is +X.
@export var facing := 0:
	set(value):
		facing = value
		_rebuild()
## How many stand side by side to fill the width.
@export var copies := 1:
	set(value):
		copies = value
		_rebuild()
## Height of the model if thin parts rise above the box (a television, a headboard). 0: the box's.
@export var model_height := 0.0:
	set(value):
		model_height = value
		_rebuild()


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_node_ready() or model.is_empty():
		return
	for child in get_children(true):
		remove_child(child)
		child.queue_free()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	add_child(collider, false, Node.INTERNAL_MODE_BACK)
	var scene: PackedScene = load("res://assets/models/props/%s.glb" % model)
	var sideways := posmod(facing, 180) == 90
	var width := (size.z if sideways else size.x) / copies
	var depth := size.x if sideways else size.z
	var height := model_height if model_height > 0.0 else size.y
	var turn := Basis(Vector3.UP, deg_to_rad(facing))
	for i in copies:
		var piece: Node3D = scene.instantiate()
		piece.transform = Transform3D(
				turn * Basis.from_scale(Vector3(width, height, depth)),
				turn * Vector3((i - (copies - 1) / 2.0) * width, 0.0, 0.0) + Vector3.DOWN * size.y / 2.0)
		add_child(piece, false, Node.INTERNAL_MODE_BACK)
