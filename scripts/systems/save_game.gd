class_name SaveGame
## Saves and loads the campaign: three slots the player picks, and an autosave
## written at the base (never mid-mission). Saves are JSON in user://saves.
## Items and contracts are stored by id, so changing a .tres doesn't break a
## save. A save is read in full before it replaces the running campaign.

const VERSION := 1
const AUTO := "auto"
const SLOTS: Array[String] = ["1", "2", "3"]

## Tests point this somewhere else.
static var folder := "user://saves"


static func path(slot: String) -> String:
	return "%s/save_%s.json" % [folder, slot]


static func slot_name(slot: String) -> String:
	return "Autosave" if slot == AUTO else "Slot %s" % slot


## There's nothing to save until the company has a name.
static func can_save() -> bool:
	return GameState.started and GameState.company_named


static func save(slot: String) -> bool:
	if not can_save():
		return false
	DirAccess.make_dir_recursive_absolute(folder)
	# Written beside the old save first, so a crash can't leave half a file.
	var temporary := path(slot) + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(JSON.stringify(capture(), "\t"))
	file.close()
	return written and DirAccess.rename_absolute(temporary, path(slot)) == OK


## Called at the base. Skipped in headless runs and while missions play
## themselves, so tests never touch the player's autosave.
static func autosave() -> void:
	if GameState.autoplay or DisplayServer.get_name() == "headless":
		return
	if can_save() and not save(AUTO):
		push_warning("The autosave couldn't be written")


static func exists(slot: String) -> bool:
	return FileAccess.file_exists(path(slot))


## The saved campaign, or empty if it's missing, damaged or from a newer game.
static func read(slot: String) -> Dictionary:
	if not exists(slot):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path(slot))) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	var version := _int(data, "version")
	if version < 1 or version > VERSION or not data.get("roster") is Array:
		return {}
	return data


static func load_slot(slot: String) -> bool:
	var data := read(slot)
	if data.is_empty():
		return false
	apply(data)
	return true


## One line about a save, for the menus.
static func describe(slot: String) -> String:
	if not exists(slot):
		return "Empty"
	var data := read(slot)
	if data.is_empty():
		return "Can't be read (damaged, or from a newer version)"
	return "%s  ·  %s  ·  $%d" % [_string(data, "saved_at").left(16),
		_string(data, "company_name"), _int(data, "funds")]


## The readable save written last, or "" when there is none.
static func newest() -> String:
	var best := ""
	var best_time := -1.0
	for slot: String in [AUTO] + SLOTS:
		var data := read(slot)
		if not data.is_empty() and _number(data, "saved_unix") > best_time:
			best = slot
			best_time = _number(data, "saved_unix")
	return best


static func capture() -> Dictionary:
	var gs := GameState
	return {
		"version": VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"saved_unix": Time.get_unix_time_from_system(),
		"company_name": gs.company_name,
		"company_named": gs.company_named,
		"funds": gs.funds,
		"reputation": gs.reputation,
		"tier": gs.tier,
		"active_contract": gs.active_contract.id if gs.active_contract else &"",
		"contract_missions_done": gs.contract_missions_done,
		"contract_scores": gs.contract_scores,
		"last_contract": gs.last_contract.id if gs.last_contract else &"",
		"last_contract_performance": gs.last_contract_performance,
		"refused_contracts": gs.refused_contracts,
		"roster": gs.roster.map(_capture_operator),
		"armory": gs.armory,
		"squad": _indices(gs.squad),
		# Older saves kept the squad in the order it was picked; it's the file now.
		"squad_ordered": true,
		"last_result_summary": gs.last_result_summary,
		# As text: JSON numbers can't hold 64 bits.
		"rng_seed": str(gs.rng.seed),
		"rng_state": str(gs.rng.state),
		"tutorial_done": gs.tutorial_done,
		"onboarding_done": gs.onboarding_done,
		"chapter": gs.chapter,
		"contracts_completed": gs.contracts_completed,
		"mout_level": gs.mout_level,
		"rehearsal_built": gs.rehearsal_built,
		"rehearsed": _indices(gs.rehearsed),
	}


