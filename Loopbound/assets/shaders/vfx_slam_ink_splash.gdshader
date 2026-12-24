shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// =============================================================================
// 玄墨（水墨）贴地泼墨与墨痕着色器（vfx_slam_ink_splash.gdshader）
// - 保留斩马刀 2 现有形态、节点结构与 scale = 1.0 渗干机制完全不动
// - 形状（ALPHA）与水墨颜色（ALBEDO）完全分贴图采样，零复杂噪点扭曲算色：
//     通道 A（ALPHA）：原有泼墨密度图 ink_splash_tex + 数学径向防方框遮罩 + 渗干侵蚀
//     通道 B（ALBEDO）：直接采样双向 Repeat 的无缝水墨流纹图 tex_ink_marble_flow.png
// - 三段纯水墨色平滑映射（#030406 -> #5A626D -> #EEF2F7）
// splash_mode:
//   0 = 斩马刀 2 专属 360° 泼墨砸地（tex_slam_ink_splash_gray.png）
//   1 = 狭长直线水墨拖痕 / 斩马刀 4 前向水墨墨沟
//   2 = 紧凑点墨泼洒印记（直剑 2 后撤地面断续点墨）
// =============================================================================

uniform int splash_mode : hint_range(0, 2) = 0;

uniform sampler2D ink_splash_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D marble_flow_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D erosion_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D brush_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform float dark_floor : hint_range(0.01, 0.14) = 0.030;
uniform float tile_u : hint_range(0.5, 4.0) = 1.80;
uniform float reveal_progress : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;
uniform float depth_softness : hint_range(0.02, 1.00) = 0.20;

uniform float radial_soft_inner : hint_range(0.30, 0.44) = 0.37;
uniform float radial_hard_outer : hint_range(0.43, 0.48) = 0.47;

