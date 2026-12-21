extends ColorRect
## Cast, practice squad and current roster, shown on the same rig used in missions.

const CAST := [
	[StoryText.PLAYER_FULL_NAME, "Company founder", "plain",
		"Six months after leaving the NIA, John was back in Ashford raising his family. Now he brings in contracts and commands the company from the other end of the radio."],
	[StoryText.ADVISOR, "Company advisor", "ray",
		"Ray was John’s team sergeant. His knees have taken him out of the field, but he still knows who to hire, what to pack and when a team needs another week of training."],
	[StoryText.OFFICER, "Ashford school resource officer", "officer",
		"Kemp is the officer on duty at Ashford Elementary. When shots break out, he calls for county backup from behind his cruiser."],
	[StoryText.SHERIFF, "County sheriff", "haskins",
		"A career cop, Haskins inherits a department shaken by the Ashford response. He brings in outside help while he works to put the county back on its feet."],
	["Lena Park", "Planned recruit", "lena_f",
		"Lena took over as team sergeant after Ray stepped aside. John remembers her steady hands and dry wit. She has a knack for staying composed with a camera in her face, too."],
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
			var look := UnitModel.operator_look(id)
			var bio := "%s serves as a %s. Missions completed: %d. Current status: %s." % [
				op.callsign, OperatorData.Position.keys()[op.position].to_lower(), op.missions, op.status_name()]
			_add_profile(op.callsign, GameState.company_name, bio, look, DialogBox.OPERATOR_PORTRAITS[look], id, op.loadout)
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
