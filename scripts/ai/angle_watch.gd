class_name AngleWatch
extends RefCounted
## Where trouble could come from, and which operator is covering it.
##
## ClearanceMap knows unseen floor that is in plain sight. This adds what can't
## be seen yet: doors into rooms nobody has checked (a shut door counts), the
## edges around which unseen floor lies (dead space), and where an enemy
## dropped out of sight. Each operator covers the worst of these they have a
## line to, and leaves one a teammate already has if there is another. With
## nothing worse about, they watch doors to cleared rooms everyone has left.
##
## Dead angles are ranked by how dangerous they are (dead_angles): the same order
## decides what people aim at and what a room clear checks first.
##
## Doors matter most, so those are split up by the squad and not left to each
## person's judgement: every one in view gets somebody (share_doors), as far as
## there are trained people free for it.
##
## When an enemy shows himself, trained people don't all swing round to him: a
## few guns are enough (is_spoken_for) and the others keep their angles.
##
## Tactics decides how far off they notice a door or a blind corner, and how
## well they split the angles up.

## How far off (m) a door or blind corner is noticed, worst Tactics to best.
const NOTICE_MIN := 2.5
const NOTICE_MAX := 11.0
## In a rush there's only time for what is close.
const RUSH_NOTICE := 0.5
## How bad each kind is, before distance.
const FLOOR := 1.5
const OPEN_DOOR := 1.2
const SHUT_DOOR := 0.9
const BLIND_CORNER := 0.8
const STALE_DOOR := 0.4
## Outside, on the way in: a window into a room nobody has checked, and a corner
## of the building someone could come round (outside_dangers).
const WINDOW := 1.0
const HOUSE_CORNER := 0.6
## A window counts only seen from further in front of it than this (cosine off
## the wall's normal), at this height (m); a wall counts as in view from this
## far out from it (m), and someone round a corner steps out this far from it.
const WINDOW_FRONT := 0.25
const WINDOW_HEIGHT := 1.6
const FACE_SEEN := 0.3
const CORNER_OUT := 0.8
const FRESH_CONTACT := 2.4
const OLD_CONTACT := 1.0
## An enemy who ducked away this recently (s) is expected back.
const FRESH := 4.0
const CONTACT_RANGE := 12.0
## Last placed this long (s) after he was last actually seen: heard or reported,
## not seen (Perception.Contact.last_sighted).
const HEARD_AFTER := 0.5
## At this distance (m) a danger counts half.
const HALF_AT := 5.0
## Sticking with an angle beats swinging to one only slightly worse.
const STICK := 1.4
## And much more so this soon (s) after picking it: look properly before turning
## to the next. An enemy who only just ducked away still gets through.
const SETTLE := 1.5
const SETTLE_STICK := 2.2
## What an angle straight behind is worth next to one straight ahead: coming
## round takes time.
const BEHIND := 0.65
## A green man's BEHIND is this much stronger: he looks where he's going.
const TUNNEL := 0.4
## A teammate counts as covering the angle he picked if his gun is within this
## (degrees) of it, or he picked it less than this long ago (s) and is turning.
const ON_IT := 40.0
const TURNING := 0.8
## A teammate has it: what it's still worth, worst Tactics to best.
const SHARED_MIN := 0.9
const SHARED_MAX := 0.15
## A teammate stands in front of it: the same, for the best Tactics.
const BLOCKED := 0.35
## A teammate tied up with a job (Unit.is_tied_up) can't look after himself:
## what he's open to is worth this much more to a trained man (by Tactics) who
## can see him, or is close enough to hear him call it, and it reaches him from
## no further than TIED_REACH (m).
const TIED_UP := 2.2
const TIED_HEARD := 8.0
const TIED_REACH := 12.0
## Each teammate a danger has a line on (up to MATES_COUNTED) adds this much to
## it, at full Tactics.
const MATE_EXPOSED := 0.2
const MATES_COUNTED := 3
## A teammate this close (m) he knows is covering something even unseen; any
## further off, only one he can see counts.
const KNOWN_NEAR := 3.0
## Who has the better angle (better_angle): a teammate in the line of fire costs
## this many metres, and a clearly better line is this much cheaper. Short of
## that, whoever has it keeps it.
const IN_THE_WAY := 4.0
const BETTER_BY := 1.6
## Two angles this close (m) are the same one.
const SAME := 1.3
## Trained people don't all turn to the same enemy: this many guns on him is
## enough, from just trained to the best Tactics, and the rest keep the other angles.
const GUNS_MAX := 3
const GUNS_MIN := 2
const ALL_GUNS := 99
## A door or corner this near (degrees) to him is covered by the same guns.
const SAME_WAY := 40.0
## Nothing else to watch: an open side at least this far (degrees) from the
## enemy, seen at least this far and watched out to this far (m).
const FLANKS := [180.0, 90.0, -90.0]
const FLANK_NEAR := 2.0
const FLANK_FAR := 8.0
## Blind corners are worked out every OperatorData.CORNER_SLOW to CORNER_FAST s
## by Tactics, for this many hidden spots.
const CORNERS := 3
## Dead space: patches looked at, the weight of the smallest and largest hiding
## place, a step out (m) that halves the danger, and an enemy known to be there.
const MAX_PATCHES := 8
const SMALLEST := 0.7
const LARGEST := 1.4
const FAR_STEP := 6.0
const CONTACT_NEAR := 3.0
const CONTACT_THERE := 2.5
## The angle someone was given, and any in his sector of a moving file, are his.
const ASSIGNED := 1.8
const OWN_SECTOR := 1.6
const SECTOR_DEGREES := 60.0
## A post covering a door is this far from it (m), and better off to the side
## than straight in front, where whoever comes out looks first.
const POST_NEAR := 1.8
const POST_FAR := 7.5
const FRONT_DEGREES := 25.0
## Doors are handed out this often (s), up to this far off (m).
const SHARE_INTERVAL := 0.2
const DUTY_RANGE := 8.0
## The door someone was handed beats anything but an enemy who just ducked away.
const DUTY := 3.0
## Who gets it: what each thing costs in metres of distance. Turning right round,
## leaving a teammate's corner uncovered, breaking off a search, and a new face.
const TURN_COST := 4.0
const COVERING_COST := 2.0
const CLEARING_COST := 6.0
const CHANGE_COST := 3.0
## One gun covers everything within this (degrees).
const ONE_GUN := 18.0
## Where someone stands to cover a spot: out of doorways, off his teammates (m).
const DOOR_CLEAR := 1.3
## A post to cover a door from is out of every doorway's fatal funnel
## (Doorway.in_funnel this deep), his own included.
const POST_DOOR_CLEAR := 1.0
const ELBOW_ROOM := 1.1

