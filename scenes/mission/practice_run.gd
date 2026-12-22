class_name PracticeRun
extends Node
## A run through the MOUT test house: a made-up squad with mixed kit against a
## random handful of armed hostiles. It has its own dice and touches nothing in
## the campaign. R rolls a new run; F shows the whole map and everyone on it.
## Before the first run a setup panel picks how many operators (1 to
## MAX_OPERATORS), how many hostiles (1 to 7, or a random number) and the squad's
## Tactics; R then rolls new runs with the same setup, and the Setup button
## (top left) brings the panel back. The Tactics selector there (or T) changes
## just that and starts a new run. Headless runs (tests) skip the panel.
## The panel's Equipment grid picks each operator's kit (long gun, pistol,
## suppressor, armor, helmet, flashbangs, tools); untouched, it's the default
## mix below. Picks are kept across runs until "Default kit".
## The Map choice keeps the hand-built MOUT house (Standard) or generates a
## house of the chosen size from a floor plan (HouseGenerator); the same house
## stays across runs until "New house" (in the panel, or beside the Tactics
## selector during a run, where the House menu also swaps map and size and
## starts a new run). The Mission choice sets who's inside
## and how they act (JOBS): a raid, bond enforcement, a runner, unknown
## suspects, or a full raid on a hostile house.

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
## Each operator's position, by slot, and the XP they have in it (rank 3).
const POSITIONS: Array[OperatorData.Position] = [
	OperatorData.Position.POINT, OperatorData.Position.BREACHER,
	OperatorData.Position.MEDIC, OperatorData.Position.MARKSMAN,
]
const SQUAD_POSITION_XP := 20
const HOSTILE_QUALITY := 0.15
## Squad Tactics for each level of the selector (give or take SQUAD_SPREAD):
## Low is below where anyone thinks about flashbangs or angles, Elite is past
## everything Tactics unlocks.
## The same table sets the gunmen for the Enemy AI selector, so the same level
## on both is an even match. `base` is every other stat (give or take
## SQUAD_SPREAD): Untrained are the lowest of the low, people who've never been
## taught anything, slow and poor shots; from Low up the squad is the same
## above-average people and only Tactics changes.
const TACTICS_LEVELS: Array[Dictionary] = [
	{name = "Untrained", tactics = 5, base = 30},
	{name = "Low", tactics = 25, base = SQUAD_STAT}, {name = "Medium", tactics = 50, base = SQUAD_STAT},
	{name = "High", tactics = 75, base = SQUAD_STAT}, {name = "Elite", tactics = 95, base = SQUAD_STAT},
]

## Whether the gunmen carry the squad's kits (guns, armor, helmets; no utility)
## instead of their own rolled gear: with the same level, an even fight.
static var matched_gear := false

## Most operators the setup allows; past the house's four spawn spots they line
## up in rows behind (Mission._spawn_operators). Hostiles: one per spawn spot.
const MAX_OPERATORS := 8
const MAX_HOSTILES := 7

signal setup_done

## Elite squads are this fit, give or take, in these stats.
const ELITE_FIT := 92
const ELITE_FITNESS: Array[StringName] = [&"strength", &"cardio"]

## The setup, kept across new runs (the scene reloads). hostile_count 0: a
## random number, as many as the mission's practice_hostiles allows.
static var tactics_level := 3
static var enemy_level := 0
static var squad_size := 4
static var hostile_count := 0
## Tests: the same dice every run (-1: random).
static var seed_override := -1
## Set by R and the Tactics selector: the next run starts straight away.
static var skip_setup := false
## Each operator's kit as picked in the setup, by slot: {primary, secondary,
## armor, helmet (item ids, &"" for none), suppressed, utility (ids, a
## flashbang once for each)}. A slot not in here gets its default (default_pick).
static var kit_picks := {}
## Most flashbangs the setup lets one operator carry.
const MAX_FLASHBANGS := 4

