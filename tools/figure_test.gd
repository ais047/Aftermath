extends SceneTree
## Walks, stops and turns figures through the world and measures how they move: planted
## feet must not skid or sink, the hands must stay on the gun, and a fall must end on the
## floor rather than in it. Getting up must not go through it either, and a hit or a
## flash must leave them upright. Prints FIGURE OK or what's FAILED.
##
##   godot4 --headless --fixed-fps 60 -s tools/figure_test.gd

const STEP := 1.0 / 60.0
## Most a planted foot may slide (m/s, 95th percentile), and a hand be off the gun (m).
const SKID := 0.15
const OFF := 0.035
const GUNS: Array[String] = ["carbine", "shotgun", "smg", "pistol"]

var _model: GDScript
var _rig: GDScript
var _failed := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	# Loaded here: the class needs the autoloads, which aren't there when this compiles.
	_model = load("res://scenes/units/unit_model.gd")
	_rig = load("res://scenes/units/figure_rig.gd")
	for gun in GUNS:
		for aim: float in [0.0, 1.0]:
			for pace: float in [1.2, 1.6, 2.6, 4.0]:
				_walk("%s forward %.1f" % [gun, pace], gun, aim, func(_t: float) -> Vector3: return Vector3.FORWARD * pace, func(_t: float) -> float: return 0.0)
	for aim: float in [0.0, 1.0]:
		_walk("sideways", "carbine", aim, func(_t: float) -> Vector3: return Vector3.RIGHT * 1.6, func(_t: float) -> float: return 0.0)
		_walk("backwards", "carbine", aim, func(_t: float) -> Vector3: return Vector3.BACK * 1.6, func(_t: float) -> float: return 0.0)
		_walk("stop and go", "carbine", aim, func(t: float) -> Vector3: return Vector3.FORWARD * (1.6 if fmod(t, 2.0) < 1.0 else 0.0), func(_t: float) -> float: return 0.0)
		_walk("turn round", "carbine", aim, func(_t: float) -> Vector3: return Vector3.ZERO, func(t: float) -> float: return clampf((t - 0.5) * 4.0, 0.0, PI))
		_walk("curve", "carbine", aim, func(t: float) -> Vector3: return (Vector3.FORWARD * 1.4).rotated(Vector3.UP, t), func(t: float) -> float: return t)
	for id in 12:
		_fall(id)
		_rise(id)
	for zone in [1, 2, 3]:
		_hit(zone)
	for id in 12:
		_cuffed(id)
	for id in 6:
		_being_cuffed(id)
		_crawl(id)
	for gun in GUNS:
		_work(gun, 0.45)
		_work(gun, 1.05)
	for method in 6:
		_door(method, false)
	_door(0, true)
	_kneel_floor()
	print("FIGURE ", "OK" if _failed == 0 else "%d FAILED" % _failed)
	quit(_failed)
	return true


func _figure(id: int, gun: String) -> Node3D:
	var kit := Loadout.new()
	var item: WeaponData = load("res://resources/items/%s.tres" % gun)
	if gun == "pistol":
		kit.secondary = item
	else:
		kit.primary = item
	var figure: Node3D = _model.new()
	figure.appearance_id = id
	root.add_child(figure)
	figure.build(0, kit)
	figure.set_process(false)
	return figure


