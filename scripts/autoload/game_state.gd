extends Node
## Campaign state that lives between missions: funds, reputation and tier,
## the active contract, roster, armory and squad. SaveGame
## writes it to disk.
##
## Money only comes from signing contracts, and goes out on payroll after
## every mission. Missions earn (or cost) reputation, which promotes the unit
## through Progression.TIERS, and score the contract's performance, which
## decides whether the agency renews. The campaign never ends.

## The player's private tactical company. The player names it at campaign
## start; this is the suggestion and the fallback for an empty name.
const DEFAULT_COMPANY_NAME := "Black River LLC"
const MAX_COMPANY_NAME_LENGTH := 40
const DEFAULT_MAP := "res://scenes/mission/mission.tscn"
## Two vans of four (VanDrop).
const MAX_SQUAD_SIZE := 8
## Who goes when nobody has been picked: one van's worth.
const DEFAULT_SQUAD_SIZE := 4
const STARTING_FUNDS := 2000
## Missions out for wounds (recovery_for): really badly hurt (back with less
## than BADLY_HURT of his health, or shot in the chest or hip), else a limb or a graze.
const RECOVERY_MAX := 2
const RECOVERY_MIN := 1
const BADLY_HURT := 0.35
const XP_PER_MISSION := 40
const XP_PER_KILL := 30
const XP_SUCCESS_BONUS := 30

var company_name := DEFAULT_COMPANY_NAME
## False until the player has named the company this campaign.
var company_named := false
var funds := 0
var reputation := 0
## Highest tier reached. The unit is never demoted.
var tier := 0
var active_contract: ContractData
var contract_missions_done := 0
## Per-mission performance scores (0–100) for the active contract's term.
var contract_scores: Array[int] = []
## The contract finished most recently, and how it went. Signing it again
## is a renewal.
var last_contract: ContractData
var last_contract_performance := -1
## Contract ids whose agency refused to renew. Cleared once the unit finishes
## a different contract, so the agency will talk to it again.
var refused_contracts: Array[StringName] = []
var roster: Array[OperatorData] = []
## Item ids the unit has unlocked. Stock is unlimited for now.
var armory: Array[StringName] = []
## Operators picked for the next mission. Empty means "first available".
var squad: Array[OperatorData] = []
## The recruit currently on offer.
## The last person a recruit draw brought in (shown on the Recruit tab).
var last_recruit: OperatorData
## Short text summary of the last mission, for the hub.
var last_result_summary := ""
var rng := RandomNumberGenerator.new()
## Story progress: the school tutorial, then Ray's pitch and company naming,
## then Ray's walk through the base (recruiting) on the first visit.
var tutorial_done := false
var onboarding_done := false
## Story mode: the latest chapter whose opening scene has played (Chapters).
var chapter := 0
## Contract terms finished, for contracts that need a track record.
var contracts_completed := 0
## The MOUT house's level (index into Training.MOUT_LEVELS).
var mout_level := 0
## A mockup of the next raid stands ready; it's torn down after the mission.
var rehearsal_built := false
## The mission being loaded is a run through the mockup: nothing that
## happens in it counts.
var rehearsing := false
## Operators who have run the mockup of the next raid.
var rehearsed: Array[OperatorData] = []
## Missions play themselves along their Route markers (sim and tests).
var autoplay := false

## A campaign is running (new or loaded).
var started := false


func _ready() -> void:
	rng.randomize()


func ensure_campaign() -> void:
	if not started:
		new_campaign()


func new_campaign() -> void:
	started = true
	company_name = DEFAULT_COMPANY_NAME
	company_named = false
	tutorial_done = false
	onboarding_done = false
	chapter = 0
	contracts_completed = 0
	mout_level = 0
	_clear_rehearsal()
	funds = STARTING_FUNDS
	reputation = 0
	tier = 0
	active_contract = null
	contract_missions_done = 0
	contract_scores.clear()
	last_contract = null
	last_contract_performance = -1
	refused_contracts.clear()
	roster.clear()
	squad.clear()
	armory.clear()
	last_result_summary = ""
	_unlock_tier_items(0)
	# The company starts with nobody: the first operator must be recruited.
	last_recruit = null
	Events.roster_changed.emit()
	Events.funds_changed.emit(funds)
	Events.reputation_changed.emit(reputation, tier)
	Events.contract_changed.emit()


