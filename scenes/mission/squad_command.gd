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
## - Drag a box to select everyone in it.
## - G groups the selection into a fire team; U takes it out of its team.
##
## Ordering:
## - Right-click a door or opening: go in through that one, the way the switches
##   at the bottom of the screen say (ApproachSwitch): quiet or loud (X),
##   methodical or rush (C).
## - right-click a teammate: stack up on them (join their team, in file behind
##   them). Anyone else who lights up: go to them.
## - Right-click inside a room: clear it. The team goes to the room, stacks,
##   breaches and enters (CqbCoordinator), sweeps it, and holds inside once
##   it's clear. The room under the cursor is outlined while you aim.
## - Right-click a hallway: go there and clear the stretch around the click
##   (a ring shows how far), then hold facing the likeliest danger.
## - Right-click outside, or Ctrl+right-click anywhere: just move there.
## - Right-click twice: go to that exact spot rather than clear the room, at the
##   pace the switch says.
## - Hold the right button and drag: go to that exact spot and face that way.
## - Shift+right-click queues a waypoint. Backspace removes the last one.
## - H drops their orders and holds where they are; V forms the team up.
##
## What a right-click would do under the cursor is in `hint` (OrderTag shows it).
##
## A whole team selected gets one team order (the leader leads, the rest
## follow in file). Selected units outside a team, or only part of a team,
## are ordered one by one.

signal selection_changed
signal manner_changed
signal order_issued(queued: bool)
## Esc pressed: the mission decides whether that aborts.
signal abort_requested

## People who aren't operators but can be walked up to (right-click). Their
## name is in the PERSON_NAME meta.
const PEOPLE := &"approachable"
const PERSON_NAME := &"person_name"
## How tall someone is to the cursor, and how near to go to them (m).
const PERSON_HEIGHT := 1.9
const PERSON_DISTANCE := 1.4
const PERSON_COLOR := Color(0.45, 1.0, 0.6)

## How the player wants doors and rooms done: QUIET or BREACH (loud). Set by the
## ApproachSwitch or X, and stays until changed.
var manner := Posture.Approach.BREACH
## METHODICAL (false): stack on doors, search rooms properly. RUSH (true): run
## there, straight in, a fast look. Set by the ApproachSwitch or C.
var hurry := false

const GROUND_MASK := 1
## How close (m) a click must land to an operator to select it.
const PICK_RADIUS := 1.0
## Spacing when several groups are sent to one point.
const FORMATION_SPACING := 1.2
const PATH_HEIGHT := 0.08
const SELECTED_COLOR := Color(0.4, 1.0, 0.5)
const UNSELECTED_COLOR := Color(0.4, 0.65, 1.0, 0.6)
const ROOM_COLOR := Color(1.0, 0.82, 0.4)
## Two right-clicks within this many ms are a double-click.
const DOUBLE_TAP_MS := 400
## Two right-clicks this close together (pixels) are a double-click.
const DOUBLE_CLICK_PIXELS := 24.0
const DOOR_COLOR := Color(0.45, 0.9, 1.0)
const MOVE_COLOR := Color(0.75, 1.0, 0.8)
## A drag this long (pixels) is a drag, not a shaky click. One that sets a
## facing is also at least this long on the ground (m).
const DRAG_PIXELS := 18.0
const FACE_DRAG := 0.7
## The ring that shows where an order landed: how long (s), and how wide (m).
const PING_TIME := 0.45
const PING_RADIUS := 0.75
## A click this far (m) either side of an open doorway still means the doorway.
const DOORWAY_DEPTH := 0.5
## Where a team sent to a door heads for: beside it, out of the opening.
const DOOR_BESIDE := 1.2
const DOOR_SHORT := 0.9
## How far past a door to go when there's no room behind it (outside).
const DOOR_PAST := 1.5
## Clear of the walls when a team walks round the building.
const CORNER_MARGIN := 1.5
## Bends closer together than this (m) are one waypoint.
const BEND_SPACING := 0.6

## Space toggles the game clock (off once the mission is over).
var toggle_pause_enabled := true

var operators: Array[Unit] = []
var selected: Array[Unit] = []
var squad: SquadCoordinator
## Rooms and doors nobody has seen yet aren't pointed out. Null in autoplay.
var fog: FogOfWar