## Choosing where to stand (best_post): the most threats weighed at once.
const THREATS_MAX := 8
## A threat is worth this much more for each teammate it has a line to, worst
## Tactics to best: the expert stands where he covers his team, not just a door.
const EXPOSED_MIN := 0.1
const EXPOSED_MAX := 0.6
## A door the team is already stacked on or going through counts this much: the
## stack has it.
const HANDLED_DOOR := 0.4
## Seeing a second threat from the same spot is worth this much of it: he can
## only aim at one at a time, but he can scan between them.
const ALSO_SEEN := 0.3
## Candidate spots: rings this far apart (m), this many points round each.
const POST_STEP := 0.8
const POST_DIRECTIONS := 10
## What each metre of walking to a spot costs, in threat value.
const POST_WALK := 0.06
## Out of a teammate's line of fire by this much (m).
const LANE := 0.6

var _map: ClearanceMap
var _held := {}  # Unit -> Vector3
var _held_since := {}  # Unit -> when he picked it
var _corners := {}  # Unit -> { time, points }
var _assigned := {}  # Unit -> Vector3
var _duty := {}  # Unit -> Doorway
var _posts := {}  # Unit -> the threat he took up a post for (best_post, keep_post)
var _share_timer := 0.0
var _window_rooms := {}  # window Prop -> the Room behind it (or null)


func _init(map: ClearanceMap) -> void:
	_map = map


func release(unit: Unit) -> void:
	_held.erase(unit)
	_held_since.erase(unit)
	_corners.erase(unit)
	_assigned.erase(unit)
	_duty.erase(unit)
	_posts.erase(unit)


