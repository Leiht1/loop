shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 天降闪电正交双交叉面片着色器（彻底废除直筒圆柱，驱动 3 形态大折角闪电贴图轮切 + 自上而下劈落）：
// - 适配居中正交双交叉垂直面片（宽 3.6m ~ 4.2m，高 11.5m；UV.y = 0 天顶，UV.y = 1 地面）
// - 采样 Nano Banana 9:16 竖向主雷纹理 thor_bolt_01 / 02 / 03.png，自然呈现剧烈大折角、粗细变化与 1/8 极细伴生电丝
// - 支持 reveal_top_to_bottom 自上而下劈落擦除（最前端带高光雷锋）、uv_flip 随机水平镜像、collapse_top 自上而下骤然熄灭
// - 掠射角平滑隐去，消除正交双交叉面片在侧面视角下的竖向薄片接缝
// - 严格纯自然蓝白（深钴蓝 #0A46D6 -> 饱和电天蓝 #57C4FF -> 炽白芯 #FFFFFF，绝对零紫色）

uniform sampler2D bolt_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

uniform float reveal_top_to_bottom : hint_range(0.0, 1.2) = 0.0;
uniform float collapse_top : hint_range(0.0, 1.2) = 0.0;
uniform vec2 uv_flip = vec2(1.0, 1.0);
uniform float uv_phase : hint_range(0.0, 1.0) = 0.0;

uniform float is_pilot : hint_range(0.0, 1.0) = 0.0;
uniform float micro_warp : hint_range(0.0, 0.04) = 0.012;
uniform float core_hdr : hint_range(1.6, 3.2) = 2.35;
uniform float intensity_scale : hint_range(0.0, 2.8) = 1.0;
uniform float opacity_scale : hint_range(0.0, 1.5) = 1.0;

