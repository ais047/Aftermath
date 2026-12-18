extends Node3D
## Runs a mission: bakes navigation, spawns the squad and hostiles, hands the
## squad to the player (SquadCommand), and ends when one side is wiped out.
## Space pauses (orders still work while paused); Esc aborts back to base
## without results.
##
## Autoplay (GameState.autoplay, or `-- --autoplay` on the command line) sends
## the squad along the Route markers instead, for headless tests and the
## campaign sim.
##
## A tutorial mission spawns the player character instead of the squad and
## leaves the story beats and results to its TutorialDirector.

signal started
signal finished(success: bool)

const UNIT_SCENE := preload("res://scenes/units/unit.tscn")
const HUB_SCENE := "res://scenes/hub/hub.tscn"
## Used only if the mission somehow runs with no contract.
const DEFAULT_HOSTILE_QUALITY := 0.15

## Agent size and bake settings for the level's navmesh. Baked from the
## collision under Level when the mission starts.
@export var navigation_settings: NavigationMesh
## Shown in the status bar when there's no contract (e.g. the tutorial).
@export var location_name := ""
## Tempo when there's no contract to set it (tutorial, direct runs).
@export var default_posture := Posture.Kind.DYNAMIC

@export_group("Tutorial")
## Spawn the player character (all stats maxed) instead of the squad, and
## let the TutorialDirector handle the outcome.
@export var tutorial := false
@export_range(0.0, 1.0) var tutorial_hostile_quality := 0.0
@export_range(0.0, 1.0) var tutorial_hostile_gear := 0.0
## Shooters in a tutorial, placed at random among the hostile spawns.
@export var tutorial_hostile_count := 2

var operators: Array[Unit] = []
var hostiles: Array[Unit] = []
var autoplay := false
var posture := Posture.Kind.DYNAMIC

## Fog of war (off in autoplay, where nobody is watching).
var fog: FogOfWar

var _finished := false
var _nav_region: NavigationRegion3D
var _alert_label: Label
var _alert_time := 0.0

@onready var level: Node3D = $Level
@onready var operator_spawns: Node3D = $OperatorSpawns
@onready var hostile_spawns: Node3D = $HostileSpawns
@onready var route_root: Node3D = $Route
@onready var units_root: Node3D = $Units
@onready var coordinator: SquadCoordinator = $SquadCoordinator
@onready var cqb: CqbCoordinator = $CqbCoordinator
@onready var squad_command: SquadCommand = $SquadCommand
@onready var clearance: ClearanceMap = $ClearanceMap
@onready var camera_rig: CameraRig = $CameraRig
@onready var status_label: Label = %StatusLabel
@onready var result_panel: Control = %ResultPanel
@onready var result_label: Label = %ResultLabel
@onready var return_button: Button = %ReturnButton


func _ready() -> void:
	GameState.ensure_campaign()
	autoplay = GameState.autoplay or "--autoplay" in OS.get_cmdline_user_args()
	if not tutorial and GameState.active_contract == null:
		# Testing convenience when this scene is run directly (F6).
		GameState.sign_contract(ContractCatalog.all()[0])
	result_panel.hide()
	return_button.pressed.connect(_return_to_base)
	posture = default_posture if tutorial or GameState.active_contract == null \
		else GameState.active_contract.posture
	_make_alert_label()
	var pause_overlay := PauseOverlay.new()
	$UI.add_child(pause_overlay)
	$UI.move_child(pause_overlay, 0)
	squad_command.abort_requested.connect(_on_abort_requested)
	get_tree().process_frame.connect(_update_status)
	Events.gunfire.connect(_on_gunfire)
	await _bake_navigation()
	# Doors go in after the bake, so paths run through doorways and units
	# open or breach the doors when they get there.
	for doorway in get_tree().get_nodes_in_group(&"doorways"):
		(doorway as Doorway).build_door()
	clearance.build(get_world_3d().navigation_map)
	if tutorial:
		_spawn_player_character()
	else:
		_spawn_operators()
	_spawn_hostiles()
	if not operators.is_empty():
		camera_rig.global_position = operators[0].global_position
	for i in operators.size():
		operators[i].squad_number = i + 1
	squad_command.setup(operators, coordinator)
	cqb.setup(operators, posture, clearance)
	coordinator.route_completed.connect(_on_route_completed)
	coordinator.setup(operators, _route_points() if autoplay else ([] as Array[Vector3]))
	if not autoplay:
		# The squad starts as one team; the player can split it (G / U).
		if operators.size() > 1:
			coordinator.make_team(operators)
		squad_command.selection_changed.connect(func() -> void: camera_rig.follow(squad_command.selected))
		var bar := SquadBar.new()
		$UI.add_child(bar)
		bar.setup(squad_command)
		fog = FogOfWar.new()
		add_child(fog)
		fog.setup(operators, hostiles, camera_rig.camera)
	started.emit()


