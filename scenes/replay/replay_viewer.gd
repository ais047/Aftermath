class_name ReplayViewer
extends Node
## Plays a Replay back in its mission's level (Mission._watch builds the level
## and hands over). Every recorded unit is a puppet: a bare UnitModel moved,
## turned and posed from the samples, with its gun up or down, its gun changed
## and its fall, the muzzle's sway and kick, plus tracers, speech bubbles,
## bursts, the doors' leaves and the sound: every effect and voice line where it
## was heard (Sfx.play, GameAudio.play_call / play_hostile), played forward only.
##
## On screen: the operation clock and the controls on top, the timeline at the
## bottom (deaths red, hits on the squad orange, notes yellow; click or drag to
## go there), and on the right the log (click a line to go there), the notes
## and the selected man (click a figure): what he was doing, his plan and why,
## his team, health and stress at that moment.
##
## Notes go at the current time (and on the selected man, if any) and are saved
## at once with the write-up (Replay.save_notes).
##
## Keys: Space play / pause, , and . back and on 5 s, [ and ] speed, N a note,
## F follow the selected man, Esc back.

const SPEEDS: Array[float] = [0.25, 0.5, 1.0, 2.0, 4.0]
const SEEK := 5.0
## A click this close (px) to a figure selects it.
const PICK := 40.0
const LOG_COLORS := {
	"death": Color(1.0, 0.45, 0.4), "hit": Color(1.0, 0.7, 0.4), "custody": Color(0.6, 0.85, 1.0),
	"speech": Color(0.78, 0.78, 0.78), "order": Color(0.7, 1.0, 0.65), "info": Color(1.0, 1.0, 0.7),
}

var _mission: Node3D
var _replay: Replay
var _t := 0.0
var _playing := true
var _speed := 2
var _puppets: Array[Puppet] = []
var _selected: Puppet
var _door_nodes: Array = []
var _door_shown: Array[int] = []
var _shot_cursor := 0
var _event_cursor := 0
var _burst_cursor := 0
var _sound_cursor := 0
var _voice_cursor := 0
var _log_shown := -1

var _clock_label: Label
var _play_button: Button
var _speed_label: Label
var _timeline: Timeline
var _log: ItemList
var _show_speech: CheckBox
var _notes: ItemList
var _note_edit: TextEdit
var _note_button: Button
var _unit_text: RichTextLabel
var _saved_label: Label
var _tabs: TabContainer


## One recorded unit on screen.
class Puppet:
	var index := 0
	var info: Dictionary
	var root := Node3D.new()
	var model: UnitModel
	var ring: MeshInstance3D
	var tag: Label3D
	var has_gun := false
	var weapon_id := ""
	var down := false


func setup(mission: Node3D, replay: Replay) -> void:
	_mission = mission
	_replay = replay
	process_mode = Node.PROCESS_MODE_ALWAYS
	for transform: Transform3D in replay.meta.get("vans", []):
		var van: Node3D = VanDrop.VAN.instantiate()
		mission.add_child(van)
		van.global_transform = transform
	_match_doors()
	for i in replay.units.size():
		_puppets.append(_make_puppet(i))
	_build_ui(mission.get_node("UI"))
	# Start where the squad does, a moment before the action.
	_seek(0.0)
	var operators: Array = _puppets.filter(func(p: Puppet) -> bool: return int(p.info.team) == Unit.Team.OPERATORS)
	if not operators.is_empty():
		mission.camera_rig.global_position = operators[0].root.global_position
	_set_speed(_speed)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


# --- Puppets -------------------------------------------------------------------

