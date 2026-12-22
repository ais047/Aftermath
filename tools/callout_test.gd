extends SceneTree
## Sends the squad through the house's back door and checks what they tell each
## other, in order.
##   godot4 --headless --fixed-fps 60 -s tools/callout_test.gd -- locked|unlocked|quiet|nopicks|alone

## What has to be heard, in this order (parts of lines).
const WANTED := {
	"locked": ["Checking the door", "It's locked.", "Prying it", "Flash out", "bedroom clear!"],
	"unlocked": ["Checking the door", "Unlocked! Kicking it", "Flash out", "bedroom clear!"],
	"quiet": ["Checking the door...", "It's locked.", "Picking it", "bedroom clear."],
	"nopicks": ["Checking the door...", "It's locked. No picks", "pry it", "Flash out", "bedroom clear!"],
	"alone": [],
}


## Stands in the speech group and writes down what's said.
class Ear:
	extends Node
	var heard: Array = []
	var clock := 0

	func say(speaker, text, _color, _priority, _seconds := 2.5, _voice := 0) -> void:
		heard.append([clock, speaker.data.callsign, text])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mode: String = OS.get_cmdline_user_args()[0]
	seed(7)
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	mission.hostiles[0].set_dormant(true)
	var ear := Ear.new()
	ear.add_to_group(&"speech")
	root.add_child(ear)
	var squad = mission.squad_command
	var door = mission.get_node("Level/Doorways/Yard")
	for member in mission.operators:
		member.data.tactics = 80
		# Seasoned enough to go in quiet (Unit.QUIET_LEVEL).
		member.data.level = maxi(member.data.level, 3)
		member.loadout.primary = load("res://resources/items/smg.tres")
		member.loadout.utility.clear()
		member.loadout.utility.append(load("res://resources/items/flashbang.tres"))
	mission.operators[2].loadout.utility.append(load("res://resources/items/haligan.tres"))
	if mode == "quiet":
		mission.operators[3].loadout.utility.append(load("res://resources/items/lockpick.tres"))
	door.door_node.locked = mode != "unlocked"
	if mode == "alone":
		for other in mission.operators.slice(1):
			other.global_position += Vector3(60, 0, 60)
	squad.select(mission.operators.slice(0, 1 if mode == "alone" else 4))
	var before: String = squad.door_hint(door)
	squad.order_through(door, false, 1 if mode in ["quiet", "nopicks"] else 2)
	var after := ""
	for frame in 5400:
		await physics_frame
		ear.clock = frame
		if after == "" and door.door_node.tried:
			after = squad.door_hint(door)
		if frame > 60 and mission.operators.all(func(m): return m.cqb_task.is_empty() and not m.has_order and m.door_job.is_empty()):
			break
	for line in ear.heard:
		print("  %5.1fs %-8s %s" % [line[0] / 60.0, line[1], line[2]])
	var ok := true
	var from := 0
	for want in WANTED[mode]:
		var at := -1
		for i in range(from, ear.heard.size()):
			if want in ear.heard[i][2]:
				at = i
				break
		if at < 0:
			ok = false
			print("WRONG: nobody said '%s' in its turn" % want)
		else:
			from = at
	# Announcing themselves at the door is for the people inside, not the team.
	var team_talk := ear.heard.filter(func(line: Array) -> bool: return not "coming in!" in line[2])
	if mode == "alone" and not team_talk.is_empty():
		ok = false
		print("WRONG: he's talking to himself: %s" % [ear.heard])
	var busiest := 0
	for line in ear.heard:
		busiest = maxi(busiest, ear.heard.filter(func(l): return l[0] >= line[0] and l[0] < line[0] + 120).size())
	print("hint '%s' then '%s'; at most %d lines in 2 s" % [before, after, busiest])
	if "locked" in before or not ("(unlocked)" if mode == "unlocked" else "(locked)") in after:
		ok = false
		print("WRONG: the label doesn't say what they found")
	print("CALLOUT %s %s" % [mode, "OK" if ok else "FAILED"])
	quit(0 if ok else 1)
