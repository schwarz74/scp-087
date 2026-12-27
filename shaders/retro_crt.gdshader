shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

uniform float retro_strength : hint_range(0.0, 1.0) = 1.0;
uniform vec2 target_resolution = vec2(480.0, 270.0);
uniform float color_levels : hint_range(8.0, 64.0) = 24.0;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.65;
uniform float scanline_strength : hint_range(0.0, 0.5) = 0.14;
uniform float grain_strength : hint_range(0.0, 0.25) = 0.055;
uniform float vignette_strength : hint_range(0.0, 2.0) = 0.72;
uniform float aberration : hint_range(0.0, 0.04) = 0.0015;
uniform float glitch_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float red_tint : hint_range(0.0, 1.0) = 0.0;
uniform float static_noise : hint_range(0.0, 1.0) = 0.0;
uniform float blackout : hint_range(0.0, 1.0) = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

const float BAYER4[16] = float[16](
	 0.0,  8.0,  2.0, 10.0,
	12.0,  4.0, 14.0,  6.0,
	 3.0, 11.0,  1.0,  9.0,
	15.0,  7.0, 13.0,  5.0
);

float bayer4(ivec2 pos) {
	int x = pos.x & 3;
	int y = pos.y & 3;
	int idx = x + y * 4;
	return (BAYER4[idx] / 16.0) - 0.5;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 res = mix(screen_size, target_resolution, retro_strength);

	// Horizontal VHS tracking tear during anomalies / jumpscares
	if (glitch_intensity > 0.001) {
		float band = floor(uv.y * 42.0);
		float t_step = floor(TIME * 24.0);
		float rnd = hash12(vec2(band, t_step));
		if (rnd > (1.0 - glitch_intensity * 0.55)) {
			float shift = (hash12(vec2(band + 17.0, t_step)) - 0.5) * 0.11 * glitch_intensity;
			uv.x = fract(uv.x + shift);
		}
		// Slight vertical jitter
		uv.y = clamp(uv.y + (hash12(vec2(t_step, 3.1)) - 0.5) * 0.012 * glitch_intensity, 0.0, 1.0);
	}

	// Pixelation grid snap
	vec2 pixel_uv = (floor(uv * res) + 0.5) / res;
	vec2 sample_uv = mix(uv, pixel_uv, retro_strength);

	// Chromatic aberration (subtle normally, harsh during scares)
	float ab = aberration + glitch_intensity * 0.016;
	vec2 dir = sample_uv - vec2(0.5);
	float r = texture(screen_texture, clamp(sample_uv + dir * ab * 1.4, vec2(0.0), vec2(1.0))).r;
	float g = texture(screen_texture, sample_uv).g;
	float b = texture(screen_texture, clamp(sample_uv - dir * ab * 1.4, vec2(0.0), vec2(1.0))).b;
	vec3 col = vec3(r, g, b);

	// Slight cold desaturated VHS camcorder color grade
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(luma) * vec3(0.92, 0.98, 1.02), 0.22 * retro_strength);

	// Film / camcorder high-ISO dark grain (stronger in shadows)
	float t_grain = floor(TIME * 20.0);
	float n = hash12(floor(sample_uv * res) + vec2(t_grain * 13.7, t_grain * 7.3)) - 0.5;
	float shadow_boost = mix(1.6, 0.45, clamp(luma * 2.5, 0.0, 1.0));
	col += vec3(n * grain_strength * shadow_boost * (1.0 + glitch_intensity * 2.5));

	// Bayer 4x4 ordered dithering + PS1 color quantization
	if (retro_strength > 0.01) {
		ivec2 px = ivec2(floor(sample_uv * res));
		float d = bayer4(px) * dither_strength / color_levels;
		vec3 quant = floor((col + vec3(d)) * color_levels + 0.5) / color_levels;
		col = mix(col, quant, retro_strength);
	}

	// Subtle CRT scanlines
	float scan = sin(uv.y * res.y * 3.14159265) * 0.5 + 0.5;
	col *= 1.0 - (scanline_strength * retro_strength * (1.0 - scan));

	// Heavy camcorder lens vignette
	vec2 centered = (uv - 0.5) * vec2(1.25, 1.0);
	float dist = length(centered);
	float vig = smoothstep(0.95, 0.28, dist * (0.85 + vignette_strength * 0.45));
	col *= mix(1.0, vig, clamp(vignette_strength, 0.0, 1.0));

	// Dread / danger crimson wash
	if (red_tint > 0.001) {
		col = mix(col, col * vec3(1.5, 0.35, 0.35) + vec3(0.16, 0.0, 0.0), red_tint);
	}

	// Pure VHS static (signal loss / jumpscare peak)
	if (static_noise > 0.001) {
		float sn = hash12(floor(uv * vec2(320.0, 180.0)) + vec2(TIME * 91.3, TIME * 47.1));
		vec3 snow = vec3(sn * 0.85 + 0.08);
		col = mix(col, snow, static_noise);
	}

	// Full fade to black
	col *= (1.0 - blackout);

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
