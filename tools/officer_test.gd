extends SceneTree
## Plays the school's opening. Whatever was ordered first, you run to the
## officer and ask. Shots start on cue, and you don't go in until told to.
##   godot4 --headless --fixed-fps 60 -s tools/officer_test.gd -- wait|early|during|play|carry_on [trace frames]
## wait: no order for 20 s. early: sent inside while time was still frozen.
## during: sent inside while he's talking. play: keep giving orders to the end.
## carry_on: the same, but tips are never clicked away: Space or an order has to do.

const INSIDE_X := -14.0
const WAIT := 20.0

var _shots: Array[float] = []
var _clock := 0.0
var _tips: Array[String] = []
var _never_click := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mode: String = OS.get_cmdline_user_args()[0]
	var trace := int(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else 0
	root.get_node("GameState").new_campaign()
	root.get_node("Events").gunfire.connect(func(who):
		if who.team == 1:
			_shots.append(_clock))
	var mission = load("res://scenes/mission/school_tutorial.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	var director = mission.get_children().filter(func(n): return n.has_method("_ask_officer"))[0]
	var you = mission.operators[0]
	var squad = mission.squad_command
	var result := []
	if mode == "carry_on":
		mode = "play"
		_never_click = true
	var went_to_him := mode == "early"
	mission.finished.connect(func(won): result.append(won))
	var inside := Vector3(-8, 0, 0)
	# The car and the lessons, with time frozen.
	for frame in 60000:
		await process_frame
		if director._clock_started:
			break
		_click_through(director)
		var title: String = director.objectives._title.text
		if "Look around" in title:
			mission.camera_rig.global_position += Vector3(1, 0, 0)
		elif "Select" in title and squad.selected.is_empty():
			squad.select(mission.operators)
		elif "Get to the officer" in title and not you.has_order:
			if mode == "early":
				you.give_order(inside)
			else:
				# The way the lesson says: right-click him.
				var chest: Vector3 = director._officer.global_position + Vector3.UP * 0.6
				var screen: Vector2 = root.get_camera_3d().unproject_position(chest)
				went_to_him = squad._person_at(screen) == director._officer and squad.person_hint(director._officer) == "Go to Officer Kemp"
				squad._click_order(screen, false, false)
				went_to_him = went_to_him and you.has_order and you.orders[0].distance_to(director._officer.global_position) < 2.0
		elif "Go" in title and you.has_order:
			paused = false
	var talk_start := -1.0
	var talk_end := -1.0
	var told := -1.0
	var covered := 0
	var in_before_told := false
	var next_order := 0.0
	for frame in 36000:
		await physics_frame
		_click_through(director)
		if paused and result.is_empty():
			continue
		_clock += 1.0 / 60.0
		if trace > 0 and frame % trace == 0:
			print("%.0fs at %s %s task %s order %s speed %.1f hostiles %s" % [_clock, you.global_position.snappedf(0.1), you.activity(),
				you.cqb_task.get("kind", "-"), you.orders, you.velocity.length(),
				mission.hostiles.map(func(h): return [h.global_position.snappedf(0.1), h.is_dead, h.dormant, h.staged, h.custody, h.activity()])])
		var talking: bool = you.cqb_task.get("kind", "") == "talk"
		if talking:
			# Nobody's line may cover either of them.
			for line in mission.speech._lines:
				if not line.panel.visible:
					continue
				for figure in [you, director._officer]:
					if line.panel.get_rect().intersects(mission.speech.figure_rect(figure, root.get_camera_3d())):
						covered += 1
		if talking and talk_start < 0.0:
			talk_start = _clock
		if talk_start >= 0.0 and talk_end < 0.0 and not talking:
			talk_end = _clock
		if told < 0.0 and (talking and _clock - talk_start > 3.0 if mode == "during" else talk_end >= 0.0 and _clock - talk_end > WAIT):
			told = _clock
			if mode != "during":
				# The way the objective says: right-click the front doors, or just
				# inside them.
				squad.select(mission.operators)
				squad._click_order(root.get_camera_3d().unproject_position(Vector3(-14 if mode == "wait" else -13, 0, 0)), false, false)
			else:
				you.give_order(inside)
		var is_inside: bool = you.global_position.x > INSIDE_X
		if is_inside and told < 0.0:
			in_before_told = true
		if mode == "play" and told >= 0.0 and _clock > next_order and not you.has_order and not result:
			# Go to the latest shots, like a player would.
			next_order = _clock + 1.0
			for hostile in mission.hostiles:
				if hostile.in_play() and not hostile.dormant:
					you.give_order(hostile.global_position)
		if (is_inside and mode != "play") or in_before_told or not result.is_empty():
			var first: float = _shots[0] - talk_start if not _shots.is_empty() else -1.0
			var waiting := _shots.filter(func(t): return t > talk_end and t < told).size()
			var ok: bool = not in_before_told and first > 5.0 and first < 9.0 and talk_end - talk_start < 12.0 and covered == 0 and went_to_him
			if mode != "during":
				ok = ok and waiting >= 3
			if mode == "play":
				ok = ok and result == [true]
			print("OFFICER %s %s talk %.1fs, first shots %.1fs into it, %d while waiting, told after %.1fs, %s" % [mode,
				"OK" if ok else "WRONG", talk_end - talk_start, first, waiting, told - talk_end,
				"went in by himself" if in_before_told else "finished at %.0fs" % _clock])
			print("  frames with a bubble over someone: %d" % covered)
			print("  tips %s" % [_tips])
			paused = false
			quit(0 if ok else 1)
			return
	print("OFFICER %s TIMEOUT at %s orders %s: %s" % [mode, you.global_position, you.orders, director.objectives._title.text])
	quit(1)


func _click_through(director) -> void:
	if director.dialog.playing:
		director.dialog.next_pressed.emit()
	elif paused and director.objectives._title.text.begins_with("TIP"):
		var title: String = director.objectives._title.text
		if not _tips.has(title):
			_tips.append(title)
		if not _never_click:
			director.objectives.acknowledged.emit()
		elif _tips.size() % 2:
			paused = false
		else:
			# Any order will do.
			var mission = director.mission
			mission.squad_command.select(mission.operators)
			mission.operators[0].give_order(mission.operators[0].global_position)
			mission.squad_command.order_issued.emit(false)
