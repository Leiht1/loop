shader_type spatial;
render_mode cull_disabled, shadows_disabled;

void fragment() {
	float down = UV.y - TIME * 0.47;
	float threads = sin(UV.x * 78.0 + sin(down * 16.0) * 1.2);
	float spray = smoothstep(0.20, 0.95, sin(down * 38.0 + UV.x * 13.0) * sin(down * 16.0 - UV.x * 51.0));
	float feather = smoothstep(0.0, 0.15, UV.x) * smoothstep(0.0, 0.18, 1.0 - UV.x);
	ALBEDO = mix(vec3(0.34, 0.56, 0.64), vec3(0.84, 0.95, 0.99), 0.48 + threads * 0.19 + spray * 0.3);
	EMISSION = ALBEDO * 0.18;
	ROUGHNESS = 0.52;
	ALPHA = feather * smoothstep(0.0, 0.1, UV.y) * smoothstep(0.0, 0.13, 1.0 - UV.y) * 0.85;
}
