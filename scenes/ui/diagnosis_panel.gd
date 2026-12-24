class_name DiagnosisPanel
extends PanelContainer
## The MOUT diagnosis test's readout of what's normally hidden: for every
## operator what he's doing and why (action, plan and the reasoning that led to
## it), his nerve, wounds, lethargy and status effects, reaction time and
## cohesion pace, the stats that steer him, who he can see, who he's holding fire
## on while he waits to see what they do (rules of engagement), and what he's
## covering. The teams on top: who is paired with whom right now (pairs are
## remade on the fly: AiCommander._link_up). One line per gunman for the other
## side, and a tag over every head. In the world (DiagnosisOverlay): unchecked
## floor, every danger the squad is weighing and who has it, and what each man
## is covering; per operator here, what he's assessing (AngleWatch.assess).
## I shows and hides it all.

## Refreshed this often (s).
const EVERY := 0.25
## Tag height over a unit's feet (m).
const TAG_HEIGHT := 2.25
## Dangers listed per operator on his "assessing" line.
const ASSESSED := 4

var _mission: Node
var _text: RichTextLabel
var _clock := 0.0
var _tags := {}  # Unit -> Label3D
var _overlay: DiagnosisOverlay


func setup(mission: Node) -> void:
	_mission = mission
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override(&"panel", Hud.box(Color(0.02, 0.02, 0.02, 0.78), 4))
	position = Vector2(16, 116)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 620)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(scroll)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.custom_minimum_size = Vector2(540, 0)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for font: StringName in [&"normal_font_size", &"bold_font_size"]:
		_text.add_theme_font_size_override(font, 12)
	scroll.add_child(_text)
	_overlay = DiagnosisOverlay.new()
	mission.add_child(_overlay)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_I:
		get_viewport().set_input_as_handled()
		visible = not visible
		if is_instance_valid(_overlay):
			_overlay.visible = visible
		for tag: Label3D in _tags.values():
			if is_instance_valid(tag):
				tag.visible = visible


func _process(delta: float) -> void:
	_clock += delta
	if not visible or _clock < EVERY:
		return
	_clock = 0.0
	var out := PackedStringArray()
	out.append(teams_lines(_mission.coordinator))
	for unit: Unit in _mission.operators:
		out.append(operator_lines(unit))
		_tag(unit)
	out.append("[b]GUNMEN[/b]")
	for unit: Unit in _mission.hostiles:
		out.append(hostile_line(unit))
		_tag(unit)
	_text.text = "\n".join(out)
	if is_instance_valid(_overlay):
		_overlay.refresh(_mission)


## Who is with whom: each team, in file order, in its colour, and anyone on
## his own.
static func teams_lines(coordinator: SquadCoordinator) -> String:
	if coordinator == null:
		return ""
	var lines := PackedStringArray(["[b]TEAMS[/b]"])
	for team in coordinator.teams:
		var alive := team.alive_members()
		if alive.is_empty():
			continue
		var names := PackedStringArray()
		for member in alive:
			names.append("%d %s" % [member.squad_number, member.data.callsign])
		var kind: String = ["alone", "alone", "pair", "three"][mini(alive.size(), 3)] if alive.size() < 4 else "%d men" % alive.size()
		lines.append("   [color=#%s]%s[/color] (%s): %s%s" % [team.color.to_html(false), team.name, kind, ", ".join(names),
			"  · moving" if team.moving else ""])
	for unit in coordinator.alive_members():
		if unit.fire_team == null:
			lines.append("   no team: %d %s%s" % [unit.squad_number, unit.data.callsign, "  (can't walk)" if unit.wounds.hips > 0 else ""])
	return "\n".join(lines)


## The team he's in and who with, for his line: "Alpha with 3 Hawk".
static func _with(unit: Unit) -> String:
	var team := unit.fire_team
	if team == null:
		return "  [color=#aaa]no team[/color]"
	var others := PackedStringArray()
	for member in team.alive_members():
		if member != unit:
			others.append("%d %s" % [member.squad_number, member.data.callsign])
	return "  [color=#%s]%s[/color] %s" % [team.color.to_html(false), team.name,
		("with " + ", ".join(others)) if not others.is_empty() else "alone"]


## Three or four lines on one operator.
static func operator_lines(unit: Unit) -> String:
	if not is_instance_valid(unit):
		return ""
	var name := "[b]%d %s[/b]" % [unit.squad_number, unit.data.callsign]
	if unit.is_dead:
		return name + "  [color=#a55]dead: %s[/color]" % unit.cause_of_death
	var lines := PackedStringArray()
	var task: String = unit.cqb_task.get("kind", "")
	lines.append("%s%s  %s%s" % [name, _with(unit), unit.activity(), ("  [task %s]" % task) if task else ""])
	lines.append("   plan: %s  (%s)" % [Mind.NAMES.get(unit.brain.mind.plan, "?") if unit.brain.mind else "-", unit.brain.mind.reason if unit.brain.mind else ""])
	lines.append("   " + _body(unit))
	lines.append("   react %.2f s  cohesion x%.2f  tac %d comp %d aim %d refl %d grap %d" % [unit.data.reaction_time() * unit.status.slowness(),
		unit.cohesion_pace(), unit.data.tactics, unit.data.composure, unit.data.aim, unit.data.reflexes, unit.data.grappling])
	lines.append("   " + _eyes(unit))
	var assessing := _assessing(unit)
	if assessing:
		lines.append("   " + assessing)
	return "\n".join(lines)