func _walk(what: String, gun: String, aim: float, velocity: Callable, facing: Callable) -> void:
	var figure := _figure(0, gun)
	figure.aim_override = aim > 0.0
	figure._raise = aim
	var rig: RefCounted = figure._rig
	var skids: Array[float] = []
	var sunk := 0.0
	var off := 0.0
	var last := {}
	for k in 240:
		var now: Vector3 = velocity.call(k * STEP)
		figure.rotation.y = facing.call(k * STEP)
		figure.position += now * STEP
		figure.forced_speed = now.length()
		if now.length() > 0.0:
			figure.forced_direction = (figure.basis.inverse() * now).normalized()
		figure._process(STEP)
		for i in 2:
			var foot: Transform3D = figure.transform * rig.hips.transform * rig.thigh[i].transform * rig.knee[i].transform * rig.foot[i].transform
			for edge: Vector3 in [_rig.BALL, _rig.HEEL]:
				var at := foot * edge
				var key := [i, edge]
				sunk = minf(sunk, at.y)
				if k > 30 and at.y < 0.002 and (last[key] as Vector3).y < 0.002:
					skids.append(at.distance_to(last[key]) / STEP)
				last[key] = at
			var hand: Transform3D = rig.shoulder[i].transform * rig.elbow[i].transform * rig.hand[i].transform
			var palm: Vector3 = _rig.from_hand(Vector3(0.068, 0.014 + (0.012 if i == 1 else _model.GUARD_THICK), 0.008), _rig.side_of(i)) * rig.hand_size
			var held: Vector3 = _model.GRIP_AT if i == 1 else figure._support_point + (Vector3.ZERO if figure._long_gun else _model.GRIP_AT)
			off = maxf(off, (hand * palm).distance_to(figure._gun.transform * held))
	skids.sort()
	var skid: float = skids[int(skids.size() * 0.95)] if not skids.is_empty() else 0.0
	var bad := skid > SKID or sunk < -0.005 or off > OFF or skids.is_empty()
	print("%s %s, gun %s: feet skid %.2f m/s, sink %.0f mm, hands %.0f mm off" % ["FAILED" if bad else "ok", what, "up" if aim > 0.0 else "down", skid, -sunk * 1000.0, off * 1000.0])
	_failed += int(bad)
	figure.free()


func _fall(id: int) -> void:
	var figure := _figure(id, "carbine")
	figure._process(STEP)
	figure.go_down(id % 2 == 0)
	figure.set_process(false)
	for k in 60:
		figure._process(STEP)
	var rig: RefCounted = figure._rig
	var lowest := INF
	var chest: Transform3D = rig.chest()
	for i in 2:
		var foot: Transform3D = rig.hips.transform * rig.thigh[i].transform * rig.knee[i].transform * rig.foot[i].transform
		var arm: Transform3D = chest * rig.shoulder[i].transform * rig.elbow[i].transform
		lowest = minf(lowest, minf((foot * _rig.BALL).y, (foot * _rig.HEEL).y))
		lowest = minf(lowest, (arm * rig.hand[i].position).y)
	var lying: float = (chest * rig.head.position).y
	var bad := lowest < -0.03 or lying > 0.5
	print("%s fall %d: lowest limb %.0f mm, head at %.2f m" % ["FAILED" if bad else "ok", id, lowest * 1000.0, lying])
	_failed += int(bad)
	figure.free()


## Curled up on the floor, then back up.
func _rise(id: int) -> void:
	var figure := _figure(id, "carbine")
	figure.pose = _model.Pose.HURT
	for k in 60:
		figure._process(STEP)
	figure.pose = _model.Pose.STAND
	var rig: RefCounted = figure._rig
	var lowest := INF
	for k in 100:
		figure._process(STEP)
		for i in 2:
			var foot: Transform3D = rig.hips.transform * rig.thigh[i].transform * rig.knee[i].transform * rig.foot[i].transform
			var wrist: Transform3D = rig.chest() * rig.shoulder[i].transform * rig.elbow[i].transform * rig.hand[i].transform
			lowest = minf(lowest, minf(minf((foot * _rig.BALL).y, (foot * _rig.HEEL).y), wrist.origin.y))
	var head: float = (rig.chest() * rig.head.position).y
	var bad: bool = lowest < -0.03 or head < 1.4 or not figure._gun.visible
	print("%s rise %d: lowest limb %.0f mm, head at %.2f m" % ["FAILED" if bad else "ok", id, lowest * 1000.0, head])
	_failed += int(bad)
	figure.free()


## A flinch moves them but they stay up; so do being flashed and reeling.
func _hit(zone: int) -> void:
	var figure := _figure(0, "carbine")
	var rig: RefCounted = figure._rig
	for pose: int in [_model.Pose.STAND, _model.Pose.DAZED, _model.Pose.REEL]:
		for k in 60:
			figure._process(STEP)
		figure.flinch(30.0, zone, null)
		figure.pose = pose
		var before: Vector3 = rig.chest() * rig.head.position
		var moved := 0.0
		var lowest := INF
		for k in 60:
			figure._process(STEP)
			var head: Vector3 = rig.chest() * rig.head.position
			moved = maxf(moved, head.distance_to(before))
			lowest = minf(lowest, head.y)
		var kneels: bool = pose == _model.Pose.REEL and zone == 3
		var bad: bool = moved < 0.05 or lowest < (0.75 if kneels else 1.2)
		print("%s hit zone %d pose %d: head moves %.2f m, lowest %.2f m" % ["FAILED" if bad else "ok", zone, pose, moved, lowest])
		_failed += int(bad)
		figure.pose = _model.Pose.STAND
	figure.free()


