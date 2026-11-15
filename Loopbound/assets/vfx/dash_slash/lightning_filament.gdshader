shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float core = exp(-across * across * 76.0);
	float corona = exp(-across * across * 5.5) * (1.0 - smoothstep(0.62, 1.0, across));

	ALBEDO = vec3(0.05, 0.32, 1.0);
	EMISSION = vec3(0.19, 0.54, 1.0) * corona * 1.7 + vec3(0.86, 0.98, 1.0) * core * 5.5;
	ALPHA = COLOR.a * (0.23 * corona + 0.77 * core);
}
