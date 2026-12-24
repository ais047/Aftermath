class_name ContractData
extends Resource
## A government contract: the unit's only source of money. It pays a budget
## once, on signing, and runs for a term of missions. A contract can't be
## failed, but the unit's performance over the term decides whether the agency
## will renew it. Better contracts open up as the unit's tier rises.

@export var id: StringName
@export var display_name := ""
## Who's paying. Fictional agencies only.
@export var agency := ""
@export_multiline var description := ""
## The story chapter it belongs to (see Chapters.LAST).
@export var chapter := 1
## Lowest unit tier allowed to sign (index into Progression.TIERS).
@export var required_tier := 0
## Contract terms the company must have finished before this is offered
## (a new outfit starts with the small stuff).
@export var required_completed := 0
## Paid once, on signing (and again on each renewal).
@export var budget := 3000
## The contract term, in missions.
@export var mission_count := 3
## Flavour names, used in order and repeated if there are fewer than missions.
@export var mission_names: Array[String] = []
## Mission scenes, matched to mission_names and repeated the same way. Empty:
## the default map.
@export_file("*.tscn") var maps: Array[String] = []

## Mission tempo for this contract's missions: how the AI moves and clears.
@export var posture := Posture.Kind.DYNAMIC
## Bounty work: the hostiles are fugitives (Unit.HostileRole.FUGITIVE) who
## hide, and give up, run or fight when found. Bring them in alive; one who
## gets away fails the mission.
@export var fugitive := false

@export_group("Difficulty")
## Hostile stat quality, 0–1 (see Recruitment.generate).
@export_range(0.0, 1.0) var hostile_quality := 0.1
## Capped by the hostile spawn points in the mission map.
@export var hostile_count := 3
## Share of them with no gun showing, and share (armed or not) with a handgun
## hidden on them. Below 0 the map's hostile type, or the mission's default,
## decides. Early bounty work is mostly people with nothing in their hands.
@export_range(-1.0, 1.0) var unarmed := -1.0
@export_range(-1.0, 1.0) var concealed := -1.0

@export_group("Reputation and renewal")
## Reputation for a successful mission. A failed one costs half this.
@export var reputation_reward := 20
## Reputation at the end of the term, scaled by performance (100% pays it all).
@export var completion_bonus := 30
## Average performance (0–100) needed over the term for the agency to renew.
@export_range(0, 100) var renewal_threshold := 50


func mission_name(index: int) -> String:
	if mission_names.is_empty():
		return display_name
	return mission_names[index % mission_names.size()]


func threat_label() -> String:
	if hostile_quality < 0.2:
		return "Low"
	if hostile_quality < 0.4:
		return "Moderate"
	if hostile_quality < 0.6:
		return "High"
	if hostile_quality < 0.8:
		return "Severe"
	return "Extreme"
