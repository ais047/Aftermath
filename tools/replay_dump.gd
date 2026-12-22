extends SceneTree
## Prints a stretch of a saved replay as text: the header and notes, then every
## STEP seconds where everyone was (x, z), which way they faced, pose, gun up,
## health, stress, team, and what each was doing, his plan and why; the log
## lines in between. For reading a run the player has marked up.
##   godot4 --headless -s tools/replay_dump.gd -- ID|latest [FROM] [TO] [STEP]
## FROM and TO as seconds or m:ss (default: the whole run); STEP in seconds
## (default 1). `-- list` lists the saved replays.

const POSES := ["stand", "cower", "crouch", "surrender", "DOWN", "hurt", "dazed", "reel", "clinch", "held", "cuffed"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var replay_script = load("res://scripts/replay/replay.gd")
	var args := OS.get_cmdline_user_args()
	var all: Array = replay_script.list()
	if args.is_empty() or args[0] == "list":
		for entry: Dictionary in all:
			print("%s  %s  %s" % [entry.id, entry.meta.get("title", "?"), replay_script.clock(float(entry.meta.get("duration", 0.0)))])
		quit()
		return
	var id: String = args[0]
	if id == "latest":
		id = all[0].id if not all.is_empty() else ""
	id = id.get_file().trim_suffix(".replay").trim_suffix(".md").trim_suffix(".notes.json")
	var replay = replay_script.load_id(id)
	if replay == null:
		print("No replay %s in %s" % [id, replay_script.folder()])
		quit(1)
		return
	var from := _time(args[1]) if args.size() > 1 else 0.0
	var to: float = _time(args[2]) if args.size() > 2 else replay.duration()
	var step := float(args[3]) if args.size() > 3 else 1.0
	print("REPLAY %s: %s, %s, %s" % [id, replay.meta.get("title", "?"), replay.meta.get("posture", ""), replay_script.clock(replay.duration())])
	print("Result: %s" % String(replay.meta.get("result", "")).replace("\n", " "))
	for note: Dictionary in replay.notes:
		print("NOTE %s%s: %s" % [replay_script.clock(float(note.t)), (" (%s)" % note.unit) if String(note.get("unit", "")) != "" else "", note.text])
	var event_at := 0
	var t := from
	while t <= to + 0.001:
		print("")
		print("== %s (%.1f s)" % [replay_script.clock(t), t])
		while event_at < replay.events.size() and float(replay.events[event_at][0]) <= t:
			if float(replay.events[event_at][0]) > t - step:
				print("   > %s" % replay.event_line(replay.events[event_at]))
			event_at += 1
		var sample: int = replay.sample_at(t)[0]
		for i in replay.units.size():
			var unit: Dictionary = replay.units[i]
			var x: float = replay.value(i, sample, 0)
			if is_nan(x):
				continue
			var flags := int(replay.value(i, sample, 5))
			if flags & 4:
				print("   %-10s dead" % unit.name)
				continue
			if flags & 1 == 0:
				continue
			var state: Array = replay_script.latest(unit.states, t)
			var yaw := rad_to_deg(replay.value(i, sample, 3))
			print("   %-10s (%5.1f, %5.1f) facing %4.0f°  %-8s %s hp %3d%% stress %2d %s| %s · %s · %s" % [unit.name, x, replay.value(i, sample, 2), fposmod(yaw, 360.0),
				POSES[clampi(int(replay.value(i, sample, 4)), 0, POSES.size() - 1)], "gun up  " if flags & 2 else "gun down",
				roundi(replay.value(i, sample, 6) * 100.0), roundi(replay.value(i, sample, 7)),
				("[%s] " % state[4]) if state.size() > 4 and state[4] != "" else "",
				state[1] if state.size() > 1 else "?", state[2] if state.size() > 2 else "?", state[3] if state.size() > 3 else ""])
		t += step
	quit()


func _time(text: String) -> float:
	if ":" in text:
		return float(text.get_slice(":", 0)) * 60.0 + float(text.get_slice(":", 1))
	return float(text)
