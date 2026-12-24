class_name MedicAction
extends AIAction
## Patching people up between fights.
##
## **Medic** (an operator with a trauma kit): a teammate on the floor or
## bleeding badly comes first, then anyone bleeding, then anyone badly hurt once
## nobody has a job for him; then suspects in custody who are bleeding. He goes
## over, kneels and works on him: done, the bleeding stops (Wounds.bleed), a
## downed man gets up and the wounded gets some health back. A medic who has
## done it a lot (MEDIC position XP) is quicker and does more; each patient is
## medic XP.
##
## **Field aid** (anyone else): a tourniquet or a chest seal on someone bleeding
## who hasn't had one since his last wound (Wounds.dressed): himself first, then
## a teammate, then a suspect in custody. It takes longer than a medic and only
## slows the bleeding (Wounds.FIELD_AID), it doesn't stop it.

## Hurt this badly (share of health) is worth seeing to.
const HURT := 0.7
## How far (m) he'll go to someone, and how close he has to be to work on him.
const REACH := 25.0
const BESIDE := 1.1
## Seconds it takes and health it gives back, rank 0 to rank 5.
const TIME_LOW := 7.0
const TIME_HIGH := 3.0
const HEAL_LOW := 10.0
const HEAL_HIGH := 35.0
## Field aid: seconds it takes, Tactics 0 to 100 (on himself, SELF_SLOWER
## times that: one-handed, and he can't see it well).
const FIELD_TIME_LOW := 14.0
const FIELD_TIME_HIGH := 8.0
const SELF_SLOWER := 1.25
## From this Tactics, no aid in view of unchecked space unless he's bleeding badly.
const EXPOSED_TACTICS := 50
## Already at it, he only stops for unchecked space that stays in sight this
## long (s): a gap that opens and shuts as he walks over isn't a reason.
const EXPOSED_FOR := 0.8
## Nobody is seen to twice within this long (s).
const AGAIN := 25.0
## Seconds since the last live enemy was seen or heard of before he gets to work.
const CALM_FOR := 4.0
const DOWN_SCORE := Scores.MEDIC_DOWN
## Bleeding this fast (health/s) is as urgent as a man on the floor.
const BLEEDING_BADLY := 0.3
const HURT_SCORE := Scores.MEDIC_HURT
## Field aid on someone else (a teammate first, a suspect less so) and on himself.
const FIELD_SCORE := Scores.FIELD_AID
const SUSPECT_SCORE := Scores.SUSPECT_AID

var _patient: Unit
var _work := 0.0
var _knelt := false


func _init(p_unit: Unit) -> void:
	super(p_unit)
	label = "Treating"


func is_medic() -> bool:
	return unit.loadout.has_kind(UtilityData.Kind.MEDKIT)


func score() -> float:
	if not unit.is_threat() or unit.holding or unit.perception.has_visible_enemy() or unit.is_under_fire():
		return 0.0
	if _fight_on():
		return 0.0
	var patient := _who()
	if patient == null:
		return 0.0
	# The trained don't kneel down to a dressing with unchecked space looking at
	# them unless someone's bleeding out: they clear it or get off it first.
	var exposed := unit.perception.has_threat and (unit.brain.current != self or unit.perception.threat_for() > EXPOSED_FOR)
	if unit.data.tactics >= EXPOSED_TACTICS and exposed and patient.wounds.bleed < BLEEDING_BADLY:
		return 0.0
	if patient.team != unit.team:
		return SUSPECT_SCORE
	if not is_medic():
		return FIELD_SCORE if patient.wounds.bleed >= BLEEDING_BADLY or patient == unit else FIELD_SCORE * 0.9
	if patient.is_down() or patient.wounds.bleed >= BLEEDING_BADLY:
		return DOWN_SCORE
	if patient.wounds.is_bleeding():
		return FIELD_SCORE
	return HURT_SCORE if unit.cqb_task.is_empty() and not unit.has_order else 0.0


## Between fights only: no live enemy seen or heard of in the last few seconds.
func _fight_on() -> bool:
	return unit.perception.contacts.values().any(func(contact: Perception.Contact) -> bool:
		return is_instance_valid(contact.unit) and contact.unit.is_threat() and unit.time - contact.last_seen < CALM_FOR)


