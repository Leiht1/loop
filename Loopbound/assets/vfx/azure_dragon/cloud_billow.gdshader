shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += noise2(p) * a;
		p = p * 2.05 + vec2(2.7, -1.3);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec3 view_dir = normalize(-VERTEX);
	vec3 norm = normalize(NORMAL);
	float ndv = abs(dot(norm, view_dir));
	float fresnel = pow(1.0 - ndv, 2.0);
	float top_lit = clamp(dot(norm, normalize(vec3(0.3, 0.9, 0.2))) * 0.5 + 0.5, 0.0, 1.0);

	float n = fbm(vec2(UV.x * 4.5 - TIME * 1.1, UV.y * 2.8 - TIME * 0.5));
	float wisp = smoothstep(0.24 + progress * 0.55, 0.80 + progress * 0.16, n);

	// Sculpted Eastern Ink-Jade & Pearl-Cloud Volume (controlled HDR so clouds NEVER wash out the scene!)
	vec3 deep_mist = vec3(0.06, 0.24, 0.22);
	vec3 pearl_cloud = vec3(0.66, 0.78, 0.76);
	vec3 gold_rim = vec3(0.95, 0.74, 0.26);

	vec3 base_col = mix(deep_mist, pearl_cloud, top_lit * 0.75 + n * 0.25);
	vec3 em = base_col * (0.42 + n * 0.28) + gold_rim * fresnel * 0.58;

	float fade = (1.0 - smoothstep(0.58, 1.0, progress)) * alpha_mul;
	ALBEDO = base_col;
	EMISSION = em * fade;
	ALPHA = clamp((0.28 + wisp * 0.36 + fresnel * 0.16) * fade, 0.0, 0.64);
}