func _process(delta: float) -> void:
	_alert_time -= delta
	_alert_label.visible = _alert_time > 0.0


## Runs every frame, paused or not (connected to process_frame), so the bar
## is right during paused planning.
func _update_status() -> void:
	var title := location_name if tutorial or GameState.active_contract == null else GameState.current_mission_name()
	# The prologue doesn't tell you how many shooters there are.
	var threat := "Gunmen down %d" % (hostiles.size() - _alive(hostiles)) if tutorial \
		else "Hostiles %d/%d" % [_alive(hostiles), hostiles.size()]
	status_label.text = "%s    Tempo: %s\nOperators %d/%d    %s    Cleared %d%%\n%s" % [
		title, Posture.display_name(posture),
		_alive(operators), operators.size(), threat,
		roundi(clearance.progress() * 100.0),
		"[Click / 1-0] select (twice: team)  [Tab] all  [G] group  [U] ungroup\n[Right-click] room: clear it, hallway: move  [Ctrl] exact move  [Shift] waypoint  [Backspace] undo\n[WASD / Middle-drag] pan  [Q/E] rotate  [Wheel] zoom  [Space] pause%s" % ("" if tutorial else "  [Esc] abort"),
	]


func _on_abort_requested() -> void:
	if not tutorial:
		_return_to_base()


## Bakes the level's navmesh from its collision at runtime.
##
## Two Godot 4.7 quirks shape this:
## - CSG builds its collision a frame after _ready, so wait before parsing.
## - A NavigationRegion3D loaded from the .tscn never passed a runtime-baked
##   mesh on to the navigation server (paths stayed empty), while a region
##   created in code works. So the region is made here.
func _bake_navigation() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var mesh: NavigationMesh = navigation_settings.duplicate()
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, level)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	var map := get_world_3d().navigation_map
	var start_iteration := NavigationServer3D.map_get_iteration_id(map)
	_nav_region = NavigationRegion3D.new()
	_nav_region.name = "NavigationRegion3D"
	_nav_region.navigation_mesh = mesh
	add_child(_nav_region)
	# Wait until the map has synced the region. The server does this on a
	# worker thread, so it's measured in real time, not frames: headless with
	# a fixed frame rate, frames fly by much faster than the sync.
	var probe := mesh.get_vertices()[0] if mesh.get_vertices().size() > 0 else Vector3.ZERO
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_iteration_id(map) > start_iteration \
				and NavigationServer3D.map_get_closest_point(map, probe).distance_to(probe) < 1.0:
			return
	push_warning("Navigation map did not sync within 10 s; paths may be empty at first.")


func _spawn_operators() -> void:
	var squad := GameState.mission_squad()
	var spawns := operator_spawns.get_children()
	for i in mini(squad.size(), spawns.size()):
		var op := squad[i]
		operators.append(_spawn_unit(op, GameState.build_run_loadout(op), Unit.Team.OPERATORS, spawns[i]))


func _make_alert_label() -> void:
	_alert_label = Label.new()
	_alert_label.add_theme_font_size_override(&"font_size", 28)
	_alert_label.add_theme_color_override(&"font_color", Color(1.0, 0.45, 0.35))
	_alert_label.add_theme_constant_override(&"outline_size", 8)
	_alert_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_alert_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_alert_label.position.y += 130.0
	_alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alert_label.hide()
	$UI.add_child(_alert_label)


## Hostile gunfire shows where it came from, so the player can follow it.
func _on_gunfire(shooter: Unit) -> void:
	if shooter.team != Unit.Team.HOSTILES or _finished:
		return
	var room := Room.find_at(get_tree().get_nodes_in_group(&"rooms"), shooter.global_position)
	_alert_label.text = "Shots fired: %s" % (room.display_name if room and room.display_name != "" else "nearby")
	_alert_label.reset_size()
	_alert_label.position.x = (get_viewport().get_visible_rect().size.x - _alert_label.size.x) * 0.5
	_alert_time = 3.0


