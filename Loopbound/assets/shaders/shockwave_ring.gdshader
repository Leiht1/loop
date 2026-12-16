shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 统一色彩架构参数（默认无属性锐利银白/冷钢）
uniform vec3 core_color : source_color = vec3(0.98, 0.99, 1.0);
uniform vec3 edge_color : source_color = vec3(0.56, 0.70, 0.84);
uniform vec3 ink_edge_color : source_color = vec3(0.08, 0.11, 0.17);

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float ring_thickness : hint_range(0.02, 0.32) = 0.095;
uniform float radial_streaks : hint_range(4.0, 36.0) = 14.0;
uniform float core_hdr : hint_range(0.8, 8.0) = 3.6;
uniform float edge_hdr : hint_range(0.4, 4.0) = 1.4;
uniform float ink_edge_strength : hint_range(0.0, 1.0) = 0.52;
uniform float opacity_scale : hint_range(0.05, 1.5) = 0.92;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}

	float angle = atan(p.y, p.x);
	float angle_u = angle / 6.2831853 + 0.5;
	float fade = clamp(1.0 - progress, 0.0, 1.0);
	float ease = 1.0 - pow(fade, 2.75);

	// 径向拉伸程序化气浪噪声
	float n1 = texture(noise_tex, vec2(r * 1.8 - progress * 2.2, angle_u * radial_streaks * 0.25)).r;
	float n2 = texture(noise_tex, vec2(r * 3.4 - progress * 3.8 + 0.23, angle_u * radial_streaks * 0.55 + 0.41)).r;
	float radial_noise = clamp(n1 * 0.6 + n2 * 0.4, 0.0, 1.0);

	// 主扩散气浪环半径 + 细微破风扰动
	float target_r = mix(0.14, 0.90, ease);
	float jitter = (radial_noise - 0.5) * 0.055 * (0.35 + progress * 0.65);
	float dist_to_ring = r - (target_r + jitter);

	// 外前沿极锐气爆白金核心线
	float sharp_w = max(ring_thickness * mix(0.32, 0.16, progress), 0.012);
	float front_core = exp(-pow(dist_to_ring / sharp_w, 2.0));

	// 内侧拖尾气浪带（不对称：前沿陡峭锐利，内侧拉出丝缕破风尾流）
	float trail_w = ring_thickness * mix(1.45, 0.85, progress);
	float inner_tail = smoothstep(target_r + sharp_w * 0.8, target_r - sharp_w * 0.5, r)
		* smoothstep(target_r - trail_w * (1.2 + radial_noise * 0.8), target_r - sharp_w * 0.3, r);
	float secondary_ring = exp(-pow((r - mix(0.08, 0.68, ease)) / (sharp_w * 1.45), 2.0)) * fade * 0.55;

	// 丝缕动态溶解消散
	float dissolve_thresh = pow(progress, 1.25) * 1.08;
	float dissolve_mask = smoothstep(dissolve_thresh - 0.12, dissolve_thresh + 0.16, radial_noise * 0.72 + front_core * 0.52);

	// 空气折射/水墨暗边衬托（紧贴气浪外沿，增强白天浅色背景辨识度）
	float ink_rim = exp(-pow((dist_to_ring - sharp_w * 1.15) / (sharp_w * 1.1), 2.0))
		* ink_edge_strength * fade * dissolve_mask;

	// 中心极短初爆高光
	float center_pop = exp(-r * (8.0 + progress * 22.0)) * pow(fade, 4.0) * 0.65;

	float wave_body = (inner_tail * mix(0.45, 1.25, radial_noise) + secondary_ring) * dissolve_mask;
	float hot_ring = (front_core * mix(0.78, 1.25, n2) + center_pop) * dissolve_mask;

	vec3 col_air = edge_color * edge_hdr;
	vec3 col_hot = core_color * core_hdr;
	float core_w = clamp(hot_ring * 1.25, 0.0, 1.0);
	vec3 col = mix(col_air, col_hot, core_w);
	col = mix(col, ink_edge_color, clamp(ink_rim * (1.0 - core_w * 1.2), 0.0, 0.85));

	float outer_fade = 1.0 - smoothstep(0.88, 1.0, r);
	float alpha = clamp(max(hot_ring * 0.95 + wave_body * 0.68, ink_rim * 0.65) * fade * outer_fade * opacity_scale, 0.0, 0.96);
	if (alpha < 0.004) {
		discard;
	}

	ALBEDO = col * COLOR.rgb;
	ALPHA = alpha;
}
