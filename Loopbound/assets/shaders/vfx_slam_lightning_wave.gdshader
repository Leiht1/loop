shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// =============================================================================
// 通用砸地蓝白落雷母版着色器（vfx_slam_lightning_wave.gdshader）
// shader_role:
//   1 = 天降垂直主落雷 / 外围次级落雷（3 面星形纵长 3D 载体：UV.x 0..1，UV.y 顶 0 -> 砸地 1）
//       - bolt_tex 挂载 tex_slam_lightning_bolt_gray.png（Repeat 关，Clamp）+ 高频锯齿微抖
//       - 高对比度连续锐利白炽主干与清晰分叉（绝不发虚成虚线），0.05s 瞬间击穿 + 高压频闪脆裂
//       - 自然蓝白（白炽芯微 HDR -> 电亮冰蓝 -> 深天蓝，严格压低 R 通道去紫）
//   3 = 高速四散高温金属焊花（极细白金/浅蓝亮丝 + 高频闪烁）
// =============================================================================

uniform int shader_role : hint_range(0, 3) = 1;

uniform sampler2D fire_wave_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D bolt_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D erosion_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D blackbody_lut : source_color, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform float luma_floor : hint_range(0.01, 0.16) = 0.032;
uniform float seed_offset : hint_range(0.0, 64.0) = 0.0;
uniform float surge_progress : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float flash_pulse : hint_range(0.0, 1.6) = 1.0;
uniform float core_hdr : hint_range(1.05, 2.50) = 2.05;
uniform float depth_softness : hint_range(0.02, 1.20) = 0.28;

varying float v_layer_phase;
varying float v_layer_weight;

void vertex() {
	v_layer_phase = COLOR.r;
	v_layer_weight = COLOR.a;
}

