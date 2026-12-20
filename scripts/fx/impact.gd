class_name Impact
extends MeshInstance3D
## A round landing: a puff of dust and a hole where it hit something, a small dark
## puff where it hit someone. Looks only. The puff fades even if the game pauses.

const DUST := Color(0.82, 0.78, 0.7, 0.75)
const BODY := Color(0.4, 0.08, 0.07, 0.6)
const TIME := 0.4
const SIZE := 0.16
const HOLE := 0.035
## The oldest holes go once there are more than this.
const MAX_HOLES := 200
const HOLES := &"bullet_holes"

static var _hole_mesh: SphereMesh
static var _puff_mesh: SphereMesh


## Where a round ended up (Ballistics.trace).
static func show_at(parent: Node, landed: Dictionary) -> void:
	if landed.body == null and landed.object == null:
		return
	if landed.object:
		_hole(landed)
	_puff(parent, landed.point + landed.normal * 0.06, BODY if landed.body else DUST)


static func _puff(parent: Node, at: Vector3, color: Color) -> void:
	if _puff_mesh == null:
		_puff_mesh = _ball(1.0)
	var puff := Impact.new()
	puff.mesh = _puff_mesh
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.top_level = true
	puff.process_mode = Node.PROCESS_MODE_ALWAYS
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	puff.material_override = material
	parent.add_child(puff)
	puff.global_position = at
	puff.scale = Vector3.ONE * SIZE * 0.4
	var fade := puff.create_tween().set_parallel()
	fade.tween_property(puff, ^"scale", Vector3.ONE * SIZE, TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	fade.tween_property(material, ^"albedo_color:a", 0.0, TIME)
	fade.chain().tween_callback(puff.queue_free)


## On the thing it hit, so it goes with a door that swings open.
static func _hole(landed: Dictionary) -> void:
	var object: Node = landed.object
	if _hole_mesh == null:
		_hole_mesh = _ball(HOLE)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.06, 0.055, 0.05)
		_hole_mesh.material = material
	var old := object.get_tree().get_nodes_in_group(HOLES)
	if old.size() >= MAX_HOLES:
		old[0].queue_free()
	var mark := MeshInstance3D.new()
	mark.mesh = _hole_mesh
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.add_to_group(HOLES)
	object.add_child(mark)
	var normal: Vector3 = landed.normal
	var side := normal.cross(Vector3.RIGHT if absf(normal.x) < 0.7 else Vector3.FORWARD).normalized()
	mark.global_transform = Transform3D(Basis(side, normal * 0.2, side.cross(normal)), landed.point)


static func _ball(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	return mesh
