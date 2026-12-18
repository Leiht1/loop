shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 贴地柔和半透明暖灰石尘气浪着色器（纯 blend_mix，禁止 pow 提亮透明度、禁止 HDR 自发光或 blend_add）：
// - 使用低饱和暖灰石尘 #9A958E，峰值透明度严格压低至 0.24 ~ 0.34，绝不遮盖爆心熔岩地裂
// - 强制 UV 径向双端羽化（外缘 smoothstep(0.49, 0.32, d) 归零于网格边界内 + 内核 smoothstep(0.10, 0.24, d) 镂空）

uniform sampler2D torn_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float peak_alpha : hint_range(0.10, 0.34) = 0.30;
uniform vec3 dust_color : source_color = vec3(0.604, 0.584, 0.557);        // #9A958E 低饱和暖灰石尘
uniform vec3 dust_shadow_color : source_color = vec3(0.471, 0.451, 0.427); // #78736D 贴地柔和暗尘阴影
uniform float dark_rim_strength : hint_range(0.0, 1.0) = 0.28;

void vertex() {
	// 轻微抬离地面与朝向偏置，避免与地面 Decal 发生 Z-Fighting
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_cam_vec = CAMERA_POSITION_WORLD - world_pos;
	float cam_dist = length(to_cam_vec);
	if (cam_dist > 0.001) {
		world_pos += (to_cam_vec / cam_dist) * 0.05 + vec3(0.0, 0.02, 0.0);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world_pos, 1.0)).xyz;
	}
}

void fragment() {
	// 基于 UV 距中心点距离 d 的严格双端柔边羽化遮罩（外缘在 d=0.49 前必定归零，杜绝任何硬圆边）
	vec2 delta = UV - vec2(0.5);
	float d = length(delta);
	float outer_mask = smoothstep(0.49, 0.32, d);
	float inner_mask = smoothstep(0.10, 0.24, d);
	float radial_mask = outer_mask * inner_mask;
	if (radial_mask <= 0.001) {
		discard;
	}

	float ang_u = atan(delta.y, delta.x) / 6.2831853 + 0.5;
	float wind_n = texture(noise_tex, vec2(ang_u * 4.5, d * 4.0 - progress * 2.2)).r;

	// 随吹散推进施加轻微径向风痕扰动，呈现自然贴地尘浪丝缕
	vec2 dir2 = (d > 0.001) ? (delta / d) : vec2(1.0, 0.0);
	vec2 sample_uv = vec2(0.5) + delta * mix(1.02, 0.94, progress) - dir2 * ((wind_n - 0.5) * 0.026);
	if (sample_uv.x < 0.004 || sample_uv.x > 0.996 || sample_uv.y < 0.004 || sample_uv.y > 0.996) {
		discard;
	}

	// 直接取贴图柔和灰度/Alpha 乘以双端柔边遮罩，严禁 pow() 拉伸透明度
	vec4 tex_rgba = texture(torn_tex, sample_uv);
	float tex_luma = dot(tex_rgba.rgb, vec3(0.299, 0.587, 0.114));
	float raw_dust = clamp(tex_rgba.a * tex_luma, 0.0, 1.0);
	if (raw_dust < 0.008) {
		discard;
	}

	// 后半程按风纹自然吹散消退
	float erode_t = smoothstep(0.42, 1.0, progress) * 0.92;
	float erode_field = raw_dust * 0.58 + wind_n * 0.46;
	float erode_mask = smoothstep(erode_t - 0.16, erode_t + 0.22, erode_field);

	float fade_env = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.54, 1.0, progress));
	float clamped_peak = clamp(peak_alpha, 0.10, 0.34);
	float final_alpha = raw_dust * radial_mask * erode_mask * fade_env * clamped_peak;
	if (final_alpha < 0.004) {
		discard;
	}

	// 低饱和暖灰石尘 #9A958E 为上限，配合微弱背风暗尘层次，绝不发白过曝
	float shade_t = clamp(raw_dust * 0.65 + wind_n * 0.35, 0.0, 1.0);
	vec3 dust_rgb = mix(dust_shadow_color, dust_color, mix(1.0 - dark_rim_strength, 1.0, shade_t));

	ALBEDO = dust_rgb * COLOR.rgb;
	ALPHA = final_alpha;
}
