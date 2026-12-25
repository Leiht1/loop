shader_type canvas_item;

uniform vec4 glow_color : source_color = vec4(1.0, 0.72, 0.35, 1.0);
uniform float hover_strength : hint_range(0.0, 1.5) = 0.0;
uniform float sheen_progress : hint_range(-0.6, 1.6) = -0.6;
uniform float sheen_intensity : hint_range(0.0, 1.5) = 0.45;
uniform float pulse_speed : hint_range(0.0, 8.0) = 2.4;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a <= 0.01) {
		discard;
	}

	// 斜向流光扫面（进场或悬停时掠过卡面）
	float diag = UV.x * 0.75 + UV.y * 0.45;
	float band = exp(-pow((diag - sheen_progress) / 0.11, 2.0));
	float sheen = band * sheen_intensity * (0.55 + hover_strength * 0.55);

	// 悬停时的柔和边缘元素辉光
	vec2 d_edge = min(UV, 1.0 - UV);
	float edge_dist = min(d_edge.x, d_edge.y);
	float rim = 1.0 - smoothstep(0.015, 0.14, edge_dist);
	float breath = 0.82 + 0.18 * sin(TIME * pulse_speed);
	float glow = rim * hover_strength * 0.55 * breath;

	vec3 final_rgb = tex.rgb + glow_color.rgb * (sheen * 0.85 + glow);
	final_rgb += vec3(0.95, 0.94, 0.90) * (sheen * 0.28);
	COLOR = vec4(final_rgb, tex.a) * COLOR;
}
