shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform vec4 deep_color : source_color = vec4(0.09, 0.16, 0.96, 1.0);
uniform vec4 mid_color : source_color = vec4(0.12, 0.86, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.92, 0.99, 1.0, 1.0);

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
	// UV.x: 0 (oldest tail) -> 1 (fresh blade head); UV.y: 0 (inner hilt) -> 1 (outer energy tip)
	float along = UV.x;
	float span = UV.y;
	float life = COLOR.a;

	float n1 = noise2(vec2(along * 9.0 - TIME * 12.0, span * 5.0));
	float n2 = noise2(vec2(along * 22.0 - TIME * 24.0, span * 11.0 + n1 * 2.2));
	float electric = pow(abs(sin(span * 24.0 + n1 * 6.0 - along * 14.0)), 6.0);

	// Taper width smoothly toward tail and sharpen the outer blade rim.
	float rim = mix(0.42, 0.96, pow(along, 0.45)) + (n2 - 0.5) * 0.08 * (1.0 - along * 0.5);
	float edge_dist = rim - span;
	float body_mask = smoothstep(-0.02, 0.06, edge_dist) * smoothstep(0.02, 0.36, span);
	float tail_fade = smoothstep(0.0, 0.22, along) * smoothstep(1.0, 0.92, along);

	// Razor-hot leading blade spine + electric outer crackle.
	float spine = exp(-abs(edge_dist - 0.03) * 46.0) * smoothstep(0.12, 0.85, along);
	float secondary_arc = exp(-abs(span - (rim - 0.16) + (n1 - 0.5) * 0.09) * 32.0) * smoothstep(0.15, 0.9, along);
	float crackle = smoothstep(0.45, 0.92, n2 * 0.7 + electric * 0.5) * body_mask;

	// Dissolve eroded wisps as life fades.
	float dissolve = smoothstep(1.0 - life, 1.0 - life + 0.38, n1 * 0.65 + n2 * 0.35 + spine * 0.55 + 0.12);

	vec3 col = mix(deep_color.rgb, mid_color.rgb, smoothstep(0.15, 0.82, span));
	vec3 hdr = col * (1.45 + crackle * 2.2)
		+ mid_color.rgb * secondary_arc * 2.8
		+ core_color.rgb * spine * 6.2;

	ALBEDO = col;
	EMISSION = hdr * life * tail_fade;
	ALPHA = clamp(life * tail_fade * dissolve * (body_mask * (0.48 + crackle * 0.55) + spine * 0.95 + secondary_arc * 0.55), 0.0, 1.0);
}
