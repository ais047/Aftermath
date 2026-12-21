class_name Paintball
extends MeshInstance3D
## A training round: a ball of paint that flies where a bullet would have gone
## and leaves a splat on whoever or whatever it hits. Looks only; where it goes
## is decided by Ballistics. Operators fire yellow,
## role players pink, so the walls show who shot what.

const COLORS := {
	Unit.Team.OPERATORS: Color(1.0, 0.9, 0.1),
	Unit.Team.HOSTILES: Color(1.0, 0.2, 0.65),
}
const RADIUS := 0.06
## Metres per second: slow enough to see.
const SPEED := 45.0
## The oldest splats go once there are more than this.
const MAX_SPLATS := 200
const SPLATS := &"paint_splats"

static var _materials := {}


## Fires one from `shooter`. `landed` is where it ends up (Ballistics.trace).
static func spawn(shooter: Unit, from: Vector3, landed: Dictionary) -> void:
	var to: Vector3 = landed.point
	var target: Unit = landed.body
	var color: Color = COLORS[shooter.team]
	var parent := shooter.get_parent()
	var ball := Paintball.new()
	ball.mesh = _blob(color, RADIUS)
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.top_level = true
	# Lands even if the game pauses right after the shot.
	ball.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(ball)
	ball.global_position = from
	var flight := ball.create_tween()
	flight.tween_property(ball, ^"global_position", to, from.distance_to(to) / SPEED)
	# Weakly: the man (or the room) can be gone before the paint lands.
	var hit_ref: WeakRef = weakref(target) if target else null
	var parent_ref: WeakRef = weakref(parent)
	flight.tween_callback(func() -> void:
		var hit := hit_ref.get_ref() as Unit if hit_ref else null
		var room := parent_ref.get_ref() as Node
		if hit:
			hit.model.mark(color, from, landed.zone)
		elif is_instance_valid(landed.object) and room:
			_on_wall(room, color, to, landed.normal)
		ball.queue_free())


## A flattened blob of paint, thin along its local Y.
static func splat(color: Color, radius: float) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.mesh = _blob(color, radius)
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return result


static func _on_wall(parent: Node, color: Color, at: Vector3, normal: Vector3) -> void:
	var old := parent.get_tree().get_nodes_in_group(SPLATS)
	if old.size() >= MAX_SPLATS:
		old[0].queue_free()
	var mark := splat(color, randf_range(0.08, 0.14))
	mark.add_to_group(SPLATS)
	parent.add_child(mark)
	mark.global_position = at
	var side := normal.cross(Vector3.RIGHT if absf(normal.x) < 0.7 else Vector3.FORWARD).normalized()
	mark.global_basis = Basis(side, normal, side.cross(normal)).scaled_local(Vector3(1.0, 0.15, randf_range(0.8, 1.3)))


static func _blob(color: Color, radius: float) -> SphereMesh:
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.3
		# Stays readable in shade.
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 0.35
		_materials[color] = material
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	mesh.material = _materials[color]
	return mesh
