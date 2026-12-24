class_name DiagnosisOverlay
extends Node3D
## The MOUT diagnosis test drawn into the world (DiagnosisPanel shows and hides
## it with I): what the squad thinks is dangerous and what each man is doing
## about it.
## - Unchecked floor (ClearanceMap) as faint red squares.
## - The danger map (TacticalGrid): ground in view of danger nobody covers, as
##   amber cells, stronger the more that sees it.
## - Each operator's safer way (SafeRoute), when he's on one: a line ahead of him.
## - Every danger an operator is weighing (AngleWatch.assess) as a ring on the
##   floor, coloured by kind and sized by how bad it is, with a label: bright and
##   with a post if nobody has it, faded with who has it once someone does.
## - A line from each operator to the angle he's covering, in his team's colour,
##   and a box on a door he was handed (door duty).

## Ring and label colour for each kind of danger (AngleWatch._dangers).
const COLOURS := {
	"open door": Color(1.0, 0.55, 0.15),
	"shut door": Color(0.95, 0.85, 0.3),
	"stale door": Color(0.6, 0.6, 0.6),
	"window": Color(0.35, 0.85, 1.0),
	"corner of the house": Color(0.75, 0.5, 1.0),
	"blind corner": Color(1.0, 0.35, 0.8),
	"unseen floor": Color(1.0, 0.25, 0.25),
	"last seen": Color(1.0, 0.1, 0.1),
	"heard": Color(1.0, 0.45, 0.45),
	"door to contact": Color(1.0, 0.2, 0.05),
}
const UNCHECKED := Color(1.0, 0.2, 0.2, 0.22)
## A danger map cell: this colour, this strong per weight of danger, at most MAX.
const DANGER := Color(1.0, 0.65, 0.1)
const DANGER_ALPHA := 0.1
const DANGER_MAX := 0.45
## Covered by someone: this much of the colour's strength.
const COVERED_ALPHA := 0.35
## Danger points closer than this (m) are one marker.
const SAME := 0.5
const SQUARE := 0.32
const RING_SEGMENTS := 20

var _floor: MeshInstance3D
var _marks: MeshInstance3D
var _labels: Array[Label3D] = []
## This refresh's line segments: from, to, colour (flushed by _flush).
var _segments: Array = []


func _ready() -> void:
	_floor = _mesh_instance(false)
	_marks = _mesh_instance(true)


## Redraws everything from the mission as it is now.
func refresh(mission: Node) -> void:
	var clearance := ClearanceMap.of(self)
	if clearance == null:
		return
	_draw_floor(clearance)
	var dangers := _gather(mission, clearance)
	_segments.clear()
	var used := 0
	for danger: Dictionary in dangers:
		var colour: Color = COLOURS.get(danger.kind, Color.WHITE)
		var open: bool = danger.covered.is_empty()
		colour.a = 1.0 if open else COVERED_ALPHA
		var radius := 0.2 + 0.25 * float(danger.danger)
		_ring(danger.point + Vector3.UP * 0.06, radius, colour)
		if open:
			# Nobody's gun on it: a post to catch the eye.
			_line(danger.point + Vector3.UP * 0.06, danger.point + Vector3.UP * 1.4, colour)
		var label := _label(used)
		used += 1
		label.global_position = danger.point + Vector3.UP * (1.55 if open else 0.35)
		label.modulate = colour
		label.text = "%s %.1f%s" % [danger.kind, danger.danger, "" if open else " · " + ", ".join(danger.covered)]
	# Who covers what.
	for unit: Unit in mission.operators:
		if not is_instance_valid(unit) or unit.is_dead or unit.is_down():
			continue
		var colour := unit.fire_team.color if unit.fire_team else Color(0.8, 0.9, 1.0)
		var chest := unit.global_position + Vector3.UP * 1.3
		var angle := unit.perception.angle_point
		if angle != Vector3.INF:
			_line(chest, Vector3(angle.x, 1.0, angle.z), colour)
		var duty := unit.perception.duty_point
		if duty != Vector3.INF:
			_ring(duty + Vector3.UP * 1.0, 0.35, colour, 4)
		# The safer way he's walking, if he's on one.
		var route: PackedVector3Array = unit._route
		var last := unit.global_position
		for i in range(unit._route_at, route.size()):
			_line(last + Vector3.UP * 0.1, route[i] + Vector3.UP * 0.1, colour)
			last = route[i]
	_flush()
	for i in range(used, _labels.size()):
		_labels[i].visible = false


