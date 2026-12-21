class_name GetAngleAction
extends AIAction
## Getting guns into the fight (operators): teammates near him are shooting at
## someone he can't see from where he is, and they haven't enough guns on him
## (AngleWatch.guns_wanted: more Tactics, fewer needed; untrained, everyone).
## He moves to a spot nearby that can see the enemy, and EngageAction takes over
## once he does. Not any spot:
##
## - His own line to the enemy must be clear of teammates (WeaponHandler.friend_in_line).
## - From Tactics LINES_FROM, not standing in a teammate's line of fire either,
##   and from CROSS_FROM, a way there that crosses in front of nobody's gun.
## - From Tactics UNCHECKED_FROM, nowhere the team hasn't seen and no way there
##   through it (ClearanceMap.is_checked); below that it only costs extra, the
##   less the lower his Tactics. Trained: never in a doorway into an unchecked room.
##
## Tactics also sets how far he looks (SEARCH_MIN to SEARCH_MAX m). Below
## MIN_TACTICS he stays where he is. Not while pinned down, in a room entry, or
## with an enemy in view.

const SCORE := 0.56
## Trained operators leave a man alone in a room cleared less than this.
const ROOM_CLEAR := 0.9
const MIN_TACTICS := 25
const LINES_FROM := 40
const UNCHECKED_FROM := 50
const CROSS_FROM := 60
## Teammates fighting this far (m) away bring him in.
const FIGHT_RANGE := 16.0
const SEARCH_MIN := 3.0
const SEARCH_MAX := 9.0
## Rings (m) and directions searched.
const RINGS: Array[float] = [1.5, 3.0, 4.5, 6.0, 7.5, 9.0]
const DIRECTIONS := 12
## Walking further than this times the search radius is too far.
const DETOUR := 1.7
## Not closer than this (m) to the enemy.
const TOO_CLOSE := 2.5
## Within this (m) of a teammate's line of fire is in it.
const LINE_CLEAR := 0.9
## Costs, in metres of walking: each unchecked metre on the way (scaled down
## with Tactics below UNCHECKED_FROM), crossing a teammate's line.
const UNCHECKED_COST := 3.0
const CROSS_COST := 4.0
## Seconds between searches, and before searching again after finding nothing.
const SEARCH_EVERY := 1.0

var _enemy: Unit
var _spot := Vector3.INF
var _next_search := 0.0


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Getting an angle"


func score() -> float:
	if unit.team != Unit.Team.OPERATORS or unit.data.tactics < MIN_TACTICS or unit.is_down() or unit.is_stunned() \
			or unit.holding or unit.is_held() or unit.is_unavailable() or not unit.cqb_task.is_empty() \
			or unit.is_pinned_down() or unit.perception.has_visible_enemy() or unit.weapon.weapon == null:
		return 0.0
	if unit.time >= _next_search:
		_next_search = unit.time + SEARCH_EVERY
		_enemy = _fight()
		_spot = find_spot(_enemy) if _enemy else Vector3.INF
	return SCORE if _spot != Vector3.INF else 0.0


func enter() -> void:
	unit.tempo_override = 1.0
	unit.go_to(_spot)


func tick(_delta: float) -> void:
	if _spot == Vector3.INF or not is_instance_valid(_enemy):
		return
	unit.look_at_point(_enemy.global_position + Vector3.UP)
	# Judged by the spot, not has_arrived(): that's also true after a stop.
	if Flat.distance(unit.global_position, _spot) > 0.5:
		if unit.has_arrived() or unit.nav_agent.target_position.distance_to(_spot) > 0.3:
			unit.go_to(_spot)
	else:
		unit.stop()


func exit() -> void:
	unit.tempo_override = 0.0
	unit.clear_look()


## The enemy a teammate near him is fighting that wants more guns on him, nearest
## first; null if none.
func _fight() -> Unit:
	var best: Unit = null
	var nearest := INF
	for mate in unit.teammates():
		if mate.is_dead or mate.is_down() or mate.global_position.distance_to(unit.global_position) > FIGHT_RANGE:
			continue
		for contact: Perception.Contact in mate.perception.contacts.values():
			var enemy := contact.unit
			if not contact.visible or not mate.perception.counts(enemy) or not unit.perception.counts(enemy):
				continue
			# Trained: a man in a room nobody has cleared is the entry's job
			# (CqbCoordinator), not a reason to step into its doorway.
			if unit.is_trained() and _behind_uncleared_door(enemy):
				continue
			var distance := unit.global_position.distance_to(enemy.global_position)
			if distance < nearest and _guns_on(enemy) < AngleWatch.guns_wanted(unit):
				best = enemy
				nearest = distance
	return best


