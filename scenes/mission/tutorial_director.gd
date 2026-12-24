class_name TutorialDirector
extends Node
## Runs the school prologue, which is also the tutorial:
##
## 1. Story, with you still in your car; the officer flees the building.
## 2. You step out. Lessons with time frozen: camera, select, move, route, go.
## 3. The hunt. Things are taught the first time they happen (time freezes
##    for each): gunfire, contact, being hit, a room, the locked classrooms,
##    the first kill.
##
## It also plays itself: every lesson moves on once it has been up long
## enough to read, John moves in if nobody sends him, and when he's left
## standing he follows the gunfire (the order a right-click would give).
## Anything the player does comes first. Only the story waits for a click. First, though, you run to the officer behind his cruiser
##    and ask him to go in with you. That plays live, until shots inside end
##    it. They keep going off until you're told to move in: you never go
##    anywhere by yourself here. The gunmen stay put and silent until their
##    cue (Unit.staged), and the second stays out of play until the first is
##    down.
## 4. The aftermath: you kneel with your hands on your head, County comes in
##    with rifles up, and Kemp, last in and shaking, shoots you. Then a
##    debrief card, then the base.
##
## Story-safe: the mission gives you a health floor, so you get hurt but
## can't lose. Lives in the tutorial mission scene; the mission leaves the
## ending to it.

const HUB_SCENE := "res://scenes/hub/hub.tscn"
## Just inside the school's front doors: where you head after the officer.
const DOORS := Vector3(-13.0, 0.0, 0.0)
## How far from the officer you stop to talk, and how close counts as there.
const TALK_DISTANCE := 1.4
const TALK_REACH := 0.7
## Never stuck on the way to him: talk from wherever you are after this long.
const TALK_RUN_LIMIT := 18.0
## Seconds between shots inside while you wait to be told to move in.
const SHOTS_MIN := 3.0
const SHOTS_MAX := 5.5
## A lesson left up while time runs goes by itself after this long (s), plus
## this much for each letter in it.
const READ_TIME := 1.5
const READ_PER_LETTER := 0.035
## Longer for a lesson with time frozen: nothing else is going on to read.
const FROZEN_EXTRA := 2.5
## Seconds of waiting at the cruiser before you go in by yourself.
const MOVE_IN_AFTER := 6.0
## Seconds left standing with nothing to do in the hunt before you head for
## the last gunfire yourself.
const HUNT_IDLE := 4.0
## As good as there: past this, head for the gunman himself.
const ARRIVED := 2.5
## What an order is besides its points.
const KEPT_WITH_ORDERS: Array[StringName] = [&"order_room", &"order_area", &"order_door", &"approach"]
## Where the officer is when the shooting starts: deep in the main hall.
const OFFICER_START := Vector3(-4.0, 0.0, 0.3)
## County's ETA in the story, for the debrief.
const COUNTY_ETA := 15.0 * 60.0
## Where County parks and comes in from, outside the front doors.
const COUNTY_START := Vector3(-18.5, 0.0, -0.5)
const DEPUTIES := 4
const DEPUTY_SPEED := 2.6
## How far short of you the deputies stop, and Kemp behind them.
const DEPUTY_STANDOFF := 3.5
const KEMP_STANDOFF := 7.5

## Set when the mission ends, so pending steps stop waiting.
var _mission_over := false
var _clock_started := false
var _markers: Array[Node3D] = []
var _time := 0.0
var _focus_tween: Tween

## The school resource officer: inside until the shooting starts, then he
## flees to cower behind his cruiser.
var _officer: UnitModel
var _officer_cover: Transform3D
var _officer_move: Tween
## Where you talk to him, and an order to move in given before he's done.
var _talk_at := Vector3.ZERO
var _plan := {}

## The second gunman, held out of play until the first is down.
var _second_shooter: Unit
## Where the last hostile shot came from (INF before any), and since when
## you've had nothing to do in the hunt.
var _heard_at := Vector3.INF
var _idle_since := INF

## The outro's figures: County deputies, and where each (and Kemp) ends up.
var _deputies: Array[UnitModel] = []
var _walks := {}  # UnitModel -> {tween, end, face}
## Things that have happened and haven't been taught yet.
var _pending := {}
## Things already taught (each only once).
var _taught := {}

## Debrief numbers.
var _time_inside := 0.0
var _shots := 0
var _hits := 0
var _damage_taken := 0.0

