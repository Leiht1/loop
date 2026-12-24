shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// =============================================================================
// 玄墨（水墨）挥砍母版着色器（vfx_ink_slash_wave.gdshader）
// - 形状（ALPHA）与水墨颜色（ALBEDO）完全分贴图采样，零复杂噪点扭曲算色：
//     通道 A（ALPHA）：仅由原有密度图 ink_arc_tex 决定轮廓、首尾尖锋收窄与退场淡出
//     通道 B（ALBEDO）：直接采样双向 Repeat 的无缝水墨流纹图 tex_ink_marble_flow.png
// - 三段纯水墨色平滑映射（#030406 -> #5A626D -> #EEF2F7）
// - 双层弧带均采样 tex_ink_marble_flow.png，仅错开 uv_offset 实现空间黑白交错穿梭
// shader_role:
//   0 = 玄墨水墨挥砍主弧
//   1 = 贴地低矮淡灰墨烟
//   2 = 3D 飞溅拉长漆黑墨滴
//   3 = 水墨墨芒爆闪
//   4 = 暗黑多面体小碎岩
//   5 = 斩马刀 2 3D 水墨泼浪（保留现有形态，直接流纹贴图上色）
// =============================================================================

uniform int shader_role : hint_range(0, 5) = 0;
uniform int arc_layer_mode : hint_range(0, 2) = 0;

uniform sampler2D ink_arc_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D marble_flow_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D erosion_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D brush_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D mist_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D burst_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform float flow_tile_u : hint_range(1.0, 1.5) = 1.25;
uniform float brush_tile_u : hint_range(0.8, 3.0) = 1.00;
uniform float brush_tile_v : hint_range(1.5, 5.5) = 3.20;
uniform float flow_speed_a : hint_range(0.0, 0.35) = 0.032;
uniform float flow_speed_b : hint_range(0.0, 0.35) = 0.020;
uniform float brush_wobble : hint_range(0.0, 0.02) = 0.006;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;
uniform float dark_floor : hint_range(0.01, 0.14) = 0.030;

uniform float sweep_head : hint_range(0.0, 1.25) = 1.0;
uniform float sweep_tail : hint_range(0.0, 0.95) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float white_edge_boost : hint_range(0.0, 0.50) = 0.16;
uniform float depth_softness : hint_range(0.02, 1.20) = 0.22;

uniform vec3 mist_deep_color : source_color = vec3(0.020, 0.024, 0.031);
uniform vec3 mist_bright_color : source_color = vec3(0.820, 0.850, 0.895);
uniform float mist_opacity : hint_range(0.04, 0.55) = 0.32;

uniform float burst_intensity : hint_range(0.4, 1.3) = 1.0;
uniform float wave_fade_alpha : hint_range(0.0, 1.0) = 1.0;

varying float v_sheet_phase;
varying float v_sheet_weight;
varying float v_is_canted;
varying float v_height_t;

void vertex() {
	v_height_t = clamp(UV.y, 0.0, 1.0);
	if (shader_role == 1) {
		mat4 mat_world = mat4(
			normalize(INV_VIEW_MATRIX[0]),
			normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]),
			MODEL_MATRIX[3]
		);
		mat_world = mat_world * mat4(
			vec4(cos(INSTANCE_CUSTOM.x), -sin(INSTANCE_CUSTOM.x), 0.0, 0.0),
			vec4(sin(INSTANCE_CUSTOM.x), cos(INSTANCE_CUSTOM.x), 0.0, 0.0),
			vec4(0.0, 0.0, 1.0, 0.0),
			vec4(0.0, 0.0, 0.0, 1.0)
		);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat_world * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0)
		);
		v_sheet_phase = INSTANCE_CUSTOM.y;
		v_sheet_weight = 1.0;
		v_is_canted = 0.0;
	} else {
		v_sheet_phase = COLOR.r;
		v_is_canted = COLOR.g;
		v_sheet_weight = COLOR.a;
	}
}

