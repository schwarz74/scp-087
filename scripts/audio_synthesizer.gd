class_name AudioSynthesizer
extends RefCounted

const SAMPLE_RATE: int = 22050


static func _pack_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var n := samples.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in range(n):
		var s := clampi(int(roundf(clampf(samples[i], -1.0, 1.0) * 32767.0)), -32768, 32767)
		bytes[i * 2] = s & 0xFF
		bytes[i * 2 + 1] = (s >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.data = bytes
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav


static func _fade_edges(samples: PackedFloat32Array, fade_ms: float = 12.0) -> void:
	var count := mini(samples.size() / 2, int(SAMPLE_RATE * fade_ms / 1000.0))
	for i in range(count):
		var t := float(i) / float(maxi(count, 1))
		samples[i] *= t
		samples[samples.size() - 1 - i] *= t


# ---------------------------------------------------------------------------
# 1. Creepy Dark Ambient Background Music (16s seamless loop)
# ---------------------------------------------------------------------------
static func make_ambient_music_base() -> AudioStreamWAV:
	var dur := 16.0
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	# All frequencies quantized to integer cycles over 16.0s for a 100% seamless loop
	var f_sub1: float = roundf(41.2 * dur) / dur       # E1 sub drone
	var f_sub2: float = roundf(43.65 * dur) / dur      # F1 eerie minor-second beat
	var f_tri: float = roundf(58.27 * dur) / dur       # Bb1 tritone shadow
	var f_pad1: float = roundf(164.81 * dur) / dur     # E3 ghostly harmonic
	var f_pad2: float = roundf(174.61 * dur) / dur     # F3 dissonance
	var f_pad3: float = roundf(246.94 * dur) / dur     # B3 hollow fifth
	var f_whine: float = roundf(466.16 * dur) / dur    # Bb4 distant eerie shimmer

	var rng := RandomNumberGenerator.new()
	rng.seed = 8701
	var lp_noise := 0.0
	var lp_wind := 0.0

	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var lfo1 := 0.5 + 0.5 * sin(TAU * (1.0 / dur) * t)
		var lfo2 := 0.5 + 0.5 * sin(TAU * (2.0 / dur) * t + 1.4)
		var lfo3 := 0.5 + 0.5 * sin(TAU * (3.0 / dur) * t + 2.8)

		# Deep subterranean bowed drone
		var drone := sin(TAU * f_sub1 * t) * 0.30
		drone += sin(TAU * f_sub2 * t) * (0.14 + 0.10 * lfo1)
		drone += sin(TAU * f_tri * t) * (0.08 * lfo2)
		# Subtle saturation for bowed-metal warmth
		drone = tanh(drone * 1.35) * 0.55

		# Ghostly dissonant choir/pad swell
		var pad_env := 0.15 + 0.85 * pow(lfo1, 1.6)
		var pad := (
			sin(TAU * f_pad1 * t + 0.3 * sin(TAU * (2.0 / dur) * t)) * 0.14
			+ sin(TAU * f_pad2 * t) * (0.09 * lfo2)
			+ sin(TAU * f_pad3 * t) * 0.07
		) * pad_env

		# Distant haunting glass-like shimmer
		var shimmer := sin(TAU * f_whine * t) * 0.025 * pow(lfo3, 3.0)

		# Subterranean cold air rumble (low-passed white noise)
		var white := rng.randf_range(-1.0, 1.0)
		lp_noise += 0.014 * (white - lp_noise)
		lp_wind += 0.004 * (lp_noise - lp_wind)
		var air := lp_wind * (0.45 + 0.35 * lfo2)

		# Subtle VHS camcorder tape floor hiss
		var hiss := white * 0.008

		out[i] = clampf((drone + pad + shimmer + air + hiss) * 0.72, -0.95, 0.95)

	return _pack_wav(out, true)


# ---------------------------------------------------------------------------
# 2. High-Dread / Chase Horror Music Layer (12s seamless loop)
# ---------------------------------------------------------------------------
static func make_ambient_tension_layer() -> AudioStreamWAV:
	var dur := 12.0
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var f_low: float = roundf(36.71 * dur) / dur       # D1 industrial rumble
	var f_scrape1: float = roundf(110.0 * dur) / dur   # A2
	var f_scrape2: float = roundf(116.54 * dur) / dur  # Bb2 harsh minor 2nd
	var f_scrape3: float = roundf(155.56 * dur) / dur  # Eb3 tritone
	var f_ring: float = roundf(622.25 * dur) / dur     # Eb5 metallic horror ring
	var pulse_hz := 1.0                         # 60 BPM ominous dread pulse (12 cycles / 12s)

	var rng := RandomNumberGenerator.new()
	rng.seed = 8702
	var filt := 0.0

	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var pulse_phase := fmod(t * pulse_hz, 1.0)
		var pulse_env := exp(-pulse_phase * 7.5)

		# Industrial sub-pulse
		var throb := sin(TAU * f_low * t) * (0.28 + 0.38 * pulse_env)

		# Scraped horror strings / waterphone dissonance
		var fm := sin(TAU * (3.0 / dur) * t) * 1.4
		var strings := (
			sin(TAU * f_scrape1 * t + fm * 0.4) * 0.16
			+ sin(TAU * f_scrape2 * t - fm * 0.35) * 0.15
			+ sin(TAU * f_scrape3 * t + fm * 0.25) * 0.11
		)
		strings = tanh(strings * 1.9) * 0.38

		# High metallic terror overtone
		var ring_lfo := 0.5 + 0.5 * sin(TAU * (2.0 / dur) * t + 0.7)
		var ring := sin(TAU * f_ring * t + sin(TAU * 7.0 * t) * 0.6) * 0.045 * ring_lfo

		# Gritty rumble
		var w := rng.randf_range(-1.0, 1.0)
		filt += 0.045 * (w - filt)

		out[i] = clampf((throb + strings + ring + filt * 0.18) * 0.78, -0.95, 0.95)

	return _pack_wav(out, true)


# ---------------------------------------------------------------------------
# 3. Footsteps (Concrete & Wet Residue)
# ---------------------------------------------------------------------------
static func make_footstep(variant: int = 0) -> AudioStreamWAV:
	var dur := 0.22
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 2000 + variant * 97
	var base_freq := 115.0 + float(variant) * 11.0
	var lp := 0.0
	var prev_w := 0.0

	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		# Concrete heel thud
		var thud_env := exp(-t * 36.0)
		var freq := base_freq * exp(-t * 14.0) + 38.0
		var thud := sin(TAU * freq * t) * thud_env * 0.55

		# Gritty concrete sole scrape
		var w := rng.randf_range(-1.0, 1.0)
		lp += 0.22 * (w - lp)
		var hp := lp - prev_w * 0.45
		prev_w = lp
		var grit_env := exp(-pow((t - 0.028) / 0.026, 2.0)) * 0.55 + exp(-t * 55.0) * 0.45
		var grit := hp * grit_env * 0.58

		out[i] = clampf((thud + grit) * 0.85, -0.95, 0.95)

	_fade_edges(out, 4.0)
	return _pack_wav(out, false)


static func make_wet_footstep() -> AudioStreamWAV:
	var dur := 0.28
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 2499
	var lp := 0.0

	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 20.0)
		var squelch_f := 260.0 + 420.0 * sin(t * 48.0) * exp(-t * 12.0)
		var squelch := sin(TAU * squelch_f * t) * exp(-t * 24.0) * 0.32
		var w := rng.randf_range(-1.0, 1.0)
		lp += 0.16 * (w - lp)
		var splash := lp * exp(-pow((t - 0.045) / 0.04, 2.0)) * 0.65
		out[i] = clampf((squelch + splash + sin(TAU * 65.0 * t) * env * 0.4) * 0.8, -0.95, 0.95)

	_fade_edges(out, 5.0)
	return _pack_wav(out, false)


