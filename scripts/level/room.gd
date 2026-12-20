class_name Room
extends ClearanceZone
## A room (or hallway) in a level: a box the operators clear as one space.
## Rooms are clearance zones, so the ClearanceMap tracks each room's progress,
## and the CqbCoordinator plans entries into them through Doorways.
## Procedural maps will emit these the same way hand-built levels place them.

## Shown in alerts ("Shots fired: Library").
@export var display_name := ""
## A corridor rather than a room: right-clicking it moves there instead of
## ordering a room clear.
@export var hallway := false


func _ready() -> void:
	super()
	add_to_group(&"rooms")


func center() -> Vector3:
	return get_aabb().get_center()


## A walkable floor point as near the middle as possible: where to send a
## team told to clear the room. (The navmesh also covers table and counter
## tops, so snapping the centre itself can land on furniture.)
func floor_point(map: RID) -> Vector3:
	var box := get_aabb()
	var middle := box.get_center()
	var best := Vector3.INF
	var best_distance := INF
	var x := box.position.x + 0.5
	while x < box.end.x:
		var z := box.position.z + 0.5
		while z < box.end.z:
			var point := NavigationServer3D.map_get_closest_point(map, Vector3(x, box.position.y, z))
			var distance := Vector2(point.x - middle.x, point.z - middle.z).length()
			if point.y - box.position.y < 0.25 and contains_point(point) and distance < best_distance:
				best = point
				best_distance = distance
			z += 1.0
		x += 1.0
	return best if best != Vector3.INF else middle


## Whether a point is in the room or within `margin` of it (e.g. standing in
## its doorway).
func near_point(point: Vector3, margin: float) -> bool:
	var box := get_aabb().grow(margin)
	return point.x >= box.position.x and point.x <= box.end.x \
		and point.z >= box.position.z and point.z <= box.end.z


## The first room containing the point, or null (outside).
static func find_at(rooms: Array, point: Vector3) -> Room:
	for room: Room in rooms:
		if room.contains_point(point):
			return room
	return null
