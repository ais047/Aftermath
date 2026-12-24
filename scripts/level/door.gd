class_name Door
extends Node3D
## A door in a Doorway. While closed it blocks movement, sight and clearance
## scans (collision layer 1). Units deal with doors in their way (see Unit's
## door job and Breach). An unlocked door just opens; a locked one has to be
## kicked, shot or blown.
##
## Built by its Doorway after the navmesh is baked, so paths still run
## through doorways and units handle the door when they reach it. Lives at
## the Doorway's origin: local X runs along the wall, local Z across it.

signal opened(method: Breach.Method)

const HEIGHT := 2.2
const THICKNESS := 0.06
## Walls in the levels are this tall; a lintel fills the gap above the door.
const WALL_HEIGHT := 3.0
## Wider openings get a double door.
const DOUBLE_WIDTH := 1.7
const WOOD := Color(0.42, 0.29, 0.2)
const LINTEL := Color(0.83, 0.8, 0.74)
const OPEN_ANGLE := PI * 0.5 * 0.95
## Opened by someone, a leaf swings as far back as it has room to, ideally
## flat against the wall, so people hooking round it don't walk through it.
const SWING_ANGLES := [PI * 0.96, PI * 0.75, OPEN_ANGLE]
## The hinge moves this far out of the wall's middle, so the leaf ends up in
## front of the wall and not inside it.
const HINGE_OUT := 0.2

var doorway: Doorway
## Someone has tried the handle, so the team knows if it's locked.
var tried := false
var locked := false
var is_open := false
## Blown off its hinges by a charge.
var destroyed := false
## The leaves are still on their way open: nothing goes through yet.
var swinging := false

var _body: StaticBody3D
## Hinge pivots, and which way each leaf turns to swing toward +Z.
var _hinges: Array[Node3D] = []
var _swing_signs: Array[float] = []


func _ready() -> void:
	add_to_group(&"doors")
	var width := doorway.width if doorway else 1.4
	var leaves := 2 if width > DOUBLE_WIDTH else 1
	var leaf_width := width / leaves - 0.04
	var wood := StandardMaterial3D.new()
	wood.albedo_color = WOOD
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.75, 0.72, 0.6)
	metal.metallic = 0.6
	for i in leaves:
		# Leaf 0 hangs from the -X jamb, leaf 1 from the +X jamb.
		var side := -1.0 if i == 0 else 1.0
		var hinge := Node3D.new()
		hinge.position = Vector3(side * width * 0.5, 0.0, 0.0)
		add_child(hinge)
		var panel := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(leaf_width, HEIGHT - 0.02, THICKNESS)
		panel.mesh = mesh
		panel.material_override = wood
		panel.position = Vector3(-side * (leaf_width * 0.5 + 0.02), HEIGHT * 0.5, 0.0)
		hinge.add_child(panel)
		var handle := MeshInstance3D.new()
		var knob := BoxMesh.new()
		knob.size = Vector3(0.05, 0.05, THICKNESS + 0.1)
		handle.mesh = knob
		handle.material_override = metal
		handle.position = Vector3(-side * (leaf_width - 0.1), 1.0, 0.0)
		hinge.add_child(handle)
		_hinges.append(hinge)
		# Turning +a about Y sends a leaf extending along +X toward -Z.
		_swing_signs.append(-1.0 if side < 0.0 else 1.0)
	var lintel := MeshInstance3D.new()
	var lintel_mesh := BoxMesh.new()
	lintel_mesh.size = Vector3(width, WALL_HEIGHT - HEIGHT, 0.3)
	lintel.mesh = lintel_mesh
	var lintel_material := StandardMaterial3D.new()
	lintel_material.albedo_color = LINTEL
	lintel.material_override = lintel_material
	lintel.position.y = HEIGHT + (WALL_HEIGHT - HEIGHT) * 0.5
	add_child(lintel)
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, HEIGHT, 0.12)
	shape.shape = box
	shape.position.y = HEIGHT * 0.5
	_body.add_child(shape)
	add_child(_body)


