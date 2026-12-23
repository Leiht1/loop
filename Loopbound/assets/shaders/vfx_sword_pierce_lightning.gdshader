shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 通用穿刺载体蓝白雷枪着色器（vfx_sword_pierce_lightning.gdshader）
// 1:1 克隆自定稿纯火母版 vfx_sword_pierce_fire.gdshader，统一 uniform 接口。
// shader_role:
//   0 = 主雷枪（3D 十字交叉纵长光带 + 细长枪锥：UV.x 剑根 0 -> 枪尖 1，UV.y 横向 0 -> 1）
//       - fire_flow_tex 承接 tex_sword_pierce_lightning_flow_gray.png（静态采样，绝不滚动主图）
//       - pierce_noise_tex 承接 tex_lightning_jitter_noise_gray.png（高频锯齿沿 U 轴前喷 + 锐利微扰）
//       - 控过曝保分支细节：严格压低 R 通道自然冷蓝白 LUT（零紫色）、极细白炽芯微 HDR，外缘分叉微电弧清晰锐利
//       - 极速前刺展开 + 高频脆裂侵蚀消散 + DEPTH_TEXTURE 软混合
//   1 = 蓝白锐利电闪（burst_tex 静态定向星芒 + 高频电弧闪烁 + 冷蓝白映射 + 深度软混合）
//   3 = 高温金属焊花拉丝针芒（白金/浅蓝细长亮丝，无硬框 + 高频脆闪）
//   4 = 极细断续蓝白破空电环（1:1 对齐火母版已修好的紧凑极细规格，严禁闭合甜甜圈/外圈糊晕）
// =============================================================================

uniform int shader_role : hint_range(0, 4) = 0;

uniform sampler2D fire_flow_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D pierce_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D burst_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D smoke_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D blackbody_lut : source_color, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// JPG/WebP 暗底噪压零阈值
uniform float dark_floor : hint_range(0.0, 0.20) = 0.055;

// 高频锯齿噪点双速前喷与微扰参数
uniform float noise_tile_u : hint_range(0.5, 8.0) = 2.80;
uniform float noise_tile_v : hint_range(0.5, 6.0) = 2.00;
uniform float flow_speed_a : hint_range(0.5, 24.0) = 9.20;
uniform float flow_speed_b : hint_range(0.5, 32.0) = 15.60;
uniform float distortion_strength : hint_range(0.0, 0.25) = 0.042;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

// 极速前刺展开与高频脆裂侵蚀消散参数
uniform float thrust_head : hint_range(0.0, 1.25) = 1.0;
uniform float thrust_tail : hint_range(0.0, 1.00) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;

// 冷蓝白克制 HDR 与深度软化参数
uniform float core_hdr : hint_range(1.05, 2.60) = 1.58;
uniform float burst_intensity : hint_range(0.40, 2.60) = 1.42;
uniform float depth_softness : hint_range(0.02, 1.20) = 0.22;

varying float v_sheet_phase;
varying float v_is_cone;
varying float v_sheet_weight;

