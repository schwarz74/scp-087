class_name AudioManager
extends Node

enum RadioPriority { NORMAL, URGENT }

signal radio_transmission_started(speaker: String, text: String, duration: float)

const RADIO_PTT_DELAY_SEC: float = 0.16
const RADIO_QUEUE_GAP_SEC: float = 0.65

const VOICE_LINE_IDS: Array[String] = [
	"intro",
	"floor_01",
	"floor_02",
	"log_f3",
	"floor_04",
	"floor_06",
	"log_f6",
	"floor_08_encounter",
	"floor_10",
	"floor_11",
	"floor_12",
	"floor_12_behind",
	"floor_15",
	"floor_17",
	"floor_17_fall",
	"floor_19",
	"floor_22_chase",
	"checkpoint_retry",
]

var _streams: Dictionary = {}
var _voice_streams: Dictionary = {}
var _footsteps: Array[AudioStreamWAV] = []
var _crying_clips: Array[AudioStreamWAV] = []

var _ambient_base: AudioStreamPlayer
var _ambient_tension: AudioStreamPlayer
var _walkie_static: AudioStreamPlayer
var _radio_voice_player: AudioStreamPlayer
var _heartbeat_player: AudioStreamPlayer
var _crying_3d: AudioStreamPlayer3D

var _dread_level: float = 0.0
var _target_dread: float = 0.0
var _heartbeat_timer: float = 0.0

var _crying_active: bool = false
var _crying_timer: float = 4.5
var _crying_volume_db: float = -10.0

var _walkie_static_enabled: bool = false
var _radio_tx_active: bool = false
var _radio_tx_boost: float = 0.0
var _radio_paused: bool = false
var _radio_busy: bool = false
var _radio_active_line_id: String = ""
var _radio_current_floor: int = 0
var _radio_queue: Array[Dictionary] = []
var _radio_start_delay: float = 0.0
var _radio_gap_timer: float = 0.0
var _pending_voice_stream: AudioStream = null

var _player_ref: Node3D = null


func _ready() -> void:
	_build_streams()
	_load_voice_streams()
	_setup_players()


func _build_streams() -> void:
	_streams["ambient_base"] = AudioSynthesizer.make_ambient_music_base()
	_streams["ambient_tension"] = AudioSynthesizer.make_ambient_tension_layer()
	_streams["walkie_static"] = AudioSynthesizer.make_walkie_talkie_static_loop()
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


func _load_voice_streams() -> void:
	for line_id: String in VOICE_LINE_IDS:
		var res_path := "res://audio/voices/%s.mp3" % line_id
		var stream: AudioStream = null
		if ResourceLoader.exists(res_path):
			stream = load(res_path) as AudioStream
		if stream == null and FileAccess.file_exists(res_path):
			var mp3 := AudioStreamMP3.new()
			mp3.data = FileAccess.get_file_as_bytes(res_path)
			stream = mp3
		if stream != null:
			_voice_streams[line_id] = stream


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

	_walkie_static = AudioStreamPlayer.new()
	_walkie_static.bus = &"Radio"
	_walkie_static.stream = _streams["walkie_static"]
	_walkie_static.volume_db = -60.0
	add_child(_walkie_static)

	_radio_voice_player = AudioStreamPlayer.new()
	_radio_voice_player.bus = &"Radio"
	_radio_voice_player.volume_db = 1.5
	_radio_voice_player.finished.connect(_on_radio_voice_finished)
	add_child(_radio_voice_player)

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
	if _walkie_static_enabled and not _walkie_static.playing:
		_walkie_static.play()


func stop_ambience() -> void:
	_ambient_base.stop()
	_ambient_tension.stop()
	_walkie_static.stop()
	_crying_3d.stop()
	_crying_active = false
	stop_radio_voice()


func set_walkie_static_enabled(enabled: bool) -> void:
	_walkie_static_enabled = enabled
	if enabled:
		if not _walkie_static.playing:
			_walkie_static.play()
		_walkie_static.stream_paused = _radio_paused
	else:
		_walkie_static.stop()


func set_current_floor(floor_idx: int) -> void:
	_radio_current_floor = floor_idx


