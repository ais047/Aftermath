class_name AiCommander
extends Node
## Plays the mission for the player: gives the fire teams the same orders a
## player would (FireTeam.order, as SquadCommand does for a right-click), and
## the units do the rest as usual. Whenever a team is idle it gets its next job:
##
## 1. A hostile someone has seen or heard since the team's last order: go
##    there (clearing the room he's in).
## 2. Otherwise the nearest room (or hallway) nobody has cleared and no other
##    team is on.
## 3. Everything cleared and someone's still out there: the squad is told where
##    they are (as the old autoplay hunt did) and goes after them.
##
## The squad works in pairs (SquadCoordinator.pair_up), so several rooms go at
## once and nobody moves alone. A man left on his own (his partner down, or left
## behind wounded) links up with the nearest other loner, or falls in with the
## nearest team: hasty pairs, made on the fly. The player can take over at any time: any order they give puts
## the commander on hold ("You have command"), and Y hands command back (or
## takes it). [ and ] change the game speed for watching.

signal command_changed(ai: bool)

## Seconds between looks at who needs a job.
const THINK := 0.5
## A team must have been idle this long (s) before its next job.
const IDLE_FOR := 0.6
## A hostile seen or heard this recently (s) is worth going after.
const FRESH := 20.0
## Everything cleared: everyone still out there is shared this often (s).
const HUNT_EVERY := 5.0
## A loner would rather pair with another loner than join a team this much (m)
## nearer by path.
const PAIR_FIRST := 8.0
## Searching with every room clear: an unchecked point this close (m) to one
## already gone to doesn't count again.
const SEARCH_TRIED := 3.0
## A room a team has been sent to this many times without it coming up clear
## is left as it is.
const GIVE_UP_AFTER := 2
## Game speeds [ and ] step through.
const SPEEDS: Array[float] = [1.0, 2.0, 3.0]

## Headless runs (tests that give their own orders) get no commander unless a
## test sets this (commander_test). Autoplay always has one.
static var headless_too := false

## True while the AI is in command.
var active := true

var _mission: Node3D
var _coordinator: SquadCoordinator
var _clearance: ClearanceMap
var _rooms: Array = []
var _next_think := 0.0
var _next_hunt := 0.0
var _clock := 0.0
## FireTeam -> {room: Room, at: float (when ordered), idle: float (since when)}
var _jobs := {}
## Times a team came back from each room with it still not clear, and the rooms
## given up on (GIVE_UP_AFTER).
var _tries := {}
var _given_up: Array[Room] = []
var _speed := 0


func setup(mission: Node3D) -> void:
	_mission = mission
	_coordinator = mission.coordinator
	_clearance = mission.clearance
	_rooms = get_tree().get_nodes_in_group(&"rooms")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_coordinator.pair_up(_coordinator.members)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


## The player gave an order: they have command until they hand it back.
func take_over() -> void:
	if active:
		active = false
		command_changed.emit(false)


func set_active(on: bool) -> void:
	active = on
	_jobs.clear()
	command_changed.emit(on)


func status() -> String:
	var speed := "" if _speed == 0 else "   ·   x%d" % roundi(SPEEDS[_speed])
	return ("AI in command (Y to take over)" if active else "You have command (Y: AI)") + speed


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_Y:
			get_viewport().set_input_as_handled()
			set_active(not active)
		KEY_BRACKETRIGHT:
			get_viewport().set_input_as_handled()
			_set_speed(mini(_speed + 1, SPEEDS.size() - 1))
		KEY_BRACKETLEFT:
			get_viewport().set_input_as_handled()
			_set_speed(maxi(_speed - 1, 0))


func _set_speed(index: int) -> void:
	_speed = index
	Engine.time_scale = SPEEDS[index]


func _physics_process(delta: float) -> void:
	# Staging (or any pause): no orders till the squad is out and the teams set.
	if get_tree().paused:
		return
	_clock += delta
	if not active or _mission._finished or _clock < _next_think:
		return
	_next_think = _clock + THINK
	if _rooms_left() == 0 and _known_hostiles().is_empty() and _clock >= _next_hunt:
		_next_hunt = _clock + HUNT_EVERY
		for hostile: Unit in _mission.hostiles:
			if hostile.in_play() and hostile.custody != Unit.Custody.SURRENDERED:
				_coordinator.share_contact(hostile)
	# A man who can't get up again (a hip wound) holds where he is: off his team,
	# so it isn't waiting on him, and his orders dropped.
	for team: FireTeam in _coordinator.teams.duplicate():
		var stuck: Array[Unit] = []
		for member in team.alive_members():
			if member.wounds.hips > 0:
				stuck.append(member)
		if not stuck.is_empty():
			_coordinator.ungroup(stuck)
			for member in stuck:
				member.clear_orders()
	_link_up()
	for team: FireTeam in _coordinator.teams:
		var lead := team.leader()
		if lead == null:
			continue
		var job: Dictionary = _jobs.get(team, {})
		if not _idle(team):
			job.idle = -1.0
			_jobs[team] = job
			continue
		if job.get("idle", -1.0) < 0.0:
			job.idle = _clock
			_jobs[team] = job
		if _clock - job.idle < IDLE_FOR:
			continue
		_next_job(team, job)


