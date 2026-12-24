class_name TacticalGrid
extends Node
## The floor as a grid of CELL m cells, and what's dangerous on it: the shared
## picture of the ground that operators read instead of each casting his own rays.
##
## - **Cells** (`build`, once, after the navmesh bake): a cell is floor if the
##   navmesh is within SNAP of its centre (its `point` is that navmesh point).
##   Neighbours (8 ways) are joined if the navmesh runs between them: cells this
##   close can't sit either side of a wall, as the navmesh keeps the agent radius
##   off walls. No rays.
## - **Views**: what a danger can see. A window into an unchecked room, an open
##   doorway into one (from EYE_IN inside it), an enemy in sight or the last
##   place one was known to be. Worked out once per danger, on blocks of
##   VIEW_BLOCK cells, within RANGE, and kept until a door opens (closed doors
##   are the only thing that changes what's seen; `_epoch`) or the enemy moves
##   to another cell. A new danger's view is built at once; a stale one is
##   rebuilt within the frame's budget (VIEWS_PER_FRAME) and used as it was
##   till then, so a door opening or a man running doesn't stall a frame.
## - **Lines** (`sees`): whether a point at chest height has a line to a man
##   standing in a cell, answered from a cached view of that point (one ray per
##   cell within SEE_RANGE, built within the budget; a plain ray till then).
##   What AngleWatch asks hundreds of times a think when choosing where to stand.
## - **The danger map** (`danger`, every EVERY s): each cell's sum of the
##   weights of dangers that see it and that nobody has his gun on
##   (AngleWatch.anyone_on). Right under a window (UNDER) and inside a danger's
##   own room don't count: that's room clearing, not getting past it.
## - **Tactical paths** (`path`): A* over the cells, each step costing its
##   length plus `exposure_weight` times the danger there, smoothed. SafeRoute
##   decides when that's worth walking instead of the plain navmesh path.
##
## For operators: hostiles don't read it. tools/route_test.gd.

const CELL := 0.5
## A cell is floor if the navmesh is this close (m) to its centre, and two are
## joined if it's this close to the point between them.
const SNAP := 0.3
const JOIN := 0.15
## Seconds between danger map updates.
const EVERY := 0.25
## A danger sees this far (m); its view is worked out on blocks this many cells across.
const RANGE := 15.0
const VIEW_BLOCK := 2
const CHEST := 1.2
## The eye behind a window or doorway: this high, this far into the room.
const EYE_HEIGHT := 1.6
const EYE_IN := 0.8
## Tucked in under a window (this close to its wall, m) nobody inside sees him;
## nor along the wall at a shallower angle than WINDOW_FRONT.
const UNDER := 0.8
## Weights: a window, an open doorway, a place an enemy was last known.
const WINDOW := 1.0
const DOOR := 1.2
const CONTACT := 2.0
## Seconds an unseen contact still counts.
const CONTACT_MEMORY := 20.0
## Views rebuilt (or built for `sees`) a frame at most.
const VIEWS_PER_FRAME := 1
## How far `sees` answers from a view (m); views kept at most.
const SEE_RANGE := 10.0
const SEE_VIEWS_MAX := 200
## A path search looks this far (m) beyond the box round both ends, and gives up after this many cells.
const SEARCH_MARGIN := 8.0
const SEARCH_MAX := 9000
## Weighted metres a smoothed line may be in view beyond the cells it replaces.
const SMOOTH_SLACK := 0.2

var origin := Vector3.ZERO
var width := 0
var depth := 0
## Per cell: its navmesh point (INF: not floor), and its joined neighbours.
var points := PackedVector3Array()
var links: Array[PackedInt32Array] = []
## Per cell: the weight of uncovered dangers that see it.
var danger := PackedFloat32Array()
## The dangers counted in the last update: {key, at, weight, view}.
var active: Array[Dictionary] = []
## Dangers someone has his gun on, left out of the map: {key, at, weight, view}.
var covered: Array[Dictionary] = []
## Per unit, this update: the map with what only he covers put back (`for_unit`).
var _own := {}

var _views := {}
## `sees` views: key -> {epoch, seen (a byte per cell)}.
var _eye_views := {}
var _budget := VIEWS_PER_FRAME
var _epoch := 0
var _next := 0.0
var _clock := 0.0
var _built := false


