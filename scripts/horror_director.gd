class_name HorrorDirector
extends Node

signal radio_message(speaker: String, text: String, duration: float)
signal postfx_pulse(glitch: float, red_tint: float, static_burst: float, duration: float)
signal finale_completed
signal player_caught

var player: PlayerController
var stairwell: StairwellBuilder
var entity: SCP087Entity
var audio: AudioManager

var active: bool = false
var current_floor: int = 0
var deepest_floor: int = 0
var anomalies_logged: int = 0

var _triggered: Dictionary = {}
var _active_watcher: String = ""
var _watcher_timer: float = 0.0
var _mimic_steps_enabled: bool = false
var _chase_active: bool = false
var _finale_running: bool = false
var _floor_17_safety_timer: float = 0.0


func setup(p_player: PlayerController, p_stairwell: StairwellBuilder, p_entity: SCP087Entity, p_audio: AudioManager) -> void:
	player = p_player
	stairwell = p_stairwell
	entity = p_entity
	audio = p_audio

	if not player.player_stepped.is_connected(_on_player_stepped):
		player.player_stepped.connect(_on_player_stepped)
	if not entity.caught_player.is_connected(_on_entity_caught_player):
		entity.caught_player.connect(_on_entity_caught_player)
	if not audio.radio_transmission_started.is_connected(_on_radio_transmission_started):
		audio.radio_transmission_started.connect(_on_radio_transmission_started)


func start_exploration() -> void:
	active = true
	current_floor = 0
	deepest_floor = 0
	anomalies_logged = 0
	_triggered.clear()
	_active_watcher = ""
	_watcher_timer = 0.0
	_mimic_steps_enabled = false
	_chase_active = false
	_finale_running = false
	entity.hide_entity()

	audio.set_current_floor(0)
	audio.start_ambience()
	audio.set_walkie_static_enabled(true)
	audio.set_dread(0.08)
	audio.set_crying(false)

	# Entrance sequence: steel door slams & electro-locks behind you
	_run_intro_sequence()


func restart_from_chase_checkpoint() -> void:
	active = true
	_chase_active = false
	_finale_running = false
	_active_watcher = ""
	entity.hide_entity()
	_triggered.erase("floor_22_chase")
	_triggered.erase("floor_26_finale")

	var spawn := stairwell.get_landing_center(StairwellBuilder.FLOOR_CHECKPOINT) + Vector3(0.0, 0.15, 0.0)
	player.reset_state(spawn, 0.0) # Face North toward Flight 41 -> 42
	player.controls_enabled = true
	current_floor = StairwellBuilder.FLOOR_CHECKPOINT
	audio.set_current_floor(current_floor)
	audio.start_ambience()
	audio.set_walkie_static_enabled(true)
	audio.set_dread(0.75)
	_send_radio("checkpoint_retry", "CONTROL", "SIGNAL RECOVERED — D-9914, KEEP MOVING DOWN! DON'T LET IT CATCH YOU!", 4.5, AudioManager.RadioPriority.URGENT)


func stop_all() -> void:
	active = false
	_chase_active = false
	_active_watcher = ""
	entity.hide_entity()
	audio.set_crying(false)
	audio.stop_radio_voice()
	audio.set_walkie_static_enabled(false)


func on_interactable_inspected(inter: Interactable) -> void:
	match inter.interact_id:
		"dead_led_f3":
			if not _triggered.has("log_f3"):
				_triggered["log_f3"] = true
				anomalies_logged += 1
				_send_radio("log_f3", "CONTROL", "D-9035 deployed 100 of those LEDs in Exploration II. Only one left... and covered in residue. Logged.", 5.5)
		"note_d9035_f6":
			if not _triggered.has("log_f6"):
				_triggered["log_f6"] = true
				anomalies_logged += 1
				_send_radio("log_f6", "CONTROL", "Disregard D-9035's panic notes. He went catatonic upon extraction. Keep moving down.", 5.0)
		"d9884_gear_f12":
			if not _triggered.has("log_f12"):
				_triggered["log_f12"] = true
				anomalies_logged += 1


func on_inspect_closed(interact_id: String) -> void:
	if interact_id == "d9884_gear_f12":
		_trigger_behind_you_scare()


