class_name PlayerController
extends CharacterBody3D

signal interact_requested(interactable: Interactable)
signal prompt_changed(prompt_text: String)
signal marker_placed(remaining: int)
signal player_stepped(world_pos: Vector3, is_wet: bool)
signal flashlight_toggled(is_on: bool)

const WALK_SPEED: float = 2.35
const SPRINT_SPEED: float = 4.05
const GRAVITY: float = 16.0
const MAX_MARKERS: int = 12

@export var mouse_sensitivity: float = 0.0022

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var flashlight_pivot: Node3D = $Head/FlashlightPivot
@onready var main_beam: SpotLight3D = $Head/FlashlightPivot/MainBeam
@onready var outer_spill: SpotLight3D = $Head/FlashlightPivot/OuterSpill
@onready var ambient_bounce: OmniLight3D = $Head/FlashlightPivot/AmbientBounce
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay
@onready var marker_ray: RayCast3D = $Head/Camera3D/MarkerRay

var controls_enabled: bool = false
var flashlight_on: bool = true
var forced_blackout: bool = false
var stamina: float = 100.0
var markers_left: int = MAX_MARKERS
var markers_placed_count: int = 0

var _pitch: float = 0.0
var _bob_distance: float = 0.0
var _step_accumulator: float = 0.0
var _trauma: float = 0.0
var _flicker_timer: float = 0.0
var _flicker_seed: float = 0.0
var _current_interactable: Interactable = null
var _last_prompt: String = ""
var _base_head_y: float = 1.58
var _base_fov: float = 72.0
var _stumble_vel: Vector3 = Vector3.ZERO
var _mouse_sway: Vector2 = Vector2.ZERO

var audio_manager: AudioManager = null
var stairwell: StairwellBuilder = null


func _ready() -> void:
	floor_max_angle = deg_to_rad(54.0)
	floor_snap_length = 0.42
	_base_head_y = head.position.y
	_setup_dust_particles()
	_apply_flashlight_state()


func reset_state(spawn_pos: Vector3, yaw_rad: float = PI) -> void:
	global_position = spawn_pos
	velocity = Vector3.ZERO
	_stumble_vel = Vector3.ZERO
	rotation = Vector3(0.0, yaw_rad, 0.0)
	_pitch = -0.10
	head.rotation = Vector3(_pitch, 0.0, 0.0)
	stamina = 100.0
	flashlight_on = true
	forced_blackout = false
	_flicker_timer = 0.0
	_trauma = 0.0
	markers_left = MAX_MARKERS
	markers_placed_count = 0
	_apply_flashlight_state()


func _input(event: InputEvent) -> void:
	if not controls_enabled:
		return

	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		rotate_y(-mm.relative.x * mouse_sensitivity)
		_pitch = clampf(_pitch - mm.relative.y * mouse_sensitivity, deg_to_rad(-82.0), deg_to_rad(82.0))
		_mouse_sway.x = clampf(_mouse_sway.x - mm.relative.x * 0.00055, -0.08, 0.08)
		_mouse_sway.y = clampf(_mouse_sway.y - mm.relative.y * 0.00055, -0.06, 0.06)


func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return

	if event.is_action_pressed("toggle_flashlight"):
		if forced_blackout:
			if audio_manager:
				audio_manager.play_2d("flashlight_click", &"Master", -2.0, 0.85)
		else:
			flashlight_on = not flashlight_on
			_apply_flashlight_state()
			flashlight_toggled.emit(flashlight_on)
			if audio_manager:
				audio_manager.play_2d("flashlight_click", &"Master", -3.0, 1.0 if flashlight_on else 0.9)

	if event.is_action_pressed("interact"):
		if is_instance_valid(_current_interactable):
			_current_interactable.trigger_interact()
			interact_requested.emit(_current_interactable)

	if event.is_action_pressed("place_marker"):
		_try_place_marker()


