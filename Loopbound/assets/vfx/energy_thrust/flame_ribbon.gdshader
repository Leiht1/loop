shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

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
	return 0.55 * noise2(p) + 0.30 * noise2(p * 2.2 + vec2(3.7, -1.9)) + 0.15 * noise2(p * 4.5 + vec2(-2.1, 5.4));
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
	float along = UV.x;
	float span = UV.y;
	float life = COLOR.a;

	float w1 = fbm(vec2(along * 7.0 - TIME * 11.0, span * 4.5));
	float w2 = fbm(vec2(along * 15.0 - TIME * 20.0 + w1 * 2.0, span * 9.0 - TIME * 6.0));
	float tongues = w1 * 0.52 + w2 * 0.48;

	// Jagged licking flame crest on the outer edge of the slash arc!
	float rim = mix(0.46, 0.96, pow(along, 0.42)) + (tongues - 0.5) * 0.24;
	float edge_dist = rim - span;
	float tail_fade = smoothstep(0.02, 0.22, along) * smoothstep(1.0, 0.90, along);

	// Dissolve into separated licking fire patches as the slash ages.
	float body_shape = smoothstep(-0.04, 0.14, edge_dist) * smoothstep(0.04, 0.34, span);
	float cut_thresh = mix(0.66, 0.20, life);
	float fire_mask = smoothstep(cut_thresh, cut_thresh + 0.22, tongues * 0.78 + body_shape * 0.62) * body_shape;

	// Molten white-yellow hot leading flame line along the outer blade path.
	float hot_line = exp(-abs(edge_dist - 0.06) * 28.0) * smoothstep(0.14, 0.88, along);
	float temp = clamp(smoothstep(0.18, 0.92, span) * 0.68 + tongues * 0.35 + hot_line * 0.65, 0.0, 1.0) * life;

	vec3 col = fire_ramp(temp);
	ALBEDO = col;
	float glow = smoothstep(0.15, 0.92, temp);
	EMISSION = col * (0.45 + 4.8 * glow * glow) * (fire_mask + hot_line) * tail_fade * life;
	ALPHA = clamp((fire_mask * 0.94 + hot_line * 0.90) * tail_fade * life, 0.0, 0.96);
}
