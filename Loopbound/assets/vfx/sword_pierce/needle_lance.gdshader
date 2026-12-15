shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.5, 6.0) = 3.4;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	// UV.x: 0 = hilt/tail -> 1 = piercing spearhead tip
	// UV.y: 0..1 across width (0.5 = razor axial centerline)
	float along = clamp(UV.x, 0.0, 1.0);
	float across = abs(UV.y - 0.5) * 2.0;

	// Fast thrust extension: needle shoots out rapidly in first 25% of life, then stretches & dissipates.
	float head_pos = smoothstep(0.0, 0.24, progress);
	float tail_pos = smoothstep(0.18, 1.0, progress) * 0.92;
	float head_mask = 1.0 - smoothstep(head_pos - 0.06, head_pos + 0.04, along);
	float tail_mask = smoothstep(tail_pos - 0.14, tail_pos + 0.22, along);
	float span = head_mask * tail_mask;

	// Needle silhouette: tapers to a razor point at tip (along -> 1) and fine needle tail (along -> 0).
	float profile = pow(sin(along * 3.14159265), 0.65);
	float width_norm = across / max(profile, 0.06);

	// High-speed axial silver wind-streaks.
	float n1 = noise2(vec2(along * 10.0 - TIME * 32.0, across * 5.0 + 1.3));
	float n2 = noise2(vec2(along * 22.0 - TIME * 48.0, across * 9.0 + n1 * 1.6));
	float streaks = mix(0.65, 1.35, n1 * 0.55 + n2 * 0.45);

	// Blinding needle-thin liquid silver core + soft smoked-steel speed halo.
	float razor_core = exp(-width_norm * width_norm * 14.0);
	float inner_glow = exp(-width_norm * width_norm * 3.2) * streaks;
	float tip_flash = exp(-pow((along - min(head_pos, 0.92)) / 0.12, 2.0)) * exp(-width_norm * width_norm * 5.5);

	float life = smoothstep(0.0, 0.10, progress) * (1.0 - smoothstep(0.32, 1.0, progress));

	vec3 steel_mist = vec3(0.58, 0.64, 0.72);
	vec3 liquid_silver = vec3(0.97, 0.99, 1.0);
	vec3 col = mix(steel_mist, liquid_silver, clamp(razor_core * 1.25 + tip_flash * 0.9, 0.0, 1.0));

	float lum = (razor_core * 1.65 + inner_glow * 0.68 + tip_flash * 1.35) * span * life;
	ALBEDO = col;
	EMISSION = col * lum * intensity;
	ALPHA = clamp(lum * 0.95, 0.0, 0.98);
}
