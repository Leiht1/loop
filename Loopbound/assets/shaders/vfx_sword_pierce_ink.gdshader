shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// =============================================================================
// 玄墨（水墨）穿刺墨枪着色器（vfx_sword_pierce_ink.gdshader）
// - 形状（ALPHA）与水墨颜色（ALBEDO）完全分贴图采样，零复杂噪点扭曲算色：
//     通道 A（ALPHA）：仅由 ink_spear_tex（矛尖 +U 静态不滚动）决定轮廓与淡出
//     通道 B（ALBEDO）：直接采样双向 Repeat 的无缝水墨流纹图 tex_ink_marble_flow.png
// - 三段纯水墨色平滑映射（#030406 -> #5A626D -> #EEF2F7）
// shader_role:
//   0 = 穿刺主墨枪（静态采样不滚动，矛尖 +U）
//   1 = 水墨墨芒爆闪
//   4 = 垂直破空断续墨丝环
// =============================================================================

uniform int shader_role : hint_range(0, 4) = 0;

uniform sampler2D ink_spear_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D marble_flow_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D erosion_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D brush_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D burst_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform float dark_floor : hint_range(0.01, 0.14) = 0.030;

uniform float brush_tile_u : hint_range(0.8, 3.6) = 1.00;
uniform float brush_tile_v : hint_range(1.2, 5.0) = 3.20;
uniform float flow_speed_a : hint_range(0.0, 0.4) = 0.045;
uniform float flow_speed_b : hint_range(0.0, 0.4) = 0.020;
uniform float brush_wobble : hint_range(0.0, 0.02) = 0.006;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

uniform float thrust_head : hint_range(0.0, 1.25) = 1.0;
uniform float thrust_tail : hint_range(0.0, 1.00) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float white_edge_boost : hint_range(0.0, 0.50) = 0.16;

uniform float burst_intensity : hint_range(0.40, 1.35) = 1.05;
uniform float depth_softness : hint_range(0.02, 1.20) = 0.22;

varying float v_sheet_phase;
varying float v_is_cone;
varying float v_sheet_weight;

