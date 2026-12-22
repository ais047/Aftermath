extends Control
## Base screen between missions: unit status, contracts, roster, training,
## equipment, recruiting and squad selection. Placeholder UI; layout lives in
## hub.tscn.

const TITLE_SCENE := "res://scenes/title/title.tscn"
const TUTORIAL_SCENE := "res://scenes/mission/school_tutorial.tscn"
const EQUIP_SLOTS := [ItemData.Slot.PRIMARY, ItemData.Slot.SECONDARY, ItemData.Slot.ARMOR, ItemData.Slot.HELMET, ItemData.Slot.UTILITY]

var _selected: OperatorData
var _selected_contract: ContractData
## The pulsing frame Ray's walkthrough puts around what he's talking about.
var _highlight: Panel
var _highlight_tween: Tween

@onready var unit_label: Label = %UnitLabel
@onready var location_label: Label = %LocationLabel
@onready var rep_label: Label = %RepLabel
@onready var rep_bar: ProgressBar = %RepBar
@onready var funds_label: Label = %FundsLabel
@onready var active_contract_label: RichTextLabel = %ActiveContractLabel
@onready var contract_list: ItemList = %ContractList
@onready var contract_detail: RichTextLabel = %ContractDetail
@onready var sign_button: Button = %SignButton
@onready var roster_list: ItemList = %RosterList
@onready var detail_label: RichTextLabel = %DetailLabel
@onready var train_label: Label = %TrainLabel
@onready var train_buttons: HFlowContainer = %TrainButtons
@onready var equip_buttons: HFlowContainer = %EquipButtons
@onready var squad_button: Button = %SquadButton
@onready var candidate_label: RichTextLabel = %CandidateLabel
@onready var hire_button: Button = %HireButton
@onready var status_label: Label = %StatusLabel
@onready var start_button: Button = %StartButton
@onready var name_overlay: Control = %NameOverlay
@onready var name_edit: LineEdit = %NameEdit
@onready var name_confirm: Button = %NameConfirm
@onready var dialog: DialogBox = %DialogBox
@onready var tabs: TabContainer = $Margin/Layout/Body/Tabs

var _drill_buttons := {}  # drill id -> Button
var _ground_label: RichTextLabel
var _upgrade_button: Button
var _rehearse_button: Button


