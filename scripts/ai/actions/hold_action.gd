class_name HoldAction
extends AIAction
## Default: stand still. Watch unchecked space if there is any in sight,
## otherwise the guard direction.


func _init(p_unit: Unit) -> void:
	super(p_unit)
	needs = Needs.NOTHING
	label = "Hold"


func score() -> float:
	return Scores.HOLD


func enter() -> void:
	unit.stop()
	unit.clear_look()


func tick(_delta: float) -> void:
	if unit.team == Unit.Team.HOSTILES and unit.data.level >= 4 and unit.is_threat():
		var nearest := INF
		var angle := Vector3.INF
		for door: Doorway in unit.get_tree().get_nodes_in_group(&"doorways"):
			var distance := unit.global_position.distance_squared_to(door.global_position)
			if distance < nearest and unit.perception.has_line_of_sight(unit.eye_position(), door.global_position + Vector3.UP):
				nearest = distance
				angle = door.global_position
		if angle != Vector3.INF:
			unit.look_at_point(angle)
			return
	unit.watch_threats()