@onready var mission: Node3D = get_parent()
@onready var dialog: DialogBox = %DialogBox
@onready var skip_button: Button = %SkipButton
@onready var objectives: ObjectivePanel = ObjectivePanel.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	skip_button.focus_mode = Control.FOCUS_NONE
	skip_button.pressed.connect(_finish_tutorial)
	mission.get_node("UI").add_child(objectives)
	dialog.cue.connect(_on_cue)
	dialog.shout.connect(_on_shout)
	dialog.line_started.connect(_clear_bubble)
	mission.started.connect(_run)
	mission.finished.connect(_on_mission_finished)
	Events.gunfire.connect(_on_gunfire)
	Events.unit_killed.connect(_on_unit_killed)


func _process(delta: float) -> void:
	_time += delta
	if _clock_started and not _mission_over and not get_tree().paused:
		_time_inside += delta
	# Markers bob so the eye finds them.
	for marker in _markers:
		if is_instance_valid(marker):
			marker.position.y = marker.get_meta(&"base_y", 0.0) + sin(_time * 4.0) * 0.12


func _run() -> void:
	var squad: SquadCommand = mission.squad_command
	var camera: CameraRig = mission.camera_rig
	var you: Unit = mission.operators[0]
	var k := ObjectivePanel.key
	you.damaged.connect(_on_you_damaged)
	for hostile: Unit in mission.hostiles:
		hostile.damaged.connect(_on_hostile_damaged)
		hostile.staged = true
	you.orders_only = true
	_hold_back_second_shooter()

	# Story, with time frozen and you still in the car. No fog for the story:
	# it comes down when you step out.
	get_tree().paused = true
	if mission.fog:
		mission.fog.set_shading(false, 0.0)
	var car := mission.get_node_or_null("Level/ParkingLot/YourCar") as Car
	if car:
		you.visible = false
	_officer = mission.get_node_or_null("SchoolOfficer") as UnitModel
	if _officer:
		_officer_cover = _officer.global_transform
		_officer.process_mode = Node.PROCESS_MODE_ALWAYS
		_officer.visible = false
	await dialog.play(StoryText.TUTORIAL_INTRO)
	_officer_reach_cover()
	await _focus(you.global_position).finished
	if car:
		await _exit_car(you, car)
	if mission.fog:
		mission.fog.set_shading(true, 1.5)
	camera.follow([you])

	# Lessons, still frozen. Doing what a later one asks passes the ones before.
	var camera_start := camera.global_transform
	var going := func() -> bool: return you.has_order or not get_tree().paused
	await _task("Look around",
		"Pan %s or drag %s  ·  rotate %s %s  ·  zoom %s" % [k.call("W A S D"), k.call("Middle mouse"), k.call("Q"), k.call("E"), k.call("Wheel")],
		func() -> bool:
			return camera.global_position.distance_to(camera_start.origin) > 3.0 \
				or camera.global_basis.z.angle_to(camera_start.basis.z) > 0.5 \
				or not squad.selected.is_empty() or going.call(),
		Callable())

	var arrow := _label_marker(you, "▼", Vector3(0, 2.7, 0), Color(1.0, 0.85, 0.4))
	await _task("Select yourself",
		"%s on yourself or press %s. A green ring means selected, and the camera follows whoever is selected." % [k.call("Left-click"), k.call("1")],
		func() -> bool: return not squad.selected.is_empty() or going.call(),
		func() -> void: squad.select([you] as Array[Unit]))
	_remove_marker(arrow)

	_officer.set_meta(SquadCommand.PERSON_NAME, "Officer Kemp")
	_officer.add_to_group(SquadCommand.PEOPLE)
	arrow = _label_marker(_officer, "▼", Vector3(0, 2.2, 0), Color(1.0, 0.85, 0.4))
	await _task("Get to the officer",
		"He's armed, and two is better than one. %s Officer Kemp to run over to him. Point at someone and they light up if you can go to them." % k.call("Right-click"),
		going, Callable())
	_remove_marker(arrow)

	# Space starts the clock; left alone, it starts by itself.
	await _task("Go",
		"Time is frozen and you can still give orders. Press %s to let it run. Press it again any time to stop and plan." % k.call("Space"),
		func() -> bool: return not get_tree().paused,
		func() -> void: get_tree().paused = false)
	_officer_first(you)
	_clock_started = true
	await _ask_officer(you)
	await _wait_for_move_in(you)

	# The hunt: teach things as they happen.
	while not _mission_over:
		if not get_tree().paused and not dialog.playing:
			await _teach_next(you)
			if _mission_over:
				break
			_keep_hunting(you)
		objectives.status("Find the gunmen",
			"Follow the gunfire.\n[b]Gunmen down: %d of %d[/b]" % [mission.hostiles.size() - mission.alive_hostiles(), mission.hostiles.size()])
		await get_tree().process_frame


