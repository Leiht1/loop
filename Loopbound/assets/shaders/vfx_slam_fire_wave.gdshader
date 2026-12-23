shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 通用砸地火浪立体母版着色器（vfx_slam_fire_wave.gdshader）
// shader_role:
//   0 = 3D 立体环形翻涌火浪主载体（外张环壁/倒扣弧形碗网格：UV.x 周向 0..1，UV.y 底部 0 -> 顶部 1）
//       - fire_wave_tex 水平 Repeat 环绕，微裁底边 2% 防黑线，先以小阈值压掉暗底噪至 0
//       - erosion_tex 沿 V 轴高速向上外卷并做轻度 UV 湍流扰动
//       - GradientTexture1D 黑体映射（底部白炽浅金微 HDR -> 中段烈焰橙红 -> 顶端深暗红撕裂）
//       - DEPTH_TEXTURE 软化贴地边缘，收尾 smoothstep 噪点侵蚀烧尽（严禁整体淡出）
//   1 = 短促中心冲击火柱（3D 锥柱网格，同黑体色带，高速拔高后噪点侵蚀烧尽）
//   2 = 滚涌暗灰浓烟粒子（GPUParticles3D 广告牌，严格 Alpha blend_mix + 深度软化）
//   3 = 高速拉丝炽热火星（椭球软边无方框 + 高频黑体闪烁）
// =============================================================================

uniform int shader_role : hint_range(0, 3) = 0;

uniform sampler2D fire_wave_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D erosion_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D smoke_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D blackbody_lut : source_color, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// 火浪贴图与流动参数
uniform float wave_tile_u : hint_range(1.0, 8.0) = 3.0;
uniform float erosion_tile_u : hint_range(1.0, 10.0) = 4.0;
uniform float erosion_tile_v : hint_range(0.5, 5.0) = 1.65;
uniform float rise_speed : hint_range(0.4, 8.0) = 2.85;
uniform float swirl_speed : hint_range(-3.0, 3.0) = 0.42;
uniform float distortion_strength : hint_range(0.0, 0.25) = 0.085;
uniform float luma_floor : hint_range(0.01, 0.16) = 0.042;
uniform float bottom_crop : hint_range(0.0, 0.06) = 0.020;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

// 生命周期控制（收尾仅靠噪点侵蚀，不做整体 Alpha 淡出）
uniform float surge_progress : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;

// 热力黑体与深度软化
uniform float core_hdr : hint_range(1.05, 2.50) = 1.68;
uniform float base_heat_boost : hint_range(0.0, 0.85) = 0.08;
uniform float depth_softness : hint_range(0.02, 1.20) = 0.56;

// 暗灰浓烟参数
uniform vec3 smoke_dark_color : source_color = vec3(0.055, 0.050, 0.048);
uniform vec3 smoke_warm_color : source_color = vec3(0.220, 0.095, 0.042);
uniform float smoke_opacity : hint_range(0.05, 0.80) = 0.58;

varying float v_layer_phase;
varying float v_layer_weight;
varying float v_is_secondary;

void vertex() {
	if (shader_role == 2) {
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
		v_layer_phase = INSTANCE_CUSTOM.y;
		v_layer_weight = 1.0;
		v_is_secondary = 0.0;
	} else {
		v_layer_phase = COLOR.r;
		v_is_secondary = COLOR.g;
		v_layer_weight = COLOR.a;
	}
}

