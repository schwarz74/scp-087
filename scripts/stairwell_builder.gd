class_name StairwellBuilder
extends Node3D

const TOTAL_FLIGHTS: int = 46

# Curated narrative & anomaly floor indices (preserving even=North / odd=South landing parity)
const FLOOR_LAMP_DARKNESS: int = 3
const FLOOR_CRYING_START: int = 6
const FLOOR_DEAD_LED: int = 9          # Odd (South wall)
const FLOOR_TELEMETRY_FLAT: int = 12
const FLOOR_SHAFT_GLIMPSE: int = 14
const FLOOR_NOTE_D9035: int = 16       # Even (North wall/landing)
const FLOOR_FLICKER_DREAD: int = 19
const FLOOR_FIRST_ENCOUNTER: int = 20  # Even (gouged step on Flight 20, entity at bottom / Landing 21)
const FLOOR_MARKERS_CORRUPT: int = 24  # Even (residue puddle)
const FLOOR_MIMIC_STEPS: int = 27      # Odd (residue puddle)
const FLOOR_D9884_GEAR: int = 30       # Even (North landing flashlight & blanket)
const FLOOR_BEHIND_FALLBACK: int = 31
const FLOOR_REPEAT_ANOMALY: int = 33   # Odd (stencil anomalously repeats "32")
const FLOOR_BLACKOUT_PEEK: int = 35
const FLOOR_CHASM: int = 37            # Odd (collapsed East flight, outer wall ledge)
const FLOOR_VOICE_ABOVE: int = 39      # Odd (stencil "087")
const FLOOR_CORNER_AMBUSH: int = 40    # Even (residue puddle)
const FLOOR_CHECKPOINT: int = 41       # Odd (stencil "??", faces North toward Flight 41->42)
const FLOOR_CHASE_START: int = 42      # Even (4-flight sprint chase to Floor 46)
const FLOOR_RUN_STENCIL: int = 44      # Even (stencil "RUN")

const STEPS_PER_FLIGHT: int = 13
const STEP_RISE: float = 0.22
const STEP_RUN: float = 0.30
const FLIGHT_DROP: float = STEPS_PER_FLIGHT * STEP_RISE # 2.86 m
const STAIR_LENGTH: float = STEPS_PER_FLIGHT * STEP_RUN # 3.90 m

const LANE_WIDTH: float = 2.2
const SHAFT_GAP: float = 1.0
const INNER_HALF_W: float = (LANE_WIDTH * 2.0 + SHAFT_GAP) * 0.5 # 2.7 m

const STAIR_Z_NORTH: float = -2.0
const STAIR_Z_SOUTH: float = 1.9
const NORTH_Z_MIN: float = -4.6
const SOUTH_Z_MAX: float = 4.5
const LANDING_DEPTH: float = 2.6

var entrance_light: OmniLight3D
var entrance_tube_mat: StandardMaterial3D
var d9884_flashlight: SpotLight3D
var d9884_camcorder_led: OmniLight3D
var wet_zones: Array[Vector3] = []
var interactables: Array[Interactable] = []
var player_markers_root: Node3D
var corrupted_markers: Array[Node3D] = []

var _wall_mat: StandardMaterial3D
var _floor_mat: StandardMaterial3D
var _floor_dark_mat: StandardMaterial3D
var _step_mat: StandardMaterial3D
var _metal_mat: StandardMaterial3D
var _door_mat: StandardMaterial3D
var _residue_mat: StandardMaterial3D
var _flicker_time: float = 0.0


func build_stairwell() -> void:
	# Clear previous build if restarting
	for child in get_children():
		child.queue_free()
	wet_zones.clear()
	interactables.clear()
	corrupted_markers.clear()

	_wall_mat = TextureFactory.create_concrete_wall_material(0)
	_floor_mat = TextureFactory.create_concrete_floor_material(false)
	_floor_dark_mat = TextureFactory.create_concrete_floor_material(true)
	_step_mat = TextureFactory.create_step_material()
	_metal_mat = TextureFactory.create_rusted_metal_material()
	_door_mat = TextureFactory.create_steel_door_material()
	_residue_mat = TextureFactory.create_residue_material()

	player_markers_root = Node3D.new()
	player_markers_root.name = "PlayerMarkers"
	add_child(player_markers_root)

	_build_outer_enclosure()
	_build_entrance_room()

	for k in range(TOTAL_FLIGHTS + 1):
		_build_landing(k)
		if k < TOTAL_FLIGHTS:
			_build_flight(k)

	_build_lore_props_and_anomalies()