# ---------------------------------------------------------------------------
# 4. Distant Child Crying / Pleading (Formant-Filtered Uncanny Synthesis)
# ---------------------------------------------------------------------------
static func make_child_crying(variant: int = 0) -> AudioStreamWAV:
	var dur := 3.6
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4100 + variant * 131
	var phase := 0.0
	var b1 := 0.0
	var b2 := 0.0

	# Define 3 sobbing / pleading syllable timings depending on variant
	var pulses: Array = []
	if variant == 0:
		# Soft trembling sob: "ah... ah... ahhh..."
		pulses = [
			[0.25, 0.55, 520.0, 440.0],
			[1.05, 0.45, 560.0, 470.0],
			[1.80, 1.15, 610.0, 420.0],
		]
	elif variant == 1:
		# Pleading cadence: "please... help..."
		pulses = [
			[0.30, 0.95, 585.0, 460.0],
			[1.65, 1.10, 640.0, 430.0],
		]
	else:
		# Whimpering cry echo
		pulses = [
			[0.20, 0.38, 495.0, 455.0],
			[0.72, 0.42, 535.0, 465.0],
			[1.30, 0.55, 575.0, 480.0],
			[2.15, 0.90, 540.0, 410.0],
		]

	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := 0.0
		var pitch := 500.0
		for p in pulses:
			var start_t: float = p[0]
			var len_t: float = p[1]
			if t >= start_t and t <= start_t + len_t:
				var u := (t - start_t) / len_t
				# Natural breathy sobbing envelope
				var e := sin(u * PI) * pow(1.0 - u * 0.45, 0.8)
				if e > env:
					env = e
					pitch = lerpf(p[2], p[3], u)

		# Emotional trembling vibrato
		pitch += sin(TAU * 6.8 * t) * 14.0 + sin(TAU * 13.5 * t) * 4.5
		phase += TAU * pitch / float(SAMPLE_RATE)

		# Vocal glottal harmonics (formant-like weighted stack)
		var voice := (
			sin(phase) * 0.45
			+ sin(phase * 2.0) * 0.34
			+ sin(phase * 3.0) * 0.22
			+ sin(phase * 4.0) * 0.11
			+ sin(phase * 5.0) * 0.05
		)
		# Breathy vocal air
		var w := rng.randf_range(-1.0, 1.0)
		b1 += 0.12 * (w - b1)
		b2 += 0.04 * (b1 - b2)
		var breath := (b1 - b2) * 0.45

		out[i] = clampf((voice * 0.65 + breath) * env * 0.68, -0.92, 0.92)

	_fade_edges(out, 25.0)
	return _pack_wav(out, false)


