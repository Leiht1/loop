shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 5.0) = 1.25;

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
	vec3 view_dir = normalize(-VERTEX);
	vec3 norm = normalize(NORMAL);
	float ndv = abs(dot(norm, view_dir));
	float edge_fade = pow(1.0 - ndv, 1.8);

	float h = UV.y;
	float vert_fade = smoothstep(0.0, 0.10, h) * smoothstep(1.0, 0.22, h);

	// Translucent Swirling Emerald-Gold Dragon Storm Helices + Crisp Fine Lightning Arcs (NEVER opaque white!)
	float twist_u = UV.x * 6.0 + h * 3.8 - TIME * 3.2;
	float n1 = noise2(vec2(twist_u * 2.2, h * 7.0 - TIME * 4.5));
	float n2 = noise2(vec2(twist_u * 4.8 + n1 * 1.8, h * 13.0 - TIME * 8.0));
	float helix = pow(max(0.0, sin(twist_u * 3.14159)), 6.0) * (0.35 + 0.65 * n1);
	float lightning = pow(1.0 - abs(n2 * 2.0 - 1.0), 14.0);

	float life = 1.0 - progress;
	vec3 jade = vec3(0.08, 0.72, 0.54);
	vec3 gold = vec3(0.98, 0.74, 0.20);
	vec3 bolt = vec3(0.94, 0.98, 0.90);

	vec3 col = jade * (0.28 + helix * 1.15) + gold * (helix * 0.75 + edge_fade * 0.55) + bolt * (lightning * 2.2);
	float alpha = clamp((helix * 0.42 + edge_fade * 0.26 + lightning * 0.65) * vert_fade * pow(life, 1.25), 0.0, 0.55);

	ALBEDO = col;
	EMISSION = col * intensity * pow(life, 0.95);
	ALPHA = alpha;
}