func _process(delta: float) -> void:
	_flicker_time += delta
	# Sickly flickering entrance tube
	if is_instance_valid(entrance_light):
		var f := 0.88 + 0.12 * sin(_flicker_time * 37.0)
		if fmod(_flicker_time, 3.7) > 3.55:
			f = 0.18
		entrance_light.light_energy = 1.65 * f
		if is_instance_valid(entrance_tube_mat):
			entrance_tube_mat.emission_energy_multiplier = 2.4 * f

	# Dying sputter of D-9884's dropped flashlight on FLOOR_D9884_GEAR
	if is_instance_valid(d9884_flashlight):
		var s := 0.65 + 0.35 * sin(_flicker_time * 19.0) * cos(_flicker_time * 7.3)
		if fmod(_flicker_time + 1.1, 2.3) > 2.08:
			s = 0.05
		d9884_flashlight.light_energy = 2.4 * clampf(s, 0.05, 1.0)

	# Blinking REC LED on D-9884's camcorder at Finale landing
	if is_instance_valid(d9884_camcorder_led):
		d9884_camcorder_led.light_energy = 1.8 if fmod(_flicker_time, 1.0) < 0.5 else 0.05


# ---------------------------------------------------------------------------
# Spatial Query Helpers (used by Director, Entity, Player)
# ---------------------------------------------------------------------------
func get_landing_y(floor_idx: int) -> float:
	return -float(floor_idx) * FLIGHT_DROP


func get_landing_center(floor_idx: int) -> Vector3:
	var y := get_landing_y(floor_idx)
	var z := -3.3 if (floor_idx % 2 == 0) else 3.2
	return Vector3(0.0, y, z)


func get_flight_midpoint(floor_idx: int) -> Vector3:
	var y := (get_landing_y(floor_idx) + get_landing_y(floor_idx + 1)) * 0.5
	var x := -1.6 if (floor_idx % 2 == 0) else 1.6
	return Vector3(x, y, -0.05)


func get_railing_peek_pos(floor_idx: int) -> Vector3:
	var y := get_landing_y(floor_idx) + 1.25
	var z := (STAIR_Z_NORTH + 0.45) if (floor_idx % 2 == 0) else (STAIR_Z_SOUTH - 0.45)
	return Vector3(0.0, y, z)


func get_floor_for_y(y: float) -> int:
	return clampi(int(roundf(-y / FLIGHT_DROP)), 0, TOTAL_FLIGHTS)


func is_near_wet_zone(pos: Vector3) -> bool:
	for wz in wet_zones:
		if absf(pos.y - wz.y) < 0.9 and Vector2(pos.x - wz.x, pos.z - wz.z).length() < 1.35:
			return true
	return false


# ---------------------------------------------------------------------------
# Outer Concrete Shaft Walls & Conduit Pipes
# ---------------------------------------------------------------------------
func _build_outer_enclosure() -> void:
	var top_y := 3.6
	var bottom_y := get_landing_y(TOTAL_FLIGHTS) - 24.0
	var total_h := top_y - bottom_y
	var mid_y := (top_y + bottom_y) * 0.5
	var wall_t := 0.5
	var full_z := SOUTH_Z_MAX - NORTH_Z_MIN + wall_t * 2.0
	var full_x := INNER_HALF_W * 2.0 + wall_t * 2.0

	# West & East outer walls
	_add_static_box(Vector3(-INNER_HALF_W - wall_t * 0.5, mid_y, -0.05), Vector3(wall_t, total_h, full_z), _wall_mat)
	_add_static_box(Vector3(INNER_HALF_W + wall_t * 0.5, mid_y, -0.05), Vector3(wall_t, total_h, full_z), _wall_mat)
	# North & South outer walls
	_add_static_box(Vector3(0.0, mid_y, NORTH_Z_MIN - wall_t * 0.5), Vector3(full_x, total_h, wall_t), _wall_mat)
	_add_static_box(Vector3(0.0, mid_y, SOUTH_Z_MAX + wall_t * 0.5), Vector3(full_x, total_h, wall_t), _wall_mat)
	# Top concrete ceiling above Floor 0
	_add_static_box(Vector3(0.0, top_y, -0.05), Vector3(full_x, 0.5, full_z), _floor_dark_mat)

	# Rusted vertical industrial conduit pipes along the 4 inner corners
	var pipe_corners: Array[Vector2] = [
		Vector2(-INNER_HALF_W + 0.14, NORTH_Z_MIN + 0.14),
		Vector2(INNER_HALF_W - 0.14, NORTH_Z_MIN + 0.14),
		Vector2(-INNER_HALF_W + 0.14, SOUTH_Z_MAX - 0.14),
		Vector2(INNER_HALF_W - 0.14, SOUTH_Z_MAX - 0.14),
	]
	for pc: Vector2 in pipe_corners:
		var pipe := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.055
		cyl.bottom_radius = 0.055
		cyl.height = total_h
		cyl.radial_segments = 8
		pipe.mesh = cyl
		pipe.material_override = _metal_mat
		pipe.position = Vector3(pc.x, mid_y, pc.y)
		add_child(pipe)