func set_company_name(new_name: String) -> void:
	new_name = new_name.strip_edges().left(MAX_COMPANY_NAME_LENGTH)
	company_name = new_name if not new_name.is_empty() else DEFAULT_COMPANY_NAME
	company_named = true
	Events.company_renamed.emit(company_name)


# --- Funds ------------------------------------------------------------------

func can_afford(amount: int) -> bool:
	return funds >= amount


func spend(amount: int) -> bool:
	if not can_afford(amount):
		return false
	funds -= amount
	Events.funds_changed.emit(funds)
	return true


func earn(amount: int) -> void:
	funds += amount
	Events.funds_changed.emit(funds)


## Salaries due after the next mission. Funds can go negative (debt); while
## in debt nothing can be bought.
func payroll() -> int:
	var total := 0
	for op in roster:
		if op.status != OperatorData.Status.KIA:
			total += op.salary()
	return total


# --- Tier and contracts -------------------------------------------------------

func tier_info() -> Dictionary:
	return Progression.tier_info(tier)


func roster_cap() -> int:
	return tier_info().roster_cap


## Living operators (injured included). The fallen stay on the roster as a
## record but don't take up a slot.
func active_roster_size() -> int:
	return roster.filter(func(op: OperatorData) -> bool: return op.status != OperatorData.Status.KIA).size()


func can_hire() -> bool:
	return active_roster_size() < roster_cap() \
		and (can_afford(recruit_cost()) or needs_emergency_hire()) and recruits_left() > 0


## Nobody can deploy (all dead or injured). Hiring is then allowed on credit,
## so the campaign can never get stuck: injured operators only recover as
## missions are played.
func needs_emergency_hire() -> bool:
	return mission_squad().is_empty()


func can_sign(contract: ContractData) -> bool:
	return active_contract == null and contract.required_tier <= tier \
		and contract.required_completed <= contracts_completed \
		and contract.id not in refused_contracts


func is_refused(contract: ContractData) -> bool:
	return contract.id in refused_contracts


func is_renewal(contract: ContractData) -> bool:
	return contract == last_contract and not is_refused(contract)


func sign_contract(contract: ContractData) -> bool:
	if not can_sign(contract):
		return false
	active_contract = contract
	contract_missions_done = 0
	contract_scores.clear()
	earn(contract.budget)
	Events.contract_changed.emit()
	return true


## Average performance so far this term (0–100), or -1 before any mission.
func contract_performance() -> int:
	if contract_scores.is_empty():
		return -1
	var total := 0
	for score in contract_scores:
		total += score
	return roundi(float(total) / contract_scores.size())


func contract_missions_left() -> int:
	return active_contract.mission_count - contract_missions_done if active_contract else 0


func current_mission_name() -> String:
	return active_contract.mission_name(contract_missions_done) if active_contract else ""


## The scene the next mission is played in. A rehearsal uses it too, so the
## mockup is always of the right building.
func current_map() -> String:
	if active_contract == null or active_contract.maps.is_empty():
		return DEFAULT_MAP
	return active_contract.maps[contract_missions_done % active_contract.maps.size()]


func can_deploy() -> bool:
	return active_contract != null and not mission_squad().is_empty()


# --- Roster -----------------------------------------------------------------

## What a recruit draw costs at this standing.
func recruit_cost() -> int:
	return RecruitPool.draw_cost(tier)


## Everyone the company has ever had from the cast, the fallen included: a
## draw never brings any of them (no duplicates, and the dead stay dead).
func taken_characters() -> Array:
	return roster.filter(func(op: OperatorData) -> bool: return op.character_id != &"") \
		.map(func(op: OperatorData) -> StringName: return op.character_id)


func recruits_left() -> int:
	return RecruitPool.CHARACTERS.size() - taken_characters().size()


## A recruit draw (RecruitPool.draw): pays for it (on credit if nobody can
## deploy) and puts whoever comes on the roster. Null if it can't be done.
func recruit() -> OperatorData:
	if not can_hire():
		return null
	var op := RecruitPool.draw(rng, tier, taken_characters())
	if op == null:
		return null
	if not spend(recruit_cost()):
		# Emergency hire on credit.
		funds -= recruit_cost()
		Events.funds_changed.emit(funds)
	_issue_tool(op)
	roster.append(op)
	last_recruit = op
	Events.roster_changed.emit()
	return op


## A recruit draw; for the tools (campaign_sim, save_test).
func hire_candidate() -> bool:
	return recruit() != null


