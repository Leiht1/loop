shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// Nano Banana / 高清黑底真实 VFX 贴图通用着色器（blend_mix 白天高对比防过曝架构）：
// - color_mode = 0：自然蓝白大折角闪电与缠身电弧（深钴蓝 #0A46D6 -> 天蓝 #57C4FF 稳压白天石板，内芯爆发纯白 HDR，绝对零紫）
// - color_mode = 1：真实翻涌爆心火浪（保留 fire_burst_plume.png 真实流火层次，强化深赤暗焦边 #4A0A02 与明快亮火芯）
uniform sampler2D vfx_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

uniform int color_mode : hint_range(0, 1) = 0;
uniform float emission_boost : hint_range(0.5, 4.0) = 2.35;
uniform float opacity_scale : hint_range(0.0, 1.5) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float upward_dissolve : hint_range(0.0, 1.0) = 0.0;
// 自上而下劈落擦除进度（1.0 为完全显示，保持默认兼容常规技能；0.0->1.0 按 UV.y 向下劈落并在最前端点亮高光雷锋）
uniform float reveal_top_to_bottom : hint_range(0.0, 1.2) = 1.0;
// 自上而下骤然切断熄灭进度（0.0 为不切断，完全兼容常规技能；0.0->1.16 从天顶向下骤然熄灭）
uniform float collapse_top : hint_range(0.0, 1.2) = 0.0;
// 自下而上燃尽溶解进度（0.0 为不溶解，0.0->1.0 结合亮度阈值与噪声自底向上逐层侵蚀火焰收尾）
uniform float vertical_dissolve : hint_range(0.0, 1.0) = 0.0;
// 每拍峰值高亮与平滑退场亮度倍率（默认 1.0，完全兼容常规技能）
uniform float intensity_scale : hint_range(0.0, 3.0) = 1.0;
uniform vec2 uv_flip = vec2(1.0, 1.0);
uniform float edge_fade : hint_range(0.0, 0.25) = 0.05;
// 竖向独立边缘羽化（< 0.0 时默认沿用 edge_fade；天降主雷设为 0.0 保持天顶与触地爆闪上下贯通）
uniform float edge_fade_y : hint_range(-1.0, 0.25) = -1.0;
// 正交双交叉面片掠射角柔和淡出开关（0.0 为关闭保持旧技能兼容；1.0 启用消除侧面薄片接缝）
uniform float grazing_fade : hint_range(0.0, 1.0) = 0.0;
// 自然闪电锐利收束开关（0.0 兼容常规闪电；1.0 彻底收紧外晕膨胀，还原参考图瘦削凌厉大折角主雷与极细电丝）
uniform float bolt_sharpness : hint_range(0.0, 1.0) = 0.0;
uniform float dark_rim_strength : hint_range(0.0, 1.0) = 0.62;