func _make_puppet(index: int) -> Puppet:
	var puppet := Puppet.new()
	puppet.index = index
	puppet.info = _replay.units[index]
	puppet.root.name = "Puppet%d" % index
	_mission.add_child(puppet.root)
	var color: Color = Unit.TEAM_COLORS[int(puppet.info.team)]
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.42
	mesh.bottom_radius = 0.42
	mesh.height = 0.01
	mesh.radial_segments = 20
	disc.mesh = mesh
	disc.position.y = 0.025
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, 0.35)
	disc.material_override = material
	puppet.root.add_child(disc)
	puppet.ring = MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.48
	ring_mesh.outer_radius = 0.56
	puppet.ring.mesh = ring_mesh
	puppet.ring.position.y = 0.04
	var ring_material := StandardMaterial3D.new()
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_material.albedo_color = Color(1.0, 1.0, 0.5)
	puppet.ring.material_override = ring_material
	puppet.ring.visible = false
	puppet.root.add_child(puppet.ring)
	puppet.tag = Label3D.new()
	puppet.tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	puppet.tag.no_depth_test = true
	puppet.tag.fixed_size = true
	puppet.tag.pixel_size = 0.0012
	puppet.tag.font_size = 20
	puppet.tag.outline_size = 6
	puppet.tag.position.y = 2.15
	puppet.tag.modulate = color.lightened(0.5)
	puppet.root.add_child(puppet.tag)
	_build_model(puppet, _replay.value(index, int(puppet.info.first), Replay.Field.FLAGS))
	return puppet


## (Re)builds the figure: with its guns if it had one out at this point
## (a hidden gun shows when it was drawn).
func _build_model(puppet: Puppet, flags: float) -> void:
	if puppet.model:
		puppet.model.queue_free()
	var kit := Loadout.new()
	puppet.has_gun = not is_nan(flags) and int(flags) & Replay.Flag.GUN != 0
	var kit_ids: Dictionary = puppet.info.kit
	for slot: String in ["primary", "secondary", "armor", "helmet"]:
		var id := String(kit_ids.get(slot, ""))
		if id.is_empty() or (not puppet.has_gun and slot in ["primary", "secondary"]):
			continue
		var item := ItemCatalog.get_item(StringName(id))
		if item:
			kit.set(slot, item)
	var model := UnitModel.new()
	model.skin_override = puppet.info.skin
	model.blue_guns = bool(_replay.meta.get("training", false))
	model.build(int(puppet.info.preset), kit, String(puppet.info.look))
	puppet.root.add_child(model)
	puppet.model = model
	puppet.weapon_id = ""
	puppet.down = false


func _place(puppet: Puppet, sample: int, along: float) -> void:
	var r := _replay
	var i := puppet.index
	var x := r.value(i, sample, Replay.Field.X)
	if is_nan(x):
		puppet.root.visible = false
		return
	var next := sample + 1 if not is_nan(r.value(i, sample + 1, Replay.Field.X)) else sample
	var a := Vector3(x, r.value(i, sample, Replay.Field.Y), r.value(i, sample, Replay.Field.Z))
	var b := Vector3(r.value(i, next, Replay.Field.X), r.value(i, next, Replay.Field.Y), r.value(i, next, Replay.Field.Z))
	var flags := int(r.value(i, sample, Replay.Field.FLAGS))
	puppet.root.visible = flags & Replay.Flag.SHOWN != 0
	puppet.root.global_position = a.lerp(b, along)
	puppet.root.rotation.y = lerp_angle(r.value(i, sample, Replay.Field.YAW), r.value(i, next, Replay.Field.YAW), along)
	var has_gun := flags & Replay.Flag.GUN != 0
	var pose := int(r.value(i, sample, Replay.Field.POSE))
	var down := pose == UnitModel.Pose.DOWN
	if has_gun != puppet.has_gun or (puppet.down and not down):
		_build_model(puppet, flags)
	var model := puppet.model
	var weapon: Array = Replay.latest(puppet.info.weapons, _t)
	var held: String = weapon[1] if not weapon.is_empty() else ""
	if puppet.has_gun and held != puppet.weapon_id and not held.is_empty():
		puppet.weapon_id = held
		var item := ItemCatalog.get_item(StringName(held)) as WeaponData
		if item:
			model.reveal_gun(item)
	if down and not puppet.down:
		puppet.down = true
		model.go_down(flags & Replay.Flag.ONTO_BACK != 0)
	elif not down:
		model.pose = pose
	model.aim_override = flags & Replay.Flag.RAISED != 0
	model.shown_aim_offset = Vector2(r.value(i, sample, Replay.Field.AIM_X), r.value(i, sample, Replay.Field.AIM_Y)).lerp(
		Vector2(r.value(i, next, Replay.Field.AIM_X), r.value(i, next, Replay.Field.AIM_Y)), along)
	var span := r.times[next] - r.times[sample] if next != sample else 0.0
	var velocity := (b - a) / span if span > 0.0 and _playing else Vector3.ZERO
	velocity.y = 0.0
	var local := model.global_basis.inverse() * velocity
	local.y = 0.0
	model.forced_speed = local.length()
	model.forced_direction = local.normalized() if local.length() > 0.01 else Vector3.FORWARD
	var state: Array = Replay.latest(puppet.info.states, _t)
	var team: String = state[4] if state.size() > 4 else ""
	puppet.tag.text = "%s%s" % [puppet.info.name, ("  ·  " + team) if team else ""] if flags & Replay.Flag.DEAD == 0 else ""