# ---------------------------------------------------------------------------
# 5. Jumpscares (Major, Behind-You Screech, Short Peripheral Sting)
# ---------------------------------------------------------------------------
static func make_jumpscare_major() -> AudioStreamWAV:
	var dur := 2.3
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 6661
	var lp := 0.0

	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		# Brutal immediate attack, long terrifying decay
		var env := minf(t / 0.008, 1.0) * exp(-t * 1.45)

		# Sub-bass chest slam
		var sub_f := 110.0 * exp(-t * 5.5) + 32.0
		var sub := sin(TAU * sub_f * t) * exp(-t * 2.2) * 0.85

		# Dissonant shrieking metallic violin / horror cluster
		var fm := sin(TAU * 43.0 * t) * 2.4
		var shriek := (
			sin(TAU * 698.0 * t + fm) * 0.32
			+ sin(TAU * 740.0 * t - fm * 0.8) * 0.30
			+ sin(TAU * 1046.5 * t + fm * 1.3) * 0.24
			+ sin(TAU * 1568.0 * t + sin(TAU * 119.0 * t)) * 0.22
			+ sin(TAU * 2217.0 * t) * 0.14
		)

		# Harsh white-noise tear
		var w := rng.randf_range(-1.0, 1.0)
		lp += 0.35 * (w - lp)
		var burst := lp * exp(-t * 4.2) * 0.65

		var mix := tanh((sub + shriek * 0.72 + burst) * 1.85) * env
		out[i] = clampf(mix * 0.94, -0.98, 0.98)

	_fade_edges(out, 15.0)
	return _pack_wav(out, false)


