class_name Breach
## How a door gets opened, from what the operators carry and the tempo.
##
## An operator at a closed door always tries the handle first.
## Unlocked: staying quiet they just open it; going in loud they kick it open.
## Locked and quiet: PICK, by someone carrying a lockpick: slow and silent.
## Tactics decides how slow. Nobody has one: it has to be done loudly.
## Locked and loud: it takes a breaching tool, the best one on hand:
## - CHARGE (breaching charge, used up): slow to set, blows the door in and
##   stuns whoever is right behind it.
## - SHOTGUN (anyone carrying one): quick, loud.
## - PRY (Haligan tool): always works. Strength decides how long it takes.
## Without any of those they pick it if they can; with nothing at all they're
## left kicking at it (KICK), which takes a while. Strength decides the odds.
## Every breach but a quiet open or a picked lock is heard through the building.
## Hostiles have the keys: they always just open.

enum Method { OPEN, KICK, SHOTGUN, CHARGE, PICK, PRY }

const LABELS := {
	Method.OPEN: "Open door",
	Method.KICK: "Kick door",
	Method.SHOTGUN: "Shotgun breach",
	Method.CHARGE: "Set charge",
	Method.PICK: "Pick lock",
	Method.PRY: "Pry door",
}
## Seconds of work for one attempt.
const WORK_TIME := {
	Method.OPEN: 0.5,
	Method.KICK: 0.8,
	Method.SHOTGUN: 1.2,
	Method.CHARGE: 3.0,
	Method.PICK: 5.0,
	Method.PRY: 2.2,
}
## Seconds to pick a lock, from the worst Tactics to the best.
const PICK_TIME_MAX := 7.0
const PICK_TIME_MIN := 3.0
## Seconds to pry a door, from the worst Strength to the best.
const PRY_TIME_MAX := 3.2
const PRY_TIME_MIN := 1.4
## Seconds to try the handle before deciding.
const CHECK_TIME := 0.35
## How far each breach is heard (m), regardless of the listener's range.
const NOISE_RANGE := {
	Method.KICK: 20.0,
	Method.PRY: 20.0,
	Method.SHOTGUN: 35.0,
	Method.CHARGE: 45.0,
}
## Enemies this close (m) behind a door that's smashed in are startled (Status).
const STARTLE_RANGE := 7.0
## Stun from a charge on whoever is behind the door (before composure).
const CHARGE_STUN := 3.0


## Who gets a locked door open, and how, as [operator, method]: quietly if they
## want to and can, else the loud way.
static func force(members: Array[Unit], quiet: bool, posture: Posture.Kind) -> Array:
	var silent := choose_quiet(members) if quiet else []
	return silent if not silent.is_empty() else choose(members, posture)


## The best way for one of these operators to get through a locked door, as
## [operator, method]. With lives at stake, speed first; otherwise the
## surest tool first.
static func choose(members: Array[Unit], posture: Posture.Kind) -> Array:
	var order: Array = [Method.SHOTGUN, Method.PRY, Method.CHARGE] \
		if posture == Posture.Kind.ACTIVE_THREAT else [Method.CHARGE, Method.PRY, Method.SHOTGUN]
	for method: Method in order:
		for member in _strongest_first(members):
			if can_use(member, method):
				return [member, method]
	var picker := choose_quiet(members)
	return picker if not picker.is_empty() else [_strongest_first(members)[0], Method.KICK]


## The best operator with a lockpick, for a team that wants to stay quiet, or
## [] if nobody carries one.
static func choose_quiet(members: Array[Unit]) -> Array:
	var best: Unit = null
	for member in members:
		if can_use(member, Method.PICK) and (best == null or member.data.tactics > best.data.tactics):
			best = member
	return [best, Method.PICK] if best else []


## Seconds this operator needs for one attempt.
static func work_time(unit: Unit, method: Method) -> float:
	if method == Method.PICK:
		return lerpf(PICK_TIME_MAX, PICK_TIME_MIN, unit.data.tactics / 100.0)
	if method == Method.PRY:
		return lerpf(PRY_TIME_MAX, PRY_TIME_MIN, unit.data.strength / 100.0)
	return WORK_TIME[method]


static func can_use(unit: Unit, method: Method) -> bool:
	match method:
		Method.CHARGE:
			return has_utility(unit, UtilityData.Kind.BREACHING_CHARGE)
		Method.PICK:
			return has_utility(unit, UtilityData.Kind.LOCKPICK)
		Method.PRY:
			return has_utility(unit, UtilityData.Kind.HALIGAN)
		Method.SHOTGUN:
			return unit.loadout.primary != null and unit.loadout.primary.id == &"shotgun"
	return true


## Chance one kick opens a locked door.
static func kick_chance(unit: Unit) -> float:
	return unit.data.kick_chance()


## Finishes one attempt: opens (or fails to open) the door, makes the noise,
## uses up the charge. Returns true if the door is open.
static func perform(unit: Unit, door: Door, method: Method) -> bool:
	if NOISE_RANGE.has(method):
		Hearing.noise(unit, NOISE_RANGE[method])
	match method:
		Method.KICK:
			if door.locked and randf() >= kick_chance(unit):
				return false
			door.open(unit.global_position, method)
		Method.CHARGE:
			var charge := take_utility(unit, UtilityData.Kind.BREACHING_CHARGE)
			door.blow(unit.global_position)
			_stun_behind(door, unit, charge.radius if charge else 2.5)
		Method.PICK:
			door.open(unit.global_position)
		_:
			door.open(unit.global_position, method)
	if NOISE_RANGE.has(method) and method != Method.CHARGE:
		for other in _units_behind(door, unit, STARTLE_RANGE):
			if unit.is_enemy(other):
				other.status.add(Status.Kind.STARTLED, other.data)
	return true


static func has_utility(unit: Unit, kind: UtilityData.Kind) -> bool:
	for item in unit.loadout.utility:
		if item and item.kind == kind:
			return true
	return false


## Removes one of a kind of utility from the unit's run loadout and returns it.
static func take_utility(unit: Unit, kind: UtilityData.Kind) -> UtilityData:
	for item in unit.loadout.utility:
		if item and item.kind == kind:
			unit.loadout.utility.erase(item)
			return item
	return null


static func _strongest_first(members: Array[Unit]) -> Array[Unit]:
	var sorted := members.duplicate()
	sorted.sort_custom(func(a: Unit, b: Unit) -> bool: return a.data.strength > b.data.strength)
	return sorted


static func _stun_behind(door: Door, breacher: Unit, radius: float) -> void:
	for unit in _units_behind(door, breacher, radius):
		unit.stun(CHARGE_STUN)


## Everyone alive within `radius` of the door on the far side of it.
static func _units_behind(door: Door, breacher: Unit, radius: float) -> Array[Unit]:
	var result: Array[Unit] = []
	var into := door.global_position - breacher.global_position
	into.y = 0.0
	for node in door.get_tree().get_nodes_in_group(&"units"):
		var unit := node as Unit
		if unit == null or unit.is_dead:
			continue
		var offset := unit.global_position - door.global_position
		offset.y = 0.0
		if offset.length() <= radius and offset.dot(into) > 0.0:
			result.append(unit)
	return result
