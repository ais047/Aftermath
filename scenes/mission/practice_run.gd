class_name PracticeRun
extends Node
## A run through the MOUT test house: a made-up squad with mixed kit against a
## random handful of armed hostiles. It has its own dice and touches nothing in
## the campaign. R rolls a new run; F shows the whole map and everyone on it.

const TITLE_SCENE := "res://scenes/title/title.tscn"
## Primary and armor for each operator in turn, so every model gets used.
const KITS: Array = [
	[&"smg", &"soft_armor"], [&"carbine", &"plate_carrier"],
	[&"shotgun", &"soft_armor"], [&"pistol", &""],
]
## The squad is above average: every stat around this, give or take, with some
## missions behind them.
const SQUAD_STAT := 68
const SQUAD_SPREAD := 8
const SQUAD_LEVEL := 4
const SQUAD_MISSIONS := 12
const HOSTILE_QUALITY := 0.15
## Hostile gear is rolled apart from skill: pistols up to carbines and plates.
const MAX_GEAR := 0.9

var rng := RandomNumberGenerator.new()
var seconds := 0.0
var _mission: Node3D
var _revealed := false


func _init(mission: Node3D) -> void:
	name = "PracticeRun"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mission = mission
	rng.randomize()


func _process(delta: float) -> void:
	if not get_tree().paused:
		seconds += delta


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).keycode:
		KEY_R:
			get_viewport().set_input_as_handled()
			restart()
		KEY_F:
			get_viewport().set_input_as_handled()
			set_revealed(not _revealed)


func squad() -> Array[OperatorData]:
	var result: Array[OperatorData] = []
	var taken := {}
	while result.size() < KITS.size():
		var op := Recruitment.generate(rng)
		for stat in OperatorData.STATS:
			op.set_stat(stat, SQUAD_STAT + rng.randi_range(-SQUAD_SPREAD, SQUAD_SPREAD))
		op.level = SQUAD_LEVEL
		op.missions = SQUAD_MISSIONS
		if taken.has(op.callsign):
			continue
		taken[op.callsign] = true
		op.loadout = kit_for_slot(result.size())
		result.append(op)
	return result


## Shared by the test house and the title squad.
static func kit_for_slot(slot: int) -> Loadout:
	var kit: Array = KITS[slot]
	var loadout := ItemCatalog.starter_loadout()
	if kit[0] == &"pistol":
		loadout.primary = null
		loadout.secondary = ItemCatalog.get_item(&"pistol")
	else:
		loadout.primary = ItemCatalog.get_item(kit[0])
	loadout.utility.append(ItemCatalog.get_item(&"lockpick" if slot % 2 == 0 else &"haligan") as UtilityData)
	loadout.armor = ItemCatalog.get_item(kit[1]) if kit[1] != &"" else null
	return loadout


func set_revealed(on: bool) -> void:
	_revealed = on
	Mind.show = on
	var fog: FogOfWar = _mission.fog
	if fog:
		fog.reveal = on
		fog.set_shading(not on, 0.2)


func restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func summary(success: bool, hostiles: int, hostiles_left: int, lost: int) -> String:
	return "MOUT HOUSE: %s\n%d of %d hostiles dealt with, %d operators out.\nTime: %.0f seconds. Nothing here counts toward the campaign." % [
		"clear" if success else "squad out", hostiles - hostiles_left, hostiles, lost, seconds]
