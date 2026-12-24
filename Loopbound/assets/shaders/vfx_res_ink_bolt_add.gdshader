shader_type spatial;
render_mode blend_add, unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// =============================================================================
// 雷 + 玄墨「墨雷劫」双层玄墨天雷表层：锐利刺眼纯白电芯 + 冰冷电光蓝外辉（blend_add，零紫零橙）
// - 与底层漆黑折线墨雷 100% 同步贴图与劈落/闪烁/熄灭参数，撕出极强黑白电对比
// =============================================================================

uniform sampler2D vfx_tex : repeat_disable, filter_linear_mipmap;

uniform float reveal_top_to_bottom : hint_range(0.0, 1.2) = 1.0;
uniform float collapse_top : hint_range(0.0, 1.2) = 0.0;
uniform float intensity_scale : hint_range(0.0, 3.0) = 1.35;
uniform float opacity_scale : hint_range(0.0, 1.2) = 0.96;
uniform vec2 uv_flip = vec2(1.0, 1.0);
uniform float edge_fade : hint_range(0.0, 0.25) = 0.04;
uniform float edge_fade_y : hint_range(-1.0, 0.25) = 0.0;
uniform float grazing_fade : hint_range(0.0, 1.0) = 0.85;

void fragment() {
	if (intensity_scale <= 0.002 || opacity_scale <= 0.002) {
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
		view_mask = mix(1.0, smoothstep(0.08, 0.36, ndv), grazing_fade);
	}

	vec3 tex_rgb = texture(vfx_tex, uv).rgb;
	float peak = max(tex_rgb.r, max(tex_rgb.g, tex_rgb.b));
	float luma = dot(tex_rgb, vec3(0.299, 0.587, 0.114));
	if (peak < 0.10) {
		discard;
	}

	// 收紧至极锐利细电芯，完整露出底层漆黑墨雷的厚实外廓
	float sharp_e = clamp((max(luma * 1.12, peak * 0.92) - 0.14) / 0.86, 0.0, 1.0);
	float elec_alpha = pow(sharp_e, 1.25) * border_mask * view_mask * reveal_mask * collapse_mask * opacity_scale;
	if (elec_alpha < 0.012) {
		discard;
	}

	vec3 cold_elec_blue = vec3(0.220, 0.720, 1.000); // 冰冷电光蓝（严格零紫零橙）
	vec3 pure_white = vec3(1.000, 1.000, 1.000);
	float core_t = smoothstep(0.46, 0.84, sharp_e);
	vec3 col = mix(cold_elec_blue, pure_white, core_t);
	// 严防偏紫
	col.r = min(col.r, mix(col.g, 1.0, core_t));

	float hdr = mix(1.25, 2.45, core_t) * intensity_scale;
	ALBEDO = col * hdr;
	ALPHA = clamp(elec_alpha, 0.0, 0.98);
}
