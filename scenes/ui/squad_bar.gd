class_name SquadBar
extends VBoxContainer
## The squad along the bottom left: each operator's number (the 1–0 key),
## callsign, fire team, what they're doing, the weapon in hand with its
## rounds, and their health. Click a row to select that
## operator; hover for their stats. Highlighted while selected. Works while paused.

var command: SquadCommand

var _rows: Array[Button] = []
## What each row looks like now: [text, colour, selected]. Theme overrides are
## slow to set, so a row is only touched when one of these changes.
var _shown: Array[Array] = []
var _normal := _style(Color(0.05, 0.06, 0.07, 0.7))
var _selected := _style(Color(0.1, 0.3, 0.15, 0.85))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	position += Vector2(12, -12)
	add_theme_constant_override(&"separation", 4)


func setup(p_command: SquadCommand) -> void:
	command = p_command
	for i in command.operators.size():
		var row := Button.new()
		row.focus_mode = Control.FOCUS_NONE
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.custom_minimum_size = Vector2(330, 0)
		row.add_theme_font_size_override(&"font_size", 17)
		row.pressed.connect(func() -> void:
			var unit := command.operators[i]
			if not unit.is_dead:
				command.select([unit] as Array[Unit], Input.is_key_pressed(KEY_SHIFT)))
		row.tooltip_text = StatSheet.plain(command.operators[i].data)
		add_child(row)
		_rows.append(row)
		_shown.append([])
	get_tree().process_frame.connect(_refresh)


func _refresh() -> void:
	if command == null:
		return
	for i in _rows.size():
		var unit := command.operators[i]
		var row := _rows[i]
		var team := unit.fire_team.name if unit.fire_team else "—"
		var activity := ("OUT" if unit.training else "KIA") if unit.is_dead else unit.activity()
		var bars := int(ceil(unit.health / unit.max_health * 5.0)) if not unit.is_dead else 0
		var gun := unit.weapon.weapon
		var ammo := "" if unit.is_dead or gun == null else "  ·  %s %d/%d" % [gun.display_name, unit.weapon.ammo, gun.magazine_size]
		var hurt := "" if unit.is_dead or unit.wounds.count() == 0 else "  hit: " + unit.wounds.summary()
		var passing := unit.status.summary()
		if passing:
			hurt += "  " + passing
		var text := "%d   %s  ·  %s  ·  %s%s    %s%s" % [(i + 1) % 10, unit.data.callsign, team, activity, ammo,
			"▮".repeat(bars) + "▯".repeat(5 - bars), hurt]
		var color := unit.fire_team.color if unit.fire_team else Color(0.8, 0.85, 0.9)
		if unit.is_dead:
			color = Color(0.5, 0.5, 0.5)
		var look := [text, color, unit in command.selected]
		if look == _shown[i]:
			continue
		var restyle: bool = _shown[i].is_empty() or _shown[i][1] != color or _shown[i][2] != look[2]
		_shown[i] = look
		row.text = text
		if not restyle:
			continue
		row.add_theme_color_override(&"font_color", color)
		row.add_theme_color_override(&"font_hover_color", color.lightened(0.3))
		var style := _selected if look[2] else _normal
		row.add_theme_stylebox_override(&"normal", style)
		row.add_theme_stylebox_override(&"hover", style)
		row.add_theme_stylebox_override(&"pressed", style)


static func _style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	return style
