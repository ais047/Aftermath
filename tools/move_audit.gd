extends SceneTree
## How purposeful the movement is, with the AI commander playing: how often
## people pick a new place to go, how often they go back where they just were
## (A, then B, then A again), and how long they stand bunched up. Each by what
## they were doing, so the worst offenders show.
##   godot4 --headless --fixed-fps 60 -s tools/move_audit.gd -- [mout|map N] [tactics] [runs] [first seed] [hostiles, mout]

const LIMIT := 240.0
## Back where he was heading within this many seconds, and this close (m).
const BACK_WITHIN := 12.0
const BACK_NEAR := 1.0
## Further than this from both, the place in between counts as elsewhere (m).
const AWAY := 2.0
## Closer than this (m), two operators are bunched, unless both are stacked.
const BUNCH := 0.8
## Three or more this close (m) to one of them, outside a stack: a knot.
const CLUMP := 1.5
## A U-turn: this far (m) one way in a second, then as far back the next.
const LEG := 0.8
const SAMPLE := 0.25

var _sum := {}
var _why := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var where: String = args[0] if args.size() > 0 else "mout"
	var map_index := int(args[1]) if where == "map" and args.size() > 1 else 0
	var rest := args.slice(2 if where == "map" else 1)
	var tactics := int(rest[0]) if rest.size() > 0 else 80
	var runs := int(rest[1]) if rest.size() > 1 else 2
	var first := int(rest[2]) if rest.size() > 2 else 1
	load("res://scripts/ai/ai_commander.gd").headless_too = true
	load("res://scripts/ai/unit_brain.gd").record_switches = args.has("trace")
	var minutes := 0.0
	for run in runs:
		seed(first + run)
		var gs := root.get_node("GameState")
		gs.new_campaign()
		gs.autoplay = false
		gs.tutorial_done = true
		var scene := "res://scenes/mission/maps/mout_house.tscn"
		if where == "map":
			var contract = load("res://resources/contracts/gang_suppression.tres")
			gs.sign_contract(contract)
			while gs.mission_squad().size() < gs.DEFAULT_SQUAD_SIZE:
				gs.funds = 100000
				gs.recruit()
			scene = contract.maps[map_index % contract.maps.size()]
		else:
			var practice = load("res://scenes/mission/practice_run.gd")
			practice.squad_size = 4
			practice.hostile_count = int(rest[3]) if rest.size() > 3 else 3
			practice.seed_override = first + run
		var mission = load(scene).instantiate()
		root.add_child(mission)
		await mission.started
		paused = false
		var heading := {}
		for op in mission.operators:
			op.data.tactics = tactics
			heading[op] = []
			op.destination_changed.connect(func(point: Vector3) -> void: _went(op, point, heading[op]))
		var clock := 0.0
		var track := {}
		var next_sample := 0.0
		while clock < LIMIT and not mission._finished:
			await physics_frame
			clock += 1.0 / 60.0
			_bunching(mission.operators, 1.0 / 60.0)
			if clock >= next_sample:
				next_sample += SAMPLE
				for op in mission.operators:
					if not op.is_dead:
						_track(op, track, clock)
				var window: Array = Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("follow="))
				if not window.is_empty():
					var span: PackedStringArray = window[0].trim_prefix("follow=").split("-")
					if clock >= float(span[0]) and clock <= float(span[1]):
						for op in mission.operators:
							var room = Room.find_at(get_nodes_in_group(&"rooms"), op.global_position + Vector3.UP * 0.2)
							print("  t%.2f %s %s -> %s %s task %s room %s %d%% threat %s order %s scores %s" % [clock, op.data.callsign, op.global_position.snapped(Vector3.ONE * 0.1), op.nav_agent.target_position.snapped(Vector3.ONE * 0.1),
								op.brain.current_label(), op.cqb_task.get("kind", "-"), room.name if room else "-", roundi(mission.clearance.room_progress(room) * 100.0) if room else 0,
								op.perception.has_threat, op.has_order, op.brain.actions.filter(func(x): return op.brain.score_of(x) > 0.0).map(func(x): return "%s %.2f" % [x.label, op.brain.score_of(x)])])
		minutes += clock / 60.0
		print("run %d: %s at %.0f s" % [first + run, "finished" if mission._finished else "unfinished", clock])
		mission.queue_free()
		await process_frame
	print("MOVE %s tactics %d, %d runs, %.1f squad-minutes" % [where if where == "mout" else "map %d" % map_index, tactics, runs, minutes])
	for key in ["new place", "back again", "u-turn", "bunched s", "clump s"]:
		var total: float = _sum.get(key, 0.0)
		print("  %-11s %6.1f  (%.1f per minute)   %s" % [key, total, total / maxf(minutes, 0.01), _top(key)])
	quit()