func enqueue_radio_transmission(
	line_id: String,
	speaker: String,
	text: String,
	fallback_duration: float,
	priority: RadioPriority = RadioPriority.NORMAL,
	stale_after_floor: int = -1
) -> void:
	var entry := {
		"line_id": line_id,
		"speaker": speaker,
		"text": text,
		"fallback_duration": fallback_duration,
		"stale_after_floor": stale_after_floor,
	}

	if priority == RadioPriority.URGENT:
		_radio_queue.clear()
		_start_radio_entry(entry)
		return

	if not _radio_busy:
		_start_radio_entry(entry)
		return

	# Avoid queueing duplicate copies of the same line
	if _radio_active_line_id == line_id:
		return
	for queued: Dictionary in _radio_queue:
		if String(queued.get("line_id", "")) == line_id:
			return
	_radio_queue.append(entry)


func _start_radio_entry(entry: Dictionary) -> void:
	var line_id := String(entry.get("line_id", ""))
	var speaker := String(entry.get("speaker", "CONTROL"))
	var text := String(entry.get("text", ""))
	var fallback_duration := float(entry.get("fallback_duration", 4.5))

	_radio_voice_player.stop()
	_radio_voice_player.stream_paused = false
	_pending_voice_stream = null
	_radio_start_delay = 0.0
	_radio_gap_timer = 0.0
	_radio_busy = true
	_radio_tx_active = true
	_radio_active_line_id = line_id

	play_2d("radio_start", &"Radio", -2.5)

	var stream: AudioStream = _voice_streams.get(line_id, null)
	var display_dur := fallback_duration
	if stream != null:
		display_dur = maxf(fallback_duration, stream.get_length() + RADIO_PTT_DELAY_SEC + 0.75)
		_pending_voice_stream = stream
		_radio_start_delay = RADIO_PTT_DELAY_SEC
	else:
		_radio_tx_active = false
		_radio_gap_timer = clampf(fallback_duration, 1.0, 5.0)

	radio_transmission_started.emit(speaker, text, display_dur)


func _pump_radio_queue() -> void:
	while not _radio_queue.is_empty():
		var next_entry: Dictionary = _radio_queue.pop_front()
		var stale_fl := int(next_entry.get("stale_after_floor", -1))
		if stale_fl >= 0 and _radio_current_floor > stale_fl:
			continue
		_start_radio_entry(next_entry)
		return

	_radio_busy = false
	_radio_active_line_id = ""


func get_radio_queue_size() -> int:
	return _radio_queue.size()


func is_radio_busy() -> bool:
	return _radio_busy


func stop_radio_voice() -> void:
	_radio_queue.clear()
	_radio_busy = false
	_radio_tx_active = false
	_radio_active_line_id = ""
	_radio_start_delay = 0.0
	_radio_gap_timer = 0.0
	_pending_voice_stream = null
	if _radio_voice_player != null:
		_radio_voice_player.stop()
		_radio_voice_player.stream_paused = false


func set_radio_paused(paused: bool) -> void:
	_radio_paused = paused
	if _radio_voice_player != null:
		if paused:
			if _radio_voice_player.playing:
				_radio_voice_player.stream_paused = true
		else:
			_radio_voice_player.stream_paused = false
	if _walkie_static != null:
		if paused:
			if _walkie_static.playing:
				_walkie_static.stream_paused = true
		else:
			_walkie_static.stream_paused = false


func _on_radio_voice_finished() -> void:
	if not _radio_tx_active:
		return
	_radio_tx_active = false
	_radio_active_line_id = ""
	_radio_start_delay = 0.0
	_pending_voice_stream = null
	play_2d("radio_end", &"Radio", -3.5)
	if _radio_queue.is_empty():
		_radio_busy = false
	else:
		_radio_gap_timer = RADIO_QUEUE_GAP_SEC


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

	# Continuous walkie-talkie ambient static: thickens with depth/dread and swells while Control transmits
	var target_boost := 1.0 if _radio_tx_active else 0.0
	_radio_tx_boost = move_toward(_radio_tx_boost, target_boost, delta * 7.5)
	if _walkie_static_enabled:
		var idle_static_db := lerpf(-23.5, -15.5, _dread_level)
		_walkie_static.volume_db = idle_static_db + _radio_tx_boost * 5.0
	else:
		_walkie_static.volume_db = -60.0

	# Radio PTT start delay & inter-transmission queue gap (pauses cleanly when game is paused)
	if not _radio_paused:
		if _radio_start_delay > 0.0:
			_radio_start_delay -= delta
			if _radio_start_delay <= 0.0 and _pending_voice_stream != null:
				_radio_voice_player.stream = _pending_voice_stream
				_pending_voice_stream = null
				_radio_voice_player.play()
		elif _radio_gap_timer > 0.0:
			_radio_gap_timer -= delta
			if _radio_gap_timer <= 0.0:
				_pump_radio_queue()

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
