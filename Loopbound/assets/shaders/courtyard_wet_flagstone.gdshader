shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 庭院青石板与台阶踏面：分层微反光（踩踏磨损凸面 0.48~0.64 接晨光掠射微光，砖缝/积灰 0.85~0.95 哑光）
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 cold_tint : source_color = vec3(0.45, 0.49, 0.53);
uniform float uv_scale = 1.25;
uniform float worn_rough_min = 0.48;
uniform float worn_rough_max = 0.64;
uniform float seam_rough_max = 0.92;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += amp * value_noise(p);
		p = rot * p * 2.03 + vec2(2.1, 4.7);
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 tex_col = texture(albedo_tex, uv).rgb;
	float luma = dot(tex_col, vec3(0.299, 0.587, 0.114));
	vec3 cold_stone = mix(vec3(luma), tex_col, 0.14) * cold_tint * 1.48;

	// 低频大块踩踏磨损/风化色差变化（中轴与步行区域微磨亮，边角积灰哑光）
	float p_noise = fbm(world_pos.xz * 0.30 + vec2(3.1, 7.4));
	float wear_zone = smoothstep(0.36, 0.72, p_noise);

	float r_tex = texture(rough_tex, uv).r;
	// 砖缝/凹陷处高粗糙度保持哑光，踩踏凸面带柔和微反光
	float seam_mask = smoothstep(0.56, 0.86, r_tex);
	float polished_face = (1.0 - seam_mask) * wear_zone;

	// 低频明暗与冷暖微差（磨损面略偏冷灰亮，积灰缝微暖暗）
	vec3 dust_tint = cold_stone * vec3(0.86, 0.85, 0.82);
	ALBEDO = mix(cold_stone, dust_tint, seam_mask * 0.45) * mix(0.92, 1.08, wear_zone);

	float worn_r = mix(worn_rough_min, worn_rough_max, r_tex);
	ROUGHNESS = clamp(mix(worn_r, seam_rough_max, clamp(seam_mask + (1.0 - wear_zone) * 0.45, 0.0, 1.0)), 0.46, 0.95);
	SPECULAR = mix(0.20, 0.40, polished_face);

	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = mix(1.15, 0.82, polished_face);
}
