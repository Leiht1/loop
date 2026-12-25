shader_type sky;

// 秘境通天古演武台 3 档电影感天色着色器（支持主色+对比色冷暖分层、天际线穿云微光与厚重风暴云层次）
uniform vec3 zenith_color : source_color = vec3(0.12, 0.28, 0.42);
uniform vec3 mid_sky_color : source_color = vec3(0.28, 0.48, 0.56);
uniform vec3 horizon_color : source_color = vec3(0.62, 0.76, 0.78);
uniform vec3 ground_color : source_color = vec3(0.32, 0.44, 0.50);
uniform vec3 sun_dir = vec3(-0.56, 0.44, 0.70);
uniform vec3 sun_glow_color : source_color = vec3(0.98, 0.91, 0.78);
uniform float sun_glow_strength : hint_range(0.0, 1.8) = 0.32;

// 远空天际线穿云微光（第 5 关绝顶玄青雷云在远空透出一线克制苍银/淡金光带）
uniform vec3 horizon_rim_glow_color : source_color = vec3(0.90, 0.84, 0.68);
uniform float horizon_rim_strength : hint_range(0.0, 1.2) = 0.0;

uniform vec3 cloud_shadow_color : source_color = vec3(0.26, 0.39, 0.48);
uniform vec3 cloud_lit_color : source_color = vec3(0.86, 0.89, 0.88);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.54;
uniform float cloud_density : hint_range(0.0, 1.0) = 0.78;
uniform float cloud_contrast : hint_range(0.5, 2.2) = 1.15;
uniform float cloud_speed : hint_range(0.0, 0.05) = 0.004;

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy) * 2.0 - 1.0;
}

float grad_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(hash22(i + vec2(0.0, 0.0)), f - vec2(0.0, 0.0));
	float b = dot(hash22(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
	float c = dot(hash22(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
	float d = dot(hash22(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) * 0.5 + 0.5;
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * grad_noise(p);
		p = rot * p * 2.02 + vec2(4.1, 6.7);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sdir = normalize(sun_dir);

	float elev = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(horizon_color, mid_sky_color, smoothstep(0.0, 0.24, elev));
	col = mix(col, zenith_color, smoothstep(0.16, 0.76, elev));
	if (dir.y < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-dir.y * 2.6, 0.0, 1.0));
	}

	// 天际线远空穿云微光带（紧贴低空 0.0 ~ 0.14 仰角）
	if (horizon_rim_strength > 0.001) {
		float band = exp(-pow((dir.y - 0.035) * 14.0, 2.0));
		float az_var = 0.55 + 0.45 * fbm(dir.xz * 2.4 + vec2(1.2, -0.8));
		col += horizon_rim_glow_color * band * az_var * horizon_rim_strength;
	}

	float s_dot = max(dot(dir, sdir), 0.0);
	if (dir.y > 0.004) {
		vec2 dome_uv = dir.xz / (dir.y + 0.30) * 0.52 + vec2(TIME * cloud_speed, -TIME * cloud_speed * 0.45);
		float c_broad = fbm(dome_uv * vec2(0.82, 1.28) + vec2(1.7, -2.5));
		float c_wisp = fbm(dome_uv * vec2(1.95, 1.12) + vec2(6.1, 3.4));
		float c_detail = fbm(dome_uv * 3.2 + vec2(-3.8, 4.9));
		float cloud_field = c_broad * 0.52 + c_wisp * 0.32 + c_detail * 0.16;

		float thresh_low = mix(0.56, 0.16, cloud_coverage);
		float thresh_high = thresh_low + 0.30;
		float cloud_mask = smoothstep(thresh_low, thresh_high, cloud_field);
		cloud_mask *= smoothstep(0.004, 0.085, dir.y) * smoothstep(0.98, 0.22, dir.y);

		// 强化云层明暗雕塑对比，区分深厚云底与受光云脊
		float raw_lit = clamp(c_wisp * 0.56 + c_detail * 0.44, 0.0, 1.0);
		float lit_factor = smoothstep(0.24, 0.76, pow(raw_lit, cloud_contrast));
		vec3 lit_tinted = mix(cloud_lit_color, sun_glow_color, pow(s_dot, 2.0) * 0.48);
		vec3 cloud_col = mix(cloud_shadow_color, lit_tinted, lit_factor);
		col = mix(col, cloud_col, cloud_mask * cloud_density);
	}

	float sun_haze = pow(s_dot, 3.0) * 0.24 + pow(s_dot, 14.0) * 0.16;
	col += sun_glow_color * sun_haze * sun_glow_strength;

	COLOR = col;
}