## A lesson with time frozen that waits for the player to do it, or moves on
## once it has been up long enough to read (`otherwise` then does it for them).
## Counted in real seconds: the game clock is stopped.
func _task(title: String, text: String, done: Callable, otherwise: Callable) -> void:
	var until := _time + _reading(text) + FROZEN_EXTRA
	var timed_out := func() -> bool: return _time > until
	await objectives.task(title, text, func() -> bool: return done.call() or timed_out.call(),
		func() -> bool: return _mission_over)
	if not done.call() and not _mission_over and otherwise.is_valid():
		otherwise.call()


## Seconds to read a lesson, not counting markup.
func _reading(text: String) -> float:
	var plain := RegEx.create_from_string("\\[[^\\]]*\\]").sub(text, "", true)
	return READ_TIME + READ_PER_LETTER * plain.length()


## Left standing with nothing to do, you head for the last gunfire: the room
## it came from, or the gunman once you're there. An order of the player's,
## a job or a gunman in sight resets the wait.
func _keep_hunting(you: Unit) -> void:
	var busy := you.has_order or not you.cqb_task.is_empty() or you.perception.has_visible_enemy() \
		or you.is_down() or you.is_stunned()
	if busy:
		_idle_since = INF
		return
	if _idle_since == INF:
		_idle_since = you.time
		return
	if you.time - _idle_since < HUNT_IDLE:
		return
	_idle_since = INF
	var target := _heard_at
	var rooms := get_tree().get_nodes_in_group(&"rooms")
	var here := Room.find_at(rooms, you.global_position)
	if target == Vector3.INF or Flat.of(you.global_position).distance_to(Flat.of(target)) < ARRIVED \
			or (here and here == Room.find_at(rooms, target)):
		target = _nearest_gunman(you)
	if target != Vector3.INF:
		_send(you, target)


## Where the nearest gunman still in play is (INF with none).
func _nearest_gunman(you: Unit) -> Vector3:
	var best := Vector3.INF
	for hostile: Unit in mission.hostiles:
		if hostile.is_dead or hostile.dormant:
			continue
		if best == Vector3.INF or you.global_position.distance_to(hostile.global_position) < you.global_position.distance_to(best):
			best = hostile.global_position
	return best


## Gives you the order a right-click at `point` would.
func _send(you: Unit, point: Vector3) -> void:
	var squad: SquadCommand = mission.squad_command
	var was := squad.selected.duplicate()
	squad.select([you] as Array[Unit])
	squad.order_at(point)
	if not was.is_empty():
		squad.select(was)


## Plays the most important thing that has happened and not been taught yet.
func _teach_next(you: Unit) -> void:
	var k := ObjectivePanel.key
	if _once(&"one_down", _pending.has(&"kill")):
		await _lesson("One down",
			"He's down. Kemp said there are two gunmen, so there's one left. Keep moving.")
		_release_second_shooter()
	elif _once(&"gunfire", _pending.has(&"gunfire")):
		await _lesson("Follow the gunfire",
			"The [color=#ff8070]Shots fired[/color] alert says where it came from. With lives at stake you don't clear room by room: you go straight to the shooting. You won't move without an order, so send yourself there.")
	elif _once(&"doors", _room_name(you) == "Main hall"):
		await _lesson("Doors",
			"%s a door to go in through it, the way the switches at the bottom say. [b]Quiet[/b] tries the handle and picks the lock, [b]Loud[/b] breaks it in (%s). [b]Rush[/b] runs straight in, [b]Methodical[/b] lines up first and searches properly (%s). With people dying in there, you rush." % [k.call("Right-click"), k.call("X"), k.call("C")])
	elif _once(&"contact", you.perception.has_visible_enemy()):
		await _lesson("Contact",
			"You shoot on your own. [b]Reflexes[/b] decide how fast you react, [b]Aim[/b] how often you hit, [b]Composure[/b] how steady you stay under fire. Your job is to put yourself where you win the fight.")
	elif _once(&"hit", _pending.has(&"hit")):
		await _lesson("You're hit",
			"No armor today. Your operators will have it, and how badly they're hurt decides how long they sit out. Press %s any time to stop and think." % k.call("Space"))
	elif _once(&"room", _in_side_room(you)):
		await _lesson("Rooms",
			"%s inside a room to clear it. You check the corners first. The label over your head shows what you're doing, and the top bar's [b]Cleared[/b] shows how much of the school has been seen." % k.call("Right-click"))
	elif _once(&"wing", _room_name(you) == "Classroom wing"):
		await _scene(StoryText.CLASSROOM_WING)


