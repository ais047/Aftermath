extends SceneTree
## Checks the decision trees (Mind): what green and tough people choose in the
## same spot, and that an operator covers a teammate on the floor and then goes
## back to his orders.
##   godot4 --headless --fixed-fps 60 -s tools/mind_test.gd

const ROLLS := 600
## Mind.Plan values; -s scripts can't name project classes that need autoloads.
const FIGHT := 1
const FALL_BACK := 3
const COVER_MATE := 4
const HUNT := 6
const AMBUSH := 7
const DUCK := 9
const FREEZE := 11
const GIVE_UP := 13

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7)
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = true
	gs.contracts_completed = 1
	gs.tier = 1
	gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
	while gs.roster.size() < 4:
		gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
	var mission = load("res://scenes/mission/maps/gang_bar.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	for i in 30:
		await physics_frame
	var op = mission.operators[3]
	var guard = mission.hostiles[0]
	_expect(guard.is_threat(), "there is a guard to ask")
	for unit in [op, guard]:
		unit.cqb_task = {}
		unit.perception.contacts.clear()
		unit.nerve.supported = false
		unit.nerve.stress = 0.0
	# Panicking.
	op.nerve.stage = 3
	var green := _rates(op, 20, 20, 1)
	var tough := _rates(op, 85, 80, 8)
	print("operator panicking   green ", green, "  tough ", tough)
	_expect(green.get(FREEZE, 0.0) > tough.get(FREEZE, 0.0) + 0.1, "the green freeze more")
	_expect(tough.get(DUCK, 0.0) > green.get(DUCK, 0.0) + 0.1, "the tough get in cover")
	# Badly hurt with an enemy in view.
	op.nerve.stage = 0
	op.wounds.legs = 1
	op.wounds.arms = 1
	op.perception._add_contact(guard).visible = true
	green = _rates(op, 20, 20, 1)
	tough = _rates(op, 85, 80, 8)
	print("operator badly hurt  green ", green, "  tough ", tough)
	_expect(tough.get(FIGHT, 0.0) > green.get(FIGHT, 0.0) + 0.2, "the tough fight on when hurt")
	_expect(green.get(FALL_BACK, 0.0) > 0.4, "the green fall back")
	_expect(not green.has(GIVE_UP), "operators don't give up")
	# The same for a hostile: giving up is an option.
	guard.wounds.legs = 1
	guard.wounds.arms = 1
	guard.perception._add_contact(op).visible = true
	green = _rates(guard, 20, 20, 1)
	tough = _rates(guard, 85, 80, 8)
	print("hostile badly hurt   green ", green, "  tough ", tough)
	_expect(green.get(GIVE_UP, 0.0) > tough.get(GIVE_UP, 0.0) + 0.1, "shaky hostiles give up")
	# Knows they're here.
	guard.wounds.legs = 0
	guard.wounds.arms = 0
	guard.perception.contacts[op].visible = false
	green = _rates(guard, 80, 10, 1)
	print("hostile hears a step ", green)
	_expect(green.get(HUNT, 0.0) > 0.5, "a noise is mostly checked out")
	guard.raided = true
	green = _rates(guard, 80, 10, 1)
	tough = _rates(guard, 40, 95, 8)
	print("hostile knows a raid  bold ", green, "  clever ", tough)
	_expect(green.get(HUNT, 0.0) > tough.get(HUNT, 0.0) + 0.1, "the bold come looking, the clever wait")
	_expect(tough.get(AMBUSH, 0.0) > 0.4, "the clever set up an ambush")
	# Back to normal for the part that's played out.
	op.wounds.legs = 0
	op.wounds.arms = 0
	for unit in [op, guard]:
		unit.perception.contacts.clear()
		unit.brain.mind.drop()
	await _helps(mission)
	print("MIND TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


## Someone goes down on the way in: the nearest covers him, then carries on.
func _helps(mission) -> void:
	var casualty = mission.operators[1]
	casualty.wounds.down = 5.0
	casualty.wounds.freaked = true
	casualty._go_down()
	var helper = null
	for i in 200:
		await physics_frame
		for unit in mission.operators:
			if unit.brain.mind.plan == COVER_MATE:
				helper = unit
		if helper:
			break
		if i % 40 == 39:
			# Stacked on a door, carrying on is a fair choice too: ask again.
			casualty.wounds.down = 5.0
			for unit in mission.operators:
				unit.brain.mind._branch = ""
				unit.brain.mind._ended.clear()
	_expect(helper != null, "someone covers him")
	if helper == null:
		return
	for i in 120:
		await physics_frame
	_expect(helper.global_position.distance_to(casualty.global_position) < 2.5, "he stands by him")
	for i in 300:
		await physics_frame
		if helper.brain.mind.plan != COVER_MATE:
			break
	var spot: Vector3 = helper.global_position
	_expect(helper.brain.mind.plan != COVER_MATE, "he lets go once the other is up")
	var moved := 0.0
	for i in 400:
		await physics_frame
		moved = maxf(moved, helper.global_position.distance_to(spot))
	_expect(helper.is_dead or moved > 1.5, "he goes back to his orders")


func _rates(unit, composure: int, tactics: int, level: int) -> Dictionary:
	unit.data.composure = composure
	unit.data.tactics = tactics
	unit.data.level = level
	var mind = unit.brain.mind
	var counts := {}
	for i in ROLLS:
		mind._branch = ""
		mind._ended.clear()
		mind.plan = 0
		mind.decide()
		counts[mind.plan] = counts.get(mind.plan, 0) + 1
	for plan in counts:
		counts[plan] = snappedf(float(counts[plan]) / ROLLS, 0.01)
	return counts


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
