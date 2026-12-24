class_name RoomClear
extends RefCounted
## Searching a room once the team is in: who checks which dead angle, who covers
## him, who holds the doors to rooms nobody has checked, and when it's done.

## Seconds at the point of domination before moving off to clear, from the
## worst Tactics to the best.
const DOMINATE_TIME_MAX := 1.4
const DOMINATE_TIME_MIN := 0.3
## Whatever the share, nothing this close (m) to the clicked point is left
## unseen: that's where a man behind the boxes gets missed.
const AREA_NEAR := 3.5
const AREA_THOROUGHNESS_MIN := 0.6
const AREA_THOROUGHNESS_MAX := 0.9
## Unchecked space closer than this isn't what a finished team watches.
const DANGER_MIN_DISTANCE := 3.0
## Give up on an unchecked spot after this long and pick another.
const SPOT_TIMEOUT := 9.0
## Or after standing on it this long without it clearing.
const SPOT_STANDING_TIME := 0.8
## On the way to a spot, how often (s) to look for something worse, and how much
## worse it must be to change plan.
const RETHINK := 0.8
const MUCH_WORSE := 1.8
## Dead space a teammate can see into is his: worth this much to others.
const MATE_SEES := 0.4
## A rush (or an active threat) gives a room a fast look, not a full search.
const RUSH_THOROUGHNESS := 0.7
## Share of the team that may hold angles while the rest clear, by tempo, and
## the least average Tactics (0–1) a team needs to think of it.
const OVERWATCH_SHARE := {Posture.Kind.DELIBERATE: 0.5, Posture.Kind.DYNAMIC: 0.34, Posture.Kind.ACTIVE_THREAT: 0.0}
const OVERWATCH_TACTICS := 0.35
## Clearing a hallway, a team this well trained (average Tactics, 0–1) needs only
## the point man on the clear: the second can already hold an open door to an
## unchecked room off it (cross-cover). Elsewhere the front two do the entry.
const HALL_COVER_TACTICS := 0.7

## How far (m) someone moves to cover a teammate from a decent spot.
const COVER_REACH := 2.2
## Professionals: those behind the front two stay put while they search, unless
## the room has more dead angles than this for each of the two.
const ANCHOR_ANGLES := 2
const ANCHOR_REACH := 1.5
## They move up once the nearest of the front two is this far off (m), to this far
## behind him, so a long hallway doesn't string the team out.
const KEEP_UP := 5.5
const BEHIND_HIM := 2.5

var _clearance: ClearanceMap
var _doorways: Array[Doorway]


func _init(clearance: ClearanceMap, doorways: Array[Doorway]) -> void:
	_clearance = clearance
	_doorways = doorways


