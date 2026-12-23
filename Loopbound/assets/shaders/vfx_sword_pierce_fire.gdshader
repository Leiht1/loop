shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 通用穿刺载体纯火母版着色器（vfx_sword_pierce_fire.gdshader）
// 便于后续 &"lightning" 直接克隆换图与色阶 LUT。
// shader_role:
//   0 = 主火枪（3D 十字交叉纵长光带 + 细长枪锥：UV.x 剑根 0 -> 枪尖 1，UV.y 横向 0 -> 1）
//       - fire_flow_tex 静态采样作枪锥轮廓与中轴密实度遮罩（绝不滚动主图，防枪尖错位）
//       - pierce_noise_tex 双速沿 U 轴高速向前滚动（-TIME），轻微扰动 fire_flow UV 并相乘
//       - 中心轴高能锐度锁定刺击范围，外缘撕裂拉丝；黑体 LUT 映射（白炽亮黄微 HDR -> 写实橙红 -> 深暗红 -> 透明）
//       - 极速前刺展开 + 尾端噪点侵蚀消散 + DEPTH_TEXTURE 软混合
//   1 = 定向爆发星芒（burst_tex 静态定向星芒 + 轻微高频噪点闪烁 + 黑体映射 + 深度软混合）
//   2 = 暗炭灰浓烟（GPUParticles3D 采样复用暗烟灰度图，Alpha 混合、低透、深度软化）
//   3 = 高速前向/放射拉丝余烬火针（椭球软边无硬框 + 高频闪烁黑体余烬）
//   4 = 双层炽火爆燃环（UV.x 环周 0->1，UV.y 径向 0->1；COLOR.g < 0.5 内白炽亮金环，>= 0.5 外撕裂橙红热浪环）
// =============================================================================

uniform int shader_role : hint_range(0, 4) = 0;

uniform sampler2D fire_flow_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D pierce_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D burst_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D smoke_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D blackbody_lut : source_color, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// JPG 暗底噪压零阈值
uniform float dark_floor : hint_range(0.0, 0.20) = 0.045;

// 噪点双速前喷与湍流扰动参数
uniform float noise_tile_u : hint_range(0.5, 8.0) = 2.40;
uniform float noise_tile_v : hint_range(0.5, 6.0) = 1.60;
uniform float flow_speed_a : hint_range(0.5, 16.0) = 5.80;
uniform float flow_speed_b : hint_range(0.5, 22.0) = 9.40;
uniform float distortion_strength : hint_range(0.0, 0.25) = 0.075;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

// 极速前刺展开与尾端噪点侵蚀消散参数
uniform float thrust_head : hint_range(0.0, 1.25) = 1.0;
uniform float thrust_tail : hint_range(0.0, 1.00) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;

// 热力黑体与深度软化参数
uniform float core_hdr : hint_range(1.05, 2.60) = 1.82;
uniform float burst_intensity : hint_range(0.40, 2.60) = 1.45;
uniform float depth_softness : hint_range(0.02, 1.20) = 0.22;

// 暗烟参数
uniform vec3 smoke_dark_color : source_color = vec3(0.075, 0.064, 0.060);
uniform vec3 smoke_warm_color : source_color = vec3(0.240, 0.112, 0.056);
uniform float smoke_opacity : hint_range(0.05, 0.65) = 0.30;

varying float v_sheet_phase;
varying float v_is_cone;
varying float v_sheet_weight;

