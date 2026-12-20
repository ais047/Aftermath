class_name Flat
## Measuring on the floor plan, where height doesn't count.


static func distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The same point at floor level.
static func of(point: Vector3) -> Vector3:
	return Vector3(point.x, 0.0, point.z)


static func path_length(path: PackedVector3Array) -> float:
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length
