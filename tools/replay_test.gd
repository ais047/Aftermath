extends SceneTree
## Records a MOUT run under the AI commander, then watches it back:
## - the replay is saved, loads again, and has everyone, shots, speech, orders
##   and the sound;
## - its last sample is where each operator really ended up;
## - a note goes in the write-up with what happened around it;
## - watching it, the puppets stand where the units were at that time.
## Removes the files it made.
##   godot4 --headless --fixed-fps 60 -s tools/replay_test.gd

const LIMIT := 150.0

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var replay_script = load("res://scripts/replay/replay.gd")
	load("res://scripts/replay/replay_recorder.gd").headless_too = true
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	gs.tutorial_done = true
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.squad_size = 4
	practice.hostile_count = 3
	practice.seed_override = 7
	var scene := "res://scenes/mission/maps/mout_house.tscn"
	var mission = load(scene).instantiate()
	root.add_child(mission)
	await mission.started
	await process_frame
	_expect(mission.recorder != null, "the mission is recorded")
	var clock := 0.0
	while clock < LIMIT and not mission._finished:
		await physics_frame
		clock += 1.0 / 60.0
	var ends := {}
	for unit in mission.operators:
		ends[unit.data.callsign] = unit.global_position
	var op_time: float = mission.op_time
	if not mission._finished:
		mission.recorder.finish("cut off")
	var id: String = mission.recorder.replay.id
	print("REPLAY %s: op time %.1f s, finished %s" % [id, op_time, mission._finished])
	mission.queue_free()
	await process_frame

	var replay = replay_script.load_id(id)
	_expect(replay != null, "it loads back")
	if replay == null:
		_end(replay_script, id)
		return
	var kinds := {}
	for event: Array in replay.events:
		kinds[event[1]] = int(kinds.get(event[1], 0)) + 1
	print("  %d units, %d samples over %s, %d shots, %d doors, events %s" % [replay.units.size(), replay.times.size(),
		replay_script.clock(replay.duration()), replay.shots.size() / replay_script.SHOT_STRIDE, replay.doors.size(), kinds])
	_expect(replay.units.size() == 7, "it has the 4 operators and 3 gunmen")
	_expect(absf(replay.duration() - op_time) < 0.5, "its length is the operation time")
	_expect(replay.shots.size() > 0 and kinds.has("speech") and kinds.has("order"), "it has shots, speech and orders")
	var guns: int = replay.sounds.filter(func(row: Array) -> bool: return String(row[1]) in ["pistol", "smg", "carbine", "shotgun"]).size()
	_expect(guns > 0 and replay.voices.size() > 0, "it has the sound: %d effects (%d gunshots), %d voice lines" % [replay.sounds.size(), guns, replay.voices.size()])
	var last: int = replay.times.size() - 1
	var worst := 0.0
	for i in replay.units.size():
		var unit: Dictionary = replay.units[i]
		if ends.has(unit.name):
			var at := Vector3(replay.value(i, last, 0), replay.value(i, last, 1), replay.value(i, last, 2))
			worst = maxf(worst, at.distance_to(ends[unit.name]))
	_expect(worst < 0.3, "the last sample is where they ended up (off by %.2f m)" % worst)
	var note_at: float = replay.duration() * 0.5
	replay.add_note(note_at, "Test note: should have held the corner.", replay.units[0].name)
	var md := FileAccess.get_file_as_string(replay.path(".md"))
	_expect("should have held the corner" in md and "Around then:" in md and "## Log" in md, "the note is in the write-up")

	# Watch it.
	replay_script.watching = replay
	var watching = load(scene).instantiate()
	root.add_child(watching)
	var viewer: Node = null
	for i in 120:
		await process_frame
		viewer = watching.find_child("ReplayViewer*", false, false)
		for child in watching.get_children():
			if child.get_script() and child.get_script().get_global_name() == &"ReplayViewer":
				viewer = child
		if viewer:
			break
	_expect(viewer != null, "the viewer opens")
	if viewer:
		viewer._seek(note_at)
		viewer._playing = false
		await process_frame
		var sample: Array = replay.sample_at(note_at)
		var off := 0.0
		for puppet in viewer._puppets:
			var x: float = replay.value(puppet.index, sample[0], 0)
			if is_nan(x):
				continue
			var want := Vector3(x, replay.value(puppet.index, sample[0], 1), replay.value(puppet.index, sample[0], 2))
			var next := Vector3(replay.value(puppet.index, sample[0] + 1, 0), replay.value(puppet.index, sample[0] + 1, 1), replay.value(puppet.index, sample[0] + 1, 2))
			if is_nan(next.x):
				next = want
			off = maxf(off, puppet.root.global_position.distance_to(want.lerp(next, sample[1])))
		_expect(off < 0.05, "the puppets stand where the units were (off by %.3f m)" % off)
		var doors: int = viewer._door_nodes.filter(func(d) -> bool: return d != null).size()
		_expect(doors == replay.doors.size(), "every recorded door is found in the level (%d of %d)" % [doors, replay.doors.size()])
		viewer._seek(replay.duration())
		viewer._seek(0.0)
		await process_frame
	replay_script.watching = null
	watching.queue_free()
	await process_frame
	_end(replay_script, id)


func _end(replay_script, id: String) -> void:
	for extension in [".replay", ".md", ".notes.json"]:
		DirAccess.remove_absolute(replay_script.folder().path_join(id + extension))
	print("REPLAY TEST %s" % ("FAILED" if _failed else "OK"))
	quit(1 if _failed else 0)


func _expect(condition: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if condition else "FAIL", what])
	if not condition:
		_failed = true
