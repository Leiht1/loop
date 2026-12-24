shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 冰系共鸣碎晶星芒爆心着色器（vfx_res_ice_shatter_burst.gdshader）
// - 采样 tex_res_ice_shatter_burst_gray.png（Repeat 关，Clamp），先压掉 <0.04 暗底噪
// - color_mode = 0：寒雷碎甲固态冰川棱面硬晶色盘（#345368 -> #BFE8F5 -> #F7FCFF，压低 HDR 防电浆糊屏）
// - color_mode = 1：寒江雪黑白高对比墨霜碎芒（采样 tex_ink_marble_flow.png，ALBEDO 与 ALPHA 解耦，无白框）
// =============================================================================

uniform int color_mode : hint_range(0, 1) = 0;

uniform sampler2D burst_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D crystal_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D ink_marble_tex : repeat_enable, filter_linear_mipmap;

uniform float luma_floor : hint_range(0.02, 0.14) = 0.045;
uniform float reveal_progress : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float freeze_glint : hint_range(0.0, 1.0) = 0.0;
uniform float opacity_scale : hint_range(0.0, 1.2) = 0.94;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered);
	if (dist >= 0.485) {
		discard;
	}

	// 数学径向软裁切防方框边
	float radial_guard = 1.0 - smoothstep(0.41, 0.482, dist);

	// 压掉 <0.04 的暗底噪
	float raw = texture(burst_tex, UV).r;
	float luma = smoothstep(luma_floor, 0.92, raw);
	if (luma <= 0.008) {
		discard;
	}

	// 晶格噪点驱动硬边块状碎裂
	vec2 cn_uv1 = UV * 3.1 + vec2(seed_offset * 0.17, seed_offset * 0.29);
	vec2 cn_uv2 = UV * 6.4 + vec2(0.31 - seed_offset * 0.13, 0.19 + seed_offset * 0.23);
	float cn1 = smoothstep(0.08, 0.92, texture(crystal_noise_tex, cn_uv1).r);
	float cn2 = smoothstep(0.08, 0.92, texture(crystal_noise_tex, cn_uv2).r);
	float cell = cn1 * 0.65 + cn2 * 0.35;

	// 由中心高速炸开
	float reveal_r = mix(0.06, 0.52, pow(clamp(reveal_progress, 0.0, 1.0), 0.45));
	float reveal_mask = 1.0 - smoothstep(reveal_r - 0.07, reveal_r + 0.02, dist + (cn2 - 0.5) * 0.035);
	if (reveal_mask <= 0.005) {
		discard;
	}

	// 峰值定格后按晶格硬边块状碎裂剥落
	float center_hold = 1.0 - smoothstep(0.04, 0.44, dist);
	float shatter_field = cell * 0.56 + luma * 0.28 + center_hold * 0.18;
	float diss_t = dissolve_progress * 1.25;
	float hard_shatter = smoothstep(diss_t - 0.022, diss_t + 0.022, shatter_field);
	float crack_edge = smoothstep(0.05, 0.15, dissolve_progress) * (1.0 - smoothstep(0.0, 0.045, abs(shatter_field - diss_t))) * hard_shatter;
	if (hard_shatter <= 0.005) {
		discard;
	}

	float body_mask = smoothstep(0.04, 0.26, luma);
	vec3 final_rgb;
	float final_alpha;

	if (color_mode == 0) {
		// 冰川硬晶色盘：深冷岩青灰 #345368 -> 冰川浅灰青 #BFE8F5 -> 冷银白 #F7FCFF
		vec3 deep_rock = vec3(0.204, 0.325, 0.408);
		vec3 glacier_mid = vec3(0.749, 0.910, 0.961);
		vec3 frost_white = vec3(0.969, 0.988, 1.000);
		float facet = clamp(luma * 0.72 + cell * 0.24 + freeze_glint * 0.14 + crack_edge * 0.24, 0.0, 1.0);
		vec3 c = mix(deep_rock, glacier_mid, smoothstep(0.12, 0.62, facet));
		c = mix(c, frost_white, smoothstep(0.56, 0.92, facet));
		// 严格压低 HDR，保持半实心磨砂硬质，绝不糊成电浆
		float hdr_boost = mix(1.0, 1.16, smoothstep(0.82, 1.0, facet));
		final_rgb = c * hdr_boost + vec3(0.12, 0.18, 0.20) * crack_edge;
		final_alpha = clamp(mix(0.62, 0.96, luma) * body_mask * radial_guard * reveal_mask * hard_shatter * opacity_scale, 0.0, 0.96);
	} else {
		// 寒江雪黑白高对比墨霜碎芒：直接采样 tex_ink_marble_flow.png，ALBEDO 与 ALPHA 彻底解耦
		vec2 m_uv = UV * 1.85 + vec2(seed_offset * 0.11, -seed_offset * 0.17);
		float marble = texture(ink_marble_tex, m_uv).r;
		float ink_band = smoothstep(0.26, 0.76, marble * 0.72 + cell * 0.28);
		vec3 deep_ink = vec3(0.032, 0.038, 0.048);
		vec3 frost_paper = vec3(0.955, 0.978, 0.992);
		// 中心棱锋偏宣白霜白，外延纹理交错漆黑浓墨
		float frost_w = clamp(ink_band * 0.74 + luma * 0.28 + freeze_glint * 0.12 - (1.0 - center_hold) * 0.18, 0.0, 1.0);
		final_rgb = mix(deep_ink, frost_paper, smoothstep(0.32, 0.74, frost_w));
		final_alpha = clamp(mix(0.70, 0.96, luma) * body_mask * radial_guard * reveal_mask * hard_shatter * opacity_scale, 0.0, 0.96);
	}

	if (final_alpha < 0.008) {
		discard;
	}
	ALBEDO = final_rgb;
	ALPHA = final_alpha;
}
