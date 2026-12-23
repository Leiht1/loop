shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 电影级纯雷挥砍母版着色器（vfx_lightning_slash_wave.gdshader）
// 严格克隆自 vfx_fire_slash_wave.gdshader 架构，专供长刀2 &"lightning" 蓝白雷弧：
// shader_role:
//   0 = 主雷弧（1:1 复用火弧高分段连续 3D Arc Mesh：UV.x 弧长 0->1，UV.y 外锋 0 -> 内尾 1）
//       - 采样专属 1024² 黑底灰度图（arc_tex 主轴 V≈0.50 对齐外锋领锋线 + 双侧分叉展开）
//       - 压除低亮度暗底噪，保留电弧分叉折线高对比镂空细节，绝不糊成实心白月牙
//       - jitter_noise_tex 高频轻微锯齿扭曲（60FPS 连续流畅）+ 高频锐利噪点溶解
//       - GradientTexture1D 纯自然冷蓝白（白炽电芯微 HDR -> 冰亮电蓝 -> 深天蓝 -> 透明，压低 R 通道去紫）
//       - DEPTH_TEXTURE 近距软混合（消除穿地/穿人硬切线）
//   1 = 极淡冷蓝半透明电离气浪（同 3D 弧带承载，彻底替代火母版黑灰浓烟，撑住大弧面连贯度，不发糊、无硬边）
//   2 = 高温金属焊花（细长白金/浅蓝亮丝，胶囊软边无硬框 + 高频闪烁快速熄灭）
// =============================================================================

uniform int shader_role : hint_range(0, 2) = 0;

uniform sampler2D arc_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D jitter_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D lightning_lut : source_color, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// 流动与高频锯齿扭曲参数
uniform float flow_tile_u : hint_range(0.5, 6.0) = 2.40;
uniform float jitter_tile_u : hint_range(0.5, 10.0) = 3.80;
uniform float jitter_tile_v : hint_range(0.5, 6.0) = 2.10;
uniform float flow_speed_a : hint_range(0.5, 12.0) = 4.35;
uniform float flow_speed_b : hint_range(0.5, 16.0) = 6.90;
uniform float distortion_strength : hint_range(0.0, 0.35) = 0.072;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

// 挥砍扫出与高频锐利噪点消散生命周期参数（严禁整体乘淡出）
uniform float sweep_head : hint_range(0.0, 1.25) = 1.0;
uniform float sweep_tail : hint_range(0.0, 0.95) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;

// 电弧热力与领锋区控制（克制 HDR，确保分叉闪电细节清晰透出、不过曝糊白）
uniform float core_hdr : hint_range(1.00, 2.20) = 1.38;
uniform float lead_edge_boost : hint_range(0.0, 0.65) = 0.18;
uniform float depth_softness : hint_range(0.02, 1.20) = 0.24;

// 电离气浪角色参数（shader_role == 1，低 R 极淡冷蓝，撑连贯度不发糊）
uniform vec3 ion_deep_color : source_color = vec3(0.03, 0.24, 0.72);
uniform vec3 ion_bright_color : source_color = vec3(0.24, 0.66, 0.96);
uniform float ion_opacity : hint_range(0.02, 0.35) = 0.14;

varying float v_sheet_phase;
varying float v_sheet_weight;
varying float v_is_canted;

void vertex() {
	// 主雷弧、电离气浪与焊花：COLOR.r 存立体层相位偏移，COLOR.g 标记斜交副立体面，COLOR.a 存层权重
	v_sheet_phase = COLOR.r;
	v_is_canted = COLOR.g;
	v_sheet_weight = COLOR.a;
}

