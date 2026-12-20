class_name BuildingBuilder
extends Node3D
## Instantiate under Level. All wall and floor geometry exists before mission bake.
@export var plan: BuildingData


func _ready() -> void:
	if plan:
		build(plan)


func build(data: BuildingData) -> void:
	var rooms := Node3D.new()
	rooms.name = "Rooms"
	add_child(rooms)
	var doors := Node3D.new()
	doors.name = "Doorways"
	add_child(doors)
	# Cut each wall line at room boundaries and openings. Two owners mean interior.
	var lines := {}
	for spec in data.rooms:
		var rect: Rect2 = spec.rect
		var room := Room.new()
		room.display_name = spec.name
		room.name = spec.name
		room.hallway = spec.hallway
		room.size = Vector3(rect.size.x, 3, rect.size.y)
		room.position = Vector3(rect.get_center().x, 1.5, rect.get_center().y)
		room.set_meta(&"kind", spec.kind)
		rooms.add_child(room)
		_floor(rect, spec.kind)
		for axis in 2:
			for line in [rect.position[axis], rect.end[axis]]:
				var key := Vector2(axis, line)
				if not lines.has(key):
					lines[key] = []
				lines[key].append(Vector2(rect.position[1-axis], rect.end[1-axis]))
	for key: Vector2 in lines:
		_wall_line(data, int(key.x), key.y, lines[key], doors)


func _wall_line(data: BuildingData, axis: int, line: float, spans: Array, doors: Node3D) -> void:
	var cuts: Array[float] = []
	var gaps: Array[Vector2] = []
	for span: Vector2 in spans:
		cuts.append_array([span.x, span.y])
	for gap in data.openings:
		if gap.vertical != (axis == 0) or not is_equal_approx(gap.position[axis], line):
			continue
		var mid: float = gap.position[1-axis]
		var half: float = gap.width * 0.5
		gaps.append(Vector2(mid-half, mid+half))
		cuts.append_array([mid-half, mid+half])
		if gap.kind is String:
			_piece(gap.kind, axis, line, mid, gap.width)
		else:
			var door := Doorway.new()
			door.width = gap.width
			door.door = gap.kind
			door.position = Vector3(gap.position.x, 0, gap.position.y)
			door.rotation.y = PI/2 if axis == 0 else 0.0
			doors.add_child(door, true)
	cuts.sort()
	for i in range(1, cuts.size()):
		var width := cuts[i] - cuts[i-1]
		if width < 0.001:
			continue
		var mid := (cuts[i] + cuts[i-1]) * 0.5
		if _owners(gaps, mid) > 0:
			continue
		var count := _owners(spans, mid)
		if count:
			_piece(data.inside if count > 1 else data.wall_style, axis, line, mid, width)


func _owners(spans: Array, at: float) -> int:
	var count := 0
	for span: Vector2 in spans:
		if span.x < at and at < span.y:
			count += 1
	return count


func _piece(style: String, axis: int, line: float, mid: float, width: float) -> void:
	var piece: Prop = load("res://scenes/props/walls/%s.tscn" % style).instantiate()
	piece.position = Vector3(line, 0, mid) if axis == 0 else Vector3(mid, 0, line)
	piece.rotation.y = PI/2 if axis == 0 else 0.0
	# Resize shapes directly so physics bodies retain unit scale.
	var ratio := width / piece.footprint.x
	for part in piece.get_children():
		part.position.x *= ratio
		if part is CollisionShape3D:
			part.shape = part.shape.duplicate()
			part.shape.size.x *= ratio
		elif part is MeshInstance3D:
			part.scale.x *= ratio
	piece.footprint.x = width
	add_child(piece)


func _floor(rect: Rect2, kind: String) -> void:
	var floor_mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(rect.size.x, 0.08, rect.size.y)
	var finish := "tile" if kind in ["bathroom", "kitchen"] else "ash"
	box.material = load("res://assets/materials/%s.tres" % finish)
	floor_mesh.mesh = box
	floor_mesh.position = Vector3(rect.get_center().x, -0.02, rect.get_center().y)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = box.create_convex_shape()
	body.add_child(shape)
	floor_mesh.add_child(body)
	add_child(floor_mesh)