func _process(delta: float) -> void:
	if not active or player == null or stairwell == null:
		return

	current_floor = stairwell.get_floor_for_y(player.global_position.y)
	audio.set_current_floor(current_floor)
	if current_floor > deepest_floor:
		deepest_floor = current_floor
		_on_reached_new_floor(deepest_floor)

	# Safety catch if player somehow falls off the collapsed stair chasm
	if deepest_floor >= StairwellBuilder.FLOOR_CHASM and not _finale_running:
		if not player.is_on_floor():
			_floor_17_safety_timer += delta
			if _floor_17_safety_timer > 1.35:
				_floor_17_safety_timer = 0.0
				_recover_from_chasm_fall()
		else:
			_floor_17_safety_timer = 0.0

	# Active scare watchers (waiting for player gaze / turn-around)
	if _active_watcher == "f8_lunge":
		_watcher_timer += delta
		var dist := player.global_position.distance_to(entity.global_position)
		var looking := player.is_looking_at(entity.global_position, 0.72)
		if (looking and _watcher_timer > 0.55 and dist < 8.5) or dist < 3.6 or _watcher_timer > 9.0:
			_execute_f8_lunge()

	elif _active_watcher == "f12_behind":
		_watcher_timer += delta
		var looking := player.is_looking_at(entity.global_position, 0.62)
		if (looking and _watcher_timer > 0.25) or _watcher_timer > 4.2:
			_execute_f12_behind_scare()

	# Check proximity to Finale shattered edge
	if deepest_floor >= StairwellBuilder.TOTAL_FLIGHTS and not _triggered.has("floor_26_finale"):
		var f_end_center := stairwell.get_landing_center(StairwellBuilder.TOTAL_FLIGHTS)
		if player.global_position.distance_to(f_end_center) < 3.0:
			_trigger_finale()


func _on_reached_new_floor(fl: int) -> void:
	# Smoothly escalate ambient dread as player descends deeper
	if not _chase_active:
		var base_dread := clampf(float(fl) / float(StairwellBuilder.FLOOR_CHASE_START) * 0.72, 0.08, 0.75)
		audio.set_dread(base_dread)

	match fl:
		StairwellBuilder.FLOOR_LAMP_DARKNESS:
			_send_radio("floor_01", "CONTROL", "Wait—your 75-watt lamp isn't penetrating past ten steps. The darkness is absorbing the light. Proceed carefully.", 5.8)
		StairwellBuilder.FLOOR_CRYING_START:
			audio.set_crying(true, -11.5)
			await get_tree().create_timer(1.2).timeout
			if active:
				audio.trigger_crying_now(-9.5)
				_send_radio("floor_02", "CONTROL", "D-9914, hold. Do you hear that? Sounds like a child crying... roughly 200 meters down.", 5.8)
		StairwellBuilder.FLOOR_TELEMETRY_FLAT:
			_send_radio("floor_04", "CONTROL", "Strange. Our acoustic telemetry reads dead flat on our end. Only your headset mic picks up the crying. Keep descending.", 6.0)
		StairwellBuilder.FLOOR_SHAFT_GLIMPSE:
			_trigger_f5_shaft_glimpse()
		StairwellBuilder.FLOOR_NOTE_D9035:
			_send_radio("floor_06", "CONTROL", "Landing 16. Check the concrete near the stencil — D-9035 dropped something here.", 5.0, AudioManager.RadioPriority.NORMAL, StairwellBuilder.FLOOR_NOTE_D9035 + 1)
		StairwellBuilder.FLOOR_FLICKER_DREAD:
			audio.set_dread(0.42)
			player.trigger_flicker(1.4)
		StairwellBuilder.FLOOR_FIRST_ENCOUNTER:
			_setup_f8_first_encounter()
		StairwellBuilder.FLOOR_MARKERS_CORRUPT:
			stairwell.corrupt_all_player_markers()
			audio.play_2d("static_burst", &"Radio", -5.0)
			_send_radio("floor_10", "CONTROL", "D-9914, your placed LED beacons just dropped off our monitor. The walls here are coated in that residue.", 5.8)
		StairwellBuilder.FLOOR_MIMIC_STEPS:
			_mimic_steps_enabled = true
			_send_radio("floor_11", "CONTROL", "Did you just stop walking? I heard another set of footsteps behind you...", 5.0, AudioManager.RadioPriority.NORMAL, StairwellBuilder.FLOOR_D9884_GEAR)
		StairwellBuilder.FLOOR_D9884_GEAR:
			_send_radio("floor_12", "CONTROL", "That light on the floor—that's D-9884's floodlight from Exploration III. Inspect it.", 5.5, AudioManager.RadioPriority.NORMAL, StairwellBuilder.FLOOR_D9884_GEAR + 1)
		StairwellBuilder.FLOOR_BEHIND_FALLBACK:
			_mimic_steps_enabled = false
			if not _triggered.has("f12_scare_done"):
				_trigger_behind_you_scare()
		StairwellBuilder.FLOOR_REPEAT_ANOMALY:
			audio.set_crying(false)
			audio.play_2d("static_burst", &"Radio", -4.0)
			postfx_pulse.emit(0.45, 0.0, 0.15, 0.55)
			_send_radio("floor_15", "CONTROL", "Hold on... that wall says 32 again. And the crying just stopped completely. Stay alert.", 5.8, AudioManager.RadioPriority.NORMAL, StairwellBuilder.FLOOR_CHASM - 1)
		StairwellBuilder.FLOOR_BLACKOUT_PEEK:
			_trigger_f16_blackout_railing_peek()
		StairwellBuilder.FLOOR_CHASM:
			_send_radio("floor_17", "CONTROL", "WATCH YOUR STEP! Part of the stairs ahead is sheared off into the void — hug the outer concrete wall!", 6.2, AudioManager.RadioPriority.URGENT)
		StairwellBuilder.FLOOR_VOICE_ABOVE:
			audio.play_2d("static_burst", &"Radio", -3.0)
			postfx_pulse.emit(0.55, 0.12, 0.2, 0.6)
			_send_radio("floor_19", "CONTROL", "—nine-nine-one-four—[STATIC]—the voice—it's NOT coming from below—it's ABOVE—", 5.5, AudioManager.RadioPriority.URGENT)
			# Play eerie distorted child sob directly ABOVE the player!
			await get_tree().create_timer(2.4).timeout
			if active:
				audio.play_3d("abyss_knock", player.global_position + Vector3(0.0, 7.0, 0.0), &"Abyss", -2.0, 1.15)
		StairwellBuilder.FLOOR_CORNER_AMBUSH:
			_trigger_f20_corner_ambush()
		StairwellBuilder.FLOOR_CHASE_START:
			_trigger_f22_chase()