var _paths: MeshInstance3D
var _mesh := ImmediateMesh.new()
var _hover: MeshInstance3D
var _hover_mesh := ImmediateMesh.new()
## What a right-click does under the cursor, and its colour. "" for nothing.
var hint := ""
var hint_color := Color.WHITE
var _hover_room: Room
var _hover_door: Doorway
var _cqb: CqbCoordinator
var _last_order_time := -10000
var _last_order_at := Vector2.INF
var _last_person: Node3D
var _hover_person: Node3D
var _clearance: ClearanceMap
## Where each mouse button went down on the map (INF: it isn't down), and the box
## being dragged.
var _left_from := Vector2.INF
var _right_from := Vector2.INF
var _box: Panel
## Where the right button went down on the ground, and the way being dragged.
var _face_from := Vector3.INF
var _face_toward := Vector3.ZERO
var _pings: Array[Dictionary] = []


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
	_box = Panel.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(SELECTED_COLOR, 0.1)
	style.border_color = Color(SELECTED_COLOR, 0.8)
	style.set_border_width_all(2)
	_box.add_theme_stylebox_override(&"panel", style)
	_box.hide()
	add_child(_box)


func setup(p_operators: Array[Unit], p_squad: SquadCoordinator = null) -> void:
	operators = p_operators
	squad = p_squad
	for unit in operators:
		unit.died.connect(func(_u: Unit, _k: Unit) -> void: _deselect(unit))
	_clearance = ClearanceMap.of(self)
	_cqb = CqbCoordinator.of(self)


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


## The player picks teams, never one man: these and everyone in their teams.
func select_teams(units: Array[Unit], additive := false) -> void:
	select(teams_of(units), additive)


func teams_of(units: Array[Unit]) -> Array[Unit]:
	var result: Array[Unit] = []
	for unit in units:
		var group: Array[Unit] = unit.fire_team.alive_members() if unit.fire_team else [unit] as Array[Unit]
		for member in group:
			if member not in result:
				result.append(member)
	return result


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
		# Marked first: aborting takes this node out of the tree.
		get_viewport().set_input_as_handled()
		abort_requested.emit()
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_left_from = event.position
			else:
				_end_left(event.position, event.shift_pressed)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				# At once, not on release: a drag changes it afterwards.
				_click_order(event.position, event.shift_pressed, event.ctrl_pressed)
				_right_from = event.position if not event.shift_pressed and not selected.is_empty() else Vector2.INF
				_face_from = _ground_point(event.position) if _right_from != Vector2.INF else Vector3.INF
				_face_toward = Vector3.ZERO
			else:
				_end_right()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and (_left_from != Vector2.INF or _right_from != Vector2.INF):
		_drag(event.position)
	elif event.is_action_pressed("select_all"):
		select_everyone()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cancel_orders"):
		undo()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hold_here"):
		hold()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("form_up"):
		form_up()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("group_units"):
		make_team()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ungroup_units"):
		split()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("switch_manner"):
		set_manner(Posture.Approach.BREACH if manner == Posture.Approach.QUIET else Posture.Approach.QUIET)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("switch_pace"):
		set_hurry(not hurry)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo \
			and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		# 1 is Alpha, 2 Bravo, and so on.
		var index: int = event.keycode - KEY_1
		var teams := live_teams()
		if index < teams.size():
			select(teams[index].alive_members(), event.shift_pressed)
			get_viewport().set_input_as_handled()
		elif teams.is_empty() and index < alive_operators().size():
			# No teams (the prologue's one man): by squad number instead.
			select_teams([alive_operators()[index]] as Array[Unit], event.shift_pressed)
			get_viewport().set_input_as_handled()


# --- Orders that aren't a click on the map (OrderBar has a button for each) ---------

func select_everyone() -> void:
	select(alive_operators())


## Drops what they were doing. They stay put and cover what they can see.
func hold() -> void:
	for group: Variant in _order_groups():
		if group is FireTeam:
			(group as FireTeam).halt()
	for unit in selected:
		if unit.fire_team and unit.fire_team.leader() == unit:
			unit.fire_team.halt()
		unit.clear_orders()
		unit.following = false
		unit.order_room = null
		unit.order_area = Vector3.INF
		unit.order_door = null
		unit.cqb_task = {}
		unit.approach = Posture.Approach.AUTO
		unit.stop()


func form_up() -> void:
	var done := {}
	for unit in selected:
		if unit.fire_team and not done.has(unit.fire_team):
			done[unit.fire_team] = true
			unit.fire_team.form_up()


## One waypoint at a time, newest first.
func undo() -> void:
	for unit in selected:
		unit.remove_last_order()


func make_team() -> void:
	if squad and not selected.is_empty():
		squad.make_team(selected.duplicate())
		selection_changed.emit()


