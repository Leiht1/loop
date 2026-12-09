shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 glow_color : source_color = vec4(0.18, 0.86, 1.0, 1.0);

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	float along = UV.y;
	float across = (UV.x - 0.5) * 2.0;
	float n = noise2(vec2(along * 12.0, 3.7));
	float jagged = (n - 0.5) * 0.42 + (noise2(vec2(along * 29.0, 1.2)) - 0.5) * 0.22;
	float dist = abs(across - jagged);

	float ends = smoothstep(0.0, 0.10, along) * smoothstep(1.0, 0.86, along);
	float scorch = smoothstep(0.55, 0.05, dist) * ends;
	float crack = exp(-dist * 26.0) * ends;
	float heat = pow(1.0 - progress, 1.85);
	float alpha_fade = 1.0 - smoothstep(0.45, 1.0, progress);

	vec3 char_col = vec3(0.04, 0.05, 0.09);
	vec3 hot_col = mix(glow_color.rgb, vec3(0.92, 0.99, 1.0), smoothstep(0.35, 0.9, crack));
	ALBEDO = mix(char_col, hot_col, clamp(crack * heat, 0.0, 1.0));
	EMISSION = hot_col * crack * heat * 5.2;
	ALPHA = clamp((scorch * 0.62 + crack * heat * 0.95) * alpha_fade, 0.0, 0.95);
}