## Puts an operator through a drill (Training.drill_ids). Returns the points
## gained, 0 if they can't or it would teach them nothing.
func train(op: OperatorData, drill: StringName) -> int:
	if op.status == OperatorData.Status.KIA or Training.gains(op, drill, mout_level).is_empty() \
			or not spend(Training.drill(drill, mout_level).cost):
		return 0
	var gain := Training.train(op, drill, mout_level)
	Events.roster_changed.emit()
	return gain


## The next MOUT house level, or empty at the top.
func next_mout() -> Dictionary:
	return Training.MOUT_LEVELS[mout_level + 1] if mout_level + 1 < Training.MOUT_LEVELS.size() else {}


func can_upgrade_mout() -> bool:
	var next := next_mout()
	return not next.is_empty() and tier >= int(next.required_tier) and can_afford(next.upgrade_cost)


func upgrade_mout() -> bool:
	if not can_upgrade_mout() or not spend(next_mout().upgrade_cost):
		return false
	mout_level += 1
	Events.roster_changed.emit()
	return true


## A rehearsal house needs the full MOUT house and a raid to copy.
func can_build_rehearsal() -> bool:
	return active_contract != null and not rehearsal_built \
		and mout_level == Training.MOUT_LEVELS.size() - 1 \
		and can_afford(Training.rehearsal_cost(active_contract))


func build_rehearsal() -> bool:
	if not can_build_rehearsal() or not spend(Training.rehearsal_cost(active_contract)):
		return false
	rehearsal_built = true
	Events.roster_changed.emit()
	return true


## A run through the mockup is over, however it went: they know the place.
func finish_rehearsal(squad_members: Array[OperatorData]) -> void:
	for op in squad_members:
		if op not in rehearsed:
			rehearsed.append(op)
	rehearsing = false


func _clear_rehearsal() -> void:
	rehearsal_built = false
	rehearsing = false
	rehearsed.clear()


## Switches the item in a slot to the next one the armory has.
## Fits or takes off the suppressor on the gun in that slot.
func toggle_suppressor(op: OperatorData, slot: ItemData.Slot) -> void:
	if op == null or &"suppressor" not in armory or op.loadout.get_slot(slot) == null:
		return
	op.loadout.toggle_attachment(slot, &"suppressor")
	Events.roster_changed.emit()


## One more spare magazine for his long gun (or pistol without one), round from
## Loadout.MAX_MAGS back to one.
func cycle_mags(op: OperatorData) -> void:
	if op == null:
		return
	if op.loadout.primary:
		op.loadout.primary_mags = op.loadout.primary_mags % Loadout.MAX_MAGS + 1
	else:
		op.loadout.secondary_mags = op.loadout.secondary_mags % Loadout.MAX_MAGS + 1
	Events.roster_changed.emit()


## Puts the operator on the next job: rifleman, point man, breacher, medic, marksman.
func cycle_position(op: OperatorData) -> void:
	if op == null:
		return
	op.position = ((op.position + 1) % OperatorData.Position.size()) as OperatorData.Position
	Events.roster_changed.emit()


func cycle_equipment(op: OperatorData, slot: ItemData.Slot) -> void:
	if slot == ItemData.Slot.UTILITY:
		_cycle_utility(op)
		return
	var options := ItemCatalog.items_for_slot(slot, armory)
	if options.is_empty():
		return
	var index := options.find(op.loadout.get_slot(slot))
	# A helmet can be left off: after the last one comes none.
	if slot == ItemData.Slot.HELMET and index == options.size() - 1:
		op.loadout.helmet = null
		Events.roster_changed.emit()
		return
	op.loadout.equip(options[(index + 1) % options.size()])
	Events.roster_changed.emit()


## Utility kits to cycle through, by item id. Only those the armory has
## everything for are offered.
const UTILITY_KITS: Array = [
	[],
	[&"flashbang"],
	[&"flashbang", &"flashbang"],
	[&"breaching_charge"],
	[&"flashbang", &"breaching_charge"],
	[&"flashbang", &"lockpick"],
	[&"flashbang", &"haligan"],
	[&"lockpick", &"haligan"],
]


func _cycle_utility(op: OperatorData) -> void:
	var kits := UTILITY_KITS.filter(func(kit: Array) -> bool:
		return kit.all(func(id: StringName) -> bool: return id in armory))
	var current: Array = op.loadout.utility.map(func(u: UtilityData) -> StringName: return u.id)
	var index := kits.find(current)
	var next: Array = kits[(index + 1) % kits.size()]
	op.loadout.utility.clear()
	for id: StringName in next:
		op.loadout.utility.append(ItemCatalog.get_item(id) as UtilityData)
	Events.roster_changed.emit()


