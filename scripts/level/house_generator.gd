class_name HouseGenerator
extends RefCounted
## Makes a house from a HouseBlueprints plan: rolls its proportions, then the
## doors between rooms, the outside doors, windows, furniture by room kind,
## where people can be found inside (hide spots in corners of the private
## rooms), where the squad lines up at the front door, and a yard with a car,
## bins and trees for cover. All from one seed, so a house can be kept across
## runs.
##
## generate() only works out the house (a Dictionary, tested on its own);
## build_into() puts it in a mission's Level, before the navmesh bake.

## Half the thickness of a wall piece (scenes/props/walls: 0.24 m).
const WALL_HALF := 0.12
const DOOR_WIDTH := 1.6
const FRONT_DOOR_WIDTH := 1.8
## An open passage (living room to hall) is as wide as the wall allows, up to this.
const OPEN_WIDTH := 2.6
const OPEN_MIN := 1.8
const WINDOW_WIDTH := 2.0
## Wall left at each end of a door, so it doesn't open onto a corner.
const DOOR_END_GAP := 0.5
## Kept clear of furniture in front of a door, on each side (agents are 0.4 m
## across; this leaves room to stack and turn).
const KEEP_CLEAR := 1.6
## Gap between openings on the same wall.
const OPENING_GAP := 0.6
## Smallest room, and smallest hall, across.
const MIN_ROOM := 3.0
const MIN_HALL := 2.4
## Rolls of a plan's proportions before falling back to the middle of every range.
const ATTEMPTS := 40
## Coordinates are snapped to this, so shared walls line up exactly.
const SNAP := 0.1
## Where the squad starts: this far out from the front door.
const STANDOFF := 7.0
## Furniture placed in the middle of a room keeps this far from the walls.
const FREE_GAP := 1.0
## Where someone can stand: this far from walls and furniture, this far apart.
const SPOT_RADIUS := 0.45
const SPOT_SPACING := 1.6
## Always at least this many places to find someone (the setup allows 7).
const MIN_SPOTS := 9
## Kinds of room whose corners are hiding places (Mission sorts hide spots
## first for fugitives).
const HIDE_KINDS: Array[String] = ["bedroom", "bathroom", "laundry", "garage", "stash"]
const WALL_STYLES: Array[String] = ["siding", "siding", "brick", "block"]
## The play area: the MOUT scene's ground.
const GROUND := Rect2(-32, -26, 76, 52)

## What goes in each kind of room, in order of importance: [scene under
## scenes/props (or a list to pick one from), chance]. Each prop's own
## placement (wall, corner, middle) decides where it goes.
const FURNISH := {
	"living": [["living/sofa", 1.0], ["living/tv_stand", 0.9], ["living/armchair", 0.7],
		["living/coffee_table", 0.8], ["living/bookcase", 0.5], ["living/floor_lamp", 0.5], ["living/armchair", 0.3]],
	"kitchen": [["kitchen/counter", 1.0], ["kitchen/stove", 1.0], ["kitchen/fridge", 1.0], ["kitchen/counter", 0.8],
		["kitchen/corner_counter", 0.5], ["kitchen/dining_table", 0.6], ["kitchen/island", 0.3]],
	"dining": [["kitchen/dining_table", 1.0], ["living/bookcase", 0.5], ["kitchen/counter", 0.4]],
	"bedroom": [[["bedroom/double_bed", "bedroom/single_bed", "bedroom/double_bed"], 1.0], ["bedroom/nightstand", 0.8],
		["bedroom/wardrobe", 0.7], ["bedroom/dresser", 0.6], ["clutter/clothes_pile", 0.4], ["bedroom/nightstand", 0.4]],
	"bathroom": [["bathroom/toilet", 1.0], ["bathroom/vanity", 1.0], [["bathroom/bathtub", "bathroom/shower_stall"], 0.9]],
	"laundry": [["bathroom/washer", 1.0], ["bathroom/dryer", 0.9], ["clutter/clothes_pile", 0.5]],
	"garage": [["workshop/workbench", 1.0], ["workshop/parts_shelf", 0.8], ["workshop/tool_chest", 0.7],
		["workshop/tyre_stack", 0.6], ["workshop/oil_drum", 0.5], ["yard/wheelie_bin", 0.5]],
	"stash": [["stash/cook_table", 1.0], ["stash/stacked_boxes", 1.0], ["stash/stacked_boxes", 0.7],
		["clutter/bottles", 0.6], ["clutter/rubbish_bags", 0.6], ["bedroom/mattress", 0.5]],
	"hall": [],
}
const CHAIR := "kitchen/dining_chair"