float compute_depth_soft(vec2 screen_uv, float frag_view_z, mat4 inv_proj, float soft_dist) {
	float raw_d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 upos = inv_proj * vec4(screen_uv * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(abs(upos.w), 0.00001);
	return clamp(smoothstep(0.0, max(soft_dist, 0.02), scene_z - frag_view_z), 0.0, 1.0);
}

// 严格压低 R 通道去紫，仅极亮白炽主干芯接近中性冷白
vec3 enforce_pure_blue_white(vec3 rgb, float white_core_t, float hdr_cap) {
	vec3 col = rgb;
	col.r = min(col.r, mix(col.g * 0.85, col.b * 0.97, white_core_t));
	col.g = min(col.g, col.b * mix(0.95, 1.00, white_core_t));
	return min(col, vec3(hdr_cap));
}

void fragment() {
	float frag_z = -VERTEX.z;

	if (shader_role == 3) {
		// =====================================================================
		// 高速四散高温金属焊花（极细白金/浅蓝亮丝 + 高频闪烁）
		// =====================================================================
		vec2 p = (UV - vec2(0.5)) * 2.0;
		float d = length(vec2(p.x * 1.65, p.y));
		float core_m = smoothstep(0.90, 0.08, d);
		if (core_m < 0.01) {
			discard;
		}
		float strobe = 0.68 + 0.42 * sin(TIME * 76.0 + COLOR.r * 43.0) * cos(TIME * 53.0 - COLOR.g * 31.0);
		float heat = clamp(core_m * COLOR.a * strobe, 0.0, 1.0);
		vec3 spark_blue = vec3(0.42, 0.84, 1.00);
		vec3 spark_white = vec3(0.96, 0.98, 1.00);
		vec3 spark_col = mix(spark_blue, spark_white, smoothstep(0.30, 0.86, heat));
		float hdr_gain = mix(1.25, 2.25, smoothstep(0.45, 0.94, heat));
		ALBEDO = spark_col * hdr_gain;
		ALPHA = clamp(core_m * core_m * COLOR.a, 0.0, 0.96);
	} else {
		// =====================================================================
		// 天降垂直主落雷 & 外围次级落雷（高对比度连续锐利主干 + 清晰分叉 + 高压频闪）
		// =====================================================================
		float u = clamp(UV.x, 0.0, 1.0);
		float v = clamp(UV.y, 0.0, 1.0);

		// 极速贯通劈落（0.03~0.05s 全程打穿地面）
		float strike_tip = mix(0.24, 1.08, surge_progress);
		if (v > strike_tip + 0.04) {
			discard;
		}
		float strike_reveal = 1.0 - smoothstep(strike_tip - 0.06, strike_tip + 0.02, v);

		// 30Hz 轻微锯齿微抖（克制幅度，保证主干连续锐利绝不发虚成点状）
		float step_t = floor(TIME * 30.0 + v_layer_phase * 7.0);
		float flip_u = (mod(step_t + floor(v_layer_phase * 3.0), 2.0) > 0.5) ? (1.0 - u) : u;
		vec2 j_uv = vec2(flip_u * 2.2 + step_t * 0.19 + seed_offset * 0.17, v * 3.2 - TIME * 4.8 + v_layer_phase);
		float jn1 = texture(erosion_tex, j_uv).r;
		float jn2 = texture(erosion_tex, j_uv * 2.0 + vec2(0.41, 0.19)).r;
		float jitter_n = jn1 * 0.62 + jn2 * 0.38;

		float u_off = (jn1 - 0.5) * 0.028 * (1.0 - abs(flip_u - 0.5) * 1.5);
		float v_off = (jn2 - 0.5) * 0.014;
		vec2 b_uv = clamp(vec2(flip_u + u_off, v + v_off), vec2(0.004), vec2(0.996));

		// 双点轻微横向加粗采样：强化中心白炽主干厚度与连续性，同时保留分叉细枝
		float raw_c = texture(bolt_tex, b_uv).r;
		float raw_l = texture(bolt_tex, clamp(b_uv + vec2(-0.0045, 0.0), vec2(0.004), vec2(0.996))).r;
		float raw_r = texture(bolt_tex, clamp(b_uv + vec2(0.0045, 0.0), vec2(0.004), vec2(0.996))).r;
		float raw_bolt = max(raw_c, max(raw_l, raw_r) * 0.86);

		// 拉高对比度：小阈值压掉暗底噪至 0，快速拉升主干与分叉亮度
		float bolt_luma = smoothstep(luma_floor, 0.66, raw_bolt);
		if (bolt_luma < 0.015) {
			discard;
		}

		float side_guard = smoothstep(0.0, 0.08, u) * smoothstep(1.0, 0.92, u);
		float top_guard = smoothstep(0.0, 0.06, v);
		float depth_fade = compute_depth_soft(SCREEN_UV, frag_z, INV_PROJECTION_MATRIX, max(depth_softness, 0.20));

		// 末段高频脆裂消散：细枝先脆断，高能主干最后随频闪熄灭
		float survival = bolt_luma * 0.78 + jitter_n * 0.28;
		float diss_thresh = dissolve_progress * 1.38;
		float crackle_dissolve = smoothstep(diss_thresh - 0.05, diss_thresh + 0.07, survival);

		float mask = side_guard * top_guard * strike_reveal * crackle_dissolve * v_layer_weight;
		if (mask < 0.01) {
			discard;
		}

		// 高压频闪脉冲驱动亮度明暗跳动
		float pulse = clamp(flash_pulse, 0.12, 1.45);
		float energy = clamp(bolt_luma * pulse, 0.0, 1.0);
		vec4 lut_rgba = texture(blackbody_lut, vec2(energy, 0.5));
		float white_core_t = smoothstep(0.64, 0.92, bolt_luma * min(pulse, 1.18));
		vec3 col = lut_rgba.rgb * mix(1.08, core_hdr, white_core_t) * mix(0.65, 1.15, clamp(pulse, 0.0, 1.2));
		col = enforce_pure_blue_white(col, white_core_t, core_hdr);

		float final_alpha = clamp(lut_rgba.a * smoothstep(0.02, 0.28, bolt_luma) * mask * depth_fade * clamp(pulse, 0.35, 1.0), 0.0, 0.98);
		if (final_alpha < 0.01) {
			discard;
		}
		ALBEDO = col;
		ALPHA = final_alpha;
	}
}