## The angle `unit` should cover now, or Vector3.INF. `floor_threat` is unseen
## floor in plain sight (ClearanceMap.scan), or INF.
func pick(unit: Unit, floor_threat: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_score := 0.0
	var dangers := _dangers(unit, floor_threat)
	var contact := unit.perception.latest_unseen_contact()
	var spoken_for := contact != null and is_spoken_for(unit, contact.unit, contact.last_position)
	# Where the others already have their guns.
	var taken: Array[Vector3] = []
	if spoken_for:
		taken.append(contact.last_position)
	for seen: Perception.Contact in unit.perception.contacts.values():
		if seen.visible and seen.unit.is_threat() and is_spoken_for(unit, seen.unit, seen.last_position):
			taken.append(seen.last_position)
	# Tactics is knowing which of them matter: a green man weighs every danger
	# about the same (the nearest, in front, wins) and has tunnel vision for the
	# way he's going; an expert puts his gun on the dead corner, the door to
	# somewhere unchecked, where the man was last seen.
	var insight := clampf(unit.data.tactics / 100.0, 0.0, 1.0)
	var behind := lerpf(BEHIND * TUNNEL, BEHIND, insight)
	var tied := _tied_up_mates(unit)
	for point: Vector3 in dangers:
		if taken.any(func(at: Vector3) -> bool: return _is_same_way(unit, point, at)):
			continue
		var score: float = pow(maxf(dangers[point], 0.001), insight) / (1.0 + Flat.distance(unit.global_position, point) / HALF_AT)
		if _covered_by_other(unit, point):
			score *= lerpf(SHARED_MIN, SHARED_MAX, unit.data.tactics / 100.0)
		elif _threatens_any(unit, point, tied):
			score *= lerpf(1.0, TIED_UP, insight)
		else:
			# One with a line on teammates matters more: his gun there covers them.
			score *= 1.0 + lerpf(0.0, MATE_EXPOSED, insight) * _mates_seen(unit, point)
		# Past a teammate's back isn't an angle he can do anything about.
		if unit.weapon.friend_in_line(point):
			score *= lerpf(1.0, BLOCKED, unit.data.tactics / 100.0)
		if _duty.has(unit) and Flat.distance(duty(unit), point) < SAME:
			score *= DUTY
		elif _assigned.has(unit) and Flat.distance(_assigned[unit], point) < SAME:
			score *= ASSIGNED
		elif _in_sector(unit, point):
			score *= lerpf(1.0, OWN_SECTOR, unit.data.tactics / 100.0)
		if _held.has(unit) and Flat.distance(_held[unit], point) < SAME:
			score *= SETTLE_STICK if unit.time - float(_held_since.get(unit, -INF)) < SETTLE else STICK
		else:
			score *= lerpf(1.0, behind, Flat.of(unit.facing()).angle_to(Flat.of(point - unit.global_position)) / PI)
		if score > best_score:
			best_score = score
			best = point
	if best == Vector3.INF and spoken_for:
		best = _flank(unit, contact.last_position)
	if best == Vector3.INF:
		_held.erase(unit)
	else:
		if not _held.has(unit) or Flat.distance(_held[unit], best) >= SAME:
			_held_since[unit] = unit.time
		_held[unit] = best
	return best


## The door this unit was handed to watch, or INF.
func duty(unit: Unit) -> Vector3:
	return (_duty[unit] as Doorway).global_position if _duty.has(unit) else Vector3.INF


## Hands out the dangerous doors the squad can see, the worst first, each to
## whoever is free and best placed. `handled` are doors being entered.
func share_doors(squad: Array[Unit], doorways: Array[Doorway], handled: Array[Doorway], delta: float) -> void:
	_share_timer -= delta
	if _share_timer > 0.0:
		return
	_share_timer = SHARE_INTERVAL
	var free: Array[Unit] = []
	var busy: Array[Unit] = []
	for unit in squad:
		if not is_instance_valid(unit) or unit.is_dead:
			continue
		if _duty_cost(unit) < INF:
			free.append(unit)
		else:
			busy.append(unit)
	var before := _duty
	_duty = {}
	var doors: Array[Dictionary] = []
	for doorway in doorways:
		if doorway in handled:
			continue
		# Who could watch it, and what it would take.
		var watchers := {}
		var nearest := INF
		var watched := false
		for unit: Unit in free + busy:
			var distance := Flat.distance(unit.global_position, doorway.global_position)
			if distance > DUTY_RANGE or not leads_to_danger(doorway, unit.global_position) \
					or not sees_door(unit, unit.eye_position(), doorway):
				continue
			if unit in busy:
				# Looking that way already, whatever he's doing.
				watched = watched or unit.is_facing(doorway.global_position, ONE_GUN)
				nearest = minf(nearest, distance)
				continue
			if distance > notice_range(unit):
				continue
			nearest = minf(nearest, distance)
			var turn := Flat.of(unit.facing()).angle_to(Flat.of(doorway.global_position - unit.global_position)) as float
			watchers[unit] = distance + absf(turn) / PI * TURN_COST + _duty_cost(unit) \
					+ (0.0 if before.get(unit) == doorway else CHANGE_COST) \
					+ (CHANGE_COST if unit.weapon.friend_in_line(doorway.global_position) else 0.0)
		if not watched and not watchers.is_empty():
			var danger := SHUT_DOOR if doorway.has_closed_door() else OPEN_DOOR
			doors.append({door = doorway, watchers = watchers, danger = danger / (1.0 + nearest / HALF_AT)})
	doors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.danger > b.danger)
	# At least half of those searching the room go on with it.
	var searching := free.filter(func(unit: Unit) -> bool: return unit.cqb_task.get("kind", "") == "clear").size()
	var can_break_off := searching / 2
	for entry in doors:
		var best: Unit
		for unit: Unit in entry.watchers:
			if _duty.has(unit):
				# The door he has is in the same direction: he has both.
				if _angle_between(unit, duty(unit), (entry.door as Doorway).global_position) < ONE_GUN:
					best = null
					break
				continue
			if can_break_off <= 0 and unit.cqb_task.get("kind", "") == "clear":
				continue
			if best == null or entry.watchers[unit] < entry.watchers[best]:
				best = unit
		if best:
			_duty[best] = entry.door
			if best.cqb_task.get("kind", "") == "clear":
				can_break_off -= 1


## What it costs to take this unit off what he's doing to watch a door: INF if
## his eyes are needed where they are.
func _duty_cost(unit: Unit) -> float:
	if not unit.is_trained() or unit.is_unavailable() or unit.is_stunned() or unit.perception.has_visible_enemy() \
			or not unit.door_job.is_empty():
		return INF
	var current := unit.brain.current
	if current is ApprehendAction:
		return COVERING_COST if (current as ApprehendAction).can_look_away() else INF
	if not (current is CqbTaskAction or current is FollowOrderAction or current is HoldAction):
		return INF
	var task := unit.cqb_task
	match task.get("kind", ""):
		"":
			return 0.0
		"stack":
			return 0.0 if task.has("guard") else INF
		"overwatch":
			# Posted on a door of his own, or covering a teammate.
			if task.has("covering"):
				return COVERING_COST
			return INF if unit.perception.has_line_of_sight(unit.eye_position(), task.watch + Vector3.UP * 1.2) else 0.0
		"clear":
			return CLEARING_COST
		"enter":
			return 0.0 if task.has("checked") or Flat.distance(unit.global_position, task.point) < RoomEntry.SLOT_ARRIVED else INF
		"hold":
			return 0.0
	return INF


func _angle_between(unit: Unit, a: Vector3, b: Vector3) -> float:
	return absf(rad_to_deg(Flat.of(a - unit.global_position).angle_to(Flat.of(b - unit.global_position))))


## How far off (m) this unit notices doors and corners.
static func notice_range(unit: Unit) -> float:
	var notice := lerpf(NOTICE_MIN, NOTICE_MAX, unit.data.tactics / 100.0)
	return notice * RUSH_NOTICE if unit.posture == Posture.Kind.ACTIVE_THREAT else notice


## Guns wanted on one enemy before this unit sees to something else.
static func guns_wanted(unit: Unit) -> int:
	if not unit.is_trained():
		return ALL_GUNS
	return roundi(remap(unit.data.tactics, Unit.TRAINED, 100.0, GUNS_MAX, GUNS_MIN))


