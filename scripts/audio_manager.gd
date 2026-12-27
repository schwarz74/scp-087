class_name AudioManager
extends Node

var _streams: Dictionary = {}
var _footsteps: Array[AudioStreamWAV] = []
var _crying_clips: Array[AudioStreamWAV] = []

var _ambient_base: AudioStreamPlayer
var _ambient_tension: AudioStreamPlayer
var _heartbeat_player: AudioStreamPlayer
var _crying_3d: AudioStreamPlayer3D

var _dread_level: float = 0.0
var _target_dread: float = 0.0
var _heartbeat_timer: float = 0.0

var _crying_active: bool = false
var _crying_timer: float = 4.5
var _crying_volume_db: float = -10.0

var _player_ref: Node3D = null


func _ready() -> void:
	_build_streams()
	_setup_players()


func _build_streams() -> void:
	_streams["ambient_base"] = AudioSynthesizer.make_ambient_music_base()
	_streams["ambient_tension"] = AudioSynthesizer.make_ambient_tension_layer()
	_streams["wet_step"] = AudioSynthesizer.make_wet_footstep()
	_streams["jumpscare_major"] = AudioSynthesizer.make_jumpscare_major()
	_streams["jumpscare_screech"] = AudioSynthesizer.make_jumpscare_whisper_screech()
	_streams["jumpscare_short"] = AudioSynthesizer.make_jumpscare_sting_short()
	_streams["heartbeat"] = AudioSynthesizer.make_heartbeat()
	_streams["door_slam"] = AudioSynthesizer.make_door_slam()
	_streams["flashlight_click"] = AudioSynthesizer.make_flashlight_click()
	_streams["marker_snap"] = AudioSynthesizer.make_marker_snap()
	_streams["radio_start"] = AudioSynthesizer.make_radio_squelch(true)
	_streams["radio_end"] = AudioSynthesizer.make_radio_squelch(false)
	_streams["abyss_knock"] = AudioSynthesizer.make_abyss_knock()
	_streams["static_burst"] = AudioSynthesizer.make_static_burst()
	_streams["breathing_close"] = AudioSynthesizer.make_breathing_close()
	_streams["pipe_clang"] = AudioSynthesizer.make_pipe_clang()

	for i in range(4):
		_footsteps.append(AudioSynthesizer.make_footstep(i))
	for i in range(3):
		_crying_clips.append(AudioSynthesizer.make_child_crying(i))


func _setup_players() -> void:
	_ambient_base = AudioStreamPlayer.new()
	_ambient_base.bus = &"Ambient"
	_ambient_base.stream = _streams["ambient_base"]
	_ambient_base.volume_db = -8.0
	add_child(_ambient_base)

	_ambient_tension = AudioStreamPlayer.new()
	_ambient_tension.bus = &"Ambient"
	_ambient_tension.stream = _streams["ambient_tension"]
	_ambient_tension.volume_db = -60.0
	add_child(_ambient_tension)

	_heartbeat_player = AudioStreamPlayer.new()
	_heartbeat_player.bus = &"Master"
	_heartbeat_player.stream = _streams["heartbeat"]
	_heartbeat_player.volume_db = -18.0
	add_child(_heartbeat_player)

	_crying_3d = AudioStreamPlayer3D.new()
	_crying_3d.bus = &"Abyss"
	_crying_3d.max_distance = 55.0
	_crying_3d.unit_size = 12.0
	_crying_3d.volume_db = -10.0
	add_child(_crying_3d)


func bind_player(player: Node3D) -> void:
	_player_ref = player


func start_ambience() -> void:
	if not _ambient_base.playing:
		_ambient_base.play()
	if not _ambient_tension.playing:
		_ambient_tension.play()


func stop_ambience() -> void:
	_ambient_base.stop()
	_ambient_tension.stop()
	_crying_3d.stop()
	_crying_active = false


func set_dread(level: float) -> void:
	_target_dread = clampf(level, 0.0, 1.0)


func set_crying(active: bool, volume_db: float = -10.0) -> void:
	_crying_active = active
	_crying_volume_db = volume_db
	if not active and _crying_3d.playing:
		_crying_3d.stop()


func trigger_crying_now(volume_db: float = -8.0) -> void:
	if _crying_clips.is_empty():
		return
	if _player_ref:
		# Always sounds like it emanates from ~16m down inside the central stairwell shaft
		_crying_3d.global_position = Vector3(0.0, _player_ref.global_position.y - 16.0, 0.0)
	_crying_3d.stream = _crying_clips[randi() % _crying_clips.size()]
	_crying_3d.pitch_scale = randf_range(0.94, 1.06)
	_crying_3d.volume_db = volume_db
	_crying_3d.play()


func _process(delta: float) -> void:
	_dread_level = move_toward(_dread_level, _target_dread, delta * 0.45)

	# Smoothly blend base ambient and terrifying tension music layer
	var base_db := lerpf(-7.5, -3.5, _dread_level)
	var tension_db := lerpf(-52.0, -4.0, pow(_dread_level, 0.78))
	_ambient_base.volume_db = base_db
	_ambient_tension.volume_db = tension_db

	# Dynamic cardiac pulse when dread >= 0.30
	if _dread_level >= 0.30:
		_heartbeat_timer -= delta
		if _heartbeat_timer <= 0.0:
			var intensity := clampf((_dread_level - 0.30) / 0.70, 0.0, 1.0)
			_heartbeat_player.volume_db = lerpf(-22.0, -3.5, intensity)
			_heartbeat_player.pitch_scale = lerpf(0.92, 1.18, intensity)
			_heartbeat_player.play()
			_heartbeat_timer = lerpf(1.05, 0.48, intensity)
	else:
		_heartbeat_timer = 0.2

	# Periodic distant child crying echoing up the shaft (stays eerily constant distance!)
	if _crying_active and _player_ref:
		_crying_timer -= delta
		if _crying_timer <= 0.0 and not _crying_3d.playing:
			trigger_crying_now(_crying_volume_db)
			_crying_timer = randf_range(6.5, 11.5)


func play_footstep(world_pos: Vector3, wet: bool = false, volume_db: float = -7.0) -> void:
	var stream: AudioStreamWAV = _streams["wet_step"] if wet else _footsteps[randi() % _footsteps.size()]
	_spawn_3d_one_shot(stream, world_pos, &"Stairwell", volume_db, randf_range(0.90, 1.12))


func play_2d(sfx_name: String, bus: StringName = &"Master", volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _streams.has(sfx_name):
		return
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.stream = _streams[sfx_name]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func play_3d(sfx_name: String, world_pos: Vector3, bus: StringName = &"Stairwell", volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _streams.has(sfx_name):
		return
	_spawn_3d_one_shot(_streams[sfx_name], world_pos, bus, volume_db, pitch)


func play_jumpscare(kind: String = "major") -> void:
	var key := "jumpscare_major"
	if kind == "screech":
		key = "jumpscare_screech"
	elif kind == "short":
		key = "jumpscare_short"
	play_2d(key, &"Scares", 0.5, randf_range(0.97, 1.03))


func _spawn_3d_one_shot(stream: AudioStream, world_pos: Vector3, bus: StringName, volume_db: float, pitch: float) -> void:
	var p := AudioStreamPlayer3D.new()
	p.bus = bus
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.max_distance = 36.0
	p.unit_size = 6.5
	add_child(p)
	p.global_position = world_pos
	p.finished.connect(p.queue_free)
	p.play()