## One marker per danger point across the squad: the worst rating anyone gives
## it, and who has it covered.
func _gather(mission: Node, clearance: ClearanceMap) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for unit: Unit in mission.operators:
		if not is_instance_valid(unit) or unit.is_dead or unit.is_down():
			continue
		for seen: Dictionary in clearance.angles.assess(unit):
			var mark: Dictionary = {}
			for other in result:
				if Flat.distance(other.point, seen.point) < SAME:
					mark = other
					break
			if mark.is_empty():
				mark = {point = seen.point, kind = seen.kind, danger = seen.danger, covered = PackedStringArray()}
				result.append(mark)
			mark.danger = maxf(mark.danger, seen.danger)
			var by: Unit = unit if seen.picked else seen.covered_by
			if by and not mark.covered.has(by.data.callsign) and (by == unit or by.perception.angle_point != Vector3.INF):
				mark.covered.append(by.data.callsign)
	return result


func _draw_floor(clearance: ClearanceMap) -> void:
	var mesh := _floor.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var points := clearance.unchecked_points()
	var grid := TacticalGrid.of(self)
	var hot: bool = grid != null and grid.is_built() and not grid.active.is_empty()
	if points.is_empty() and not hot:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	if hot:
		var c := TacticalGrid.CELL * 0.5
		for i in grid.danger.size():
			var weight := grid.danger[i]
			if weight <= 0.0:
				continue
			var p := grid.points[i]
			var colour := DANGER
			colour.a = minf(DANGER_MAX, DANGER_ALPHA * weight)
			var y := p.y + 0.03
			var a := Vector3(p.x - c, y, p.z - c)
			var b := Vector3(p.x + c, y, p.z - c)
			var e := Vector3(p.x + c, y, p.z + c)
			var d := Vector3(p.x - c, y, p.z + c)
			for v in [a, b, e, a, e, d]:
				mesh.surface_set_color(colour)
				mesh.surface_add_vertex(v)
	var h := SQUARE * 0.5
	for p in points:
		var y := p.y - ClearanceMap.POINT_HEIGHT + 0.04
		var a := Vector3(p.x - h, y, p.z - h)
		var b := Vector3(p.x + h, y, p.z - h)
		var c := Vector3(p.x + h, y, p.z + h)
		var d := Vector3(p.x - h, y, p.z + h)
		for v in [a, b, c, a, c, d]:
			mesh.surface_set_color(UNCHECKED)
			mesh.surface_add_vertex(v)
	mesh.surface_end()


func _ring(center: Vector3, radius: float, colour: Color, segments := RING_SEGMENTS) -> void:
	for i in segments:
		var a := TAU * i / segments + PI / segments
		var b := TAU * (i + 1) / segments + PI / segments
		_line(center + Vector3(cos(a), 0, sin(a)) * radius, center + Vector3(cos(b), 0, sin(b)) * radius, colour)


func _line(from: Vector3, to: Vector3, colour: Color) -> void:
	_segments.append([from, to, colour])


## Rebuilds the line mesh from this refresh's segments (none: left empty, as an
## ImmediateMesh surface needs vertices).
func _flush() -> void:
	var mesh := _marks.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if _segments.is_empty():
		return
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for segment: Array in _segments:
		mesh.surface_set_color(segment[2])
		mesh.surface_add_vertex(segment[0])
		mesh.surface_set_color(segment[2])
		mesh.surface_add_vertex(segment[1])
	mesh.surface_end()


func _label(index: int) -> Label3D:
	while _labels.size() <= index:
		var label := Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.fixed_size = true
		label.pixel_size = 0.001
		label.font_size = 18
		label.outline_size = 5
		add_child(label)
		_labels.append(label)
	_labels[index].visible = true
	return _labels[index]


## Unshaded, coloured by vertex; `on_top` draws through walls.
func _mesh_instance(on_top: bool) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = ImmediateMesh.new()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = on_top
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = material
	add_child(instance)
	return instance
