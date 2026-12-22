class_name BakedModel
## Loads the generated GLBs (tools/models) as meshes by part name, with the
## shader that recolours skin and car paint.

const SHADER := preload("res://scripts/fx/tinted.gdshader")

static var _parts := {}
static var _skins := {}


## Part name -> Mesh for a model under assets/models, e.g. "characters/plain".
static func parts(path: String) -> Dictionary:
	if not _parts.has(path):
		var found := {}
		var scene: Node = (load("res://assets/models/%s.glb" % path) as PackedScene).instantiate()
		for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			found[String(node.name)] = node.mesh
			_skins[node.mesh] = node.skin
		scene.free()
		_parts[path] = found
	return _parts[path]


## A material for `path` whose marked texels turn from `base` into `color`.
static func material(path: String, color: Color, base: Color, roughness := 0.85) -> ShaderMaterial:
	var mesh: Mesh = parts(path).values()[0]
	var result := ShaderMaterial.new()
	result.shader = SHADER
	if path.begins_with("characters/"):
		result.set_shader_parameter(&"detail_bias", -0.35)
		result.set_shader_parameter(&"tinted_corners", true)
	result.set_shader_parameter(&"albedo", (mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture)
	result.set_shader_parameter(&"color", color)
	result.set_shader_parameter(&"base", base)
	result.set_shader_parameter(&"roughness", roughness)
	return result


## Adds a skinned `mesh` on a skeleton of its own with a bone per name in
## `bones`. Whoever owns the skeleton moves the bones, in its space.
static func add_skinned(parent: Node3D, mesh: Mesh, material_: Material, bones: Array) -> Skeleton3D:
	var skeleton := Skeleton3D.new()
	for bone: String in bones:
		skeleton.add_bone(bone)
	parent.add_child(skeleton)
	var instance := add(skeleton, mesh, material_)
	instance.skin = _skins[mesh]
	instance.skeleton = NodePath("..")
	return skeleton


## Adds a skinned `mesh` made on the same bones (by name) to a skeleton that
## add_skinned made: it moves with the body, like clothes.
static func add_on(skeleton: Skeleton3D, mesh: Mesh, material_: Material) -> MeshInstance3D:
	var instance := add(skeleton, mesh, material_)
	instance.skin = _skins[mesh]
	instance.skeleton = NodePath("..")
	return instance


static func add(parent: Node3D, mesh: Mesh, material_: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material_
	parent.add_child(instance)
	return instance
