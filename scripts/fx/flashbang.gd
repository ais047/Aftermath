class_name Flashbang
extends Node3D
## A thrown flashbang: flies through the doorway, lands, and goes off. Anyone
## within its radius who has line of sight to it (head or chest) and isn't looking
## away is stunned; composure shortens the stun. One with a line to it who's
## looking away (and wasn't braced for it) gets LOOKED_AWAY of that. In the room it went off in, the
## bang dazes the rest for DAZED of that (CONCUSSED right beside it): behind the
## couch or turned away, nobody in there gets off free but the braced. That includes the thrower's own side:
## whoever heard "Flash out!" gets out of the door's line and turns away
## (Unit.brace_for_flash, FlashReactAction), sooner with Tactics; one still
## facing it when it goes is braced only by luck, better with Tactics. Anyone else who sees it come through the doorway (or hears it land
## right by him) may know it for what it is and do the same, if he's quick
## enough (_spot): Tactics to know it, Reflexes and Tactics to be in time,
## nerve to keep his head. A braced man in the room, or close to it, still
## gets the bang. Right on top of it, nobody is safe. Heard through the building.
##
##   var bang := Flashbang.throw(thrower, door_point, target, item)
##   await bang.exploded

signal exploded

## Seconds from landing to the bang.
const FUSE := 0.45
## Seconds in the air: to the doorway, then on to where it lands (_fly).
const TO_DOOR := 0.25
const DROP := 0.3
## From the throw to the bang (s).
const DUE := TO_DOOR + DROP + FUSE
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
## Who sees it coming knows it for a flashbang this often, from Tactics 0 to 100
## (_spot). A hostile who doesn't know there's a raid on is slower on the uptake.
const KNOW_MIN := 0.3
const KNOW_MAX := 0.95
const UNAWARE := 0.6
## Knowing it, after his reaction time (OperatorData.reaction_time), takes this
## long, from Tactics 0 to 100 (s).
const THINK_MIN := 0.35
const THINK_MAX := 0.05
## Not looking that way, he can still hear it land this close (m), and then
## knows it this much less often.
const CLATTER := 3.0
const HEARD_ONLY := 0.7
## Within this of his facing (degrees), he sees it come in.
const SPOT_DEGREES := 110.0
## Shaken, he's slower to put it together, by Nerve.Stage (broken: not at all).
const NERVE_KNOW := [1.0, 0.8, 0.5, 0.0]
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
	ReplayRecorder.burst(at, color, energy)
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
	tween.tween_property(self, ^"global_position", via, TO_DOOR)
	tween.tween_callback(_spot.bind(target, DROP + FUSE))
	tween.tween_property(self, ^"global_position", target, DROP).set_ease(Tween.EASE_IN)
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
		# Right beside it the bang gets him whatever's in between: round the
		# door frame, in the doorway, just outside the room.
		var near := unit.global_position.distance_to(global_position) < CONCUSS_RANGE
		if seen and not away:
			unit.stun(STUN)
		elif braced:
			# Back turned and ready for it: spared the flash, not the noise.
			if in_room or near:
				unit.stun(STUN * DAZED)
		elif seen:
			# Turned away, or just quick enough: the flash off the walls and the
			# bang still get him, though not like taking it in the eyes.
			unit.stun(STUN * maxf(LOOKED_AWAY, CONCUSSED if near else 0.0))
		elif in_room or near:
			unit.stun(STUN * (CONCUSSED if near else DAZED))
	exploded.emit()
	queue_free()


## Facing away anyway, or warned in time.
func _looks_away(unit: Unit) -> bool:
	if not unit.is_facing(global_position, LOOK_AWAY_DEGREES):
		return true
	var skill := unit.data.tactics / 100.0
	return unit == thrower or unit.is_braced() and randf() < lerpf(BRACE_MIN, BRACE_MAX, skill)


## As it comes through the doorway: who sees it (or hears it land close by),
## knows it for a flashbang, and is quick enough to turn away before it goes
## off in `left` seconds. Those who were told it's coming are braced already.
func _spot(target: Vector3, left: float) -> void:
	var space := get_world_3d().direct_space_state
	var due_in := left
	for node in get_tree().get_nodes_in_group(&"units"):
		var unit := node as Unit
		if unit == null or unit.is_dead or unit == thrower or unit.is_braced() or unit.dormant or unit.is_stunned() \
				or unit.is_captive():
			continue
		var distance := unit.global_position.distance_to(target)
		if distance > radius:
			continue
		var looking := unit.is_facing(global_position, SPOT_DEGREES) \
				and space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, unit.eye_position(), SIGHT_MASK)).is_empty()
		if not looking and distance > CLATTER:
			continue
		var skill := unit.data.tactics / 100.0
		var know := lerpf(KNOW_MIN, KNOW_MAX, skill) * (1.0 if looking else HEARD_ONLY) * (NERVE_KNOW[unit.nerve.stage] as float)
		if unit.team == Unit.Team.HOSTILES and not unit.raided:
			know *= UNAWARE
		if randf() >= know:
			continue
		var delay := unit.data.reaction_time() + lerpf(THINK_MIN, THINK_MAX, skill)
		if delay >= due_in:
			continue
		var due := unit.time + due_in
		get_tree().create_timer(delay, false, true).timeout.connect(func() -> void:
			if is_instance_valid(unit):
				unit.react_to_flash(target, due))
