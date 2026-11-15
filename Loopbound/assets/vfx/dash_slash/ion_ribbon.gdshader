shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

void fragment() {
	float age = UV.x;
	float span = UV.y;
	float rim = mix(0.55, 0.97, pow(age, 0.6));
	float edge = rim - span;
	float mask = smoothstep(-0.008, 0.045, edge) * smoothstep(0.0, 0.42, span);
	float flow = sin(age * 52.0 + span * 25.0) * sin(age * 17.0 - span * 42.0);
	float fibers = pow(0.5 + 0.5 * sin(span * 84.0 + flow * 2.5 + age * 13.0), 9.0);
	float spine = exp(-abs(edge - 0.023) * 72.0);
	float fringe = exp(-abs(edge + 0.012) * 24.0);
	vec3 blue = vec3(0.10, 0.30, 1.0);
	vec3 cyan = vec3(0.23, 0.91, 1.0);
	ALBEDO = blue;
	EMISSION = mix(blue, cyan, smoothstep(0.3, 0.96, span)) * (0.52 + fibers * 0.9)
		+ vec3(0.75, 0.95, 1.0) * spine * 3.0;
	ALPHA = COLOR.a * (mask * (0.23 + 0.34 * fibers + 0.7 * spine) + fringe * 0.16);
}
