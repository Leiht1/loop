shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 贴地固态冰裂霜花着色器（vfx_slam_ice_frost_cracks.gdshader）
// 1:1 对齐已定稿 vfx_ice_slash_wave.gdshader 色盘与固态磨砂冰层范式：
// - 采样 tex_slam_ice_frost_cracks_gray.png（Repeat 关，Clamp），先用小阈值压掉暗底噪至 0
// - 固定色盘：极地霜白 #F2FFFF -> 浅冰青/淡碧青 #8CEEE8/#B5F7F2 -> 深海青蓝 #1D5B6E/#2B7A8C
// - crack_mode:
//   0 = 斩马刀槽位 2 专属：360° 径向冰封裂纹（数学硬截断：半径 0.42~0.46 外强制 alpha = 0，零方框）
//   1 = 斩马刀槽位 4 专属：正前方狭长直线冰封裂沟（纺锤收尖 + 噪点柔化无方框，UV.x 0->1 前向，UV.y 0..1 横向）
// =============================================================================

uniform int crack_mode : hint_range(0, 1) = 0;

uniform sampler2D frost_cracks_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D crystal_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D ice_lut : source_color, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform float luma_floor : hint_range(0.01, 0.18) = 0.050;
uniform float tile_u : hint_range(0.5, 6.0) = 2.40;
uniform float reveal_progress : hint_range(0.0, 1.0) = 1.0;
uniform float freeze_glint : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float core_hdr : hint_range(1.00, 1.28) = 1.12;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;
uniform float depth_softness : hint_range(0.02, 1.00) = 0.22;

// 径向零方框硬约束（严格保持 radial_hard_outer <= 0.46）
uniform float radial_soft_inner : hint_range(0.28, 0.42) = 0.35;
uniform float radial_hard_outer : hint_range(0.42, 0.46) = 0.455;

