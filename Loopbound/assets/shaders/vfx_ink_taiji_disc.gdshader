shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// =============================================================================
// 玄墨（水墨）太极圆盘着色器（vfx_ink_taiji_disc.gdshader）
// - 用于斩马刀 4 技能（断空霸斩）腾空蓄力脚下水墨太极法阵
// - blend_mix + unshaded + fog_disabled + cull_disabled + DEPTH_TEXTURE 软化
// - 结合 tex_ink_brush_noise_gray.png 与 fire_slash_erosion.png 赋予真实毛笔水墨质感
// - 高对比黑白分明：实心漆黑浓墨阴鱼(#000000) + 亮宣白阳鱼(#EEF2F8~#FFFFFF) + 水墨外环与八方卦痕 + 外缘柔和宣白水晕托底
// =============================================================================

uniform sampler2D brush_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D erosion_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform float reveal_progress : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;
uniform float depth_softness : hint_range(0.02, 1.00) = 0.16;

float compute_depth_soft(vec2 screen_uv, float frag_view_z, mat4 inv_proj, float soft_dist) {
	float raw_d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 upos = inv_proj * vec4(screen_uv * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(abs(upos.w), 0.00001);
	return clamp(smoothstep(0.0, max(soft_dist, 0.02), scene_z - frag_view_z), 0.0, 1.0);
}

void fragment() {
	float frag_z = -VERTEX.z;
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	if (r >= 0.99) {
		discard;
	}

	float ang = atan(p.y, p.x); // -PI..PI
	float ang01 = (ang + 3.14159265) / 6.28318530;

	// 极坐标笔触噪点 + 柔和流体扰动
	vec2 polar_uv = vec2(ang01 * 2.0 + TIME * 0.04, r * 1.45) + vec2(seed_offset * 0.17, seed_offset * 0.11);
	float brush_n = texture(brush_noise_tex, polar_uv).r;
	float fluid_n = texture(erosion_noise_tex, UV * 2.2 + vec2(TIME * 0.03, -TIME * 0.02) + seed_offset * 0.13).r;
	float ink_noise = clamp(brush_n * 0.65 + fluid_n * 0.35, 0.0, 1.0);

	// 入场由中心迅速水墨展开
	float rev_r = mix(0.05, 1.15, pow(clamp(reveal_progress, 0.0, 1.0), 0.50));
	float rev_mask = 1.0 - smoothstep(rev_r - 0.12, rev_r + 0.03, r + (fluid_n - 0.5) * 0.08);
	if (rev_mask <= 0.003) {
		discard;
	}

	// 轻微毛笔墨韵位移（保持太极经典结构清晰的同时去掉死板矢量感）
	vec2 p_ink = p + (vec2(fluid_n, brush_n) - vec2(0.5)) * 0.026 * smoothstep(0.05, 0.50, r);
	float r_ink = length(p_ink);

	// -------------------------------------------------------------------------
	// 1) 核心经典双鱼太极（半径 R_CORE = 0.58）
	// -------------------------------------------------------------------------
	float R_CORE = 0.58;
	float R_HALF = R_CORE * 0.5;
	float R_EYE  = R_CORE * 0.152;

	float core_mask = 1.0 - smoothstep(R_CORE - 0.020, R_CORE + 0.014, r_ink);

	// 太极 S 曲线划分：右侧默认阳(+1)，左侧默认阴(-1)，再用上下两半圆修正
	float d_top = length(p_ink - vec2(0.0, R_HALF));
	float d_bot = length(p_ink - vec2(0.0, -R_HALF));
	float edge_w = 0.018 + (brush_n - 0.5) * 0.008;

	// yang_val: 1.0 = 亮宣白阳鱼, 0.0 = 漆黑浓墨阴鱼
	float yang_val = smoothstep(-edge_w, edge_w, p_ink.x);
	// 上半圆归阳（白鱼头），下半圆归阴（黑鱼头）
	yang_val = mix(yang_val, 1.0, 1.0 - smoothstep(R_HALF - edge_w, R_HALF + edge_w, d_top));
	yang_val = mix(yang_val, 0.0, 1.0 - smoothstep(R_HALF - edge_w, R_HALF + edge_w, d_bot));
	// 鱼眼反转：上阳鱼内嵌漆黑阴眼，下阴鱼内嵌亮白阳眼
	float eye_top = 1.0 - smoothstep(R_EYE - 0.014, R_EYE + 0.010, d_top);
	float eye_bot = 1.0 - smoothstep(R_EYE - 0.014, R_EYE + 0.010, d_bot);
	yang_val = mix(yang_val, 0.0, eye_top);
	yang_val = mix(yang_val, 1.0, eye_bot);

	// 核心外沿细墨描圈
	float core_rim = exp(-pow((r_ink - R_CORE) / 0.022, 2.0)) * (0.75 + 0.25 * brush_n);

	// -------------------------------------------------------------------------
	// 2) 外圈水墨飞白环 + 八方简笔卦痕（r = 0.65 ~ 0.85）
	// -------------------------------------------------------------------------
	float outer_ring_w = 0.032 + (brush_n - 0.5) * 0.018;
	float outer_ring = exp(-pow((r_ink - 0.82) / outer_ring_w, 2.0)) * smoothstep(0.18, 0.72, brush_n + 0.25);

	// 八方三爻简笔墨痕（位于 r = 0.65 ~ 0.76 环带内）
	float sector = ang01 * 8.0;
	float sec_idx = floor(sector);
	float sec_u = fract(sector) - 0.5; // -0.5..0.5
	float in_bar_ang = 1.0 - smoothstep(0.24, 0.30, abs(sec_u));
	// 三道同心爻线
	float bar0 = exp(-pow((r_ink - 0.665) / 0.014, 2.0));
	float bar1 = exp(-pow((r_ink - 0.710) / 0.014, 2.0));
	float bar2 = exp(-pow((r_ink - 0.755) / 0.014, 2.0));
	// 按卦位索引做阴阳断续（部分爻中间断开）
	int idx_i = int(mod(sec_idx, 8.0));
	float gap_cut = smoothstep(0.045, 0.085, abs(sec_u));
	float b0_mask = ((idx_i == 1 || idx_i == 3 || idx_i == 5 || idx_i == 7) ? gap_cut : 1.0);
	float b1_mask = ((idx_i == 2 || idx_i == 3 || idx_i == 6 || idx_i == 7) ? gap_cut : 1.0);
	float b2_mask = ((idx_i >= 4) ? gap_cut : 1.0);
	float bagua_ink = clamp((bar0 * b0_mask + bar1 * b1_mask + bar2 * b2_mask) * in_bar_ang * (0.75 + 0.25 * brush_n), 0.0, 1.0);

	// -------------------------------------------------------------------------
	// 3) 外围柔和亮宣白水晕托底（让整个太极圆盘在暗场景下悬浮分明）
	// -------------------------------------------------------------------------
	float aura_band = (1.0 - smoothstep(0.62, 0.96, r + (ink_noise - 0.5) * 0.12))
		* smoothstep(0.99, 0.88, r);

	// 合成最终色彩与不透明度
	vec3 c_black_pure = vec3(0.000, 0.000, 0.000);
	vec3 c_black_ink  = vec3(0.020, 0.024, 0.032);
	vec3 c_paper_w    = vec3(0.933, 0.949, 0.973); // #EEF2F8
	vec3 c_pure_w     = vec3(1.000, 1.000, 1.000);
	vec3 c_aura_w     = vec3(0.867, 0.890, 0.925); // #DDE3EC

	// 太极内部黑白笔触纹理微调
	vec3 yin_col  = mix(c_black_pure, c_black_ink, ink_noise * 0.65);
	vec3 yang_col = mix(c_paper_w, c_pure_w, 0.45 + ink_noise * 0.55);
	vec3 core_rgb = mix(yin_col, yang_col, yang_val);

	// 外圈墨环 + 卦象：纯黑重墨压在亮宣白托底上
	float ring_dark = clamp(max(max(outer_ring, bagua_ink), core_rim * 0.85), 0.0, 1.0);
	vec3 bg_aura_rgb = mix(c_aura_w, c_paper_w, smoothstep(0.20, 0.78, aura_band));
	vec3 final_rgb = mix(bg_aura_rgb, c_black_pure, smoothstep(0.18, 0.62, ring_dark));
	final_rgb = mix(final_rgb, core_rgb, core_mask);

	// 不透明度：太极主体（阴鱼 0.98~1.0、阳鱼 0.92~0.96）、墨环/卦痕 0.96、外围宣白水晕 0.52~0.76
	float core_alpha = mix(0.99, 0.93, yang_val) * core_mask;
	float ring_alpha = smoothstep(0.08, 0.55, ring_dark) * 0.96;
	float aura_alpha = smoothstep(0.04, 0.55, aura_band) * mix(0.42, 0.72, ink_noise);
	float base_alpha = max(max(core_alpha, ring_alpha), aura_alpha);

	// 退场：靠笔触噪点侵蚀收窄，仅最后 20% 柔和淡出
	float diss_u = clamp(dissolve_progress, 0.0, 1.0);
	float diss_keep = smoothstep(diss_u * 1.18 - 0.06, diss_u * 1.18 + 0.10, ink_noise * 0.62 + base_alpha * 0.48);
	float tail_fade = 1.0 - smoothstep(0.80, 1.00, diss_u);
	float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);

	float final_alpha = clamp(base_alpha * rev_mask * diss_keep * tail_fade * depth_fade, 0.0, 1.00);
	if (final_alpha < 0.008) {
		discard;
	}

	ALBEDO = final_rgb;
	ALPHA = final_alpha;
}