# ---------------------------------------------------------------------------
# Curated Story Sequences & Jumpscares
# ---------------------------------------------------------------------------
func _run_intro_sequence() -> void:
	await get_tree().create_timer(0.6).timeout
	if not active:
		return
	audio.play_3d("door_slam", Vector3(0.0, 1.2, -4.5), &"Stairwell", 0.5)
	player.add_trauma(0.42)
	await get_tree().create_timer(1.1).timeout
	if not active:
		return
	_send_radio("intro", "CONTROL", "D-9914, steel door is electro-locked. Audio and body-cam live. Descend SCP-087 and log all anomalies.", 6.5)


func _trigger_f5_shaft_glimpse() -> void:
	if _triggered.has("f5_glimpse"):
		return
	_triggered["f5_glimpse"] = true

	var next_landing := StairwellBuilder.FLOOR_SHAFT_GLIMPSE + 1
	var clang_pos := stairwell.get_landing_center(next_landing) + Vector3(0.0, 1.2, 0.0)
	audio.play_3d("pipe_clang", clang_pos, &"Abyss", 0.0)
	player.trigger_flicker(0.9)
	# Brief ghostly glimpse down on the landing below
	entity.manifest_watch(stairwell.get_landing_center(next_landing) + Vector3(0.4, 1.48, 0.0), player, 0.25, 0.95)
	await get_tree().create_timer(0.55).timeout
	if not active:
		return
	audio.play_jumpscare("short")
	postfx_pulse.emit(0.55, 0.0, 0.12, 0.45)
	player.add_trauma(0.35)
	entity.hide_entity()


func _setup_f8_first_encounter() -> void:
	if _triggered.has("f8_encounter"):
		return
	_triggered["f8_encounter"] = true

	# Place SCP-087-1 at the bottom of the even flight (next odd landing), silently staring UP at the player!
	var pos := Vector3(-1.55, stairwell.get_landing_y(StairwellBuilder.FLOOR_FIRST_ENCOUNTER + 1) + 1.52, 2.55)
	entity.manifest_watch(pos, player, 0.44, 1.05)
	audio.set_dread(0.65)
	_active_watcher = "f8_lunge"
	_watcher_timer = 0.0


