shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float energy : hint_range(0.5, 6.0) = 3.6;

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
	// UV.x: 0 -> 1 along the crescent arc (sharp tips at 0 and 1, widest at 0.55)
	// UV.y: 0 (outer razor wind-cutting edge) -> 1 (inner trailing ink-feibai edge)
	float along = UV.x;
	float across = UV.y;

	float fade_in = smoothstep(0.0, 0.14, progress);
	float fade_out = 1.0 - smoothstep(0.45, 1.0, progress);
	float life = fade_in * fade_out;

	// Taper crescent cleanly to needle-sharp sickle points at both ends.
	float arch = sin(along * PI);
	float tip_mask = pow(max(arch, 0.0), 0.72);
	float width_limit = mix(0.10, 0.96, tip_mask);

	// Anisotropic dry-brush feibai bristles stretched along the arc.
	float n1 = noise2(vec2(along * 8.0 - TIME * 12.0, across * 24.0));
	float n2 = noise2(vec2(along * 18.0 - TIME * 22.0, across * 52.0 + n1 * 2.0));
	float bristles = n1 * 0.56 + n2 * 0.44;

	// Razor-sharp gleaming moon-silver leading wind-edge at across = 0.
	float razor = exp(-across * across * 72.0) * smoothstep(0.04, 0.25, arch);
	// Slender sumi-ink calligraphy body right behind the silver cutting edge, shredding into dry-brush wisps.
	float body_env = smoothstep(width_limit, width_limit * 0.35, across) * smoothstep(0.02, 0.20, arch);
	float dissolve = mix(0.24, 0.72, progress);
	float ink_body = smoothstep(dissolve, dissolve + 0.26, bristles * 0.75 + body_env * 0.58) * body_env;

	vec3 sumi_ink = vec3(0.014, 0.018, 0.024);
	vec3 mist_grey = vec3(0.26, 0.30, 0.35);
	vec3 silver = vec3(0.95, 0.98, 1.0);

	vec3 ink_col = mix(sumi_ink, mist_grey, smoothstep(0.45, 0.92, bristles) * 0.6);
	ALBEDO = mix(ink_col, silver, clamp(razor * 1.15, 0.0, 1.0));
	EMISSION = silver * razor * energy * life;
	ALPHA = clamp(life * (ink_body * 0.84 + razor * 0.98), 0.0, 0.96);
}
