shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 炽霜爆专属「轻盈透气高压白蒸汽涡」着色器（适配 vfx_mesh_vortex_column.glb）
// - 强制 Fresnel 视角柔边衰减 + DEPTH_TEXTURE 深度软化 + 顶部 40% 大范围羽化，彻底消灭锥桶硬轮廓
// - 压低峰值 ALPHA 至 0.35~0.56，保留柔和羽化透气空隙（隐约可见内部怪物），零 HDR 过曝泛白
// - 蒸汽主体：柔和湿润雾白 #DCE4EE -> 淡冷灰 #9EABB8；灼热橙红 #FF6A1A 仅克制透在 0%~22% 底端
// =============================================================================

uniform sampler2D flow_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D detail_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform float fade_out : hint_range(0.0, 1.0) = 0.0;
uniform float heat_intensity : hint_range(0.0, 1.0) = 0.85;
uniform float opacity_scale : hint_range(0.0, 1.0) = 0.52;
uniform float depth_softness : hint_range(0.05, 1.2) = 0.45;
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

	// 1. 强制视角边缘柔边衰减（彻底消灭左右硬边线）
	float fresnel_soft = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.8);

	// 2. DEPTH_TEXTURE 深度软化（消除与地面和敌身的硬交线）
	float depth_soft = compute_depth_soft(SCREEN_UV, -VERTEX.z, INV_PROJECTION_MATRIX, depth_softness);

	// 3. 顶部最后 40% 高度（0.60 -> 1.0）大范围平滑羽化渐隐入空气 + 底部柔和接地
	float bottom_lift = fade_out * 0.42;
	float bottom_fade = smoothstep(bottom_lift, bottom_lift + 0.18, v);
	float top_fade = 1.0 - smoothstep(0.60, 1.0, v);
	float cap_fade = bottom_fade * top_fade;

	// 4. 平滑湍流噪点（撕出柔和羽化的半透明透气空隙，不断腰也不糊成白板）
	vec2 uv_a = vec2(u * 2.0 + flow_time * 1.05 + v * 0.78 + seed_offset * 0.13, v * 1.75 - flow_time * 1.45);
	vec2 uv_b = vec2(u * 3.0 - flow_time * 0.65 + v * 1.25 - seed_offset * 0.17, v * 2.95 - flow_time * 2.05);
	float n_a = texture(flow_noise_tex, uv_a).r;
	float n_b = texture(detail_noise_tex, uv_b).r;
	float turb = smoothstep(0.14, 0.86, n_a * 0.60 + n_b * 0.40);
	// 保留轻盈透气空隙（0.16 ~ 1.0 连续过渡）
	float steam_wisp = mix(0.16, 1.0, turb);

	// 5. 柔和湿润雾白/淡冷灰（绝不强拉 HDR 过曝）；灼热橙红 #FF6A1A 仅克制透在 0%~22% 底端
	vec3 mist_gray = vec3(0.620, 0.671, 0.722);    // #9EABB8
	vec3 mist_white = vec3(0.863, 0.894, 0.933);   // #DCE4EE
	vec3 base_ember = vec3(1.000, 0.416, 0.102);   // #FF6A1A

	vec3 steam_col = mix(mist_gray, mist_white, smoothstep(0.24, 0.85, steam_wisp * 0.75 + v * 0.25));
	float heat_zone = (1.0 - smoothstep(0.04, 0.22 + (n_b - 0.5) * 0.04, v));
	vec3 final_rgb = mix(steam_col, base_ember, clamp(heat_zone * heat_intensity * 0.78, 0.0, 0.78));

	// 6. 峰值 ALPHA 严格压低至 0.35 ~ 0.56，平滑抽散
	float life_fade = 1.0 - smoothstep(0.22, 1.0, fade_out);
	float final_alpha = clamp(steam_wisp * fresnel_soft * depth_soft * cap_fade * life_fade * opacity_scale, 0.0, 0.54);
	if (final_alpha < 0.005) {
		discard;
	}
	ALBEDO = final_rgb;
	ALPHA = final_alpha;
}
