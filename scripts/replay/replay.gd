class_name Replay
extends RefCounted
## A recorded mission: where everyone was and what they were doing, sampled
## RATE times a second on the operation clock (Mission.op_time), plus what
## happened in between (shots, hits, deaths, speech, orders, doors). Recorded by
## ReplayRecorder, watched in ReplayViewer, which puts puppets (bare UnitModels)
## where the units were.
##
## Saved in folder(): the project's replays/ when run from the editor (so the
## notes can be read next to the code), else user://replays. Each replay is
## `<id>.replay` (header then body, compressed), with the player's notes in
## `<id>.notes.json` and a readable write-up in `<id>.md` (notes with what
## happened around them, then the whole log, all timestamped).

const VERSION := 2
## Samples a second.
const RATE := 10.0
## Floats per unit per sample.
const STRIDE := 10
## AIM_X, AIM_Y: where the muzzle pointed off the aim (sway and kick, radians).
enum Field { X, Y, Z, YAW, POSE, FLAGS, HEALTH, STRESS, AIM_X, AIM_Y }
enum Flag { SHOWN = 1, RAISED = 2, DEAD = 4, GUN = 8, DOWN = 16, ONTO_BACK = 32 }
## Floats per shot: time, from, to.
const SHOT_STRIDE := 7
## Replays kept; older ones go unless they have notes.
const KEEP := 40
## The write-up lists what happened this long (s) either side of a note.
const AROUND_NOTE := 8.0

## The replay being watched: Mission._ready builds the viewer instead of the
## mission when this is set. And the scene to go back to afterwards.
static var watching: Replay
static var return_scene := ""

var id := ""
## title, scene, house ({seed, size, stash} for a generated house), posture,
## date, duration, result, practice, training (blue guns and paint).
var meta := {}
## Per unit: name, team, preset, look, skin, kit {primary, secondary, armor,
## helmet}, first (sample index it appears at), states [[t, activity, plan,
## reason, fire team]], weapons [[t, id]].
var units: Array = []
var times := PackedFloat32Array()
## Per unit, STRIDE floats a sample from its first sample on.
var frames: Array = []
var shots := PackedFloat32Array()
## Per door: pos, states [[t, PackedFloat32Array of its leaves: position,
## rotation, shown]].
var doors: Array = []
## [t, kind, text, unit index (-1: none)]. Kinds: hit, death, custody, speech
## (then priority, seconds, voice and the words alone), order, info.
var events: Array = []
## Bursts of light (flashbangs, charges): [t, position, colour, energy].
var bursts: Array = []
## Sound effects [t, name, position, dB louder] and voice lines [t, kind
## ("call" or "hostile"), speaker, words, position, pitch, priority, voice]:
## played again as they were (Sfx.play, GameAudio.play_call / play_hostile).
var sounds: Array = []
var voices: Array = []
## {t, text, unit (name or "")}.
var notes: Array = []


func duration() -> float:
	return times[-1] if not times.is_empty() else 0.0


## The sample at or before `t`, and how far (0..1) toward the next.
func sample_at(t: float) -> Array:
	if times.size() < 2:
		return [0, 0.0]
	var i := clampi(times.bsearch(t, true) - 1, 0, times.size() - 2)
	var span := times[i + 1] - times[i]
	return [i, clampf((t - times[i]) / span, 0.0, 1.0) if span > 0.0 else 0.0]


## A unit's frame value at sample `i`, or NAN before it appears.
func value(unit: int, i: int, field: Field) -> float:
	var at: int = i - int(units[unit].first)
	var data: PackedFloat32Array = frames[unit]
	if at < 0 or (at + 1) * STRIDE > data.size():
		return NAN
	return data[at * STRIDE + field]


## The last entry of `list` ([t, ...] rows) at or before `t`, or [].
static func latest(list: Array, t: float) -> Array:
	var low := 0
	var high := list.size()
	while low < high:
		var mid := (low + high) / 2
		if float(list[mid][0]) <= t:
			low = mid + 1
		else:
			high = mid
	return list[low - 1] if low > 0 else []


static func clock(t: float) -> String:
	var whole := maxi(0, floori(t))
	return "%d:%02d" % [whole / 60, whole % 60]


# --- Files ---------------------------------------------------------------------

static func folder() -> String:
	var dir := ProjectSettings.globalize_path("res://replays" if OS.has_feature("editor") else "user://replays")
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
		# Not game assets: Godot leaves the folder alone.
		FileAccess.open(dir.path_join(".gdignore"), FileAccess.WRITE)
	return dir


func path(extension: String) -> String:
	return folder().path_join(id + extension)


