shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 工业标准阴天中性灰棚测试地面着色器（中性哑光板岩灰 #2E333B ~ #363C45 + 克制浅灰/淡古铜标尺 + 视角自适应正向数字）
uniform vec3 base_color_dark : source_color = vec3(0.1804, 0.2000, 0.2314);   // #2E333B 中性板岩灰（暗部）
uniform vec3 base_color_light : source_color = vec3(0.2118, 0.2353, 0.2706);  // #363C45 中性板岩灰（浅部）
uniform vec3 grid_line_color : source_color = vec3(0.580, 0.620, 0.678);      // 柔和浅灰网格线
uniform vec3 ring_bronze_color : source_color = vec3(0.660, 0.560, 0.415);    // 柔和淡古铜刻度环（4m / 5m / 10m）
uniform vec3 label_color : source_color = vec3(0.680, 0.655, 0.595);          // 柔和浅灰米数数字标尺
uniform vec2 grid_center = vec2(0.0, 0.0);

varying vec2 world_xz;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 3x5 清晰工程数字位图（ch: 0..5）
float sample_digit_3x5(int ch, vec2 uv) {
	if (uv.x < 0.0 || uv.x >= 1.0 || uv.y < 0.0 || uv.y >= 1.0) {
		return 0.0;
	}
	int col = clamp(int(floor(uv.x * 3.0)), 0, 2);
	int row = clamp(int(floor(uv.y * 5.0)), 0, 4);
	int row_mask = 0;
	if (ch == 0) {
		row_mask = (row == 0 || row == 4) ? 7 : 5;
	} else if (ch == 1) {
		if (row == 0) { row_mask = 2; }
		else if (row == 1) { row_mask = 6; }
		else if (row == 4) { row_mask = 7; }
		else { row_mask = 2; }
	} else if (ch == 2) {
		if (row == 1) { row_mask = 1; }
		else if (row == 3) { row_mask = 4; }
		else { row_mask = 7; }
	} else if (ch == 3) {
		if (row == 1 || row == 3) { row_mask = 1; }
		else { row_mask = 7; }
	} else if (ch == 4) {
		if (row == 0 || row == 1) { row_mask = 5; }
		else if (row == 2) { row_mask = 7; }
		else { row_mask = 1; }
	} else if (ch == 5) {
		if (row == 1) { row_mask = 4; }
		else if (row == 3) { row_mask = 1; }
		else { row_mask = 7; }
	}
	int bit_val = (row_mask >> (2 - col)) & 1;
	return float(bit_val);
}

// 5x5 小写字母 'm' 位图
float sample_letter_m(vec2 uv) {
	if (uv.x < 0.0 || uv.x >= 1.0 || uv.y < 0.0 || uv.y >= 1.0) {
		return 0.0;
	}
	int col = clamp(int(floor(uv.x * 5.0)), 0, 4);
	int row = clamp(int(floor(uv.y * 5.0)), 0, 4);
	int row_mask = 0;
	if (row == 1) {
		row_mask = 27; // 11011
	} else if (row >= 2) {
		row_mask = 21; // 10101
	}
	int bit_val = (row_mask >> (4 - col)) & 1;
	return float(bit_val);
}

// 绘制单数字米数标签（如 "1m" .. "5m"），按相机水平右/下方向投影，确保任意视角下正向可读、不左右镜像
float draw_single_meter_label(vec2 lp, vec2 center, vec2 cam_right, vec2 cam_down, int digit_val) {
	float h = 0.24;
	float dw = 0.135;
	float gap = 0.04;
	float mw = 0.19;
	float total_w = dw + gap + mw;
	vec2 rel = lp - center;
	vec2 q = vec2(dot(rel, cam_right) + total_w * 0.5, dot(rel, cam_down) + h * 0.5);
	if (q.y < 0.0 || q.y > h || q.x < 0.0 || q.x > total_w) {
		return 0.0;
	}
	float d_mask = sample_digit_3x5(digit_val, vec2(q.x / dw, q.y / h));
	float m_mask = sample_letter_m(vec2((q.x - dw - gap) / mw, q.y / h));
	return max(d_mask, m_mask);
}

