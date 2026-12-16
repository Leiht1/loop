shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 统一色彩架构参数（默认无属性锐利银白/冷钢，后续秘境附魔火/雷/冰/风只需传参即可换色）
uniform vec3 core_color : source_color = vec3(0.98, 0.99, 1.0);
uniform vec3 edge_color : source_color = vec3(0.56, 0.70, 0.84);
uniform vec3 ink_edge_color : source_color = vec3(0.08, 0.11, 0.17);

// 程序化横向拉伸噪声（FastNoiseLite / NoiseTexture2D）
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

// 动态溶解进度（0 = 刚生成最锐利，1 = 边缘与尾部一丝丝撕裂消散）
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
uniform float core_hdr : hint_range(0.8, 8.0) = 3.2;
uniform float edge_hdr : hint_range(0.4, 4.0) = 1.35;
uniform float ink_edge_strength : hint_range(0.0, 1.0) = 0.58;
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

	// 横向拉伸双层丝缕噪声（UV.x 压缩拉长、UV.y 高频密排形成破风气丝）
	vec2 uv_main = vec2(age * streak_stretch - TIME * flow_speed * 0.25, span * streak_density);
	vec2 uv_fine = vec2(age * streak_stretch * 2.2 - TIME * flow_speed * 0.42 + 0.19, span * streak_density * 2.15 + 0.41);
	float n_main = texture(noise_tex, uv_main).r;
	float n_fine = texture(noise_tex, uv_fine).r;
	float streak_noise = clamp(n_main * 0.62 + n_fine * 0.38, 0.0, 1.0);

	// 头部锐利截断（极短收尖，无塑料齐平边缘）
	float head_pos = max(head_clip, 0.05);
	float head_sharp = smoothstep(head_pos, head_pos - 0.045, age);
	float head_tip_taper = smoothstep(head_pos, head_pos - 0.10, age + (1.0 - span) * 0.16);

	// 尾部丝缕化撕裂：越接近尾部，丝缕噪声对拖尾长度的扰动越强
	float tail_coord = age + (streak_noise - 0.48) * 0.42 * tail_fray * (1.0 - age * 0.65);
	float tail_mask = smoothstep(0.04, 0.78, tail_coord);

	// 横向跨度轮廓：外刃锐利收边，内侧随丝缕渐融进空气
	float outer_cut = smoothstep(1.0, 0.935, span);
	float inner_erosion = mix(0.28, 0.56, 1.0 - age) + (0.5 - streak_noise) * 0.32 * tail_fray;
	float inner_cut = smoothstep(inner_erosion - 0.18, inner_erosion + 0.22, span);
	float ribbon_shape = head_sharp * head_tip_taper * tail_mask * outer_cut * inner_cut;

	// 动态溶解消散：从尾部与内外边缘向高能刀锋一丝丝撕裂消失
	float edge_vulnerability = (1.0 - age) * 0.68 + (1.0 - span) * 0.42;
	float dissolve_field = streak_noise * 0.78 + (1.0 - edge_vulnerability) * 0.48;
	float dissolve_thresh = dissolve_progress * 1.18;
	float dissolve_mask = smoothstep(dissolve_thresh - 0.08, dissolve_thresh + 0.09, dissolve_field);
	float vert_dissolve = smoothstep(0.0, 0.24, vert_life * (0.65 + 0.55 * streak_noise));
	float live_mask = ribbon_shape * dissolve_mask * vert_dissolve;

	// 高 HDR 白金刀锋核心线（集中在外刃 razor_position 处，随连段略微增强锐度）
	float razor_w = max(razor_width * mix(1.0, 0.78, clamp(stage_boost * 0.35, 0.0, 0.4)), 0.012);
	float razor_dist = (span - razor_position) / razor_w;
	float razor_core = exp(-razor_dist * razor_dist) * smoothstep(0.14, 0.90, age) * head_sharp;
	// 锋刃丝缕高光微裂纹
	float core_wisp = razor_core * mix(0.72, 1.25, n_fine) * dissolve_mask * vert_dissolve;

	// 内侧破风气丝层
	float silk_strands = pow(clamp(streak_noise * 1.18, 0.0, 1.0), 1.45) * live_mask;

	// 水墨暗边带：在刀光最外轮廓及尾部细丝外沿形成克制的暗墨对比边，增强浅色背景辨识度
	float ink_outer = smoothstep(0.04, 0.28, live_mask) * (1.0 - smoothstep(0.28, 0.68, live_mask));
	float ink_rim = exp(-pow((span - min(razor_position + razor_w * 1.35, 0.975)) / (razor_w * 0.95), 2.0))
		* smoothstep(0.18, 0.85, age) * dissolve_mask * vert_dissolve;
	float ink_weight = clamp((ink_outer * 0.85 + ink_rim * 0.95) * ink_edge_strength, 0.0, 0.92);

	// 内外双色梯度 + HDR 泛光亮度合成
	float boost_gain = 1.0 + stage_boost * 0.26;
	vec3 air_col = edge_color * edge_hdr * boost_gain * mix(0.75, 1.28, silk_strands);
	vec3 hot_col = core_color * core_hdr * boost_gain;
	float core_mix = clamp(core_wisp * 1.35 + pow(age, 3.0) * razor_core * 0.55, 0.0, 1.0);
	vec3 blade_col = mix(air_col, hot_col, core_mix);

	// 水墨暗边只在亮度较低的边缘压暗，绝不污染高 HDR 白金核心线
	vec3 final_col = mix(blade_col, ink_edge_color, ink_weight * (1.0 - clamp(core_mix * 1.4, 0.0, 1.0)));

	float base_alpha = max(live_mask * (0.48 + 0.52 * silk_strands), core_wisp * 0.98);
	float ink_alpha = ink_weight * 0.62;
	float alpha = clamp(max(base_alpha, ink_alpha) * opacity_scale, 0.0, 0.98);

	if (alpha < 0.004) {
		discard;
	}

	ALBEDO = final_col * COLOR.rgb;
	ALPHA = alpha;
}
