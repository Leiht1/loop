shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 统一色彩架构参数（默认无属性锐利银白/冷钢，支持火/雷/金弹反切换）
uniform vec3 core_color : source_color = vec3(0.98, 0.99, 1.0);
uniform vec3 edge_color : source_color = vec3(0.56, 0.70, 0.84);
uniform vec3 mid_color : source_color = vec3(0.36, 0.52, 0.72);
uniform vec3 ink_edge_color : source_color = vec3(0.08, 0.11, 0.17);
// 0 = 默认冷钢 / 鎏金弹反，1 = 炽火真实流火纹理（Nano Banana fire_ribbon_strip.png），2 = 纯蓝白自然闪电
uniform int effect_mode : hint_range(0, 2) = 0;
// 火焰双层角色：0 = 综合流火刀刃，1 = 内刃层（锐利白金刃芯 + 紧贴流火），2 = 外焰层（真实流火纹理拖尾）
uniform int fire_layer : hint_range(0, 2) = 0;

// 真实 Nano Banana 横向流火纹理（仅在 effect_mode == 1 采样）
uniform sampler2D fire_ribbon_tex : repeat_enable, filter_linear_mipmap;
// 真实 Nano Banana 横向极细刃弧电丝纹理（仅在 effect_mode == 2 采样）
uniform sampler2D lightning_arc_tex : repeat_enable, filter_linear_mipmap;
// 轻量 UV 扰动与丝缕溶解噪声
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

// 动态溶解进度（0 = 刚生成最锐利，1 = 边缘与尾部渐变溶解消散）
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
// 丝缕形态与流动参数
uniform float streak_density : hint_range(2.0, 32.0) = 13.0;
uniform float streak_stretch : hint_range(0.2, 6.0) = 1.45;
uniform float flow_speed : hint_range(0.0, 12.0) = 2.8;
uniform float tail_fray : hint_range(0.1, 2.5) = 1.15;
// 刀刃核心线位置与锐度（UV.y = 1 为外刃剑尖，0 为剑柄内侧）
uniform float razor_position : hint_range(0.55, 0.96) = 0.87;
uniform float razor_width : hint_range(0.015, 0.18) = 0.055;
// HDR 亮度与水墨暗边权重
uniform float core_hdr : hint_range(0.8, 4.0) = 2.25;
uniform float edge_hdr : hint_range(0.4, 2.4) = 1.15;
uniform float ink_edge_strength : hint_range(0.0, 1.0) = 0.62;
uniform float opacity_scale : hint_range(0.05, 1.5) = 0.94;
uniform float stage_boost : hint_range(0.0, 2.0) = 0.0;
// 刀头前沿截断范围（1.0 为满刀头，配合静态弧光可做推进扫出）
uniform float head_clip : hint_range(0.05, 1.0) = 1.0;