## Cuffed: kneeling, both wrists behind the back, together, at the small of the back.
func _cuffed(id: int) -> void:
	var figure := _figure(id, "pistol")
	var rig: RefCounted = figure._rig
	figure.pose = _model.Pose.CUFFED
	for k in 60:
		figure._process(STEP)
	var hands: Array[Vector3] = []
	for i in 2:
		hands.append(figure.to_local(rig.hand[i].global_position))
	var back: float = figure.to_local(rig.hips.global_position).z
	var gap := hands[0].distance_to(hands[1])
	var behind := minf(hands[0].z, hands[1].z) - back
	var height := (hands[0].y + hands[1].y) * 0.5
	var bad: bool = gap > 0.16 or behind < 0.08 or height < 0.35 or height > 0.95 or figure._gun.visible
	print("%s cuffed %d: wrists %.2f m apart, %.2f m behind the hips, %.2f m up" % ["FAILED" if bad else "ok", id, gap, behind, height])
	_failed += int(bad)
	figure.free()


## Being cuffed: the hands come off the head and end up cuffed behind the back,
## never through the floor on the way.
func _being_cuffed(id: int) -> void:
	var figure := _figure(id, "pistol")
	var rig: RefCounted = figure._rig
	figure.pose = _model.Pose.SURRENDER
	for k in 30:
		figure._process(STEP)
	var lowest := INF
	for k in 90:
		figure.being_cuffed(k / 80.0)
		figure._process(STEP)
		for i in 2:
			lowest = minf(lowest, figure.to_local(rig.hand[i].global_position).y)
	var hands: Array[Vector3] = []
	for i in 2:
		hands.append(figure.to_local(rig.hand[i].global_position))
	var back: float = figure.to_local(rig.hips.global_position).z
	var behind := minf(hands[0].z, hands[1].z) - back
	var bad: bool = hands[0].distance_to(hands[1]) > 0.16 or behind < 0.08 or lowest < 0.2
	print("%s being cuffed %d: wrists %.2f m apart, %.2f m behind the hips, lowest %.2f m" % ["FAILED" if bad else "ok", id, hands[0].distance_to(hands[1]), behind, lowest])
	_failed += int(bad)
	figure.free()


## Crawling: low, nothing through the floor, the hands reach out and plant in
## turn, the gun put away.
func _crawl(id: int) -> void:
	var figure := _figure(id, "carbine")
	var rig: RefCounted = figure._rig
	figure.pose = _model.Pose.CRAWL
	figure.forced_speed = 0.4
	var lowest := INF
	var head_top := -INF
	var reach: Array[Vector2] = [Vector2(INF, -INF), Vector2(INF, -INF)]
	var planted := [false, false]
	for k in 180:
		figure._process(STEP)
		if k < 30:
			continue
		for i in 2:
			var foot: Transform3D = rig.hips.transform * rig.thigh[i].transform * rig.knee[i].transform * rig.foot[i].transform
			var hand: Vector3 = figure.to_local(rig.hand[i].global_position)
			lowest = minf(lowest, minf(minf((foot * _rig.BALL).y, (foot * _rig.HEEL).y), hand.y))
			reach[i] = Vector2(minf(reach[i].x, hand.z), maxf(reach[i].y, hand.z))
			planted[i] = planted[i] or hand.y < 0.09
		head_top = maxf(head_top, (rig.chest() * rig.head.position).y)
	var swings := minf(reach[0].y - reach[0].x, reach[1].y - reach[1].x)
	var bad: bool = lowest < -0.03 or head_top > 0.75 or swings < 0.2 or not (planted[0] and planted[1]) or figure._gun.visible
	print("%s crawl %d: lowest %.0f mm, head up to %.2f m, hands swing %.2f m" % ["FAILED" if bad else "ok", id, lowest * 1000.0, head_top, swings])
	_failed += int(bad)
	figure.free()