## Each selected team splits in two, alternate men going to the new one, so both
## halves keep a man from the front.
func split() -> void:
	if squad == null:
		return
	var teams: Array[FireTeam] = []
	for unit in selected:
		if unit.fire_team and unit.fire_team not in teams and unit.fire_team.alive_members().size() > 1:
			teams.append(unit.fire_team)
	for team in teams:
		var half: Array[Unit] = []
		var alive := team.alive_members()
		for i in alive.size():
			if i % 2 == 1:
				half.append(alive[i])
		squad.make_team(half)
	selection_changed.emit()


## Whether one of these orders would do anything now.
func can(order: StringName) -> bool:
	match order:
		&"select_everyone":
			return selected.size() < alive_operators().size()
		&"hold":
			return selected.any(func(unit: Unit) -> bool: return unit.has_order or not unit.cqb_task.is_empty())
		&"undo":
			return selected.any(func(unit: Unit) -> bool: return unit.has_order)
		&"form_up":
			return selected.any(func(unit: Unit) -> bool: return unit.fire_team != null and unit.fire_team.alive_members().size() > 1)
		&"split":
			return squad != null and selected.any(func(unit: Unit) -> bool: return unit.fire_team != null and unit.fire_team.alive_members().size() > 1)
		&"make_team":
			# Two teams or more to merge.
			return squad != null and selected.any(func(unit: Unit) -> bool: return unit.fire_team != selected[0].fire_team)
	return true


# --- Dragging ----------------------------------------------------------------------

func _drag(at: Vector2) -> void:
	if _left_from != Vector2.INF:
		_box.visible = _left_from.distance_to(at) > DRAG_PIXELS
		_box.position = _left_from.min(at)
		_box.size = (at - _left_from).abs()
	if _right_from != Vector2.INF and _face_from != Vector3.INF:
		var camera := get_viewport().get_camera_3d()
		var toward: Variant = Plane(Vector3.UP, _face_from).intersects_ray(camera.project_ray_origin(at), camera.project_ray_normal(at))
		var way: Vector3 = toward - _face_from if toward != null else Vector3.ZERO
		_face_toward = way if _right_from.distance_to(at) > DRAG_PIXELS and way.length() > FACE_DRAG else Vector3.ZERO


## The left button came up: a box if it was dragged, else a click.
func _end_left(at: Vector2, additive: bool) -> void:
	var from := _left_from
	_left_from = Vector2.INF
	_box.hide()
	if from == Vector2.INF:
		return
	if from.distance_to(at) <= DRAG_PIXELS:
		_click_select(at, additive)
		return
	var box := Rect2(from, Vector2.ZERO).expand(at)
	var camera := get_viewport().get_camera_3d()
	var boxed: Array[Unit] = []
	boxed.assign(alive_operators().filter(func(unit: Unit) -> bool:
		return box.intersects(SpeechLayer.figure_rect(unit, camera, PERSON_HEIGHT))))
	select_teams(boxed, additive)


## The right button came up after a drag: that spot, facing that way, instead of
## what the click alone would have meant.
func _end_right() -> void:
	var point := _face_from
	var toward := _face_toward
	_right_from = Vector2.INF
	_face_from = Vector3.INF
	_face_toward = Vector3.ZERO
	if toward == Vector3.ZERO or selected.is_empty():
		return
	order_facing(point, toward)


## Sends the selection to this exact spot, to face `toward` when they get there.
func order_facing(point: Vector3, toward: Vector3) -> void:
	var map := get_world_3d().navigation_map
	var side := Flat.of(toward).normalized().cross(Vector3.UP)
	var groups := _order_groups()
	for i in groups.size():
		# Side by side, so nobody stands in front of anybody's gun.
		var spot := NavigationServer3D.map_get_closest_point(map, point + side * (i - (groups.size() - 1) * 0.5) * FORMATION_SPACING)
		if groups[i] is FireTeam:
			(groups[i] as FireTeam).nearest_first(spot)
		_give(groups[i], [Vector3(spot.x, 0.0, spot.z)] as Array[Vector3], false, null, Vector3.INF, null, _approach_for(hurry), toward)
	_ping(point, MOVE_COLOR)
	order_issued.emit(false)


## The teams with someone still standing, Alpha first.
func live_teams() -> Array[FireTeam]:
	var result: Array[FireTeam] = []
	if squad:
		for team in squad.teams:
			if not team.alive_members().is_empty():
				result.append(team)
	return result


func _process(delta: float) -> void:
	_draw_paths(delta)
	_update_hover()


