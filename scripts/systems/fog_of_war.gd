class_name FogOfWar
extends Node3D
## Fog of war. Ground the operators are looking at right now is in full colour.
## Ground they have cleared but aren't watching is gray, and buildings they
## haven't been in yet are black: no furniture, no layout, and SquadCommand doesn't
## point out rooms and doors there (knows_room, knows_door). A cleared room an
## enemy gets back into goes very dark again (ClearanceMap.room_reopened).
##
## They see what they're facing: the cone of Perception.fov_degrees, plus a small
## circle round them. Hostiles show only while in that view; one who slips out of
## it leaves a "?" where he was last. Bodies and people who gave up stay visible
## once seen. Hostile gunfire from the dark leaves a brief red ring.
##
## How it works:
## - Every UPDATE_INTERVAL, each operator casts rays around its eyes. Walls and
##   closed doors stop them. That gives its visibility polygon.
## - The polygons are drawn into two small top-down textures: one cleared
##   every frame (visible now), one never cleared (explored). The explored
##   texture starts with everything outside the rooms already known.
## - A full-screen quad on the camera (fog_of_war.gdshader) grays each
##   pixel by those textures at its world position.
## `shading` turns the darkening off (story scenes); hostiles stay hidden.

const SHADER := preload("res://scripts/fx/fog_of_war.gdshader")
## Rays across the cone, and round the rest of the circle.
const CONE_RAYS := 130
const BACK_RAYS := 24
const PIXELS_PER_METER := 8.0
const UPDATE_INTERVAL := 1.0 / 30.0
## A hostile stays shown this long (s) out of view, so a turning head doesn't
## make him flicker.
const LINGER := 0.35
## How long (s) the "?" stays if nobody looks there.
const LAST_SEEN_TIME := 15.0
## How long (s) a reopened room is painted dark: long enough to be drawn once.
const ERASE_TIME := 0.25
## Rays reach this far past what they hit, so the wall faces show.
const WALL_BLEED := 0.45
const SIGHT_MASK := 1
## In the explored texture: seen (green), but not cleared any more (red).
const REOPENED := Color(0.0, 1.0, 0.0)
## Ground beyond the rooms the textures still cover.
const MARGIN := 14.0

## Whether the darkening is on (see set_shading).
var shading := true

## Shows every hostile wherever they are (practice runs).
var reveal := false

var operators: Array[Unit] = []
var hostiles: Array[Unit] = []

## The polygons drawn this update, in texture pixels: centre, then the rim.
var polygons: Array[PackedVector2Array] = []

## Triangle indices for a polygon: centre, rim point, next rim point.
var fan := PackedInt32Array()

var _bounds := Rect2()
var _visible_viewport: SubViewport
var _explored_viewport: SubViewport
var _explored_base: FogCanvas
var _material: ShaderMaterial
var _timer := 0.0
var _shown_dead := {}
var _time := 0.0
var _last_shown := {}  # hostile -> when he was last in view
var _marks := {}  # hostile -> "?" Label3D, with its time in the "since" meta
## Rooms being painted dark again: texture rectangle -> until when.
var _erasing := {}
var _clearance: ClearanceMap
var _known_rooms := {}
var _known_doors := {}


## Draws the visibility polygons (or, for the explored texture's first
## frame, everything outside the rooms).
class FogCanvas:
	extends Node2D
	var fog: FogOfWar
	var base_rooms: Array[Rect2] = []
	var base_size := Vector2.ZERO
	## The explored canvas: paints reopened rooms dark.
	var erases := false

	func _draw() -> void:
		if base_size != Vector2.ZERO:
			draw_rect(Rect2(Vector2.ZERO, base_size), Color.WHITE)
			for rect in base_rooms:
				draw_rect(rect, Color.BLACK)
			return
		if erases:
			for rect: Rect2 in fog._erasing:
				draw_rect(rect, REOPENED)
		for polygon in fog.polygons:
			# One fan per operator in a single draw call.
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), fog.fan, polygon,
				PackedColorArray([Color.WHITE]))


func setup(p_operators: Array[Unit], p_hostiles: Array[Unit], camera: Camera3D) -> void:
	# Keeps updating while paused, so whatever a pause stops on is shown.
	process_mode = Node.PROCESS_MODE_ALWAYS
	operators = p_operators
	hostiles = p_hostiles
	var rim := CONE_RAYS + BACK_RAYS + 2
	for i in rim:
		fan.append_array([0, i + 1, (i + 1) % rim + 1])
	_clearance = get_tree().get_first_node_in_group(&"clearance_map") as ClearanceMap
	for doorway: Doorway in get_tree().get_nodes_in_group(&"doorways"):
		# The way in can be seen from the street.
		if doorway.room_positive == null or doorway.room_negative == null:
			_known_doors[doorway] = true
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
		_explored_base.base_rooms.append(_room_rect(node as Room))
	_explored_viewport.add_child(_explored_base)
	var explored_canvas := FogCanvas.new()
	explored_canvas.fog = self
	explored_canvas.erases = true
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


## Whether any of it has been seen.
func knows_room(room: Room) -> bool:
	return _known_rooms.has(room)


func knows_door(doorway: Doorway) -> bool:
	return _known_doors.has(doorway)


