extends SceneTree
## Hostiles who hear a footstep go and look; ones who know it's a raid and have the
## Tactics set up on the door from the side; a flashbang blinds whoever looks at it,
## our own people too, unless they heard "Flash out!" and turned away.
##   godot4 --headless --fixed-fps 60 -s tools/hearing_test.gd

var _failed := false
var _hearing: GDScript
var _mind: GDScript
var _flashbang: GDScript


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Loaded here: they need the autoloads, which aren't there when this compiles.
	_hearing = load("res://scripts/ai/hearing.gd")
	_mind = load("res://scripts/ai/mind/mind.gd")
	_flashbang = load("res://scripts/fx/flashbang.gd")
	# Fixed dice: whether he hunts or lies in wait is a roll.
	seed(11)
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	gs.contracts_completed = 1
	gs.tier = 1
	gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
	while gs.roster.size() < 4:
		gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
	var mission = load("res://scenes/mission/maps/gang_bar.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	paused = false
	for i in 30:
		await physics_frame
	var op = mission.operators[0]
	var guard = null
	for hostile in mission.hostiles:
		if not hostile.crouching and hostile.room_at() != null:
			guard = hostile
			break
	_expect(guard != null, "there's a guard in a room")
	if guard == null:
		_end()
		return
	_expect(not guard.raided, "nobody knows yet")
	# A footstep: he goes to look, without knowing it's a raid.
	_hearing.sound(op, 200.0)
	guard.brain.think_now()
	for i in 20:
		await physics_frame
	print("heard a step: plan %s, doing %s, raided %s" % [_mind.NAMES[guard.brain.mind.plan], guard.brain.current_label(), guard.raided])
	_expect(not guard.raided, "a step isn't a raid")
	_expect(guard.perception.latest_unseen_contact() != null, "he knows somebody is about")
	# A door kicked in: "What was that?", and a sharp one works it out in a second
	# or so. A clever one then sets up on his door.
	guard.data.tactics = 95
	guard.data.composure = 95
	guard.data.level = 9
	guard.brain.mind.drop()
	_hearing.noise(op, 200.0)
	_expect(not guard.raided and guard.is_wondering(), "a breach makes him wonder first")
	var realised := -1
	for i in 120:
		await physics_frame
		if guard.raided:
			realised = i
			break
	print("worked out it's a raid after %.1f s" % (realised / 60.0))
	_expect(realised >= 0, "a sharp one soon works out it's a raid")
	var spot := Vector3.INF
	for i in 240:
		await physics_frame
		if guard.brain.mind.plan == _mind.Plan.AMBUSH and guard.has_arrived():
			spot = guard.global_position
			break
	print("raided: plan %s, doing %s" % [_mind.NAMES[guard.brain.mind.plan], guard.brain.current_label()])
	_expect(spot != Vector3.INF, "he lies in wait")
	if spot != Vector3.INF:
		var room = guard.room_at()
		# The door he chose: the one nearest where he thinks they are.
		var heard: Vector3 = guard.perception.latest_unseen_contact().last_position
		var door = load("res://scripts/ai/ambush.gd")._door_they_come_by(guard, room, heard)
		var into: Vector3 = door.normal() * signf((room.center() - door.global_position).dot(door.normal()))
		var off := absf(rad_to_deg(Vector2(spot.x - door.global_position.x, spot.z - door.global_position.z).angle_to(Vector2(into.x, into.z))))
		var away := _flat(spot, door.global_position)
		print("ambush spot %.1f m from the door, %.0f° off the line in, kneeling %s" % [away, off, guard.crouching])
		_expect(away > 1.8 and off > 20.0, "off to the side of the door and back from it")
	# Our own flashbang: who looks at it is blinded.
	var mate = mission.operators[1]
	var bang_at: Vector3 = mate.global_position + mate.facing() * 2.5
	mate.data.tactics = 100
	var bang = _flashbang.throw(op, bang_at, bang_at, null)
	await bang.exploded
	print("unwarned teammate looking at it: stunned %s" % mate.is_stunned())
	_expect(mate.is_stunned(), "our own flashbang blinds a teammate looking at it")
	mate.stunned_until = -1000.0
	for i in 10:
		await physics_frame
	mate.brace_for_flash(bang_at, null, mate.time + 1.0)
	bang = _flashbang.throw(op, bang_at, bang_at, null)
	await bang.exploded
	print("warned teammate: stunned %s" % mate.is_stunned())
	_expect(not mate.is_stunned(), "warned, he looks away")
	_end()


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _end() -> void:
	print("HEARING TEST ", "FAILED" if _failed else "OK")
	paused = false
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
