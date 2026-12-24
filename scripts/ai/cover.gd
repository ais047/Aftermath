class_name Cover
extends RefCounted
## Finds a spot near a unit that breaks line of sight to its threats: full
## cover (hides a standing unit) or low cover (hides it kneeling, e.g. behind
## a counter). Samples rings of points on the navmesh and checks each against
## every threat with rays.
##
## Hidden means the whole body: rays go to every place a round is aimed
## (Wounds.height: head, chest, hips, legs, standing or kneeling), and across
## the shoulders, not just to the eyes, so a spot at the very edge of a wall,
## with an arm and half the chest round it, doesn't count. The way there
## counts too: open ground crossed in sight of a threat costs, more the better
## trained the unit (Tactics), so the good ones take the covered way round.

## Ring step and directions per ring.
const STEP := 1.0
const DIRECTIONS := 12
## A spot further than this times its ring radius by path isn't "near".
const MAX_DETOUR := 1.7
## Keep this far from squadmates' spots.
const FRIEND_SPACING := 0.8
## Where on the body must be hidden: [height standing (Wounds.height), how far
## either side of the middle]. Kneeling, the heights are KNEEL of these.
const BODY: Array[Vector2] = [Vector2(1.65, 0.12), Vector2(1.2, 0.24), Vector2(0.95, 0.16), Vector2(0.55, 0.1)]
const KNEEL := 0.68
## Metres of extra cost for each metre of the way there in a threat's sight,
## by Tactics (none to the most), and how often along the way it's checked.
const EXPOSED_COST_LOW := 0.3
const EXPOSED_COST_HIGH := 3.0
const PATH_SAMPLE := 0.8
## Operators also weigh the danger map (TacticalGrid: windows and doors into
## unchecked rooms, enemies seen and last known, nobody covering them): metres a
## weight of danger on the spot costs, and the share of exposed_cost a weighted
## metre of it on the way costs (the threats here are partly in it already).
const SPOT_DANGER := 2.0
const MAP_SHARE := 0.5


## The best spot within `radius` (by nav path) hidden from every threat eye
## position. Returns { point, low } or an empty dictionary if there's none.
static func find(unit: Unit, threats: Array[Vector3], radius: float, toward := Vector3.INF) -> Dictionary:
	if threats.is_empty() or radius < STEP:
		return {}
	var space := unit.get_world_3d().direct_space_state
	var origin := unit.global_position
	var friends := _friend_positions(unit)
	var exposed_cost := lerpf(EXPOSED_COST_LOW, EXPOSED_COST_HIGH, unit.data.tactics / 100.0)
	var grid := TacticalGrid.of(unit) if unit.team == Unit.Team.OPERATORS else null
	if grid and not grid.is_built():
		grid = null
	var best := {}
	var best_cost := INF
	var r := STEP
	while r <= radius + 0.01:
		for i in DIRECTIONS:
			var angle := TAU * (float(i) + 0.5 * fmod(r, 2.0)) / DIRECTIONS
			var wanted := origin + Vector3(cos(angle), 0.0, sin(angle)) * r
			var point := Nav.floor_at(unit, wanted)
			if point == Vector3.INF:
				continue
			if toward != Vector3.INF and point.distance_to(toward) >= origin.distance_to(toward) - STEP * 0.5:
				continue
			if _near_any(point, friends):
				continue
			var cover := _cover_at(space, point, threats)
			if cover < 0:
				continue
			var path := Nav.path(unit, origin, point)
			var length := Flat.path_length(path)
			if path.is_empty() or path[-1].distance_to(point) > 0.3 or length > r * MAX_DETOUR + 0.5:
				continue
			# Full cover beats low cover; nearer beats farther; a covered way
			# there beats a dash across their sights.
			var cost := length + (1.5 if cover == 1 else 0.0) + _exposed_metres(space, path, threats) * exposed_cost
			if grid:
				# A spot a window into an unchecked room looks onto is no cover.
				cost += grid.danger_at(point, grid.for_unit(unit)) * SPOT_DANGER + grid.exposure(path, unit) * exposed_cost * MAP_SHARE
			if cost < best_cost:
				best_cost = cost
				best = {point = point, low = cover == 1}
		if not best.is_empty() and best_cost < r:
			break
		r += STEP
	return best


## How well `point` hides from the threats: 0 full, 1 low (kneeling), -1 exposed.
static func level(unit: Unit, point: Vector3, threats: Array[Vector3]) -> int:
	return _cover_at(unit.get_world_3d().direct_space_state, point, threats)


## 0 = full cover, 1 = low cover (hidden only kneeling), -1 = exposed.
static func _cover_at(space: PhysicsDirectSpaceState3D, point: Vector3, threats: Array[Vector3]) -> int:
	var low := false
	for threat in threats:
		if not _body_hidden(space, threat, point, 1.0):
			if not _body_hidden(space, threat, point, KNEEL):
				return -1
			low = true
	return 1 if low else 0


## Every aimed-at point of a body at `point` (BODY, scaled by `scale` for
## kneeling) is out of `threat`'s line, shoulders and all.
static func _body_hidden(space: PhysicsDirectSpaceState3D, threat: Vector3, point: Vector3, scale: float) -> bool:
	var to := Flat.of(point - threat)
	var side := to.normalized().cross(Vector3.UP) if to.length_squared() > 0.01 else Vector3.RIGHT
	for part in BODY:
		var at := point + Vector3.UP * part.x * scale
		for offset: float in [0.0, -part.y, part.y]:
			if _clear(space, threat, at + side * offset):
				return false
	return true


## Metres of `path` where a threat could see the chest of someone walking it.
static func _exposed_metres(space: PhysicsDirectSpaceState3D, path: PackedVector3Array, threats: Array[Vector3]) -> float:
	var exposed := 0.0
	for k in range(1, path.size()):
		var a := path[k - 1]
		var b := path[k]
		var length := Flat.distance(a, b)
		var samples := maxi(1, ceili(length / PATH_SAMPLE))
		for n in samples:
			var at := a.lerp(b, (n + 0.5) / samples) + Vector3.UP * BODY[1].x
			for threat in threats:
				if _clear(space, threat, at):
					exposed += length / samples
					break
	return exposed


static func _clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, Perception.SIGHT_MASK)
	return space.intersect_ray(query).is_empty()


static func _friend_positions(unit: Unit) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for other in unit.teammates():
		result.append(other.global_position)
	return result


static func _near_any(point: Vector3, positions: Array[Vector3]) -> bool:
	for p in positions:
		if Flat.distance(point, p) < FRIEND_SPACING:
			return true
	return false