func _click_select(screen_position: Vector2, additive: bool) -> void:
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
		var group := teams_of([nearest] as Array[Unit])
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
	var now := Time.get_ticks_msec()
	var twice := not queued and now - _last_order_time < DOUBLE_TAP_MS \
		and screen_position.distance_to(_last_order_at) < DOUBLE_CLICK_PIXELS
	_last_order_time = now
	_last_order_at = screen_position
	var approach := _approach_for(hurry)
	var person: Node3D = null if exact else _person_at(screen_position)
	if twice and _last_person:
		# The second click of two on someone: they're already on their way.
		return
	_last_person = person
	if person:
		_ping(person.global_position, PERSON_COLOR)
		_go_to_person(person, queued, approach)
		return
	var hit := _ground_point(screen_position)
	var doorway: Doorway = null if exact else _doorway_at(screen_position, hit)
	if doorway:
		_ping(doorway.global_position, DOOR_COLOR)
		order_through(doorway, queued, approach)
		return
	if hit == Vector3.INF:
		return
	order_at(hit, queued, exact or twice, approach)


## What a right-click on the floor at `hit` orders the selection to do: clear
## the room there (the stretch round it in a hallway), or just go there when
## `exact` or outside. Also for scripts (the tutorial sends the player
## character with it).
func order_at(hit: Vector3, queued := false, exact := false, how := -1) -> void:
	if selected.is_empty():
		return
	var approach: Posture.Approach = _approach_for(hurry) if how < 0 else how as Posture.Approach
	var room: Room = null if exact else _room_at(hit)
	_ping(hit, ROOM_COLOR if room else MOVE_COLOR)
	var area := hit if room and room.hallway else Vector3.INF
	var destination := hit if room == null or room.hallway else room.floor_point(get_world_3d().navigation_map)
	var groups := _order_groups()
	var map := get_world_3d().navigation_map
	for i in groups.size():
		var point := destination
		if groups.size() > 1:
			var angle := TAU * i / groups.size()
			point += Vector3(cos(angle), 0.0, sin(angle)) * FORMATION_SPACING
		point = NavigationServer3D.map_get_closest_point(map, point)
		point.y = 0.0
		if groups[i] is FireTeam and not queued:
			(groups[i] as FireTeam).nearest_first(point)
		_give(groups[i], [point] as Array[Vector3], queued, room, area, null, approach)
	order_issued.emit(queued)


## Stacks the selection up on a teammate: they file in behind them and move as
## their team from then on. Anyone else is walked up to.
func _go_to_person(person: Node3D, queued: bool, approach: Posture.Approach) -> void:
	if person is Unit:
		if squad:
			select(squad.stack_on(selected.duplicate(), person as Unit).alive_members())
			order_issued.emit(false)
		return
	var map := get_world_3d().navigation_map
	var groups := _order_groups()
	for i in groups.size():
		var lead: Unit = (groups[i] as FireTeam).leader() if groups[i] is FireTeam else groups[i]
		var toward := lead.global_position - person.global_position
		toward.y = 0.0
		toward = toward.normalized().rotated(Vector3.UP, i * 0.9)
		var point := NavigationServer3D.map_get_closest_point(map, person.global_position + toward * PERSON_DISTANCE)
		_give(groups[i], [Vector3(point.x, 0.0, point.z)] as Array[Vector3], queued, null, Vector3.INF, null, approach)
	order_issued.emit(queued)


## Whoever the cursor is on and the selection could go to: an operator outside
## it, or one of PEOPLE.
func _person_at(screen_position: Vector2) -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null or selected.is_empty():
		return null
	var people: Array = []
	people.append_array(alive_operators().filter(func(unit: Unit) -> bool: return unit not in selected))
	people.append_array(get_tree().get_nodes_in_group(PEOPLE))
	var best: Node3D = null
	var nearest := INF
	for person: Node3D in people:
		var rect := SpeechLayer.figure_rect(person, camera, PERSON_HEIGHT).grow(6.0)
		var distance := rect.get_center().distance_to(screen_position)
		if person.is_visible_in_tree() and rect.has_point(screen_position) and distance < nearest:
			best = person
			nearest = distance
	return best


## What right-clicking this person does.
func person_hint(person: Node3D) -> String:
	if person is Unit:
		return "Stack up on %s" % (person as Unit).data.callsign
	return "Go to %s" % person.get_meta(PERSON_NAME, "them")


func _hover_on(person: Node3D) -> void:
	if person == _hover_person:
		return
	if is_instance_valid(_hover_person):
		_light(_hover_person, Color.TRANSPARENT)
	_hover_person = person
	if person == null:
		return
	_light(person, PERSON_COLOR)
	_hover_door = null
	_hover_room = null
	_hover_mesh.clear_surfaces()


