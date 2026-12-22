extends Node
## Persistent mix. The score and combat pulse share a downbeat across scene changes.

const CAST := {
	StoryText.PLAYER: 3, StoryText.ADVISOR: 5, StoryText.DISPATCH: 1,
	StoryText.OFFICER: 6, StoryText.DEPUTY: 7,
}

var _score: AudioStreamPlayer
var _pulse: AudioStreamPlayer
var _street: AudioStreamPlayer
var _story := AudioStreamPlayer.new()
var _call: AudioStreamPlayer3D
var _hostile: AudioStreamPlayer3D
var _priority := 0
var _in_mission := false
var _combat := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bus(&"Music")
	_bus(&"Voices")
	var radio := _bus(&"Radio", &"Voices")
	var high := AudioEffectHighPassFilter.new()
	high.cutoff_hz = 350
	var low := AudioEffectLowPassFilter.new()
	low.cutoff_hz = 3250
	AudioServer.add_bus_effect(radio, high)
	AudioServer.add_bus_effect(radio, low)
	var compressor := AudioEffectCompressor.new()
	compressor.threshold = -18.0
	compressor.ratio = 3.0
	compressor.gain = 3.0
	AudioServer.add_bus_effect(radio, compressor)
	var reverb := AudioEffectReverb.new()
	reverb.room_size = 0.36
	reverb.wet = 0.22
	reverb.dry = 1.0
	AudioServer.add_bus_effect(_bus(&"Interior"), reverb)
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	add_child(_story)
	get_tree().scene_changed.connect(_scene_changed)
	Events.gunfire.connect(_gunfire)
	set_process(false)


## Let the audio thread retire streaming playbacks before Godot shuts down.
func quit_game() -> void:
	if _score:
		_score.stop()
		_pulse.stop()
		_street.stop()
		stop_story()
		_stop_speech()
		await get_tree().create_timer(0.15, true, false, true).timeout
	get_tree().quit()


func _bus(label: StringName, send := &"Master") -> int:
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, label)
	AudioServer.set_bus_send(index, send)
	return index


