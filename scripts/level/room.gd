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


## The first room containing the point, or null (outside).
static func find_at(rooms: Array, point: Vector3) -> Room:
	for room: Room in rooms:
		if room.contains_point(point):
			return room
	return null
