class_name OperatorData
extends Resource
## A soldier on the roster: who they are, how good they are, what they carry.
## Hostiles use this too, generated per mission.

enum Status { READY, INJURED, KIA }

const STATS: Array[StringName] = [&"aim", &"reflexes", &"mobility", &"composure", &"tactics"]
const STAT_MAX := 100

@export var callsign := ""
@export var status := Status.READY
## Ray: on the roster and deployable, but the story needs him, so going down
## puts him in hospital instead of killing him.
@export var advisor := false
## Missions left until an injured operator is ready again.
@export var recovery_missions := 0

@export_group("Stats")
## Hit chance with any weapon.
@export_range(0, 100) var aim := 40
## How quickly they can act on a newly seen threat.
@export_range(0, 100) var reflexes := 40
## Move speed and how well they carry weight.
@export_range(0, 100) var mobility := 40
## How much accuracy they keep while under fire.
@export_range(0, 100) var composure := 40
## How often, and later how well, the AI makes decisions.
@export_range(0, 100) var tactics := 40

@export_group("Progress")
@export var level := 1
@export var xp := 0
@export var missions := 0
@export var kills := 0

@export_group("Equipment")
## Default kit. A copy is taken at the start of each run.
@export var loadout: Loadout


func get_stat(stat: StringName) -> int:
	return get(stat)


func set_stat(stat: StringName, value: int) -> void:
	set(stat, clampi(value, 0, STAT_MAX))


func status_name() -> String:
	return Status.keys()[status].capitalize()


func is_available() -> bool:
	return status == Status.READY


func xp_to_next_level() -> int:
	return 100 * level


## Adds XP and returns the number of levels gained.
func add_xp(amount: int) -> int:
	xp += amount
	var gained := 0
	while xp >= xp_to_next_level():
		xp -= xp_to_next_level()
		level += 1
		gained += 1
	return gained


## Paid after every mission while alive (injured operators still get paid).
## Experienced, skilled operators cost more.
func salary() -> int:
	return 80 + 15 * (level - 1) + rating()


## Average of all stats; used for recruit cost and quick comparisons.
func rating() -> int:
	var total := 0
	for stat in STATS:
		total += get_stat(stat)
	return total / STATS.size()


## Seconds between first seeing a threat and being able to act on it.
func reaction_time() -> float:
	return lerpf(0.7, 0.15, reflexes / 100.0)


## Seconds between AI decisions.
func think_interval() -> float:
	return lerpf(0.4, 0.1, tactics / 100.0)
