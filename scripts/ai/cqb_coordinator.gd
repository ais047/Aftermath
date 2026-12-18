class_name CqbCoordinator
extends Node
## Squad-level room entry, modelled on how tactical teams clear buildings.
##
## When operators' paths are about to cross a doorway into a room that isn't
## clear, they form an entry:
##   1. STACK: line up along the wall beside the door, facing the opening,
##      covering what they can see through it. Deliberate posture waits for
##      the team and pauses; dynamic only briefly.
##   2. BREACH: if the door is closed, the point man tries the handle. Locked,
##      the best tool on the team breaches it (Breach.choose: charge, shotgun
##      or a kick). Then, if someone carries a flashbang and the tempo allows,
##      it goes in first, and the team enters on the bang.
##   3. ENTER: go through one at a time. Number one crosses to the far side,
##      number two hooks to the near side (criss-cross / button-hook), three
##      and four follow each, stopping shorter. These are the points of
##      domination along the entry wall, from where the room is covered.
##   4. CLEAR: nobody stands around looking. Once at their points of
##      domination, each operator works toward the nearest spot of the room
##      nobody has seen yet (behind furniture, round a corner), squadmates
##      taking different spots, until the room is seen. Tactics decides how
##      thorough (80% of the room at the bottom, every spot at the top) and
##      how quickly they move off their points. Then they carry on.
##      (The phase is still called HOLD in code.)
## A player order to a member pulls it out of the entry. A fire team enters
## together: when one member starts an entry, its teammates join it. If the
## order was to clear this room, everyone stays at their points of
## domination afterwards. Active-threat posture never stacks: lives are at
## stake, so everyone just goes, and doors are handled on the way (Unit).

enum Phase { STACK, BREACH, ENTER, HOLD }

## Path distance ahead checked for doorway crossings.
const LOOKAHEAD := 7.0
## The first operator this close to the door starts the entry.
const TRIGGER_DISTANCE := 4.5
## Squadmates within this distance heading through the same door join in.
const JOIN_DISTANCE := 10.0
## A room this checked counts as clear.
const ROOM_CLEAR := 0.9
## Seconds the room must stay clear of visible enemies before moving on.
const HOLD_SETTLE := 0.8
## Failsafe: abandon an entry after this long.
const MAX_ENTRY_TIME := 50.0
## How much of a room the team must see before it's done: from the worst
## Tactics to the best.
const THOROUGHNESS_MIN := 0.8
const THOROUGHNESS_MAX := 1.0
## Seconds at the point of domination before moving off to clear, from the
## worst Tactics to the best.
const DOMINATE_TIME_MAX := 1.4
const DOMINATE_TIME_MIN := 0.3
## Give up on an unchecked spot after this long and pick another.
const SPOT_TIMEOUT := 6.0
const STACK_OFFSET := 0.55
const STACK_START := 1.15
const STACK_SPACING := 0.75
const SLOT_ARRIVED := 0.5
## The breacher starts working once this close to the door (or after a while).
const BREACH_REACH := 0.7
const BREACH_REACH_TIMEOUT := 3.0
## Give up waiting for a flashbang after this long.
const FLASH_TIMEOUT := 3.0


class Entry:
	var doorway: Doorway
	var room: Room
	## Flat unit vector across the doorway into the room.
	var into := Vector3.FORWARD
	## Which side of the door the stack is on, along the doorway's tangent.
	var side := 1.0
	var members: Array[Unit] = []
	var phase := Phase.STACK
	var age := 0.0
	var phase_time := 0.0
	var released := 0
	var settled := 0.0
	## Breach: who is working the door, how, the stage ("check", "breach",
	## "flash", "bang") and the work left on the current attempt.
	var breacher: Unit
	var method := Breach.Method.OPEN
	var stage := ""
	var work_left := 0.0
	var flash_done := false
	## Share of the room this team has to see (from its Tactics).
	var thoroughness := 0.9
	## Clearing: the point index each member is working toward, how long
	## they've been at it, and spots given up on.
	var spots := {}
	var spot_time := {}
	var skipped: Array[int] = []


