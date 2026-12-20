class_name CqbCoordinator
extends Node
## Squad-level room entry, modelled on how tactical teams clear buildings. This
## decides who enters what and when; RoomEntry is one entry (where each of them
## stands) and RoomClear the search once they're in.
##
## When operators' paths are about to cross a doorway into a room that isn't
## clear, they form an entry:
##   1. STACK: line up along the wall beside the door. The front two watch
##      the door; those behind cover everything else. Deliberate posture waits for
##      the team and pauses; dynamic only briefly.
##   2. BREACH: if the door is closed, the point man tries the handle.
##      Unlocked, it's opened (quiet) or kicked in (loud). Locked, whoever has
##      the tool for it deals with it (see Breach). Then, if someone carries a
##      flashbang and the tempo allows, it goes in first, and the team enters on
##      the bang.
##      Fired on at the door, they go in anyway or back off and try again: the
##      point man's call (_pushes_on).
##   3. ENTER: go through one at a time. Going in loud, the front two look
##      straight in from the doorway, then take the corners either side of it
##      (RoomEntry.corner_point). Going in quietly, number one crosses to the far side,
##      number two hooks to the near side (criss-cross / button-hook), three
##      and four follow each, stopping shorter. These are the points of
##      domination along the entry wall, from where the room is covered.
##   4. CLEAR: nobody stands around looking. Once at their points of
##      domination, each operator goes for the most dangerous dead angle left
##      (AngleWatch.dead_angles: behind furniture, round a corner), squadmates
##      taking different ones, until the room is seen. Tactics decides how
##      thorough (80% of the room at the bottom, every spot at the top) and
##      how quickly they move off their points. Then they carry on.
##      While there's a door to somewhere unchecked, a team with the people and
##      the Tactics for it leaves someone holding that angle. Anyone else to spare
##      holds the dead angle a teammate is moving up to.
##      (The phase is still called HOLD in code.)
## **Quiet or loud.** On a Deliberate mission where nothing has gone loud yet
## (is_quiet), an entry is quiet: locks are picked and no flashbang goes in.
## Any gunfire, breach or known enemy makes it loud, even halfway through.
## The player can pick the door (Unit.order_door): the team stacks on that one
## and goes in there, rather than wherever its path happens to cross. They can
## also pick how (Unit.approach), at any tempo. QUIET ignores noise elsewhere
## and only goes loud if someone is seen or shot at. BREACH is loud from the
## start. A rush (RUSH, QUIET_RUSH) never stacks: they run in, see to doors on
## the way, and give the room a fast look.
##
## A player order to a member pulls it out of the entry. A fire team enters
## together: when one member starts an entry, its teammates join it. If the
## order was to clear this room, everyone stays at their points of
## domination afterwards. Active-threat posture never stacks: lives are at
## stake, so everyone just goes, and doors are handled on the way (Unit).
##
## **Sweeps.** An order to clear a room is finished by a sweep whatever the
## tempo: once the ordered operators are inside (and not in an entry), they
## work the room's unchecked spots exactly like the CLEAR phase, until it's
## seen as thoroughly as their Tactics demand, then hold facing the likeliest
## danger (a doorway to somewhere unchecked, or unchecked space). A hallway
## order clears only the stretch near the clicked point (RoomEntry.AREA_RADIUS), and
## only "enough" of it (60–90% by Tactics).

