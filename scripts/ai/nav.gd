class_name Nav
## The navmesh questions everyone asks, so no one spells out NavigationServer3D:
## where the floor is near a point, the way from here to there, and how far
## that is on foot. `node` is anything in the world (for its navigation map).
## Distances on the floor plan go through Flat.


## The navigation map `node`'s world walks on.
static func map(node: Node3D) -> RID:
	return node.get_world_3d().navigation_map


## The nearest point on the floor to `point`, however far.
static func closest(node: Node3D, point: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(map(node), point)


## The floor at `wanted`, or Vector3.INF if the nearest walkable point is more
## than `slack` m off it on the floor plan (it's in a wall or under furniture).
## How candidate spots are tested: rings of points, keeping the ones you can
## stand on.
static func floor_at(node: Node3D, wanted: Vector3, slack := 0.4) -> Vector3:
	var point := closest(node, wanted)
	return point if Flat.distance(point, wanted) <= slack else Vector3.INF


## The way from `from` to `to` (corners included, smoothed).
static func path(node: Node3D, from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(map(node), from, to, true)


## How far (m) it is on foot from `from` to `to`.
static func walk(node: Node3D, from: Vector3, to: Vector3) -> float:
	return Flat.path_length(path(node, from, to))