var posture := Posture.Kind.DYNAMIC
var operators: Array[Unit] = []
var entries: Array[Entry] = []

var _clearance: ClearanceMap
var _doorways: Array[Doorway] = []
var _rooms: Array = []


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


func _physics_process(delta: float) -> void:
	if operators.is_empty() or not Posture.settings(posture).stack:
		return
	_detect()
	for entry in entries.duplicate():
		_update(entry, delta)


# --- Forming entries -----------------------------------------------------------

func _detect() -> void:
	for unit in operators:
		if not _is_free(unit):
			continue
		var crossing := _next_crossing(unit, LOOKAHEAD)
		if crossing.is_empty():
			continue
		var doorway: Doorway = crossing[0]
		var room: Room = crossing[1]
		var entry := _find_entry(doorway, room)
		var distance := _flat_distance(unit.global_position, doorway.global_position)
		if entry:
			if entry.phase <= Phase.BREACH and distance < JOIN_DISTANCE:
				_join(entry, unit)
		elif distance < TRIGGER_DISTANCE:
			entry = _start_entry(doorway, room, crossing[2], unit)
			# A fire team goes in together, whatever their own paths are.
			if unit.fire_team:
				for mate in unit.fire_team.alive_members():
					if mate != unit and mate.cqb_task.is_empty() and _entry_of(mate) == null \
							and (mate.following or mate.has_order):
						_join(entry, mate)
			for other in operators:
				if other != unit and _is_free(other) \
						and _flat_distance(other.global_position, doorway.global_position) < JOIN_DISTANCE:
					var theirs := _next_crossing(other, JOIN_DISTANCE + LOOKAHEAD)
					if not theirs.is_empty() and theirs[0] == doorway and theirs[1] == room:
						_join(entry, other)


func _is_free(unit: Unit) -> bool:
	return not unit.is_dead and unit.has_order and unit.cqb_task.is_empty() and _entry_of(unit) == null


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
			if room and _clearance.room_progress(room) < ROOM_CLEAR:
				return [doorway, room, doorway.normal() * side]
		travelled += a.distance_to(b)
		if travelled > lookahead:
			break
	return []


func _start_entry(doorway: Doorway, room: Room, into: Vector3, first: Unit) -> Entry:
	var entry := Entry.new()
	entry.doorway = doorway
	entry.room = room
	entry.into = into
	var lateral := (first.global_position - doorway.global_position).dot(doorway.tangent())
	entry.side = 1.0 if lateral >= 0.0 else -1.0
	entry.thoroughness = lerpf(THOROUGHNESS_MIN, THOROUGHNESS_MAX, first.data.tactics / 100.0)
	entries.append(entry)
	return entry


func _join(entry: Entry, unit: Unit) -> void:
	entry.members.append(unit)
	if entry.phase == Phase.STACK:
		_assign_stack_slots(entry)
	else:
		# Late to a breach in progress: take the next slot, leave the rest be.
		var index := entry.members.size() - 1
		unit.cqb_task = {
			kind = "stack",
			point = _stack_slot(entry, index),
			face = entry.into,
			speed = Posture.settings(posture).cautious_speed,
		}


func _find_entry(doorway: Doorway, room: Room) -> Entry:
	for entry in entries:
		if entry.doorway == doorway and entry.room == room:
			return entry
	return null


func _entry_of(unit: Unit) -> Entry:
	for entry in entries:
		if unit in entry.members:
			return entry
	return null


# --- Running entries -----------------------------------------------------------

