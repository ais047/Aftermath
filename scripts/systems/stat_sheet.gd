class_name StatSheet
## How an operator's stats are shown: bars with a word for how good they are,
## and what they add up to on the job. Used by the base screens (BBCode) and
## the squad bar's tooltip (plain text).

const BAR_CELLS := 10
## What each stat does, for tooltips.
const ABOUT := {
	&"aim": "Hit chance with any weapon, how steady the gun sits, and how hard it kicks and how fast it comes back on.",
	&"reflexes": "How fast they act on a threat, turn to face it, and get the pistol out.",
	&"mobility": "Top speed on their feet.",
	&"strength": "Carrying kit without slowing down, kicking doors in, holding a suspect down.",
	&"cardio": "How long they keep up the pace chasing a runner.",
	&"composure": "Accuracy under fire, steady reloads, and a voice suspects obey.",
	&"tactics": "How fast they think, and how thoroughly they search a room.",
	&"grappling": "Landing a tackle, making it stick, getting the cuffs on fast, and tying up an armed man at arm's reach so a teammate can shoot.",
}
## [at least, word, colour]
const GRADES := [
	[80, "Elite", "7fd6ff"],
	[60, "Strong", "8fdc8f"],
	[40, "Solid", "d9d9a0"],
	[20, "Green", "e0a868"],
	[0, "Weak", "e07a6a"],
]


static func grade(value: int) -> Array:
	for entry: Array in GRADES:
		if value >= int(entry[0]):
			return entry
	return GRADES.back()


## The stat block: one row per stat.
static func bbcode(op: OperatorData) -> String:
	var text := "[table=4]"
	for stat in OperatorData.STATS:
		var value := op.get_stat(stat)
		var word := grade(value)
		var filled := clampi(roundi(value / float(OperatorData.STAT_MAX) * BAR_CELLS), 0, BAR_CELLS)
		text += "[cell][hint=%s]%s   [/hint][/cell]" % [ABOUT[stat], String(stat).capitalize()]
		text += "[cell][color=#%s]%s[/color][color=#3a4046]%s[/color]  [/cell]" % [
			word[2], "█".repeat(filled), "█".repeat(BAR_CELLS - filled)]
		text += "[cell][right]%d[/right]  [/cell][cell][color=#%s]  %s[/color][/cell]" % [value, word[2], word[1]]
	return text + "[/table]"


## What the stats add up to on the job.
## Rank in each job they've done, e.g. "Point man 3, Medic 1": what doing it has taught them.
const RANK_NAMES: Array[String] = ["new", "green", "capable", "practised", "veteran", "expert"]
const POSITION_EFFECTS := {
	OperatorData.Position.POINT: "On point: reacts quicker to what's through the door.",
	OperatorData.Position.BREACHER: "At the door: quicker picks, kicks and pries, and more kicks that work.",
	OperatorData.Position.MEDIC: "Carries a trauma kit: gets the downed back up and patches the hurt, quicker and better.",
	OperatorData.Position.MARKSMAN: "Brings up the rear and hits far more often past 12 m.",
	OperatorData.Position.RIFLEMAN: "No job of his own: goes where the file puts him.",
}


static func positions(op: OperatorData) -> String:
	var parts := PackedStringArray()
	for job: OperatorData.Position in OperatorData.POSITION_NAMES:
		if job == OperatorData.Position.RIFLEMAN:
			continue
		var xp: int = op.position_xp.get(job, 0)
		if xp > 0 or job == op.position:
			parts.append("[hint=%s]%s: %s (%d XP)[/hint]" % [POSITION_EFFECTS[job], OperatorData.POSITION_NAMES[job], RANK_NAMES[op.rank(job)], xp])
	return "  ·  ".join(parts) if not parts.is_empty() else "no experience in any job yet"


static func summary(op: OperatorData) -> PackedStringArray:
	return PackedStringArray([
		"Best at: %s    Needs work: %s" % _extremes(op),
		"Arrests alone: %s" % op.solo_arrest_label(),
		"Reacts in %.2f s    Forces a locked door without tools: %d%% a try" % [
			op.reaction_time(), roundi(op.kick_chance() * 100.0)],
	])


static func plain(op: OperatorData) -> String:
	var lines := PackedStringArray(["%s    Level %d" % [op.callsign, op.level]])
	for stat in OperatorData.STATS:
		lines.append("%s  %d  (%s)" % [String(stat).capitalize(), op.get_stat(stat), grade(op.get_stat(stat))[1]])
	lines.append("Arrests alone: %s" % op.solo_arrest_label())
	return "\n".join(lines)


static func _extremes(op: OperatorData) -> Array:
	var best := OperatorData.STATS[0]
	var worst := OperatorData.STATS[0]
	for stat in OperatorData.STATS:
		if op.get_stat(stat) > op.get_stat(best):
			best = stat
		if op.get_stat(stat) < op.get_stat(worst):
			worst = stat
	return [String(best).capitalize(), String(worst).capitalize()]
