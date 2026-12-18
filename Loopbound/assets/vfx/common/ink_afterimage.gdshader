shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_always, shadows_disabled, fog_disabled;

// 水墨残影 / 强化闪避玄墨玉芒分身着色器：
// - 默认参数兼容普通闪避浓墨剪影
// - 启用 rim_strength / dissolve_bottom_up 后呈现半透明深玄墨内芯 + 高亮冷白/玄玉菲涅尔边缘光 + 自下而上水墨噪波溶解
uniform vec3 ink_core_color : source_color = vec3(0.012, 0.015, 0.022);
uniform vec3 ink_mid_color : source_color = vec3(0.055, 0.065, 0.082);
uniform vec3 dry_brush_color : source_color = vec3(0.76, 0.80, 0.84);
uniform vec3 rim_color : source_color = vec3(0.90, 0.97, 1.0);
uniform float rim_strength : hint_range(0.0, 4.0) = 0.0;
uniform float rim_power : hint_range(1.0, 6.0) = 2.6;
uniform float rim_hdr : hint_range(0.5, 3.0) = 1.95;
uniform float core_opacity : hint_range(0.10, 1.0) = 0.94;
uniform float dissolve_bottom_up : hint_range(0.0, 1.0) = 0.0;
uniform vec3 drift_dir = vec3(0.0, 0.25, 0.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed_offset = 0.0;
uniform float opacity_scale : hint_range(0.1, 1.2) = 0.94;

varying vec3 v_local_pos;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.54;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.07 + vec3(13.1, 7.7, 19.3);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_local_pos = VERTEX;
	// 残影随消散化作墨烟轻盈飘散
	float swell = pow(progress, 1.35);
	float h_mask = clamp(VERTEX.y * 0.55 + 0.15, 0.0, 1.15);
	float wisp_n = noise3(VERTEX * 4.2 + vec3(seed_offset, -progress * 2.6, seed_offset * 0.7)) - 0.5;
	VERTEX += NORMAL * (0.008 + 0.036 * swell) + vec3(wisp_n * 0.065 * swell, 0.095 * swell * h_mask, wisp_n * 0.055 * swell);
}

void fragment() {
	vec3 nrm = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	float ndotv = clamp(dot(nrm, view_dir), 0.0, 1.0);
	// 更尖锐的外轮廓菲涅尔：仅在外缘做极细飞白勾边，不发白污染内部墨色
	float fresnel_sharp = pow(1.0 - ndotv, 2.8);
	float fresnel_soft = pow(1.0 - ndotv, 1.5);

	// 域扭曲水墨笔触噪声（浓墨涡流 + 纵向枯笔拉丝）
	vec3 sample_p = v_local_pos * vec3(2.8, 4.2, 2.8) + vec3(seed_offset, -progress * 1.35, seed_offset * 0.6);
	sample_p -= drift_dir * (progress * 1.10);
	float warp = fbm3(sample_p * 1.15 + vec3(2.3, 5.1, 1.7));
	float ink_wash = fbm3(sample_p + vec3(warp * 1.65, warp * 1.25, -warp * 1.45));
	float brush_fibers = noise3(vec3(v_local_pos.x * 12.0 + warp * 2.6, v_local_pos.y * 24.0 - progress * 4.2, v_local_pos.z * 12.0));

	float ink_density = clamp(ink_wash * 0.70 + brush_fibers * 0.30, 0.0, 1.0);
	float height_grad = clamp(v_local_pos.y / 1.75, 0.0, 1.0);

	// 飞白撕裂溶解：普通模式全局水墨散逸；分身模式（dissolve_bottom_up > 0.5）自下而上噪波溶解
	float default_field = ink_density * 0.74 + (1.0 - fresnel_soft) * 0.12 + height_grad * 0.16;
	float bottom_up_field = height_grad * 0.56 + ink_density * 0.40 + fresnel_sharp * 0.08;
	float dissolve_field = mix(default_field, bottom_up_field, dissolve_bottom_up);
	float cut = pow(progress, 1.10) * 1.12;
	float edge_width = mix(0.11, 0.22, progress);
	float alpha_mask = smoothstep(cut - 0.04, cut + edge_width, dissolve_field);

	// 仅在极窄溶解断口与锐利外缘保留克制的宣纸飞白细丝（不再把整团墨烟漂白成蒸汽）
	float dissolve_edge = smoothstep(cut - 0.01, cut + 0.035, dissolve_field)
		* (1.0 - smoothstep(cut + 0.035, cut + 0.10, dissolve_field));
	float feibai = clamp(fresnel_sharp * (0.42 + 0.38 * brush_fibers) * (1.0 - progress * 0.55)
		+ dissolve_edge * brush_fibers * 0.28 * (1.0 - progress * 0.65), 0.0, 1.0);

	// 浓墨主体：从焦墨黑核渐变至青灰淡墨，始终保持高辨识度水墨黑灰调
	vec3 col = mix(ink_core_color, ink_mid_color, clamp((1.0 - ink_density) * 0.78 + fresnel_soft * 0.32 + progress * 0.20, 0.0, 1.0));
	col = mix(col, dry_brush_color, feibai * 0.42);

	// 强化闪避分身/残影模式：半透明深玄墨内芯 + 高亮冷白/玄玉菲涅尔边缘光
	float jade_rim = pow(1.0 - ndotv, rim_power);
	float rim_active = clamp(rim_strength, 0.0, 4.0);
	float rim_factor = clamp((jade_rim * (0.78 + 0.28 * brush_fibers) + dissolve_edge * 0.55) * rim_active, 0.0, 1.0);
	float life_fade = pow(1.0 - progress, 1.08);
	if (rim_active > 0.001) {
		col = mix(col, rim_color * rim_hdr, clamp(rim_factor * 0.92, 0.0, 1.0));
	}

	float interior_alpha = mix(0.76 + 0.22 * (1.0 - fresnel_soft), core_opacity, step(0.001, rim_active));
	float rim_alpha_boost = clamp(jade_rim * 0.52 * min(rim_active, 1.5), 0.0, 0.48);
	float final_alpha = clamp((interior_alpha + rim_alpha_boost) * alpha_mask * life_fade * opacity_scale, 0.0, 0.94);
	if (final_alpha < 0.015) {
		discard;
	}

	ALBEDO = col;
	EMISSION = dry_brush_color * feibai * 0.06 * life_fade;
	ALPHA = final_alpha;
}
