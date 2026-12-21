extends SceneTree
## How people talk and who hears it. Going quietly our people use the radio if
## they have one, else whisper (only those at their elbow hear); in a fight they
## shout. A hostile who learns it's a raid yells it, and our people nearby hear
## that; the very best sometimes keep quiet. Someone still and low behind cover is
## slow to notice and not seen at all from far off, until he moves or fires.
##   godot4 --headless --fixed-fps 60 -s tools/voice_test.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Loaded here: they need the autoloads, which aren't there when this compiles.
	var callouts: GDScript = load("res://scripts/ai/callouts.gd")
	var speech: GDScript = load("res://scenes/ui/speech_layer.gd")
	var radio = load("res://resources/items/radio.tres")
	var gs := root.get_node("GameState")
	gs.new_campaign()
	gs.autoplay = false
	gs.contracts_completed = 1
	gs.tier = 1
	gs.sign_contract(load("res://resources/contracts/gang_suppression.tres"))
	while gs.roster.size() < 4:
		gs.roster.append(gs._generate_unique(Progression.recruit_quality(gs.rng, gs.tier)))
	var mission = load("res://scenes/mission/maps/gang_bar.tscn").instantiate()
	root.add_child(mission)
	await mission.started
	paused = false
	for i in 30:
		await physics_frame
	var ops: Array = mission.operators
	var op = ops[0]
	var far = ops[1]
	for mate in ops:
		mate.loadout.utility = mate.loadout.utility.filter(func(item) -> bool: return item.id != &"radio")
	far.global_position = op.global_position + Vector3(8.0, 0.0, 0.0)

	# Voices.
	var voice = callouts.voice_of(op, true, speech.Priority.CHATTER)
	print("quiet, no radio: %s" % speech.Voice.keys()[voice])
	_expect(voice == speech.Voice.WHISPER, "without a radio, going quietly, he whispers")
	_expect(not far in callouts.who_hears(op, voice), "a whisper doesn't reach 8 m")
	for mate in ops:
		mate.loadout.utility.append(radio)
	voice = callouts.voice_of(op, true, speech.Priority.CHATTER)
	print("quiet, radios: %s" % speech.Voice.keys()[voice])
	_expect(voice == speech.Voice.RADIO, "with radios, going quietly, he uses the radio")
	_expect(far in callouts.who_hears(op, voice), "the radio reaches anyone with one")
	_expect(callouts.LOUDNESS[voice] == 0.0, "hostiles don't hear the radio")
	_expect(callouts.voice_of(op, false, speech.Priority.DANGER) == speech.Voice.SHOUT, "something urgent is shouted")

	# A hostile yells that they're here; the squad nearby hears it.
	var guard = null
	for hostile in mission.hostiles:
		if hostile.hostile_role == 0 and not hostile.training:  # GUARD
			guard = hostile
			break
	_expect(guard != null, "there's a guard")
	if guard == null:
		_end()
		return
	op.global_position = guard.global_position + Vector3(0.0, 0.0, 5.0)
	for i in 5:
		await physics_frame
	guard.data.tactics = 50
	op.perception.contacts.erase(guard)
	guard.notice_raid()
	print("guard yells: operator 5 m off knows %s" % op.perception.contacts.has(guard))
	_expect(op.perception.contacts.has(guard), "a yelled warning is heard by an operator nearby")
	var quiet := 0
	guard.data.tactics = 98
	for i in 20:
		guard.raided = false
		op.perception.contacts.erase(guard)
		guard.notice_raid()
		if not op.perception.contacts.has(guard):
			quiet += 1
	print("elite guard: kept quiet %d of 20" % quiet)
	_expect(quiet > 0 and quiet < 20, "an elite sometimes keeps quiet, not always")

	# Hiding: still and low gets you noticed late, moving or firing doesn't.
	var contact = op.perception.Contact.new()
	contact.unit = guard
	var plain: float = op.perception.reaction_to(contact)
	contact.hidden = true
	var hidden: float = op.perception.reaction_to(contact)
	print("reaction %.2f s, hidden %.2f s" % [plain, hidden])
	_expect(hidden > plain * 1.7, "someone hiding is noticed much later")
	guard.crouching = false
	_expect(not op.perception.is_hiding(guard), "standing up isn't hiding")
	guard.crouching = true
	guard.last_fired = guard.time
	_expect(not op.perception.is_hiding(guard), "firing gives him away")
	_end()


func _end() -> void:
	print("VOICE TEST ", "FAILED" if _failed else "OK")
	paused = false
	quit(1 if _failed else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("WRONG: ", what)