void vertex() {
	if (shader_role == 2) {
		// 暗烟粒子相机朝向广告牌（完整保留 Z 轴自旋与 XYZ 缩放）
		mat4 mat_world = mat4(
			normalize(INV_VIEW_MATRIX[0]),
			normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]),
			MODEL_MATRIX[3]
		);
		mat_world = mat_world * mat4(
			vec4(cos(INSTANCE_CUSTOM.x), -sin(INSTANCE_CUSTOM.x), 0.0, 0.0),
			vec4(sin(INSTANCE_CUSTOM.x), cos(INSTANCE_CUSTOM.x), 0.0, 0.0),
			vec4(0.0, 0.0, 1.0, 0.0),
			vec4(0.0, 0.0, 0.0, 1.0)
		);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat_world * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0)
		);
		v_sheet_phase = INSTANCE_CUSTOM.y;
		v_is_cone = 0.0;
		v_sheet_weight = 1.0;
	} else {
		// COLOR.r = 片层相位偏移，COLOR.g = 是否为外包细长枪锥，COLOR.a = 层权重
		v_sheet_phase = COLOR.r;
		v_is_cone = COLOR.g;
		v_sheet_weight = COLOR.a;
	}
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
		// =====================================================================
		// 层 4A：暗炭灰浓烟（Alpha blend_mix、低透、深度软化，严禁 Add）
		// =====================================================================
		vec2 centered = UV - vec2(0.5);
		float rad = length(centered);
		float border_guard = smoothstep(0.49, 0.32, rad);
		if (border_guard <= 0.002) {
			discard;
		}
		vec2 n_uv = UV * 1.30 + vec2(seed_offset * 0.17 - TIME * 0.35, TIME * 0.14 + v_sheet_phase);
		float n_val = clean_luma(texture(pierce_noise_tex, n_uv).r, dark_floor * 0.6);
		vec2 s_uv = clamp(UV + (vec2(n_val, 1.0 - n_val) - vec2(0.5)) * 0.045, vec2(0.01), vec2(0.99));
		float smoke_luma = clean_luma(texture(smoke_tex, s_uv).r, dark_floor * 0.5);

		float life_a = clamp(COLOR.a, 0.0, 1.0);
		float erode = smoothstep((1.0 - life_a) * 0.70 - 0.12, (1.0 - life_a) * 0.70 + 0.24, smoke_luma * 0.78 + n_val * 0.32);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, max(depth_softness * 1.4, 0.30));
		float alpha = clamp(smoke_luma * border_guard * erode * life_a * smoke_opacity * depth_fade, 0.0, 0.46);
		if (alpha < 0.006) {
			discard;
		}
		float warm_rim = clamp((1.0 - rad * 1.6) * 0.38 * life_a, 0.0, 0.45);
		ALBEDO = mix(smoke_dark_color, smoke_warm_color, warm_rim);
		ALPHA = alpha;
	} else if (shader_role == 3) {
		// =====================================================================
		// 层 4B：高速前向拉丝亮橙余烬火星（无矩形硬边 + 高频闪烁）
		// =====================================================================
		vec2 p = (UV - vec2(0.5)) * 2.0;
		float capsule_d = length(vec2(p.x * 1.45, p.y));
		float core_m = smoothstep(0.96, 0.10, capsule_d);
		if (core_m < 0.01) {
			discard;
		}
		float flicker = 0.74 + 0.36 * sin(TIME * 58.0 + COLOR.r * 31.0) * cos(TIME * 41.0 - COLOR.g * 23.0);
		float heat = clamp(core_m * COLOR.a * flicker, 0.0, 1.0);
		vec4 bb = texture(blackbody_lut, vec2(clamp(0.38 + heat * 0.62, 0.0, 1.0), 0.5));
		float hdr_gain = mix(1.18, 2.30, smoothstep(0.46, 0.94, heat));
		ALBEDO = bb.rgb * hdr_gain;
		ALPHA = clamp(core_m * COLOR.a, 0.0, 0.98);
	} else if (shader_role == 4) {
		// =====================================================================
		// 层 5：极细断续炽火破空锋线（严格瘦身降权，禁闭合甜甜圈/外圈糊晕）
		// UV.x = 环周 0..1（无缝循环），UV.y = 径向 0(内缘) -> 1(外缘)
		// =====================================================================
		float ang_u = UV.x;
		float rad_v = clamp(UV.y, 0.0, 1.0);
		float is_outer = step(0.5, v_is_cone);
		float phase = seed_offset + v_sheet_phase * 5.7;

		// 高对比度环周强侵蚀：打碎成断续、不均匀的细锐高速火弧（绝非 360° 均匀闭合实心环）
		vec2 rn_uv1 = vec2(ang_u * 2.0 + TIME * mix(1.85, -1.45, is_outer) + phase, rad_v * 1.4 - TIME * 4.2);
		vec2 rn_uv2 = vec2(ang_u * 5.0 - TIME * mix(2.90, 2.20, is_outer) - phase * 0.5, rad_v * 2.4 - TIME * 6.0);
		float rn1 = clean_luma(texture(pierce_noise_tex, rn_uv1).r, dark_floor * 0.8);
		float rn2 = clean_luma(texture(pierce_noise_tex, rn_uv2).r, dark_floor * 0.8);
		float break_field = rn1 * 0.62 + rn2 * 0.48;
		float arc_break = smoothstep(mix(0.34, 0.44, is_outer), mix(0.68, 0.78, is_outer), break_field);
		if (arc_break < 0.02) {
			discard;
		}

		// 极细锐利破空锋线（厚度压至 ~22%，零糊晕）
		float center_v = mix(0.48, 0.52, is_outer);
		float half_band = mix(0.11, 0.14, is_outer);
		float warped_v = rad_v + (rn2 - 0.5) * 0.10;
		float band_dist = abs(warped_v - center_v) / half_band;
		float razor_line = pow(clamp(1.0 - smoothstep(0.05, 1.0, band_dist), 0.0, 1.0), 1.45);
		float radial_guard = smoothstep(0.0, 0.12, rad_v) * smoothstep(1.0, 0.86, rad_v);

		// 快速噪点侵蚀消散
		float survival = razor_line * 0.48 + break_field * 0.44 + (1.0 - is_outer) * 0.08;
		float diss_t = dissolve_progress * 1.38;
		float erode = smoothstep(diss_t - 0.07, diss_t + 0.09, survival);

		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float mask = razor_line * radial_guard * arc_break * erode * v_sheet_weight;
		if (mask < 0.01) {
			discard;
		}

		// 压低 HDR 与光晕，保持配角克制质感（内锋线亮金、外热弧橙红）
		float inner_heat = clamp(0.48 + razor_line * 0.40 + rn2 * 0.12, 0.0, 0.94);
		float outer_heat = clamp(0.20 + razor_line * 0.42 + rn1 * 0.14, 0.0, 0.72);
		float thermal = mix(inner_heat, outer_heat, is_outer) * smoothstep(0.0, 0.25, erode);
		vec4 bb = texture(blackbody_lut, vec2(thermal, 0.5));
		float hdr_t = smoothstep(0.68, 0.96, thermal);
		float ring_hdr = mix(1.22, 0.95, is_outer);
		ALBEDO = bb.rgb * mix(0.86, ring_hdr, hdr_t);
		ALPHA = clamp(bb.a * mask * depth_fade * mix(0.56, 0.45, is_outer), 0.0, 0.58);
	} else if (shader_role == 1) {
		// =====================================================================
		// 层 3：定向爆发星芒（burst_tex 静态定向采样，repeat_disable）
		// =====================================================================
		vec2 uv = clamp(UV, vec2(0.0), vec2(1.0));
		// 四周安全羽化防矩形边
		float edge_guard = smoothstep(0.0, 0.06, uv.x) * smoothstep(1.0, 0.92, uv.x)
			* smoothstep(0.0, 0.08, uv.y) * smoothstep(1.0, 0.92, uv.y);
		if (edge_guard <= 0.004) {
			discard;
		}
		float phase = seed_offset + v_sheet_phase * 5.3;
		float n_fast = clean_luma(texture(pierce_noise_tex, vec2(uv.x * 1.8 - TIME * 7.5 + phase, uv.y * 1.8)).r, dark_floor);
		vec2 b_uv = clamp(uv + (vec2(n_fast, 0.5 - n_fast) - vec2(0.5)) * 0.018, vec2(0.004), vec2(0.996));
		float burst_raw = clean_luma(texture(burst_tex, b_uv).r, dark_floor * 1.15);

		// 极速爆发后按星芒能量 + 噪点收束侵蚀消散
		float diss_t = dissolve_progress * 1.18;
		float erode = smoothstep(diss_t - 0.12, diss_t + 0.14, burst_raw * 0.82 + n_fast * 0.28);
		float mask = burst_raw * edge_guard * erode * v_sheet_weight;
		if (mask < 0.008) {
			discard;
		}
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float thermal = clamp(pow(burst_raw, 0.72) * mix(0.88, 1.15, n_fast), 0.0, 1.0);
		vec4 bb = texture(blackbody_lut, vec2(thermal, 0.5));
		float hdr_t = smoothstep(0.62, 0.95, thermal);
		ALBEDO = bb.rgb * mix(1.0, core_hdr * burst_intensity * 0.78, hdr_t);
		ALPHA = clamp(bb.a * mask * depth_fade * 0.95, 0.0, 0.96);
	} else {
		// =====================================================================
		// 层 1 & 2：主火枪（3D 十字交叉纵长光带 + 细长枪锥）
		// U = 剑根 0 -> 枪尖 1，V = 横向 0 -> 1（V = 0.5 为正中轴线）
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);
		float across = abs(v - 0.5) * 2.0; // 0 = 中轴, 1 = 外缘

		// 1. 极速前刺展开包络（前沿呈流线枪尖推进，无齐平直切边）
		float head_lead = thrust_head - u - across * 0.075;
		if (head_lead <= -0.005) {
			discard;
		}
		float head_reveal = smoothstep(0.0, 0.065, head_lead);

		// 2. 双速沿 U 轴高速向前滚动采样 pierce_noise_tex（-TIME 使火流自 U=0 喷向 U=1 枪尖）
		float phase = seed_offset + v_sheet_phase * 4.3;
		vec2 n_uv1 = vec2(
			u * noise_tile_u - TIME * flow_speed_a + phase,
			v * noise_tile_v + v_sheet_phase * 1.7 + sin(u * 6.28318 + phase) * 0.04
		);
		vec2 n_uv2 = vec2(
			u * (noise_tile_u * 1.85) - TIME * flow_speed_b - phase * 0.61 + 0.37,
			v * (noise_tile_v * 1.65) - v_sheet_phase * 1.3 + 0.52
		);
		float n1 = clean_luma(texture(pierce_noise_tex, n_uv1).r, dark_floor * 0.75);
		float n2 = clean_luma(texture(pierce_noise_tex, n_uv2).r, dark_floor * 0.75);
		float noise_stream = clamp(pow(max(n1 * n2, 0.0001), 0.45) * 1.55 + n1 * 0.38, 0.0, 1.0);
		float erode_noise = n1 * 0.58 + n2 * 0.42;

		// 3. 静态 fire_flow_tex 采样（绝不滚动主图防枪尖错位）+ 中轴低扰动 / 外缘撕裂拉丝扰动
		float warp_mask = mix(0.14, 1.0, smoothstep(0.06, 0.62, across));
		vec2 flow_warp = vec2(
			(n1 - 0.5) * distortion_strength * 0.65 * warp_mask,
			(n2 - 0.5) * distortion_strength * 1.15 * warp_mask
		);
		vec2 flow_uv = clamp(vec2(u, v) + flow_warp, vec2(0.004), vec2(0.996));
		float flow_static = clean_luma(texture(fire_flow_tex, flow_uv).r, dark_floor);
		// 边缘安全羽化，保留 fire_flow 外缘翻滚火焰毛刺同时杜绝矩形硬边
		float border_guard = smoothstep(0.0, 0.035, u) * smoothstep(1.0, 0.975, u)
			* smoothstep(1.0, 0.91, across);

		// 4. 中心轴高能锐度锁定刺击范围 + 外缘噪点相乘撕裂拉丝（充分显现宽幅火焰毛刺）
		float axis_sharp = exp(-across * across * 13.5) * smoothstep(0.0, 0.07, u) * smoothstep(1.0, 0.94, u);
		float jet_body = flow_static * mix(0.62, 1.48, noise_stream);
		float outer_tear = smoothstep(0.05 + across * 0.18, 0.30 + across * 0.24, flow_static * 0.82 + noise_stream * 0.46);
		float raw_energy = clamp(max(jet_body * outer_tear, axis_sharp * flow_static * 1.18) * v_sheet_weight, 0.0, 1.0);

		// 5. 尾端（U -> 0 及 thrust_tail 推进）+ 整体收尾噪点侵蚀消散（非整体 Alpha 淡出）
		float tail_edge = thrust_tail + (1.0 - erode_noise) * 0.16 + across * 0.09;
		float tail_mask = smoothstep(tail_edge - 0.03, tail_edge + 0.15, u);

		float survival_field = raw_energy * 0.56 + erode_noise * 0.30 + u * 0.14 + axis_sharp * 0.20 - across * 0.18;
		float diss_thresh = dissolve_progress * 1.32;
		float erode_dissolve = smoothstep(diss_thresh - 0.065, diss_thresh + 0.085, survival_field);

		// 细长枪锥层采用视角柔化，杜绝外轮廓折线并增强任意视角立体厚度
		float view_ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
		float cone_soft = mix(1.0, smoothstep(0.14, 0.62, view_ndv) * 0.82, v_is_cone);

		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float structure_mask = border_guard * head_reveal * tail_mask * erode_dissolve * cone_soft;
		if (structure_mask < 0.008 || raw_energy < 0.012) {
			discard;
		}

		// 6. GradientTexture1D 黑体映射（白炽亮黄微 HDR -> 写实橙红 -> 深暗红 -> 透明，禁粉/荧光）
		float tip_flare = exp(-max(head_lead, 0.0) * 18.0) * 0.22 * head_reveal * (1.0 - across * 0.65);
		float thermal = clamp((raw_energy * mix(0.72, 1.08, erode_dissolve) + axis_sharp * flow_static * 0.28 + tip_flare)
			* smoothstep(0.0, 0.20, structure_mask), 0.0, 1.0);
		vec4 bb_rgba = texture(blackbody_lut, vec2(thermal, 0.5));

		// 仅高温中心轴与枪尖白炽亮黄区触发克制微 HDR，红橙外焰保持写实浓郁
		float hdr_t = smoothstep(0.68, 0.96, thermal);
		vec3 flame_rgb = bb_rgba.rgb * mix(1.0, core_hdr, hdr_t);

		float final_alpha = clamp(bb_rgba.a * structure_mask * smoothstep(0.01, 0.24, raw_energy) * depth_fade, 0.0, 0.97);
		if (final_alpha < 0.008) {
			discard;
		}

		ALBEDO = flame_rgb;
		ALPHA = final_alpha;
	}
}
