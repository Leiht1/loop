shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float intensity = 0.0;
uniform float finisher = 0.0;

void fragment() {
	float age = UV.x;
	float span = UV.y;
	float life = pow(age, 0.72);
	float tip = 0.82 + 0.13 * age;
	float cutting_edge = exp(-abs(span - tip) * 50.0);
	float echo = exp(-abs(span - tip + 0.19) * 38.0);
	float shear = smoothstep(0.05, 0.42, span) * (1.0 - smoothstep(tip - 0.05, tip + 0.07, span));
	float streak = pow(0.5 + 0.5 * cos(span * 94.0 + age * 14.0), 10.0);
	ALBEDO = vec3(0.22, 0.59, 1.0);
	EMISSION = vec3(0.42, 0.92, 1.3) * (shear + (3.25 + 4.2 * finisher) * cutting_edge) + vec3(0.79, 0.95, 1.0) * echo * 0.9;
	ALPHA = intensity * life * ((0.27 + 0.32 * finisher) * shear + 1.15 * cutting_edge + 0.38 * echo + 0.22 * streak * shear);
}

