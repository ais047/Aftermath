class_name FogOfWar
extends Node3D
## Fog of war. Ground the operators can see right now is clear, ground they
## have seen is dimmed, and the inside of buildings they haven't been in yet
## is dark. Hostiles show only while an operator has line of sight to them
## (all round, not just the vision cone); bodies stay visible once seen.
## Hostile gunfire from the dark leaves a brief red ring where it was heard.
##
## How it works:
## - Every UPDATE_INTERVAL, each operator casts RAYS rays around its eyes.
##   Walls and closed doors stop them. That gives its visibility polygon.
## - The polygons are drawn into two small top-down textures: one cleared
##   every frame (visible now), one never cleared (explored). The explored
##   texture starts with everything outside the rooms already known.
## - A full-screen quad on the camera (fog_of_war.gdshader) darkens each
##   pixel by those textures at its world position.
## `shading` turns the darkening off (story scenes); hostiles stay hidden.

const SHADER := preload("res://scripts/fx/fog_of_war.gdshader")
const RAYS := 240
const PIXELS_PER_METER := 4.0
const UPDATE_INTERVAL := 0.1
## Rays reach this far past what they hit, so the wall faces show.
const WALL_BLEED := 0.45
const SIGHT_MASK := 1
## Ground beyond the rooms the textures still cover.
const MARGIN := 14.0

## Whether the darkening is on (see set_shading).
var shading := true

var operators: Array[Unit] = []
var hostiles: Array[Unit] = []

## The polygons drawn this update, in texture pixels: centre, then the rim.
var polygons: Array[PackedVector2Array] = []

var _bounds := Rect2()
var _visible_viewport: SubViewport
var _explored_viewport: SubViewport
var _explored_base: FogCanvas
var _material: ShaderMaterial
var _timer := 0.0
var _shown_dead := {}


## Draws the visibility polygons (or, for the explored texture's first
## frame, everything outside the rooms).
class FogCanvas:
	extends Node2D
	var fog: FogOfWar
	var base_rooms: Array[Rect2] = []
	var base_size := Vector2.ZERO

	func _draw() -> void:
		if base_size != Vector2.ZERO:
			draw_rect(Rect2(Vector2.ZERO, base_size), Color.WHITE)
			for rect in base_rooms:
				draw_rect(rect, Color.BLACK)
			return
		for polygon in fog.polygons:
			var center := polygon[0]
			for i in range(1, polygon.size()):
				var next := polygon[i + 1] if i + 1 < polygon.size() else polygon[1]
				draw_primitive(PackedVector2Array([center, polygon[i], next]),
					PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE]), PackedVector2Array())


func setup(p_operators: Array[Unit], p_hostiles: Array[Unit], camera: Camera3D) -> void:
	# Keeps updating while paused, so whatever a pause stops on is shown.
	process_mode = Node.PROCESS_MODE_ALWAYS
	operators = p_operators
	hostiles = p_hostiles
	_bounds = _level_bounds()
	var size := Vector2i(ceili(_bounds.size.x * PIXELS_PER_METER), ceili(_bounds.size.y * PIXELS_PER_METER))
	_visible_viewport = _make_viewport(size, SubViewport.CLEAR_MODE_ALWAYS)
	_explored_viewport = _make_viewport(size, SubViewport.CLEAR_MODE_NEVER)
	var visible_canvas := FogCanvas.new()
	visible_canvas.fog = self
	_visible_viewport.add_child(visible_canvas)
	# Outside is known from the start; the rooms are not.
	_explored_base = FogCanvas.new()
	_explored_base.fog = self
	_explored_base.base_size = Vector2(size)
	for node in get_tree().get_nodes_in_group(&"rooms"):
		var box: AABB = (node as Room).get_aabb()
		var corner := _to_texture(box.position)
		_explored_base.base_rooms.append(Rect2(corner, Vector2(box.size.x, box.size.z) * PIXELS_PER_METER))
	_explored_viewport.add_child(_explored_base)
	var explored_canvas := FogCanvas.new()
	explored_canvas.fog = self
	_explored_viewport.add_child(explored_canvas)
	_hide_base_after_first_frame()

	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.render_priority = -100
	_material.set_shader_parameter(&"visible_now", _visible_viewport.get_texture())
	_material.set_shader_parameter(&"explored", _explored_viewport.get_texture())
	_material.set_shader_parameter(&"bounds", Vector4(_bounds.position.x, _bounds.position.y, _bounds.size.x, _bounds.size.y))
	_material.set_shader_parameter(&"strength", 1.0 if shading else 0.0)
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(2.0, 2.0)
	mesh.custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	quad.mesh = mesh
	quad.material_override = _material
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.name = "FogOfWar"
	camera.add_child(quad)
	Events.gunfire.connect(_on_gunfire)
	_update()


