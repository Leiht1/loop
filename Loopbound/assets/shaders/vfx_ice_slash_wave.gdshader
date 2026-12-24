shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 固态锯齿冰晶挥砍母版着色器（vfx_ice_slash_wave.gdshader）
// 核心范式：blend_mix 固态高实感硬切面（0.82~0.94）+ 冰川冷银白去绿去水感
//           + 低 U 轴平铺保留大块锯齿冰刺剪影 + 近静止冻结定格 + 大块多边形剥落脆裂
// shader_role:
//   0 = 固态锯齿冰晶主弧（3D 连续弧带：UV.x 弧长 0->1，UV.y 外锋 0 -> 内尾 1）
//   1 = 贴地低沉淡冷霜寒雾（GPUParticles3D 广告牌，复用 tex_dark_smoke_wisp_gray.png）
//   2 = 备用 3D 碎冰碴（主碎冰碴已升级为真实受光 flat_shaded 多面体材质）
//   3 = 柔和寒霜结晶闪光（克制冷霜银白）
//   4 = 备用微霜晶（主微霜晶已升级为 3D 受光多面体微冰晶）
//   5 = 3D 固态半透明冰刺/冰棘晶簇（沿刀路凝结，冰川冷银白棱面明暗 + 大块剥落脆裂）
// =============================================================================

uniform int shader_role : hint_range(0, 5) = 0;

uniform sampler2D ice_arc_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D crystal_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D mist_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D burst_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D ice_lut : source_color, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// 锁死低平铺倍率（1.0~2.0）保留大块多面体晶面与锯齿外轮廓，UV 滚动极慢近乎静止
uniform float flow_tile_u : hint_range(0.5, 2.4) = 1.35;
uniform float crystal_tile_u : hint_range(0.5, 4.0) = 1.45;
uniform float crystal_tile_v : hint_range(0.4, 3.0) = 0.88;
uniform float flow_speed_a : hint_range(0.0, 1.0) = 0.025;
uniform float flow_speed_b : hint_range(0.0, 1.0) = 0.04;
uniform float refraction_strength : hint_range(0.0, 0.03) = 0.004;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

// 挥砍扫出、冻结定格与大块多边形剥落生命周期参数
uniform float sweep_head : hint_range(0.0, 1.25) = 1.0;
uniform float sweep_tail : hint_range(0.0, 0.95) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float freeze_glint : hint_range(0.0, 1.0) = 0.0;

// 极克制自发光 HDR（低泛光不糊，以切面明暗建立厚冰立体感）
uniform float core_hdr : hint_range(1.00, 1.20) = 1.06;
uniform float lead_edge_boost : hint_range(0.0, 0.35) = 0.14;
uniform float depth_softness : hint_range(0.02, 1.20) = 0.22;

// 贴地克制冷霜寒雾参数（shader_role == 1，低饱和冰川冷霜白）
uniform vec3 mist_deep_color : source_color = vec3(0.749, 0.910, 0.961);    // #BFE8F5
uniform vec3 mist_bright_color : source_color = vec3(0.969, 0.988, 1.000);  // #F7FCFF
uniform float mist_opacity : hint_range(0.02, 0.35) = 0.13;

// 寒霜微闪参数（shader_role == 3）
uniform float burst_intensity : hint_range(0.4, 1.5) = 1.02;

// 3D 固态冰棘色板（shader_role == 5，冰川冷银白 + 冷岩青灰阴影）
uniform vec3 spike_shadow_color : source_color = vec3(0.204, 0.325, 0.408); // #345368
uniform vec3 spike_mid_color : source_color = vec3(0.604, 0.816, 0.886);    // #9AD0E2
uniform vec3 spike_high_color : source_color = vec3(0.969, 0.988, 1.000);   // #F7FCFF
uniform float spike_fade_alpha : hint_range(0.0, 1.0) = 1.0;

