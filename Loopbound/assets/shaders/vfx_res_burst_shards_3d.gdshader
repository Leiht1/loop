shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 3D 立体放射碎晶星爆网着色器（适配 vfx_mesh_burst_shards.glb）
// - UV.x 环绕 0..1，UV.y 从中心根部 0 -> 尖端 1，配合 Flat Shading 硬棱面法线
// - burst_mode = 0：炽霜爆热爆核（白金 -> 炽橙红高对比热爆）
// - burst_mode = 1：寒雷碎甲固态棱面冰晶（去过曝白坨，#F2FAFF 受光 / #9DD2E6 主体 / #345368 暗面）
// - burst_mode = 2：寒江雪“墨骨霜锋”纯净渐变（根部 #040507 -> 中段 #4A515B -> 尖端 #EEF5FC，严禁平铺波纹）
// =============================================================================

uniform int burst_mode : hint_range(0, 2) = 1;

uniform sampler2D crystal_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D burst_luma_tex : repeat_disable, filter_linear_mipmap;

uniform float reveal_progress : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float freeze_glint : hint_range(0.0, 1.0) = 0.0;
uniform float opacity_scale : hint_range(0.0, 1.2) = 0.95;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

void fragment() {
	float v = clamp(UV.y, 0.0, 1.0);
	float reach = mix(0.08, 1.08, pow(clamp(reveal_progress, 0.0, 1.0), 0.48));
	if (v > reach) {
		discard;
	}

	// 逐面硬切面法线（Flat Shading 立体棱面反差）
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 v_dir = normalize(VIEW);
	float ndv = abs(dot(flat_n, v_dir));
	float fresnel = pow(clamp(1.0 - ndv, 0.0, 1.0), 2.2);

	vec3 key_dir = normalize(vec3(0.46, 0.80, 0.38));
	float facet_lit = smoothstep(0.12, 0.88, dot(flat_n, key_dir) * 0.5 + 0.5);

	// 晶格噪点驱动末段大块硬边碎裂
	vec2 cn_uv1 = vec2(UV.x * 1.8 + seed_offset * 0.17, v * 2.2 - seed_offset * 0.13);
	vec2 cn_uv2 = vec2(UV.x * 3.6 - seed_offset * 0.11, v * 4.2 + seed_offset * 0.21);
	float cn1 = smoothstep(0.08, 0.92, texture(crystal_noise_tex, cn_uv1).r);
	float cn2 = smoothstep(0.08, 0.92, texture(crystal_noise_tex, cn_uv2).r);
	float cell = cn1 * 0.68 + cn2 * 0.32;

	float shatter_field = cell * 0.60 + (1.0 - v) * 0.28 + facet_lit * 0.12;
	float diss_t = dissolve_progress * 1.24;
	float hard_shatter = smoothstep(diss_t - 0.022, diss_t + 0.022, shatter_field);
	float crack_rim = smoothstep(0.05, 0.15, dissolve_progress) * (1.0 - smoothstep(0.0, 0.044, abs(shatter_field - diss_t))) * hard_shatter;
	if (hard_shatter <= 0.005) {
		discard;
	}

	vec3 final_rgb;
	float final_alpha;

	if (burst_mode == 0) {
		// 炽霜爆热爆核：白金中心 -> 炽橙红棱刃 -> 深焰红尖端
		vec3 core_platinum = vec3(1.00, 0.90, 0.64);   // #FFE5A3
		vec3 blaze_orange = vec3(1.00, 0.333, 0.00);   // #FF5500
		vec3 deep_ember = vec3(0.68, 0.12, 0.02);
		float heat_t = clamp((1.0 - v * 0.84) * 0.72 + facet_lit * 0.28, 0.0, 1.0);
		vec3 c = mix(deep_ember, blaze_orange, smoothstep(0.14, 0.54, heat_t));
		c = mix(c, core_platinum, smoothstep(0.54, 0.90, heat_t));
		float hdr = mix(1.08, 1.62, smoothstep(0.50, 0.96, heat_t));
		final_rgb = c * hdr + vec3(0.32, 0.14, 0.03) * crack_rim;
		final_alpha = clamp(mix(0.84, 0.96, 1.0 - v * 0.35) * hard_shatter * opacity_scale, 0.0, 0.96);
	} else if (burst_mode == 1) {
		// 寒雷碎甲固态棱面冰晶（严控压低 HDR <= 1.05，彻底去除中心过曝白坨，棱角分明）
		vec3 deep_rock = vec3(0.204, 0.325, 0.408);    // #345368 深冷岩灰暗面
		vec3 ice_body = vec3(0.616, 0.824, 0.902);     // #9DD2E6 浅冰蓝主体
		vec3 silver_lit = vec3(0.949, 0.980, 1.000);   // #F2FAFF 冷银白受光面
		// 中心略偏深冰蓝以拉开明暗立体度，外棱与受光面显冷银白
		float shade = clamp(facet_lit * 0.68 + v * 0.16 + fresnel * 0.30 + freeze_glint * 0.10 + crack_rim * 0.22, 0.0, 1.0);
		vec3 c = mix(deep_rock, ice_body, smoothstep(0.18, 0.60, shade));
		c = mix(c, silver_lit, smoothstep(0.62, 0.94, shade));
		float hdr = mix(0.96, 1.05, smoothstep(0.82, 1.0, shade));
		final_rgb = c * hdr + vec3(0.08, 0.14, 0.18) * crack_rim;
		final_alpha = clamp(mix(0.84, 0.95, fresnel * 0.35 + facet_lit * 0.30) * hard_shatter * opacity_scale, 0.0, 0.95);
	} else {
		// 寒江雪“墨骨霜锋”纯净顺滑渐变（严禁采样 tex_ink_marble_flow，零斑马迷彩）：
		// 根部实心漆黑浓墨 #040507 -> 中段润湿烟灰 #4A515B -> 尖端锐利冰川霜白 #EEF5FC + 轻棱角菲涅尔高光
		vec3 ink_root = vec3(0.016, 0.020, 0.027);     // #040507
		vec3 wet_smoke = vec3(0.290, 0.318, 0.357);    // #4A515B
		vec3 frost_tip = vec3(0.933, 0.961, 0.988);    // #EEF5FC
		vec3 grad_c = mix(ink_root, wet_smoke, smoothstep(0.12, 0.56, v));
		grad_c = mix(grad_c, frost_tip, smoothstep(0.52, 0.92, v));
		// 轻度棱面明暗与棱角霜白菲涅尔高光
		grad_c = mix(grad_c * 0.84, grad_c * 1.06, facet_lit);
		float rim_w = clamp(fresnel * 0.38 * smoothstep(0.18, 0.78, v) + freeze_glint * 0.16 * v, 0.0, 0.62);
		final_rgb = mix(grad_c, frost_tip, rim_w);
		final_alpha = clamp(0.95 * hard_shatter * opacity_scale, 0.0, 0.96);
	}

	if (final_alpha < 0.008) {
		discard;
	}
	ALBEDO = final_rgb;
	ALPHA = final_alpha;
}