func _light(person: Node3D, color: Color) -> void:
	var model: UnitModel = person as UnitModel
	if model == null:
		for found in person.find_children("*", "UnitModel", true, false):
			model = found
	if model:
		model.highlight(color)


## Sends the selection in through a doorway (_way_in says which way), round
## the building if need be (_way_around). Each group stacks beside it (CqbCoordinator takes over from there),
## or runs straight through on a rush.
func order_through(doorway: Doorway, queued := false, approach := Posture.Approach.AUTO) -> void:
	var map := get_world_3d().navigation_map
	for group: Variant in _order_groups():
		if group is FireTeam and not queued:
			(group as FireTeam).nearest_first(doorway.global_position)
		var lead: Unit = (group as FireTeam).leader() if group is FireTeam else group
		var from: Vector3 = lead.orders.back() if queued and lead.has_order else lead.global_position
		var into := _way_in(doorway, from)
		var room := _room_past(doorway, into)
		var past := doorway.global_position + into * DOOR_PAST
		# Somewhere already clear (or outside): just go through.
		var clearing := _needs_clearing(room)
		var area := Vector3.INF
		if clearing and room.hallway:
			area = past
		elif clearing:
			past = room.floor_point(map)
		var running := not clearing or _runs_in(approach)
		var near := doorway.global_position - into * DOOR_SHORT
		if not running:
			var along := doorway.tangent()
			if (from - doorway.global_position).dot(along) < 0.0:
				along = -along
			var beside := near + along * DOOR_BESIDE
			if NavigationServer3D.map_get_closest_point(map, beside).distance_to(beside) < 0.4:
				near = beside
		var points := _way_around(from, near)
		for point: Vector3 in [near, past]:
			point = NavigationServer3D.map_get_closest_point(map, point)
			points.append(Vector3(point.x, 0.0, point.z))
		# A queued door needs no marker: the path crosses it when they get there.
		var pending := doorway if not running and not (queued and lead.has_order) else null
		_give(group, points, queued, room if clearing else null, area, pending, approach)
	order_issued.emit(queued)


## No stacking: a rush, or lives at stake and the player hasn't said how.
func _runs_in(approach: Posture.Approach) -> bool:
	return Posture.is_rush(approach) or (approach == Posture.Approach.AUTO and _cqb != null \
		and not Posture.settings(_cqb.posture).stack)


## Both switches as one approach.
func _approach_for(rush: bool) -> Posture.Approach:
	if rush:
		return Posture.Approach.QUIET_RUSH if manner == Posture.Approach.QUIET else Posture.Approach.RUSH
	return manner


## Quiet or loud, from now on and for what the selection is already doing.
## Everyone in the squad is trained and seasoned enough to go in quiet.
func can_go_quiet() -> bool:
	return CqbCoordinator.can_go_quiet(operators)


func set_manner(value: Posture.Approach) -> void:
	# A green squad can't go in quiet (Unit.can_go_quiet): it stays loud.
	if value == Posture.Approach.QUIET and not can_go_quiet():
		value = Posture.Approach.BREACH
	manner = value
	for unit in _busy_selected():
		# Someone sent off at a run keeps running.
		_cqb.change_approach(unit, _approach_for(unit.rushing))
	manner_changed.emit()


## Methodical or rush, from now on and for what the selection is already doing.
func set_hurry(value: bool) -> void:
	hurry = value
	for unit in _busy_selected():
		_cqb.change_approach(unit, _approach_for(hurry))
	manner_changed.emit()


func _busy_selected() -> Array[Unit]:
	return selected.filter(func(unit: Unit) -> bool:
		return _cqb != null and not unit.is_dead and (unit.has_order or not unit.cqb_task.is_empty()))


## Gives one group (a FireTeam or a Unit) its order along these points.
func _give(group: Variant, points: Array[Vector3], queued: bool, room: Room, area: Vector3, doorway: Doorway,
		approach: Posture.Approach, facing := Vector3.ZERO) -> void:
	var lead: Unit
	if group is FireTeam:
		var team := group as FireTeam
		lead = team.leader()
		team.order(points[0], facing, queued, room, area, approach)
		for i in range(1, points.size()):
			team.order(points[i], Vector3.ZERO, true, room, area, approach)
	else:
		lead = group
		var fresh := not queued or not lead.has_order
		if lead.fire_team and lead.fire_team.leader() == lead:
			lead.fire_team.halt()
		for i in points.size():
			lead.give_order(points[i], facing, queued or i > 0)
		lead.order_room = room
		lead.order_area = area
		if fresh:
			lead.approach = approach
	lead.order_door = doorway
	if lead:
		ReplayRecorder.note("You: %s %s" % [(group as FireTeam).name if group is FireTeam else lead.data.callsign,
			("to clear " + (room.display_name if room.display_name else room.name)) if room else "moved"], lead)


