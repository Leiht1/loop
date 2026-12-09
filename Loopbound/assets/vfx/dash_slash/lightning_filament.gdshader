shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform vec4 outer_color : source_color = vec4(0.10, 0.24, 1.0, 1.0);
uniform vec4 mid_color : source_color = vec4(0.24, 0.88, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.94, 0.99, 1.0, 1.0);

void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float pulse = 0.78 + 0.22 * sin(UV.x * 26.0 - TIME * 42.0);
	float core = exp(-across * across * 64.0);
	float corona = exp(-across * across * 4.8) * (1.0 - smoothstep(0.60, 1.0, across));
	float tip_fade = smoothstep(0.0, 0.08, UV.x) * smoothstep(1.0, 0.88, UV.x);

	ALBEDO = outer_color.rgb;
	EMISSION = (mix(outer_color.rgb, mid_color.rgb, 0.65) * corona * 2.6 + core_color.rgb * core * 7.8) * pulse;
	ALPHA = COLOR.a * tip_fade * (0.30 * corona + 0.88 * core);
}