static func of(node: Node) -> TacticalGrid:
	return node.get_tree().get_first_node_in_group(&"tactical_grid") as TacticalGrid


func _ready() -> void:
	add_to_group(&"tactical_grid")


## Lays the grid over the navmesh's floor. Call after the bake (and after the
## doors go in, to hear them open).
func build(map: RID, region: NavigationRegion3D) -> void:
	var low := Vector3(INF, 0.0, INF)
	var high := Vector3(-INF, 0.0, -INF)
	for v in region.navigation_mesh.get_vertices():
		var at := region.global_transform * v
		low = Vector3(minf(low.x, at.x), 0.0, minf(low.z, at.z))
		high = Vector3(maxf(high.x, at.x), 0.0, maxf(high.z, at.z))
	if low.x == INF:
		return
	origin = low
	width = int(ceil((high.x - low.x) / CELL)) + 1
	depth = int(ceil((high.z - low.z) / CELL)) + 1
	points.resize(width * depth)
	links.resize(width * depth)
	danger.resize(width * depth)
	for z in depth:
		for x in width:
			var centre := origin + Vector3(x * CELL, 0.0, z * CELL)
			var probe := NavigationServer3D.map_get_closest_point(map, centre + Vector3.UP * 0.5)
			points[z * width + x] = probe if Flat.distance(probe, centre) <= SNAP else Vector3.INF
	# Each pair once: east, south, south-east, south-west.
	for i in points.size():
		links[i] = PackedInt32Array()
	for z in depth:
		for x in width:
			var i := z * width + x
			if points[i] == Vector3.INF:
				continue
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
				var nx := x + step.x
				var nz := z + step.y
				if nx < 0 or nx >= width or nz >= depth:
					continue
				var j := nz * width + nx
				if points[j] == Vector3.INF or Flat.distance(points[i], points[j]) > CELL * 2.0:
					continue
				var middle := (points[i] + points[j]) * 0.5
				if Flat.distance(NavigationServer3D.map_get_closest_point(map, middle + Vector3.UP * 0.5), middle) > JOIN:
					continue
				links[i].append(j)
				links[j].append(i)
	for node in get_tree().get_nodes_in_group(&"doorways"):
		var doorway := node as Doorway
		if doorway.door_node:
			doorway.door_node.opened.connect(func(_method: Breach.Method) -> void: _epoch += 1)
	_built = true


func is_built() -> bool:
	return _built


## The cell at `point` (-1: off the grid).
func cell_at(point: Vector3) -> int:
	var x := roundi((point.x - origin.x) / CELL)
	var z := roundi((point.z - origin.z) / CELL)
	if x < 0 or z < 0 or x >= width or z >= depth:
		return -1
	return z * width + x


## The nearest floor cell to `point` within a couple of cells (-1: none).
func floor_cell(point: Vector3) -> int:
	var here := cell_at(point)
	if here >= 0 and points[here] != Vector3.INF:
		return here
	var best := -1
	var best_distance := INF
	var x := roundi((point.x - origin.x) / CELL)
	var z := roundi((point.z - origin.z) / CELL)
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var cx := x + dx
			var cz := z + dz
			if cx < 0 or cz < 0 or cx >= width or cz >= depth:
				continue
			var i := cz * width + cx
			if points[i] != Vector3.INF and Flat.distance(points[i], point) < best_distance:
				best = i
				best_distance = Flat.distance(points[i], point)
	return best


## The danger at `point` (0 off the floor), on `map` (the danger map by default).
func danger_at(point: Vector3, map := PackedFloat32Array()) -> float:
	var i := cell_at(point)
	if i < 0:
		return 0.0
	return map[i] if not map.is_empty() else danger[i]


func _physics_process(delta: float) -> void:
	_clock += delta
	_budget = VIEWS_PER_FRAME
	if not _built or _clock < _next:
		return
	_next = _clock + EVERY
	update()


## Rebuilds the danger map from the dangers now in play.
func update() -> void:
	danger.fill(0.0)
	active.clear()
	covered.clear()
	_own.clear()
	var clearance := ClearanceMap.of(self)
	if clearance == null:
		return
	var angles := clearance.angles
	for source in _sources(clearance):
		source.view = _view(source)
		if angles.anyone_on(source.at):
			covered.append(source)
			continue
		for i in source.view:
			danger[i] += source.weight
		active.append(source)


