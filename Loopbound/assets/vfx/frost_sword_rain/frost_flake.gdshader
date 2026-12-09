shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

uniform vec3 outer_color : source_color = vec3(0.24, 0.76, 1.0);
uniform vec3 core_color : source_color = vec3(0.92, 0.99, 1.0);
uniform float emission_strength : hint_range(0.4, 6.0) = 1.9;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		MAIN_CAM_INV_VIEW_MATRIX[0],
		MAIN_CAM_INV_VIEW_MATRIX[1],
		MAIN_CAM_INV_VIEW_MATRIX[2],
		MODEL_MATRIX[3]
	);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0)
	);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);
	// Crisp 6-pointed glacial snowflake crystal + soft diamond core glow
	float star6 = pow(abs(cos(ang * 3.0)), 6.0);
	float arms = exp(-pow(r / (0.28 + 0.58 * star6), 2.2));
	float core = exp(-r * r * 14.0);
	float mask = clamp(arms * 0.72 + core * 0.95, 0.0, 1.0) * smoothstep(1.0, 0.65, r);
	vec3 col = mix(outer_color, core_color, clamp(core * 1.1 + star6 * 0.35, 0.0, 1.0));
	ALBEDO = col * emission_strength;
	ALPHA = mask * 0.85;
}