## Nobody goes in before asking the officer for help: you run to him whatever
## you were told. The scene plays live and is the same every time: shots go
## off inside partway through, and that ends the argument.
func _ask_officer(you: Unit) -> void:
	if _officer == null or _mission_over:
		return
	objectives.status("Get the officer to help", "He's behind his cruiser. Ask him to go in with you.")
	var run_until := you.time + TALK_RUN_LIMIT
	while not _mission_over and Flat.of(you.global_position).distance_to(Flat.of(_talk_at)) > TALK_REACH and you.time < run_until:
		if not you.has_order or you.order_position != _talk_at:
			_keep_plan(you)
			you.give_order(_talk_at, _officer.global_position - _talk_at)
		await get_tree().physics_frame
	mission.speech.figures.assign([you, _officer])
	for line: Array in StoryText.SRO_REFUSES:
		if _mission_over:
			return
		if line.size() > 3 and line[3] == "shots":
			_shots_inside()
		_say(line)
		var until := you.time + float(line[2])
		while not _mission_over and you.time < until:
			_keep_plan(you)
			var face := _officer.global_position - you.global_position
			you.cqb_task = {kind = "talk", label = "Talk to officer", point = you.global_position, face = face, speed = 1.0}
			await get_tree().physics_frame
	mission.speech.clear()
	mission.speech.figures.clear()
	_officer.remove_from_group(SquadCommand.PEOPLE)
	you.cqb_task = {}


## He won't come. You wait, with shots going off inside, until you're told to
## move in. Sent in while he was still talking: that counts.
func _wait_for_move_in(you: Unit) -> void:
	if _mission_over:
		return
	if not _plan.is_empty():
		for i in _plan.points.size():
			you.give_order(_plan.points[i], _plan.facings[i], i > 0)
		for key: StringName in KEPT_WITH_ORDERS:
			you.set(key, _plan[key])
	var k := ObjectivePanel.key
	var arrow := _label_marker(mission, "Move in\n▼", DOORS + Vector3.UP * 3.4, Color(1.0, 0.85, 0.4))
	arrow.font_size = 60
	var next_shots := you.time + randf_range(SHOTS_MIN, SHOTS_MAX)
	objectives.status("Move in",
		"He's not coming. It's you. %s the front doors when you're ready.\n%s adds another stop, and %s removes the last one." % [
			k.call("Right-click"), k.call("Shift + Right-click"), k.call("Backspace")])
	var go_at := you.time + MOVE_IN_AFTER
	while not _mission_over and not _leads_inside(you):
		if you.time >= go_at:
			# Nobody sent him: he goes in by himself.
			_send(you, DOORS)
			if not _leads_inside(you):
				you.give_order(DOORS, Vector3.RIGHT)
		if you.time >= next_shots:
			next_shots = you.time + randf_range(SHOTS_MIN, SHOTS_MAX)
			_shots_inside()
		await get_tree().physics_frame
	_remove_marker(arrow)
	# From here the gunmen are loose, and what you hear next is worth a lesson.
	_pending.erase(&"gunfire")
	for hostile: Unit in mission.hostiles:
		hostile.staged = false


## Gunfire from whoever is in play inside.
func _shots_inside() -> void:
	for hostile: Unit in mission.hostiles:
		if not hostile.is_dead and not hostile.dormant:
			Hearing.gunfire(hostile)
			Sfx.play(hostile, Sfx.gun_name(hostile.weapon.weapon, false))
			return


func _leads_inside(you: Unit) -> bool:
	return you.has_order and Room.find_at(get_tree().get_nodes_in_group(&"rooms"), you.orders.back()) != null


## The moment time starts: whatever was ordered while it was frozen, the
## officer comes first.
func _officer_first(you: Unit) -> void:
	if _officer == null:
		return
	_talk_at = _talk_point(you)
	you.give_order(_talk_at, _officer.global_position - _talk_at)


## Takes the player's orders off the unit, and holds on to the newest one that
## leads inside until the scene is over.
func _keep_plan(you: Unit) -> void:
	if not you.has_order:
		return
	if _leads_inside(you):
		var from := 1 if you.orders.size() > 1 and you.orders[0] == _talk_at else 0
		_plan = {points = you.orders.slice(from), facings = you.order_facings.slice(from)}
		for key: StringName in KEPT_WITH_ORDERS:
			_plan[key] = you.get(key)
	you.clear_orders()


