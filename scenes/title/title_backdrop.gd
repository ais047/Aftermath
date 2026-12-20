extends Node3D
## The scene behind the title menu: a squad getting ready beside its van at
## dusk. Scenery only.

const VAN := "res://scenes/props/yard/van.tscn"
const BARRIER := "res://scenes/props/compound/concrete_barrier.tscn"
const CRATE := "res://scenes/props/yard/crate.tscn"
## Position, turn in degrees, pose, then primary and armor.
const SQUAD: Array = [
	[Vector3(1.2, 0, 1.5), 200.0, UnitModel.Pose.STAND, &"carbine", &"plate_carrier"],
	[Vector3(2.5, 0, 0.9), 165.0, UnitModel.Pose.STAND, &"shotgun", &"soft_armor"],
	[Vector3(3.5, 0, 1.9), 150.0, UnitModel.Pose.CROUCH, &"smg", &"soft_armor"],
]
const DUSK := Color(0.055, 0.07, 0.095)


func _ready() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = DUSK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.5, 0.62, 0.85)
	environment.ambient_light_energy = 0.35
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = DUSK
	environment.fog_depth_begin = 8.0
	environment.fog_depth_end = 22.0
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, 55, 0)
	sun.light_color = Color(1.0, 0.72, 0.48)
	sun.light_energy = 0.6
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.2, 0.22, 0.25)
	asphalt.roughness = 1.0
	plane.material = asphalt
	ground.mesh = plane
	add_child(ground)
	_place(VAN, Vector3(3.2, 0, -1.8), 98.0)
	_place(BARRIER, Vector3(6.2, 0, 0.2), 70.0)
	_place(CRATE, Vector3(4.7, 0, 1.0), 20.0)
	for i in SQUAD.size():
		var member: Array = SQUAD[i]
		var kit := Loadout.new()
		kit.primary = ItemCatalog.get_item(member[3])
		kit.secondary = ItemCatalog.get_item(&"pistol")
		kit.armor = ItemCatalog.get_item(member[4])
		var model := UnitModel.new()
		model.appearance_id = [0, 3, 8][i]
		model.build(UnitModel.Preset.OPERATOR, kit)
		add_child(model)
		model.position = member[0]
		model.rotation_degrees.y = member[1]
		model.pose = member[2]
	var camera := Camera3D.new()
	camera.fov = 36.0
	add_child(camera)
	camera.look_at_from_position(Vector3(0.3, 2.1, 7.6), Vector3(0.9, 1.0, 0))
	camera.make_current()


func _place(path: String, at: Vector3, turn: float) -> void:
	var prop: Node3D = load(path).instantiate()
	prop.position = at
	prop.rotation_degrees.y = turn
	add_child(prop)
