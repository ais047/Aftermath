class_name SafeRoute
## A trained operator's way somewhere that keeps him out of the line of danger
## nobody is covering, read off the shared danger map (TacticalGrid). If the
## plain navmesh path crosses ground an uncovered window, open doorway into an
## unchecked room or last-known enemy position sees, he asks the grid for the
## cheapest way in metres plus exposure (TacticalGrid.path) and takes it if it's
## clearly cheaper (GAIN), not too much longer (MAX_EXTRA, MAX_SHARE), and goes
## through no door the plain way doesn't. Only a man picking his own way
## (`chooses_own_way`): not in a room entry, and in a fire team the leader. Not
## into a room nobody has cleared either: that's an entry, done the entry's way.
##
## So outside he keeps tight to the wall under a window instead of walking
## across its front, and swings wide of an open door rather than past it. A
## danger a teammate has his gun on costs nothing (one only he covers still
## counts: TacticalGrid.for_unit): once it's covered he takes the straight line (Unit replans every ROUTE_EVERY s).
## Tactics sets how much exposure weighs (EXPOSURE_LOW to EXPOSURE_HIGH;
## untrained men take the shortest way), the mission's tempo how much time it's
## worth (TEMPO).

## Metres of walking one weighted metre in view is worth, at Tactics 50 and 100.
const EXPOSURE_LOW := 1.0
const EXPOSURE_HIGH := 3.0
## How much the tempo leaves of that: Deliberate, Dynamic, Active threat.
const TEMPO := [1.0, 0.7, 0.3]
## A detour must be cheaper by this (m), at most this much longer (m), and no
## more than this share longer.
const GAIN := 1.0
const MAX_EXTRA := 8.0
const MAX_SHARE := 0.6
## A doorway this close (m) to a path is on it.
const DOOR_ON_PATH := 0.6


## The way from where `unit` is to `to`, if a safer one is worth it; empty for
## the plain navmesh path. `keep`: the rest of the way he's on now (from where
## he is), kept unless a new one is clearly better, so he doesn't swap routes
## every second look.
static func plan(unit: Unit, to: Vector3, keep := PackedVector3Array()) -> PackedVector3Array:
	var none := PackedVector3Array()
	var weight := weight_of(unit)
	if weight <= 0.0 or not chooses_own_way(unit):
		return none
	var grid := TacticalGrid.of(unit)
	var from := unit.global_position
	if grid == null or not grid.is_built() or Flat.distance(from, to) < 2.0:
		return none
	# Into a room nobody has cleared: that's an entry, and the entry drill (and
	# the man in front) sets the way in, not a detour.
	var room := unit.room_at(to + Vector3.UP * 0.2)
	var clearance := ClearanceMap.of(unit)
	if room and clearance and not clearance.is_clear(room):
		return none
	var straight := Nav.path(unit, from, to)
	if straight.size() < 2:
		return none
	var seen := grid.exposure(straight, unit)
	if seen <= 0.0:
		return none
	var length := Flat.path_length(straight)
	var plain_cost := length + weight * seen
	var doors := _doors_on(unit, straight)
	var best := none
	var best_cost := plain_cost - GAIN
	if keep.size() >= 2 and _fits(unit, keep, length, doors):
		var kept_cost := Flat.path_length(keep) + weight * grid.exposure(keep, unit)
		if kept_cost < best_cost:
			best = keep
			best_cost = kept_cost - GAIN
	var safer := grid.path(from, to, weight, unit)
	if safer.size() >= 2 and _fits(unit, safer, length, doors):
		var safer_cost := Flat.path_length(safer) + weight * grid.exposure(safer, unit)
		if safer_cost < best_cost:
			best = safer
	return best


## Not too much longer than the plain way, and through no other doors.
static func _fits(unit: Unit, way: PackedVector3Array, length: float, doors: Array[Doorway]) -> bool:
	if Flat.path_length(way) - length > minf(MAX_EXTRA, length * MAX_SHARE):
		return false
	return _doors_on(unit, way).all(func(d: Doorway) -> bool: return d in doors)


## He picks his own way: not in a room entry (the stack and the way in are the
## drill's, and the drill's way to a door is already the safe one), and in a
## fire team only the leader (the others walk his trail).
static func chooses_own_way(unit: Unit) -> bool:
	if not unit.cqb_task.is_empty():
		return false
	return unit.fire_team == null or unit.fire_team.leader() == unit


## Metres of walking a weighted metre in view is worth to him (0: never mind).
static func weight_of(unit: Unit) -> float:
	if unit.team != Unit.Team.OPERATORS or not unit.is_trained():
		return 0.0
	var skill := clampf((unit.data.tactics - Unit.TRAINED) / float(100 - Unit.TRAINED), 0.0, 1.0)
	return lerpf(EXPOSURE_LOW, EXPOSURE_HIGH, skill) * float(TEMPO[unit.posture])


## Doorways with a door in them that `path` goes through.
static func _doors_on(unit: Unit, path: PackedVector3Array) -> Array[Doorway]:
	var result: Array[Doorway] = []
	for node in unit.get_tree().get_nodes_in_group(&"doorways"):
		var doorway := node as Doorway
		if doorway.door_node == null:
			continue
		for i in range(1, path.size()):
			var near := Geometry3D.get_closest_point_to_segment(doorway.global_position, path[i - 1], path[i])
			if Flat.distance(near, doorway.global_position) < DOOR_ON_PATH:
				result.append(doorway)
				break
	return result
