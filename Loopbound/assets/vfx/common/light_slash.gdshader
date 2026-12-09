shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

uniform vec3 core_color : source_color = vec3(0.95, 0.98, 1.0);
uniform vec3 edge_color : source_color = vec3(0.56, 0.84, 0.98);
uniform float emission_strength : hint_range(0.4, 5.0) = 1.85;
uniform float opacity_scale : hint_range(0.05, 1.5) = 0.72;
uniform float stage_boost : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 34.45);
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
	// UV.x: 0 = oldest tail, 1 = leading blade edge
	// UV.y: 0 = inner hilt side, 1 = outer blade tip
	float age = clamp(UV.x, 0.0, 1.0);
	float span = clamp(UV.y, 0.0, 1.0);

	// Softly tapered crescent silhouette: crisp outer glint, wispy inner steel mist.
	float head_mask = smoothstep(1.0, 0.92, age);
	float tail_fade = pow(smoothstep(0.0, 0.88, age), 1.45);
	float span_mask = smoothstep(0.0, 0.42, span) * smoothstep(1.0, 0.88, span);

	// Delicate directional sword-wind streaks along the sweep arc.
	float streak = noise2(vec2(age * 4.5 - TIME * 2.4, span * 9.0 + 1.7));
	float fine = noise2(vec2(age * 11.0 - TIME * 4.0, span * 16.0));
	float wisp = mix(0.62, 1.15, streak * 0.65 + fine * 0.35);

	// Razor-thin bright steel edge near the tip (0.76..0.95).
	float razor = exp(-pow((span - 0.87) / 0.085, 2.0)) * smoothstep(0.18, 0.94, age);
	float body = span_mask * tail_fade * (0.42 + 0.16 * stage_boost) * wisp;

	vec3 col = mix(edge_color, core_color, clamp(razor * 1.15 + age * 0.28, 0.0, 1.0));
	float intensity = (body + razor * (0.95 + 0.45 * stage_boost)) * head_mask;
	float alpha = clamp(intensity * opacity_scale * COLOR.a, 0.0, 0.92);

	ALBEDO = col * emission_strength * (1.0 + 0.32 * stage_boost) * COLOR.rgb;
	ALPHA = alpha;
}
