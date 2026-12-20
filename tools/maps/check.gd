extends SceneTree
## Check each destination against the actual mission bake, including partial paths.
## godot4 --headless -s tools/maps/check.gd -- --autoplay

const APPROACHES := {
	"BehindSofa": "Porch", "BehindIsland": "Kitchen",
	"ByWardrobe": "Main", "BesideTub": "Bath",
	"Sofa": "FrontDoor", "Bar": "GalleyDoor", "Laundry": "LaundryDoor", "Dresser": "BedroomDoor",
	"Closet101": "Entry101", "Closet102": "Entry102", "Closet103": "Entry103",
	"Closet104": "Entry104", "Bath102": "BathDoor102", "Bath103": "BathDoor103",
}

var failed := false


func _initialize() -> void:
	_check_maps.call_deferred()


func _check_maps() -> void:
	for name in ["house", "trailer", "motel"]:
		var mission = load("res://scenes/mission/maps/%s.tscn" % name).instantiate()
		root.add_child(mission)
		await mission.started
		var map: RID = mission.get_world_3d().navigation_map
		var start: Vector3 = mission.get_node("OperatorSpawns/Spawn1").global_position
		var destinations := 0
		for group in ["Level/Rooms", "Level/Doorways", "HostileSpawns", "Route", "OperatorSpawns"]:
			for node in mission.get_node(group).get_children():
				var point: Vector3 = node.floor_point(map) if group == "Level/Rooms" else node.global_position
				var path := NavigationServer3D.map_get_path(map, start, point, true)
				if path.is_empty() or path[-1].distance_to(point) > 0.3 or point.y > 0.25:
					push_error("%s %s/%s unreachable at %s" % [name, group, node.name, point])
					failed = true
				if node.get_meta(&"hide", false):
					_check_cover(mission, node)
				destinations += 1
		print(name, " destinations checked: ", destinations)
		mission.queue_free()
		await process_frame
	quit(1 if failed else 0)


## Cast from just inside the normal search entrance, past the door leaf.
func _check_cover(mission: Node3D, marker: Marker3D) -> void:
	var door: Node3D = mission.get_node("Level/Doorways/" + APPROACHES[marker.name])
	var normal := door.global_basis.z
	var side := signf(normal.dot(marker.global_position - door.global_position))
	var eye := door.global_position + normal * side * 0.25 + Vector3.UP * 1.5
	var target := marker.global_position + Vector3.UP * 0.95
	var query := PhysicsRayQueryParameters3D.create(eye, target, 1)
	if mission.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		push_error("%s visible from %s" % [marker.name, door.name])
		failed = true