// 绘制双数字 "10m" 标签（相机视角自适应正向投影）
float draw_ten_meter_label(vec2 lp, vec2 center, vec2 cam_right, vec2 cam_down) {
	float h = 0.26;
	float dw = 0.14;
	float gap = 0.04;
	float mw = 0.20;
	float total_w = dw * 2.0 + gap * 2.0 + mw;
	vec2 rel = lp - center;
	vec2 q = vec2(dot(rel, cam_right) + total_w * 0.5, dot(rel, cam_down) + h * 0.5);
	if (q.y < 0.0 || q.y > h || q.x < 0.0 || q.x > total_w) {
		return 0.0;
	}
	float d1 = sample_digit_3x5(1, vec2(q.x / dw, q.y / h));
	float d0 = sample_digit_3x5(0, vec2((q.x - dw - gap) / dw, q.y / h));
	float lm = sample_letter_m(vec2((q.x - (dw + gap) * 2.0) / mw, q.y / h));
	return max(max(d1, d0), lm);
}

float ring_aa(float r, float target_r, float half_w, float dr) {
	return 1.0 - smoothstep(half_w, half_w + dr * 1.45, abs(r - target_r));
}

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 lp = world_xz - grid_center;
	float r = length(lp);
	vec2 fw = max(fwidth(lp), vec2(0.002));
	float dr = max(fwidth(r), 0.002);

	// 1. 中性哑光板岩灰底板（#2E333B ~ #363C45，高粗糙度无镜面泛白）
	float macro_n = value_noise(world_xz * 0.36);
	float mid_n = value_noise(world_xz * 2.2 + vec2(3.7, 9.1));
	float micro_n = value_noise(world_xz * 19.0);
	float basalt_mix = clamp(macro_n * 0.58 + mid_n * 0.28 + micro_n * 0.14, 0.0, 1.0);
	vec3 albedo = mix(base_color_dark, base_color_light, basalt_mix);
	// 极微弱哑光微粒起伏，保证黑烟、焦痕、深色主角与高亮火雷同时清晰可读
	albedo *= (0.96 + 0.08 * micro_n);

	// 2. 极度克制的 1m x 1m 细线虚线网格 + 5m 辅助基准线（超出 16m 平滑隐入暗夜）
	float grid_fade = 1.0 - smoothstep(13.5, 22.0, r);
	vec2 cell_dist = abs(fract(lp - 0.5) - 0.5);
	float line_x = 1.0 - smoothstep(0.008, 0.008 + fw.x * 1.35, cell_dist.x);
	float line_z = 1.0 - smoothstep(0.008, 0.008 + fw.y * 1.35, cell_dist.y);
	// 1m 虚线切分（每米 4 段虚线，柔边抗锯齿）
	float dash_y = smoothstep(0.10, 0.16, fract(lp.y * 4.0)) * (1.0 - smoothstep(0.62, 0.68, fract(lp.y * 4.0)));
	float dash_x = smoothstep(0.10, 0.16, fract(lp.x * 4.0)) * (1.0 - smoothstep(0.62, 0.68, fract(lp.x * 4.0)));
	float dashed_grid = max(line_x * dash_y, line_z * dash_x) * grid_fade;

	// 5m 大格主基准虚线
	vec2 major_dist = abs(fract(lp / 5.0 - 0.5) - 0.5) * 5.0;
	float major_x = 1.0 - smoothstep(0.011, 0.011 + fw.x * 1.4, major_dist.x);
	float major_z = 1.0 - smoothstep(0.011, 0.011 + fw.y * 1.4, major_dist.y);
	float major_grid = max(major_x, major_z) * grid_fade;

	// 中央十字坐标校准点
	float cross_x = (1.0 - smoothstep(0.012, 0.012 + fw.x * 1.3, abs(lp.x))) * step(abs(lp.y), 0.48);
	float cross_z = (1.0 - smoothstep(0.012, 0.012 + fw.y * 1.3, abs(lp.y))) * step(abs(lp.x), 0.48);
	float center_cross = max(cross_x, cross_z);

	// 3. 同心距离标尺环：1m / 2m / 3m / 4m / 5m / 10m
	float r1 = ring_aa(r, 1.0, 0.010, dr);
	float r2 = ring_aa(r, 2.0, 0.010, dr);
	float r3 = ring_aa(r, 3.0, 0.011, dr);
	float r4 = ring_aa(r, 4.0, 0.016, dr); // 4.0m 爆雷共鸣核心量程标尺
	float r5 = ring_aa(r, 5.0, 0.013, dr);
	float r10 = ring_aa(r, 10.0, 0.018, dr);

	// 3.8m / 4.2m 爆雷共鸣误差包络短刻度线（四主轴方向极细标尺）
	float near_axis = max(step(abs(lp.x), 0.24), step(abs(lp.y), 0.24));
	float res_band_ticks = max(ring_aa(r, 3.8, 0.009, dr), ring_aa(r, 4.2, 0.009, dr)) * near_axis;

	float minor_rings = max(max(r1, r2), r3);
	float major_rings = max(max(r4, r5), r10);

	// 4. 地面米数标尺数字（基于相机水平右/下投影，彻底杜绝任何视角下的左右镜像与倒置）
	vec2 raw_cam_right = vec2(INV_VIEW_MATRIX[0].x, INV_VIEW_MATRIX[0].z);
	float right_len = length(raw_cam_right);
	vec2 cam_right = (right_len > 0.001) ? (raw_cam_right / right_len) : vec2(1.0, 0.0);
	vec2 cam_down = vec2(-cam_right.y, cam_right.x);

	float lbl_mask = 0.0;
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(0.32, 1.0 - 0.18), cam_right, cam_down, 1));
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(0.32, 2.0 - 0.18), cam_right, cam_down, 2));
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(0.32, 3.0 - 0.18), cam_right, cam_down, 3));
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(0.32, 4.0 - 0.18), cam_right, cam_down, 4));
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(0.32, 5.0 - 0.18), cam_right, cam_down, 5));
	lbl_mask = max(lbl_mask, draw_ten_meter_label(lp, vec2(0.36, 10.0 - 0.20), cam_right, cam_down));

	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(0.32, -1.0 + 0.18), cam_right, cam_down, 1));
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(0.32, -2.0 + 0.18), cam_right, cam_down, 2));
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(0.32, -3.0 + 0.18), cam_right, cam_down, 3));
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(0.32, -4.0 + 0.18), cam_right, cam_down, 4));
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(0.32, -5.0 + 0.18), cam_right, cam_down, 5));
	lbl_mask = max(lbl_mask, draw_ten_meter_label(lp, vec2(0.36, -10.0 + 0.20), cam_right, cam_down));

	// 沿 +X / -X 轴补充 4m 与 5m 标尺，方便侧视角观测爆雷半径
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(4.0 + 0.28, 0.0), cam_right, cam_down, 4));
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(-4.0 - 0.28, 0.0), cam_right, cam_down, 4));
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(5.0 + 0.28, 0.0), cam_right, cam_down, 5));
	lbl_mask = max(lbl_mask, draw_single_meter_label(lp, vec2(-5.0 - 0.28, 0.0), cam_right, cam_down, 5));

	// 柔和浅灰网格与淡古铜标尺叠色（透明度严格克制在 0.25 ~ 0.35，无自发光泛白）
	albedo = mix(albedo, grid_line_color, dashed_grid * 0.25);
	albedo = mix(albedo, mix(grid_line_color, ring_bronze_color, 0.35), major_grid * 0.28);
	albedo = mix(albedo, mix(grid_line_color, ring_bronze_color, 0.35), minor_rings * 0.29);
	albedo = mix(albedo, ring_bronze_color, max(major_rings * 0.34, res_band_ticks * 0.30));
	albedo = mix(albedo, ring_bronze_color, center_cross * 0.34);
	albedo = mix(albedo, label_color, lbl_mask * 0.35);

	ALBEDO = albedo;
	EMISSION = vec3(0.0);
	METALLIC = 0.0;
	SPECULAR = 0.08;
	ROUGHNESS = mix(0.84, 0.86, micro_n);
}