## The map as `unit` should read it for his own way: a danger only he has his
## gun on counts, since he can't keep it there while he walks somewhere else.
func for_unit(unit: Unit) -> PackedFloat32Array:
	if unit == null:
		return danger
	if _own.has(unit):
		return _own[unit]
	var result := danger
	var clearance := ClearanceMap.of(self)
	var copied := false
	for source in covered:
		if clearance and not clearance.angles.someone_else_on(unit, source.at):
			if not copied:
				result = danger.duplicate()
				copied = true
			for i: int in source.view:
				result[i] += source.weight
	_own[unit] = result
	return result


## Every danger there is now: {key, eye, at, weight, wall (a window's outward
## normal or ZERO), room (the danger's own room, or null)}.
func _sources(clearance: ClearanceMap) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var rooms := get_tree().get_nodes_in_group(&"rooms")
	for node in get_tree().get_nodes_in_group(&"windows"):
		var window := node as Node3D
		var out := Flat.of(window.global_basis.z).normalized()
		for facing: Vector3 in [out, -out]:
			var room := Room.find_at(rooms, window.global_position - facing * 0.6 + Vector3.UP * 0.2)
			if room == null or clearance.is_clear(room):
				continue
			result.append({key = [window, facing], eye = window.global_position + facing * 0.05 + Vector3.UP * EYE_HEIGHT,
					at = window.global_position + facing * 0.2, weight = WINDOW, wall = facing, room = room})
	for node in get_tree().get_nodes_in_group(&"doorways"):
		var doorway := node as Doorway
		if doorway.has_closed_door():
			continue
		for side: float in [1.0, -1.0]:
			var room := doorway.room_on_side(side)
			if room == null or clearance.is_clear(room):
				continue
			result.append({key = [doorway, side], eye = doorway.global_position + doorway.normal() * side * EYE_IN + Vector3.UP * EYE_HEIGHT,
					at = doorway.global_position, weight = DOOR, wall = Vector3.ZERO, room = room})
	# Enemies: where one is if someone of ours can see him, else where he was
	# last known to be. One each, keyed by the man.
	var placed := {}
	for unit: Unit in get_tree().get_nodes_in_group(&"units"):
		if unit.team != Unit.Team.OPERATORS or unit.is_dead:
			continue
		for contact: Perception.Contact in unit.perception.contacts.values():
			var enemy := contact.unit
			if not is_instance_valid(enemy) or not enemy.is_threat() or enemy.is_down() or enemy.is_held() \
					or not contact.visible and unit.time - contact.last_seen > CONTACT_MEMORY:
				continue
			var at := enemy.global_position if contact.visible else contact.last_position
			var known: Dictionary = placed.get(enemy, {})
			if not known.is_empty() and (known.seen or not contact.visible):
				continue
			placed[enemy] = {seen = contact.visible, at = at}
	for enemy: Unit in placed:
		var at: Vector3 = placed[enemy].at
		result.append({key = ["enemy", enemy.get_instance_id()], eye = at + Vector3.UP * EYE_HEIGHT,
				at = at, weight = CONTACT, wall = Vector3.ZERO, room = null})
	return result


## The floor cells `source` sees: worked out once, rebuilt within the budget
## once a door opens or the danger moves to another cell (till then the old one).
func _view(source: Dictionary) -> PackedInt32Array:
	var key := str(source.key)
	var eye: Vector3 = source.eye
	var at := cell_at(eye)
	var kept: Dictionary = _views.get(key, {})
	if not kept.is_empty() and kept.epoch == _epoch and kept.at == at:
		return kept.cells
	if not kept.is_empty():
		if _budget <= 0:
			return kept.cells
		_budget -= 1
	var cells := _build_view(eye, source.wall, source.room)
	_views[key] = {epoch = _epoch, at = at, cells = cells}
	return cells


