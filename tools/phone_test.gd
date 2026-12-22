extends SceneTree
## Plays every scene with texts on the phone and checks the layout: bubbles on
## the right side, inside the chat, not overlapping, with the newest in full.
##   godot4 --headless --fixed-fps 60 -s tools/phone_test.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var dialog: GDScript = load("res://scenes/ui/dialog_box.gd")
	var story = load("res://scripts/story/story_text.gd")
	var ok := true
	var scenes := 0
	var constants: Dictionary = story.get_script_constant_map()
	for key in constants:
		if not constants[key] is Array:
			continue
		var lines: Array = constants[key].filter(func(l): return l is Array and l.size() > 2 and l[2] is String and l[2] == "phone")
		if lines.is_empty():
			continue
		scenes += 1
		var box = dialog.new()
		root.add_child(box)
		paused = true
		box.play(lines)
		var phone = box._phone
		for i in lines.size():
			while not box._advance_hint.visible:
				await process_frame
			for settle in 20:
				await process_frame
			var handset: Rect2 = phone.get_global_rect()
			var chat := Rect2(handset.position + phone.CHAT.position, phone.CHAT.size)
			var bubbles: Array = phone.bubbles()
			var newest: Rect2 = bubbles.back().get_global_rect()
			var mine: bool = lines[i][0] == "John"
			var side: bool = absf(newest.end.x - chat.end.x) < 1.0 if mine else absf(newest.position.x - chat.position.x) < 1.0
			var fits: bool = chat.encloses(newest) and Rect2(0, 0, 1920, 1080).encloses(handset)
			var apart := true
			for b in range(1, bubbles.size()):
				apart = apart and bubbles[b].get_global_rect().position.y >= bubbles[b - 1].get_global_rect().end.y
			var good: bool = side and fits and apart and bubbles.size() == i + 1 and phone._name.text != ""
			ok = ok and good
			print("  %s %d %s with %s: bubble %s in chat %s phone %s" % [key, i, "ok" if good else "WRONG", phone._name.text, newest, chat, handset])
			box.next_pressed.emit()
			await process_frame
			await process_frame
		while box.playing:
			await process_frame
		box.free()
	print("PHONE %s %d scenes" % ["OK" if ok and scenes > 0 else "WRONG", scenes])
	quit(0 if ok and scenes > 0 else 1)