## Teammates on their feet who can see him.
func _guns_on(enemy: Unit) -> int:
	var guns := 0
	for mate in unit.teammates():
		if mate.is_dead or mate.is_down() or mate.is_stunned():
			continue
		var contact: Perception.Contact = mate.perception.contacts.get(enemy)
		if contact and contact.visible:
			guns += 1
	return guns


## The best spot within his search radius that can see `enemy` (see the class
## notes), or INF.
func find_spot(enemy: Unit) -> Vector3:
	var map := unit.get_world_3d().navigation_map
	var clearance := unit.get_tree().get_first_node_in_group(&"clearance_map") as ClearanceMap
	var tactics := unit.data.tactics
	var radius := lerpf(SEARCH_MIN, SEARCH_MAX, tactics / 100.0)
	var target := enemy.global_position + Vector3.UP * 1.2
	var shooters: Array[Unit] = []
	for mate in unit.teammates():
		var contact: Perception.Contact = mate.perception.contacts.get(enemy)
		if not mate.is_dead and not mate.is_down() and contact and contact.visible:
			shooters.append(mate)
	var best := Vector3.INF
	var best_cost := INF
	for ring in RINGS:
		if ring > radius:
			break
		for k in DIRECTIONS:
			var wanted := unit.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / DIRECTIONS) * ring
			var point := NavigationServer3D.map_get_closest_point(map, wanted)
			if Flat.distance(point, wanted) > 0.5 or Flat.distance(point, enemy.global_position) < TOO_CLOSE:
				continue
			if not unit.perception.has_line_of_sight(point + Vector3.UP * Unit.EYE_HEIGHT, target):
				continue
			if unit.weapon.friend_in_line(enemy.global_position, point) != null:
				continue
			if tactics >= LINES_FROM and shooters.any(func(mate: Unit) -> bool: return _near_line(point, mate.global_position, enemy.global_position)):
				continue
			if unit.is_trained() and _in_unchecked_funnel(point, clearance):
				continue
			var path := NavigationServer3D.map_get_path(map, unit.global_position, point, true)
			var walk := Flat.path_length(path)
			if path.is_empty() or walk > radius * DETOUR:
				continue
			var cost := walk
			var unchecked := _unchecked_metres(path, clearance)
			if unchecked > 0:
				if tactics >= UNCHECKED_FROM:
					continue
				cost += unchecked * UNCHECKED_COST * tactics / float(UNCHECKED_FROM)
			if tactics >= CROSS_FROM and _crosses(path, shooters, enemy):
				cost += CROSS_COST
			if cost < best_cost:
				best_cost = cost
				best = point
	return best


## Within LINE_CLEAR of the line from `from` to `to`, between them.
static func _near_line(point: Vector3, from: Vector3, to: Vector3) -> bool:
	var a := Flat.of(from)
	var b := Flat.of(to)
	var p := Flat.of(point)
	var along := (p - a).dot((b - a).normalized())
	if along < 0.3 or along > a.distance_to(b):
		return false
	return Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p) < LINE_CLEAR


## Metres of the way (sampled each metre) on ground nobody has seen.
func _unchecked_metres(path: PackedVector3Array, clearance: ClearanceMap) -> int:
	if clearance == null:
		return 0
	var count := 0
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var steps := maxi(1, ceili(a.distance_to(b)))
		for s in steps:
			if not clearance.is_checked(a.lerp(b, (s + 1) / float(steps))):
				count += 1
	return count


## Whether the way there passes through a teammate's line of fire.
func _crosses(path: PackedVector3Array, shooters: Array[Unit], enemy: Unit) -> bool:
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var steps := maxi(1, ceili(a.distance_to(b) / 0.5))
		for s in steps:
			var q := a.lerp(b, (s + 1) / float(steps))
			for mate in shooters:
				if _near_line(q, mate.global_position, enemy.global_position):
					return true
	return false


## In the funnel of a doorway into somewhere unchecked, or of one taking heavy
## fire.
func _in_unchecked_funnel(point: Vector3, clearance: ClearanceMap) -> bool:
	for door: Doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
		if door.in_funnel(point) and (door.fire_through() >= Doorway.HEAVY_FIRE or clearance and door.leads_unchecked(clearance)):
			return true
	return false


## The enemy is in a room under ROOM_CLEAR clear and he isn't in it.
func _behind_uncleared_door(enemy: Unit) -> bool:
	var clearance := unit.get_tree().get_first_node_in_group(&"clearance_map") as ClearanceMap
	if clearance == null:
		return false
	var rooms := unit.get_tree().get_nodes_in_group(&"rooms")
	var room := Room.find_at(rooms, enemy.global_position + Vector3.UP * 0.2)
	if room == null or room.hallway or clearance.room_progress(room) >= ROOM_CLEAR:
		return false
	return not room.contains_point(unit.global_position + Vector3.UP * 0.2)
