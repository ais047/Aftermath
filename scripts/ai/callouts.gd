class_name Callouts
extends RefCounted
## What operators tell each other while they work: what they're doing, and what
## they found. Shown as speech bubbles (Unit.shout). Say things through
## Unit.call_out.
##
## - Only to someone who can hear it: a man on his own keeps his mouth shut.
## - How it's said (voice): on a quiet approach over the radio if he and a teammate
##   have one (nobody else hears it), else in a whisper (only those at his elbow
##   do); otherwise said out loud, or shouted in a fight or for something urgent.
##   Hostiles hear shouts and talk through walls (Hearing.sound).
## - One of them says it. The same call isn't repeated within its `gap` (s).
## - On a quiet approach it's a whisper: the `quiet` wording. An empty one means
##   it isn't said at all.
## - Procedure (CHATTER) never cuts off anything more important.

enum Call {
	STACKED, CHECKING, LOCKED, UNLOCKED, NO_PICKS, OPENING, KICKING, PICKING, PRYING, SHOTGUN, CHARGE,
	FLASH, BACK_OFF, CORNER, COVERING, WATCHING_DOOR, HOLDING_DOOR, ROOM_CLEAR,
	CONTACT, ENEMY_DOWN, MAN_DOWN, RELOADING, PISTOL, CUFFED, COMPROMISED, GRAPPLE, PINNED, LINKING_UP, COVER_ME,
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
	Call.GRAPPLE: {loud = ["I've got him! Take the shot!"], quiet = ["I've got him! Take the shot!"], gap = 2.0, priority = SpeechLayer.Priority.DANGER},
	Call.COMPROMISED: {loud = ["They know we're here!"], quiet = ["They know we're here."], gap = 6.0, priority = SpeechLayer.Priority.DANGER},
	Call.PINNED: {loud = ["Heavy fire! Get off the door!"], quiet = ["Heavy fire! Get off the door!"], gap = 3.0, priority = SpeechLayer.Priority.DANGER},
	Call.LINKING_UP: {loud = ["On you!", "With you, moving."], quiet = ["On you."], gap = 4.0},
	Call.COVER_ME: {loud = ["Cover me, reloading.", "Topping off, cover me."], quiet = ["Cover me."], gap = 6.0},
}
## How far hostiles hear each voice (m).
const LOUDNESS := {
	SpeechLayer.Voice.SHOUT: Hearing.VOICE, SpeechLayer.Voice.TALK: Hearing.TALK,
	SpeechLayer.Voice.WHISPER: Hearing.WHISPER, SpeechLayer.Voice.RADIO: 0.0,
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
## Said under the breath (or on the radio) even on a loud entry: trying a door
## gives nothing away (say). Said along with a loud call, they go loud with it.
const HUSHED: Array[Call] = [Call.CHECKING, Call.LOCKED, Call.UNLOCKED, Call.NO_PICKS]
## How far a teammate can be and still be worth telling (m).
const EARSHOT := 15.0
## A whisper reaches this far (m).
const WHISPER_REACH := 4.0
const SECONDS := 2.2

## Call -> when it was last said, and how often (to vary the wording without
## touching the game's dice).
var _said := {}
var _times := {}


func _init() -> void:
	Events.unit_killed.connect(_on_unit_killed)


## Has `unit` say these in one breath, leaving out what was only just said.
func say(unit: Unit, calls: Array, detail: String, quiet: bool) -> void:
	if unit.team != Unit.Team.OPERATORS or unit.is_dead or unit.is_down():
		return
	quiet = quiet or not calls.is_empty() and calls.all(func(call: Call) -> bool: return call in HUSHED)
	var parts: PackedStringArray = []
	var spoken := ""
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
		var rank: SpeechLayer.Priority = line.get("priority", SpeechLayer.Priority.CHATTER)
		if spoken.is_empty() or rank > priority:
			priority = rank
			spoken = parts[-1]
			if call == Call.ROOM_CLEAR:
				spoken = "Clear!"
			elif call == Call.MAN_DOWN:
				spoken = "Man down!"
	if parts.is_empty():
		return
	var voice := voice_of(unit, quiet, priority)
	var hearers := who_hears(unit, voice)
	if hearers.is_empty():
		return
	unit.shout(" ".join(parts), priority, SECONDS, voice)
	GameAudio.callout(unit, spoken, priority, voice, calls.has(Call.COMPROMISED))
	Hearing.sound(unit, LOUDNESS[voice])
	if calls.has(Call.FLASH):
		# Everyone who hears it gets out of the door's line and turns away.
		for mate in hearers:
			mate.brace_for_flash(unit.throw_target, unit.throw_door, unit.throw_due)


## Which way `point` is for `unit`, the way you'd call it.
static func direction(unit: Unit, point: Vector3) -> String:
	var angle := rad_to_deg(Flat.of(unit.facing()).signed_angle_to(Flat.of(point - unit.global_position), Vector3.UP))
	if absf(angle) < 40.0:
		return "front"
	if absf(angle) > 130.0:
		return "behind us"
	return "left" if angle > 0.0 else "right"


## How `unit` says something: over the radio or in a whisper going quietly,
## shouted in a fight or when it matters, otherwise just said.
static func voice_of(unit: Unit, quiet: bool, priority: SpeechLayer.Priority) -> SpeechLayer.Voice:
	if quiet:
		var radio := unit.loadout.has_radio() and unit.teammates().any(func(mate: Unit) -> bool: return mate.loadout.has_radio())
		return SpeechLayer.Voice.RADIO if radio else SpeechLayer.Voice.WHISPER
	if priority >= SpeechLayer.Priority.COMMAND or unit.perception.has_visible_enemy() or unit.is_under_fire():
		return SpeechLayer.Voice.SHOUT
	return SpeechLayer.Voice.TALK


## The teammates who hear it: anyone on the radio, or near enough for the voice.
static func who_hears(unit: Unit, voice: SpeechLayer.Voice) -> Array[Unit]:
	var reach := WHISPER_REACH if voice == SpeechLayer.Voice.WHISPER else EARSHOT
	var radio := unit.loadout.has_radio() and voice != SpeechLayer.Voice.WHISPER
	var heard: Array[Unit] = []
	for mate in unit.teammates():
		if not mate.is_down() and (radio and mate.loadout.has_radio() or mate.global_position.distance_to(unit.global_position) < reach):
			heard.append(mate)
	return heard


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