func _update(entry: Entry, delta: float) -> void:
	entry.age += delta
	entry.phase_time += delta
	# Drop the dead, and anyone the player has given a new order to.
	for unit in entry.members.duplicate():
		if unit.is_dead or unit.cqb_task.is_empty():
			entry.members.erase(unit)
	if entry.members.is_empty() or entry.age > MAX_ENTRY_TIME:
		_finish(entry)
		return
	var settings := Posture.settings(posture)
	match entry.phase:
		Phase.STACK:
			# Seen enough from the doorway already: no need to go in.
			if _clearance.room_progress(entry.room) >= ROOM_CLEAR:
				_finish(entry)
				return
			var all_stacked := true
			for unit in entry.members:
				if not _is_stacked(unit):
					all_stacked = false
			if all_stacked:
				entry.settled += delta
			if entry.settled >= settings.stack_pause or entry.phase_time >= settings.stack_wait:
				_set_phase(entry, Phase.BREACH)
		Phase.BREACH:
			if _update_breach(entry, delta):
				_assign_stack_slots(entry)
				_set_phase(entry, Phase.ENTER)
		Phase.ENTER:
			var due := int(entry.phase_time / maxf(settings.entry_interval, 0.01)) + 1
			while entry.released < mini(due, entry.members.size()):
				_send_in(entry, entry.released)
				entry.released += 1
			if entry.released >= entry.members.size():
				entry.thoroughness = lerpf(THOROUGHNESS_MIN, THOROUGHNESS_MAX, _average_tactics(entry))
				_set_phase(entry, Phase.HOLD)
		Phase.HOLD:
			var any_contact := false
			for unit in entry.members:
				if unit.perception.has_visible_enemy():
					any_contact = true
			if _clearance.room_progress(entry.room) >= entry.thoroughness and not any_contact:
				entry.settled += delta
			else:
				entry.settled = 0.0
			if entry.settled >= HOLD_SETTLE:
				_finish(entry)
			else:
				_clear_room(entry, delta)


## In its slot, or settled close by (a teammate or the frame took the exact spot).
func _is_stacked(unit: Unit) -> bool:
	var distance := _flat_distance(unit.global_position, unit.cqb_task.point)
	return distance < SLOT_ARRIVED or (distance < 1.5 and unit.get_real_velocity().length() < 0.2)


# --- Clearing the room -----------------------------------------------------------

## Sends each member off its point of domination toward the nearest spot
## of the room nobody has seen, each to a different one.
func _clear_room(entry: Entry, delta: float) -> void:
	var tactics := _average_tactics(entry)
	var dominate := lerpf(DOMINATE_TIME_MAX, DOMINATE_TIME_MIN, tactics)
	var speed: float = Posture.settings(posture).cautious_speed * lerpf(0.85, 1.15, tactics)
	for unit in entry.members:
		if unit.perception.has_visible_enemy():
			continue
		# First hold the point of domination a moment (unless already moving on).
		if not entry.spots.has(unit) and entry.phase_time < dominate:
			continue
		var index: int = entry.spots.get(unit, -1)
		entry.spot_time[unit] = entry.spot_time.get(unit, 0.0) + delta
		if index >= 0 and entry.spot_time[unit] > SPOT_TIMEOUT:
			entry.skipped.append(index)
			index = -1
		if index >= 0 and not _clearance.is_cleared(index):
			continue
		var avoid: Array[Vector3] = []
		for other: Unit in entry.spots:
			if other != unit and entry.spots[other] >= 0:
				avoid.append(_clearance.point_at(entry.spots[other]))
		index = _clearance.nearest_unchecked(entry.room, unit.global_position, avoid, entry.skipped)
		if index < 0:
			# Everything's taken: any unchecked spot, even one a mate is near.
			index = _clearance.nearest_unchecked(entry.room, unit.global_position, [] as Array[Vector3], entry.skipped)
		entry.spots[unit] = index
		entry.spot_time[unit] = 0.0
		if index < 0:
			continue
		var point := _clearance.point_at(index)
		var face := point - unit.global_position
		face.y = 0.0
		unit.cqb_task = {
			kind = "clear",
			label = "Clear corners",
			point = _snap(point),
			face = face if face.length_squared() > 0.01 else entry.into,
			speed = speed,
		}


func _average_tactics(entry: Entry) -> float:
	var total := 0.0
	for unit in entry.members:
		total += unit.data.tactics
	return total / maxf(1.0, entry.members.size()) / 100.0