varying float v_sheet_phase;
varying float v_sheet_weight;
varying float v_is_canted;
varying vec3 v_world_normal;
varying float v_height_t;

void vertex() {
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_height_t = clamp(UV.y, 0.0, 1.0);
	if (shader_role == 1 || shader_role == 4) {
		// GPUParticles3D 相机朝向广告牌（保留粒子自身 Z 轴慢旋转与 XYZ 缩放）
		mat4 mat_world = mat4(
			normalize(INV_VIEW_MATRIX[0]),
			normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]),
			MODEL_MATRIX[3]
		);
		mat_world = mat_world * mat4(
			vec4(cos(INSTANCE_CUSTOM.x), -sin(INSTANCE_CUSTOM.x), 0.0, 0.0),
			vec4(sin(INSTANCE_CUSTOM.x), cos(INSTANCE_CUSTOM.x), 0.0, 0.0),
			vec4(0.0, 0.0, 1.0, 0.0),
			vec4(0.0, 0.0, 0.0, 1.0)
		);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat_world * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0)
		);
		v_sheet_phase = INSTANCE_CUSTOM.y;
		v_sheet_weight = 1.0;
		v_is_canted = 0.0;
	} else {
		v_sheet_phase = COLOR.r;
		v_is_canted = COLOR.g;
		v_sheet_weight = COLOR.a;
	}
}

