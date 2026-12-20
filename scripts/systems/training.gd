class_name Training
## Raising stats between missions, through drills at the company's training
## ground. Each drill works a set of stats (value: share of BASE_GAIN).
##
## The MOUT house is the one that grows: tape on the floor, then plywood
## walls, then a full house. Once that stands, a rehearsal house (a 1:1
## mockup of the next raid) can be built per mission: see
## GameState.build_rehearsal.

const BASE_GAIN := 8.0
const MOUT := &"mout"

const DRILLS := {
	&"pt": {name = "PT", cost = 300, stats = {&"cardio": 0.8, &"strength": 0.6, &"mobility": 0.6},
		summary = "Runs, weights and the obstacle course."},
	&"jiujitsu": {name = "Jiu-jitsu", cost = 300, stats = {&"grappling": 1.0, &"strength": 0.3, &"composure": 0.3},
		summary = "Takedowns, control and cuffing on the mats. Being sat on teaches calm."},
	&"range": {name = "Flat range", cost = 300, stats = {&"aim": 1.0, &"reflexes": 0.4},
		summary = "Draw, sights, trigger. Paper doesn't shoot back."},
}

## The MOUT house by level. upgrade_cost is what it takes to get there.
const MOUT_LEVELS: Array[Dictionary] = [
	{name = "Tape house", cost = 300, upgrade_cost = 0, required_tier = 0,
		stats = {&"tactics": 0.8},
		summary = "Tape on the floor for walls. Pure footwork: entries, corners, staying off each other's muzzle."},
	{name = "Plywood shoot house", cost = 400, upgrade_cost = 2500, required_tier = 0,
		stats = {&"tactics": 1.0, &"reflexes": 0.6},
		summary = "Real walls and doorways, so nobody can see round the corner any more. Targets in the rooms."},
	{name = "Full MOUT house", cost = 500, upgrade_cost = 8000, required_tier = 1,
		stats = {&"tactics": 1.2, &"reflexes": 0.8, &"composure": 0.8},
		summary = "Doors to breach, furniture, flashbangs, and role players firing marking rounds."},
]

## Building a rehearsal house: a share of the contract's budget.
const REHEARSAL_BUDGET_SHARE := 0.15
const REHEARSAL_MIN_COST := 1500
## What operators who rehearsed a raid bring to it (that mission only).
const REHEARSED_BONUS := {&"tactics": 20, &"reflexes": 10}


static func drill_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(DRILLS.keys())
	ids.append(MOUT)
	return ids


static func drill(id: StringName, mout_level: int) -> Dictionary:
	return MOUT_LEVELS[mout_level] if id == MOUT else DRILLS[id]


## Points each stat would gain. Shrinks as a stat nears the cap.
static func gains(op: OperatorData, id: StringName, mout_level: int) -> Dictionary:
	var result := {}
	var stats: Dictionary = drill(id, mout_level).stats
	for stat: StringName in stats:
		var left := OperatorData.STAT_MAX - op.get_stat(stat)
		if left > 0:
			var gain := ceili(BASE_GAIN * float(stats[stat]) * left / float(OperatorData.STAT_MAX))
			result[stat] = clampi(gain, 1, left)
	return result


## Runs the drill and returns the total points gained.
static func train(op: OperatorData, id: StringName, mout_level: int) -> int:
	var total := 0
	var gained := gains(op, id, mout_level)
	for stat: StringName in gained:
		op.set_stat(stat, op.get_stat(stat) + int(gained[stat]))
		total += int(gained[stat])
	return total


static func rehearsal_cost(contract: ContractData) -> int:
	return maxi(REHEARSAL_MIN_COST, roundi(contract.budget * REHEARSAL_BUDGET_SHARE))


## A copy of the operator as they go into a raid they've rehearsed.
static func rehearsed(op: OperatorData) -> OperatorData:
	var copy: OperatorData = op.duplicate()
	for stat: StringName in REHEARSED_BONUS:
		copy.set_stat(stat, copy.get_stat(stat) + int(REHEARSED_BONUS[stat]))
	return copy


## Random stat points on level-up.
static func level_up(op: OperatorData, rng: RandomNumberGenerator, points := 5) -> void:
	for i in points:
		var stat: StringName = OperatorData.STATS[rng.randi() % OperatorData.STATS.size()]
		op.set_stat(stat, op.get_stat(stat) + 1)