# --- Time ----------------------------------------------------------------------

func _process(delta: float) -> void:
	var before := _t
	if _playing:
		_t = minf(_t + delta, _replay.duration())
		if _t >= _replay.duration():
			_set_playing(false)
	_show(before, _t)


## Puts everything where it was at _t; what happened between `from` and _t
## (playing forward) is shown as it happens.
func _show(from: float, to: float) -> void:
	var at := _replay.sample_at(to)
	for puppet in _puppets:
		_place(puppet, at[0], at[1])
	_show_doors()
	if to > from:
		_fire_between(from, to)
	_clock_label.text = "OPERATION TIME  %s / %s" % [Replay.clock(_t), Replay.clock(_replay.duration())]
	_timeline.at = _t
	_timeline.queue_redraw()
	_follow_log()
	_show_unit()


func _fire_between(from: float, to: float) -> void:
	var shots := _replay.shots
	while _shot_cursor * Replay.SHOT_STRIDE < shots.size() and shots[_shot_cursor * Replay.SHOT_STRIDE] <= to:
		var k := _shot_cursor * Replay.SHOT_STRIDE
		if shots[k] > from:
			Tracer.spawn(self, Vector3(shots[k + 1], shots[k + 2], shots[k + 3]), Vector3(shots[k + 4], shots[k + 5], shots[k + 6]))
		_shot_cursor += 1
	var events := _replay.events
	while _event_cursor < events.size() and float(events[_event_cursor][0]) <= to:
		var event: Array = events[_event_cursor]
		if float(event[0]) > from and event[1] == "speech" and event.size() > 7 and int(event[3]) >= 0:
			var puppet := _puppets[int(event[3])]
			_mission.speech.say(puppet.root, String(event[7]), Unit.TEAM_COLORS[int(puppet.info.team)].lightened(0.55),
				int(event[4]), float(event[5]), int(event[6]))
		_event_cursor += 1
	var sounds := _replay.sounds
	while _sound_cursor < sounds.size() and float(sounds[_sound_cursor][0]) <= to:
		var sound: Array = sounds[_sound_cursor]
		if float(sound[0]) > from:
			Sfx.play(_mission, StringName(sound[1]), sound[2], float(sound[3]))
		_sound_cursor += 1
	var voices := _replay.voices
	while _voice_cursor < voices.size() and float(voices[_voice_cursor][0]) <= to:
		var line: Array = voices[_voice_cursor]
		if float(line[0]) > from:
			if line[1] == "hostile":
				GameAudio.play_hostile(int(line[2]), String(line[3]), line[4], float(line[5]))
			else:
				GameAudio.play_call(int(line[2]), String(line[3]), line[4], float(line[5]), int(line[6]), int(line[7]))
		_voice_cursor += 1
	var bursts := _replay.bursts
	while _burst_cursor < bursts.size() and float(bursts[_burst_cursor][0]) <= to:
		var burst: Array = bursts[_burst_cursor]
		if float(burst[0]) > from:
			Flashbang.burst(burst[1], burst[2], float(burst[3]))
		_burst_cursor += 1


