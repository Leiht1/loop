shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// =============================================================================
// 火 + 玄墨「焚墨横扫」视觉主角 B：低矮狂暴贴地黑炎浪（适配 vfx_mesh_shockwave_skirt.glb）
// - erosion_tex 平铺倍率硬锁 1.20（1.0 ~ 1.4），呈现大块连贯平滑翻涌的漆黑浓墨浪 + 宽厚炽橙金火舌
// - 强制 DEPTH_TEXTURE 软化 + Fresnel 视角柔边防硬轮廓，横推出去后大块平滑烧尽，绝不碎成沙点
// =============================================================================

uniform sampler2D erosion_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float opacity_scale : hint_range(0.0, 1.0) = 0.94;
uniform float depth_softness : hint_range(0.05, 1.0) = 0.24;
uniform float flow_time : hint_range(0.0, 10.0) = 0.0;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

float compute_depth_soft(vec2 screen_uv, float frag_view_z, mat4 inv_proj, float soft_dist) {
	float raw_d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 upos = inv_proj * vec4(screen_uv * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(abs(upos.w), 0.00001);
	return clamp(smoothstep(0.0, max(soft_dist, 0.05), scene_z - frag_view_z), 0.0, 1.0);
}

void fragment() {
	float u = UV.x;
	float v = clamp(UV.y, 0.0, 1.0);

	// 1. Fresnel 视角柔边 + DEPTH_TEXTURE 深度软化防硬轮廓
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float view_soft = pow(clamp(ndv, 0.0, 1.0), 1.45);
	if (view_soft <= 0.012) {
		discard;
	}
	float depth_soft = compute_depth_soft(SCREEN_UV, -VERTEX.z, INV_PROJECTION_MATRIX, depth_softness);

	// 2. 低倍率 1.20 平滑流体噪点（严格在 1.0 ~ 1.4 范围内，无缝极坐标采样，绝不碎成沙点）
	float ang = u * 6.2831853 + seed_offset * 0.27;
	vec2 dir2 = vec2(cos(ang), sin(ang));
	vec2 fluid_uv = vec2(0.5) + dir2 * (0.20 + v * 0.45) * 1.20 - dir2 * (flow_time * 0.26) + vec2(seed_offset * 0.09, -seed_offset * 0.07);
	float fluid = smoothstep(0.16, 0.84, texture(erosion_tex, fluid_uv).r);

	// 3. 大块连贯波浪外缘：随 dissolve_progress 平滑向内烧尽收拢
	float inner_fade = smoothstep(0.0, 0.14, v);
	float outer_reach = mix(0.98, 0.14, smoothstep(0.12, 1.0, dissolve_progress));
	float wave_edge = outer_reach + (fluid - 0.5) * 0.24;
	float outer_fade = 1.0 - smoothstep(wave_edge - 0.18, wave_edge, v);
	float wave_mask = inner_fade * outer_fade;
	if (wave_mask <= 0.006) {
		discard;
	}

	float life_fade = 1.0 - smoothstep(0.64, 1.0, dissolve_progress);
	if (life_fade <= 0.006) {
		discard;
	}

	// 4. 宽厚鲜亮的炽橙红 -> 熔金白滚烫火舌紧贴浪尖与侵蚀前沿
	float dist_to_crest = max(wave_edge - v, 0.0);
	float fire_band = 1.0 - smoothstep(0.06, 0.30, dist_to_crest);
	float core_bright = 1.0 - smoothstep(0.0, 0.12, dist_to_crest);

	vec3 deep_ink = vec3(0.016, 0.016, 0.024);     // #040406 实心漆黑浓墨浪
	vec3 blaze_red = vec3(1.000, 0.231, 0.000);    // #FF3B00 炽橙红
	vec3 bright_org = vec3(1.000, 0.584, 0.000);   // #FF9500 亮橙金
	vec3 molten_wht = vec3(1.000, 0.949, 0.698);   // #FFF2B2 熔金白

	vec3 fire_col = mix(blaze_red * 1.38, bright_org * 1.52, smoothstep(0.18, 0.68, fire_band));
	fire_col = mix(fire_col, molten_wht * 1.68, smoothstep(0.25, 0.88, core_bright));

	vec3 final_rgb = mix(deep_ink, fire_col, smoothstep(0.12, 0.68, fire_band));
	float body_alpha = mix(0.94, 0.90, fire_band);
	float final_alpha = clamp(body_alpha * wave_mask * life_fade * mix(0.45, 1.0, view_soft) * depth_soft * opacity_scale, 0.0, 0.95);
	if (final_alpha < 0.008) {
		discard;
	}
	ALBEDO = final_rgb;
	ALPHA = final_alpha;
}
