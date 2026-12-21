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
## Where each position goes in a team's file, front first.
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
	# The point man leads and the marksman brings up the rear; the breacher is
	# right behind the point man, to be at the door first.
	var ordered := units.duplicate()
	ordered.sort_custom(func(a: Unit, b: Unit) -> bool:
		var ka: int = FILE_ORDER[a.data.position]
		var kb: int = FILE_ORDER[b.data.position]
		return ka < kb if ka != kb else members.find(a) < members.find(b))
	for unit: Unit in ordered:
		team.add(unit)
	teams.append(team)
	return team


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
