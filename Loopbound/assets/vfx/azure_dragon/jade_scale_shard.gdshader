shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 jade_core : source_color = vec4(0.05, 0.34, 0.28, 1.0);
uniform vec4 emerald_rim : source_color = vec4(0.18, 0.92, 0.68, 1.0);
uniform vec4 gold_glint : source_color = vec4(1.0, 0.86, 0.38, 1.0);

void fragment() {
	vec3 f_norm = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 view_dir = normalize(-VERTEX);
	float ndv = abs(dot(f_norm, view_dir));
	float fresnel = pow(1.0 - ndv, 2.0);
	float glint = pow(clamp(dot(f_norm, normalize(vec3(0.4, 0.85, 0.35))), 0.0, 1.0), 6.0);

	vec3 col = mix(jade_core.rgb, emerald_rim.rgb, clamp(fresnel * 1.15, 0.0, 1.0));
	vec3 em = emerald_rim.rgb * (0.45 + fresnel * 2.4)
		+ gold_glint.rgb * (glint * 4.8 + pow(fresnel, 3.6) * 3.8);

	ALBEDO = col;
	EMISSION = em * COLOR.rgb;
	ALPHA = clamp((0.88 + fresnel * 0.12) * COLOR.a, 0.0, 1.0);
}
