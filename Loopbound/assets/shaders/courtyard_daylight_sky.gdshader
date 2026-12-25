shader_type sky;

// 暖金晨曦 + 清透天青高空柔云中式山水天空（360° 柔和大气透视，逆光不过曝死白）
uniform vec3 zenith_color : source_color = vec3(0.16, 0.38, 0.62);     // 清透天青顶空
uniform vec3 mid_sky_color : source_color = vec3(0.40, 0.61, 0.78);    // 明朗中天青蓝
uniform vec3 horizon_color : source_color = vec3(0.84, 0.83, 0.77);    // 柔和晨雾地平线（压实逆光亮度）
uniform vec3 ground_color : source_color = vec3(0.56, 0.65, 0.74);     // 下半球云谷反光
uniform vec3 sun_dir = vec3(-0.62, 0.50, 0.60);
uniform vec3 sun_glow_color : source_color = vec3(0.98, 0.84, 0.64);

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

	// 1. 清透天青顶空 -> 中天浅青 -> 暖金米白晨曦地平线三段渐变
	float elev = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(horizon_color, mid_sky_color, smoothstep(0.0, 0.26, elev));
	col = mix(col, zenith_color, smoothstep(0.18, 0.78, elev));
	if (dir.y < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-dir.y * 3.0, 0.0, 1.0));
	}

	// 2. 肉眼清晰可见、疏朗舒展的高空柔云层（旋转梯度噪波零接缝，暖金受光边 + 凉天青云底）
	float s_dot = max(dot(dir, sdir), 0.0);
	if (dir.y > 0.01) {
		vec2 dome_uv = dir.xz / (dir.y + 0.28) * 0.55 + vec2(TIME * 0.003, -TIME * 0.0015);
		float c_broad = fbm(dome_uv * vec2(0.85, 1.35) + vec2(1.4, -2.2));
		float c_wisp = fbm(dome_uv * vec2(2.1, 1.15) + vec2(6.3, 3.8));
		float c_detail = fbm(dome_uv * 3.4 + vec2(-4.1, 5.2));
		float cloud_field = c_broad * 0.52 + c_wisp * 0.32 + c_detail * 0.16;
		float cloud_mask = smoothstep(0.36, 0.66, cloud_field);
		cloud_mask *= smoothstep(0.01, 0.10, dir.y) * smoothstep(0.95, 0.34, dir.y);

		// 云底凉天青灰，云顶与朝阳面暖金米白
		vec3 cloud_shadow = vec3(0.58, 0.70, 0.82);
		vec3 cloud_lit = mix(vec3(0.99, 0.95, 0.87), vec3(1.0, 0.90, 0.72), pow(s_dot, 1.8) * 0.70);
		vec3 cloud_col = mix(cloud_shadow, cloud_lit, smoothstep(0.28, 0.72, c_wisp * 0.6 + c_detail * 0.4));
		col = mix(col, cloud_col, cloud_mask * 0.82);
	}

	// 3. 暖金晨曦大气散射光晕（克制逆光晕染，避免朝南地平线过曝成惨白）
	float sun_haze = pow(s_dot, 3.6) * 0.13 + pow(s_dot, 22.0) * 0.10;
	col += sun_glow_color * sun_haze;

	COLOR = col;
}