void vertex() {
	// COLOR.r = 片层相位偏移，COLOR.g = 外包细长枪锥 / 外环标记，COLOR.a = 层权重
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

void fragment() {
	float frag_z = -VERTEX.z;

	if (shader_role == 2) {
		// 雷枪不使用黑灰浓烟层，直接裁剪
		discard;
	} else if (shader_role == 3) {
		// =====================================================================
		// 高温金属焊花拉丝针芒（白金 / 浅冰蓝细长亮丝，无矩形硬边 + 高频脆闪）
		// =====================================================================
		vec2 p = (UV - vec2(0.5)) * 2.0;
		float capsule_d = length(vec2(p.x * 1.55, p.y));
		float core_m = smoothstep(0.96, 0.08, capsule_d);
		if (core_m < 0.01) {
			discard;
		}
		float snap = 0.72 + 0.36 * sin(TIME * 76.0 + COLOR.r * 37.0) * cos(TIME * 53.0 - COLOR.g * 29.0);
		float heat = clamp(core_m * COLOR.a * snap, 0.0, 1.0);
		// 外缘冰亮电蓝 -> 芯部高温白金焊花（压低紫色分量，清脆金属质感）
		vec3 ice_blue = vec3(0.42, 0.82, 1.00);
		vec3 weld_white_gold = vec3(1.00, 0.97, 0.88);
		vec3 col = mix(ice_blue, weld_white_gold, smoothstep(0.28, 0.86, heat));
		float hdr_gain = mix(1.12, 1.95, smoothstep(0.50, 0.94, heat));
		ALBEDO = col * hdr_gain;
		ALPHA = clamp(core_m * COLOR.a, 0.0, 0.96);
	} else if (shader_role == 4) {
		// =====================================================================
		// 极细断续蓝白破空电环（1:1 沿用火母版已修好的紧凑极细规格，严禁闭合实心圈）
		// UV.x = 环周 0..1（无缝循环），UV.y = 径向 0(内缘) -> 1(外缘)
		// =====================================================================
		float ang_u = UV.x;
		float rad_v = clamp(UV.y, 0.0, 1.0);
		float is_outer = step(0.5, v_is_cone);
		float phase = seed_offset + v_sheet_phase * 5.7;

		// 高频抖动时钟 + jitter_noise 强侵蚀，打碎成断续细锐蓝白高频放电破空弧
		float step_t = floor(TIME * 32.0) * 0.03125;
		vec2 rn_uv1 = vec2(ang_u * 2.0 + step_t * mix(2.8, -2.2, is_outer) + phase, rad_v * 1.5 - TIME * 5.2);
		vec2 rn_uv2 = vec2(ang_u * 6.0 - TIME * mix(3.8, 3.0, is_outer) - phase * 0.5, rad_v * 2.6 - TIME * 7.4);
		float rn1 = clean_luma(texture(pierce_noise_tex, rn_uv1).r, dark_floor * 0.8);
		float rn2 = clean_luma(texture(pierce_noise_tex, rn_uv2).r, dark_floor * 0.8);
		float break_field = rn1 * 0.60 + rn2 * 0.50;
		float arc_break = smoothstep(mix(0.36, 0.46, is_outer), mix(0.68, 0.78, is_outer), break_field);
		if (arc_break < 0.02) {
			discard;
		}

		// 极细锐利破空锋线（与火母版完全同厚，零糊晕）
		float center_v = mix(0.48, 0.52, is_outer);
		float half_band = mix(0.11, 0.14, is_outer);
		float warped_v = rad_v + (rn2 - 0.5) * 0.12;
		float band_dist = abs(warped_v - center_v) / half_band;
		float razor_line = pow(clamp(1.0 - smoothstep(0.05, 1.0, band_dist), 0.0, 1.0), 1.50);
		float radial_guard = smoothstep(0.0, 0.12, rad_v) * smoothstep(1.0, 0.86, rad_v);

		// 快速高频脆裂消散
		float survival = razor_line * 0.46 + break_field * 0.46 + (1.0 - is_outer) * 0.08;
		float diss_t = dissolve_progress * 1.38;
		float erode = smoothstep(diss_t - 0.07, diss_t + 0.09, survival);

		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float mask = razor_line * radial_guard * arc_break * erode * v_sheet_weight;
		if (mask < 0.01) {
			discard;
		}

		// 自然冷蓝白映射（克制 HDR、零紫色、alpha 严格压在 0.45~0.58）
		float inner_heat = clamp(0.48 + razor_line * 0.40 + rn2 * 0.12, 0.0, 0.94);
		float outer_heat = clamp(0.22 + razor_line * 0.42 + rn1 * 0.14, 0.0, 0.72);
		float thermal = mix(inner_heat, outer_heat, is_outer) * smoothstep(0.0, 0.24, erode);
		vec4 bb = texture(blackbody_lut, vec2(thermal, 0.5));
		float hdr_t = smoothstep(0.70, 0.96, thermal);
		float ring_hdr = mix(1.20, 0.96, is_outer);
		ALBEDO = bb.rgb * mix(0.88, ring_hdr, hdr_t);
		ALPHA = clamp(bb.a * mask * depth_fade * mix(0.56, 0.45, is_outer), 0.0, 0.58);
	} else if (shader_role == 1) {
		// =====================================================================
		// 蓝白锐利定向电闪（burst_tex 静态定向采样，repeat_disable）
		// =====================================================================
		vec2 uv = clamp(UV, vec2(0.0), vec2(1.0));
		float edge_guard = smoothstep(0.0, 0.06, uv.x) * smoothstep(1.0, 0.92, uv.x)
			* smoothstep(0.0, 0.08, uv.y) * smoothstep(1.0, 0.92, uv.y);
		if (edge_guard <= 0.004) {
			discard;
		}
		float phase = seed_offset + v_sheet_phase * 5.3;
		float step_t = floor(TIME * 36.0) * 0.02778;
		float n_fast = clean_luma(texture(pierce_noise_tex, vec2(uv.x * 2.2 - step_t * 9.5 + phase, uv.y * 2.2)).r, dark_floor);
		vec2 b_uv = clamp(uv + (vec2(n_fast, 0.5 - n_fast) - vec2(0.5)) * 0.022, vec2(0.004), vec2(0.996));
		float burst_raw = clean_luma(texture(burst_tex, b_uv).r, dark_floor * 1.2);

		float diss_t = dissolve_progress * 1.22;
		float erode = smoothstep(diss_t - 0.11, diss_t + 0.13, burst_raw * 0.80 + n_fast * 0.30);
		float mask = burst_raw * edge_guard * erode * v_sheet_weight;
		if (mask < 0.008) {
			discard;
		}
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float thermal = clamp(pow(burst_raw, 0.82) * mix(0.84, 1.12, n_fast), 0.0, 0.98);
		vec4 bb = texture(blackbody_lut, vec2(thermal, 0.5));
		float hdr_t = smoothstep(0.72, 0.96, thermal);
		ALBEDO = bb.rgb * mix(0.95, core_hdr * burst_intensity * 0.68, hdr_t);
		ALPHA = clamp(bb.a * mask * depth_fade * 0.92, 0.0, 0.94);
	} else {
		// =====================================================================
		// 主雷枪（3D 十字交叉纵长光带 + 细长枪锥）
		// U = 剑根 0 -> 枪尖 1，V = 横向 0 -> 1（V = 0.5 为正中轴线）
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);
		float across = abs(v - 0.5) * 2.0; // 0 = 中轴, 1 = 外缘

		// 1. 极速前刺展开包络
		float head_lead = thrust_head - u - across * 0.065;
		if (head_lead <= -0.005) {
			discard;
		}
		float head_reveal = smoothstep(0.0, 0.055, head_lead);

		// 2. 高频锯齿 jitter_noise 双速沿 U 轴高速前喷（叠加轻微阶跃电弧闪动）
		float phase = seed_offset + v_sheet_phase * 4.3;
		float snap_t = floor(TIME * 30.0) * 0.03333;
		vec2 n_uv1 = vec2(
			u * noise_tile_u - TIME * flow_speed_a + phase,
			v * noise_tile_v + v_sheet_phase * 1.7 + sin(u * 12.566 + snap_t * 14.0) * 0.025
		);
		vec2 n_uv2 = vec2(
			u * (noise_tile_u * 2.05) - TIME * flow_speed_b - phase * 0.61 + 0.37,
			v * (noise_tile_v * 1.85) - v_sheet_phase * 1.3 + snap_t * 1.8
		);
		float n1 = clean_luma(texture(pierce_noise_tex, n_uv1).r, dark_floor * 0.75);
		float n2 = clean_luma(texture(pierce_noise_tex, n_uv2).r, dark_floor * 0.75);
		float electric_crackle = clamp(pow(max(n1 * n2, 0.0001), 0.48) * 1.42 + n1 * 0.36, 0.0, 1.0);
		float erode_noise = n1 * 0.55 + n2 * 0.45;

		// 3. 静态 lightning_flow 采样（绝不滚动主图防尖端错位）+ 轻微锐利锯齿扰动，严保外缘分叉微电弧清晰
		float warp_mask = mix(0.18, 0.85, smoothstep(0.05, 0.55, across));
		vec2 flow_warp = vec2(
			(n1 - 0.5) * distortion_strength * 0.55 * warp_mask,
			(n2 - 0.5) * distortion_strength * 1.05 * warp_mask
		);
		vec2 flow_uv = clamp(vec2(u, v) + flow_warp, vec2(0.004), vec2(0.996));
		float flow_static = clean_luma(texture(fire_flow_tex, flow_uv).r, dark_floor);
		float border_guard = smoothstep(0.0, 0.035, u) * smoothstep(1.0, 0.975, u)
			* smoothstep(1.0, 0.92, across);

		// 4. 控过曝保分支细节：极细中心白芯 + 保留完整尖锐分叉电丝，绝不糊成实心粗白棍
		float razor_core = exp(-across * across * 34.0) * smoothstep(0.0, 0.06, u) * smoothstep(1.0, 0.94, u);
		float branch_body = flow_static * mix(0.76, 1.28, electric_crackle);
		float branch_crisp = smoothstep(0.06, 0.24, flow_static * 0.92 + electric_crackle * 0.22);
		float raw_energy = clamp(max(branch_body * branch_crisp, razor_core * flow_static * 1.06) * v_sheet_weight, 0.0, 1.0);

		// 5. 尾端 + 高频脆裂侵蚀消散
		float tail_edge = thrust_tail + (1.0 - erode_noise) * 0.16 + across * 0.08;
		float tail_mask = smoothstep(tail_edge - 0.03, tail_edge + 0.14, u);

		float survival_field = raw_energy * 0.54 + erode_noise * 0.34 + u * 0.12 + razor_core * 0.18 - across * 0.12;
		float diss_thresh = dissolve_progress * 1.34;
		float erode_dissolve = smoothstep(diss_thresh - 0.055, diss_thresh + 0.075, survival_field);

		// 细长枪锥层压低权重防遮挡分叉电丝
		float view_ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
		float cone_soft = mix(1.0, smoothstep(0.22, 0.72, view_ndv) * 0.42, v_is_cone);

		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float structure_mask = border_guard * head_reveal * tail_mask * erode_dissolve * cone_soft;
		if (structure_mask < 0.008 || raw_energy < 0.014) {
			discard;
		}

		// 6. 自然冷蓝白 GradientTexture1D 映射（极细白芯微 HDR -> 冰亮电蓝 -> 深天蓝 -> 透明，严禁发紫/过曝）
		float tip_flare = exp(-max(head_lead, 0.0) * 20.0) * 0.16 * head_reveal * (1.0 - across * 0.75);
		// 外缘分叉丝保持在 0.32..0.76（深天蓝 -> 冰亮电蓝），仅中心极细白芯触达 0.85..1.0
		float branch_thermal = clamp(raw_energy * 0.76 + tip_flare, 0.0, 0.80);
		float core_thermal = clamp(razor_core * flow_static * 1.15, 0.0, 1.0);
		float thermal = clamp(max(branch_thermal, core_thermal) * mix(0.76, 1.04, erode_dissolve) * smoothstep(0.0, 0.18, structure_mask), 0.0, 1.0);
		vec4 bb_rgba = texture(blackbody_lut, vec2(thermal, 0.5));

		// 克制 HDR：仅最细白炽芯 (> 0.78) 轻度触发微 HDR，外缘分叉电丝绝对不糊白
		float hdr_t = smoothstep(0.78, 0.98, thermal);
		vec3 bolt_rgb = bb_rgba.rgb * mix(0.96, core_hdr, hdr_t);

		float final_alpha = clamp(bb_rgba.a * structure_mask * smoothstep(0.015, 0.22, raw_energy) * depth_fade, 0.0, 0.95);
		if (final_alpha < 0.008) {
			discard;
		}

		ALBEDO = bolt_rgb;
		ALPHA = final_alpha;
	}
}
