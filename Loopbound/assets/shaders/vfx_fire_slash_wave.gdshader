shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 电影级纯火挥砍母版着色器（vfx_fire_slash_wave.gdshader）
// shader_role:
//   0 = 主火浪（高分段连续 3D Arc Mesh：UV.x 弧长 0->1，UV.y 外锋 0 -> 内尾 1）
//       - erosion_tex 扰动 flow UV，flow_tex 双速沿 U 滚动相乘
//       - V = 0..0.18 领锋区提亮降溶解锁死判定外径，V -> 1 湍流火舌撕裂消散
//       - GradientTexture1D 黑体映射（白炽浅金微 HDR -> 写实橙红 -> 深暗红 -> 透明，严禁粉/紫/荧光）
//       - U 轴扫尾展开 + 收尾 smoothstep 噪点侵蚀溶解（严禁整体 Alpha 淡出）
//       - DEPTH_TEXTURE 近距软混合（消除穿地/穿人硬切线）
//   1 = 暗烟托底粒子（GPUParticles3D 采样 fire_slash_smoke.png 纯灰度图，严格 Alpha blend_mix + 深度软化）
//   2 = 切线拉丝余烬火星（椭球羽化无硬框 + 高频闪烁黑体余烬）
// =============================================================================

uniform int shader_role : hint_range(0, 2) = 0;

uniform sampler2D flow_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D erosion_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D smoke_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D blackbody_lut : source_color, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// 流动与扰动参数
uniform float flow_tile_u : hint_range(0.5, 6.0) = 2.35;
uniform float erosion_tile_u : hint_range(0.5, 8.0) = 2.80;
uniform float erosion_tile_v : hint_range(0.5, 4.0) = 1.45;
uniform float flow_speed_a : hint_range(0.2, 8.0) = 2.15;
uniform float flow_speed_b : hint_range(0.2, 10.0) = 3.45;
uniform float distortion_strength : hint_range(0.0, 0.35) = 0.115;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;

// 挥砍扫出与噪点侵蚀生命周期参数（严禁整体乘淡出）
uniform float sweep_head : hint_range(0.0, 1.25) = 1.0;
uniform float sweep_tail : hint_range(0.0, 0.95) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;

// 热力黑体与领锋区控制
uniform float core_hdr : hint_range(1.05, 2.40) = 1.72;
uniform float lead_edge_boost : hint_range(0.0, 0.80) = 0.36;
uniform float depth_softness : hint_range(0.02, 1.20) = 0.24;

// 暗烟角色参数
uniform vec3 smoke_dark_color : source_color = vec3(0.082, 0.067, 0.062);
uniform vec3 smoke_warm_color : source_color = vec3(0.255, 0.122, 0.065);
uniform float smoke_opacity : hint_range(0.05, 0.70) = 0.38;

varying float v_sheet_phase;
varying float v_sheet_weight;
varying float v_is_canted;