# ---------------------------------------------------------------------------
# Entrance Vestibule (Floor 00): Electro-Locked Steel Door + Flickering Tube
# ---------------------------------------------------------------------------
func _build_entrance_room() -> void:
	# Heavy steel access door embedded on North wall at Floor 0
	var door_pos := Vector3(0.0, 1.15, NORTH_Z_MIN + 0.06)
	var door_mesh := MeshInstance3D.new()
	var dbox := BoxMesh.new()
	dbox.size = Vector3(1.25, 2.3, 0.12)
	door_mesh.mesh = dbox
	door_mesh.material_override = _door_mat
	door_mesh.position = door_pos
	add_child(door_mesh)

	# Steel door frame trim
	_add_visual_box(Vector3(-0.68, 1.15, NORTH_Z_MIN + 0.09), Vector3(0.12, 2.42, 0.16), _metal_mat)
	_add_visual_box(Vector3(0.68, 1.15, NORTH_Z_MIN + 0.09), Vector3(0.12, 2.42, 0.16), _metal_mat)
	_add_visual_box(Vector3(0.0, 2.35, NORTH_Z_MIN + 0.09), Vector3(1.48, 0.12, 0.16), _metal_mat)

	# Electro-lock keycard box with glowing red LED
	_add_visual_box(Vector3(0.88, 1.32, NORTH_Z_MIN + 0.06), Vector3(0.14, 0.22, 0.08), _metal_mat)
	var led_mat := StandardMaterial3D.new()
	led_mat.albedo_color = Color(0.95, 0.12, 0.08)
	led_mat.emission_enabled = true
	led_mat.emission = Color(1.0, 0.12, 0.08)
	led_mat.emission_energy_multiplier = 3.2
	_add_visual_box(Vector3(0.88, 1.36, NORTH_Z_MIN + 0.11), Vector3(0.04, 0.04, 0.02), led_mat)

	var lock_glow := OmniLight3D.new()
	lock_glow.light_color = Color(1.0, 0.15, 0.1)
	lock_glow.light_energy = 0.55
	lock_glow.omni_range = 1.6
	lock_glow.position = Vector3(0.88, 1.36, NORTH_Z_MIN + 0.22)
	add_child(lock_glow)

	# Interactable on the steel door
	_add_interactable(
		"entrance_door",
		Vector3(0.0, 1.2, NORTH_Z_MIN + 0.2),
		Vector3(1.3, 2.2, 0.3),
		"[E] Test Steel Door",
		"ACCESS DOOR // SCP-087",
		"Reinforced industrial steel door with electro-release lock.\n\nThe red indicator is solid. Control has sealed the lock from outside until Exploration IV telemetry is complete.\n\nOnly way is down."
	)

	# Flickering sickly overhead fluorescent tube above Floor 0 landing
	entrance_tube_mat = StandardMaterial3D.new()
	entrance_tube_mat.albedo_color = Color(0.84, 0.94, 0.86)
	entrance_tube_mat.emission_enabled = true
	entrance_tube_mat.emission = Color(0.75, 0.92, 0.78)
	entrance_tube_mat.emission_energy_multiplier = 2.4
	_add_visual_box(Vector3(0.0, 3.28, -3.2), Vector3(1.35, 0.07, 0.14), entrance_tube_mat)
	_add_visual_box(Vector3(0.0, 3.34, -3.2), Vector3(1.45, 0.08, 0.22), _metal_mat)

	entrance_light = OmniLight3D.new()
	entrance_light.light_color = Color(0.76, 0.88, 0.78)
	entrance_light.light_energy = 1.65
	entrance_light.omni_range = 7.2
	entrance_light.omni_attenuation = 1.6
	entrance_light.shadow_enabled = true
	entrance_light.position = Vector3(0.0, 3.05, -3.1)
	add_child(entrance_light)


