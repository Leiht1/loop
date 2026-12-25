shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 弹反霸体无敌专属：清冷高级的白金/淡流金 Fresnel 边缘轮廓光（material_overlay）
// 严格保护角色正面与内部区域 alpha = 0，100% 保留服饰、发丝与暗色细节，绝不把人物染成金色。
uniform vec3 rim_core_color : source_color = vec3(1.0, 0.97, 0.84);
uniform vec3 rim_edge_color : source_color = vec3(0.98, 0.82, 0.44);
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float rim_power : hint_range(2.0, 6.0) = 3.8;
uniform float edge_min : hint_range(0.0, 0.8) = 0.20;
uniform float edge_max : hint_range(0.2, 1.0) = 0.78;
uniform float rim_hdr : hint_range(0.8, 3.5) = 2.35;
uniform float opacity_scale : hint_range(0.0, 1.0) = 0.88;

varying float v_local_y;

void vertex() {
	v_local_y = VERTEX.y;
}

void fragment() {
	if (intensity <= 0.001) {
		discard;
	}
	vec3 nrm = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	float ndotv = clamp(dot(nrm, view_dir), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, rim_power);
	float rim_mask = smoothstep(edge_min, edge_max, fresnel);
	if (rim_mask <= 0.005) {
		discard;
	}

	// 极克制的纵向微弱流动呼吸感
	float breath = 0.88 + 0.12 * sin(v_local_y * 3.6 - TIME * 4.2);
	float core_blend = smoothstep(0.35, 0.92, rim_mask);
	vec3 col = mix(rim_edge_color, rim_core_color, core_blend) * (rim_hdr * breath);

	float alpha = clamp(rim_mask * intensity * opacity_scale * breath, 0.0, 0.90);
	if (alpha < 0.01) {
		discard;
	}

	ALBEDO = col;
	ALPHA = alpha;
}
