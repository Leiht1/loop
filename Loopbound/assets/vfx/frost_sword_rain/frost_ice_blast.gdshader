shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 8.0) = 2.6;
uniform vec3 outer_color : source_color = vec3(0.16, 0.66, 1.0);
uniform vec3 core_color : source_color = vec3(0.92, 0.99, 1.0);

varying vec3 local_pos;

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

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	// Hollow crystalline blast shell: bright Fresnel shock shell + sharp spiderwebbing ice fracture veins
	float shell = pow(1.0 - ndv, 2.2);
	float ang = atan(local_pos.z, local_pos.x);
	float n1 = noise2(vec2(ang * 4.5, local_pos.y * 6.0 - progress * 3.5));
	float n2 = noise2(vec2(ang * 10.0 + 1.7, local_pos.y * 12.0 + progress * 2.0));
	float crack = smoothstep(0.12, 0.02, abs(n1 - 0.5)) * 0.9 + smoothstep(0.10, 0.02, abs(n2 - 0.5)) * 0.55;

	// Clean bottom clipping so dome sits flush on the courtyard
	float bottom_mask = smoothstep(-0.05, 0.14, local_pos.y);
	float life = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.28, 1.0, progress));

	float mask = (shell * 0.95 + crack * (0.35 + shell * 0.85)) * bottom_mask * life;
	vec3 col = mix(outer_color, core_color, clamp(crack * 0.8 + shell * 0.5, 0.0, 1.0));
	ALBEDO = col * intensity;
	ALPHA = clamp(mask * 0.88, 0.0, 0.92);
}
