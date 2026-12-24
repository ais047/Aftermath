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
## Only a team that can (Unit.can_go_quiet: Tactics and level, everyone on it)
## goes quiet at all, whatever the tempo or the player asks; a green team goes
## in loud. A loud entry at an outside door starts with the point man
## announcing them (knock and announce, `_announce`): every hostile in earshot
## knows a raid is on. Once a mission.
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

## Backed off the door (REGROUP): at least this long (s) before going again. At
## most MAX_REGROUPS times an entry. A fresh player order can always cancel it.
const RESET_SECONDS := 1.6
const MAX_REGROUPS := 3
## Backed off under fire: with a flashbang, it goes in once they've had this long
## (s) to get off the door; without, they wait until no round has come near any
## of them or through the doorway for CALM_FOR s. Still pinned after REGROUP_LIMIT s, they give up on
## the door and hold where they are.
const FLASH_SETTLE := 0.8
const CALM_FOR := 2.0
## A green team at the door (RoomEntry.green, at full green): chance the next
## man hangs back (up to GREEN_HESITATE_TIME s), or crowds in on the last one's
## heels.
const GREEN_HESITATE := 0.45
const GREEN_HESITATE_TIME := 1.6
const GREEN_CROWD := 0.3
## Throwing a flashbang (_flash_aim): how far it can land off where it was
## meant to (m), low to high Tactics of the thrower; the chance (at Tactics 0,
## none from FRAME_FREE up) it hits the frame and drops in the doorway.
const THROW_ERROR_LOW := 2.5
const THROW_ERROR_HIGH := 0.25
const FRAME_CHANCE := 0.45
const FRAME_FREE := 50.0
## Seconds a team with no Tactics stands at the door after their flashbang goes
## off (falls off with the square of what they lack: about 0.2 s at Tactics
## 75, none at 95). Flashbang.STUN is short, so the slow waste it.
const FLASH_LAG := 2.0
## Good throwers put it this far short of a man they know is there (m).
const SHORT_OF := 1.0
## Where the dark-zone throw may go (_dark_zone): this far into the room past
## the doorway at least (m), so the doorway isn't in the bang, and this far
## from it at most.
const DARK_MIN := 1.5
const DARK_MAX := 6.0
## Rationing flashbangs (flash_worth): from Tactics RATION_FROM they start to
## think about it, fully at RATION_FULL. A hostile seen or heard in a room in the
## last KNOWN_FOR s means someone's there; LOUD_ODDS raises the odds for
## LOUD_MEMORY s after the raid made a noise (they'll be waiting).
const RATION_FROM := 30.0
const RATION_FULL := 70.0
const KNOWN_FOR := 20.0
const LOUD_ODDS := 1.5
const LOUD_MEMORY := 60.0
## Rounds through the doorway (Doorway.fire_through) still counted as fire on it.
const CALM_FIRE := 0.5
const REGROUP_LIMIT := 25.0
## Time to work round an open doorway from outside, and what's left of it on a
## Dynamic mission. Someone in there stops it, for this long (s) at most: he's
## shot at from the edge of the door, not from the middle of it.
const PIE_SECONDS := 1.3
const PIE_QUICK := 0.5
const PIE_FIGHT := 5.0
## Professionals don't trade shots from in front of the door for long: once shot at
## there, this long (s) and they go in (or put a flashbang in first).
const PRO_PIE_FIGHT := 1.2
## Trained men stand this far back (m) from an open door to slice the pie;
## the better they are, the further back (WIDE_PIE_BACK), so it takes in more of
## the room.
const PIE_BACK := 1.2
## The widest pie (m back from the door), for the best: the further back,
## the wider the angle and the more of the room seen from cover. Between
## PIE_BACK at Unit.TRAINED and this at 100 Tactics.
const WIDE_PIE_BACK := 2.2
const PIE_END := -0.35
const PRO_PIE_END := -0.95
## Two people in a stack swap places if it saves them this much walking (m²).
const SWAP_GAIN := 0.8
## Two who swapped places in the stack don't swap back for this long (s): they'd
## only cross each other again on the way.
const SWAP_LOCK := 4.0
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
## No flashbang goes in with one of ours this close (m) to where it lands.
const FLASH_CLEAR := 3.0
## A professional team's second man is through the door this soon (s) after the first.
const PRO_GAP := 0.4
## How many times the tempo's stack wait a trained team will give a teammate
## still on his way, rather than send one man in alone (_enough_stacked).
const STRAGGLER_WAIT := 3.0