## Enough teammates are shooting at this enemy, or watching where he was.
func is_spoken_for(unit: Unit, enemy: Unit, at: Vector3) -> bool:
	var wanted := guns_wanted(unit)
	if wanted == ALL_GUNS:
		return false
	var guns := 0
	for mate in unit.teammates():
		if mate.is_down() or mate.is_stunned():
			continue
		if mate.is_shooting_at(enemy) or _is_after(mate, enemy) or not mate.perception.has_visible_enemy() and _held.has(mate) \
				and Flat.distance(_held[mate], at) < SAME and _on_it(mate, _held[mate]):
			guns += 1
	return guns >= wanted


## On his way to where this enemy was, gun on the spot.
func _is_after(mate: Unit, enemy: Unit) -> bool:
	if not mate.brain.current is InvestigateAction:
		return false
	var contact := mate.perception.latest_unseen_contact()
	return contact != null and contact.unit == enemy


func _is_same_way(unit: Unit, a: Vector3, b: Vector3) -> bool:
	return rad_to_deg(Flat.of(a - unit.global_position).angle_to(Flat.of(b - unit.global_position))) < SAME_WAY


## An open side away from the enemy that nobody has, or INF.
func _flank(unit: Unit, enemy_at: Vector3) -> Vector3:
	var to := enemy_at - unit.global_position
	to.y = 0.0
	if to.length_squared() < 0.01:
		return Vector3.INF
	var eye := unit.eye_position()
	var space := unit.get_world_3d().direct_space_state
	var best := Vector3.INF
	var best_score := 0.0
	for turn: float in FLANKS:
		var way := to.normalized().rotated(Vector3.UP, deg_to_rad(turn))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + way * FLANK_FAR, ClearanceMap.SIGHT_MASK))
		var open: float = Flat.distance(eye, hit.position) if hit else FLANK_FAR
		if open < FLANK_NEAR:
			continue
		var point := unit.global_position + way * open
		var score := open * (0.4 if _covered_by_other(unit, point) else 1.0)
		if _held.has(unit) and Flat.distance(_held[unit], point) < SAME:
			score *= STICK
		if score > best_score:
			best_score = score
			best = point
	return best


## Everything dangerous in the unit's view: point -> how bad.
## `kinds`, if given, gets what each point is (for the MOUT diagnosis: assess).
func _dangers(unit: Unit, floor_threat: Vector3, kinds := {}) -> Dictionary:
	var result := {}
	var notice := notice_range(unit)
	for doorway: Doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
		if Flat.distance(unit.global_position, doorway.global_position) > notice:
			continue
		# Covering a stack: the door they're working on is the front two's.
		if unit.cqb_task.has("guard") and unit.cqb_task.doorway == doorway:
			continue
		var danger := 0.0
		if leads_to_danger(doorway, unit.global_position):
			danger = SHUT_DOOR if doorway.has_closed_door() else OPEN_DOOR
		elif _map.is_stale(_beyond(doorway, unit.global_position)):
			danger = STALE_DOOR
		if danger > 0.0 and sees_door(unit, unit.eye_position(), doorway):
			result[doorway.global_position] = danger
			kinds[doorway.global_position] = "stale door" if danger == STALE_DOOR else "shut door" if danger == SHUT_DOOR else "open door"
	var corners := _blind_corners(unit, notice)
	for point: Vector3 in corners:
		kinds[point] = "blind corner"
	result.merge(corners)
	if unit.room_at() == null:
		result.merge(outside_dangers(unit, notice, kinds))
	var contact := unit.perception.latest_unseen_contact()
	if contact and contact.unit.is_threat() and Flat.distance(unit.global_position, contact.last_position) < CONTACT_RANGE:
		var weight := FRESH_CONTACT if unit.time - contact.last_seen < FRESH else OLD_CONTACT
		# The last word of him was a sound or a report, not a sighting.
		var heard := contact.last_seen - contact.last_sighted > HEARD_AFTER
		for way: Vector3 in ways_to(unit, contact.last_position):
			result[way] = maxf(weight, result.get(way, 0.0))
			kinds[way] = ("heard" if heard else "last seen") if way == contact.last_position else "door to contact"
	if floor_threat != Vector3.INF and not (unit.cqb_task.has("guard") and not _same_room(unit, floor_threat)):
		result[floor_threat] = FLOOR
		kinds[floor_threat] = "unseen floor"
	return result


## What this operator is weighing right now, for the MOUT diagnosis: every
## danger in his view, worst for him first, as { point, kind, danger, score
## (danger less with distance), picked (the one he's covering), covered_by (a
## teammate he knows has it, or null) }. Reads the same list pick() uses; changes
## nothing.
func assess(unit: Unit) -> Array[Dictionary]:
	var kinds := {}
	var floor_threat := unit.perception.threat_point if unit.perception.has_threat else Vector3.INF
	var dangers := _dangers(unit, floor_threat, kinds)
	var picked: Vector3 = _held.get(unit, Vector3.INF)
	var result: Array[Dictionary] = []
	for point: Vector3 in dangers:
		var covered_by: Unit = null
		for other: Unit in _held:
			if other != unit and is_instance_valid(other) and Flat.distance(_held[other], point) < SAME and _on_it(other, _held[other]) \
					and knows_where(unit, other):
				covered_by = other
				break
		result.append({point = point, kind = kinds.get(point, "?"), danger = dangers[point],
				score = dangers[point] / (1.0 + Flat.distance(unit.global_position, point) / HALF_AT),
				picked = picked != Vector3.INF and Flat.distance(picked, point) < SAME, covered_by = covered_by})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	return result


