shader_type canvas_item;
render_mode blend_mix, unshaded;

// 爆雷共鸣瞬时压暗反差 + 2 帧高反差暖白/电蓝瞬闪（零慢镜头、绝不瞎眼、零紫色）
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.0;
uniform float darken_amount : hint_range(0.0, 0.8) = 0.0;
uniform float flash_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec2 focus_uv = vec2(0.5, 0.48);

void fragment() {
	vec2 uv = UV;
	// 按近似 16:9 纵横比校正椭圆暗角，向爆点/头顶双印合体处自然收束视线
	vec2 delta = (uv - focus_uv) * vec2(1.18, 1.0);
	float dist = length(delta);

	float vig_mask = smoothstep(0.24, 0.92, dist);
	float dark_alpha = clamp(darken_amount + vig_mask * vignette_strength, 0.0, 0.72);
	vec3 dark_col = vec3(0.018, 0.026, 0.040);

	// 第 2 拍 0.04s 干脆高反差瞬闪：中心偏暖白金、外圈微带纯电蓝（零紫色、亮度克制绝不瞎眼）
	float flash_radial = smoothstep(0.14, 0.78, dist);
	vec3 flash_col = mix(vec3(1.0, 0.955, 0.865), vec3(0.58, 0.87, 1.0), flash_radial);
	float flash_alpha = clamp(flash_strength * mix(0.24, 0.14, flash_radial), 0.0, 0.30);

	// 瞬闪出现时压过暗幕形成干脆黑白/冷暖反差，随后平滑交回渐退暗角
	float flash_w = clamp(flash_strength * 1.15, 0.0, 1.0);
	vec3 out_rgb = mix(dark_col, flash_col, flash_w);
	float out_alpha = mix(dark_alpha, max(flash_alpha, dark_alpha * 0.35), flash_w);

	if (out_alpha < 0.002) {
		discard;
	}
	COLOR = vec4(out_rgb, out_alpha);
}