## Footprint, placement and clearance of each prop scene, read once.
static var _meta := {}


## Works out a house of `size` (HouseBlueprints.Size) from `seed_value`. With
## `stash` (a raid on a hostile house) one bedroom is a drug stash and some
## windows are boarded. Returns {blueprint, size, plan (BuildingData), bounds,
## furniture [{scene, position, yaw}], hostile_spots [{position, yaw, hide,
## room}], operator_spots [{position, yaw}], front (door position)}.
static func generate(seed_value: int, size: int, stash := false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var plans := HouseBlueprints.of_size(size)
	var blueprint: Dictionary = plans[rng.randi() % plans.size()]
	var house := generate_from(blueprint, rng, stash)
	if not house.is_empty():
		house.size = size
	return house


static func generate_from(blueprint: Dictionary, rng: RandomNumberGenerator, stash := false, middle := false) -> Dictionary:
	var layout := {}
	for attempt in (1 if middle else ATTEMPTS):
		layout = _layout(blueprint, rng, middle)
		if not layout.is_empty():
			break
	if layout.is_empty() and not middle:
		layout = _layout(blueprint, rng, true)
	if layout.is_empty():
		push_error("House plan %s doesn't fit together." % blueprint.name)
		return {}
	var leaves: Dictionary = layout.leaves
	if stash:
		var bedrooms: Array = leaves.keys().filter(func(id: String) -> bool: return leaves[id].room == "bedroom")
		if not bedrooms.is_empty():
			var id: String = bedrooms[rng.randi() % bedrooms.size()]
			leaves[id].room = "stash"
			leaves[id].name = "Stash room"
	var openings: Array = layout.openings
	_add_windows(leaves, openings, rng, stash)
	var plan := BuildingData.new()
	plan.wall_style = WALL_STYLES[rng.randi() % WALL_STYLES.size()]
	plan.inside = "drywall"
	for id: String in leaves:
		var leaf: Dictionary = leaves[id]
		if leaf.room == "":
			continue
		plan.rooms.append({name = leaf.name, kind = leaf.room, rect = leaf.rect, hallway = leaf.room == "hall"})
	for gap: Dictionary in openings:
		plan.openings.append({position = gap.position, width = gap.width, kind = gap.kind, vertical = gap.axis == 0})
	var furniture: Array = []
	var solids: Array[Rect2] = []
	var spots: Array = []
	for id: String in leaves:
		var leaf: Dictionary = leaves[id]
		if leaf.room == "":
			continue
		var keep := _keepouts(id, openings)
		_furnish(leaf, keep, rng, furniture, solids)
	for round_ in 3:
		for id: String in leaves:
			var leaf: Dictionary = leaves[id]
			if leaf.room == "":
				continue
			var rect: Rect2 = leaf.rect
			var wanted := 1 if leaf.room in ["hall", "garage"] else clampi(1 + int(rect.get_area() / 30.0), 1, 3)
			_find_spots(id, leaf, wanted + round_, _keepouts(id, openings), openings, solids, spots, rng)
		if spots.size() >= MIN_SPOTS:
			break
	var front: Dictionary = layout.front
	var bounds: Rect2 = layout.bounds
	var operator_spots := _operator_spots(front)
	_add_yard(bounds, openings, front, rng, furniture)
	return {
		blueprint = blueprint.name, plan = plan, bounds = bounds,
		furniture = furniture, hostile_spots = spots, operator_spots = operator_spots,
		front = Vector3(front.position.x, 0, front.position.y),
	}


## Swaps the Level's building and props (all but the Ground) for the house,
## and the scene's spawn spots for its own. Call before the navmesh bake.
static func build_into(house: Dictionary, level: Node3D, operator_spawns: Node3D, hostile_spawns: Node3D) -> void:
	for child in level.get_children():
		if child.name != "Ground":
			level.remove_child(child)
			child.queue_free()
	var building := BuildingBuilder.new()
	building.name = "House"
	building.plan = house.plan
	level.add_child(building)
	for item: Dictionary in house.furniture:
		var prop: Node3D = load("res://scenes/props/%s.tscn" % item.scene).instantiate()
		prop.position = item.position
		prop.rotation.y = item.yaw
		level.add_child(prop)
	_replace_markers(operator_spawns, house.operator_spots)
	_replace_markers(hostile_spawns, house.hostile_spots)


static func _replace_markers(parent: Node3D, spots: Array) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
	for i in spots.size():
		var spot: Dictionary = spots[i]
		var marker := Marker3D.new()
		marker.name = "Point%d" % i
		marker.position = spot.position
		marker.rotation.y = spot.yaw
		if spot.get("hide", false):
			marker.set_meta(&"hide", true)
		parent.add_child(marker)


# --- Layout -------------------------------------------------------------------

## The rooms (cut from the plan's tree), the doors between them and the outside
## doors; {} if some link or exit doesn't fit (roll again).
static func _layout(blueprint: Dictionary, rng: RandomNumberGenerator, middle: bool) -> Dictionary:
	var w := snappedf(_roll(blueprint.w, rng, middle), SNAP)
	var d := snappedf(_roll(blueprint.d, rng, middle), SNAP)
	var bounds := Rect2(snappedf(-w * 0.5, SNAP), snappedf(-d * 0.5, SNAP), w, d)
	var leaves := {}
	_slice(blueprint.tree, bounds, leaves, rng, middle)
	for id: String in leaves:
		var leaf: Dictionary = leaves[id]
		var rect: Rect2 = leaf.rect
		if leaf.room != "" and minf(rect.size.x, rect.size.y) < (MIN_HALL if leaf.room == "hall" else MIN_ROOM):
			return {}
	var openings: Array = []
	for link: Array in blueprint.links:
		var seg := _shared(leaves[link[0]].rect, leaves[link[1]].rect)
		if seg.is_empty():
			return {}
		var open: bool = link[2] == "open"
		var width := minf(OPEN_WIDTH, seg.hi - seg.lo - 2.0 * DOOR_END_GAP) if open else DOOR_WIDTH
		if width < (OPEN_MIN if open else DOOR_WIDTH):
			return {}
		var at := _place_on(seg, width, openings, rng, open)
		if is_nan(at):
			return {}
		openings.append(_opening(seg, at, width, Doorway.DoorKind.NONE if open else Doorway.DoorKind.CLOSED, [link[0], link[1]]))
	var front := {}
	for exit: Array in blueprint.exits:
		var choices: Array = _outside_segments(leaves, exit[0]).filter(func(seg: Dictionary) -> bool:
			return _faces(seg.normal, exit[1]) and seg.hi - seg.lo >= FRONT_DOOR_WIDTH + 2.0 * DOOR_END_GAP)
		if choices.is_empty() and exit[1] != "front":
			choices = _outside_segments(leaves, exit[0]).filter(func(seg: Dictionary) -> bool:
				return seg.normal.y < 0.5 and seg.hi - seg.lo >= FRONT_DOOR_WIDTH + 2.0 * DOOR_END_GAP)
		if choices.is_empty():
			return {}
		# The longest stretch of outside wall: the door where you'd put it.
		choices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.hi - a.lo > b.hi - b.lo)
		var seg: Dictionary = choices[0]
		var at := _place_on(seg, FRONT_DOOR_WIDTH, openings, rng, front.is_empty())
		if is_nan(at):
			return {}
		var gap := _opening(seg, at, FRONT_DOOR_WIDTH, Doorway.DoorKind.CLOSED, [exit[0]])
		gap.normal = seg.normal
		openings.append(gap)
		if front.is_empty():
			front = gap
	return {leaves = leaves, openings = openings, front = front, bounds = bounds}


