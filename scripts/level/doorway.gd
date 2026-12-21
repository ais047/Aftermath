class_name Doorway
extends Node3D
## An opening between two rooms (or a room and outside). Place it at the
## middle of the gap, on the floor. Its local Z axis is the wall's normal,
## so a door in a wall running along X has no rotation, and a door in a wall
## running along Z is turned 90°. Width runs along local X.

@export var width := 1.4
## A door in the opening. CLOSED opens with the handle; LOCKED must be
## breached (see Breach); OPEN starts swung open toward `open_side`. Built
## after the navmesh bake (build_door).
@export var door := DoorKind.NONE
## Which side an OPEN door is swung to: +1 the +Z side, -1 the -Z side.
@export var open_side := -1.0

enum DoorKind { NONE, CLOSED, LOCKED, OPEN }

## The door, once built.
var door_node: Door

## Rounds through the opening lately: +1 a round, fading with FIRE_FADE (s), so
## a burst through it adds up and lets go once it stops. HEAVY_FIRE and up is a
## doorway nobody should step into (CqbCoordinator backs the stack off it).
const FIRE_FADE := 1.5
const HEAVY_FIRE := 3.0
var _fire := 0.0

var room_positive: Room  # on the +Z side
var room_negative: Room  # on the -Z side


func _ready() -> void:
	add_to_group(&"doorways")


func _physics_process(delta: float) -> void:
	if _fire > 0.01:
		_fire *= exp(-delta / FIRE_FADE)
	else:
		_fire = 0.0


## Rounds through the opening lately (see FIRE_FADE).
func fire_through() -> float:
	return _fire


## Counts a round from `from` to `to` if it went through the opening.
func note_round(from: Vector3, to: Vector3) -> void:
	var n := normal()
	var a := (from - global_position).dot(n)
	var b := (to - global_position).dot(n)
	if a * b >= 0.0:
		return
	var point := from.lerp(to, a / (a - b))
	if absf((point - global_position).dot(tangent())) < width * 0.5 and point.y - global_position.y < 2.3:
		_fire += 1.0


## Finds the rooms on each side. Call once rooms are in the tree.
func resolve_rooms(rooms: Array) -> void:
	room_positive = Room.find_at(rooms, global_position + normal() * 0.8)
	room_negative = Room.find_at(rooms, global_position - normal() * 0.8)


## Flat unit vector across the opening (+Z side).
func normal() -> Vector3:
	var z := global_basis.z
	z.y = 0.0
	return z.normalized()


## Standing in the opening or right in front of it, within `depth` (m) of the
## wall either side: the fatal funnel. Beside the door, against the wall, isn't.
func in_funnel(point: Vector3, depth := 1.0) -> bool:
	var to := Flat.of(point - global_position)
	return absf(to.dot(normal())) < depth and absf(to.dot(tangent())) < width * 0.5 + 0.2


## Open, and into a room the team hasn't cleared yet (either side).
func leads_unchecked(clearance: ClearanceMap) -> bool:
	return not has_closed_door() and [room_positive, room_negative].any(
			func(room: Room) -> bool: return room != null and not clearance.is_clear(room))


## Flat unit vector along the wall.
func tangent() -> Vector3:
	return normal().cross(Vector3.UP).normalized()


## Puts the door in. Called by the mission after the navmesh is baked, so
## paths still run through the opening.
func build_door() -> void:
	if door == DoorKind.NONE or door_node:
		return
	door_node = Door.new()
	door_node.doorway = self
	door_node.locked = door == DoorKind.LOCKED
	add_child(door_node)
	if door == DoorKind.OPEN:
		door_node.set_open(open_side)


func has_closed_door() -> bool:
	return door_node != null and not door_node.is_open


func room_on_side(side: float) -> Room:
	return room_positive if side > 0.0 else room_negative


## If the flat segment a→b passes through the opening, returns which side it
## ends on (+1 or -1); otherwise 0.
func crossing_side(a: Vector3, b: Vector3) -> float:
	var n := normal()
	var da := (a - global_position).dot(n)
	var db := (b - global_position).dot(n)
	# Half-open: a path point exactly on the door line must count for one of
	# the two segments that meet there, not neither.
	if (da < 0.0) == (db < 0.0):
		return 0.0
	var at := a + (b - a) * (da / (da - db))
	if absf((at - global_position).dot(tangent())) > width * 0.5 + 0.2:
		return 0.0
	return 1.0 if da < 0.0 else -1.0
