shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 强化闪避落点凝形专属：精致冷白菲涅尔边缘轮廓流光（Rim Sheen），绝不整身泛白过曝
uniform vec3 rim_color : source_color = vec3(0.92, 0.97, 1.0);
uniform vec3 jade_tint : source_color = vec3(0.74, 0.89, 0.98);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float rim_power : hint_range(1.5, 6.0) = 2.75;
uniform float rim_hdr : hint_range(0.8, 3.0) = 2.15;
uniform float opacity_scale : hint_range(0.0, 1.0) = 0.92;

varying float v_local_y;

void vertex() {
	v_local_y = VERTEX.y;
}

void fragment() {
	vec3 nrm = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	float ndotv = clamp(dot(nrm, view_dir), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, rim_power);
	float rim_tight = pow(1.0 - ndotv, rim_power + 1.5);

	// 沿角色身形自下而上掠过的冷白玉光流光带
	float h_norm = clamp(v_local_y / 1.80, 0.0, 1.0);
	float sweep_center = mix(-0.12, 1.18, progress);
	float sheen_band = exp(-pow((h_norm - sweep_center) / 0.28, 2.0));

	float fade_in = smoothstep(0.0, 0.14, progress);
	float fade_out = pow(1.0 - progress, 1.45);
	float env = fade_in * fade_out;

	float edge_weight = clamp((rim * 0.78 + rim_tight * 0.65) * (0.52 + 0.78 * sheen_band), 0.0, 1.0);
	vec3 col = mix(jade_tint, rim_color, clamp(rim_tight * 1.15 + sheen_band * 0.35, 0.0, 1.0)) * rim_hdr;

	float alpha = clamp(edge_weight * env * opacity_scale, 0.0, 0.90);
	if (alpha < 0.012) {
		discard;
	}

	ALBEDO = col;
	ALPHA = alpha;
}
