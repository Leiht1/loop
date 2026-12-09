shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 8.0) = 1.75;
uniform vec3 outer_color : source_color = vec3(0.12, 0.56, 0.98);
uniform vec3 core_color : source_color = vec3(0.84, 0.97, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	// Hollow aurora curtain: translucent center so the 8.8m Colossal Ice Greatsword shines cleanly inside!
	float rim_curtain = pow(1.0 - ndv, 2.0);
	float inner_veil = pow(ndv, 2.4) * 0.22;

	// Rising helical aurora ribbons & glacial energy streaks climbing skyward
	vec2 uv_rise = vec2(UV.x * 5.0 + UV.y * 2.4 - TIME * 1.4, UV.y * 4.0 - TIME * 4.2);
	float n1 = noise2(uv_rise);
	float n2 = noise2(vec2(UV.x * 11.0 - UV.y * 2.8 + TIME * 1.6, UV.y * 7.5 - TIME * 5.8));
	float streaks = smoothstep(0.32, 0.86, n1 * 0.62 + n2 * 0.38);

	float v_mask = smoothstep(0.0, 0.10, UV.y) * smoothstep(1.0, 0.14, UV.y);
	float life = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.28, 1.0, progress));

	float energy = (rim_curtain * (0.45 + 0.95 * streaks) + inner_veil * streaks) * v_mask * life;
	vec3 col = mix(outer_color, core_color, clamp(streaks * 0.72 + rim_curtain * 0.35, 0.0, 1.0));
	ALBEDO = col * intensity;
	ALPHA = clamp(energy * 0.82, 0.0, 0.85);
}
