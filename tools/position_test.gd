extends SceneTree
## Positions do something you can see, and the player picks whole teams:
## - the point man leads the file and the marksman brings up the rear (squad order,
##   seated by job; the player can move them)
## - the breacher gets the door, and practice makes him quicker
## - the medic gets a downed teammate back up, and earns medic XP for it
## - a practised marksman hits more often far off; a practised point man reacts sooner
## - clicking one picks his team; U splits a team in two, G merges them back
##   godot4 --headless --fixed-fps 60 -s tools/position_test.gd

const P := {RIFLEMAN = 0, POINT = 1, BREACHER = 2, MEDIC = 3, MARKSMAN = 4}

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(3)
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	gs.contracts_completed = 1
	gs.tier = 1
	gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
	while gs.roster.size() < 4:
		gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
	# Picked in an order the file has to fix: marksman first, point man last.
	# Joining the squad seats each by his job; the player can then move them.
	var jobs := [P.MARKSMAN, P.MEDIC, P.BREACHER, P.POINT]
	gs.squad.clear()
	for i in 4:
		var op = gs.roster[i]
		op.position = jobs[i]
		op.position_xp = {}
		gs.toggle_squad(op)
	_expect(gs.squad.map(func(o): return o.position) == [P.POINT, P.BREACHER, P.MEDIC, P.MARKSMAN], "joining seats them by job")
	var last = gs.squad[3]
	gs.move_in_squad(last, -1)
	_expect(gs.squad[2] == last, "moved up a place")
	gs.move_in_squad(last, 1)
	_expect(gs.squad[3] == last, "and back")
	var mission = load("res://scenes/mission/maps/gang_bar.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	paused = false
	for hostile in mission.hostiles:
		hostile.set_dormant(true)
	var ops: Array = mission.operators
	var by_job := {}
	for op in ops:
		by_job[op.data.position] = op
	var file: Array = ops[0].fire_team.members
	print("file: ", file.map(func(u): return u.data.POSITION_NAMES[u.data.position]))
	_expect(file[0].data.position == P.POINT and file[-1].data.position == P.MARKSMAN, "point man leads, marksman last")
	_expect(file[0].on_point(), "the point man is on point")

	# The breacher gets the door; practice makes him quicker.
	var breach: GDScript = load("res://scripts/ai/breach.gd")
	var breacher = by_job[P.BREACHER]
	var choice: Array = breach.choose(ops, 0)
	print("door goes to %s (%s)" % [choice[0].data.callsign, choice[0].data.POSITION_NAMES[choice[0].data.position]])
	_expect(choice[0] == breacher, "the breacher gets the door")
	var green: float = breach.work_time(breacher, 4)
	breacher.data.position_xp = {P.BREACHER: 55}
	var expert: float = breach.work_time(breacher, 4)
	print("picking a lock: %.1f s new, %.1f s expert" % [green, expert])
	_expect(expert < green * 0.7, "a practised breacher is quicker")

	# A practised marksman makes the long shots; a practised point man reacts sooner.
	var marksman = by_job[P.MARKSMAN]
	var target = mission.hostiles[0]
	target.set_dormant(false)
	# Him 13-18 m off in the open, with a clear shot at his chest.
	var ballistics: GDScript = load("res://scripts/ai/ballistics.gd")
	var map = marksman.get_world_3d().navigation_map
	var clear := false
	for k in 64:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * (k % 16) / 16.0) * (13.0 + 1.6 * (k / 16))
		var spot: Vector3 = NavigationServer3D.map_get_closest_point(map, marksman.global_position + way)
		if Vector2(spot.x - marksman.global_position.x, spot.z - marksman.global_position.z).length() < 12.5:
			continue
		target.global_position = spot
		if ballistics.exposed(marksman, target, 1) == 1:
			clear = true
			break
	_expect(clear, "there's somewhere to test the long shot")
	marksman.weapon._exposure_of = null
	var before: float = marksman.weapon.hit_chance(target)
	marksman.data.position_xp = {P.MARKSMAN: 55}
	marksman.weapon._exposure_of = null
	var after: float = marksman.weapon.hit_chance(target)
	print("hit chance at %.0f m:" % marksman.global_position.distance_to(target.global_position), " %.2f new, %.2f expert" % [before, after])
	_expect(after > before * 1.2 or after >= 0.97, "a practised marksman hits more often far off")
	target.set_dormant(true)
	var point = by_job[P.POINT]
	var contact = point.perception.Contact.new()
	contact.unit = target
	var slow: float = point.perception.reaction_to(contact)
	point.data.position_xp = {P.POINT: 55}
	var quick: float = point.perception.reaction_to(contact)
	print("point man's reaction: %.2f s new, %.2f s expert" % [slow, quick])
	_expect(quick < slow * 0.8, "a practised point man reacts sooner")

	# The medic gets a downed man up.
	var medic = by_job[P.MEDIC]
	_expect(medic.loadout.has_kind(6), "the medic has his kit")
	var hurt = by_job[P.RIFLEMAN] if by_job.has(P.RIFLEMAN) else point
	hurt.wounds.freaked = true
	hurt.wounds.down = 60.0
	hurt.health = 40.0
	hurt._go_down()
	medic.global_position = hurt.global_position + Vector3(3.0, 0.0, 0.0)
	var up_after := -1.0
	for i in 900:
		await physics_frame
		if not hurt.is_down():
			up_after = i / 60.0
			break
	print("downed man up after %.1f s, health %.0f, medic XP %d" % [up_after, hurt.health, medic.data.position_xp.get(P.MEDIC, 0)])
	_expect(up_after > 0.0, "the medic gets him up")
	_expect(medic.data.position_xp.get(P.MEDIC, 0) > 0, "treating him is medic XP")

	# Selection by team.
	var command = mission.squad_command
	command.select(_units([]))
	command.select_teams(_units([ops[2]]))
	_expect(command.selected.size() == 4, "one man picks his whole team")
	command.split()
	var teams: Array = command.live_teams()
	print("after split: %d teams of %s" % [teams.size(), teams.map(func(t): return t.alive_members().size())])
	_expect(teams.size() == 2 and teams.all(func(t): return t.alive_members().size() == 2), "split makes two teams of two")
	command.select_teams(_units([teams[1].alive_members()[0]]))
	_expect(command.selected.size() == 2, "a click picks just that team")
	command.select_everyone()
	command.make_team()
	_expect(command.live_teams().size() == 1, "merging puts them back in one team")
	print("POSITION TEST ", "FAILED" if _failed else "OK")
	paused = false
	quit(1 if _failed else 0)


## A typed Array[Unit], without naming the class (that would compile it before the autoloads).
func _units(list: Array) -> Array:
	return Array(list, TYPE_OBJECT, &"CharacterBody3D", load("res://scenes/units/unit.gd"))


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
