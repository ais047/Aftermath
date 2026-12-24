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
## Autoplay: seconds between reminders of where the last hostiles are. Just
## under how long an operator remembers a contact (Perception).
const HUNT_INTERVAL := 10.0

## Agent size and bake settings for the level's navmesh. Baked from the
## collision under Level when the mission starts.
@export var navigation_settings: NavigationMesh
## Shown in the status bar when there's no contract (e.g. the tutorial).
@export var location_name := ""
## Tempo when there's no contract to set it (tutorial, direct runs).
@export var default_posture := Posture.Kind.DYNAMIC

## Who the hostiles are on this map (empty: ordinary suspects).
@export var hostile_type: HostileTypeData
## Closed doors to the outside are locked, as on almost any building. Turn it
## off for places that aren't (a trap house, somewhere wide open).
@export var exterior_doors_locked := true
## Share of hostiles with no gun showing, when the map has no hostile_type.
const SUSPECT_UNARMED := 0.1
const FUGITIVE_UNARMED := 0.5
## Share of all hostiles, armed or not, with a handgun hidden on them, when the
## map has no hostile_type.
const CONCEALED := 0.3
## The job is bringing fugitives in (an escape fails it).
var fugitives_job := false

@export_group("Practice")
## Fewest and most hostiles in a practice run (PracticeRun). Zero: a real
## mission, set by the contract.
@export var practice_hostiles := Vector2i.ZERO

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
## The AI plays the mission (AiCommander), with the HUD there for the player to
## watch and step in: every mission but the prologue, unless autoplay drives it.
var ai_command := false
var commander: AiCommander
var posture := Posture.Kind.DYNAMIC

## Fog of war (off in autoplay, where nobody is watching).
var fog: FogOfWar

## Bubbles for everything yelled on scene.
var speech: SpeechLayer

var _finished := false
## Set on the MOUT test house: nothing that happens counts.
var _practice: PracticeRun
## The vans the squad came in (null: they start at the spawn markers).
var _vans: VanDrop
## Seconds between men climbing out of the same van.
const DISMOUNT_GAP := 0.45
## The contract that sets this mission up (none in the tutorial or practice).
var _contract: ContractData
var _rng: RandomNumberGenerator
## Autoplay: the route is done and someone is still out there.
var _hunting := false
var _next_hunt := 0.0
var _title := ""
var _nav_region: NavigationRegion3D
var _alert_label: Label
var _alert_time := 0.0
## The operation clock (s): runs from the start while the game isn't paused
## (staging doesn't count), stops at the end. On top of the screen, and the
## replay's timestamps.
var op_time := 0.0
var _clock_label: Label
## Records the mission for a replay (not the tutorial; headless only if asked).
var recorder: ReplayRecorder
var _house := {}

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
## A run through a mockup of the raid (GameState.build_rehearsal): same map,
## role players in places of their own choosing, no consequences.
var rehearsal := false
## Blue guns and paint, nobody gets hurt: a rehearsal, or a training map.
var training := false
## Who on the roster each operator is. Unit.data can be a boosted copy.
var _roster_entry := {}
@onready var result_label: Label = %ResultLabel
@onready var return_button: Button = %ReturnButton