# ---------------------------------------------------------------------------
# Concrete Landings (00 .. TOTAL_FLIGHTS)
# ---------------------------------------------------------------------------
func _build_landing(k: int) -> void:
	var y := get_landing_y(k)
	var is_north := (k % 2 == 0)
	var z_center := -3.3 if is_north else 3.2
	var slab_h := 0.34
	var mat := _floor_dark_mat if k >= FLOOR_MARKERS_CORRUPT else _floor_mat

	if k == TOTAL_FLIGHTS:
		# Finale Landing: East arrival side is solid; West half is shattered into the pitch-black abyss
		_add_static_box(Vector3(1.15, y - slab_h * 0.5, z_center), Vector3(3.1, slab_h, LANDING_DEPTH), _floor_dark_mat)
		_add_static_box(Vector3(-1.55, y - slab_h * 0.5, z_center - 0.65), Vector3(2.3, slab_h, 1.3), _floor_dark_mat)
		# Jagged broken concrete edge slabs overhanging the abyss
		_add_visual_box(Vector3(-0.55, y - 0.16, z_center + 0.15), Vector3(0.7, 0.26, 0.7), _floor_dark_mat)
		_add_visual_box(Vector3(-1.25, y - 0.22, z_center + 0.05), Vector3(0.55, 0.20, 0.55), _floor_dark_mat)
		# Invisible edge curb so player reaches the camcorder safely before the climax triggers
		var curb := StaticBody3D.new()
		var cshape := CollisionShape3D.new()
		var cbox := BoxShape3D.new()
		cbox.size = Vector3(2.3, 1.4, 0.15)
		cshape.shape = cbox
		curb.add_child(cshape)
		curb.position = Vector3(-1.55, y + 0.7, z_center + 0.05)
		add_child(curb)
	else:
		_add_static_box(Vector3(0.0, y - slab_h * 0.5, z_center), Vector3(INNER_HALF_W * 2.0, slab_h, LANDING_DEPTH), mat)

	# Railing guarding the central shaft gap on each landing
	var rail_z := (STAIR_Z_NORTH + 0.04) if is_north else (STAIR_Z_SOUTH - 0.04)
	_build_horizontal_railing(Vector3(-0.5, y, rail_z), Vector3(0.5, y, rail_z))
	# On Floor 0, also block off the East side (no stairs go UP from Floor 0!)
	if k == 0:
		_build_horizontal_railing(Vector3(0.5, y, rail_z), Vector3(INNER_HALF_W, y, rail_z))

	# Stenciled floor number on the landing wall directly facing the descending player
	var label_str := "%02d" % k
	var anomalous := false
	if k == FLOOR_REPEAT_ANOMALY:
		label_str = "%02d" % (FLOOR_REPEAT_ANOMALY - 1)
		anomalous = true
	elif k == FLOOR_VOICE_ABOVE:
		label_str = "087"
		anomalous = true
	elif k == FLOOR_CHECKPOINT:
		label_str = "??"
		anomalous = true
	elif k == FLOOR_RUN_STENCIL:
		label_str = "RUN"
		anomalous = true

	var wall_z := (NORTH_Z_MIN + 0.02) if is_north else (SOUTH_Z_MAX - 0.02)
	var sign_x := 1.45 if is_north else -1.45
	if k == 0:
		sign_x = -1.65
	_add_wall_decal(
		Vector3(sign_x, y + 1.55, wall_z),
		Vector2(1.15, 0.58),
		0.0 if is_north else PI,
		TextureFactory.create_stencil_material(label_str, anomalous)
	)


