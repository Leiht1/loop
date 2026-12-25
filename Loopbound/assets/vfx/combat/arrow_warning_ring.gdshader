shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 弓兵箭雨 / Boss 不可弹反范围技地面红圈预警（严格使用成品贴图 vfx_arrow_warning_ring.png）
uniform sampler2D ring_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;
uniform vec3 tint_color : source_color = vec3(1.0, 0.24, 0.18);
uniform float hdr_boost : hint_range(0.5, 3.0) = 1.45;

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float r = length(centered);
	vec4 tex = texture(ring_tex, UV);

	// 顺着倒计时向外推进的淡红填充波，仅调制成品贴图内圈亮度与透明度
	float fill_mask = 1.0 - smoothstep(max(progress - 0.08, 0.0), progress + 0.04, r);
	float outer_rim = smoothstep(0.76, 0.94, r) * (1.0 - smoothstep(0.96, 1.0, r));
	float pulse = 0.88 + 0.18 * sin(TIME * (8.0 + progress * 10.0));

	float alpha = tex.a * fade_alpha * clamp(0.68 + fill_mask * 0.38 + outer_rim * 0.35, 0.0, 1.0);
	if (alpha < 0.015) {
		discard;
	}

	vec3 col = tex.rgb * tint_color * hdr_boost * pulse * (1.0 + fill_mask * 0.30 + outer_rim * 0.40);
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.96);
}
