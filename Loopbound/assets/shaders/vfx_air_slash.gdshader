shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// 通用破空风痕 + 冷钢细锋着色器（专用于三把武器普攻与 &"none" 无属性技能）
// - 严禁 blend_add 与高 HDR 泛光，彻底消灭大面积刺眼白光
// - 三层空气感：1) 极细冷钢外锋线  2) 低透明度拉丝破空风痕  3) 轻微空气折射扭曲 + 深度软化
// - 支持 4 种形态模式（shape_mode）：
//   0 = 弧带/实时拖尾/刀气波（UV.x 沿刀势 0->1，UV.y 默认 0=内缘 -> 1=外刃）
//   1 = 突刺/穿刺光束/垂劈风柱（UV.x 沿长度 0->1，UV.y 沿宽度 0..1，中心线 0.5）
//   2 = 冲击环/锥形破风环/砸地波（2D 极坐标平面 UV，中心 0.5）
//   3 = 空心微锋兼容层（用于替换原 slash_core 的 blend_add 泛光层，仅极微弱外锋或全透明）

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D DEPTH_TEXTURE : hint_depth_texture, filter_linear_mipmap;
// 破空拉丝风痕灰度图（水平 Repeat 开，垂直在采样时手动 Clamp）
uniform sampler2D streak_tex : repeat_enable, filter_linear_mipmap;

// 形态模式与 UV 方向兼容
uniform int shape_mode : hint_range(0, 3) = 0;
uniform float outer_edge_at_v0 : hint_range(0.0, 1.0) = 0.0;
// 贴地砸地模式（仅 shape_mode == 2 生效，保留极克制的暗灰尘波，绝不泛白光）
uniform float ground_dust_tint : hint_range(0.0, 1.0) = 0.0;

// 色彩参数（低饱和偏冷浅雾银灰 + 锐利冷银白/玄铁冷灰锋线）
uniform vec3 edge_line_color : source_color = vec3(0.902, 0.937, 0.973);   // #E6EFF8
uniform vec3 streak_color_dark : source_color = vec3(0.698, 0.753, 0.808); // #B2C0CE
uniform vec3 streak_color_light : source_color = vec3(0.863, 0.902, 0.941); // #DCE6F0
uniform vec3 dust_gray_color : source_color = vec3(0.24, 0.26, 0.29);

// 极细冷钢外锋线参数（约占弧宽 7%~12%）
uniform float edge_width : hint_range(0.03, 0.18) = 0.09;
uniform float edge_alpha_boost : hint_range(0.0, 0.85) = 0.52;

// 拉丝破空风痕参数（低 U 平铺 1.0 ~ 1.6，沿刀势高速流动）
uniform float u_tiling : hint_range(0.6, 3.0) = 1.25;
uniform float flow_speed : hint_range(0.0, 12.0) = 2.6;
// 分级透明度峰值：普攻 0.18 ~ 0.32，&"none" 技能 0.30 ~ 0.48
uniform float peak_alpha : hint_range(0.0, 0.65) = 0.26;
uniform float opacity_scale : hint_range(0.0, 1.5) = 1.0;

// 轻微空气折射扭曲参数：普攻 0.008 ~ 0.015，&"none" 技能 0.014 ~ 0.024
uniform float refraction_strength : hint_range(0.0, 0.04) = 0.012;
uniform float soft_depth_fade : hint_range(0.05, 1.5) = 0.32;

// 兼容原有脚本动态驱动的生命周期参数
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float head_clip : hint_range(0.05, 1.0) = 1.0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float ring_thickness : hint_range(0.015, 0.32) = 0.085;
uniform int ring_mode : hint_range(0, 2) = 0;
uniform float external_radius_drive : hint_range(0.0, 1.0) = 0.0;
uniform float stage_boost : hint_range(0.0, 2.0) = 0.0;

// 采样风痕灰度图（水平 Repeat，垂直 Clamp 到有效风丝带 0.24..0.76，压掉 <0.03 底噪）
float sample_streak(float u, float v_norm) {
	float mapped_v = clamp(mix(0.24, 0.76, clamp(v_norm, 0.0, 1.0)), 0.004, 0.996);
	float raw = texture(streak_tex, vec2(u, mapped_v)).r;
	return smoothstep(0.03, 0.78, raw);
}