func _execute_f8_lunge() -> void:
	_active_watcher = ""
	anomalies_logged += 1
	var dir := (player.camera.global_position - entity.global_position).normalized()
	var lunge_dest := entity.global_position + dir * 2.4
	entity.trigger_lunge(lunge_dest, 0.34)
	audio.play_jumpscare("major")
	postfx_pulse.emit(0.95, 0.32, 0.30, 0.95)
	player.stumble_back(2.6)
	player.set_forced_blackout(true)

	await get_tree().create_timer(1.45).timeout
	if not active:
		return
	player.set_forced_blackout(false)
	player.trigger_flicker(1.6)
	_send_radio("floor_08_encounter", "CONTROL", "GOD—WE SAW IT ON FEED! A pale face—no pupils, no mouth! D-9914, don't run back, the door stays sealed. Keep descending!", 6.8, AudioManager.RadioPriority.URGENT)


func _trigger_behind_you_scare() -> void:
	if _triggered.has("f12_scare_done"):
		return
	_triggered["f12_scare_done"] = true

	await get_tree().create_timer(0.65).timeout
	if not active:
		return

	# Place SCP-087-1 right behind the player's back!
	var back_dir := player.global_transform.basis.z
	back_dir.y = 0.0
	var behind_pos := player.global_position + back_dir.normalized() * 1.45 + Vector3(0.0, 1.54, 0.0)
	entity.manifest_watch(behind_pos, player, 0.58, 1.02)

	audio.play_3d("breathing_close", behind_pos, &"Master", 2.0)
	audio.set_dread(0.78)
	_send_radio("floor_12_behind", "CONTROL", "D-9914—DON'T MOVE—IT'S RIGHT BEHIND YOU!!", 2.8, AudioManager.RadioPriority.URGENT)
	_active_watcher = "f12_behind"
	_watcher_timer = 0.0


func _execute_f12_behind_scare() -> void:
	_active_watcher = ""
	anomalies_logged += 1
	entity.trigger_lunge(player.camera.global_position - player.get_look_direction() * 0.2, 0.28)
	audio.play_jumpscare("screech")
	postfx_pulse.emit(0.95, 0.25, 0.28, 0.85)
	player.add_trauma(0.90)
	player.trigger_flicker(2.2)


func _trigger_f16_blackout_railing_peek() -> void:
	if _triggered.has("f16_blackout"):
		return
	_triggered["f16_blackout"] = true

	# Sudden 3.6s total darkness + ominous rhythmic abyss knocking!
	player.set_forced_blackout(true)
	audio.set_dread(0.84)
	postfx_pulse.emit(0.35, 0.0, 0.12, 0.5)

	await get_tree().create_timer(0.65).timeout
	if not active:
		return
	audio.play_3d("abyss_knock", stairwell.get_landing_center(StairwellBuilder.FLOOR_BLACKOUT_PEEK) + Vector3(0.0, -4.0, 0.0), &"Abyss", 2.0)

	# Position SCP-087-1 peeking right over the central shaft railing!
	var peek_pos := stairwell.get_railing_peek_pos(StairwellBuilder.FLOOR_BLACKOUT_PEEK)
	entity.manifest_watch(peek_pos, player, 0.68, 1.05)

	await get_tree().create_timer(2.8).timeout
	if not active:
		return
	player.set_forced_blackout(false)
	player.trigger_flicker(1.5)
	audio.play_jumpscare("short")
	postfx_pulse.emit(0.85, 0.18, 0.22, 0.75)
	player.add_trauma(0.70)
	anomalies_logged += 1

	await get_tree().create_timer(0.45).timeout
	if not active:
		return
	entity.trigger_peek_drop(0.55)


func _trigger_f20_corner_ambush() -> void:
	if _triggered.has("f20_ambush"):
		return
	_triggered["f20_ambush"] = true

	await get_tree().create_timer(0.45).timeout
	if not active:
		return
	entity.trigger_face_flash(player.camera, 0.58, 0.50)
	audio.play_jumpscare("major")
	postfx_pulse.emit(1.0, 0.40, 0.35, 0.85)
	player.stumble_back(3.4)
	player.trigger_flicker(2.0)
	anomalies_logged += 1


