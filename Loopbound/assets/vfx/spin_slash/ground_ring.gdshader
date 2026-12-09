shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float intensity = 0.0;
uniform float phase = 0.0;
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
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float angle = atan(p.y, p.x);
	float rot_a = angle + phase * 1.15;

	// Airy, broken dry-brush ground wind-shear arcs (3 swirling sickle-traces instead of a heavy solid circle!).
	float arc_break = smoothstep(-0.10, 0.65, sin(rot_a * 3.0 - r * 7.5));
	float arc_break2 = smoothstep(0.15, 0.78, sin(rot_a * 5.0 - r * 11.0 + 1.4));
	float brush = noise2(vec2(rot_a * 6.0, r * 36.0));
	float fine = noise2(vec2(rot_a * 14.0, r * 76.0 + brush * 2.0));
	float fibers = brush * 0.55 + fine * 0.45;

	float r1 = mix(0.68, 0.78, burst) + finisher * 0.14 + (brush - 0.5) * 0.04;
	float r2 = 0.46 + (brush - 0.5) * 0.04;
	float streak1 = exp(-abs(r - r1) * 32.0) * arc_break;
	float streak2 = exp(-abs(r - r2) * 38.0) * arc_break2 * 0.75;

	float ink_wisps = smoothstep(0.36, 0.74, fibers * 0.78 + (streak1 + streak2) * 0.65) * clamp(streak1 + streak2, 0.0, 1.0);
	float silver_cut = (exp(-abs(r - (r1 + 0.018)) * 78.0) * arc_break + exp(-abs(r - (r2 + 0.015)) * 84.0) * arc_break2 * 0.6) * (0.45 + 0.55 * fine);

	// Light scattered ground ink flecks.
	vec2 rp = vec2(p.x * cos(phase * 0.95) - p.y * sin(phase * 0.95), p.x * sin(phase * 0.95) + p.y * cos(phase * 0.95));
	float dots = smoothstep(0.84, 0.91, noise2(rp * 18.0)) * smoothstep(0.38, 0.58, r) * (1.0 - smoothstep(0.84, 0.98, r));

	float edge_clip = (1.0 - smoothstep(0.88, 1.0, r)) * smoothstep(0.28, 0.44, r);

	vec3 sumi = vec3(0.016, 0.020, 0.028);
	vec3 ash = vec3(0.24, 0.28, 0.32);
	vec3 silver = vec3(0.95, 0.98, 1.0);

	vec3 col = mix(ash, sumi, smoothstep(0.25, 0.75, ink_wisps + dots));
	col = mix(col, silver, clamp(silver_cut * 1.15, 0.0, 1.0));
	ALBEDO = col;
	EMISSION = silver * silver_cut * (2.4 + 1.5 * burst + 3.4 * finisher) * intensity * edge_clip;
	ALPHA = clamp((ink_wisps * 0.72 + dots * 0.65 + silver_cut * 0.88) * intensity * edge_clip, 0.0, 0.88);
}
