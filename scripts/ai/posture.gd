class_name Posture
## Mission tempo: how the AI moves and clears, given what's at stake. The
## player still decides where units go; posture decides how.
##
## - DELIBERATE: methodical. Slow down near unchecked space, stack on doors,
##   wait for the team, take a beat before entry. Quiet until something goes
##   loud (CqbCoordinator.is_quiet). Warrants, fugitives.
## - DYNAMIC: fast and aggressive. Brief stack, quick entry. Raids, rescues.
## - ACTIVE_THREAT: lives are being lost right now. No stacking, no
##   room-by-room clearing: sprint to the threat, accept the risk, and move
##   to the sound of gunfire when not ordered elsewhere. A rush order
##   (Approach.RUSH) puts one unit in this tempo until it gets there.

enum Kind { DELIBERATE, DYNAMIC, ACTIVE_THREAT }

## How the player wants a door or an order done. AUTO leaves it to the
## mission's tempo and the situation. The others set the tempo for that order:
## QUIET moves like Deliberate, BREACH like Dynamic, RUSH like Active threat.
## QUIET_RUSH runs too, but opens doors by the handle or the lock.
enum Approach { AUTO, QUIET, BREACH, RUSH, QUIET_RUSH }

const APPROACH_KIND := {
	Approach.QUIET: Kind.DELIBERATE,
	Approach.BREACH: Kind.DYNAMIC,
	Approach.RUSH: Kind.ACTIVE_THREAT,
	Approach.QUIET_RUSH: Kind.ACTIVE_THREAT,
}

const SETTINGS := {
	Kind.DELIBERATE: {
		name = "Deliberate",
		summary = "Slow and methodical: stack on every door, clear room by room.",
		## Speed multipliers: near unchecked space, and in the open.
		cautious_speed = 0.45,
		open_speed = 0.7,
		## Stack on doorways into uncleared rooms and enter as a team.
		stack = true,
		## Wait this long for the rest of the stack before going anyway.
		stack_wait = 9.0,
		## Pause once everyone's stacked (listen, slice the doorway).
		stack_pause = 1.0,
		## Seconds between each operator going through the door.
		entry_interval = 0.75,
		entry_speed = 0.75,
		## Idle operators move to the sound of gunfire.
		move_to_contact = false,
		## Throw a flashbang in before entering, if someone carries one.
		flash = true,
	},
	Kind.DYNAMIC: {
		name = "Dynamic",
		summary = "Fast and aggressive: brief stack, quick entry, keep momentum.",
		cautious_speed = 0.6,
		open_speed = 0.8,
		stack = true,
		stack_wait = 3.5,
		stack_pause = 0.2,
		entry_interval = 0.45,
		entry_speed = 0.95,
		move_to_contact = false,
		flash = true,
	},
	Kind.ACTIVE_THREAT: {
		name = "Active threat",
		summary = "Lives at stake: no stacking, sprint to the threat, follow the gunfire.",
		## Unit.rush_pace() sets the real pace; this is for a room sweep.
		cautious_speed = 1.15,
		open_speed = 1.15,
		stack = false,
		stack_wait = 0.0,
		stack_pause = 0.0,
		entry_interval = 0.0,
		entry_speed = 1.15,
		move_to_contact = true,
		flash = false,
	},
}


static func is_rush(approach: Approach) -> bool:
	return approach == Approach.RUSH or approach == Approach.QUIET_RUSH


static func is_quiet(approach: Approach) -> bool:
	return approach == Approach.QUIET or approach == Approach.QUIET_RUSH


static func settings(kind: Kind) -> Dictionary:
	return SETTINGS[kind]


static func display_name(kind: Kind) -> String:
	return SETTINGS[kind].name
