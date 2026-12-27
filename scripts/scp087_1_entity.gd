class_name SCP087Entity
extends Node3D

signal caught_player

enum Mode { HIDDEN, WATCHING, LUNGING, PEEK_DROP, FACE_FLASH, PURSUING }

var mode: Mode = Mode.HIDDEN
var _face_mat: ShaderMaterial
var _face_mesh: MeshInstance3D
var _eerie_light: OmniLight3D

var _target: Node3D = null
var _camera_target: Camera3D = null
var _base_pos: Vector3 = Vector3.ZERO
var _lunge_start: Vector3 = Vector3.ZERO
var _lunge_end: Vector3 = Vector3.ZERO
var _timer: float = 0.0
var _duration: float = 0.0
var _hover_time: float = 0.0
var _pursuit_speed: float = 2.65


func _ready() -> void:
	_build_entity_visuals()
	hide_entity()


func _build_entity_visuals() -> void:
	# 1. Sculpted 3D gaunt floating face dish (exact 1:1 UV mapping, zero sphere pinching)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var segs := 20
	var width := 0.50
	var height := 0.68
	var depth := 0.24

	for j in range(segs):
		for i in range(segs):
			var p00 := _eval_face_vertex(float(i) / segs, float(j) / segs, width, height, depth)
			var p10 := _eval_face_vertex(float(i + 1) / segs, float(j) / segs, width, height, depth)
			var p01 := _eval_face_vertex(float(i) / segs, float(j + 1) / segs, width, height, depth)
			var p11 := _eval_face_vertex(float(i + 1) / segs, float(j + 1) / segs, width, height, depth)

			var uv00 := Vector2(float(i) / segs, float(j) / segs)
			var uv10 := Vector2(float(i + 1) / segs, float(j) / segs)
			var uv01 := Vector2(float(i) / segs, float(j + 1) / segs)
			var uv11 := Vector2(float(i + 1) / segs, float(j + 1) / segs)

			# Front-facing (+Z) winding
			st.set_uv(uv00)
			st.add_vertex(p00)
			st.set_uv(uv01)
			st.add_vertex(p01)
			st.set_uv(uv10)
			st.add_vertex(p10)

			st.set_uv(uv10)
			st.add_vertex(p10)
			st.set_uv(uv01)
			st.add_vertex(p01)
			st.set_uv(uv11)
			st.add_vertex(p11)

	st.generate_normals()
	var face_arr_mesh := st.commit()

	var shader := load("res://shaders/entity_face.gdshader") as Shader
	_face_mat = ShaderMaterial.new()
	_face_mat.shader = shader
	_face_mat.set_shader_parameter("face_texture", TextureFactory.create_scp087_1_face_texture())
	_face_mat.set_shader_parameter("tremor_amount", 0.004)
	_face_mat.set_shader_parameter("eerie_glow", 0.30)
	_face_mat.set_shader_parameter("visibility_alpha", 1.0)

	_face_mesh = MeshInstance3D.new()
	_face_mesh.mesh = face_arr_mesh
	_face_mesh.material_override = _face_mat
	add_child(_face_mesh)

	# 2. Pure-black void shroud behind the face so it dissolves into darkness with no body
	var shroud := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.28
	sphere.height = 0.72
	shroud.mesh = sphere
	shroud.scale = Vector3(1.0, 1.0, 0.85)
	shroud.position = Vector3(0.0, 0.0, -0.14)
	var void_mat := StandardMaterial3D.new()
	void_mat.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shroud.material_override = void_mat
	add_child(shroud)

	# 3. Subtle cold self-illumination halo right in front of face
	_eerie_light = OmniLight3D.new()
	_eerie_light.light_color = Color(0.82, 0.86, 0.90)
	_eerie_light.light_energy = 0.24
	_eerie_light.omni_range = 1.9
	_eerie_light.position = Vector3(0.0, 0.04, 0.42)
	add_child(_eerie_light)


