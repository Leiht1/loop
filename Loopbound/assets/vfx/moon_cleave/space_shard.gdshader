shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 obsidian_color : source_color = vec4(0.032, 0.036, 0.042, 1.0);
uniform vec4 steel_rim : source_color = vec4(0.56, 0.60, 0.66, 1.0);
uniform vec4 mirror_edge : source_color = vec4(0.97, 0.98, 1.0, 1.0);

void fragment() {
	// Crisp hard-faceted smoked-mirror obsidian glass with blinding chrome-silver reflections!
	vec3 f_norm = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 view_dir = normalize(-VERTEX);
	float ndv = abs(dot(f_norm, view_dir));
	float fresnel = pow(1.0 - ndv, 2.0);
	float glint = pow(clamp(dot(f_norm, normalize(vec3(0.35, 0.84, 0.42))), 0.0, 1.0), 6.0);
	float glint2 = pow(clamp(dot(f_norm, normalize(vec3(-0.62, 0.55, -0.55))), 0.0, 1.0), 8.0);

	vec3 col = mix(obsidian_color.rgb, steel_rim.rgb, clamp(fresnel * 1.15, 0.0, 1.0));
	vec3 em = steel_rim.rgb * (0.28 + fresnel * 2.4)
		+ mirror_edge.rgb * ((glint + glint2 * 0.7) * 5.2 + pow(fresnel, 3.6) * 4.4);

	ALBEDO = col;
	EMISSION = em * COLOR.rgb;
	ALPHA = clamp((0.90 + fresnel * 0.10) * COLOR.a, 0.0, 1.0);
}
