class_name Paintball
extends MeshInstance3D
## A training round: a ball of paint that flies where a bullet would have gone
## and leaves a splat, on the person it hit or the wall behind them. Looks
## only; the hit itself is decided by WeaponHandler. Operators fire yellow,
## role players pink, so the walls show who shot what.

const COLORS := {
	Unit.Team.OPERATORS: Color(1.0, 0.9, 0.1),
	Unit.Team.HOSTILES: Color(1.0, 0.2, 0.65),
}
const RADIUS := 0.06
## Metres per second: slow enough to see.
const SPEED := 45.0
## A miss flies on this far (m) looking for something to hit.
const REACH := 30.0
## The oldest splats go once there are more than this.
const MAX_SPLATS := 200
const SPLATS := &"paint_splats"

static var _materials := {}


## Fires one from `shooter`. `target` is who it hit, or null for a miss.
static func spawn(shooter: Unit, from: Vector3, to: Vector3, target: Unit, zone := Wounds.Zone.CHEST) -> void:
	var color: Color = COLORS[shooter.team]
	var parent := shooter.get_parent()
	var wall := {}
	if target == null:
		var beyond := from + (to - from).normalized() * REACH
		wall = shooter.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, beyond, Unit.LAYER_WORLD))
		to = wall.position if not wall.is_empty() else beyond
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
	flight.tween_callback(func() -> void:
		if is_instance_valid(target):
			target.model.mark(color, from, zone)
		elif not wall.is_empty():
			_on_wall(parent, color, to, wall.normal)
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
