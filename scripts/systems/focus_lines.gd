class_name FocusLines
extends Node3D
## A thin, faint line from each operator's eyes to what they're focused on: the
## enemy they're looking right at, else whatever is straight ahead. Meant to be
## barely there; the fog of war shows what they can see. Works while paused.
## Anyone dead, stunned or on the floor has none.

const COLOR := Color(0.15, 0.75, 0.35, 0.4)
const WIDTH := 0.03
## Longest line (m). One that meets nothing by then fades out.
const LENGTH := 15.0
## Starts clear of the face, a little under the eyes.
const START := 0.45
const DROP := 0.2
## Looking right at an enemy: within this many degrees.
const ON_TARGET := 6.0

var _operators: Array[Unit] = []
var _fog: FogOfWar
var _mesh := ImmediateMesh.new()
var _query := PhysicsRayQueryParameters3D.new()


func setup(operators: Array[Unit], fog: FogOfWar) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_operators = operators
	_fog = fog
	_query.collision_mask = Perception.SIGHT_MASK
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Over the fog (-100), under labels, rings and paths.
	material.render_priority = -50
	var instance := MeshInstance3D.new()
	instance.mesh = _mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _physics_process(_delta: float) -> void:
	_mesh.clear_surfaces()
	# Story scenes turn the fog's shading off; keep out of the picture too.
	if not (_fog.shading or _fog.reveal):
		return
	var lines: Array[PackedVector3Array] = []
	var ends: Array[float] = []
	for unit in _operators:
		if unit.is_dead or unit.dormant or unit.is_down() or unit.is_stunned() or not unit.is_inside_tree():
			continue
		var eye := unit.eye_position()
		var way := unit.facing()
		way.y = 0.0
		way = way.normalized()
		var distance := LENGTH
		var target := unit.perception.best_target()
		if target and unit.is_facing(target.global_position, ON_TARGET):
			way = target.global_position - unit.global_position
			way.y = 0.0
			distance = way.length()
			way = way.normalized()
		else:
			_query.from = eye
			_query.to = eye + way * LENGTH
			var hit := get_world_3d().direct_space_state.intersect_ray(_query)
			if not hit.is_empty():
				distance = eye.distance_to(hit.position)
		if distance <= START:
			continue
		var from := eye + Vector3.DOWN * DROP
		lines.append(PackedVector3Array([from + way * START, from + way * distance]))
		ends.append(0.0 if is_equal_approx(distance, LENGTH) else COLOR.a)
	if lines.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in lines.size():
		var a := lines[i][0]
		var b := lines[i][1]
		var side := (b - a).cross(Vector3.UP).normalized() * WIDTH * 0.5
		for corner: Array in [[a - side, COLOR.a], [a + side, COLOR.a], [b + side, ends[i]],
				[a - side, COLOR.a], [b + side, ends[i]], [b - side, ends[i]]]:
			_mesh.surface_set_color(Color(COLOR, corner[1]))
			_mesh.surface_add_vertex(corner[0])
	_mesh.surface_end()
