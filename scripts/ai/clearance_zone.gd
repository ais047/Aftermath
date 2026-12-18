class_name ClearanceZone
extends Node3D
## Marks an indoor area the operators must clear (usually a building's
## footprint). ClearanceMap samples points inside every zone.

@export var size := Vector3(10.0, 3.0, 10.0)


func _ready() -> void:
	add_to_group(&"clearance_zone")


func get_aabb() -> AABB:
	return AABB(global_position - size * 0.5, size)


## Whether a point lies inside the zone's footprint (height ignored).
func contains_point(point: Vector3) -> bool:
	var box := get_aabb()
	return point.x >= box.position.x and point.x <= box.end.x \
		and point.z >= box.position.z and point.z <= box.end.z
