extends SceneTree
## Armor on the figures (UnitModel._put_on_armor, tools/models/gear.py): every
## look the game dresses has a vest made for it for every body armor item, and
## a helmet for a man's and a woman's head. The gear's skin binds to the
## figure's own bones by name, at the same rest poses as the body's, so it
## bends and turns exactly as the body does. Hair a helmet covers is hidden,
## and only under one.
##
##   godot4 --headless -s tools/gear_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var model_script: GDScript = load("res://scenes/units/unit_model.gd")
	var looks: Array[String] = ["plain", "officer"]
	looks.append_array(model_script.OPERATOR_LOOKS)
	looks.append_array(model_script.HOSTILE_LOOKS)
	for look: String in model_script.WOMEN:
		looks.append(look + "_f")
	var armors: Array[ArmorData] = []
	var helmets: Array[ArmorData] = []
	for item: ItemData in ItemCatalog.ITEMS:
		if item is ArmorData:
			(helmets if item.slot == ItemData.Slot.HELMET else armors).append(item)
	var missing: Array[String] = []
	for look in looks:
		for armor in armors:
			if not ResourceLoader.exists("res://assets/models/characters/gear/%s_%s.glb" % [look, armor.id]):
				missing.append("%s_%s" % [look, armor.id])
	for helmet in helmets:
		for tail in ["", "_f"]:
			if not ResourceLoader.exists("res://assets/models/characters/gear/%s%s.glb" % [helmet.id, tail]):
				missing.append(helmet.id + tail)
	print("%d looks, %d body armors, %d helmets; missing: %s" % [looks.size(), armors.size(), helmets.size(), missing])
	_expect(missing.is_empty(), "every look has every armor, and helmets for both")

	for look in looks:
		for armor in armors:
			var kit := Loadout.new()
			kit.armor = armor
			kit.helmet = helmets[0] if not helmets.is_empty() else null
			var figure: Node3D = model_script.new()
			root.add_child(figure)
			figure.build(0, kit, look)
			# The newest: the one build() made in _ready is only queued to go.
			var skeleton: Skeleton3D = figure.find_children("*", "Skeleton3D", true, false).back()
			var meshes := skeleton.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
			var body: MeshInstance3D = meshes[0]
			var binds := {}
			for i in body.skin.get_bind_count():
				binds[body.skin.get_bind_name(i)] = body.skin.get_bind_pose(i)
			var bad: Array[String] = []
			for mesh: MeshInstance3D in meshes.slice(1):
				for i in mesh.skin.get_bind_count():
					var bone := mesh.skin.get_bind_name(i)
					if skeleton.find_bone(bone) < 0 or not binds.has(bone) or not (binds[bone] as Transform3D).is_equal_approx(mesh.skin.get_bind_pose(i)):
						bad.append(bone)
			var hidden: bool = (body.material_override as ShaderMaterial).get_shader_parameter(&"hide_marked")
			_expect(meshes.size() == 3 and bad.is_empty() and hidden, "%s in %s and a helmet: on the same bones%s" % [look, armor.id, "" if bad.is_empty() else " (not: %s)" % bad])
			figure.free()
	# No helmet, no hidden hair.
	var bare: Node3D = model_script.new()
	root.add_child(bare)
	bare.build(0, Loadout.new(), "op_a")
	var skin_mesh: MeshInstance3D = bare.find_children("*", "Skeleton3D", true, false).back().find_children("*", "MeshInstance3D", false, false)[0]
	_expect(not (skin_mesh.material_override as ShaderMaterial).get_shader_parameter(&"hide_marked"), "without a helmet the hair all shows")
	bare.free()
	print("GEAR TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok   " if ok else "WRONG", what])
	if not ok:
		_failed = true
