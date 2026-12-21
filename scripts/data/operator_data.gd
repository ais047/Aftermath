class_name OperatorData
extends Resource
## A soldier on the roster: who they are, how good they are, what they carry.
## Hostiles use this too, generated per mission.

enum Status { READY, INJURED, KIA }
## The job they're put on (in the hub): who goes first, who works the door, who
## patches people up, who covers from afar. Rifleman is no job in particular.
enum Position { RIFLEMAN, POINT, BREACHER, MEDIC, MARKSMAN }
const POSITION_NAMES := {
	Position.RIFLEMAN: "Rifleman", Position.POINT: "Point man", Position.BREACHER: "Breacher",
	Position.MEDIC: "Medic", Position.MARKSMAN: "Marksman",
}
## Position XP needed for each rank, 0 (new to it) to 5 (it's second nature).
const RANK_XP: Array[int] = [0, 4, 10, 20, 35, 55]

const STATS: Array[StringName] = [&"aim", &"reflexes", &"mobility", &"strength", &"cardio",
	&"composure", &"tactics", &"grappling"]
const STAT_MAX := 100
## Seconds between going through the decision tree (UnitBrain), Tactics 0 to
## 100: a sharp operator re-reads the situation several times as often.
const THINK_SLOW := 0.4
const THINK_FAST := 0.1
## The same for choosing what to cover (Perception, AngleWatch.pick) and looking
## for dead corners (AngleWatch).
const ANGLE_SLOW := 0.2
const ANGLE_FAST := 0.2
const CORNER_SLOW := 0.5
const CORNER_FAST := 0.5
## Missions together for two people to know each other fully (familiarity 1).
const COHESION_MISSIONS := 10
## Drilled for a faster pace (drill()): the lower of Tactics and average
## Strength/Cardio, from DRILLED_FROM (0) to DRILLED_FULL (1).
const DRILLED_FROM := 80.0
const DRILLED_FULL := 88.0

@export var callsign := ""
@export var status := Status.READY

@export_group("Who they are")
## Who in RecruitPool.CHARACTERS they are (empty: a generated recruit or a hostile).
@export var character_id: StringName
## RecruitPool.Rarity.
@export var rarity := 0
@export var full_name := ""
## What they did before, and a line or two about them.
@export var background := ""
@export var bio := ""
## Their figure: "op_a", "op_b", "op_a_f"... (UnitModel), and skin tone
## (UnitModel.SKIN_TONES). Empty / -1: picked from the callsign.
@export var look := ""
@export var skin := -1
## Missions left until an injured operator is ready again.
@export var recovery_missions := 0

@export_group("Stats")
## Hit chance with any weapon.
@export_range(0, 100) var aim := 40
## How quickly they can act on a newly seen threat.
@export_range(0, 100) var reflexes := 40
## Top speed on their feet.
@export_range(0, 100) var mobility := 40
## Carrying weight without slowing, kicking doors, holding a suspect down.
@export_range(0, 100) var strength := 40
## Keeping up the pace in a long chase.
@export_range(0, 100) var cardio := 40
## How much accuracy they keep while under fire.
@export_range(0, 100) var composure := 40
## How often, and later how well, the AI makes decisions.
@export_range(0, 100) var tactics := 40
## Tackling a runner, keeping hold of him, and how fast the cuffs go on.
@export_range(0, 100) var grappling := 40

@export_group("Progress")
@export var level := 1
@export var xp := 0
@export var missions := 0
@export var kills := 0
## The job they're put on, and XP in each job: earned by doing it (see position_skill).
@export var position := Position.RIFLEMAN
@export var position_xp := {}  # Position -> int
## Missions done alongside each teammate: callsign -> count. Cohesion
## (familiarity, Unit.cohesion) comes from it.
@export var worked_with := {}

@export_group("Equipment")
## Default kit. A copy is taken at the start of each run.
@export var loadout: Loadout


## Rank in a position, 0-5, from the XP they have in it.
func rank(of: Position) -> int:
	var have: int = position_xp.get(of, 0)
	var result := 0
	for k in RANK_XP.size():
		if have >= RANK_XP[k]:
			result = k
	return result


## How good they are at a job from doing it, 0-1.
## How well they know `other` from missions together, 0-1.
func familiarity(other: OperatorData) -> float:
	return clampf(float(worked_with.get(other.callsign, 0)) / COHESION_MISSIONS, 0.0, 1.0)


## Missions together, counted for both.
func worked_alongside(other: OperatorData) -> void:
	worked_with[other.callsign] = int(worked_with.get(other.callsign, 0)) + 1


## Fit and sharp enough to clear at a faster pace with people they know, 0-1:
## nobody below DRILLED_FROM in Tactics or fitness gets any of it.
func drill() -> float:
	var level := minf(tactics, (strength + cardio) * 0.5)
	return clampf((level - DRILLED_FROM) / (DRILLED_FULL - DRILLED_FROM), 0.0, 1.0)


func position_skill(of: Position) -> float:
	return rank(of) / float(RANK_XP.size() - 1)


func add_position_xp(of: Position, amount: int) -> void:
	position_xp[of] = int(position_xp.get(of, 0)) + amount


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
	return 80 + 15 * (level - 1) + rating() + RecruitPool.RARITY_SALARY[clampi(rarity, 0, RecruitPool.RARITY_SALARY.size() - 1)]


func rarity_name() -> String:
	return RecruitPool.RARITY_NAMES[clampi(rarity, 0, RecruitPool.RARITY_NAMES.size() - 1)]


## Average of all stats; used for recruit cost and quick comparisons.
func rating() -> int:
	var total := 0
	for stat in STATS:
		total += get_stat(stat)
	return total / STATS.size()


## Seconds between first seeing a threat and being able to act on it.
func reaction_time() -> float:
	return lerpf(0.7, 0.15, reflexes / 100.0)


## Chance that one kick opens a locked door.
func kick_chance() -> float:
	return lerpf(0.1, 0.35, strength / 100.0)


## Skill at putting someone on the floor and keeping them there, 0–1:
## technique first, then muscle.
func takedown() -> float:
	return (grappling * 0.65 + strength * 0.35) / 100.0


## How likely they are to bring in a runner with nobody to help. The words
## match measured results (see docs/ARCHITECTURE.md, Chases).
func solo_arrest_label() -> String:
	var skill := (strength + cardio + grappling) / 3.0
	if skill >= 82.0:
		return "nearly always"
	if skill >= 58.0:
		return "most of the time"
	if skill >= 25.0:
		return "hit or miss"
	return "bring a partner"


## Seconds between AI decisions.
func think_interval() -> float:
	return lerpf(THINK_SLOW, THINK_FAST, tactics / 100.0)
