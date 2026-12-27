class_name TextureFactory
extends RefCounted

static var _cache: Dictionary = {}

# Compact 5x7 uppercase + digit pixel font for stenciled floor numbers & signs
const FONT_5X7: Dictionary = {
	"0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
	"3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
	"4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
	"5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
	"6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	"8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
	"9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
	"C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
	"D": ["11100", "10010", "10001", "10001", "10001", "10010", "11100"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
	"G": ["01110", "10001", "10000", "10111", "10001", "10001", "01110"],
	"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
	"W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
	"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
	"-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
	"?": ["01110", "10001", "00001", "00110", "00100", "00000", "00100"],
	"!": ["00100", "00100", "00100", "00100", "00100", "00000", "00100"],
	"'": ["00100", "00100", "00000", "00000", "00000", "00000", "00000"],
	" ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
}


static func _make_noise(seed_val: int, freq: float = 0.08, octaves: int = 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	return n


static func create_concrete_wall_material(seed_offset: int = 0) -> StandardMaterial3D:
	var key := "concrete_wall_%d" % seed_offset
	if _cache.has(key):
		return _cache[key]

	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var n1 := _make_noise(101 + seed_offset, 0.06, 4)
	var n2 := _make_noise(307 + seed_offset, 0.24, 3)
	var stain := _make_noise(509 + seed_offset, 0.035, 3)

	for y in range(size):
		for x in range(size):
			var base := 0.36 + n1.get_noise_2d(x, y) * 0.11 + n2.get_noise_2d(x, y) * 0.06
			# Vertical damp water streaks running down concrete
			var streak := stain.get_noise_2d(x * 2.4, y * 0.28)
			if streak > 0.22:
				base -= (streak - 0.22) * 0.28
			# Concrete poured formwork horizontal seam & tie holes
			if y == 63 or y == 64 or y == 0:
				base -= 0.11
			if (x == 32 or x == 96) and (y == 32 or y == 96):
				base -= 0.18
			# Subtle aged greenish-brown damp tint
			var r := clampf(base * 0.95, 0.06, 0.72)
			var g := clampf(base * 0.96, 0.06, 0.72)
			var b := clampf(base * 0.91, 0.06, 0.70)
			img.set_pixel(x, y, Color(r, g, b, 1.0))

	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.93
	mat.metallic = 0.0
	mat.uv1_scale = Vector3(1.5, 1.5, 1.5)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	_cache[key] = mat
	return mat


static func create_concrete_floor_material(darker: bool = false) -> StandardMaterial3D:
	var key := "concrete_floor_%s" % str(darker)
	if _cache.has(key):
		return _cache[key]

	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var n1 := _make_noise(701, 0.09, 4)
	var grit := _make_noise(919, 0.45, 2)

	for y in range(size):
		for x in range(size):
			var base := (0.27 if darker else 0.33) + n1.get_noise_2d(x, y) * 0.09 + grit.get_noise_2d(x, y) * 0.055
			# Expansion joint grid
			if x == 0 or y == 0:
				base -= 0.09
			var c := clampf(base, 0.05, 0.65)
			img.set_pixel(x, y, Color(c * 0.96, c * 0.95, c * 0.92, 1.0))

	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.95
	mat.uv1_scale = Vector3(1.2, 1.2, 1.2)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	_cache[key] = mat
	return mat


static func create_step_material() -> StandardMaterial3D:
	if _cache.has("step_mat"):
		return _cache["step_mat"]

	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var n1 := _make_noise(1201, 0.12, 4)
	var n2 := _make_noise(1409, 0.5, 2)

	for y in range(size):
		for x in range(size):
			var base := 0.31 + n1.get_noise_2d(x, y) * 0.08 + n2.get_noise_2d(x, y) * 0.05
			# Dark worn tread groove lines
			if y % 16 == 0:
				base -= 0.06
			var c := clampf(base, 0.06, 0.65)
			img.set_pixel(x, y, Color(c * 0.98, c * 0.96, c * 0.92, 1.0))

	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.91
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(1.4, 1.4, 1.4)
	_cache["step_mat"] = mat
	return mat


static func create_rusted_metal_material() -> StandardMaterial3D:
	if _cache.has("rusted_metal"):
		return _cache["rusted_metal"]

	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rust := _make_noise(2027, 0.14, 4)

	for y in range(size):
		for x in range(size):
			var rv := rust.get_noise_2d(x, y)
			var col := Color(0.18, 0.20, 0.21, 1.0)
			if rv > 0.05:
				var t := clampf((rv - 0.05) * 2.2, 0.0, 1.0)
				col = col.lerp(Color(0.32, 0.15, 0.08, 1.0), t)
			img.set_pixel(x, y, col)

	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.metallic = 0.55
	mat.roughness = 0.72
	_cache["rusted_metal"] = mat
	return mat


static func create_steel_door_material() -> StandardMaterial3D:
	if _cache.has("steel_door"):
		return _cache["steel_door"]

	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var n := _make_noise(3331, 0.09, 3)

	for y in range(h):
		for x in range(w):
			var base := 0.20 + n.get_noise_2d(x, y) * 0.05
			# Recessed steel door panels & perimeter frame
			var border := x < 10 or x >= w - 10 or y < 10 or y >= h - 10
			if border:
				base += 0.05
			elif (x == 16 or x == w - 17) and y > 18 and y < h - 18:
				base -= 0.07
			elif (y == 18 or y == 124 or y == 132 or y == h - 19) and x > 16 and x < w - 17:
				base -= 0.07
			# Hazard stripe along bottom kickplate
			if y > h - 32 and y < h - 12 and x > 12 and x < w - 12:
				var stripe := ((x + y) / 10) % 2 == 0
				if stripe:
					img.set_pixel(x, y, Color(0.42, 0.34, 0.08, 1.0))
					continue
				else:
					img.set_pixel(x, y, Color(0.08, 0.08, 0.08, 1.0))
					continue
			img.set_pixel(x, y, Color(base * 0.92, base * 0.96, base * 1.0, 1.0))

	# Warning placard in upper panel
	for py in range(44, 92):
		for px in range(26, 102):
			if py < 56:
				img.set_pixel(px, py, Color(0.55, 0.12, 0.10, 1.0))
			else:
				img.set_pixel(px, py, Color(0.76, 0.72, 0.62, 1.0))

	_draw_pixel_text(img, "WARNING", 36, 47, 1, Color(0.95, 0.92, 0.88))
	_draw_pixel_text(img, "SCP-087", 36, 62, 2, Color(0.08, 0.08, 0.08))
	_draw_pixel_text(img, "NO ENTRY", 35, 80, 1, Color(0.45, 0.08, 0.08))

	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.metallic = 0.48
	mat.roughness = 0.68
	_cache["steel_door"] = mat
	return mat


static func create_residue_material() -> StandardMaterial3D:
	if _cache.has("residue_mat"):
		return _cache["residue_mat"]

	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var n := _make_noise(4447, 0.16, 4)

	for y in range(size):
		for x in range(size):
			var dx := (float(x) - 32.0) / 30.0
			var dy := (float(y) - 32.0) / 30.0
			var dist := sqrt(dx * dx + dy * dy) + n.get_noise_2d(x, y) * 0.38
			var alpha := clampf((0.78 - dist) * 3.5, 0.0, 0.94)
			var shade := 0.04 + clampf(n.get_noise_2d(x * 2.0, y * 2.0) * 0.04, 0.0, 0.05)
			img.set_pixel(x, y, Color(shade * 1.4, shade * 0.85, shade * 0.6, alpha))

	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.16
	mat.metallic = 0.12
	_cache["residue_mat"] = mat
	return mat


static func create_stencil_material(label_text: String, anomalous: bool = false) -> StandardMaterial3D:
	var key := "stencil_%s_%s" % [label_text, str(anomalous)]
	if _cache.has(key):
		return _cache[key]

	var w := 128
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var n := _make_noise(label_text.hash(), 0.22, 2)
	var ink := Color(0.46, 0.07, 0.06, 0.86) if anomalous else Color(0.68, 0.66, 0.56, 0.72)

	var scale := 4 if label_text.length() <= 3 else (2 if label_text.length() <= 7 else 1)
	var char_w := 6 * scale
	var total_w := label_text.length() * char_w - scale
	var start_x := maxi(4, (w - total_w) / 2)
	var start_y := maxi(4, (h - 7 * scale) / 2)

	_draw_pixel_text(img, label_text.to_upper(), start_x, start_y, scale, ink)

	# Weather & scratch the stenciled paint so it looks decades old
	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			if c.a > 0.05:
				var wear := n.get_noise_2d(x, y)
				if wear > 0.26:
					c.a *= 0.25
				elif anomalous and y > start_y + 10 and wear < -0.15:
					# Drip streaks downward
					for d in range(1, 9):
						if y + d < h:
							var prev := img.get_pixel(x, y + d)
							if prev.a < c.a * 0.65:
								img.set_pixel(x, y + d, Color(c.r, c.g, c.b, c.a * (1.0 - float(d) * 0.11)))
				img.set_pixel(x, y, c)

	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.95
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_cache[key] = mat
	return mat


static func create_scp087_1_face_texture() -> ImageTexture:
	if _cache.has("scp087_1_face"):
		return _cache["scp087_1_face"]

	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var grain := _make_noise(8787, 0.18, 4)
	var blotch := _make_noise(8711, 0.045, 3)

	# Procedural chiaroscuro portrait of SCP-087-1:
	# Pale gaunt floating head, sunken pitch-black pupil-less eyes, no nostrils, no mouth.
	for y in range(size):
		for x in range(size):
			# UV centered on the front of the head mesh (UV 0.5, 0.5 is front face)
			var u := (float(x) / float(size - 1)) * 2.0 - 1.0
			var v := (float(y) / float(size - 1)) * 2.0 - 1.0

			# Tapered gaunt face silhouette mask (wider forehead, narrow hollow cheeks & chin)
			var width_scale := 0.56 - v * 0.12
			var face_d := sqrt(pow(u / maxf(width_scale, 0.25), 2.0) + pow((v + 0.02) / 0.78, 2.0))
			var face_mask := clampf(1.0 - smoothstep_f(0.68, 1.05, face_d), 0.0, 1.0)

			# Pale skeletal skin base (ghastly cold off-white)
			var lum := 0.86 * face_mask

			# Subtle forehead highlight and gaunt cheekbone structure
			var brow := exp(-pow((v + 0.28) / 0.12, 2.0)) * exp(-pow(u / 0.36, 2.0)) * 0.14
			var l_cheek := exp(-pow((u + 0.22) / 0.14, 2.0) - pow((v - 0.08) / 0.18, 2.0)) * 0.12
			var r_cheek := exp(-pow((u - 0.22) / 0.14, 2.0) - pow((v - 0.08) / 0.18, 2.0)) * 0.12
			# Subtle smooth nasal bridge (NO nostrils!)
			var nose_bridge := exp(-pow(u / 0.055, 2.0) - pow((v + 0.05) / 0.20, 2.0)) * 0.14
			# Hollow cheek depressions below cheekbones
			var l_hollow := exp(-pow((u + 0.25) / 0.12, 2.0) - pow((v - 0.32) / 0.20, 2.0)) * 0.28
			var r_hollow := exp(-pow((u - 0.25) / 0.12, 2.0) - pow((v - 0.32) / 0.20, 2.0)) * 0.28
			# Eerie smooth shadow where a mouth is absent
			var absent_mouth := exp(-pow(u / 0.18, 2.0) - pow((v - 0.44) / 0.09, 2.0)) * 0.11

			lum = lum + (brow + l_cheek + r_cheek + nose_bridge - l_hollow - r_hollow - absent_mouth) * face_mask

			# Deep sunken pitch-black eye sockets (NO pupils, slightly uncanny wide-set gaze)
			var l_eye := sqrt(pow((u + 0.185) / 0.125, 2.0) + pow((v + 0.12) / 0.105, 2.0))
			var r_eye := sqrt(pow((u - 0.185) / 0.125, 2.0) + pow((v + 0.12) / 0.105, 2.0))
			var eye_dark := minf(l_eye, r_eye)
			# Dark orbital bruise around sockets
			var orbital_shadow := 1.0 - (1.0 - smoothstep_f(0.65, 1.55, eye_dark)) * 0.48
			lum *= orbital_shadow
			# Pitch black hollow eye voids
			if eye_dark < 0.85:
				var pit := smoothstep_f(0.55, 0.88, eye_dark)
				lum *= pit * 0.06

			# Subtle photographic flash / VHS texture grain & eerie mottled pallor
			var g_val := grain.get_noise_2d(x, y) * 0.055 + blotch.get_noise_2d(x, y) * 0.075
			lum = clampf(lum + g_val * face_mask, 0.0, 0.98)

			# Slightly desaturated cold dead-skin tint
			var col := Color(lum * 0.94, lum * 0.96, lum * 0.92, 1.0)
			img.set_pixel(x, y, col)

	var tex := ImageTexture.create_from_image(img)
	_cache["scp087_1_face"] = tex
	return tex


static func smoothstep_f(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _draw_pixel_text(img: Image, text: String, ox: int, oy: int, scale: int, col: Color) -> void:
	var cursor_x := ox
	for i in range(text.length()):
		var ch := text.substr(i, 1)
		var glyph: Array = FONT_5X7.get(ch, FONT_5X7[" "])
		for row in range(glyph.size()):
			var line: String = glyph[row]
			for c in range(line.length()):
				if line.substr(c, 1) == "1":
					for sy in range(scale):
						for sx in range(scale):
							var px := cursor_x + c * scale + sx
							var py := oy + row * scale + sy
							if px >= 0 and px < img.get_width() and py >= 0 and py < img.get_height():
								img.set_pixel(px, py, col)
		cursor_x += 6 * scale
