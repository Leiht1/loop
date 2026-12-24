shader_type canvas_item;

// 造型模式：0 = 八角切角玄铁框，1 = 玄玉圆环框，2 = 古铜六角徽章框
uniform int shape_mode = 0;
uniform vec2 rect_size = vec2(68.0, 68.0);
uniform float outer_pad_px = 3.0;
uniform float chamfer_px = 8.0;
uniform float border_px = 1.6;
uniform float inner_inset_px = 4.2;
uniform float inner_line_px = 1.0;

// 颜色基准（严格对齐 Loopbound 标准色板，天雷严禁发紫）
uniform vec4 bg_color : source_color = vec4(0.0706, 0.0824, 0.1059, 0.90);
uniform vec4 inner_tint_color : source_color = vec4(0.0392, 0.0471, 0.0627, 0.94);
uniform vec4 border_color : source_color = vec4(0.7686, 0.6078, 0.3569, 1.0);
uniform vec4 inner_border_color : source_color = vec4(0.7686, 0.6078, 0.3569, 0.48);

// 属性流光驱动：0 = 无属性冷钢银，1 = 炽火暖橙，2 = 天雷纯蓝白（零紫色），3 = 古铜亮金
uniform int element_type = 0;
uniform float glow_strength : hint_range(0.0, 2.0) = 0.0;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float disabled_amount : hint_range(0.0, 1.0) = 0.0;

float sd_chamfer_box(vec2 p, vec2 b, float c) {
	vec2 q = abs(p) - b;
	float box_d = max(q.x, q.y);
	float diag_d = (abs(p.x) + abs(p.y) - (b.x + b.y - c)) * 0.70710678;
	return max(box_d, diag_d);
}

float sd_hexagon_pointy(vec2 p, float r) {
	const vec3 k = vec3(-0.866025404, 0.5, 0.577350269);
	vec2 q = abs(p);
	q -= 2.0 * min(dot(k.xy, q), 0.0) * k.xy;
	q -= vec2(clamp(q.x, -k.z * r, k.z * r), r);
	return length(q) * sign(q.y);
}

float eval_shape_sdf(vec2 p, vec2 half_ext) {
	if (shape_mode == 1) {
		float r = min(half_ext.x, half_ext.y);
		return length(p) - r;
	} else if (shape_mode == 2) {
		float r = min(half_ext.x, half_ext.y) * 0.92;
		return sd_hexagon_pointy(p, r);
	}
	float c = min(chamfer_px, min(half_ext.x, half_ext.y) * 0.72);
	return sd_chamfer_box(p, half_ext, c);
}

float hash11(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453123);
}

float noise1d(float x) {
	float i = floor(x);
	float f = fract(x);
	float u = f * f * (3.0 - 2.0 * f);
	return mix(hash11(i), hash11(i + 1.0), u);
}