func _ready() -> void:
	if Replay.watching:
		_watch()
		return
	if practice_hostiles.y > 0:
		_practice = PracticeRun.new(self)
		add_child(_practice)
		# The house and the job, before anything reads the level.
		_practice.prepare()
	else:
		GameState.ensure_campaign()
	_rng = _practice.rng if _practice else GameState.rng
	autoplay = GameState.autoplay or "--autoplay" in OS.get_cmdline_user_args()
	ai_command = not tutorial and not autoplay and (AiCommander.headless_too or DisplayServer.get_name() != "headless")
	if not tutorial and _practice == null and GameState.active_contract == null:
		# Testing convenience when this scene is run directly (F6): sign the
		# first contract and hire a squad (a new company has nobody).
		GameState.sign_contract(ContractCatalog.all()[0])
		while GameState.mission_squad().size() < GameState.DEFAULT_SQUAD_SIZE and GameState.active_roster_size() < GameState.roster_cap():
			GameState.roster.append(GameState._generate_unique(Progression.recruit_quality(GameState.rng, GameState.tier)))
	_contract = null if tutorial or _practice else GameState.active_contract
	rehearsal = GameState.rehearsing and not tutorial and _practice == null
	training = rehearsal or (hostile_type != null and hostile_type.training)
	result_panel.hide()
	return_button.pressed.connect(_return_to_base)
	posture = _contract.posture if _contract else default_posture
	# Kept for the whole mission: the contract moves on as soon as it ends.
	_title = GameState.current_mission_name() if _contract else location_name
	_make_alert_label()
	_make_clock_label()
	var pause_overlay := PauseOverlay.new()
	$UI.add_child(pause_overlay)
	$UI.move_child(pause_overlay, 0)
	speech = SpeechLayer.new()
	speech.avoid.append(status_label)
	$UI.add_child(speech)
	# Behind the rest of the HUD.
	$UI.move_child(speech, 0)
	if not autoplay:
		var extra: Array = [] if tutorial else [["Esc", "main menu"], ["R", "new run"], ["F", "show everyone"], ["T", "squad tactics"], ["I", "diagnosis"]] if _practice else [["Esc", "abort the mission"]]
		if ai_command:
			extra = extra + [["Y", "AI / your command"], ["[ ]", "game speed"], ["B", "body cam"], ["N", "next body cam"]]
		$UI.add_child(ControlsHelp.new(extra))
		if _practice:
			$UI.add_child(_practice.make_selector())
			# The diagnosis test: what's going on inside everyone's head.
			var diagnosis := DiagnosisPanel.new()
			$UI.add_child(diagnosis)
			diagnosis.setup(self)
			if _practice.needs_setup():
				$UI.add_child(_practice.make_setup())
	if _practice and not _practice.ready_to_go and (autoplay or not _practice.needs_setup()):
		_practice.start()
	squad_command.abort_requested.connect(_on_abort_requested)
	get_tree().process_frame.connect(_update_status)
	Events.gunfire.connect(_on_gunfire)
	await _bake_navigation()
	# Doors go in after the bake, so paths run through doorways and units
	# open or breach the doors when they get there.
	_lock_outside_doors()
	for doorway in get_tree().get_nodes_in_group(&"doorways"):
		(doorway as Doorway).build_door()
	_lighten_rendering()
	clearance.build(get_world_3d().navigation_map)
	# The floor as cells, and what's dangerous on it (SafeRoute reads it).
	var grid := TacticalGrid.new()
	grid.name = "TacticalGrid"
	add_child(grid)
	# AFTERMATH_NO_GRID set: left unbuilt, so everyone falls back to his own rays
	# (for comparing before and after in the audits).
	if not OS.has_environment("AFTERMATH_NO_GRID"):
		grid.build(get_world_3d().navigation_map, _nav_region)
	if _practice:
		_practice.drop_unreachable_spots()
	if _practice and not _practice.ready_to_go:
		await _practice.setup_done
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
	cqb.hostiles = hostiles
	coordinator.route_completed.connect(_on_route_completed)
	# The AI commander plays both kinds (the route is only a fallback for a map
	# with no rooms to clear).
	coordinator.setup(operators, _route_points() if autoplay and get_tree().get_nodes_in_group(&"rooms").is_empty() else ([] as Array[Vector3]))
	if autoplay and not tutorial:
		# Even one man alone: the commander only gives orders to teams.
		if not operators.is_empty():
			coordinator.make_team(operators)
		commander = AiCommander.new()
		add_child(commander)
		commander.setup(self)
	if not autoplay:
		# The squad starts as one team; the player can split it (G / U). One man
		# alone is a team only for the AI commander, which orders teams.
		if operators.size() > 1 or ai_command and operators.size() == 1:
			coordinator.make_team(operators)
		if ai_command:
			commander = AiCommander.new()
			add_child(commander)
			commander.setup(self)
			squad_command.order_issued.connect(func(_queued: bool) -> void: commander.take_over())
			commander.command_changed.connect(func(ai: bool) -> void:
				show_alert("AI in command" if ai else "You have command"))
			var cam := BodyCam.new()
			$UI.add_child(cam)
			# The camera goes where the body cam is looking.
			cam.watching.connect(func(unit: Unit) -> void:
				if unit:
					camera_rig.follow([unit]))
			cam.setup(squad_command, operators)
		squad_command.selection_changed.connect(func() -> void: camera_rig.follow(squad_command.selected))
		var bar := SquadBar.new()
		$UI.add_child(bar)
		bar.setup(squad_command)
		speech.avoid.append(bar)
		bar.look_at_requested.connect(func(unit: Unit) -> void: camera_rig.follow([unit]))
		squad_command.manner = Posture.Approach.QUIET if posture == Posture.Kind.DELIBERATE and squad_command.can_go_quiet() else Posture.Approach.BREACH
		squad_command.hurry = posture == Posture.Kind.ACTIVE_THREAT
		var approach_switch := ApproachSwitch.new()
		$UI.add_child(approach_switch)
		approach_switch.setup(squad_command)
		speech.avoid.append(approach_switch)
		var tag := OrderTag.new()
		$UI.add_child(tag)
		tag.setup(squad_command)
		fog = FogOfWar.new()
		add_child(fog)
		fog.setup(operators, hostiles, camera_rig.camera)
		squad_command.fog = fog
		clearance.room_reopened.connect(_on_room_reopened)
		var focus := FocusLines.new()
		add_child(focus)
		focus.setup(operators, fog)
	if _practice:
		# Close enough to look the models over.
		camera_rig.min_zoom = 3.0
	started.emit()
	if not tutorial and (DisplayServer.get_name() != "headless" or ReplayRecorder.headless_too):
		recorder = ReplayRecorder.new()
		add_child(recorder)
		recorder.setup(self, _house_settings())
	_stage()