func _build_view(eye: Vector3, wall: Vector3, room: Room) -> PackedInt32Array:
	var cells := PackedInt32Array()
	var space := get_viewport().world_3d.direct_space_state
	var reach := int(ceil(RANGE / CELL))
	var cx := roundi((eye.x - origin.x) / CELL)
	var cz := roundi((eye.z - origin.z) / CELL)
	var x0 := cx - reach - posmod(cx - reach, VIEW_BLOCK)
	var z0 := cz - reach - posmod(cz - reach, VIEW_BLOCK)
	for bz in range(z0, cz + reach + 1, VIEW_BLOCK):
		for bx in range(x0, cx + reach + 1, VIEW_BLOCK):
			# The block's floor cells; the ray goes to the first one's chest.
			var members := PackedInt32Array()
			for dz in VIEW_BLOCK:
				for dx in VIEW_BLOCK:
					var x := bx + dx
					var z := bz + dz
					if x < 0 or z < 0 or x >= width or z >= depth:
						continue
					var i := z * width + x
					var point := points[i]
					if point == Vector3.INF or Flat.distance(point, eye) > RANGE:
						continue
					if wall != Vector3.ZERO:
						var away := Flat.of(point - eye)
						if away.dot(wall) < UNDER or away.normalized().dot(wall) < AngleWatch.WINDOW_FRONT:
							continue
					members.append(i)
			if members.is_empty():
				continue
			var target := points[members[0]] + Vector3.UP * CHEST
			var query := PhysicsRayQueryParameters3D.create(eye, target, Perception.SIGHT_MASK)
			if not space.intersect_ray(query).is_empty():
				continue
			for i in members:
				if room and Room.find_at([room], points[i] + Vector3.UP * 0.2) != null:
					continue
				cells.append(i)
	return cells


## Whether someone standing at `point` (eyes up) and someone at `from` (a
## danger, chest or eye height) have a line on each other, off the cached view
## of `from` when there is one; otherwise one ray.
func sees(from: Vector3, point: Vector3) -> bool:
	var target := cell_at(point)
	if not _built or target < 0 or points[target] == Vector3.INF or Flat.distance(from, point) > SEE_RANGE:
		return _ray(from, point + Vector3.UP * Unit.EYE_HEIGHT)
	var key := "%d:%d" % [cell_at(from), roundi(from.y * 4.0)]
	var kept: Dictionary = _eye_views.get(key, {})
	if kept.is_empty() or kept.epoch != _epoch:
		if _budget <= 0:
			return _ray(from, point + Vector3.UP * Unit.EYE_HEIGHT)
		_budget -= 1
		if _eye_views.size() >= SEE_VIEWS_MAX:
			_eye_views.clear()
		kept = {epoch = _epoch, seen = _build_seen(from)}
		_eye_views[key] = kept
	return kept.seen[target] == 1


## A byte per cell: 1 if a man standing in it has a line to `from`.
func _build_seen(from: Vector3) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(points.size())
	var reach := int(ceil(SEE_RANGE / CELL))
	var cx := roundi((from.x - origin.x) / CELL)
	var cz := roundi((from.z - origin.z) / CELL)
	for z in range(maxi(0, cz - reach), mini(depth, cz + reach + 1)):
		for x in range(maxi(0, cx - reach), mini(width, cx + reach + 1)):
			var i := z * width + x
			var point := points[i]
			if point != Vector3.INF and Flat.distance(point, from) <= SEE_RANGE and _ray(from, point + Vector3.UP * Unit.EYE_HEIGHT):
				seen[i] = 1
	return seen


func _ray(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, Perception.SIGHT_MASK)
	return get_viewport().world_3d.direct_space_state.intersect_ray(query).is_empty()


## The weighted metres of `path` (its first `ahead` m) in view of uncovered
## danger, as `unit` reads the map (for_unit) or as it is.
func exposure(path: PackedVector3Array, unit: Unit = null, ahead := INF) -> float:
	var map := for_unit(unit)
	var total := 0.0
	var walked := 0.0
	var step := CELL * 0.5
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var length := Flat.distance(a, b)
		var t := 0.0
		while t < length and walked < ahead:
			total += danger_at(a.lerp(b, t / length), map) * step
			t += step
			walked += step
	return total