## Out in the open, what the house can do to him: windows into rooms nobody
## has checked, and corners of the building where he sees down one wall but not
## the other (someone could step round). Point (where to aim) -> how bad.
## Passing close along the wall under a window isn't in front of it.
func outside_dangers(unit: Unit, notice: float, kinds := {}) -> Dictionary:
	var result := {}
	var eye := unit.eye_position()
	var here := unit.global_position
	for node in unit.get_tree().get_nodes_in_group(&"windows"):
		var window := node as Node3D
		if Flat.distance(here, window.global_position) > notice:
			continue
		var out := Flat.of(window.global_basis.z).normalized()
		var away := Flat.of(here - window.global_position)
		if away.dot(out) < 0.0:
			out = -out
		if away.length() < 0.01 or away.normalized().dot(out) < WINDOW_FRONT:
			continue
		var room := _room_behind(window, out)
		if room == null or _map.is_clear(room):
			continue
		var at := window.global_position + out * 0.2
		if unit.perception.has_line_of_sight(eye, at + Vector3.UP * WINDOW_HEIGHT):
			result[at] = WINDOW
			kinds[at] = "window"
	for node in unit.get_tree().get_nodes_in_group(&"buildings"):
		for corner: Dictionary in (node as BuildingBuilder).outside_corners():
			var point: Vector3 = corner.point
			if Flat.distance(here, point) > notice:
				continue
			var faces: Array = corner.faces
			var sees: Array[bool] = []
			for face: Vector3 in faces:
				sees.append((here - point).dot(face) > FACE_SEEN)
			if sees[0] == sees[1]:
				continue
			# Where he'd step into view: round the corner, off the wall he can't see.
			var hidden: Vector3 = faces[1] if sees[0] else faces[0]
			var at := point + hidden * CORNER_OUT
			if unit.perception.has_line_of_sight(eye, at + Vector3.UP * 1.2):
				result[at] = HOUSE_CORNER
				kinds[at] = "corner of the house"
	return result


func _room_behind(window: Node3D, out: Vector3) -> Room:
	if not _window_rooms.has(window):
		var rooms := window.get_tree().get_nodes_in_group(&"rooms")
		var room := Room.find_at(rooms, window.global_position - out * 0.6 + Vector3.UP * 0.2)
		if room == null:
			room = Room.find_at(rooms, window.global_position + out * 0.6 + Vector3.UP * 0.2)
		_window_rooms[window] = room
	return _window_rooms[window]


## Where `unit` should look for someone last placed at `at` (seen or heard):
## the spot itself if he has a line to it, or it's in his own room or outside.
## If it's behind a wall in another room, the doorways into that room he can
## see, since that's where the man will show; none in view, nothing (no aiming at
## a wall).
func ways_to(unit: Unit, at: Vector3) -> Array[Vector3]:
	var ways: Array[Vector3] = []
	var eye := unit.eye_position()
	var room := unit.room_at(at + Vector3.UP * 0.2)
	if room == null or room == unit.room_at() or unit.perception.has_line_of_sight(eye, at + Vector3.UP * 1.2):
		ways.append(at)
		return ways
	for doorway: Doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
		if (doorway.room_positive == room or doorway.room_negative == room) \
				and Flat.distance(unit.global_position, doorway.global_position) < CONTACT_RANGE \
				and sees_door(unit, eye, doorway):
			ways.append(doorway.global_position)
	return ways


## Whether the far side of a doorway, seen from `from`, is a room nobody has
## checked.
func leads_to_danger(doorway: Doorway, from: Vector3) -> bool:
	var beyond := _beyond(doorway, from)
	return beyond != null and not _map.is_clear(beyond)


func _beyond(doorway: Doorway, from: Vector3) -> Room:
	return doorway.room_on_side(1.0 if (from - doorway.global_position).dot(doorway.normal()) < 0.0 else -1.0)


## A clear line from `eye` to just this side of the door.
func sees_door(unit: Unit, eye: Vector3, doorway: Doorway) -> bool:
	var to := doorway.global_position - eye
	to.y = 0.0
	if to.length() < 0.6:
		return true
	return unit.perception.has_line_of_sight(eye, doorway.global_position + Vector3.UP * 1.2 - to.normalized() * 0.4)


## The dead angles near the unit, as where someone would step into view -> how bad.
func _blind_corners(unit: Unit, notice: float) -> Dictionary:
	var kept: Dictionary = _corners.get(unit, {})
	if not kept.is_empty() and unit.time - float(kept.time) < lerpf(OperatorData.CORNER_SLOW, OperatorData.CORNER_FAST, unit.data.tactics / 100.0):
		return kept.points
	var points := {}
	for angle in dead_angles(unit, _map.dead_space(unit, unit.room_at(), notice)):
		# Right on top of us it's not an angle to hold.
		if angle.seen_from_here and Flat.distance(angle.edge, unit.global_position) > 1.0 and points.size() < CORNERS:
			points[angle.edge] = angle.danger
	_corners[unit] = {time = unit.time, points = points}
	return points