## One live line as a bubble over whoever says it.
func _say(line: Array) -> void:
	var speaker: String = line[0]
	var figure: Node3D = _officer if speaker == StoryText.OFFICER else mission.operators[0]
	if speaker == StoryText.OFFICER:
		_officer.shake_head()
	mission.speech.clear()
	GameAudio.speak(speaker, line[1], StoryText.SHOUT)
	mission.speech.say(figure, line[1], StoryText.speaker_color(speaker).lightened(0.25),
		SpeechLayer.Priority.STORY, float(line[2]))


## Where you stand to talk to the officer: on your side of him.
func _talk_point(you: Unit) -> Vector3:
	var officer := _officer_cover.origin if _officer else DOORS
	var toward := Flat.of(you.global_position - officer).normalized()
	var map := mission.get_world_3d().navigation_map
	return Flat.of(NavigationServer3D.map_get_closest_point(map, officer + toward * TALK_DISTANCE))


## True the first time `condition` holds for `key`.
func _once(key: StringName, condition: bool) -> bool:
	if _taught.has(key) or not condition:
		return false
	_taught[key] = true
	return true


## A tip with time frozen. "Got it" lets time run again, and so does just carrying
## on: a new order does it, and so does Space, which leaves the tip up for as long
## as it takes to read, or until there's something newer to teach. Left alone,
## it goes by itself once it has been up long enough to read.
func _lesson(title: String, text: String) -> void:
	var tree := get_tree()
	tree.paused = true
	# The dictionary is shared with the lambdas; plain locals would be copies.
	var now := {ordered = false, frozen = true, ran = 0.0, known = _pending.size()}
	var on_order := func(_queued: bool) -> void: now.ordered = true
	mission.squad_command.order_issued.connect(on_order)
	var read_time := _reading(text)
	var shown := _time
	var moved_on := func() -> bool:
		if not tree.paused:
			now.frozen = false
			now.ran += get_process_delta_time()
		return now.ordered or _mission_over or now.ran > read_time \
			or (now.ran > READ_TIME and _pending.size() > now.known) \
			or (now.frozen and _time - shown > read_time + FROZEN_EXTRA)
	var dismissed := func() -> void:
		# Not if they let time run and stopped it again themselves.
		if now.frozen and not _mission_over:
			tree.paused = false
	await objectives.tip(title, text, moved_on, dismissed)
	mission.squad_command.order_issued.disconnect(on_order)


## A story scene with time frozen.
func _scene(lines: Array) -> void:
	get_tree().paused = true
	objectives.hide()
	await dialog.play(lines)
	if not _mission_over:
		mission.camera_rig.follow(mission.operators)
		get_tree().paused = false


func _in_side_room(you: Unit) -> bool:
	var name := _room_name(you)
	return name != "" and name != "Main hall" and name != "Classroom wing"


func _room_name(you: Unit) -> String:
	var room := Room.find_at(get_tree().get_nodes_in_group(&"rooms"), you.global_position)
	return room.display_name if room else ""


# --- Events ---------------------------------------------------------------------

func _on_gunfire(shooter: Unit) -> void:
	if not _clock_started:
		return
	if shooter.team == Unit.Team.HOSTILES:
		_pending[&"gunfire"] = true
		_heard_at = shooter.global_position
	elif not mission.operators.is_empty() and shooter == mission.operators[0]:
		_shots += 1


func _on_unit_killed(victim: Unit, _killer: Unit) -> void:
	if victim.team == Unit.Team.HOSTILES:
		_pending[&"kill"] = true


func _on_you_damaged(amount: float, _source: Unit) -> void:
	_damage_taken += amount
	_pending[&"hit"] = true


func _on_hostile_damaged(_amount: float, source: Unit) -> void:
	if not mission.operators.is_empty() and source == mission.operators[0]:
		_hits += 1


# --- The second gunman ---------------------------------------------------------

func _hold_back_second_shooter() -> void:
	var marker := mission.get_node_or_null("SecondShooter") as Node3D
	if marker == null or mission.hostiles.size() < 2:
		return
	_second_shooter = mission.hostiles[1]
	_second_shooter.global_position = marker.global_position
	_second_shooter.face_direction(-marker.global_basis.z, true)
	_second_shooter.set_dormant(true)


## Gunfire from the far end of the school, right after the first one falls.
func _release_second_shooter() -> void:
	if _second_shooter == null or _second_shooter.is_dead:
		return
	_second_shooter.set_dormant(false)
	Hearing.gunfire(_second_shooter)
	Sfx.play(_second_shooter, Sfx.gun_name(_second_shooter.weapon.weapon, false))