func _physics_process(delta: float) -> void:
	if not controls_enabled:
		_update_flashlight_visuals(delta)
		return

	# Gravity
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	# Horizontal movement
	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var move_dir := (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	var wants_sprint := Input.is_action_pressed("sprint") and input_vec.y < -0.1 and stamina > 4.0
	var is_moving := move_dir.length() > 0.05
	var speed := SPRINT_SPEED if (wants_sprint and is_moving) else WALK_SPEED

	if wants_sprint and is_moving:
		stamina = maxf(0.0, stamina - 26.0 * delta)
	else:
		stamina = minf(100.0, stamina + (17.0 if not is_moving else 9.0) * delta)

	var target_vel := move_dir * speed + _stumble_vel
	_stumble_vel = _stumble_vel.move_toward(Vector3.ZERO, 12.0 * delta)

	velocity.x = move_toward(velocity.x, target_vel.x, 16.0 * delta)
	velocity.z = move_toward(velocity.z, target_vel.z, 16.0 * delta)

	move_and_slide()

	# Footstep cadence & headbob
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.25:
		var step_dist := horiz_speed * delta
		_bob_distance += step_dist
		_step_accumulator += step_dist
		var stride := 1.48 if wants_sprint else 1.28
		if _step_accumulator >= stride:
			_step_accumulator -= stride
			var wet := stairwell != null and stairwell.is_near_wet_zone(global_position)
			if audio_manager:
				audio_manager.play_footstep(global_position, wet, -4.5 if wants_sprint else -7.5)
			player_stepped.emit(global_position, wet)

		var bob_freq := 3.4 if wants_sprint else 2.6
		var bob_amp := 0.055 if wants_sprint else 0.034
		head.position.y = lerpf(head.position.y, _base_head_y + sin(_bob_distance * bob_freq) * bob_amp, 12.0 * delta)
		head.position.x = lerpf(head.position.x, cos(_bob_distance * bob_freq * 0.5) * bob_amp * 0.55, 10.0 * delta)
	else:
		head.position.y = lerpf(head.position.y, _base_head_y, 8.0 * delta)
		head.position.x = lerpf(head.position.x, 0.0, 8.0 * delta)

	# Subtle strafe roll + trauma camera shake
	_trauma = maxf(0.0, _trauma - delta * 1.45)
	var shake := _trauma * _trauma
	var shake_x := randf_range(-1.0, 1.0) * shake * 0.09
	var shake_y := randf_range(-1.0, 1.0) * shake * 0.09
	var shake_z := randf_range(-1.0, 1.0) * shake * 0.14
	var target_roll := -input_vec.x * 0.022

	head.rotation.x = _pitch + shake_x
	head.rotation.y = shake_y
	head.rotation.z = lerpf(head.rotation.z, target_roll, 8.0 * delta) + shake_z

	# Camcorder zoom
	var target_fov := 42.0 if Input.is_action_pressed("zoom_camera") else _base_fov
	camera.fov = lerpf(camera.fov, target_fov, 10.0 * delta)

	# Handheld flashlight sway lag
	_mouse_sway = _mouse_sway.lerp(Vector2.ZERO, 9.0 * delta)
	flashlight_pivot.rotation.y = lerpf(flashlight_pivot.rotation.y, _mouse_sway.x, 12.0 * delta)
	flashlight_pivot.rotation.x = lerpf(flashlight_pivot.rotation.x, _mouse_sway.y, 12.0 * delta)

	_update_flashlight_visuals(delta)
	_update_interaction_ray()


func _update_flashlight_visuals(delta: float) -> void:
	if forced_blackout or not flashlight_on:
		main_beam.light_energy = 0.0
		outer_spill.light_energy = 0.0
		ambient_bounce.light_energy = 0.0
		return

	var factor := 1.0
	if _flicker_timer > 0.0:
		_flicker_timer -= delta
		_flicker_seed += delta * 45.0
		var wave := sin(_flicker_seed) * cos(_flicker_seed * 0.37)
		factor = 0.12 if wave < -0.15 else (0.55 if wave < 0.3 else 1.05)

	main_beam.light_energy = 4.8 * factor
	outer_spill.light_energy = 1.15 * factor
	ambient_bounce.light_energy = 0.13 * factor


func _apply_flashlight_state() -> void:
	var active := flashlight_on and not forced_blackout
	main_beam.visible = active
	outer_spill.visible = active
	ambient_bounce.visible = active


func _update_interaction_ray() -> void:
	_current_interactable = null
	var next_prompt := ""
	if interact_ray.is_colliding():
		var col := interact_ray.get_collider()
		if col is Interactable:
			var inter := col as Interactable
			var p := inter.get_prompt()
			if not p.is_empty():
				_current_interactable = inter
				next_prompt = p

	if next_prompt != _last_prompt:
		_last_prompt = next_prompt
		prompt_changed.emit(next_prompt)


func _try_place_marker() -> void:
	if markers_left <= 0 or stairwell == null:
		return
	if marker_ray.is_colliding():
		var hit_pos := marker_ray.get_collision_point()
		var hit_norm := marker_ray.get_collision_normal()
		stairwell.spawn_led_marker(hit_pos, hit_norm, false)
		markers_left -= 1
		markers_placed_count += 1
		marker_placed.emit(markers_left)
		if audio_manager:
			audio_manager.play_3d("marker_snap", hit_pos, &"Stairwell", -3.0)


# ---------------------------------------------------------------------------
# Director FX Hooks
# ---------------------------------------------------------------------------
func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func stumble_back(strength: float = 3.2) -> void:
	var back_dir := transform.basis.z
	back_dir.y = 0.0
	_stumble_vel = back_dir.normalized() * strength
	add_trauma(0.75)


func trigger_flicker(duration: float = 1.8) -> void:
	_flicker_timer = maxf(_flicker_timer, duration)


func set_forced_blackout(active: bool, silent: bool = false) -> void:
	forced_blackout = active
	_apply_flashlight_state()
	if not silent and audio_manager:
		audio_manager.play_2d("flashlight_click", &"Master", -1.5, 0.78 if active else 1.05)


func get_look_direction() -> Vector3:
	return -camera.global_transform.basis.z


func is_looking_at(world_pos: Vector3, min_dot: float = 0.65) -> bool:
	var to_target := (world_pos - camera.global_position).normalized()
	return get_look_direction().dot(to_target) >= min_dot


func _setup_dust_particles() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "DustMotes"
	particles.amount = 48
	particles.lifetime = 5.5
	particles.preprocess = 2.0
	particles.visibility_aabb = AABB(Vector3(-4, -3, -4), Vector3(8, 6, 8))

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(2.8, 2.2, 2.8)
	pmat.gravity = Vector3(0.0, -0.04, 0.0)
	pmat.initial_velocity_min = 0.02
	pmat.initial_velocity_max = 0.08
	pmat.scale_min = 0.5
	pmat.scale_max = 1.2
	particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.028, 0.028)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.68, 0.70, 0.66, 0.32)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	quad.material = dmat
	particles.draw_pass_1 = quad
	particles.position = Vector3(0.0, 1.3, 0.0)
	add_child(particles)