## The house: the hand-built one, or a generated one (HouseGenerator).
enum MapKind { STANDARD, GENERATED }
static var map_kind := MapKind.STANDARD
## HouseBlueprints.Size of a generated house.
static var map_size := 1
## The generated house's seed, kept across runs (-1: roll one).
static var map_seed := -1
## What kind of job the run is. Each sets who's inside and how they act:
## - range: how many when the setup leaves it random (Vector2i.ZERO: the map's own);
## - posture: the mission's tempo;
## - fugitive: they hide, are challenged and decide (FugitiveAction); one
##   getting away fails the run. runner: he bolts as soon as he sees the squad;
## - unarmed, concealed, nerve: replace the hostile type's (negative: keep it);
## - label: what they're called (""; the hostile type's);
## - stash: a generated house has a stash room and boarded windows.
enum Job { RAID, BOND, CHASE, UNKNOWN, HOSTILE }
const JOBS: Array[Dictionary] = [
	{name = "Raid a house", range = Vector2i.ZERO, posture = Posture.Kind.DYNAMIC, fugitive = false, runner = false,
		unarmed = -1.0, concealed = -1.0, nerve = 0, label = "", stash = false},
	{name = "Bond enforcement (bring a fugitive in)", range = Vector2i(1, 2), posture = Posture.Kind.DELIBERATE, fugitive = true, runner = false,
		unarmed = 0.5, concealed = 0.3, nerve = -10, label = "Fugitive", stash = false},
	{name = "Chase a runner", range = Vector2i(1, 1), posture = Posture.Kind.DYNAMIC, fugitive = true, runner = true,
		unarmed = 0.6, concealed = 0.3, nerve = -15, label = "Runner", stash = false},
	{name = "Unknown suspects (armed or not?)", range = Vector2i(2, 5), posture = Posture.Kind.DELIBERATE, fugitive = false, runner = false,
		unarmed = 0.5, concealed = 0.4, nerve = -10, label = "Suspect", stash = false},
	{name = "Full raid (hostile house)", range = Vector2i(4, 7), posture = Posture.Kind.DYNAMIC, fugitive = false, runner = false,
		unarmed = 0.0, concealed = 0.3, nerve = 15, label = "Gunman", stash = true},
]
static var job := Job.RAID

## The setup is done (or skipped) and the run can start.
var ready_to_go := false
var _selector: Control
var _setup_panel: Control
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
	if seed_override >= 0:
		rng.seed = seed_override
	else:
		rng.randomize()


func _process(delta: float) -> void:
	if ready_to_go and not get_tree().paused:
		seconds += delta


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if not ready_to_go:
		var key := (event as InputEventKey).keycode
		if _setup_panel and (key == KEY_ENTER or key == KEY_KP_ENTER):
			get_viewport().set_input_as_handled()
			_setup_panel.queue_free()
			start()
		return
	match (event as InputEventKey).keycode:
		KEY_R:
			get_viewport().set_input_as_handled()
			restart()
		KEY_F:
			get_viewport().set_input_as_handled()
			set_revealed(not _revealed)
		KEY_T:
			get_viewport().set_input_as_handled()
			set_tactics_level((tactics_level + 1) % TACTICS_LEVELS.size())


func squad() -> Array[OperatorData]:
	var result: Array[OperatorData] = []
	var taken := {}
	while result.size() < squad_size:
		var op := Recruitment.generate(rng)
		roll_stats(op, tactics_level)
		op.level = SQUAD_LEVEL
		op.missions = SQUAD_MISSIONS
		if taken.has(op.callsign):
			continue
		taken[op.callsign] = true
		op.loadout = loadout_for(result.size())
		# One of each job, done it a fair bit.
		op.position = POSITIONS[result.size() % POSITIONS.size()]
		op.position_xp = {op.position: SQUAD_POSITION_XP}
		result.append(op)
	# They've been working together a good while (cohesion): full familiarity.
	for op in result:
		for mate in result:
			if mate != op:
				op.worked_with[mate.callsign] = SQUAD_MISSIONS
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
	# Two on radios, two without: you can see the difference in how they talk.
	if slot < 2:
		loadout.utility.append(ItemCatalog.get_item(&"radio") as UtilityData)
	loadout.armor = ItemCatalog.get_item(kit[1]) if kit[1] != &"" else null
	return loadout


## Operator `slot`'s kit: what the setup picked, or the default.
static func kit_pick(slot: int) -> Dictionary:
	return kit_picks[slot] if kit_picks.has(slot) else default_pick(slot)


