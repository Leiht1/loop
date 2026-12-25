shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// 嵌入北侧石牌坊门洞的深邃向内吸扯型传送门（日间压深门心深靛/墨青对比、稳住外环亮青轮廓）
uniform sampler2D flow_tex : source_color, repeat_enable;
uniform sampler2D noise_tex : source_color, repeat_enable;
uniform vec3 core_deep : source_color = vec3(0.012, 0.045, 0.12);
uniform vec3 mist_outer : source_color = vec3(0.06, 0.28, 0.52);
uniform vec3 mist_rim : source_color = vec3(0.48, 0.88, 1.0);
uniform float emission_energy : hint_range(0.2, 2.5) = 1.48;
uniform float overall_alpha : hint_range(0.0, 1.0) = 0.94;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0; // [-1, 1]
	// 贴合门洞矩形的边缘柔化遮罩，让门幕自然嵌在石柱内壁
	float side_fade = smoothstep(1.0, 0.70, abs(p.x));
	float top_fade = smoothstep(1.0, 0.68, p.y);
	float bot_fade = smoothstep(-1.0, -0.72, p.y);
	float portal_mask = side_fade * top_fade * bot_fade;

	// 极坐标向内吸扯旋涡采样
	vec2 ep = vec2(p.x * 1.08, (p.y + 0.04) * 0.92);
	float r = length(ep);
	float angle = atan(ep.y, ep.x);
	float swirl_ang = angle + (1.2 - clamp(r, 0.0, 1.2)) * 1.8 - TIME * 0.35;

	vec2 uv_swirl = vec2(cos(swirl_ang), sin(swirl_ang)) * (r * 0.65) + vec2(0.5);
	vec2 uv_pull = vec2(angle / 6.283185 + 0.5, r * 1.35 + TIME * 0.14);

	float n_flow = texture(flow_tex, uv_swirl + vec2(0.0, -TIME * 0.06)).r;
	float n_pull = texture(noise_tex, uv_pull).r;
	float wisps = clamp(n_flow * 0.58 + n_pull * 0.42, 0.0, 1.0);

	// 门心压深制造向内纵深，中环高亮能量丝向内收束
	float core_dark = smoothstep(0.58, 0.05, r);
	float inner_ring = exp(-pow((r - 0.62) * 3.6, 2.0)) * (0.48 + 0.52 * wisps);
	float outer_aura = smoothstep(0.98, 0.42, r) * (0.28 + 0.42 * n_flow);
	float rim_streak = smoothstep(0.45, 0.88, n_pull) * exp(-pow((r - 0.46) * 4.2, 2.0));

	vec3 col = mix(mist_outer, core_deep, core_dark * 0.88);
	col = mix(col, mist_rim * emission_energy, clamp(inner_ring * 0.85 + rim_streak * 0.72, 0.0, 1.0));
	// 门心深处点缀极微弱的冷青深渊流光，不死黑但强对比
	col += vec3(0.05, 0.18, 0.32) * wisps * core_dark * 0.45;

	float body_alpha = clamp(core_dark * 0.84 + outer_aura * 0.68 + inner_ring * 0.88, 0.0, 1.0);
	ALBEDO = col;
	ALPHA = clamp(portal_mask * body_alpha * overall_alpha, 0.0, 0.92);
}
