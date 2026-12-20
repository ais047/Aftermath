extends Node3D
## Browse with the mission camera. Layouts follow the prop rows to the south.
var pieces: Array[Prop] = []
var buildings: Array[BuildingBuilder] = []


func _ready() -> void:
	var row := 0
	var column := 0
	var last := ""
	for scene: PackedScene in PropCatalog.ITEMS:
		var category := scene.resource_path.get_base_dir().get_file()
		if category != last or column == 10:
			if column:
				row += 1
			column = 0
			last = category
			_label(category.to_upper(), Vector3(-6, 0, row * 8))
		var prop: Prop = scene.instantiate()
		prop.position = Vector3(column * 7, 0, row * 8)
		add_child(prop)
		pieces.append(prop)
		_label(scene.resource_path.get_file().get_basename().capitalize(), prop.position + Vector3(0,0,2.85))
		column += 1
	var start := (row + 1) * 8 + 18
	for file in DirAccess.get_files_at("res://resources/buildings"):
		if not file.ends_with(".tres"):
			continue
		var i := buildings.size()
		var building := BuildingBuilder.new()
		building.plan = load("res://resources/buildings/" + file)
		building.position = Vector3(10 + i%3 * 44, 0, start + floori(i/3.0) * 38)
		add_child(building)
		buildings.append(building)
		_label(file.get_basename().capitalize(), building.position + Vector3(0,0,16))
	var ground := MeshInstance3D.new()
	var slab := BoxMesh.new()
	var depth := start + ceilf(buildings.size()/3.0)*38 + 20
	slab.size = Vector3(150,.2,depth)
	slab.material = preload("res://assets/materials/steel.tres")
	ground.mesh = slab
	ground.position = Vector3(58,-.1,depth/2-10)
	add_child(ground)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = slab.size
	body.add_child(shape)
	ground.add_child(body)


func _label(title: String, point: Vector3) -> void:
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.011
	label.position = point + Vector3.UP * 0.3
	add_child(label)
