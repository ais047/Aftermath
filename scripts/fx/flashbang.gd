class_name Flashbang
extends Node3D
## A thrown flashbang: flies through the doorway, lands, and goes off. Anyone
## within its radius who has line of sight to it (head or chest) and isn't looking
## away is stunned; composure shortens the stun. One with a line to it who's
## looking away (and wasn't braced for it) gets LOOKED_AWAY of that. In the room it went off in, the
## bang dazes the rest for DAZED of that (CONCUSSED right beside it): behind the
## couch or turned away, nobody in there gets off free but the braced. That includes the thrower's own side:
## whoever heard "Flash out!" turns away (Unit.brace_for_flash), more surely with
## Tactics, and a hostile who knows there's a raid on and sees it land may too.
## Right on top of it, nobody is safe. Heard through the building.
##
##   var bang := Flashbang.throw(thrower, door_point, target, item)
##   await bang.exploded

signal exploded

## Seconds from landing to the bang.
const FUSE := 0.45
## Stun before composure (Unit.stun: 1.3x at none, 0.6x at full): a short
## window, so only a team that goes in on the bang gets the use of it.
const STUN := 1.76
## Looking further away than this from the bang protects you.
const LOOK_AWAY_DEGREES := 100.0
const NOISE_RANGE := 40.0
const SIGHT_MASK := 1
## Closer than this (m), turning away doesn't help.
const CLOSE := 1.5
## Of those who were told it's coming, this share turns away in time, from the
## worst Tactics to the best.
const BRACE_MIN := 0.55
const BRACE_MAX := 1.0
## A hostile who knows there's a raid on, sees it land and has the Tactics turns
## away this often at best.
const DODGE_MAX := 0.6
## Behind cover in the same room (no line to it): not blinded, only the bang,
## this share of the stun; more (CONCUSSED) right next to it.
const DAZED := 0.3
## In sight of it but looking away (not braced): this share of the stun.
const LOOKED_AWAY := 0.5
const CONCUSSED := 0.6
const CONCUSS_RANGE := 2.5
## Heights (m) a clear line to counts as seeing it.
const LOOK_HEIGHTS := [0.0, -0.6]

var thrower: Unit
var radius := 8.0


## Throws from the unit, through `via` (the doorway), to land at `target`.
static func throw(p_thrower: Unit, via: Vector3, target: Vector3, item: UtilityData) -> Flashbang:
	var bang := Flashbang.new()
	bang.thrower = p_thrower
	bang.radius = item.radius if item else 8.0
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
	Sfx.play(self, &"flashbang", center)
	if is_instance_valid(thrower):
		Hearing.noise(thrower, NOISE_RANGE)
	var space := get_world_3d().direct_space_state
	var room := Room.find_at(get_tree().get_nodes_in_group(&"rooms"), global_position + Vector3.UP * 0.2)
	for node in get_tree().get_nodes_in_group(&"units"):
		var unit := node as Unit
		if unit == null or unit.is_dead or unit.global_position.distance_to(global_position) > radius:
			continue
		var in_room := room != null and room.contains_point(unit.global_position + Vector3.UP * 0.2)
		var seen := false
		for drop: float in LOOK_HEIGHTS:
			var query := PhysicsRayQueryParameters3D.create(center, unit.eye_position() + Vector3.UP * drop, SIGHT_MASK)
			if space.intersect_ray(query).is_empty():
				seen = true
				break
		var away := seen and unit.global_position.distance_to(global_position) > CLOSE and _looks_away(unit)
		var braced := unit == thrower or unit.is_braced()
		if seen and not away:
			unit.stun(STUN)
		elif seen and not braced:
			# Turned away, or just quick enough: the flash off the walls and the
			# bang still get him, though not like taking it in the eyes.
			var near := unit.global_position.distance_to(global_position) < CONCUSS_RANGE
			unit.stun(STUN * maxf(LOOKED_AWAY, CONCUSSED if near else 0.0))
		elif in_room and not braced:
			var near := not seen and unit.global_position.distance_to(global_position) < CONCUSS_RANGE
			unit.stun(STUN * (CONCUSSED if near else DAZED))
	exploded.emit()
	queue_free()


## Facing away anyway, warned in time, or quick enough to see it coming.
func _looks_away(unit: Unit) -> bool:
	if not unit.is_facing(global_position, LOOK_AWAY_DEGREES):
		return true
	var skill := unit.data.tactics / 100.0
	if unit == thrower or unit.is_braced() and randf() < lerpf(BRACE_MIN, BRACE_MAX, skill):
		return true
	return unit.raided and randf() < DODGE_MAX * skill