# --- The car and the officer ----------------------------------------------------

## Door opens, you step out of the driver's seat to your spot, door shuts.
## Runs while paused, so the figure is animated by hand.
func _exit_car(you: Unit, car: Car) -> void:
	await car.open_door(true).finished
	var seat := car.to_global(car.to_local(car.driver_exit_point()) + Vector3(0, 0, 0.75))
	var away := you.global_position - seat
	away.y = 0.0
	you.face_direction(away, true)
	you.visual.position = Vector3(seat.x - you.global_position.x, 0.0, seat.z - you.global_position.z)
	you.model.forced_speed = 1.6
	you.model.process_mode = Node.PROCESS_MODE_ALWAYS
	you.visible = true
	var step := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	step.tween_property(you.visual, ^"position", Vector3.ZERO, 0.8)
	await step.finished
	you.model.forced_speed = -1.0
	you.model.process_mode = Node.PROCESS_MODE_INHERIT
	car.open_door(false, 0.25)
	you.face_direction(Vector3.RIGHT, true)


## Points the camera at what the story is talking about.
func _on_cue(name: String) -> void:
	match name:
		"school":
			_focus(Vector3(-9.0, 0.0, 0.0))
		"shots":
			_focus(Vector3(-11.5, 0.0, 0.8))
		"surrender":
			_surrender()
		"county":
			_county_comes_in()
		"kemp_fires":
			_kemp_fires()
		"ashley":
			_focus(Vector3(20.0, 0.0, 0.0))
		"sro_runs":
			_officer_flees()
		"sro_walks_in":
			_officer_walks_in()
		"officer_refuses":
			if _officer:
				_officer.shake_head()
		"officer":
			if _officer:
				_focus(_officer.global_position)
		"you":
			if not mission.operators.is_empty():
				_focus(mission.operators[0].global_position)


## The officer comes sprinting down the main hall in a panic, out the front
## doors and down behind his cruiser. The camera follows him.
func _officer_flees() -> void:
	if _officer == null:
		return
	var route: Array[Vector3] = [OFFICER_START, Vector3(-8.0, 0, -0.4), Vector3(-12.0, 0, 0.5),
		Vector3(-14.8, 0, 1.2), _officer_cover.origin]
	_officer.global_position = route[0]
	_officer.pose = UnitModel.Pose.STAND
	_officer.panicked = true
	_officer.forced_speed = 5.0
	_officer.visible = true
	if _focus_tween and _focus_tween.is_valid():
		_focus_tween.kill()
	mission.camera_rig.target = _officer
	_officer_move = _walk(_officer, route, 4.2)
	_officer_move.tween_callback(_officer_reach_cover)


## Down behind the cruiser, cowering (also where he ends up if the scene is
## skipped before he gets there).
func _officer_reach_cover() -> void:
	if _officer == null or (_officer.visible and _officer.pose == UnitModel.Pose.COWER):
		return
	if _officer_move and _officer_move.is_valid():
		_officer_move.kill()
	if mission.camera_rig.target == _officer:
		mission.camera_rig.target = null
	_officer.global_transform = _officer_cover
	_officer.forced_speed = -1.0
	_officer.panicked = false
	_officer.pose = UnitModel.Pose.COWER
	_officer.visible = true


# --- Shouts -----------------------------------------------------------------------

## A yelled line shows over the speaker in the world.
func _on_shout(speaker: String, text: String) -> void:
	_clear_bubble()
	var figure: Node3D = null
	match speaker:
		StoryText.PLAYER:
			figure = mission.operators[0] if not mission.operators.is_empty() else null
		StoryText.OFFICER:
			figure = _officer
		StoryText.DEPUTY:
			figure = _deputies[0] if not _deputies.is_empty() else null
	if figure == null:
		return
	mission.speech.say(figure, text, StoryText.speaker_color(speaker).lightened(0.25),
		SpeechLayer.Priority.STORY, INF)
	_focus(figure.global_position)


func _clear_bubble() -> void:
	mission.speech.clear()


# --- The aftermath ---------------------------------------------------------------

## Weapon on the floor, on your knees, hands on your head.
func _surrender() -> void:
	var you: Unit = mission.operators[0]
	you.model.process_mode = Node.PROCESS_MODE_ALWAYS
	you.model.pose = UnitModel.Pose.SURRENDER
	you.debug_label.hide()
	_focus(you.global_position)


