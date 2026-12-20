extends SceneTree
## Rounds hit whatever is in their way, and guns are kept off teammates.
##   godot4 --headless --fixed-fps 60 -s tools/bullet_test.gd

const HERE := Vector3(-1.5, 0, 4.5)
var _failed := false
var _mission


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(11)
	_mission = load("res://scenes/mission/maps/mout_house.tscn").instantiate()
	root.add_child(_mission)
	await _mission.started
	for hostile in _mission.hostiles:
		hostile.set_dormant(true)
	var ops: Array = _mission.operators
	var one = ops[0]
	var mate = ops[1]
	var enemy = _mission.hostiles[0]
	for unit in ops:
		unit.fire_team = null
		unit.brain.set_physics_process(false)
		unit.global_position = Vector3(-12, 0, 12 + ops.find(unit) * 2)
		for stat in unit.data.STATS:
			unit.data.set_stat(stat, 70)
	enemy.set_dormant(false)
	enemy.brain.set_physics_process(false)
	# Out in the open, the lane runs along X.
	var lane := Vector3(-12, 0, 9)
	one.global_position = lane
	enemy.global_position = lane + Vector3(6, 0, 0)
	await _settle(5)
	var ballistics = load("res://scripts/ai/ballistics.gd")
	var from: Vector3 = ballistics.origin(one)
	var chest := Vector3.UP * 1.2
	_expect(ballistics.trace(one, from, enemy.global_position + chest).body == enemy, "a clear shot lands")
	mate.global_position = lane + Vector3(3, 0, 0)
	await _settle(2)
	_expect(ballistics.trace(one, from, enemy.global_position + chest).body == mate, "a teammate in the way takes it")
	mate.global_position = lane + Vector3(9, 0, 0)
	_expect(ballistics.trace(one, from, enemy.global_position + chest, enemy).body == mate, "past him, it hits the one behind")
	var wall: Dictionary = ballistics.trace(one, from, Vector3(-3, 1.2, 5))
	_expect(wall.body == null and wall.object != null and wall.point.distance_to(from) < 12.0, "a wall stops it")
	var missed := 0
	for shot in 200:
		missed += int(ballistics.trace(one, from, ballistics.wide(one, enemy)).body != enemy)
	_expect(missed == 200, "a miss goes past him (%d of 200)" % missed)
	# Holding fire for a teammate in, beside or behind the line.
	_expect(one.weapon.friend_in_line(enemy.global_position) == mate, "trained: minds who is behind him")
	one.data.set_stat(&"tactics", 20)
	_expect(one.weapon.friend_in_line(enemy.global_position) == null, "untrained: doesn't")
	one.data.set_stat(&"tactics", 70)
	mate.global_position = lane + Vector3(3, 0, 0.5)
	_expect(one.weapon.friend_in_line(enemy.global_position) == mate, "trained: keeps wide of one beside the line")
	mate.global_position = lane + Vector3(3, 0, 1.2)
	_expect(one.weapon.friend_in_line(enemy.global_position) == null, "well clear is clear")
	# How the gun is held. LOW 0, HIGH 1, UP 2.
	enemy.set_dormant(true)
	mate.global_position = lane + Vector3(0, 0, 8)
	one.perception.contacts.clear()
	one.perception.angle_point = Vector3.INF
	one.face_direction(Vector3.RIGHT, true)
	_expect(await _carry(one, Vector3.INF) == 0, "nothing to aim at: low ready")
	_expect(await _carry(one, lane + Vector3(6, 0, 0)) == 2, "an angle to hold: up")
	mate.global_position = lane + Vector3(3, 0, 0)
	_expect(await _carry(one, lane + Vector3(6, 0, 0)) == 0, "a teammate in front: down")
	mate.global_position = lane + Vector3(1.0, 0, 0)
	_expect(await _carry(one, lane + Vector3(6, 0, 0)) == 1, "right behind someone: muzzle up")
	# Turning round past him: down on the way, up again at the far side.
	mate.global_position = lane + Vector3(0, 0, 2.5)
	one.face_direction(Vector3.RIGHT, true)
	await _carry(one, lane + Vector3(6, 0, 0))
	var swept := 0
	var back := lane + Vector3(-6, 0, 0.5)
	for frame in 200:
		one.perception.angle_point = back
		one.look_at_point(back)
		await physics_frame
		if one.is_facing(mate.global_position, 8.0) and one.weapon.readiness > 0.5:
			swept += 1
	_expect(swept == 0, "nobody gets swept on the way round (%d frames)" % swept)
	_expect(one.is_facing(back, 5.0) and one.weapon.is_up(), "and the gun is up again after")
	# Hitting your own.
	var health: float = mate.health
	var kills: int = one.kills
	mate.take_hit(20.0, 1, one)
	_expect(mate.health < health and not mate.perception.contacts.has(one), "a teammate's round hurts, and doesn't make him an enemy")
	mate.take_hit(500.0, 0, one)
	_expect(mate.is_dead and one.kills == kills, "and killing him isn't a kill")
	print("BULLET TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


## Holds an angle for a second and says how the gun ends up.
func _carry(unit, angle: Vector3) -> int:
	for frame in 60:
		unit.perception.angle_point = angle
		if angle == Vector3.INF:
			unit.clear_look()
		else:
			unit.look_at_point(angle)
		await physics_frame
	return unit.weapon.carry


func _settle(frames: int) -> void:
	for frame in frames:
		await physics_frame


func _expect(ok: bool, what: String) -> void:
	if not ok:
		print("WRONG: ", what)
		_failed = true