## The default kit for a slot: the KITS mix (kit_for_slot), half the squad
## suppressed (to hear and see the difference), a medkit for the medic.
static func default_pick(slot: int) -> Dictionary:
	var kit := kit_for_slot(slot % KITS.size())
	var utility: Array[StringName] = []
	for item in kit.utility:
		utility.append(item.id)
	if POSITIONS[slot % POSITIONS.size()] == OperatorData.Position.MEDIC:
		utility.append(&"medkit")
	return {
		primary = kit.primary.id if kit.primary else &"",
		secondary = kit.secondary.id if kit.secondary else &"",
		armor = kit.armor.id if kit.armor else &"",
		helmet = kit.helmet.id if kit.helmet else &"",
		suppressed = slot % 2 == 1,
		utility = utility,
		mags = 3,
	}


## The picked kit as a Loadout. With neither gun picked he gets the pistol:
## nobody goes in unarmed. The suppressor goes on the long gun if there is one.
static func loadout_for(slot: int) -> Loadout:
	var pick := kit_pick(slot)
	var loadout := Loadout.new()
	loadout.primary = _picked(pick.primary)
	loadout.secondary = _picked(pick.secondary)
	if loadout.primary == null and loadout.secondary == null:
		loadout.secondary = ItemCatalog.get_item(&"pistol")
	loadout.armor = _picked(pick.armor)
	loadout.helmet = _picked(pick.helmet)
	# Spare magazines for the long gun, or the pistol without one.
	var mags: int = pick.get("mags", 3)
	if loadout.primary:
		loadout.primary_mags = mags
	else:
		loadout.secondary_mags = mags
	for id: StringName in pick.utility:
		loadout.utility.append(ItemCatalog.get_item(id) as UtilityData)
	if pick.suppressed:
		loadout.toggle_attachment(ItemData.Slot.PRIMARY if loadout.primary else ItemData.Slot.SECONDARY, &"suppressor")
	return loadout


static func _picked(id: StringName) -> ItemData:
	return null if id == &"" else ItemCatalog.get_item(id)


## Every item in the catalog for a slot (the setup's drop-downs).
static func catalog_items(slot: ItemData.Slot) -> Array[ItemData]:
	var result: Array[ItemData] = []
	for item: ItemData in ItemCatalog.ITEMS:
		if item.slot == slot:
			result.append(item)
	return result


## A gunman at the enemy selector's level (Low leaves him as rolled).
func toughen(data: OperatorData) -> void:
	roll_stats(data, enemy_level)
	data.level = maxi(data.level, 1 + enemy_level * 2)


## Every stat for someone at this level (TACTICS_LEVELS), squad or gunman.
func roll_stats(op: OperatorData, level: int) -> void:
	var row: Dictionary = TACTICS_LEVELS[level]
	for stat in OperatorData.STATS:
		op.set_stat(stat, row.base + rng.randi_range(-SQUAD_SPREAD, SQUAD_SPREAD))
	op.tactics = clampi(row.tactics + rng.randi_range(-SQUAD_SPREAD, SQUAD_SPREAD) / 2, 0, 100)
	if level == TACTICS_LEVELS.size() - 1:
		# Elite: fit as well as sharp (OperatorData.drill), so with a squad
		# that knows each other they clear faster.
		for stat: StringName in ELITE_FITNESS:
			# No dice: the rest of the run rolls the same as at other levels.
			op.set_stat(stat, ELITE_FIT + absi(hash(op.callsign + stat)) % (SQUAD_SPREAD + 1) - SQUAD_SPREAD / 2)


## Gunman i's kit with matched_gear: the squad's kit for that slot (as picked
## in the setup), guns and armor only.
func matched_kit(index: int) -> Loadout:
	var kit := loadout_for(index % maxi(squad_size, 1))
	kit.utility.clear()
	return kit


## How many hostiles this run: the setup's number, or random in `range`.
func hostiles_wanted(range_: Vector2i) -> int:
	if hostile_count > 0:
		return hostile_count
	var wanted: Vector2i = JOBS[job].range
	if wanted == Vector2i.ZERO:
		wanted = range_
	return rng.randi_range(wanted.x, wanted.y)


## Before the navmesh bake: the generated house (if picked) in place of the
## standard one, and the job's people (hostile type) and tempo.
func prepare() -> void:
	var settings: Dictionary = JOBS[job]
	var base: HostileTypeData = _mission.hostile_type
	var people: HostileTypeData = base.duplicate() if base else HostileTypeData.new()
	if settings.unarmed >= 0.0:
		people.unarmed = settings.unarmed
	if settings.concealed >= 0.0:
		people.concealed = settings.concealed
	people.nerve += settings.nerve
	if settings.label != "":
		people.label = settings.label
	_mission.hostile_type = people
	_mission.default_posture = settings.posture
	if map_kind != MapKind.GENERATED:
		return
	if map_seed < 0:
		map_seed = seed_override if seed_override >= 0 else randi()
	var house := HouseGenerator.generate(map_seed, map_size, settings.stash)
	if house.is_empty():
		return
	HouseGenerator.build_into(house, _mission.level, _mission.operator_spawns, _mission.hostile_spawns)
	_mission.location_name = "%s (%s)" % [house.blueprint, HouseBlueprints.SIZE_NAMES[map_size]]