## Ranks patches of dead space (ClearanceMap.dead_space), most dangerous first:
## { index, point, edge, seen_from_here, danger, score }. `edge` is where someone
## in there would step into view. What makes one dangerous: how little he has to
## move to have a shot, how much room there is to hide, and an enemy last known
## there. `score` adds how close that edge is to the unit.
func dead_angles(unit: Unit, patches: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var eye := unit.eye_position()
	var contact := unit.perception.latest_unseen_contact()
	for patch in patches.slice(0, MAX_PATCHES):
		var path := Nav.path(unit, patch.point, unit.global_position)
		var edge := _first_in_view(unit, eye, path)
		var in_view := edge != Vector3.INF
		if not in_view:
			edge = patch.point
		var danger := BLIND_CORNER * clampf(SMALLEST + 0.1 * patch.size, SMALLEST, LARGEST) \
				/ (1.0 + Flat.distance(patch.point, edge) / FAR_STEP) * 1.2
		if contact and contact.unit.is_threat() and Flat.distance(contact.last_position, patch.point) < CONTACT_NEAR:
			danger *= CONTACT_THERE
		result.append({index = patch.index, point = patch.point, edge = edge, seen_from_here = in_view, danger = danger,
				score = danger / (1.0 + Flat.distance(edge, unit.global_position) / HALF_AT)})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	return result


## The unit has been given this angle to deal with (INF: none).
func assign(unit: Unit, point: Vector3) -> void:
	if point == Vector3.INF:
		_assigned.erase(unit)
	else:
		_assigned[unit] = point


func _first_in_view(unit: Unit, eye: Vector3, path: PackedVector3Array) -> Vector3:
	for i in range(1, path.size()):
		var steps := maxi(1, ceili(path[i - 1].distance_to(path[i]) / 0.5))
		for step in steps:
			var point := path[i - 1].lerp(path[i], float(step + 1) / steps)
			if unit.perception.has_line_of_sight(eye, point + Vector3.UP * 1.2):
				return point
	return Vector3.INF


func _same_room(unit: Unit, point: Vector3) -> bool:
	return unit.room_at() == unit.room_at(point)


## Moving as a team, everyone has a side to watch: ahead for the point man, left
## and right down the file, and behind for the last (FireTeam).
func _in_sector(unit: Unit, point: Vector3) -> bool:
	if unit.fire_team == null or not unit.fire_team.moving or not unit.cqb_task.is_empty():
		return false
	var sector := unit.velocity
	if unit.following and not unit.order_facings.is_empty():
		sector = unit.order_facings[0]
	sector.y = 0.0
	var to := point - unit.global_position
	to.y = 0.0
	return sector.length_squared() > 0.01 and rad_to_deg(sector.angle_to(to)) < SECTOR_DEGREES


## Anyone (not tied up) has his gun on this point (TacticalGrid: a covered danger).
func anyone_on(point: Vector3) -> bool:
	return someone_else_on(null, point)


## A teammate (not tied up) has his gun on this point, whoever has the better line.
func someone_else_on(unit: Unit, point: Vector3) -> bool:
	for other: Unit in _held:
		if other != unit and is_instance_valid(other) and Flat.distance(_held[other], point) < SAME and _on_it(other, _held[other]):
			return true
	return false


## A teammate he knows of has his gun on it, from an angle at least about as
## good as his own: no need for a second gun there. A trained man with a clearly
## better line (better_angle) takes it over instead, and the other moves on.
func _covered_by_other(unit: Unit, point: Vector3) -> bool:
	for other: Unit in _held:
		if other != unit and is_instance_valid(other) and Flat.distance(_held[other], point) < SAME and _on_it(other, _held[other]) \
				and knows_where(unit, other) and not (unit.is_trained() and better_angle(unit, other, point)):
			return true
	return false


## Teammates tied up with a job (Unit.is_tied_up) this unit knows about:
## only a trained man thinks of covering for them.
func _tied_up_mates(unit: Unit) -> Array[Unit]:
	var result: Array[Unit] = []
	if not unit.is_trained():
		return result
	for mate in unit.teammates():
		if mate.is_tied_up() and (Flat.distance(unit.global_position, mate.global_position) < TIED_HEARD or knows_where(unit, mate)):
			result.append(mate)
	return result


## Someone at `point` would have a line on one of these tied-up teammates.
func _threatens_any(unit: Unit, point: Vector3, tied: Array[Unit]) -> bool:
	var grid := TacticalGrid.of(unit)
	for mate in tied:
		if Flat.distance(mate.global_position, point) < TIED_REACH \
				and _line(unit, grid, point + Vector3.UP * 1.2, mate.global_position):
			return true
	return false


## How many teammates (on their feet, within TIED_REACH, at most MATES_COUNTED)
## someone at `point` would have a line on; trained men only think of it.
func _mates_seen(unit: Unit, point: Vector3) -> int:
	if not unit.is_trained():
		return 0
	var grid := TacticalGrid.of(unit)
	var seen := 0
	for mate in unit.teammates():
		if mate.is_down() or Flat.distance(mate.global_position, point) > TIED_REACH:
			continue
		if _line(unit, grid, point + Vector3.UP * 1.2, mate.global_position):
			seen += 1
			if seen >= MATES_COUNTED:
				break
	return seen


## He can see this teammate, or he's close enough to know what he's doing.
static func knows_where(unit: Unit, other: Unit) -> bool:
	return Flat.distance(unit.global_position, other.global_position) < KNOWN_NEAR \
			or unit.perception.has_line_of_sight(unit.eye_position(), other.eye_position())


## What it costs this unit to cover `point` from where he is, in metres: the
## distance, and a teammate in the way.
static func angle_cost(unit: Unit, point: Vector3) -> float:
	return Flat.distance(unit.global_position, point) + (IN_THE_WAY if unit.weapon.friend_in_line(point) else 0.0)


## The unit covers `point` clearly better from where he is than `other` does.
static func better_angle(unit: Unit, other: Unit, point: Vector3) -> bool:
	return angle_cost(unit, point) * BETTER_BY < angle_cost(other, point)


## He picked this spot and his gun is really on it, or he's still coming round
## to it. Picking an angle isn't covering it: a task can keep his eyes elsewhere
## (working the door, walking to a body), and a man who's hit, winded, stunned or
## on the floor covers nothing.
func _on_it(other: Unit, point: Vector3) -> bool:
	if other.is_dead or other.is_down() or other.is_stunned() or other.wounds.is_grounded() or other.is_tied_up():
		return false
	return other.is_facing(point, ON_IT) or other.time - float(_held_since.get(other, -INF)) < TURNING


## The nearest place in `room` for `unit` to cover a doorway from, or INF. Where
## it stands is fine if it has the line. `taken` are spots others are using.
func post(unit: Unit, doorway: Doorway, room: Room, taken: Array[Vector3]) -> Vector3:
	var doorways := unit.get_tree().get_nodes_in_group(&"doorways")
	var best := Vector3.INF
	var best_cost := INF
	for ring in 5:
		for step in (1 if ring == 0 else 10):
			var wanted := unit.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * step / 10.0) * ring
			var point := Nav.floor_at(unit, wanted)
			if point == Vector3.INF:
				continue
			var distance := Flat.distance(point, doorway.global_position)
			if distance < POST_NEAR or distance > POST_FAR \
					or not room.contains_point(point + Vector3.UP * 0.2) \
					or taken.any(func(spot: Vector3) -> bool: return Flat.distance(spot, point) < 1.0) \
					or doorways.any(func(door: Doorway) -> bool: return door.in_funnel(point, POST_DOOR_CLEAR)) \
					or not sees_door(unit, point + Vector3.UP * Unit.EYE_HEIGHT, doorway):
				continue
			var out := point - doorway.global_position
			out.y = 0.0
			var off := rad_to_deg(out.angle_to(doorway.normal()))
			var cost := float(ring) + (1.5 if minf(off, 180.0 - off) < FRONT_DEGREES else 0.0)
			if cost < best_cost:
				best_cost = cost
				best = point
		if best_cost <= ring:
			break
	return best