## Sends each member off its point of domination to the dead angles, the most
## dangerous first, each to a different one, with someone covering where they go
## if the team can spare him.
func run(entry: RoomEntry, delta: float) -> void:
	var tactics := entry.average_tactics()
	var dominate := lerpf(DOMINATE_TIME_MAX, DOMINATE_TIME_MIN, tactics)
	var speed: float = Posture.settings(entry.pace()).cautious_speed * lerpf(0.85, 1.15, tactics)
	if entry.phase_time >= dominate:
		_post_overwatch(entry, speed)
	for unit: Unit in entry.covers.keys():
		var mate: Unit = entry.covers[unit]
		# He has dealt with it, or is gone.
		if entry.members.find(unit) < RoomEntry.FRONT or mate not in entry.members or entry.overwatch.has(unit) or not entry.edges.has(mate) \
				or Flat.distance(entry.edges[mate], unit.cqb_task.get("watch", Vector3.INF)) > 0.1:
			entry.covers.erase(unit)
	for unit in entry.members:
		if unit.perception.has_visible_enemy() or entry.overwatch.has(unit) or entry.covers.has(unit):
			continue
		# In first: nothing to search or cover from outside the door.
		if entry.is_coming_in(unit):
			continue
		# On the way to his corner: he covers the room from there first.
		if unit.cqb_task.get("corner", Vector3.INF) != Vector3.INF and unit.cqb_task.kind == "enter" \
				and entry.phase_time < RoomEntry.CORNER_TIME and Flat.distance(unit.global_position, unit.cqb_task.point) > RoomEntry.SLOT_ARRIVED:
			continue
		# First hold the point of domination a moment (unless already moving on).
		if not entry.spots.has(unit) and entry.phase_time < dominate:
			continue
		var index: int = entry.spots.get(unit, -1)
		entry.spot_time[unit] = entry.spot_time.get(unit, 0.0) + delta
		# Given up on: too long getting there, or standing on it and it still
		# can't be seen (a nook only visible from above).
		var stuck_on_it: bool = index >= 0 and entry.spot_time[unit] > SPOT_STANDING_TIME \
				and unit.has_arrived() and not unit.cqb_task.is_empty() \
				and Flat.distance(unit.global_position, unit.cqb_task.point) < 0.6
		if index >= 0 and (entry.spot_time[unit] > SPOT_TIMEOUT or stuck_on_it):
			entry.skipped.append(index)
			index = -1
		if index >= 0 and not _clearance.is_cleared(index):
			if int(entry.spot_time[unit] / RETHINK) == int((entry.spot_time[unit] - delta) / RETHINK) \
					or not _something_worse(entry, unit, index, tactics):
				continue
		if unit.cqb_task.get("kind", "") == "hold" and int(entry.spot_time[unit] / RETHINK) == int((entry.spot_time[unit] - delta) / RETHINK):
			continue
		entry.edges.erase(unit)
		if _cover_someone(entry, unit, speed):
			continue
		if _anchors(entry, unit):
			_anchor(entry, unit, speed)
			continue
		var avoid: Array[Vector3] = []
		for other: Unit in entry.spots:
			if other != unit and entry.spots[other] >= 0:
				avoid.append(_clearance.point_at(entry.spots[other]))
		var radius := RoomEntry.AREA_RADIUS if entry.area != Vector3.INF else 0.0
		var center := entry.area if entry.area != Vector3.INF else Vector3.ZERO
		var separation := lerpf(1.1, 2.8, tactics)
		var angles := _dead_angles(entry, unit, avoid, separation)
		if angles.is_empty():
			index = _clearance.nearest_unchecked(entry.room, unit.global_position, avoid, entry.skipped, separation, center, radius)
		else:
			index = angles[0].index
			entry.edges[unit] = angles[0].edge
		_clearance.angles.assign(unit, entry.edges.get(unit, Vector3.INF))
		if index < 0:
			# Everything's taken: any unchecked spot, even one a mate is near.
			index = _clearance.nearest_unchecked(entry.room, unit.global_position, [] as Array[Vector3], entry.skipped, 2.0, center, radius)
		entry.spots[unit] = index
		entry.spot_time[unit] = 0.0
		if index < 0:
			continue
		var point := _clearance.point_at(index)
		var face := point - unit.global_position
		face.y = 0.0
		unit.cqb_task = {
			kind = "clear",
			watch = entry.edges.get(unit, Vector3.INF),
			label = "Clear area" if entry.area != Vector3.INF else "Clear corners",
			point = entry.snap(point),
			face = face if face.length_squared() > 0.01 else entry.into,
			speed = speed,
		}
		if entry.edges.has(unit):
			unit.call_out([Callouts.Call.CORNER])


## The dead angles this member could go and check, worst first. How well that's
## judged depends on his Tactics: the untrained just go for the nearest.
func _dead_angles(entry: RoomEntry, unit: Unit, avoid: Array[Vector3], separation: float) -> Array[Dictionary]:
	var whole := entry.area == Vector3.INF
	var patches := _clearance.dead_space(unit, entry.room, INF, entry.skipped,
			Vector3.ZERO if whole else entry.area, 0.0 if whole else RoomEntry.AREA_RADIUS)
	patches = patches.filter(func(patch: Dictionary) -> bool:
		return not avoid.any(func(other: Vector3) -> bool: return Flat.distance(other, patch.point) < separation))
	var angles := _clearance.angles.dead_angles(unit, patches)
	for angle in angles:
		for mate in entry.members:
			if mate != unit and mate.perception.has_line_of_sight(mate.eye_position(), angle.point):
				angle.score *= MATE_SEES
				break
		var near := 1.0 / (1.0 + Flat.distance(unit.global_position, angle.point) / AngleWatch.HALF_AT)
		angle.score = lerpf(near, angle.score, unit.data.tactics / 100.0)
	angles.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	return angles


## Whether a dead angle clearly worse than the one he's on his way to has turned up.
func _something_worse(entry: RoomEntry, unit: Unit, index: int, tactics: float) -> bool:
	var avoid: Array[Vector3] = []
	for other: Unit in entry.spots:
		if other != unit and entry.spots[other] >= 0:
			avoid.append(_clearance.point_at(entry.spots[other]))
	var angles := _dead_angles(entry, unit, avoid, lerpf(1.1, 2.8, tactics))
	if angles.is_empty() or Flat.distance(angles[0].point, _clearance.point_at(index)) < ClearanceMap.CLAIM_RADIUS:
		return false
	for angle in angles:
		if Flat.distance(angle.point, _clearance.point_at(index)) < ClearanceMap.CLAIM_RADIUS:
			return angles[0].score > angle.score * MUCH_WORSE
	# He can see into his own already: the next look settles it.
	return false


