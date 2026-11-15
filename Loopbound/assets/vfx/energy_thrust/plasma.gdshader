shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.08, 0.56, 1.0, 1.0);
uniform float strength = 1.0;
uniform int shape = 0;
uniform bool billboard = false;

void vertex() {
	if (billboard) {
		vec3 origin = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
		MODELVIEW_MATRIX = mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(origin, 1.0)
		);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float intensity = 0.0;
	vec3 light_color = tint.rgb;
	if (shape == 0) {
		// UV.x = 1 at the needle tip. Layer a white spine, blue shell and ion fringe.
		float u = UV.x;
		float width = max(0.025, pow(sin(u * PI), 0.7));
		float turbulence = sin(u * 31.0 - TIME * 47.0) * sin(u * 17.0 + TIME * 33.0);
		float y = abs(p.y + turbulence * 0.09 * (1.0 - u)) / width;
		float core = exp(-y * y * 23.0);
		float shell = exp(-y * y * 6.0) * (0.72 + 0.28 * turbulence);
		float fringe = exp(-y * y * 1.7) * 0.22;
		intensity = (core * 0.8 + shell * 0.48 + fringe) * smoothstep(0.0, 0.65, u) * (1.0 - smoothstep(0.96, 1.0, u));
		light_color = mix(tint.rgb, vec3(0.70, 0.94, 1.0), core);
	} else if (shape == 3) {
		float span = abs(p.x);
		float edge = 1.0 - smoothstep(0.35, 1.0, UV.y);
		float cutting_line = exp(-UV.y * UV.y * 92.0);
		float grain = sin(UV.x * 73.0 - TIME * 24.0) * sin(UV.x * 29.0 + TIME * 17.0);
		intensity = (edge * (0.56 + grain * 0.12) + cutting_line * 0.75)
			* (1.0 - smoothstep(0.72, 1.0, span));
		light_color = mix(tint.rgb, vec3(0.66, 0.91, 1.0), cutting_line);
	} else if (shape == 1) {
		float angle = atan(p.y, p.x);
		float edge = abs(length(p) - 0.75 + sin(angle * 5.0 + TIME * 22.0) * 0.045);
		float ripple = 0.68 + 0.32 * sin(angle * 7.0 - TIME * 18.0);
		intensity = exp(-edge * 24.0) * ripple;
	} else {
		float radius = length(p);
		float cross_flare = exp(-abs(p.x * p.y) * 38.0) * exp(-radius * 4.0);
		float orb = exp(-radius * radius * 15.0);
		intensity = (orb + cross_flare) * (1.0 - smoothstep(0.55, 1.0, radius));
		light_color = mix(tint.rgb, vec3(0.78, 0.95, 1.0), orb);
	}
	ALBEDO = light_color * 2.1;
	ALPHA = clamp(intensity * strength, 0.0, 1.0);
}