static func _roll(range_: Array, rng: RandomNumberGenerator, middle: bool) -> float:
	return (range_[0] + range_[1]) * 0.5 if middle else rng.randf_range(range_[0], range_[1])


## Cuts `rect` by the tree node, down to the leaves.
static func _slice(node: Dictionary, rect: Rect2, leaves: Dictionary, rng: RandomNumberGenerator, middle: bool) -> void:
	if node.has("id"):
		leaves[node.id] = {room = node.room, name = node.name, rect = rect}
		return
	var axis := 0 if node.cut == "x" else 1
	var extent := rect.size[axis]
	var at := 0.0
	if node.has("at"):
		at = extent * _roll(node.at, rng, middle)
	elif node.has("m"):
		at = _roll(node.m, rng, middle)
	else:
		at = extent - _roll(node.mb, rng, middle)
	at = snappedf(rect.position[axis] + at, SNAP) - rect.position[axis]
	var a := rect
	var b := rect
	a.size[axis] = at
	b.position[axis] = rect.position[axis] + at
	b.size[axis] = extent - at
	_slice(node.a, a, leaves, rng, middle)
	_slice(node.b, b, leaves, rng, middle)


## The wall two rooms share: {axis (0: a wall along z at x = line), line, lo,
## hi}, or {} if they don't touch.
static func _shared(a: Rect2, b: Rect2) -> Dictionary:
	for axis in 2:
		var other := 1 - axis
		for pair: Array in [[a.end[axis], b.position[axis]], [b.end[axis], a.position[axis]]]:
			if absf(pair[0] - pair[1]) < 0.01:
				var lo := maxf(a.position[other], b.position[other])
				var hi := minf(a.end[other], b.end[other])
				if hi - lo > 0.01:
					return {axis = axis, line = pair[0], lo = lo, hi = hi}
	return {}