var posture := Posture.Kind.DYNAMIC
var operators: Array[Unit] = []
## Everyone the squad is up against (Mission.hostiles), on stage or not yet:
## the squad knows how many there are (the status bar), not where.
var hostiles: Array[Unit] = []
var entries: Array[RoomEntry] = []
var callouts := Callouts.new()

var _time := 0.0
var _last_noise := -1000.0
## The squad has announced itself at the door (once a mission).
var announced := false
## Doorways with a room on one side only (the way in from outside), by doorway.
var _outside := {}
var _clearance: ClearanceMap
var _doorways: Array[Doorway] = []
var _rooms: Array = []
var _clearing: RoomClear
## Rooms somebody has called clear, until they're reopened.
var _called := {}


## The one in `node`'s scene, or null (no mission running).
static func of(node: Node) -> CqbCoordinator:
	return node.get_tree().get_first_node_in_group(&"cqb_coordinator") as CqbCoordinator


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
		# A drilled team that knows each other gets through every step of it
		# faster (Unit.cohesion_pace), not just the walking.
		_update(entry, delta * _entry_pace(entry))
	var handled: Array[Doorway] = []
	for entry in entries:
		if entry.doorway and entry.phase < RoomEntry.Phase.HOLD:
			handled.append(entry.doorway)
	_clearance.angles.share_doors(operators, _doorways, handled, delta)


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
	if not can_go_quiet(operators):
		return false
	for unit in operators:
		if unit.is_dead:
			continue
		for contact: Perception.Contact in unit.perception.contacts.values():
			if contact.unit.in_play() and contact.unit.custody != Unit.Custody.SURRENDERED:
				return false
	return true


## Everyone still on their feet is trained and seasoned enough to go in quiet.
static func can_go_quiet(units: Array[Unit]) -> bool:
	return units.all(func(unit: Unit) -> bool: return unit.is_dead or unit.can_go_quiet())


## A quiet entry stays quiet. One the player asked for isn't given away by
## shooting elsewhere, only by someone seeing or shooting at the team.
func _still_quiet(entry: RoomEntry) -> bool:
	if not can_go_quiet(entry.members):
		return false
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
	entry.quiet = Posture.is_quiet(approach) and can_go_quiet(entry.members)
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
	entry.quiet = first.can_go_quiet() and (Posture.is_quiet(entry.approach) or (entry.approach == Posture.Approach.AUTO and is_quiet()))
	entries.append(entry)
	return entry


