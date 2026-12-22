class_name SquadBar
extends VBoxContainer
## The squad along the bottom left, a card each: their number (the 1-0 key),
## callsign, what they're doing, the weapon in hand with its rounds, what's wrong
## with them, what kit they have left (flashbangs, charges...) and the rounds in
## their other gun, and a health bar. The stripe is their fire team's colour. Click a
## card to select them (Shift adds), double-click to bring the camera to them;
## hover for their stats. Works while paused.

signal look_at_requested(unit: Unit)

const WIDTH := 290.0
const GOOD := Color(0.45, 0.85, 0.45)
const WORN := Color(0.95, 0.75, 0.3)
const BAD := Color(0.95, 0.35, 0.3)
const GONE := Color(0.5, 0.5, 0.5)
const QUIET_TEXT := Color(0.68, 0.72, 0.76)
## Short names for utility on the card.
const KIT_NAMES := {
	UtilityData.Kind.FLASHBANG: "Flash", UtilityData.Kind.FRAG: "Frag", UtilityData.Kind.BREACHING_CHARGE: "Charge",
	UtilityData.Kind.LOCKPICK: "Pick", UtilityData.Kind.HALIGAN: "Haligan", UtilityData.Kind.RADIO: "Radio",
	UtilityData.Kind.MEDKIT: "Medkit",
}

var command: SquadCommand

var _cards: Array[Dictionary] = []
## What each card looks like now: it's only touched when this changes (theme
## overrides are slow to set).
var _shown: Array[Array] = []
var _normal := _style(Color(0.05, 0.06, 0.07, 0.78), Color.TRANSPARENT)
var _selected := _style(Color(0.1, 0.24, 0.15, 0.92), Color(0.4, 1.0, 0.5, 0.9))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	position += Vector2(12, -12)
	add_theme_constant_override(&"separation", 5)


func setup(p_command: SquadCommand) -> void:
	command = p_command
	for i in command.operators.size():
		_add_card(i)
		_shown.append([])
	get_tree().process_frame.connect(_refresh)


func _add_card(index: int) -> void:
	var unit := command.operators[index]
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(WIDTH, 0)
	card.tooltip_text = StatSheet.plain(unit.data)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.gui_input.connect(_on_card_input.bind(unit))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 9)
	card.add_child(row)
	var stripe := ColorRect.new()
	stripe.custom_minimum_size.x = 5
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(stripe)
	var number := _label(22, Color.WHITE)
	number.text = str((index + 1) % 10)
	row.add_child(number)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override(&"separation", 1)
	row.add_child(lines)
	var top := _pair(lines)
	var bottom := _pair(lines)
	var kit := _pair(lines)
	var health := ProgressBar.new()
	health.show_percentage = false
	health.custom_minimum_size.y = 5
	health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health.add_theme_stylebox_override(&"background", _flat(Color(1, 1, 1, 0.12)))
	var fill := _flat(GOOD)
	health.add_theme_stylebox_override(&"fill", fill)
	lines.add_child(health)
	top[0].text = unit.data.callsign
	add_child(card)
	_cards.append({card = card, stripe = stripe, number = number, name = top[0], doing = top[1], trouble = bottom[0],
		gun = bottom[1], kit = kit[0], spare = kit[1], health = health, fill = fill})


## One on the left, one on the right.
func _pair(lines: VBoxContainer) -> Array[Label]:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(row)
	var left := _label(17 if lines.get_child_count() == 1 else 14, Color.WHITE)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.clip_text = true
	var right := _label(14, QUIET_TEXT)
	row.add_child(left)
	row.add_child(right)
	return [left, right]


