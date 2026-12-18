class_name Flashbang
extends Node3D
## A thrown flashbang: flies through the doorway, lands, and goes off. Anyone
## within its radius who has line of sight to it and isn't looking away is
## stunned; composure shortens the stun. The thrower's team expects it and
## looks away (unless right on top of it). Heard through the building.
##
##   var bang := Flashbang.throw(thrower, door_point, target, item)
##   await bang.exploded

signal exploded

## Seconds from landing to the bang.
const FUSE := 0.45
## Stun before composure.
const STUN := 4.0
## Looking further away than this from the bang protects you.
const LOOK_AWAY_DEGREES := 100.0
const NOISE_RANGE := 40.0
const SIGHT_MASK := 1

var thrower: Unit
var radius := 5.0


## Throws from the unit, through `via` (the doorway), to land at `target`.
static func throw(p_thrower: Unit, via: Vector3, target: Vector3, item: UtilityData) -> Flashbang:
	var bang := Flashbang.new()
	bang.thrower = p_thrower
	bang.radius = item.radius if item else 5.0
	p_thrower.get_parent().add_child(bang)
	bang.global_position = p_thrower.global_position + Vector3.UP * 1.3
	bang._fly(via + Vector3.UP * 1.2, target + Vector3.UP * 0.08)
	return bang


## A bright flash of light at a point (flashbangs, breaching charges).
static func burst(at: Vector3, color: Color, energy: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = 9.0
	tree.current_scene.add_child(light)
	light.global_position = at
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	flash.mesh = sphere
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, 0.9)
	flash.material_override = material
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light.add_child(flash)
	var tween := light.create_tween().set_parallel()
	tween.tween_property(light, ^"light_energy", 0.0, 0.35)
	tween.tween_property(flash, ^"scale", Vector3.ONE * 3.0, 0.25)
	tween.tween_property(material, ^"albedo_color:a", 0.0, 0.25)
	tween.chain().tween_callback(light.queue_free)


func _ready() -> void:
	var body := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = 0.05
	mesh.height = 0.14
	body.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.22, 0.2)
	body.material_override = material
	body.rotation.z = PI * 0.5
	add_child(body)


func _fly(via: Vector3, target: Vector3) -> void:
	var tween := create_tween()
	tween.tween_property(self, ^"global_position", via, 0.25)
	tween.tween_property(self, ^"global_position", target, 0.3).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, ^"rotation:y", TAU * 2.0, 0.55)
	tween.tween_interval(FUSE)
	tween.tween_callback(_explode)


func _explode() -> void:
	var center := global_position + Vector3.UP * 0.4
	burst(center, Color(1.0, 0.97, 0.9), 16.0)
	if is_instance_valid(thrower):
		Hearing.noise(thrower, NOISE_RANGE)
	var space := get_world_3d().direct_space_state
	for node in get_tree().get_nodes_in_group(&"units"):
		var unit := node as Unit
		if unit == null or unit.is_dead or unit.global_position.distance_to(global_position) > radius:
			continue
		var query := PhysicsRayQueryParameters3D.create(center, unit.eye_position(), SIGHT_MASK)
		if not space.intersect_ray(query).is_empty():
			continue
		var close := unit.global_position.distance_to(global_position) <= 1.5
		# The thrower's side knows it's coming and looks away; others are
		# safe only if they happen to be facing away.
		if not close and (is_instance_valid(thrower) and not thrower.is_enemy(unit) \
				or not unit.is_facing(global_position, LOOK_AWAY_DEGREES)):
			continue
		unit.stun(STUN)
	exploded.emit()
	queue_free()
