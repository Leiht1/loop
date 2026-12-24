shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 贴地高压蒸汽冲击环 / 寒江墨霜雾环着色器（vfx_res_thermal_shock_ring.gdshader）
// - 采样 tex_res_thermal_shock_ring_gray.png（Repeat 关，Clamp），先压掉 <0.04 暗底噪
// - 爆发铺开到位后锁死网格尺寸，全程靠噪点湍流撕裂或渗干消散，绝不靠缩小 scale 消失
// - 强制数学径向软裁切防正方形黑边
// - ring_mode = 0：炽霜爆高压蒸汽冲击环（外缘滚烫纯白/淡灰蒸汽，内环极短促透出白金余温）
// - ring_mode = 1：寒江雪贴地寒江墨霜雾（直接采样 tex_ink_marble_flow.png，ALBEDO/ALPHA 解耦）
// =============================================================================

uniform int ring_mode : hint_range(0, 1) = 0;

uniform sampler2D ring_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D erosion_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D ink_marble_tex : repeat_enable, filter_linear_mipmap;

uniform float luma_floor : hint_range(0.02, 0.14) = 0.045;
uniform float expand_progress : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float heat_flash : hint_range(0.0, 1.0) = 0.0;
uniform float opacity_scale : hint_range(0.0, 1.0) = 0.88;
uniform float flow_time : hint_range(0.0, 10.0) = 0.0;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered);
	if (dist >= 0.485) {
		discard;
	}

	// 数学径向软裁切，彻底杜绝正方形边框
	float radial_guard = 1.0 - smoothstep(0.39, 0.482, dist);

	// 压掉 <0.04 的 JPG/压缩暗底噪
	vec2 dir_n = (dist > 0.001) ? (centered / dist) : vec2(1.0, 0.0);
	vec2 turb_uv = UV * 2.6 - dir_n * (flow_time * 0.22) + vec2(seed_offset * 0.13, seed_offset * 0.21);
	float turb = texture(erosion_tex, turb_uv).r;
	float turb2 = texture(erosion_tex, UV * 4.8 + vec2(-flow_time * 0.16, flow_time * 0.12)).r;
	float erosion = turb * 0.65 + turb2 * 0.35;

	// 轻微极坐标径向扰动，打破规则圆形轮廓
	vec2 warped_uv = clamp(UV + dir_n * ((erosion - 0.5) * 0.028), vec2(0.005), vec2(0.995));
	float raw = texture(ring_tex, warped_uv).r;
	float luma = smoothstep(luma_floor, 0.90, raw);
	if (luma <= 0.008) {
		discard;
	}

	// 铺开波前遮罩（只管由内向外撕裂铺开，铺开后永远锁死目标尺寸不再缩回）
	float front_r = mix(0.08, 0.52, pow(clamp(expand_progress, 0.0, 1.0), 0.52));
	float front_mask = 1.0 - smoothstep(front_r - 0.11, front_r + 0.02, dist + (erosion - 0.5) * 0.05);
	if (front_mask <= 0.005) {
		discard;
	}

	// 湍流撕裂 / 渗干消散
	float diss_t = dissolve_progress * 1.18;
	float diss_field = erosion * 0.62 + luma * 0.38;
	float diss_mask = smoothstep(diss_t - 0.16, diss_t + 0.14, diss_field);
	if (diss_mask <= 0.005) {
		discard;
	}

	vec3 final_rgb;
	float final_alpha;

	if (ring_mode == 0) {
		// 炽霜爆高压蒸汽冲击环：
		// 外缘柔和滚烫纯白/淡灰蒸汽，内环极短促透出一缕白金余温后迅速转为高对比冷热白气
		vec3 cool_mist_gray = vec3(0.72, 0.78, 0.83);
		vec3 steam_white = vec3(0.95, 0.97, 0.99);
		vec3 warm_platinum = vec3(1.00, 0.86, 0.58);
		vec3 base_steam = mix(cool_mist_gray, steam_white, smoothstep(0.18, 0.82, luma * 0.78 + erosion * 0.22));
		float inner_ring = (1.0 - smoothstep(0.14, 0.31, dist)) * smoothstep(0.06, 0.16, dist);
		float heat_w = clamp(inner_ring * heat_flash * smoothstep(0.20, 0.78, luma), 0.0, 1.0);
		final_rgb = mix(base_steam, warm_platinum * 1.14, heat_w);
		final_alpha = clamp(pow(luma, 0.88) * radial_guard * front_mask * diss_mask * opacity_scale, 0.0, 0.86);
	} else {
		// 寒江雪贴地寒江墨霜雾：直接采样 tex_ink_marble_flow.png，黑白晕染且 ALBEDO/ALPHA 完全解耦
		vec2 m_uv = UV * 2.1 + vec2(seed_offset * 0.19, -seed_offset * 0.13);
		float marble = texture(ink_marble_tex, m_uv).r;
		float ink_mix = smoothstep(0.24, 0.76, marble * 0.78 + turb2 * 0.22);
		vec3 ink_black = vec3(0.036, 0.044, 0.056);
		vec3 frost_mist = vec3(0.86, 0.92, 0.96);
		final_rgb = mix(ink_black, frost_mist, ink_mix);
		final_alpha = clamp(smoothstep(0.06, 0.68, luma) * radial_guard * front_mask * diss_mask * opacity_scale, 0.0, 0.82);
	}

	if (final_alpha < 0.008) {
		discard;
	}
	ALBEDO = final_rgb;
	ALPHA = final_alpha;
}