## Hands work (cuffing): both hands get to the spot, kneeling for a low one, the
## gun put away.
func _work(gun: String, height: float) -> void:
	var figure := _figure(0, gun)
	var rig: RefCounted = figure._rig
	for k in 20:
		figure._process(STEP)
	var spot: Vector3 = figure.global_position + Vector3(0.0, height, -0.55)
	for k in 60:
		figure.work_at(spot)
		figure._process(STEP)
	var off := 0.0
	for i in 2:
		off = maxf(off, rig.hand[i].global_position.distance_to(spot))
	var hips: float = figure.to_local(rig.hips.global_position).y
	var kneels := hips < 0.7
	var bad: bool = off > 0.16 or kneels != (height < 0.75) or figure._gun.visible
	print("%s work %s at %.2f m: hands %.2f m off, hips at %.2f m" % ["FAILED" if bad else "ok", gun, height, off, hips])
	for k in 30:
		figure._process(STEP)
	if not figure._gun.visible:
		print("FAILED work %s: gun not back after" % gun)
		bad = true
	_failed += int(bad)
	figure.free()


## Working a door (UnitModel.door_work, by Breach.Method: OPEN, KICK, SHOTGUN,
## CHARGE, PICK, PRY; `trying` the handle first): the hands get there, picking
## kneels, the kick goes out into the door and the shotgun points at the lock.
func _door(method: int, trying: bool) -> void:
	var names := ["open", "kick", "shotgun", "charge", "pick", "pry"]
	var gun := "shotgun" if method == 2 else "carbine"
	var figure := _figure(0, gun)
	var rig: RefCounted = figure._rig
	for k in 20:
		figure._process(STEP)
	var handle: Vector3 = figure.global_position + Vector3(0.1, 1.0, -0.5)
	var left := 0.9
	var foot_ahead := 0.0
	var lowest := INF
	var hand_off := INF
	var both_off := INF
	var muzzle := 0.0
	for k in 54:
		left = maxf(0.0, left - STEP)
		figure.door_work(method, trying, handle, left)
		figure._process(STEP)
		var foot: Transform3D = rig.hips.transform * rig.thigh[1].transform * rig.knee[1].transform * rig.foot[1].transform
		foot_ahead = maxf(foot_ahead, -(foot * _rig.BALL).z)
		if k >= 30:
			lowest = minf(lowest, minf((foot * _rig.BALL).y, (foot * _rig.HEEL).y))
		hand_off = minf(hand_off, rig.hand[0].global_position.distance_to(handle))
		both_off = minf(both_off, maxf(rig.hand[0].global_position.distance_to(handle), rig.hand[1].global_position.distance_to(handle)))
		if figure._gun:
			muzzle = minf(muzzle, (figure._gun.global_basis * Vector3.FORWARD).normalized().y)
	var hips: float = figure.to_local(rig.hips.global_position).y
	var what: String = "try" if trying else names[method]
	var bad := lowest < -0.04
	var note := ""
	if trying or method == 0:
		bad = bad or hand_off > 0.16 or not figure._gun.visible
		note = "support hand %.2f m off the handle" % hand_off
	elif method == 1:
		bad = bad or foot_ahead < 0.5
		note = "foot %.2f m out" % foot_ahead
	elif method == 2:
		bad = bad or muzzle > -0.25
		note = "muzzle down %.2f" % muzzle
	else:
		bad = bad or both_off > (0.2 if method == 4 else 0.45) or figure._gun.visible or (method == 4 and hips > 0.7)
		note = "hands %.2f m off, hips at %.2f m" % [both_off, hips]
	print("%s door %s: %s, lowest foot %.0f mm" % ["FAILED" if bad else "ok", what, note, lowest * 1000.0])
	_failed += int(bad)
	figure.free()


## Plain kneeling (CROUCH, standing still): how far the feet go into the floor.
func _kneel_floor() -> void:
	var figure := _figure(0, "carbine")
	var rig: RefCounted = figure._rig
	figure.pose = _model.Pose.CROUCH
	for k in 60:
		figure._process(STEP)
	var lowest := INF
	for i in 2:
		var foot: Transform3D = rig.hips.transform * rig.thigh[i].transform * rig.knee[i].transform * rig.foot[i].transform
		lowest = minf(lowest, minf((foot * _rig.BALL).y, (foot * _rig.HEEL).y))
	print("info kneel: lowest foot %.0f mm" % (lowest * 1000.0))
	figure.free()