## Who needs him most. Field aid: his own bleeding first. Then teammates (on the
## floor, bleeding, worst hurt), then suspects in custody who are bleeding.
func _who() -> Unit:
	if unit.wounds.is_bleeding() and _needs(unit):
		return unit
	# Sitting on the floor: only himself.
	if unit.wounds.is_grounded():
		return null
	var best: Unit = null
	var best_key := -INF
	for node in unit.get_tree().get_nodes_in_group(&"casualties") + unit.teammates():
		var mate := node as Unit
		if mate == null or mate == unit or not _needs(mate):
			continue
		var claimed: Unit = mate.get_meta(&"medic") if mate.has_meta(&"medic") else null
		if claimed and claimed != unit and is_instance_valid(claimed) and not claimed.is_dead:
			continue
		var key := (100.0 if mate.is_down() else 0.0) + mate.wounds.bleed * 60.0 - mate.health / mate.max_health * 50.0 \
				- unit.global_position.distance_to(mate.global_position) - (500.0 if mate.team != unit.team else 0.0)
		if key > best_key:
			best_key = key
			best = mate
	return best


func _needs(mate: Unit) -> bool:
	if not is_instance_valid(mate) or mate.is_dead or unit.global_position.distance_to(mate.global_position) > REACH:
		return false
	if mate.team != unit.team:
		# A suspect: only once he's no danger, and only for the bleeding.
		return mate.wounds.is_bleeding() and (is_medic() or not mate.wounds.dressed) \
				and mate.custody in [Unit.Custody.SURRENDERED, Unit.Custody.IN_CUSTODY]
	if not is_medic():
		return mate.wounds.is_bleeding() and not mate.wounds.dressed
	return (mate.is_down() or mate.wounds.is_bleeding() or mate.health < mate.max_health * HURT) \
			and (mate.wounds.is_bleeding() or mate.time - float(mate.get_meta(&"treated_at", -INF)) > AGAIN)


func enter() -> void:
	_patient = _who()
	_work = 0.0
	if _patient:
		_patient.set_meta(&"medic", unit)
		var field := "Chest seal" if _patient.wounds.chest > 0 else "Packing the wound"
		if _patient == unit:
			label = "%s on himself" % field
		elif not is_medic():
			label = "%s on %s" % [field, _patient.data.callsign if _patient.team == unit.team else "suspect"]
		else:
			label = "Treating %s" % (_patient.data.callsign if _patient.team == unit.team else "suspect")


func tick(delta: float) -> void:
	if _patient == null or not _needs(_patient):
		return
	if _patient != unit and Flat.distance(unit.global_position, _patient.global_position) > BESIDE:
		unit.go_to(_patient.global_position)
		return
	unit.stop()
	if _patient != unit:
		unit.look_at_point(_patient.global_position)
	if not unit.crouching and not unit.wounds.is_sitting():
		unit.crouching = true
		_knelt = true
	_work += delta
	# Hands on the wound: pressing, packing, sealing.
	unit.model.work_at(_patient.model.chest_point(), UnitModel.Work.TREAT)
	if not is_medic():
		var time := lerpf(FIELD_TIME_LOW, FIELD_TIME_HIGH, unit.data.tactics / 100.0) * (SELF_SLOWER if _patient == unit else 1.0)
		if _work < time:
			return
		_patient.wounds.field_dress()
		unit.shout("Sealed it. He's still bleeding, get a medic." if _patient != unit else "Okay... that's slowed it.",
				SpeechLayer.Priority.CHATTER, 2.0, SpeechLayer.Voice.TALK)
		_done()
		return
	var skill := unit.data.position_skill(OperatorData.Position.MEDIC)
	if _work < lerpf(TIME_LOW, TIME_HIGH, skill):
		return
	_patient.wounds.bleed = 0.0
	_patient.remove_from_group(&"casualties")
	if _patient.team != unit.team:
		unit.earn(OperatorData.Position.MEDIC, 1)
		unit.shout("He'll live. Bleeding's stopped.", SpeechLayer.Priority.CHATTER, 2.0, SpeechLayer.Voice.TALK)
		_patient.set_meta(&"treated_at", _patient.time)
		_done()
		return
	if _patient.is_down():
		# Up he gets: what's left of the time on the floor is the getting up.
		_patient.wounds.down = minf(_patient.wounds.down, Wounds.RISE_TIME)
		_patient.wounds.freaked = false
	_patient.health = minf(_patient.max_health, _patient.health + lerpf(HEAL_LOW, HEAL_HIGH, skill))
	_patient.set_meta(&"treated_at", _patient.time)
	unit.earn(OperatorData.Position.MEDIC, 2)
	unit.shout("You're good. Up you get.", SpeechLayer.Priority.CHATTER, 2.0, SpeechLayer.Voice.TALK)
	_done()


func _done() -> void:
	_release()
	_work = 0.0
	unit.brain.think_now()


func _release() -> void:
	if _patient and is_instance_valid(_patient) and _patient.has_meta(&"medic") and _patient.get_meta(&"medic") == unit:
		_patient.remove_meta(&"medic")
	_patient = null


func exit() -> void:
	_release()
	if _knelt:
		unit.crouching = false
		_knelt = false
	let_go()


func ties_up() -> bool:
	return _work > 0.0
