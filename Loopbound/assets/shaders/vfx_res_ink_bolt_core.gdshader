shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// =============================================================================
// 雷 + 玄墨「墨雷劫」双层玄墨天雷底层：略粗高不透明漆黑折线墨雷（#030406）
// - 100% 复用火雷折线落雷贴图（thor_bolt_01/02/03 & lightning_blade_arc）与劈落/熄灭参数
// - 严禁使用 blend_add（防黑墨隐身），采用 blend_mix, unshaded, fog_disabled
// =============================================================================

uniform sampler2D vfx_tex : repeat_disable, filter_linear_mipmap;

uniform float reveal_top_to_bottom : hint_range(0.0, 1.2) = 1.0;
uniform float collapse_top : hint_range(0.0, 1.2) = 0.0;
uniform float opacity_scale : hint_range(0.0, 1.2) = 0.96;
uniform vec2 uv_flip = vec2(1.0, 1.0);
uniform float edge_fade : hint_range(0.0, 0.25) = 0.04;
uniform float edge_fade_y : hint_range(-1.0, 0.25) = 0.0;
uniform float grazing_fade : hint_range(0.0, 1.0) = 0.85;

void fragment() {
	if (opacity_scale <= 0.002) {
		discard;
	}
	vec2 uv = clamp((UV - vec2(0.5)) * uv_flip + vec2(0.5), vec2(0.0), vec2(1.0));

	float reveal_active = step(reveal_top_to_bottom, 0.999);
	float reveal_edge = reveal_top_to_bottom * 1.06;
	float reveal_mask = mix(1.0, 1.0 - smoothstep(reveal_edge - 0.06, reveal_edge, UV.y), reveal_active);
	if (reveal_mask < 0.005) {
		discard;
	}

	float collapse_mask = mix(1.0, smoothstep(collapse_top - 0.015, collapse_top + 0.065, UV.y), step(0.001, collapse_top));
	if (collapse_mask < 0.005) {
		discard;
	}

	float fx = max(edge_fade, 0.001);
	float ex = smoothstep(0.0, fx, uv.x) * smoothstep(0.0, fx, 1.0 - uv.x);
	float fy_raw = (edge_fade_y >= 0.0) ? edge_fade_y : edge_fade;
	float ey = (fy_raw <= 0.0005) ? 1.0 : (smoothstep(0.0, fy_raw, uv.y) * smoothstep(0.0, fy_raw, 1.0 - uv.y));
	float border_mask = ex * ey;

	float view_mask = 1.0;
	if (grazing_fade > 0.01) {
		float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
		view_mask = mix(1.0, smoothstep(0.06, 0.34, ndv), grazing_fade);
	}

	vec3 tex_rgb = texture(vfx_tex, uv).rgb;
	float peak = max(tex_rgb.r, max(tex_rgb.g, tex_rgb.b));
	if (peak < 0.04) {
		discard;
	}

	// 略放宽阈值，使漆黑折线墨雷比表层电光更粗实、更具墨汁裹雷压迫感
	float ink_body = smoothstep(0.045, 0.24, peak);
	float final_alpha = clamp(ink_body * border_mask * view_mask * reveal_mask * collapse_mask * opacity_scale, 0.0, 0.96);
	if (final_alpha < 0.01) {
		discard;
	}

	// 漆黑玄墨主体 #030406，极外缘略带冷墨灰增强暗场轮廓读识
	vec3 pure_ink = vec3(0.012, 0.016, 0.024); // #030406
	vec3 ink_rim = vec3(0.065, 0.088, 0.118);
	float rim_w = 1.0 - smoothstep(0.14, 0.42, peak);
	ALBEDO = mix(pure_ink, ink_rim, rim_w * 0.45);
	ALPHA = final_alpha;
}