## After the bake, in a generated house: spawn spots the squad can't walk to
## (boxed in by furniture) go.
func drop_unreachable_spots() -> void:
	if map_kind != MapKind.GENERATED or _mission.operator_spawns.get_child_count() == 0:
		return
	var start: Vector3 = (_mission.operator_spawns.get_child(0) as Node3D).global_position
	for marker: Node3D in _mission.hostile_spawns.get_children():
		var path := Nav.path(_mission, start, marker.global_position)
		if path.is_empty() or Flat.distance(path[-1], marker.global_position) > 0.6:
			_mission.hostile_spawns.remove_child(marker)
			marker.queue_free()


## The job: the hostiles are fugitives (Mission: hide spots, escape fails it).
func fugitive_job() -> bool:
	return JOBS[job].fugitive


func runner_job() -> bool:
	return JOBS[job].runner


## Whether the setup panel comes up first: not after R, nor in tests.
func needs_setup() -> bool:
	return not skip_setup and DisplayServer.get_name() != "headless"


## Marks the setup done: the mission spawns everyone and starts.
func start() -> void:
	ready_to_go = true
	seconds = 0.0
	if _selector:
		_selector.show()
	setup_done.emit()


## The setup panel in the middle of the screen: operators, hostiles, Tactics,
## and Start (or Enter).
func make_setup() -> Control:
	var center := CenterContainer.new()
	_setup_panel = center
	center.process_mode = Node.PROCESS_MODE_ALWAYS
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", Hud.box(Hud.DARK, 18))
	center.add_child(panel)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 10)
	panel.add_child(lines)
	var title := Label.new()
	title.text = "MOUT diagnosis test: set up the run"
	title.add_theme_font_size_override(&"font_size", 24)
	lines.add_child(title)
	var mission_type := _choice(lines, "Mission", JOBS.map(func(entry: Dictionary) -> String: return entry.name), job)
	mission_type.item_selected.connect(func(index: int) -> void:
		job = index as Job
		# prepare() set the people, tempo and stash room as the scene loaded.
		restart_setup())
	# The house is built before the panel shows: a new choice reloads the scene.
	var map := _choice(lines, "Map", ["Standard (MOUT house)", "Generated house"], map_kind)
	map.item_selected.connect(func(index: int) -> void:
		map_kind = index as MapKind
		restart_setup())
	var house_size := _choice(lines, "House size", Array(HouseBlueprints.SIZE_NAMES), map_size)
	house_size.disabled = map_kind != MapKind.GENERATED
	house_size.item_selected.connect(func(index: int) -> void:
		map_size = index
		map_seed = -1
		restart_setup())
	var reroll := Button.new()
	reroll.text = "New house"
	reroll.disabled = map_kind != MapKind.GENERATED
	reroll.pressed.connect(func() -> void:
		map_seed = -1
		restart_setup())
	house_size.get_parent().add_child(reroll)
	var operators := _choice(lines, "Operators", range(1, MAX_OPERATORS + 1).map(func(n: int) -> String: return str(n)), squad_size - 1)
	operators.item_selected.connect(func(index: int) -> void: squad_size = index + 1)
	var hostiles := _choice(lines, "Hostiles", ["Random (by mission)"] + range(1, MAX_HOSTILES + 1).map(func(n: int) -> String: return str(n)), hostile_count)
	hostiles.item_selected.connect(func(index: int) -> void: hostile_count = index)
	var tactics := _choice(lines, "Squad tactics", TACTICS_LEVELS.map(func(level: Dictionary) -> String: return "%s (%d)" % [level.name, level.tactics]), tactics_level)
	tactics.item_selected.connect(func(index: int) -> void: tactics_level = index)
	var enemies := _choice(lines, "Enemy AI", _enemy_names(), enemy_level)
	enemies.item_selected.connect(func(index: int) -> void: enemy_level = index)
	var gear := _choice(lines, "Enemy gear", ["Their own (rolled)", "Same as the squad"], int(matched_gear))
	gear.item_selected.connect(func(index: int) -> void: matched_gear = index == 1)
	# Who's going in: stats and kit, as they'll be on the run.
	var profiles := RichTextLabel.new()
	profiles.bbcode_enabled = true
	profiles.fit_content = true
	profiles.custom_minimum_size = Vector2(980, 0)
	profiles.add_theme_font_size_override(&"normal_font_size", 15)
	profiles.add_theme_font_size_override(&"bold_font_size", 15)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1000, 260)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(profiles)
	lines.add_child(scroll)
	var refresh := func(_index := 0) -> void: profiles.text = squad_profiles()
	# Each operator's kit: a row of drop-downs, rebuilt when the squad changes.
	var kit_title := HBoxContainer.new()
	var kit_label := Label.new()
	kit_label.text = "Equipment"
	kit_label.add_theme_font_size_override(&"font_size", 18)
	kit_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kit_title.add_child(kit_label)
	var reset := Button.new()
	reset.text = "Default kit"
	kit_title.add_child(reset)
	lines.add_child(kit_title)
	var grid := GridContainer.new()
	grid.columns = 9
	grid.add_theme_constant_override(&"h_separation", 8)
	grid.add_theme_constant_override(&"v_separation", 4)
	lines.add_child(grid)
	var rebuild := func(_index := 0) -> void:
		_fill_kit_grid(grid, refresh)
		refresh.call()
	reset.pressed.connect(func() -> void:
		kit_picks.clear()
		rebuild.call())
	for choice: OptionButton in [operators, tactics]:
		choice.item_selected.connect(rebuild)
	rebuild.call()
	lines.move_child(scroll, -1)
	var go := Button.new()
	go.text = "Start  (Enter)"
	go.add_theme_font_size_override(&"font_size", 20)
	go.pressed.connect(func() -> void:
		center.queue_free()
		start())
	lines.add_child(go)
	go.grab_focus.call_deferred()
	return center


