shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 庭院真贴图三平面石材/泥土着色器：
// 直接复用项目 Albedo + Normal + Roughness 真实贴图，保留丰富古风石纹与低频风化色差，彻底告别素灰水泥积木感
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 base_tint : source_color = vec3(0.56, 0.58, 0.60);
uniform vec3 secondary_tint : source_color = vec3(0.42, 0.43, 0.41);
uniform float uv_scale = 0.52;
uniform float color_saturation : hint_range(0.0, 1.0) = 0.28;
uniform float contrast_compress : hint_range(0.05, 1.0) = 0.88;
uniform float luma_clamp : hint_range(0.35, 1.0) = 0.72;
uniform float roughness_min : hint_range(0.45, 0.98) = 0.66;
uniform float roughness_max : hint_range(0.50, 0.98) = 0.86;
uniform float specular_val : hint_range(0.0, 0.45) = 0.22;
uniform float normal_depth : hint_range(0.0, 1.6) = 1.05;
uniform float macro_scale = 0.42;
uniform float macro_blend : hint_range(0.0, 1.0) = 0.42;
uniform float base_ground_darken : hint_range(0.0, 0.6) = 0.24;
uniform float base_ground_y = 0.0;

varying vec3 w_pos;
varying vec3 w_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.05 + vec2(3.7, 5.1);
		a *= 0.5;
	}
	return v;
}

vec3 sample_triplanar_rgb(sampler2D tex, vec3 p, vec3 w) {
	vec3 cx = texture(tex, p.zy * uv_scale).rgb;
	vec3 cy = texture(tex, p.xz * uv_scale).rgb;
	vec3 cz = texture(tex, p.xy * uv_scale).rgb;
	return cx * w.x + cy * w.y + cz * w.z;
}

float sample_triplanar_r(sampler2D tex, vec3 p, vec3 w) {
	float cx = texture(tex, p.zy * uv_scale).r;
	float cy = texture(tex, p.xz * uv_scale).r;
	float cz = texture(tex, p.xy * uv_scale).r;
	return cx * w.x + cy * w.y + cz * w.z;
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 blend_w = pow(abs(w_nrm), vec3(4.0));
	blend_w /= max(blend_w.x + blend_w.y + blend_w.z, 0.0001);

	vec3 raw_col = sample_triplanar_rgb(albedo_tex, w_pos, blend_w);
	float luma = dot(raw_col, vec3(0.299, 0.587, 0.114));
	float clamped_luma = min(luma, luma_clamp) + max(luma - luma_clamp, 0.0) * 0.25;
	vec3 desat = mix(vec3(clamped_luma), raw_col * (clamped_luma / max(luma, 0.001)), color_saturation);
	vec3 textured = mix(vec3(0.42), desat, contrast_compress);

	// 低频大块风化色差与泥苔过渡
	float macro_a = fbm2(w_pos.xz * macro_scale + vec2(w_pos.y * 0.35, -w_pos.y * 0.20));
	float macro_b = fbm2(w_pos.xz * macro_scale * 2.2 + vec2(7.3, -4.1));
	float patina = clamp(smoothstep(0.26, 0.74, macro_a * 0.65 + macro_b * 0.35), 0.0, 1.0);
	vec3 tint_mix = mix(base_tint, secondary_tint, patina * macro_blend);

	// 底部轻度潮湿风化压暗
	float h_above = max(w_pos.y - base_ground_y, 0.0);
	float ground_ao = mix(1.0 - base_ground_darken, 1.0, smoothstep(0.0, 0.48, h_above));

	ALBEDO = clamp(textured * tint_mix * 1.95 * ground_ao, vec3(0.0), vec3(1.0));
	METALLIC = 0.0;

	float r_tex = sample_triplanar_r(rough_tex, w_pos, blend_w);
	ROUGHNESS = clamp(mix(roughness_min, roughness_max, clamp(r_tex * 0.72 + patina * 0.28, 0.0, 1.0)), 0.45, 0.98);
	SPECULAR = specular_val;

	NORMAL_MAP = sample_triplanar_rgb(normal_tex, w_pos, blend_w);
	NORMAL_MAP_DEPTH = normal_depth;
}
