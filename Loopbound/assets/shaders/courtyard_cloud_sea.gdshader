shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// 绝壁悬崖外缘与山谷低速流动淡白云海（中庭范围内自动淡出不糊近景，远山如从云海探出）
uniform vec3 cloud_deep : source_color = vec3(0.62, 0.73, 0.82);
uniform vec3 cloud_crest : source_color = vec3(0.96, 0.94, 0.89);
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.88;
uniform float drift_speed = 0.014;
uniform float noise_scale = 0.024;
uniform float inner_clear_radius = 12.5;
uniform float inner_fade_width = 7.5;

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
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_p = world_pos.xz * noise_scale;
	vec2 flow_a = uv_p + vec2(TIME * drift_speed, TIME * drift_speed * 0.42);
	vec2 flow_b = uv_p * 1.85 + vec2(-TIME * drift_speed * 0.60, TIME * drift_speed * 0.78);

	float n1 = fbm(flow_a);
	float n2 = fbm(flow_b);
	float cloud = clamp(n1 * 0.62 + n2 * 0.38, 0.0, 1.0);
	float density = smoothstep(0.22, 0.74, cloud);

	// 庭院近景中庭中心自动镂空淡出，确保云海紧贴绝壁外缘而不遮糊近景石坪
	float dist = length(world_pos.xz);
	float inner_mask = smoothstep(inner_clear_radius, inner_clear_radius + inner_fade_width, dist);

	// 远边缘柔和消隐，杜绝矩形切边
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float outer_fade = smoothstep(1.0, 0.52, length(centered));

	float far_lift = smoothstep(22.0, 95.0, dist);
	vec3 col = mix(cloud_deep, cloud_crest, clamp(density * 0.80 + far_lift * 0.30, 0.0, 1.0));

	ALBEDO = col;
	ALPHA = clamp(inner_mask * outer_fade * mix(0.35, 1.0, density) * cloud_opacity, 0.0, 0.92);
}