func _join(entry: RoomEntry, unit: Unit) -> void:
	entry.members.append(unit)
	if entry.phase == RoomEntry.Phase.STACK:
		# Nearest to the door goes first, so nobody has to squeeze past.
		var door := entry.doorway.global_position
		entry.members.sort_custom(func(a: Unit, b: Unit) -> bool:
			return Flat.distance(a.global_position, door) < Flat.distance(b.global_position, door))
		entry.split = entry.can_split(_clearance, _doorways)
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
	if _taking_fire(entry):
		# Pinned down at the door with nobody through it yet: nobody stands in
		# that, and whoever was on his way in comes back. Otherwise it's the
		# push-on call.
		if not _anyone_through(entry) and (_door_under_fire(entry) or entry.members.any(_pinned_at_door.bind(entry))):
			_regroup(entry, true)
		elif not _pushes_on(entry):
			_regroup(entry)
	match entry.phase:
		RoomEntry.Phase.REGROUP:
			if entry.doorway.fire_through() > CALM_FIRE:
				entry.calm_since = entry.phase_time
			var calm := entry.phase_time - entry.calm_since > CALM_FOR \
					and entry.members.all(func(unit: Unit) -> bool: return unit.time - unit.last_shot_at_time > CALM_FOR)
			if entry.phase_time > FLASH_SETTLE and not entry.quiet and Posture.settings(entry.pace()).flash \
					and entry.flash_thrower() != null and not _ours_near(entry.flash_target(), entry.room):
				# Counter it: a flashbang in, and go on the bang.
				entry.stage = ""
				entry.flash_done = false
				entry.set_phase(RoomEntry.Phase.BREACH)
				entry.assign_stack_slots()
			elif calm and entry.phase_time > RESET_SECONDS:
				entry.set_phase(RoomEntry.Phase.BREACH)
				entry.assign_stack_slots()
			elif entry.phase_time > REGROUP_LIMIT:
				# They won't let up: hold here, and it's the player's call.
				_finish(entry)
				return
		RoomEntry.Phase.SLICE:
			_slice(entry, delta)
		RoomEntry.Phase.STACK:
			# Seen enough from the doorway already: no need to go in.
			if _clearance.is_clear(entry.room):
				_finish(entry)
				return
			_untangle(entry)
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
			if entry.settled >= settings.stack_pause or entry.phase_time >= settings.stack_wait and _enough_stacked(entry, settings):
				entry.set_phase(RoomEntry.Phase.BREACH)
				# The last man's word is what they wait for.
				if all_stacked and entry.members.size() > 1:
					entry.members.back().call_out([Callouts.Call.STACKED])
		RoomEntry.Phase.BREACH:
			if _update_breach(entry, delta):
				# A door that was open anyway is worked from outside first, going
				# quietly or deliberately. One they have just kicked in loses the
				# surprise by waiting, and a dynamic entry with no flashbang goes
				# straight in.
				# Pie is the safe way: from the edge, with cover, backing off if it
				# gets heavy. Trained teams also pie a room they know has an armed
				# man in it when there's no flashbang to put in first.
				if entry.average_tactics() >= Unit.TRAINED / 100.0 and not entry.flash_done \
						and (entry.quiet or not entry.forced and entry.pace() == Posture.Kind.DELIBERATE \
							or not entry.hasty and _someone_in(entry) and entry.flash_thrower() == null):
					entry.set_phase(RoomEntry.Phase.SLICE)
				else:
					entry.set_phase(RoomEntry.Phase.ENTER)
				entry.assign_stack_slots()
		RoomEntry.Phase.ENTER:
			# Where the unseen is: the pros judge it at the door, and anyone who
			# has just pied it knows which side he hasn't seen (the J-hook).
			if (entry.is_pro() or entry.sliced) and entry.released == 0:
				var along := entry.doorway.tangent()
				var one := _clearance.unseen_beyond(entry.room, entry.doorway.global_position, along)
				var other := _clearance.unseen_beyond(entry.room, entry.doorway.global_position, -along)
				entry.unknown_side = signf(one - other)
			var gap: float = maxf(settings.entry_interval, 0.01)
			if entry.is_pro():
				gap = minf(gap, PRO_GAP)
			# In hard (or professionals at any pace), number two is right on number one's heels.
			var head_start := gap * (1.0 - VIOLENT_GAP) if not entry.quiet or entry.is_pro() else 0.0
			var due := int((entry.phase_time - entry.fumble + head_start) / gap) + 1
			var green := entry.green()
			while entry.released < mini(due, entry.members.size()):
				entry.send_in(entry.released)
				entry.released += 1
				# Green: "Who's going?": the next man hangs back a moment, or two
				# crowd the door at once.
				if green > 0.0 and entry.released < entry.members.size():
					var roll := randf()
					if roll < GREEN_HESITATE * green:
						entry.fumble += randf_range(0.4, GREEN_HESITATE_TIME) * green
					elif roll < (GREEN_HESITATE + GREEN_CROWD) * green:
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
	if entry.sweep or entry.regroups >= MAX_REGROUPS or entry.phase == RoomEntry.Phase.HOLD or entry.phase == RoomEntry.Phase.REGROUP \
			or entry.stage == "bang" and not entry.flash_done:
		return false
	if _door_under_fire(entry):
		return true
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


## One of them is in the room already: nobody leaves him in there alone.
func _anyone_through(entry: RoomEntry) -> bool:
	return entry.members.any(func(unit: Unit) -> bool:
		return (unit.global_position - entry.doorway.global_position).dot(entry.into) > 0.4)