## Nobody works alone. A man on his own (no team, or the only one left standing
## in his) who isn't in a fight or already through a door drops what he's on (an
## order his partner was leading, a stack he'd go in on alone) and links up with
## the nearest other man on his own, and
## the two make a hasty pair; with nobody like that nearer (PAIR_FIRST), he falls
## in at the back of the nearest team (in the middle of an entry, they take him
## along on their next move).
func _link_up() -> void:
	var loners: Array[Unit] = []
	for unit: Unit in _mission.operators:
		if unit.is_dead or unit.wounds.hips > 0 or not _free(unit):
			continue
		if unit.fire_team == null or unit.fire_team.alive_members().size() == 1:
			loners.append(unit)
	while not loners.is_empty():
		var unit: Unit = loners.pop_front()
		var map := unit.get_world_3d().navigation_map
		var partner: Unit = null
		var best := INF
		for other: Unit in loners:
			var distance := _path_length(map, unit.global_position, other.global_position) - PAIR_FIRST
			if distance < best:
				best = distance
				partner = other
		var join: FireTeam = null
		for team: FireTeam in _coordinator.teams:
			var mates := team.alive_members()
			if mates.size() < 2 or unit in mates:
				continue
			var distance := _path_length(map, unit.global_position, mates.back().global_position)
			if distance < best:
				best = distance
				partner = null
				join = team
		if partner:
			loners.erase(partner)
			_stand_by(unit)
			_stand_by(partner)
			_forget(unit.fire_team)
			_forget(partner.fire_team)
			_coordinator.make_team([unit, partner] as Array[Unit])
			# The one further back in the squad's order says he's with the other.
			var follower := partner if _coordinator.members.find(partner) > _coordinator.members.find(unit) else unit
			follower.call_out([Callouts.Call.LINKING_UP])
			ReplayRecorder.note("%s on his own: paired up with %s" % [unit.data.callsign, partner.data.callsign], unit)
		elif join:
			_stand_by(unit)
			_forget(unit.fire_team)
			_coordinator.ungroup([unit] as Array[Unit])
			join.add(unit)
			if join.moving:
				unit.follow_team()
			unit.call_out([Callouts.Call.LINKING_UP])
			ReplayRecorder.note("%s on his own: joined %s" % [unit.data.callsign, join.name], unit)


## Free to link up: no fight, no arrest on hand, and not through a door (only
## stacked on one, or not at one at all).
func _free(unit: Unit) -> bool:
	return (unit.cqb_task.is_empty() or unit.cqb_task.get("kind") == "stack") and not unit.perception.has_visible_enemy() \
			and not unit.is_unavailable() and not ApprehendAction.unfinished(unit)


## A loner drops the order (and the stack) he'd carry out alone.
func _stand_by(unit: Unit) -> void:
	if unit.fire_team:
		unit.fire_team.halt()
	if unit.has_order or not unit.cqb_task.is_empty():
		unit.clear_orders()
		unit.order_room = null
		unit.order_area = Vector3.INF


## A team broken up to make a hasty pair: its job (and the room it was on) goes.
func _forget(team: FireTeam) -> void:
	if team:
		_jobs.erase(team)


## Nobody moving on an order, nobody in a room entry, nobody in a fight, and
## nobody with a man on his knees still to cuff (sent on, he'd leave him there
## and walk back for him later).
func _idle(team: FireTeam) -> bool:
	if team.moving:
		return false
	for member in team.alive_members():
		if member.has_order or not member.cqb_task.is_empty() or member.perception.has_visible_enemy() or member.is_unavailable() \
				or ApprehendAction.unfinished(member):
			return false
	return true


