shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float pulse : hint_range(0.0, 2.0) = 0.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += noise2(p) * a;
		p = p * 2.05 + vec2(2.3, -1.7);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);

	// Slowly rotating Eastern Taiji Yin-Yang + Billowing Auspicious Cloud Sea (NO generic magic-circle spokes!)
	float rot = TIME * 0.48;
	float c = cos(rot);
	float s = sin(rot);
	vec2 rp = mat2(vec2(c, -s), vec2(s, c)) * p;
	float ang = atan(rp.y, rp.x);

	// 1. Central Sculpted Taiji Yin-Yang (太极阴阳鱼: Jade Emerald vs Liquid Gold!)
	float taiji_r = 0.44;
	float in_taiji = smoothstep(taiji_r + 0.015, taiji_r - 0.015, r);
	float d_top = length(rp - vec2(0.0, taiji_r * 0.5));
	float d_bot = length(rp - vec2(0.0, -taiji_r * 0.5));
	float side = smoothstep(-0.02, 0.02, rp.x);
	// Carve the iconic S-curve Yin-Yang boundary cleanly
	float yang_mask = side;
	yang_mask = mix(yang_mask, 1.0, smoothstep(taiji_r * 0.5 + 0.015, taiji_r * 0.5 - 0.015, d_top));
	yang_mask = mix(yang_mask, 0.0, smoothstep(taiji_r * 0.5 + 0.015, taiji_r * 0.5 - 0.015, d_bot));
	float s_border = exp(-abs(d_top - taiji_r * 0.5) * 32.0) * smoothstep(0.02, -0.02, rp.x)
		+ exp(-abs(d_bot - taiji_r * 0.5) * 32.0) * smoothstep(-0.02, 0.02, rp.x);
	s_border *= in_taiji;
	// Glowing opposing Yin & Yang Fish Eyes (太极鱼眼)
	float eye_yang = smoothstep(0.075, 0.055, d_top);
	float eye_yin = smoothstep(0.075, 0.055, d_bot);
	float taiji_rim = exp(-abs(r - taiji_r) * 34.0);

	// 2. Organic Scalloped Eastern Auspicious Cloud Scrolls (东方祥云卷纹浪, zero rigid spokes!)
	float cloud_lobe = 0.78 + 0.085 * sin(ang * 6.0 - TIME * 1.2) + 0.045 * cos(ang * 12.0 + TIME * 0.8);
	float cloud_band = exp(-abs(r - cloud_lobe) * 14.0);
	float cloud_edge = exp(-abs(r - cloud_lobe) * 42.0);
	float cloud_mist = fbm(vec2(ang * 2.2 + r * 3.8, r * 4.5 - TIME * 1.4));
	float inner_mist = smoothstep(0.95, 0.42, r) * smoothstep(0.36, 0.62, r) * pow(cloud_mist, 1.45);

	// 3. Twin Orbiting Dragon-Pearl Qi Ribbons chasing each other around the clouds (双龙戏珠气轨!)
	float pearl1 = exp(-length(rp - vec2(0.0, 0.68)) * 12.0);
	float pearl2 = exp(-length(rp - vec2(0.0, -0.68)) * 12.0);
	float trail_ang1 = mod(ang - 1.5708, 6.28318);
	float trail_ang2 = mod(ang + 1.5708, 6.28318);
	float ribbon1 = exp(-abs(r - 0.68) * 36.0) * smoothstep(2.6, 0.0, trail_ang1);
	float ribbon2 = exp(-abs(r - 0.68) * 36.0) * smoothstep(2.6, 0.0, trail_ang2);

	vec3 jade = vec3(0.08, 0.78, 0.56);
	vec3 deep_jade = vec3(0.03, 0.34, 0.28);
	vec3 gold = vec3(1.0, 0.74, 0.16);
	vec3 cloud_white = vec3(0.86, 0.96, 0.92);

	// Taiji core coloring: Yang = warm golden-jade, Yin = deep emerald jade, crisp opposing eyes!
	vec3 taiji_col = mix(deep_jade * 0.85, gold * 0.52, yang_mask) * in_taiji;
	taiji_col = mix(taiji_col, jade * 1.65, eye_yang);
	taiji_col = mix(taiji_col, gold * 1.85, eye_yin);

	vec3 col = taiji_col
		+ gold * (s_border * 1.25 + taiji_rim * 1.15 + cloud_edge * 0.95 + pearl1 * 2.2 + ribbon1 * 1.4)
		+ jade * (inner_mist * 0.85 + cloud_band * 0.75 + pearl2 * 2.0 + ribbon2 * 1.4)
		+ cloud_white * (cloud_band * cloud_mist * 0.75 + (pearl1 + pearl2) * 0.9);

	float alpha = clamp((in_taiji * 0.65 + s_border + taiji_rim + cloud_band * 0.75 + inner_mist * 0.55 + ribbon1 + ribbon2 + pearl1 + pearl2)
		* fade * smoothstep(1.0, 0.90, r), 0.0, 0.92);
	ALBEDO = col;
	EMISSION = col * (0.85 + pulse * 0.45) * fade;
	ALPHA = alpha;
}