float compute_depth_soft(vec2 screen_uv, float frag_view_z, mat4 inv_proj, float soft_dist) {
	float raw_d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 upos = inv_proj * vec4(screen_uv * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(abs(upos.w), 0.00001);
	return clamp(smoothstep(0.0, max(soft_dist, 0.02), scene_z - frag_view_z), 0.0, 1.0);
}

vec3 enforce_glacial_cyan(vec3 rgb, float white_t) {
	vec3 out_rgb = rgb;
	out_rgb.r = min(out_rgb.r, mix(out_rgb.g * 0.72, out_rgb.g * 0.96, white_t));
	out_rgb.b = min(out_rgb.b, mix(out_rgb.g * 1.12, out_rgb.g * 1.02, white_t));
	return out_rgb;
}

void fragment() {
	float frag_z = -VERTEX.z;

	if (crack_mode == 0) {
		// =====================================================================
		// 模式 0：斩马刀槽位 2 专属 360° 径向冰封霜花裂纹（0.42~0.46 外硬压 alpha = 0）
		// =====================================================================
		vec2 centered = UV - vec2(0.5);
		float dist = length(centered);
		if (dist >= 0.46) {
			discard;
		}

		vec2 c_uv1 = UV * 2.6 + vec2(seed_offset * 0.19, seed_offset * 0.31);
		vec2 c_uv2 = UV * 5.2 + vec2(0.27 - seed_offset * 0.11, 0.41 + seed_offset * 0.17);
		float cn1 = smoothstep(0.08, 0.92, texture(crystal_noise_tex, c_uv1).r);
		float cn2 = smoothstep(0.08, 0.92, texture(crystal_noise_tex, c_uv2).r);
		float poly_cell = cn1 * 0.66 + cn2 * 0.34;

		// 带噪点扰动的径向圆形遮罩（半径 0.42~0.46 外强制 alpha = 0，彻底杜绝方框）
		float edge_jitter = (cn1 - 0.5) * 0.036;
		float radial_mask = 1.0 - smoothstep(radial_soft_inner, radial_hard_outer, dist + edge_jitter);
		radial_mask *= smoothstep(0.46, 0.432, dist);
		if (radial_mask <= 0.003) {
			discard;
		}

		// 砸地瞬间冰裂从中心高速向外蔓延冻结
		float reveal_r = mix(0.06, 0.48, pow(clamp(reveal_progress, 0.0, 1.0), 0.50));
		float reveal_mask = 1.0 - smoothstep(reveal_r - 0.08, reveal_r + 0.02, dist + (cn2 - 0.5) * 0.04);
		if (reveal_mask <= 0.003) {
			discard;
		}

		float raw_frost = texture(frost_cracks_tex, UV).r;
		float frost_luma = smoothstep(luma_floor, 0.88, raw_frost);
		float frost_body = smoothstep(0.05, 0.30, frost_luma);
		if (frost_body <= 0.005) {
			discard;
		}

		// 末段按 Voronoi 晶格硬边大块多边形剥落消散（外缘霜花先碎，中心厚冰块后消）
		float center_t = 1.0 - smoothstep(0.04, 0.43, dist);
		float shatter_field = poly_cell * 0.54 + frost_luma * 0.28 + center_t * 0.22;
		float diss_t = dissolve_progress * 1.24;
		float hard_shatter = smoothstep(diss_t - 0.024, diss_t + 0.024, shatter_field);
		float crack_rim = smoothstep(0.06, 0.16, dissolve_progress) * (1.0 - smoothstep(0.0, 0.048, abs(shatter_field - diss_t))) * hard_shatter;
		if (hard_shatter <= 0.005) {
			discard;
		}

		// 磨砂霜白/浅冰青冰封裂纹着色（中心厚冰块偏霜白浅冰青，裂隙边缘沉入深海青蓝阴影）
		float facet_shade = smoothstep(0.20, 0.82, cn1 * 0.72 + (1.0 - cn2) * 0.28);
		float shade_val = clamp(
			mix(0.16, 0.74, frost_luma * 0.72 + facet_shade * 0.28)
			+ center_t * frost_luma * 0.18
			+ freeze_glint * 0.14
			+ crack_rim * 0.26,
			0.0, 1.0
		);
		vec4 lut_c = texture(ice_lut, vec2(shade_val, 0.5));
		vec3 safe_rgb = enforce_glacial_cyan(lut_c.rgb, smoothstep(0.82, 0.98, shade_val));
		float hdr_t = smoothstep(0.84, 0.98, shade_val);
		vec3 final_rgb = safe_rgb * mix(1.0, core_hdr, hdr_t) + vec3(0.16, 0.24, 0.24) * crack_rim;

		float final_alpha = clamp(mix(0.56, 0.94, frost_luma) * frost_body * radial_mask * reveal_mask * hard_shatter, 0.0, 0.94);
		if (final_alpha < 0.008) {
			discard;
		}
		ALBEDO = final_rgb;
		ALPHA = final_alpha;
	} else {
		// =====================================================================
		// 模式 1：斩马刀槽位 4 专属正前方狭长直线冰封裂沟（零方框、两端收尖）
		// UV.x = 0（起斩点）-> 1（前向远端）；UV.y = 0..1（0.5 中轴）
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);
		float across = abs(v - 0.5) * 2.0;
		if (across >= 0.96 || u <= 0.01 || u >= 0.99) {
			discard;
		}

		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float tip_taper = smoothstep(0.01, 0.14, u) * smoothstep(0.99, 0.72, u);
		float half_width_env = mix(0.24, 0.90, pow(tip_taper, 0.65));

		vec2 c_uv1 = vec2(u * tile_u * 1.40 + seed_offset * 0.17, v * 2.0 + seed_offset * 0.29);
		vec2 c_uv2 = vec2(u * tile_u * 2.75 + 0.31, v * 3.6 - seed_offset * 0.13);
		float cn1 = smoothstep(0.08, 0.92, texture(crystal_noise_tex, c_uv1).r);
		float cn2 = smoothstep(0.08, 0.92, texture(crystal_noise_tex, c_uv2).r);
		float poly_cell = cn1 * 0.64 + cn2 * 0.36;

		// 噪点扰动的狭长纺锤边界羽化，绝对不露矩形方框
		float edge_jitter = (cn1 - 0.5) * 0.22;
		float strip_mask = (1.0 - smoothstep(half_width_env * 0.48, half_width_env, across + edge_jitter))
			* smoothstep(0.96, 0.84, across)
			* smoothstep(0.01, 0.08, u) * smoothstep(0.99, 0.88, u);
		if (strip_mask <= 0.004) {
			discard;
		}

		// 前向由近及远高速冰封展开
		float reveal_u = mix(0.04, 1.06, pow(clamp(reveal_progress, 0.0, 1.0), 0.58));
		float reveal_mask = 1.0 - smoothstep(reveal_u - 0.10, reveal_u + 0.02, u + (cn2 - 0.5) * 0.06);
		if (reveal_mask <= 0.004) {
			discard;
		}

		// 裁剪贴地冰裂霜花图（Clamp 映射到中段裂纹区，防边缘重复与方框）
		vec2 f_uv1 = vec2(
			clamp(mix(0.16, 0.84, fract(u * tile_u * 0.85 + seed_offset * 0.09)), 0.06, 0.94),
			clamp(mix(0.20, 0.80, v) + (cn1 - 0.5) * 0.05, 0.06, 0.94)
		);
		vec2 f_uv2 = vec2(
			clamp(mix(0.18, 0.82, fract(u * tile_u * 1.25 + 0.41)), 0.06, 0.94),
			clamp(mix(0.22, 0.78, 1.0 - v) + (cn2 - 0.5) * 0.05, 0.06, 0.94)
		);
		float raw_f = max(texture(frost_cracks_tex, f_uv1).r, texture(frost_cracks_tex, f_uv2).r * 0.78);
		float frost_luma = smoothstep(luma_floor, 0.86, raw_f);

		// 正中轴冰裂主沟强化
		float spine_core = exp(-pow(across / max(half_width_env * 0.30, 0.07), 2.0)) * (0.48 + 0.52 * cn2);
		float combined_frost = clamp(max(frost_luma, spine_core * 0.74), 0.0, 1.0);
		float axis_w = 1.0 - smoothstep(0.04, half_width_env * 0.92, across);

		// 大块多边形剥落脆裂
		float shatter_field = poly_cell * 0.52 + combined_frost * 0.30 + axis_w * 0.20;
		float diss_t = dissolve_progress * 1.26;
		float hard_shatter = smoothstep(diss_t - 0.022, diss_t + 0.022, shatter_field);
		float crack_rim = smoothstep(0.06, 0.16, dissolve_progress) * (1.0 - smoothstep(0.0, 0.048, abs(shatter_field - diss_t))) * hard_shatter;
		if (hard_shatter <= 0.005) {
			discard;
		}

		float shade_val = clamp(
			mix(0.18, 0.76, combined_frost * 0.72 + cn1 * 0.28)
			+ spine_core * 0.20
			+ freeze_glint * 0.14
			+ crack_rim * 0.26,
			0.0, 1.0
		);
		vec4 lut_c = texture(ice_lut, vec2(shade_val, 0.5));
		vec3 safe_rgb = enforce_glacial_cyan(lut_c.rgb, smoothstep(0.82, 0.98, shade_val));
		float hdr_t = smoothstep(0.84, 0.98, shade_val);
		vec3 final_rgb = safe_rgb * mix(1.0, core_hdr, hdr_t) + vec3(0.16, 0.24, 0.24) * crack_rim;

		float final_alpha = clamp(mix(0.58, 0.94, combined_frost) * smoothstep(0.04, 0.26, combined_frost) * strip_mask * reveal_mask * hard_shatter * depth_fade, 0.0, 0.94);
		if (final_alpha < 0.008) {
			discard;
		}
		ALBEDO = final_rgb;
		ALPHA = final_alpha;
	}
}