void fragment() {
	vec2 sz = max(rect_size, vec2(8.0));
	vec2 p = (UV - 0.5) * sz;
	vec2 half_ext = max(sz * 0.5 - vec2(outer_pad_px), vec2(2.0));

	float d = eval_shape_sdf(p, half_ext);
	float aa = 1.0;
	float fill_mask = 1.0 - smoothstep(-aa * 0.5, aa * 0.5, d);

	// 主外边框
	float border_mask = (1.0 - smoothstep(-aa * 0.5, aa * 0.5, d))
		* smoothstep(-border_px - aa * 0.5, -border_px + aa * 0.5, d);

	// 极细内古铜回线
	float inner_d = d + inner_inset_px;
	float inner_line_mask = (1.0 - smoothstep(-inner_line_px * 0.5 - aa * 0.5, -inner_line_px * 0.5 + aa * 0.5, abs(inner_d)))
		* fill_mask;

	// 玄铁材质微弱上下渐变与凹槽感
	float grad_y = clamp(UV.y, 0.0, 1.0);
	vec3 base_bg = mix(bg_color.rgb * 1.12, inner_tint_color.rgb, grad_y * 0.65);
	float center_vignette = smoothstep(0.0, 0.95, length((UV - 0.5) * 1.6));
	base_bg = mix(base_bg, inner_tint_color.rgb * 0.88, center_vignette * 0.35);

	// 边缘流光计算
	float angle = atan(p.y, p.x);
	float norm_ang = (angle + 3.14159265) / 6.28318530;
	vec3 accent_edge = border_color.rgb;
	vec3 accent_core = vec3(0.949, 0.847, 0.608);
	float flow_wave = 0.0;
	float inner_aura = 0.0;

	if (element_type == 1) {
		// 炽火暖橙（#FF6E14 / #FFD27D）低频呼吸流光与底焰暖晕
		accent_edge = vec3(1.0, 0.4314, 0.0784);
		accent_core = vec3(1.0, 0.8235, 0.4902);
		float n1 = noise1d(norm_ang * 14.0 - TIME * 2.2);
		float n2 = noise1d(norm_ang * 24.0 + TIME * 3.1);
		float breath = 0.68 + 0.32 * sin(TIME * 3.0 + norm_ang * 6.2831853 * 2.0);
		flow_wave = (0.45 + 0.55 * (n1 * 0.6 + n2 * 0.4)) * breath;
		float bottom_warm = smoothstep(0.15, 1.0, UV.y) * smoothstep(-16.0, 0.0, d);
		inner_aura = (bottom_warm * 0.42 + smoothstep(-10.0, 0.0, d) * 0.28) * glow_strength;
	} else if (element_type == 2) {
		// 天雷纯自然蓝白（#57C4FF / #EDF9FF），严禁出现任何紫色成分
		accent_edge = vec3(0.3412, 0.7686, 1.0);
		accent_core = vec3(0.9294, 0.9765, 1.0);
		float arc1 = pow(noise1d(norm_ang * 32.0 + TIME * 11.0), 2.4);
		float arc2 = pow(noise1d(norm_ang * 48.0 - TIME * 16.5), 3.0);
		float pulse = 0.62 + 0.38 * sin(TIME * 8.5 + norm_ang * 18.8495);
		flow_wave = clamp(0.35 + (arc1 * 0.75 + arc2 * 0.95) * pulse, 0.0, 1.35);
		inner_aura = smoothstep(-9.0, 0.0, d) * (0.22 + arc2 * 0.34) * glow_strength;
	} else if (element_type == 3) {
		// 古铜亮金流光（#C49B5B / #F2D89B）
		accent_edge = vec3(0.7686, 0.6078, 0.3569);
		accent_core = vec3(0.9490, 0.8471, 0.6078);
		float sweep = 0.5 + 0.5 * sin(norm_ang * 6.2831853 - TIME * 1.8);
		flow_wave = 0.45 + 0.55 * pow(sweep, 2.0);
		inner_aura = smoothstep(-10.0, 0.0, d) * 0.16 * glow_strength;
	} else if (element_type == 4) {
		// 玄冰浅冰青/霜碧（#8CEEE8 / #F2FFFF），慢速晶格折射微闪，彻底区隔电光蓝与紫色
		accent_edge = vec3(0.5490, 0.9333, 0.9098);
		accent_core = vec3(0.9490, 1.0000, 1.0000);
		float facet = pow(noise1d(norm_ang * 20.0 + TIME * 1.4), 2.2);
		float shimmer = 0.55 + 0.45 * sin(TIME * 2.1 + norm_ang * 12.56637);
		flow_wave = clamp(0.40 + (0.42 * shimmer + 0.55 * facet), 0.0, 1.25);
		inner_aura = smoothstep(-10.0, 0.0, d) * (0.20 + facet * 0.24) * glow_strength;
	} else if (element_type == 5) {
		// 玄墨水墨（高对比黑白宣灰 #14171D / #EDF1F5），干笔宣白流丝与浓墨内缘
		accent_edge = vec3(0.7608, 0.7922, 0.8353);
		accent_core = vec3(0.9686, 0.9765, 0.9882);
		float s1 = noise1d(norm_ang * 18.0 + TIME * 1.3);
		float s2 = noise1d(norm_ang * 32.0 - TIME * 1.9);
		float stroke = 0.54 + 0.46 * sin(TIME * 2.2 + norm_ang * 12.56637);
		flow_wave = clamp(0.38 + (s1 * 0.58 + s2 * 0.42) * stroke, 0.0, 1.25);
		inner_aura = smoothstep(-11.0, 0.0, d) * (0.16 + s2 * 0.22) * glow_strength;
	} else {
		// 无属性冷钢银微弱金属高光
		accent_edge = border_color.rgb;
		accent_core = vec3(0.84, 0.89, 0.93);
		float sheen = 0.5 + 0.5 * sin((UV.x + UV.y) * 3.14159);
		flow_wave = 0.25 + 0.25 * sheen;
	}

	// 悬停亮金提亮 & 禁用灰化
	vec3 ready_gold = vec3(0.9490, 0.8471, 0.6078);
	vec3 muted_gray = vec3(0.4941, 0.5216, 0.5569);

	vec3 final_border = mix(border_color.rgb, mix(accent_edge, accent_core, clamp(flow_wave * 0.65, 0.0, 1.0)), clamp(glow_strength * 0.85, 0.0, 1.0));
	final_border = mix(final_border, ready_gold, clamp(hover_amount * 0.75 + flash_amount * 0.92, 0.0, 1.0));

	vec3 final_inner_line = mix(inner_border_color.rgb, accent_core, clamp(glow_strength * 0.45 + hover_amount * 0.5, 0.0, 1.0));
	vec3 final_bg = base_bg + accent_edge * inner_aura * 0.55;
	final_bg += ready_gold * (hover_amount * 0.09 + flash_amount * 0.36);

	if (disabled_amount > 0.001) {
		float luma_bg = dot(final_bg, vec3(0.299, 0.587, 0.114));
		final_bg = mix(final_bg, vec3(luma_bg * 0.85), disabled_amount * 0.75);
		final_border = mix(final_border, muted_gray * 0.82, disabled_amount * 0.88);
		final_inner_line = mix(final_inner_line, muted_gray * 0.55, disabled_amount * 0.88);
	}

	// 柔和外光晕（仅在 outer_pad_px 留白区衰减，无矩形硬切边）
	float outer_glow_band = exp(-max(d, 0.0) * 0.85) * smoothstep(outer_pad_px + 0.5, 0.0, d);
	float halo_power = (glow_strength * (0.45 + 0.55 * flow_wave) + hover_amount * 0.75 + flash_amount * 1.15) * (1.0 - disabled_amount * 0.9);
	vec3 halo_col = mix(accent_edge, ready_gold, clamp(hover_amount * 0.7 + flash_amount, 0.0, 1.0));
	float halo_alpha = outer_glow_band * clamp(halo_power * 0.58, 0.0, 0.85) * (1.0 - fill_mask);

	// 合成像素
	vec3 col = final_bg;
	col = mix(col, final_inner_line, inner_line_mask * inner_border_color.a * (1.0 - disabled_amount * 0.45));
	col = mix(col, final_border, border_mask);
	col += ready_gold * (border_mask * flash_amount * 0.85);

	float shape_alpha = fill_mask * max(bg_color.a, border_mask);
	float out_alpha = max(shape_alpha, halo_alpha);
	vec3 out_rgb = mix(halo_col, col, smoothstep(0.0, 0.45, shape_alpha));

	// 禁用态整体微降透明
	out_alpha *= mix(1.0, 0.72, disabled_amount);

	COLOR = vec4(out_rgb, out_alpha) * COLOR;
}
