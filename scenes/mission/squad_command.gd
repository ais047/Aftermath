class_name SquadCommand
extends Node3D
## The player's orders. Works while paused. The player only says where to
## go: each unit's AI decides how to move, where to aim and when to shoot.
##
## Selecting:
## - Left-click an operator to select it, or its whole fire team if it has
##   one (Alt-click for just that operator). Shift adds or removes.
## - 1–0 select an operator by number; press it twice for its team.
## - Tab selects everyone. Left-click empty ground to deselect.
## - G groups the selection into a fire team; U takes it out of its team.
##
## Ordering:
## - Right-click inside a room: clear it. The team goes to the room, stacks,
##   breaches and enters (CqbCoordinator), and holds inside once it's clear.
##   The room under the cursor is outlined while you aim.
## - Right-click a hallway or outside, or Ctrl+right-click anywhere: move there.
## - Shift+right-click queues a waypoint. Backspace removes the last one.
##
## A whole team selected gets one team order (the leader leads, the rest
## follow in file). Selected units outside a team, or only part of a team,
## are ordered one by one.

signal selection_changed
signal order_issued(queued: bool)
## Esc pressed: the mission decides whether that aborts.
signal abort_requested

const GROUND_MASK := 1
## How close (m) a click must land to an operator to select it.
const PICK_RADIUS := 1.0
## Spacing when several groups are sent to one point.
const FORMATION_SPACING := 1.2
const PATH_HEIGHT := 0.08
const SELECTED_COLOR := Color(0.4, 1.0, 0.5)
const UNSELECTED_COLOR := Color(0.4, 0.65, 1.0, 0.6)
const ROOM_COLOR := Color(1.0, 0.82, 0.4)
## Two presses of a number key within this many ms select the team.
const DOUBLE_TAP_MS := 400

## Space toggles the game clock (off once the mission is over).
var toggle_pause_enabled := true

var operators: Array[Unit] = []
var selected: Array[Unit] = []
var squad: SquadCoordinator

var _paths: MeshInstance3D
var _mesh := ImmediateMesh.new()
var _hover: MeshInstance3D
var _hover_mesh := ImmediateMesh.new()
var _hover_label: Label3D
var _hover_room: Room
var _clearance: ClearanceMap
var _last_number := -1
var _last_number_time := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paths = MeshInstance3D.new()
	_paths.mesh = _mesh
	_paths.material_override = material
	_paths.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_paths)
	_hover = MeshInstance3D.new()
	_hover.mesh = _hover_mesh
	_hover.material_override = material
	_hover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_hover)
	_hover_label = Label3D.new()
	_hover_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hover_label.no_depth_test = true
	_hover_label.font_size = 56
	_hover_label.outline_size = 14
	_hover_label.pixel_size = 0.006
	_hover_label.modulate = ROOM_COLOR
	_hover_label.hide()
	add_child(_hover_label)


func setup(p_operators: Array[Unit], p_squad: SquadCoordinator = null) -> void:
	operators = p_operators
	squad = p_squad
	for unit in operators:
		unit.died.connect(func(_u: Unit, _k: Unit) -> void: _deselect(unit))
	_clearance = get_tree().get_first_node_in_group(&"clearance_map") as ClearanceMap


func select(units: Array[Unit], additive := false) -> void:
	if not additive:
		for unit in selected:
			unit.set_selected(false)
		selected.clear()
	for unit in units:
		if not unit.is_dead and unit not in selected:
			selected.append(unit)
			unit.set_selected(true)
	selection_changed.emit()


func alive_operators() -> Array[Unit]:
	var result: Array[Unit] = []
	for unit in operators:
		if not unit.is_dead:
			result.append(unit)
	return result


func _unhandled_input(event: InputEvent) -> void:
	# The clock and abort live here because this node runs while paused
	# (the mission root doesn't, so it could pause but never resume).
	if event.is_action_pressed("pause") and toggle_pause_enabled:
		get_tree().paused = not get_tree().paused
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		abort_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_click_select(event.position, event.shift_pressed, event.alt_pressed)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_click_order(event.position, event.shift_pressed, event.ctrl_pressed)
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("select_all"):
		select(alive_operators())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cancel_orders"):
		# Undo one waypoint at a time, newest first.
		for unit in selected:
			unit.remove_last_order()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("group_units"):
		if squad and not selected.is_empty():
			squad.make_team(selected.duplicate())
			selection_changed.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ungroup_units"):
		if squad:
			squad.ungroup(selected)
			selection_changed.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo \
			and event.keycode >= KEY_0 and event.keycode <= KEY_9:
		# 1–9 are operators 1–9, 0 is the tenth.
		var index: int = (event.keycode - KEY_1) if event.keycode != KEY_0 else 9
		if index < operators.size() and not operators[index].is_dead:
			_number_pressed(index, event.shift_pressed)
			get_viewport().set_input_as_handled()


func _number_pressed(index: int, additive: bool) -> void:
	var unit := operators[index]
	var now := Time.get_ticks_msec()
	var double := index == _last_number and now - _last_number_time < DOUBLE_TAP_MS
	_last_number = index
	_last_number_time = now
	if double and unit.fire_team:
		select(unit.fire_team.alive_members(), additive)
	else:
		select([unit] as Array[Unit], additive)


func _process(_delta: float) -> void:
	_draw_paths()
	_update_hover()


func _click_select(screen_position: Vector2, additive: bool, single: bool) -> void:
	var hit := _ground_point(screen_position)
	if hit == Vector3.INF:
		return
	var nearest: Unit = null
	var nearest_distance := PICK_RADIUS
	for unit in alive_operators():
		var distance := Vector2(unit.global_position.x - hit.x, unit.global_position.z - hit.z).length()
		if distance < nearest_distance:
			nearest = unit
			nearest_distance = distance
	if nearest:
		var group: Array[Unit] = [nearest]
		if nearest.fire_team and not single:
			group = nearest.fire_team.alive_members()
		if additive and nearest in selected:
			for unit in group:
				_deselect(unit)
		else:
			select(group, additive)
	elif not additive:
		select([] as Array[Unit])