func _physics_process(delta: float) -> void:
	if not _finished and (operators.size() > 0 or hostiles.size() > 0):
		op_time += delta


func _process(delta: float) -> void:
	if _hunting and not _finished:
		_next_hunt -= delta
		if _next_hunt <= 0.0:
			_next_hunt = HUNT_INTERVAL
			for hostile in hostiles:
				if hostile.in_play():
					coordinator.share_contact(hostile)
	_alert_time -= delta
	_alert_label.visible = _alert_time > 0.0


## Runs every frame, paused or not (connected to process_frame), so the bar
## is right during paused planning.
func _update_status() -> void:
	var title := _title
	# The prologue doesn't tell you how many shooters there are.
	var threat := "Gunmen down %d" % (hostiles.size() - _alive(hostiles)) if tutorial \
		else "Hostiles %d/%d" % [_alive(hostiles), hostiles.size()]
	if fugitives_job:
		threat = "Fugitive: %s" % _fugitive_status()
	if rehearsal:
		title = "REHEARSAL: " + title
	status_label.text = "%s\n%s tempo   ·   Operators %d/%d   ·   %s   ·   Cleared %d%%%s" % [
		title, Posture.display_name(posture), _alive(operators), operators.size(), threat, roundi(clearance.progress() * 100.0),
		"   ·   " + commander.status() if commander else ""]
	_clock_label.text = "OPERATION TIME  %s" % Replay.clock(op_time)


## Someone got back into a room we'd cleared: it goes dark again, and whoever is
## nearest calls it.
func _on_room_reopened(room: Room, _enemy: Unit) -> void:
	fog.reopen(room)
	var caller: Unit = null
	for unit in operators:
		if not unit.is_dead and not unit.is_down() and (caller == null or unit.global_position.distance_squared_to(room.center()) \
				< caller.global_position.distance_squared_to(room.center())):
			caller = unit
	if caller:
		caller.shout("%s's not clear! One got back in!" % room.display_name if room.display_name else "One got back in there!",
			SpeechLayer.Priority.DANGER, 2.5)


func _on_abort_requested() -> void:
	if not tutorial:
		_return_to_base()