## One bounded reset per entry. A fresh player order can always cancel it.
const RESET_SECONDS := 1.6
## Time to work round an open doorway from outside, and what's left of it on a
## Dynamic mission. Someone in there stops it, for this long (s) at most: he's
## shot at from the edge of the door, not from the middle of it.
const PIE_SECONDS := 1.3
const PIE_QUICK := 0.5
const PIE_FIGHT := 5.0
const BACKSTEP := 1.5
## Path distance ahead checked for doorway crossings.
const LOOKAHEAD := 7.0
## The first operator this close to the door starts the entry.
const TRIGGER_DISTANCE := 4.5
## Squadmates within this distance heading through the same door join in.
const JOIN_DISTANCE := 10.0
## Seconds the room must stay clear of visible enemies before moving on.
const HOLD_SETTLE := 0.8
## Failsafe: abandon an entry after this long.
const MAX_ENTRY_TIME := 75.0
## In the doorway counts as in the room for starting a sweep.
const SWEEP_MARGIN := 0.5
## Failsafe for sweeps (a big room cleared by one operator takes a while).
const MAX_SWEEP_TIME := 180.0
## The breacher starts working once this close to the door (or after a while).
const BREACH_REACH := 0.7
const BREACH_REACH_TIMEOUT := 5.0
## After this long with no shots or breaching, a Deliberate team is quiet again.
const QUIET_AFTER := 30.0
## Nobody whispers this soon (s) after shots or a breach.
const WHISPER_AFTER := 12.0
## Going in hard, the gap between the front two is this much of the usual.
const VIOLENT_GAP := 0.5
## Taking fire at the door, what speaks against going in (RoomEntry.momentum is what
## speaks for it): each of us under fire, each enemy in sight, anyone hurt badly or down.
const FIRE_PRESSURE := 0.12
const ENEMY_PRESSURE := 0.08
const LOSS_PRESSURE := 0.3
## The point man makes that call again after this long (s) under fire.
const CALL_INTERVAL := 1.2
## Give up waiting for a flashbang after this long.
const FLASH_TIMEOUT := 3.0

var posture := Posture.Kind.DYNAMIC
var operators: Array[Unit] = []
var entries: Array[RoomEntry] = []
var callouts := Callouts.new()

var _time := 0.0
var _last_noise := -1000.0
var _clearance: ClearanceMap
var _doorways: Array[Doorway] = []
var _rooms: Array = []
var _clearing: RoomClear
## Rooms somebody has called clear, until they're reopened.
var _called := {}


func _ready() -> void:
	add_to_group(&"cqb_coordinator")


func setup(p_operators: Array[Unit], p_posture: Posture.Kind, clearance: ClearanceMap) -> void:
	operators = p_operators
	posture = p_posture
	_clearance = clearance
	_rooms = get_tree().get_nodes_in_group(&"rooms")
	_doorways.clear()
	for node in get_tree().get_nodes_in_group(&"doorways"):
		var doorway := node as Doorway
		doorway.resolve_rooms(_rooms)
		_doorways.append(doorway)
	_clearing = RoomClear.new(_clearance, _doorways)
	_clearance.room_reopened.connect(func(room: Room, _enemy: Unit) -> void: _called.erase(room))


func _physics_process(delta: float) -> void:
	_time += delta
	if operators.is_empty():
		return
	_detect_ordered_doors()
	_detect()
	_detect_sweeps()
	for entry in entries.duplicate():
		_update(entry, delta)


# --- Quiet or loud ---------------------------------------------------------------

## Shots or a breach, by anyone (Hearing).
func notice_noise() -> void:
	_last_noise = _time


## Quiet enough to whisper (Unit.call_out).
func can_whisper() -> bool:
	return _time - _last_noise > WHISPER_AFTER


## Nobody in there knows we're here, and the tempo allows keeping it that way.
func is_quiet() -> bool:
	if posture != Posture.Kind.DELIBERATE or _time - _last_noise < QUIET_AFTER:
		return false
	for unit in operators:
		if unit.is_dead:
			continue
		for contact: Perception.Contact in unit.perception.contacts.values():
			if contact.unit.in_play() and contact.unit.custody != Unit.Custody.SURRENDERED:
				return false
	return true


## A quiet entry stays quiet. One the player asked for isn't given away by
## shooting elsewhere, only by someone seeing or shooting at the team.
func _still_quiet(entry: RoomEntry) -> bool:
	if not Posture.is_quiet(entry.approach):
		return is_quiet()
	for unit in entry.members:
		if unit.perception.has_visible_enemy() or unit.is_under_fire():
			return false
	return true


