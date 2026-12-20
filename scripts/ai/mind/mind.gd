class_name Mind
extends RefCounted
## A unit's decision tree. It reads the unit's situation (the branch), weighs
## what could be done about it (the options) and settles on a plan, which the
## actions then carry out. Operators and hostiles share this; what they care
## about is in OperatorMind and HostileMind.
##
## Two things about the person shape every choice:
## - **Grit** (mental fortitude): Composure and experience, worn down by stress
##   and wounds, propped up by a steady teammate. It tilts the values: the shaken
##   want out, the steady carry on.
## - **Judgment**: experience and Tactics. How reliably they pick the option that
##   is best for them. Without it the choice is partly luck.
##
## A plan is kept until it's done, runs out, or something more urgent comes up,
## so nobody changes his mind every frame.

enum Plan {
	## Operators carry out orders, hostiles go about their business.
	CARRY_ON,
	## Stand and fight whoever is in sight.
	FIGHT,
	## Get behind something here and keep the gun on the threat.
	HOLD_GROUND,
	## Pull back to a teammate or cover, shooting on the way.
	FALL_BACK,
	## Stand over a teammate on the floor, between him and the threat.
	COVER_MATE,
	## Won't go in alone: wait for somebody.
	WAIT_FOR_MATE,
	## Hostiles: go looking, lie in wait here, or slip off elsewhere.
	HUNT, AMBUSH, SLIP_AWAY,
	## Panic. These override everything, orders included.
	DUCK, RUN, FREEZE, SPRAY, GIVE_UP,
}

const NAMES := {
	Plan.CARRY_ON: "carry on", Plan.FIGHT: "fight", Plan.HOLD_GROUND: "hold here", Plan.FALL_BACK: "fall back",
	Plan.COVER_MATE: "cover him", Plan.WAIT_FOR_MATE: "wait for someone", Plan.HUNT: "go after them",
	Plan.AMBUSH: "lie in wait", Plan.SLIP_AWAY: "slip away", Plan.DUCK: "get in cover", Plan.RUN: "run",
	Plan.FREEZE: "freeze", Plan.SPRAY: "shoot wildly", Plan.GIVE_UP: "give up",
}
## The longest a plan is kept (s); ones not listed last as long as the situation.
const LASTS := {
	Plan.HOLD_GROUND: 5.0, Plan.FALL_BACK: 7.0, Plan.COVER_MATE: 9.0, Plan.WAIT_FOR_MATE: 5.0,
	Plan.AMBUSH: 14.0, Plan.SLIP_AWAY: 60.0,
}
## Plans that put a unit's orders aside for now.
const DEFIES_ORDERS := [Plan.HOLD_GROUND, Plan.FALL_BACK, Plan.COVER_MATE, Plan.WAIT_FOR_MATE,
	Plan.DUCK, Plan.RUN, Plan.FREEZE, Plan.SPRAY]
## The same plan isn't picked again this soon after it ended (s), so nobody
## cowers behind the same table for a whole mission.
const REST := 8.0
## An unchanged situation is thought over again this often (s).
const REVIEW := 3.0
## How far luck can move an option's value, worst judgment to best.
const LUCK_MAX := 0.35
const LUCK_MIN := 0.04
const STRESS_TOLL := 0.4
const WOUND_TOLL := 0.08
const SUPPORT := 0.1
## Teammates this near (m) count as being together.
const TOGETHER := 8.0

## Practice runs: the reason is shown over everyone's head.
static var show := false

var unit: Unit
var plan := Plan.CARRY_ON
## The way through the tree, e.g. "badly hurt, in a fight > fall back".
var reason := ""
## The teammate a COVER_MATE is about.
var mate: Unit

var _branch := ""
var _urgency := 0
var _since := -1000.0
var _ended := {}  # Plan -> when it last ended


func _init(p_unit: Unit) -> void:
	unit = p_unit