## Rounds pouring through the doorway (Doorway.HEAVY_FIRE) with one of them
## near it: nobody steps into that.
func _door_under_fire(entry: RoomEntry) -> bool:
	return entry.doorway.fire_through() >= Doorway.HEAVY_FIRE and entry.members.any(func(unit: Unit) -> bool:
		return Flat.distance(unit.global_position, entry.doorway.global_position) < TRIGGER_DISTANCE)


## Pinned down (Unit.is_pinned_down) near this door.
func _pinned_at_door(unit: Unit, entry: RoomEntry) -> bool:
	return unit.is_pinned_down() and Flat.distance(unit.global_position, entry.doorway.global_position) < TRIGGER_DISTANCE


## Off the door: back along the wall, out of what the room can see through it
## (RoomEntry.is_waiting tucks the stack slots), not straight back from it.
func _regroup(entry: RoomEntry, pinned := false) -> void:
	entry.regroups += 1
	entry.released = 0
	entry.stage = ""
	entry.flash_done = false
	entry.set_phase(RoomEntry.Phase.REGROUP)
	entry.members[0].call_out([Callouts.Call.PINNED if pinned else Callouts.Call.BACK_OFF])
	for i in entry.members.size():
		entry.members[i].cqb_task = {kind = "withdraw", label = "Off the door" if pinned else "Back off",
				point = entry.stack_slot(i), face = entry.into, speed = 1.0}


func _slice(entry: RoomEntry, delta: float) -> void:
	var duration := PIE_SECONDS if entry.pace() == Posture.Kind.DELIBERATE else PIE_SECONDS * PIE_QUICK
	var fighting := entry.members.any(func(unit: Unit) -> bool: return unit.perception.has_visible_enemy())
	var limit := PRO_PIE_FIGHT if entry.is_pro() and entry.members[0].is_under_fire() else PIE_FIGHT
	if fighting and entry.fought < limit:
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
	var pro := entry.is_pro()
	entry.sliced = true
	# Wide: the better they are, the further back and further across they work
	# it, seeing more of the room before anyone has to go in.
	var skill := clampf((entry.average_tactics() - Unit.TRAINED / 100.0) / (1.0 - Unit.TRAINED / 100.0), 0.0, 1.0)
	var offset := lerpf(RoomEntry.STACK_START, lerpf(PIE_END, PRO_PIE_END, skill), progress)
	var point := entry.snap(door - entry.into * lerpf(PIE_BACK, WIDE_PIE_BACK, skill) + edge * offset)
	entry.members[0].cqb_task = {kind = "slice", label = "Check doorway",
			point = point, face = entry.into - edge * offset, speed = 0.65}
	if pro and _clearance.is_clear(entry.room):
		# They've seen all of it from out here.
		_finish(entry)
	elif progress >= 1.0:
		entry.set_phase(RoomEntry.Phase.ENTER)


## The team knows of an armed enemy in the room.
func _someone_in(entry: RoomEntry) -> bool:
	return entry.members.any(func(unit: Unit) -> bool:
		return unit.perception.contacts.values().any(func(contact: Perception.Contact) -> bool:
			return contact.unit.is_threat() and entry.room.contains_point(contact.last_position)))


## Whoever gets to the stack first takes the place he can reach: two people whose
## places are the wrong way round swap them, or the first blocks the second.
func _untangle(entry: RoomEntry) -> void:
	for i in entry.members.size():
		for j in range(i + 1, entry.members.size()):
			var a := entry.members[i]
			var b := entry.members[j]
			var slot_a: Vector3 = a.cqb_task.point
			var slot_b: Vector3 = b.cqb_task.point
			# Squared, so that in a line two short walks beat one long one past the other.
			var now := Flat.distance(a.global_position, slot_a) ** 2 + Flat.distance(b.global_position, slot_b) ** 2
			var swapped := Flat.distance(a.global_position, slot_b) ** 2 + Flat.distance(b.global_position, slot_a) ** 2
			var pair := "%d-%d" % [mini(a.get_instance_id(), b.get_instance_id()), maxi(a.get_instance_id(), b.get_instance_id())]
			if _time - float(entry.swapped.get(pair, -INF)) < SWAP_LOCK:
				continue
			if now - swapped > SWAP_GAIN:
				entry.swapped[pair] = _time
				entry.members[i] = b
				entry.members[j] = a
				entry.assign_stack_slot(i)
				entry.assign_stack_slot(j)
				return


