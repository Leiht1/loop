shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 5.0) = 2.6;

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
	// Opulent Multi-Layered Crimson-Ink & Gilded-Gold Sweeping Blade Wave!
	float arc = UV.x;
	float depth = UV.y;
	float life = 1.0 - progress;

	float n1 = noise2(vec2(arc * 16.0 - TIME * 12.0, depth * 5.5));
	float n2 = noise2(vec2(arc * 34.0 - TIME * 24.0, depth * 12.0));
	float brush = smoothstep(0.16, 0.84, n1 * 0.58 + n2 * 0.52);

	float horn_fade = smoothstep(0.0, 0.10, arc) * smoothstep(1.0, 0.90, arc);
	float wake_fade = pow(clamp(1.0 - depth, 0.0, 1.0), 1.05);

	// Triple ornate blade bands: blazing white-vermilion cutting edge + dual golden filigree threads + sumi-e ink splatter!
	float razor_edge = exp(-depth * 24.0) * horn_fade;
	float gold_thread_1 = exp(-abs(depth - 0.14 + (n1 - 0.5) * 0.05) * 34.0) * horn_fade;
	float gold_thread_2 = exp(-abs(depth - 0.34 + (n2 - 0.5) * 0.07) * 26.0) * horn_fade;
	float ink_splatter = smoothstep(0.32, 0.72, depth) * smoothstep(0.98, 0.52, depth) * brush;
	float sparks = step(0.86, noise2(vec2(arc * 48.0 - TIME * 26.0, depth * 22.0))) * horn_fade * wake_fade;
	float dissolve = smoothstep(progress * 0.88, progress * 0.88 + 0.38, brush * 0.72 + (1.0 - depth) * 0.48 + 0.08);

	vec3 ink_black = vec3(0.022, 0.004, 0.007);
	vec3 deep_crimson = vec3(0.62, 0.03, 0.06);
	vec3 vermilion = vec3(1.0, 0.12, 0.14);
	vec3 gold = vec3(1.0, 0.80, 0.24);
	vec3 white_hot = vec3(1.0, 0.96, 0.90);

	vec3 base_col = mix(vermilion, deep_crimson, smoothstep(0.08, 0.48, depth));
	base_col = mix(base_col, ink_black, ink_splatter * 0.88);

	vec3 hdr = base_col * (0.95 + brush * 1.25) * wake_fade
		+ gold * (gold_thread_1 * 3.0 + gold_thread_2 * 1.85 + sparks * 3.4)
		+ white_hot * (razor_edge * 3.8 + sparks * 1.4);

	ALBEDO = base_col;
	EMISSION = hdr * intensity * pow(life, 0.82);
	ALPHA = clamp((wake_fade * (0.52 + brush * 0.46) + razor_edge * 0.96 + ink_splatter * 0.75 + gold_thread_1 * 0.7 + sparks)
		* horn_fade * dissolve * pow(life, 0.92), 0.0, 0.97);
}
