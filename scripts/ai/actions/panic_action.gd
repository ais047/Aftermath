class_name PanicAction
extends AIAction
## Breaking under fire: the unit stops fighting and runs away from whoever
## hit it, for a few seconds. Untrained shooters do this when someone armed
## fights back. Whether a hit breaks a unit depends on its composure (see
## Unit.apply_damage). The first piece of morale; trained units rarely break.

const FLEE_DISTANCE := 8.0


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Panic"


func score() -> float:
	return 0.95 if unit.is_panicking() else 0.0


func enter() -> void:
	var away := unit.global_position - unit.panic_source
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 0.01 else -unit.facing()
	var point := unit.global_position + away * FLEE_DISTANCE
	point = NavigationServer3D.map_get_closest_point(unit.get_world_3d().navigation_map, point)
	unit.tempo_override = 1.1
	unit.go_to(point)
	unit.face_direction(away)


func tick(_delta: float) -> void:
	pass


func exit() -> void:
	unit.tempo_override = 0.0
	unit.stop()
