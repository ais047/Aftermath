class_name PanicAction
extends AIAction
## Short interruption that preserves the order queue. The Nerve clock always
## releases the unit, even if the chosen cover is blocked.
const FLEE_DISTANCE := 8.0
const COVER_RADIUS := 4.0
const FIRE_PENALTY := 0.55
const LABELS := {Mind.Plan.RUN: "Running", Mind.Plan.FREEZE: "Frozen", Mind.Plan.SPRAY: "Firing wildly", Mind.Plan.DUCK: "Fall back"}

var _stage := Nerve.Stage.STEADY
var _was_low := false
var _firing := false
var _plan := Mind.Plan.DUCK


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Pinned"


func score() -> float:
	if unit.custody == Unit.Custody.SURRENDERED and unit.hostile_role == Unit.HostileRole.GUARD:
		return 1.5
	if not unit.is_threat() or unit.wounds.is_grounded():
		return 0.0
	if unit.brain.mind.plan == Mind.Plan.GIVE_UP:
		return 1.25
	# Pinned, but fighting back.
	if unit.nerve.stage == Nerve.Stage.PINNED and unit.brain.mind.plan == Mind.Plan.FIGHT:
		return 0.0
	return 1.25 if unit.nerve.stage >= Nerve.Stage.PINNED else 0.0


func enter() -> void:
	_was_low = unit.crouching
	_respond()


func _respond() -> void:
	unit.stop()
	_stage = unit.nerve.stage
	_firing = false
	if unit.custody == Unit.Custody.SURRENDERED:
		return
	# What he does in a panic is the Mind's choice.
	var broken := _stage == Nerve.Stage.BROKEN or unit.brain.mind.plan == Mind.Plan.GIVE_UP
	_plan = unit.brain.mind.plan
	label = LABELS.get(_plan, "Pinned") if broken else "Pinned"
	if broken and unit.team == Unit.Team.HOSTILES:
		if unit.hostile_role == Unit.HostileRole.ACTIVE_SHOOTER:
			_flee()
			return
		if unit.hostile_role == Unit.HostileRole.FUGITIVE or _plan == Mind.Plan.GIVE_UP:
			unit.set_custody(Unit.Custody.SURRENDERED)
			unit.shout("I give up!", SpeechLayer.Priority.SUSPECT)
			return
	if broken and _plan == Mind.Plan.SPRAY:
		_firing = true
		return
	if broken and _plan == Mind.Plan.FREEZE:
		unit.crouching = true
		return
	if broken and _plan == Mind.Plan.RUN:
		if unit.team == Unit.Team.HOSTILES and not unit.is_armed() and unit.hostile_role == Unit.HostileRole.GUARD:
			# Nothing in his hands: he's not falling back, he's off.
			unit.bolt()
			return
		_flee()
		return
	var threats: Array[Vector3] = []
	for contact: Perception.Contact in unit.perception.contacts.values():
		if contact.visible and contact.unit.is_threat():
			threats.append(contact.unit.eye_position())
	if threats.is_empty() and unit.nerve.source != Vector3.INF:
		threats.append(unit.nerve.source)
	var spot := Cover.find(unit, threats, COVER_RADIUS)
	if not spot.is_empty():
		unit.go_to(spot.point)
	elif broken:
		_flee()
	else:
		# Nowhere to hide: get low and shoot back.
		unit.crouching = true
		_firing = not threats.is_empty()


func _flee() -> void:
	var away := -unit.facing()
	if unit.nerve.source != Vector3.INF:
		away = unit.global_position - unit.nerve.source
		away.y = 0
	var point := unit.global_position + away.normalized() * FLEE_DISTANCE
	if unit.team == Unit.Team.HOSTILES and unit.hostile_role == Unit.HostileRole.GUARD and unit.data.level >= 4:
		var best_route := 0.0
		for door: Doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
			var offset := door.global_position - unit.global_position
			if offset.length() > FLEE_DISTANCE or offset.dot(away.normalized()) <= best_route:
				continue
			var side := signf(offset.dot(door.normal()))
			if door.room_on_side(side) != null and unit.perception.has_line_of_sight(unit.eye_position(), door.global_position + Vector3.UP):
				best_route = offset.dot(away.normalized())
				point = door.global_position + door.normal() * side * 2.0
	if unit.team == Unit.Team.OPERATORS:
		var best := INF
		for friend in unit.teammates():
			if friend.nerve.stage != Nerve.Stage.STEADY:
				continue
			var distance := unit.global_position.distance_to(friend.global_position)
			if distance < best:
				best = distance
				point = friend.global_position
	unit.tempo_override = 1.1
	unit.go_to(NavigationServer3D.map_get_closest_point(unit.get_world_3d().navigation_map, point))


func tick(delta: float) -> void:
	if unit.custody == Unit.Custody.SURRENDERED:
		# Keep the arrest contact alive if cover hides a kneeling guard.
		for officer: Unit in unit.get_tree().get_nodes_in_group(&"units"):
			if officer.is_enemy(unit) and officer.perception.contacts.has(unit):
				officer.perception.report_contact(unit, unit.global_position)
		return
	if unit.nerve.stage != _stage:
		_respond()
		return
	if _firing:
		var target := unit.perception.best_target()
		if target:
			unit.look_at_point(target.global_position)
			unit.weapon.try_fire(target, delta)
	elif unit.has_arrived():
		unit.crouching = true


func exit() -> void:
	let_go()
	if unit.is_threat():
		unit.crouching = _was_low
