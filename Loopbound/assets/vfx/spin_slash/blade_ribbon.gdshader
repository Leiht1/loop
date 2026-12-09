shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float intensity = 0.0;
uniform float burst = 0.0;
uniform float finisher = 0.0;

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
	float age = UV.x;
	float span = UV.y;
	float life = pow(age, 1.15);

	// Light, airy feibai dry-brush wind-wake (never a heavy solid disc!).
	float b1 = noise2(vec2(age * 8.0 - TIME * 7.0, span * 38.0));
	float b2 = noise2(vec2(age * 18.0 - TIME * 13.0, span * 82.0 + b1 * 2.2));
	float feibai = b1 * 0.55 + b2 * 0.45;

	float tip = 0.88 + 0.08 * age + (b1 - 0.5) * 0.03;
	// Keep the ink body narrow near the outer half so the center stays open and airy!
	float narrow_body = smoothstep(0.42, 0.72, span) * (1.0 - smoothstep(tip - 0.02, tip + 0.04, span));
	float dry_cut = mix(0.76, 0.34, pow(age, 0.70));
	float ink_wisps = smoothstep(dry_cut, dry_cut + 0.24, feibai * 0.85 + narrow_body * 0.45) * narrow_body;
	float head_tail = smoothstep(0.05, 0.28, age) * (1.0 - smoothstep(0.94, 1.0, age));

	// Razor-thin silver wind-cutting line along the outer edge.
	float silver_edge = exp(-abs(span - tip) * 72.0) * smoothstep(0.18, 0.85, age);

	vec3 wet_ink = vec3(0.015, 0.020, 0.026);
	vec3 wash_grey = vec3(0.22, 0.25, 0.29);
	vec3 moon_silver = vec3(0.95, 0.98, 1.0);

	vec3 col = mix(wet_ink, wash_grey, smoothstep(0.50, 0.92, feibai) * 0.55);
	ALBEDO = mix(col, moon_silver, clamp(silver_edge * 1.15, 0.0, 1.0));
	float glow = 2.6 + 1.4 * burst + 3.6 * finisher;
	EMISSION = moon_silver * silver_edge * glow * intensity * life * COLOR.a;
	ALPHA = clamp(intensity * head_tail * COLOR.a * (ink_wisps * 0.68 + silver_edge * 0.92), 0.0, 0.90);
}