func _seek(t: float) -> void:
	_t = clampf(t, 0.0, _replay.duration())
	_mission.speech.clear()
	_shot_cursor = 0
	while _shot_cursor * Replay.SHOT_STRIDE < _replay.shots.size() and _replay.shots[_shot_cursor * Replay.SHOT_STRIDE] <= _t:
		_shot_cursor += 1
	_event_cursor = 0
	while _event_cursor < _replay.events.size() and float(_replay.events[_event_cursor][0]) <= _t:
		_event_cursor += 1
	_sound_cursor = _first_after(_replay.sounds, _t)
	_voice_cursor = _first_after(_replay.voices, _t)
	_burst_cursor = 0
	while _burst_cursor < _replay.bursts.size() and float(_replay.bursts[_burst_cursor][0]) <= _t:
		_burst_cursor += 1
	_show(_t, _t)


## The first row ([t, ...], in time order) after `t`.
static func _first_after(list: Array, t: float) -> int:
	var low := 0
	var high := list.size()
	while low < high:
		var mid := (low + high) / 2
		if float(list[mid][0]) <= t:
			low = mid + 1
		else:
			high = mid
	return low


func _set_playing(on: bool) -> void:
	_playing = on and _t < _replay.duration()
	if on and _t >= _replay.duration():
		_seek(0.0)
		_playing = true
	_play_button.text = "Pause (Space)" if _playing else "Play (Space)"
	Engine.time_scale = SPEEDS[_speed] if _playing else 1.0


func _set_speed(index: int) -> void:
	_speed = clampi(index, 0, SPEEDS.size() - 1)
	_speed_label.text = "x%s" % str(SPEEDS[_speed])
	_set_playing(_playing)


# --- Doors ---------------------------------------------------------------------

## Each recorded door to the door now in that doorway.
func _match_doors() -> void:
	var doors: Array = _mission.get_tree().get_nodes_in_group(&"doors")
	for recorded: Dictionary in _replay.doors:
		var best: Door = null
		for door: Door in doors:
			if door.global_position.distance_to(recorded.pos) < 0.3:
				best = door
		_door_nodes.append(best)
		_door_shown.append(-2)


func _show_doors() -> void:
	for d in _replay.doors.size():
		var door: Door = _door_nodes[d]
		if door == null:
			continue
		var states: Array = _replay.doors[d].states
		var index := -1
		for k in states.size():
			if float(states[k][0]) <= _t:
				index = k
			else:
				break
		if index == _door_shown[d]:
			continue
		_door_shown[d] = index
		if index < 0:
			continue
		var state: PackedFloat32Array = states[index][1]
		for h in door._hinges.size():
			var k := h * 7
			if k + 6 >= state.size():
				break
			var hinge: Node3D = door._hinges[h]
			hinge.position = Vector3(state[k], state[k + 1], state[k + 2])
			hinge.rotation = Vector3(state[k + 3], state[k + 4], state[k + 5])
			hinge.visible = state[k + 6] > 0.5


# --- Input ---------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_set_playing(not _playing)
		return
	var key := event as InputEventKey
	if key and key.pressed and not key.echo:
		match key.keycode:
			KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				_leave()
			KEY_COMMA:
				_seek(_t - SEEK)
			KEY_PERIOD:
				_seek(_t + SEEK)
			KEY_BRACKETLEFT:
				_set_speed(_speed - 1)
			KEY_BRACKETRIGHT:
				_set_speed(_speed + 1)
			KEY_N:
				get_viewport().set_input_as_handled()
				_start_note()
			KEY_F:
				if _selected:
					_mission.camera_rig.follow([_selected.root])
		return
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_pick(click.position)