## The only time the player's own character is on the ground: a former
## special forces officer, every stat maxed, but carrying only a concealed
## pistol. No armor, no rifle: he was there to pick up his daughter.
func _spawn_player_character() -> void:
	var you := OperatorData.new()
	you.callsign = StoryText.PLAYER
	for stat in OperatorData.STATS:
		you.set_stat(stat, OperatorData.STAT_MAX)
	var kit := Loadout.new()
	kit.primary = ItemCatalog.get_item(&"pistol")
	you.loadout = kit
	operators.append(_spawn_unit(you, kit, Unit.Team.OPERATORS, operator_spawns.get_child(0)))


func _spawn_hostiles() -> void:
	var contract := GameState.active_contract if not tutorial else null
	var quality := tutorial_hostile_quality if tutorial \
		else (contract.hostile_quality if contract else DEFAULT_HOSTILE_QUALITY)
	var gear := tutorial_hostile_gear if tutorial else quality
	var spawns := hostile_spawns.get_children()
	_shuffle(spawns)
	var count := mini(contract.hostile_count, spawns.size()) if contract \
		else mini(tutorial_hostile_count, spawns.size()) if tutorial else spawns.size()
	for i in count:
		var data := Recruitment.generate(GameState.rng, quality)
		data.callsign = "Gunman" if tutorial else "Suspect"
		data.loadout = Recruitment.hostile_loadout(GameState.rng, gear)
		hostiles.append(_spawn_unit(data, data.loadout, Unit.Team.HOSTILES, spawns[i]))


## Shuffles with the campaign's RNG so runs are reproducible from one seed.
func _shuffle(array: Array) -> void:
	for i in range(array.size() - 1, 0, -1):
		var j := GameState.rng.randi_range(0, i)
		var tmp = array[i]
		array[i] = array[j]
		array[j] = tmp


func _spawn_unit(data: OperatorData, loadout: Loadout, team: Unit.Team, spawn: Node3D) -> Unit:
	var unit: Unit = UNIT_SCENE.instantiate()
	unit.setup(data, loadout, team)
	# Tempo is how our side works; hostiles keep the default.
	if team == Unit.Team.OPERATORS:
		unit.posture = posture
	if team == Unit.Team.HOSTILES and tutorial:
		unit.hostile_role = Unit.HostileRole.ACTIVE_SHOOTER
	# In the prologue you're in your own clothes, not a uniform, and the
	# story can't end with you down (story-safe: you get hurt, not killed).
	unit.plain_clothes = tutorial and team == Unit.Team.OPERATORS
	if tutorial and team == Unit.Team.OPERATORS:
		unit.min_health = 12.0
	# Hide spots (marker metadata "hide"): the suspect waits crouched behind
	# the furniture there for someone to come round it.
	if team == Unit.Team.HOSTILES and spawn.get_meta(&"hide", false):
		unit.crouching = true
	unit.position = spawn.global_position
	units_root.add_child(unit)
	unit.face_direction(-spawn.global_basis.z, true)
	unit.died.connect(_on_unit_died)
	return unit


func _route_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for marker: Node3D in route_root.get_children():
		points.append(marker.global_position)
	return points


func alive_hostiles() -> int:
	return _alive(hostiles)


func _alive(units: Array[Unit]) -> int:
	return units.filter(func(u: Unit) -> bool: return not u.is_dead).size()


func _on_unit_died(_unit: Unit, _killer: Unit) -> void:
	if _finished:
		return
	if _alive(hostiles) == 0:
		_finish(true)
	elif _alive(operators) == 0:
		_finish(false)


## Autoplay route done but hostiles remain: tell the squad where they are so
## they hunt them down.
func _on_route_completed() -> void:
	for hostile in hostiles:
		if not hostile.is_dead:
			coordinator.share_contact(hostile)


func _finish(success: bool) -> void:
	_finished = true
	squad_command.toggle_pause_enabled = false
	# Clear the battlefield UI for the ending.
	squad_command.select([] as Array[Unit])
	_alert_time = 0.0
	_alert_label.hide()
	finished.emit(success)
	if tutorial:
		return
	var entries: Array[Dictionary] = []
	for unit in operators:
		entries.append({
			data = unit.data,
			survived = not unit.is_dead,
			health_fraction = unit.health / unit.max_health,
			kills = unit.kills,
		})
	var result := {success = success, operators = entries}
	GameState.apply_mission_result(result)
	Events.mission_finished.emit(result)
	print(GameState.last_result_summary)
	result_label.text = GameState.last_result_summary.replace("  ", "\n")
	result_panel.show()
	get_tree().paused = true


func _return_to_base() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(HUB_SCENE)
