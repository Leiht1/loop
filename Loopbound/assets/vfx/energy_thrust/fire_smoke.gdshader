shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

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
	MODELVIEW_MATRIX = mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		VIEW_MATRIX * MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float n1 = noise2(UV * 4.5 + vec2(TIME * 0.8, -TIME * 1.4));
	float n2 = noise2(UV * 9.5 + vec2(-TIME * 1.2, -TIME * 2.2) + n1 * 1.6);
	float billow = n1 * 0.62 + n2 * 0.38;

	// Curling volumetric smoke puff silhouette.
	float puff = (1.0 - smoothstep(0.18, 0.95, r + (0.5 - billow) * 0.45));
	float alpha = smoothstep(0.16, 0.68, puff) * COLOR.a;

	// Dark charcoal soot lit from inside by warm fire glow (COLOR.r carries ember heat!).
	vec3 soot_dark = vec3(0.04, 0.028, 0.026);
	vec3 soot_mid = vec3(0.16, 0.12, 0.11);
	vec3 ember_lit = vec3(1.0, 0.32, 0.04);

	float heat = clamp(COLOR.r * (1.0 - r * 0.85) * billow, 0.0, 1.0);
	ALBEDO = mix(soot_dark, soot_mid, billow * 0.75);
	EMISSION = ember_lit * pow(heat, 1.6) * 2.4;
	ALPHA = clamp(alpha * 0.86, 0.0, 0.88);
}