# ---------------------------------------------------------------------------
# Descending Flights (13 visual concrete steps + smooth sloped ramp collider)
# ---------------------------------------------------------------------------
func _build_flight(k: int) -> void:
	var y_top := get_landing_y(k)
	var y_bot := get_landing_y(k + 1)
	var is_even := (k % 2 == 0)
	var lane_x := -1.6 if is_even else 1.6
	var is_chasm_flight := (k == FLOOR_CHASM)

	# 1. Visual 13 concrete steps
	for s in range(STEPS_PER_FLIGHT):
		var step_top_y := y_top - float(s) * STEP_RISE
		var step_z: float
		if is_even:
			step_z = STAIR_Z_NORTH + (float(s) + 0.5) * STEP_RUN
		else:
			step_z = STAIR_Z_SOUTH - (float(s) + 0.5) * STEP_RUN

		var step_h := STEP_RISE + 0.16
		var step_y := step_top_y - step_h * 0.5

		# Collapsed Chasm Flight (Exploration III): inner half of steps 4..8 collapsed into the abyss!
		if is_chasm_flight and s >= 4 and s <= 8:
			# Narrow 1.15m ledge clinging to the outer East wall (x in [1.55 .. 2.70])
			_add_visual_box(Vector3(2.125, step_y, step_z), Vector3(1.15, step_h, STEP_RUN + 0.02), _floor_dark_mat)
			# Jagged rusted rebar rods sticking out over the broken chasm
			if s % 2 == 0:
				_add_visual_box(Vector3(1.42, step_top_y - 0.06, step_z), Vector3(0.45, 0.03, 0.03), _metal_mat)
			continue

		# First Encounter Flight Step 6: Exploration II gouged step!
		if k == FLOOR_FIRST_ENCOUNTER and s == 6:
			_add_visual_box(Vector3(lane_x - 0.55, step_y, step_z), Vector3(1.05, step_h, STEP_RUN + 0.02), _step_mat)
			_add_visual_box(Vector3(lane_x + 0.65, step_y, step_z), Vector3(0.85, step_h, STEP_RUN + 0.02), _step_mat)
			_add_visual_box(Vector3(lane_x + 0.08, step_y - 0.07, step_z), Vector3(0.35, step_h - 0.08, STEP_RUN), _floor_dark_mat)
			continue

		_add_visual_box(Vector3(lane_x, step_y, step_z), Vector3(LANE_WIDTH, step_h, STEP_RUN + 0.02), _step_mat)

	# 2. Solid sloped concrete underside + smooth ramp collider
	var slope_len := sqrt(STAIR_LENGTH * STAIR_LENGTH + FLIGHT_DROP * FLIGHT_DROP)
	var slope_angle := atan2(FLIGHT_DROP, STAIR_LENGTH)
	var mid_y := (y_top + y_bot) * 0.5
	var mid_z := (STAIR_Z_NORTH + STAIR_Z_SOUTH) * 0.5
	var thickness := 0.34

	var rot_x := slope_angle if is_even else -slope_angle
	# Top normal of rotated ramp box
	var normal := Vector3(0.0, cos(rot_x), sin(rot_x))
	# Shift ramp center along -normal by half thickness + tiny step tread offset so feet ride cleanly on step noses
	var ramp_offset := -normal * (thickness * 0.5 + 0.06)

	if is_chasm_flight:
		# Split collider so the collapsed inner half is actually open, while outer 1.2m ledge is solid!
		var upper_seg_len := slope_len * 0.31
		var lower_seg_len := slope_len * 0.31
		# Upper solid steps (0..3)
		var dir_vec := Vector3(0.0, -FLIGHT_DROP, -STAIR_LENGTH).normalized()
		var p_start := Vector3(lane_x, y_top, STAIR_Z_SOUTH)
		_add_sloped_box(p_start + dir_vec * (upper_seg_len * 0.5) + ramp_offset, Vector3(LANE_WIDTH, thickness, upper_seg_len), rot_x, _floor_dark_mat, true)
		# Lower solid steps (9..12)
		var p_end := Vector3(lane_x, y_bot, STAIR_Z_NORTH)
		_add_sloped_box(p_end - dir_vec * (lower_seg_len * 0.5) + ramp_offset, Vector3(LANE_WIDTH, thickness, lower_seg_len), rot_x, _floor_dark_mat, true)
		# Walkable outer ledge spanning the chasm (x in [1.50 .. 2.70])
		_add_sloped_box(Vector3(2.10, mid_y, mid_z) + ramp_offset, Vector3(1.20, thickness, slope_len + 0.08), rot_x, _floor_dark_mat, true)
	else:
		_add_sloped_box(Vector3(lane_x, mid_y, mid_z) + ramp_offset, Vector3(LANE_WIDTH, thickness, slope_len + 0.08), rot_x, _floor_dark_mat, true)

	# 3. Inner sloped rusted pipe railing along the abyss shaft
	var rail_x := -0.52 if is_even else 0.52
	var start_p := Vector3(rail_x, y_top, STAIR_Z_NORTH if is_even else STAIR_Z_SOUTH)
	var end_p := Vector3(rail_x, y_bot, STAIR_Z_SOUTH if is_even else STAIR_Z_NORTH)
	_build_sloped_railing(start_p, end_p, not is_chasm_flight)