## The stretches of a room's walls with nothing on the other side, each with
## its outward normal (x, z).
static func _outside_segments(leaves: Dictionary, id: String) -> Array:
	var r: Rect2 = leaves[id].rect
	var edges := [
		{axis = 0, line = r.position.x, lo = r.position.y, hi = r.end.y, normal = Vector2(-1, 0)},
		{axis = 0, line = r.end.x, lo = r.position.y, hi = r.end.y, normal = Vector2(1, 0)},
		{axis = 1, line = r.position.y, lo = r.position.x, hi = r.end.x, normal = Vector2(0, -1)},
		{axis = 1, line = r.end.y, lo = r.position.x, hi = r.end.x, normal = Vector2(0, 1)},
	]
	var result: Array = []
	for edge: Dictionary in edges:
		var spans: Array = [Vector2(edge.lo, edge.hi)]
		for other_id: String in leaves:
			var other: Dictionary = leaves[other_id]
			if other_id == id or other.room == "":
				continue
			var seg := _shared(r, other.rect)
			if seg.is_empty() or seg.axis != edge.axis or absf(seg.line - edge.line) > 0.01:
				continue
			spans = _subtract(spans, Vector2(seg.lo, seg.hi))
		for span: Vector2 in spans:
			if span.y - span.x > 0.01:
				result.append({axis = edge.axis, line = edge.line, lo = span.x, hi = span.y, normal = edge.normal})
	return result


static func _subtract(spans: Array, cut: Vector2) -> Array:
	var result: Array = []
	for span: Vector2 in spans:
		if cut.y <= span.x or cut.x >= span.y:
			result.append(span)
			continue
		if cut.x > span.x:
			result.append(Vector2(span.x, cut.x))
		if cut.y < span.y:
			result.append(Vector2(cut.y, span.y))
	return result


static func _faces(normal: Vector2, side: String) -> bool:
	match side:
		"front":
			return normal.y > 0.5
		"back":
			return normal.y < -0.5
		"side":
			return absf(normal.x) > 0.5
	return true


## Where along the wall an opening of `width` goes, clear of the ends and of
## the openings already on that wall; NAN if nowhere.
static func _place_on(seg: Dictionary, width: float, openings: Array, rng: RandomNumberGenerator, centred: bool, end_gap := DOOR_END_GAP) -> float:
	var lo: float = seg.lo + end_gap + width * 0.5
	var hi: float = seg.hi - end_gap - width * 0.5
	if hi < lo:
		return NAN
	var tries: Array[float] = []
	if centred:
		tries.append((lo + hi) * 0.5)
	for i in 8:
		tries.append(rng.randf_range(lo, hi))
	for at in tries:
		at = snappedf(at, SNAP)
		var clear := at >= lo - 0.001 and at <= hi + 0.001
		for gap: Dictionary in openings:
			if gap.axis == seg.axis and absf(gap.line - seg.line) < 0.01 \
					and absf(gap.mid - at) < (gap.width + width) * 0.5 + OPENING_GAP:
				clear = false
				break
		if clear:
			return at
	return NAN


static func _opening(seg: Dictionary, at: float, width: float, kind: Variant, rooms: Array) -> Dictionary:
	var position := Vector2(seg.line, at) if seg.axis == 0 else Vector2(at, seg.line)
	return {axis = seg.axis, line = seg.line, mid = at, width = width, kind = kind, rooms = rooms, position = position}


