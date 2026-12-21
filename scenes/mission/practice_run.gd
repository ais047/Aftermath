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
## Some gunmen with no gun showing (UNARMED_SHARE), half of those with a handgun
## hidden on them. Off by default, so runs (and tests) stay comparable.
static var unarmed_gunmen := false
const UNARMED_SHARE := 0.3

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
		op.loadout = kit_for_slot(result.size() % KITS.size())
		# One of each job, done it a fair bit.
		op.position = POSITIONS[result.size() % POSITIONS.size()]
		op.position_xp = {op.position: SQUAD_POSITION_XP}
		# Half the squad suppressed, to hear and see the difference.
		if result.size() % 2 == 1:
			op.loadout.toggle_attachment(op.loadout.primary.slot if op.loadout.primary else ItemData.Slot.SECONDARY, &"suppressor")
		if op.position == OperatorData.Position.MEDIC:
			op.loadout.utility.append(ItemCatalog.get_item(&"medkit") as UtilityData)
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


## Gunman i's kit with matched_gear: the squad's kit for that slot, guns and
## armor only.
func matched_kit(index: int) -> Loadout:
	var kit := kit_for_slot(index % KITS.size())
	kit.utility.clear()
	return kit


## How many hostiles this run: the setup's number, or random in `range`.
func hostiles_wanted(range_: Vector2i) -> int:
	return hostile_count if hostile_count > 0 else rng.randi_range(range_.x, range_.y)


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
	var operators := _choice(lines, "Operators", range(1, MAX_OPERATORS + 1).map(func(n: int) -> String: return str(n)), squad_size - 1)
	operators.item_selected.connect(func(index: int) -> void: squad_size = index + 1)
	var hostiles := _choice(lines, "Hostiles", ["Random (1-7)"] + range(1, MAX_HOSTILES + 1).map(func(n: int) -> String: return str(n)), hostile_count)
	hostiles.item_selected.connect(func(index: int) -> void: hostile_count = index)
	var tactics := _choice(lines, "Squad tactics", TACTICS_LEVELS.map(func(level: Dictionary) -> String: return "%s (%d)" % [level.name, level.tactics]), tactics_level)
	tactics.item_selected.connect(func(index: int) -> void: tactics_level = index)
	var enemies := _choice(lines, "Enemy AI", _enemy_names(), enemy_level)
	enemies.item_selected.connect(func(index: int) -> void: enemy_level = index)
	var gear := _choice(lines, "Enemy gear", ["Their own (rolled)", "Same as the squad"], int(matched_gear))
	gear.item_selected.connect(func(index: int) -> void: matched_gear = index == 1)
	var bare := _choice(lines, "No gun showing", ["None", "Some (a few with one hidden)"], int(unarmed_gunmen))
	bare.item_selected.connect(func(index: int) -> void: unarmed_gunmen = index == 1)
	# Who's going in: stats and kit, as they'll be on the run.
	var profiles := RichTextLabel.new()
	profiles.bbcode_enabled = true
	profiles.fit_content = true
	profiles.custom_minimum_size = Vector2(980, 0)
	profiles.add_theme_font_size_override(&"normal_font_size", 15)
	profiles.add_theme_font_size_override(&"bold_font_size", 15)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1000, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(profiles)
	lines.add_child(scroll)
	var refresh := func(_index := 0) -> void: profiles.text = squad_profiles()
	for choice: OptionButton in [operators, tactics]:
		choice.item_selected.connect(refresh)
	refresh.call()
	var go := Button.new()
	go.text = "Start  (Enter)"
	go.add_theme_font_size_override(&"font_size", 20)
	go.pressed.connect(func() -> void:
		center.queue_free()
		start())
	lines.add_child(go)
	go.grab_focus.call_deferred()
	return center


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


func summary(success: bool, hostiles: int, hostiles_left: int, lost: int) -> String:
	return "MOUT DIAGNOSIS TEST: %s\n%d of %d hostiles dealt with, %d operators out.\nTime: %.0f seconds. Nothing here counts toward the campaign." % [
		"clear" if success else "squad out", hostiles - hostiles_left, hostiles, lost, seconds]
