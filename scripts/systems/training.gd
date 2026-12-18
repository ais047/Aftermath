class_name Training
## Raising stats between missions.

const COST := 300
const BASE_GAIN := 8.0


## Gain shrinks as the stat approaches the cap.
static func gain_for(op: OperatorData, stat: StringName) -> int:
	return maxi(1, ceili(BASE_GAIN * (1.0 - op.get_stat(stat) / float(OperatorData.STAT_MAX))))


static func train(op: OperatorData, stat: StringName) -> int:
	var gain := gain_for(op, stat)
	op.set_stat(stat, op.get_stat(stat) + gain)
	return gain


## Random stat points on level-up.
static func level_up(op: OperatorData, rng: RandomNumberGenerator, points := 4) -> void:
	for i in points:
		var stat: StringName = OperatorData.STATS[rng.randi() % OperatorData.STATS.size()]
		op.set_stat(stat, op.get_stat(stat) + 1)
