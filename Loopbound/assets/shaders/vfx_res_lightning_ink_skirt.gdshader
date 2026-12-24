shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// =============================================================================
// 雷 + 玄墨「墨雷劫」贴地低矮宽幅黑白水墨气浪（适配 vfx_mesh_shockwave_skirt.glb）
// - 低不透明度 + Fresnel 视角柔边 pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.8)
// - 低倍率 0.52 采样 tex_ink_marble_flow，呈现快速消散的黑白水墨气浪
// =============================================================================

uniform sampler2D ink_marble_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D ink_splash_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D brush_noise_tex : repeat_enable, filter_linear_mipmap;

uniform float luma_floor : hint_range(0.02, 0.10) = 0.04;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float opacity_scale : hint_range(0.0, 1.0) = 0.62;
uniform float flow_time : hint_range(0.0, 10.0) = 0.0;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

void fragment() {
	float u = UV.x;
	float v = clamp(UV.y, 0.0, 1.0);

	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float view_soft = pow(clamp(ndv, 0.0, 1.0), 1.8);
	if (view_soft <= 0.01) {
		discard;
	}

	float ang = u * 6.2831853 + seed_offset * 0.27 + flow_time * 0.35;
	vec2 dir2 = vec2(cos(ang), sin(ang));

	vec2 splash_uv = vec2(0.5) + dir2 * clamp(0.10 + v * 0.36, 0.04, 0.475);
	float splash_luma = smoothstep(luma_floor, 0.78, texture(ink_splash_tex, splash_uv).r);

	// 低倍率 0.52 采样大理石纹，避免细密条纹
	vec2 marble_uv = vec2(0.5) + dir2 * (0.14 + v * 0.36) * 0.52 + vec2(seed_offset * 0.07, -seed_offset * 0.05);
	float marble = texture(ink_marble_tex, marble_uv).r;

	vec2 noise_uv = dir2 * (1.25 + v * 1.40) + vec2(flow_time * 0.22, -flow_time * 0.18);
	float b_noise = texture(brush_noise_tex, noise_uv).r;

	float inner_fade = smoothstep(0.0, 0.18, v);
	float outer_fade = 1.0 - smoothstep(0.64, 1.0, v + (b_noise - 0.5) * 0.16);
	float edge_mask = inner_fade * outer_fade;
	if (edge_mask <= 0.005) {
		discard;
	}

	float diss_field = splash_luma * 0.52 + b_noise * 0.48;
	float diss_t = dissolve_progress * 1.16;
	float diss_mask = smoothstep(diss_t - 0.20, diss_t + 0.16, diss_field);
	if (diss_mask <= 0.005) {
		discard;
	}

	vec3 deep_ink = vec3(0.016, 0.020, 0.027);
	vec3 mist_gray = vec3(0.42, 0.46, 0.52);
	vec3 pale_white = vec3(0.90, 0.95, 0.99);
	float broad = clamp(marble * 0.72 + v * 0.28, 0.0, 1.0);
	vec3 col = mix(deep_ink, mist_gray, smoothstep(0.24, 0.64, broad));
	col = mix(col, pale_white, smoothstep(0.64, 0.94, broad));

	float final_alpha = clamp(smoothstep(0.06, 0.62, splash_luma) * edge_mask * diss_mask * mix(0.28, 1.0, view_soft) * opacity_scale, 0.0, 0.64);
	if (final_alpha < 0.008) {
		discard;
	}
	ALBEDO = col;
	ALPHA = final_alpha;
}
