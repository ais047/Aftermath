class_name SquadCoordinator
extends Node
## Squad-level brain. Shares what each member sees with the others. With a
## route (autoplay), it also moves the squad through it as a team: nobody
## moves on until everyone has reached the current point. Without one, the
## player gives the orders (SquadCommand). Also runs the fire teams the
## player groups operators into (FireTeam).

signal route_completed

## Distance between squad members in the formation.
@export var spacing := 1.0

var members: Array[Unit] = []
var route: Array[Vector3] = []
var teams: Array[FireTeam] = []
## Where each position goes in a team's file by default, front first
## (GameState.by_file_order); the squad's own order is what counts.
const FILE_ORDER := {
	OperatorData.Position.POINT: 0, OperatorData.Position.BREACHER: 1, OperatorData.Position.RIFLEMAN: 2,
	OperatorData.Position.MEDIC: 3, OperatorData.Position.MARKSMAN: 4,
}

var _index := -1


func setup(p_members: Array[Unit], p_route: Array[Vector3]) -> void:
	members = p_members
	route = p_route
	_index = -1
	for member in members:
		member.perception.contact_spotted.connect(_on_contact_spotted.bind(member))
	if not route.is_empty():
		_advance()


func _physics_process(_delta: float) -> void:
	for team in teams:
		team.update()
	if _index < 0 or _index >= route.size():
		return
	for member in alive_members():
		if member.has_order:
			return
	_advance()


## Puts these operators in a new fire team (out of any old one), in squad
## order, so the lowest number is the point man.
func make_team(units: Array[Unit]) -> FireTeam:
	ungroup(units)
	var index := 0
	while index < FireTeam.NAMES.size() - 1 and teams.any(func(t: FireTeam) -> bool: return t.name == FireTeam.NAMES[index]):
		index += 1
	var team := FireTeam.new(FireTeam.NAMES[index], FireTeam.COLORS[index])
	# The file goes in squad order, which the player sets in the hub (by default
	# the point man leads, the breacher right behind him, the marksman last:
	# GameState.by_file_order).
	var ordered := units.duplicate()
	ordered.sort_custom(func(a: Unit, b: Unit) -> bool: return members.find(a) < members.find(b))
	for unit: Unit in ordered:
		team.add(unit)
	teams.append(team)
	_carry_on(team)
	return team


## A team put together while its point man is on an order: the rest fall in
## behind him on it, not stand where they were (they'd have no order of their
## own, and an entry only takes teammates who are following).
func _carry_on(team: FireTeam) -> void:
	var lead := team.leader()
	if lead == null or not lead.has_order or team.alive_members().size() < 2:
		return
	if lead.cqb_task.is_empty():
		team.order(lead.order_position, lead.order_facings[0] if not lead.order_facings.is_empty() else Vector3.ZERO, false, lead.order_room, lead.order_area, lead.approach)
		return
	# Mid-entry: they catch up once he's through.
	team.moving = true
	for member in team.alive_members():
		if member != lead and member.cqb_task.is_empty():
			member.follow_team()


## Splits these operators into pairs, the way the squad works by default: as
## many pairs as there are two of them, the odd man making one a three. The men
## go round the pairs in squad order, so every pair has one from the front of
## the file (four men: 1 and 3 are Alpha, 2 and 4 Bravo).
func pair_up(units: Array[Unit]) -> void:
	var ordered: Array[Unit] = units.filter(func(unit: Unit) -> bool: return not unit.is_dead)
	ordered.sort_custom(func(a: Unit, b: Unit) -> bool: return members.find(a) < members.find(b))
	if ordered.is_empty():
		return
	# Out of the old teams first, so the new ones are named Alpha, Bravo... in turn.
	ungroup(ordered)
	var count := maxi(1, ordered.size() / 2)
	var groups: Array = []
	for i in count:
		groups.append([] as Array[Unit])
	for i in ordered.size():
		groups[i % count].append(ordered[i])
	for group: Array[Unit] in groups:
		make_team(group)


## These operators join someone's team, in file right behind them. Returns the
## team.
func stack_on(units: Array[Unit], target: Unit) -> FireTeam:
	var team := target.fire_team if target.fire_team else make_team([target] as Array[Unit])
	var place := 0
	for member in members:
		if member in units and member != target and not member.is_dead:
			team.fall_in(member, target, place)
			place += 1
	teams = teams.filter(func(t: FireTeam) -> bool: return not t.members.is_empty())
	team.form_up()
	return team


## Takes these operators out of their teams; empty teams are dropped.
func ungroup(units: Array[Unit]) -> void:
	for unit in units:
		if unit.fire_team:
			unit.fire_team.remove(unit)
	teams = teams.filter(func(t: FireTeam) -> bool: return not t.members.is_empty())


func alive_members() -> Array[Unit]:
	var result: Array[Unit] = []
	for member in members:
		if not member.is_dead:
			result.append(member)
	return result


## Tells every living member about an enemy at its current position.
func share_contact(enemy: Unit, except: Unit = null) -> void:
	for member in alive_members():
		if member != except:
			member.perception.report_contact(enemy, enemy.global_position)


func _advance() -> void:
	_index += 1
	if _index >= route.size():
		route_completed.emit()
		return
	var squad := alive_members()
	if squad.is_empty():
		return
	var point := route[_index]
	var previous := route[_index - 1] if _index > 0 else _centroid(squad)
	var approach := point - previous
	approach.y = 0.0
	approach = approach.normalized() if approach.length_squared() > 0.01 else Vector3.FORWARD
	var side := approach.cross(Vector3.UP).normalized()
	# Two-wide column behind the point.
	for i in squad.size():
		var row := i / 2
		var column := i % 2
		var offset := -approach * row * spacing + side * (column - 0.5) * spacing
		squad[i].give_order(point + offset, approach)


func _centroid(units: Array[Unit]) -> Vector3:
	var sum := Vector3.ZERO
	for u in units:
		sum += u.global_position
	return sum / units.size()


func _on_contact_spotted(enemy: Unit, spotter: Unit) -> void:
	share_contact(enemy, spotter)
