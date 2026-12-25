shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.078, 0.125, 0.204);   // #142034 天顶深靛蓝灰
uniform vec3 horizon_color : source_color = vec3(0.290, 0.388, 0.494);  // #4A637E 地平线亮冷银雾蓝
uniform vec3 ground_color : source_color = vec3(0.095, 0.145, 0.215);
uniform vec3 moon_dir = vec3(-0.32, 0.34, -0.88);
uniform float moon_radius = 0.044;
uniform vec3 moon_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float star_density = 0.9965;

float hash31(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy) * 2.0 - 1.0;
}

// 平滑 2D 梯度噪波（彻底消除轴对齐方格/直线接缝与色带）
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
		p = rot * p * 2.03 + vec2(3.1, 7.4);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 mdir = normalize(moon_dir);

	// 1. 电影级月夜薄暮天空渐变（天顶深靛蓝灰 -> 地平线亮冷银雾蓝）
	float elev = clamp(dir.y, 0.0, 1.0);
	float horizon_mix = pow(1.0 - elev, 2.35);
	vec3 col = mix(zenith_color, horizon_color, horizon_mix);
	if (dir.y < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-dir.y * 3.5, 0.0, 1.0));
	}

	// 2. 低频缓慢流动柔和薄云层（基于球面穹顶投影，杜绝接缝与直角色带）
	float cloud_density = 0.0;
	if (dir.y > 0.01) {
		vec2 dome_uv = dir.xz / (dir.y + 0.35) * 0.85 + vec2(TIME * 0.004, -TIME * 0.002);
		float c1 = fbm(dome_uv);
		float c2 = fbm(dome_uv * 1.95 + vec2(5.3, -3.7));
		cloud_density = smoothstep(0.44, 0.78, c1 * 0.65 + c2 * 0.35) * smoothstep(0.01, 0.18, dir.y);
	}

	// 3. 北门左上方冷银白满月（带月海暗纹与柔和双层月晕，轻隐于薄云之间）
	float m_dot = dot(dir, mdir);
	float m_angle = acos(clamp(m_dot, -1.0, 1.0));

	float halo_wide = exp(-m_angle * 4.8) * 0.34;
	float halo_tight = exp(-m_angle * 18.0) * 0.54;
	col += moon_color * (halo_wide + halo_tight) * (0.65 + 0.45 * cloud_density);

	float moon_disc = smoothstep(moon_radius * 1.06, moon_radius * 0.90, m_angle);
	if (moon_disc > 0.001) {
		vec3 m_right = normalize(cross(vec3(0.0, 1.0, 0.0), mdir));
		vec3 m_up = cross(mdir, m_right);
		vec2 m_uv = vec2(dot(dir - mdir, m_right), dot(dir - mdir, m_up)) / moon_radius;
		float maria = fbm(m_uv * 3.2 + vec2(2.4, 1.1));
		float limb = smoothstep(1.0, 0.35, length(m_uv));
		vec3 m_surf = moon_color * mix(0.76, 1.15, smoothstep(0.32, 0.72, maria)) * (0.85 + 0.15 * limb);
		float cloud_veil = 1.0 - cloud_density * 0.20;
		col = mix(col, m_surf * 1.60 * cloud_veil, moon_disc);
	}

	// 叠加被月光照亮的冷银蓝薄云层次
	vec3 cloud_col = mix(vec3(0.18, 0.27, 0.39), vec3(0.52, 0.65, 0.80), clamp(halo_wide * 2.2 + 0.30, 0.0, 1.0));
	col = mix(col, cloud_col, cloud_density * 0.46);

	// 4. 上半球稀疏克制的冷白细星点（月亮强晕与云层遮挡处自然淡出）
	if (dir.y > 0.10) {
		vec3 star_grid = floor(dir * 210.0);
		float rnd = hash31(star_grid);
		if (rnd > star_density) {
			vec3 cell_center = normalize(star_grid + vec3(0.5));
			float d_star = length(dir - cell_center) * 210.0;
			float twinkle = 0.72 + 0.28 * sin(TIME * 1.8 + rnd * 90.0);
			float star_mag = smoothstep(0.42, 0.05, d_star) * smoothstep(star_density, 1.0, rnd) * twinkle;
			float moon_suppress = smoothstep(0.14, 0.38, m_angle);
			float cloud_suppress = 1.0 - clamp(cloud_density * 1.4, 0.0, 1.0);
			float elev_fade = smoothstep(0.10, 0.28, dir.y);
			col += vec3(0.84, 0.91, 1.0) * star_mag * 1.15 * moon_suppress * cloud_suppress * elev_fade;
		}
	}

	COLOR = col;
}