## In or out of the squad. Someone joining takes his job's place in the file
## (point man first, marksman last: by_file_order); move_in_squad changes it.
func toggle_squad(op: OperatorData) -> void:
	if op in squad:
		squad.erase(op)
	elif op.is_available() and squad.size() < MAX_SQUAD_SIZE:
		var at := squad.size()
		for i in squad.size():
			if _file_rank(squad[i]) > _file_rank(op):
				at = i
				break
		squad.insert(at, op)
	Events.roster_changed.emit()


## Moves him `step` places along the squad (-1: towards the front). The squad's
## order is the order a team walks and stacks in, and its numbers (1, 2, 3...).
func move_in_squad(op: OperatorData, step: int) -> void:
	var at := squad.find(op)
	if at < 0:
		return
	var to := clampi(at + step, 0, squad.size() - 1)
	if to == at:
		return
	squad.remove_at(at)
	squad.insert(to, op)
	Events.roster_changed.emit()


## The operators who will deploy: the chosen squad in its order, or the first
## DEFAULT_SQUAD_SIZE available in file order.
func mission_squad() -> Array[OperatorData]:
	var result: Array[OperatorData] = []
	var pool := squad if not squad.is_empty() else roster
	var most := MAX_SQUAD_SIZE if not squad.is_empty() else DEFAULT_SQUAD_SIZE
	for op in pool:
		if op.is_available() and result.size() < most:
			result.append(op)
	return result if not squad.is_empty() else by_file_order(result)


## The default order of a file: point man, breacher, rifleman, medic, marksman,
## keeping the given order within a job.
static func by_file_order(ops: Array[OperatorData]) -> Array[OperatorData]:
	var result: Array[OperatorData] = []
	for rank in 5:
		for op in ops:
			if _file_rank(op) == rank:
				result.append(op)
	return result


static func _file_rank(op: OperatorData) -> int:
	return SquadCoordinator.FILE_ORDER.get(op.position, 2)


func build_run_loadout(op: OperatorData) -> Loadout:
	var loadout := op.loadout.copy()
	# Radios aren't part of a kit: once the company has them, everyone gets one.
	if &"radio" in armory and not loadout.has_radio():
		loadout.utility.append(ItemCatalog.get_item(&"radio") as UtilityData)
	# The breacher never goes without a tool for a locked door.
	if op.position == OperatorData.Position.BREACHER and &"haligan" in armory \
			and not loadout.has_kind(UtilityData.Kind.HALIGAN) and not loadout.has_kind(UtilityData.Kind.BREACHING_CHARGE):
		loadout.utility.append(ItemCatalog.get_item(&"haligan") as UtilityData)
	# The medic never goes without his kit.
	if op.position == OperatorData.Position.MEDIC and &"medkit" in armory and not loadout.has_kind(UtilityData.Kind.MEDKIT):
		loadout.utility.append(ItemCatalog.get_item(&"medkit") as UtilityData)
	return loadout


# --- Mission results ----------------------------------------------------------

## result = { success: bool, operators: [{ data, survived, health_fraction, kills, wounds, cause (of death) }] }
func apply_mission_result(result: Dictionary) -> void:
	var lines := PackedStringArray()
	var success: bool = result.success
	lines.append("%s: %s" % [current_mission_name(), "SUCCESS" if success else "FAILED"])
	var deployed: Array[OperatorData] = []
	var killed := 0
	var injured := 0

	for entry: Dictionary in result.operators:
		var op: OperatorData = entry.data
		deployed.append(op)
		op.missions += 1
		op.kills += entry.kills
		if not entry.survived:
			killed += 1
			op.status = OperatorData.Status.KIA
			squad.erase(op)
			var cause: String = entry.get("cause", "")
			lines.append("%s was killed in action%s." % [op.callsign, ": " + cause[0].to_lower() + cause.substr(1) if cause else ""])
			continue
		var where: String = entry.get("wounds", "")
		if entry.health_fraction < 0.5 or where != "":
			injured += 1
			op.status = OperatorData.Status.INJURED
			op.recovery_missions = recovery_for(entry.health_fraction, where)
			squad.erase(op)
			lines.append("%s is injured (%sout %d mission%s)." % [op.callsign,
				"shot in the %s, " % where.replace(", ", " and ") if where else "", op.recovery_missions, "" if op.recovery_missions == 1 else "s"])
		var xp: int = XP_PER_MISSION + XP_PER_KILL * entry.kills + (XP_SUCCESS_BONUS if success else 0)
		var levels := op.add_xp(xp)
		for i in levels:
			Training.level_up(op, rng)
		if levels > 0:
			lines.append("%s reached level %d." % [op.callsign, op.level])

	# Cohesion: everyone who went knows the others a little better.
	for op in deployed:
		for mate in deployed:
			if mate != op:
				op.worked_alongside(mate)

	for op in roster:
		if op.status == OperatorData.Status.INJURED and op not in deployed:
			op.recovery_missions -= 1
			if op.recovery_missions <= 0:
				op.status = OperatorData.Status.READY

	if active_contract:
		var change := Progression.mission_reputation(active_contract, success, killed, injured)
		_add_reputation(change)
		lines.append("Reputation %+d." % change)
		var score := Progression.mission_performance(success, deployed.size(), killed, injured)
		contract_scores.append(score)
		lines.append("Mission performance %d%%." % score)
		contract_missions_done += 1
		if contract_missions_done >= active_contract.mission_count:
			_complete_contract(lines)
	_check_promotion(lines)

	_clear_rehearsal()

	var wages := payroll()
	funds -= wages
	Events.funds_changed.emit(funds)
	lines.append("Payroll -$%d%s." % [wages, " (the company is in debt)" if funds < 0 else ""])

	last_result_summary = "  ".join(lines)
	Events.roster_changed.emit()


