extends Control
## Base screen between missions: unit status, contracts, roster, training,
## equipment, recruiting and squad selection. Placeholder UI; layout lives in
## hub.tscn.

const MISSION_SCENE := "res://scenes/mission/mission.tscn"
const TUTORIAL_SCENE := "res://scenes/mission/school_tutorial.tscn"
const EQUIP_SLOTS := [ItemData.Slot.PRIMARY, ItemData.Slot.SECONDARY, ItemData.Slot.ARMOR, ItemData.Slot.UTILITY]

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


func _ready() -> void:
	GameState.ensure_campaign()
	for stat in OperatorData.STATS:
		var button := Button.new()
		button.text = "+ %s" % String(stat).capitalize()
		button.pressed.connect(_on_train_pressed.bind(stat))
		train_buttons.add_child(button)
	for slot: ItemData.Slot in EQUIP_SLOTS:
		var button := Button.new()
		button.text = "Change %s" % ItemData.Slot.keys()[slot].capitalize()
		button.pressed.connect(_on_cycle_pressed.bind(slot))
		equip_buttons.add_child(button)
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
	dialog.cue.connect(_on_walkthrough_cue)
	if not GameState.tutorial_done:
		_offer_prologue()
	elif not GameState.company_named:
		_founding_story()
	elif not GameState.onboarding_done:
		_onboarding()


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
## operator, sign the warrant contract and deploy.
func _onboarding() -> void:
	await dialog.play(StoryText.RAY_RECRUITING)
	var objectives := ObjectivePanel.new()
	add_child(objectives)
	# In the base it sits in the empty middle, clear of the funds and tabs.
	objectives.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	objectives.grow_horizontal = Control.GROW_DIRECTION_BOTH
	objectives.position += Vector2(0, 140)
	_point_at("recruit")
	await objectives.task("Hire your first operator",
		"Look over the candidate on the [b]Recruit[/b] tab and press [b]Hire[/b]. Not keen? Another one turns up after the next job.",
		func() -> bool: return GameState.active_roster_size() >= 2)
	_point_at("contracts")
	await objectives.task("Sign the warrant contract",
		"Select [b]Warrant Service Support[/b] and press [b]Sign[/b]. The budget is paid up front, and it's all the money the term brings in.",
		func() -> bool: return GameState.active_contract != null)
	GameState.onboarding_done = true
	_point_at("start")
	objectives.status("Roll out",
		"Optional: pick the squad and change their kit first. Then press [b]Start mission[/b]. Right-click a room to clear it.")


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
		var tag := "[SQUAD] " if op in GameState.squad else ""
		roster_list.add_item("%s%s   Lv %d   %s" % [tag, op.callsign, op.level, op.status_name()])
	var index := GameState.roster.find(_selected)
	if index >= 0:
		roster_list.select(index)
	_refresh_detail()
	_refresh_candidate()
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
	var next := Progression.next_threshold(GameState.tier)
	var floor_rep: int = info.reputation
	if next < 0:
		rep_label.text = "Reputation %d (top tier)" % GameState.reputation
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
	for button: Button in train_buttons.get_children():
		button.disabled = not has_op or not GameState.can_afford(Training.COST)
	for button: Button in equip_buttons.get_children():
		button.disabled = not has_op
	squad_button.disabled = op == null or not op.is_available()
	train_label.text = "Train ($%d each)" % Training.COST
	if op == null:
		detail_label.text = "Select an operator."
		return
	squad_button.text = "Remove from squad" if op in GameState.squad else "Add to squad"
	var lines := PackedStringArray([
		"[font_size=26][b]%s[/b][/font_size]" % op.callsign,
		"Level %d (%d / %d XP)    %s" % [op.level, op.xp, op.xp_to_next_level(), op.status_name()],
		"Missions %d    Kills %d    Salary $%d" % [op.missions, op.kills, op.salary()],
		"",
	])
	lines.append_array(_stat_lines(op))
	var loadout := op.loadout
	lines.append_array([
		"",
		"[b]Loadout[/b]  (%.1f kg)" % loadout.total_weight(),
		"Primary: %s" % _item_name(loadout.primary),
		"Secondary: %s" % _item_name(loadout.secondary),
		"Armor: %s" % _item_name(loadout.armor),
		"Utility: %s" % ", ".join(loadout.utility.map(func(u: UtilityData) -> String: return u.display_name)),
	])
	detail_label.text = "\n".join(lines)


func _refresh_candidate() -> void:
	var c := GameState.candidate
	var lines := PackedStringArray([
		"[font_size=22][b]%s[/b][/font_size]" % c.callsign,
		"Rating %d    Salary $%d per mission" % [c.rating(), c.salary()],
		"",
	])
	lines.append_array(_stat_lines(c))
	candidate_label.text = "\n".join(lines)
	hire_button.text = "Hire ($%d)    Roster %d / %d" % [GameState.candidate_cost(), GameState.active_roster_size(), GameState.roster_cap()]
	hire_button.disabled = not GameState.can_hire()
	if GameState.needs_emergency_hire() and not GameState.can_afford(GameState.candidate_cost()):
		hire_button.text = "Emergency hire on credit ($%d)" % GameState.candidate_cost()


func _stat_lines(op: OperatorData) -> PackedStringArray:
	var lines := PackedStringArray()
	for stat in OperatorData.STATS:
		lines.append("%s: %d" % [String(stat).capitalize(), op.get_stat(stat)])
	return lines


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


func _on_train_pressed(stat: StringName) -> void:
	GameState.train(_selected, stat)


func _on_cycle_pressed(slot: ItemData.Slot) -> void:
	GameState.cycle_equipment(_selected, slot)


func _on_squad_pressed() -> void:
	GameState.toggle_squad(_selected)


func _on_hire_pressed() -> void:
	if GameState.hire_candidate():
		_selected = GameState.roster.back()
		_refresh()


func _on_start_pressed() -> void:
	get_tree().change_scene_to_file(MISSION_SCENE)