func _next_job(team: FireTeam, job: Dictionary) -> void:
	var lead := team.leader()
	var map := lead.get_world_3d().navigation_map
	var ordered_at: float = job.get("at", -1000.0)
	# Back from a room that still isn't clear (spots nobody can get to): after
	# GIVE_UP_AFTER goes, it's as clear as it'll get.
	var last: Room = job.get("room")
	if last and not _clearance.is_clear(last):
		_tries[last] = int(_tries.get(last, 0)) + 1
		if _tries[last] >= GIVE_UP_AFTER and last not in _given_up:
			_given_up.append(last)
	job.room = null
	# 1. Someone seen or heard since the last order.
	var best: Unit = null
	var best_distance := INF
	for hostile: Unit in _known_hostiles():
		var contact: Perception.Contact = _freshest(hostile)
		if contact == null or contact.last_seen_clock <= ordered_at:
			continue
		var distance := lead.global_position.distance_to(contact.last_position)
		if distance < best_distance:
			best = hostile
			best_distance = distance
	if best:
		var spot := Nav.closest(lead, _freshest(best).last_position)
		var room := Room.find_at(_rooms, spot + Vector3.UP * 0.2)
		_order(team, spot, room if room and not room.hallway else null, job)
		return
	# 2. The nearest room nobody has cleared or is on.
	var taken := []
	for other: FireTeam in _jobs:
		if other != team and _jobs[other].get("room") != null:
			taken.append(_jobs[other].room)
	var target: Room = null
	var target_point := Vector3.INF
	best_distance = INF
	for room: Room in _rooms:
		if _clearance.is_clear(room) or room in taken or room in _given_up:
			continue
		var point := room.floor_point(map)
		if point == Vector3.INF:
			continue
		var distance := _path_length(map, lead.global_position, point)
		if distance < best_distance:
			target = room
			target_point = point
			best_distance = distance
	if target:
		_order(team, target_point, target, job)
		return
	# 3. Every room clear and nobody known: the nearest ground nobody has seen,
	# anywhere (yards, alcoves, places outside the rooms).
	var spot := _nearest_unchecked(map, lead.global_position, job)
	if spot == Vector3.INF:
		# 4. Then where the briefing said they'd be, in turn.
		spot = _next_briefed_spot(map, job)
	if spot != Vector3.INF:
		_order(team, spot, null, job)


## The nearest unchecked ClearanceMap point by path, not one already tried
## this job (job.tried).
func _nearest_unchecked(map: RID, from: Vector3, job: Dictionary) -> Vector3:
	var tried: Array = job.get_or_add("tried", [])
	var best := Vector3.INF
	var best_distance := INF
	for i in _clearance._points.size():
		if _clearance._cleared[i]:
			continue
		var point: Vector3 = _clearance._points[i]
		if tried.any(func(p: Vector3) -> bool: return p.distance_to(point) < SEARCH_TRIED):
			continue
		# Straight-line first: only path the promising ones.
		if from.distance_to(point) >= best_distance:
			continue
		var distance := _path_length(map, from, point)
		if distance < best_distance:
			best = point
			best_distance = distance
	if best != Vector3.INF:
		tried.append(best)
	return best


## The hostile spawn points the mission was briefed with, one after another.
func _next_briefed_spot(map: RID, job: Dictionary) -> Vector3:
	var spawns: Node = _mission.get(&"hostile_spawns")
	if spawns == null or spawns.get_child_count() == 0:
		return Vector3.INF
	var index: int = job.get("briefed", -1) + 1
	job.briefed = index
	var marker := spawns.get_child(index % spawns.get_child_count()) as Node3D
	return NavigationServer3D.map_get_closest_point(map, marker.global_position) if marker else Vector3.INF


func _order(team: FireTeam, point: Vector3, room: Room, job: Dictionary) -> void:
	point.y = 0.0
	var lead := team.leader()
	var facing := Flat.of(point - lead.global_position).normalized()
	team.nearest_first(point)
	var area := point if room and room.hallway else Vector3.INF
	team.order(point, facing, false, room, area, _mission.squad_command.manner)
	ReplayRecorder.note("AI: %s (%s) %s" % [team.name, ", ".join(team.alive_members().map(func(m: Unit) -> String: return m.data.callsign)),
		("to clear " + (room.display_name if room.display_name else room.name)) if room else "to %s" % ("the hallway" if area != Vector3.INF else "a spot")], lead)
	job.room = room
	job.at = _clock
	job.idle = -1.0
	_jobs[team] = job


## Hostiles at large someone in the squad knows the whereabouts of (seen or
## heard in the last FRESH s).
func _known_hostiles() -> Array[Unit]:
	var result: Array[Unit] = []
	for hostile: Unit in _mission.hostiles:
		if not is_instance_valid(hostile) or not hostile.in_play() or hostile.is_down() \
				or hostile.is_captive():
			continue
		if _freshest(hostile) != null:
			result.append(hostile)
	return result


## The most recent contact anyone in the squad has on him, within FRESH s; its
## last_seen_clock is on the commander's clock.
func _freshest(hostile: Unit) -> Perception.Contact:
	var best: Perception.Contact = null
	var best_age := FRESH
	for unit: Unit in _mission.operators:
		if unit.is_dead:
			continue
		var contact: Perception.Contact = unit.perception.contacts.get(hostile)
		if contact == null:
			continue
		var age := unit.time - contact.last_seen
		if age < best_age:
			best_age = age
			best = contact
			contact.last_seen_clock = _clock - age
	return best


func _rooms_left() -> int:
	return _rooms.filter(func(room: Room) -> bool: return not _clearance.is_clear(room) and room not in _given_up).size()


func _path_length(map: RID, from: Vector3, to: Vector3) -> float:
	var path := NavigationServer3D.map_get_path(map, from, to, true)
	if path.is_empty():
		return INF
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i].distance_to(path[i - 1])
	return length
