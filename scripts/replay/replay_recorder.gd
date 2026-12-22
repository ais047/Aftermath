class_name ReplayRecorder
extends Node
## Records the mission it's under into a Replay: every unit Replay.RATE times a
## second on the operation clock (where, which way, pose, gun up, health,
## stress), what each is doing and why when it changes, the doors' leaves, and
## the moments in between: shots (WeaponHandler calls shot()), hits, deaths,
## custody, speech (it joins the `speech` group, so it hears every
## Unit.shout), orders (AiCommander and SquadCommand call log_line()) and
## bursts of light. Saved when the mission ends or is left.
##
## Off in headless runs (tests, the campaign sim) unless `headless_too`.

## The recorder of the mission being played, if any.
static var current: ReplayRecorder
static var headless_too := false

var replay := Replay.new()
var saved := false

var _mission: Node3D
var _units: Array[Unit] = []
var _next := 0.0
var _last_state := {}
var _last_weapon := {}
var _doors: Array[Door] = []
var _door_last: Array = []


## Starts recording; the level's doors must be built.
func setup(mission: Node3D, house: Dictionary) -> void:
	_mission = mission
	current = self
	process_physics_priority = 100
	add_to_group(&"speech")
	var stamp := Time.get_datetime_string_from_system().replace("T", "_").replace(":", "-")
	replay.id = "%s_%s" % [stamp, mission.scene_file_path.get_file().get_basename()]
	replay.meta = {
		title = mission._title, scene = mission.scene_file_path, house = house,
		posture = Posture.display_name(mission.posture), date = Time.get_datetime_string_from_system().replace("T", " "),
		practice = mission._practice != null,
		training = mission.training,
		vans = _vans(),
	}
	for door: Door in mission.get_tree().get_nodes_in_group(&"doors"):
		_doors.append(door)
		_door_last.append(PackedFloat32Array())
		replay.doors.append({pos = door.global_position, states = []})


func _exit_tree() -> void:
	if not saved:
		finish("")
	if current == self:
		current = null


## Stops and saves (once). `result` goes in the header and the write-up.
func finish(result: String) -> void:
	if saved:
		return
	saved = true
	if replay.times.size() < 2:
		return
	_sample()
	replay.meta.result = result
	log_line("Operation over%s" % ((": " + result.get_slice("\n", 0)) if result else ""))
	replay.save()


func _physics_process(_delta: float) -> void:
	if saved or _mission._finished:
		return
	if _mission.op_time >= _next:
		_next = _mission.op_time + 1.0 / Replay.RATE
		_sample()


func _now() -> float:
	return _mission.op_time if _mission else 0.0


func _sample() -> void:
	for unit: Unit in _mission.operators + _mission.hostiles:
		if is_instance_valid(unit) and unit not in _units:
			_add(unit)
	replay.times.append(_now())
	for i in _units.size():
		var unit := _units[i]
		var frame: PackedFloat32Array = replay.frames[i]
		if not is_instance_valid(unit) or not unit.is_inside_tree():
			# Gone (left the map): last place, hidden.
			var last := frame.slice(frame.size() - Replay.STRIDE) if frame.size() >= Replay.STRIDE else PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
			last[Replay.Field.FLAGS] = 0.0
			frame.append_array(last)
			replay.frames[i] = frame
			continue
		var flags := 0
		if unit.is_visible_in_tree():
			flags |= Replay.Flag.SHOWN
		if unit.weapon.readiness > 0.5:
			flags |= Replay.Flag.RAISED
		if unit.is_dead:
			flags |= Replay.Flag.DEAD
		if unit.model and unit.model._gun != null:
			flags |= Replay.Flag.GUN
		if unit.is_down():
			flags |= Replay.Flag.DOWN
		if unit.model and unit.model._fall_way > 0.0:
			flags |= Replay.Flag.ONTO_BACK
		var at := unit.global_position
		var off := unit.weapon.aim_offset() if unit.weapon.weapon else Vector2.ZERO
		frame.append_array([at.x, at.y, at.z, unit.model.global_rotation.y if unit.model else 0.0, unit.model.pose if unit.model else 0,
			flags, unit.health / unit.max_health, unit.nerve.stress, off.x, off.y])
		replay.frames[i] = frame
		_note_state(i, unit)
	for d in _doors.size():
		var door := _doors[d]
		if not is_instance_valid(door):
			continue
		var state := PackedFloat32Array()
		for hinge: Node3D in door._hinges:
			state.append_array([hinge.position.x, hinge.position.y, hinge.position.z, hinge.rotation.x, hinge.rotation.y, hinge.rotation.z,
				1.0 if hinge.visible else 0.0])
		if state != _door_last[d]:
			_door_last[d] = state
			replay.doors[d].states.append([_now(), state])


