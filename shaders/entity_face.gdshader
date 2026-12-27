shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_disabled;

uniform sampler2D face_texture : source_color, filter_nearest;
uniform float tremor_amount : hint_range(0.0, 0.08) = 0.004;
uniform float eerie_glow : hint_range(0.0, 2.0) = 0.24;
uniform float visibility_alpha : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	float t = TIME * 19.0;
	float jitter_x = sin(t + VERTEX.y * 14.0) * cos(t * 0.73 + VERTEX.z * 9.0);
	float jitter_y = cos(t * 1.31 + VERTEX.x * 11.0);
	VERTEX.x += jitter_x * tremor_amount;
	VERTEX.y += jitter_y * tremor_amount * 0.7;
}

void fragment() {
	vec4 tex = texture(face_texture, UV);
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.85);
	// Darken silhouette rim so the floating head melts seamlessly into the stairwell void
	float rim_mask = clamp(1.0 - fresnel * 1.15, 0.0, 1.0);
	vec3 base_col = tex.rgb * rim_mask * visibility_alpha;

	ALBEDO = base_col * 0.92;
	ROUGHNESS = 0.92;
	METALLIC = 0.0;
	// Faint ghostly pallor visible at the edge of darkness, while eye sockets stay pure black
	float bright = dot(tex.rgb, vec3(0.333));
	EMISSION = base_col * eerie_glow * smoothstep(0.18, 0.85, bright);
}