func _build_horizontal_railing(p0: Vector3, p1: Vector3) -> void:
	var mid := (p0 + p1) * 0.5
	var length := p0.distance_to(p1)
	var dir := (p1 - p0).normalized()
	var yaw := atan2(dir.x, dir.z)

	for h: float in [1.02, 0.52]:
		var bar := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(0.055, 0.055, length + 0.04)
		bar.mesh = bmesh
		bar.material_override = _metal_mat
		bar.position = Vector3(mid.x, mid.y + h, mid.z)
		bar.rotation.y = yaw
		add_child(bar)

	# Posts at ends
	for p: Vector3 in [p0, p1]:
		_add_visual_box(Vector3(p.x, p.y + 0.52, p.z), Vector3(0.06, 1.04, 0.06), _metal_mat)

	# Invisible railing collider so player can lean up and peer down safely
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.12, 1.15, length + 0.08)
	col.shape = shape
	body.add_child(col)
	body.position = Vector3(mid.x, mid.y + 0.58, mid.z)
	body.rotation.y = yaw
	add_child(body)


func _build_sloped_railing(p_top: Vector3, p_bot: Vector3, include_mid_posts: bool = true) -> void:
	var mid := (p_top + p_bot) * 0.5
	var span := p_bot - p_top
	var length := span.length()
	var going_south := span.z > 0.0
	var angle_x := atan2(absf(span.y), absf(span.z))
	var rot_x := angle_x if going_south else -angle_x

	# Top & middle sloped rails
	for h: float in [1.02, 0.52]:
		var rail := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(0.055, 0.055, length)
		rail.mesh = bmesh
		rail.material_override = _metal_mat
		rail.position = Vector3(mid.x, mid.y + h, mid.z)
		rail.rotation.x = rot_x
		add_child(rail)

	# Support posts
	var post_ts: Array[float]
	if include_mid_posts:
		post_ts = [0.0, 0.33, 0.66, 1.0]
	else:
		post_ts = [0.0, 1.0]
	for t: float in post_ts:
		var pp: Vector3 = p_top.lerp(p_bot, t)
		_add_visual_box(Vector3(pp.x, pp.y + 0.52, pp.z), Vector3(0.055, 1.04, 0.055), _metal_mat)

	# Sloped invisible safety collider along handrail
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.12, 1.18, length)
	col.shape = shape
	body.add_child(col)
	body.position = Vector3(mid.x, mid.y + 0.58, mid.z)
	body.rotation.x = rot_x
	add_child(body)