float compute_depth_soft(vec2 screen_uv, float frag_view_z, mat4 inv_proj, float soft_dist) {
	float raw_d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 upos = inv_proj * vec4(screen_uv * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(abs(upos.w), 0.00001);
	return clamp(smoothstep(0.0, max(soft_dist, 0.02), scene_z - frag_view_z), 0.0, 1.0);
}

void fragment() {
	float frag_z = -VERTEX.z;

	if (shader_role == 2) {
		// =====================================================================
		// 层 3B：厚重滚涌暗灰浓烟（严格 Alpha blend_mix + 深度软化）
		// =====================================================================
		vec2 centered = UV - vec2(0.5);
		float rad = length(centered);
		float border_guard = smoothstep(0.485, 0.32, rad);
		if (border_guard <= 0.002) {
			discard;
		}
		vec2 e_uv = UV * 1.40 + vec2(seed_offset * 0.11 + TIME * 0.09, -TIME * 0.14 + v_layer_phase);
		float ero = texture(erosion_tex, e_uv).r;
		vec2 s_uv = clamp(UV + (vec2(ero, 1.0 - ero) - vec2(0.5)) * 0.055, vec2(0.01), vec2(0.99));
		float raw_smoke = texture(smoke_tex, s_uv).r;
		float smoke_luma = smoothstep(0.03, 0.92, raw_smoke);

		float life_a = clamp(COLOR.a, 0.0, 1.0);
		float erode_t = (1.0 - life_a) * 0.76;
		float smoke_erode = smoothstep(erode_t - 0.12, erode_t + 0.26, smoke_luma * 0.72 + ero * 0.38);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, max(depth_softness * 1.40, 0.36));
		float alpha = clamp(smoke_luma * border_guard * smoke_erode * life_a * smoke_opacity * depth_fade, 0.0, 0.72);
		if (alpha < 0.006) {
			discard;
		}
		// 底部贴近火光微映暗炽余辉，外缘与上部沉入重击炭灰浓烟
		float warm_rim = clamp((1.0 - UV.y) * 0.32 * life_a + smoke_luma * 0.14 * life_a, 0.0, 0.42);
		ALBEDO = mix(smoke_dark_color, smoke_warm_color, warm_rim);
		ALPHA = alpha;
	} else if (shader_role == 3) {
		// =====================================================================
		// 层 3C：高速拉丝炽热火星（极细椭球无方框 + 高频闪烁亮橙余烬）
		// =====================================================================
		vec2 p = (UV - vec2(0.5)) * 2.0;
		float d = length(vec2(p.x * 1.55, p.y));
		float core_m = smoothstep(0.92, 0.08, d);
		if (core_m < 0.01) {
			discard;
		}
		float flicker = 0.76 + 0.32 * sin(TIME * 58.0 + COLOR.r * 37.0) * cos(TIME * 41.0 - COLOR.g * 29.0);
		float heat = clamp(core_m * COLOR.a * flicker, 0.0, 1.0);
		vec4 bb = texture(blackbody_lut, vec2(clamp(0.52 + heat * 0.48, 0.0, 1.0), 0.5));
		float hdr_gain = mix(1.25, 2.30, smoothstep(0.42, 0.94, heat));
		ALBEDO = bb.rgb * hdr_gain;
		ALPHA = clamp(core_m * core_m * COLOR.a, 0.0, 0.96);
	} else {
		// =====================================================================
		// 层 1（role 0 = 3D 环形翻涌火浪主壁）与 层 1B（role 1 = 中心冲击火柱）
		// UV.x = 周向 0..1（repeat 无缝），UV.y = 底部贴地 0 -> 顶部火尖 1
		// =====================================================================
		float u = UV.x;
		float v = clamp(UV.y, 0.0, 1.0);
		bool is_pillar = (shader_role == 1);

		// 极速拔高包络：砸击初帧火浪由底部向上猛掀
		float reveal_h = mix(0.28, 1.12, surge_progress);
		if (v > reveal_h + 0.08) {
			discard;
		}
		float rise_reveal = 1.0 - smoothstep(reveal_h - 0.12, reveal_h + 0.04, v);

		// 双尺度 erosion_tex 沿 V 轴高速向上外卷（主浪外翻、火柱直冲）
		float tile_u_int = max(1.0, floor(wave_tile_u + 0.5));
		float e_tile_u = max(1.0, floor(erosion_tile_u + 0.5));
		float phase = seed_offset + v_layer_phase * 3.0;
		float v_scroll_a = TIME * rise_speed;
		float v_scroll_b = TIME * (rise_speed * 1.42);

		vec2 e_uv1 = vec2(
			u * e_tile_u + TIME * swirl_speed + phase * 0.17,
			v * erosion_tile_v - v_scroll_a * 0.58 + v_layer_phase
		);
		vec2 e_uv2 = vec2(
			u * (e_tile_u * 2.0) - TIME * (swirl_speed * 0.65) + 0.37,
			v * (erosion_tile_v * 1.72) - v_scroll_b * 0.52 + 0.19
		);
		float ero1 = texture(erosion_tex, e_uv1).r;
		float ero2 = texture(erosion_tex, e_uv2).r;
		float erosion_n = ero1 * 0.58 + ero2 * 0.42;

		// 底部贴地段轻度约束扰动保持稳固火根，中上段放开湍流扰动形成真实翻涌火舌
		float warp_scale = mix(0.32, 1.25, smoothstep(0.06, 0.72, v));
		vec2 warp = (vec2(ero1, ero2) - vec2(0.5)) * distortion_strength * warp_scale;

		// 映射火浪灰度图 V 轴：图片底边(1.0)是火根，顶边(0.0)是黑底火尖；微裁底边 1.5~2% 防黑线
		float v_max = 1.0 - bottom_crop;
		float v_min = 0.04;
		// 随时间轻度向上拉升火焰波峰，增强上卷动态
		float scroll_lift = fract(v_scroll_a * 0.24) * 0.06;
		float base_tex_v = mix(v_max, v_min, pow(v, is_pillar ? 0.92 : 0.88));
		float tex_v1 = clamp(base_tex_v - scroll_lift + warp.y * 0.55, v_min, v_max);
		float tex_v2 = clamp(base_tex_v * 0.96 + 0.015 - warp.y * 0.45, v_min, v_max);

		vec2 w_uv1 = vec2(u * tile_u_int + warp.x + TIME * (swirl_speed * 0.45) + v_layer_phase * 0.5, tex_v1);
		vec2 w_uv2 = vec2(u * (tile_u_int + 1.0) - warp.x * 0.72 - TIME * (swirl_speed * 0.32) + 0.47, tex_v2);

		float raw_w1 = texture(fire_wave_tex, w_uv1).r;
		float raw_w2 = texture(fire_wave_tex, w_uv2).r;

		// 先用小阈值压掉 JPG/WebP 暗底噪至 0，保证暗区纯净透明
		float w1 = smoothstep(luma_floor, 0.96, raw_w1);
		float w2 = smoothstep(luma_floor, 0.96, raw_w2);

		// 主副双层融合：保留真实火焰丝缕骨架同时增加翻涌立体起伏
		float wave_luma = clamp(max(w1, w2 * 0.78) * 0.70 + (w1 * w2) * 0.65, 0.0, 1.0);

		// 底部强噪点起伏与不规则缺口侵蚀（彻底打碎正圆白底边，消除发光呼啦圈感）
		float edge_jitter = (ero1 - 0.5) * 0.24 + (ero2 - 0.5) * 0.14;
		float bottom_soft = smoothstep(0.02 + max(edge_jitter, -0.02), 0.20 + max(edge_jitter, 0.0), v);
		float bottom_gap = smoothstep(0.20, 0.58, wave_luma * 0.68 + erosion_n * 0.54 + smoothstep(0.14, 0.36, v) * 0.48);
		float base_zone = (1.0 - smoothstep(0.06, 0.28, v)) * bottom_soft * bottom_gap;

		float top_guard = smoothstep(0.99, 0.72, v);
		float top_tear_thresh = smoothstep(0.28, 0.96, v) * 0.56;
		float top_tear_mask = smoothstep(top_tear_thresh - 0.10, top_tear_thresh + 0.18, wave_luma * 0.74 + erosion_n * 0.42 + base_zone * 0.22);

		// 收尾严格用 smoothstep 噪点侵蚀烧尽（严禁整体 Alpha 淡出！）
		// 顶端火尖与暗薄区域最先烧穿碎裂，底部高热火根最后化作余烬消散
		float raw_heat = clamp(wave_luma * v_layer_weight + base_zone * wave_luma * base_heat_boost, 0.0, 1.0);
		float survival_field = raw_heat * 0.58 + erosion_n * 0.34 + base_zone * 0.12 - v * 0.26;
		float diss_thresh = dissolve_progress * 1.38;
		float erode_dissolve = smoothstep(diss_thresh - 0.065, diss_thresh + 0.085, survival_field);

		// 副层在极掠射角柔化，消除壁面交叉折痕；DEPTH_TEXTURE 强力软化贴地边缘
		float ndotv = abs(dot(NORMAL, VIEW));
		float grazing = mix(1.0, smoothstep(0.08, 0.38, ndotv), v_is_secondary * 0.75);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);

		float structure_mask = bottom_soft * bottom_gap * top_guard * top_tear_mask * rise_reveal * erode_dissolve * grazing;
		if (structure_mask < 0.008) {
			discard;
		}

		// GradientTexture1D 黑体映射：压低底缘纯白过曝，仅真实高光火核触发微 HDR
		float height_cool = mix(0.94, 0.62, pow(v, 0.92));
		float thermal = clamp(raw_heat * height_cool * mix(0.70, 1.02, erode_dissolve), 0.0, 1.0);
		vec4 bb_rgba = texture(blackbody_lut, vec2(thermal, 0.5));

		float hdr_t = smoothstep(0.76, 0.97, thermal);
		vec3 flame_rgb = bb_rgba.rgb * mix(1.0, core_hdr, hdr_t);

		float final_alpha = clamp(bb_rgba.a * structure_mask * depth_fade, 0.0, 0.95);
		if (final_alpha < 0.008) {
			discard;
		}

		ALBEDO = flame_rgb;
		ALPHA = final_alpha;
	}
}