void fragment() {
	// UV.x: 0 = 最老尾部 -> 1 = 刀刃前沿头部
	// UV.y: 0 = 剑柄内侧 -> 1 = 剑尖外刃
	float age = clamp(UV.x, 0.0, 1.0);
	float span = clamp(UV.y, 0.0, 1.0);
	float vert_life = clamp(COLOR.a, 0.0, 1.0);

	// 头部锐利截断（极短收尖，无塑料齐平边缘）
	float head_pos = max(head_clip, 0.05);
	float head_sharp = smoothstep(head_pos, head_pos - 0.045, age);
	float head_tip_taper = smoothstep(head_pos, head_pos - 0.10, age + (1.0 - span) * 0.16);
	float boost_gain = 1.0 + stage_boost * 0.14;

	if (effect_mode == 1) {
		// =====================================================================
		// 真实流火刀光（Nano Banana fire_ribbon_strip.png 驱动）：
		// - 沿 -UV.x 随挥刀方向高速滚动采样真实流火纹理，叠加轻微 UV 扰动与刀尾溶解
		// - 底层保留极克制的深焦赤红 blend_mix 衬底压住白天亮石板反光
		// - 上层用真实流火纹理亮度驱动透明度 + HDR 1.6~2.2 亮火芯，使火焰真实长在刀锋弧面上
		// =====================================================================
		float scroll_speed = clamp(flow_speed * 0.24, 1.15, 2.40);
		float u_repeat = clamp(streak_stretch * 0.72, 0.85, 2.10);
		// +TIME * scroll_speed 使流火沿 -UV.x（从刀头前沿向刀尾方向）高速流淌
		float scroll_u = age * u_repeat + TIME * scroll_speed;

		// 轻微 UV 扰动（只负责让真实流火贴图产生自然热浪微抖，不画图形）
		vec2 perturb_uv = vec2(age * 1.6 + TIME * 1.15, span * 1.8 - TIME * 0.45);
		float n_p1 = texture(noise_tex, perturb_uv).r;
		float n_p2 = texture(noise_tex, perturb_uv * 1.7 + vec2(0.37, 0.61)).r;
		vec2 uv_jitter = (vec2(n_p1, n_p2) - vec2(0.5)) * vec2(0.055, 0.065);

		// 纵向映射到 fire_ribbon_strip.png 的火焰主体区（居中 0.5，上下自带纯黑羽化边距）
		float center_v = (fire_layer == 1) ? clamp(razor_position, 0.66, 0.90) : clamp(razor_position * 0.82, 0.46, 0.76);
		float half_band = (fire_layer == 1) ? 0.30 : 0.48;
		float mapped_v = clamp(0.5 + ((span - center_v) / max(half_band, 0.15)) * 0.42 + uv_jitter.y, 0.02, 0.98);
		vec2 flame_uv = vec2(scroll_u + uv_jitter.x, mapped_v);

		vec3 ribbon_rgb = texture(fire_ribbon_tex, flame_uv).rgb;
		float peak = max(ribbon_rgb.r, max(ribbon_rgb.g, ribbon_rgb.b));
		float luma = dot(ribbon_rgb, vec3(0.299, 0.587, 0.114));

		// 刀尾渐变溶解 + 头部流线收尖（严禁方头或生硬直线截断）
		float tail_fade = smoothstep(0.03, 0.52, age + (luma - 0.35) * 0.24 * tail_fray * (1.0 - age * 0.5));
		float outer_edge_fade = smoothstep(1.0, 0.92, span) * smoothstep(0.0, 0.10, span);
		float diss_field = luma * 0.68 + age * 0.46 + n_p1 * 0.22;
		float diss_t = dissolve_progress * 1.20;
		float diss_mask = smoothstep(diss_t - 0.06, diss_t + 0.08, diss_field);
		float v_diss = smoothstep(0.0, 0.22, vert_life * (0.68 + 0.48 * peak));
		float shape_mask = head_sharp * head_tip_taper * tail_fade * outer_edge_fade * diss_mask * v_diss;

		// 底层深赤暗焦 #4A0A02 blend_mix 衬底（压住白天亮石板反光，贴合火焰廓形、杜绝发白）
		float under_mask = smoothstep(0.03, 0.28, peak) * shape_mask;
		vec3 scorch_under = vec3(0.290, 0.039, 0.008); // #4A0A02

		// 上层真实流火纹理 + 收束 HDR 1.25 ~ 1.50 亮火芯（杜绝白天过曝发白）
		float fire_hdr = clamp(core_hdr, 1.25, 1.50) * clamp(boost_gain, 1.0, 1.08);
		float hot_t = smoothstep(0.50, 0.90, luma);
		vec3 real_fire_col = ribbon_rgb * mix(1.04, fire_hdr, hot_t);

		// 内刃层（fire_layer == 1）在刀锋核心线上叠加一道极细炽金锋线，保持火刃挥砍轨迹凌厉清晰
		float razor_core = 0.0;
		if (fire_layer == 1) {
			float rw = max(razor_width * 0.50, 0.011);
			float r_dist = (span - clamp(razor_position + (n_p2 - 0.5) * 0.02, 0.65, 0.94)) / rw;
			razor_core = exp(-r_dist * r_dist) * smoothstep(0.12, 0.78, age) * head_sharp * diss_mask * v_diss;
			real_fire_col = mix(real_fire_col, core_color * fire_hdr, clamp(razor_core * 0.78, 0.0, 0.84));
		}

		// 以真实流火亮度驱动主不透明度，强化深赤暗焦边轮廓
		float fire_alpha = smoothstep(0.05, 0.48, peak) * shape_mask;
		float under_alpha = under_mask * clamp(ink_edge_strength * 0.52, 0.14, 0.48) * (1.0 - hot_t * 0.82);
		vec3 final_col = mix(scorch_under, real_fire_col, clamp(fire_alpha * 1.25 + razor_core, 0.0, 1.0));
		float alpha = clamp(max(max(fire_alpha * 0.94, under_alpha), razor_core * 0.94) * opacity_scale, 0.0, 0.96);

		if (alpha < 0.010) {
			discard;
		}
		ALBEDO = final_col * COLOR.rgb;
		ALPHA = alpha;
	} else if (effect_mode == 2) {
		// =====================================================================
		// 双层实底天雷刀光（向已验收火刀光「实底 + 流光」质感看齐，blend_mix 稳压白天亮地砖）：
		// - 底层：宽度与火刀光一致的流畅深钴蓝 #0B4CE0 -> 电蓝 #45B8FF 剑弧实底（透明度 0.78 ~ 0.88）
		// - 上层：紧贴同一弧面高速滚动/闪烁 lightning_blade_arc.png，呈现清晰跳动的纯白锯齿电弧（luma > 0.72 触发 HDR 2.1~2.5）
		// - 绝对零紫色、绝不在白天发飘消失
		// =====================================================================
		float step_t = floor(TIME * 20.0);
		float flip_v = (mod(step_t, 2.0) > 0.5) ? -1.0 : 1.0;
		float scroll_speed = clamp(flow_speed * 0.30, 1.45, 2.80);
		float u_repeat = clamp(streak_stretch * 0.78, 0.90, 1.85);
		float arc_u = age * u_repeat + TIME * scroll_speed + step_t * 0.17;

		// 轻微高速电流脉动扰动，使电弧贴图自然跃动
		vec2 p_uv = vec2(age * 2.2 + TIME * 2.4, span * 2.4 + step_t * 0.29);
		float n_p1 = texture(noise_tex, p_uv).r;
		float n_p2 = texture(noise_tex, p_uv * 1.85 + vec2(0.41, 0.23)).r;
		vec2 uv_jitter = (vec2(n_p1, n_p2) - vec2(0.5)) * vec2(0.04, 0.055);

		// 纵向映射覆盖与火刀光一致的饱满弧宽（同时兼顾外刃与剑身弧带）
		float center_v = clamp(razor_position * 0.78, 0.48, 0.76);
		float half_band = 0.46;
		float mapped_v = clamp(0.5 + ((span - center_v) / half_band) * 0.42 * flip_v + uv_jitter.y, 0.02, 0.98);
		vec3 bolt_rgb = texture(lightning_arc_tex, vec2(arc_u + uv_jitter.x, mapped_v)).rgb;
		float peak = max(bolt_rgb.r, max(bolt_rgb.g, bolt_rgb.b));
		float luma = dot(bolt_rgb, vec3(0.299, 0.587, 0.114));

		// 丝滑流畅的弧形包络（尾部流线撕裂溶解、外刃干脆收边，与火刀光同级宽幅）
		float tail_fade = smoothstep(0.03, 0.46, age + (n_p1 - 0.42) * 0.24 * tail_fray * (1.0 - age * 0.45));
		float inner_cut = smoothstep(0.06, 0.30, span + (n_p2 - 0.5) * 0.10);
		float outer_cut = smoothstep(1.0, 0.92, span);
		float diss_field = max(luma * 0.65, 0.34) + age * 0.44 + n_p1 * 0.20;
		float diss_t = dissolve_progress * 1.18;
		float diss_mask = smoothstep(diss_t - 0.07, diss_t + 0.09, diss_field);
		float v_diss = smoothstep(0.0, 0.20, vert_life * (0.76 + 0.35 * peak));
		float base_shape = head_sharp * head_tip_taper * tail_fade * inner_cut * outer_cut * diss_mask * v_diss;

		if (base_shape < 0.010) {
			discard;
		}

		// 色彩规范（严格零紫）：暗钴墨边 #051A52 -> 深钴蓝 #0B4CE0 -> 电天蓝 #45B8FF -> 纯白电芯 #FFFFFF
		vec3 dark_cobalt_ink = vec3(0.020, 0.102, 0.322); // #051A52
		vec3 deep_cobalt = vec3(0.043, 0.298, 0.878);     // #0B4CE0
		vec3 sky_blue = vec3(0.271, 0.722, 1.0);          // #45B8FF
		vec3 pure_white = vec3(1.0, 1.0, 1.0);

		// 1. 底层（压住亮地砖）：流畅深钴蓝 -> 电蓝实底剑弧（透明度 0.78 ~ 0.88）
		float span_grad = smoothstep(0.16, 0.88, span);
		float streak_flow = mix(0.84, 1.14, n_p1 * 0.60 + n_p2 * 0.40);
		vec3 under_col = mix(deep_cobalt, sky_blue, span_grad * 0.76) * mix(0.92, 1.12, span_grad) * streak_flow;
		// 内外微暗钴墨衬边，在白天亮石板地上切出极其利落的剑弧廓形
		float rim_band = smoothstep(0.02, 0.26, base_shape) * (1.0 - smoothstep(0.32, 0.70, base_shape));
		under_col = mix(under_col, dark_cobalt_ink, clamp(rim_band * ink_edge_strength * 0.55, 0.0, 0.48));
		float under_alpha = base_shape * clamp(mix(0.78, 0.88, span_grad * 0.65 + age * 0.35), 0.76, 0.88);

		// 2. 上层（电弧纹理）：高速滚动/闪烁的清晰蓝白锯齿电弧 + 外刃锐利电锋微线
		float blue_energy = max(luma, peak * 0.55);
		float arc_mask = clamp(pow(max(blue_energy, 0.0001), 0.52) * 1.75, 0.0, 1.0) * smoothstep(0.05, 0.16, peak) * base_shape;
		float arc_halo_t = smoothstep(0.18, 0.64, blue_energy);
		float arc_core_t = smoothstep(0.72, 0.92, luma);

		// 外刃前沿附带一道极细高能电白锋线，增强挥砍破空轨迹清晰度
		float rw = max(razor_width * 0.52, 0.012);
		float r_dist = (span - clamp(razor_position + (n_p2 - 0.5) * 0.028, 0.68, 0.94)) / rw;
		float edge_spark = exp(-r_dist * r_dist) * smoothstep(0.18, 0.82, age) * head_sharp * diss_mask * v_diss * 0.72;

		float core_hdr_clamped = clamp(core_hdr, 2.10, 2.50) * clamp(boost_gain, 1.0, 1.08);
		vec3 arc_col = mix(deep_cobalt, sky_blue, arc_halo_t) * mix(0.98, 1.22, arc_halo_t);
		float white_mix = clamp(max(arc_core_t, edge_spark * 0.88), 0.0, 1.0);
		arc_col = mix(arc_col, pure_white * core_hdr_clamped, white_mix);
		// 严格零紫约束
		arc_col.r = min(arc_col.r, mix(arc_col.g, core_hdr_clamped, white_mix));

		float top_weight = clamp(max(arc_mask, edge_spark), 0.0, 1.0);
		vec3 final_col = mix(under_col, arc_col, top_weight);
		float alpha = clamp(max(under_alpha, top_weight * 0.96) * opacity_scale, 0.0, 0.96);

		if (alpha < 0.010) {
			discard;
		}
		ALBEDO = final_col * COLOR.rgb;
		ALPHA = alpha;
	} else {
		// 默认冷钢 / 鎏金弹反刀光（保持 F 键金色弹反最高色相优先级）
		float anim_t = TIME * flow_speed;
		vec2 uv_main = vec2(age * streak_stretch - anim_t * 0.25, span * streak_density);
		vec2 uv_fine = vec2(age * streak_stretch * 2.2 - anim_t * 0.42 + 0.19, span * streak_density * 2.15 + 0.41);
		float n_main = texture(noise_tex, uv_main).r;
		float n_fine = texture(noise_tex, uv_fine).r;
		float streak_noise = clamp(n_main * 0.62 + n_fine * 0.38, 0.0, 1.0);

		float tail_coord = age + (streak_noise - 0.48) * 0.42 * tail_fray * (1.0 - age * 0.65);
		float tail_mask = smoothstep(0.04, 0.78, tail_coord);

		float outer_cut = smoothstep(1.0, 0.935, span);
		float inner_erosion = mix(0.28, 0.56, 1.0 - age) + (0.5 - streak_noise) * 0.32 * tail_fray;
		float inner_cut = smoothstep(inner_erosion - 0.18, inner_erosion + 0.22, span);
		float ribbon_shape = head_sharp * head_tip_taper * tail_mask * outer_cut * inner_cut;

		float edge_vulnerability = (1.0 - age) * 0.68 + (1.0 - span) * 0.42;
		float dissolve_field = streak_noise * 0.78 + (1.0 - edge_vulnerability) * 0.48;
		float dissolve_thresh = dissolve_progress * 1.18;
		float dissolve_mask = smoothstep(dissolve_thresh - 0.08, dissolve_thresh + 0.09, dissolve_field);
		float vert_dissolve = smoothstep(0.0, 0.24, vert_life * (0.65 + 0.55 * streak_noise));
		float live_mask = ribbon_shape * dissolve_mask * vert_dissolve;

		float razor_w = max(razor_width * mix(1.0, 0.78, clamp(stage_boost * 0.35, 0.0, 0.4)), 0.012);
		float razor_dist = (span - razor_position) / razor_w;
		float razor_core = exp(-razor_dist * razor_dist) * smoothstep(0.14, 0.90, age) * head_sharp;
		float core_wisp = razor_core * mix(0.72, 1.25, n_fine) * dissolve_mask * vert_dissolve;

		float silk_strands = pow(clamp(streak_noise * 1.18, 0.0, 1.0), 1.45) * live_mask;

		float ink_outer = smoothstep(0.04, 0.28, live_mask) * (1.0 - smoothstep(0.28, 0.68, live_mask));
		float ink_rim = exp(-pow((span - min(razor_position + razor_w * 1.35, 0.975)) / (razor_w * 0.95), 2.0))
			* smoothstep(0.18, 0.85, age) * dissolve_mask * vert_dissolve;
		float ink_weight = clamp((ink_outer * 0.85 + ink_rim * 0.95) * ink_edge_strength, 0.0, 0.92);

		vec3 air_col = edge_color * edge_hdr * boost_gain * mix(0.75, 1.24, silk_strands);
		vec3 hot_col = core_color * core_hdr * boost_gain;
		float core_mix = clamp(core_wisp * 1.35 + pow(age, 3.0) * razor_core * 0.55, 0.0, 1.0);
		vec3 blade_col = mix(air_col, hot_col, core_mix);

		vec3 final_col = mix(blade_col, ink_edge_color, ink_weight * (1.0 - clamp(core_mix * 1.4, 0.0, 1.0)));

		float base_alpha = max(live_mask * (0.46 + 0.54 * silk_strands), core_wisp * 0.98);
		float ink_alpha = ink_weight * 0.66;
		float alpha = clamp(max(base_alpha, ink_alpha) * opacity_scale, 0.0, 0.96);

		if (alpha < 0.004) {
			discard;
		}

		ALBEDO = final_col * COLOR.rgb;
		ALPHA = alpha;
	}
}