## Windows on the long outside walls of the rooms people live in.
static func _add_windows(leaves: Dictionary, openings: Array, rng: RandomNumberGenerator, boarded: bool) -> void:
	for id: String in leaves:
		var leaf: Dictionary = leaves[id]
		if leaf.room in ["", "hall", "garage"]:
			continue
		for seg: Dictionary in _outside_segments(leaves, id):
			if seg.hi - seg.lo < WINDOW_WIDTH + 1.6 or rng.randf() > 0.6:
				continue
			var at := _place_on(seg, WINDOW_WIDTH, openings, rng, true, 0.8)
			if is_nan(at):
				continue
			var kind := "boarded_window" if boarded and rng.randf() < 0.5 else "window"
			openings.append(_opening(seg, at, WINDOW_WIDTH, kind, [id]))


# --- Furniture ----------------------------------------------------------------

## The floor kept clear in front of each of a room's doors, both sides.
static func _keepouts(id: String, openings: Array) -> Array[Rect2]:
	var result: Array[Rect2] = []
	for gap: Dictionary in openings:
		if gap.kind is String or not id in gap.rooms:
			continue
		var along: float = gap.width * 0.5 + 0.5
		var size := Vector2(KEEP_CLEAR * 2.0, along * 2.0) if gap.axis == 0 else Vector2(along * 2.0, KEEP_CLEAR * 2.0)
		result.append(Rect2(gap.position - size * 0.5, size))
	return result


static func _prop_meta(path: String) -> Dictionary:
	if not _meta.has(path):
		var prop: Prop = load("res://scenes/props/%s.tscn" % path).instantiate()
		_meta[path] = {footprint = prop.footprint, placement = prop.placement, clearance = prop.clearance}
		prop.free()
	return _meta[path]


static func _furnish(leaf: Dictionary, keep: Array[Rect2], rng: RandomNumberGenerator, furniture: Array, solids: Array[Rect2]) -> void:
	var room_rect: Rect2 = leaf.rect
	var inner := room_rect.grow(-WALL_HALF)
	var needs: Array[Rect2] = []
	var mine: Array[Rect2] = []
	for entry: Array in FURNISH.get(leaf.room, []):
		if rng.randf() > entry[1]:
			continue
		var path: String = entry[0] if entry[0] is String else entry[0][rng.randi() % entry[0].size()]
		var meta := _prop_meta(path)
		for attempt in 14:
			var spot := _spot_for(meta, inner, rng)
			if spot.is_empty() or not _fits(spot, inner, keep, mine, needs):
				continue
			mine.append(spot.solid)
			needs.append(spot.need)
			furniture.append({scene = path, position = Vector3(spot.center.x, 0, spot.center.y), yaw = spot.yaw})
			if path == "kitchen/dining_table":
				_chairs(spot, inner, keep, mine, needs, furniture)
			break
	solids.append_array(mine)


## A place for a prop: against a wall, in a corner or in the middle, by its
## placement. {center, yaw, solid (its footprint), need (plus the room in front
## of it)}.
static func _spot_for(meta: Dictionary, inner: Rect2, rng: RandomNumberGenerator) -> Dictionary:
	var fp: Vector2 = meta.footprint
	var clearance: float = meta.clearance
	match meta.placement:
		Prop.Placement.WALL, Prop.Placement.CORNER:
			var wall := rng.randi() % 4
			# Into the room from the wall.
			var n: Vector2 = [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)][wall]
			var size := fp if wall < 2 else Vector2(fp.y, fp.x)
			var along_lo := inner.position.x if wall < 2 else inner.position.y
			var along_hi := inner.end.x if wall < 2 else inner.end.y
			var half_along := (size.x if wall < 2 else size.y) * 0.5
			if along_hi - along_lo < half_along * 2.0:
				return {}
			var along := rng.randf_range(along_lo + half_along, along_hi - half_along)
			if meta.placement == Prop.Placement.CORNER:
				along = along_lo + half_along if rng.randf() < 0.5 else along_hi - half_along
			var depth := (size.y if wall < 2 else size.x) * 0.5 + 0.02
			var center := Vector2.ZERO
			match wall:
				0: center = Vector2(along, inner.position.y + depth)
				1: center = Vector2(along, inner.end.y - depth)
				2: center = Vector2(inner.position.x + depth, along)
				3: center = Vector2(inner.end.x - depth, along)
			var solid := Rect2(center - size * 0.5, size)
			var need := solid.merge(Rect2(solid.position + n * clearance, solid.size))
			return {center = center, yaw = atan2(-n.x, -n.y), solid = solid, need = need}
		_:
			var turned := rng.randf() < 0.5
			var size := Vector2(fp.y, fp.x) if turned else fp
			var room := inner.grow(-FREE_GAP)
			if room.size.x < size.x or room.size.y < size.y:
				return {}
			var center := Vector2(rng.randf_range(room.position.x + size.x * 0.5, room.end.x - size.x * 0.5),
				rng.randf_range(room.position.y + size.y * 0.5, room.end.y - size.y * 0.5))
			var solid := Rect2(center - size * 0.5, size)
			return {center = center, yaw = PI * 0.5 if turned else 0.0, solid = solid, need = solid.grow(minf(clearance, 0.6))}