func save() -> bool:
	var file := FileAccess.open_compressed(path(".replay"), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		push_warning("Replay: can't write %s" % path(".replay"))
		return false
	meta.version = VERSION
	meta.duration = duration()
	file.store_var(meta)
	file.store_var({units = units, times = times, frames = frames, shots = shots, doors = doors, events = events, bursts = bursts, sounds = sounds, voices = voices})
	file.close()
	save_notes()
	_prune()
	return true


## The header alone (for the list), or {} if it isn't a replay.
static func read_meta(file_path: String) -> Dictionary:
	var file := FileAccess.open_compressed(file_path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return {}
	var header: Variant = file.get_var()
	return header if header is Dictionary and int(header.get("version", 0)) == VERSION else {}


static func load_id(replay_id: String) -> Replay:
	var replay := Replay.new()
	replay.id = replay_id
	var file := FileAccess.open_compressed(replay.path(".replay"), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return null
	var header: Variant = file.get_var()
	var body: Variant = file.get_var()
	if not header is Dictionary or not body is Dictionary or int(header.get("version", 0)) != VERSION:
		return null
	replay.meta = header
	replay.units = body.units
	replay.times = body.times
	replay.frames = body.frames
	replay.shots = body.shots
	replay.doors = body.doors
	replay.events = body.events
	replay.bursts = body.bursts
	replay.sounds = body.get("sounds", [])
	# Voices can be recorded ahead of time (a delayed answer): in time order.
	replay.voices = body.get("voices", [])
	replay.voices.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var notes_file := FileAccess.open(replay.path(".notes.json"), FileAccess.READ)
	if notes_file:
		var parsed: Variant = JSON.parse_string(notes_file.get_as_text())
		if parsed is Array:
			replay.notes = parsed
	return replay


## Every saved replay, newest first: [{id, meta}].
static func list() -> Array:
	var result: Array = []
	var dir := folder()
	for file_name in DirAccess.get_files_at(dir):
		if file_name.ends_with(".replay"):
			var header := read_meta(dir.path_join(file_name))
			if not header.is_empty():
				result.append({id = file_name.get_basename(), meta = header})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id > b.id)
	return result


func add_note(t: float, text: String, unit_name: String) -> void:
	notes.append({t = t, text = text, unit = unit_name})
	notes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
	save_notes()


func remove_note(index: int) -> void:
	if index >= 0 and index < notes.size():
		notes.remove_at(index)
		save_notes()


## The notes, and the write-up (always: it has the log too).
func save_notes() -> void:
	if not notes.is_empty() or FileAccess.file_exists(path(".notes.json")):
		var file := FileAccess.open(path(".notes.json"), FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(notes, "\t"))
	var md := FileAccess.open(path(".md"), FileAccess.WRITE)
	if md:
		md.store_string(write_up())


## The readable record: the mission, the notes (each with what happened around
## it) and the whole log.
func write_up() -> String:
	var lines := PackedStringArray()
	lines.append("# Replay: %s" % meta.get("title", "Mission"))
	lines.append("")
	lines.append("- Recorded: %s" % meta.get("date", "?"))
	lines.append("- Operation time: %s" % clock(float(meta.get("duration", duration()))))
	if meta.get("posture", "") != "":
		lines.append("- Tempo: %s" % meta.posture)
	if meta.get("result", "") != "":
		lines.append("- Result: %s" % String(meta.result).replace("\n", " "))
	var squad := PackedStringArray()
	for unit: Dictionary in units:
		if int(unit.team) == Unit.Team.OPERATORS:
			squad.append(unit.name)
	lines.append("- Squad: %s" % ", ".join(squad))
	lines.append("- Replay file: %s.replay" % id)
	lines.append("")
	lines.append("## Notes")
	lines.append("")
	if notes.is_empty():
		lines.append("None yet.")
	for note: Dictionary in notes:
		var t := float(note.t)
		lines.append("### %s%s" % [clock(t), (" (%s)" % note.unit) if String(note.get("unit", "")) != "" else ""])
		lines.append("")
		lines.append(String(note.text))
		lines.append("")
		lines.append("Around then:")
		lines.append("")
		for event: Array in events:
			if absf(float(event[0]) - t) <= AROUND_NOTE:
				lines.append("- %s" % event_line(event))
		var unit_index := unit_named(String(note.get("unit", "")))
		if unit_index >= 0:
			var state := latest(units[unit_index].states, t)
			if not state.is_empty():
				lines.append("- (%s at %s: %s, plan %s: %s)" % [note.unit, clock(t), state[1], state[2], state[3]])
		lines.append("")
	lines.append("## Log")
	lines.append("")
	for event: Array in events:
		lines.append("- %s" % event_line(event))
	return "\n".join(lines) + "\n"


func event_line(event: Array) -> String:
	return "%s  %s" % [clock(float(event[0])), event[2]]


func unit_named(unit_name: String) -> int:
	if unit_name.is_empty():
		return -1
	for i in units.size():
		if units[i].name == unit_name:
			return i
	return -1


## Keeps the newest KEEP replays, and any with notes.
static func _prune() -> void:
	var dir := folder()
	var all := list()
	for i in range(KEEP, all.size()):
		var base := dir.path_join(String(all[i].id))
		if not FileAccess.file_exists(base + ".notes.json"):
			DirAccess.remove_absolute(base + ".replay")
			DirAccess.remove_absolute(base + ".md")