static func make_jumpscare_whisper_screech() -> AudioStreamWAV:
	var dur := 1.75
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 6662
	var lp := 0.0

	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := minf(t / 0.006, 1.0) * exp(-t * 1.85)

		# Razor-sharp horror brass/string stab
		var stab := (
			sin(TAU * 185.0 * t) * 0.36
			+ sin(TAU * 196.0 * t) * 0.36
			+ sin(TAU * 523.0 * t + sin(TAU * 77.0 * t) * 1.8) * 0.26
			+ sin(TAU * 1174.0 * t) * 0.20
		)
		var w := rng.randf_range(-1.0, 1.0)
		lp += 0.45 * (w - lp)
		var hiss := (w - lp * 0.5) * exp(-t * 3.0) * 0.58

		out[i] = clampf(tanh((stab + hiss) * 1.75) * env * 0.92, -0.98, 0.98)

	_fade_edges(out, 12.0)
	return _pack_wav(out, false)


static func make_jumpscare_sting_short() -> AudioStreamWAV:
	var dur := 1.2
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 6663
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := minf(t / 0.005, 1.0) * exp(-t * 2.8)
		var slide := 340.0 * exp(-t * 2.2) + 85.0
		var tone := sin(TAU * slide * t) * 0.45 + sin(TAU * (slide * 1.414) * t) * 0.35
		var bang := rng.randf_range(-1.0, 1.0) * exp(-t * 18.0) * 0.55
		out[i] = clampf(tanh((tone + bang) * 1.6) * env * 0.85, -0.96, 0.96)

	_fade_edges(out, 10.0)
	return _pack_wav(out, false)


# ---------------------------------------------------------------------------
# 6. Heartbeat, Door Slam, Flashlight, Marker, Radio, Knocking, Breathing
# ---------------------------------------------------------------------------
static func make_heartbeat() -> AudioStreamWAV:
	var dur := 0.52
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		# Lub
		var lub := sin(TAU * (56.0 - t * 60.0) * t) * exp(-pow((t - 0.055) / 0.032, 2.0)) * 0.85
		# Dub
		var t2 := t - 0.21
		var dub := 0.0
		if t2 > -0.05:
			dub = sin(TAU * (48.0 - maxf(t2, 0.0) * 40.0) * maxf(t2, 0.0)) * exp(-pow((t2 - 0.045) / 0.028, 2.0)) * 0.62
		out[i] = clampf(lub + dub, -0.95, 0.95)

	_fade_edges(out, 6.0)
	return _pack_wav(out, false)


static func make_door_slam() -> AudioStreamWAV:
	var dur := 1.4
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7101
	var lp := 0.0

	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		# Heavy steel door thud
		var thud := sin(TAU * (85.0 * exp(-t * 10.0) + 34.0) * t) * exp(-t * 6.5) * 0.85
		# Metallic latch rattle
		var rattle := (sin(TAU * 310.0 * t) + sin(TAU * 487.0 * t) * 0.7) * exp(-t * 9.0) * 0.24
		var w := rng.randf_range(-1.0, 1.0)
		lp += 0.25 * (w - lp)
		var crash := lp * exp(-t * 11.0) * 0.75

		# Electro-lock red engage beep at t = 0.55s
		var lock_beep := 0.0
		if t > 0.55 and t < 0.78:
			var bt := t - 0.55
			lock_beep = sin(TAU * 880.0 * bt) * sin(minf(bt / 0.23, 1.0) * PI) * 0.22
		elif t > 0.82 and t < 0.98:
			var bt2 := t - 0.82
			lock_beep = sin(TAU * 620.0 * bt2) * sin(minf(bt2 / 0.16, 1.0) * PI) * 0.22

		out[i] = clampf(tanh((thud + rattle + crash) * 1.4) * 0.82 + lock_beep, -0.96, 0.96)

	_fade_edges(out, 10.0)
	return _pack_wav(out, false)