void fragment() {
	if (intensity_scale <= 0.001 || opacity_scale <= 0.001) {
		discard;
	}

	// 支持快速镜像翻转 UV（用于天雷每 0.06s 轮切与交替镜像）
	vec2 uv = (UV - vec2(0.5)) * uv_flip + vec2(0.5);
	uv = clamp(uv, vec2(0.0), vec2(1.0));

	// 1. 自上而下劈落擦除遮罩（UV.y = 0 在天顶、UV.y = 1 在地面；默认 1.0 时恒为 1.0）
	float reveal_active = step(reveal_top_to_bottom, 0.999);
	float reveal_edge = reveal_top_to_bottom * 1.06;
	float reveal_raw = 1.0 - smoothstep(reveal_edge - 0.06, reveal_edge, UV.y);
	float reveal_mask = mix(1.0, reveal_raw, reveal_active);
	if (reveal_mask < 0.005) {
		discard;
	}

	// 2. 自上而下骤然切断熄灭遮罩（collapse_top = 0.0 时恒为 1.0）
	float collapse_raw = smoothstep(collapse_top - 0.015, collapse_top + 0.065, UV.y);
	float collapse_mask = mix(1.0, collapse_raw, step(0.001, collapse_top));
	if (collapse_mask < 0.005) {
		discard;
	}

	// 3. 四周安全渐隐遮罩（支持天雷仅羽化左右两侧、保留上下贯通）
	float fx = max(edge_fade, 0.001);
	float ex = smoothstep(0.0, fx, uv.x) * smoothstep(0.0, fx, 1.0 - uv.x);
	float fy_raw = (edge_fade_y >= 0.0) ? edge_fade_y : edge_fade;
	float ey = (fy_raw <= 0.0005) ? 1.0 : (smoothstep(0.0, fy_raw, uv.y) * smoothstep(0.0, fy_raw, 1.0 - uv.y));
	float border_mask = ex * ey;

	// 4. 可选正交双交叉面片掠射角衰减
	float view_mask = 1.0;
	if (grazing_fade > 0.01) {
		float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
		view_mask = mix(1.0, smoothstep(0.08, 0.36, ndotv), grazing_fade);
		if (view_mask < 0.008) {
			discard;
		}
	}

	vec3 tex_rgb = texture(vfx_tex, uv).rgb;
	float peak = max(tex_rgb.r, max(tex_rgb.g, tex_rgb.b));
	float luma = dot(tex_rgb, vec3(0.299, 0.587, 0.114));

	if (peak < 0.038 || border_mask < 0.005) {
		discard;
	}

	// 有机噪声溶解场（兼容旧 dissolve_progress/upward_dissolve，同时支持独立 vertical_dissolve 自下而上燃尽）
	float n = texture(noise_tex, uv * vec2(1.8, 2.2) + vec2(0.0, TIME * 0.65)).r;
	float bottom_to_top = 1.0 - UV.y;
	float diss_field = mix(luma * 0.75 + n * 0.35, bottom_to_top * 0.64 + luma * 0.46 + n * 0.26, upward_dissolve);
	float diss_t = dissolve_progress * 1.18;
	float diss_mask = smoothstep(diss_t - 0.08, diss_t + 0.10, diss_field);
	float life_fade = (1.0 - smoothstep(0.76, 1.0, dissolve_progress)) * clamp(COLOR.a, 0.0, 1.0);

	// 向上燃尽溶解（vertical_dissolve = 0.0 时恒为 1.0，完全兼容现有技能）
	float v_field = bottom_to_top * 0.62 + luma * 0.28 + n * 0.22;
	float v_thresh = vertical_dissolve * 1.18;
	float v_diss_raw = smoothstep(v_thresh - 0.08, v_thresh + 0.10, v_field) * (1.0 - smoothstep(0.86, 1.0, vertical_dissolve));
	float v_diss_mask = mix(1.0, v_diss_raw, step(0.0001, vertical_dissolve));
	if (v_diss_mask < 0.005) {
		discard;
	}

	float combined_mask = border_mask * view_mask * diss_mask * life_fade * reveal_mask * collapse_mask * v_diss_mask;

	if (color_mode == 0) {
		// =====================================================================
		// 自然蓝白大折角闪电与缠身细电弧（blend_mix 白天高对比防过曝，严禁紫色）：
		// - 深钴蓝外缘 #0A46D6 -> 饱和天蓝 #57C4FF -> 炽白电芯 #FFFFFF
		// - 劈落最前沿（reveal_top_to_bottom < 0.999）自动点亮高亮雷锋
		// =====================================================================
		float dist_to_tip = reveal_top_to_bottom - UV.y;
		float tip_band = reveal_active
			* smoothstep(0.11, 0.0, abs(dist_to_tip - 0.025))
			* smoothstep(-0.01, 0.025, dist_to_tip);

		float blue_energy = max(luma, peak * 0.68);
		float signal = clamp(blue_energy * 1.12 + tip_band * blue_energy * 1.15, 0.0, 1.45);

		// 常规模式（bolt_sharpness = 0.0）保持兼容；自然天雷模式（bolt_sharpness = 1.0）彻底收紧宽蓝晕，
		// 消除“中间太粗像蓝柱”的膨胀感，还原示意图上略粗、中下收细、棱角锋利的自然闪电骨架与极细分支
		float mid_taper = mix(0.0, 0.09 * smoothstep(0.18, 0.72, UV.y) * (1.0 - smoothstep(0.84, 0.96, UV.y)), bolt_sharpness);
		float sharp_e = max(0.0, max(luma * 1.08, peak * 0.86) - (0.08 + mid_taper)) / max(0.01, 0.92 - mid_taper);
		float sharp_alpha = clamp(pow(clamp(sharp_e * 1.18, 0.0, 1.0), 1.12) * 1.38 + tip_band * sharp_e * 0.85, 0.0, 1.0);
		float sharp_gate = smoothstep(0.09 + mid_taper, 0.26 + mid_taper, peak);

		float legacy_alpha = clamp(pow(max(signal, 0.0001), 0.50) * 1.72, 0.0, 1.0);
		float legacy_gate = smoothstep(0.038, 0.13, peak);

		float alpha_curve = mix(legacy_alpha, sharp_alpha, bolt_sharpness);
		float noise_gate = mix(legacy_gate, sharp_gate, bolt_sharpness);
		float elec_alpha = alpha_curve * noise_gate * combined_mask;
		if (elec_alpha < 0.014) {
			discard;
		}
		vec3 deep_cobalt = vec3(0.039, 0.275, 0.839); // #0A46D6
		vec3 sky_blue = vec3(0.341, 0.769, 1.000);    // #57C4FF
		vec3 pure_white = vec3(1.0, 1.0, 1.0);

		float halo_t = smoothstep(mix(0.12, 0.18, bolt_sharpness), mix(0.58, 0.64, bolt_sharpness), mix(signal, sharp_e, bolt_sharpness));
		float core_lo = mix(0.64, 0.74, bolt_sharpness);
		float core_hi = mix(0.90, 0.93, bolt_sharpness);
		float core_t = clamp(smoothstep(core_lo, core_hi, luma + tip_band * 0.35) + tip_band * 0.38 * smoothstep(0.25, 0.65, blue_energy), 0.0, 1.0);
		vec3 elec_col = mix(deep_cobalt, sky_blue, halo_t);
		elec_col = mix(elec_col, pure_white, core_t);
		// 严禁出现任何紫色/品红：非纯白芯区强制 R <= G
		elec_col.r = min(elec_col.r, mix(elec_col.g, 1.0, core_t));

		float core_hdr = clamp(emission_boost, 2.10, 2.75) + tip_band * 0.45;
		float rim_hdr = mix(0.98, 1.28, halo_t);
		float hdr_gain = mix(rim_hdr, core_hdr, core_t) * intensity_scale;
		ALBEDO = elec_col * hdr_gain * COLOR.rgb;
		ALPHA = clamp(elec_alpha * opacity_scale, 0.0, 0.98);
	} else {
		// =====================================================================
		// 真实爆心火浪（fire_burst_plume.png）：饱和深赤暗焦边 #4A0A02 + 饱满亮火芯
		// =====================================================================
		float flame_alpha = clamp(pow(max(peak, 0.0001), 0.58) * 1.42, 0.0, 1.0) * smoothstep(0.04, 0.16, peak) * combined_mask;
		if (flame_alpha < 0.015) {
			discard;
		}
		float hot_core = smoothstep(0.54, 0.90, luma);
		float clamped_boost = clamp(emission_boost, 1.30, 1.72);
		float hdr_gain = mix(1.04, clamped_boost, hot_core) * intensity_scale;
		vec3 fire_col = tex_rgb * hdr_gain;

		// 强化深赤暗焦边缘 #4A0A02，在白天亮石板地上稳稳压住廓形、杜绝火芯发白
		float rim_band = smoothstep(0.04, 0.30, peak) * (1.0 - smoothstep(0.30, 0.64, peak));
		vec3 char_tint = vec3(0.290, 0.039, 0.008); // #4A0A02
		fire_col = mix(fire_col, char_tint, clamp(rim_band * dark_rim_strength * (1.0 - hot_core * 0.85), 0.0, 0.68));

		ALBEDO = fire_col * COLOR.rgb;
		ALPHA = clamp(flame_alpha * opacity_scale, 0.0, 0.98);
	}
}