float compute_depth_soft(vec2 screen_uv, float frag_view_z, mat4 inv_proj, float soft_dist) {
	float raw_d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 upos = inv_proj * vec4(screen_uv * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(abs(upos.w), 0.00001);
	return clamp(smoothstep(0.0, max(soft_dist, 0.02), scene_z - frag_view_z), 0.0, 1.0);
}

// 锁定冰川冷银白色相：去海水青绿，也绝不偏移到高饱和电光蓝或紫色
vec3 enforce_glacier_ice(vec3 rgb, float white_t) {
	vec3 out_rgb = rgb;
	// 防止绿通道反超蓝通道（彻底消除海水青绿感）
	out_rgb.g = min(out_rgb.g, mix(out_rgb.b * 0.94, out_rgb.b * 0.99, white_t));
	// 防止蓝通道过度饱和成电光蓝，保持低饱和冰川灰青银质感
	float min_r = mix(out_rgb.b * 0.48, out_rgb.b * 0.96, white_t);
	float max_r = mix(out_rgb.g * 0.88, out_rgb.g * 0.99, white_t);
	out_rgb.r = clamp(out_rgb.r, min_r, max(min_r, max_r));
	return out_rgb;
}

void fragment() {
	float frag_z = -VERTEX.z;

	if (shader_role == 1) {
		// =====================================================================
		// 角色 1：贴地低沉淡冷霜寒雾（blend_mix + 深度软化，克制透明不抢主弧）
		// =====================================================================
		vec2 centered = UV - vec2(0.5);
		float rad = length(centered);
		float border_guard = smoothstep(0.48, 0.24, rad);
		if (border_guard <= 0.002) {
			discard;
		}
		vec2 n_uv = UV * 1.10 + vec2(seed_offset * 0.11 + TIME * 0.015, TIME * 0.025 + v_sheet_phase);
		float c_noise = smoothstep(0.10, 0.88, texture(crystal_noise_tex, n_uv).r);
		vec2 mist_uv = clamp(UV + (vec2(c_noise, 1.0 - c_noise) - vec2(0.5)) * 0.016, vec2(0.01), vec2(0.99));
		float mist_luma = smoothstep(0.10, 0.86, texture(mist_tex, mist_uv).r);

		float life_a = clamp(COLOR.a, 0.0, 1.0);
		float soft_fade = smoothstep((1.0 - life_a) * 0.64 - 0.14, (1.0 - life_a) * 0.64 + 0.28, mist_luma * 0.78 + c_noise * 0.26);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, max(depth_softness * 1.50, 0.34));
		float alpha = clamp(mist_luma * border_guard * soft_fade * life_a * mist_opacity * depth_fade, 0.0, 0.20);
		if (alpha < 0.004) {
			discard;
		}
		float bright_t = clamp(mist_luma * 0.60 + (1.0 - rad * 1.6) * 0.40, 0.0, 1.0);
		vec3 m_rgb = mix(mist_deep_color, mist_bright_color, smoothstep(0.18, 0.88, bright_t));
		ALBEDO = enforce_glacier_ice(m_rgb, smoothstep(0.55, 0.92, bright_t));
		ALPHA = alpha;
	} else if (shader_role == 2) {
		// =====================================================================
		// 角色 2：备用 3D 碎冰碴（高反差冷岩暗面 + 浅冰蓝受光面 + 霜白棱脊）
		// =====================================================================
		float life_a = clamp(COLOR.a, 0.0, 1.0);
		if (life_a < 0.015) {
			discard;
		}
		vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		vec3 v_dir = normalize(VIEW);
		float ndv = abs(dot(n, v_dir));
		float fresnel = pow(clamp(1.0 - ndv, 0.0, 1.0), 2.1);

		vec3 key_dir = normalize(vec3(0.45, 0.85, 0.32));
		vec3 fill_dir = normalize(vec3(-0.62, 0.25, -0.74));
		float diff = clamp(dot(n, key_dir) * 0.5 + 0.5, 0.0, 1.0);
		float spec1 = pow(max(dot(reflect(-key_dir, n), v_dir), 0.0), 18.0);
		float spec2 = pow(max(dot(reflect(-fill_dir, n), v_dir), 0.0), 10.0) * 0.38;
		float facet_n = smoothstep(0.12, 0.86, texture(crystal_noise_tex, UV * 1.45 + vec2(COLOR.r * 3.1, COLOR.g * 2.3)).r);

		float shard_diss = smoothstep(0.0, 0.20, life_a - (1.0 - facet_n) * 0.14);
		if (shard_diss < 0.02) {
			discard;
		}
		vec3 c_shadow = vec3(0.204, 0.325, 0.408); // #345368
		vec3 c_mid = vec3(0.604, 0.816, 0.886);    // #9AD0E2
		vec3 c_bright = vec3(0.749, 0.910, 0.961); // #BFE8F5
		vec3 c_frost = vec3(0.969, 0.988, 1.000);  // #F7FCFF

		vec3 shard_rgb = mix(c_shadow, c_mid, smoothstep(0.22, 0.68, diff * 0.82 + facet_n * 0.18));
		shard_rgb = mix(shard_rgb, c_bright, smoothstep(0.55, 0.88, diff * 0.72 + fresnel * 0.35));
		shard_rgb = mix(shard_rgb, c_frost, clamp(fresnel * 0.52 + (spec1 + spec2) * 0.90, 0.0, 1.0));
		ALBEDO = enforce_glacier_ice(shard_rgb, smoothstep(0.60, 0.95, fresnel + spec1));
		ALPHA = clamp((0.84 + fresnel * 0.12) * shard_diss * life_a, 0.0, 0.95);
	} else if (shader_role == 3) {
		// =====================================================================
		// 角色 3：柔和寒霜结晶闪光（去尖刺白线，克制冷霜银白晶晕）
		// =====================================================================
		vec2 p = (UV - vec2(0.5)) * 2.0;
		float rad = length(p);
		float soft_disc = smoothstep(0.96, 0.12, rad);
		if (soft_disc < 0.01) {
			discard;
		}
		float c_n = smoothstep(0.10, 0.88, texture(crystal_noise_tex, UV * 1.8 + vec2(seed_offset * 0.27, 0.0)).r);
		float surv = soft_disc * 0.58 + c_n * 0.52;
		float diss_t = dissolve_progress * 1.15;
		float hard_diss = smoothstep(diss_t - 0.022, diss_t + 0.022, surv);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);
		float alpha = clamp(soft_disc * hard_diss * depth_fade * 0.46, 0.0, 0.56);
		if (alpha < 0.008) {
			discard;
		}
		vec3 col = mix(vec3(0.604, 0.816, 0.886), vec3(0.969, 0.988, 1.000), smoothstep(0.25, 0.85, soft_disc * burst_intensity));
		ALBEDO = enforce_glacier_ice(col, smoothstep(0.45, 0.90, soft_disc));
		ALPHA = alpha;
	} else if (shader_role == 4) {
		// =====================================================================
		// 角色 4：备用微霜晶（冰川冷银白，避免纯白平涂）
		// =====================================================================
		float life_a = clamp(COLOR.a, 0.0, 1.0);
		if (life_a < 0.015) {
			discard;
		}
		vec2 p = abs((UV - vec2(0.5)) * 2.0);
		float hex_d = max(p.x * 0.8660254 + p.y * 0.5, p.y);
		float flake = 1.0 - smoothstep(0.68, 0.86, hex_d);
		if (flake < 0.02) {
			discard;
		}
		float rim = smoothstep(0.32, 0.72, hex_d);
		vec3 flake_rgb = mix(vec3(0.290, 0.439, 0.533), vec3(0.969, 0.988, 1.000), clamp(rim * 0.75 + 0.25, 0.0, 1.0));
		ALBEDO = enforce_glacier_ice(flake_rgb, rim);
		ALPHA = clamp(flake * life_a * 0.84, 0.0, 0.90);
	} else if (shader_role == 5) {
		// =====================================================================
		// 角色 5：3D 固态半透明冰刺/冰棘晶簇（冰川冷银白棱面明暗 + 大块剥落脆裂）
		// =====================================================================
		vec3 n = normalize(NORMAL);
		vec3 v_dir = normalize(VIEW);
		float ndv = abs(dot(n, v_dir));
		float fresnel = pow(clamp(1.0 - ndv, 0.0, 1.0), 2.1);

		vec2 c_uv = UV * vec2(1.45, 1.85) + vec2(seed_offset * 0.23, v_sheet_phase * 0.41);
		float c_n = smoothstep(0.08, 0.90, texture(crystal_noise_tex, c_uv).r);

		float shatter_field = c_n * 0.68 + (1.0 - v_height_t) * 0.34;
		float diss_thresh = dissolve_progress * 1.18;
		float hard_shatter = smoothstep(diss_thresh - 0.018, diss_thresh + 0.018, shatter_field);
		if (hard_shatter < 0.02) {
			discard;
		}
		float crack_rim = smoothstep(0.04, 0.12, dissolve_progress) * (1.0 - smoothstep(0.0, 0.048, abs(shatter_field - diss_thresh))) * hard_shatter;

		vec3 sun_dir = normalize(vec3(0.42, 0.82, 0.38));
		float facet_lit = clamp(dot(v_world_normal, sun_dir) * 0.5 + 0.5, 0.0, 1.0);
		float spec = pow(max(dot(reflect(-normalize(vec3(0.35, 0.82, 0.45)), n), v_dir), 0.0), 16.0);

		float shade_t = clamp(facet_lit * 0.60 + v_height_t * 0.28 + c_n * 0.16, 0.0, 1.0);
		vec3 body_rgb = mix(spike_shadow_color, spike_mid_color, smoothstep(0.18, 0.64, shade_t));
		body_rgb = mix(body_rgb, vec3(0.749, 0.910, 0.961), smoothstep(0.56, 0.88, shade_t));
		float highlight_t = clamp(fresnel * 0.55 + spec * 0.72 + smoothstep(0.76, 1.0, v_height_t) * 0.40 + freeze_glint * 0.20 + crack_rim * 0.58, 0.0, 1.0);
		vec3 final_rgb = mix(body_rgb, spike_high_color, highlight_t);
		float hdr_s = mix(1.0, core_hdr, smoothstep(0.72, 0.98, highlight_t));
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, 0.10);

		ALBEDO = enforce_glacier_ice(final_rgb, highlight_t) * hdr_s;
		float spike_a = clamp(mix(0.84, 0.94, fresnel * 0.45 + v_height_t * 0.30) * hard_shatter * depth_fade * spike_fade_alpha, 0.0, 0.94);
		if (spike_a < 0.008) {
			discard;
		}
		ALPHA = spike_a;
	} else {
		// =====================================================================
		// 角色 0：固态锯齿冰晶主弧（低平铺大块硬切面 + 完整尖刺外轮廓 + 冰川冷银白）
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);

		// 1. U 轴挥砍扫出包络
		float head_lead = sweep_head - u;
		float slanted_lead = head_lead - pow(v, 0.92) * 0.048;
		if (slanted_lead <= -0.005) {
			discard;
		}
		float head_reveal = smoothstep(0.0, 0.032, slanted_lead);

		// 2. 采样大尺度 Voronoi 多边形晶格（极慢近乎静止，用于晶面微反差与收尾大块剥落）
		float phase = seed_offset + v_sheet_phase * 4.3;
		float tile_u_safe = clamp(flow_tile_u, 0.85, 2.00);
		vec2 c_uv1 = vec2(
			u * clamp(crystal_tile_u, 0.8, 2.4) + TIME * (flow_speed_a * 0.20) + phase * 0.37,
			v * crystal_tile_v + v_sheet_phase * 1.3
		);
		vec2 c_uv2 = vec2(
			u * clamp(crystal_tile_u * 1.35, 1.0, 3.0) + TIME * (flow_speed_b * 0.18) - phase * 0.53,
			v * (crystal_tile_v * 1.25) + 0.31
		);
		float cry1 = smoothstep(0.10, 0.90, texture(crystal_noise_tex, c_uv1).r);
		float cry2 = smoothstep(0.10, 0.90, texture(crystal_noise_tex, c_uv2).r);
		float poly_cell = clamp(cry1 * 0.72 + cry2 * 0.28, 0.0, 1.0);

		// 极微弱折光偏移（保持硬切面笔直锐利，不扭曲成水波）
		vec2 refract_off = (vec2(cry1, cry2) - vec2(0.5)) * min(refraction_strength, 0.008) * mix(0.15, 0.60, v);

		// 3. 放开外缘锯齿：完整映射新图 V = 0.235..0.785（覆盖顶部最高冰刺到下缘碎晶块），垂直 Clamp
		//    单层清晰采样，禁止叠两层高频弧图抹平锯齿，也禁止用垂直渐变削平顶部尖刺
		float base_tex_v = mix(0.235, 0.785, v);
		vec2 arc_uv = vec2(
			u * tile_u_safe + TIME * min(flow_speed_a, 0.06) + refract_off.x + phase * 0.17,
			clamp(base_tex_v + refract_off.y * 0.20, 0.002, 0.998)
		);
		float raw_arc = texture(ice_arc_tex, arc_uv).r;

		// 仅做黑底噪硬截断，100% 忠实保留新图参差突出的尖锐冰刺剪影与底部大块硬切面
		float solid_blade_mask = smoothstep(0.06, 0.17, raw_arc);
		if (solid_blade_mask < 0.01) {
			discard;
		}

		// 4. 仅在首尾两端做轻柔渐隐与多边形晶面截断（绝不削平顶部外缘锯齿）
		float tail_edge = sweep_tail + (1.0 - poly_cell) * 0.12 + v * 0.06;
		float tail_mask = smoothstep(tail_edge - 0.016, tail_edge + 0.044, u) * smoothstep(0.0, 0.060 + (1.0 - poly_cell) * 0.055, u);
		float end_tip_guard = smoothstep(1.0, 0.925 - v * 0.025, u + (0.5 - poly_cell) * 0.020);

		// 5. 收尾大块多边形剥落脆裂（ice_crystal_noise 硬边剥落）
		float shatter_field = poly_cell * 0.72 + raw_arc * 0.22 + u * 0.08 - v * 0.10;
		float diss_thresh = dissolve_progress * 1.20;
		float hard_shatter = smoothstep(diss_thresh - 0.014, diss_thresh + 0.014, shatter_field);
		float crack_rim = smoothstep(0.04, 0.12, dissolve_progress) * (1.0 - smoothstep(0.0, 0.042, abs(shatter_field - diss_thresh))) * hard_shatter;

		float grazing = mix(1.0, smoothstep(0.08, 0.40, abs(dot(NORMAL, VIEW))), v_is_canted * 0.65);
		float canted_weight = mix(1.0, 0.82, v_is_canted);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);

		float structure_mask = solid_blade_mask * head_reveal * tail_mask * end_tip_guard * hard_shatter * grazing;
		if (structure_mask < 0.01) {
			discard;
		}

		// 6. 灰度切面轻微阶梯强化（sharp facet contrast）+ 极微弱掠光切面反光扫过
		float norm_luma = clamp((raw_arc - 0.10) / 0.86, 0.0, 1.0);
		float stepped_luma = mix(norm_luma, floor(norm_luma * 5.0 + 0.35) / 5.0, 0.34);
		float sharp_facet = clamp(smoothstep(0.06, 0.94, stepped_luma) * 0.86 + (poly_cell - 0.5) * 0.16, 0.0, 1.0);

		// 掠光切面高光扫过（类似切面玻璃/钻石反光，仅在亮晶面处触发）
		float view_fresnel = pow(clamp(1.0 - abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.4);
		float sweep_pos = fract(TIME * 0.95 + seed_offset * 0.13);
		float glint_band = exp(-pow((u - sweep_pos) * 5.8, 2.0));
		float facet_glint = smoothstep(0.62, 0.94, norm_luma) * (glint_band * 0.24 + freeze_glint * 0.18 + view_fresnel * 0.12);

		// 冰川冷银白色盘：暗面 #345368~#4A7088 -> 主体 #9AD0E2~#BFE8F5 -> 锋刃受光面 #F7FCFF~#FFFFFF
		float tip_boost = (1.0 - smoothstep(0.0, 0.32, v)) * smoothstep(0.55, 0.95, raw_arc) * (0.10 + lead_edge_boost * 0.55);
		float shade_val = clamp(
			mix(0.14, 0.92, sharp_facet)
			+ tip_boost
			+ facet_glint
			+ crack_rim * 0.26,
			0.0, 1.0
		);
		vec4 lut_rgba = texture(ice_lut, vec2(shade_val, 0.5));
		float white_core_t = smoothstep(0.82, 0.98, shade_val);
		vec3 safe_rgb = enforce_glacier_ice(lut_rgba.rgb, white_core_t);

		// 极低 HDR 泛光（1.0 -> 1.06），只微提最亮受光晶棱，不糊白
		float hdr_t = smoothstep(0.86, 0.99, shade_val);
		vec3 final_rgb = safe_rgb * mix(1.0, min(core_hdr, 1.12), hdr_t) + vec3(0.20, 0.24, 0.28) * crack_rim;

		// 主体核心晶面高实感不透明度 0.82 ~ 0.94（硬实遮挡地砖，不透成半透明水流）
		float core_opacity = mix(0.82, 0.94, smoothstep(0.20, 0.88, sharp_facet));
		float solid_alpha = clamp(core_opacity * structure_mask * canted_weight * depth_fade * v_sheet_weight, 0.0, 0.94);
		if (solid_alpha < 0.01) {
			discard;
		}

		ALBEDO = final_rgb;
		ALPHA = solid_alpha;
	}
}