# ---------------------------------------------------------------------------
# Lore Props, Anomalies & Interactive Remnants (Explorations I - IV)
# ---------------------------------------------------------------------------
func _build_lore_props_and_anomalies() -> void:
	# Exploration II Dead Adhesive LED Strip + dark viscous residue (Odd South landing)
	var y_led := get_landing_y(FLOOR_DEAD_LED)
	_add_wall_decal(Vector3(0.35, y_led + 1.35, SOUTH_Z_MAX - 0.02), Vector2(0.85, 0.85), PI, _residue_mat)
	_add_visual_box(Vector3(0.35, y_led + 1.42, SOUTH_Z_MAX - 0.04), Vector3(0.18, 0.06, 0.03), _metal_mat)
	_add_interactable(
		"dead_led_f3",
		Vector3(0.35, y_led + 1.42, SOUTH_Z_MAX - 0.12),
		Vector3(0.55, 0.55, 0.35),
		"[E] Examine Dead LED Marker",
		"EXPLORATION II REMNANT (D-9035)",
		"An adhesive battery-powered LED marker from Exploration II.\n\nThe housing is crushed and coated in a foul, oily black residue that smells faintly of rusted iron and stagnant basement water.\n\nThe other 99 markers are nowhere to be seen."
	)

	# Scratched warning & D-9035's dropped field notebook (Even North landing)
	var y_note := get_landing_y(FLOOR_NOTE_D9035)
	_add_wall_decal(
		Vector3(-0.35, y_note + 1.65, NORTH_Z_MIN + 0.02),
		Vector2(2.3, 0.55),
		0.0,
		TextureFactory.create_stencil_material("DONT LOOK DOWN", true)
	)
	var note_mat := StandardMaterial3D.new()
	note_mat.albedo_color = Color(0.76, 0.72, 0.60)
	note_mat.roughness = 0.96
	_add_visual_box(Vector3(-0.85, y_note + 0.03, -3.55), Vector3(0.28, 0.03, 0.36), note_mat)
	_add_interactable(
		"note_d9035_f6",
		Vector3(-0.85, y_note + 0.14, -3.55),
		Vector3(0.55, 0.35, 0.55),
		"[E] Read Torn Field Log",
		"TORN FIELD NOTE // D-9035",
		"\"Counted 14 flights. The crying never gets louder.\nAlways 200 meters down. Always.\n\nI stuck the green lights every landing so I could see behind me.\nWhen I looked up the shaft they were already gone.\n\nIT HAS NO MOUTH. IT DOESN'T BLINK.\""
	)

	# Viscous black anomalous residue puddles + wall drips
	var residue_floors: Array[int] = [FLOOR_MARKERS_CORRUPT, FLOOR_MIMIC_STEPS, FLOOR_REPEAT_ANOMALY, FLOOR_CORNER_AMBUSH]
	for fl: int in residue_floors:
		var yf: float = get_landing_y(fl)
		var is_even_fl: bool = (fl % 2 == 0)
		var zc: float = -3.3 if is_even_fl else 3.2
		_add_floor_decal(Vector3(0.2, yf + 0.015, zc), Vector2(1.8, 1.8), _residue_mat)
		wet_zones.append(Vector3(0.2, yf, zc))
		var wz: float = (NORTH_Z_MIN + 0.02) if is_even_fl else (SOUTH_Z_MAX - 0.02)
		_add_wall_decal(Vector3(-0.9, yf + 1.25, wz), Vector2(1.2, 1.4), 0.0 if is_even_fl else PI, _residue_mat)

	# D-9884's sputtering floodlight & torn silver thermal blanket (Even North landing)
	var y_gear := get_landing_y(FLOOR_D9884_GEAR)
	var blanket_mat := StandardMaterial3D.new()
	blanket_mat.albedo_color = Color(0.62, 0.65, 0.68)
	blanket_mat.metallic = 0.78
	blanket_mat.roughness = 0.32
	_add_visual_box(Vector3(0.95, y_gear + 0.02, -3.65), Vector3(0.95, 0.025, 0.72), blanket_mat)

	# Dropped floodlight body
	var lamp_body := MeshInstance3D.new()
	var lcyl := CylinderMesh.new()
	lcyl.top_radius = 0.075
	lcyl.bottom_radius = 0.06
	lcyl.height = 0.34
	lamp_body.mesh = lcyl
	lamp_body.material_override = _metal_mat
	lamp_body.position = Vector3(0.45, y_gear + 0.075, -3.35)
	lamp_body.rotation = Vector3(0.0, 0.65, PI * 0.5)
	add_child(lamp_body)

	d9884_flashlight = SpotLight3D.new()
	d9884_flashlight.light_color = Color(0.95, 0.90, 0.72)
	d9884_flashlight.light_energy = 2.4
	d9884_flashlight.spot_range = 7.5
	d9884_flashlight.spot_angle = 32.0
	d9884_flashlight.shadow_enabled = true
	d9884_flashlight.position = Vector3(0.32, y_gear + 0.10, -3.32)
	d9884_flashlight.basis = Basis.looking_at(Vector3(-2.6, y_gear + 0.6, -4.1) - d9884_flashlight.position, Vector3.UP)
	add_child(d9884_flashlight)

	_add_interactable(
		"d9884_gear_f12",
		Vector3(0.65, y_gear + 0.2, -3.45),
		Vector3(1.1, 0.55, 1.0),
		"[E] Inspect D-9884's Equipment",
		"EXPLORATION III GEAR // D-9884",
		"A crushed 75-watt Foundation floodlight and torn thermal blanket.\n\nThe lens is cracked inward. Scratched into the aluminum casing with fingernails:\n\n\"IT FOLLOWED ME UP. I HAD TO GO DOWN.\""
	)

	# Anomalous crimson LED markers already placed ahead of the player leading into the chase!
	var corrupted_floors: Array[int] = [FLOOR_VOICE_ABOVE, FLOOR_CORNER_AMBUSH, FLOOR_CHECKPOINT]
	for fl: int in corrupted_floors:
		var yf: float = get_landing_y(fl)
		var is_n: bool = (fl % 2 == 0)
		var wz: float = (NORTH_Z_MIN + 0.05) if is_n else (SOUTH_Z_MAX - 0.05)
		var cm := spawn_led_marker(Vector3(-0.35 if is_n else 0.35, yf + 1.38, wz), Vector3(0, 0, 1 if is_n else -1), true)
		corrupted_markers.append(cm)

	# Finale: D-9884's blinking red camcorder near the shattered abyss edge
	var y_end := get_landing_y(TOTAL_FLIGHTS)
	var cam_pos := Vector3(-0.35, y_end + 0.09, -3.45)
	_add_visual_box(cam_pos, Vector3(0.18, 0.14, 0.28), _metal_mat)
	var cam_led_mat := StandardMaterial3D.new()
	cam_led_mat.albedo_color = Color(1.0, 0.1, 0.1)
	cam_led_mat.emission_enabled = true
	cam_led_mat.emission = Color(1.0, 0.08, 0.08)
	cam_led_mat.emission_energy_multiplier = 4.0
	_add_visual_box(cam_pos + Vector3(0.06, 0.05, -0.14), Vector3(0.03, 0.03, 0.02), cam_led_mat)

	d9884_camcorder_led = OmniLight3D.new()
	d9884_camcorder_led.light_color = Color(1.0, 0.1, 0.08)
	d9884_camcorder_led.light_energy = 1.8
	d9884_camcorder_led.omni_range = 3.2
	d9884_camcorder_led.position = cam_pos + Vector3(0.0, 0.18, 0.0)
	add_child(d9884_camcorder_led)


