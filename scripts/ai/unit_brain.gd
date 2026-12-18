class_name UnitBrain
extends Node
## Utility AI. Every think tick it scores each action and switches to the
## best one. Think rate comes from the operator's tactics stat.

## A new action must beat the current one by this much to take over, which
## stops the unit flip-flopping between two close choices.
@export var switch_margin := 0.05

var actions: Array[AIAction] = []
var current: AIAction

var _think_timer := 0.0

@onready var unit: Unit = get_parent()


## Builds the action set for the unit's team. Called by Unit._ready.
func setup() -> void:
	actions.clear()
	actions.append(HoldAction.new(unit))
	actions.append(StunnedAction.new(unit))
	actions.append(EngageAction.new(unit))
	# Reloads and weapon changes happen in WeaponHandler; this gets the unit
	# out of sight while its weapon is down.
	actions.append(TakeCoverAction.new(unit))
	match unit.team:
		Unit.Team.OPERATORS:
			actions.append(FollowOrderAction.new(unit))
			actions.append(CqbTaskAction.new(unit))
			# With lives at stake, an idle operator moves to the threat on its
			# own; player orders (0.5) still come first.
			var to_contact: bool = Posture.settings(unit.posture).move_to_contact
			actions.append(InvestigateAction.new(unit, 0.45 if to_contact else 0.3))
		Unit.Team.HOSTILES:
			match unit.hostile_role:
				Unit.HostileRole.ACTIVE_SHOOTER:
					# Shooters don't hunt the police: they keep moving room to
					# room and fight only who they see. The responders must find them.
					actions.append(RampageAction.new(unit))
					actions.append(PanicAction.new(unit))
				_:
					actions.append(InvestigateAction.new(unit, 0.6))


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


func _think() -> void:
	var best: AIAction = null
	var best_score := -1.0
	for action in actions:
		var action_score := action.score()
		if action_score > best_score:
			best = action
			best_score = action_score
	if best == current:
		return
	if current and best_score < current.score() + switch_margin:
		return
	if current:
		current.exit()
	current = best
	current.enter()


## Re-decide on the next physics frame instead of waiting for the think timer
## (something urgent happened, e.g. a stun).
func think_now() -> void:
	_think_timer = 0.0


func current_label() -> String:
	return current.label if current else "-"
