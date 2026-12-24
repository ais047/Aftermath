extends SceneTree
## Plays the school tutorial headless with nobody at the controls, apart from
## clicking through the story, and checks it gets to the debrief on its own:
## every lesson moves on, John moves in, follows the gunfire and stops both
## gunmen.
##
##   godot4 --headless --fixed-fps 60 -s tools/tutorial_test.gd [-- trace]
##
## Stops at the debrief card (before the hub, which would touch the save).

const SCENE := "res://scenes/mission/school_tutorial.tscn"
## Mission seconds (60 frames each) before it counts as stuck.
const LIMIT := 600.0

var _frames := 0
var _mission: Node
var _director: Node
var _trace := false
var _last_title := ""
var _last_report := -INF
var _finished := false
var _won := false


func _initialize() -> void:
	_trace = "trace" in OS.get_cmdline_user_args()
	change_scene_to_file(SCENE)


func _process(_delta: float) -> bool:
	_frames += 1
	var seconds := _frames / 60.0
	if _mission == null:
		_mission = current_scene
		if _mission:
			_director = _mission.get_node_or_null("TutorialDirector")
			_mission.finished.connect(func(success: bool) -> void:
				_finished = true
				_won = success
				print("  %6.1f s  mission finished: %s" % [_frames / 60.0, "won" if success else "lost"]))
		return false
	# Click through the story, as a reader would.
	for dialog in get_nodes_in_group(&"dialog"):
		if dialog.playing and dialog._advance_hint.visible and _frames % 20 == 0:
			dialog.next_pressed.emit()
	for card in _mission.find_children("*", "DebriefCard", true, false):
		if _won:
			print("TUTORIAL TEST OK: reached the debrief at %.0f s" % seconds)
		else:
			print("TUTORIAL TEST WRONG: debrief without stopping the gunmen")
		quit(0 if _won else 1)
		return true
	_watch(seconds)
	if seconds > LIMIT:
		_stuck(seconds)
		quit(1)
		return true
	return false


## Prints each new objective or tip, and where John is now and then.
func _watch(seconds: float) -> void:
	var panel: Node = _director.objectives if _director else null
	var title := ""
	if panel and panel.visible:
		for label in panel.find_children("*", "Label", true, false):
			if (label as Label).text.begins_with("OBJECTIVE") or (label as Label).text.begins_with("TIP"):
				title = (label as Label).text
				break
	if title != _last_title:
		_last_title = title
		if title != "":
			print("  %6.1f s  %s" % [seconds, title])
	if _trace and seconds - _last_report > 10.0 and not _mission.operators.is_empty():
		_last_report = seconds
		var you: Node3D = _mission.operators[0]
		print("  %6.1f s    you at %s  %s  order %s  task %s  paused %s  alive hostiles %d" % [seconds,
			(you.global_position * Vector3(1, 0, 1)).snapped(Vector3.ONE * 0.1), you.debug_label.text.replace("\n", " / "),
			you.has_order, you.cqb_task.get("kind", "-"), paused, _mission.alive_hostiles()])


func _stuck(seconds: float) -> void:
	print("TUTORIAL TEST WRONG: stuck at %.0f s on \"%s\" (paused %s, finished %s)" % [seconds, _last_title, paused, _finished])
	if _director:
		print("  taught: %s  pending: %s" % [_director._taught.keys(), _director._pending.keys()])
	if not _mission.operators.is_empty():
		var you: Node3D = _mission.operators[0]
		print("  you at %s, %s, order %s" % [(you.global_position * Vector3(1, 0, 1)), you.debug_label.text.replace("\n", " / "), you.has_order])