## Called before every thought of the UnitBrain.
func decide() -> void:
	if unit.is_dead or unit.is_down() or unit.is_stunned() or not _thinks_for_himself():
		_settle(Plan.CARRY_ON, "", 0)
		return
	var situation := read()
	var limited: bool = LASTS.has(plan)
	if limited:
		var over: bool = unit.time - _since > LASTS[plan] or _is_done()
		if not over and situation.urgency <= _urgency:
			return
	elif situation.branch == _branch and unit.time - _since < REVIEW:
		return
	var options: Dictionary = situation.options
	var best: int = Plan.CARRY_ON
	var best_value := -INF
	var luck := lerpf(LUCK_MAX, LUCK_MIN, judgment())
	for option: int in options:
		# Panic leaves no room for "not again".
		if options.size() > 1 and LASTS.has(option) and (option == plan or unit.time - float(_ended.get(option, -INF)) < REST):
			continue
		var value: float = options[option] + randf_range(-luck, luck)
		if value > best_value:
			best = option
			best_value = value
	_settle(best as Plan, situation.branch, situation.urgency)


## The situation: { branch, urgency, options: { Plan: value } }. Higher urgency
## interrupts a plan; values run about 0 to 1.
func read() -> Dictionary:
	return _branch_of("nothing going on", 0, {Plan.CARRY_ON: 1.0})


## The plan is finished, or turned out to be impossible.
func drop() -> void:
	_settle(Plan.CARRY_ON, _branch, 0)
	_since = -INF


func defies_orders() -> bool:
	return plan in DEFIES_ORDERS


## Mental fortitude right now, 0–1.
func grit() -> float:
	return clampf(Wounds.toughness(unit.data) - unit.nerve.stress / 100.0 * STRESS_TOLL - unit.wounds.count() * WOUND_TOLL
		+ (SUPPORT if unit.nerve.supported else 0.0), 0.0, 1.0)


## How well they tell a good idea from a bad one, 0–1.
func judgment() -> float:
	var experience := clampf((unit.data.level - 1) / 10.0 + unit.data.missions / 50.0, 0.0, 1.0)
	return clampf(unit.data.tactics / 100.0 * 0.6 + experience * 0.5, 0.0, 1.0)


func _thinks_for_himself() -> bool:
	return unit.is_threat() and unit.min_health <= 0.0 and not unit.orders_only


func _is_done() -> bool:
	return false


func _settle(next: Plan, branch: String, urgency: int) -> void:
	if next != plan:
		_ended[plan] = unit.time
	plan = next
	_branch = branch
	_urgency = urgency
	_since = unit.time
	reason = "%s > %s" % [branch, NAMES[next]] if branch else ""


static func _branch_of(branch: String, urgency: int, options: Dictionary) -> Dictionary:
	return {branch = branch, urgency = urgency, options = options}


# --- What the branches ask -------------------------------------------------------

func _is_broken() -> bool:
	return unit.nerve.stage == Nerve.Stage.BROKEN


func _is_pinned() -> bool:
	return unit.nerve.stage == Nerve.Stage.PINNED


## Keeping the gun up under heavy fire takes nerve. With nobody to shoot at
## there's only cover.
func _pinned_options(nerve: float) -> Dictionary:
	var options := {Plan.DUCK: 0.5}
	if _enemies_in_sight() > 0:
		options[Plan.FIGHT] = 0.3 + nerve * 0.8
	return options


func _is_badly_hurt() -> bool:
	return unit.health < unit.max_health * 0.4 or unit.wounds.count() >= 2


func _enemies_in_sight() -> int:
	var count := 0
	for contact: Perception.Contact in unit.perception.contacts.values():
		if contact.visible and contact.unit.is_threat() and not contact.unit.is_down():
			count += 1
	return count


## Teammates within `distance` still able to fight.
func _mates_near(distance := TOGETHER) -> int:
	var count := 0
	for other in unit.teammates():
		if other.is_threat() and not other.is_down() \
				and unit.global_position.distance_to(other.global_position) <= distance:
			count += 1
	return count


func _has_mates() -> bool:
	return _mates_near(INF) > 0
