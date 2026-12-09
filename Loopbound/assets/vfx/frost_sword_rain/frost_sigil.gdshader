shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 8.0) = 3.2;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float spin_speed : hint_range(-4.0, 4.0) = 0.55;
uniform vec3 outer_color : source_color = vec3(0.18, 0.68, 1.0);
uniform vec3 core_color : source_color = vec3(0.86, 0.97, 1.0);
uniform vec3 deep_color : source_color = vec3(0.05, 0.28, 0.72);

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

mat2 rot2(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c));
}

float hex_sdf(vec2 p) {
	p = abs(p);
	return max(dot(p, normalize(vec2(1.0, 1.73205))), p.x);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float reveal = smoothstep(0.0, 0.14, progress);
	float expand = mix(0.28, 1.0, smoothstep(0.0, 0.18, progress));
	vec2 q = p / max(expand, 0.001);
	float rq = length(q);

	if (rq > 1.04) {
		discard;
	}

	float t = TIME * spin_speed;
	vec2 q_cw = rot2(t) * q;
	vec2 q_ccw = rot2(-t * 1.45) * q;
	float ang_cw = atan(q_cw.y, q_cw.x);
	float ang_ccw = atan(q_ccw.y, q_ccw.x);

	// 1. Concentric arcane rings (outer double ring + mid glyph ring + inner sword-seal ring)
	float ring_outer = exp(-pow((rq - 0.92) / 0.018, 2.0)) + 0.65 * exp(-pow((rq - 0.85) / 0.012, 2.0));
	float ring_mid = exp(-pow((rq - 0.60) / 0.015, 2.0));
	float ring_inner = exp(-pow((rq - 0.28) / 0.016, 2.0));

	// 2. Rotating Bagua / ancient sword rune dashes between 0.85 and 0.92 & around 0.64
	float outer_dashes = smoothstep(0.35, 0.72, sin(ang_cw * 24.0)) * exp(-pow((rq - 0.885) / 0.022, 2.0));
	float mid_glyphs = smoothstep(0.2, 0.75, sin(ang_ccw * 12.0 + sin(ang_ccw * 36.0) * 0.45)) * exp(-pow((rq - 0.66) / 0.032, 2.0));

	// 3. Interlocking dual hexagrams (6-pointed crystal star / snowflake sword array)
	float h1 = hex_sdf(q_cw);
	float h2 = hex_sdf(rot2(0.5235987) * q_cw); // 30 deg rotated hex
	float hex_lines = exp(-pow((h1 - 0.52) / 0.013, 2.0)) + exp(-pow((h2 - 0.52) / 0.013, 2.0));
	float inner_hex = exp(-pow((hex_sdf(q_ccw) - 0.24) / 0.014, 2.0));

	// 4. 6 sharp snowflake-sword radial axes + crystalline side barbs
	float sector = mod(ang_cw + 3.1415926, 1.0471975) - 0.5235987; // 60 deg
	float ray_dist = abs(sin(sector)) * rq;
	float frost_rays = exp(-pow(ray_dist / 0.011, 2.0)) * smoothstep(0.95, 0.18, rq) * smoothstep(0.04, 0.16, rq);
	// Diamond frost barbs along the 6 rays
	float barb_wave = abs(fract(rq * 4.5 - 0.15) - 0.5);
	float frost_barbs = exp(-pow(abs(ray_dist - (0.09 - barb_wave * 0.14)) / 0.012, 2.0))
		* smoothstep(0.22, 0.32, rq) * smoothstep(0.84, 0.70, rq);

	// 5. Glacial mist & icy frost cracks filling the domain floor
	float n1 = noise2(q_cw * 5.2 + vec2(0.0, -TIME * 0.4));
	float n2 = noise2(q_ccw * 10.5 + vec2(TIME * 0.35, 1.3));
	float frost_mist = (n1 * 0.65 + n2 * 0.35) * smoothstep(0.98, 0.12, rq) * 0.42;
	float center_bloom = exp(-rq * rq * 7.5) * 0.85;

	// Pulse brightens at final colossal impact (progress ~ 0.66..0.82)
	float climax = exp(-pow((progress - 0.70) / 0.11, 2.0)) * 0.85;

	float line_energy = ring_outer * 1.15 + ring_mid * 0.95 + ring_inner * 1.05
		+ outer_dashes * 0.85 + mid_glyphs * 0.75 + hex_lines * 0.95 + inner_hex * 0.9
		+ frost_rays * 0.95 + frost_barbs * 0.65;

	float total = (line_energy * (1.0 + climax) + frost_mist + center_bloom * (1.0 + climax * 1.4));
	vec3 col = mix(deep_color, outer_color, smoothstep(0.15, 0.85, total));
	col = mix(col, core_color, smoothstep(0.75, 1.85, line_energy + center_bloom));

	float edge_mask = smoothstep(1.02, 0.92, rq);
	float alpha = clamp(total * 0.78 * edge_mask * reveal * fade, 0.0, 1.0);
	ALBEDO = col * intensity * (1.0 + climax * 0.6);
	ALPHA = alpha;
}