func _set_phase(entry: Entry, phase: Phase) -> void:
	entry.phase = phase
	entry.phase_time = 0.0
	entry.settled = 0.0


func _finish(entry: Entry) -> void:
	var cleared := _clearance.room_progress(entry.room) >= minf(ROOM_CLEAR, entry.thoroughness)
	for unit in entry.members:
		unit.cqb_task = {}
		# Ordered to clear this room: done. Hold the points of domination.
		if cleared and unit.order_room == entry.room:
			unit.clear_orders()
			unit.following = false
			unit.order_room = null
			if unit.fire_team:
				unit.fire_team.moving = false
	entries.erase(entry)


# --- Breach ---------------------------------------------------------------------

## Gets the door open and the flashbang in. Returns true when it's time to go.
func _update_breach(entry: Entry, delta: float) -> bool:
	var door := entry.doorway.door_node
	if door and not door.is_open:
		if entry.stage == "":
			# Nobody knows if it's locked until the point man tries the handle.
			entry.stage = "check"
			entry.breacher = entry.members[0]
			entry.work_left = Breach.CHECK_TIME
			_send_to_breach(entry, "Check door")
		if entry.breacher == null or entry.breacher.is_dead or entry.breacher not in entry.members:
			entry.breacher = entry.members[0]
			_send_to_breach(entry, Breach.LABELS[entry.method])
		if not _at_breach_point(entry):
			return false
		entry.work_left -= delta
		if entry.work_left > 0.0:
			return false
		if entry.stage == "check":
			if door.locked:
				var choice := Breach.choose(entry.members, posture)
				entry.breacher = choice[0]
				entry.method = choice[1]
			else:
				entry.method = Breach.Method.OPEN
			entry.stage = "breach"
			entry.work_left = Breach.WORK_TIME[entry.method]
			_assign_stack_slots(entry)
			_send_to_breach(entry, Breach.LABELS[entry.method])
			return false
		if not Breach.perform(entry.breacher, door, entry.method):
			entry.work_left = Breach.WORK_TIME[entry.method]
			return false
	# The door is open (or there never was one): flashbang, then go.
	if entry.flash_done or not Posture.settings(posture).flash:
		return true
	if entry.stage != "bang":
		var thrower := _flash_thrower(entry)
		if thrower == null:
			return true
		entry.stage = "bang"
		entry.phase_time = 0.0
		var item := Breach.take_utility(thrower, UtilityData.Kind.FLASHBANG)
		var target := _flash_target(entry)
		thrower.face_direction(entry.doorway.global_position - thrower.global_position)
		var bang := Flashbang.throw(thrower, entry.doorway.global_position, target, item)
		bang.exploded.connect(func() -> void: entry.flash_done = true)
		return false
	return entry.phase_time > FLASH_TIMEOUT


func _send_to_breach(entry: Entry, label: String) -> void:
	entry.breacher.cqb_task = {
		kind = "breach",
		label = label,
		point = _breach_point(entry),
		face = entry.into,
		speed = Posture.settings(posture).cautious_speed,
	}
	entry.phase_time = 0.0


func _at_breach_point(entry: Entry) -> bool:
	return _flat_distance(entry.breacher.global_position, _breach_point(entry)) < BREACH_REACH \
		or entry.phase_time > BREACH_REACH_TIMEOUT


## Beside the door on the stack's side, close enough to reach it.
func _breach_point(entry: Entry) -> Vector3:
	var origin := entry.doorway.global_position
	var along := entry.doorway.tangent() * entry.side
	return _snap(origin - entry.into * 0.55 + along * (entry.doorway.width * 0.5 + 0.15))


## Number two throws if it can (number one is covering the door), else anyone.
func _flash_thrower(entry: Entry) -> Unit:
	var order := entry.members.duplicate()
	if order.size() > 1:
		order.push_front(order.pop_at(1))
	for unit: Unit in order:
		if Breach.has_utility(unit, UtilityData.Kind.FLASHBANG):
			return unit
	return null


