class_name Hearing
## Sound the AI can hear. Gunfire carries through walls: every enemy within
## its own hearing range learns roughly where the shooter is (a contact report,
## not sight), and the mission can show an alert. A loud noise doesn't tell a
## hostile it's a raid straight away: he wonders what it was and goes to look
## (Unit.hear_alarm), and works it out in a few seconds, quicker with more
## mentality. Gunfire close by (RAID_CLOSE), being shot at, seeing the squad or
## hearing them announce themselves tells him at once (Unit.notice_raid).
## Quieter sounds (footsteps, a door, a voice: `sound`) only that somebody is
## there, and they go and look.


## Gunfire in the same small room raises stress even away from the tracer.
const CLOSE_SHOT := 8.0
## Gunfire this close (m) leaves no doubt: it's a raid.
const RAID_CLOSE := 8.0
## Through a wall a quiet sound carries this much as far.
const THROUGH_WALLS := 0.5
## How far off (share of the distance) a quiet sound's guessed position can be.
const VAGUE := 0.15
## How far (m) quiet sounds carry: footsteps at a walk and at a run (more on a
## shaky Mobility), a door opened by the handle, a lock picked, a shout,
## talking and a whisper. A radio makes no sound anyone else hears.
const STEPS_WALK := 3.0
const STEPS_RUN := 8.0
const DOOR := 7.0
const LOCK := 4.0
const VOICE := 18.0
## Words carry this share of a shout's range; further off it's just shouting
## (Unit.hear_alarm), so the back of the house wonders what that was.
const WORDS := 0.5
const TALK := 9.0
const WHISPER := 2.5


## `loudness` scales how far it carries: under 1 for a suppressed gun. A suppressed
## shot that no enemy hears doesn't end a quiet approach.
static func gunfire(source: Unit, loudness := 1.0) -> void:
	var heard := loudness >= 1.0
	for node in source.get_tree().get_nodes_in_group(&"units"):
		var listener := node as Unit
		if listener == null or listener == source:
			continue
		if listener.global_position.distance_to(source.global_position) <= CLOSE_SHOT * loudness:
			listener.feel(Nerve.Event.SHOT, source if listener.is_enemy(source) else null)
		if not listener.is_enemy(source):
			continue
		var distance := listener.global_position.distance_to(source.global_position)
		if distance <= listener.perception.hearing_range * loudness:
			listener.perception.report_contact(source, source.global_position)
			if distance <= RAID_CLOSE:
				listener.notice_raid()
			else:
				listener.hear_alarm(true)
			heard = true
	if heard:
		source.get_tree().call_group(&"cqb_coordinator", &"notice_noise")
	Events.gunfire.emit(source)


## A loud noise that isn't gunfire (a breach, a flashbang): enemies within
## `range` learn roughly where it came from and wonder what it was
## (Unit.hear_alarm); with `plain` (the squad announcing itself) those near
## enough to make out the words (WORDS) know.
## Doesn't raise a Shots fired alert.
static func noise(source: Unit, range: float, plain := false) -> void:
	for node in source.get_tree().get_nodes_in_group(&"units"):
		var listener := node as Unit
		if listener == null or listener == source:
			continue
		if listener.global_position.distance_to(source.global_position) <= CLOSE_SHOT:
			listener.feel(Nerve.Event.SHOT, source if listener.is_enemy(source) else null)
		if not listener.is_enemy(source):
			continue
		if listener.global_position.distance_to(source.global_position) <= range:
			listener.perception.report_contact(source, source.global_position)
			if plain and listener.global_position.distance_to(source.global_position) <= range * WORDS:
				listener.notice_raid()
			else:
				listener.hear_alarm()
	source.get_tree().call_group(&"cqb_coordinator", &"notice_noise")


## A hostile yelling a warning: operators within `range` (half that through a wall)
## hear that somebody is there and knows they are, and say so.
static func yell(source: Unit, range: float) -> bool:
	var space := source.get_world_3d().direct_space_state
	var heard: Unit = null
	for node in source.get_tree().get_nodes_in_group(&"units"):
		var listener := node as Unit
		if listener == null or listener.team != Unit.Team.OPERATORS or not listener.is_threat():
			continue
		var distance := listener.global_position.distance_to(source.global_position)
		if distance > range:
			continue
		var ray := PhysicsRayQueryParameters3D.create(source.global_position + Vector3.UP * 1.2, listener.global_position + Vector3.UP * 1.2, Unit.LAYER_WORLD)
		if distance > range * THROUGH_WALLS and not space.intersect_ray(ray).is_empty():
			continue
		var guess := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * distance * VAGUE
		listener.perception.report_contact(source, source.global_position + guess)
		if heard == null or distance < heard.global_position.distance_to(source.global_position):
			heard = listener
	if heard:
		heard.call_out([Callouts.Call.COMPROMISED])
		source.get_tree().call_group(&"cqb_coordinator", &"notice_noise")
	return heard != null


## A quiet sound made by an operator: footsteps, a door, a voice. Hostiles within
## `range` (half that through a wall) hear that somebody is there, roughly where.
## Nobody else is told: it doesn't give the squad away to itself.
static func sound(source: Unit, range: float) -> void:
	if source.team != Unit.Team.OPERATORS or range <= 0.0:
		return
	var space := source.get_world_3d().direct_space_state
	for node in source.get_tree().get_nodes_in_group(&"units"):
		var listener := node as Unit
		if listener == null or listener.team != Unit.Team.HOSTILES or not listener.is_threat() or listener.dormant:
			continue
		var distance := listener.global_position.distance_to(source.global_position)
		if distance > range:
			continue
		var ray := PhysicsRayQueryParameters3D.create(source.global_position + Vector3.UP * 1.2, listener.global_position + Vector3.UP * 1.2, Unit.LAYER_WORLD)
		if distance > range * THROUGH_WALLS and not space.intersect_ray(ray).is_empty():
			continue
		# The further off, the vaguer.
		var guess := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * distance * VAGUE
		listener.perception.report_contact(source, source.global_position + guess)