## In its slot, or settled close by (a teammate or the frame took the exact spot).
## Done waiting for stragglers: a trained team doesn't send one man in alone
## while a teammate who can still come is on his way, up to STRAGGLER_WAIT times
## the tempo's wait. Green teams go with whoever's there.
func _enough_stacked(entry: RoomEntry, settings: Dictionary) -> bool:
	if entry.average_tactics() < Unit.TRAINED / 100.0 or entry.phase_time >= settings.stack_wait * STRAGGLER_WAIT:
		return true
	var stacked := 0
	var able := 0
	for unit in entry.members:
		if unit.is_dead or unit.is_unavailable():
			continue
		able += 1
		if _is_stacked(unit):
			stacked += 1
	return stacked >= mini(2, able)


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
	entry.members[0].earn(OperatorData.Position.POINT, 1)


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

## Loud, at the way in from outside, and nobody has said who they are yet.
func _maybe_announce(entry: RoomEntry, unit: Unit) -> void:
	if not entry.quiet and not announced and not entry.hasty and unit and _is_outside(entry.doorway):
		_announce(unit)


## Knock and announce: who they are, loud enough for the whole house. Every
## hostile within Hearing.VOICE knows a raid is on (Unit.notice_raid) and
## roughly where the door is.
func _announce(unit: Unit) -> void:
	announced = true
	var bail := hostiles.any(func(h: Unit) -> bool: return h.hostile_role == Unit.HostileRole.FUGITIVE)
	unit.shout("Bail enforcement! We're coming in!" if bail else "Security! Search warrant! We're coming in!",
		SpeechLayer.Priority.COMMAND, 2.5)
	Hearing.noise(unit, Hearing.VOICE, true)


## A doorway with a room on only one side: a way in from outside.
func _is_outside(doorway: Doorway) -> bool:
	if not _outside.has(doorway):
		var rooms := get_tree().get_nodes_in_group(&"rooms")
		var one := Room.find_at(rooms, doorway.global_position + doorway.normal() * 0.8)
		var other := Room.find_at(rooms, doorway.global_position - doorway.normal() * 0.8)
		_outside[doorway] = (one == null) != (other == null)
	return _outside[doorway]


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
		_maybe_announce(entry, entry.breacher)
		entry.work_left -= delta
		entry.breacher.model.door_work(entry.method, entry.stage == "check", door.handle_point(entry.breacher.global_position), entry.work_left)
		if entry.stage == "breach" and entry.method == Breach.Method.PICK:
			Sfx.now_and_then(entry.breacher, &"pick", 0.5)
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
		# It's open: the breacher gets out of the way in (RoomEntry.clear_breacher).
		entry.clear_breacher()
	_maybe_announce(entry, entry.members[0])
	# The door is open (or there never was one): flashbang, then go: the good
	# on the bang, a green team only once they've got their wits back.
	if entry.flash_done:
		return _time - entry.flashed_at >= FLASH_LAG * pow(1.0 - entry.average_tactics(), 2.0)
	if entry.quiet or not Posture.settings(entry.pace()).flash:
		return true
	if entry.stage != "bang":
		# Not into the leaf: it goes in once the door has swung out of the way.
		if door and door.swinging:
			return false
		var thrower := entry.flash_thrower()
		# Not with one of ours in there, nor one they'd rather keep.
		if thrower == null or _ours_near(entry.flash_target(), entry.room) or not flash_worth(entry):
			return true
		entry.stage = "bang"
		entry.phase_time = 0.0
		var item := Breach.take_utility(thrower, UtilityData.Kind.FLASHBANG)
		var target := _flash_aim(entry, thrower)
		thrower.face_direction(entry.doorway.global_position - thrower.global_position)
		# Those who hear the call get out of the door's line and turn away.
		thrower.throw_target = target
		thrower.throw_door = entry.doorway
		thrower.throw_due = thrower.time + Flashbang.DUE
		thrower.call_out([Callouts.Call.FLASH])
		thrower.throw_target = Vector3.INF
		var bang := Flashbang.throw(thrower, entry.doorway.global_position, target, item)
		bang.exploded.connect(func() -> void:
			entry.flash_done = true
			entry.flashed_at = _time)
		# Off the edge of the door and back along the wall until it goes off.
		entry.assign_stack_slots()
		return false
	return entry.phase_time > FLASH_TIMEOUT


