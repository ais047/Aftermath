extends SceneTree
## Saves a campaign, wipes it, loads it back and compares; then checks that
## damaged saves are refused without touching the running campaign. Uses its
## own folder, never the player's saves.
##   godot4 --headless -s tools/save_test.gd

const FOLDER := "user://test_saves"
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAILED: ", what)


func _run() -> void:
	# Loaded now, not by class name: it needs the autoloads to exist.
	var saves = load("res://scripts/systems/save_game.gd")
	var gs := root.get_node("GameState")
	saves.folder = FOLDER
	DirAccess.make_dir_recursive_absolute(FOLDER)
	for file in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER + "/" + file)
	_expect(not saves.save("1"), "nothing to save before a campaign")
	gs.new_campaign()
	gs.set_company_name("Test \"Quoted\" Co ü")
	gs.funds = 50000
	gs.tier = 2
	gs.reputation = 77
	for i in 4:
		gs.recruit()
	for level in 3:
		gs._unlock_tier_items(level)
	var op = gs.roster[1]
	op.loadout.primary = load("res://resources/items/carbine.tres")
	op.loadout.armor = null
	op.loadout.utility.append(load("res://resources/items/flashbang.tres"))
	op.loadout.primary_mags = 6
	op.loadout.secondary_mags = 1
	op.status = 1
	op.recovery_missions = 2
	op.kills = 9
	gs.squad.assign([gs.roster[3], gs.roster[0]])
	gs.rehearsed.assign([gs.roster[2]])
	gs.active_contract = load("res://resources/contracts/county_narcotics.tres")
	gs.contract_missions_done = 1
	gs.contract_scores.assign([64])
	gs.last_contract = load("res://resources/contracts/fugitive_recovery.tres")
	gs.last_contract_performance = 81
	gs.refused_contracts.assign([&"gang_suppression"])
	gs.tutorial_done = true
	gs.onboarding_done = true
	gs.chapter = 2
	gs.mout_level = 1
	gs.rehearsal_built = true
	var before := _state(saves)
	_expect(saves.save("1"), "save")
	var next_roll: int = gs.rng.randi()
	gs.new_campaign()
	_expect(saves.load_slot("1"), "load")
	_expect(_state(saves) == before, "everything comes back the same")
	_expect(gs.rng.randi() == next_roll, "the dice carry on")
	_expect(gs.squad[0] == gs.roster[3] and gs.rehearsed[0] == gs.roster[2], "squad members are the roster's own")
	_expect(gs.roster[1].loadout.primary == load("res://resources/items/carbine.tres"), "items are shared")
	_expect(gs.roster[1].loadout.primary_mags == 6 and gs.roster[1].loadout.secondary_mags == 1, "spare magazines come back")
	_expect(gs.roster.all(func(o): return o.character_id != &"" and o.look != "" and o.bio != ""), "recruits keep who they are")
	_expect(gs.active_contract == load("res://resources/contracts/county_narcotics.tres"), "contracts are shared")

	var running := _state(saves)
	var bad := {"empty": "", "cut off": FileAccess.get_file_as_string(saves.path("1")).left(300),
		"not a save": "[1, 2]", "no roster": "{\"version\": 1}", "newer": "{\"version\": 99, \"roster\": []}"}
	for label: String in bad:
		var file := FileAccess.open(saves.path("2"), FileAccess.WRITE)
		file.store_string(bad[label])
		file.close()
		_expect(not saves.load_slot("2"), "refuse a save that is " + label)
	_expect(not saves.load_slot("3"), "refuse an empty slot")
	_expect(_state(saves) == running, "a refused save changes nothing")
	_expect(saves.newest() == "1", "newest skips damaged saves")
	# Odd but readable: wrong types and unknown ids fall back quietly.
	var odd := FileAccess.open(saves.path("2"), FileAccess.WRITE)
	odd.store_string("{\"version\": 1, \"roster\": [{\"callsign\": 5, \"primary\": \"gone\", \"stats\": []}, 3], \"tier\": 900, \"chapter\": 900, \"squad\": [7, -1, \"x\"], \"active_contract\": \"gone\"}")
	odd.close()
	_expect(saves.load_slot("2") and gs.roster.size() == 1 and gs.squad.is_empty() and gs.chapter < 900 and gs.active_contract == null, "odd save")
	for file in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER + "/" + file)
	DirAccess.remove_absolute(FOLDER)
	print("SAVE TEST ", "OK" if failures == 0 else "FAILED %d" % failures)
	quit(mini(failures, 1))


func _state(saves: GDScript) -> String:
	var data: Dictionary = saves.capture()
	data.erase("saved_at")
	data.erase("saved_unix")
	return JSON.stringify(data)