## The equipment grid: a header row, then one row of drop-downs per operator.
## Every change goes into kit_picks and redraws the profiles.
func _fill_kit_grid(grid: GridContainer, refresh: Callable) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	for heading in ["", "Long gun", "Pistol", "Suppressed", "Armor", "Helmet", "Flashbangs", "Spare mags", "Tools"]:
		var label := Label.new()
		label.text = heading
		label.add_theme_color_override(&"font_color", Color(0.73, 0.73, 0.73))
		grid.add_child(label)
	var saved := rng.state
	var preview := squad()
	rng.state = saved
	for slot in preview.size():
		var pick := kit_pick(slot).duplicate(true)
		var store := func() -> void:
			kit_picks[slot] = pick
			refresh.call()
		var who := Label.new()
		who.text = "%s (%s)" % [preview[slot].callsign, OperatorData.POSITION_NAMES[preview[slot].position]]
		who.custom_minimum_size.x = 170
		grid.add_child(who)
		for field: Array in [[&"primary", ItemData.Slot.PRIMARY, "none"], [&"secondary", ItemData.Slot.SECONDARY, "none"],
				[&"armor", ItemData.Slot.ARMOR, "no armor"], [&"helmet", ItemData.Slot.HELMET, "no helmet"]]:
			if field[0] == &"armor":
				var quiet := CheckBox.new()
				quiet.button_pressed = pick.suppressed
				quiet.toggled.connect(func(on: bool) -> void:
					pick.suppressed = on
					store.call())
				grid.add_child(quiet)
			var ids: Array[StringName] = [&""]
			for item in catalog_items(field[1]):
				ids.append(item.id)
			var drop := OptionButton.new()
			for id in ids:
				drop.add_item(field[2] if id == &"" else ItemCatalog.get_item(id).display_name)
			drop.select(maxi(ids.find(pick[field[0]]), 0))
			var key: StringName = field[0]
			drop.item_selected.connect(func(index: int) -> void:
				pick[key] = ids[index]
				store.call())
			grid.add_child(drop)
		var bangs := OptionButton.new()
		for n in MAX_FLASHBANGS + 1:
			bangs.add_item(str(n))
		bangs.select(mini(pick.utility.count(&"flashbang"), MAX_FLASHBANGS))
		bangs.item_selected.connect(func(index: int) -> void:
			var utility: Array[StringName] = []
			for id: StringName in pick.utility:
				if id != &"flashbang":
					utility.append(id)
			for _n in index:
				utility.append(&"flashbang")
			pick.utility = utility
			store.call())
		grid.add_child(bangs)
		var mags := OptionButton.new()
		for n in Loadout.MAX_MAGS + 1:
			mags.add_item(str(n))
		mags.select(clampi(pick.get("mags", 3), 0, Loadout.MAX_MAGS))
		mags.item_selected.connect(func(index: int) -> void:
			pick.mags = index
			store.call())
		grid.add_child(mags)
		grid.add_child(_tools_menu(pick, store))