func _click_order(screen_position: Vector2, queued: bool, exact: bool) -> void:
	if selected.is_empty():
		return
	var hit := _ground_point(screen_position)
	if hit == Vector3.INF:
		return
	var room: Room = null if exact else _clearable_room_at(hit)
	var destination := hit if room == null else room.center()
	# Whole teams get team orders; everyone else is ordered alone.
	var groups: Array = []
	var handled := {}
	for unit in selected:
		if handled.has(unit):
			continue
		var team := unit.fire_team
		if team and team.alive_members().all(func(m: Unit) -> bool: return m in selected):
			groups.append(team)
			for member in team.members:
				handled[member] = true
		else:
			groups.append(unit)
			handled[unit] = true
	var map := get_world_3d().navigation_map
	for i in groups.size():
		var point := destination
		if groups.size() > 1:
			var angle := TAU * i / groups.size()
			point += Vector3(cos(angle), 0.0, sin(angle)) * FORMATION_SPACING
		point = NavigationServer3D.map_get_closest_point(map, point)
		point.y = 0.0
		if groups[i] is FireTeam:
			(groups[i] as FireTeam).order(point, Vector3.ZERO, queued, room)
		else:
			var unit: Unit = groups[i]
			if unit.fire_team and unit.fire_team.leader() == unit:
				unit.fire_team.halt()
			unit.give_order(point, Vector3.ZERO, queued)
			unit.order_room = room
	order_issued.emit(queued)


## The room (not a hallway) at a point, or null.
func _clearable_room_at(point: Vector3) -> Room:
	var room := Room.find_at(get_tree().get_nodes_in_group(&"rooms"), point)
	return room if room and not room.hallway else null


func _deselect(unit: Unit) -> void:
	if unit in selected:
		selected.erase(unit)
		unit.set_selected(false)
		selection_changed.emit()


## Where a screen position hits the level, or Vector3.INF.
func _ground_point(screen_position: Vector2) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3.INF
	var from := camera.project_ray_origin(screen_position)
	var to := from + camera.project_ray_normal(screen_position) * 500.0
	var query := PhysicsRayQueryParameters3D.create(from, to, GROUND_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else Vector3.INF


## Outlines the room a right-click would clear, with its name and how much
## of it has been seen.
func _update_hover() -> void:
	var room: Room = null
	if not selected.is_empty() and not Input.is_key_pressed(KEY_CTRL):
		var hit := _ground_point(get_viewport().get_mouse_position())
		if hit != Vector3.INF:
			room = _clearable_room_at(hit)
	if room == _hover_room and (room == null or _clearance == null):
		return
	_hover_room = room
	_hover_mesh.clear_surfaces()
	if room == null:
		_hover_label.hide()
		return
	var box := room.get_aabb().grow(-0.15)
	var corners := [
		Vector3(box.position.x, 0.0, box.position.z), Vector3(box.end.x, 0.0, box.position.z),
		Vector3(box.end.x, 0.0, box.end.z), Vector3(box.position.x, 0.0, box.end.z),
	]
	_hover_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in 4:
		for lift: float in [0.0, 0.03]:
			var a: Vector3 = corners[i] + Vector3.UP * lift
			var b: Vector3 = corners[(i + 1) % 4] + Vector3.UP * lift
			_line_to(_hover_mesh, a, b, ROOM_COLOR)
	_hover_mesh.surface_end()
	var seen := roundi(_clearance.room_progress(room) * 100.0) if _clearance else 0
	_hover_label.text = "Clear: %s  (%d%% seen)" % [room.display_name, seen]
	_hover_label.global_position = Vector3(room.center().x, 1.2, room.center().z)
	_hover_label.show()


## Draws each operator's planned route: the live path to the current order,
## then straight legs between queued waypoints, with a cross at each.
func _draw_paths() -> void:
	_mesh.clear_surfaces()
	var any := false
	for unit in alive_operators():
		if not unit.has_order:
			continue
		if not any:
			_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
			any = true
		var color := SELECTED_COLOR if unit in selected else UNSELECTED_COLOR
		var points: Array[Vector3] = [unit.global_position]
		var path := unit.nav_agent.get_current_navigation_path()
		var path_index := unit.nav_agent.get_current_navigation_path_index()
		if not path.is_empty() and unit.nav_agent.target_position.distance_to(unit.order_position) < 0.1:
			for j in range(path_index, path.size()):
				points.append(path[j])
		else:
			points.append(unit.order_position)
		for j in range(1, unit.orders.size()):
			points.append(unit.orders[j])
		for j in range(points.size() - 1):
			_line(points[j], points[j + 1], color)
		if not unit.following:
			for waypoint in unit.orders:
				_cross(waypoint, color)
	if any:
		_mesh.surface_end()


func _line(a: Vector3, b: Vector3, color: Color) -> void:
	_line_to(_mesh, Vector3(a.x, 0.0, a.z), Vector3(b.x, 0.0, b.z), color)


func _line_to(mesh: ImmediateMesh, a: Vector3, b: Vector3, color: Color) -> void:
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(a + Vector3.UP * PATH_HEIGHT)
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(b + Vector3.UP * PATH_HEIGHT)


func _cross(at: Vector3, color: Color) -> void:
	var s := 0.25
	_line(at + Vector3(-s, 0, -s), at + Vector3(s, 0, s), color)
	_line(at + Vector3(-s, 0, s), at + Vector3(s, 0, -s), color)