## A few metres into the room, toward its middle.
func _flash_target(entry: Entry) -> Vector3:
	var origin := entry.doorway.global_position
	var depth := clampf(_room_extent(entry.room.get_aabb(), origin, entry.into) * 0.5, 1.2, 3.5)
	return _snap(origin + entry.into * depth)


func _assign_stack_slots(entry: Entry) -> void:
	var speed: float = Posture.settings(posture).cautious_speed
	for i in entry.members.size():
		entry.members[i].cqb_task = {
			kind = "stack",
			point = _stack_slot(entry, i),
			face = entry.into,
			speed = speed,
		}


func _send_in(entry: Entry, index: int) -> void:
	var unit := entry.members[index]
	var point := _point_of_domination(entry, index)
	var face := entry.room.center() - point
	face.y = 0.0
	unit.cqb_task = {
		kind = "enter",
		point = point,
		face = face if face.length_squared() > 0.01 else entry.into,
		speed = Posture.settings(posture).entry_speed,
	}


## Stack slot i: along the wall beside the door, on the near side.
func _stack_slot(entry: Entry, index: int) -> Vector3:
	var origin := entry.doorway.global_position
	var along := entry.doorway.tangent() * entry.side
	var point := origin - entry.into * STACK_OFFSET + along * (STACK_START + index * STACK_SPACING)
	var snapped := _snap(point)
	if _flat_distance(snapped, point) > 0.4:
		# No room along the wall: line up straight back from the door instead.
		snapped = _snap(origin - entry.into * (1.2 + index * 0.8))
	return snapped


## Point of domination for the index-th operator through the door. Number one
## crosses to the side away from the stack, number two hooks back to the
## stack side; three and four follow them, deeper and shorter.
func _point_of_domination(entry: Entry, index: int) -> Vector3:
	var origin := entry.doorway.global_position
	if index >= 4:
		# Extra operators hold just inside the door.
		return _snap(origin + entry.into * 0.8)
	var box := entry.room.get_aabb()
	var away := -entry.side if index % 2 == 0 else entry.side
	var along := entry.doorway.tangent() * away
	var depth := 1.0 if index < 2 else 2.0
	depth = minf(depth, maxf(0.5, _room_extent(box, origin, entry.into) - 0.6))
	var base := origin + entry.into * depth
	var reach := _room_extent(box, base, along)
	var lateral := clampf(reach - 0.8, 0.0, 3.5) * (1.0 if index < 2 else 0.5)
	var point := base + along * lateral
	var snapped := _snap(point)
	if _flat_distance(snapped, point) > 0.6:
		snapped = _snap(base)
	return snapped


## Distance from origin along a flat direction to the edge of the box.
func _room_extent(box: AABB, origin: Vector3, direction: Vector3) -> float:
	var best := INF
	if direction.x > 0.001:
		best = minf(best, (box.end.x - origin.x) / direction.x)
	elif direction.x < -0.001:
		best = minf(best, (box.position.x - origin.x) / direction.x)
	if direction.z > 0.001:
		best = minf(best, (box.end.z - origin.z) / direction.z)
	elif direction.z < -0.001:
		best = minf(best, (box.position.z - origin.z) / direction.z)
	return maxf(best, 0.0) if best != INF else 0.0


func _snap(point: Vector3) -> Vector3:
	var on_mesh := NavigationServer3D.map_get_closest_point(get_viewport().get_world_3d().navigation_map, point)
	return Vector3(on_mesh.x, 0.0, on_mesh.z)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Whether a team is already working this door (so nobody breaches it alone).
func is_handling(doorway: Doorway) -> bool:
	for entry in entries:
		if entry.doorway == doorway:
			return true
	return false


## For the HUD/debug: a short description of each live entry.
func describe() -> PackedStringArray:
	var lines := PackedStringArray()
	for entry in entries:
		lines.append("%s: %s (%d)" % [entry.room.display_name, Phase.keys()[entry.phase], entry.members.size()])
	return lines