func _ready() -> void:
	GameState.ensure_campaign()
	for drill in Training.drill_ids():
		var button := Button.new()
		button.pressed.connect(_on_train_pressed.bind(drill))
		train_buttons.add_child(button)
		_drill_buttons[drill] = button
	_build_ground_tab()
	_build_menu_button()
	# Stat names have tooltips; the dotted underline under each is just noise.
	detail_label.hint_underlined = false
	candidate_label.hint_underlined = false
	for slot: ItemData.Slot in EQUIP_SLOTS:
		var button := Button.new()
		button.text = "Change %s" % ItemData.Slot.keys()[slot].capitalize()
		button.pressed.connect(_on_cycle_pressed.bind(slot))
		equip_buttons.add_child(button)
	for slot: ItemData.Slot in [ItemData.Slot.PRIMARY, ItemData.Slot.SECONDARY]:
		var can := Button.new()
		can.text = "Suppressor: %s" % ItemData.Slot.keys()[slot].capitalize()
		can.tooltip_text = "Fit or take off a suppressor on this gun. Quieter shots; a little slower to swing."
		can.pressed.connect(func() -> void: GameState.toggle_suppressor(_selected, slot))
		can.set_meta(&"suppressor_slot", slot)
		equip_buttons.add_child(can)
	var mags := Button.new()
	mags.text = "Magazines"
	mags.tooltip_text = "Spare magazines for the long gun (or the pistol, without one): one more each click, back to one after %d. Every one is more to carry and slows him; run out in a fight and there are no more reloads." % Loadout.MAX_MAGS
	mags.pressed.connect(func() -> void: GameState.cycle_mags(_selected))
	equip_buttons.add_child(mags)
	var position := Button.new()
	position.text = "Change Position"
	position.tooltip_text = "Point man, breacher, medic, marksman or rifleman. Whoever has the job does it in the mission, and gets better at it by doing it."
	position.pressed.connect(func() -> void: GameState.cycle_position(_selected))
	equip_buttons.add_child(position)
	for step in [-1, 1]:
		var move := Button.new()
		move.text = "Move up in squad" if step < 0 else "Move down in squad"
		move.tooltip_text = "Where he goes in the squad: the team walks and stacks in this order (first is first through the door), and it's his number in the mission (1, 2, 3...)."
		move.pressed.connect(func() -> void: GameState.move_in_squad(_selected, step))
		move.set_meta(&"squad_step", step)
		equip_buttons.add_child(move)
	roster_list.item_selected.connect(_on_roster_selected)
	contract_list.item_selected.connect(_on_contract_selected)
	sign_button.pressed.connect(_on_sign_pressed)
	squad_button.pressed.connect(_on_squad_pressed)
	hire_button.pressed.connect(_on_hire_pressed)
	start_button.pressed.connect(_on_start_pressed)
	Events.roster_changed.connect(_refresh)
	Events.funds_changed.connect(_refresh.unbind(1))
	Events.reputation_changed.connect(_refresh.unbind(2))
	Events.contract_changed.connect(_refresh)
	Events.company_renamed.connect(_refresh.unbind(1))
	name_confirm.pressed.connect(_on_name_confirmed)
	name_edit.text_submitted.connect(_on_name_confirmed.unbind(1))
	if not GameState.roster.is_empty():
		_selected = GameState.roster[0]
	_refresh()
	SaveGame.autosave()
	dialog.cue.connect(_on_walkthrough_cue)
	if not GameState.tutorial_done:
		_offer_prologue()
	elif not GameState.company_named:
		_founding_story()
	elif not GameState.onboarding_done:
		_onboarding()
	else:
		_play_chapters()


## Story mode: plays the opening scene of every chapter the company has
## reached since the last visit, in order.
func _play_chapters() -> void:
	var reached := Chapters.reached(GameState)
	while GameState.chapter < reached:
		GameState.chapter += 1
		var lines := Chapters.intro(GameState.chapter)
		_refresh_unit()
		if not lines.is_empty():
			await dialog.play(lines)