## The selection as orders see it: whole teams get team orders; everyone
## else is ordered alone.
func _order_groups() -> Array:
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
	return groups


## Which way through a doorway an order means. Doors work from both sides: from
## inside the building, it's on from the side we get to first. From outside, it's
## into the side that still needs clearing, even if the short way there is
## through the building. If that doesn't settle it, the shorter walk does.
func _way_in(doorway: Doorway, from: Vector3) -> Vector3:
	var best := doorway.normal()
	var here := _room_at(from)
	if here or doorway.room_positive and doorway.room_negative:
		var reached: Array[Vector3] = []
		for into: Vector3 in [best, -best]:
			if not _goes_through(doorway, _path(from, doorway.global_position - into * DOOR_SHORT)):
				reached.append(into)
		if reached.size() == 1:
			return reached[0]
	var positive := _needs_clearing(doorway.room_positive) and doorway.room_positive != here
	var negative := _needs_clearing(doorway.room_negative) and doorway.room_negative != here
	if positive != negative:
		return best if positive else -best
	var shortest := INF
	for side: float in [1.0, -1.0]:
		var into := doorway.normal() * side
		var length := _path_length(_path(from, doorway.global_position - into * DOOR_SHORT))
		if length < shortest:
			shortest = length
			best = into
	return best


func _goes_through(doorway: Doorway, path: PackedVector3Array) -> bool:
	for i in range(1, path.size()):
		if doorway.crossing_side(path[i - 1], path[i]) != 0.0:
			return true
	return false


func _needs_clearing(room: Room) -> bool:
	return room != null and (_clearance == null or not _clearance.is_clear(room))


func _path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)


## INF when there's no path.
func _path_length(path: PackedVector3Array) -> float:
	return INF if path.is_empty() else Flat.path_length(path)


## Waypoints that get a team to a door it was sent to without walking through
## rooms nobody has cleared: round the corners of the building if need be.
## Every bend is a waypoint: going round is often nearly as short as cutting
## through, and the path must not flip halfway. Empty if the straight path is
## fine, there's no way round, or they're inside already: then they work their
## way through, they don't go out and round.
func _way_around(from: Vector3, to: Vector3) -> Array[Vector3]:
	var none: Array[Vector3] = []
	if _room_at(from) or not _enters_unchecked(_path(from, to)):
		return none
	var rooms := get_tree().get_nodes_in_group(&"rooms")
	if rooms.is_empty():
		return none
	var footprint: AABB = (rooms[0] as Room).get_aabb()
	for room: Room in rooms:
		footprint = footprint.merge(room.get_aabb())
	footprint = footprint.grow(CORNER_MARGIN)
	var map := get_world_3d().navigation_map
	# The start, the corners of the building, the door: shortest safe walk.
	var nodes: Array[Vector3] = [from]
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var wanted := Vector3(footprint.position.x + footprint.size.x * corner.x, 0.0,
			footprint.position.z + footprint.size.z * corner.y)
		var point := NavigationServer3D.map_get_closest_point(map, wanted)
		nodes.append(Vector3(point.x, 0.0, point.z))
	nodes.append(to)
	var cost: Array[float] = []
	var previous: Array[int] = []
	var open: Array[int] = []
	for i in nodes.size():
		cost.append(INF)
		previous.append(-1)
		open.append(i)
	cost[0] = 0.0
	while not open.is_empty():
		var current := open[0]
		for i in open:
			if cost[i] < cost[current]:
				current = i
		open.erase(current)
		if cost[current] == INF or current == nodes.size() - 1:
			break
		for i in open:
			var path := _path(nodes[current], nodes[i])
			var total := cost[current] + _path_length(path)
			if total < cost[i] and not _enters_unchecked(path):
				cost[i] = total
				previous[i] = current
	if cost.back() == INF:
		return none
	var result: Array[Vector3] = []
	var step := nodes.size() - 1
	while step > 0:
		var leg := _path(nodes[previous[step]], nodes[step])
		# Backwards from the end of the leg; its start belongs to the one before.
		for i in range(leg.size() - 1, 0, -1):
			var bend := Vector3(leg[i].x, 0.0, leg[i].z)
			if bend.distance_to(result[0] if not result.is_empty() else to) > BEND_SPACING:
				result.push_front(bend)
		step = previous[step]
	return result


