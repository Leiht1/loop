shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 3D 外翻立体气浪裙摆着色器（适配 vfx_mesh_shockwave_skirt.glb）
// - skirt_mode = 0：炽霜爆滚白高压蒸汽裙摆（内缘前 0.2s 带短促炽橙闪光，高速旋转）
// - skirt_mode = 1：寒江雪丝滑水墨霜浪（tex_ink_marble_flow 极低平铺 0.52 + tex_slam_ink_splash_gray 羽化，绝无细密条纹）
// =============================================================================

uniform int skirt_mode : hint_range(0, 1) = 0;

uniform sampler2D ring_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D erosion_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D ink_marble_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D ink_splash_tex : repeat_disable, filter_linear_mipmap;

uniform float luma_floor : hint_range(0.02, 0.14) = 0.045;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float heat_flash : hint_range(0.0, 1.0) = 0.0;
uniform float opacity_scale : hint_range(0.0, 1.0) = 0.88;
uniform float flow_time : hint_range(0.0, 10.0) = 0.0;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

void fragment() {
	float u = UV.x;
	float v = clamp(UV.y, 0.0, 1.0);

	// 沿圆周无缝极坐标还原（炽霜爆时随 flow_time 旋转）
	float rot_phase = (skirt_mode == 0) ? (flow_time * 1.45) : (flow_time * 0.25);
	float ang = u * 6.2831853 + seed_offset * 0.37 + rot_phase;
	vec2 dir2 = vec2(cos(ang), sin(ang));

	vec2 turb_uv1 = dir2 * (1.15 + v * 1.35) - dir2 * (flow_time * 0.28) + vec2(0.5 + seed_offset * 0.11);
	vec2 turb_uv2 = dir2 * (2.10 + v * 1.80) + vec2(-flow_time * 0.16, flow_time * 0.18);
	float turb1 = texture(erosion_tex, turb_uv1).r;
	float turb2 = texture(erosion_tex, turb_uv2).r;
	float erosion = turb1 * 0.65 + turb2 * 0.35;

	float inner_fade = smoothstep(0.0, 0.14, v);
	float outer_fade = 1.0 - smoothstep(0.68, 1.0, v + (erosion - 0.5) * 0.14);
	float edge_mask = inner_fade * outer_fade;
	if (edge_mask <= 0.005) {
		discard;
	}

	vec3 final_rgb;
	float final_alpha;

	if (skirt_mode == 0) {
		// 炽霜爆滚白高压蒸汽气浪：内圈中心略微调轻防聚成死白，内缘前 0.2s 短促炽橙余温，整体柔和透气
		float center_soft = smoothstep(0.02, 0.30, v);
		float sample_r = clamp(0.11 + v * 0.35 + (erosion - 0.5) * 0.035, 0.04, 0.475);
		vec2 disk_uv = vec2(0.5) + dir2 * sample_r;
		float raw = texture(ring_tex, disk_uv).r;
		float luma = smoothstep(luma_floor, 0.88, raw);
		float body_luma = max(luma, smoothstep(0.28, 0.80, erosion) * 0.45);

		float diss_t = dissolve_progress * 1.18;
		float diss_mask = smoothstep(diss_t - 0.22, diss_t + 0.18, erosion * 0.58 + body_luma * 0.42);
		if (diss_mask <= 0.005) {
			discard;
		}

		vec3 cool_shadow = vec3(0.620, 0.671, 0.722);  // #9EABB8
		vec3 steam_white = vec3(0.863, 0.894, 0.933);  // #DCE4EE
		vec3 inner_fire = vec3(1.000, 0.416, 0.102);   // #FF6A1A
		vec3 base_steam = mix(cool_shadow, steam_white, smoothstep(0.18, 0.84, body_luma * 0.70 + erosion * 0.30));
		float inner_band = 1.0 - smoothstep(0.06, 0.38, v);
		float heat_w = clamp(inner_band * heat_flash * 0.72, 0.0, 0.72);
		final_rgb = mix(base_steam, inner_fire, heat_w);
		final_alpha = clamp(pow(body_luma, 0.85) * edge_mask * center_soft * diss_mask * opacity_scale, 0.0, 0.58);
	} else {
		// 寒江雪丝滑水墨霜浪：极低平铺倍率 (0.52) 采样 ink_marble_tex + ink_splash_tex 羽化，只出大块丝滑黑白水墨晕染
		float static_ang = u * 6.2831853 + seed_offset * 0.29;
		vec2 sdir = vec2(cos(static_ang), sin(static_ang));
		vec2 splash_uv = vec2(0.5) + sdir * clamp(0.10 + v * 0.36, 0.04, 0.475);
		float splash_luma = smoothstep(luma_floor, 0.82, texture(ink_splash_tex, splash_uv).r);
		float ring_luma = smoothstep(luma_floor, 0.84, texture(ring_tex, splash_uv).r);
		float shape_mask = clamp(max(splash_luma, ring_luma * 0.72), 0.0, 1.0);

		// 极低平铺倍率 0.52：彻底消除细密条纹，只呈现大块丝滑黑白晕染
		vec2 low_marble_uv = vec2(0.5) + sdir * (0.14 + v * 0.38) * 0.52 + vec2(seed_offset * 0.07, -seed_offset * 0.05);
		float marble = texture(ink_marble_tex, low_marble_uv).r;
		float broad_ink = smoothstep(0.28, 0.76, marble * 0.78 + (1.0 - v) * 0.22);

		vec3 deep_ink = vec3(0.020, 0.025, 0.035);
		vec3 smoke_gray = vec3(0.36, 0.40, 0.46);
		vec3 frost_white = vec3(0.92, 0.96, 0.99);
		// 内圈大块浓墨、中段丝滑烟灰过渡、外缘柔和霜白水晕（ALBEDO 与 ALPHA 彻底解耦）
		vec3 ink_col = mix(deep_ink, smoke_gray, smoothstep(0.25, 0.65, broad_ink));
		final_rgb = mix(ink_col, frost_white, smoothstep(0.58, 0.92, broad_ink * 0.65 + v * 0.45));

		float diss_t = dissolve_progress * 1.15;
		float diss_mask = smoothstep(diss_t - 0.24, diss_t + 0.20, shape_mask * 0.60 + turb1 * 0.40);
		if (diss_mask <= 0.005) {
			discard;
		}
		final_alpha = clamp(smoothstep(0.05, 0.58, shape_mask) * edge_mask * diss_mask * opacity_scale, 0.0, 0.84);
	}

	if (final_alpha < 0.008) {
		discard;
	}
	ALBEDO = final_rgb;
	ALPHA = final_alpha;
}