## The cheapest way from `from` to `to` over the cells, each metre costing 1
## plus `weight` times the danger there (as `unit` reads it); smoothed. Empty
## if there's none.
func path(from: Vector3, to: Vector3, weight: float, unit: Unit = null) -> PackedVector3Array:
	var map := for_unit(unit)
	var start := floor_cell(from)
	var goal := floor_cell(to)
	if start < 0 or goal < 0:
		return PackedVector3Array()
	var low := Vector2(minf(from.x, to.x) - SEARCH_MARGIN, minf(from.z, to.z) - SEARCH_MARGIN)
	var high := Vector2(maxf(from.x, to.x) + SEARCH_MARGIN, maxf(from.z, to.z) + SEARCH_MARGIN)
	var cost := {start: 0.0}
	var came := {}
	var open := _Heap.new()
	open.push(start, Flat.distance(points[start], points[goal]))
	var done := {}
	var expanded := 0
	while not open.is_empty():
		var i := open.pop()
		if i == goal:
			break
		if done.has(i):
			continue
		done[i] = true
		expanded += 1
		if expanded > SEARCH_MAX:
			return PackedVector3Array()
		var here := points[i]
		for j in links[i]:
			var there := points[j]
			if there.x < low.x or there.x > high.x or there.z < low.y or there.z > high.y or done.has(j):
				continue
			var step := Flat.distance(here, there)
			var g: float = cost[i] + step * (1.0 + weight * (map[i] + map[j]) * 0.5)
			if g < cost.get(j, INF):
				cost[j] = g
				came[j] = i
				open.push(j, g + Flat.distance(there, points[goal]))
	if not came.has(goal) and start != goal:
		return PackedVector3Array()
	var cells := PackedInt32Array([goal])
	while cells[-1] != start:
		cells.append(came[cells[-1]])
	cells.reverse()
	return _smooth(from, to, cells, map)


## Straight lines where they're as safe: from each point, on to the furthest
## cell the line reaches over floor in view no more (weighted metres) than the
## run of cells it replaces.
func _smooth(from: Vector3, to: Vector3, cells: PackedInt32Array, danger_map: PackedFloat32Array) -> PackedVector3Array:
	var map := get_viewport().world_3d.navigation_map
	# Weighted metres in view along the cells, from the first to each.
	var chain := PackedFloat32Array([0.0])
	for k in range(1, cells.size()):
		var a := cells[k - 1]
		var b := cells[k]
		chain.append(chain[-1] + Flat.distance(points[a], points[b]) * (danger_map[a] + danger_map[b]) * 0.5)
	var result := PackedVector3Array([from])
	var i := 0
	while i < cells.size() - 1:
		var best := i + 1
		for j in range(i + 1, mini(cells.size(), i + 40)):
			if _straight_ok(map, result[-1], points[cells[j]], chain[j] - chain[i] + SMOOTH_SLACK, danger_map):
				best = j
		result.append(points[cells[best]])
		i = best
	result[-1] = to if Flat.distance(result[-1], to) < CELL * 2.0 else result[-1]
	if Flat.distance(result[-1], to) > 0.05:
		result.append(to)
	return result


## A straight walk from `a` to `b` stays on the floor and in view no more than `allowed` weighted metres.
func _straight_ok(map: RID, a: Vector3, b: Vector3, allowed: float, danger_map: PackedFloat32Array) -> bool:
	var length := Flat.distance(a, b)
	var step := CELL * 0.5
	var seen := 0.0
	var t := 0.0
	while t <= length:
		var point := a.lerp(b, t / length) if length > 0.0 else a
		if Flat.distance(NavigationServer3D.map_get_closest_point(map, point + Vector3.UP * 0.5), point) > JOIN:
			return false
		seen += danger_at(point, danger_map) * step
		if seen > allowed:
			return false
		t += step
	return true


## A binary min-heap of cells by priority, for the path search.
class _Heap:
	var _items: Array[int] = []
	var _keys: Array[float] = []

	func is_empty() -> bool:
		return _items.is_empty()

	func push(item: int, key: float) -> void:
		_items.append(item)
		_keys.append(key)
		var i := _items.size() - 1
		while i > 0:
			var parent := (i - 1) >> 1
			if _keys[parent] <= _keys[i]:
				break
			_swap(i, parent)
			i = parent

	func pop() -> int:
		var top := _items[0]
		var last := _items.size() - 1
		_swap(0, last)
		_items.pop_back()
		_keys.pop_back()
		var i := 0
		while true:
			var left := i * 2 + 1
			var right := left + 1
			var smallest := i
			if left < _items.size() and _keys[left] < _keys[smallest]:
				smallest = left
			if right < _items.size() and _keys[right] < _keys[smallest]:
				smallest = right
			if smallest == i:
				break
			_swap(i, smallest)
			i = smallest
		return top

	func _swap(a: int, b: int) -> void:
		var item := _items[a]
		_items[a] = _items[b]
		_items[b] = item
		var key := _keys[a]
		_keys[a] = _keys[b]
		_keys[b] = key
