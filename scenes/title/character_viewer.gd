extends ColorRect
## Cast, practice squad and current roster, shown on the same rig used in missions.

const CAST := [
	[StoryText.PLAYER_FULL_NAME, "Company founder", "plain",
		"John left the NIA for school runs and family dinners in Ashford. Six months later he was calling old contacts to find work for a team of his own."],
	[StoryText.ADVISOR, "Company advisor", "ray",
		"Ray was John's team sergeant until his knees gave out. He can still tell which recruit will quit by watching who helps put the kit away."],
	[StoryText.OFFICER, "Ashford school resource officer", "officer",
		"Kemp knows every classroom at Ashford Elementary. When the shooting starts, he stays behind his cruiser, asking dispatch how far out the deputies are."],
	[StoryText.SHERIFF, "Harlow County sheriff", "haskins",
		"After twenty-two years on patrol, Haskins picked a hard week to become sheriff. His deputies are stretched thin and he needs John to take the calls they can't."],
	["Lena Park", "Former team sergeant", "lena_f",
		"Lena took over the team from Ray. John remembers her talking a nervous rookie through his first briefing, then taking the heat from the cameras herself."],
]
const SQUAD_BIOS := [
	["Point", "First through the MOUT course. The point operator sets the pace for the teammates following through the house."],
	["Breacher", "Handles the squad’s entries during house exercises. The rest of the team waits on this operator at a closed door."],
	["Medic", "The practice squad’s medic keeps track of teammates as the group moves from room to room."],
	["Marksman", "Fills the marksman position on the practice squad. In the MOUT house this operator carries a pistol for the close-range exercise."],
]
const TITLE := "res://scenes/title/title.tscn"

@onready var _selector: OptionButton = %Selector
@onready var _camera: Camera3D = %Camera
@onready var _turntable: Node3D = %Turntable
var _model: UnitModel


func _ready() -> void:
	%Back.pressed.connect(_back)
	%Left.pressed.connect(func() -> void: _turntable.rotate_y(deg_to_rad(-20.0)))
	%Right.pressed.connect(func() -> void: _turntable.rotate_y(deg_to_rad(20.0)))
	%Zoom.toggled.connect(_frame_model)
	%Studio.gui_input.connect(_studio_input)
	_selector.item_selected.connect(_select)

	_selector.add_separator("Story characters")
	for person: Array in CAST:
		_add_profile(person[0], person[1], person[3], person[2], DialogBox.PORTRAITS[person[0]], 0, null)
	_selector.add_separator("MOUT squad")
	for slot in SQUAD_BIOS.size():
		var look := UnitModel.operator_look(slot, slot)
		_add_profile("Operator %d · %s" % [slot + 1, SQUAD_BIOS[slot][0]], "MOUT practice squad",
			SQUAD_BIOS[slot][1], look, DialogBox.OPERATOR_PORTRAITS[look], slot, PracticeRun.kit_for_slot(slot))
	if not GameState.roster.is_empty():
		_selector.add_separator("Company roster")
		for op in GameState.roster:
			var id := op.callsign.hash()
			var look := op.look if DialogBox.OPERATOR_PORTRAITS.has(op.look) else UnitModel.operator_look(id)
			var person := RecruitPool.character(op.character_id)
			var bio: String = person.get("bio", op.bio)
			var role: String = OperatorData.Position.keys()[op.position].capitalize()
			if not bio.is_empty():
				bio += "\n"
			bio += "%s · %d missions · %s" % [role, op.missions, op.status_name()]
			var title := op.full_name if not op.full_name.is_empty() else GameState.company_name
			_add_profile(op.callsign, title, bio, look, DialogBox.OPERATOR_PORTRAITS[look],
				op.skin if op.skin >= 0 else id, op.loadout)
	_selector.select(1)
	_select(1)
	_selector.grab_focus()


func _add_profile(display_name: String, role: String, bio: String, look: String, portrait: Texture2D, appearance: int, kit: Loadout) -> void:
	_selector.add_item(display_name)
	_selector.set_item_metadata(_selector.item_count - 1, {
		"role": role, "bio": bio, "look": look, "portrait": portrait, "appearance": appearance, "kit": kit,
	})


func _select(index: int) -> void:
	var profile: Dictionary = _selector.get_item_metadata(index)
	%Portrait.texture = profile.portrait
	%Role.text = profile.role
	%Bio.text = profile.bio
	if _model:
		_turntable.remove_child(_model)
		_model.queue_free()
	_model = UnitModel.new()
	_model.appearance_id = profile.appearance
	_model.build(UnitModel.Preset.OPERATOR, profile.kit, profile.look)
	_turntable.add_child(_model)
	_turntable.rotation.y = deg_to_rad(-14.0)
	_frame_model(%Zoom.button_pressed)


func _frame_model(close: bool) -> void:
	var height := 1.52 if close else 0.92
	_camera.size = 0.79 if close else 2.24
	_camera.look_at_from_position(Vector3(0, height + 0.18, -3.5), Vector3.UP * height)


func _studio_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turntable.rotate_y(-event.relative.x * 0.009)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			%Zoom.button_pressed = true
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			%Zoom.button_pressed = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _back() -> void:
	get_tree().change_scene_to_file(TITLE)