## The deputies come through the front doors and close in on you, rifles up.
func _county_comes_in() -> void:
	if not _deputies.is_empty():
		return
	var you: Unit = mission.operators[0]
	var path := _path_to(COUNTY_START, you.global_position)
	var kit := Loadout.new()
	kit.primary = ItemCatalog.get_item(&"carbine")
	kit.armor = ItemCatalog.get_item(&"plate_carrier")
	for i in DEPUTIES:
		var deputy := UnitModel.new()
		deputy.process_mode = Node.PROCESS_MODE_ALWAYS
		mission.add_child(deputy)
		deputy.build(UnitModel.Preset.OFFICER, kit)
		deputy.aim_override = true
		var start := COUNTY_START + Vector3(-1.0 * i, 0, 0.6 * (i % 2))
		deputy.global_position = start
		_deputies.append(deputy)
		# A loose arc in front of you, each a little further back.
		var stop := _cut_path(path, DEPUTY_STANDOFF + 0.6 * (i / 2))
		var end := stop.back() as Vector3
		var across := (end - you.global_position).cross(Vector3.UP).normalized()
		end += across * (0.9 if i % 2 == 0 else -0.9)
		var route: Array = [start]
		route.append_array(stop.slice(1, stop.size() - 1))
		route.append(end)
		_walk_figure(deputy, route, DEPUTY_SPEED, 0.45 * i, you.global_position)
	_focus(Vector3(-13.0, 0.0, 0.5))
	mission.camera_rig.follow(_deputies.slice(0, 1))


## Kemp gets up, draws, and follows County in. Last, and shaking.
func _officer_walks_in() -> void:
	if _officer == null:
		return
	var you: Unit = mission.operators[0]
	var kit := Loadout.new()
	kit.primary = ItemCatalog.get_item(&"pistol")
	_officer.build(UnitModel.Preset.OFFICER, kit)
	_officer.pose = UnitModel.Pose.STAND
	_officer.panicked = false
	_officer.aim_override = true
	var route := _cut_path(_path_to(_officer.global_position, you.global_position), KEMP_STANDOFF)
	_walk_figure(_officer, route, 1.6, 0.0, you.global_position)
	mission.camera_rig.follow([_officer])


## The shot. Everyone snaps to where they were headed, Kemp fires, you go down.
func _kemp_fires() -> void:
	var you: Unit = mission.operators[0]
	for figure: UnitModel in _walks.keys():
		_finish_walk(figure)
	if _officer == null:
		return
	var muzzle := _officer.global_position + Vector3.UP * 1.35 - _officer.global_basis.z * 0.5
	_shot_line(muzzle, you.global_position + Vector3.UP * 1.0)
	Flashbang.burst(muzzle, Color(1.0, 0.8, 0.45), 4.0)
	you.model.pose = UnitModel.Pose.STAND
	var fall := get_tree().create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	fall.tween_property(you.visual, ^"rotation:x", -PI / 2.0, 0.35).set_ease(Tween.EASE_IN)
	fall.tween_property(you.visual, ^"position:y", 0.14, 0.35)
	_focus(you.global_position)


## Walks a standalone figure along points after a delay, then faces `look`.
func _walk_figure(figure: UnitModel, route: Array, speed: float, delay: float, look: Vector3) -> void:
	var face := look - (route.back() as Vector3)
	_walks[figure] = {end = route.back(), face = face}
	var tween := create_tween()
	tween.tween_interval(delay)
	tween.tween_callback(func() -> void: figure.forced_speed = speed)
	for i in range(1, route.size()):
		var from: Vector3 = route[i - 1]
		var to: Vector3 = route[i]
		if from.distance_to(to) < 0.05:
			continue
		var yaw := atan2(-(to.x - from.x), -(to.z - from.z))
		tween.tween_callback(func() -> void: figure.rotation.y = yaw)
		tween.tween_property(figure, ^"global_position", to, from.distance_to(to) / speed)
	tween.tween_callback(_finish_walk.bind(figure))
	_walks[figure].tween = tween


func _finish_walk(figure: UnitModel) -> void:
	var walk: Dictionary = _walks.get(figure, {})
	if walk.is_empty():
		return
	if walk.has("tween") and (walk.tween as Tween).is_valid():
		(walk.tween as Tween).kill()
	figure.global_position = walk.end
	figure.forced_speed = 0.0
	var face: Vector3 = walk.face
	if face.length_squared() > 0.01:
		figure.rotation.y = atan2(-face.x, -face.z)
	_walks.erase(figure)