func _label(size_: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", size_)
	label.add_theme_color_override(&"font_color", color)
	return label


func _on_card_input(event: InputEvent, unit: Unit) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT or unit.is_dead:
		return
	accept_event()
	command.select_teams([unit] as Array[Unit], click.shift_pressed)
	if click.double_click:
		look_at_requested.emit(unit)


func _refresh() -> void:
	if command == null:
		return
	for i in _cards.size():
		var unit := command.operators[i]
		var doing := ("Out" if unit.training else "Killed") if unit.is_dead else unit.activity()
		var gun := unit.weapon.weapon
		var ammo := "" if unit.is_dead or gun == null else "Reloading" if unit.weapon.is_reloading() \
				else "OUT OF AMMO" if unit.weapon.is_dry() \
				else "%s  %d +%d" % [gun.display_name, unit.weapon.ammo, unit.weapon.spare_rounds(unit.weapon.slot)]
		var trouble := PackedStringArray()
		if not unit.is_dead:
			if unit.wounds.count() > 0:
				trouble.append("Hit: " + unit.wounds.summary())
			if unit.status.summary():
				trouble.append(unit.status.summary().capitalize())
		var left := 0.0 if unit.is_dead else snappedf(unit.health / unit.max_health, 0.01)
		var low := gun != null and unit.weapon.ammo < gun.magazine_size * 0.25
		var kit := "" if unit.is_dead else _kit(unit)
		var spare := "" if unit.is_dead else _other_gun(unit)
		var look := [doing, ammo, " · ".join(trouble), left, unit in command.selected, unit.is_dead,
			unit.fire_team.color if unit.fire_team else Color(0.4, 0.43, 0.46), low, kit, spare]
		if look == _shown[i]:
			continue
		_shown[i] = look
		var card := _cards[i]
		card.doing.text = doing
		card.gun.text = ammo
		card.kit.text = kit if kit else ("" if unit.is_dead else "No kit")
		card.kit.add_theme_color_override(&"font_color", QUIET_TEXT)
		card.spare.text = spare
		card.trouble.text = look[2] if look[2] else (unit.fire_team.name if unit.fire_team else "On their own")
		card.trouble.add_theme_color_override(&"font_color", BAD if look[2] else QUIET_TEXT)
		card.gun.add_theme_color_override(&"font_color", WORN if low else QUIET_TEXT)
		card.health.value = left * 100.0
		card.fill.bg_color = GOOD if left > 0.6 else WORN if left > 0.3 else BAD
		card.stripe.color = GONE if unit.is_dead else look[6]
		card.name.add_theme_color_override(&"font_color", GONE if unit.is_dead else Color.WHITE)
		card.number.add_theme_color_override(&"font_color", GONE if unit.is_dead else Color.WHITE)
		card.card.add_theme_stylebox_override(&"panel", _selected if look[4] else _normal)


## What utility they have left: "Flash ×2 · Charge · Pick".
static func _kit(unit: Unit) -> String:
	var counts := {}
	for item in unit.loadout.utility:
		if item:
			counts[item.kind] = counts.get(item.kind, 0) + 1
	var parts := PackedStringArray()
	for kind: UtilityData.Kind in KIT_NAMES:
		if counts.has(kind):
			parts.append(KIT_NAMES[kind] + (" ×%d" % counts[kind] if counts[kind] > 1 else ""))
	return " · ".join(parts)


## The gun not in hand and its rounds, if they carry two.
static func _other_gun(unit: Unit) -> String:
	var handler := unit.weapon
	var other := WeaponHandler.Slot.SECONDARY if handler.slot == WeaponHandler.Slot.PRIMARY else WeaponHandler.Slot.PRIMARY
	var gun := handler.secondary if other == WeaponHandler.Slot.SECONDARY else handler.primary
	if gun == null:
		return ""
	return "%s  %d +%d" % [gun.display_name, handler.rounds(other), handler.spare_rounds(other)]


static func _style(color: Color, border: Color) -> StyleBoxFlat:
	var style := Hud.box(color, 6.0)
	style.content_margin_left = 7.0
	style.content_margin_right = 10.0
	style.set_border_width_all(2)
	style.border_color = border
	return style


static func _flat(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(2)
	return style