func _pick(screen: Vector2) -> void:
	var camera: Camera3D = _mission.camera_rig.camera
	var best: Puppet = null
	var best_distance := PICK
	for puppet in _puppets:
		if not puppet.root.visible:
			continue
		var at := camera.unproject_position(puppet.root.global_position + Vector3.UP * 0.9)
		var distance := at.distance_to(screen)
		if distance < best_distance:
			best_distance = distance
			best = puppet
	_select(best)


func _select(puppet: Puppet) -> void:
	if _selected:
		_selected.ring.visible = false
	_selected = puppet
	if puppet:
		puppet.ring.visible = true
		_tabs.current_tab = 2
	_note_button.text = _note_label()
	_show_unit()


func _leave() -> void:
	Engine.time_scale = 1.0
	Replay.watching = null
	var back := Replay.return_scene if Replay.return_scene else PracticeRun.TITLE_SCENE
	get_tree().change_scene_to_file(back)


# --- Screen --------------------------------------------------------------------

func _build_ui(ui: Node) -> void:
	var top := PanelContainer.new()
	top.add_theme_stylebox_override(&"panel", Hud.box(Color(0.02, 0.02, 0.02, 0.82), 6))
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 8)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ui.add_child(top)
	var top_box := VBoxContainer.new()
	top.add_child(top_box)
	var title := Label.new()
	title.text = "REPLAY  ·  %s  ·  %s" % [_replay.meta.get("title", "Mission"), _replay.meta.get("date", "")]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override(&"font_color", Color(0.75, 0.75, 0.75))
	top_box.add_child(title)
	_clock_label = Label.new()
	_clock_label.add_theme_font_size_override(&"font_size", 26)
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_box.add_child(_clock_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 6)
	top_box.add_child(row)
	_add_button(row, "-5 s (,)", func() -> void: _seek(_t - SEEK))
	_play_button = _add_button(row, "Pause (Space)", func() -> void: _set_playing(not _playing))
	_add_button(row, "+5 s (.)", func() -> void: _seek(_t + SEEK))
	_add_button(row, "Slower ([)", func() -> void: _set_speed(_speed - 1))
	_speed_label = Label.new()
	row.add_child(_speed_label)
	_add_button(row, "Faster (])", func() -> void: _set_speed(_speed + 1))
	_add_button(row, "Back (Esc)", _leave)

	_timeline = Timeline.new()
	_timeline.replay = _replay
	_timeline.seek = _seek
	_timeline.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_timeline.offset_top = -46
	_timeline.offset_bottom = -12
	_timeline.offset_left = 16
	_timeline.offset_right = -436
	ui.add_child(_timeline)

	var side := PanelContainer.new()
	side.add_theme_stylebox_override(&"panel", Hud.box(Color(0.02, 0.02, 0.02, 0.85), 6))
	side.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = -420
	side.offset_right = -8
	side.offset_top = 8
	side.offset_bottom = -8
	ui.add_child(side)
	_tabs = TabContainer.new()
	side.add_child(_tabs)

	var log_box := VBoxContainer.new()
	log_box.name = "Log"
	_tabs.add_child(log_box)
	_show_speech = CheckBox.new()
	_show_speech.text = "Show speech"
	_show_speech.button_pressed = true
	_show_speech.toggled.connect(func(_on: bool) -> void: _fill_log())
	log_box.add_child(_show_speech)
	_log = ItemList.new()
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_font_size_override(&"font_size", 13)
	_log.item_clicked.connect(func(index: int, _at: Vector2, _button: int) -> void:
		_seek(float(_replay.events[int(_log.get_item_metadata(index))][0]) - 1.5))
	log_box.add_child(_log)
	_fill_log()

	var notes_box := VBoxContainer.new()
	notes_box.name = "Notes"
	_tabs.add_child(notes_box)
	var notes_help := Label.new()
	notes_help.text = "What went wrong, and what they should have done.\nA note goes at the current time (and on the selected man)."
	notes_help.autowrap_mode = TextServer.AUTOWRAP_WORD
	notes_help.add_theme_color_override(&"font_color", Color(0.75, 0.75, 0.75))
	notes_box.add_child(notes_help)
	_note_edit = TextEdit.new()
	_note_edit.custom_minimum_size = Vector2(0, 110)
	_note_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_note_edit.placeholder_text = "e.g. Lark stood in the doorway; should have cleared his corner first."
	_note_edit.focus_entered.connect(func() -> void: _set_playing(false))
	notes_box.add_child(_note_edit)
	var note_row := HBoxContainer.new()
	notes_box.add_child(note_row)
	_note_button = _add_button(note_row, _note_label(), _add_note)
	_add_button(note_row, "Delete selected", func() -> void:
		var picked := _notes.get_selected_items()
		if not picked.is_empty():
			_replay.remove_note(picked[0])
			_fill_notes())
	_notes = ItemList.new()
	_notes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_notes.item_clicked.connect(func(index: int, _at: Vector2, _button: int) -> void:
		_seek(float(_replay.notes[index].t) - 1.0))
	notes_box.add_child(_notes)
	_saved_label = Label.new()
	_saved_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_saved_label.add_theme_font_size_override(&"font_size", 11)
	_saved_label.add_theme_color_override(&"font_color", Color(0.6, 0.6, 0.6))
	_saved_label.text = "Saved with the write-up: %s" % _replay.path(".md")
	notes_box.add_child(_saved_label)
	_fill_notes()

	_unit_text = RichTextLabel.new()
	_unit_text.name = "Selected"
	_unit_text.bbcode_enabled = true
	_unit_text.add_theme_font_size_override(&"normal_font_size", 13)
	_unit_text.add_theme_font_size_override(&"bold_font_size", 14)
	_tabs.add_child(_unit_text)

	var help := Label.new()
	help.text = "Click a figure to see what he was doing.  Space play/pause  ,/. 5 s  [ ] speed  N note  F follow  WASD/QE camera"
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	help.offset_top = -70
	help.offset_left = 16
	help.add_theme_color_override(&"font_color", Color(0.8, 0.8, 0.8))
	help.add_theme_constant_override(&"outline_size", 6)
	help.add_theme_color_override(&"font_outline_color", Color.BLACK)
	ui.add_child(help)


