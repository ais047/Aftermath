class_name RoomEntry
extends RefCounted
## One team going through one doorway into one room, or sweeping a room they're
## already in (`sweep`): who is in it, how far along it is, and where each of
## them stands. The CqbCoordinator runs it; RoomClear does the search at the end.
##
## A team whose Tactics average PRO or better works like professionals:
## - on a closed door they split, one either side, unless something unchecked lies
##   past it: then they stay on one side with the others covering that way;
## - an open door is worked from a few steps back, so more of the room is seen
##   before anyone is in the doorway;
## - number one goes to the side they know least about, number two the other way;
## - three and four drop in just past the door, right behind, and stay put: they
##   cover the middle, the doors and the front two, who do the moving;
## - however slow the approach, they go through the door briskly, though no
##   closer together than lets everyone keep his gun up.

enum Phase { STACK, BREACH, SLICE, REGROUP, ENTER, HOLD }

## How much of a room the team must see before it's done: from the worst
## Tactics to the best.
const THOROUGHNESS_MIN := 0.8
const THOROUGHNESS_MAX := 1.0
## Hallway orders clear this far around the clicked point, and this much of
## it (from the worst Tactics to the best).
const AREA_RADIUS := 5.0
const STACK_OFFSET := 0.55
const STACK_START := 1.15
## Waiting with the door open (for the bang, or while number one pies it): the
## stack starts this far (m) past the edge of the opening instead, where little
## of the room can see along the wall. They stop about 0.35 m short of a slot
## (the navigation agent's arrival distance), so it's that much further.
const WAIT_CLEAR := 1.3
const STACK_SPACING := 0.75
const BREACHER_ROOM := 0.35
## A breacher stepping back once the door's open: this far (m) further off the
## wall than the stack, and this far past the front of it.
const STEP_BACK := 0.9
const STEP_BACK_ALONG := 0.4
const SLOT_ARRIVED := 0.5
## This many, from the front of the stack, do the door and the clearing. Only
## those behind them are spared to hold angles.
const FRONT := 2
## The man covering a door being breached: how far back from it (m, the first
## that has floor and a view of the door), and how far past its edge across
## from the breacher.
const COVER_BACK: Array[float] = [2.0, 1.6, 1.3]
const COVER_ACROSS := 0.35
## Average Tactics (0-1) from which a team works like professionals.
const PRO := 0.75
## Three and four: this far (m) past the door and to each side of it.
const CENTRE_DEPTH := 1.4
const CENTRE_SIDE := 1.0
## Nobody sets up past the door with an unchecked way in this close (m) over there.
const SPLIT_CLEAR := 6.0
## A loud entry: the front two go for the corners, up to this far (m) from the
## door, and are given this long (s) to get there before they start searching.
const CORNER_REACH := 6.0
const CORNER_GAP := 0.8
## Average Tactics (0-1) at and below which a team is as green as it gets.
const GREEN_FULL := 0.2
## Green: chance (at full green) number two follows number one to his corner,
## and how much slower they go through.
const SAME_CORNER := 0.4
const GREEN_SLOW := 0.25
const CORNER_TIME := 3.5
## This far (m) past the door, someone is in.
const INSIDE := 0.6
## A side with less room than this (m) beside the door has no corner to take.
const CORNER_MIN := 1.2
## Speed when they go in hard.
const VIOLENT_SPEED := 1.15
## Taking fire at the door, what speaks for going in anyway (Mind values): the
## door just went in, they're stunned in there, one of ours is already inside.
const MOMENTUM := 0.35
const MOMENTUM_FLASH := 0.15
const MOMENTUM_INSIDE := 0.5

