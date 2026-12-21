class_name Recruitment
## Generates recruits and hostiles.

const CALLSIGNS := [
	"Anvil", "Birch", "Cinder", "Dune", "Echo", "Flint", "Gale", "Harrow",
	"Iron", "Jinx", "Kestrel", "Lark", "Moss", "Nomad", "Onyx", "Pike",
	"Quill", "Rook", "Sable", "Thorn", "Umber", "Vex", "Wren", "Yarrow",
]
const BASE_COST := 600
const COST_PER_RATING := 25


## quality 0–1 shifts the stat average from ~30 to ~55.
static func generate(rng: RandomNumberGenerator, quality := 0.0) -> OperatorData:
	var op := OperatorData.new()
	op.callsign = CALLSIGNS[rng.randi() % CALLSIGNS.size()]
	var average := lerpf(30.0, 55.0, quality)
	for stat in OperatorData.STATS:
		op.set_stat(stat, roundi(average + rng.randfn(0.0, 8.0)))
	op.loadout = ItemCatalog.starter_loadout()
	# Everyone comes having done some job before, a little or a lot.
	op.position = rng.randi_range(0, OperatorData.Position.size() - 1) as OperatorData.Position
	if op.position != OperatorData.Position.RIFLEMAN:
		op.position_xp[op.position] = roundi(rng.randf_range(0.0, 1.0) * lerpf(6.0, 24.0, quality))
	return op


static func generate_hostile(rng: RandomNumberGenerator, quality: float) -> OperatorData:
	var op := generate(rng, quality)
	op.level = 1 + roundi(quality * 8.0)
	return op


static func hire_cost(op: OperatorData) -> int:
	return BASE_COST + op.rating() * COST_PER_RATING


## Hostile kit scales with how dangerous the contract is: pistols and no
## armor for small-town jobs, carbines and plates at the top.
## `type` changes which guns they favour.
static func hostile_loadout(rng: RandomNumberGenerator, quality: float, type: HostileTypeData = null) -> Loadout:
	var loadout := Loadout.new()
	var roll := clampf(quality + rng.randf_range(-0.15, 0.15), 0.0, 1.0)
	if roll < (type.pistol_below if type else 0.2):
		loadout.primary = ItemCatalog.get_item(&"pistol")
	elif roll < 0.45:
		var choices: Array[StringName] = [&"shotgun", &"smg"]
		if type:
			choices = type.weapons
		loadout.primary = ItemCatalog.get_item(choices[rng.randi() % choices.size()])
		if loadout.primary.id != &"pistol":
			loadout.secondary = ItemCatalog.get_item(&"pistol")
	else:
		loadout.primary = ItemCatalog.get_item(&"carbine")
		loadout.secondary = ItemCatalog.get_item(&"pistol")
	if roll >= 0.7:
		loadout.armor = ItemCatalog.get_item(&"plate_carrier")
	elif roll >= 0.35:
		loadout.armor = ItemCatalog.get_item(&"soft_armor")
	return loadout