## The nearest place to cover `spot` from: in a line of sight, out of doorways and
## not on top of a teammate. Where the unit stands if that will do, else within
## `reach` (m). INF if there's nowhere.
func stand(unit: Unit, spot: Vector3, reach: float) -> Vector3:
	var doorways := unit.get_tree().get_nodes_in_group(&"doorways")
	var mates := unit.teammates()
	var room := unit.room_at()
	for ring in ceili(reach / 0.7) + 1:
		var best := Vector3.INF
		for step in (1 if ring == 0 else 10):
			var wanted := unit.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * step / 10.0) * ring * 0.7
			var point := Nav.floor_at(unit, wanted)
			if point == Vector3.INF or ring > 0 and unit.room_at(point) != room \
					or not unit.perception.has_line_of_sight(point + Vector3.UP * Unit.EYE_HEIGHT, spot + Vector3.UP * 1.2) \
					or doorways.any(func(door: Doorway) -> bool: return Flat.distance(door.global_position, point) < DOOR_CLEAR) \
					or mates.any(func(mate: Unit) -> bool: return _place_of(mate, point) < ELBOW_ROOM):
				continue
			if best == Vector3.INF or Flat.distance(point, spot) > Flat.distance(best, spot):
				best = point
		if best != Vector3.INF:
			return best
	return Vector3.INF


## How near (m) a teammate is to `point`, or will be once he's where he's going.
func _place_of(mate: Unit, point: Vector3) -> float:
	var going: Vector3 = mate.cqb_task.get("point", mate.global_position)
	return minf(Flat.distance(mate.global_position, point), Flat.distance(going, point))


# --- Where to stand -------------------------------------------------------------

## Where trouble for the team could come from near `unit`, for choosing where to
## stand: [{ point, weight }], worst first. Unlike what he aims at (_dangers) it
## doesn't depend on what he can see from where he is: doors into unchecked
## rooms, unchecked floor (in patches), an enemy who dropped out of sight, all
## within his notice range. Each is worth more for every teammate it has a line
## to (EXPOSED_MIN..MAX by Tactics): covering the team, not just a door.
func team_threats(unit: Unit) -> Array[Dictionary]:
	var here := unit.global_position
	var notice := notice_range(unit)
	var cqb := CqbCoordinator.of(unit)
	var found: Array[Dictionary] = []
	for doorway: Doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
		if Flat.distance(here, doorway.global_position) > notice or not leads_to_danger(doorway, here):
			continue
		var weight := SHUT_DOOR if doorway.has_closed_door() else OPEN_DOOR
		if cqb and cqb.is_handling(doorway):
			weight *= HANDLED_DOOR
		found.append({point = doorway.global_position + Vector3.UP * 1.2, weight = weight})
	for patch in _map.unchecked_patches(here, notice):
		found.append({point = patch.point, weight = FLOOR * clampf(SMALLEST + 0.1 * patch.size, SMALLEST, LARGEST)})
	var contact := unit.perception.latest_unseen_contact()
	if contact and contact.unit.is_threat() and Flat.distance(here, contact.last_position) < CONTACT_RANGE:
		found.append({point = contact.last_position + Vector3.UP * 1.2,
				weight = FRESH_CONTACT if unit.time - contact.last_seen < FRESH else OLD_CONTACT})
	var exposed := lerpf(EXPOSED_MIN, EXPOSED_MAX, clampf(unit.data.tactics / 100.0, 0.0, 1.0))
	var mates := unit.teammates().filter(func(mate: Unit) -> bool: return not mate.is_down())
	var grid := TacticalGrid.of(unit)
	for threat in found:
		var seen := 0
		for mate: Unit in mates:
			if _line(unit, grid, threat.point, mate.global_position):
				seen += 1
		threat.weight *= 1.0 + exposed * seen
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.weight > b.weight)
	return found.slice(0, THREATS_MAX)