var doorway: Doorway
var room: Room
## Flat unit vector across the doorway into the room.
var into := Vector3.FORWARD
## Which side of the door the stack is on, along the doorway's tangent.
var side := 1.0
## Number two stands on the other side of the door.
var split := false
## Professionals: number one goes this way along the doorway's tangent (the side
## they know least about). 0: away from the stack, as usual.
var unknown_side := 0.0
## ENTER: seconds lost to a green team's fumbling at the door (green()), added
## up as they go.
var fumble := 0.0
var members: Array[Unit] = []
var phase := Phase.STACK
var age := 0.0
var phase_time := 0.0
var released := 0
## Times they've backed off the door under fire (CqbCoordinator._regroup).
var regroups := 0
## REGROUP: phase_time when rounds last came through the doorway.
var calm_since := 0.0
var called_at := -1000.0
var settled := 0.0
## Breach: who is working the door, how, the stage ("check", "breach",
## "flash", "bang") and the work left on the current attempt.
var breacher: Unit
## The door's open and the breacher has stepped back out of the way in: last
## man in, waiting off the wall (clear_breacher).
var breacher_back := false
## Pairs who swapped stack places, and when (CqbCoordinator._untangle).
var swapped := {}
var method := Breach.Method.OPEN
var stage := ""
var work_left := 0.0
var flash_done := false
## Mission clock when the flashbang went off.
var flashed_at := -1000.0
## They opened the door themselves. And how long (s) they've fought from its edge.
var forced := false
var fought := 0.0
## Staying silent: pick locks, no flashbang (see is_quiet).
var quiet := false
## How the player wants it done.
var approach := Posture.Approach.AUTO
## Part of a rush: a fast look is enough.
var hasty := false
## They pied it first: number one hooks hard to the side the pie didn't see
## (corner_point, unknown_side) instead of crossing into what's already seen.
var sliced := false
## Share of the room this team has to see (from its Tactics).
var thoroughness := 0.9
## Clearing: the point index each member is working toward, how long
## they've been at it, and spots given up on.
var spots := {}
var spot_time := {}
var skipped: Array[int] = []
## Unit -> the Doorway it's holding while the others clear.
var overwatch := {}
## Unit -> the teammate it's covering while he checks a dead angle, and the
## dead angle each is working on (where someone would step out).
var covers := {}
var edges := {}
## A sweep (clear order, no door entry): no doorway, starts in HOLD.
var sweep := false
## Hallway sweeps clear only around this point (INF: the whole room).
var area := Vector3.INF
## The mission's tempo, for when the player hasn't said how.
var mission_posture := Posture.Kind.DYNAMIC


## The tempo this runs at: the player's choice, else the mission's.
func pace() -> Posture.Kind:
	return Posture.APPROACH_KIND.get(approach, mission_posture)


## The door is open and they're holding outside: for the flashbang to go off,
## while number one slices the pie, or backed off under fire. The stack tucks
## back along the wall.
func is_waiting() -> bool:
	if doorway == null or doorway.has_closed_door():
		return false
	return phase == Phase.SLICE or phase == Phase.REGROUP or phase == Phase.BREACH and stage == "bang"


## How far along the wall from the door's middle the stack starts.
func _stack_start(waiting: bool) -> float:
	return maxf(STACK_START, doorway.width * 0.5 + WAIT_CLEAR) if waiting else STACK_START


## As far back along the wall (direction `along`, from `start` m past the door's
## middle plus `extra`) as keeps him on the same side of things: there's floor
## there, it's the same room as his usual slot, and it's out of every doorway.
## Tries the full tuck first, then a little less each time; else the usual slot.
func _tucked(usual: Vector3, along: Vector3, extra: float) -> Vector3:
	var tree := doorway.get_tree()
	var rooms := tree.get_nodes_in_group(&"rooms")
	var home := Room.find_at(rooms, usual + Vector3.UP * 0.2)
	var start := _stack_start(true)
	while start > STACK_START:
		var wanted := doorway.global_position - into * STACK_OFFSET + along * (start + extra)
		var point := snap(wanted)
		if Flat.distance(point, wanted) <= 0.4 and Room.find_at(rooms, point + Vector3.UP * 0.2) == home \
				and not tree.get_nodes_in_group(&"doorways").any(func(door: Doorway) -> bool: return door.in_funnel(point, 0.8)):
			return point
		start -= 0.2
	return usual


func set_phase(next: Phase) -> void:
	phase = next
	phase_time = 0.0
	settled = 0.0
	calm_since = 0.0


func average_tactics() -> float:
	var total := 0.0
	for unit in members:
		total += unit.data.tactics
	return total / maxf(1.0, members.size()) / 100.0


## See the top of this file.
## How green the team is, 0-1: 0 from Unit.TRAINED Tactics up, 1 at GREEN_FULL
## and below. A green team fumbles the entry (CqbCoordinator: hesitations,
## two crowding the door at once), sometimes sends two men to the same corner
## (send_in), and goes through slower.
func green() -> float:
	return clampf((Unit.TRAINED / 100.0 - average_tactics()) / (Unit.TRAINED / 100.0 - GREEN_FULL), 0.0, 1.0)