## The player switched between quiet and loud, or methodical and rush: someone
## already on the way, or stacking, does it the new way from here without
## starting over. Told to rush, a team lined up on a door breaks the stack and
## runs in.
func change_approach(unit: Unit, approach: Posture.Approach) -> void:
	unit.approach = approach
	var entry := _entry_of(unit)
	if Posture.is_rush(approach):
		_drop_door(unit)
	if entry == null or entry.approach == approach:
		return
	entry.approach = approach
	entry.quiet = Posture.is_quiet(approach)
	entry.hasty = Posture.is_rush(approach)
	if entry.phase >= RoomEntry.Phase.HOLD:
		entry.thoroughness = _clearing.thoroughness(entry.members, entry.area, entry.hasty)
	if entry.hasty:
		if not entry.sweep and entry.phase < RoomEntry.Phase.ENTER:
			entries.erase(entry)
			for member in entry.members:
				member.approach = approach
				member.cqb_task = {}
				_drop_door(member)
		return
	if entry.phase == RoomEntry.Phase.BREACH and entry.stage in ["check", "breach"]:
		# Choose the way in again.
		entry.stage = ""
		entry.assign_stack_slots()


## No lining up beside the door after all: on to what's past it.
func _drop_door(unit: Unit) -> void:
	var doorway := unit.order_door
	if doorway == null:
		return
	unit.order_door = null
	var near := Room.find_at(_rooms, unit.global_position)
	while unit.orders.size() > 1 and Room.find_at(_rooms, unit.orders[0]) == near \
			and Flat.distance(unit.orders[0], doorway.global_position) < TRIGGER_DISTANCE:
		unit.remove_first_order()


# --- Forming entries -----------------------------------------------------------

## Operators sent in through a door the player picked: once they're on the
## near side and close, the entry starts there.
func _detect_ordered_doors() -> void:
	for unit in operators:
		var doorway := unit.order_door
		if doorway == null or not _is_free(unit) or unit.rushing:
			continue
		var room := unit.order_room
		if room == null:
			unit.order_door = null
			continue
		var side := 1.0 if doorway.room_positive == room else -1.0
		var into := doorway.normal() * side
		if Flat.distance(unit.global_position, doorway.global_position) > TRIGGER_DISTANCE \
				or (unit.global_position - doorway.global_position).dot(into) > 0.0 \
				or Room.find_at(_rooms, unit.global_position) != doorway.room_on_side(-side):
			continue
		# An entry from an order this one replaced: let it wind up first.
		var entry := _find_entry(doorway, room)
		if entry and entry.approach != unit.approach:
			continue
		unit.order_door = null
		# The spot beside the door has done its job; what's left leads inside.
		while unit.orders.size() > 1 and (unit.orders[0] - doorway.global_position).dot(into) < 0.0:
			unit.remove_first_order()
		if _clearance.is_clear(room):
			continue
		if entry and entry.phase <= RoomEntry.Phase.BREACH:
			_join(entry, unit)
		elif entry == null:
			# Sent to this door: they're in it, even alone, and whatever their
			# path crosses.
			_join(_begin(doorway, room, into, unit), unit)


func _detect() -> void:
	for unit in operators:
		# unit.posture includes the approach it was ordered to use.
		if not _is_free(unit) or not Posture.settings(unit.posture).stack:
			continue
		var crossing := _next_crossing(unit, LOOKAHEAD)
		if crossing.is_empty():
			continue
		var doorway: Doorway = crossing[0]
		var room: Room = crossing[1]
		var entry := _find_entry(doorway, room)
		var distance := Flat.distance(unit.global_position, doorway.global_position)
		if entry:
			if entry.phase <= RoomEntry.Phase.BREACH and distance < JOIN_DISTANCE:
				_join(entry, unit)
		elif distance < TRIGGER_DISTANCE and not _someone_inside(room, unit):
			_begin(doorway, room, crossing[2], unit)


## One of ours is already in there: go in behind them, don't stack up on an
## open door.
func _someone_inside(room: Room, unit: Unit) -> bool:
	for other in operators:
		if other != unit and not other.is_dead and room.contains_point(other.global_position):
			return true
	return false


