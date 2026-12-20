extends SceneTree
## Dev tool: plays whole campaigns headless with a simple automated player, to
## check the economy and progression. Not part of the game.
##
##   godot4 --headless --fixed-fps 60 -s tools/campaign_sim.gd -- [campaigns] [missions]
##
## The automated player signs the best contract it may (renewing when
## offered), hires up to a full squad when it can afford to, and spends spare
## funds above a safety margin on training. It doesn't change gear.

## Mission budget shared by all campaigns in a single invocation.
const MAX_MISSIONS := 20
const MISSION_TIME_LIMIT := 150.0
## Missions of payroll to keep in reserve beyond the rest of the term.
const PAYROLL_MARGIN := 1

var _game_state: Node
var _done := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var campaigns := int(args[0]) if args.size() > 0 else 1
	var missions := int(args[1]) if args.size() > 1 else MAX_MISSIONS
	_game_state = root.get_node("GameState")
	root.get_node("Events").mission_finished.connect(func(_r: Dictionary) -> void: _done = true)
	var remaining := MAX_MISSIONS
	for campaign in campaigns:
		if remaining <= 0 or missions <= 0:
			break
		var count := mini(missions, remaining)
		await _play_campaign(campaign + 1, count)
		remaining -= count
	quit()


func _play_campaign(number: int, missions: int) -> void:
	var gs := _game_state
	gs.new_campaign()
	gs.autoplay = true
	gs.tutorial_done = true
	var log := PackedStringArray()
	var wins := 0
	var deaths := 0
	var lowest_funds: int = gs.funds
	for m in missions:
		if gs.active_contract == null:
			var contract := _pick_contract()
			if contract == null:
				log.append("NO CONTRACT")
				break
			log.append("[%s %s]" % ["renew" if gs.is_renewal(contract) else "sign", contract.id])
			gs.sign_contract(contract)
		while gs.can_hire() and gs.mission_squad().size() < gs.MAX_SQUAD_SIZE:
			gs.hire_candidate()
		_train_with_spare_funds()
		if not gs.can_deploy():
			log.append("NO OPERATORS ($%d)" % gs.funds)
			break
		_done = false
		change_scene_to_file(gs.current_map())
		var elapsed := 0.0
		while not _done and elapsed < MISSION_TIME_LIMIT:
			await physics_frame
			elapsed += 1.0 / Engine.physics_ticks_per_second
		paused = false
		if not _done:
			log.append("STALL")
			break
		var summary: String = gs.last_result_summary
		var won := "SUCCESS" in summary
		wins += int(won)
		deaths += summary.count("killed in action")
		lowest_funds = mini(lowest_funds, gs.funds)
		var mark := "W" if won else "L"
		if "PROMOTED" in summary:
			mark += "!"
		if "will not renew" in summary:
			mark += "x"
		log.append(mark)
		await process_frame
	print("CAMPAIGN %d: %s" % [number, " ".join(log)])
	print("  wins %d, deaths %d, rep %d, tier %d (%s), funds $%d (lowest $%d), payroll $%d" % [
		wins, deaths, gs.reputation, gs.tier, gs.tier_info().name, gs.funds, lowest_funds, gs.payroll()])


## Renew if offered, otherwise the highest-tier, best-paying contract allowed.
func _pick_contract() -> ContractData:
	var gs := _game_state
	var best: ContractData = null
	for contract in ContractCatalog.all():
		if not gs.can_sign(contract):
			continue
		if gs.is_renewal(contract) and contract.required_tier == gs.tier:
			return contract
		if best == null or contract.required_tier > best.required_tier \
				or (contract.required_tier == best.required_tier and contract.budget > best.budget):
			best = contract
	return best


func _train_with_spare_funds() -> void:
	var gs := _game_state
	var squad: Array[OperatorData] = gs.mission_squad()
	if squad.is_empty():
		return
	var i := 0
	var reserve: int = gs.payroll() * (gs.contract_missions_left() + PAYROLL_MARGIN)
	if not gs.next_mout().is_empty() and gs.funds - int(gs.next_mout().upgrade_cost) > reserve:
		gs.upgrade_mout()
	var drills: Array[StringName] = Training.drill_ids()
	var skipped := 0
	while skipped < squad.size() * drills.size():
		var op := squad[i % squad.size()]
		var drill := drills[(i / squad.size()) % drills.size()]
		i += 1
		if gs.funds - int(Training.drill(drill, gs.mout_level).cost) <= reserve or gs.train(op, drill) == 0:
			skipped += 1
		else:
			skipped = 0