## The worst dangers he's weighing (AngleWatch.assess), the one he's covering
## marked, and who has the others.
static func _assessing(unit: Unit) -> String:
	var clearance := ClearanceMap.of(unit)
	if clearance == null:
		return ""
	var seen := clearance.angles.assess(unit)
	if seen.is_empty():
		return "[color=#888]assessing: nothing in view[/color]"
	var parts := PackedStringArray()
	for danger in seen.slice(0, ASSESSED):
		var colour: Color = DiagnosisOverlay.COLOURS.get(danger.kind, Color.WHITE)
		var text := "%s %.1f @%.0fm" % [danger.kind, danger.danger, Flat.distance(unit.global_position, danger.point)]
		if danger.picked:
			text = "[b]> %s[/b]" % text
		elif danger.covered_by:
			text += " (%s has it)" % (danger.covered_by as Unit).data.callsign
		parts.append("[color=#%s]%s[/color]" % [colour.to_html(false), text])
	var more := seen.size() - ASSESSED
	return "assessing: " + ", ".join(parts) + ("  +%d more" % more if more > 0 else "")


## Nerve, health, lethargy, wounds, status effects.
static func _body(unit: Unit) -> String:
	var parts := PackedStringArray()
	var stage: int = unit.nerve.stage
	var colour: String = ["#9c9", "#dd8", "#e95", "#e55"][clampi(stage, 0, 3)]
	parts.append("nerve [color=%s]%s %.0f[/color]" % [colour, Nerve.LABELS[stage], unit.nerve.stress])
	if unit.is_under_fire():
		parts.append("[color=#e95]under fire %.1f[/color]" % unit.incoming_fire())
	parts.append("hp %.0f" % unit.health)
	if unit.lethargy() > 0.0:
		parts.append("lethargic %.0f%%" % (unit.lethargy() * 100.0))
	var hurt := unit.wounds.summary()
	if hurt:
		parts.append("wounds: " + hurt)
	var status := unit.status.summary()
	if status:
		parts.append("[color=#e95]" + status + "[/color]")
	return "  ".join(parts)


## Contacts, the target, who he's holding fire on, what he's covering.
static func _eyes(unit: Unit) -> String:
	var seen := 0
	var known := 0
	var holding := PackedStringArray()
	for contact: Perception.Contact in unit.perception.contacts.values():
		if not is_instance_valid(contact.unit) or not contact.unit.is_threat():
			continue
		known += 1
		if contact.visible:
			seen += 1
			if unit.time - contact.first_seen >= unit.perception.reaction_to(contact) and not unit.perception._may_engage(contact):
				holding.append(contact.unit.data.callsign)
	var parts := PackedStringArray(["sees %d, knows %d" % [seen, known]])
	# Read, not asked: best_target() would change what he's locked on to.
	var target := unit.perception._target if is_instance_valid(unit.perception._target) and unit.perception._target.is_threat() else null
	if target:
		parts.append("[color=#e95]target %s %.1f m[/color]" % [target.data.callsign, unit.global_position.distance_to(target.global_position)])
	if not holding.is_empty():
		parts.append("[color=#dd8]holding fire, waiting on intent: %s[/color]" % ", ".join(holding))
	var angle := unit.perception.angle_point
	if angle != Vector3.INF:
		parts.append("covering %.1f m, %.0f° off his gun" % [Flat.distance(unit.global_position, angle),
			rad_to_deg(Flat.of(unit.facing()).angle_to(Flat.of(angle - unit.global_position)))])
	if unit.perception.duty_point != Vector3.INF:
		parts.append("door duty")
	return "  ".join(parts)


## One line on a gunman.
static func hostile_line(unit: Unit) -> String:
	if not is_instance_valid(unit):
		return ""
	if unit.is_dead:
		return "%s  [color=#a55]dead: %s[/color]" % [unit.data.callsign, unit.cause_of_death]
	var custody: String = ["free", "gave up", "fleeing", "fighting", "cuffed", "escaped"][clampi(unit.custody, 0, 5)]
	var still := unit.get_real_velocity().length() < Perception.SET_SPEED
	return "%s  %s  [%s]  plan %s (%s)  %s  %s  tac %d comp %d aim %d%s" % [unit.data.callsign, unit.activity(), custody,
		Mind.NAMES.get(unit.brain.mind.plan, "?") if unit.brain.mind else "-", unit.brain.mind.reason if unit.brain.mind else "",
		_body(unit), ("knows it's a raid, on edge (stress floor %.0f)" % unit.nerve.dread) if unit.raided else "wondering what that was" if unit.is_wondering() else "unaware", unit.data.tactics, unit.data.composure, unit.data.aim,
		"  still (set)" if still else ""]


## The short tag over his head: nerve and plan.
func _tag(unit: Unit) -> void:
	if not is_instance_valid(unit):
		return
	var tag: Label3D = _tags.get(unit)
	if tag == null or not is_instance_valid(tag):
		tag = Label3D.new()
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.fixed_size = true
		tag.pixel_size = 0.0012
		tag.font_size = 22
		tag.outline_size = 6
		tag.position = Vector3.UP * TAG_HEIGHT
		unit.add_child(tag)
		_tags[unit] = tag
	if unit.is_dead:
		tag.text = ""
		return
	tag.modulate = Color(0.7, 0.9, 1.0) if unit.team == Unit.Team.OPERATORS else Color(1.0, 0.75, 0.7)
	var team := (unit.fire_team.name + " · ") if unit.fire_team else ""
	tag.text = team + "%s %.0f · %s" % [Nerve.LABELS[unit.nerve.stage], unit.nerve.stress, Mind.NAMES.get(unit.brain.mind.plan, "?") if unit.brain.mind else unit.activity()]
