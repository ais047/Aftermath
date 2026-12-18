class_name Tracer
extends MeshInstance3D
## A bullet line that shows for a moment.

const LIFETIME := 0.06

static var _material: StandardMaterial3D


static func spawn(parent: Node, from: Vector3, to: Vector3) -> void:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.albedo_color = Color(1.0, 0.9, 0.55)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	var tracer := Tracer.new()
	tracer.mesh = mesh
	tracer.material_override = _material
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tracer.top_level = true
	parent.add_child(tracer)
	# Times out even if the game pauses right after the shot (else it would
	# hang in the air through a pause or a cutscene).
	parent.get_tree().create_timer(LIFETIME, true).timeout.connect(tracer.queue_free)
