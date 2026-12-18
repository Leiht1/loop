shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 屏幕空间空气折射震荡冲击波着色器（彻底取代粗硬几何发光圆环）：
// - 贴在低矮扁球壳网格上，波峰窄带对 SCREEN_UV 施加 0.022 ~ 0.036 清晰空气折射扭曲（随时间平滑衰减至 0）
// - 仅叠加极微弱透明冷白玻璃边缘高光（alpha <= 0.14），推过石板地/角色/怪物产生真实空气震荡波纹

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float refraction_strength : hint_range(0.0, 0.06) = 0.030;
uniform float wave_radius : hint_range(0.50, 0.94) = 0.84;
uniform float wave_width : hint_range(0.03, 0.24) = 0.115;
uniform float glass_rim_alpha : hint_range(0.0, 0.14) = 0.11;

void vertex() {
	// 轻微朝相机与法向正偏置，杜绝贴地边缘与地面/Decal 发生深度裁剪或 Z-Fighting
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_cam_vec = CAMERA_POSITION_WORLD - world_pos;
	float cam_dist = length(to_cam_vec);
	if (cam_dist > 0.001) {
		world_pos += (to_cam_vec / cam_dist) * 0.08 + vec3(0.0, 0.025, 0.0);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world_pos, 1.0)).xyz;
	}
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	if (r > 0.995 || r < 0.001) {
		discard;
	}

	float fade = clamp(1.0 - progress, 0.0, 1.0);
	// 起爆 0.06 内迅速抬升，随后平滑衰减至 0
	float env = smoothstep(0.0, 0.08, progress) * pow(fade, 1.35);
	if (env < 0.004) {
		discard;
	}

	vec2 dir2 = p / r;
	float ang_u = atan(p.y, p.x) / 6.2831853 + 0.5;
	float turb = texture(noise_tex, vec2(ang_u * 6.0, r * 2.2 - progress * 2.4)).r - 0.5;

	// 窄带波峰轮廓（微带径向空气湍流，不呈死板几何圆）
	float r_dist = r - (wave_radius + turb * 0.026);
	float norm_d = r_dist / max(wave_width, 0.02);
	float gauss = exp(-norm_d * norm_d);
	if (gauss < 0.012) {
		discard;
	}

	// 将局部 XZ 径向方向投影至视图 XY 平面，驱动与视角匹配的真实屏幕空间空气折射方向
	vec3 local_radial = vec3(dir2.x, 0.16, dir2.y);
	vec3 world_radial = (MODEL_MATRIX * vec4(local_radial, 0.0)).xyz;
	vec3 view_radial = normalize((VIEW_MATRIX * vec4(world_radial, 0.0)).xyz);
	vec2 scr_dir = view_radial.xy;
	float scr_len = length(scr_dir);
	scr_dir = (scr_len > 0.001) ? (scr_dir / scr_len) : dir2;

	// 一阶导数型波前折射（前沿压缩、后沿拉伸）+ 中心正向外推，增强镜头震荡通透感
	float wave_slope = -norm_d * gauss * 1.45 + gauss * 0.35;
	float cur_strength = clamp(refraction_strength, 0.0, 0.036) * env;
	vec2 uv_offset = scr_dir * (wave_slope * cur_strength);
	// 叠加轻微二次波纹尾震
	float ripple_n = (texture(noise_tex, vec2(ang_u * 12.0 + 0.31, r * 5.0 - progress * 4.5)).r - 0.5);
	uv_offset += scr_dir * (ripple_n * cur_strength * 0.22 * gauss);

	vec2 refract_uv = clamp(SCREEN_UV + uv_offset, vec2(0.002), vec2(0.998));
	vec3 refracted_bg = texture(SCREEN_TEXTURE, refract_uv).rgb;

	// 极微弱透明冷白玻璃边缘高光（严格限制 <= 0.14，绝不形成发光圈）
	float sharp_crest = exp(-pow((r_dist - wave_width * 0.18) / max(wave_width * 0.32, 0.01), 2.0));
	float rim_w = clamp(sharp_crest * clamp(glass_rim_alpha, 0.0, 0.14) * env, 0.0, 0.14);
	vec3 glass_tint = vec3(0.84, 0.94, 1.0);
	vec3 final_rgb = mix(refracted_bg, refracted_bg * 1.06 + glass_tint * 0.32, rim_w);

	float outer_fade = 1.0 - smoothstep(0.93, 0.995, r);
	float alpha = clamp(smoothstep(0.02, 0.38, gauss) * outer_fade * smoothstep(0.0, 0.08, env), 0.0, 1.0);
	if (alpha < 0.005) {
		discard;
	}

	ALBEDO = final_rgb;
	ALPHA = alpha;
}