## How well a man standing at `at` covers `threats` (team_threats): the best one
## he'd have a line to, and ALSO_SEEN of each other, a little less far off and
## much less if a teammate already has it. { value, threat (the main one, or INF) }.
func post_value(unit: Unit, at: Vector3, threats: Array[Dictionary]) -> Dictionary:
	var grid := TacticalGrid.of(unit)
	var shared := lerpf(SHARED_MIN, SHARED_MAX, clampf(unit.data.tactics / 100.0, 0.0, 1.0))
	var best := 0.0
	var total := 0.0
	var main := Vector3.INF
	for threat in threats:
		var point: Vector3 = threat.point
		if not _line(unit, grid, point, at):
			continue
		var worth: float = threat.weight / (1.0 + Flat.distance(at, point) / HALF_AT)
		if _covered_by_other(unit, point) or _posted_by_other(unit, point):
			worth *= shared
		total += worth
		if worth > best:
			best = worth
			main = point
	return {value = best + ALSO_SEEN * (total - best), threat = main}


## A line between a threat at `point` and a man standing at `at` (eyes up): off
## the shared grid's cached views (TacticalGrid.sees), or one ray without it.
static func _line(unit: Unit, grid: TacticalGrid, point: Vector3, at: Vector3) -> bool:
	if grid and grid.is_built():
		return grid.sees(point, at)
	return unit.perception.has_line_of_sight(point, at + Vector3.UP * Unit.EYE_HEIGHT)


## The most post_value could give at `at`: every threat in sight, none shared.
func _post_bound(at: Vector3, threats: Array[Dictionary]) -> float:
	var best := 0.0
	var total := 0.0
	for threat in threats:
		var worth: float = threat.weight / (1.0 + Flat.distance(at, threat.point) / HALF_AT)
		total += worth
		best = maxf(best, worth)
	return best + ALSO_SEEN * (total - best)


## The best place within `reach` (m) of `around` for `unit` to cover the team from
## (post_value, less POST_WALK a metre from where he is): { point, value, threat,
## here (what where he stands is worth) }, or {} with nothing to cover. Only
## checked floor, out of every doorway's funnel, clear of teammates and where
## they're going, and out of their lines of fire; with `must_see`, a spot with
## a line to that too (the suspect he's covering).
func best_post(unit: Unit, around: Vector3, reach: float, must_see := Vector3.INF) -> Dictionary:
	var threats := team_threats(unit)
	if threats.is_empty():
		return {}
	var doorways := unit.get_tree().get_nodes_in_group(&"doorways")
	var mates := unit.teammates()
	var here := {value = 0.0, threat = Vector3.INF}
	if _post_ok(unit, unit.global_position, doorways, mates, must_see):
		here = post_value(unit, unit.global_position, threats)
	var best := {point = unit.global_position, value = here.value, threat = here.threat}
	for ring in ceili(reach / POST_STEP) + 1:
		for step in (1 if ring == 0 else POST_DIRECTIONS):
			var wanted := around + Vector3.FORWARD.rotated(Vector3.UP, TAU * step / POST_DIRECTIONS) * ring * POST_STEP
			var point := Nav.floor_at(unit, wanted)
			if point == Vector3.INF:
				continue
			var walk := Flat.distance(point, unit.global_position) * POST_WALK
			# Not worth the rays if it couldn't win seeing everything.
			if _post_bound(point, threats) - walk <= best.value or not _post_ok(unit, point, doorways, mates, must_see):
				continue
			var worth := post_value(unit, point, threats)
			var net: float = worth.value - walk
			if net > best.value:
				best = {point = point, value = net, threat = worth.threat}
	if best.threat == Vector3.INF:
		return {}
	best.here = here.value
	return best


## He's taken up a post for `threat` (INF: none): teammates count it as covered.
func keep_post(unit: Unit, threat: Vector3) -> void:
	if threat == Vector3.INF:
		_posts.erase(unit)
	else:
		_posts[unit] = threat


func _posted_by_other(unit: Unit, point: Vector3) -> bool:
	for other: Unit in _posts:
		if other != unit and is_instance_valid(other) and not other.is_dead and Flat.distance(_posts[other], point) < SAME:
			return true
	return false


func _post_ok(unit: Unit, point: Vector3, doorways: Array, mates: Array[Unit], must_see: Vector3) -> bool:
	for door: Doorway in doorways:
		if door.in_funnel(point, POST_DOOR_CLEAR):
			return false
	for mate in mates:
		if _place_of(mate, point) < ELBOW_ROOM:
			return false
		var aim := mate.perception.angle_point
		if aim != Vector3.INF and Flat.distance(mate.global_position, point) > 0.3:
			var from := Vector2(mate.global_position.x, mate.global_position.z)
			var closest := Geometry2D.get_closest_point_to_segment(Vector2(point.x, point.z), from, Vector2(aim.x, aim.z))
			if closest.distance_to(Vector2(point.x, point.z)) < LANE and closest.distance_to(from) > 0.5:
				return false
	# Not out into floor nobody has seen.
	if not _map.is_checked(point):
		return false
	return must_see == Vector3.INF or unit.perception.has_line_of_sight(point + Vector3.UP * Unit.EYE_HEIGHT, must_see)