static func make_flashlight_click() -> AudioStreamWAV:
	var dur := 0.09
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7202
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var c1 := exp(-t * 190.0)
		var c2 := exp(-maxf(t - 0.022, 0.0) * 210.0) if t > 0.022 else 0.0
		var click := (sin(TAU * 1850.0 * t) * 0.45 + rng.randf_range(-1.0, 1.0) * 0.55) * (c1 * 0.7 + c2 * 0.95)
		out[i] = clampf(click * 0.75, -0.95, 0.95)

	_fade_edges(out, 2.0)
	return _pack_wav(out, false)


static func make_marker_snap() -> AudioStreamWAV:
	var dur := 0.14
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7303
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var snap := (sin(TAU * 2400.0 * t) * 0.4 + rng.randf_range(-1.0, 1.0) * 0.6) * exp(-t * 75.0)
		var ping := sin(TAU * 1320.0 * t) * exp(-t * 28.0) * 0.22
		out[i] = clampf((snap * 0.7 + ping) * 0.8, -0.95, 0.95)

	_fade_edges(out, 3.0)
	return _pack_wav(out, false)


static func make_radio_squelch(is_start: bool = true) -> AudioStreamWAV:
	var dur := 0.24 if is_start else 0.22
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7404 if is_start else 7405
	var hp_prev := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp += 0.38 * (white - lp)
		var hiss := lp - hp_prev * 0.65
		hp_prev = lp

		var env := exp(-t * 13.0) if is_start else (minf(t / 0.012, 1.0) * exp(-t * 15.0))
		var burst := hiss * 0.55 * env
		var click := (sin(TAU * 2200.0 * t) * 0.35 + white * 0.45) * exp(-t * 140.0)
		var beep := 0.0
		if is_start and t > 0.045 and t < 0.125:
			var bt := (t - 0.045) / 0.08
			beep = sin(TAU * 1480.0 * t) * sin(bt * PI) * 0.26
		elif not is_start and t > 0.015 and t < 0.075:
			var bt2 := (t - 0.015) / 0.06
			beep = sin(TAU * 960.0 * t) * sin(bt2 * PI) * 0.22
		out[i] = clampf((burst + click * 0.55 + beep) * 0.78, -0.95, 0.95)

	_fade_edges(out, 4.0)
	return _pack_wav(out, false)