## Fades the darkening in or out over `duration` seconds (works while paused).
func set_shading(on: bool, duration := 0.8) -> void:
	shading = on
	if _material == null:
		return
	var target := 1.0 if on else 0.0
	if duration <= 0.0:
		_material.set_shader_parameter(&"strength", target)
		return
	var tween := get_tree().create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_material, ^"shader_parameter/strength", target, duration)


func _physics_process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_INTERVAL
		_update()


func _update() -> void:
	var space := get_world_3d().direct_space_state
	polygons.clear()
	var eyes: Array[Vector3] = []
	var ranges: Array[float] = []
	for unit in operators:
		if unit.is_dead or unit.dormant or not unit.is_inside_tree():
			continue
		var eye := unit.eye_position()
		var reach := unit.perception.view_distance
		eyes.append(eye)
		ranges.append(reach)
		var polygon := PackedVector2Array([_to_texture(eye)])
		for i in RAYS:
			var angle := TAU * i / RAYS
			var direction := Vector3(cos(angle), 0.0, sin(angle))
			var query := PhysicsRayQueryParameters3D.create(eye, eye + direction * reach, SIGHT_MASK)
			var hit := space.intersect_ray(query)
			var distance := reach if hit.is_empty() else eye.distance_to(hit.position) + WALL_BLEED
			polygon.append(_to_texture(eye + direction * distance))
		polygons.append(polygon)
	for canvas in [_visible_viewport, _explored_viewport]:
		for child in (canvas as SubViewport).get_children():
			(child as Node2D).queue_redraw()
	for hostile in hostiles:
		if hostile.dormant:
			continue
		if hostile.is_dead:
			hostile.visible = _shown_dead.get(hostile, false) or _in_sight(space, hostile, eyes, ranges)
			_shown_dead[hostile] = hostile.visible
		else:
			hostile.visible = _in_sight(space, hostile, eyes, ranges)
			if hostile.visible:
				_shown_dead[hostile] = true


func _in_sight(space: PhysicsDirectSpaceState3D, hostile: Unit, eyes: Array[Vector3], ranges: Array[float]) -> bool:
	var target := hostile.global_position + Vector3.UP * (0.4 if hostile.is_dead else Unit.EYE_HEIGHT)
	for i in eyes.size():
		if eyes[i].distance_to(target) > ranges[i]:
			continue
		var query := PhysicsRayQueryParameters3D.create(eyes[i], target, SIGHT_MASK)
		if space.intersect_ray(query).is_empty():
			return true
	return false


## Gunfire from someone you can't see: a red ring where it was heard.
func _on_gunfire(shooter: Unit) -> void:
	if shooter.team != Unit.Team.HOSTILES or shooter.visible:
		return
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.55
	mesh.outer_radius = 0.7
	ring.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.albedo_color = Color(1.0, 0.3, 0.25, 0.9)
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = Vector3(shooter.global_position.x, 0.1, shooter.global_position.z)
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, ^"scale", Vector3.ONE * 2.5, 1.4)
	tween.tween_property(material, ^"albedo_color:a", 0.0, 1.4)
	tween.chain().tween_callback(ring.queue_free)


func _make_viewport(size: Vector2i, clear_mode: SubViewport.ClearMode) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.render_target_clear_mode = clear_mode
	add_child(viewport)
	return viewport


## The base paints the explored texture once; after that it would erase
## what's been explored, so it goes.
func _hide_base_after_first_frame() -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if is_instance_valid(_explored_base):
		_explored_base.queue_free()


## The rooms' footprint and the operators' start, plus a margin.
func _level_bounds() -> Rect2:
	var rect := Rect2()
	var first := true
	for node in get_tree().get_nodes_in_group(&"rooms"):
		var box: AABB = (node as Room).get_aabb()
		var flat := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		rect = flat if first else rect.merge(flat)
		first = false
	for unit in operators:
		var point := Rect2(unit.global_position.x, unit.global_position.z, 0.0, 0.0)
		rect = point if first else rect.merge(point)
		first = false
	return rect.grow(MARGIN)


func _to_texture(point: Vector3) -> Vector2:
	return (Vector2(point.x, point.z) - _bounds.position) * PIXELS_PER_METER
