extends SceneTree
## Every sound the game asks for is there, and a loud raid with sound on plays
## them and cleans up after itself.
##   godot4 --headless --fixed-fps 60 -s tools/sound_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var sfx: GDScript = load("res://scripts/fx/sfx.gd")
	for name: StringName in sfx.VOLUME:
		var takes: int = sfx.VARIANTS.get(name, 0)
		for k in maxi(takes, 1):
			var path: String = sfx.DIR + (("%s_%d" % [name, k]) if takes > 0 else String(name)) + ".wav"
			_expect(ResourceLoader.exists(path), "%s is there" % path)
	for name: StringName in [&"pistol", &"smg", &"carbine", &"shotgun"]:
		_expect(sfx.VOLUME.has(name), "%s has a loudness" % name)
	sfx.enabled = true
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = true
	gs.contracts_completed = 1
	gs.tier = 1
	gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
	while gs.roster.size() < 4:
		gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
	var mission = load("res://scenes/mission/maps/gang_bar.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	paused = false
	var most := 0
	var shots := [0]
	for op in mission.operators:
		op.weapon.fired.connect(func(_w) -> void: shots[0] += 1)
	for i in 3600:
		await physics_frame
		most = maxi(most, sfx._playing)
		if mission._finished:
			break
	for i in 240:
		await physics_frame
	var players := 0
	for node in root.find_children("*", "AudioStreamPlayer3D", true, false):
		players += 1
	print("shots %d, most sounds at once %d, left playing %d, players left %d" % [shots[0], most, sfx._playing, players])
	_expect(most > 0, "something was heard")
	_expect(players <= sfx._playing, "finished sounds are freed: only those still playing are left")
	print("SOUND TEST ", "FAILED" if _failed else "OK")
	paused = false
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