## Starts an entry with everyone else who belongs in it. The starter joins on
## the next frame (_detect). With nobody else near, the empty entry is
## dropped and they carry on: someone on their own doesn't stop to stack.
func _begin(doorway: Doorway, room: Room, into: Vector3, unit: Unit) -> RoomEntry:
	var entry := _start_entry(doorway, room, into, unit)
	# A fire team goes in together, whatever their own paths are.
	if unit.fire_team:
		for mate in unit.fire_team.alive_members():
			if mate != unit and mate.cqb_task.is_empty() and _entry_of(mate) == null \
					and (mate.following or mate.has_order):
				_join(entry, mate)
	for other in operators:
		if other != unit and _is_free(other) \
				and Flat.distance(other.global_position, doorway.global_position) < JOIN_DISTANCE:
			var theirs := _next_crossing(other, JOIN_DISTANCE + LOOKAHEAD)
			if not theirs.is_empty() and theirs[0] == doorway and theirs[1] == room:
				_join(entry, other)
	return entry


## Operators ordered to clear a room who are now inside it start (or join)
## a sweep. A room already seen well enough completes the order at once.
func _detect_sweeps() -> void:
	for unit in operators:
		if unit.is_dead or unit.is_unavailable() or unit.order_room == null or not unit.cqb_task.is_empty() or _entry_of(unit):
			continue
		# Still on the way to a door the player picked: brushing past the
		# outside wall isn't being inside.
		if unit.order_door or unit.following and unit.fire_team and unit.fire_team.leader().order_door:
			continue
		var room := unit.order_room
		var area := unit.order_area
		if area != Vector3.INF:
			# Seen from outside through an open door isn't cleared: go in first.
			if Flat.distance(unit.global_position, area) > RoomEntry.AREA_RADIUS or not room.contains_point(unit.global_position):
				continue
		elif not room.near_point(unit.global_position, SWEEP_MARGIN):
			continue
		var entry := _find_sweep(room, area)
		if entry == null:
			var hasty := unit.posture == Posture.Kind.ACTIVE_THREAT
			var thoroughness := _clearing.thoroughness([unit] as Array[Unit], area, hasty)
			if _clearing.progress_of(room, area) >= thoroughness:
				_complete_clear_order(unit, room)
				continue
			entry = RoomEntry.new()
			entry.mission_posture = posture
			entry.sweep = true
			entry.approach = unit.approach
			entry.hasty = hasty
			entry.room = room
			entry.area = area
			entry.phase = RoomEntry.Phase.HOLD
			entry.into = unit.facing()
			entries.append(entry)
		entry.members.append(unit)
		entry.thoroughness = _clearing.thoroughness(entry.members, area, entry.hasty)


func _find_sweep(room: Room, area: Vector3) -> RoomEntry:
	for entry in entries:
		if entry.sweep and entry.room == room and (area == Vector3.INF) == (entry.area == Vector3.INF) \
				and (area == Vector3.INF or Flat.distance(area, entry.area) < RoomEntry.AREA_RADIUS):
			return entry
	return null


func _is_free(unit: Unit) -> bool:
	return not unit.is_dead and not unit.is_unavailable() and unit.has_order and unit.cqb_task.is_empty() and _entry_of(unit) == null


## The first doorway on the unit's path (within lookahead) that leads into a
## room not yet clear: [doorway, room, into], or [] if none.
func _next_crossing(unit: Unit, lookahead: float) -> Array:
	var points: Array[Vector3] = [unit.global_position]
	var path := unit.nav_agent.get_current_navigation_path()
	if not path.is_empty() and unit.nav_agent.target_position.distance_to(unit.order_position) < 0.1:
		for i in range(unit.nav_agent.get_current_navigation_path_index(), path.size()):
			points.append(path[i])
	else:
		points.append(unit.order_position)
	var travelled := 0.0
	for i in points.size() - 1:
		var a := Vector3(points[i].x, 0.0, points[i].z)
		var b := Vector3(points[i + 1].x, 0.0, points[i + 1].z)
		for doorway in _doorways:
			var side := doorway.crossing_side(a, b)
			if side == 0.0:
				continue
			var room := doorway.room_on_side(side)
			if room and not _clearance.is_clear(room):
				return [doorway, room, doorway.normal() * side]
		travelled += a.distance_to(b)
		if travelled > lookahead:
			break
	return []


