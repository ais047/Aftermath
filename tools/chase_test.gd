extends SceneTree
## Balance check for arrests: plays a Chapter 1 map with a fugitive who always
## runs, and prints whether he was caught. Run through tools/chase_test.sh.
##
##   godot4 --headless --fixed-fps 60 -s tools/chase_test.gd -- [map] [squad size] [skill]
##
## skill sets Strength, Cardio and Grappling.

const TIME_LIMIT := 170.0
## Unit.Custody values; -s scripts can't use project classes.
const FREE := 0
const IN_CUSTODY := 4
const ESCAPED := 5


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var map := args[0]
	var skill := int(args[2])
	var game_state := root.get_node("GameState")
	game_state.new_campaign()
	game_state.autoplay = true
	for i in int(args[1]):
		var op = game_state._generate_unique(0.1)
		op.strength = skill
		op.cardio = skill
		op.grappling = skill
		game_state.roster.append(op)
	game_state.sign_contract(load("res://resources/contracts/fugitive_recovery.tres"))
	var mission = load("res://scenes/mission/maps/%s.tscn" % map).instantiate()
	root.add_child(mission)
	await mission.started
	var fugitive = mission.hostiles[0]
	var time := 0.0
	var forced := false
	# The mission pauses the game when it ends.
	while not paused and time < TIME_LIMIT:
		await physics_frame
		time += 1.0 / Engine.physics_ticks_per_second
		var action = fugitive.brain.current
		if not forced and fugitive.custody == FREE and action != null \
				and action.has_method("_start_fleeing") and action._challenged_at >= 0.0:
			action._start_fleeing()
			forced = true
	var result := "stall"
	if paused:
		result = {IN_CUSTODY: "caught", ESCAPED: "escaped"}.get(fugitive.custody, "other")
	print("CHASE %s %s" % [map, result])
	quit()