static func apply(data: Dictionary) -> void:
	var gs := GameState
	gs.new_campaign()
	gs.company_name = _string(data, "company_name", gs.DEFAULT_COMPANY_NAME)
	gs.company_named = _bool(data, "company_named")
	gs.funds = _int(data, "funds")
	gs.reputation = maxi(0, _int(data, "reputation"))
	gs.tier = clampi(_int(data, "tier"), 0, Progression.TIERS.size() - 1)
	gs.active_contract = _contract(_string(data, "active_contract"))
	if gs.active_contract:
		gs.contract_missions_done = clampi(_int(data, "contract_missions_done"), 0, gs.active_contract.mission_count - 1)
		for score: Variant in _array(data, "contract_scores"):
			if score is float:
				gs.contract_scores.append(int(score))
	gs.last_contract = _contract(_string(data, "last_contract"))
	gs.last_contract_performance = _int(data, "last_contract_performance", -1)
	for id: Variant in _array(data, "refused_contracts"):
		if id is String:
			gs.refused_contracts.append(StringName(id))
	for saved: Variant in _array(data, "roster"):
		if saved is Dictionary:
			gs.roster.append(_restore_operator(saved))
	gs.armory.clear()
	for id: Variant in _array(data, "armory"):
		if id is String and StringName(id) not in gs.armory and _item(id):
			gs.armory.append(StringName(id))
	# A new version may have added unlocks to tiers already reached.
	for level in gs.tier + 1:
		for id: StringName in Progression.tier_info(level).unlocks:
			if id not in gs.armory:
				gs.armory.append(id)
	gs.squad.assign(_operators_at(_array(data, "squad")))
	if not data.get("squad_ordered", false):
		gs.squad.assign(GameState.by_file_order(gs.squad))
	gs.last_result_summary = _string(data, "last_result_summary")
	gs.rng.seed = _string(data, "rng_seed", str(gs.rng.seed)).to_int()
	gs.rng.state = _string(data, "rng_state", str(gs.rng.state)).to_int()
	gs.tutorial_done = _bool(data, "tutorial_done")
	gs.onboarding_done = _bool(data, "onboarding_done")
	gs.chapter = clampi(_int(data, "chapter"), 0, Chapters.LAST)
	gs.contracts_completed = _int(data, "contracts_completed")
	gs.mout_level = clampi(_int(data, "mout_level"), 0, Training.MOUT_LEVELS.size() - 1)
	gs.rehearsal_built = _bool(data, "rehearsal_built")
	gs.rehearsed.assign(_operators_at(_array(data, "rehearsed")))
	Events.roster_changed.emit()
	Events.funds_changed.emit(gs.funds)
	Events.reputation_changed.emit(gs.reputation, gs.tier)
	Events.contract_changed.emit()


# --- Operators ---------------------------------------------------------------

static func _capture_operator(op: OperatorData) -> Dictionary:
	var stats := {}
	for stat in OperatorData.STATS:
		stats[stat] = op.get_stat(stat)
	var kit := op.loadout if op.loadout else Loadout.new()
	return {
		"callsign": op.callsign,
		"character_id": op.character_id,
		"rarity": op.rarity,
		"full_name": op.full_name,
		"background": op.background,
		"bio": op.bio,
		"look": op.look,
		"skin": op.skin,
		"status": op.status,
		"recovery_missions": op.recovery_missions,
		"stats": stats,
		"level": op.level,
		"xp": op.xp,
		"missions": op.missions,
		"kills": op.kills,
		"position": op.position,
		"position_xp": op.position_xp.keys().map(func(k: int) -> Array: return [k, op.position_xp[k]]),
		"worked_with": op.worked_with.keys().map(func(k: String) -> Array: return [k, op.worked_with[k]]),
		"primary": kit.primary.id if kit.primary else &"",
		"secondary": kit.secondary.id if kit.secondary else &"",
		"armor": kit.armor.id if kit.armor else &"",
		"helmet": kit.helmet.id if kit.helmet else &"",
		"utility": kit.utility.map(func(item: UtilityData) -> StringName: return item.id),
		"attachments": kit.attachments.keys().map(func(slot: int) -> Array: return [slot, kit.attachments[slot]]),
		"mags": [kit.primary_mags, kit.secondary_mags],
	}