func _loop(track: String, bus: StringName, db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	var stream := load(Sfx.DIR + track + ".ogg") as AudioStreamOggVorbis
	stream.loop = true
	player.stream = stream
	player.bus = bus
	player.volume_db = db
	add_child(player)
	player.play()
	return player


func _scene_changed() -> void:
	_story.stop()
	_stop_speech()
	_combat = 0.0
	var scene := get_tree().current_scene
	_in_mission = scene != null and scene.has_signal(&"started") and scene.has_node("Level")
	if Sfx.enabled and not _score:
		_score = _loop("night_watch", &"Music", -22)
		_pulse = _loop("contact_pulse", &"Music", -80)
		_street = _loop("street", &"Master", -80)
		set_process(true)


func _gunfire(_shooter: Unit) -> void:
	if _in_mission:
		_combat = 7.0


func _process(delta: float) -> void:
	_combat = maxf(0, _combat - delta)
	var speaking := _story.playing or _calling() or (is_instance_valid(_hostile) and _hostile.playing)
	var duck := 9.0 if speaking else 0.0
	var active := _in_mission and _combat > 0 and not get_tree().paused
	_score.volume_db = move_toward(_score.volume_db, (-24.0 if _in_mission else -15.0) - duck, delta * 25)
	_pulse.volume_db = move_toward(_pulse.volume_db, -17.0 - duck if active else -80.0, delta * (100 if active else 16))
	_street.volume_db = move_toward(_street.volume_db, -24.0 if _in_mission else -80.0, delta * 48)


func _clip(speaker: int, text: String) -> AudioStream:
	var path := Sfx.DIR + "voice/%d_%s.ogg" % [speaker, text.sha256_text().left(12)]
	return load(path) if ResourceLoader.exists(path) else null


func _calling() -> bool:
	return is_instance_valid(_call) and _call.playing


func _stop_speech() -> void:
	if is_instance_valid(_hostile):
		_hostile.stop()
		_hostile.queue_free()
		_hostile = null
	_stop_call()


func _stop_call() -> void:
	if is_instance_valid(_call):
		_call.stop()
		_call.queue_free()
		_call = null


func stop_story() -> void:
	_story.stop()


func speak(speaker: String, text: String, style: String) -> void:
	stop_story()
	if not Sfx.enabled or style == StoryText.PHONE or not CAST.has(speaker):
		return
	_story.stream = _clip(CAST[speaker], text)
	if not _story.stream:
		return
	_stop_speech()
	_story.bus = &"Radio" if style == StoryText.RADIO else &"Voices"
	if style == StoryText.RADIO:
		Sfx.ui(get_tree(), &"radio")
	_story.volume_db = -2.0
	_story.play()


## Guards often alert one another on the same frame. Play just the first
## audible shout, independently of the operators' response.
func hostile_shout(unit: Unit, text: String) -> void:
	var id := unit.data.callsign.hash()
	var speaker := 19 if id % 2 == 0 else 22
	if unit.model and unit.model.uses_female_voice():
		speaker = 17
	var pitch := 0.96 + 0.02 * (id % 5)
	ReplayRecorder.voice(0.0, "hostile", speaker, text, unit.global_position, pitch, 0, 0)
	play_hostile(speaker, text, unit.global_position, pitch)


## A hostile's shout (also from a replay): one at a time, any voice-over first.
func play_hostile(speaker: int, text: String, at: Vector3, pitch: float) -> void:
	if not Sfx.enabled or _story.playing or (is_instance_valid(_hostile) and _hostile.playing):
		return
	var clip := _clip(speaker, text)
	if not clip:
		return
	_hostile = AudioStreamPlayer3D.new()
	_hostile.process_mode = Node.PROCESS_MODE_PAUSABLE
	_hostile.stream = clip
	_hostile.bus = &"Voices"
	_hostile.unit_size = 10
	_hostile.max_distance = 45
	_hostile.volume_db = -3.0
	_hostile.pitch_scale = pitch
	add_child(_hostile)
	_hostile.global_position = at
	_hostile.play()
	Sfx.free_after_playback(_hostile, clip.get_length() / _hostile.pitch_scale)


## One shared channel keeps chatter intelligible. Danger can interrupt procedure.
func callout(unit: Unit, text: String, priority: int, voice: int, reply := false) -> void:
	var id := unit.data.callsign.hash()
	var look := unit.data.look
	if look.is_empty():
		look = UnitModel.operator_look(id, unit.practice_slot)
	var speaker := 0 if look.ends_with("_f") else 8
	var pitch := 0.94 + 0.02 * (id % 7)
	ReplayRecorder.voice(0.85 if reply else 0.0, "call", speaker, text, unit.global_position, pitch, priority, voice)
	# Let the guard finish before the squad answers. Only delay the audio.
	if reply and Sfx.enabled:
		await get_tree().create_timer(0.85, false, false, true).timeout
		if not is_instance_valid(unit) or not unit.is_inside_tree() or unit.is_dead or unit.is_down():
			return
	play_call(speaker, text, unit.global_position, pitch, priority, voice)


## An operator's call (also from a replay) on the one shared channel: a more
## urgent one cuts off procedure.
func play_call(speaker: int, text: String, at: Vector3, pitch: float, priority: int, voice: int) -> void:
	if not Sfx.enabled or _story.playing or (_calling() and priority <= _priority):
		return
	var clip := _clip(speaker, text)
	if not clip:
		return
	_stop_call()
	_priority = priority
	_call = AudioStreamPlayer3D.new()
	_call.unit_size = 12
	_call.max_distance = 65
	_call.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_call)
	_call.stream = clip
	_call.pitch_scale = pitch
	_call.global_position = at
	_call.bus = &"Voices"
	_call.volume_db = -5.0
	match voice:
		SpeechLayer.Voice.RADIO:
			_call.bus = &"Radio"
			_call.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			_call.panning_strength = 0.0
			Sfx.ui(get_tree(), &"radio")
		SpeechLayer.Voice.WHISPER:
			_call.volume_db = -16.0
		SpeechLayer.Voice.SHOUT:
			_call.volume_db = -1.0
	_call.play()
	Sfx.free_after_playback(_call, clip.get_length() / _call.pitch_scale)
