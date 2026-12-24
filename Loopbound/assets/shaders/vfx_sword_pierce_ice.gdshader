shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 固态青白冰晶穿刺着色器（vfx_sword_pierce_ice.gdshader）
// 1:1 对齐已定稿 vfx_ice_slash_wave.gdshader 材质规范：
// - 全程 blend_mix 半实心磨砂固态冰层（零 blend_add 电浆感、零电蓝/紫色）
// - 固定色盘：#F2FFFF 极地霜白 -> #8CEEE8/#B5F7F2 浅冰青/淡碧青 -> #1D5B6E/#2B7A8C 深海青蓝
// - 压低全局 HDR，靠 crystal_noise_tex 呈现晶面明暗棱角反差与大块多边形剥落脆裂
// shader_role:
//   0 = 固态冰晶穿刺主矛（tex_sword_pierce_ice_spear_gray.png 静态采样绝不滚动防矛尖错位，仅叠极轻晶格折射）
//   1 = 冷白寒霜定向星芒爆闪（tex_sword_pierce_burst_gray.png 静态采样 + 晶格硬边碎裂）
//   4 = 垂直破空碎霜细弧（1:1 对齐肩宽极细规格，用 crystal_noise 强侵蚀成断续碎霜细弧，alpha 0.45~0.55）
// =============================================================================

uniform int shader_role : hint_range(0, 4) = 0;

uniform sampler2D ice_spear_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D crystal_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D burst_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D ice_lut : source_color, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// 小阈值压掉暗底噪至 0
uniform float dark_floor : hint_range(0.0, 0.20) = 0.048;

// 晶格折射与极慢冻结流速（近乎静止）
uniform float crystal_tile_u : hint_range(0.5, 6.0) = 2.10;
uniform float crystal_tile_v : hint_range(0.5, 4.0) = 1.40;
uniform float flow_speed_a : hint_range(0.0, 2.0) = 0.08;
uniform float flow_speed_b : hint_range(0.0, 2.0) = 0.14;
uniform float refraction_strength : hint_range(0.0, 0.06) = 0.010;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

// 突刺展开、峰值定格凝滞与大块多边形剥落参数
uniform float thrust_head : hint_range(0.0, 1.25) = 1.0;
uniform float thrust_tail : hint_range(0.0, 1.00) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float freeze_glint : hint_range(0.0, 1.0) = 0.0;

// 极克制自发光 HDR 与深度软化
uniform float core_hdr : hint_range(1.00, 1.32) = 1.14;
uniform float burst_intensity : hint_range(0.40, 1.80) = 1.15;
uniform float depth_softness : hint_range(0.02, 1.20) = 0.22;

varying float v_sheet_phase;
varying float v_is_cone;
varying float v_sheet_weight;

void vertex() {
	v_sheet_phase = COLOR.r;
	v_is_cone = COLOR.g;
	v_sheet_weight = COLOR.a;
}

float clean_luma(float raw_v, float floor_t) {
	return smoothstep(floor_t, 1.0, raw_v);
}

