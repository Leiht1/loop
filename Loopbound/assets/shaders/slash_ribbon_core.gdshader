shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

// 双层渲染顶层高 HDR 丝缕核心着色器（统一三色接口，与 slash_ribbon.gdshader 配套）
uniform vec3 core_color : source_color = vec3(0.98, 0.99, 1.0);
uniform vec3 edge_color : source_color = vec3(0.56, 0.70, 0.84);
uniform vec3 ink_edge_color : source_color = vec3(0.08, 0.11, 0.17);

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float streak_density : hint_range(2.0, 32.0) = 14.0;
uniform float streak_stretch : hint_range(0.2, 6.0) = 1.6;
uniform float flow_speed : hint_range(0.0, 16.0) = 4.2;
uniform float core_hdr : hint_range(0.8, 10.0) = 4.4;
uniform float edge_hdr : hint_range(0.2, 5.0) = 1.6;
uniform float core_sharpness : hint_range(2.0, 24.0) = 10.0;
uniform float opacity_scale : hint_range(0.05, 1.5) = 0.95;

void fragment() {
	// UV.x: 0..1 沿长度/弧长（两端收尖）
	// UV.y: 0..1 沿宽度（0.5 为锐利核心中线）
	float along = clamp(UV.x, 0.0, 1.0);
	float across = abs(UV.y - 0.5) * 2.0;

	vec2 uv_n1 = vec2(along * streak_stretch - TIME * flow_speed * 0.30, UV.y * streak_density);
	vec2 uv_n2 = vec2(along * streak_stretch * 2.3 - TIME * flow_speed * 0.55 + 0.31, UV.y * streak_density * 2.0 + 0.17);
	float n = texture(noise_tex, uv_n1).r * 0.6 + texture(noise_tex, uv_n2).r * 0.4;

	// 两端针尖收束
	float tip_profile = pow(sin(along * 3.14159265), 0.58);
	float w_norm = across / max(tip_profile, 0.045);

	// 极锐核心线 + 外围丝缕晕光
	float core_line = exp(-w_norm * w_norm * core_sharpness);
	float halo = exp(-w_norm * w_norm * (core_sharpness * 0.24)) * mix(0.55, 1.35, n);

	// 边缘与两端丝缕溶解
	float dissolve_field = n * 0.72 + (1.0 - across) * 0.36 + tip_profile * 0.28;
	float dissolve_thresh = dissolve_progress * 1.24;
	float dissolve_mask = smoothstep(dissolve_thresh - 0.08, dissolve_thresh + 0.10, dissolve_field);

	float intensity = (core_line * core_hdr + halo * edge_hdr) * dissolve_mask * COLOR.a;
	vec3 col = mix(edge_color, core_color, clamp(core_line * 1.3, 0.0, 1.0));
	// 极微弱的暗边色彩参考权重（保持参数接口完全一致并防止过曝发白失色）
	col = mix(col, mix(edge_color, ink_edge_color, 0.25), clamp((1.0 - core_line) * 0.15, 0.0, 0.15));

	float alpha = clamp((core_line * 0.95 + halo * 0.55) * dissolve_mask * opacity_scale * COLOR.a, 0.0, 0.98);
	if (alpha < 0.003) {
		discard;
	}

	ALBEDO = col * intensity * COLOR.rgb;
	ALPHA = alpha;
}