func _start_entry(doorway: Doorway, room: Room, into: Vector3, first: Unit) -> RoomEntry:
	var entry := RoomEntry.new()
	entry.mission_posture = posture
	entry.doorway = doorway
	entry.room = room
	entry.into = into
	var lateral := (first.global_position - doorway.global_position).dot(doorway.tangent())
	entry.side = 1.0 if lateral >= 0.0 else -1.0
	entry.thoroughness = lerpf(RoomEntry.THOROUGHNESS_MIN, RoomEntry.THOROUGHNESS_MAX, first.data.tactics / 100.0)
	entry.approach = first.approach
	entry.quiet = Posture.is_quiet(entry.approach) or (entry.approach == Posture.Approach.AUTO and is_quiet())
	entries.append(entry)
	return entry


func _join(entry: RoomEntry, unit: Unit) -> void:
	entry.members.append(unit)
	if entry.phase == RoomEntry.Phase.STACK:
		# Nearest to the door goes first, so nobody has to squeeze past.
		var door := entry.doorway.global_position
		entry.members.sort_custom(func(a: Unit, b: Unit) -> bool:
			return Flat.distance(a.global_position, door) < Flat.distance(b.global_position, door))
		entry.assign_stack_slots()
	else:
		# Late to a breach in progress: take the next slot, leave the rest be.
		entry.assign_stack_slot(entry.members.size() - 1)


func _find_entry(doorway: Doorway, room: Room) -> RoomEntry:
	for entry in entries:
		if entry.doorway == doorway and entry.room == room:
			return entry
	return null


func _entry_of(unit: Unit) -> RoomEntry:
	for entry in entries:
		if unit in entry.members:
			return entry
	return null


# --- Running entries -----------------------------------------------------------

func _update(entry: RoomEntry, delta: float) -> void:
	entry.age += delta
	entry.phase_time += delta
	# Drop the dead, and anyone the player has given a new order to (in a
	# sweep, that's anyone no longer ordered to clear this room).
	for unit in entry.members.duplicate():
		var reordered: bool = unit.order_room != entry.room if entry.sweep else unit.cqb_task.is_empty()
		# Someone on the floor, or doing what he thinks best (Mind), is out of it;
		# the sweep takes him back later.
		if unit.is_dead or reordered or unit.is_unavailable():
			entry.members.erase(unit)
			if entry.sweep or unit.is_unavailable():
				unit.cqb_task = {}
	if entry.members.is_empty() or entry.age > (MAX_SWEEP_TIME if entry.sweep else MAX_ENTRY_TIME):
		_finish(entry)
		return
	var settings := Posture.settings(entry.pace())
	if _taking_fire(entry) and not _pushes_on(entry):
		_regroup(entry)
	match entry.phase:
		RoomEntry.Phase.REGROUP:
			if entry.phase_time > RESET_SECONDS:
				entry.assign_stack_slots()
				entry.set_phase(RoomEntry.Phase.BREACH)
		RoomEntry.Phase.SLICE:
			_slice(entry, delta)
		RoomEntry.Phase.STACK:
			# Seen enough from the doorway already: no need to go in.
			if _clearance.is_clear(entry.room):
				_finish(entry)
				return
			# Top off in the stack, and the stack doesn't go until everyone's
			# weapon is up: nobody goes through a door mid-reload.
			var all_stacked := true
			for unit in entry.members:
				if not _is_stacked(unit):
					all_stacked = false
				elif unit.weapon.needs_reload():
					unit.weapon.start_reload()
				if unit.weapon.is_busy():
					all_stacked = false
			if all_stacked:
				entry.settled += delta
			if entry.settled >= settings.stack_pause or entry.phase_time >= settings.stack_wait:
				entry.set_phase(RoomEntry.Phase.BREACH)
				# The last man's word is what they wait for.
				if all_stacked and entry.members.size() > 1:
					entry.members.back().call_out([Callouts.Call.STACKED])
		RoomEntry.Phase.BREACH:
			if _update_breach(entry, delta):
				entry.assign_stack_slots()
				# A door that was open anyway is worked from outside first. One
				# they have just kicked in loses the surprise by waiting.
				if entry.average_tactics() >= Unit.TRAINED / 100.0 and not entry.flash_done \
						and (entry.quiet or not entry.forced):
					entry.set_phase(RoomEntry.Phase.SLICE)
				else:
					entry.set_phase(RoomEntry.Phase.ENTER)
		RoomEntry.Phase.ENTER:
			var gap: float = maxf(settings.entry_interval, 0.01)
			# In hard, number two is right on number one's heels.
			var head_start := 0.0 if entry.quiet else gap * (1.0 - VIOLENT_GAP)
			var due := int((entry.phase_time + head_start) / gap) + 1
			while entry.released < mini(due, entry.members.size()):
				entry.send_in(entry.released)
				entry.released += 1
				# Those left outside move up: the next two have the door now.
				for i in range(entry.released, mini(entry.released + RoomEntry.FRONT, entry.members.size())):
					var task := entry.members[i].cqb_task
					if task.has("guard"):
						task.erase("guard")
						task.label = "Stack"
						task.watch = entry.doorway.global_position
			if entry.released >= entry.members.size():
				entry.thoroughness = lerpf(RoomEntry.THOROUGHNESS_MIN, RoomEntry.THOROUGHNESS_MAX, entry.average_tactics())
				entry.set_phase(RoomEntry.Phase.HOLD)
		RoomEntry.Phase.HOLD:
			var any_contact := false
			for unit in entry.members:
				if unit.perception.has_visible_enemy():
					any_contact = true
			if _clearing.progress_of(entry.room, entry.area) >= entry.thoroughness and not any_contact and not entry.is_crossing():
				entry.settled += delta
			else:
				entry.settled = 0.0
			if entry.settled >= HOLD_SETTLE or (not any_contact and _clearing.is_exhausted(entry)):
				_finish(entry)
			else:
				_clearing.run(entry, delta)


