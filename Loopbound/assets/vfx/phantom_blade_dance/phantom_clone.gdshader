shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled;

uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float energy : hint_range(0.0, 4.0) = 1.8;
uniform float is_sword : hint_range(0.0, 1.0) = 0.0;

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
	vec3 view_dir = normalize(-VERTEX);
	vec3 norm = normalize(NORMAL);
	float ndv = abs(dot(norm, view_dir));
	float fresnel = pow(1.0 - ndv, 2.0);
	float rim_sharp = pow(1.0 - ndv, 4.2);

	float ink_n = noise2(vec2(UV.x * 8.0, UV.y * 8.0 - TIME * 4.5));

	// Sumi-e Ink-Black Swordsman Phantom Core × Blazing Vermilion Crimson Rim × Gilded Gold Accent!
	vec3 ink_core = vec3(0.022, 0.006, 0.010);
	vec3 cinnabar_red = vec3(0.96, 0.08, 0.12);
	vec3 imperial_gold = vec3(1.0, 0.78, 0.24);
	vec3 hot_white = vec3(1.0, 0.94, 0.88);

	// Phantom body: dark ink silhouette framed in razor-bright vermilion flame + gold glint
	vec3 body_col = mix(ink_core, cinnabar_red, fresnel * 0.75);
	vec3 body_em = cinnabar_red * (0.28 + fresnel * 2.2 * (0.75 + 0.45 * ink_n))
		+ imperial_gold * (rim_sharp * 2.4);

	// Phantom sword: glowing arterial crimson-gold spirit blade!
	vec3 sword_col = mix(cinnabar_red, hot_white, fresnel * 0.8);
	vec3 sword_em = cinnabar_red * 1.9 + imperial_gold * (1.2 + fresnel * 1.8) + hot_white * rim_sharp * 2.2;

	vec3 final_albedo = mix(body_col, sword_col, is_sword);
	vec3 final_em = mix(body_em, sword_em, is_sword);

	ALBEDO = final_albedo;
	EMISSION = final_em * energy * alpha_mul;
	ALPHA = clamp((0.88 + fresnel * 0.12) * alpha_mul, 0.0, 1.0);
}