## Cuts what the renderer draws once the level is built: still geometry merged
## into a few meshes (StaticBatch) and the sun's shadow in two layers, not four.
## The look is flat colours anyway; this keeps big houses smooth.
func _lighten_rendering() -> void:
	StaticBatch.merge(level)
	for light: DirectionalLight3D in find_children("*", "DirectionalLight3D", true, false):
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


## Parks the vans the squad arrives in (VanDrop), before the bake so paths go
## round them. Not in the tutorial; not headless unless a test asks.
func _place_vans() -> void:
	if tutorial or not VanDrop.wanted():
		return
	var count := _practice.squad_size if _practice else GameState.mission_squad().size()
	var vans := VanDrop.new()
	if vans.place(level, operator_spawns.get_children(), mini(count, GameState.MAX_SQUAD_SIZE)):
		_vans = vans


## Staging: the squad waits in the vans with time frozen while the player sets
## up the raid (StagingPanel), then climbs out on Execute. With nobody to ask
## (autoplay) they get straight out.
func _stage() -> void:
	if _vans == null:
		return
	if autoplay or tutorial:
		_dismount()
		return
	var panel := StagingPanel.new()
	$UI.add_child(panel)
	panel.setup(squad_command, commander, _title, Posture.display_name(posture), operators.size(), _vans.vans.size())
	squad_command.toggle_pause_enabled = false
	get_tree().paused = true
	await panel.executed
	get_tree().paused = false
	squad_command.toggle_pause_enabled = true
	_dismount()


## Out of the back of each van one after another, every van at once.
func _dismount() -> void:
	for i in operators.size():
		var unit := operators[i]
		if not unit.dormant:
			continue
		var delay := DISMOUNT_GAP * (i % VanDrop.SEATS)
		if delay <= 0.0:
			unit.set_dormant(false)
			continue
		# A child of the mission, so it goes with it if the mission is left.
		var timer := Timer.new()
		timer.one_shot = true
		timer.wait_time = delay
		add_child(timer)
		timer.timeout.connect(_get_out.bind(unit, timer))
		timer.start()


func _get_out(unit: Unit, timer: Timer) -> void:
	timer.queue_free()
	if unit.dormant and not unit.is_dead:
		unit.set_dormant(false)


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
	_place_vans()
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
	# Spawned, numbered and filed in squad order (a practice squad by job).
	var squad := GameState.by_file_order(_practice.squad()) if _practice else GameState.mission_squad()
	var spawns := operator_spawns.get_children()
	if _vans:
		# Each in his seat, waiting to get out (_dismount).
		spawns = []
		for i in mini(squad.size(), _vans.seats()):
			var seat := Marker3D.new()
			add_child(seat)
			seat.global_transform = _vans.exit(i)
			spawns.append(seat)
	for i in (squad.size() if _practice else mini(squad.size(), GameState.MAX_SQUAD_SIZE)):
		var op := squad[i]
		var rehearsed := not rehearsal and op in GameState.rehearsed
		var unit := _spawn_unit(Training.rehearsed(op) if rehearsed else op,
			GameState.build_run_loadout(op), Unit.Team.OPERATORS, spawns[i] if i < spawns.size() else _extra_spawn(spawns, i))
		unit.rehearsed = rehearsed
		_roster_entry[unit] = op
		operators.append(unit)
		if _vans:
			unit.set_dormant(true)


## A spot for operator `index` past the map's spawn spots (a big practice squad):
## the same file again, a row further back each time round, on the floor.
func _extra_spawn(spawns: Array, index: int) -> Marker3D:
	var base := spawns[index % spawns.size()] as Node3D
	var step := Vector3(0, 0, 1.3)
	if spawns.size() >= 3:
		step = (spawns[2] as Node3D).global_position - (spawns[0] as Node3D).global_position
	var marker := Marker3D.new()
	add_child(marker)
	marker.global_transform = base.global_transform
	var wanted := base.global_position + step * 2.0 * floorf(index / float(spawns.size()))
	marker.global_position = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, wanted)
	return marker


func _make_clock_label() -> void:
	_clock_label = Label.new()
	_clock_label.add_theme_font_size_override(&"font_size", 22)
	_clock_label.add_theme_constant_override(&"outline_size", 8)
	_clock_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_clock_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_clock_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_clock_label.position.y += 10.0
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	$UI.add_child(_clock_label)