func _taking_fire(entry: RoomEntry) -> bool:
	if entry.sweep or entry.regrouped or entry.phase == RoomEntry.Phase.HOLD or entry.stage == "bang" and not entry.flash_done:
		return false
	for member in entry.members:
		if member.is_under_fire() and Flat.distance(member.global_position, entry.doorway.global_position) < TRIGGER_DISTANCE:
			return true
	return false


## Fire at the door: go in hard anyway, or back off and do it again? Speed and
## violence carry an entry, so once the door is in, the steady go. It's the call
## of the first man still outside.
func _pushes_on(entry: RoomEntry) -> bool:
	if _time - entry.called_at < CALL_INTERVAL:
		return true
	entry.called_at = _time
	var pressure := 0.0
	var enemies := {}
	for member in entry.members:
		pressure += FIRE_PRESSURE if member.is_under_fire() else 0.0
		pressure += LOSS_PRESSURE if member.health < member.max_health * 0.5 else 0.0
		for contact: Perception.Contact in member.perception.contacts.values():
			if contact.visible and contact.unit.is_threat() and not contact.unit.is_down():
				enemies[contact.unit] = true
	for unit in operators:
		if (unit.is_dead or unit.is_down()) and Flat.distance(unit.global_position, entry.doorway.global_position) < TRIGGER_DISTANCE:
			pressure += LOSS_PRESSURE
	pressure += enemies.size() * ENEMY_PRESSURE
	var caller := entry.members[mini(entry.released, entry.members.size() - 1)]
	return (caller.brain.mind as OperatorMind).goes_in(entry.momentum(), pressure)


func _regroup(entry: RoomEntry) -> void:
	entry.regrouped = true
	entry.released = 0
	entry.stage = ""
	entry.flash_done = false
	entry.set_phase(RoomEntry.Phase.REGROUP)
	entry.members[0].call_out([Callouts.Call.BACK_OFF])
	for i in entry.members.size():
		var point := entry.snap(entry.stack_slot(i) - entry.into * BACKSTEP)
		entry.members[i].cqb_task = {kind = "withdraw", label = "Back off", point = point,
				face = entry.into, speed = 1.0}


