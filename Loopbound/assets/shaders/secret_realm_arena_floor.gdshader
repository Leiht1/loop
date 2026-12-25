shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 秘境大尺度古演武台青石板（中心素、外圈丰）：
// - 中央交战区保持低饱和中灰青石板 + 细腻冷暖石块微差（最利火/雷/冰与黑白水墨读图）
// - 同心古阵纹采用风化暗古铜/旧青金微弱金属光泽，斜阳下内敛泛光、绝无刺眼自发光
// - 外圈自然混入暗苔青绿与风化微赭石色过渡，衔接周边崖石、残栏与松树
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 stone_cool_tint : source_color = vec3(0.39, 0.44, 0.49);
uniform vec3 stone_warm_tint : source_color = vec3(0.45, 0.45, 0.43);
uniform vec3 stone_dust_tint : source_color = vec3(0.32, 0.34, 0.36);
uniform vec3 bronze_inlay_tint : source_color = vec3(0.48, 0.42, 0.29);
uniform vec3 outer_moss_tint : source_color = vec3(0.24, 0.32, 0.24);
uniform vec3 outer_ochre_tint : source_color = vec3(0.40, 0.34, 0.27);

uniform float world_uv_scale = 0.24;
uniform float worn_rough_min : hint_range(0.45, 0.75) = 0.52;
uniform float worn_rough_max : hint_range(0.55, 0.85) = 0.68;
uniform float seam_rough_max : hint_range(0.80, 0.98) = 0.92;
uniform float arena_radius = 27.0;

varying vec3 w_pos;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.02 + vec2(3.7, -5.1);
		a *= 0.5;
	}
	return v;
}