static func _fits(spot: Dictionary, inner: Rect2, keep: Array[Rect2], solids: Array[Rect2], needs: Array[Rect2]) -> bool:
	var solid: Rect2 = spot.solid
	var need: Rect2 = spot.need
	if not inner.encloses(solid) or not inner.grow(0.01).encloses(need):
		return false
	for rect in keep:
		if rect.intersects(solid):
			return false
	for i in solids.size():
		if solids[i].intersects(need) or needs[i].intersects(solid):
			return false
	return true


## A chair at each end of a dining table, facing it, where they fit.
static func _chairs(table: Dictionary, inner: Rect2, keep: Array[Rect2], solids: Array[Rect2], needs: Array[Rect2], furniture: Array) -> void:
	var meta := _prop_meta(CHAIR)
	var fp: Vector2 = meta.footprint
	var t: Rect2 = table.solid
	var long_x := t.size.x >= t.size.y
	for side: float in [-1.0, 1.0]:
		var out := Vector2(side, 0) if long_x else Vector2(0, side)
		var reach := (t.size.x if long_x else t.size.y) * 0.5 + fp.y * 0.5 + 0.05
		var center: Vector2 = t.get_center() + out * reach
		var size := Vector2(fp.y, fp.x) if long_x else fp
		var solid := Rect2(center - size * 0.5, size)
		var spot := {solid = solid, need = solid}
		# The table itself is the one thing it may touch.
		var others := solids.slice(0, solids.size() - 1)
		var other_needs := needs.slice(0, needs.size() - 1)
		if not _fits(spot, inner, keep, others, other_needs):
			continue
		solids.append(solid)
		needs.append(solid)
		furniture.append({scene = CHAIR, position = Vector3(center.x, 0, center.y), yaw = atan2(out.x, out.y)})


# --- People -------------------------------------------------------------------