## The generated house's recipe, so a replay can build it again ({} for a
## hand-built map).
func _house_settings() -> Dictionary:
	if _practice == null or PracticeRun.map_kind != PracticeRun.MapKind.GENERATED:
		return {}
	return {seed = PracticeRun.map_seed, size = PracticeRun.map_size, stash = PracticeRun.JOBS[PracticeRun.job].stash}


## Watching a replay (Replay.watching): the level and its doors, no units, no
## AI; ReplayViewer does the rest.
func _watch() -> void:
	var replay := Replay.watching
	result_panel.hide()
	status_label.hide()
	for node: Node in [squad_command, coordinator, cqb, clearance]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	var house: Dictionary = replay.meta.get("house", {})
	if not house.is_empty():
		var built := HouseGenerator.generate(int(house.seed), int(house.size), bool(house.stash))
		if not built.is_empty():
			HouseGenerator.build_into(built, level, operator_spawns, hostile_spawns)
	# CSG makes its collision a frame late; doors look for walls to swing past.
	await get_tree().physics_frame
	await get_tree().physics_frame
	for doorway in get_tree().get_nodes_in_group(&"doorways"):
		(doorway as Doorway).build_door()
	_lighten_rendering()
	speech = SpeechLayer.new()
	$UI.add_child(speech)
	$UI.move_child(speech, 0)
	var viewer := ReplayViewer.new()
	add_child(viewer)
	viewer.setup(self, replay)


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
	show_alert("Shots fired: %s" % (room.display_name if room and room.display_name != "" else "nearby"))


## A line across the top of the screen for a few seconds.
func show_alert(text: String) -> void:
	_alert_label.text = text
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
	var contract := _contract
	var quality := tutorial_hostile_quality if tutorial \
		else (contract.hostile_quality if contract else DEFAULT_HOSTILE_QUALITY)
	var gear := tutorial_hostile_gear if tutorial else quality
	var spawns := hostile_spawns.get_children()
	_shuffle(spawns)
	var count := mini(contract.hostile_count, spawns.size()) if contract \
		else mini(tutorial_hostile_count, spawns.size()) if tutorial else spawns.size()
	if _practice:
		quality = PracticeRun.HOSTILE_QUALITY
		count = mini(_practice.hostiles_wanted(practice_hostiles), spawns.size())
	var fugitives := (contract != null and contract.fugitive) or (_practice != null and _practice.fugitive_job())
	var runners := _practice != null and _practice.runner_job()
	fugitives_job = fugitives
	if fugitives and not runners:
		# Fugitives hide: hide spots first.
		spawns.sort_custom(func(a: Node, b: Node) -> bool:
			return a.get_meta(&"hide", false) and not b.get_meta(&"hide", false))
	elif _practice:
		# At least one who isn't tucked away (a runner is up and about), so the house never looks empty.
		for i in spawns.size():
			if not spawns[i].get_meta(&"hide", false):
				spawns.push_front(spawns.pop_at(i))
				break
	for i in count:
		if _practice:
			gear = _rng.randf_range(0.0, PracticeRun.MAX_GEAR)
		var data := Recruitment.generate_hostile(_rng, quality)
		data.callsign = "Role player" if rehearsal else "Gunman" if tutorial else "Fugitive" if fugitives and not _practice else hostile_type.label if hostile_type else "Suspect"
		if hostile_type:
			data.set_stat(&"composure", data.composure + hostile_type.nerve)
		if _practice:
			_practice.toughen(data)
		data.loadout = _practice.matched_kit(i) if _practice and PracticeRun.matched_gear else Recruitment.hostile_loadout(_rng, gear, hostile_type)
		# They keep a magazine or two about them, not a full load.
		if not (_practice and PracticeRun.matched_gear):
			data.loadout.primary_mags = _rng.randi_range(1, 3)
			data.loadout.secondary_mags = _rng.randi_range(0, 2)
		# Some show no gun, and anyone, armed or not, may have a handgun tucked away.
		var hidden: WeaponData = null
		if not tutorial and not rehearsal:
			var bare: float = hostile_type.unarmed if hostile_type else (FUGITIVE_UNARMED if fugitives else SUSPECT_UNARMED)
			var tucked: float = hostile_type.concealed if hostile_type else CONCEALED
			# The contract has the last word (early bounty work: mostly bare hands).
			if contract and contract.unarmed >= 0.0:
				bare = contract.unarmed
			if contract and contract.concealed >= 0.0:
				tucked = contract.concealed
			if not (_practice and PracticeRun.matched_gear) and _rng.randf() < bare:
				data.loadout.primary = null
				data.loadout.secondary = null
			if _rng.randf() < tucked:
				hidden = ItemCatalog.get_item(&"pistol") as WeaponData
		var unit := _spawn_unit(data, data.loadout, Unit.Team.HOSTILES, spawns[i], fugitives)
		unit.hidden_gun = hidden
		unit.runner = runners
		hostiles.append(unit)
		unit.custody_changed.connect(_on_custody_changed)


