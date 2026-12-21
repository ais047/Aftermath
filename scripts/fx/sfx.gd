class_name Sfx
extends RefCounted
## The game's sound effects: built in code (tools/sounds/make_sounds.py) into
## assets/sounds/, played here. A sound in the world plays where it happens and is
## heard from the middle of the screen (CameraRig's listener), quieter the further
## off it is. Sounds with variants (pistol_0, pistol_1, ...) pick one at random, and
## every play is pitched a little up or down so repeats don't sound the same.
## Nothing plays in headless runs, unless a test turns `enabled` on.

const DIR := "res://assets/sounds/"
## How many takes each sound has; missing means one, with no number.
const VARIANTS := {
	&"pistol": 3, &"smg": 3, &"carbine": 3, &"shotgun": 3, &"paint": 2, &"kick": 2,
	&"pistol_sup": 3, &"smg_sup": 3, &"carbine_sup": 3, &"shotgun_sup": 3,
	&"pick": 3, &"step": 4, &"hit_body": 3, &"hit_wall": 3, &"scuffle": 2,
}
## Loudness (dB) of each sound against the others.
const VOLUME := {
	&"pistol": -3.0, &"smg": -4.0, &"carbine": 0.0, &"shotgun": 0.0, &"paint": -8.0,
	&"pistol_sup": -12.0, &"smg_sup": -12.0, &"carbine_sup": -8.0, &"shotgun_sup": -6.0,
	&"flashbang": 2.0, &"breach": 2.0, &"kick": -3.0, &"door_open": -9.0,
	&"pick": -14.0, &"unlock": -10.0, &"pry": -5.0, &"step": -20.0,
	&"mag_out": -12.0, &"mag_in": -11.0, &"hit_body": -8.0, &"hit_wall": -10.0,
	&"body_fall": -7.0, &"cuffs": -10.0, &"radio": -12.0, &"scuffle": -7.0,
	&"ui_click": -10.0, &"ui_back": -10.0,
}
## Full volume within this far (m) of the listener; nothing beyond MAX_DISTANCE.
const UNIT_SIZE := 9.0
const MAX_DISTANCE := 70.0
## How far up or down each play is pitched.
const PITCH_SPREAD := 0.06
## No more than this many at once: past it, new ones are dropped.
const MAX_PLAYING := 40

static var enabled := DisplayServer.get_name() != "headless"
static var _streams := {}
static var _playing := 0


## Plays `name` where `source` is (or at `at`), `louder` dB above its usual level.
static func play(source: Node3D, name: StringName, at := Vector3.INF, louder := 0.0) -> void:
	if not enabled or source == null or not source.is_inside_tree() or _playing >= MAX_PLAYING:
		return
	var stream := _stream(name)
	if stream == null:
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = float(VOLUME.get(name, 0.0)) + louder
	player.pitch_scale = 1.0 + randf_range(-PITCH_SPREAD, PITCH_SPREAD)
	player.unit_size = UNIT_SIZE
	player.max_distance = MAX_DISTANCE
	player.attenuation_filter_cutoff_hz = 20500.0
	var tree := source.get_tree()
	(tree.current_scene if tree.current_scene else tree.root).add_child(player)
	player.global_position = source.global_position if at == Vector3.INF else at
	player.play()
	_done_after(player, stream.get_length() / player.pitch_scale)


## A sound that isn't anywhere: menus.
static func ui(tree: SceneTree, name: StringName) -> void:
	if not enabled or tree == null or _playing >= MAX_PLAYING:
		return
	var stream := _stream(name)
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = float(VOLUME.get(name, 0.0))
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(player)
	player.play()
	_done_after(player, stream.get_length())


## Plays `name` from `source` at most every `gap` seconds: for something that goes
## on, like a lock being picked.
static func now_and_then(source: Unit, name: StringName, gap: float) -> void:
	var next: float = source.get_meta(&"sfx_" + name, -INF)
	if source.time < next:
		return
	source.set_meta(&"sfx_" + name, source.time + gap * randf_range(0.7, 1.3))
	play(source, name)


## The sound of a gun going off.
static func gun_name(weapon: WeaponData, training: bool, suppressed := false) -> StringName:
	if training:
		return &"paint"
	var gun: StringName = weapon.id if weapon and VARIANTS.has(weapon.id) else &"pistol"
	return StringName(gun + "_sup") if suppressed else gun


static func _stream(name: StringName) -> AudioStream:
	var takes: int = VARIANTS.get(name, 0)
	var path := DIR + (("%s_%d" % [name, randi() % takes]) if takes > 0 else String(name)) + ".wav"
	if not _streams.has(path):
		_streams[path] = load(path) if ResourceLoader.exists(path) else null
	return _streams[path]


## Freed when it's done (a timer, since a dummy audio driver never says it finished).
## The timer belongs to the tree and outlives the player if the unit it's on is
## freed first (or the scene reloads), so it holds the player only weakly: a
## lambda holding a freed node errors ("Lambda capture ... was freed").
static func _done_after(player: Node, seconds: float) -> void:
	_playing += 1
	var held: WeakRef = weakref(player)
	player.get_tree().create_timer(seconds + 0.1, true, false, true).timeout.connect(func() -> void:
		_playing -= 1
		var still := held.get_ref() as Node
		if still:
			still.queue_free())