func is_pro() -> bool:
	return not hasty and average_tactics() >= PRO


## Someone is still on his way to his corner.
func is_crossing() -> bool:
	return phase_time < CORNER_TIME and members.any(func(unit: Unit) -> bool:
		return unit.cqb_task.get("kind", "") == "enter" and unit.cqb_task.corner != Vector3.INF \
				and Flat.distance(unit.global_position, unit.cqb_task.point) > SLOT_ARRIVED)


## Still on his way in through the door.
func is_coming_in(unit: Unit) -> bool:
	return phase_time < CORNER_TIME and unit.cqb_task.get("kind", "") == "enter" \
			and (unit.global_position - doorway.global_position).dot(into) < INSIDE


func momentum() -> float:
	var total := 0.0
	if not quiet and not doorway.has_closed_door():
		total += MOMENTUM
	if flash_done:
		total += MOMENTUM_FLASH
	for member in members:
		if room.contains_point(member.global_position):
			return total + MOMENTUM_INSIDE
	return total


func assign_stack_slots() -> void:
	for i in members.size():
		assign_stack_slot(i)


## The front two work the door: they watch it and nothing else. Everyone behind
## them covers the team: other doors, dead angles, and the way they came, the
## last one straight back. A team of two has nobody to spare for that.
func assign_stack_slot(index: int) -> void:
	# Someone works a closed door: one man has his gun on it from where he can
	# see it.
	if members[index] == door_cover() and doorway.has_closed_door() and phase == Phase.BREACH:
		var point := door_cover_point()
		if point != Vector3.INF:
			members[index].cqb_task = {
				kind = "stack",
				label = "Cover door",
				point = point,
				face = Flat.of(doorway.global_position - point).normalized(),
				watch = doorway.global_position,
				speed = Posture.settings(pace()).cautious_speed,
				doorway = doorway,
				cover_door = true,
			}
			return
	if breacher_back and members[index] == breacher and phase < Phase.ENTER:
		var back := step_back_point()
		if back != Vector3.INF:
			members[index].cqb_task = {
				kind = "stack",
				label = "Clear the door",
				point = back,
				face = into,
				guard = doorway.tangent() * side,
				speed = Posture.settings(pace()).cautious_speed,
				doorway = doorway,
			}
			return
	var task := {
		kind = "stack",
		point = stack_slot(index),
		face = into,
		speed = Posture.settings(pace()).cautious_speed,
		doorway = doorway,
	}
	if index < FRONT:
		task.watch = doorway.global_position
		# The point man has the door from the moment he can see it.
		task.lead = index == 0
	else:
		task.label = "Cover stack"
		task.guard = -into if index == members.size() - 1 else doorway.tangent() * side
	members[index].cqb_task = task


func send_in(index: int) -> void:
	var unit := members[index]
	var corner := Vector3.INF
	var point := corner_point(index) if (not quiet or is_pro() or sliced) and index < FRONT else Vector3.INF
	# Green: number two goes the same way as number one.
	if index == 1 and point != Vector3.INF and randf() < SAME_CORNER * green():
		var first := corner_point(0)
		if first != Vector3.INF:
			point = snap(first + (doorway.global_position - first).normalized() * 0.9)
	if point != Vector3.INF:
		corner = point + (point - doorway.global_position).normalized() * CORNER_GAP
	elif is_pro() and index in [FRONT, FRONT + 1]:
		point = centre_point(index)
	if point == Vector3.INF:
		point = point_of_domination(index)
	var face := room.center() - point
	face.y = 0.0
	unit.cqb_task = {
		kind = "enter",
		point = point,
		face = face if face.length_squared() > 0.01 else into,
		speed = Posture.settings(pace()).entry_speed * (1.0 if quiet and not is_pro() and not sliced else VIOLENT_SPEED) * (1.0 - GREEN_SLOW * green()),
		corner = corner,
		doorway = doorway,
		into = into,
		momentum = momentum(),
	}


## The door's just been opened. A breacher who isn't first in steps back off
## the wall, behind the front of the stack and out of the lane from the stack to
## the door (`step_back_point`), and goes in last: the stack flows past him
## instead of brushing past him in the doorway.
func clear_breacher() -> void:
	if breacher == null or breacher not in members or breacher == members[0] or _is_far(breacher):
		return
	members.erase(breacher)
	members.append(breacher)
	breacher_back = true
	assign_stack_slots()


