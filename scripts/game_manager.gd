class_name GameManager
extends Node3D

enum GameState { TITLE, PLAYING, INSPECTING, PAUSED, CAUGHT, ENDING }

@onready var stairwell: StairwellBuilder = $Stairwell
@onready var player: PlayerController = $Player
@onready var entity: SCP087Entity = $SCP087_1
@onready var audio_manager: AudioManager = $AudioManager
@onready var director: HorrorDirector = $HorrorDirector
@onready var postfx_rect: ColorRect = $PostFXLayer/RetroCRT
@onready var hud: HUDController = $HUDLayer/HUD

var state: GameState = GameState.TITLE
var settings_manager: SettingsManager = SettingsManager.new()
var _elapsed_time: float = 0.0
var _title_orbit_t: float = 0.0
var _active_inspect_id: String = ""

var _postfx_mat: ShaderMaterial
var _fx_glitch: float = 0.0
var _fx_red: float = 0.0
var _fx_static: float = 0.0
var _fx_decay: float = 2.0


func _ready() -> void:
	_postfx_mat = postfx_rect.material as ShaderMaterial
	settings_manager.initialize()
	player.mouse_sensitivity = settings_manager.mouse_sensitivity
	_apply_retro_strength(settings_manager.get_retro_strength())

	stairwell.build_stairwell()

	player.audio_manager = audio_manager
	player.stairwell = stairwell
	audio_manager.bind_player(player)
	director.setup(player, stairwell, entity, audio_manager)
	hud.bind_settings(settings_manager)

	# Wire signals
	player.prompt_changed.connect(hud.set_prompt)
	player.interact_requested.connect(_on_player_interacted)

	director.radio_message.connect(hud.show_radio_message)
	director.postfx_pulse.connect(_on_postfx_pulse)
	director.finale_completed.connect(_on_finale_completed)
	director.player_caught.connect(_on_player_caught)

	hud.start_game_requested.connect(_start_new_run)
	hud.resume_requested.connect(_resume_from_pause)
	hud.restart_requested.connect(_start_new_run)
	hud.retry_checkpoint_requested.connect(_retry_chase_checkpoint)
	hud.return_to_title_requested.connect(_enter_title_state)
	hud.quit_requested.connect(func(): get_tree().quit())
	hud.inspect_closed.connect(_close_inspect)
	hud.sensitivity_changed.connect(_on_sensitivity_changed)
	hud.volume_changed.connect(_on_volume_changed)
	hud.fullscreen_changed.connect(_on_fullscreen_changed)
	hud.retro_mode_changed.connect(_on_retro_mode_changed)
	hud.keybind_rebound.connect(_on_keybind_rebound)
	hud.keybinds_restore_requested.connect(_on_keybinds_restore_requested)

	_enter_title_state()


func _unhandled_input(event: InputEvent) -> void:
	if hud.is_listening_for_keybind():
		return
	if state == GameState.PLAYING and event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if event.is_action_pressed("pause_game"):
		if hud.is_settings_open():
			hud.close_settings()
		elif state == GameState.PLAYING:
			_enter_pause()
		elif state == GameState.PAUSED:
			_resume_from_pause()
		elif state == GameState.INSPECTING:
			_close_inspect()
	elif event.is_action_pressed("interact") and state == GameState.INSPECTING:
		_close_inspect()


func _process(delta: float) -> void:
	# Decay post-processing horror glitch pulses smoothly
	if _postfx_mat:
		_fx_glitch = move_toward(_fx_glitch, 0.0, delta * _fx_decay)
		_fx_red = move_toward(_fx_red, 0.0, delta * _fx_decay * 0.8)
		_fx_static = move_toward(_fx_static, 0.0, delta * _fx_decay * 0.9)
		_postfx_mat.set_shader_parameter("glitch_intensity", _fx_glitch)
		_postfx_mat.set_shader_parameter("red_tint", _fx_red)
		_postfx_mat.set_shader_parameter("static_noise", _fx_static)

	if state == GameState.TITLE:
		# Moody atmospheric camera sway peering down the dark stairwell from Floor 0
		_title_orbit_t += delta
		player.global_position = Vector3(sin(_title_orbit_t * 0.25) * 0.45, 0.05, -3.2)
		player.rotation = Vector3(0.0, PI + sin(_title_orbit_t * 0.18) * 0.14, 0.0)
		player.head.rotation = Vector3(-0.34 + sin(_title_orbit_t * 0.31) * 0.04, 0.0, 0.0)

	elif state == GameState.PLAYING:
		_elapsed_time += delta
		var depth_m := maxf(0.0, -player.global_position.y)
		hud.update_telemetry(
			_elapsed_time,
			director.current_floor,
			depth_m,
			player.markers_left,
			player.flashlight_on and not player.forced_blackout,
			player.stamina
		)


