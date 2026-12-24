extends SceneTree
## Steering clear of danger nobody covers (TacticalGrid, SafeRoute): outside a
## generated house, a trained operator walking past a window into an unchecked
## room keeps under it or wide of it instead of crossing its front, and actually
## walks that way; with a teammate's gun on the window he takes the straight
## line; an untrained man always does. Prints the grid's size and build time,
## and per case the weighted metres in view, plain and safer.
##   godot4 --headless --fixed-fps 60 -s tools/route_test.gd -- [SEED] [SIZE] [trace]

## Cases tried at most, and how long a walk may take (s).
const CASES := 4
const WALK_TIME := 20.0

var _failed := false
var _trace := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_trace = "trace" in args
	var route: GDScript = load("res://scripts/ai/safe_route.gd")
	var nav: GDScript = load("res://scripts/ai/nav.gd")
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	gs.tutorial_done = true
	var practice = load("res://scenes/mission/practice_run.gd")
	practice.squad_size = 2
	practice.hostile_count = 0
	practice.map_kind = 1
	practice.map_size = int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 1
	practice.job = 0
	practice.map_seed = int(args[0]) if args.size() > 0 and args[0].is_valid_int() else 1
	practice.seed_override = practice.map_seed
	var mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	var grid = get_first_node_in_group("tactical_grid")
	var floor_cells := 0
	for p in grid.points:
		floor_cells += 1 if p != Vector3.INF else 0
	print("grid: %d x %d, %d floor cells" % [grid.width, grid.depth, floor_cells])
	_expect(floor_cells > 0, "the grid has floor")
	var op = mission.operators[0]
	var mate = mission.operators[1]
	for unit in mission.operators:
		unit.brain.stop_thinking()
		unit.min_health = 1.0
	op.data.tactics = 90
	var angles = mission.clearance.angles
	var cases := 0
	var safer_count := 0
	var walked_less := 0
	var covered_straight := 0
	var green_straight := 0
	var slowest := 0
	for window in get_nodes_in_group("windows"):
		if cases >= CASES:
			break
		var case := _case_for(op, window, nav)
		if case.is_empty():
			continue
		cases += 1
		mate.global_position = Vector3(500.0, 0.0, 500.0)
		# Nobody holds an angle left over from before the brains went off.
		angles.release(mate)
		angles.release(op)
		op.global_position = case.from
		grid.update()
		await physics_frame
		var plain: PackedVector3Array = nav.path(op, case.from, case.to)
		var plain_seen: float = grid.exposure(plain, op)
		var started := Time.get_ticks_usec()
		var safer: PackedVector3Array = route.plan(op, case.to)
		slowest = maxi(slowest, Time.get_ticks_usec() - started)
		var safer_seen: float = grid.exposure(safer, op) if not safer.is_empty() else plain_seen
		if not safer.is_empty() and safer_seen < plain_seen:
			safer_count += 1
		if _trace:
			print("  from %s to %s, window at %s facing %s" % [case.from.snapped(Vector3.ONE * 0.1), case.to.snapped(Vector3.ONE * 0.1), case.window_at.snapped(Vector3.ONE * 0.1), case.out])
			for source in grid.active:
				print("    danger %s weight %.1f sees %d cells" % [source.key, source.weight, source.view.size()])
			print("  plain %s" % [Array(plain).map(func(p): return p.snapped(Vector3.ONE * 0.1))])
			print("  safer %s" % [Array(safer).map(func(p): return p.snapped(Vector3.ONE * 0.1))])
		# Walk it: the brain's off, so only the route steers.
		var walked := await _walk(op, case.to, grid)
		if walked.seen < plain_seen:
			walked_less += 1
		# A teammate's gun on the window: the straight way is fine. (What
		# AngleWatch.pick would leave him holding: the brains are off.)
		op.global_position = case.from
		mate.global_position = nav.closest(op, case.window_at + case.out * 4.0)
		mate.face_direction(case.window_at - mate.global_position, true)
		angles._held[mate] = case.window_at
		angles._held_since[mate] = -100.0
		grid.update()
		await physics_frame
		var covered: PackedVector3Array = route.plan(op, case.to)
		covered_straight += 1 if covered.is_empty() or grid.exposure(covered, op) >= plain_seen - 0.01 else 0
		var covered_seen: float = grid.exposure(nav.path(op, case.from, case.to), op)
		angles.release(mate)
		grid.update()
		# Untrained: the shortest way.
		op.data.tactics = 30
		var green: PackedVector3Array = route.plan(op, case.to)
		green_straight += 1 if green.is_empty() else 0
		op.data.tactics = 90
		print("window %d: in view plain %.1f, safer %s (%.1f m longer), walked %.1f in view, got there %s; covered: %s (%.1f left in view); green: %s" % [cases, plain_seen,
				"%.1f" % safer_seen if not safer.is_empty() else "none", Flat.path_length(safer) - Flat.path_length(plain) if not safer.is_empty() else 0.0,
				walked.seen, walked.arrived, "straight" if covered.is_empty() else "detour", covered_seen, "straight" if green.is_empty() else "detour"])
	print("windows %d: safer way %d, walked less in view %d, straight when covered %d, straight when green %d; slowest plan %.1f ms" % [cases, safer_count, walked_less, covered_straight, green_straight, slowest / 1000.0])
	_expect(cases > 0, "a window to walk past")
	_expect(safer_count * 2 >= cases, "most walks past an uncovered window find a safer way")
	_expect(walked_less * 2 >= cases, "and he walks it, less in view")
	_expect(green_straight == cases, "an untrained man takes the straight way")
	print("ROUTE TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


## A walk past `window` from outside: 3 m out, 5 m to either side along the
## wall. Empty if there's no room behind it or no floor.
func _case_for(op, window, nav) -> Dictionary:
	var out: Vector3 = Flat.of(window.global_basis.z).normalized()
	var rooms := get_nodes_in_group("rooms")
	for facing: Vector3 in [out, -out]:
		if Room.find_at(rooms, window.global_position + facing * 0.6 + Vector3.UP * 0.2) != null:
			continue
		if Room.find_at(rooms, window.global_position - facing * 0.6 + Vector3.UP * 0.2) == null:
			continue
		var along := Vector3(-facing.z, 0.0, facing.x)
		var from: Vector3 = nav.floor_at(op, window.global_position + facing * 3.0 - along * 5.0, 0.3)
		var to: Vector3 = nav.floor_at(op, window.global_position + facing * 3.0 + along * 5.0, 0.3)
		if from == Vector3.INF or to == Vector3.INF:
			continue
		return {from = from, to = to, out = facing, window_at = window.global_position + facing * 0.2}
	return {}


## Sends him there and adds up how much of the way the danger map saw him.
func _walk(op, to: Vector3, grid) -> Dictionary:
	op.go_to(to)
	var seen := 0.0
	var last: Vector3 = op.global_position
	var last_route: PackedVector3Array = op._route
	for i in int(WALK_TIME * 60):
		await physics_frame
		var step := Flat.distance(op.global_position, last)
		seen += step * grid.danger_at(op.global_position, grid.for_unit(op))
		last = op.global_position
		if _trace and op._route != last_route:
			last_route = op._route
			print("    t%.1f new route %s, in view %.1f; plain from here %.1f" % [i / 60.0, Array(op._route).map(func(p): return p.snapped(Vector3.ONE * 0.1)), grid.exposure(op._route, op), grid.exposure(load("res://scripts/ai/nav.gd").path(op, op.global_position, to), op)])
		if _trace and i % 30 == 0:
			var total := 0.0
			for d in grid.danger:
				total += d
			print("    t%.1f at %s seen %.1f route %d/%d; map total %.0f, %d dangers, held %s" % [i / 60.0, op.global_position.snapped(Vector3.ONE * 0.1), seen, op._route_at, op._route.size(), total, grid.active.size(), get_first_node_in_group("clearance_map").angles._held.keys().map(func(u): return u.data.callsign)])
		if op.has_arrived():
			break
	return {seen = seen, arrived = Flat.distance(op.global_position, to) < 1.0}


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