float compute_depth_soft(vec2 screen_uv, float frag_view_z, mat4 inv_proj, float soft_dist) {
	float raw_d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 upos = inv_proj * vec4(screen_uv * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(abs(upos.w), 0.00001);
	return clamp(smoothstep(0.0, max(soft_dist, 0.02), scene_z - frag_view_z), 0.0, 1.0);
}

// 严格锁死冰川青白色盘（零电光蓝、零紫色）
vec3 enforce_glacial_cyan(vec3 rgb, float white_t) {
	vec3 out_rgb = rgb;
	out_rgb.r = min(out_rgb.r, mix(out_rgb.g * 0.72, out_rgb.g * 0.96, white_t));
	out_rgb.b = min(out_rgb.b, mix(out_rgb.g * 1.12, out_rgb.g * 1.02, white_t));
	return out_rgb;
}

void fragment() {
	float frag_z = -VERTEX.z;

	if (shader_role == 4) {
		// =====================================================================
		// 角色 4：垂直破空断续碎霜细弧（紧凑肩宽极细规格，alpha 0.45~0.55，非闭合圆环）
		// UV.x = 环周 0..1，UV.y = 径向 0(内缘) -> 1(外缘)
		// =====================================================================
		float ang_u = UV.x;
		float rad_v = clamp(UV.y, 0.0, 1.0);
		float is_outer = step(0.5, v_is_cone);
		float phase = seed_offset + v_sheet_phase * 5.7;

		// 用晶格噪点强侵蚀成断续碎霜细弧（彻底打断闭合圆环感）
		vec2 cn_uv1 = vec2(ang_u * 2.4 + phase * 0.31, rad_v * 1.5 + TIME * 0.08);
		vec2 cn_uv2 = vec2(ang_u * 5.2 - phase * 0.47, rad_v * 2.2 - TIME * 0.11);
		float cn1 = smoothstep(0.08, 0.90, texture(crystal_noise_tex, cn_uv1).r);
		float cn2 = smoothstep(0.08, 0.90, texture(crystal_noise_tex, cn_uv2).r);
		float poly_break = cn1 * 0.64 + cn2 * 0.36;
		float arc_break = smoothstep(mix(0.38, 0.46, is_outer), mix(0.66, 0.74, is_outer), poly_break);
		if (arc_break < 0.02) {
			discard;
		}

		// 极细锐利碎霜锋线
		float center_v = mix(0.48, 0.52, is_outer);
		float half_band = mix(0.11, 0.14, is_outer);
		float warped_v = rad_v + (cn2 - 0.5) * 0.07;
		float band_dist = abs(warped_v - center_v) / half_band;
		float razor_line = pow(clamp(1.0 - smoothstep(0.06, 1.0, band_dist), 0.0, 1.0), 1.40);
		float radial_guard = smoothstep(0.0, 0.12, rad_v) * smoothstep(1.0, 0.86, rad_v);

		// 硬边多边形脆裂消散
		float survival = poly_break * 0.62 + razor_line * 0.34 + (1.0 - is_outer) * 0.06;
		float diss_t = dissolve_progress * 1.24;
		float hard_shatter = smoothstep(diss_t - 0.018, diss_t + 0.018, survival);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float mask = razor_line * radial_guard * arc_break * hard_shatter * v_sheet_weight;
		if (mask < 0.01) {
			discard;
		}

		float shade_val = clamp(mix(0.56, 0.94, razor_line * 0.62 + cn1 * 0.38) - is_outer * 0.16, 0.0, 1.0);
		vec4 lut_c = texture(ice_lut, vec2(shade_val, 0.5));
		vec3 safe_rgb = enforce_glacial_cyan(lut_c.rgb, smoothstep(0.80, 0.98, shade_val));
		ALBEDO = safe_rgb * mix(1.0, core_hdr, smoothstep(0.82, 0.98, shade_val));
		// 严格控制在 0.45 ~ 0.55 轻灵碎霜透明度
		ALPHA = clamp(mask * depth_fade * mix(0.54, 0.46, is_outer), 0.0, 0.55);
	} else if (shader_role == 1) {
		// =====================================================================
		// 角色 1：冷白寒霜定向爆闪（burst_tex 静态采样 + 晶格硬边碎裂）
		// =====================================================================
		vec2 uv = clamp(UV, vec2(0.0), vec2(1.0));
		float edge_guard = smoothstep(0.0, 0.06, uv.x) * smoothstep(1.0, 0.92, uv.x)
			* smoothstep(0.0, 0.08, uv.y) * smoothstep(1.0, 0.92, uv.y);
		if (edge_guard <= 0.004) {
			discard;
		}
		float phase = seed_offset + v_sheet_phase * 5.3;
		float cn = smoothstep(0.08, 0.90, texture(crystal_noise_tex, vec2(uv.x * 2.0 + phase * 0.31, uv.y * 2.0)).r);
		vec2 b_uv = clamp(uv + (vec2(cn, 1.0 - cn) - vec2(0.5)) * 0.010, vec2(0.004), vec2(0.996));
		float burst_raw = clean_luma(texture(burst_tex, b_uv).r, dark_floor * 1.20);
		// 过滤细碎暗噪点，保留主体冷白星芒
		float burst_clean = smoothstep(0.10, 0.84, burst_raw);

		float diss_t = dissolve_progress * 1.20;
		float hard_shatter = smoothstep(diss_t - 0.022, diss_t + 0.022, burst_clean * 0.58 + cn * 0.48);
		float mask = burst_clean * edge_guard * hard_shatter * v_sheet_weight;
		if (mask < 0.01) {
			discard;
		}
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float shade_val = clamp(0.46 + burst_clean * 0.50 + freeze_glint * 0.10, 0.0, 1.0);
		vec4 lut_c = texture(ice_lut, vec2(shade_val, 0.5));
		vec3 safe_rgb = enforce_glacial_cyan(lut_c.rgb, smoothstep(0.76, 0.98, shade_val));
		float hdr_t = smoothstep(0.76, 0.96, shade_val);
		ALBEDO = safe_rgb * mix(1.0, core_hdr * clamp(burst_intensity, 0.9, 1.18), hdr_t);
		ALPHA = clamp(mask * depth_fade * 0.86, 0.0, 0.88);
	} else {
		// =====================================================================
		// 角色 0：固态棱面冰晶穿刺主矛（静态 ice_spear_tex 不滚动 + 极轻晶格折射 + 大块多边形剥落）
		// U = 剑根 0 -> 矛尖 1，V = 横向 0 -> 1（V = 0.5 正中轴）
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);
		float across = abs(v - 0.5) * 2.0;

		// 1. 极速前刺展开包络（前沿顺着矛尖推进）
		float head_lead = thrust_head - u - across * 0.065;
		if (head_lead <= -0.005) {
			discard;
		}
		float head_reveal = smoothstep(0.0, 0.052, head_lead);

		// 2. 采样大尺度 Voronoi 晶格噪点（极慢近静止，驱动晶面明暗棱角与大块剥落）
		float phase = seed_offset + v_sheet_phase * 4.3;
		vec2 c_uv1 = vec2(u * crystal_tile_u + TIME * flow_speed_a + phase * 0.31, v * crystal_tile_v + v_sheet_phase * 1.3);
		vec2 c_uv2 = vec2(u * (crystal_tile_u * 1.52) - TIME * flow_speed_b - phase * 0.47, v * (crystal_tile_v * 1.42) + 0.37);
		float cry1 = smoothstep(0.08, 0.92, texture(crystal_noise_tex, c_uv1).r);
		float cry2 = smoothstep(0.08, 0.92, texture(crystal_noise_tex, c_uv2).r);
		float poly_cell = clamp(cry1 * 0.72 + cry2 * 0.28, 0.0, 1.0);
		float facet_ridge = smoothstep(0.68, 0.94, max(cry1, cry2 * 0.85));
		float facet_shade = smoothstep(0.22, 0.78, cry1 * 0.78 + (1.0 - cry2) * 0.22);

		// 3. 静态采样冰晶矛主图（绝不滚动主图防矛尖错位，仅叠极轻晶格折射）
		vec2 refract_off = (vec2(cry1, cry2) - vec2(0.5)) * refraction_strength * mix(0.25, 0.85, across);
		vec2 spear_uv = clamp(vec2(u, v) + refract_off, vec2(0.004), vec2(0.996));
		float raw_spear = texture(ice_spear_tex, spear_uv).r;
		float spear_luma = clean_luma(raw_spear, dark_floor);
		// 硬边实体冰矛轮廓（滤除极暗底噪与细碎微点）
		float solid_spear = smoothstep(0.07, 0.34, spear_luma);

		// 四周安全防矩形边界护栏
		float border_guard = smoothstep(0.0, 0.032, u) * smoothstep(1.0, 0.975, u)
			* smoothstep(1.0, 0.91, across);

		// 4. 尾端推进与大块多边形剥落脆裂（非整体淡出）
		float tail_edge = thrust_tail + (1.0 - poly_cell) * 0.14 + across * 0.07;
		float tail_mask = smoothstep(tail_edge - 0.018, tail_edge + 0.055, u);

		float shatter_field = poly_cell * 0.66 + spear_luma * 0.22 + u * 0.12 - across * 0.12;
		float diss_thresh = dissolve_progress * 1.24;
		float hard_shatter = smoothstep(diss_thresh - 0.016, diss_thresh + 0.016, shatter_field);
		float crack_rim = smoothstep(0.05, 0.14, dissolve_progress) * (1.0 - smoothstep(0.0, 0.045, abs(shatter_field - diss_thresh))) * hard_shatter;

		// 外包枪锥视角柔化，杜绝侧视角折线
		float view_ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
		float cone_soft = mix(1.0, smoothstep(0.14, 0.58, view_ndv) * 0.82, v_is_cone);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);

		float structure_mask = border_guard * head_reveal * tail_mask * hard_shatter * cone_soft * solid_spear;
		if (structure_mask < 0.01) {
			discard;
		}

		// 5. 固态冰晶明暗着色：利用原图灰度棱面 + crystal_noise 切面反差 + 矛尖霜白高光
		float axis_ridge = exp(-across * across * 16.0) * smoothstep(0.15, 0.95, u);
		float view_fresnel = pow(clamp(1.0 - view_ndv, 0.0, 1.0), 2.2);
		float shade_val = clamp(
			mix(0.18, 0.72, spear_luma * 0.68 + facet_shade * 0.32)
			+ facet_ridge * 0.22
			+ axis_ridge * 0.22
			+ view_fresnel * 0.12
			+ freeze_glint * 0.16
			+ crack_rim * 0.30,
			0.0, 1.0
		);
		vec4 lut_rgba = texture(ice_lut, vec2(shade_val, 0.5));
		float white_core_t = smoothstep(0.84, 0.99, shade_val);
		vec3 safe_rgb = enforce_glacial_cyan(lut_rgba.rgb, white_core_t);

		float hdr_t = smoothstep(0.82, 0.98, shade_val);
		vec3 final_rgb = safe_rgb * mix(1.0, core_hdr, hdr_t) + vec3(0.18, 0.26, 0.26) * crack_rim;

		float solid_alpha = clamp(mix(0.84, 0.96, spear_luma * 0.55 + axis_ridge * 0.30 + facet_shade * 0.15) * structure_mask * depth_fade * v_sheet_weight, 0.0, 0.96);
		if (solid_alpha < 0.01) {
			discard;
		}

		ALBEDO = final_rgb;
		ALPHA = solid_alpha;
	}
}
