shader_type canvas_item;

// Loopbound 通用 UI 图标“去矩形”裁剪与黑底抠像着色器
// - 支持八角切角 / 圆形 / 六角形 / 柔边渐隐矩形 SDF 裁剪
// - 支持内置黑底转透明（Luma-to-Alpha），适配 Nano Banana 纯黑 #000000 底生成图

// 裁剪形状：0 = 八角切角，1 = 圆形，2 = 六角形，3 = 柔边羽化矩形
uniform int shape_mode : hint_range(0, 3) = 0;
// 八角斜切比例（相对半短边）
uniform float chamfer_ratio : hint_range(0.0, 0.48) = 0.24;
// 裁剪内缩比例（防止方图边角漏出槽框）
uniform float radius_scale : hint_range(0.5, 1.0) = 0.96;
// 边缘抗锯齿/羽化宽度
uniform float edge_softness : hint_range(0.002, 0.25) = 0.022;
// 宽高比（宽 / 高），默认 1.0 适配正方形图标
uniform float aspect_ratio : hint_range(0.2, 5.0) = 1.0;

// 可选：黑底转透明（用于直接接入纯黑 #000000 底的 Nano Banana 生成图）
uniform bool luma_to_alpha = false;
uniform float luma_threshold : hint_range(0.0, 0.5) = 0.08;
uniform float luma_feather : hint_range(0.01, 0.5) = 0.14;
uniform float alpha_boost : hint_range(0.5, 2.5) = 1.15;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

float sd_chamfer_box(vec2 p, vec2 b, float c) {
	vec2 q = abs(p) - b;
	float box_d = max(q.x, q.y);
	float diag_d = (abs(p.x) + abs(p.y) - (b.x + b.y - c)) * 0.70710678;
	return max(box_d, diag_d);
}

float sd_hexagon_pointy(vec2 p, float r) {
	const vec3 k = vec3(-0.866025404, 0.5, 0.577350269);
	vec2 q = abs(p);
	q -= 2.0 * min(dot(k.xy, q), 0.0) * k.xy;
	q -= vec2(clamp(q.x, -k.z * r, k.z * r), r);
	return length(q) * sign(q.y);
}

float eval_cutout_sdf(vec2 p, vec2 half_ext) {
	float min_ext = min(half_ext.x, half_ext.y);
	if (shape_mode == 1) {
		return length(p) - min_ext;
	} else if (shape_mode == 2) {
		return sd_hexagon_pointy(p, min_ext * 0.94);
	} else if (shape_mode == 3) {
		vec2 q = abs(p) - half_ext;
		return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
	}
	float c = min_ext * 2.0 * clamp(chamfer_ratio, 0.0, 0.48);
	return sd_chamfer_box(p, half_ext, c);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float ar = max(aspect_ratio, 0.2);
	vec2 p = (UV - vec2(0.5)) * 2.0;
	p.x *= ar;
	vec2 half_ext = vec2(ar, 1.0) * clamp(radius_scale, 0.5, 1.0);

	float d = eval_cutout_sdf(p, half_ext);
	float soft = max(edge_softness, 0.002);
	float shape_mask = 1.0 - smoothstep(-soft, soft, d);

	float alpha_out = tex.a;
	if (luma_to_alpha) {
		float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
		float peak = max(tex.r, max(tex.g, tex.b));
		float key_val = max(luma, peak * 0.85);
		float luma_mask = smoothstep(luma_threshold, luma_threshold + max(luma_feather, 0.005), key_val);
		alpha_out = clamp(tex.a * luma_mask * alpha_boost, 0.0, 1.0);
	}

	alpha_out *= shape_mask;
	COLOR = vec4(tex.rgb * v_modulate.rgb, alpha_out * v_modulate.a);
}