## A closed door with a room on only one side leads outside: locked
## (exterior_doors_locked). Not in the prologue: you have nothing to breach with.
func _lock_outside_doors() -> void:
	if not exterior_doors_locked or tutorial:
		return
	var rooms := get_tree().get_nodes_in_group(&"rooms")
	for node in get_tree().get_nodes_in_group(&"doorways"):
		var doorway := node as Doorway
		if doorway.door != Doorway.DoorKind.CLOSED:
			continue
		var one := Room.find_at(rooms, doorway.global_position + doorway.normal() * 0.8)
		var other := Room.find_at(rooms, doorway.global_position - doorway.normal() * 0.8)
		if (one == null) != (other == null):
			doorway.door = Doorway.DoorKind.LOCKED


## Shuffles with the mission's RNG so runs are reproducible from one seed.
func _shuffle(array: Array) -> void:
	for i in range(array.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = array[i]
		array[i] = array[j]
		array[j] = tmp


func _spawn_unit(data: OperatorData, loadout: Loadout, team: Unit.Team, spawn: Node3D, fugitive := false) -> Unit:
	var unit: Unit = UNIT_SCENE.instantiate()
	unit.setup(data, loadout, team)
	if _practice and team == Unit.Team.OPERATORS:
		unit.practice_slot = operators.size()
	unit.training = training
	if team == Unit.Team.HOSTILES and hostile_type:
		unit.looks = hostile_type.looks
	# Tempo is how our side works; hostiles keep the default.
	if team == Unit.Team.OPERATORS:
		unit.posture = posture
	if team == Unit.Team.HOSTILES and tutorial:
		unit.hostile_role = Unit.HostileRole.ACTIVE_SHOOTER
	elif team == Unit.Team.HOSTILES and fugitive:
		unit.hostile_role = Unit.HostileRole.FUGITIVE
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


## Alive and still to be dealt with (not cuffed or gone).
func _fugitive_status() -> String:
	for unit in hostiles:
		if unit.is_dead:
			return "dead"
		match unit.custody:
			Unit.Custody.IN_CUSTODY:
				return "in custody"
			Unit.Custody.SURRENDERED:
				return "surrendered"
			Unit.Custody.FLEEING:
				return "RUNNING"
			Unit.Custody.FIGHTING:
				return "ARMED"
			Unit.Custody.ESCAPED:
				return "got away"
	return "at large"


func _alive(units: Array[Unit]) -> int:
	return units.filter(func(u: Unit) -> bool: return u.in_play()).size()


func _on_unit_died(_unit: Unit, _killer: Unit) -> void:
	_check_end()


func _on_custody_changed(_unit: Unit) -> void:
	_check_end()


func _check_end() -> void:
	if _finished:
		return
	# A fugitive getting away is the job failed; a man who bolted from a raid
	# is just gone.
	if fugitives_job and hostiles.any(func(u: Unit) -> bool: return u.custody == Unit.Custody.ESCAPED):
		_finish(false, "The fugitive got away.")
	elif _alive(hostiles) == 0:
		_finish(true)
	elif _alive(operators) == 0:
		_finish(false)


## Autoplay route done but hostiles remain: tell the squad where they are so
## they hunt them down (repeated in _process, or they forget and stand idle).
func _on_route_completed() -> void:
	_hunting = true


func _finish(success: bool, reason := "") -> void:
	_finished = true
	squad_command.toggle_pause_enabled = false
	# Clear the battlefield UI for the ending.
	squad_command.select([] as Array[Unit])
	_alert_time = 0.0
	_alert_label.hide()
	finished.emit(success)
	if tutorial:
		return
	if _practice:
		_finish_practice(success)
		return
	if rehearsal:
		_finish_rehearsal(success, reason)
		return
	var entries: Array[Dictionary] = []
	for unit in operators:
		entries.append({
			data = _roster_entry.get(unit, unit.data),
			survived = not unit.is_dead,
			health_fraction = unit.health / unit.max_health,
			kills = unit.kills,
			wounds = unit.wounds.summary(),
			cause = unit.cause_of_death,
		})
	var result := {success = success, operators = entries}
	GameState.apply_mission_result(result)
	if not reason.is_empty():
		GameState.last_result_summary = reason + "  " + GameState.last_result_summary
	Events.mission_finished.emit(result)
	print(GameState.last_result_summary)
	result_label.text = GameState.last_result_summary.replace("  ", "\n")
	_show_result()
	get_tree().paused = true


## Brings up the result card. It owns the pause, so the "orders still work"
## banner stays out of the way, and it's solid so labels don't show through.
func _show_result() -> void:
	if recorder:
		recorder.finish(result_label.text)
		if FileAccess.file_exists(recorder.replay.path(".replay")):
			var watch := Button.new()
			watch.text = "Watch replay"
			watch.pressed.connect(_watch_replay)
			return_button.add_sibling(watch)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.11, 0.97)
	style.set_corner_radius_all(6)
	result_panel.add_theme_stylebox_override(&"panel", style)
	result_panel.add_to_group(&"modal")
	speech.clear()
	result_panel.show()


