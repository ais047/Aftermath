class_name CrawlAction
extends AIAction
## Shot through the hip, he never stands again (Wounds.is_grounded), but he
## doesn't have to sit alone where he was hit: with nobody in sight he drags
## himself along the floor on his forearms (UnitModel.Pose.CRAWL) to the nearest
## teammate on his feet, a medic first, and sits by him. Strength decides how
## fast (Unit.crawl_speed). A gunman in sight ends it: he fights from where he
## lies.

## Close enough to the man he's crawling to (m), and how far he'll go to one.
const BESIDE := 1.4
const REACH := 20.0
## A medic counts as this many metres nearer than he is.
const MEDIC_PULL := 6.0
## Seconds between looks for who's nearest.
const RETHINK := 1.0

var _to: Unit
var _next_look := 0.0


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Crawling"


func score() -> float:
	if unit.wounds.hips == 0 or unit.wounds.is_winded() or unit.is_down() or unit.is_held() \
			or unit.perception.has_visible_enemy() or unit.is_captive():
		return 0.0
	if _to == null or not _is_good(_to) or unit.time >= _next_look:
		_next_look = unit.time + RETHINK
		_to = _nearest()
	if _to == null or Flat.distance(unit.global_position, _to.global_position) <= BESIDE:
		return 0.0
	return Scores.CRAWL


func enter() -> void:
	unit.crawling = true
	unit.clear_look()
	unit.model.pose = UnitModel.Pose.CRAWL
	unit.shout("I can't walk! Coming to you!", SpeechLayer.Priority.CHATTER, 2.0, SpeechLayer.Voice.TALK)


func tick(_delta: float) -> void:
	if _to == null:
		return
	label = "Crawling to %s" % _to.data.callsign
	unit.model.pose = UnitModel.Pose.CRAWL
	var spot := Nav.floor_at(unit, _to.global_position)
	unit.go_to(spot if spot != Vector3.INF else _to.global_position)


func exit() -> void:
	unit.crawling = false
	unit.stop()
	if not unit.is_dead and not unit.is_captive():
		unit.model.pose = UnitModel.Pose.CROUCH if unit.crouching else UnitModel.Pose.STAND


## The teammate to crawl to: on his feet and near enough, a medic first.
func _nearest() -> Unit:
	var best: Unit = null
	var best_cost := INF
	for mate: Unit in unit.teammates():
		if not _is_good(mate):
			continue
		var distance := Flat.distance(unit.global_position, mate.global_position)
		if distance > REACH:
			continue
		var cost := distance - (MEDIC_PULL if mate.loadout.has_kind(UtilityData.Kind.MEDKIT) else 0.0)
		if cost < best_cost:
			best = mate
			best_cost = cost
	return best


func _is_good(mate: Unit) -> bool:
	return is_instance_valid(mate) and mate != unit and not mate.is_dead and not mate.is_down() \
			and not mate.wounds.is_grounded()