## Is this room worth one of the flashbangs? Always if they know someone's in
## there (seen, heard, or shot from it lately). Otherwise it's the odds someone
## is (hostiles not yet accounted for, over the rooms nobody has checked,
## higher once the raid has been loud) against what they have left (bangs per
## room still to go). Tactics decides how much thought goes into it: below
## RATION_FROM they bang every door until they're out; from RATION_FULL they
## keep them for the rooms that need them, and none once everyone's found.
func flash_worth(entry: RoomEntry) -> bool:
	if knows_occupied(entry.room):
		return true
	var thought := clampf((entry.average_tactics() * 100.0 - RATION_FROM) / (RATION_FULL - RATION_FROM), 0.0, 1.0)
	if thought <= 0.0:
		return true
	var rooms := maxi(1, _rooms_unchecked())
	var unaccounted := _unaccounted_hostiles()
	if unaccounted == 0:
		return thought < 0.5
	var odds := float(unaccounted) / rooms
	if entry.forced or _time - _last_noise < LOUD_MEMORY:
		odds *= LOUD_ODDS
	var supply := float(_flashbangs_left()) / rooms
	return minf(odds, 1.0) >= (1.0 - minf(supply, 1.0)) * thought


## Someone of ours saw or heard a hostile in this room in the last KNOWN_FOR s.
func knows_occupied(room: Room) -> bool:
	for unit in operators:
		if unit.is_dead:
			continue
		for contact: Perception.Contact in unit.perception.contacts.values():
			if is_instance_valid(contact.unit) and _at_large(contact.unit) \
					and unit.time - contact.last_seen < KNOWN_FOR and room.contains_point(contact.last_position + Vector3.UP * 0.2):
				return true
	return false


## Rooms (not hallways) nobody has cleared yet.
func _rooms_unchecked() -> int:
	return _rooms.filter(func(room: Room) -> bool: return not room.hallway and not _clearance.is_clear(room)).size()


## Hostiles still at large (_at_large) whose whereabouts nobody knows now.
func _unaccounted_hostiles() -> int:
	var count := 0
	for hostile in hostiles:
		if not is_instance_valid(hostile) or not _at_large(hostile):
			continue
		var located := operators.any(func(unit: Unit) -> bool:
			var contact: Perception.Contact = unit.perception.contacts.get(hostile)
			return not unit.is_dead and contact != null and unit.time - contact.last_seen < KNOWN_FOR)
		if not located:
			count += 1
	return count


## Still free and on his feet: a fugitive who hasn't chosen to fight yet, or one running, counts.
func _at_large(hostile: Unit) -> bool:
	return hostile.in_play() and not hostile.is_down() and hostile.custody in [Unit.Custody.FREE, Unit.Custody.FLEEING, Unit.Custody.FIGHTING]


## Flashbangs the squad still carries.
func _flashbangs_left() -> int:
	var count := 0
	for unit in operators:
		if unit.is_dead or unit.is_unavailable():
			continue
		for item in unit.loadout.utility:
			if item and item.kind == UtilityData.Kind.FLASHBANG:
				count += 1
	return count


