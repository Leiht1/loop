shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// =============================================================================
// 火 + 玄墨「焚墨横扫」视觉主角 A：铺满 5.5m 的焦墨熔裂地阵（载体 7.2m，全程锁死 scale = 1.0）
// - layer_mode = 0（y = 0.03m）：底层实心漆黑焦墨池 #040406（ALPHA 0.90~0.95）
// - layer_mode = 1（y = 0.05m）：上层熔金炽橙裂纹 #FFF4C2 -> #FF4500（前 0.22s 径向烧开 -> 暗红冷却）
// - erosion_tex 平铺倍率硬锁 1.15（1.0 ~ 1.5），平滑淡渗退场，绝无碎点针孔
// =============================================================================

uniform int layer_mode : hint_range(0, 1) = 0;

uniform sampler2D ink_splash_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D burn_cracks_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D erosion_tex : repeat_enable, filter_linear_mipmap;

uniform float luma_floor : hint_range(0.02, 0.10) = 0.04;
uniform float reveal_progress : hint_range(0.0, 1.0) = 1.0;
uniform float cool_progress : hint_range(0.0, 1.0) = 0.0;
uniform float fade_progress : hint_range(0.0, 1.0) = 0.0;
uniform float opacity_scale : hint_range(0.0, 1.0) = 0.94;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float r = length(centered);
	// 强制数学径向防方框
	float radial_guard = 1.0 - smoothstep(0.78, 0.985, r);
	if (radial_guard <= 0.004) {
		discard;
	}

	// 低倍率 1.15 平滑流体噪点（严禁高频碎点）
	float smooth_n = texture(erosion_tex, UV * 1.15 + vec2(seed_offset * 0.11, -seed_offset * 0.07)).r;

	if (layer_mode == 0) {
		// 底层焦墨池（y = 0.03m）：0.06s 铺开到位，漆黑实心焦墨 #040406 托出上层亮火裂纹
		float expand_r = mix(0.10, 1.06, pow(clamp(reveal_progress, 0.0, 1.0), 0.50));
		float reveal_mask = 1.0 - smoothstep(expand_r - 0.14, expand_r + 0.02, r);
		if (reveal_mask <= 0.004) {
			discard;
		}
		float splash_raw = texture(ink_splash_tex, UV).r;
		float splash_luma = smoothstep(luma_floor, 0.56, splash_raw);
		// 中心实心墨晕补强，保证大片深沉焦黑底色连贯饱满
		float pool_mask = clamp(max(splash_luma, (1.0 - smoothstep(0.32, 0.78, r)) * 0.94), 0.0, 1.0);
		float diss_mask = smoothstep(fade_progress * 1.12 - 0.30, fade_progress * 1.12 + 0.22, pool_mask * 0.65 + smooth_n * 0.35);
		float life_fade = 1.0 - smoothstep(0.52, 1.0, fade_progress);
		float final_alpha = clamp(pool_mask * radial_guard * reveal_mask * diss_mask * life_fade * opacity_scale, 0.0, 0.95);
		if (final_alpha < 0.008) {
			discard;
		}
		ALBEDO = vec3(0.016, 0.016, 0.024); // #040406 漆黑实心焦墨
		ALPHA = final_alpha;
	} else {
		// 上层熔金裂纹（y = 0.05m）：前 0.22s 从圆心极速烧向边缘，高对比熔金白芯 -> 炽橙红
		float burn_reach = mix(0.06, 1.08, pow(clamp(reveal_progress, 0.0, 1.0), 0.58));
		float burn_mask = 1.0 - smoothstep(burn_reach - 0.12, burn_reach + 0.02, r);
		if (burn_mask <= 0.004) {
			discard;
		}
		float cracks_raw = texture(burn_cracks_tex, UV).r;
		// 压掉 <0.04 暗底噪后拉高主裂纹对比
		float cracks_luma = smoothstep(luma_floor, 0.54, cracks_raw);
		if (cracks_luma <= 0.008) {
			discard;
		}
		// 推进前沿轻微增亮
		float front_flash = (1.0 - smoothstep(0.0, 0.16, abs(r - burn_reach))) * step(reveal_progress, 0.99);

		// 退场先由刺眼白金冷却为暗红余烬，最后与焦墨池一同平滑淡渗消散
		float cool_wave = smoothstep(0.0, 1.0, cool_progress * 1.32 - (1.0 - r) * 0.38);
		float live_heat = clamp(1.0 - cool_wave, 0.0, 1.0);

		vec3 dark_ember = vec3(0.420, 0.050, 0.010);   // 暗红余烬
		vec3 blaze_orange = vec3(1.000, 0.271, 0.000); // #FF4500 炽橙红
		vec3 molten_gold = vec3(1.000, 0.957, 0.761);  // #FFF4C2 熔金白芯

		float core_t = smoothstep(0.32, 0.86, cracks_luma + front_flash * 0.35 + (1.0 - r) * 0.22);
		vec3 hot_col = mix(blaze_orange * 1.45, molten_gold * 1.85, core_t);
		vec3 col = mix(dark_ember, hot_col, smoothstep(0.12, 0.86, live_heat));

		float diss_mask = smoothstep(fade_progress * 1.12 - 0.28, fade_progress * 1.12 + 0.20, cracks_luma * 0.65 + smooth_n * 0.35);
		float life_fade = (1.0 - smoothstep(0.45, 1.0, fade_progress)) * smoothstep(0.0, 0.14, live_heat + 0.06);
		float final_alpha = clamp(smoothstep(0.05, 0.42, cracks_luma) * radial_guard * burn_mask * diss_mask * life_fade * opacity_scale, 0.0, 0.96);
		if (final_alpha < 0.008) {
			discard;
		}
		ALBEDO = col;
		ALPHA = final_alpha;
	}
}