float ring_groove(float r, float target_r, float half_w) {
	return 1.0 - smoothstep(half_w * 0.42, half_w, abs(r - target_r));
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_a = w_pos.xz * world_uv_scale;
	vec2 uv_b = (mat2(vec2(0.866, -0.5), vec2(0.5, 0.866)) * w_pos.xz) * (world_uv_scale * 0.56) + vec2(11.3, 7.1);

	vec3 alb_a = texture(albedo_tex, uv_a).rgb;
	vec3 alb_b = texture(albedo_tex, uv_b).rgb;
	float macro_mix = smoothstep(0.28, 0.72, fbm(w_pos.xz * 0.065 + vec2(2.3, -4.1)));
	vec3 raw_alb = mix(alb_a, alb_b, macro_mix * 0.24);

	float luma = dot(raw_alb, vec3(0.299, 0.587, 0.114));
	float comp_luma = mix(0.46, clamp(luma, 0.14, 0.86), 0.86);
	vec3 desat = mix(vec3(comp_luma), raw_alb * (comp_luma / max(luma, 0.001)), 0.22);

	// 细腻的低频石块冷暖色差（打破大片单调灰块）
	float temp_noise = fbm(w_pos.xz * 0.16 + vec2(9.4, -3.7));
	vec3 stone_tint = mix(stone_cool_tint, stone_warm_tint, smoothstep(0.30, 0.72, temp_noise));
	vec3 base_stone = desat * stone_tint * 2.06;

	float r_tex = mix(texture(rough_tex, uv_a).r, texture(rough_tex, uv_b).r, macro_mix * 0.22);
	float seam_mask = smoothstep(0.54, 0.84, r_tex);

	// 极坐标同心古阵纹（风化暗古铜/旧青金微弱金属质感）
	float dist = length(w_pos.xz);
	float ang = atan(w_pos.z, w_pos.x);

	float g_center = ring_groove(dist, 3.6, 0.10) + ring_groove(dist, 8.2, 0.12);
	float g_mid = ring_groove(dist, 15.8, 0.13) + ring_groove(dist, 16.3, 0.08);
	float g_outer = ring_groove(dist, 24.0, 0.15) + ring_groove(dist, 25.8, 0.11);

	float sector = abs(fract((ang / 6.2831853) * 8.0 + 0.5) - 0.5) * (6.2831853 / 8.0) * dist;
	float radial_line = (1.0 - smoothstep(0.03, 0.095, sector)) * smoothstep(3.4, 3.8, dist) * smoothstep(24.1, 23.7, dist);

	float inner_disc = 1.0 - smoothstep(8.0, 8.4, dist);
	float mid_band = smoothstep(15.6, 16.0, dist) * (1.0 - smoothstep(23.8, 24.2, dist));
	float groove_mask = clamp(g_center + g_mid + g_outer + radial_line * 0.78, 0.0, 1.0);

	// 阵纹风化斑驳遮罩（部分线段被岁月磨蚀，更显古朴真实）
	float inlay_wear = smoothstep(0.22, 0.78, fbm(w_pos.xz * 0.35 + vec2(-2.1, 5.6)));
	float bronze_mask = groove_mask * mix(0.55, 1.0, inlay_wear);

	// 低频大块踩踏磨损 + 外圈暗苔青绿与风化微赭石自然过渡（19.5m 以外渐入，中心保持纯净素雅）
	float wear_noise = fbm(w_pos.xz * 0.14 + vec2(-6.2, 4.8));
	float outer_band = smoothstep(arena_radius * 0.70, arena_radius * 0.96, dist);
	float moss_noise = smoothstep(0.34, 0.72, fbm(w_pos.xz * 0.22 + vec2(4.2, 8.1)));
	float ochre_noise = smoothstep(0.32, 0.70, fbm(w_pos.xz * 0.18 + vec2(-8.3, 1.9)));
	float moss_mask = outer_band * moss_noise * 0.62;
	float ochre_mask = outer_band * ochre_noise * (1.0 - moss_noise * 0.55) * 0.50;

	float wear_zone = smoothstep(0.28, 0.72, wear_noise) * (1.0 - outer_band * 0.62);

	vec3 col = base_stone;
	col = mix(col, col * 1.05, inner_disc * 0.42);
	col = mix(col, col * 0.95, mid_band * 0.40);
	col = mix(col, stone_dust_tint * comp_luma * 1.78, clamp(seam_mask * 0.52 + outer_band * 0.24, 0.0, 0.80));
	// 外圈暗苔青绿与风化微赭石过渡
	col = mix(col, outer_ochre_tint * comp_luma * 1.95, ochre_mask);
	col = mix(col, outer_moss_tint * comp_luma * 1.85, moss_mask);
	// 风化暗古铜/旧青金阵纹
	vec3 bronze_col = bronze_inlay_tint * mix(0.85, 1.18, comp_luma);
	col = mix(col, bronze_col, bronze_mask * 0.72);
	col *= mix(0.92, 1.07, wear_zone);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	// 古铜阵纹带极克制金属微反光，其余石面严格非金属
	METALLIC = bronze_mask * 0.30;

	// 踩踏石面 0.52-0.68 保留柔和天光微反光；石缝、苔藓与外缘积灰 0.85-0.95 哑光；古铜阵纹 0.48 内敛光泽
	float worn_r = mix(worn_rough_min, worn_rough_max, r_tex);
	float matte_factor = clamp(seam_mask + moss_mask * 0.95 + ochre_mask * 0.65 + (1.0 - wear_zone) * 0.30, 0.0, 1.0);
	float base_rough = clamp(mix(worn_r, seam_rough_max, matte_factor), 0.50, 0.95);
	ROUGHNESS = mix(base_rough, 0.48, bronze_mask * 0.65);
	SPECULAR = mix(mix(0.18, 0.38, 1.0 - matte_factor), 0.52, bronze_mask);

	vec3 nrm_a = texture(normal_tex, uv_a).rgb;
	vec3 nrm_b = texture(normal_tex, uv_b).rgb;
	NORMAL_MAP = normalize(mix(nrm_a, nrm_b, macro_mix * 0.22));
	NORMAL_MAP_DEPTH = mix(1.06, 1.38, clamp(seam_mask + groove_mask, 0.0, 1.0));
}
