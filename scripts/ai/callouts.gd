class_name Callouts
extends RefCounted
## What operators tell each other while they work: what they're doing, and what
## they found. Shown as speech bubbles (Unit.shout). Say things through
## Unit.call_out.
##
## - Only to someone who can hear it: a man on his own keeps his mouth shut.
## - One of them says it. The same call isn't repeated within its `gap` (s).
## - On a quiet approach it's a whisper: the `quiet` wording. An empty one means
##   it isn't said at all.
## - Procedure (CHATTER) never cuts off anything more important.

enum Call {
	STACKED, CHECKING, LOCKED, UNLOCKED, NO_PICKS, OPENING, KICKING, PICKING, PRYING, SHOTGUN, CHARGE,
	FLASH, BACK_OFF, CORNER, COVERING, WATCHING_DOOR, HOLDING_DOOR, ROOM_CLEAR,
	CONTACT, ENEMY_DOWN, MAN_DOWN, RELOADING, PISTOL, CUFFED,
}

## %s is the detail: a room, a direction or a name.
const LINES := {
	Call.STACKED: {loud = ["Stacked. Ready.", "Set."], quiet = ["Set."], gap = 3.0},
	Call.CHECKING: {loud = ["Checking the door."], quiet = ["Checking the door..."], gap = 2.0},
	Call.LOCKED: {loud = ["Locked!"], quiet = ["It's locked."], gap = 1.0},
	Call.UNLOCKED: {loud = ["Unlocked!"], quiet = ["It's unlocked."], gap = 1.0},
	Call.NO_PICKS: {loud = ["No picks!"], quiet = ["No picks. Going loud."], gap = 1.0},
	Call.OPENING: {loud = ["Opening it."], quiet = ["Opening it."], gap = 1.0},
	Call.KICKING: {loud = ["Kicking it!"], quiet = ["Have to kick it."], gap = 1.0},
	Call.PICKING: {loud = ["Picking it."], quiet = ["Picking it. Cover me."], gap = 1.0},
	Call.PRYING: {loud = ["Prying it!"], quiet = ["Have to pry it."], gap = 1.0},
	Call.SHOTGUN: {loud = ["Shotgun up, stand clear!"], quiet = ["Have to shoot the lock."], gap = 1.0},
	Call.CHARGE: {loud = ["Charge going on, stand back!"], quiet = ["Setting a charge. Stand back."], gap = 1.0},
	Call.FLASH: {loud = ["Flash out!"], quiet = ["Flash out!"], gap = 1.0, priority = SpeechLayer.Priority.COMMAND},
	Call.BACK_OFF: {loud = ["Back off! Back off!"], quiet = ["Back off! Back off!"], gap = 2.0, priority = SpeechLayer.Priority.DANGER},
	Call.CORNER: {loud = ["Checking the corner.", "Corner, moving."], quiet = ["Checking the corner."], gap = 8.0},
	Call.COVERING: {loud = ["Covering you.", "Go, I've got you."], quiet = ["Covering you."], gap = 8.0},
	Call.WATCHING_DOOR: {loud = ["I've got this door."], quiet = ["I've got this door."], gap = 8.0},
	Call.HOLDING_DOOR: {loud = ["Holding this door. Go."], quiet = ["Holding this door."], gap = 6.0},
	Call.ROOM_CLEAR: {loud = ["%s clear!"], quiet = ["%s clear."], gap = 0.5},
	Call.CONTACT: {loud = ["Contact %s!"], quiet = ["Contact %s!"], gap = 4.0, priority = SpeechLayer.Priority.COMMAND},
	Call.ENEMY_DOWN: {loud = ["He's down!", "Got him!"], quiet = ["He's down."], gap = 1.5, priority = SpeechLayer.Priority.COMMAND},
	Call.MAN_DOWN: {loud = ["%s is down!"], quiet = ["%s is down!"], gap = 0.5, priority = SpeechLayer.Priority.DANGER},
	Call.RELOADING: {loud = ["Reloading!"], quiet = ["Reloading!"], gap = 1.5, priority = SpeechLayer.Priority.COMMAND},
	Call.PISTOL: {loud = ["Switching to pistol!"], quiet = ["Switching to pistol!"], gap = 1.5, priority = SpeechLayer.Priority.COMMAND},
	Call.CUFFED: {loud = ["He's cuffed."], quiet = ["He's cuffed."], gap = 1.0},
}
## What someone says about to work on a door that way.
const METHODS := {
	Breach.Method.OPEN: Call.OPENING,
	Breach.Method.KICK: Call.KICKING,
	Breach.Method.PICK: Call.PICKING,
	Breach.Method.PRY: Call.PRYING,
	Breach.Method.SHOTGUN: Call.SHOTGUN,
	Breach.Method.CHARGE: Call.CHARGE,
}
## How far a teammate can be and still be worth telling (m).
const EARSHOT := 15.0
const SECONDS := 2.2

## Call -> when it was last said, and how often (to vary the wording without
## touching the game's dice).
var _said := {}
var _times := {}


func _init() -> void:
	Events.unit_killed.connect(_on_unit_killed)


## Has `unit` say these in one breath, leaving out what was only just said.
func say(unit: Unit, calls: Array, detail: String, quiet: bool) -> void:
	if unit.team != Unit.Team.OPERATORS or unit.is_dead or unit.is_down() or not _is_heard(unit):
		return
	var parts: PackedStringArray = []
	var priority := SpeechLayer.Priority.CHATTER
	for call: Call in calls:
		var line: Dictionary = LINES[call]
		if unit.time - float(_said.get(call, -INF)) < float(line.gap):
			continue
		var wordings: Array = line.quiet if quiet else line.loud
		if wordings.is_empty():
			continue
		var text: String = wordings[int(_times.get(call, 0)) % wordings.size()]
		_said[call] = unit.time
		_times[call] = int(_times.get(call, 0)) + 1
		parts.append(text % detail if "%s" in text else text)
		priority = maxi(priority, line.get("priority", SpeechLayer.Priority.CHATTER)) as SpeechLayer.Priority
	if not parts.is_empty():
		unit.shout(" ".join(parts), priority, SECONDS)


## Which way `point` is for `unit`, the way you'd call it.
static func direction(unit: Unit, point: Vector3) -> String:
	var angle := rad_to_deg(Flat.of(unit.facing()).signed_angle_to(Flat.of(point - unit.global_position), Vector3.UP))
	if absf(angle) < 40.0:
		return "front"
	if absf(angle) > 130.0:
		return "behind us"
	return "left" if angle > 0.0 else "right"


func _is_heard(unit: Unit) -> bool:
	return unit.teammates().any(func(mate: Unit) -> bool:
		return not mate.is_down() and mate.global_position.distance_to(unit.global_position) < EARSHOT)


func _on_unit_killed(victim: Unit, killer: Unit) -> void:
	if victim.team != Unit.Team.OPERATORS:
		if killer and killer.team == Unit.Team.OPERATORS:
			killer.call_out([Call.ENEMY_DOWN])
		return
	var nearest: Unit = null
	for mate in victim.teammates():
		if not mate.is_down() and (nearest == null or mate.global_position.distance_squared_to(victim.global_position) \
				< nearest.global_position.distance_squared_to(victim.global_position)):
			nearest = mate
	if nearest:
		nearest.call_out([Call.MAN_DOWN], victim.data.callsign)
