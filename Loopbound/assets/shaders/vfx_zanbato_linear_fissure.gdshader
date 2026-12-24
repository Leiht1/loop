shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 斩马刀专用前向条状熔岩焦裂 / 定向奔雷电沟着色器（vfx_zanbato_linear_fissure.gdshader）
// - 严禁做成圆形盘或露矩形方框：按窄长条状 + 噪点边缘柔化裁切，两端自然收尖羽化
// - UV.x = 0（起斩点）-> 1（前向远端）；UV.y = 0..1（0.5 为裂隙中轴）
// - element_mode:
//   0 = 火：窄长直线熔岩焦裂带（复用 tex_slam_ground_cracks_gray + erosion_tex + blackbody_lut）
//   1 = 雷：窄长定向奔雷电沟（复用 tex_slam_lightning_ground_arcs_gray + char_cracks_tex + jitter_noise + lightning_lut）
// - 保留 DEPTH_TEXTURE 软化、低阈值压黑底噪、无方框边缘遮罩与雷属性防紫护栏
// =============================================================================

uniform int element_mode : hint_range(0, 1) = 0;

uniform sampler2D cracks_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D char_cracks_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D color_lut : source_color, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform float tile_u : hint_range(0.5, 6.0) = 2.4;
uniform float luma_floor : hint_range(0.01, 0.16) = 0.045;
uniform float reveal_progress : hint_range(0.0, 1.0) = 1.0;
uniform float cool_progress : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float flash_pulse : hint_range(0.0, 1.8) = 1.0;
uniform float char_opacity : hint_range(0.0, 0.65) = 0.42;
uniform float core_hdr : hint_range(1.05, 2.35) = 1.86;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;
uniform float depth_softness : hint_range(0.02, 1.00) = 0.22;