func _eval_face_vertex(u_norm: float, v_norm: float, w: float, h: float, d: float) -> Vector3:
	# u_norm in [0..1] (left -> right), v_norm in [0..1] (top -> bottom)
	var u := u_norm * 2.0 - 1.0
	var v := v_norm * 2.0 - 1.0

	# Taper jaw slightly narrower than cranium
	var jaw_taper := 1.0 - maxf(v, 0.0) * 0.28
	var x := u * (w * 0.5) * jaw_taper
	var y := -v * (h * 0.5)

	# Ellipsoidal front projection
	var r2 := clampf(u * u + v * v * 0.85, 0.0, 1.0)
	var z := sqrt(maxf(0.0, 1.0 - r2)) * d

	# Subtle 3D sunken eye socket bowls & hollow cheeks
	var l_eye := sqrt(pow((u + 0.185) / 0.14, 2.0) + pow((v + 0.12) / 0.12, 2.0))
	var r_eye := sqrt(pow((u - 0.185) / 0.14, 2.0) + pow((v + 0.12) / 0.12, 2.0))
	var eye_d := minf(l_eye, r_eye)
	if eye_d < 1.0:
		z -= (1.0 - eye_d * eye_d) * 0.055

	# Subtle nose bridge ridge (no nostrils)
	var nose := exp(-pow(u / 0.065, 2.0) - pow((v + 0.05) / 0.22, 2.0))
	z += nose * 0.032

	return Vector3(x, y, z)


func hide_entity() -> void:
	mode = Mode.HIDDEN
	visible = false
	scale = Vector3.ONE
	if _eerie_light:
		_eerie_light.visible = false


func manifest_watch(pos: Vector3, target_node: Node3D, glow: float = 0.34, entity_scale: float = 1.0) -> void:
	mode = Mode.WATCHING
	_target = target_node
	_base_pos = pos
	global_position = pos
	scale = Vector3.ONE * entity_scale
	visible = true
	_eerie_light.visible = true
	_eerie_light.light_energy = 0.24
	_face_mat.set_shader_parameter("tremor_amount", 0.004)
	_face_mat.set_shader_parameter("eerie_glow", glow)
	_face_target_immediately()


func trigger_lunge(toward_pos: Vector3, duration: float = 0.36) -> void:
	mode = Mode.LUNGING
	_lunge_start = global_position
	_lunge_end = toward_pos
	_timer = 0.0
	_duration = maxf(duration, 0.08)
	visible = true
	_eerie_light.visible = true
	_eerie_light.light_energy = 0.95
	_face_mat.set_shader_parameter("tremor_amount", 0.032)
	_face_mat.set_shader_parameter("eerie_glow", 0.95)


func trigger_peek_drop(duration: float = 0.65) -> void:
	mode = Mode.PEEK_DROP
	_lunge_start = global_position
	_lunge_end = global_position + Vector3(0.0, -3.2, 0.0)
	_timer = 0.0
	_duration = duration
	_face_mat.set_shader_parameter("tremor_amount", 0.020)


func trigger_face_flash(cam: Camera3D, duration: float = 0.72, dist: float = 0.52) -> void:
	mode = Mode.FACE_FLASH
	_camera_target = cam
	_timer = 0.0
	_duration = duration
	scale = Vector3.ONE * 1.18
	visible = true
	_eerie_light.visible = true
	_eerie_light.light_energy = 1.65
	_face_mat.set_shader_parameter("tremor_amount", 0.045)
	_face_mat.set_shader_parameter("eerie_glow", 1.35)
	_snap_to_camera(dist)


func start_pursuit(start_pos: Vector3, target_node: Node3D, move_speed: float = 2.65) -> void:
	mode = Mode.PURSUING
	_target = target_node
	_pursuit_speed = move_speed
	global_position = start_pos
	scale = Vector3.ONE * 1.12
	visible = true
	_eerie_light.visible = true
	_eerie_light.light_energy = 0.62
	_face_mat.set_shader_parameter("tremor_amount", 0.018)
	_face_mat.set_shader_parameter("eerie_glow", 0.78)