func _enters_unchecked(path: PackedVector3Array) -> bool:
	for i in range(1, path.size()):
		for doorway: Doorway in get_tree().get_nodes_in_group(&"doorways"):
			var side := doorway.crossing_side(path[i - 1], path[i])
			if side != 0.0 and _needs_clearing(doorway.room_on_side(side)):
				return true
	return false


func _room_past(doorway: Doorway, into: Vector3) -> Room:
	return doorway.room_on_side(signf(into.dot(doorway.normal())))


## The doorway under the cursor, or null. A closed door is picked by its
## face, an opening by the strip of floor in it.
func _doorway_at(screen_position: Vector2, ground: Vector3) -> Doorway:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var from := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	var best: Doorway = null
	var nearest := INF
	for doorway: Doorway in get_tree().get_nodes_in_group(&"doorways"):
		if fog and not fog.knows_door(doorway):
			continue
		var origin := doorway.global_position
		var half := doorway.width * 0.5 + 0.1
		if doorway.has_closed_door():
			var meeting: Variant = Plane(doorway.normal(), origin).intersects_ray(from, direction)
			if meeting == null:
				continue
			var at: Vector3 = meeting
			var distance := from.distance_to(at)
			if at.y < origin.y or at.y > origin.y + Door.WALL_HEIGHT \
					or absf((at - origin).dot(doorway.tangent())) > half or distance > nearest:
				continue
			# Behind another wall: the click is on that instead.
			var query := PhysicsRayQueryParameters3D.create(from, at - direction * 0.3, GROUND_MASK)
			if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
				continue
			best = doorway
			nearest = distance
		elif ground != Vector3.INF and ground.y < 0.3:
			var offset := ground - origin
			var distance := from.distance_to(ground)
			if absf(offset.dot(doorway.tangent())) <= half and absf(offset.dot(doorway.normal())) <= DOORWAY_DEPTH and distance < nearest:
				best = doorway
				nearest = distance
	return best


## The room or hallway at a point, or null (outside).
func _room_at(point: Vector3) -> Room:
	return Room.find_at(get_tree().get_nodes_in_group(&"rooms"), point)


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


## Outlines the room a right-click would clear.
func _update_hover() -> void:
	var room: Room = null
	var hit := Vector3.INF
	hint = ""
	if not selected.is_empty() and Input.is_key_pressed(KEY_CTRL):
		_say("Move here", MOVE_COLOR)
	if _face_toward != Vector3.ZERO:
		_say("Go there and face this way", MOVE_COLOR)
	if not selected.is_empty() and not Input.is_key_pressed(KEY_CTRL):
		var mouse := get_viewport().get_mouse_position()
		var person := _person_at(mouse)
		_hover_on(person)
		if person:
			_say(person_hint(person), PERSON_COLOR)
			return
		hit = _ground_point(mouse)
		var doorway := _doorway_at(mouse, hit)
		if doorway:
			_hover_doorway(doorway)
			return
		if hit != Vector3.INF:
			room = _room_at(hit)
			_say(room_hint(room), ROOM_COLOR if room else MOVE_COLOR)
			if fog and room and not fog.knows_room(room):
				room = null
	else:
		_hover_on(null)
	# Off the door (or nothing selected any more): its outline goes.
	if _hover_door:
		_hover_door = null
		_hover_room = null
		_hover_mesh.clear_surfaces()
	if room and room.hallway:
		_hover_area(room, hit)
		return
	if room == _hover_room and (room == null or _clearance == null):
		return
	_hover_room = room
	_hover_mesh.clear_surfaces()
	if room == null:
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


## Outlines a doorway, and says how the team would go in right now.
func _hover_doorway(doorway: Doorway) -> void:
	_say(door_hint(doorway), DOOR_COLOR)
	if doorway == _hover_door:
		return
	_hover_door = doorway
	_hover_room = null
	var along := doorway.tangent() * doorway.width * 0.5
	var base := doorway.global_position
	var top := Vector3.UP * Door.HEIGHT
	var corners := [base - along, base + along, base + along + top, base - along + top]
	_hover_mesh.clear_surfaces()
	_hover_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in 4:
		for shift: float in [-0.1, 0.1]:
			var across := doorway.normal() * shift
			_line_to(_hover_mesh, corners[i] + across, corners[(i + 1) % 4] + across, DOOR_COLOR)
	_hover_mesh.surface_end()


## What the tag at the cursor says. A drag that sets a facing has the last word.
func _say(text: String, color: Color) -> void:
	if _face_toward != Vector3.ZERO and hint != "":
		return
	hint = ("Then: " + text.left(1).to_lower() + text.substr(1)) if text and Input.is_key_pressed(KEY_SHIFT) else text
	hint_color = color