float compute_depth_soft(vec2 screen_uv, float frag_view_z, mat4 inv_proj, float soft_dist) {
	float raw_d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 upos = inv_proj * vec4(screen_uv * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(abs(upos.w), 0.00001);
	return clamp(smoothstep(0.0, max(soft_dist, 0.02), scene_z - frag_view_z), 0.0, 1.0);
}

void fragment() {
	float u = clamp(UV.x, 0.0, 1.0);
	float v = clamp(UV.y, 0.0, 1.0);
	float across = abs(v - 0.5) * 2.0; // 0 = 裂隙正中轴，1 = 两侧外缘

	// 数学硬截断：条带最外缘 100% 强制丢弃，杜绝矩形硬边/黑框
	if (across >= 0.96 || u <= 0.01 || u >= 0.99) {
		discard;
	}

	float frag_z = -VERTEX.z;
	float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);

	// 沿长度方向的自然纺锤收尖包络：起斩点迅速展开，远端锋利收尖
	float tip_taper = smoothstep(0.01, 0.14, u) * smoothstep(0.99, 0.72, u);
	float half_width_env = mix(0.28, 0.92, pow(tip_taper, 0.65));

	if (element_mode == 0) {
		// =====================================================================
		// 火属性：前向狭长直线熔岩焦裂带（严格定向条状，非圆形盘）
		// =====================================================================
		vec2 n_uv1 = vec2(u * tile_u * 1.45 + seed_offset * 0.17, v * 2.1 + seed_offset * 0.29);
		vec2 n_uv2 = vec2(u * tile_u * 2.90 - TIME * 0.14 + 0.31, v * 3.8 + TIME * 0.09);
		float n1 = texture(noise_tex, n_uv1).r;
		float n2 = texture(noise_tex, n_uv2).r;
		float ero_n = n1 * 0.60 + n2 * 0.40;

		// 噪点扰动的窄长条形边界羽化，绝对不露矩形方框
		float edge_jitter = (n1 - 0.5) * 0.22;
		float strip_mask = (1.0 - smoothstep(half_width_env * 0.52, half_width_env, across + edge_jitter))
			* smoothstep(0.96, 0.84, across)
			* smoothstep(0.01, 0.08, u) * smoothstep(0.99, 0.88, u);
		if (strip_mask <= 0.004) {
			discard;
		}

		// 前向高速撕裂展开（从起斩点 u=0 劈向远端 u=1）
		float reveal_u = mix(0.04, 1.06, pow(clamp(reveal_progress, 0.0, 1.0), 0.62));
		float reveal_mask = 1.0 - smoothstep(reveal_u - 0.12, reveal_u + 0.03, u + (n2 - 0.5) * 0.08);
		if (reveal_mask <= 0.004) {
			discard;
		}

		// 将径向裂纹图平铺重映射为沿前向延伸的撕裂焦缝，双层错位避免重复感
		vec2 c_uv1 = vec2(fract(u * tile_u + seed_offset * 0.11), clamp(mix(0.18, 0.82, v) + (n1 - 0.5) * 0.08, 0.04, 0.96));
		vec2 c_uv2 = vec2(fract(u * tile_u * 1.55 + 0.37 - seed_offset * 0.07), clamp(mix(0.22, 0.78, 1.0 - v) + (n2 - 0.5) * 0.07, 0.04, 0.96));
		float raw_c = max(texture(cracks_tex, c_uv1).r, texture(cracks_tex, c_uv2).r * 0.78);
		float crack_luma = smoothstep(luma_floor, 0.86, raw_c);

		// 正中轴刀痕主缝强化（沿中线形成清晰的熔岩劈裂主沟）
		float spine_core = exp(-pow(across / max(half_width_env * 0.34, 0.08), 2.0)) * (0.45 + 0.55 * n2);
		float combined_crack = clamp(max(crack_luma, spine_core * 0.76), 0.0, 1.0);

		float axis_heat = 1.0 - smoothstep(0.04, half_width_env * 0.92, across);
		float pulse = 0.92 + 0.10 * sin(TIME * 8.0 + u * 11.0 + n2 * 6.28);
		float cool_factor = mix(1.0, 0.24, smoothstep(0.0, 1.0, cool_progress));
		float magma_heat = clamp(combined_crack * (0.46 + 0.64 * axis_heat) * cool_factor * pulse, 0.0, 1.0);

		// 极克制的裂隙焦黑炭石边缘（随裂隙贴合，绝不铺黑底板）
		float char_rim = smoothstep(luma_floor * 0.6, 0.28, raw_c + spine_core * 0.45) * axis_heat * 0.52;

		// 末段按噪点侵蚀熄灭（外侧与远端先暗，主缝熔核最后熄灭）
		float survival = combined_crack * 0.58 + axis_heat * 0.22 + ero_n * 0.30;
		float diss_t = dissolve_progress * 1.32;
		float erode_mask = smoothstep(diss_t - 0.08, diss_t + 0.10, survival);

		float lut_t = clamp(magma_heat + spine_core * 0.18 * cool_factor, 0.0, 1.0);
		vec4 bb = texture(color_lut, vec2(lut_t, 0.5));
		float hdr_t = smoothstep(0.66, 0.95, lut_t);
		vec3 magma_rgb = bb.rgb * mix(1.0, core_hdr, hdr_t);

		vec3 char_rgb = vec3(0.035, 0.024, 0.020);
		float magma_w = smoothstep(0.06, 0.40, magma_heat);
		vec3 final_rgb = mix(char_rgb, magma_rgb, magma_w);

		float body_a = max(combined_crack * mix(0.64, 0.96, magma_w), char_rim * 0.46);
		float final_alpha = clamp(body_a * strip_mask * reveal_mask * erode_mask * depth_fade, 0.0, 0.95);
		if (final_alpha < 0.008) {
			discard;
		}
		ALBEDO = final_rgb;
		ALPHA = final_alpha;
	} else {
		// =====================================================================
		// 雷属性：前向狭长定向奔雷电沟（高频闪烁脆裂 + 绝对去紫 + 极暗炭裂底纹）
		// =====================================================================
		float step_t = floor(TIME * 32.0);
		vec2 j_uv1 = vec2(u * tile_u * 1.85 - TIME * 4.2 + seed_offset * 0.19 + step_t * 0.11, v * 2.4);
		vec2 j_uv2 = vec2(u * tile_u * 3.40 - TIME * 7.8 + 0.41, v * 4.2 + step_t * 0.17);
		float j1 = smoothstep(0.05, 0.88, texture(noise_tex, j_uv1).r);
		float j2 = smoothstep(0.05, 0.88, texture(noise_tex, j_uv2).r);
		float jitter_n = j1 * 0.56 + j2 * 0.44;

		float edge_jitter = (j1 - 0.5) * 0.20;
		float strip_mask = (1.0 - smoothstep(half_width_env * 0.48, half_width_env, across + edge_jitter))
			* smoothstep(0.96, 0.84, across)
			* smoothstep(0.01, 0.07, u) * smoothstep(0.99, 0.86, u);
		if (strip_mask <= 0.004) {
			discard;
		}

		// 极速前窜击穿（0.08s 内窜至前向末端）
		float reveal_u = mix(0.08, 1.08, pow(clamp(reveal_progress, 0.0, 1.0), 0.42));
		float reveal_mask = 1.0 - smoothstep(reveal_u - 0.08, reveal_u + 0.02, u + (j2 - 0.5) * 0.05);
		if (reveal_mask <= 0.004) {
			discard;
		}

		// 双层错位采样贴地电弧图，沿前向窜出分叉奔雷
		vec2 a_uv1 = vec2(fract(u * tile_u - TIME * 1.65 + seed_offset * 0.13), clamp(mix(0.16, 0.84, v) + (j1 - 0.5) * 0.07, 0.04, 0.96));
		vec2 a_uv2 = vec2(fract(u * tile_u * 1.48 - TIME * 2.85 + 0.47), clamp(mix(0.20, 0.80, 1.0 - v) + (j2 - 0.5) * 0.06, 0.04, 0.96));
		float raw_arc = max(texture(cracks_tex, a_uv1).r, texture(cracks_tex, a_uv2).r * 0.80);
		float arc_luma = smoothstep(luma_floor, 0.66, raw_arc);

		// 锐利锯齿主电沟脊线
		float zig = sin(u * 26.0 + step_t * 3.7) * 0.065 + cos(u * 47.0 - step_t * 2.3) * 0.04;
		float spine_d = abs((v - 0.5) * 2.0 - zig);
		float bolt_spine = exp(-pow(spine_d / 0.11, 2.0)) * (0.55 + 0.45 * j2);
		float combined_arc = clamp(max(arc_luma, bolt_spine * 0.88), 0.0, 1.0);

		// 底层极暗炭焦裂纹（纯冷暗灰、绝无橙色）
		float char_alpha = 0.0;
		if (char_opacity > 0.005) {
			vec2 ch_uv = vec2(fract(u * tile_u * 1.1 + seed_offset * 0.09), clamp(mix(0.20, 0.80, v), 0.04, 0.96));
			float raw_ch = texture(char_cracks_tex, ch_uv).r;
			float ch_luma = smoothstep(0.06, 0.82, raw_ch) * (1.0 - smoothstep(0.12, half_width_env * 0.85, across));
			float ch_erode = smoothstep(dissolve_progress * 1.26 - 0.08, dissolve_progress * 1.26 + 0.10, ch_luma * 0.64 + jitter_n * 0.36);
			char_alpha = clamp(ch_luma * char_opacity * ch_erode, 0.0, char_opacity);
		}

		// 高频闪烁 + 脆裂熄灭
		float pulse = clamp(flash_pulse, 0.08, 1.55);
		float arc_life = clamp(1.0 - smoothstep(0.62, 1.0, cool_progress), 0.0, 1.0);
		float arc_diss_t = smoothstep(0.20, 1.0, cool_progress) * 1.38;
		float arc_erode = smoothstep(arc_diss_t - 0.05, arc_diss_t + 0.07, combined_arc * 0.68 + jitter_n * 0.38);
		float arc_energy = clamp(combined_arc * arc_life * arc_erode * pulse, 0.0, 1.0);

		float lut_t = clamp(arc_energy, 0.0, 1.0);
		vec4 bb = texture(color_lut, vec2(lut_t, 0.5));
		float white_core_t = smoothstep(0.76, 0.96, lut_t);
		vec3 arc_rgb = bb.rgb * mix(1.04, core_hdr, white_core_t);
		// 防紫护栏：压低 R 通道，确保纯自然冷蓝白
		arc_rgb.r = min(arc_rgb.r, mix(arc_rgb.g * 0.68, arc_rgb.b * 0.96, white_core_t));
		arc_rgb.g = min(arc_rgb.g, arc_rgb.b * mix(0.95, 1.00, white_core_t));

		vec3 char_rgb = vec3(0.025, 0.030, 0.040);
		float arc_w = smoothstep(0.04, 0.30, arc_energy);
		vec3 final_rgb = mix(char_rgb, arc_rgb, arc_w);

		float arc_alpha = clamp(bb.a * smoothstep(0.02, 0.28, combined_arc) * arc_life * arc_erode * clamp(pulse, 0.32, 1.0), 0.0, 0.95);
		float final_alpha = clamp(max(arc_alpha, char_alpha) * strip_mask * reveal_mask * depth_fade, 0.0, 0.95);
		if (final_alpha < 0.008) {
			discard;
		}
		ALBEDO = final_rgb;
		ALPHA = final_alpha;
	}
}
