extends SceneTree
## Repeat the same bursts and hits with independent changes to resolve and service.
const STEP := 0.05


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var nerve_script = load("res://scripts/ai/nerve.gd")
	var veteran_breaks := 0
	var green_breaks := 0
	for profile in [[20, 1, 0], [20, 8, 25], [80, 1, 0], [80, 8, 25]]:
		var data = load("res://scripts/data/operator_data.gd").new()
		data.composure = profile[0]
		data.level = profile[1]
		data.missions = profile[2]
		var nerve = nerve_script.new()
		nerve.setup(data)
		var durations := [0.0, 0.0, 0.0, 0.0]
		var breaks := 0
		for frame in 1200:
			var previous: int = nerve.stage
			var cycle := frame % 240
			if cycle < 60 and cycle % 8 == 0:
				nerve.add(nerve_script.Event.SHOT)
				nerve.add(nerve_script.Event.MISS)
			if cycle == 40:
				nerve.add(nerve_script.Event.HIT)
			nerve.advance(STEP)
			durations[nerve.stage] += STEP
			if previous != nerve.stage and nerve.stage == nerve_script.Stage.BROKEN:
				breaks += 1
		print("Composure %d level %d missions %d | steady %.2f rattled %.2f pinned %.2f broken %.2f | breaks %d" % (profile + durations + [breaks]))
		if profile[0] == 20 and data.level == 1:
			green_breaks = breaks
		if profile[0] == 80 and data.level == 8:
			veteran_breaks = breaks
		if nerve.stage >= nerve_script.Stage.PINNED:
			push_error("Failed to recover")
			quit(1)
			return
	if green_breaks < 4 or veteran_breaks > 1:
		push_error("Unexpected nerve response")
		quit(1)
		return
	quit()