## Missions an operator sits out after being shot: RECOVERY_MAX if he's really
## badly hurt (under BADLY_HURT health, or a chest or hip wound: `wounds` is
## Wounds.summary()), RECOVERY_MIN for an arm, a leg or a graze.
func recovery_for(health_fraction: float, wounds := "") -> int:
	var torso := "chest" in wounds or "hip" in wounds
	return RECOVERY_MAX if health_fraction < BADLY_HURT or torso else RECOVERY_MIN


func _complete_contract(lines: PackedStringArray) -> void:
	var contract := active_contract
	var performance := contract_performance()
	lines.append("Contract \"%s\" term complete: performance %d%% (%s)." % [
		contract.display_name, performance, Progression.performance_label(performance)])
	var bonus := roundi(contract.completion_bonus * performance / 100.0)
	if bonus > 0:
		_add_reputation(bonus)
		lines.append("Term bonus: reputation +%d." % bonus)
	# Serving out a different contract repairs relations with other agencies.
	refused_contracts.clear()
	if performance < contract.renewal_threshold:
		refused_contracts.append(contract.id)
		lines.append("%s will not renew (needed %d%%)." % [contract.agency, contract.renewal_threshold])
	else:
		lines.append("%s offers to renew." % contract.agency)
	last_contract = contract
	last_contract_performance = performance
	contracts_completed += 1
	active_contract = null
	Events.contract_changed.emit()


func _add_reputation(amount: int) -> void:
	reputation = maxi(0, reputation + amount)
	Events.reputation_changed.emit(reputation, tier)


func _check_promotion(lines: PackedStringArray) -> void:
	var earned := Progression.tier_for_reputation(reputation)
	if earned <= tier:
		return
	while tier < earned:
		tier += 1
		var info := tier_info()
		_unlock_tier_items(tier)
		lines.append("PROMOTED: %s is now a %s, relocating to %s." % [company_name, info.name, info.location])
	# A bigger name draws better odds (RecruitPool.odds).
	Events.reputation_changed.emit(reputation, tier)


func _unlock_tier_items(for_tier: int) -> void:
	for id: StringName in Progression.tier_info(for_tier).unlocks:
		if id not in armory:
			armory.append(id)


func _generate_unique(quality: float) -> OperatorData:
	var op := Recruitment.generate(rng, quality)
	var taken := roster.map(func(o: OperatorData) -> String: return o.callsign)
	var base := op.callsign
	var n := 2
	while op.callsign in taken:
		op.callsign = "%s-%d" % [base, n]
		n += 1
	_issue_tool(op)
	return op


## New people get a lockpick or a Haligan, whichever the company has fewer of.
func _issue_tool(op: OperatorData) -> void:
	var count := func(id: StringName) -> int:
		return roster.filter(func(mate: OperatorData) -> bool:
			return mate.loadout.utility.any(func(item: UtilityData) -> bool: return item.id == id)).size()
	var tool := &"lockpick" if count.call(&"lockpick") <= count.call(&"haligan") else &"haligan"
	op.loadout.utility.append(ItemCatalog.get_item(tool) as UtilityData)
