extends SceneTree
## Validate the catalog, collision, visibility and navigation in the same gallery.
var failed := false
var map: RID


func _initialize() -> void:
	_run.call_deferred()


func _require(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		failed = true


func _files(folder: String) -> Array[String]:
	var paths: Array[String] = []
	for directory in DirAccess.get_directories_at(folder):
		paths.append_array(_files(folder.path_join(directory)))
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".tscn"):
			paths.append(folder.path_join(file))
	return paths


func _run() -> void:
	var scene = load("res://tools/props/gallery.tscn")
	if scene == null or not scene.can_instantiate():
		push_error("Gallery or catalog could not load")
		quit(1)
		return
	var gallery = scene.instantiate()
	if gallery.get_script() == null or not gallery.get_script().can_instantiate():
		push_error("Catalog failed to compile")
		gallery.free()
		quit(1)
		return
	root.add_child(gallery)
	await physics_frame
	await physics_frame
	var files := _files("res://scenes/props")
	for prop in gallery.pieces:
		_require(files.has(prop.scene_file_path), "Invalid or duplicate " + prop.scene_file_path)
		files.erase(prop.scene_file_path)
		_check(prop)
	_require(files.is_empty(), "Unlisted: " + str(files))
	_require(gallery.buildings.size() >= 16, "Missing plans")
	for building in gallery.buildings:
		if building.plan == null:
			push_error("Unreadable building plan")
			quit(1)
			return
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.cell_size = 0.1
	nav.cell_height = 0.1
	nav.agent_radius = 0.4
	nav.agent_height = 1.8
	nav.agent_max_climb = 0.3
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav, source, gallery)
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nav
	root.add_child(region)
	map = root.world_3d.navigation_map
	NavigationServer3D.map_force_update(map)
	var deadline := Time.get_ticks_msec() + 10000
	while (NavigationServer3D.map_get_iteration_id(map) == 0 or NavigationServer3D.map_get_closest_point(map, Vector3(3,0,3)).distance_to(Vector3(3,0,3)) > 0.3) and Time.get_ticks_msec() < deadline:
		await physics_frame
	for prop in gallery.pieces:
		if prop.has_node("HideSpot"):
			_path(prop.global_position + Vector3(3,0,3), prop.get_node("HideSpot").global_position, prop.name)
	for building in gallery.buildings:
		var entrances := 0
		var rooms := building.get_node("Rooms") as Node
		for door in building.get_node("Doorways").get_children():
			door.resolve_rooms(rooms.get_children())
			_require(door.width >= 1.2, "Narrow doorway in " + building.plan.resource_path)
			if (door.room_positive == null) != (door.room_negative == null):
				entrances += 1
			_path(building.global_position + Vector3(18,0,17),door.global_position,building.plan.resource_path)
		_require(entrances >= 2, "Missing entrance in " + building.plan.resource_path)
		_require(rooms.get_child_count() == building.plan.rooms.size(), building.name)
		for room in rooms.get_children():
			_path(building.global_position + Vector3(18,0,17), room.floor_point(map), building.plan.resource_path + "/" + room.name)
	print("Checked ", gallery.pieces.size(), " props and ", gallery.buildings.size(), " layouts")
	quit(1 if failed else 0)


func _path(start: Vector3, goal: Vector3, label: String) -> void:
	var path := NavigationServer3D.map_get_path(map, start, goal, true)
	_require(not path.is_empty() and path[-1].distance_to(goal) < 0.25 and goal.y < 0.25, "Unreachable " + label)


func _check(prop: Prop) -> void:
	var label := prop.scene_file_path
	_require(not prop.room_kinds.is_empty() and prop.footprint.x > 0 and prop.footprint.y > 0, "Metadata " + label)
	_require(prop.collision_layer == 1 and prop.collision_mask == 0, "Layer " + label)
	var high := 0.0
	var count := 0
	for part in prop.get_children():
		if part is CollisionShape3D:
			count += 1
			var size: Vector3 = part.shape.size
			var edge: Vector3 = part.position.abs() + size/2
			_require(edge.x <= prop.footprint.x/2+.051 and edge.z <= prop.footprint.y/2+.051, "Bounds " + label)
			high = maxf(high, edge.y)
	_require(count <= 3, "Shape count " + label)
	if prop.name == &"window":
		_require(high == 3 and count == 2, "Window " + label)
		for height in [0.95, 1.3, 1.5, 2.25]:
			var centre := prop.global_position + Vector3.UP * float(height)
			var query := PhysicsRayQueryParameters3D.create(centre + Vector3.FORWARD, centre + Vector3.BACK, 1)
			var blocked := not root.world_3d.direct_space_state.intersect_ray(query).is_empty()
			_require(blocked == (height < 1 or height > 2.2), "Window clearance at " + str(height))
		return
	var valid := [high == 0 or high >= .399 and high <= .901, high >= 1.099 and high <= 1.251, high >= 1.699]
	_require(valid[prop.cover], "Height " + label)
	if prop.cover != Prop.Cover.NONE:
		var eye := prop.global_position + Vector3(0,1.5,-5-prop.footprint.y/2)
		var target := prop.global_position + Vector3(0,.95 if prop.cover == Prop.Cover.LOW else 1.5,.5+prop.footprint.y/2)
		var ray := PhysicsRayQueryParameters3D.create(eye,target,1)
		_require(root.world_3d.direct_space_state.intersect_ray(ray).get("collider") == prop, "Exposed " + label)