## Where the flashbang actually lands. A good thrower puts it on someone the team
## knows is in there (SHORT_OF in front of him). Otherwise anyone puts it in the
## dark: the biggest patch of the room nobody has seen and he can't see from
## where he stands (_dark_zone), or failing that the middle
## (RoomEntry.flash_target). Then the throw: off by up to THROW_ERROR_LOW..HIGH m
## by Tactics, and a poor thrower may hit the frame so it drops in the doorway.
func _flash_aim(entry: RoomEntry, thrower: Unit) -> Vector3:
	var skill := thrower.data.tactics / 100.0
	var aim := entry.flash_target()
	var known := _known_in(entry.room) if thrower.is_trained() else Vector3.INF
	if known != Vector3.INF:
		var back := Flat.of(entry.doorway.global_position - known).normalized()
		aim = entry.snap(known + back * SHORT_OF)
	else:
		var dark := _dark_zone(entry, thrower)
		if dark != Vector3.INF:
			aim = dark
	if thrower.data.tactics < FRAME_FREE and randf() < FRAME_CHANCE * pow(1.0 - thrower.data.tactics / FRAME_FREE, 2.0):
		# Off the frame: it drops in the doorway.
		return Nav.closest(thrower, entry.doorway.global_position - entry.into * 0.3)
	var off := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf() * lerpf(THROW_ERROR_LOW, THROW_ERROR_HIGH, skill)
	var landed := Nav.closest(thrower, aim + off)
	return landed if entry.room.contains_point(landed + Vector3.UP * 0.2) else aim


## The dark part of the room: of the unchecked floor the thrower can't see
## (ClearanceMap.dead_space), the biggest patch that's DARK_MIN..DARK_MAX m in
## from the doorway, with a clear line from the doorway for the throw and none
## of ours within FLASH_CLEAR. INF if there's none.
func _dark_zone(entry: RoomEntry, thrower: Unit) -> Vector3:
	var origin := entry.doorway.global_position
	var space := thrower.get_world_3d().direct_space_state
	var best := Vector3.INF
	var best_size := 0
	for patch: Dictionary in _clearance.dead_space(thrower, entry.room, DARK_MAX + 3.0):
		var point: Vector3 = patch.point
		var depth := (point - origin).dot(entry.into)
		if depth < DARK_MIN or Flat.distance(point, origin) > DARK_MAX or int(patch.size) <= best_size:
			continue
		var line := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 1.2, point + Vector3.UP * 0.3, 1)
		if not space.intersect_ray(line).is_empty():
			continue
		if operators.any(func(unit: Unit) -> bool: return not unit.is_dead and unit.global_position.distance_to(point) < FLASH_CLEAR):
			continue
		best = entry.snap(point)
		best_size = int(patch.size)
	return best


## Where someone of ours last saw or heard a hostile in this room (within
## KNOWN_FOR s), or INF.
func _known_in(room: Room) -> Vector3:
	for unit in operators:
		if unit.is_dead:
			continue
		for contact: Perception.Contact in unit.perception.contacts.values():
			if is_instance_valid(contact.unit) and _at_large(contact.unit) and unit.time - contact.last_seen < KNOWN_FOR \
					and room.contains_point(contact.last_position + Vector3.UP * 0.2):
				return contact.last_position
	return Vector3.INF


## The team's drilled pace (Unit.cohesion_pace), averaged: 1 for most.
func _entry_pace(entry: RoomEntry) -> float:
	if entry.members.is_empty():
		return 1.0
	var total := 0.0
	for unit in entry.members:
		total += unit.cohesion_pace()
	return total / entry.members.size()


## Someone of ours in the room, or close to where a flashbang would land.
func _ours_near(point: Vector3, room: Room) -> bool:
	return operators.any(func(unit: Unit) -> bool:
		return not unit.is_dead and (room.contains_point(unit.global_position + Vector3.UP * 0.2) \
				or unit.global_position.distance_to(point) < FLASH_CLEAR))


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
	# Someone has his gun on the door while he works it.
	var cover := entry.door_cover()
	if cover:
		entry.assign_stack_slot(entry.members.find(cover))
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
## The room this suspect is in is still being cleared, for under `limit` s.
func is_clearing_room_of(suspect: Unit, limit: float) -> bool:
	for entry in entries:
		if entry.age < limit and entry.room.contains_point(suspect.global_position):
			return true
	return false


## For the HUD/debug: a short description of each live entry.
func describe() -> PackedStringArray:
	var lines := PackedStringArray()
	for entry in entries:
		lines.append("%s: %s (%d)" % [entry.room.display_name, "SWEEP" if entry.sweep else RoomEntry.Phase.keys()[entry.phase], entry.members.size()])
	return lines