func _slice(entry: RoomEntry, delta: float) -> void:
	var duration := PIE_SECONDS if entry.pace() == Posture.Kind.DELIBERATE else PIE_SECONDS * PIE_QUICK
	var fighting := entry.members.any(func(unit: Unit) -> bool: return unit.perception.has_visible_enemy())
	if fighting and entry.fought < PIE_FIGHT:
		# Stay on the edge of the door and deal with him from there.
		entry.fought += delta
		entry.phase_time -= delta
		return
	if entry.fought > 0.0 and not entry.flash_done and not entry.quiet and entry.flash_thrower() and _someone_in(entry):
		# He ducked back in: a flashbang first.
		entry.set_phase(RoomEntry.Phase.BREACH)
		return
	var progress := clampf(entry.phase_time / duration, 0, 1)
	var edge := entry.doorway.tangent() * entry.side
	var door := entry.doorway.global_position
	# Shift laterally across the opening while looking through the opposite edge.
	var offset := lerpf(RoomEntry.STACK_START, -0.35, progress)
	var point := entry.snap(door - entry.into * 1.2 + edge * offset)
	entry.members[0].cqb_task = {kind = "slice", label = "Check doorway",
			point = point, face = entry.into - edge * offset, speed = 0.65}
	if progress >= 1.0:
		entry.set_phase(RoomEntry.Phase.ENTER)


## The team knows of an armed enemy in the room.
func _someone_in(entry: RoomEntry) -> bool:
	return entry.members.any(func(unit: Unit) -> bool:
		return unit.perception.contacts.values().any(func(contact: Perception.Contact) -> bool:
			return contact.unit.is_threat() and entry.room.contains_point(contact.last_position)))


## In its slot, or settled close by (a teammate or the frame took the exact spot).
func _is_stacked(unit: Unit) -> bool:
	var distance := Flat.distance(unit.global_position, unit.cqb_task.point)
	return distance < RoomEntry.SLOT_ARRIVED or (distance < 1.5 and unit.get_real_velocity().length() < 0.2)


# --- Clearing the room -----------------------------------------------------------

func _finish(entry: RoomEntry) -> void:
	var cleared := _clearing.progress_of(entry.room, entry.area) >= minf(ClearanceMap.ROOM_CLEAR, entry.thoroughness)
	if cleared:
		_call_clear(entry)
	for unit in entry.members:
		unit.cqb_task = {}
		_clearance.angles.assign(unit, Vector3.INF)
		# Ordered to clear this room: done (a sweep is done even if some spot
		# couldn't be reached). Hold here, facing the likeliest danger.
		if (cleared or entry.sweep) and unit.order_room == entry.room:
			_complete_clear_order(unit, entry.room)
	entries.erase(entry)


## The point man, or whoever is left, says the room is done: once for a room, each
## time for a stretch of hallway.
func _call_clear(entry: RoomEntry) -> void:
	if entry.members.is_empty() or _called.has(entry.room):
		return
	# Not with somebody loose in there.
	for unit in entry.members:
		for contact: Perception.Contact in unit.perception.contacts.values():
			if contact.unit.in_play() and contact.unit.custody != Unit.Custody.SURRENDERED \
					and entry.room.contains_point(contact.last_position):
				return
	if entry.area == Vector3.INF:
		_called[entry.room] = true
	entry.members[0].call_out([Callouts.Call.ROOM_CLEAR], entry.room.display_name if entry.room.display_name else "Room")


func _complete_clear_order(unit: Unit, room: Room) -> void:
	unit.clear_orders()
	unit.following = false
	unit.order_room = null
	unit.order_area = Vector3.INF
	if unit.fire_team:
		unit.fire_team.moving = false
	var danger := _clearing.danger_point(unit, room)
	if danger != Vector3.INF:
		unit.face_direction(danger - unit.global_position)


# --- Breach ---------------------------------------------------------------------