## A navmesh path between two points (straight line if there isn't one).
func _path_to(from: Vector3, to: Vector3) -> Array:
	var map := mission.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, from, to, true)
	var result: Array = []
	for point in path:
		result.append(Vector3(point.x, 0.0, point.z))
	if result.size() < 2:
		result = [from, to]
	return result


## The path, cut short so it stops `short` metres before its end.
func _cut_path(path: Array, short: float) -> Array:
	var total := 0.0
	for i in range(1, path.size()):
		total += (path[i - 1] as Vector3).distance_to(path[i])
	var keep := maxf(0.0, total - short)
	var result: Array = [path[0]]
	var walked := 0.0
	for i in range(1, path.size()):
		var a: Vector3 = path[i - 1]
		var b: Vector3 = path[i]
		var step := a.distance_to(b)
		if walked + step >= keep:
			result.append(a.lerp(b, (keep - walked) / maxf(step, 0.001)))
			return result
		result.append(b)
		walked += step
	return result


## A bright bullet line that lingers a moment, even while paused.
func _shot_line(from: Vector3, to: Vector3) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	var line := MeshInstance3D.new()
	line.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.9, 0.55)
	line.material_override = material
	line.top_level = true
	mission.add_child(line)
	get_tree().create_timer(0.25, true).timeout.connect(line.queue_free)


## Moves a standalone figure along points at a speed, turning to face each leg.
func _walk(figure: Node3D, route: Array, speed: float) -> Tween:
	var tween := create_tween()
	for i in range(1, route.size()):
		var from: Vector3 = route[i - 1]
		var to: Vector3 = route[i]
		var yaw := atan2(-(to.x - from.x), -(to.z - from.z))
		tween.tween_callback(func() -> void: figure.rotation.y = yaw)
		tween.tween_property(figure, ^"global_position", to, from.distance_to(to) / speed)
	return tween


func _focus(point: Vector3) -> Tween:
	var camera: CameraRig = mission.camera_rig
	camera.stop_following()
	if _focus_tween and _focus_tween.is_valid():
		_focus_tween.kill()
	_focus_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_focus_tween.tween_property(camera, ^"global_position", Vector3(point.x, camera.global_position.y, point.z), 1.2)
	return _focus_tween


# --- Markers --------------------------------------------------------------------

func _label_marker(parent: Node3D, text: String, offset: Vector3, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 96
	label.outline_size = 18
	label.pixel_size = 0.006
	label.modulate = color
	label.position = offset
	label.set_meta(&"base_y", offset.y)
	parent.add_child(label)
	_markers.append(label)
	return label


func _remove_marker(marker: Node3D) -> void:
	_markers.erase(marker)
	if is_instance_valid(marker):
		for child in marker.get_children():
			_markers.erase(child)
		marker.queue_free()


# --- Ending ---------------------------------------------------------------------

func _on_mission_finished(success: bool) -> void:
	_mission_over = true
	objectives.hide()
	if mission.fog:
		mission.fog.set_shading(false)
	await get_tree().process_frame
	get_tree().paused = true
	if success:
		await dialog.play(StoryText.TUTORIAL_OUTRO)
		await _debrief()
		_finish_tutorial()
	else:
		await dialog.play(StoryText.TUTORIAL_FAILED)
		get_tree().paused = false
		get_tree().reload_current_scene()


## After-action card: how it went, against the fifteen minutes County needed.
func _debrief() -> void:
	var accuracy := 0 if _shots == 0 else roundi(100.0 * _hits / _shots)
	var lines := [
		["Time inside", _clock(_time_inside)],
		["County's ETA", _clock(COUNTY_ETA)],
		["Gunmen stopped", "%d / %d" % [mission.hostiles.size() - mission.alive_hostiles(), mission.hostiles.size()]],
		["Shots fired", str(_shots)],
		["Hits", "%d  (%d%%)" % [_hits, accuracy]],
		["Damage taken", "%d" % roundi(_damage_taken)],
		["Shot after it was over", "by Officer Kemp, SRO"],
		["School seen", "%d%%" % roundi(mission.clearance.progress() * 100.0)],
	]
	var card := DebriefCard.new()
	mission.get_node("UI").add_child(card)
	await card.present("Ashford Elementary", "After action", lines,
		"%s went in alone, with a pistol, and didn't wait." % StoryText.PLAYER_FULL_NAME)
	card.queue_free()


func _clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func _finish_tutorial() -> void:
	GameState.tutorial_done = true
	get_tree().paused = false
	get_tree().change_scene_to_file(HUB_SCENE)