## What right-clicking inside this room (null: outside) does.
func room_hint(room: Room) -> String:
	if room == null:
		return "Move here"
	if not _needs_clearing(room):
		return "Go to: %s" % _name_of(room)
	var how := "Rush" if hurry else "Clear"
	if manner == Posture.Approach.QUIET:
		how += " quietly"
	return "%s this stretch" % how if room.hallway else "%s: %s" % [how, _name_of(room)]


## What right-clicking this doorway does, and whether it's known to be locked.
func door_hint(doorway: Doorway) -> String:
	var hint := _door_action(doorway)
	if doorway.has_closed_door() and doorway.door_node.tried:
		hint += " (locked)" if doorway.door_node.locked else " (unlocked)"
	return hint


func _door_action(doorway: Doorway) -> String:
	var lead := selected[0]
	var room := _room_past(doorway, _way_in(doorway, lead.global_position))
	if room == null:
		return "Go outside"
	if not _needs_clearing(room):
		return "Go through: %s" % _name_of(room)
	var approach := _approach_for(hurry)
	if _runs_in(approach):
		return ("Rush in quietly: %s" if Posture.is_quiet(approach) else "Rush in: %s") % _name_of(room)
	if approach == Posture.Approach.QUIET:
		return "Go in quietly: %s" % _name_of(room)
	return ("Stack and breach: %s" if doorway.has_closed_door() else "Stack and enter: %s") % _name_of(room)


func _name_of(room: Room) -> String:
	return room.display_name if fog == null or fog.knows_room(room) else "unseen room"


## A ring round the stretch of hallway a right-click would clear.
func _hover_area(room: Room, center: Vector3) -> void:
	_hover_room = room
	_hover_mesh.clear_surfaces()
	var radius := RoomEntry.AREA_RADIUS
	var box := room.get_aabb()
	_hover_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	const SEGMENTS := 40
	for i in SEGMENTS:
		var a := center + Vector3(cos(TAU * i / SEGMENTS), 0.0, sin(TAU * i / SEGMENTS)) * radius
		var b := center + Vector3(cos(TAU * (i + 1) / SEGMENTS), 0.0, sin(TAU * (i + 1) / SEGMENTS)) * radius
		# Only the part of the ring inside the hallway.
		if not (box.has_point(Vector3(a.x, box.get_center().y, a.z)) and box.has_point(Vector3(b.x, box.get_center().y, b.z))):
			continue
		for lift: float in [0.0, 0.03]:
			_line_to(_hover_mesh, Vector3(a.x, lift, a.z), Vector3(b.x, lift, b.z), ROOM_COLOR)
	_hover_mesh.surface_end()


func _ping(at: Vector3, color: Color) -> void:
	_pings.append({at = at, color = color, age = 0.0})


## The rings where orders landed, and the arrow being dragged. Returns whether
## it started a surface.
func _draw_marks(delta: float) -> bool:
	for ping in _pings:
		ping.age += delta
	_pings = _pings.filter(func(ping: Dictionary) -> bool: return ping.age < PING_TIME)
	if _pings.is_empty() and _face_toward == Vector3.ZERO:
		return false
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for ping in _pings:
		var done: float = ping.age / PING_TIME
		for shrink: float in [0.0, 0.06]:
			var radius := PING_RADIUS * (1.0 - done * 0.7) - shrink
			for i in 24:
				_line(ping.at + Vector3(cos(TAU * i / 24), 0.0, sin(TAU * i / 24)) * radius,
						ping.at + Vector3(cos(TAU * (i + 1) / 24), 0.0, sin(TAU * (i + 1) / 24)) * radius, Color(ping.color, 1.0 - done * done))
	if _face_toward != Vector3.ZERO:
		var way := Flat.of(_face_toward).normalized()
		var side := way.cross(Vector3.UP)
		var tip := _face_from + way * maxf(1.4, _face_toward.length())
		for shift: float in [-0.03, 0.0, 0.03]:
			_line(_face_from + side * shift, tip + side * shift, MOVE_COLOR)
			for wing: float in [-1.0, 1.0]:
				_line(tip + side * shift, tip - way * 0.45 + side * (wing * 0.3 + shift), MOVE_COLOR)
	return true


## Draws each operator's planned route: the live path to the current order,
## then straight legs between queued waypoints, with a cross at each.
func _draw_paths(delta: float) -> void:
	_mesh.clear_surfaces()
	var any := _draw_marks(delta)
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