float compute_depth_soft(vec2 screen_uv, float frag_view_z, mat4 inv_proj, float soft_dist) {
	float raw_d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 upos = inv_proj * vec4(screen_uv * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(abs(upos.w), 0.00001);
	return clamp(smoothstep(0.0, max(soft_dist, 0.02), scene_z - frag_view_z), 0.0, 1.0);
}

void fragment() {
	float frag_z = -VERTEX.z;

	if (shader_role == 1) {
		// =====================================================================
		// 层 2：极淡冷蓝半透明电离气浪（替代黑灰浓烟，撑住大弧面连贯度，不发糊、无硬边）
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);

		float head_lead = sweep_head - u - pow(v, 0.90) * 0.075;
		if (head_lead <= -0.005) {
			discard;
		}
		float head_reveal = smoothstep(0.0, 0.075, head_lead);

		float phase = seed_offset + v_sheet_phase * 3.7;
		vec2 j_uv1 = vec2(u * (jitter_tile_u * 0.65) + TIME * (flow_speed_a * 0.52) + phase, v * 1.15 - TIME * 0.58);
		vec2 j_uv2 = vec2(u * (jitter_tile_u * 1.15) + TIME * (flow_speed_b * 0.44) - phase * 0.5, v * 1.75 + TIME * 0.42);
		float j1 = smoothstep(0.06, 0.88, texture(jitter_noise_tex, j_uv1).r);
		float j2 = smoothstep(0.06, 0.88, texture(jitter_noise_tex, j_uv2).r);
		float ion_noise = j1 * 0.58 + j2 * 0.42;

		// 柔和的弧面气浪包络：外缘与内缘均彻底羽化无硬边，仅留极淡冷蓝电离雾撑连贯度
		float outer_aa = smoothstep(0.0, 0.055, v);
		float inner_fade = smoothstep(0.95, 0.24, v);
		float tail_edge = sweep_tail * 0.85 + (1.0 - ion_noise) * 0.16 + v * 0.10;
		float tail_mask = smoothstep(tail_edge - 0.04, tail_edge + 0.18, u) * smoothstep(0.0, 0.14, u);
		float end_tip = smoothstep(1.0, 0.91 - v * 0.05, u);

		// 收尾随主雷弧同步噪点散开
		float diss_field = (0.48 + ion_noise * 0.52) * (1.0 - v * 0.35) + u * 0.12;
		float diss_thresh = dissolve_progress * 1.24;
		float ion_diss = smoothstep(diss_thresh - 0.09, diss_thresh + 0.11, diss_field);

		float grazing = mix(1.0, smoothstep(0.10, 0.46, abs(dot(NORMAL, VIEW))), v_is_canted * 0.82);
		float canted_damp = mix(1.0, 0.52, v_is_canted);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, max(depth_softness * 1.35, 0.30));

		float wave_body = mix(0.36, 0.92, smoothstep(0.10, 0.72, ion_noise));
		float alpha = clamp(outer_aa * inner_fade * head_reveal * tail_mask * end_tip * ion_diss * grazing * canted_damp * depth_fade * wave_body * v_sheet_weight * ion_opacity, 0.0, 0.20);
		if (alpha < 0.004) {
			discard;
		}
		float bright_t = clamp((1.0 - v) * 0.62 + ion_noise * 0.38, 0.0, 1.0);
		vec3 ion_rgb = mix(ion_deep_color, ion_bright_color, smoothstep(0.22, 0.92, bright_t));
		ALBEDO = ion_rgb;
		ALPHA = alpha;
	} else if (shader_role == 2) {
		// =====================================================================
		// 层 3：高速金属焊花（细长白金/浅蓝亮丝，胶囊软边无方框 + 高频急速闪烁熄灭）
		// =====================================================================
		vec2 p = (UV - vec2(0.5)) * 2.0;
		float filament_d = length(vec2(p.x * 1.85, p.y * 0.95));
		float core_m = smoothstep(0.95, 0.08, filament_d);
		if (core_m < 0.01) {
			discard;
		}
		float life_a = clamp(COLOR.a, 0.0, 1.0);
		float seed_f = COLOR.r * 37.0 + COLOR.g * 29.0;
		float pulse = 0.58 + 0.42 * sin(TIME * 86.0 + seed_f) * cos(TIME * 61.0 - seed_f * 0.7);
		float spark_energy = clamp(core_m * life_a * mix(0.65, 1.20, pulse), 0.0, 1.0);
		vec3 spark_deep = vec3(0.08, 0.46, 0.94);
		vec3 spark_ice = vec3(0.48, 0.82, 1.00);
		vec3 spark_white_gold = vec3(1.00, 0.98, 0.90);
		vec3 spark_rgb = mix(spark_deep, spark_ice, smoothstep(0.12, 0.62, spark_energy));
		spark_rgb = mix(spark_rgb, spark_white_gold, smoothstep(0.58, 0.96, spark_energy));
		float hdr_gain = mix(1.10, 1.85, smoothstep(0.50, 0.95, spark_energy));
		ALBEDO = spark_rgb * hdr_gain;
		ALPHA = clamp(core_m * life_a * (0.72 + 0.28 * pulse), 0.0, 0.96);
	} else {
		// =====================================================================
		// 层 1：主雷弧（3D 连续弧带：U = 弧长 0->1，V = 外锋 0 -> 内尾 1）
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);

		// 1. U 轴挥砍扫出包络：刀锋前沿 u > sweep_head 尚未扫到；流线尖锋无齐平直切边
		float head_lead = sweep_head - u;
		float slanted_lead = head_lead - pow(v, 0.86) * 0.075;
		if (slanted_lead <= -0.005) {
			discard;
		}
		float head_reveal = smoothstep(0.0, 0.048, slanted_lead);

		// 2. 采样双尺度高频裂纹 jitter_noise_tex（先压低亮度暗底噪，60FPS 连续流畅无卡顿）
		float phase = seed_offset + v_sheet_phase * 5.3;
		vec2 j_uv1 = vec2(
			u * jitter_tile_u + TIME * (flow_speed_a * 0.72) + phase,
			v * jitter_tile_v - TIME * 1.15 + v_sheet_phase * 2.1
		);
		vec2 j_uv2 = vec2(
			u * (jitter_tile_u * 1.85) + TIME * (flow_speed_b * 0.66) - phase * 0.67,
			v * (jitter_tile_v * 1.75) + TIME * 1.48 + 0.37
		);
		float jit1 = smoothstep(0.06, 0.88, texture(jitter_noise_tex, j_uv1).r);
		float jit2 = smoothstep(0.06, 0.88, texture(jitter_noise_tex, j_uv2).r);
		float jitter_n = jit1 * 0.56 + jit2 * 0.44;

		// 高频轻微锯齿扭曲：外锋领锋区 V=0..0.15 收束径向扰动，确保 1:1 锁死外径边界
		float micro_crackle = sin(u * 42.0 + TIME * 44.0 + phase) * 0.14 + cos(v * 28.0 - TIME * 38.0) * 0.10;
		float warp_scale = mix(0.18, 1.18, smoothstep(0.03, 0.58, v));
		vec2 arc_warp = (vec2(jit1 - 0.45, jit2 - 0.45) + vec2(micro_crackle * 0.15, micro_crackle * 0.18)) * distortion_strength * warp_scale;

		// 3. 对齐横向分叉电弧图主轴（V≈0.50 为最亮主轴，0.14..0.86 为有效分叉区，上下留黑裁剪掉）
		// 层 A 从主轴 V=0.49 向下半段分叉 V=0.86 展开；层 B 从主轴 V=0.51 向上半段分叉 V=0.14 镜像展开
		// 确保最亮主雷轴紧贴外圈领锋线（v=0），视觉外径与火弧标杆 1:1 对齐且双侧分叉完全透出
		float radial_curve = pow(v, 0.84);
		float tex_v1 = clamp(mix(0.49, 0.86, radial_curve) + arc_warp.y * 0.42, 0.02, 0.98);
		float tex_v2 = clamp(mix(0.51, 0.14, radial_curve) - arc_warp.y * 0.38, 0.02, 0.98);

		vec2 a_uv1 = vec2(u * flow_tile_u + TIME * flow_speed_a + arc_warp.x + phase * 0.31, tex_v1);
		vec2 a_uv2 = vec2(u * (flow_tile_u * 1.55) + TIME * flow_speed_b - arc_warp.x * 0.72 + phase * 0.73 + 0.41, tex_v2);

		// 压除 JPG 低亮度底灰噪，保持纯黑镂空与锐利折线闪电反差
		float a1 = smoothstep(0.055, 0.94, texture(arc_tex, a_uv1).r);
		float a2 = smoothstep(0.055, 0.94, texture(arc_tex, a_uv2).r);

		// 主分支保留锐利折线，双层交汇处才形成白炽高压节点，不把暗区提亮糊成白块
		float branch_filaments = max(a1, a2 * 0.76);
		float cross_nodes = pow(max(a1 * a2, 0.0001), 0.62) * 1.35;
		float arc_energy = clamp(pow(branch_filaments, 1.12) * 0.92 + cross_nodes * 0.38, 0.0, 1.0);
		// 用高频裂纹轻微调制电丝闪烁质感
		arc_energy = clamp(arc_energy * mix(0.84, 1.16, jitter_n), 0.0, 1.0);

		// 4. V = 0..0.15 外缘领锋区：克制且由灰度图调制的电弧锋脊（锁死外径边界，严禁画成实心白粗条）
		float outer_edge_aa = smoothstep(0.0, 0.018 + jitter_n * 0.012, v);
		float lead_zone = (1.0 - smoothstep(0.02, 0.14, v)) * outer_edge_aa;
		float lead_ridge = lead_zone * (0.14 + 0.68 * max(a1, a2 * 0.85)) * mix(0.75, 1.15, jit1);

		// V -> 1 向内尾方向自然收束并在 V=0.95 前彻底归零，杜绝内圈硬切边
		float inner_guard_fade = smoothstep(0.96, 0.66, v);
		float v_tear_thresh = smoothstep(0.18, 0.94, v) * 0.42;
		float v_tear_mask = smoothstep(v_tear_thresh - 0.06, v_tear_thresh + 0.12, arc_energy * 0.82 + jitter_n * 0.32 + lead_zone * 0.35);

		// U 轴刀尾（u -> 0 及 sweep_tail 推进）锯齿分叉侵蚀，杜绝齐平断尾
		float tail_edge = sweep_tail + (1.0 - jitter_n) * 0.17 + v * 0.10;
		float tail_mask = smoothstep(tail_edge - 0.025, tail_edge + 0.13, u) * smoothstep(0.0, 0.095 + (1.0 - jitter_n) * 0.11, u);
		// U -> 1 满弧终端保留锐利电尖羽化，不留矩形截断面
		float end_tip_guard = smoothstep(1.0, 0.935 - v * 0.038, u + (0.5 - jitter_n) * 0.028);

		// 5. 收尾高频锐利噪点消散（完全由灰度图与裂纹驱动，严禁整体淡出）
		float raw_charge = clamp(max(arc_energy, lead_ridge) * v_sheet_weight + lead_zone * lead_edge_boost * max(a1, 0.25), 0.0, 1.0);
		float sharp_noise = pow(clamp(jitter_n, 0.0, 1.0), 0.72);
		float survival_field = raw_charge * 0.56 + sharp_noise * 0.34 + u * 0.10 + lead_zone * 0.16 - v * 0.18;
		float diss_thresh = dissolve_progress * 1.32;
		float erode_dissolve = smoothstep(diss_thresh - 0.038, diss_thresh + 0.048, survival_field);

		// 斜交副立体面适度降权，防止 3 层叠加过曝糊白，同时保留俯视/平视立体电弧网
		float grazing = mix(1.0, smoothstep(0.08, 0.40, abs(dot(NORMAL, VIEW))), v_is_canted * 0.78);
		float canted_weight = mix(1.0, 0.68, v_is_canted);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);

		// 真正的灰度驱动密度镂空：黑底无电丝处直接透明，分叉折线闪电清晰锐利透出
		float filament_alpha = smoothstep(0.045, 0.36, max(arc_energy, lead_ridge * 0.90));
		float structure_mask = outer_edge_aa * inner_guard_fade * v_tear_mask * head_reveal * tail_mask * end_tip_guard * erode_dissolve * grazing * filament_alpha;
		if (structure_mask < 0.008) {
			discard;
		}

		// 6. GradientTexture1D 纯自然冷蓝白色阶映射（压过曝，仅最亮电芯进入微 HDR 白炽，其余保留清澈冷蓝）
		float head_flare = exp(-max(slanted_lead, 0.0) * 20.0) * 0.12 * head_reveal * max(arc_energy, 0.20);
		float charge = clamp((raw_charge * mix(0.74, 1.02, erode_dissolve) + head_flare) * smoothstep(0.0, 0.18, structure_mask), 0.0, 1.0);
		vec4 lut_rgba = texture(lightning_lut, vec2(charge, 0.5));

		// 防紫护栏：压低 R 通道，确保清澈冷蓝白、绝对不发紫
		vec3 safe_rgb = lut_rgba.rgb;
		float white_core_t = smoothstep(0.84, 0.99, charge);
		safe_rgb.r = min(safe_rgb.r, mix(safe_rgb.g * 0.58, safe_rgb.g * 0.96, white_core_t));

		// 仅极高亮度白炽电芯区触发克制微 HDR（1.0 -> core_hdr），杜绝大片糊白
		float hdr_t = smoothstep(0.78, 0.98, charge);
		vec3 arc_rgb = safe_rgb * mix(1.0, core_hdr, hdr_t);

		float final_alpha = clamp(lut_rgba.a * structure_mask * canted_weight * depth_fade, 0.0, 0.92);
		if (final_alpha < 0.008) {
			discard;
		}

		ALBEDO = arc_rgb;
		ALPHA = final_alpha;
	}
}