## Marking rounds and role players: nobody's hurt, nothing counts, but
## everyone who ran it knows the floor plan now.
func _finish_rehearsal(success: bool, reason: String) -> void:
	var squad: Array[OperatorData] = []
	squad.assign(_roster_entry.values())
	GameState.finish_rehearsal(squad)
	var tagged := operators.size() - _alive(operators)
	var lines := PackedStringArray([
		"REHEARSAL: %s" % ("clean run" if success and tagged == 0 else "good run" if success else "try that again"),
		"%d of %d tagged out." % [tagged, operators.size()],
		"The squad knows the layout: they'll move and think faster on the real thing.",
	])
	if not reason.is_empty():
		lines.insert(1, reason)
	result_label.text = "\n".join(lines)
	_show_result()
	get_tree().paused = true


func _finish_practice(success: bool) -> void:
	result_label.text = _practice.summary(success, hostiles.size(), _alive(hostiles), operators.size() - _alive(operators))
	for unit in operators:
		if unit.is_dead:
			result_label.text += "\n%s: %s." % [unit.data.callsign, unit.cause_of_death]
	print(result_label.text.replace("\n", "  "))
	return_button.text = "Main menu"
	var again := Button.new()
	again.text = "Run it again"
	again.pressed.connect(_practice.restart)
	return_button.add_sibling(again)
	return_button.get_parent().move_child(again, return_button.get_index())
	_show_result()
	again.grab_focus()
	get_tree().paused = true


## The replay of what just happened, in this level; back here (the hub, or a new
## run of the test house) afterwards.
func _watch_replay() -> void:
	Replay.watching = Replay.load_id(recorder.replay.id)
	if Replay.watching == null:
		return
	Replay.return_scene = scene_file_path if _practice else HUB_SCENE
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_file_path)


func _return_to_base() -> void:
	if _practice:
		get_tree().paused = false
		get_tree().change_scene_to_file(PracticeRun.TITLE_SCENE)
		return
	GameState.rehearsing = false
	get_tree().paused = false
	get_tree().change_scene_to_file(HUB_SCENE)