func _went(op: Node, point: Vector3, trail: Array) -> void:
	var now: float = op.time
	var doing: String = op.brain.current_label()
	_add("new place", 1.0, doing)
	# A, then somewhere else, then back to A within BACK_WITHIN.
	for i in range(trail.size() - 1, -1, -1):
		var was: Array = trail[i]
		if now - (was[0] as float) > BACK_WITHIN:
			break
		if (was[1] as Vector3).distance_to(point) < BACK_NEAR and i < trail.size() - 1:
			var between: Vector3 = trail[trail.size() - 1][1]
			if between.distance_to(point) > AWAY:
				_add("back again", 1.0, "%s > %s > %s" % [was[2], trail[trail.size() - 1][2], doing])
				if OS.get_cmdline_user_args().has("trace"):
					var mid: Array = trail[trail.size() - 1]
					print("  BACK %s t%.1f: %s %s (t%.1f) > %s %s (t%.1f, %.1f m off) > %s back (t%.1f)" % [op.data.callsign, now, was[2], (was[1] as Vector3).snapped(Vector3.ONE * 0.1),
						was[0], mid[2], (mid[1] as Vector3).snapped(Vector3.ONE * 0.1), mid[0], between.distance_to(point), doing, now])
					print("      last switch: %s | task %s order %s" % [op.brain.last_switch, op.cqb_task.get("kind", "-"), op.has_order])
			break
	trail.append([now, point, doing])
	if trail.size() > 30:
		trail.pop_front()


## Positions every SAMPLE; a U-turn is LEG one way in the second before last,
## then LEG back in the last one.
func _track(op: Node, track: Dictionary, clock: float) -> void:
	if not track.has(op):
		track[op] = {points = [], labels = [], quiet_until = 0.0}
	var t: Dictionary = track[op]
	t.points.append(op.global_position)
	t.labels.append(op.brain.current_label())
	var per := int(1.0 / SAMPLE)
	if t.points.size() > per * 2 + 1:
		t.points.pop_front()
		t.labels.pop_front()
	if t.points.size() < per * 2 + 1 or clock < t.quiet_until:
		return
	var before: Vector3 = t.points[per] - t.points[0]
	var after: Vector3 = t.points[per * 2] - t.points[per]
	before.y = 0.0
	after.y = 0.0
	if before.length() > LEG and after.length() > LEG and before.angle_to(after) > deg_to_rad(135.0):
		t.quiet_until = clock + 2.0
		_add("u-turn", 1.0, "%s > %s" % [t.labels[0], t.labels[per * 2]])
		if OS.get_cmdline_user_args().has("trace"):
			print("  UTURN %s t%.1f: %s at %s > %s at %s > %s" % [op.data.callsign, clock, t.labels[0], (t.points[0] as Vector3).snapped(Vector3.ONE * 0.1),
				t.labels[per], (t.points[per] as Vector3).snapped(Vector3.ONE * 0.1), t.labels[per * 2]])


func _bunching(ops: Array, step: float) -> void:
	_clumping(ops, step)
	for i in ops.size():
		for j in range(i + 1, ops.size()):
			var a = ops[i]
			var b = ops[j]
			if a.is_dead or b.is_dead or a.dormant or b.dormant:
				continue
			if a.global_position.distance_to(b.global_position) >= BUNCH:
				continue
			var stacked: bool = not a.cqb_task.is_empty() and a.cqb_task.kind == "stack" and not b.cqb_task.is_empty() and b.cqb_task.kind == "stack"
			if not stacked:
				var pair := [a.brain.current_label(), b.brain.current_label()]
				pair.sort()
				_add("bunched s", step, "%s + %s" % pair)


## Three or more within CLUMP of where they are on average, none of them in a
## stack: a knot, not a formation.
func _clumping(ops: Array, step: float) -> void:
	if not ops.is_empty() and ops[0].time < 1.0:
		return  # Still where they were put down.
	var standing := ops.filter(func(o) -> bool: return not o.is_dead and not o.dormant and (o.cqb_task.is_empty() or o.cqb_task.kind != "stack"))
	for a in standing:
		var near := standing.filter(func(o) -> bool: return o.global_position.distance_to(a.global_position) < CLUMP)
		if near.size() >= 3 and a == near[0]:
			var labels: Array = near.map(func(o) -> String: return o.brain.current_label())
			labels.sort()
			_add("clump s", step, " + ".join(labels))
			if OS.get_cmdline_user_args().has("trace") and int(a.time * 4.0) % 8 == 0:
				print("  CLUMP t%.1f at %s: %s" % [a.time, (a.global_position as Vector3).snapped(Vector3.ONE * 0.1), " + ".join(labels)])
			return


func _add(key: String, amount: float, why: String) -> void:
	_sum[key] = _sum.get(key, 0.0) + amount
	if not _why.has(key):
		_why[key] = {}
	_why[key][why] = _why[key].get(why, 0.0) + amount


func _top(key: String) -> String:
	if not _why.has(key):
		return ""
	var rows: Array = _why[key].keys().map(func(k): return [k, _why[key][k]])
	rows.sort_custom(func(x, y): return x[1] > y[1])
	return ", ".join(rows.slice(0, 5).map(func(r): return "%s %.0f" % [r[0], r[1]]))