## Up to `wanted` places in the room to find someone, facing its nearest door.
## Corners of private rooms are hiding places.
static func _find_spots(id: String, leaf: Dictionary, wanted: int, keep: Array[Rect2], openings: Array,
		solids: Array[Rect2], spots: Array, rng: RandomNumberGenerator) -> void:
	var have := spots.filter(func(spot: Dictionary) -> bool: return spot.room == leaf.name).size()
	if have >= wanted:
		return
	var room_rect: Rect2 = leaf.rect
	var inner := room_rect.grow(-WALL_HALF - 0.8)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return
	var corners: Array[Vector2] = [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
	var candidates: Array = []
	for corner in corners:
		candidates.append({at = corner, corner = true})
	candidates.append({at = inner.get_center(), corner = false})
	for i in 6:
		candidates.append({at = Vector2(rng.randf_range(inner.position.x, inner.end.x), rng.randf_range(inner.position.y, inner.end.y)), corner = false})
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
	var doors: Array = openings.filter(func(gap: Dictionary) -> bool: return not gap.kind is String and id in gap.rooms)
	for candidate: Dictionary in candidates:
		if have >= wanted:
			return
		var at: Vector2 = candidate.at
		if not _spot_clear(at, keep, solids, spots):
			continue
		var door := at + Vector2(0, 1)
		var best := INF
		for gap: Dictionary in doors:
			if at.distance_to(gap.position) < best:
				best = at.distance_to(gap.position)
				door = gap.position
		var look := door - at
		spots.append({position = Vector3(at.x, 0, at.y), yaw = atan2(-look.x, -look.y),
			hide = candidate.corner and leaf.room in HIDE_KINDS, room = leaf.name})
		have += 1


static func _spot_clear(at: Vector2, keep: Array[Rect2], solids: Array[Rect2], spots: Array) -> bool:
	for rect in keep:
		if rect.has_point(at):
			return false
	for rect in solids:
		if rect.grow(SPOT_RADIUS).has_point(at):
			return false
	for spot: Dictionary in spots:
		if Vector2(spot.position.x, spot.position.z).distance_to(at) < SPOT_SPACING:
			return false
	return true


## The squad's four spots: a file of two pairs out from the front door, facing it.
static func _operator_spots(front: Dictionary) -> Array:
	var n: Vector2 = front.normal
	var side := Vector2(-n.y, n.x)
	var yaw := atan2(n.x, n.y)
	var result: Array = []
	for row in 2:
		for column: float in [-0.65, 0.65]:
			var at: Vector2 = front.position + n * (STANDOFF + row * 1.3) + side * column
			result.append({position = Vector3(at.x, 0, at.y), yaw = yaw})
	return result


# --- Yard ---------------------------------------------------------------------

## A car out front to one side of the path, bins by the house, trees and
## bushes around: cover outside, kept off the walk to every door.
static func _add_yard(bounds: Rect2, openings: Array, front: Dictionary, rng: RandomNumberGenerator, furniture: Array) -> void:
	var blocked: Array[Rect2] = [bounds.grow(1.0)]
	for gap: Dictionary in openings:
		if gap.has("normal"):
			var tip: Vector2 = gap.position + gap.normal * (STANDOFF + 3.5 if gap == front else 4.0)
			blocked.append(Rect2(gap.position, Vector2.ZERO).expand(tip).grow(1.6))
	var place := func(path: String, at: Vector2, yaw: float) -> bool:
		var fp: Vector2 = _prop_meta(path).footprint
		var turned := absf(sin(yaw)) > 0.5
		var size := Vector2(fp.y, fp.x) if turned else fp
		var solid := Rect2(at - size * 0.5, size)
		if not GROUND.grow(-1.0).encloses(solid):
			return false
		for rect in blocked:
			if rect.intersects(solid):
				return false
		blocked.append(solid.grow(0.8))
		furniture.append({scene = path, position = Vector3(at.x, 0, at.y), yaw = yaw})
		return true
	var n: Vector2 = front.normal
	var side := Vector2(-n.y, n.x)
	if rng.randf() < 0.85:
		var car := "yard/pickup_truck" if rng.randf() < 0.6 else "yard/van"
		for attempt in 10:
			var at: Vector2 = front.position + n * rng.randf_range(3.0, STANDOFF + 1.0) \
				+ side * rng.randf_range(4.0, 8.0) * (1.0 if rng.randf() < 0.5 else -1.0)
			if place.call(car, at, atan2(n.x, n.y) + (PI if rng.randf() < 0.5 else 0.0)):
				break
	var ring := bounds.grow(9.0)
	for item: Array in [["yard/wheelie_bin", 2, 1.4], ["plants/tree", rng.randi_range(2, 4), 0.0],
			["plants/small_bush", rng.randi_range(2, 4), 0.0], ["plants/tall_bush", rng.randi_range(0, 2), 0.0]]:
		for count in item[1]:
			for attempt in 12:
				var at := Vector2(rng.randf_range(ring.position.x, ring.end.x), rng.randf_range(ring.position.y, ring.end.y))
				if item[2] > 0.0:
					# Bins stand against the house.
					var wall := rng.randi() % 4
					var hug: float = item[2]
					at = [Vector2(at.x, bounds.position.y - hug), Vector2(at.x, bounds.end.y + hug),
						Vector2(bounds.position.x - hug, at.y), Vector2(bounds.end.x + hug, at.y)][wall]
					at.x = clampf(at.x, bounds.position.x - hug, bounds.end.x + hug)
					at.y = clampf(at.y, bounds.position.y - hug, bounds.end.y + hug)
					blocked[0] = bounds.grow(0.6)
				var ok: bool = place.call(item[0], at, rng.randi_range(0, 3) * PI * 0.5)
				blocked[0] = bounds.grow(1.0)
				if ok:
					break