void vertex() {
	v_sheet_phase = COLOR.r;
	v_is_cone = COLOR.g;
	v_sheet_weight = COLOR.a;
}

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

	if (shader_role == 4) {
		// =====================================================================
		// 角色 4：垂直破空断续墨丝环
		// =====================================================================
		float ang_u = UV.x;
		float rad_v = clamp(UV.y, 0.0, 1.0);
		float is_outer = step(0.5, v_is_cone);
		float phase = seed_offset + v_sheet_phase * 5.7;

		float erode = texture(erosion_noise_tex, vec2(ang_u * 1.4, rad_v * 1.4) + vec2(phase * 0.13, 0.21)).r;
		float arc_break = smoothstep(mix(0.30, 0.38, is_outer), mix(0.70, 0.78, is_outer), erode);
		if (arc_break < 0.01) {
			discard;
		}

		float center_v = mix(0.48, 0.52, is_outer);
		float half_band = mix(0.11, 0.14, is_outer);
		float band_dist = abs(rad_v - center_v) / half_band;
		float band_core = pow(clamp(1.0 - smoothstep(0.05, 1.0, band_dist), 0.0, 1.0), 1.20);
		float radial_guard = smoothstep(0.0, 0.14, rad_v) * smoothstep(1.0, 0.84, rad_v);

		float d_raw = band_core * radial_guard * arc_break;
		float diss_shift = dissolve_progress * mix(0.60, 1.15, 1.0 - erode * 0.70);
		float d = clamp(d_raw - diss_shift, 0.0, 1.0);
		float shape_a = smoothstep(0.03, 0.40, d);
		if (shape_a < 0.005) {
			discard;
		}

		vec2 flow_uv = vec2(ang_u, rad_v) * vec2(0.85, 1.0) + vec2(-TIME * max(flow_speed_a, 0.045), fract(seed_offset * 0.073) + is_outer * 0.42);
		float m = texture(marble_flow_tex, flow_uv).r;
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float tail_fade = 1.0 - smoothstep(0.80, 1.00, dissolve_progress);
		float out_a = clamp(shape_a * depth_fade * tail_fade * mix(0.58, 0.46, is_outer), 0.0, 0.60);
		if (out_a < 0.008) {
			discard;
		}
		ALBEDO = eval_marble_ink_color(m);
		ALPHA = out_a;
	} else if (shader_role == 1) {
		// =====================================================================
		// 角色 1：水墨墨芒爆闪
		// =====================================================================
		vec2 uv = clamp(UV, vec2(0.0), vec2(1.0));
		float edge_guard = smoothstep(0.0, 0.06, uv.x) * smoothstep(1.0, 0.92, uv.x)
			* smoothstep(0.0, 0.08, uv.y) * smoothstep(1.0, 0.92, uv.y);
		if (edge_guard <= 0.004) {
			discard;
		}
		float erode = texture(erosion_noise_tex, uv * 1.4 + vec2(seed_offset * 0.17, v_sheet_phase)).r;
		float raw_burst = texture(burst_tex, uv).r;
		float d_raw = clamp((raw_burst - floor_cut) / max(1.0 - floor_cut, 0.001), 0.0, 1.0);
		float diss_shift = dissolve_progress * mix(0.60, 1.18, 1.0 - erode * 0.72);
		float d = clamp(d_raw * burst_intensity * edge_guard - diss_shift, 0.0, 1.0);
		float shape_a = smoothstep(0.03, 0.42, d);
		if (shape_a < 0.005) {
			discard;
		}
		vec2 flow_uv = uv * vec2(0.85, 1.0) + vec2(-TIME * max(flow_speed_a, 0.045), fract(seed_offset * 0.073) + v_sheet_phase * 0.35);
		float m = texture(marble_flow_tex, flow_uv).r;
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float tail_fade = 1.0 - smoothstep(0.80, 1.00, dissolve_progress);
		float out_a = clamp(shape_a * 0.95 * depth_fade * tail_fade, 0.0, 0.98);
		if (out_a < 0.008) {
			discard;
		}
		ALBEDO = eval_marble_ink_color(m);
		ALPHA = out_a;
	} else {
		// =====================================================================
		// 角色 0：水墨穿刺主墨枪（静态 ink_spear_tex 绝不滚动，矛尖 +U）
		// 通道 A 控形状羽化 ALPHA，通道 B 直接采样 marble_flow_tex 控 ALBEDO
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);
		float across = abs(v - 0.5) * 2.0;

		float head_lead = thrust_head - u - across * 0.060;
		if (head_lead <= -0.005) {
			discard;
		}
		float head_reveal = smoothstep(0.0, 0.048, head_lead);

		float erode = texture(erosion_noise_tex, vec2(u * 1.25, v * 1.40) + vec2(seed_offset * 0.17, v_sheet_phase)).r;

		// 通道 A：纯形状与羽化（仅控 ALPHA）
		vec2 spear_uv = clamp(vec2(u, v), vec2(0.002), vec2(0.998));
		float raw_spear = texture(ink_spear_tex, spear_uv).r;
		float d_raw = clamp((raw_spear - floor_cut) / max(1.0 - floor_cut, 0.001), 0.0, 1.0);

		float border_guard = smoothstep(0.0, 0.025, u) * smoothstep(1.0, 0.985, u)
			* smoothstep(1.0, 0.93, across);

		float tail_edge = thrust_tail + (1.0 - erode) * 0.14 + across * 0.05;
		float tail_mask = smoothstep(tail_edge - 0.025, tail_edge + 0.070, u);

		float axis_guard = exp(-across * across * 14.0) * smoothstep(0.18, 0.92, u);
		float diss_shift = dissolve_progress * mix(0.58, 1.20, 1.0 - (erode * 0.62 + axis_guard * 0.25));
		float d = clamp(d_raw * border_guard * head_reveal * tail_mask - diss_shift, 0.0, 1.0);

		float shape_alpha = smoothstep(0.03, 0.42, d);
		if (shape_alpha < 0.005) {
			discard;
		}

		// 通道 B：直接低速顺向采样无缝水墨流纹贴图
		float uv_offset = fract(seed_offset * 0.073) + v_sheet_phase * 0.40;
		vec2 flow_uv = vec2(u, v) * vec2(0.85, 1.0) + vec2(-TIME * max(flow_speed_a, 0.045), uv_offset);
		float m = texture(marble_flow_tex, flow_uv).r;

		float view_ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
		float cone_soft = mix(1.0, smoothstep(0.10, 0.46, view_ndv), v_is_cone * 0.55);
		float sheet_w = clamp(v_sheet_weight, 0.86, 1.0);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float tail_fade = 1.0 - smoothstep(0.80, 1.00, dissolve_progress);

		float solid_alpha = clamp(shape_alpha * 0.96 * cone_soft * sheet_w * depth_fade * tail_fade, 0.0, 0.98);
		if (solid_alpha < 0.008) {
			discard;
		}

		ALBEDO = eval_marble_ink_color(m);
		ALPHA = solid_alpha;
	}
}
