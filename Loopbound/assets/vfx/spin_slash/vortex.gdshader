shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float intensity = 0.0;
uniform float phase = 0.0;
uniform float layer = 0.0;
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

void vertex() {
	float h = UV.x;
	vec3 p = VERTEX;
	float radius = length(p.xz);
	float theta = atan(p.z, p.x);
	float speed_mul = 1.0 + burst * 0.55;
	float yaw = phase * (1.0 - layer * 0.07) + sin(TIME * 4.2 * speed_mul + h * 9.0 + layer) * h * 0.24;
	float expand = 1.0 + finisher * 0.16 * h;
	p.xz = vec2(cos(theta + yaw), sin(theta + yaw)) * (radius * expand + sin(theta * 3.0 + TIME * 5.5) * 0.13);
	p.y += sin(theta * 2.0 + TIME * 7.0) * h * 0.22;
	VERTEX = p;
}

void fragment() {
	float h = UV.x;
	float span = UV.y;
	// Stretched calligraphy bristle fibers (飞白) sweeping upward along the funnel ribbons.
	float bristle1 = noise2(vec2(h * 11.0 - TIME * (4.5 + burst * 3.0) + layer * 3.1, span * 36.0));
	float bristle2 = noise2(vec2(h * 24.0 - TIME * (8.0 + burst * 4.0), span * 72.0 + bristle1 * 2.5));
	float fibers = bristle1 * 0.58 + bristle2 * 0.42;

	float edge_dist = abs(span - 0.5) * 2.0 + (bristle1 - 0.5) * 0.28;
	float width_env = (1.0 - smoothstep(0.18, 0.96, edge_dist))
		* smoothstep(0.0, 0.12, h) * (1.0 - smoothstep(0.64, 0.98, h));

	// High-contrast ink-wash stepping: dense sumi-ink strokes + dry-brush split ends.
	float ink_stroke = smoothstep(0.30, 0.62, fibers * 0.72 + width_env * 0.55) * width_env;
	float ink_core = smoothstep(0.50, 0.78, fibers * 0.65 + width_env * 0.60) * width_env;
	// Hairline moon-silver wind sheen kissing one edge of the ink ribbon.
	float silver_rim = exp(-abs(span - 0.16 + (bristle1 - 0.5) * 0.08) * 38.0) * width_env * (0.55 + 0.45 * bristle2);

	vec3 pure_ink = vec3(0.015, 0.020, 0.028);
	vec3 ink_wash = vec3(0.22, 0.25, 0.29);
	vec3 silver = vec3(0.92, 0.96, 1.0);

	vec3 col = mix(ink_wash, pure_ink, ink_core);
	col = mix(col, silver, clamp(silver_rim * 0.85, 0.0, 1.0));
	ALBEDO = col;
	EMISSION = silver * silver_rim * (1.45 + 0.95 * burst + 2.2 * finisher) * intensity;
	ALPHA = clamp(intensity * (ink_stroke * 0.86 + silver_rim * 0.65), 0.0, 0.92);
}
