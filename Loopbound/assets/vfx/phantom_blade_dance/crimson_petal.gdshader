shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

void fragment() {
	vec3 view_dir = normalize(-VERTEX);
	vec3 f_norm = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float ndv = abs(dot(f_norm, view_dir));
	float fresnel = pow(1.0 - ndv, 2.0);
	float lit = clamp(dot(f_norm, normalize(vec3(0.35, 0.85, 0.40))) * 0.5 + 0.5, 0.0, 1.0);

	// Rich arterial crimson -> glowing vermilion tip -> delicate gold rim glint!
	vec3 dark_crimson = vec3(0.38, 0.02, 0.04);
	vec3 bright_vermilion = vec3(0.98, 0.14, 0.16);
	vec3 gold_rim = vec3(1.0, 0.80, 0.32);

	vec3 col = mix(dark_crimson, bright_vermilion, clamp(UV.y * 0.85 + lit * 0.35, 0.0, 1.0));
	vec3 em = col * (0.75 + lit * 0.55) + gold_rim * (pow(fresnel, 2.8) * 1.65);

	ALBEDO = col;
	EMISSION = em * COLOR.rgb;
	ALPHA = clamp(0.92 * COLOR.a, 0.0, 1.0);
}
