shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float intensity : hint_range(0.0, 2.0) = 1.0;
uniform float scroll_speed = 9.5;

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

float fbm(vec2 p) {
	return 0.54 * noise2(p) + 0.30 * noise2(p * 2.1 + vec2(2.7, -3.1)) + 0.16 * noise2(p * 4.3 + vec2(-1.8, 4.9));
}

vec3 fire_ramp(float temp) {
	vec3 char_red = vec3(0.20, 0.012, 0.008);
	vec3 crimson = vec3(0.84, 0.055, 0.015);
	vec3 orange = vec3(1.0, 0.28, 0.02);
	vec3 yellow = vec3(1.0, 0.72, 0.12);
	vec3 white_hot = vec3(1.0, 0.97, 0.84);
	vec3 c = mix(char_red, crimson, smoothstep(0.0, 0.36, temp));
	c = mix(c, orange, smoothstep(0.32, 0.66, temp));
	c = mix(c, yellow, smoothstep(0.64, 0.88, temp));
	c = mix(c, white_hot, smoothstep(0.86, 1.0, temp));
	return c;
}

void fragment() {
	// UV.x wraps around cylinder/cone; UV.y goes 0 (hot base/nose) -> 1 (licking flame tips).
	float along = UV.y;
	float swirl_u = UV.x * 6.0 + along * 1.8;
	float n1 = fbm(vec2(swirl_u, along * 3.8 - TIME * scroll_speed));
	float n2 = fbm(vec2(swirl_u * 2.1 + n1 * 1.8, along * 7.5 - TIME * scroll_speed * 1.45));
	float flames = n1 * 0.52 + n2 * 0.48;

	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float soft_edge = smoothstep(0.06, 0.44, ndotv);
	float nose_fade = smoothstep(0.02, 0.18, along);
	// Ragged flickering flame tongues licking out the back/top.
	float tongue_reach = mix(0.26, 0.98, flames);
	float tongue_mask = smoothstep(tongue_reach + 0.12, tongue_reach - 0.16, along) * nose_fade * soft_edge;

	float temp = clamp((1.0 - along * 0.88) * 0.78 + flames * 0.42, 0.0, 1.0);
	vec3 col = fire_ramp(temp);
	ALBEDO = col;
	float emit_curve = smoothstep(0.14, 0.92, temp);
	EMISSION = col * (0.45 + 3.6 * emit_curve * emit_curve) * tongue_mask * intensity;
	ALPHA = clamp(tongue_mask * intensity, 0.0, 0.94);
}