## Where the breacher waits once he's stepped back: off the stack's line, away
## from the wall, level with the front of the stack, where the room can't see
## him along the wall and the others' way to the door is clear.
func step_back_point() -> Vector3:
	var along := doorway.tangent() * side
	var wanted := doorway.global_position - into * (STACK_OFFSET + STEP_BACK) + along * (_stack_start(true) + STEP_BACK_ALONG)
	var point := snap(wanted)
	return point if Flat.distance(point, wanted) < 0.5 else Vector3.INF


## Stack slot i: along the wall beside the door, on the near side.
func stack_slot(index: int) -> Vector3:
	var origin := doorway.global_position
	if split and index == 1:
		return _far_slot()
	if split and index > 1:
		index -= 1
	var along := doorway.tangent() * side
	# Someone else is working the door on this side: make room for him. Not once
	# it's open and they're waiting: he's back in the stack.
	var room_for := BREACHER_ROOM if breacher in members and breacher != members[0] and not _is_far(breacher) and not breacher_back else 0.0
	var spacing := index * STACK_SPACING * lerpf(0.86, 1.4, average_tactics())
	var point := origin - into * STACK_OFFSET + along * (_stack_start(false) + room_for + spacing)
	var snapped := snap(point)
	if Flat.distance(snapped, point) > 0.4:
		# No room along the wall: back from the door but off its line, never
		# straight out in front of it where the room can see them.
		var back := origin - into * (1.2 + index * 0.7) + along * (doorway.width * 0.5 + 0.35)
		return snap(back)
	if is_waiting():
		# The breacher is back in the stack by now: no room kept for him.
		return _tucked(snapped, along, spacing)
	return snapped


func _is_far(unit: Unit) -> bool:
	return split and members.size() > 1 and unit == members[1]


## The same on the other side of the door.
func _far_slot() -> Vector3:
	var usual := snap(doorway.global_position - into * STACK_OFFSET - doorway.tangent() * side * STACK_START)
	if not is_waiting():
		return usual
	return _tucked(usual, -doorway.tangent() * side, 0.0)


## Whether number two can set up on the far side of this door: it's shut, there's
## room, and nothing over there that hasn't been checked.
func can_split(clearance: ClearanceMap, doorways: Array[Doorway]) -> bool:
	if not is_pro() or members.size() < 2 or not doorway.has_closed_door():
		return false
	var past := -doorway.tangent() * side
	if Flat.distance(_far_slot(), doorway.global_position - into * STACK_OFFSET + past * STACK_START) > 0.3:
		return false
	var outside := doorway.global_position - into
	return not doorways.any(func(other: Doorway) -> bool:
		var to := other.global_position - doorway.global_position
		return other != doorway and to.dot(past) > 0.3 and to.length() < SPLIT_CLEAR and to.dot(into) < 0.3 \
				and clearance.angles.leads_to_danger(other, outside))


## Just inside, out of the doorway and off the walls: from here they cover the
## middle of the room over the front two's heads. INF if there's no room.
func centre_point(index: int) -> Vector3:
	var away := doorway.tangent() * (-side if index % 2 == 0 else side)
	var wanted := doorway.global_position + into * CENTRE_DEPTH + away * CENTRE_SIDE
	var point := snap(wanted)
	return point if Flat.distance(point, wanted) < 0.5 and room.contains_point(point + Vector3.UP * 0.2) else Vector3.INF


## Beside the door on the stack's side, close enough to reach it.
func breach_point() -> Vector3:
	var origin := doorway.global_position
	var along := doorway.tangent() * (-side if _is_far(breacher) else side)
	return snap(origin - into * 0.55 + along * (doorway.width * 0.5 + 0.15))


## While one man works a closed door, the man who covers it: the first of the
## front two who isn't the breacher. Null alone.
func door_cover() -> Unit:
	if members.size() < 2 or breacher == null or breacher not in members:
		return null
	for i in mini(FRONT, members.size()):
		if members[i] != breacher:
			return members[i]
	return null


