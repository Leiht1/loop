shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// 秘境悬崖外围多层流动云海与薄烟雾带（演武台内部完全清透不糊视野，外缘 360° 自然柔化包裹远山底座）
uniform vec3 cloud_deep : source_color = vec3(0.48, 0.56, 0.62);
uniform vec3 cloud_crest : source_color = vec3(0.80, 0.85, 0.88);
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.84;
uniform float drift_speed = 0.011;
uniform float noise_scale = 0.016;
uniform float inner_clear_radius = 27.5;
uniform float inner_fade_width = 16.0;
uniform float outer_fade_start = 0.55;
uniform float vertical_wave_amp = 0.45;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * value_noise(p);
		p = rot * p * 2.02 + vec2(3.7, -5.1);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wp.x * 0.025 + TIME * 0.35) * cos(wp.z * 0.022 - TIME * 0.28);
	VERTEX.y += w * vertical_wave_amp;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_p = world_pos.xz * noise_scale;
	vec2 flow_a = uv_p + vec2(TIME * drift_speed, TIME * drift_speed * 0.42);
	vec2 flow_b = uv_p * 1.85 + vec2(-TIME * drift_speed * 0.55, TIME * drift_speed * 0.72);
	vec2 flow_c = uv_p * 0.58 + vec2(TIME * drift_speed * 0.35, -TIME * drift_speed * 0.28);

	float n1 = fbm(flow_a);
	float n2 = fbm(flow_b);
	float n3 = fbm(flow_c);
	float cloud = clamp(n1 * 0.48 + n2 * 0.28 + n3 * 0.24, 0.0, 1.0);
	float density = smoothstep(0.24, 0.78, cloud);
	float billow = smoothstep(0.32, 0.82, n1 * 0.65 + n2 * 0.35);

	// 演武台可战斗区内部完全镂空清透，绝不遮糊台面内战斗视野
	float dist = length(world_pos.xz);
	float inner_mask = smoothstep(inner_clear_radius, inner_clear_radius + inner_fade_width, dist);

	// 外圈径向柔和淡出，杜绝任何几何切边
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float outer_fade = smoothstep(1.0, outer_fade_start, length(centered));

	float far_lift = smoothstep(42.0, 210.0, dist);
	vec3 col = mix(cloud_deep, cloud_crest, clamp(billow * 0.85 + far_lift * 0.24, 0.0, 1.0));

	ALBEDO = col;
	ALPHA = clamp(inner_mask * outer_fade * mix(0.22, 1.0, density) * cloud_opacity, 0.0, 0.92);
}