static func _restore_operator(saved: Dictionary) -> OperatorData:
	var op := OperatorData.new()
	op.callsign = _string(saved, "callsign", "Unknown")
	op.character_id = StringName(_string(saved, "character_id"))
	op.rarity = clampi(_int(saved, "rarity"), 0, RecruitPool.RARITY_NAMES.size() - 1)
	op.full_name = _string(saved, "full_name")
	op.background = _string(saved, "background")
	op.bio = _string(saved, "bio")
	op.look = _string(saved, "look")
	op.skin = _int(saved, "skin", -1)
	op.status = clampi(_int(saved, "status"), 0, OperatorData.Status.size() - 1) as OperatorData.Status
	# Capped: a save from before recovery was shortened can hold longer stays out.
	op.recovery_missions = clampi(_int(saved, "recovery_missions"), 0, GameState.RECOVERY_MAX)
	var stats: Variant = saved.get("stats")
	if stats is Dictionary:
		for stat in OperatorData.STATS:
			op.set_stat(stat, _int(stats, stat, op.get_stat(stat)))
	op.level = maxi(1, _int(saved, "level", 1))
	op.xp = maxi(0, _int(saved, "xp"))
	op.missions = _int(saved, "missions")
	op.kills = _int(saved, "kills")
	op.position = clampi(_int(saved, "position"), 0, OperatorData.Position.size() - 1) as OperatorData.Position
	for pair: Variant in _array(saved, "position_xp"):
		if pair is Array and pair.size() == 2 and int(pair[0]) >= 0 and int(pair[0]) < OperatorData.Position.size():
			op.position_xp[int(pair[0])] = maxi(0, int(pair[1]))
	for pair: Variant in _array(saved, "worked_with"):
		if pair is Array and pair.size() == 2 and pair[0] is String:
			op.worked_with[pair[0]] = maxi(0, int(pair[1]))
	op.loadout = Loadout.new()
	op.loadout.primary = _item(_string(saved, "primary")) as WeaponData
	op.loadout.secondary = _item(_string(saved, "secondary")) as WeaponData
	op.loadout.armor = _item(_string(saved, "armor")) as ArmorData
	op.loadout.helmet = _item(_string(saved, "helmet")) as ArmorData
	for id: Variant in _array(saved, "utility"):
		var item := (_item(id) if id is String else null) as UtilityData
		if item:
			op.loadout.utility.append(item)
	for pair: Variant in _array(saved, "attachments"):
		if pair is Array and pair.size() == 2 and pair[1] is Array:
			var ids: Array = []
			for id: Variant in pair[1]:
				if id is String and ItemCatalog.get_item(StringName(id)) is AttachmentData:
					ids.append(StringName(id))
			op.loadout.attachments[int(pair[0])] = ids
	var mags := _array(saved, "mags")
	if mags.size() == 2:
		op.loadout.primary_mags = clampi(int(mags[0]), 0, Loadout.MAX_MAGS)
		op.loadout.secondary_mags = clampi(int(mags[1]), 0, Loadout.MAX_MAGS)
	return op


static func _indices(operators: Array[OperatorData]) -> Array:
	return operators.map(func(op: OperatorData) -> int: return GameState.roster.find(op))


static func _operators_at(indices: Array) -> Array:
	var result := []
	for index: Variant in indices:
		if index is float and index >= 0 and index < GameState.roster.size():
			result.append(GameState.roster[int(index)])
	return result


# --- Lookups and typed reads --------------------------------------------------

## Null for an id this version doesn't have.
static func _item(id: String) -> ItemData:
	for item: ItemData in ItemCatalog.ITEMS:
		if item.id == StringName(id):
			return item
	return null


static func _contract(id: String) -> ContractData:
	for contract: ContractData in ContractCatalog.CONTRACTS:
		if contract.id == StringName(id):
			return contract
	return null


static func _number(data: Dictionary, key: String, fallback := 0.0) -> float:
	var value: Variant = data.get(key)
	return value if value is float else fallback


static func _int(data: Dictionary, key: String, fallback := 0) -> int:
	return int(_number(data, key, fallback))


static func _bool(data: Dictionary, key: String) -> bool:
	var value: Variant = data.get(key)
	return value if value is bool else false


static func _string(data: Dictionary, key: String, fallback := "") -> String:
	var value: Variant = data.get(key)
	return value if value is String else fallback


static func _array(data: Dictionary, key: String) -> Array:
	var value: Variant = data.get(key)
	return value if value is Array else []