float compute_depth_soft(vec2 screen_uv, float frag_view_z, mat4 inv_proj, float soft_dist) {
	float raw_d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 upos = inv_proj * vec4(screen_uv * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(abs(upos.w), 0.00001);
	return clamp(smoothstep(0.0, max(soft_dist, 0.02), scene_z - frag_view_z), 0.0, 1.0);
}

// 干净对比度映射（#030406 实心漆黑 -> #5A626D 润湿烟灰 -> #EEF2F7 柔和宣白水流）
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

	if (shader_role == 1) {
		// =====================================================================
		// 角色 1：贴地低矮淡灰墨烟（blend_mix + 径向羽化防方框）
		// =====================================================================
		vec2 centered = UV - vec2(0.5);
		float rad = length(centered);
		float border_guard = smoothstep(0.48, 0.16, rad);
		if (border_guard <= 0.003) {
			discard;
		}
		float raw_mist = texture(mist_tex, UV).r;
		float d_mist = clamp((raw_mist - floor_cut) / max(1.0 - floor_cut, 0.001), 0.0, 1.0);
		float life_a = clamp(COLOR.a, 0.0, 1.0);
		float erode = texture(erosion_noise_tex, UV * 1.4 + vec2(seed_offset * 0.17, v_sheet_phase)).r;
		float d_faded = clamp(d_mist - (1.0 - life_a) * mix(0.55, 0.95, 1.0 - erode * 0.65), 0.0, 1.0);
		float soft_alpha = smoothstep(0.03, 0.45, d_faded);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, max(depth_softness * 1.45, 0.32));
		float alpha = clamp(soft_alpha * border_guard * life_a * mist_opacity * depth_fade, 0.0, 0.38);
		if (alpha < 0.004) {
			discard;
		}
		float m = texture(marble_flow_tex, UV * 0.9 + vec2(seed_offset * 0.13, v_sheet_phase)).r;
		ALBEDO = mix(mist_deep_color, mist_bright_color, smoothstep(0.15, 0.85, m));
		ALPHA = alpha;
	} else if (shader_role == 2) {
		// =====================================================================
		// 角色 2：3D 飞溅拉长漆黑墨滴（纯黑水滴 + 极细亮白菲涅尔勾边）
		// =====================================================================
		float life_a = clamp(COLOR.a, 0.0, 1.0);
		if (life_a < 0.015) {
			discard;
		}
		vec3 n = normalize(NORMAL);
		vec3 v_dir = normalize(VIEW);
		float ndv = abs(dot(n, v_dir));
		float rim_line = pow(clamp(1.0 - ndv, 0.0, 1.0), 3.6);
		vec3 key_dir = normalize(vec3(0.35, 0.90, 0.30));
		float spec = pow(max(dot(reflect(-key_dir, n), v_dir), 0.0), 48.0);
		vec3 ink_body = vec3(0.012, 0.016, 0.024);
		vec3 ink_rim  = vec3(0.933, 0.949, 0.969);
		float rim_mask = smoothstep(0.30, 0.88, rim_line * 0.92 + spec * 0.50);
		ALBEDO = mix(ink_body, ink_rim, rim_mask * 0.85);
		float tail_fade = smoothstep(0.0, 0.22, life_a);
		ALPHA = clamp(mix(0.96, 0.98, 1.0 - rim_mask * 0.10) * tail_fade, 0.0, 0.98);
	} else if (shader_role == 3) {
		// =====================================================================
		// 角色 3：水墨墨芒爆闪（形状由 burst_tex 决定，颜色直接采样 marble_flow_tex）
		// =====================================================================
		vec2 uv = clamp(UV, vec2(0.0), vec2(1.0));
		float edge_guard = smoothstep(0.0, 0.06, uv.x) * smoothstep(1.0, 0.94, uv.x)
			* smoothstep(0.0, 0.06, uv.y) * smoothstep(1.0, 0.94, uv.y);
		if (edge_guard <= 0.004) {
			discard;
		}
		float erode = texture(erosion_noise_tex, uv * 1.4 + vec2(seed_offset * 0.19, v_sheet_phase)).r;
		float raw_burst = texture(burst_tex, uv).r;
		float d_raw = clamp((raw_burst - floor_cut) / max(1.0 - floor_cut, 0.001), 0.0, 1.0);
		float diss_shift = dissolve_progress * mix(0.60, 1.18, 1.0 - erode * 0.70);
		float d = clamp(d_raw * burst_intensity * edge_guard - diss_shift, 0.0, 1.0);

		float shape_a = smoothstep(0.03, 0.42, d);
		if (shape_a < 0.005) {
			discard;
		}
		float m = texture(marble_flow_tex, uv * vec2(0.90, 0.90) + vec2(-TIME * flow_speed_a, seed_offset * 0.17)).r;
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float tail_fade = 1.0 - smoothstep(0.80, 1.00, dissolve_progress);
		float out_a = clamp(shape_a * 0.95 * depth_fade * tail_fade, 0.0, 0.98);
		if (out_a < 0.008) {
			discard;
		}
		ALBEDO = eval_marble_ink_color(m);
		ALPHA = out_a;
	} else if (shader_role == 4) {
		// =====================================================================
		// 角色 4：暗黑多面体小碎岩
		// =====================================================================
		float life_a = clamp(COLOR.a, 0.0, 1.0);
		if (life_a < 0.015) {
			discard;
		}
		vec3 n = normalize(NORMAL);
		vec3 v_dir = normalize(VIEW);
		float ndv = abs(dot(n, v_dir));
		float rim = pow(clamp(1.0 - ndv, 0.0, 1.0), 3.8);
		float top_face = clamp(dot(n, normalize(vec3(0.25, 0.92, 0.25))) * 0.5 + 0.5, 0.0, 1.0);
		vec3 rock_dark = vec3(0.012, 0.016, 0.022);
		vec3 rock_mid  = vec3(0.050, 0.058, 0.070);
		vec3 rgb = mix(rock_dark, rock_mid, top_face * 0.55);
		rgb = mix(rgb, vec3(0.70, 0.74, 0.80), smoothstep(0.35, 0.92, rim) * 0.42);
		ALBEDO = rgb;
		ALPHA = clamp(0.98 * smoothstep(0.0, 0.22, life_a), 0.0, 0.98);
	} else if (shader_role == 5) {
		// =====================================================================
		// 角色 5：斩马刀 2 3D 水墨泼浪（保留现有形态，分贴图采样：密度图控 ALPHA，流纹图控 ALBEDO）
		// =====================================================================
		float phase = seed_offset * 0.19 + v_sheet_phase * 2.7;
		float tile_u_safe = clamp(flow_tile_u, 1.00, 1.50);
		float erode = texture(erosion_noise_tex, vec2(UV.x * 1.2, v_height_t * 1.4) + vec2(phase * 0.21, 0.17)).r;

		// 通道 A：形状与羽化（仅控 ALPHA）
		float sample_v = clamp(mix(0.48, 0.06, v_height_t), 0.004, 0.996);
		vec2 arc_uv = vec2(UV.x * tile_u_safe + TIME * flow_speed_a + phase * 0.15, sample_v);
		float raw_ink = texture(ink_arc_tex, arc_uv).r;
		float d_raw = clamp((raw_ink - floor_cut) / max(1.0 - floor_cut, 0.001), 0.0, 1.0);

		float lobe_side = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
		float base_blend = smoothstep(0.0, 0.10, v_height_t);
		float crest_taper = smoothstep(1.0, 0.70, v_height_t);
		float env = lobe_side * base_blend * mix(0.40, 1.0, crest_taper);

		float diss_shift = dissolve_progress * mix(0.62, 1.18, 1.0 - erode * 0.72);
		float d = clamp(d_raw * env - diss_shift, 0.0, 1.0);
		float shape_a = smoothstep(0.03, 0.42, d);
		if (shape_a < 0.005) {
			discard;
		}

		// 通道 B：直接采样无缝水墨流纹贴图上色
		vec2 flow_uv = vec2(UV.x, v_height_t) * vec2(0.85, 1.0) + vec2(-TIME * flow_speed_a + phase * 0.13, v_sheet_phase * 0.45);
		float m = texture(marble_flow_tex, flow_uv).r;

		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, 0.16);
		float tail_fade = (1.0 - smoothstep(0.80, 1.00, dissolve_progress)) * wave_fade_alpha;
		float out_a = clamp(shape_a * 0.95 * depth_fade * tail_fade, 0.0, 0.98);
		if (out_a < 0.008) {
			discard;
		}
		ALBEDO = eval_marble_ink_color(m);
		ALPHA = out_a;
	} else {
		// =====================================================================
		// 角色 0：玄墨水墨挥砍主弧
		// 通道 A：ink_arc_tex 决定形状、首尾尖锋收窄与退场淡出（仅控 ALPHA）
		// 通道 B：直接采样 marble_flow_tex 决定黑/烟灰/白水墨交融（仅控 ALBEDO）
		// 双层弧带错开 uv_offset（0.42），绝不设纯白垫底
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);

		float head_lead = sweep_head - u;
		float slanted_lead = head_lead - pow(v, 0.90) * 0.048;
		if (slanted_lead <= -0.005) {
			discard;
		}
		float head_reveal = smoothstep(0.0, 0.040, slanted_lead);

		float phase = seed_offset + v_sheet_phase * 4.3;
		float tile_u_safe = clamp(flow_tile_u, 1.00, 1.50);
		float erode = texture(erosion_noise_tex, vec2(u * 1.25, v * 1.40) + vec2(phase * 0.17, 0.23)).r;

		// 通道 A：弧带 U 首尾平滑尖锋收窄 + 原有密度图采样 ALPHA
		float u_taper = smoothstep(0.0, 0.14, u) * smoothstep(1.0, 0.84, u);
		float v_centered = (v - 0.5) / mix(0.42, 1.00, pow(u_taper, 0.55));
		float v_taper_mask = 1.0 - smoothstep(0.44, 0.52, abs(v_centered));
		if (v_taper_mask <= 0.004) {
			discard;
		}

		float base_tex_v = mix(0.08, 0.92, clamp(v_centered + 0.5, 0.0, 1.0));
		vec2 arc_uv = vec2(
			u * tile_u_safe + TIME * min(flow_speed_a, 0.045) + phase * 0.11,
			clamp(base_tex_v, 0.002, 0.998)
		);
		float raw_arc = texture(ink_arc_tex, arc_uv).r;
		float d_raw = clamp((raw_arc - floor_cut) / max(1.0 - floor_cut, 0.001), 0.0, 1.0);

		float tail_edge = sweep_tail + (1.0 - erode) * 0.14 + v * 0.04;
		float tail_mask = smoothstep(tail_edge - 0.025, tail_edge + 0.068, u)
			* smoothstep(0.0, 0.050 + (1.0 - erode) * 0.04, u);
		float end_tip_guard = smoothstep(1.0, 0.89 - v * 0.025, u + (0.5 - erode) * 0.020);
		float envelope = head_reveal * tail_mask * end_tip_guard * v_taper_mask;

		float diss_shift = dissolve_progress * mix(0.60, 1.20, 1.0 - erode * 0.72);
		float d = clamp(d_raw * envelope - diss_shift, 0.0, 1.0);

		float shape_alpha = smoothstep(0.03, 0.42, d);
		if (shape_alpha < 0.005) {
			discard;
		}

		// 通道 B：直接低速滚动采样无缝水墨流纹贴图（双层错开 uv_offset）
		float uv_offset = (arc_layer_mode == 2) ? 0.42 : ((arc_layer_mode == 1) ? 0.0 : 0.18);
		uv_offset += fract(seed_offset * 0.073) + v_sheet_phase * 0.25;
		vec2 flow_uv = vec2(u, v) * vec2(0.85, 1.0) + vec2(-TIME * max(flow_speed_a, 0.045), uv_offset);
		float m = texture(marble_flow_tex, flow_uv).r;

		float grazing = mix(1.0, smoothstep(0.04, 0.28, abs(dot(NORMAL, VIEW))), v_is_canted * 0.35);
		float sheet_w = clamp(v_sheet_weight, 0.86, 1.0);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float tail_fade = 1.0 - smoothstep(0.80, 1.00, dissolve_progress);

		float solid_alpha = clamp(shape_alpha * 0.96 * grazing * sheet_w * depth_fade * tail_fade, 0.0, 0.98);
		if (solid_alpha < 0.008) {
			discard;
		}

		ALBEDO = eval_marble_ink_color(m);
		ALPHA = solid_alpha;
	}
}