## The tools drop-down: every utility item but flashbangs, ticked on and off.
func _tools_menu(pick: Dictionary, store: Callable) -> MenuButton:
	var menu := MenuButton.new()
	menu.flat = false
	var popup := menu.get_popup()
	popup.hide_on_checkable_item_selection = false
	var tools: Array[StringName] = []
	for item in catalog_items(ItemData.Slot.UTILITY):
		if item.id != &"flashbang":
			tools.append(item.id)
			popup.add_check_item(item.display_name)
			popup.set_item_checked(tools.size() - 1, item.id in pick.utility)
	var caption := func() -> void:
		var names := PackedStringArray()
		for id: StringName in tools:
			if id in pick.utility:
				names.append(ItemCatalog.get_item(id).display_name)
		menu.text = ", ".join(names) if not names.is_empty() else "none"
	caption.call()
	popup.index_pressed.connect(func(index: int) -> void:
		var id := tools[index]
		var utility: Array[StringName] = []
		utility.assign(pick.utility)
		if id in utility:
			utility.erase(id)
		else:
			utility.append(id)
		pick.utility = utility
		popup.set_item_checked(index, id in utility)
		caption.call()
		store.call())
	return menu


## The squad the setup will send in, as text for the setup panel: each one's
## job, stats and kit. Rolled with a copy of the dice, so it's exactly the
## squad that starts.
func squad_profiles() -> String:
	var saved := rng.state
	var preview := squad()
	rng.state = saved
	var out := PackedStringArray()
	for op in preview:
		# A card: who, then the stats four to a row with a bar each, then the kit.
		var card := "[font_size=17][b]%s[/b][/font_size]   [color=#bbb]%s · Level %d[/color]\n" % [op.callsign, OperatorData.POSITION_NAMES[op.position], op.level]
		card += "[table=8]"
		for stat in OperatorData.STATS:
			card += "[cell padding=0,3,10,3][color=#bbb]%s[/color][/cell][cell padding=0,3,28,3]%s[/cell]" % [String(stat).capitalize(), _stat_cell(op.get_stat(stat))]
		card += "[/table]\n"
		var kit := op.loadout
		var utility := PackedStringArray()
		for item in kit.utility:
			utility.append(item.display_name)
		card += "[color=#bbb]Guns[/color]  %s%s,  %s%s\n" % [
			kit.primary.display_name if kit.primary else "no long gun", " (suppressed)" if kit.primary and kit.is_suppressed(ItemData.Slot.PRIMARY) else "",
			kit.secondary.display_name if kit.secondary else "no pistol", " (suppressed)" if kit.secondary and kit.is_suppressed(ItemData.Slot.SECONDARY) else ""]
		card += "[color=#bbb]Protection[/color]  %s,  %s\n" % [kit.armor.display_name if kit.armor else "no armor", kit.helmet.display_name if kit.helmet else "no helmet"]
		card += "[color=#bbb]Utility[/color]  %s" % (", ".join(utility) if not utility.is_empty() else "none")
		out.append(card)
	return "\n\n[color=#555]────────────────────────────────────────[/color]\n\n".join(out)


## A stat's number and a bar, coloured by how good it is: red under 40, amber
## under 60, white under 75, green above. The bar is shaded spaces, so it needs
## no special glyphs.
static func _stat_cell(value: int) -> String:
	var colour := "#e66" if value < 40 else "#ec6" if value < 60 else "#ddd" if value < 75 else "#7d7"
	var filled := clampi(roundi(value / 10.0), 0, 10)
	var space := String.chr(0xA0)
	return "[color=%s][b]%3d[/b][/color] [bgcolor=%s]%s[/bgcolor][bgcolor=#333]%s[/bgcolor]" % [colour, value, colour, space.repeat(filled * 2), space.repeat((10 - filled) * 2)]