void vertex() {
	if (shader_role == 1) {
		// GPUParticles3D 相机朝向广告牌（完整保留粒子自身 Z 轴慢旋转与 XYZ 缩放）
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
		// 主火浪与火星：COLOR.r 存立体层相位偏移，COLOR.g 标记斜交副立体面，COLOR.a 存层权重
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

void fragment() {
	float frag_z = -VERTEX.z;

	if (shader_role == 1) {
		// =====================================================================
		// 层 2：暗烟托底粒子（纯 Alpha blend_mix，采样 fire_slash_smoke.png 灰度图，严禁 Add）
		// =====================================================================
		vec2 centered = UV - vec2(0.5);
		float rad = length(centered);
		float border_guard = smoothstep(0.49, 0.34, rad);
		if (border_guard <= 0.002) {
			discard;
		}
		vec2 e_uv = UV * 1.35 + vec2(seed_offset * 0.13 + TIME * 0.08, -TIME * 0.11 + v_sheet_phase);
		float ero = texture(erosion_tex, e_uv).r;
		vec2 smoke_uv = clamp(UV + (vec2(ero, 1.0 - ero) - vec2(0.5)) * 0.045, vec2(0.01), vec2(0.99));
		float smoke_luma = texture(smoke_tex, smoke_uv).r;

		// 粒子生命周期 COLOR.a 由 ParticleProcessMaterial 控制，后半程叠加噪波侵蚀散开
		float life_a = clamp(COLOR.a, 0.0, 1.0);
		float smoke_erode = smoothstep((1.0 - life_a) * 0.72 - 0.12, (1.0 - life_a) * 0.72 + 0.24, smoke_luma * 0.75 + ero * 0.35);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, max(depth_softness * 1.45, 0.32));
		float alpha = clamp(smoke_luma * border_guard * smoke_erode * life_a * smoke_opacity * depth_fade, 0.0, 0.56);
		if (alpha < 0.006) {
			discard;
		}
		// 烟团靠近火光内侧微映暗暖火光，外缘沉入深炭黑烟，托出亮火厚度
		float warm_rim = clamp((1.0 - UV.y) * 0.45 * life_a + smoke_luma * 0.22 * life_a, 0.0, 0.55);
		vec3 s_col = mix(smoke_dark_color, smoke_warm_color, warm_rim);
		ALBEDO = s_col;
		ALPHA = alpha;
	} else if (shader_role == 2) {
		// =====================================================================
		// 层 3：切线拉丝余烬火星（无矩形硬边 + 高频呼吸闪烁）
		// =====================================================================
		vec2 p = (UV - vec2(0.5)) * 2.0;
		float capsule_d = length(vec2(p.x * 1.35, p.y));
		float core_m = smoothstep(0.96, 0.12, capsule_d);
		if (core_m < 0.01) {
			discard;
		}
		float flicker = 0.72 + 0.38 * sin(TIME * 54.0 + COLOR.r * 31.0) * cos(TIME * 37.0 - COLOR.g * 23.0);
		float heat = clamp(core_m * COLOR.a * flicker, 0.0, 1.0);
		vec4 bb = texture(blackbody_lut, vec2(clamp(0.35 + heat * 0.65, 0.0, 1.0), 0.5));
		float hdr_gain = mix(1.15, 2.35, smoothstep(0.45, 0.95, heat));
		ALBEDO = bb.rgb * hdr_gain;
		ALPHA = clamp(core_m * COLOR.a, 0.0, 0.98);
	} else {
		// =====================================================================
		// 层 1：主火浪（3D 连续弧带：U = 弧长 0->1，V = 外锋 0 -> 内尾 1）
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);

		// 1. U 轴挥砍扫出包络：刀锋前沿 u > sweep_head 尚未扫到；刀尖呈流线锥形火锋，无齐平直切边
		float head_lead = sweep_head - u;
		// 外锋 V=0 最先抵达 sweep_head，内尾 V->1 略滞后形成自然斜掠火尖
		float slanted_lead = head_lead - pow(v, 0.85) * 0.085;
		if (slanted_lead <= -0.005) {
			discard;
		}
		float head_reveal = smoothstep(0.0, 0.055, slanted_lead);

		// 2. 采样双尺度 erosion_tex 湍流场，用于扰动 flow UV 与收尾噪点侵蚀
		float phase = seed_offset + v_sheet_phase * 4.7;
		vec2 e_uv1 = vec2(
			u * erosion_tile_u + TIME * (flow_speed_a * 0.58) + phase,
			v * erosion_tile_v - TIME * 0.44 + v_sheet_phase * 1.9
		);
		vec2 e_uv2 = vec2(
			u * (erosion_tile_u * 1.78) + TIME * (flow_speed_b * 0.52) - phase * 0.63,
			v * (erosion_tile_v * 1.65) - TIME * 0.68 + 0.31
		);
		float ero1 = texture(erosion_tex, e_uv1).r;
		float ero2 = texture(erosion_tex, e_uv2).r;
		float erosion_n = ero1 * 0.60 + ero2 * 0.40;

		// 领锋区（V = 0..0.18）严格约束径向扰动，保证外锋线 1:1 锁死判定外径（零缩水、外扩 <= +5%）
		float warp_scale = mix(0.26, 1.32, smoothstep(0.04, 0.68, v));
		vec2 flow_warp = (vec2(ero1, ero2) - vec2(0.5)) * distortion_strength * warp_scale;

		// 3. 双速沿 U 轴（从刀锋头部向刀尾方向 +TIME）高速滚动采样 flow_tex 并相乘
		// 将 V (0 = 外锋 -> 1 = 内尾) 映射到 fire_slash_flow.png 火焰主带（0.34 = 上中段高温火脊 -> 0.86 = 下缘火舌纯黑过渡）
		float base_tex_v = mix(0.34, 0.85, pow(v, 0.86));
		float tex_v1 = clamp(base_tex_v + flow_warp.y * 0.52, 0.02, 0.98);
		float tex_v2 = clamp(base_tex_v * 0.97 + 0.02 - flow_warp.y * 0.42, 0.02, 0.98);

		vec2 f_uv1 = vec2(u * flow_tile_u + TIME * flow_speed_a + flow_warp.x + phase * 0.35, tex_v1);
		vec2 f_uv2 = vec2(u * (flow_tile_u * 1.52) + TIME * flow_speed_b - flow_warp.x * 0.72 + phase * 0.71 + 0.43, tex_v2);

		float f1 = texture(flow_tex, f_uv1).r;
		float f2 = texture(flow_tex, f_uv2).r;
		// 双速流火相乘：交叠火脊明亮锐利、谷底撕裂成真实跳动火舌
		float flow_mul = f1 * f2;
		float flow_energy = clamp(pow(max(flow_mul, 0.0001), 0.56) * 1.82, 0.0, 1.0);

		// 4. V = 0..0.18 领锋区提亮 + 降溶解锁边界；V -> 1 撕裂消散并归零于内缘之前
		float outer_edge_aa = smoothstep(0.0, 0.024 + erosion_n * 0.018, v);
		float lead_zone = (1.0 - smoothstep(0.04, 0.18, v)) * outer_edge_aa;
		// 领锋区注入连续炽热火脊能量（结合流体纹理微起伏，既锁紧外锋边界又绝不呈死板几何塑料条）
		float lead_ridge = lead_zone * mix(0.42, 0.92, clamp(f1 * 0.65 + ero1 * 0.55, 0.0, 1.0));

		// V -> 1 向内尾方向加剧噪波撕裂并在 V=0.96 前彻底消散归零，杜绝内圈硬切边
		float inner_guard_fade = smoothstep(0.98, 0.70, v);
		float v_tear_thresh = smoothstep(0.18, 0.96, v) * 0.54;
		float v_tear_mask = smoothstep(v_tear_thresh - 0.10, v_tear_thresh + 0.18, flow_energy * 0.68 + erosion_n * 0.46 + lead_zone * 0.40);

		// U 轴刀尾（u -> 0 及 sweep_tail 推进）流线分叉侵蚀，杜绝齐平断尾
		float tail_edge = sweep_tail + (1.0 - erosion_n) * 0.18 + v * 0.11;
		float tail_mask = smoothstep(tail_edge - 0.03, tail_edge + 0.16, u) * smoothstep(0.0, 0.11 + (1.0 - erosion_n) * 0.12, u);
		// U -> 1 满弧终端在扫满后亦保留自然火尖羽化，不留矩形截断面
		float end_tip_guard = smoothstep(1.0, 0.935 - v * 0.04, u + (0.5 - erosion_n) * 0.025);

		// 5. 收尾 smoothstep 噪点侵蚀溶解（严禁整体乘 1-dissolve_progress 淡出！）
		float raw_heat = clamp(max(flow_energy, lead_ridge) * v_sheet_weight + lead_zone * lead_edge_boost, 0.0, 1.0);
		// 刀锋前段（u 较大）与领锋区（lead_zone）存活更久，内尾（v->1）与老刀尾（u->0）率先碎裂成火舌余烬消散
		float survival_field = raw_heat * 0.52 + erosion_n * 0.32 + u * 0.14 + lead_zone * 0.22 - v * 0.22;
		float diss_thresh = dissolve_progress * 1.36;
		float erode_dissolve = smoothstep(diss_thresh - 0.065, diss_thresh + 0.085, survival_field);

		// 斜交副立体面在极掠射角下轻微柔化，消除交叉折痕同时保留俯视/平视丰满立体厚度
		float grazing = mix(1.0, smoothstep(0.06, 0.38, abs(dot(NORMAL, VIEW))), v_is_canted * 0.72);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, depth_softness);

		float structure_mask = outer_edge_aa * inner_guard_fade * v_tear_mask * head_reveal * tail_mask * end_tip_guard * erode_dissolve * grazing;
		if (structure_mask < 0.008) {
			discard;
		}

		// 6. GradientTexture1D 黑体热力色阶映射
		// 被侵蚀边缘处热力自然向深暗红/橙红余烬回落，领锋火芯与浪尖直达白炽浅金微 HDR
		float head_flare = exp(-max(slanted_lead, 0.0) * 16.0) * 0.18 * head_reveal;
		float thermal = clamp((raw_heat * mix(0.68, 1.06, erode_dissolve) + head_flare) * smoothstep(0.0, 0.22, structure_mask), 0.0, 1.0);
		vec4 bb_rgba = texture(blackbody_lut, vec2(thermal, 0.5));

		// 仅高温白炽浅金核心区触发克制微 HDR（1.0 -> core_hdr），深暗红与写实橙红保持纯正浓郁饱和度
		float hdr_t = smoothstep(0.68, 0.96, thermal);
		vec3 flame_rgb = bb_rgba.rgb * mix(1.0, core_hdr, hdr_t);

		float final_alpha = clamp(bb_rgba.a * structure_mask * depth_fade, 0.0, 0.97);
		if (final_alpha < 0.008) {
			discard;
		}

		ALBEDO = flame_rgb;
		ALPHA = final_alpha;
	}
}