func _add_button(row: Container, text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	row.add_child(button)
	return button


func _fill_log() -> void:
	_log.clear()
	_log_shown = -1
	for i in _replay.events.size():
		var event: Array = _replay.events[i]
		if event[1] == "speech" and not _show_speech.button_pressed:
			continue
		var index := _log.add_item(_replay.event_line(event))
		_log.set_item_metadata(index, i)
		_log.set_item_custom_fg_color(index, LOG_COLORS.get(event[1], Color.WHITE))


## Keeps the log on the latest line at or before now.
func _follow_log() -> void:
	var latest := -1
	for row in _log.item_count:
		if float(_replay.events[int(_log.get_item_metadata(row))][0]) <= _t:
			latest = row
		else:
			break
	if latest != _log_shown:
		_log_shown = latest
		if latest >= 0:
			_log.select(latest)
			_log.ensure_current_is_visible()
		else:
			_log.deselect_all()


func _note_label() -> String:
	return "Add note at %s%s (N)" % [Replay.clock(_t), (" on " + _selected.info.name) if _selected else ""]


func _start_note() -> void:
	_tabs.current_tab = 1
	_set_playing(false)
	_note_edit.grab_focus()


func _add_note() -> void:
	var text := _note_edit.text.strip_edges()
	if text.is_empty():
		_start_note()
		return
	_replay.add_note(_t, text, _selected.info.name if _selected else "")
	_note_edit.text = ""
	_note_edit.release_focus()
	_fill_notes()


func _fill_notes() -> void:
	_notes.clear()
	for note: Dictionary in _replay.notes:
		var who := String(note.get("unit", ""))
		_notes.add_item("%s%s  %s" % [Replay.clock(float(note.t)), (" (%s)" % who) if who else "", note.text])
	_timeline.queue_redraw()


func _show_unit() -> void:
	if _note_button:
		_note_button.text = _note_label()
	if _unit_text == null:
		return
	if _selected == null:
		_unit_text.text = "Click a figure to see what he was doing and why."
		return
	var i := _selected.index
	var at := _replay.sample_at(_t)
	var lines := PackedStringArray()
	lines.append("[b]%s[/b]  (%s)" % [_selected.info.name, "operator" if int(_selected.info.team) == Unit.Team.OPERATORS else "hostile"])
	var health := _replay.value(i, at[0], Replay.Field.HEALTH)
	var flags := int(_replay.value(i, at[0], Replay.Field.FLAGS))
	if is_nan(health):
		lines.append("Not there yet.")
	else:
		lines.append("Health %d%%   stress %d%s" % [roundi(health * 100.0), roundi(_replay.value(i, at[0], Replay.Field.STRESS)),
			"   [color=#f66]dead[/color]" if flags & Replay.Flag.DEAD else "   [color=#fa6]down[/color]" if flags & Replay.Flag.DOWN else ""])
	var state: Array = Replay.latest(_selected.info.states, _t)
	if not state.is_empty():
		if state.size() > 4 and state[4] != "":
			lines.append("Team: %s" % state[4])
		lines.append("Doing: %s" % state[1])
		lines.append("Plan: %s" % state[2])
		lines.append("Why: %s" % state[3])
	var weapon: Array = Replay.latest(_selected.info.weapons, _t)
	if not weapon.is_empty() and weapon[1] != "":
		var item := ItemCatalog.get_item(StringName(weapon[1]))
		lines.append("Gun: %s" % (item.display_name if item else weapon[1]))
	lines.append("")
	lines.append("[b]Before this[/b]")
	var states: Array = _selected.info.states
	var shown := 0
	for k in range(states.size() - 1, -1, -1):
		if float(states[k][0]) > _t:
			continue
		lines.append("%s  %s · %s" % [Replay.clock(float(states[k][0])), states[k][1], states[k][2]])
		shown += 1
		if shown >= 12:
			break
	_unit_text.text = "\n".join(lines)


## The bar along the bottom: where we are, the deaths, hits on the squad and
## the notes. Click or drag to go there.
class Timeline:
	extends Control

	var replay: Replay
	var seek: Callable
	var at := 0.0
	var _dragging := false

	func _gui_input(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button and button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
			if button.pressed:
				seek.call(_time_at(button.position.x))
			accept_event()
		elif event is InputEventMouseMotion and _dragging:
			seek.call(_time_at((event as InputEventMouseMotion).position.x))
			accept_event()

	func _time_at(x: float) -> float:
		return clampf(x / maxf(size.x, 1.0), 0.0, 1.0) * replay.duration()

	func _x(t: float) -> float:
		return t / maxf(replay.duration(), 0.01) * size.x

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.02, 0.8))
		var bar := Rect2(0, size.y * 0.4, size.x, size.y * 0.2)
		draw_rect(bar, Color(0.3, 0.3, 0.3))
		draw_rect(Rect2(bar.position, Vector2(_x(at), bar.size.y)), Color(0.45, 0.6, 0.8))
		for event: Array in replay.events:
			var kind: String = event[1]
			var color := Color.TRANSPARENT
			if kind == "death":
				color = Color(1.0, 0.3, 0.3)
			elif kind == "hit" and int(event[3]) >= 0 and int(replay.units[int(event[3])].team) == Unit.Team.OPERATORS:
				color = Color(1.0, 0.65, 0.3)
			if color.a > 0.0:
				var x := _x(float(event[0]))
				draw_line(Vector2(x, size.y * 0.15), Vector2(x, size.y * 0.85), color, 2.0)
		for note: Dictionary in replay.notes:
			var x := _x(float(note.t))
			draw_rect(Rect2(x - 3, 0, 6, size.y * 0.3), Color(1.0, 0.9, 0.3))
		var here := _x(at)
		draw_line(Vector2(here, 0), Vector2(here, size.y), Color.WHITE, 2.0)
