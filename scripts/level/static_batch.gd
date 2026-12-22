class_name StaticBatch
extends RefCounted
## Merges a level's still geometry (walls, floors, furniture) into a few big
## meshes once the mission is set up, so the renderer draws a handful of meshes
## instead of hundreds. Every wall piece and prop is a set of flat-coloured
## boxes, and each box is its own draw call, drawn again for the sun's shadow.
## Merged by material, vertex format and whether it casts a shadow, in CELL-sized
## squares so the camera still skips what's off screen.
##
## Left alone: anything inside a Unit or a Doorway (doors swing and get kicked
## in), hidden meshes, and anything added afterwards (bullet holes, effects).
## Collision is untouched: only the MeshInstance3D nodes are replaced.
##
## Props lower than LOW_PROP (m) stop casting a shadow: from above, a chair or a
## table's shadow is barely seen and costs a full shadow draw.

## Side of a batching square (m).
const CELL := 12.0
const LOW_PROP := 0.9


## Merges what can be merged under `level`; returns how many meshes went in.
static func merge(level: Node3D) -> int:
	var groups := {}
	var low := {}
	var merged: Array[MeshInstance3D] = []
	var to_level := level.global_transform.affine_inverse()
	for node in level.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh == null or not instance.is_visible_in_tree() or _moves(instance, level):
			continue
		var shadow := instance.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not _low_prop(instance, level, low)
		var xform := to_level * instance.global_transform
		var centre := xform * instance.get_aabb().get_center()
		var cell := Vector2i(floori(centre.x / CELL), floori(centre.z / CELL))
		for surface in instance.mesh.get_surface_count():
			if instance.mesh is ArrayMesh and (instance.mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var material := _material(instance, surface)
			var key := [cell, shadow, material, _attributes(instance.mesh, surface)]
			if not groups.has(key):
				groups[key] = SurfaceTool.new()
			(groups[key] as SurfaceTool).append_from(instance.mesh, surface, xform)
		merged.append(instance)
	# One MeshInstance per square and shadow setting, a surface per material.
	var meshes := {}
	for key: Array in groups:
		var holder := [key[0], key[1]]
		if not meshes.has(holder):
			meshes[holder] = ArrayMesh.new()
		var mesh: ArrayMesh = meshes[holder]
		(groups[key] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, key[2])
	var batches := Node3D.new()
	batches.name = "StaticBatches"
	level.add_child(batches)
	for holder: Array in meshes:
		var instance := MeshInstance3D.new()
		instance.mesh = meshes[holder]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if holder[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batches.add_child(instance)
	for instance in merged:
		instance.get_parent().remove_child(instance)
		instance.queue_free()
	return merged.size()


## Inside something that moves or changes (a unit, a door), or added on purpose
## to stay apart (the "dynamic" group).
static func _moves(node: Node, level: Node) -> bool:
	while node and node != level:
		if node is Unit or node is Doorway or node is RigidBody3D or node is CharacterBody3D \
				or node is AnimatableBody3D or node.is_in_group(&"dynamic"):
			return true
		node = node.get_parent()
	return false


## Part of a prop that stands lower than LOW_PROP.
static func _low_prop(node: Node, level: Node, cache: Dictionary) -> bool:
	var prop: Prop = null
	var at := node
	while at and at != level:
		if at is Prop:
			prop = at
			break
		at = at.get_parent()
	if prop == null:
		return false
	if cache.has(prop):
		return cache[prop]
	var top := 0.0
	for part: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
		var box := prop.global_transform.affine_inverse() * part.global_transform * part.get_aabb()
		top = maxf(top, box.end.y)
	cache[prop] = top < LOW_PROP
	return cache[prop]


## What the surface is drawn with: the override, then the surface override, then the mesh's own.
static func _material(instance: MeshInstance3D, surface: int) -> Material:
	if instance.material_override:
		return instance.material_override
	var own := instance.get_surface_override_material(surface)
	return own if own else instance.mesh.surface_get_material(surface)


## Which vertex attributes the surface carries (only like with like can merge).
static func _attributes(mesh: Mesh, surface: int) -> int:
	var arrays := mesh.surface_get_arrays(surface)
	var bits := 0
	for i in arrays.size():
		if arrays[i] != null:
			bits |= 1 << i
	return bits