func _add(unit: Unit) -> void:
	var index := _units.size()
	_units.append(unit)
	var kit := {}
	if unit.loadout:
		for slot: String in ["primary", "secondary", "armor", "helmet"]:
			var item: ItemData = unit.loadout.get(slot)
			kit[slot] = String(item.id) if item else ""
	var unit_name := unit.data.callsign if unit.data else "Unit"
	if unit.team == Unit.Team.HOSTILES:
		unit_name = "%s %d" % [unit_name, _mission.hostiles.find(unit) + 1]
	replay.units.append({
		name = unit_name, team = unit.team, preset = unit.model.preset if unit.model else 0,
		look = unit.model._body if unit.model else "", skin = unit.model.skin if unit.model else Color.WHITE,
		kit = kit, first = replay.times.size(), states = [], weapons = [],
	})
	replay.frames.append(PackedFloat32Array())
	unit.died.connect(func(_victim: Unit, killer: Unit) -> void: _on_died.call_deferred(killer, unit))
	unit.custody_changed.connect(_on_custody)


func _note_state(index: int, unit: Unit) -> void:
	var mind := unit.brain.mind if unit.brain else null
	var plan: String = Mind.NAMES.get(mind.plan, "?") if mind else "-"
	var reason: String = mind.reason if mind else ""
	var activity := unit.activity()
	var team := unit.fire_team.name if unit.fire_team else ""
	var key := "|".join([activity, plan, reason, team])
	if _last_state.get(unit, "") != key:
		_last_state[unit] = key
		replay.units[index].states.append([_now(), activity, plan, reason, team])
	var held: String = String(unit.weapon.weapon.id) if unit.weapon.weapon else ""
	if _last_weapon.get(unit, "-") != held:
		_last_weapon[unit] = held
		replay.units[index].weapons.append([_now(), held])


func _index(unit: Unit) -> int:
	return _units.find(unit) if unit else -1


func _name(unit: Unit) -> String:
	var i := _index(unit)
	return replay.units[i].name if i >= 0 else (unit.data.callsign if unit and unit.data else "someone")


## A line in the log.
func log_line(text: String, unit: Unit = null, kind := "info") -> void:
	replay.events.append([_now(), kind, text, _index(unit)])


## A round fired (WeaponHandler._release): the tracer, and the hit if any.
static func shot(shooter: Unit, from: Vector3, to: Vector3, struck: Unit, zone: int) -> void:
	if current == null or current.saved:
		return
	current.replay.shots.append_array([current._now(), from.x, from.y, from.z, to.x, to.y, to.z])
	if struck:
		current.log_line("%s hit %s in the %s" % [current._name(shooter), current._name(struck),
			String(Wounds.Zone.keys()[zone]).to_lower()], struck, "hit")


## Something worth a line (orders, link-ups), from anywhere.
static func note(text: String, unit: Unit = null, kind := "order") -> void:
	if current and not current.saved:
		current.log_line(text, unit, kind)


## A sound effect (Sfx.play), heard again in the replay.
static func sound(name: StringName, at: Vector3, louder: float) -> void:
	if current and not current.saved:
		current.replay.sounds.append([current._now(), String(name), at, louder])


## A voice line (GameAudio): `delay` (s) after now.
static func voice(delay: float, kind: String, speaker: int, text: String, at: Vector3, pitch: float, priority: int, voice_kind: int) -> void:
	if current and not current.saved:
		current.replay.voices.append([current._now() + delay, kind, speaker, text, at, pitch, priority, voice_kind])


static func burst(at: Vector3, color: Color, energy: float) -> void:
	if current and not current.saved:
		current.replay.bursts.append([current._now(), at, color, energy])


## The speech group's call (Unit.shout).
func say(speaker: Node3D, text: String, _color: Color, priority: int, seconds := 2.5, voice := 0) -> void:
	var unit := speaker as Unit
	if unit == null or saved:
		return
	replay.events.append([_now(), "speech", "%s: \"%s\"%s" % [_name(unit), text, _voice_tag(voice)], _index(unit), priority, seconds, voice, text])


func _voice_tag(voice: int) -> String:
	match voice:
		SpeechLayer.Voice.WHISPER:
			return " (whispered)"
		SpeechLayer.Voice.RADIO:
			return " (radio)"
		SpeechLayer.Voice.SHOUT:
			return " (shouted)"
	return ""


func hush(_speaker: Node3D) -> void:
	pass


## Deferred: the cause is set as he dies.
func _on_died(killer: Object, unit: Object) -> void:
	if not is_instance_valid(unit):
		return
	if not is_instance_valid(killer):
		killer = null
	var line := "%s died: %s" % [_name(unit), unit.cause_of_death] if unit.cause_of_death else \
		"%s died%s" % [_name(unit), (" (%s)" % _name(killer)) if killer else ""]
	log_line(line, unit, "death")


func _on_custody(unit: Unit) -> void:
	log_line("%s: %s" % [_name(unit), String(Unit.Custody.keys()[unit.custody]).to_lower().replace("_", " ")], unit, "custody")


func _vans() -> Array:
	var result: Array = []
	if _mission._vans:
		for van: Node3D in _mission._vans.vans:
			if is_instance_valid(van):
				result.append(van.global_transform)
	return result