func _trigger_f22_chase() -> void:
	if _triggered.has("floor_22_chase"):
		return
	_triggered["floor_22_chase"] = true
	_chase_active = true

	audio.set_dread(1.0)
	audio.play_2d("static_burst", &"Radio", 0.0)
	postfx_pulse.emit(0.85, 0.22, 0.20, 1.0)
	player.trigger_flicker(12.0)
	_send_radio("floor_22_chase", "CONTROL", "ABORT! ABORT! IT'S COMING DOWN THE SHAFT — WE SEE D-9884'S BEACON AT FLOOR 46 — RUN!!", 6.5, AudioManager.RadioPriority.URGENT)

	# Spawn SCP-087-1 two floors above and begin relentless pursuit down the stairwell!
	var start_pos := stairwell.get_landing_center(StairwellBuilder.FLOOR_CHASE_START - 2) + Vector3(0.0, 1.5, 0.0)
	entity.start_pursuit(start_pos, player, 2.55)
	audio.play_jumpscare("screech")


func _trigger_finale() -> void:
	if _triggered.has("floor_26_finale"):
		return
	_triggered["floor_26_finale"] = true
	_finale_running = true
	_chase_active = false

	# Lock player controls for the scripted 2.8-second climax!
	player.controls_enabled = false
	entity.hide_entity()
	audio.set_dread(1.0)
	audio.play_2d("static_burst", &"Scares", 0.0)
	player.set_forced_blackout(true)
	postfx_pulse.emit(0.75, 0.25, 0.25, 0.9)

	await get_tree().create_timer(0.85).timeout
	if not active:
		return

	# Final devastating SCP-087-1 lunge directly into the camcorder lens!
	entity.trigger_face_flash(player.camera, 1.35, 0.42)
	audio.play_jumpscare("major")
	postfx_pulse.emit(1.0, 0.55, 0.45, 1.35)
	player.add_trauma(1.0)

	await get_tree().create_timer(1.25).timeout
	if not active:
		return

	# Cut to pure VHS signal loss static
	audio.play_2d("static_burst", &"Scares", 1.5)
	postfx_pulse.emit(1.0, 0.0, 1.0, 1.4)
	entity.hide_entity()
	audio.stop_ambience()

	await get_tree().create_timer(1.35).timeout
	active = false
	finale_completed.emit()


func _recover_from_chasm_fall() -> void:
	audio.play_2d("static_burst", &"Scares", -2.0)
	postfx_pulse.emit(0.9, 0.35, 0.4, 0.8)
	var safe := stairwell.get_landing_center(StairwellBuilder.FLOOR_CHASM) + Vector3(0.0, 0.2, 0.0)
	player.global_position = safe
	player.velocity = Vector3.ZERO
	_send_radio("floor_17_fall", "CONTROL", "You nearly went over the ledge! Hug the outer wall to cross Flight 37!", 4.0, AudioManager.RadioPriority.URGENT)


func _on_player_stepped(world_pos: Vector3, _is_wet: bool) -> void:
	if not active or not _mimic_steps_enabled:
		return
	# Eerie delayed wet mimic step behind the player on Floors 11-12!
	var mimic_pos := world_pos + player.global_transform.basis.z * 1.9
	get_tree().create_timer(0.58).timeout.connect(func():
		if active and _mimic_steps_enabled:
			audio.play_footstep(mimic_pos, true, -5.5)
	)


func _on_entity_caught_player() -> void:
	if not active or _finale_running:
		return
	_chase_active = false
	player.controls_enabled = false
	entity.trigger_face_flash(player.camera, 1.15, 0.42)
	audio.play_jumpscare("major")
	postfx_pulse.emit(1.0, 0.55, 0.45, 1.2)
	player.add_trauma(1.0)

	await get_tree().create_timer(1.1).timeout
	audio.play_2d("static_burst", &"Scares", 0.5)
	active = false
	player_caught.emit()


func _on_radio_transmission_started(speaker: String, text: String, duration: float) -> void:
	radio_message.emit(speaker, text, duration)


func _send_radio(
	line_id: String,
	speaker: String,
	text: String,
	duration: float,
	priority: AudioManager.RadioPriority = AudioManager.RadioPriority.NORMAL,
	stale_after_floor: int = -1
) -> void:
	audio.enqueue_radio_transmission(line_id, speaker, text, duration, priority, stale_after_floor)
