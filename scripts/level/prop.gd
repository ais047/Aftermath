@tool
class_name Prop
extends StaticBody3D
## Floor-centred. Local -Z faces the aisle, +Z faces the wall.
enum Placement { WALL, CORNER, FREE, OUTDOOR }
enum Cover { NONE, LOW, FULL }

@export var footprint: Vector2
@export var placement := Placement.FREE
@export var clearance := 0.8
@export var cover := Cover.NONE
@export var room_kinds: PackedStringArray
@export var tint := Color.WHITE:
	set(value):
		tint = value
		if is_node_ready():
			_apply_tint()


func _ready() -> void:
	_apply_tint()


func _apply_tint() -> void:
	for part in get_children():
		if part is MeshInstance3D and part.has_meta(&"paint"):
			var base: StandardMaterial3D = part.mesh.material
			if tint == Color.WHITE:
				part.material_override = null
			else:
				var paint := base.duplicate() as StandardMaterial3D
				paint.albedo_color *= tint
				part.material_override = paint
	# Baked models are tinted whole.
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if part.mesh is ArrayMesh:
			var baked := part.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
			baked.albedo_color = tint
			part.material_override = null if tint == Color.WHITE else baked
