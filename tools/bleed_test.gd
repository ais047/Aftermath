extends SceneTree
## Vital hits (Wounds.strike, bleed): armor that stops the round means no
## bleeding; one that gets through bleeds, and it kills if nobody packs it. A
## helmet saves a man from a pistol round to the head, and from a rifle round
## only when it glances off (Wounds.HELMET_GLANCE).
## Anyone can slow the bleeding (field aid, on himself too); only the medic
## stops it, for suspects in custody as well.
##   godot4 --headless --fixed-fps 60 -s tools/bleed_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var WOUNDS = load("res://scripts/ai/wounds.gd")
	seed(9)
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	var mission = load("res://scenes/mission/maps/house.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	var target = mission.operators[0]
	var medic = mission.operators[1]
	for op in mission.operators.slice(2):
		op.set_dormant(true)
	for coordinator_team in mission.coordinator.teams.duplicate():
		mission.coordinator.ungroup(coordinator_team.members.duplicate())
	var shooter = mission.hostiles[0]
	for other in mission.hostiles.slice(1):
		other.set_dormant(true)
	shooter.process_mode = Node.PROCESS_MODE_DISABLED
	medic.process_mode = Node.PROCESS_MODE_DISABLED
	target.process_mode = Node.PROCESS_MODE_DISABLED
	var pistol = load("res://resources/items/pistol.tres")
	var carbine = load("res://resources/items/carbine.tres")
	# Full coverage, so every hit lands on the armor.
	var soft = load("res://resources/items/soft_armor.tres").duplicate()
	soft.coverage = 1.0
	var plates = load("res://resources/items/plate_carrier.tres").duplicate()
	plates.coverage = 1.0
	var helmet = load("res://resources/items/ballistic_helmet.tres").duplicate()
	helmet.coverage = 1.0
	var bled := {}
	for case in [["pistol, bare", pistol, null], ["pistol, soft armor", pistol, soft], ["rifle, soft armor", carbine, soft], ["rifle, plates", carbine, plates], ["rifle, bare", carbine, null]]:
		shooter.weapon.weapon = case[1]
		target.loadout.armor = case[2]
		var total := 0.0
		for i in 50:
			target.wounds = WOUNDS.new()
			target.health = 100000.0
			target.take_hit(case[1].damage, 1, shooter)
			total += target.wounds.bleed
		bled[case[0]] = total / 50.0
		print("chest, %s: bleeding %.2f health/s on average" % [case[0], bled[case[0]]])
	_expect(bled["pistol, soft armor"] == 0.0 and bled["rifle, plates"] == 0.0, "armor that stops the round: no bleeding")
	_expect(bled["pistol, bare"] > 0.0 and bled["rifle, soft armor"] > 0.0, "a round that gets through bleeds")
	_expect(bled["rifle, bare"] > bled["pistol, bare"], "worse the harder it hit")
	# The head: each on a different man (the dead stay dead).
	var heads := [["pistol, helmet", pistol, helmet, target], ["pistol, no helmet", pistol, null, mission.operators[3]]]
	var lived := {}
	for case in heads:
		var who = case[3]
		who.set_dormant(false)
		who.process_mode = Node.PROCESS_MODE_DISABLED
		shooter.weapon.weapon = case[1]
		who.loadout.helmet = case[2]
		who.wounds = WOUNDS.new()
		who.health = who.max_health
		who.take_hit(case[1].damage, 0, shooter)
		lived[case[0]] = not who.is_dead
		print("head, %s: %s" % [case[0], "alive, reeling %s" % who.wounds.is_reeling() if not who.is_dead else "dead"])
	_expect(lived["pistol, helmet"], "a helmet stops a pistol round to the head")
	var capped = load("res://scripts/data/loadout.gd").new()
	capped.helmet = helmet
	var glanced := 0
	for i in 400:
		glanced += int(WOUNDS.strike(carbine.damage, 0, capped, carbine.cartridge).stopped)
	print("head, rifle, helmet: glanced off %d%%" % roundi(glanced / 4.0))
	_expect(absf(glanced / 400.0 - WOUNDS.HELMET_GLANCE) < 0.08, "a rifle round glances off it only some of the time")
	_expect(not lived["pistol, no helmet"], "and without one, a head shot kills")
	# Keep the mission running whoever is cuffed or dead.
	mission._finished = true
	# Field aid on himself (no medic about), then the medic.
	for op in [target, medic]:
		op.loadout.utility = op.loadout.utility.filter(func(item): return item.kind != 6)
	target.process_mode = Node.PROCESS_MODE_INHERIT
	target.wounds = WOUNDS.new()
	target.health = 90.0
	target.wounds.bleed = 0.6
	target.wounds.chest = 1
	target.last_shot_at_time = target.time
	var dressed_at := -1.0
	for i in 60 * 30:
		await physics_frame
		if target.wounds.dressed:
			dressed_at = i / 60.0
			break
	print("field-dressed his own wound after %.1f s: bleeding %.2f" % [dressed_at, target.wounds.bleed])
	_expect(dressed_at > 6.0 and target.wounds.bleed < 0.3 and target.wounds.is_bleeding(), "anyone can slow it, slowly, but not stop it")
	medic.process_mode = Node.PROCESS_MODE_INHERIT
	var map = mission.get_world_3d().navigation_map
	medic.global_position = NavigationServer3D.map_get_closest_point(map, target.global_position + Vector3.RIGHT * 3.0)
	var kit = load("res://resources/items/medkit.tres")
	medic.loadout.utility.append(kit)
	var stopped_at := -1.0
	for i in 60 * 30:
		await physics_frame
		if not target.wounds.is_bleeding():
			stopped_at = i / 60.0
			break
	print("medic stopped it after %.1f s, health %.0f" % [stopped_at, target.health])
	_expect(stopped_at > 0.0 and not target.is_dead, "the medic stops the bleeding")
	# A suspect in custody, bleeding: the medic sees to him too.
	shooter.weapon.disarm()
	shooter.process_mode = Node.PROCESS_MODE_INHERIT
	shooter.global_position = NavigationServer3D.map_get_closest_point(map, medic.global_position + Vector3.LEFT * 4.0)
	shooter.set_custody(4)
	shooter.wounds = WOUNDS.new()
	shooter.wounds.bleed = 0.4
	shooter.wounds.chest = 1
	shooter.health = 100.0
	var suspect_at := -1.0
	for i in 60 * 30:
		await physics_frame
		if not shooter.wounds.is_bleeding():
			suspect_at = i / 60.0
			break
	print("suspect's bleeding stopped after %.1f s" % suspect_at)
	_expect(suspect_at > 0.0 and not shooter.is_dead, "a cuffed suspect gets treated too")
	# Bleeding out: nobody to help.
	var bleeder = shooter
	medic.set_dormant(true)
	bleeder.wounds = WOUNDS.new()
	bleeder.health = 6.0
	bleeder.wounds.bleed = 2.0
	for i in 300:
		await physics_frame
		if bleeder.is_dead:
			break
	_expect(bleeder.is_dead, "a man nobody helps bleeds out")
	_done()


func _done() -> void:
	print("BLEED TEST ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	print(("  ok     " if ok else "  WRONG  ") + what)
	if not ok:
		_failed = true