# ---------------------------------------------------------------------------
# 7. Walkie-Talkie Ambient Background Static (12s seamless loop)
# ---------------------------------------------------------------------------
static func make_walkie_talkie_static_loop() -> AudioStreamWAV:
	var dur := 12.0
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 8744

	var f_hum1: float = roundf(60.0 * dur) / dur
	var f_hum2: float = roundf(180.0 * dur) / dur
	var f_carrier: float = roundf(1040.0 * dur) / dur

	var lp1 := 0.0
	var lp2 := 0.0
	var hp_prev := 0.0
	var crackle_env := 0.0

	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		# Slow organic UHF signal drift (integer cycles over 12.0s for seamless looping)
		var drift1 := 0.5 + 0.5 * sin(TAU * (1.0 / dur) * t + 0.4)
		var drift2 := 0.5 + 0.5 * sin(TAU * (3.0 / dur) * t + 1.9)
		var drift3 := 0.5 + 0.5 * sin(TAU * (5.0 / dur) * t + 0.8)

		# Band-shaped walkie-talkie carrier static
		var white := rng.randf_range(-1.0, 1.0)
		lp1 += 0.34 * (white - lp1)
		var bp := lp1 - hp_prev * 0.72
		hp_prev = lp1
		lp2 += 0.09 * (white - lp2)

		var static_bed := bp * (0.28 + 0.16 * drift1 + 0.08 * drift2) + lp2 * 0.10

		# Occasional faint analog radio crackles / micro-pops
		if rng.randf() < 0.0011:
			crackle_env = rng.randf_range(0.35, 0.95)
		crackle_env *= 0.945
		var crackle := white * crackle_env * (0.25 + 0.25 * drift3)

		# Subtle transceiver power hum & distant open-squelch whistle
		var hum := sin(TAU * f_hum1 * t) * 0.035 + sin(TAU * f_hum2 * t) * 0.018
		var carrier := sin(TAU * f_carrier * t) * 0.006 * pow(drift2, 3.0)

		out[i] = clampf(tanh((static_bed + crackle + hum + carrier) * 1.15) * 0.72, -0.92, 0.92)

	# Crossfade loop seam softly over last/first 40ms to guarantee zero click on wrap
	var seam := int(0.04 * SAMPLE_RATE)
	for i in range(seam):
		var a := float(i) / float(seam)
		var tail_idx := n - seam + i
		var blended := lerpf(out[tail_idx], out[i], a)
		out[i] = blended
		out[tail_idx] = blended

	return _pack_wav(out, true)


static func make_abyss_knock() -> AudioStreamWAV:
	var dur := 2.4
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7505
	var knock_times: Array[float] = [0.10, 0.82, 1.54]
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var s := 0.0
		for kt: float in knock_times:
			if t >= kt:
				var dt: float = t - kt
				var k_env: float = exp(-dt * 9.5)
				s += (sin(TAU * (92.0 * exp(-dt * 6.0) + 42.0) * dt) * 0.75 + rng.randf_range(-1.0, 1.0) * exp(-dt * 35.0) * 0.35) * k_env
		out[i] = clampf(tanh(s * 1.35) * 0.85, -0.95, 0.95)

	_fade_edges(out, 10.0)
	return _pack_wav(out, false)


static func make_static_burst() -> AudioStreamWAV:
	var dur := 0.85
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7606
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := minf(t / 0.02, 1.0) * exp(-t * 2.2)
		var hum := sin(TAU * 60.0 * t) * 0.25 + sin(TAU * 180.0 * t) * 0.15
		var snow := rng.randf_range(-1.0, 1.0) * 0.78
		out[i] = clampf((snow + hum) * env * 0.82, -0.95, 0.95)

	_fade_edges(out, 8.0)
	return _pack_wav(out, false)


static func make_breathing_close() -> AudioStreamWAV:
	var dur := 1.65
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7707
	var b1 := 0.0
	var b2 := 0.0

	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-pow((t - 0.58) / 0.34, 2.0))
		var w := rng.randf_range(-1.0, 1.0)
		b1 += 0.16 * (w - b1)
		b2 += 0.035 * (b1 - b2)
		var rasp := (b1 - b2) * (1.0 + 0.35 * sin(TAU * 28.0 * t))
		out[i] = clampf(rasp * env * 1.45, -0.92, 0.92)

	_fade_edges(out, 15.0)
	return _pack_wav(out, false)


static func make_pipe_clang() -> AudioStreamWAV:
	var dur := 1.35
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7808
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 3.1)
		var modes := (
			sin(TAU * 218.0 * t) * 0.38
			+ sin(TAU * 467.0 * t) * 0.32
			+ sin(TAU * 791.0 * t) * 0.24
			+ sin(TAU * 1243.0 * t) * 0.16
		)
		var hit := rng.randf_range(-1.0, 1.0) * exp(-t * 42.0) * 0.55
		out[i] = clampf((modes * env + hit) * 0.75, -0.95, 0.95)

	_fade_edges(out, 8.0)
	return _pack_wav(out, false)
