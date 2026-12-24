shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, cull_disabled;

// =============================================================================
// 寒江雪专属 3D 棱面玄墨晶簇着色器（适配 vfx_mesh_crystal_cluster.glb）
// - 显式 blend_mix + unshaded + fog_disabled + cull_disabled，严防吞黑与描白框
// - 低平铺采样 tex_ink_marble_flow.png 呈现大块深沉玄墨暗纹（彻底告别单调斑马条纹）
// - 叠加硬棱面 dFdx/dFdy 法线 + 强冰川冷白菲涅尔棱角高光，呈现玄幻墨晶牢笼质感
// =============================================================================

uniform sampler2D ink_marble_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D crystal_noise_tex : repeat_enable, filter_linear_mipmap;

uniform float shatter_dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float frost_glint : hint_range(0.0, 1.0) = 0.0;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

varying float v_height_t;

void vertex() {
	v_height_t = clamp(UV.y, 0.0, 1.0);
}

void fragment() {
	// 逐面硬切面法线（锐利矿晶切面）
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 v_dir = normalize(VIEW);
	float ndv = abs(dot(flat_n, v_dir));
	float edge_fresnel = pow(clamp(1.0 - ndv, 0.0, 1.0), 1.95);

	// 低平铺采样大理石水墨流纹（大块沉稳玄墨暗纹，零斑马条纹）
	vec2 m_uv = vec2(UV.x * 0.58 + seed_offset * 0.13, v_height_t * 0.72 - seed_offset * 0.09);
	float marble = texture(ink_marble_tex, m_uv).r;
	float c_noise = texture(crystal_noise_tex, vec2(UV.x * 1.4, v_height_t * 1.6) + vec2(0.31, 0.47)).r;

	if (shatter_dissolve > 0.001) {
		float cut_field = c_noise * 0.65 + (1.0 - v_height_t) * 0.35;
		if (cut_field < shatter_dissolve * 1.15) {
			discard;
		}
	}

	// 硬棱面明暗分面（主体压深为玄墨黑岩，保留清晰立体面转折）
	vec3 key_dir = normalize(vec3(0.42, 0.80, 0.42));
	float facet_lit = smoothstep(0.18, 0.85, dot(flat_n, key_dir) * 0.5 + 0.5);

	vec3 abyss_ink = vec3(0.018, 0.022, 0.030);      // 漆黑玄墨主体
	vec3 slate_dark = vec3(0.11, 0.18, 0.24);        // 暗墨冷岩转折面
	vec3 glacier_vein = vec3(0.749, 0.910, 0.961);   // #BFE8F5 冰川浅灰青冷脉
	vec3 frost_rim = vec3(0.969, 0.988, 1.000);      // #F7FCFF 强冰川冷白菲涅尔棱角高光

	// 主体以漆黑玄墨暗纹为主，局部大块冷岩暗纹隐现
	float dark_vein = smoothstep(0.56, 0.86, marble * 0.72 + c_noise * 0.28);
	vec3 rgb = mix(abyss_ink, slate_dark, facet_lit * 0.48 + dark_vein * 0.32);
	rgb = mix(rgb, glacier_vein, smoothstep(0.72, 0.94, marble * 0.60 + v_height_t * 0.35) * 0.52);

	// 强冰川冷白菲涅尔棱角高光 + 尖顶霜寒锐锋（定格崩碎前进一步提亮）
	float rim_w = clamp(edge_fresnel * 0.88 + smoothstep(0.80, 1.0, v_height_t) * 0.38 + frost_glint * 0.28, 0.0, 0.96);
	rgb = mix(rgb, frost_rim * mix(1.0, 1.16, frost_glint), rim_w);

	ALBEDO = rgb;
	ALPHA = clamp(0.95 - shatter_dissolve * 0.45, 0.0, 0.96);
}