// 计算深度软化因子（防止刀光擦地或穿模出现硬切线）
float compute_depth_soft(vec2 screen_uv, float frag_z, mat4 inv_proj) {
	float raw_depth = texture(DEPTH_TEXTURE, screen_uv).r;
	vec4 scene_ndc = vec4(screen_uv * 2.0 - 1.0, raw_depth, 1.0);
	vec4 scene_view = inv_proj * scene_ndc;
	float scene_z = -scene_view.z / max(scene_view.w, 0.0001);

	vec4 frag_ndc = vec4(screen_uv * 2.0 - 1.0, frag_z, 1.0);
	vec4 frag_view = inv_proj * frag_ndc;
	float cur_z = -frag_view.z / max(frag_view.w, 0.0001);

	float diff = scene_z - cur_z;
	return smoothstep(0.0, max(soft_depth_fade, 0.05), max(diff, 0.0));
}

void fragment() {
	if (shape_mode == 3) {
		// 兼容旧 slash_core 占位层：无属性彻底关闭额外的 blend_add 白光叠加
		discard;
	}

	float vert_life = clamp(COLOR.a, 0.0, 1.0);
	float depth_soft = compute_depth_soft(SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX);
	float life_fade = clamp(1.0 - max(dissolve_progress, progress), 0.0, 1.0);
	float life_env = pow(life_fade, 0.85) * vert_life;

	float visible_alpha = 0.0;
	vec3 surface_col = streak_color_dark;
	float refract_weight = 0.0;
	vec2 refract_dir = vec2(1.0, 0.0);

	if (shape_mode == 0) {
		// =====================================================================
		// 模式 0：挥砍弧带 / 实时拖尾 / 刀气波
		// UV.x: 0 = 尾端 -> 1 = 刀头前沿；UV.y: 默认 0 = 内缘 -> 1 = 外刃刀锋
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float span = mix(clamp(UV.y, 0.0, 1.0), 1.0 - clamp(UV.y, 0.0, 1.0), outer_edge_at_v0);

		// 首尾两端平滑收尖淡出（U 起点与终点均无齐平硬边）
		float head_pos = max(head_clip, 0.05);
		float head_fade = smoothstep(head_pos, max(head_pos - 0.14, 0.0), u);
		float tail_fade = smoothstep(0.0, 0.30, u);
		float u_taper = head_fade * tail_fade;

		// 内缘柔和淡出 + 外缘极干净收边
		float inner_fade = smoothstep(0.0, 0.32, span);
		float outer_cut = smoothstep(1.0, 0.965, span);
		float band_mask = u_taper * inner_fade * outer_cut;

		// 采样破空拉丝风痕（沿刀势 -U 高速流动）
		float flow_u = u * u_tiling + TIME * flow_speed;
		float s_main = sample_streak(flow_u, span);
		float s_fine = sample_streak(flow_u * 1.38 + 0.31, clamp(span * 1.08 - 0.04, 0.0, 1.0));
		float streak_val = clamp(s_main * 0.72 + s_fine * 0.42, 0.0, 1.0);

		// 尾段随溶解自然向风丝淡出
		float diss_t = max(dissolve_progress, progress);
		float diss_mask = smoothstep(diss_t * 1.08 - 0.12, diss_t * 1.08 + 0.16, streak_val * 0.65 + u * 0.45 + 0.12);
		float env = band_mask * diss_mask * vert_life;

		// 1. 极细冷钢外锋线（仅占弧宽 edge_width 约 7%~12%，紧贴外刃 span -> 1.0）
		float edge_center = 1.0 - edge_width * 0.48;
		float edge_w = max(edge_width * 0.42, 0.012);
		float edge_dist = (span - edge_center) / edge_w;
		// 锋线首尾平滑收尖淡出
		float edge_u_taper = smoothstep(0.06, 0.38, u) * smoothstep(head_pos, max(head_pos - 0.10, 0.0), u);
		float steel_edge = exp(-edge_dist * edge_dist) * edge_u_taper * outer_cut * pow(life_fade, 0.75) * vert_life;

		// 2. 低透明度拉丝破空风痕
		// 越靠近外刃风丝略清晰，越往内缘越轻透
		float wind_span_weight = mix(0.45, 1.0, smoothstep(0.18, 0.88, span));
		float wind_alpha = streak_val * env * wind_span_weight * peak_alpha;
		float edge_alpha = steel_edge * clamp(peak_alpha + edge_alpha_boost * 0.42, 0.24, 0.68);

		vec3 wind_col = mix(streak_color_dark, streak_color_light, clamp(streak_val * 0.85 + span * 0.25, 0.0, 1.0));
		float edge_mix = clamp(steel_edge * 1.35, 0.0, 1.0);
		surface_col = mix(wind_col, edge_line_color, edge_mix);
		visible_alpha = clamp(max(wind_alpha, edge_alpha) * opacity_scale * depth_soft, 0.0, 0.72);

		// 3. 轻微空气折射（基于风痕梯度顺向微偏）
		float s_dx = sample_streak(flow_u + 0.025, span) - s_main;
		float s_dy = sample_streak(flow_u, clamp(span + 0.04, 0.0, 1.0)) - s_main;
		refract_dir = vec2(s_dx + 0.22 * streak_val, s_dy);
		float r_edge_fade = smoothstep(0.0, 0.22, u) * smoothstep(head_pos, max(head_pos - 0.16, 0.0), u)
			* smoothstep(0.04, 0.30, span) * smoothstep(1.0, 0.88, span);
		refract_weight = clamp((streak_val * 0.78 + steel_edge * 0.35) * r_edge_fade * life_env * depth_soft, 0.0, 1.0);
	} else if (shape_mode == 1) {
		// =====================================================================
		// 模式 1：突刺 / 穿刺光束 / 垂劈风柱（中心线在 UV.y = 0.5）
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float across = abs(UV.y - 0.5) * 2.0;

		float tip_taper = pow(sin(u * 3.14159265), 0.55);
		float u_fade = smoothstep(0.0, 0.18, u) * smoothstep(1.0, 0.84, u);
		float across_norm = across / max(tip_taper, 0.08);
		if (across_norm > 1.0) {
			discard;
		}

		float flow_u = u * max(u_tiling, 1.2) - TIME * flow_speed * 1.35;
		float s_main = sample_streak(flow_u, UV.y);
		float s_sub = sample_streak(flow_u * 1.45 + 0.23, clamp(1.0 - UV.y, 0.0, 1.0));
		float streak_val = clamp(s_main * 0.68 + s_sub * 0.45, 0.0, 1.0);

		float diss_t = max(dissolve_progress, progress);
		float diss_mask = smoothstep(diss_t * 1.06 - 0.10, diss_t * 1.06 + 0.16, streak_val * 0.65 + (1.0 - across_norm) * 0.48);
		float radial_fade = smoothstep(1.0, 0.25, across_norm);

		// 中心极细冷钢锋线（约占宽 8%~12%）
		float core_w = max(edge_width * 0.95, 0.04);
		float steel_core = exp(-pow(across_norm / core_w, 2.0)) * u_fade * pow(life_fade, 0.75) * vert_life;

		float wind_alpha = streak_val * radial_fade * u_fade * diss_mask * vert_life * peak_alpha;
		float edge_alpha = steel_core * clamp(peak_alpha + edge_alpha_boost * 0.36, 0.24, 0.62);

		vec3 wind_col = mix(streak_color_dark, streak_color_light, clamp(streak_val * 0.8 + (1.0 - across_norm) * 0.3, 0.0, 1.0));
		surface_col = mix(wind_col, edge_line_color, clamp(steel_core * 1.25, 0.0, 1.0));
		visible_alpha = clamp(max(wind_alpha, edge_alpha) * opacity_scale * depth_soft, 0.0, 0.66);

		float s_dx = sample_streak(flow_u + 0.03, UV.y) - s_main;
		float s_dy = sample_streak(flow_u, clamp(UV.y + 0.04, 0.0, 1.0)) - s_main;
		refract_dir = vec2(s_dx, s_dy + sign(UV.y - 0.5) * 0.18 * streak_val);
		refract_weight = clamp((streak_val * 0.75 + steel_core * 0.30) * radial_fade * u_fade * life_env * depth_soft, 0.0, 1.0);
	} else {
		// =====================================================================
		// 模式 2：冲击环 / 锥形破风气环 / 无属性砸地空气波
		// =====================================================================
		vec2 p = (UV - vec2(0.5)) * 2.0;
		float r = length(p);
		if (r > 0.995 || r < 0.001) {
			discard;
		}
		float angle_u = atan(p.y, p.x) / 6.2831853 + 0.5;
		float p_val = clamp(progress, 0.0, 1.0);
		float fade = clamp(1.0 - p_val, 0.0, 1.0);
		float ease = 1.0 - pow(fade, 2.5);

		float target_r = (ring_mode == 1)
			? mix(mix(0.88, 0.14, pow(p_val, 1.45)), 0.84, external_radius_drive)
			: mix(mix(0.18, 0.90, ease), 0.84, external_radius_drive);

		float band_w = max(ring_thickness * mix(1.25, 0.85, p_val), 0.045);
		float dist = r - target_r;
		float ring_v = clamp(0.5 + dist / (band_w * 2.4), 0.0, 1.0);
		float ring_env = exp(-pow(dist / band_w, 2.0));
		float outer_fade = 1.0 - smoothstep(0.90, 0.995, r);

		// 环向拉丝风痕
		float flow_u = angle_u * max(u_tiling * 1.4, 1.6) + p_val * 0.85;
		float s_ring = sample_streak(flow_u, ring_v);

		// 波前极细冷银气锋线（占环宽约 10%）
		float crest_w = max(band_w * 0.18, 0.010);
		float crest = exp(-pow((dist - band_w * 0.22) / crest_w, 2.0)) * (1.0 - ground_dust_tint * 0.45);

		float env_time = smoothstep(0.0, 0.08, p_val) * pow(fade, 1.15);
		float wind_alpha = ring_env * mix(0.32, 1.0, s_ring) * env_time * outer_fade * peak_alpha;
		float crest_alpha = crest * env_time * outer_fade * clamp(peak_alpha * 1.15, 0.18, 0.44);

		// 无属性砸地可保留极克制的贴地暗灰尘波，绝不泛白光
		vec3 base_air = mix(streak_color_dark, streak_color_light, s_ring);
		vec3 ring_col = mix(base_air, dust_gray_color, ground_dust_tint * 0.62);
		surface_col = mix(ring_col, edge_line_color, clamp(crest * 0.85 * (1.0 - ground_dust_tint * 0.40), 0.0, 0.85));
		visible_alpha = clamp(max(wind_alpha, crest_alpha) * opacity_scale * depth_soft, 0.0, 0.50);

		vec2 radial_dir = p / r;
		refract_dir = radial_dir * (-dist / max(band_w, 0.02) * 0.85 + 0.25);
		refract_weight = clamp(ring_env * env_time * outer_fade * depth_soft, 0.0, 1.0);
	}

	if (visible_alpha < 0.004 && refract_weight < 0.015) {
		discard;
	}

	// 轻微空气折射采样背景，再将极细冷钢锋线 + 低透明度拉丝风痕叠于其上（绝不发白糊屏）
	vec2 uv_off = refract_dir * (refraction_strength * refract_weight);
	uv_off = clamp(uv_off, vec2(-0.032), vec2(0.032));
	vec2 refract_uv = clamp(SCREEN_UV + uv_off, vec2(0.002), vec2(0.998));
	vec3 refracted_bg = texture(SCREEN_TEXTURE, refract_uv).rgb;

	// 在折射覆盖区用 refracted_bg 做底色，按 visible_alpha 柔和叠入冷钢与风痕
	float refr_alpha = smoothstep(0.02, 0.35, refract_weight) * clamp(refraction_strength * 42.0, 0.0, 0.88);
	float out_alpha = clamp(max(visible_alpha, refr_alpha), 0.0, 0.94);
	float fg_blend = (out_alpha > 0.001) ? clamp(visible_alpha / out_alpha, 0.0, 1.0) : 0.0;

	ALBEDO = mix(refracted_bg, surface_col * COLOR.rgb, fg_blend);
	ALPHA = out_alpha;
}