func _enter_title_state() -> void:
	state = GameState.TITLE
	director.stop_all()
	player.controls_enabled = false
	player.reset_state(Vector3(0.0, 0.05, -3.2), PI)
	player.flashlight_on = true
	player.set_forced_blackout(false, true)
	audio_manager.start_ambience()
	audio_manager.set_walkie_static_enabled(false)
	audio_manager.stop_radio_voice()
	audio_manager.set_radio_paused(false)
	audio_manager.set_dread(0.12)
	audio_manager.set_crying(false)
	hud.clear_radio_message()
	hud.set_radio_paused(false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	hud.show_title()


func _start_new_run() -> void:
	stairwell.build_stairwell()
	_elapsed_time = 0.0
	_fx_glitch = 0.0
	_fx_red = 0.0
	_fx_static = 0.0
	audio_manager.set_radio_paused(false)
	hud.clear_radio_message()
	hud.set_radio_paused(false)
	player.reset_state(Vector3(0.0, 0.08, -3.55), PI)
	player.controls_enabled = true
	state = GameState.PLAYING
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	hud.show_gameplay()
	director.start_exploration()


func _retry_chase_checkpoint() -> void:
	_fx_glitch = 0.0
	_fx_red = 0.0
	_fx_static = 0.0
	audio_manager.set_radio_paused(false)
	hud.clear_radio_message()
	hud.set_radio_paused(false)
	state = GameState.PLAYING
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	hud.show_gameplay()
	director.restart_from_chase_checkpoint()


func _enter_pause() -> void:
	state = GameState.PAUSED
	player.controls_enabled = false
	audio_manager.set_radio_paused(true)
	hud.set_radio_paused(true)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	hud.show_pause()


func _resume_from_pause() -> void:
	state = GameState.PLAYING
	hud.hide_pause()
	audio_manager.set_radio_paused(false)
	hud.set_radio_paused(false)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	player.controls_enabled = true


func _on_player_interacted(inter: Interactable) -> void:
	if state != GameState.PLAYING:
		return
	state = GameState.INSPECTING
	_active_inspect_id = inter.interact_id
	player.controls_enabled = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	hud.show_inspect(inter.inspect_title, inter.inspect_body)
	director.on_interactable_inspected(inter)


func _close_inspect() -> void:
	if state != GameState.INSPECTING:
		return
	var closed_id := _active_inspect_id
	_active_inspect_id = ""
	hud.hide_inspect()
	state = GameState.PLAYING
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	player.controls_enabled = true
	director.on_inspect_closed(closed_id)


func _on_postfx_pulse(glitch: float, red_tint: float, static_burst: float, duration: float) -> void:
	_fx_glitch = maxf(_fx_glitch, glitch)
	_fx_red = maxf(_fx_red, red_tint)
	_fx_static = maxf(_fx_static, static_burst)
	_fx_decay = 1.0 / maxf(duration, 0.15)


func _on_player_caught() -> void:
	state = GameState.CAUGHT
	player.controls_enabled = false
	audio_manager.stop_radio_voice()
	audio_manager.set_walkie_static_enabled(false)
	hud.clear_radio_message()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	hud.show_caught()


func _on_finale_completed() -> void:
	state = GameState.ENDING
	player.controls_enabled = false
	audio_manager.stop_radio_voice()
	audio_manager.set_walkie_static_enabled(false)
	hud.clear_radio_message()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	hud.show_ending(
		_elapsed_time,
		director.deepest_floor,
		director.anomalies_logged,
		player.markers_placed_count
	)


func _on_sensitivity_changed(val: float) -> void:
	player.mouse_sensitivity = val
	settings_manager.set_mouse_sensitivity(val)


func _on_volume_changed(val: float) -> void:
	settings_manager.set_master_volume(val)


func _on_fullscreen_changed(enabled: bool) -> void:
	settings_manager.set_fullscreen(enabled)


func _on_retro_mode_changed(mode_idx: int) -> void:
	settings_manager.set_retro_mode(mode_idx)
	_apply_retro_strength(settings_manager.get_retro_strength())


func _apply_retro_strength(strength: float) -> void:
	if _postfx_mat:
		_postfx_mat.set_shader_parameter("retro_strength", strength)


func _on_keybind_rebound(action: StringName, event: InputEvent) -> void:
	settings_manager.rebind_action(action, event)


func _on_keybinds_restore_requested() -> void:
	settings_manager.restore_default_keybinds()
