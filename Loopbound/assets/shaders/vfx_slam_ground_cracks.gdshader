shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 通用砸地熔岩裂地着色器（vfx_slam_ground_cracks.gdshader）
// - 采样径向裂纹灰度图（Repeat 关，Clamp），先以小阈值压掉 JPG/WebP 暗底噪至 0
// - 数学锁死零方框硬约束：带噪点扰动的径向圆形遮罩，半径 0.42~0.46 外强制 alpha = 0
// - 熔岩黑体映射：中心最亮白金橙微 HDR -> 中段烈焰橙红 -> 外端暗红熄灭，缓慢冷却暗淡
// - 末段结合侵蚀噪点自然熄灭，不做生硬整体淡出
// =============================================================================

uniform sampler2D cracks_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D erosion_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D blackbody_lut : source_color, repeat_disable, filter_linear;

uniform float luma_floor : hint_range(0.01, 0.16) = 0.045;
uniform float reveal_progress : hint_range(0.0, 1.0) = 1.0;
uniform float cool_progress : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float core_hdr : hint_range(1.05, 2.40) = 1.88;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

// 零方框硬约束参数（严格保持 outer_clip <= 0.46）
uniform float radial_soft_inner : hint_range(0.28, 0.42) = 0.36;
uniform float radial_hard_outer : hint_range(0.42, 0.46) = 0.455;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered);

	// 数学硬截断：半径 0.46 外 100% 强制丢弃，杜绝任何正方形边界或灰底框
	if (dist >= 0.46) {
		discard;
	}

	// 采样双尺度噪点用于径向有机羽化、熔岩微动与末段侵蚀熄灭
	vec2 e_uv1 = UV * 3.1 + vec2(seed_offset * 0.19, seed_offset * 0.31);
	vec2 e_uv2 = UV * 6.4 + vec2(-TIME * 0.08 + 0.27, TIME * 0.06 + seed_offset * 0.13);
	float ero1 = texture(erosion_tex, e_uv1).r;
	float ero2 = texture(erosion_tex, e_uv2).r;
	float erosion_n = ero1 * 0.62 + ero2 * 0.38;

	// 带噪点扰动的径向圆形遮罩（0.42~0.46 外硬压至 alpha = 0）
	float edge_jitter = (ero1 - 0.5) * 0.032;
	float radial_mask = 1.0 - smoothstep(radial_soft_inner, radial_hard_outer, dist + edge_jitter);
	radial_mask *= smoothstep(0.46, 0.435, dist);
	if (radial_mask <= 0.002) {
		discard;
	}

	// 砸击瞬间裂纹从中心极速向外撕开
	float reveal_r = mix(0.08, 0.48, pow(clamp(reveal_progress, 0.0, 1.0), 0.52));
	float reveal_mask = 1.0 - smoothstep(reveal_r - 0.09, reveal_r + 0.02, dist + (ero2 - 0.5) * 0.04);
	if (reveal_mask <= 0.002) {
		discard;
	}

	// 采样径向裂地裂纹图，先用小阈值压掉暗底噪至 0
	float raw_crack = texture(cracks_tex, UV).r;
	float crack_luma = smoothstep(luma_floor, 0.90, raw_crack);

	// 中心距离衰减：中心最亮白金橙 -> 外端暗红熄灭
	float center_t = 1.0 - smoothstep(0.02, 0.43, dist);
	// 随 cool_progress 由外向内缓慢冷却，熔岩裂隙微弱呼吸跳动
	float pulse = 0.94 + 0.08 * sin(TIME * 7.5 + ero2 * 6.28);
	float cool_factor = mix(1.0, 0.26, smoothstep(0.0, 1.0, cool_progress));
	float outer_cool = mix(0.32, 1.0, center_t);

	// 裂隙内部高热能量 + 裂隙边极克制焦黑炭痕（严格贴合裂纹，不铺满底板）
	float magma_heat = clamp(crack_luma * (0.48 + 0.62 * center_t) * cool_factor * pulse, 0.0, 1.0);
	float char_rim = smoothstep(luma_floor * 0.55, 0.28, raw_crack) * (1.0 - smoothstep(0.08, 0.40, dist)) * 0.52;

	// 末段用 smoothstep 噪点侵蚀熄灭（外端冷裂纹率先消失，中心高温裂核最后熄灭）
	float survival = crack_luma * 0.62 + center_t * 0.24 + erosion_n * 0.28;
	float diss_thresh = dissolve_progress * 1.32;
	float erode_mask = smoothstep(diss_thresh - 0.08, diss_thresh + 0.10, survival);

	// 冷却后裂纹由白金橙 -> 熔岩橙红 -> 深暗红炭缝
	float lut_t = clamp(magma_heat * outer_cool + center_t * crack_luma * 0.22 * cool_factor, 0.0, 1.0);
	vec4 bb = texture(blackbody_lut, vec2(lut_t, 0.5));
	float hdr_t = smoothstep(0.66, 0.95, lut_t);
	vec3 magma_rgb = bb.rgb * mix(1.0, core_hdr, hdr_t);

	// 极克制的裂隙焦黑炭石底色，随裂纹冷却显现，外缘自然归零无黑框
	vec3 char_rgb = vec3(0.032, 0.022, 0.018);
	float magma_weight = smoothstep(0.06, 0.42, magma_heat);
	vec3 final_rgb = mix(char_rgb, magma_rgb, magma_weight);

	float body_alpha = max(crack_luma * mix(0.68, 0.98, magma_weight), char_rim * 0.48);
	float final_alpha = clamp(body_alpha * radial_mask * reveal_mask * erode_mask, 0.0, 0.96);
	if (final_alpha < 0.008) {
		discard;
	}

	ALBEDO = final_rgb;
	ALPHA = final_alpha;
}