## A labelled drop-down in the setup panel.
func _choice(lines: VBoxContainer, text: String, items: Array, selected: int) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	lines.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 150
	label.add_theme_font_size_override(&"font_size", 18)
	row.add_child(label)
	var choice := OptionButton.new()
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item: String in items:
		choice.add_item(item)
	choice.select(selected)
	row.add_child(choice)
	return choice


## The Tactics selector and the Setup button, under the status line.
func make_selector() -> Control:
	var row := HBoxContainer.new()
	_selector = row
	row.visible = ready_to_go
	row.process_mode = Node.PROCESS_MODE_ALWAYS
	row.position = Vector2(16, 76)
	row.add_theme_constant_override(&"separation", 8)
	var label := Label.new()
	label.text = "Squad tactics (T)"
	label.add_theme_font_size_override(&"font_size", 16)
	row.add_child(label)
	var choice := OptionButton.new()
	choice.focus_mode = Control.FOCUS_NONE
	for level in TACTICS_LEVELS:
		choice.add_item("%s (%d)" % [level.name, level.tactics])
	choice.select(tactics_level)
	choice.item_selected.connect(set_tactics_level)
	row.add_child(choice)
	var enemy_label := Label.new()
	enemy_label.text = "   Enemy AI"
	enemy_label.add_theme_font_size_override(&"font_size", 16)
	row.add_child(enemy_label)
	var enemies := OptionButton.new()
	enemies.focus_mode = Control.FOCUS_NONE
	for name: String in _enemy_names():
		enemies.add_item(name)
	enemies.select(enemy_level)
	enemies.item_selected.connect(set_enemy_level)
	row.add_child(enemies)
	# The house: standard or generated, its size, and a new one on the spot.
	var map_label := Label.new()
	map_label.text = "   House"
	map_label.add_theme_font_size_override(&"font_size", 16)
	row.add_child(map_label)
	var map := OptionButton.new()
	map.focus_mode = Control.FOCUS_NONE
	map.add_item("Standard")
	for size_name: String in HouseBlueprints.SIZE_NAMES:
		map.add_item("Generated, %s" % size_name.to_lower())
	map.select(0 if map_kind == MapKind.STANDARD else 1 + map_size)
	map.item_selected.connect(func(index: int) -> void:
		map_kind = MapKind.STANDARD if index == 0 else MapKind.GENERATED
		if index > 0:
			map_size = index - 1
		map_seed = -1
		restart())
	row.add_child(map)
	var reroll := Button.new()
	reroll.text = "New house"
	reroll.focus_mode = Control.FOCUS_NONE
	reroll.tooltip_text = "Generate a new house and start a new run in it."
	reroll.pressed.connect(new_house)
	row.add_child(reroll)
	var setup := Button.new()
	setup.text = "Setup"
	setup.focus_mode = Control.FOCUS_NONE
	setup.pressed.connect(func() -> void:
		skip_setup = false
		get_tree().paused = false
		get_tree().reload_current_scene())
	row.add_child(setup)
	return row


func _enemy_names() -> Array:
	return TACTICS_LEVELS.map(func(level: Dictionary) -> String:
		return "%s (%d)" % [level.name, level.tactics])


## A new run with the gunmen at this level of the enemy selector.
func set_enemy_level(level: int) -> void:
	enemy_level = level
	restart()


## A new run with the squad at this level of the selector.
func set_tactics_level(level: int) -> void:
	tactics_level = level
	restart()


func set_revealed(on: bool) -> void:
	_revealed = on
	Mind.show = on
	var fog: FogOfWar = _mission.fog
	if fog:
		fog.reveal = on
		fog.set_shading(not on, 0.2)


func restart() -> void:
	skip_setup = true
	get_tree().paused = false
	get_tree().reload_current_scene()


## A new generated house (of the size picked, or Medium coming from the
## standard one) and a new run in it.
func new_house() -> void:
	map_kind = MapKind.GENERATED
	map_seed = -1
	restart()


## Reloads with the setup panel up again (a new house or map choice).
func restart_setup() -> void:
	skip_setup = false
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()


func summary(success: bool, hostiles: int, hostiles_left: int, lost: int) -> String:
	return "MOUT DIAGNOSIS TEST: %s\n%d of %d hostiles dealt with, %d operators out.\nTime: %.0f seconds. Nothing here counts toward the campaign." % [
		"clear" if success else "squad out", hostiles - hostiles_left, hostiles, lost, seconds]
