class_name Breach
## How a door gets opened, from what the operators carry and the tempo.
##
## An operator at a closed door first checks the handle. Unlocked: it opens,
## quietly. Locked: it's breached with the best tool on hand:
## - CHARGE (breaching charge, used up): slow to set, blows the door in and
##   stuns whoever is right behind it.
## - SHOTGUN (anyone carrying one): quick, loud.
## - KICK (anyone): free but may take several tries. Mobility decides the odds.
## Every breach but a quiet open is heard through the building.
## Hostiles have the keys: they always just open.

enum Method { OPEN, KICK, SHOTGUN, CHARGE }

const LABELS := {
	Method.OPEN: "Open door",
	Method.KICK: "Kick door",
	Method.SHOTGUN: "Shotgun breach",
	Method.CHARGE: "Set charge",
}
## Seconds of work for one attempt.
const WORK_TIME := {
	Method.OPEN: 0.5,
	Method.KICK: 0.8,
	Method.SHOTGUN: 1.2,
	Method.CHARGE: 3.0,
}
## Seconds to try the handle before deciding.
const CHECK_TIME := 0.35
## How far each breach is heard (m), regardless of the listener's range.
const NOISE_RANGE := {
	Method.KICK: 20.0,
	Method.SHOTGUN: 35.0,
	Method.CHARGE: 45.0,
}
## Stun from a charge on whoever is behind the door (before composure).
const CHARGE_STUN := 3.0


## The best way for one of these operators to get through a locked door, as
## [operator, method]. With lives at stake, speed first; otherwise the
## surest tool first.
static func choose(members: Array[Unit], posture: Posture.Kind) -> Array:
	var order: Array = [Method.SHOTGUN, Method.KICK, Method.CHARGE] \
		if posture == Posture.Kind.ACTIVE_THREAT else [Method.CHARGE, Method.SHOTGUN, Method.KICK]
	for method: Method in order:
		if method == Method.KICK:
			return [_best_kicker(members), Method.KICK]
		for member in members:
			if can_use(member, method):
				return [member, method]
	return [_best_kicker(members), Method.KICK]


static func can_use(unit: Unit, method: Method) -> bool:
	match method:
		Method.CHARGE:
			return has_utility(unit, UtilityData.Kind.BREACHING_CHARGE)
		Method.SHOTGUN:
			return unit.loadout.primary != null and unit.loadout.primary.id == &"shotgun"
	return true


## Chance one kick opens a locked door.
static func kick_chance(unit: Unit) -> float:
	return lerpf(0.2, 0.7, unit.data.mobility / 100.0)


## Finishes one attempt: opens (or fails to open) the door, makes the noise,
## uses up the charge. Returns true if the door is open.
static func perform(unit: Unit, door: Door, method: Method) -> bool:
	if method != Method.OPEN:
		Hearing.noise(unit, NOISE_RANGE[method])
	match method:
		Method.KICK:
			if randf() >= kick_chance(unit):
				return false
			door.open(unit.global_position, method)
		Method.CHARGE:
			var charge := take_utility(unit, UtilityData.Kind.BREACHING_CHARGE)
			door.blow(unit.global_position)
			_stun_behind(door, unit, charge.radius if charge else 2.5)
		_:
			door.open(unit.global_position, method)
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


static func _best_kicker(members: Array[Unit]) -> Unit:
	var best: Unit = members[0]
	for member in members:
		if member.data.mobility > best.data.mobility:
			best = member
	return best


static func _stun_behind(door: Door, breacher: Unit, radius: float) -> void:
	var into := door.global_position - breacher.global_position
	into.y = 0.0
	for node in door.get_tree().get_nodes_in_group(&"units"):
		var unit := node as Unit
		if unit == null or unit.is_dead:
			continue
		var offset := unit.global_position - door.global_position
		offset.y = 0.0
		if offset.length() <= radius and offset.dot(into) > 0.0:
			unit.stun(CHARGE_STUN)
