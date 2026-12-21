class_name RampageAction
extends AIAction
## An active shooter with no one in sight: walks from room to room and fires
## every few seconds. The shots are only heard (see Hearing): nothing is shown
## being hit. This is what makes an active-threat mission urgent.

const WALK_SPEED := 0.55
const VOLLEY_MIN := 4.0
const VOLLEY_MAX := 9.0
const NOTICE_RANGE := 10.0

var _volley_timer := 0.0
var _has_target := false


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Rampage"


func score() -> float:
	return 0.3


func enter() -> void:
	unit.tempo_override = WALK_SPEED
	_volley_timer = randf_range(1.0, VOLLEY_MAX)
	_pick_destination()


func tick(delta: float) -> void:
	if unit.staged:
		unit.stop()
		_has_target = false
		return
	# A door going in close by turns his head; a quiet entry doesn't.
	var contact := unit.perception.latest_unseen_contact()
	if contact and unit.global_position.distance_to(contact.last_position) < NOTICE_RANGE:
		unit.look_at_point(contact.last_position)
	else:
		unit.clear_look()
	if not _has_target or unit.has_arrived():
		_pick_destination()
	_volley_timer -= delta
	if _volley_timer <= 0.0:
		_volley_timer = randf_range(VOLLEY_MIN, VOLLEY_MAX)
		Hearing.gunfire(unit)
		if unit.weapon.weapon:
			Sfx.play(unit, Sfx.gun_name(unit.weapon.weapon, unit.training))


func exit() -> void:
	let_go()


func _pick_destination() -> void:
	var rooms := unit.get_tree().get_nodes_in_group(&"rooms")
	if rooms.is_empty():
		_has_target = false
		return
	var room: Room = rooms[randi() % rooms.size()]
	var box := room.get_aabb()
	var point := Vector3(randf_range(box.position.x + 1.0, box.end.x - 1.0), 0.0,
		randf_range(box.position.z + 1.0, box.end.z - 1.0))
	point = NavigationServer3D.map_get_closest_point(unit.get_world_3d().navigation_map, point)
	unit.go_to(point)
	_has_target = true
