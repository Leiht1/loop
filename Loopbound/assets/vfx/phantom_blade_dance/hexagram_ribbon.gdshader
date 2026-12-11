shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add;

uniform float is_primary : hint_range(0.0, 1.0) = 1.0;
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;

float soft_wave(vec2 p) {
	float w = 0.0;
	w += sin(p.x * 2.1 - TIME * 3.8 + cos(p.y * 3.2)) * 0.50;
	w += sin(p.x * 4.7 - TIME * 6.2 - p.y * 2.4) * 0.30;
	w += cos(p.x * 8.3 - TIME * 8.5 + p.y * 4.1) * 0.20;
	return w * 0.5 + 0.5;
}

void fragment() {
	// UV.x: 0..1 along the Hexagram sword-qi path; UV.y: 0..1 across the soft silky ribbon width
	float along = UV.x;
	float v = UV.y - 0.5;

	// Gentle organic qi-ribbon sway so the Hexagram reads as flowing sword-qi silk, NOT rigid laser sticks!
	float end_pin = sin(clamp(along, 0.0, 1.0) * PI);
	float sway = (sin(along * 7.5 - TIME * 3.6) * 0.055 + sin(along * 15.0 + TIME * 5.2) * 0.022) * end_pin;
	float across = abs(v - sway) * 2.0; // 0 at ribbon core, 1 at quad edge

	// Soft feathered ends tapering delicately into mist at both Hexagram vertices
	float end_taper = smoothstep(0.0, 0.14, along) * smoothstep(1.0, 0.86, along);
	// Subtle thickness swelling softly toward the middle of each brush-like sword stroke
	float width_mod = mix(0.62, 1.08, pow(end_pin, 0.55));
	float d = across / max(width_mod, 0.25);

	// Flowing silky sword-qi mist modulation along the stroke
	float flow = soft_wave(vec2(along * 4.2, (v - sway) * 3.5));
	float wisp = mix(0.76, 1.22, flow);

	// Pure Gaussian feathered layers — ZERO hard geometric cylinder edges!
	float soft_mist = exp(-d * d * 4.6) * (0.48 + 0.24 * flow);
	float mid_ribbon = exp(-d * d * 18.0) * wisp;
	float warm_core = exp(-d * d * 68.0) * (0.72 + 0.28 * flow);

	// Soft romantic vermilion-rose × warm pale gold palette (softer & airier than harsh neon!)
	vec3 crimson_mist = vec3(0.95, 0.16, 0.24);
	vec3 rose_silk = vec3(1.0, 0.42, 0.40);
	vec3 warm_gold = vec3(1.0, 0.86, 0.58);

	float strength = mix(0.58, 1.0, is_primary);
	vec3 col = crimson_mist * soft_mist * 0.85
		+ rose_silk * mid_ribbon * 0.95
		+ warm_gold * warm_core * 1.15;

	float alpha = clamp((soft_mist * 0.65 + mid_ribbon * 0.72 + warm_core * 0.85) * end_taper * strength * fade_alpha, 0.0, 1.0);
	if (alpha < 0.008) {
		discard;
	}

	ALBEDO = col * strength * end_taper * fade_alpha;
	ALPHA = alpha;
}
