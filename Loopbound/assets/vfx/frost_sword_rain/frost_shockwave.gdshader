shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 10.0) = 4.2;
uniform vec3 ring_color : source_color = vec3(0.24, 0.76, 1.0);
uniform vec3 core_color : source_color = vec3(0.92, 0.99, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);

	float front = mix(0.06, 0.95, pow(progress, 0.58));
	float jagged = (noise2(vec2(ang * 5.0, progress * 3.0)) - 0.5) * 0.075;
	float dist = r - (front + jagged);

	// Crisp razor frost shockfront + trailing ice mist wake
	float band = exp(-pow(dist / mix(0.032, 0.068, progress), 2.0));
	float wake = smoothstep(front - 0.34, front, r) * smoothstep(front + 0.04, front - 0.02, r)
		* noise2(vec2(ang * 9.0, r * 12.0 - TIME * 2.0)) * 0.55;
	float rays = smoothstep(0.55, 0.95, abs(sin(ang * 12.0))) * band * 0.55;

	float fade = smoothstep(0.0, 0.05, progress) * (1.0 - smoothstep(0.38, 1.0, progress));
	float mask = (band + wake + rays) * fade * smoothstep(1.0, 0.88, r);

	vec3 col = mix(ring_color, core_color, clamp(band * 0.95 + rays * 0.5, 0.0, 1.0));
	ALBEDO = col * intensity;
	ALPHA = clamp(mask, 0.0, 1.0);
}