func _learn(space: PhysicsDirectSpaceState3D) -> void:
	for room: Room in get_tree().get_nodes_in_group(&"rooms"):
		if not _known_rooms.has(room) and _clearance and _clearance.room_progress(room) > 0.0:
			_known_rooms[room] = true
	for doorway: Doorway in get_tree().get_nodes_in_group(&"doorways"):
		if _known_doors.has(doorway):
			continue
		# Just this side of it, so a shut door doesn't hide itself.
		for side: float in [-0.4, 0.4]:
			if _point_in_sight(space, doorway.global_position + doorway.normal() * side + Vector3.UP * 1.2):
				_known_doors[doorway] = true


## A room that was cleared isn't any more.
func reopen(room: Room) -> void:
	_erasing[_room_rect(room)] = _time + ERASE_TIME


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
	_time += delta
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_INTERVAL
		_update()


func _update() -> void:
	var space := get_world_3d().direct_space_state
	for rect: Rect2 in _erasing.keys():
		if _time > _erasing[rect]:
			_erasing.erase(rect)
	_learn(space)
	polygons.clear()
	for unit in operators:
		if _is_looking(unit):
			polygons.append(_view_polygon(space, unit))
	for canvas in [_visible_viewport, _explored_viewport]:
		for child in (canvas as SubViewport).get_children():
			(child as Node2D).queue_redraw()
	for hostile in hostiles:
		if hostile.dormant:
			_unmark(hostile)
			continue
		var seen := _in_sight(space, hostile)
		if seen:
			_last_shown[hostile] = _time
		if hostile.is_dead or hostile.custody == Unit.Custody.SURRENDERED or hostile.custody == Unit.Custody.IN_CUSTODY:
			# Not going anywhere: once seen, they stay shown.
			_shown_dead[hostile] = _shown_dead.get(hostile, false) or seen or (hostile.visible and not reveal)
			hostile.visible = reveal or _shown_dead[hostile]
			_unmark(hostile)
			continue
		var shown: bool = reveal or _time - _last_shown.get(hostile, -INF) < LINGER
		if hostile.visible and not shown and _last_shown.has(hostile):
			_mark(hostile)
		elif shown:
			_unmark(hostile)
		hostile.visible = shown
	for hostile: Unit in _marks.keys():
		var label: Label3D = _marks[hostile]
		# Looked there and he's gone, or too long ago to matter.
		if _time - float(label.get_meta(&"since")) > LAST_SEEN_TIME or _point_in_sight(space, label.global_position):
			_unmark(hostile)


func _is_looking(unit: Unit) -> bool:
	return not unit.is_dead and not unit.dormant and unit.is_inside_tree()


## What one operator sees, in texture pixels: the cone he faces, and close by
## all round.
func _view_polygon(space: PhysicsDirectSpaceState3D, unit: Unit) -> PackedVector2Array:
	var eye := unit.eye_position()
	var facing := _flat_facing(unit)
	var half := deg_to_rad(unit.perception.fov_degrees * 0.5)
	var polygon := PackedVector2Array([_to_texture(eye)])
	var query := PhysicsRayQueryParameters3D.create(eye, eye, SIGHT_MASK)
	for i in CONE_RAYS + BACK_RAYS + 2:
		var in_cone := i <= CONE_RAYS
		var angle := lerpf(-half, half, float(i) / CONE_RAYS) if in_cone \
			else lerpf(half, TAU - half, float(i - CONE_RAYS - 1) / BACK_RAYS)
		var reach := unit.perception.view_distance if in_cone else unit.perception.awareness_radius
		var direction := facing.rotated(Vector3.UP, angle)
		query.to = eye + direction * reach
		var hit := space.intersect_ray(query)
		var distance := reach if hit.is_empty() else eye.distance_to(hit.position) + WALL_BLEED
		polygon.append(_to_texture(eye + direction * distance))
	return polygon


func _in_sight(space: PhysicsDirectSpaceState3D, hostile: Unit) -> bool:
	return _point_in_sight(space, hostile.global_position + Vector3.UP * 0.4 if hostile.is_dead else hostile.eye_position())


## The same rule operators notice people by (Perception.can_see).
func _point_in_sight(space: PhysicsDirectSpaceState3D, target: Vector3) -> bool:
	for unit in operators:
		if not _is_looking(unit):
			continue
		var eye := unit.eye_position()
		var to := Vector3(target.x - eye.x, 0.0, target.z - eye.z)
		if to.length() > unit.perception.view_distance:
			continue
		if to.length() > unit.perception.awareness_radius \
				and _flat_facing(unit).angle_to(to) > deg_to_rad(unit.perception.fov_degrees * 0.5):
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, target, SIGHT_MASK)).is_empty():
			return true
	return false


static func _flat_facing(unit: Unit) -> Vector3:
	var facing := unit.facing()
	facing.y = 0.0
	return facing.normalized()


## A red "?" where someone was last in view.
func _mark(hostile: Unit) -> void:
	_unmark(hostile)
	var label := Label3D.new()
	label.text = "?"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 96
	label.outline_size = 20
	label.pixel_size = 0.006
	label.modulate = Color(1.0, 0.4, 0.3)
	label.set_meta(&"since", _time)
	add_child(label)
	label.global_position = hostile.global_position + Vector3.UP * 1.2
	_marks[hostile] = label


func _unmark(hostile: Unit) -> void:
	if _marks.has(hostile):
		(_marks[hostile] as Label3D).queue_free()
		_marks.erase(hostile)


func _room_rect(room: Room) -> Rect2:
	var box := room.get_aabb()
	return Rect2(_to_texture(box.position), Vector2(box.size.x, box.size.z) * PIXELS_PER_METER)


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