float compute_depth_soft(vec2 screen_uv, float frag_view_z, mat4 inv_proj, float soft_dist) {
	float raw_d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 upos = inv_proj * vec4(screen_uv * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(abs(upos.w), 0.00001);
	return clamp(smoothstep(0.0, max(soft_dist, 0.02), scene_z - frag_view_z), 0.0, 1.0);
}

vec3 eval_marble_ink_color(float m) {
	float c = smoothstep(0.10, 0.90, m);
	vec3 c_black = vec3(0.012, 0.016, 0.024); // #030406
	vec3 c_gray  = vec3(0.353, 0.384, 0.427); // #5A626D
	vec3 c_white = vec3(0.933, 0.949, 0.969); // #EEF2F7
	return (c < 0.5)
		? mix(c_black, c_gray, smoothstep(0.0, 0.5, c))
		: mix(c_gray, c_white, smoothstep(0.5, 1.0, c));
}

void fragment() {
	float frag_z = -VERTEX.z;
	float floor_cut = max(dark_floor, 0.030);

	if (splash_mode == 0) {
		// =====================================================================
		// 模式 0（斩马刀 2 专属）：360° 泼墨砸地
		// 通道 A：ink_splash_tex + 数学径向防方框遮罩 + scale=1.0 渗干退场
		// 通道 B：直接映射 tex_ink_marble_flow.png（平铺 1.15 + 极低速缓慢偏移）
		// =====================================================================
		vec2 centered = UV - vec2(0.5);
		float dist = length(centered);
		if (dist >= 0.488) {
			discard;
		}

		float erode = texture(erosion_noise_tex, UV * 2.2 + vec2(seed_offset * 0.19, seed_offset * 0.31)).r;

		float radial_mask = 1.0 - smoothstep(radial_soft_inner, radial_hard_outer, dist + (erode - 0.5) * 0.055);
		radial_mask *= smoothstep(0.488, 0.452, dist);
		if (radial_mask <= 0.003) {
			discard;
		}

		float reveal_r = mix(0.06, 0.56, pow(clamp(reveal_progress, 0.0, 1.0), 0.45));
		float reveal_mask = 1.0 - smoothstep(reveal_r - 0.08, reveal_r + 0.03, dist + (erode - 0.5) * 0.05);
		if (reveal_mask <= 0.003) {
			discard;
		}

		float raw_splash = texture(ink_splash_tex, UV).r;
		float d_raw = clamp((raw_splash - floor_cut) / max(1.0 - floor_cut, 0.001), 0.0, 1.0);

		float diss_u = pow(clamp(dissolve_progress, 0.0, 1.0), 0.92);
		float center_hold = (1.0 - smoothstep(0.08, 0.30, dist)) * 0.16;
		float diss_shift = diss_u * mix(0.60, 1.22, 1.0 - clamp(erode * 0.68 + center_hold, 0.0, 1.0));
		float d = clamp(d_raw * radial_mask * reveal_mask - diss_shift, 0.0, 1.0);

		float shape_alpha = smoothstep(0.03, 0.42, d);
		if (shape_alpha < 0.005) {
			discard;
		}

		vec2 flow_uv = UV * 1.15 + vec2(TIME * 0.014 + fract(seed_offset * 0.13), -TIME * 0.010 + fract(seed_offset * 0.21));
		float m = texture(marble_flow_tex, flow_uv).r;

		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float tail_fade = 1.0 - smoothstep(0.80, 1.00, diss_u);
		float final_alpha = clamp(shape_alpha * 0.96 * tail_fade * depth_fade, 0.0, 0.98);
		if (final_alpha < 0.008) {
			discard;
		}
		ALBEDO = eval_marble_ink_color(m);
		ALPHA = final_alpha;
	} else if (splash_mode == 2) {
		// =====================================================================
		// 模式 2（直剑 2 后撤地面断续点墨）
		// =====================================================================
		vec2 centered = UV - vec2(0.5);
		float dist = length(centered);
		if (dist >= 0.475) {
			discard;
		}
		float erode = texture(erosion_noise_tex, UV * 2.4 + vec2(seed_offset * 0.19, seed_offset * 0.31)).r;
		float radial_mask = 1.0 - smoothstep(0.28, 0.46, dist + (erode - 0.5) * 0.06);
		radial_mask *= smoothstep(0.475, 0.435, dist);
		if (radial_mask <= 0.003) {
			discard;
		}
		float reveal_r = mix(0.05, 0.52, pow(clamp(reveal_progress, 0.0, 1.0), 0.48));
		float reveal_mask = 1.0 - smoothstep(reveal_r - 0.07, reveal_r + 0.03, dist + (erode - 0.5) * 0.04);
		if (reveal_mask <= 0.003) {
			discard;
		}
		float raw_splash = texture(ink_splash_tex, UV).r;
		float d_raw = clamp((raw_splash - floor_cut) / max(1.0 - floor_cut, 0.001), 0.0, 1.0);
		float diss_u = clamp(dissolve_progress, 0.0, 1.0);
		float diss_shift = diss_u * mix(0.60, 1.20, 1.0 - erode * 0.72);
		float d = clamp(d_raw * radial_mask * reveal_mask - diss_shift, 0.0, 1.0);
		float shape_alpha = smoothstep(0.03, 0.42, d);
		if (shape_alpha < 0.005) {
			discard;
		}
		vec2 flow_uv = UV * 1.10 + vec2(TIME * 0.012 + fract(seed_offset * 0.13), fract(seed_offset * 0.21));
		float m = texture(marble_flow_tex, flow_uv).r;
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float tail_fade = 1.0 - smoothstep(0.80, 1.00, diss_u);
		float final_alpha = clamp(shape_alpha * 0.95 * tail_fade * depth_fade, 0.0, 0.98);
		if (final_alpha < 0.008) {
			discard;
		}
		ALBEDO = eval_marble_ink_color(m);
		ALPHA = final_alpha;
	} else {
		// =====================================================================
		// 模式 1：正前方狭长直线水墨拖痕 / 斩马刀 4 前向水墨墨沟
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);
		float across = abs(v - 0.5) * 2.0;
		if (across >= 0.96 || u <= 0.01 || u >= 0.99) {
			discard;
		}
		float tip_taper = smoothstep(0.01, 0.16, u) * smoothstep(0.99, 0.70, u);
		float half_width_env = mix(0.24, 0.88, pow(tip_taper, 0.65));

		float erode = texture(erosion_noise_tex, vec2(u * tile_u * 0.85, v * 1.6) + vec2(seed_offset * 0.17, 0.23)).r;
		float edge_jitter = (erode - 0.5) * 0.24;
		float strip_mask = (1.0 - smoothstep(half_width_env * 0.38, half_width_env, across + edge_jitter))
			* smoothstep(0.96, 0.82, across)
			* smoothstep(0.01, 0.08, u) * smoothstep(0.99, 0.86, u);
		if (strip_mask <= 0.004) {
			discard;
		}
		float reveal_u = mix(0.04, 1.06, pow(clamp(reveal_progress, 0.0, 1.0), 0.52));
		float reveal_mask = 1.0 - smoothstep(reveal_u - 0.10, reveal_u + 0.03, u + (erode - 0.5) * 0.06);
		if (reveal_mask <= 0.004) {
			discard;
		}

		vec2 s_uv1 = vec2(
			clamp(mix(0.18, 0.82, fract(u * tile_u * 0.68 + seed_offset * 0.09)), 0.08, 0.92),
			clamp(mix(0.20, 0.80, v), 0.08, 0.92)
		);
		vec2 s_uv2 = vec2(
			clamp(mix(0.20, 0.80, fract(u * tile_u * 1.05 + 0.41)), 0.08, 0.92),
			clamp(mix(0.22, 0.78, 1.0 - v), 0.08, 0.92)
		);
		float raw_s = max(texture(ink_splash_tex, s_uv1).r, texture(ink_splash_tex, s_uv2).r * 0.76);
		float d_raw = clamp((raw_s - floor_cut) / max(1.0 - floor_cut, 0.001), 0.0, 1.0);
		float spine_core = exp(-pow(across / max(half_width_env * 0.42, 0.08), 2.0)) * (0.62 + 0.38 * erode);
		float d_base = max(d_raw, spine_core * 0.82);

		float diss_u = clamp(dissolve_progress, 0.0, 1.0);
		float diss_shift = diss_u * mix(0.60, 1.20, 1.0 - erode * 0.72);
		float d = clamp(d_base * strip_mask * reveal_mask - diss_shift, 0.0, 1.0);
		float shape_alpha = smoothstep(0.03, 0.42, d);
		if (shape_alpha < 0.005) {
			discard;
		}

		vec2 flow_uv = vec2(u, v) * vec2(0.85, 1.0) + vec2(-TIME * 0.020 + fract(seed_offset * 0.13), fract(seed_offset * 0.21));
		float m = texture(marble_flow_tex, flow_uv).r;
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float tail_fade = 1.0 - smoothstep(0.80, 1.00, diss_u);
		float final_alpha = clamp(shape_alpha * 0.96 * tail_fade * depth_fade, 0.0, 0.98);
		if (final_alpha < 0.008) {
			discard;
		}
		ALBEDO = eval_marble_ink_color(m);
		ALPHA = final_alpha;
	}
}