func _process(delta: float) -> void:
	if mode == Mode.HIDDEN:
		return

	_hover_time += delta

	match mode:
		Mode.WATCHING:
			global_position = _base_pos + Vector3(
				sin(_hover_time * 1.3) * 0.03,
				sin(_hover_time * 2.1) * 0.055,
				0.0
			)
			_face_target_smooth(delta)

		Mode.LUNGING:
			_timer += delta
			var t := clampf(_timer / _duration, 0.0, 1.0)
			# Violent exponential snap forward
			var ease_t := 1.0 - pow(1.0 - t, 3.0)
			global_position = _lunge_start.lerp(_lunge_end, ease_t)
			_face_target_immediately()
			if t >= 1.0:
				hide_entity()

		Mode.PEEK_DROP:
			_timer += delta
			var t := clampf(_timer / _duration, 0.0, 1.0)
			global_position = _lunge_start.lerp(_lunge_end, t * t)
			_face_target_immediately()
			if t >= 1.0:
				hide_entity()

		Mode.FACE_FLASH:
			_timer += delta
			if is_instance_valid(_camera_target):
				var shake := Vector3(
					randf_range(-0.045, 0.045),
					randf_range(-0.045, 0.045),
					0.0
				)
				_snap_to_camera(0.48)
				global_position += shake
			if _timer >= _duration:
				hide_entity()

		Mode.PURSUING:
			if not is_instance_valid(_target):
				return
			var target_eye := _target.global_position + Vector3(0.0, 1.48, 0.0)
			var to_player := target_eye - global_position
			var dist := to_player.length()

			# Rubber-band slightly if way too far behind so the tension never drops
			var spd := _pursuit_speed
			if dist > 9.0:
				spd = _pursuit_speed * 1.55
			elif dist < 3.0:
				spd = _pursuit_speed * 0.96

			global_position += to_player.normalized() * spd * delta
			global_position.y += sin(_hover_time * 4.2) * 0.008
			_face_target_immediately()

			# Unsettling proximity flicker on glow
			var prox := clampf(1.0 - (dist / 8.0), 0.0, 1.0)
			_face_mat.set_shader_parameter("tremor_amount", lerpf(0.012, 0.036, prox))

			if dist < 1.18:
				mode = Mode.HIDDEN
				caught_player.emit()


func _snap_to_camera(dist: float) -> void:
	if not is_instance_valid(_camera_target):
		return
	var cam_tf := _camera_target.global_transform
	global_position = cam_tf.origin - cam_tf.basis.z * dist
	# Face +Z directly toward the camera lens
	look_at(cam_tf.origin, cam_tf.basis.y)
	rotate_object_local(Vector3.UP, PI)


func _face_target_immediately() -> void:
	if not is_instance_valid(_target):
		return
	var eye := _target.global_position + Vector3(0.0, 1.5, 0.0)
	var delta_v := eye - global_position
	if delta_v.length_squared() > 0.001:
		var up_vec := Vector3.FORWARD if absf(delta_v.normalized().y) > 0.98 else Vector3.UP
		look_at(eye, up_vec)
		# Our sculpted face looks along +Z; look_at aligns -Z, so rotate 180 deg around Y
		rotate_object_local(Vector3.UP, PI)


func _face_target_smooth(delta: float) -> void:
	if not is_instance_valid(_target):
		return
	var eye := _target.global_position + Vector3(0.0, 1.5, 0.0)
	var delta_v := eye - global_position
	if delta_v.length_squared() < 0.001:
		return
	var dir := delta_v.normalized()
	var up_vec := Vector3.FORWARD if absf(dir.y) > 0.98 else Vector3.UP
	var target_basis := Basis.looking_at(-dir, up_vec)
	global_transform.basis = global_transform.basis.slerp(target_basis, clampf(delta * 5.0, 0.0, 1.0))
