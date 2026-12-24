shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// =============================================================================
// 雷 + 玄墨「墨雷劫」地面主角：狂草水墨破阵环（展开到位后全程锁死 scale = 1.0）
// - ALPHA：由 tex_res_ink_brush_ring_gray 决定狂草飞白笔势与甩墨边缘（压掉 <0.04 暗底噪）
// - ALBEDO：独立采样低倍率 tex_ink_marble_flow（0.55）呈现漆黑浓墨 + 烟灰水晕 + 宣白飞白
// - 前 0.35s 在笔锋最亮处闪过冷电白蓝静电游丝（零紫零橙），随后按 tex_ink_brush_noise_gray 枯笔渗干
// =============================================================================

uniform sampler2D brush_ring_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D ink_marble_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D brush_noise_tex : repeat_enable, filter_linear_mipmap;

uniform float luma_floor : hint_range(0.02, 0.10) = 0.04;
uniform float sweep_progress : hint_range(0.0, 1.0) = 1.0;
uniform float elec_flash : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float opacity_scale : hint_range(0.0, 1.0) = 0.94;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float r = length(centered);
	// 强制数学径向防方框
	float radial_guard = 1.0 - smoothstep(0.80, 0.985, r);
	if (radial_guard <= 0.004) {
		discard;
	}

	// 顺时针极速狂草挥扫展开（0.0 -> 1.0，展开到位后网格始终锁死 scale = 1.0）
	float ang = atan(centered.y, centered.x);
	float ang01 = fract((ang + 3.14159265) / 6.2831853 + seed_offset * 0.13);
	float sweep_mask = mix(1.0, 1.0 - smoothstep(sweep_progress - 0.10, sweep_progress + 0.02, ang01), step(sweep_progress, 0.995));
	if (sweep_mask <= 0.004) {
		discard;
	}

	// 压掉 < 0.04 的暗底噪，ALPHA 完全由狂草环贴图决定
	float ring_raw = texture(brush_ring_tex, UV).r;
	float ring_luma = smoothstep(luma_floor, 0.84, ring_raw);
	if (ring_luma <= 0.006) {
		discard;
	}

	// 枯笔渗干消散噪声
	vec2 dry_uv = UV * 2.4 + vec2(seed_offset * 0.11, -seed_offset * 0.07);
	float dry_noise = texture(brush_noise_tex, dry_uv).r;
	float dry_field = ring_luma * 0.56 + dry_noise * 0.44;
	float diss_t = dissolve_progress * 1.18;
	float diss_mask = smoothstep(diss_t - 0.14, diss_t + 0.10, dry_field);
	if (diss_mask <= 0.006) {
		discard;
	}

	// ALBEDO 独立采样低倍率 0.55 的 tex_ink_marble_flow：漆黑浓墨 + 烟灰水晕 + 宣白飞白
	vec2 marble_uv = UV * 0.55 + vec2(seed_offset * 0.07, -seed_offset * 0.05);
	float marble = texture(ink_marble_tex, marble_uv).r;
	vec3 pure_ink = vec3(0.016, 0.020, 0.027);     // #040507 漆黑浓墨
	vec3 smoke_gray = vec3(0.290, 0.320, 0.365);   // 烟灰水晕
	vec3 paper_white = vec3(0.900, 0.935, 0.968);  // 宣白飞白

	// 笔锋飞白边缘略亮、墨体厚实漆黑
	float tone = clamp(marble * 0.72 + (1.0 - ring_luma) * 0.28, 0.0, 1.0);
	vec3 col = mix(pure_ink, smoke_gray, smoothstep(0.28, 0.66, tone));
	col = mix(col, paper_white, smoothstep(0.66, 0.93, tone));

	// 前 0.35s 在狂草笔锋最亮处闪过冷电白蓝静电游丝（零紫零橙）
	float elec_vein = smoothstep(0.56, 0.92, ring_luma) * smoothstep(0.42, 0.82, dry_noise) * elec_flash;
	vec3 cold_blue = vec3(0.240, 0.750, 1.000);
	vec3 elec_white = vec3(0.960, 0.990, 1.000);
	vec3 spark_col = mix(cold_blue, elec_white, smoothstep(0.35, 0.85, ring_luma)) * 1.85;
	col = mix(col, spark_col, clamp(elec_vein * 1.20, 0.0, 1.0));

	float final_alpha = clamp(smoothstep(0.04, 0.56, ring_luma) * radial_guard * sweep_mask * diss_mask * opacity_scale, 0.0, 0.94);
	if (final_alpha < 0.008) {
		discard;
	}
	ALBEDO = col;
	ALPHA = final_alpha;
}