## Gets the door open and the flashbang in. Returns true when it's time to go.
func _update_breach(entry: RoomEntry, delta: float) -> bool:
	var door := entry.doorway.door_node
	if entry.quiet and not _still_quiet(entry):
		# They know we're here: no more picking the lock.
		entry.quiet = false
		if entry.stage == "breach" and entry.method == Breach.Method.PICK:
			_choose_breach(entry)
	if door and not door.is_open:
		if entry.stage == "":
			# Nobody knows if it's locked until the point man tries the handle,
			# however they mean to go in.
			entry.stage = "check"
			entry.breacher = entry.members[0]
			entry.work_left = Breach.CHECK_TIME
			_send_to_breach(entry, "Check door")
			entry.breacher.call_out([Callouts.Call.CHECKING])
		if entry.breacher == null or entry.breacher.is_dead or entry.breacher not in entry.members:
			entry.breacher = entry.members[0]
			_send_to_breach(entry, Breach.LABELS[entry.method])
		if not _at_breach_point(entry):
			return false
		entry.work_left -= delta
		if entry.work_left > 0.0:
			return false
		if entry.stage == "check":
			entry.stage = "breach"
			entry.forced = true
			door.tried = true
			if door.locked:
				_choose_breach(entry)
			else:
				entry.method = Breach.Method.OPEN if entry.quiet else Breach.Method.KICK
				entry.work_left = Breach.WORK_TIME[entry.method]
				entry.breacher.call_out([Callouts.Call.UNLOCKED, Callouts.METHODS[entry.method]])
				entry.assign_stack_slots()
				_send_to_breach(entry, Breach.LABELS[entry.method])
			return false
		if not Breach.perform(entry.breacher, door, entry.method):
			entry.work_left = Breach.WORK_TIME[entry.method]
			return false
	# The door is open (or there never was one): flashbang, then go.
	if entry.flash_done or entry.quiet or not Posture.settings(entry.pace()).flash:
		return true
	if entry.stage != "bang":
		var thrower := entry.flash_thrower()
		if thrower == null:
			return true
		entry.stage = "bang"
		entry.phase_time = 0.0
		var item := Breach.take_utility(thrower, UtilityData.Kind.FLASHBANG)
		var target := entry.flash_target()
		thrower.face_direction(entry.doorway.global_position - thrower.global_position)
		thrower.call_out([Callouts.Call.FLASH])
		var bang := Flashbang.throw(thrower, entry.doorway.global_position, target, item)
		bang.exploded.connect(func() -> void: entry.flash_done = true)
		return false
	return entry.phase_time > FLASH_TIMEOUT


## Picks who gets a locked door open, and how.
func _choose_breach(entry: RoomEntry) -> void:
	var choice := Breach.force(entry.members, entry.quiet, entry.pace())
	var found: Array = [Callouts.Call.LOCKED]
	if entry.quiet and choice[1] != Breach.Method.PICK:
		# Locked, and nobody brought a lockpick: there's no quiet way in.
		entry.quiet = false
		found.append(Callouts.Call.NO_PICKS)
	# Whoever tried the handle says what he found; whoever has the tool, what's next.
	var finder := entry.breacher if entry.breacher in entry.members else entry.members[0]
	var next: Callouts.Call = Callouts.METHODS[choice[1]]
	if finder == choice[0]:
		found.append(next)
	finder.call_out(found)
	if finder != choice[0]:
		(choice[0] as Unit).call_out([next])
	entry.breacher = choice[0]
	entry.method = choice[1]
	entry.work_left = Breach.work_time(entry.breacher, entry.method)
	entry.assign_stack_slots()
	_send_to_breach(entry, Breach.LABELS[entry.method])


func _send_to_breach(entry: RoomEntry, label: String) -> void:
	entry.breacher.cqb_task = {
		kind = "breach",
		label = label,
		point = entry.breach_point(),
		watch = entry.doorway.global_position,
		face = entry.into,
		speed = Posture.settings(entry.pace()).cautious_speed,
	}
	entry.phase_time = 0.0


func _at_breach_point(entry: RoomEntry) -> bool:
	return Flat.distance(entry.breacher.global_position, entry.breach_point()) < BREACH_REACH \
		or entry.phase_time > BREACH_REACH_TIMEOUT


## Whether a team is already working this door (so nobody breaches it alone).
func is_handling(doorway: Doorway) -> bool:
	for entry in entries:
		if entry.doorway == doorway:
			return true
	return false


## This unit is part of an entry, or its team is still clearing the room this
## suspect is in (not counting one that has dragged on for `limit` s).
func is_clearing(unit: Unit, suspect: Unit, limit: float) -> bool:
	for entry in entries:
		if entry.age < limit and (unit in entry.members or entry.room.contains_point(suspect.global_position)):
			return true
	return false


## For the HUD/debug: a short description of each live entry.
func describe() -> PackedStringArray:
	var lines := PackedStringArray()
	for entry in entries:
		lines.append("%s: %s (%d)" % [entry.room.display_name, "SWEEP" if entry.sweep else RoomEntry.Phase.keys()[entry.phase], entry.members.size()])
	return lines