## Stays where he came in and covers, as professionals do: the front two do the
## moving, with a gun on everything they can't look at. In a big or cluttered room
## number three goes and helps.
func _anchors(entry: RoomEntry, unit: Unit) -> bool:
	var index := entry.members.find(unit)
	if entry.sweep or not entry.is_pro() or index < RoomEntry.FRONT:
		return false
	return index > RoomEntry.FRONT or _clearance.dead_space(unit, entry.room, INF, entry.skipped).size() <= ANCHOR_ANGLES * RoomEntry.FRONT


func _anchor(entry: RoomEntry, unit: Unit, speed: float) -> void:
	entry.spots[unit] = -1
	var ahead := _move_up(entry, unit)
	if ahead == Vector3.INF and unit.cqb_task.get("kind", "") == "hold":
		return
	var center := entry.room.center()
	var place := ahead
	if place == Vector3.INF:
		place = _clearance.angles.stand(unit, Vector3(center.x, 0.0, center.z), ANCHOR_REACH)
	if place == Vector3.INF:
		place = unit.global_position
	unit.cqb_task = {kind = "hold", label = "Hold centre", point = place, watch = center,
			face = center - place, speed = speed}


## Where to go to stay behind the front two, or INF if they're near enough.
func _move_up(entry: RoomEntry, unit: Unit) -> Vector3:
	var nearest: Unit
	for mate in entry.members.slice(0, RoomEntry.FRONT):
		if nearest == null or Flat.distance(mate.global_position, unit.global_position) < Flat.distance(nearest.global_position, unit.global_position):
			nearest = mate
	if nearest == null or Flat.distance(nearest.global_position, unit.global_position) < KEEP_UP:
		return Vector3.INF
	var path := Nav.path(unit, nearest.global_position, unit.global_position)
	# The two of them behind him, not on the same spot.
	var left := BEHIND_HIM + 1.2 * maxi(0, entry.members.find(unit) - RoomEntry.FRONT)
	for i in range(1, path.size()):
		var step := Flat.distance(path[i], path[i - 1])
		if step >= left:
			return path[i - 1].lerp(path[i], left / step)
		left -= step
	return Vector3.INF


## How many may stand and hold while the rest clear (the front two always clear,
## so a pair has nobody to spare).
func _spare(entry: RoomEntry) -> int:
	if entry.average_tactics() < OVERWATCH_TACTICS:
		return 0
	var front := _front(entry)
	if entry.is_pro() and not entry.sweep:
		return entry.members.size() - front - entry.overwatch.size() - entry.covers.size()
	var share := ceili(entry.members.size() * float(OVERWATCH_SHARE[entry.pace()]) - 0.4)
	if front < RoomEntry.FRONT:
		# A hallway pair: one clears, one holds the door.
		share = maxi(share, 1)
	return mini(share, entry.members.size() - front) - entry.overwatch.size() - entry.covers.size()


## How many at the front only clear: RoomEntry.FRONT, or one in a hallway for a
## well-trained team (HALL_COVER_TACTICS), not in a rush.
func _front(entry: RoomEntry) -> int:
	if entry.room.hallway and entry.average_tactics() >= HALL_COVER_TACTICS and entry.pace() != Posture.Kind.ACTIVE_THREAT:
		return 1
	return RoomEntry.FRONT


## Has this member stand and hold the dead angle a teammate is going to check, if
## he has a line to it and nobody else is on it.
func _cover_someone(entry: RoomEntry, unit: Unit, speed: float) -> bool:
	if _spare(entry) <= 0 or entry.members.find(unit) < _front(entry):
		return false
	for mate: Unit in entry.edges:
		if mate == unit or mate not in entry.members or mate in entry.covers.values() or entry.covers.has(mate):
			continue
		var edge: Vector3 = entry.edges[mate]
		if Flat.distance(edge, unit.global_position) < 1.0 \
				or not unit.perception.has_line_of_sight(unit.eye_position(), edge + Vector3.UP * 1.2):
			continue
		var place := _clearance.angles.stand(unit, edge, COVER_REACH)
		if place == Vector3.INF:
			continue
		entry.covers[unit] = mate
		entry.spots.erase(unit)
		_clearance.angles.assign(unit, edge)
		unit.cqb_task = {kind = "overwatch", label = "Cover", covering = mate, point = place, watch = edge,
				face = edge - place, speed = speed}
		unit.call_out([Callouts.Call.COVERING])
		return true
	return false


