shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 定向命中星芒切割线着色器（统一三色架构参数，彻底取代粗糙球形/白块受击特效）
uniform vec3 core_color : source_color = vec3(0.98, 0.99, 1.0);
uniform vec3 edge_color : source_color = vec3(0.58, 0.72, 0.86);
uniform vec3 ink_edge_color : source_color = vec3(0.08, 0.11, 0.17);

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float core_hdr : hint_range(1.0, 4.5) = 2.45;
uniform float edge_hdr : hint_range(0.4, 2.6) = 1.18;
uniform float ink_edge_strength : hint_range(0.0, 1.0) = 0.62;
uniform float opacity_scale : hint_range(0.05, 1.5) = 0.95;

void fragment() {
	// UV.x: 0..1 沿星芒切割线长轴（0.5 为命中交点中心）
	// UV.y: 0..1 沿切割线短轴厚度（0.5 为极细核心轴线）
	float ax = abs(UV.x - 0.5) * 2.0;
	float ay = abs(UV.y - 0.5) * 2.0;

	float fade = clamp(1.0 - progress, 0.0, 1.0);
	float n = texture(noise_tex, vec2(UV.x * 2.6 - progress * 1.4, UV.y * 4.5)).r;

	// 随生命周期先极速炸裂伸展、后向两端收细撕裂
	float length_reach = mix(0.28, 1.0, 1.0 - pow(fade, 3.2));
	float along_norm = ax / max(length_reach, 0.08);
	if (along_norm > 1.0) {
		discard;
	}

	// 极锐双尖星芒轮廓：中心略宽、向两头迅速收为针芒
	float needle_width = pow(max(1.0 - along_norm, 0.0), 1.65) * mix(1.0, 0.24, pow(progress, 1.1));
	float across_norm = ay / max(needle_width, 0.015);

	// 极细白金核心切割线 + 外围冷钢芒辉
	float razor_line = exp(-across_norm * across_norm * 14.0) * (1.0 - along_norm * 0.55);
	float outer_glint = exp(-across_norm * across_norm * 2.8) * pow(1.0 - along_norm, 0.85);

	// 中心星核交叉亮点
	float center_star = exp(-(ax * ax * 18.0 + ay * ay * 8.0)) * pow(fade, 1.5);

	// 丝缕动态溶解（从外沿与两端快速撕裂收束）
	float dissolve_field = n * 0.65 + (1.0 - along_norm) * 0.55 + razor_line * 0.45;
	float dissolve_mask = smoothstep(progress * 1.12 - 0.12, progress * 1.12 + 0.12, dissolve_field);

	// 极细水墨暗边勾勒星芒轮廓（白天背景高辨识度）
	float ink_rim = smoothstep(0.06, 0.30, outer_glint) * (1.0 - smoothstep(0.28, 0.65, outer_glint))
		* ink_edge_strength * dissolve_mask;

	float hot = clamp((razor_line * 1.25 + center_star * 1.4) * dissolve_mask, 0.0, 2.0);
	float glow = outer_glint * mix(0.75, 1.25, n) * dissolve_mask;

	vec3 col = mix(edge_color * edge_hdr, core_color * core_hdr, clamp(hot, 0.0, 1.0));
	col = mix(col, ink_edge_color, clamp(ink_rim * (1.0 - clamp(hot * 1.4, 0.0, 1.0)), 0.0, 0.85));

	float alpha = clamp(max(hot * 0.96 + glow * 0.62, ink_rim * 0.68) * pow(fade, 0.65) * opacity_scale, 0.0, 0.98);
	if (alpha < 0.004) {
		discard;
	}

	ALBEDO = col * COLOR.rgb;
	ALPHA = alpha;
}
