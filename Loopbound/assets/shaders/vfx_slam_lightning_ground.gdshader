shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 通用砸地非对称贴地雷网着色器（vfx_slam_lightning_ground.gdshader）
// - 数学径向零方框硬约束：半径 0.42~0.46 外强制 alpha = 0，彻底杜绝正方形黑边/硬切边
// - 放大并提亮非对称贴地电弧（tex_slam_lightning_ground_arcs_gray.png，Repeat 关 Clamp）
// - 0.05s 全范围瞬时击穿炸亮 + 1~2 次高压频闪 + 0.25s 内脆裂熄灭
// - 第 1 层叠加极暗炭焦裂纹底纹（去橙色），第 2 层设 char_opacity = 0 叠出立体双层雷网
// =============================================================================

uniform sampler2D cracks_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D char_cracks_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D erosion_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D blackbody_lut : source_color, repeat_disable, filter_linear;

uniform float luma_floor : hint_range(0.01, 0.16) = 0.036;
uniform float reveal_progress : hint_range(0.0, 1.0) = 1.0;
uniform float cool_progress : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float flash_pulse : hint_range(0.0, 1.6) = 1.0;
uniform float char_opacity : hint_range(0.0, 0.65) = 0.44;
uniform float core_hdr : hint_range(1.05, 2.30) = 1.82;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

// 零方框硬约束参数（严格保持 outer_clip <= 0.46）
uniform float radial_soft_inner : hint_range(0.32, 0.43) = 0.39;
uniform float radial_hard_outer : hint_range(0.42, 0.46) = 0.458;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered);

	// 数学硬截断：半径 0.46 外 100% 强制丢弃，杜绝任何正方形边界或灰底框
	if (dist >= 0.46) {
		discard;
	}

	float step_t = floor(TIME * 28.0);
	vec2 e_uv1 = UV * 3.4 + vec2(seed_offset * 0.19 + step_t * 0.13, seed_offset * 0.31);
	vec2 e_uv2 = UV * 7.2 + vec2(-TIME * 0.48 + 0.27, TIME * 0.42 + step_t * 0.17);
	float ero1 = texture(erosion_tex, e_uv1).r;
	float ero2 = texture(erosion_tex, e_uv2).r;
	float jitter_n = ero1 * 0.58 + ero2 * 0.42;

	// 带噪点扰动的径向圆形遮罩（0.42~0.46 外硬压至 alpha = 0）
	float edge_jitter = (ero1 - 0.5) * 0.026;
	float radial_mask = 1.0 - smoothstep(radial_soft_inner, radial_hard_outer, dist + edge_jitter);
	radial_mask *= smoothstep(0.46, 0.44, dist);
	if (radial_mask <= 0.002) {
		discard;
	}

	// 0.05s 瞬间全范围击穿：电弧极速窜达 1:1 AOE 边界
	float reveal_r = mix(0.10, 0.48, pow(clamp(reveal_progress, 0.0, 1.0), 0.40));
	float reveal_mask = 1.0 - smoothstep(reveal_r - 0.07, reveal_r + 0.02, dist + (ero2 - 0.5) * 0.028);
	if (reveal_mask <= 0.002) {
		discard;
	}

	// 1) 放大并提亮非对称贴地电弧（适度向中心微缩采样 UV 使外端电弧尖端直抵 0.44 边界）
	vec2 scaled_arc_uv = vec2(0.5) + centered * 0.90 + (vec2(ero1, ero2) - vec2(0.5)) * 0.014;
	vec2 arc_uv = clamp(scaled_arc_uv, vec2(0.004), vec2(0.996));
	float raw_arc = texture(cracks_tex, arc_uv).r;
	// 提亮并锐化细枝，让最外端锯齿电弧尖端清晰撑满 1:1 AOE 范围
	float arc_luma = smoothstep(luma_floor, 0.68, raw_arc);

	// 2) 底层极暗炭焦裂纹（仅第 1 层 char_opacity > 0 时绘制，纯炭黑灰、绝对去橙色）
	float char_alpha = 0.0;
	if (char_opacity > 0.005) {
		float raw_char = texture(char_cracks_tex, UV).r;
		float char_luma = smoothstep(0.06, 0.84, raw_char) * (1.0 - smoothstep(0.20, 0.44, dist));
		float char_survival = char_luma * 0.64 + jitter_n * 0.36;
		float char_erode = smoothstep(dissolve_progress * 1.28 - 0.08, dissolve_progress * 1.28 + 0.10, char_survival);
		char_alpha = clamp(char_luma * char_opacity * char_erode, 0.0, char_opacity);
	}

	// 电弧随 cool_progress（0..1 对应 0..0.28s）高压频闪脆裂熄灭
	float pulse = clamp(flash_pulse, 0.08, 1.45);
	float arc_life = clamp(1.0 - smoothstep(0.58, 1.0, cool_progress), 0.0, 1.0);
	float arc_survival = arc_luma * 0.72 + jitter_n * 0.34;
	float arc_diss_t = smoothstep(0.26, 1.0, cool_progress) * 1.36;
	float arc_erode = smoothstep(arc_diss_t - 0.06, arc_diss_t + 0.08, arc_survival);
	float arc_energy = clamp(arc_luma * arc_life * arc_erode * pulse, 0.0, 1.0);

	// 自然蓝白映射：外端尖端保持电亮冰蓝/白炽尖，中心略压防糊白团，严格压低 R 通道去紫
	float center_damp = mix(0.84, 1.04, smoothstep(0.03, 0.16, dist));
	float lut_t = clamp(arc_energy * center_damp, 0.0, 1.0);
	vec4 bb = texture(blackbody_lut, vec2(lut_t, 0.5));
	float white_core_t = smoothstep(0.72, 0.95, lut_t);
	vec3 arc_rgb = bb.rgb * mix(1.06, core_hdr, white_core_t);
	arc_rgb.r = min(arc_rgb.r, mix(arc_rgb.g * 0.85, arc_rgb.b * 0.97, white_core_t));
	arc_rgb.g = min(arc_rgb.g, arc_rgb.b * mix(0.95, 1.00, white_core_t));

	vec3 char_rgb = vec3(0.025, 0.030, 0.038);
	float arc_weight = smoothstep(0.04, 0.32, arc_energy);
	vec3 final_rgb = mix(char_rgb, arc_rgb, arc_weight);

	float arc_alpha = clamp(bb.a * smoothstep(0.02, 0.30, arc_luma) * arc_life * arc_erode * clamp(pulse, 0.30, 1.0), 0.0, 0.96);
	float final_alpha = clamp(max(arc_alpha, char_alpha) * radial_mask * reveal_mask, 0.0, 0.96);
	if (final_alpha < 0.008) {
		discard;
	}

	ALBEDO = final_rgb;
	ALPHA = final_alpha;
}