void fragment() {
	if (intensity_scale <= 0.001 || opacity_scale <= 0.001) {
		discard;
	}

	// height_from_top: 0.0 = 天顶 (UV.y = 0), 1.0 = 地面落点 (UV.y = 1)
	float height_from_top = clamp(UV.y, 0.0, 1.0);

	// 1. 自上而下劈落擦除（reveal_top_to_bottom: 0.0 -> 1.0，带锐利电锋前沿）
	float reveal_mask = 1.0 - smoothstep(reveal_top_to_bottom - 0.055, reveal_top_to_bottom + 0.008, height_from_top);
	if (reveal_mask < 0.004) {
		discard;
	}

	// 2. 落地后收尾：自上而下骤然切断熄灭（collapse_top: 0.0 -> 1.16）
	float collapse_mask = smoothstep(collapse_top - 0.015, collapse_top + 0.065, height_from_top);
	collapse_mask = mix(1.0, collapse_mask, step(0.001, collapse_top));
	if (collapse_mask < 0.004) {
		discard;
	}

	// 3. 水平镜像翻转（支持落地 0.06s 轮切时随机水平镜像）+ 极轻微高频电流边缘微颤
	vec2 base_uv = (UV - vec2(0.5)) * uv_flip + vec2(0.5);
	float warp_n = texture(noise_tex, vec2(height_from_top * 3.8 + uv_phase, TIME * 11.5 + uv_phase * 5.0)).r - 0.5;
	// 底部触地点微颤衰减归零，死死锁住目标落点
	float bottom_lock = smoothstep(1.0, 0.82, height_from_top);
	vec2 sample_uv = vec2(clamp(base_uv.x + warp_n * micro_warp * bottom_lock, 0.0, 1.0), clamp(base_uv.y, 0.0, 1.0));

	// 左右边缘安全羽化，彻底杜绝任何贴图竖直硬边界
	float lr_fade = smoothstep(0.01, 0.09, sample_uv.x) * smoothstep(0.01, 0.09, 1.0 - sample_uv.x);
	// 天顶轻度渐入避免高空平切口
	float sky_soft = smoothstep(0.0, 0.035, height_from_top);
	if (lr_fade < 0.004) {
		discard;
	}

	vec3 tex_rgb = texture(bolt_tex, sample_uv).rgb;
	float peak = max(tex_rgb.r, max(tex_rgb.g, tex_rgb.b));
	float luma = dot(tex_rgb, vec3(0.299, 0.587, 0.114));
	if (peak < 0.035) {
		discard;
	}

	// 正交双交叉面片掠射角柔和隐去：相机近乎平行于某片时平滑淡出，杜绝薄纸片中心竖缝
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float view_fade = smoothstep(0.08, 0.36, ndotv);
	if (view_fade < 0.008) {
		discard;
	}

	// 雷锋尖端高光头（仅在劈落过程中 reveal_top_to_bottom < 1.02 时点亮最前沿闪电尖端）
	float dist_to_tip = reveal_top_to_bottom - height_from_top;
	float tip_band = smoothstep(0.11, 0.0, abs(dist_to_tip - 0.028))
		* smoothstep(-0.008, 0.025, dist_to_tip)
		* (1.0 - smoothstep(0.98, 1.08, reveal_top_to_bottom));

	// 触地瞬间落点锚定增亮
	float ground_contact = smoothstep(0.88, 1.0, height_from_top) * smoothstep(0.95, 1.02, reveal_top_to_bottom);

	// 能量提取：主雷模式下完整保留 1/8 极细发丝电弧；先导引雷模式下收束为极细锐利引雷芯
	float raw_energy = max(luma, peak * 0.76);
	float pilot_energy = smoothstep(0.24, 0.88, raw_energy) * raw_energy;
	float bolt_energy = mix(raw_energy, pilot_energy, is_pilot);
	float signal = clamp(bolt_energy * mix(1.16, 1.05, is_pilot) + tip_band * bolt_energy * 1.15 + ground_contact * bolt_energy * 0.32, 0.0, 1.45);

	float noise_gate = smoothstep(mix(0.035, 0.14, is_pilot), mix(0.13, 0.34, is_pilot), peak);
	float alpha_curve = clamp(pow(max(signal, 0.0001), mix(0.50, 0.62, is_pilot)) * mix(1.68, 1.45, is_pilot), 0.0, 1.0);
	float final_alpha = alpha_curve * noise_gate * lr_fade * sky_soft * view_fade * reveal_mask * collapse_mask * opacity_scale;
	final_alpha = clamp(final_alpha, 0.0, 0.98);
	if (final_alpha < 0.014) {
		discard;
	}

	// 严格纯自然蓝白（零紫色/品红）：深钴蓝 #0A46D6 -> 饱和电天蓝 #57C4FF -> 炽白内芯 #FFFFFF
	vec3 deep_cobalt = vec3(0.039, 0.275, 0.839); // #0A46D6
	vec3 sky_blue = vec3(0.341, 0.769, 1.000);    // #57C4FF
	vec3 pure_white = vec3(1.0, 1.0, 1.0);

	float blue_t = smoothstep(0.10, 0.56, signal);
	float core_t = clamp(smoothstep(0.62, 0.88, luma + tip_band * 0.36) + tip_band * 0.42 * smoothstep(0.20, 0.60, bolt_energy), 0.0, 1.0);

	vec3 col = mix(deep_cobalt, sky_blue, blue_t);
	col = mix(col, pure_white, core_t);
	// 硬防线：非纯白芯区强制 R <= G，绝对杜绝任何紫色
	col.r = min(col.r, mix(col.g, 1.0, core_t));

	float rim_hdr = mix(1.02, 1.32, blue_t);
	float peak_hdr = clamp(core_hdr, 1.85, 2.75) + tip_band * 0.55;
	float hdr_gain = mix(rim_hdr, peak_hdr, core_t) * intensity_scale;

	ALBEDO = col * hdr_gain * COLOR.rgb;
	ALPHA = final_alpha;
}