## Where he covers it from: back off the wall, across from the breacher, so
## he sees the door, the breacher isn't in his line and he isn't in its straight
## line either. INF if there's no floor for it (he stays in the stack).
func door_cover_point() -> Vector3:
	var origin := doorway.global_position
	var breach_side := -side if _is_far(breacher) else side
	var across := doorway.tangent() * -breach_side
	var space := breacher.get_world_3d().direct_space_state
	for back: float in COVER_BACK:
		var want := origin - into * back + across * (doorway.width * 0.5 + COVER_ACROSS)
		var point := snap(want)
		if Flat.distance(point, want) > 0.35:
			continue
		# Short of the door itself: a closed door is solid.
		var look := PhysicsRayQueryParameters3D.create(point + Vector3.UP * Unit.EYE_HEIGHT, origin - into * 0.2 + Vector3.UP * 1.2, 1)
		if space.intersect_ray(look).is_empty():
			return point
	return Vector3.INF


## Going in hard, the front two take the two corners on the door's wall, so
## between them the whole room is covered and neither is in the other's line.
## Number one crosses to the side away from the stack, or hooks round to the
## stack's side if there's no corner over there; number two mirrors him. With a
## door tucked into a corner, number two goes down the side wall instead. INF if
## furniture leaves no way there.
func corner_point(index: int) -> Vector3:
	var origin := doorway.global_position
	var box := room.get_aabb()
	var base := origin + into * 0.9
	var across := doorway.tangent() * -side
	var first_side := 1.0 if _room_extent(box, base, across) >= CORNER_MIN else -1.0
	if unknown_side != 0.0 and first_side > 0.0 and _room_extent(box, base, -across) >= CORNER_MIN:
		first_side = signf(unknown_side * -side)
	if first_side < 0.0 and _room_extent(box, base, -across) < CORNER_MIN:
		# A narrow hallway: no corners either side.
		return Vector3.INF
	var along := across * (first_side if index == 0 else -first_side)
	var reach := _room_extent(box, base, along)
	if reach >= CORNER_MIN:
		return _walk_to(base, along, minf(reach - CORNER_GAP, CORNER_REACH))
	return _walk_to(base, into, minf(_room_extent(box, base, into) - CORNER_GAP, CORNER_REACH))


## The furthest point from `base` toward a corner that can be walked to without
## going a long way round.
func _walk_to(base: Vector3, direction: Vector3, reach: float) -> Vector3:
	while reach > CORNER_GAP:
		var wanted := base + direction * reach
		var point := snap(wanted)
		if Flat.distance(point, wanted) < 0.5:
			var path := Nav.path(room, snap(base), point)
			if not path.is_empty() and Flat.path_length(path) < reach * 1.4 + 0.6:
				return point
		reach -= 0.6
	return Vector3.INF


## Point of domination for the index-th operator through the door. Number one
## crosses to the side away from the stack, number two hooks back to the
## stack side; three and four follow them, deeper and shorter.
func point_of_domination(index: int) -> Vector3:
	var origin := doorway.global_position
	if index >= 4:
		# Extra operators drop in off to one side, out of the doorway.
		var spot := centre_point(index)
		return spot if spot != Vector3.INF else snap(origin + into * 1.4 + doorway.tangent() * (1.0 if index % 2 == 0 else -1.0))
	var box := room.get_aabb()
	var away := -side if index % 2 == 0 else side
	var along := doorway.tangent() * away
	var depth := 1.0 if index < 2 else 2.0
	depth = minf(depth, maxf(0.5, _room_extent(box, origin, into) - 0.6))
	var base := origin + into * depth
	var reach := _room_extent(box, base, along)
	var lateral := clampf(reach - 0.8, 0.0, 3.5) * (1.0 if index < 2 else 0.5)
	var point := base + along * lateral
	var snapped := snap(point)
	if Flat.distance(snapped, point) > 0.6:
		snapped = snap(base)
	return snapped


## Number two throws if it can (number one is covering the door), else anyone.
func flash_thrower() -> Unit:
	var order := members.duplicate()
	if order.size() > 1:
		order.push_front(order.pop_at(1))
	for unit: Unit in order:
		if Breach.has_utility(unit, UtilityData.Kind.FLASHBANG):
			return unit
	return null


## A few metres into the room, toward its middle.
func flash_target() -> Vector3:
	var origin := doorway.global_position
	var depth := clampf(_room_extent(room.get_aabb(), origin, into) * 0.5, 1.2, 3.5)
	return snap(origin + into * depth)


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


func snap(point: Vector3) -> Vector3:
	var on_mesh := Nav.closest(room, point)
	return Vector3(on_mesh.x, 0.0, on_mesh.z)