func spawn_led_marker(pos: Vector3, normal: Vector3, corrupted: bool = false) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos + normal * 0.02

	var col := Color(0.95, 0.12, 0.10) if corrupted else Color(0.18, 0.95, 0.42)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.5

	var mesh_node := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.11, 0.045, 0.045)
	mesh_node.mesh = b
	mesh_node.material_override = mat
	holder.add_child(mesh_node)

	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 0.72
	light.omni_range = 3.0
	light.omni_attenuation = 1.8
	light.position = normal * 0.12
	holder.add_child(light)

	player_markers_root.add_child(holder)
	return holder


func corrupt_all_player_markers() -> void:
	# Eerie Exploration II/III callback: turn half the player's markers off and the rest crimson!
	var children := player_markers_root.get_children()
	for i in range(children.size()):
		var m := children[i]
		if corrupted_markers.has(m):
			continue
		if i % 2 == 0:
			m.visible = false
		else:
			for sub in m.get_children():
				if sub is OmniLight3D:
					sub.light_color = Color(0.95, 0.1, 0.08)
				elif sub is MeshInstance3D and sub.material_override is StandardMaterial3D:
					var mat: StandardMaterial3D = sub.material_override
					mat.albedo_color = Color(0.95, 0.1, 0.08)
					mat.emission = Color(0.95, 0.1, 0.08)


# ---------------------------------------------------------------------------
# Geometry Construction Primitives
# ---------------------------------------------------------------------------
func _add_static_box(pos: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	add_child(body)
	return body


func _add_sloped_box(pos: Vector3, size: Vector3, rot_x: float, mat: Material, with_collision: bool) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.x = rot_x

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)

	if with_collision:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)

	add_child(body)


func _add_visual_box(pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	add_child(mesh_inst)
	return mesh_inst


func _add_wall_decal(pos: Vector3, size: Vector2, rot_y: float, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	m.mesh = q
	m.material_override = mat
	m.position = pos
	m.rotation.y = rot_y
	add_child(m)


func _add_floor_decal(pos: Vector3, size: Vector2, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	m.mesh = q
	m.material_override = mat
	m.position = pos
	m.rotation.x = -PI * 0.5
	add_child(m)


func _add_interactable(id: String, pos: Vector3, size: Vector3, prompt: String, title: String, body_text: String) -> Interactable:
	var inter := Interactable.new()
	inter.interact_id = id
	inter.prompt_text = prompt
	inter.inspect_title = title
	inter.inspect_body = body_text
	inter.collision_layer = 2 # Interactable layer (also raycastable)
	inter.collision_mask = 0
	inter.position = pos

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	inter.add_child(col)

	add_child(inter)
	interactables.append(inter)
	return inter
