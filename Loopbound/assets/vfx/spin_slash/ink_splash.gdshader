shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

void vertex() {
	// Align Y along the particle's flight velocity while facing the camera cleanly.
	vec3 pos_world = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 up = normalize(MODEL_MATRIX[1].xyz);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - pos_world);
	vec3 right = cross(up, to_cam);
	if (dot(right, right) < 0.0001) {
		right = normalize(MODEL_MATRIX[0].xyz);
	} else {
		right = normalize(right);
	}
	vec3 fwd = normalize(cross(right, up));
	mat4 aligned = mat4(
		vec4(right * sx, 0.0),
		vec4(up * sy, 0.0),
		vec4(fwd, 0.0),
		vec4(pos_world, 1.0)
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * aligned;
}

void fragment() {
	// Sleek calligraphic ink-splatter teardrop / brush-flick aligned with particle velocity!
	vec2 p = UV * 2.0 - 1.0;
	float head_y = p.y - 0.18;
	float width = mix(0.18, 0.62, smoothstep(-1.0, 0.55, p.y)) * (1.0 - smoothstep(0.55, 1.0, p.y));
	float dx = abs(p.x) / max(width, 0.02);
	float dy = abs(head_y) / 0.82;
	float shape = 1.0 - smoothstep(0.55, 1.0, length(vec2(dx * 0.78, dy)));
	float core = 1.0 - smoothstep(0.15, 0.70, length(vec2(dx * 0.85, dy)));
	vec3 ink = mix(vec3(0.08, 0.10, 0.13), vec3(0.01, 0.012, 0.016), core);
	ALBEDO = ink;
	ALPHA = shape * COLOR.a;
}