## Where the handle nearest `from` is, in the world, on `from`'s face of the
## door (what a hand reaches for to try it, pick it or set a charge by it).
func handle_point(from: Vector3) -> Vector3:
	var width := doorway.width if doorway else 1.4
	var leaves := 2 if width > DOUBLE_WIDTH else 1
	var leaf_width := width / leaves - 0.04
	var near := from
	var best := Vector3.INF
	for i in leaves:
		var side := -1.0 if i == 0 else 1.0
		var local := Vector3(side * width * 0.5 - side * (leaf_width - 0.1), 1.0, 0.0)
		var point := global_transform * local
		if best == Vector3.INF or point.distance_to(near) < best.distance_to(near):
			best = point
	var face := 1.0 if (global_transform.affine_inverse() * from).z >= 0.0 else -1.0
	return best + global_basis.z.normalized() * face * (THICKNESS * 0.5 + 0.05)


## Swings the door open, away from whoever opened it. Faster when kicked or shot.
func open(from: Vector3, method := Breach.Method.OPEN) -> void:
	if is_open:
		return
	is_open = true
	_body.collision_layer = 0
	var toward := -_side_of(from)
	var duration := 0.45 if method == Breach.Method.OPEN else 0.15
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for i in _hinges.size():
		var angle := _room_to_swing(i, toward)
		tween.tween_property(_hinges[i], ^"rotation:y", _swing_signs[i] * toward * angle, duration)
		if angle > OPEN_ANGLE:
			tween.tween_property(_hinges[i], ^"position:z", toward * HINGE_OUT, duration)
	_swing(tween)
	opened.emit(method)


## The widest of SWING_ANGLES at which leaf `i` hits no wall or furniture.
func _room_to_swing(i: int, toward: float) -> float:
	var hinge := _hinges[i]
	# From the hinge along the closed leaf, in the door's own space.
	var along := Vector3(-signf(hinge.position.x), 0.0, 0.0)
	var length := (doorway.width if doorway else 1.4) / _hinges.size()
	var space := get_world_3d().direct_space_state
	for angle: float in SWING_ANGLES:
		var clear := true
		var pivot := hinge.position + Vector3(0.0, 0.0, toward * HINGE_OUT)
		var tip := pivot + along.rotated(Vector3.UP, _swing_signs[i] * toward * angle) * length
		for height: float in [0.3, 1.1]:
			var lift := Vector3.UP * height
			var ray := PhysicsRayQueryParameters3D.create(to_global(pivot + lift), to_global(tip + lift), 1)
			clear = clear and space.intersect_ray(ray).is_empty()
		if clear:
			return angle
	return OPEN_ANGLE


## Starts the mission already open, swung toward the `side` of the doorway
## (+1 the +Z side, -1 the -Z side): e.g. pushed open by someone running out.
func set_open(side: float) -> void:
	is_open = true
	_body.collision_layer = 0
	for i in _hinges.size():
		_hinges[i].rotation.y = _swing_signs[i] * side * OPEN_ANGLE


## Blown in by a breaching charge: the leaves fly into the room and are gone.
func blow(from: Vector3) -> void:
	if is_open:
		return
	is_open = true
	destroyed = true
	_body.collision_layer = 0
	var away := -_side_of(from)
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for hinge in _hinges:
		tween.tween_property(hinge, ^"position", hinge.position + Vector3(0, 0, away * 1.8), 0.25)
		tween.tween_property(hinge, ^"rotation", Vector3(away * 1.4, randf_range(-0.6, 0.6), 0.0), 0.25)
	tween.chain().tween_callback(func() -> void:
		for hinge in _hinges:
			hinge.hide())
	_swing(tween)
	Flashbang.burst(global_position + Vector3.UP * 1.1, Color(1.0, 0.75, 0.45), 10.0)
	opened.emit(Breach.Method.CHARGE)


func _swing(tween: Tween) -> void:
	swinging = true
	tween.finished.connect(func() -> void: swinging = false)


## +1 if the point is on the doorway's +Z side, else -1.
func _side_of(point: Vector3) -> float:
	var normal := doorway.normal() if doorway else global_basis.z
	return 1.0 if (point - global_position).dot(normal) >= 0.0 else -1.0
