shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 ink_color : source_color = vec4(0.02, 0.05, 0.14, 1.0);
uniform vec4 rim_tint : source_color = vec4(0.08, 0.28, 0.62, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.78;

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
	float along = UV.x;
	float across = UV.y;
	float n = noise2(vec2(along * 7.5 - TIME * 4.0, across * 5.0));
	float n2 = noise2(vec2(along * 16.0 - TIME * 8.0, across * 9.0));
	float erosion = n * 0.65 + n2 * 0.35;
	float head_tail = smoothstep(0.0, 0.16, along) * smoothstep(1.0, 0.84, along);
	float band = smoothstep(0.08, 0.45, across) * smoothstep(1.0, 0.78, across);
	float cut = smoothstep(0.22 + (1.0 - COLOR.a) * 0.48, 0.68, erosion * 0.75 + band * 0.55);
	ALBEDO = mix(ink_color.rgb, rim_tint.rgb, smoothstep(0.55, 0.95, across) * 0.45);
	ALPHA = COLOR.a * opacity * head_tail * band * cut;
}
