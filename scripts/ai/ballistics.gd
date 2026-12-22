class_name Ballistics
## Where a round goes. It doesn't know friend from foe: it flies until it meets a
## person or something solid, whoever or whatever that is.

## How far (m) a round flies.
const REACH := 45.0
## How wide people are to a round (m), and how tall: standing, kneeling, on the floor.
const BODY := 0.26
const LYING := 0.45
const TALL := 1.75
const KNEELING := 1.2
const FLAT := 0.42
const SITTING := 0.95
## A round this high up someone (share of their height) hits the head or the body.
const HEAD_FROM := 0.87
const BODY_FROM := 0.5
## Below BODY_FROM and above this (share of height), near the middle: the hips.
const HIP_FROM := 0.42
## A body shot this far (m) off centre hits the arm.
const ARM_FROM := 0.19
## The gun is this far (m) below the eyes.
const BELOW_EYES := 0.13
## A miss passes the target by this much (m), and more the further he is.
const MISS_BY := 0.42
const MISS_SPREAD := 0.1


## Where rounds leave from. (The middle of the body, so a muzzle poking through
## a wall can't shoot past it.)
static func origin(shooter: Unit) -> Vector3:
	return shooter.eye_position() - Vector3.UP * BELOW_EYES


## What a round from `from` toward `to` ends up in: { point, normal, body (Unit or
## null), zone, object (or null) }. `spared` can't be hit.
static func trace(shooter: Unit, from: Vector3, to: Vector3, spared: Unit = null) -> Dictionary:
	var direction := (to - from).normalized()
	var end := from + direction * REACH
	var wall := shooter.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, end, Unit.LAYER_WORLD))
	var result := {point = end, normal = Vector3.ZERO, body = null, zone = Wounds.Zone.CHEST, object = null}
	var nearest := REACH
	if not wall.is_empty():
		nearest = from.distance_to(wall.position)
		result.point = wall.position
		result.normal = wall.normal
		result.object = wall.collider
	for other: Unit in shooter.get_tree().get_nodes_in_group(&"units"):
		if other == shooter or other == spared or other.is_dead:
			continue
		var at := _meets(other, from, direction)
		if at < nearest:
			nearest = at
			result.point = from + direction * at
			result.normal = -direction
			result.body = other
			result.object = null
			result.zone = _zone_at(other, result.point, direction)
	return result


## Where to hit `target`: `wanted`, or whatever shows over the cover he's behind. -1
## if nothing does.
static func exposed(shooter: Unit, target: Unit, wanted: Wounds.Zone) -> int:
	var from := origin(shooter)
	# Centre of what shows: the head only when nothing else does.
	for zone: Wounds.Zone in [wanted, Wounds.Zone.CHEST, Wounds.Zone.HIP, Wounds.Zone.HEAD]:
		if shooter.perception.has_line_of_sight(from, aim_point(target, zone)):
			return zone
	return -1


static func aim_point(target: Unit, zone: Wounds.Zone) -> Vector3:
	return target.global_position + Vector3.UP * Wounds.height(zone, target)


## Somewhere a round meant for `target` goes when it misses him: past one side,
## or over his head.
static func wide(shooter: Unit, target: Unit) -> Vector3:
	var at := aim_point(target, Wounds.Zone.CHEST)
	var to := Flat.of(at - shooter.global_position)
	var side := to.normalized().cross(Vector3.UP) if to.length_squared() > 0.01 else Vector3.RIGHT
	var by := MISS_BY + randf() * (0.25 + to.length() * MISS_SPREAD)
	return at + side * by * (1.0 if randf() < 0.5 else -1.0) + Vector3.UP * randf_range(-0.5, 0.5)


## How far along the round meets this person, or INF.
static func _meets(other: Unit, from: Vector3, direction: Vector3) -> float:
	var across := Vector2(direction.x, direction.z)
	var steep := across.length()
	if steep < 0.001:
		return INF
	var to := Vector2(other.global_position.x - from.x, other.global_position.z - from.z)
	var radius := LYING if other.is_down() else BODY
	# Shoulder to shoulder: not in front of the muzzle.
	if to.length() < radius:
		return INF
	var along := to.dot(across / steep)
	var off := (to - across / steep * along).length()
	if along < 0.0 or off > radius:
		return INF
	var at := (along - sqrt(radius * radius - off * off)) / steep
	var height := from.y + direction.y * at - other.global_position.y
	return at if height > 0.0 and height < _tall(other) else INF


static func _tall(other: Unit) -> float:
	return FLAT if other.is_down() else SITTING if other.wounds.is_sitting() else KNEELING if other.crouching else TALL


static func _zone_at(other: Unit, point: Vector3, direction: Vector3) -> Wounds.Zone:
	var up := (point.y - other.global_position.y) / _tall(other)
	if up > HEAD_FROM and not other.is_down():
		return Wounds.Zone.HEAD
	var flat := Flat.of(direction).normalized()
	var off := Flat.of(other.global_position - point)
	var aside := (off - flat * off.dot(flat)).length()
	if up < BODY_FROM and not other.is_down():
		return Wounds.Zone.HIP if up > HIP_FROM and aside < ARM_FROM and not other.wounds.is_sitting() else Wounds.Zone.LEG
	return Wounds.Zone.ARM if aside > ARM_FROM else Wounds.Zone.CHEST
