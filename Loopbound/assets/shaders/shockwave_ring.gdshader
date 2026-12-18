shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 统一色彩架构参数（默认无属性锐利银白/冷钢）
uniform vec3 core_color : source_color = vec3(0.98, 0.99, 1.0);
uniform vec3 edge_color : source_color = vec3(0.56, 0.70, 0.84);
uniform vec3 ink_edge_color : source_color = vec3(0.08, 0.11, 0.17);

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

// 0 = 外扩冲击波环，1 = 内收聚拢环（共鸣坍缩 / 强化闪避落点凝形），2 = 地面余烬焦环
uniform int ring_mode : hint_range(0, 2) = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float ring_thickness : hint_range(0.015, 0.32) = 0.085;
uniform float radial_streaks : hint_range(4.0, 36.0) = 14.0;
uniform float core_hdr : hint_range(0.8, 4.0) = 2.2;
uniform float edge_hdr : hint_range(0.4, 2.4) = 1.08;
uniform float ink_edge_strength : hint_range(0.0, 1.0) = 0.62;
uniform float opacity_scale : hint_range(0.05, 1.5) = 0.92;
// 0.0 = 兼容旧版内置半径推进；1.0 = 环壁锚定在 UV 半径 0.86，由外部节点 scale 精确驱动世界半径（用于共鸣三拍清晰地环/聚焦圈）
uniform float external_radius_drive : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	// 轻微朝相机与法向正偏置，确保贴地气浪环永远位于地面与焦痕 Decal 之上
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_cam_vec = CAMERA_POSITION_WORLD - world_pos;
	float cam_dist = length(to_cam_vec);
	if (cam_dist > 0.001) {
		world_pos += (to_cam_vec / cam_dist) * 0.08 + vec3(0.0, 0.025, 0.0);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world_pos, 1.0)).xyz;
	}
}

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

	// 径向拉伸程序化气浪噪声（增加轻微域扭曲，强化火环暗焦撕裂与电环尖锐锯齿感）
	float n1 = texture(noise_tex, vec2(r * 1.8 - progress * 2.2, angle_u * radial_streaks * 0.25)).r;
	float n2 = texture(noise_tex, vec2(r * 3.4 - progress * 3.8 + (n1 - 0.5) * 0.16, angle_u * radial_streaks * 0.55 + 0.41)).r;
	float radial_noise = clamp(n1 * 0.56 + n2 * 0.44, 0.0, 1.0);

	if (ring_mode == 2) {
		// 地面余烬焦环：暗焦外圈衬底 + 逐渐冷却熄灭的橙红余烬细裂纹（0.45s 干脆收尾）
		float char_band = exp(-pow((r - 0.76) / max(ring_thickness * 1.65, 0.06), 2.0));
		float char_noise = smoothstep(0.22, 0.78, radial_noise);
		float char_mask = char_band * mix(0.55, 1.0, char_noise);
		float ember_vein = exp(-pow((r - (0.76 + (n1 - 0.5) * 0.08)) / max(ring_thickness * 0.45, 0.018), 2.0))
			* smoothstep(0.42, 0.86, n2) * pow(fade, 1.45);
		float cool_fade = pow(fade, 1.15);
		vec3 col_ember = mix(edge_color * edge_hdr, core_color * core_hdr, clamp(ember_vein * 1.1, 0.0, 1.0));
		vec3 col = mix(ink_edge_color, col_ember, clamp(ember_vein * 1.25, 0.0, 1.0));
		float alpha = clamp((char_mask * 0.68 + ember_vein * 0.85) * cool_fade * opacity_scale, 0.0, 0.90);
		if (alpha < 0.008) {
			discard;
		}
		ALBEDO = col * COLOR.rgb;
		ALPHA = alpha;
	} else if (ring_mode == 1) {
		// 内收聚拢光环：支持内置坍缩或外部半径精准收紧（如落雷聚焦预告圈 1.8m -> 0.5m）
		float in_ease = pow(progress, 1.55);
		float target_r = mix(mix(0.88, 0.10, in_ease), 0.86, external_radius_drive);
		float jitter = (radial_noise - 0.5) * mix(0.03, 0.042, external_radius_drive) * (1.0 - progress * 0.5);
		float dist_to_ring = r - (target_r + jitter);
		float sharp_w = max(ring_thickness * mix(0.38, 0.24, progress), 0.012);
		float core_ring = exp(-pow(dist_to_ring / sharp_w, 2.0));
		float outer_tail = smoothstep(target_r - sharp_w * 0.4, target_r + sharp_w * 0.5, r)
			* smoothstep(target_r + ring_thickness * 1.4, target_r + sharp_w * 0.2, r) * radial_noise;
		float ink_rim = exp(-pow((dist_to_ring + sharp_w * 1.1) / (sharp_w * 1.2), 2.0)) * ink_edge_strength;
		float env_default = smoothstep(0.0, 0.14, progress) * smoothstep(1.0, 0.76, progress);
		float env_ext = smoothstep(0.0, 0.10, progress) * (1.0 - smoothstep(0.74, 1.0, progress));
		float env = mix(env_default, env_ext, external_radius_drive);
		vec3 col = mix(edge_color * edge_hdr, core_color * core_hdr, clamp(core_ring * 1.2, 0.0, 1.0));
		col = mix(col, ink_edge_color, clamp(ink_rim * (1.0 - core_ring * 1.25), 0.0, 0.82));
		float alpha = clamp(max(core_ring * 0.95 + outer_tail * 0.55, ink_rim * 0.62) * env * opacity_scale, 0.0, 0.94);
		if (alpha < 0.006) {
			discard;
		}
		ALBEDO = col * COLOR.rgb;
		ALPHA = alpha;
	} else {
		// 主扩散气浪环半径：external_radius_drive = 1.0 时锚定在 0.86 由外部 TRANS_QUART 节点缩放精确推进，前 62% 饱满清晰、后 38% 平滑消散
		float target_r = mix(mix(0.14, 0.94, ease), 0.86, external_radius_drive);
		float jitter = (radial_noise - 0.5) * 0.058 * (0.35 + progress * 0.65);
		float dist_to_ring = r - (target_r + jitter);

		// 外前沿极锐气爆核心线（加粗厚实环时呈现饱满高张力冲击波带）
		float sharp_w = max(ring_thickness * mix(0.38, 0.22, progress), 0.014);
		float front_core = exp(-pow(dist_to_ring / sharp_w, 2.0));

		// 内侧拖尾气浪带（不对称：前沿陡峭锐利，内侧拉出丝缕破风尾流；极细环时抑制双环与白心团）
		float thin_suppress = smoothstep(0.025, 0.055, ring_thickness);
		float trail_w = ring_thickness * mix(1.42, 0.88, progress);
		float inner_tail = smoothstep(target_r + sharp_w * 0.8, target_r - sharp_w * 0.5, r)
			* smoothstep(target_r - trail_w * (1.15 + radial_noise * 0.68), target_r - sharp_w * 0.3, r);
		float secondary_ring = exp(-pow((r - mix(0.08, 0.70, ease)) / (sharp_w * 1.35), 2.0)) * fade * 0.38 * thin_suppress * (1.0 - external_radius_drive);

		// 丝缕动态溶解消散（外部驱动模式下前 62% 保持清晰饱满，0.62~1.0 平滑溶解）
		float ext_diss_u = smoothstep(0.58, 1.0, progress);
		float dissolve_thresh = mix(pow(progress, 1.25) * 1.08, ext_diss_u * 1.06, external_radius_drive);
		float dissolve_mask = smoothstep(dissolve_thresh - 0.12, dissolve_thresh + 0.16, radial_noise * 0.72 + front_core * 0.56);
		float alpha_fade = mix(fade, smoothstep(0.0, 0.06, progress) * (1.0 - smoothstep(0.62, 1.0, progress)), external_radius_drive);

		// 暗焦/水墨外沿衬底层（Alpha-Blend 强对比框边，衬托高亮细芯且防过曝糊屏）
		float ink_rim = (exp(-pow((dist_to_ring - sharp_w * 1.28) / (sharp_w * 1.48), 2.0))
			+ exp(-pow((dist_to_ring + sharp_w * 1.50) / (sharp_w * 1.62), 2.0)) * 0.62)
			* ink_edge_strength * alpha_fade * dissolve_mask;

		// 克制的中心初爆微闪（外部驱动地环关闭中心闪白，保证中心火浪/黑烟层次干净）
		float center_pop = exp(-r * (12.0 + progress * 28.0)) * pow(fade, 4.8) * 0.18 * thin_suppress * (1.0 - external_radius_drive);

		float wave_body = (inner_tail * mix(0.48, 1.22, radial_noise) + secondary_ring) * dissolve_mask;
		float hot_ring = (front_core * mix(0.84, 1.22, n2) + center_pop) * dissolve_mask;

		vec3 col_air = edge_color * edge_hdr;
		vec3 col_hot = core_color * core_hdr;
		float core_w = clamp(hot_ring * 1.24, 0.0, 1.0);
		vec3 col = mix(col_air, col_hot, core_w);
		col = mix(col, ink_edge_color, clamp(ink_rim * (1.0 - core_w * 1.12), 0.0, 0.92));

		float outer_fade = 1.0 - smoothstep(0.92, 1.0, r);
		float alpha = clamp(max(hot_ring * 0.96 + wave_body * 0.68, ink_rim * 0.82) * alpha_fade * outer_fade * opacity_scale, 0.0, 0.96);
		if (alpha < 0.004) {
			discard;
		}

		ALBEDO = col * COLOR.rgb;
		ALPHA = alpha;
	}
}
