shader_type spatial;
render_mode cull_disabled;

void vertex() {
	vec3 anchor = MODEL_MATRIX[3].xyz;
	float wave = sin(TIME * 1.8 + anchor.x * 0.59 + anchor.z * 0.27);
	VERTEX.xz += vec2(0.53, 0.37) * wave * UV.y * UV.y * 0.12;
}

void fragment() {
	vec3 root_color = vec3(0.036, 0.075, 0.019);
	vec3 tip_color = vec3(0.24, 0.36, 0.074);
	ALBEDO = mix(root_color, tip_color, UV.y) * COLOR.rgb;
	BACKLIGHT = ALBEDO * 0.48;
	ROUGHNESS = 0.86;
}
