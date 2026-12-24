class_name UnitBrain
extends Node
## Utility AI. Every think tick it scores each action and switches to the
## best one. Before that the Mind settles on a plan for the situation the unit is
## in, which some actions score by. Think rate comes from the operator's tactics stat.

## A new action must beat the current one by this much to take over, which
## stops the unit flip-flopping between two close choices.
@export var switch_margin := 0.05

var actions: Array[AIAction] = []
var current: AIAction
var mind: Mind

## Going back to what was dropped this recently (s) takes a clearer lead, unless
## it's urgent: no dithering.
const SECOND_THOUGHTS := 0.8
const SECOND_THOUGHTS_MARGIN := 0.25

var _think_timer := 0.0
## Tools set this to have every switch noted in last_switch (scores and all).
static var record_switches := false
var last_switch := ""
var _dropped: AIAction
var _dropped_at := -1000.0

@onready var unit: Unit = get_parent()


## Builds the action set for the unit's team. Called by Unit._ready.
func setup() -> void:
	actions.clear()
	mind = OperatorMind.new(unit) if unit.team == Unit.Team.OPERATORS else HostileMind.new(unit)
	actions.append(PlanAction.new(unit))
	actions.append(HoldAction.new(unit))
	actions.append(StunnedAction.new(unit))
	actions.append(FlashReactAction.new(unit))
	actions.append(DownedAction.new(unit))
	actions.append(HeldAction.new(unit))
	actions.append(PanicAction.new(unit))
	actions.append(EngageAction.new(unit))
	# Reloads and weapon changes happen in WeaponHandler; this gets the unit
	# out of sight while its weapon is down.
	actions.append(TakeCoverAction.new(unit))
	match unit.team:
		Unit.Team.OPERATORS:
			actions.append(FollowOrderAction.new(unit))
			actions.append(CqbTaskAction.new(unit))
			actions.append(ApprehendAction.new(unit))
			actions.append(GrappleAction.new(unit))
			actions.append(CuffHeldAction.new(unit))
			actions.append(MedicAction.new(unit))
			actions.append(CrawlAction.new(unit))
			actions.append(DeadCheckAction.new(unit))
			actions.append(GetAngleAction.new(unit))
			actions.append(CoverTeamAction.new(unit))
			# With lives at stake, an idle operator moves to the threat on its
			# own; player orders still come first.
			var to_contact: bool = Posture.settings(unit.posture).move_to_contact
			actions.append(InvestigateAction.new(unit, Scores.INVESTIGATE_TO_CONTACT if to_contact else Scores.INVESTIGATE))
		Unit.Team.HOSTILES:
			match unit.hostile_role:
				Unit.HostileRole.FUGITIVE:
					# Hides where he is; when found, gives up, runs or fights.
					actions.append(FugitiveAction.new(unit))
					actions.append(DrawAction.new(unit))
				Unit.HostileRole.ACTIVE_SHOOTER:
					# Shooters don't hunt the police: they keep moving room to
					# room and fight only who they see. The responders must find them.
					actions.append(RampageAction.new(unit))
				_:
					actions.append(InvestigateAction.new(unit, Scores.INVESTIGATE_HOSTILE))
					actions.append(SlipAwayAction.new(unit))
					# Rounds at where someone ducked out of sight.
					actions.append(SuppressAction.new(unit))
					# Given up, but sees a chance to go back for his gun.
					actions.append(RearmAction.new(unit))
					# A gun hidden on him, for when he decides to fight.
					actions.append(DrawAction.new(unit))


func _physics_process(delta: float) -> void:
	if unit.is_dead:
		if current:
			current.exit()
			current = null
		set_physics_process(false)
		return
	_think_timer -= delta
	if _think_timer <= 0.0:
		_think_timer = unit.data.think_interval()
		_think()
	if current:
		current.tick(delta)


## Done for good (a suspect in cuffs): stops deciding and acting.
func stop_thinking() -> void:
	if current:
		current.exit()
		current = null
	set_physics_process(false)


func _think() -> void:
	mind.decide()
	var best: AIAction = null
	var best_score := -1.0
	var noted: Array[String] = []
	var able := not unit.is_incapacitated()
	var walks := able and not unit.wounds.is_grounded()
	for action in actions:
		var action_score := _score(action, able, walks)
		if record_switches and action_score > 0.0:
			noted.append("%s %.2f" % [action.label, action_score])
		if action_score > best_score:
			best = action
			best_score = action_score
	if best == current:
		return
	if current:
		var keep := _score(current, able, walks)
		var margin := switch_margin
		if best == _dropped and best_score < Scores.URGENT and keep > 0.0 and unit.time - _dropped_at < SECOND_THOUGHTS:
			margin = SECOND_THOUGHTS_MARGIN
		if best_score < keep + margin:
			return
		current.exit()
		_dropped = current
		_dropped_at = unit.time
	if record_switches:
		last_switch = "%s -> %s (%s)" % [current.label if current else "-", best.label, ", ".join(noted)]
	current = best
	current.enter()


## An action's score, or 0 if the unit can't do what it needs (AIAction.Needs).
func score_of(action: AIAction) -> float:
	var able := not unit.is_incapacitated()
	return _score(action, able, able and not unit.wounds.is_grounded())


func _score(action: AIAction, able: bool, walks: bool) -> float:
	match action.needs:
		AIAction.Needs.ACT:
			if not able:
				return 0.0
		AIAction.Needs.WALK:
			if not walks:
				return 0.0
	return action.score()


## Re-decide on the next physics frame instead of waiting for the think timer
## (something urgent happened, e.g. a stun).
func think_now() -> void:
	_think_timer = 0.0


func current_label() -> String:
	return current.label if current else "-"