## Keeps someone on each dangerous way into this room, nearest first, as far as
## the team can spare people: at least one always clears.
func _post_overwatch(entry: RoomEntry, speed: float) -> void:
	for unit: Unit in entry.overwatch.keys():
		if entry.members.find(unit) < _front(entry) or not _clearance.angles.leads_to_danger(entry.overwatch[unit], unit.global_position):
			entry.overwatch.erase(unit)
	# A dangerous door comes before covering a teammate.
	var spare := _spare(entry) + entry.covers.size()
	if spare <= 0:
		return
	for doorway in _doorways:
		if spare <= 0:
			return
		if doorway in entry.overwatch.values() or (doorway.room_positive != entry.room and doorway.room_negative != entry.room):
			continue
		var taken: Array[Vector3] = []
		for other in entry.members:
			taken.append(other.cqb_task.get("point", other.global_position))
		var best: Unit
		var best_post := Vector3.INF
		for unit in entry.members:
			if entry.members.find(unit) < _front(entry) or entry.overwatch.has(unit) or unit.perception.has_visible_enemy() or entry.is_coming_in(unit) \
					or not _clearance.angles.leads_to_danger(doorway, unit.global_position):
				continue
			var others := taken.duplicate()
			others.remove_at(entry.members.find(unit))
			var post := _clearance.angles.post(unit, doorway, entry.room, others)
			if post != Vector3.INF and (best == null or Flat.distance(unit.global_position, post) < Flat.distance(best.global_position, best_post)):
				best = unit
				best_post = post
		if best == null:
			continue
		spare -= 1
		entry.overwatch[best] = doorway
		entry.spots.erase(best)
		entry.edges.erase(best)
		entry.covers.erase(best)
		best.cqb_task = {
			kind = "overwatch",
			point = best_post,
			watch = doorway.global_position,
			face = doorway.global_position - best_post,
			speed = speed,
		}
		best.call_out([Callouts.Call.WATCHING_DOOR])


## Every member has looked for a spot and none is left that they can reach:
## the team has seen all it's going to.
func is_exhausted(entry: RoomEntry) -> bool:
	if entry.phase_time < DOMINATE_TIME_MAX:
		return false
	for unit in entry.members:
		if not entry.overwatch.has(unit) and not entry.covers.has(unit) and entry.spots.get(unit, 0) >= 0:
			return false
	return true


func progress_of(room: Room, area: Vector3) -> float:
	if area != Vector3.INF:
		var progress := _clearance.area_progress(room, area, RoomEntry.AREA_RADIUS)
		# Not "enough" while a spot right there is unseen (see AREA_NEAR).
		return progress if _clearance.area_progress(room, area, AREA_NEAR) >= 1.0 else minf(progress, AREA_THOROUGHNESS_MIN - 0.01)
	return _clearance.room_progress(room)


## How much a team must see: of the room, or of the stretch of hallway.
func thoroughness(members: Array[Unit], area: Vector3, hasty := false) -> float:
	var total := 0.0
	for unit in members:
		total += unit.data.tactics
	var tactics := total / maxf(1.0, members.size()) / 100.0
	if area != Vector3.INF:
		return minf(lerpf(AREA_THOROUGHNESS_MIN, AREA_THOROUGHNESS_MAX, tactics), RUSH_THOROUGHNESS if hasty else 1.0)
	return RUSH_THOROUGHNESS if hasty else lerpf(RoomEntry.THOROUGHNESS_MIN, RoomEntry.THOROUGHNESS_MAX, tactics)


## Where trouble would most likely come from: the last place an enemy was
## seen or heard, else the nearest way into somewhere unchecked (a doorway
## out of the room to an uncleared room or outside), else the nearest
## unchecked space a few metres off (further along a hallway).
func danger_point(unit: Unit, room: Room) -> Vector3:
	var contact := unit.perception.latest_unseen_contact()
	if contact:
		return contact.last_position
	var best := Vector3.INF
	var best_distance := INF
	for doorway in _doorways:
		var other: Room
		if doorway.room_positive == room:
			other = doorway.room_negative
		elif doorway.room_negative == room:
			other = doorway.room_positive
		else:
			continue
		if other and _clearance.is_clear(other):
			continue
		var distance := Flat.distance(unit.global_position, doorway.global_position)
		if distance < best_distance:
			best = doorway.global_position
			best_distance = distance
	if best != Vector3.INF:
		return best
	# No way out to anywhere unchecked: watch the nearest unchecked space
	# that isn't right beside us (a nook by the wall isn't where trouble is).
	var skip: Array[int] = []
	for attempt in 8:
		var index := _clearance.nearest_unchecked(room, unit.global_position, [] as Array[Vector3], skip)
		if index < 0:
			break
		var point := _clearance.point_at(index)
		if Flat.distance(unit.global_position, point) >= DANGER_MIN_DISTANCE:
			return point
		skip.append(index)
	return best