## A new campaign: play the school prologue, or skip straight to founding
## the company (a short recap tells what happened there).
func _offer_prologue() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.85)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.add_theme_constant_override(&"separation", 16)
	overlay.add_child(box)
	var title := Label.new()
	title.text = "New campaign"
	title.add_theme_font_size_override(&"font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var play := Button.new()
	play.text = "Play the prologue: Ashford Elementary (tutorial)"
	var skip := Button.new()
	skip.text = "Skip to founding the company"
	for button in [play, skip]:
		button.add_theme_font_size_override(&"font_size", 22)
		button.custom_minimum_size = Vector2(560, 56)
		box.add_child(button)
	add_child(overlay)
	box.position -= box.get_combined_minimum_size() * 0.5
	play.grab_focus.call_deferred()
	play.pressed.connect(func() -> void:
		get_tree().change_scene_to_file(TUTORIAL_SCENE))
	skip.pressed.connect(func() -> void:
		overlay.queue_free()
		GameState.tutorial_done = true
		_founding_story(true))


## After the school: Ray's pitch, naming the company, then the base rundown,
## split between you (contracts) and Ray (people, training, gear).
func _founding_story(recap := false) -> void:
	if recap:
		await dialog.play(StoryText.PROLOGUE_RECAP)
	await dialog.play(StoryText.RAY_INTRO)
	name_edit.text = GameState.DEFAULT_COMPANY_NAME
	name_overlay.show()
	name_edit.grab_focus.call_deferred()
	await Events.company_renamed
	await dialog.play(StoryText.RAY_BASE)
	await _onboarding()


## The first visit: Ray shows you round the base, then you hire your first
## operator, sign the bounty contract and deploy.
func _onboarding() -> void:
	GameState.chapter = 1
	_refresh_unit()
	await dialog.play(StoryText.CHAPTER_1 + StoryText.RAY_RECRUITING)
	var objectives := ObjectivePanel.new()
	add_child(objectives)
	# In the base it sits in the empty middle, clear of the funds and tabs.
	objectives.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	objectives.grow_horizontal = Control.GROW_DIRECTION_BOTH
	objectives.position += Vector2(0, 140)
	_point_at("recruit")
	await objectives.task("Recruit your first operator",
		"On the [b]Recruit[/b] tab press [b]Recruit[/b]: whoever answers joins the company. Rarer people are better, and cost more to keep.",
		func() -> bool: return GameState.active_roster_size() >= 1)
	_point_at("contracts")
	await objectives.task("Sign the bounty contract",
		"Select [b]Fugitive Recovery[/b] and press [b]Sign[/b]. The budget is paid up front, and it's all the money the term brings in.",
		func() -> bool: return GameState.active_contract != null)
	GameState.onboarding_done = true
	_point_at("start")
	objectives.status("Roll out",
		"Optional: pick the squad and change their kit first. Then press [b]Start mission[/b]. Right-click rooms to search them. Find the fugitive and bring him in alive.")


func _on_walkthrough_cue(cue: String) -> void:
	_point_at(cue)


## Switches to the right tab and puts a pulsing frame round a part of the base.
func _point_at(what: String) -> void:
	var target: Control
	match what:
		"roster":
			target = roster_list
		"recruit":
			tabs.current_tab = 1
			target = tabs
		"contracts":
			tabs.current_tab = 0
			target = tabs
		"train":
			target = train_buttons
		"ground":
			tabs.current_tab = tabs.get_tab_count() - 1
			target = tabs
		"equip":
			target = equip_buttons
		"squad":
			target = squad_button
		"start":
			target = start_button
	if _highlight == null:
		_highlight = Panel.new()
		_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.draw_center = false
		style.border_color = Color(1.0, 0.8, 0.35)
		style.set_border_width_all(3)
		style.set_corner_radius_all(6)
		_highlight.add_theme_stylebox_override(&"panel", style)
		add_child(_highlight)
		_highlight_tween = create_tween().set_loops()
		_highlight_tween.tween_property(_highlight, ^"modulate:a", 0.35, 0.5)
		_highlight_tween.tween_property(_highlight, ^"modulate:a", 1.0, 0.5)
	_highlight.visible = target != null
	if target:
		await get_tree().process_frame
		_highlight.global_position = target.global_position - Vector2(6, 6)
		_highlight.size = target.size + Vector2(12, 12)


func _refresh() -> void:
	_refresh_unit()
	_refresh_contracts()
	funds_label.text = "Funds: $%d    Payroll: $%d per mission%s" % [
		GameState.funds, GameState.payroll(), "    IN DEBT" if GameState.funds < 0 else ""]
	roster_list.clear()
	for op in GameState.roster:
		var tag := "[SQUAD %d] " % (GameState.squad.find(op) + 1) if op in GameState.squad else ""
		var state := op.status_name() if op.status != OperatorData.Status.INJURED \
			else "Injured (%d mission%s)" % [op.recovery_missions, "" if op.recovery_missions == 1 else "s"]
		roster_list.add_item("%s%s   %s   Lv %d   %s" % [tag, op.callsign, op.rarity_name(), op.level, state])
		roster_list.set_item_custom_fg_color(roster_list.item_count - 1, Color(0.5, 0.5, 0.5) if op.status == OperatorData.Status.KIA \
			else RecruitPool.RARITY_COLORS[clampi(op.rarity, 0, 4)])
	var index := GameState.roster.find(_selected)
	if index >= 0:
		roster_list.select(index)
	_refresh_detail()
	_refresh_candidate()
	_refresh_ground()
	var deploying := GameState.mission_squad()
	start_button.disabled = not GameState.can_deploy()
	if GameState.active_contract == null:
		start_button.text = "Sign a contract to deploy"
	else:
		start_button.text = "Deploy: %s (%d operators)" % [GameState.current_mission_name(), deploying.size()]
	status_label.text = GameState.last_result_summary


func _refresh_unit() -> void:
	var info := GameState.tier_info()
	unit_label.text = GameState.company_name
	location_label.text = "%s  ·  Based in %s" % [info.name, info.location]
	if GameState.chapter > 0:
		location_label.text += "  ·  " + Chapters.title(GameState.chapter)
	var next := Progression.next_threshold(GameState.tier)
	var floor_rep: int = info.reputation
	if next < 0:
		rep_label.text = "Reputation %d (top standing for now)" % GameState.reputation
		rep_bar.value = 100.0
	else:
		var next_name: String = Progression.tier_info(GameState.tier + 1).name
		rep_label.text = "Reputation %d / %d for %s" % [GameState.reputation, next, next_name]
		rep_bar.value = 100.0 * clampf(float(GameState.reputation - floor_rep) / (next - floor_rep), 0.0, 1.0)


func _refresh_contracts() -> void:
	var active := GameState.active_contract
	if active:
		var performance := GameState.contract_performance()
		var performance_text := "no missions yet" if performance < 0 \
			else "%d%% (%s)" % [performance, Progression.performance_label(performance)]
		active_contract_label.text = "[b]Active: %s[/b]  (%s)\nNext mission: %s    %d of %d left in term\nPerformance: %s    Renewal needs %d%%" % [
			active.display_name, active.agency, GameState.current_mission_name(),
			GameState.contract_missions_left(), active.mission_count,
			performance_text, active.renewal_threshold,
		]
	else:
		var text := "[b]No active contract.[/b] Contracts are the company's only income: sign one to get its budget and missions."
		if GameState.last_contract:
			text += "\nLast contract: %s, performance %d%%." % [GameState.last_contract.display_name, GameState.last_contract_performance]
		active_contract_label.text = text
	contract_list.clear()
	for contract in ContractCatalog.all():
		var locked := contract.required_tier > GameState.tier
		var unproven := contract.required_completed > GameState.contracts_completed
		var text := contract.display_name
		if locked:
			text = "[Locked: %s]  %s" % [Progression.tier_info(contract.required_tier).name, text]
		elif unproven:
			text = "[After your first contract]  %s" % text
			locked = true
		elif GameState.is_refused(contract):
			text = "[Won't renew]  %s" % text
		elif GameState.is_renewal(contract):
			text = "[Renewal offered]  %s" % text
		elif contract == GameState.active_contract:
			text = "[Active]  %s" % text
		contract_list.add_item(text)
		contract_list.set_item_disabled(contract_list.item_count - 1, locked)
	if _selected_contract == null:
		_selected_contract = ContractCatalog.all()[0]
	contract_list.select(ContractCatalog.all().find(_selected_contract))
	_refresh_contract_detail()


func _refresh_contract_detail() -> void:
	var c := _selected_contract
	contract_detail.text = "\n".join(PackedStringArray([
		"[b]%s[/b]" % c.display_name,
		c.agency,
		"",
		c.description,
		"",
		"Budget: $%d (paid on signing)" % c.budget,
		"Term: %d missions" % c.mission_count,
		"Threat: %s" % c.threat_label(),
		"Tempo: %s. %s" % [Posture.display_name(c.posture), Posture.settings(c.posture).summary],
		"Reputation: +%d per success, up to +%d at end of term" % [c.reputation_reward, c.completion_bonus],
		"Renewal: needs %d%% average performance over the term" % c.renewal_threshold,
		"Requires: %s" % Progression.tier_info(c.required_tier).name,
	]))
	sign_button.disabled = not GameState.can_sign(c)
	if GameState.active_contract:
		sign_button.text = "Serve out the active contract first"
	elif c.required_tier > GameState.tier:
		sign_button.text = "Locked"
	elif GameState.is_refused(c):
		sign_button.text = "Agency won't renew: complete another contract first"
	elif GameState.is_renewal(c):
		sign_button.text = "Renew contract (+$%d)" % c.budget
	else:
		sign_button.text = "Sign contract (+$%d)" % c.budget


func _refresh_detail() -> void:
	var op := _selected
	var has_op := op != null and op.status != OperatorData.Status.KIA
	for id: StringName in _drill_buttons:
		_refresh_drill(_drill_buttons[id], id, op if has_op else null)
	for button: Button in equip_buttons.get_children():
		button.disabled = not has_op
		if button.has_meta(&"suppressor_slot"):
			button.disabled = not has_op or &"suppressor" not in GameState.armory or op.loadout.get_slot(button.get_meta(&"suppressor_slot")) == null
	squad_button.disabled = op == null or not op.is_available()
	train_label.text = "Train"
	if op == null:
		detail_label.text = "No operators yet. Hire your first on the [b]Recruit[/b] tab." if GameState.roster.is_empty() else "Select an operator."
		return
	squad_button.text = "Remove from squad" if op in GameState.squad else "Add to squad"
	var place := GameState.squad.find(op)
	for button in equip_buttons.get_children():
		if button.has_meta(&"squad_step"):
			var step: int = button.get_meta(&"squad_step")
			button.disabled = place < 0 or place + step < 0 or place + step >= GameState.squad.size()
	var lines := PackedStringArray([
		"[font_size=26][b]%s[/b][/font_size]%s" % [op.callsign, "   %s" % op.full_name if op.full_name else ""],
	])
	lines.append_array(_who(op))
	lines.append(_cohesion_line(op))
	lines.append_array([
		"Level %d (%d / %d XP)    %s" % [op.level, op.xp, op.xp_to_next_level(),
			"Injured, out %d more mission%s" % [op.recovery_missions, "" if op.recovery_missions == 1 else "s"] if op.status == OperatorData.Status.INJURED else op.status_name()],
		"Missions %d    Kills %d    Salary $%d" % [op.missions, op.kills, op.salary()],
		"Position: [b]%s[/b]    %s" % [OperatorData.POSITION_NAMES[op.position], StatSheet.positions(op)],
		"",
	])
	lines.append(StatSheet.bbcode(op))
	lines.append("")
	lines.append_array(StatSheet.summary(op))
	var loadout := op.loadout
	lines.append_array([
		"",
		"[b]Loadout[/b]  (%.1f kg)" % loadout.total_weight(),
		"Primary: %s%s%s" % [_item_name(loadout.primary), " + suppressor" if loadout.is_suppressed(ItemData.Slot.PRIMARY) else "",
			", %d spare mags" % loadout.primary_mags if loadout.primary else ""],
		"Secondary: %s%s%s" % [_item_name(loadout.secondary), " + suppressor" if loadout.is_suppressed(ItemData.Slot.SECONDARY) else "",
			", %d spare mags" % loadout.secondary_mags if loadout.secondary else ""],
		"Armor: %s" % _item_name(loadout.armor),
		"Helmet: %s" % _item_name(loadout.helmet),
		"Utility: %s" % ", ".join(loadout.utility.map(func(u: UtilityData) -> String: return u.display_name)),
	])
	detail_label.text = "\n".join(lines)


## How well he knows the current squad (missions together), and whether he's
## fit and expert enough for a drilled team's pace (OperatorData.drill).
func _cohesion_line(op: OperatorData) -> String:
	var mates := 0
	var total := 0.0
	for other in GameState.squad:
		if other != op:
			mates += 1
			total += op.familiarity(other)
	var line := "Cohesion with the squad: %d%%" % roundi(100.0 * total / mates) if mates > 0 else "Cohesion: no squad yet"
	if op.drill() > 0.0:
		line += "    [color=#8fd18f]Drilled: up to %d%% faster with a team he knows[/color]" % roundi(100.0 * Unit.COHESION_PACE * op.drill())
	return line


## Rarity and background lines for an operator from the cast.
func _who(op: OperatorData) -> PackedStringArray:
	if op.character_id == &"":
		return PackedStringArray()
	# Older saves keep a copy of the bio from the day the operator signed on.
	var person := RecruitPool.character(op.character_id)
	var color := RecruitPool.RARITY_COLORS[clampi(op.rarity, 0, 4)].to_html(false)
	return PackedStringArray([
		"[color=#%s][b]%s[/b][/color]    %s" % [color, op.rarity_name().to_upper(), person.get("background", op.background)],
		"[i]%s[/i]" % person.get("bio", op.bio),
	])


## The Recruit tab: the odds at this standing, then whoever the last draw
## brought in.
func _refresh_candidate() -> void:
	var lines := PackedStringArray(["[font_size=22][b]Recruiting[/b][/font_size]"])
	var odds := RecruitPool.odds(GameState.tier)
	var total := 0.0
	for w in odds:
		total += w
	var parts := PackedStringArray()
	for i in odds.size():
		parts.append("[color=#%s]%s %.1f%%[/color]" % [RecruitPool.RARITY_COLORS[i].to_html(false), RecruitPool.RARITY_NAMES[i], odds[i] * 100.0 / total])
	lines.append("Odds at your standing:  " + "   ".join(parts))
	lines.append("Never the same person twice: %d of %d people still out there." % [GameState.recruits_left(), RecruitPool.CHARACTERS.size()])
	var c := GameState.last_recruit
	if c:
		lines.append_array(["", "[font_size=22][b]Joined: %s[/b][/font_size]   %s" % [c.callsign, c.full_name]])
		lines.append_array(_who(c))
		lines.append("Rating %d    Salary $%d per mission    %s" % [c.rating(), c.salary(), OperatorData.POSITION_NAMES[c.position]])
		lines.append("")
		lines.append(StatSheet.bbcode(c))
		lines.append("")
		lines.append_array(StatSheet.summary(c))
	candidate_label.text = "\n".join(lines)
	hire_button.text = "Recruit ($%d)    Roster %d / %d" % [GameState.recruit_cost(), GameState.active_roster_size(), GameState.roster_cap()]
	hire_button.disabled = not GameState.can_hire()
	if GameState.recruits_left() == 0:
		hire_button.text = "Nobody left to recruit"
	elif GameState.needs_emergency_hire() and not GameState.can_afford(GameState.recruit_cost()):
		hire_button.text = "Emergency recruit on credit ($%d)" % GameState.recruit_cost()


func _item_name(item: ItemData) -> String:
	return item.display_name if item else "-"


func _on_roster_selected(index: int) -> void:
	_selected = GameState.roster[index]
	_refresh_detail()


func _on_name_confirmed() -> void:
	GameState.set_company_name(name_edit.text)
	name_overlay.hide()


func _on_contract_selected(index: int) -> void:
	_selected_contract = ContractCatalog.all()[index]
	_refresh_contract_detail()


func _on_sign_pressed() -> void:
	GameState.sign_contract(_selected_contract)


## A drill's button: price on it, and what it would do for this operator
## in the tooltip.
func _refresh_drill(button: Button, id: StringName, op: OperatorData) -> void:
	var drill := Training.drill(id, GameState.mout_level)
	button.text = "%s  $%d" % [drill.name, drill.cost]
	var tip: String = drill.summary
	var gains := Training.gains(op, id, GameState.mout_level) if op else {}
	for stat: StringName in gains:
		tip += "\n+%d %s" % [gains[stat], String(stat).capitalize()]
	if op and gains.is_empty():
		tip += "\nNothing left to learn here."
	button.tooltip_text = tip
	button.disabled = gains.is_empty() or not GameState.can_afford(drill.cost)


# --- Training ground -------------------------------------------------------------

## The tab for what the company builds: the MOUT house and, later, mockups
## of the next raid.
func _build_ground_tab() -> void:
	var box := VBoxContainer.new()
	box.name = "Training ground"
	box.add_theme_constant_override(&"separation", 10)
	_ground_label = RichTextLabel.new()
	_ground_label.bbcode_enabled = true
	_ground_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ground_label.add_theme_font_size_override(&"normal_font_size", 18)
	_ground_label.add_theme_font_size_override(&"bold_font_size", 18)
	box.add_child(_ground_label)
	_upgrade_button = Button.new()
	_upgrade_button.pressed.connect(GameState.upgrade_mout)
	box.add_child(_upgrade_button)
	_rehearse_button = Button.new()
	_rehearse_button.pressed.connect(_on_rehearse_pressed)
	box.add_child(_rehearse_button)
	tabs.add_child(box)


func _refresh_ground() -> void:
	var house := Training.MOUT_LEVELS[GameState.mout_level]
	var lines := PackedStringArray(["[b]MOUT house: %s[/b]" % house.name, house.summary, ""])
	var next := GameState.next_mout()
	_upgrade_button.visible = not next.is_empty()
	if not next.is_empty():
		lines.append_array(["[b]Next: %s[/b]" % next.name, next.summary, ""])
		_upgrade_button.text = "Build: %s  $%d" % [next.name, next.upgrade_cost]
		if GameState.tier < int(next.required_tier):
			_upgrade_button.text += "  (needs %s)" % Progression.tier_info(next.required_tier).name
		_upgrade_button.disabled = not GameState.can_upgrade_mout()
	lines.append_array(["[b]Rehearsal house[/b]",
		"A 1:1 mockup of the next raid, with role players and marking rounds. Run it as often as you like before the real one: nobody gets hurt and nothing counts, but everyone who runs it goes in faster and sharper. It comes down after the mission."])
	if GameState.rehearsal_built:
		var names := PackedStringArray(GameState.rehearsed.map(func(op: OperatorData) -> String: return op.callsign))
		lines.append("Rehearsed: %s" % (", ".join(names) if not names.is_empty() else "nobody yet"))
		_rehearse_button.text = "Run the rehearsal: %s" % GameState.current_mission_name()
		_rehearse_button.disabled = not GameState.can_deploy()
	else:
		_rehearse_button.disabled = not GameState.can_build_rehearsal()
		if not next.is_empty():
			_rehearse_button.text = "Rehearsal house  (needs the full MOUT house)"
		elif GameState.active_contract == null:
			_rehearse_button.text = "Rehearsal house  (sign a contract first)"
		else:
			_rehearse_button.text = "Build a mockup: %s  $%d" % [
				GameState.current_mission_name(), Training.rehearsal_cost(GameState.active_contract)]
	_ground_label.text = "\n".join(lines)


func _on_rehearse_pressed() -> void:
	if not GameState.rehearsal_built:
		GameState.build_rehearsal()
		return
	GameState.rehearsing = true
	get_tree().change_scene_to_file(GameState.current_map())


func _on_train_pressed(drill: StringName) -> void:
	GameState.train(_selected, drill)


func _on_cycle_pressed(slot: ItemData.Slot) -> void:
	GameState.cycle_equipment(_selected, slot)


func _on_squad_pressed() -> void:
	GameState.toggle_squad(_selected)


func _on_hire_pressed() -> void:
	if GameState.recruit():
		_selected = GameState.roster.back()
		_refresh()


## Back to the title page, which also saves and loads.
func _build_menu_button() -> void:
	var button := Button.new()
	button.text = "Main menu"
	button.custom_minimum_size = Vector2(150, 48)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var header := $Margin/Layout/Header as HBoxContainer
	header.add_theme_constant_override(&"separation", 24)
	header.add_child(button)
	button.pressed.connect(func() -> void:
		SaveGame.autosave()
		get_tree().change_scene_to_file(TITLE_SCENE))


func _on_start_pressed() -> void:
	SaveGame.autosave()
	get_tree().change_scene_to_file(GameState.current_map())
