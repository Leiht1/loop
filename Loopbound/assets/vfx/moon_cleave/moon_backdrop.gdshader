shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float pulse : hint_range(0.0, 2.0) = 0.0;
uniform float spin : hint_range(-10.0, 10.0) = 0.0;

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
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += noise2(p) * a;
		p = p * 2.07 + vec2(3.1, -1.9);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);

	// 1. Crisp Sculpted Cold-Silver Sickle Crescent Moon (zero purple, pure lunar silver & graphite!)
	vec2 mp = p * 1.56;
	float moon_outer = smoothstep(0.66, 0.635, length(mp));
	float moon_shadow = smoothstep(0.58, 0.545, length(mp - vec2(0.27, 0.19)));
	float crescent = clamp(moon_outer * (1.0 - moon_shadow), 0.0, 1.0);
	float maria = fbm(mp * 5.2 + vec2(1.7, -1.1));
	float moon_surface = crescent * (0.64 + 0.42 * maria);
	float outer_rim = exp(-abs(length(mp) - 0.648) * 44.0) * (1.0 - moon_shadow * 0.92);
	float inner_rim = exp(-abs(length(mp - vec2(0.27, 0.19)) - 0.56) * 38.0) * moon_outer * 0.65;

	// Delicate dark-silver eclipse arc completing the shadowy disk
	float dark_ring = exp(-abs(length(mp) - 0.648) * 52.0) * moon_shadow * 0.28;

	// 2. Swirling Ash-Grey & Brushed-Silver Ink Cloud Mist around the crescent
	float c = cos(spin * 0.34);
	float s = sin(spin * 0.34);
	vec2 rp = mat2(vec2(c, -s), vec2(s, c)) * p;
	float swirl_ang = atan(rp.y, rp.x) + r * 2.6 - TIME * 0.38;
	float neb = fbm(vec2(cos(swirl_ang) * r * 2.5, sin(swirl_ang) * r * 2.5) + TIME * 0.12);
	float halo_ring = exp(-abs(r - 0.48) * 6.2) * (0.26 + 0.62 * neb) * (1.0 - moon_shadow * 0.62);
	float outer_mist = smoothstep(0.98, 0.28, r) * pow(neb, 2.0) * 0.44;

	// 3. Drifting ink-grey cloud veil crossing the lower crescent
	float cloud = fbm(vec2(p.x * 3.0 - TIME * 0.16, p.y * 5.6 + 1.4));
	float veil = smoothstep(0.54, 0.86, cloud) * smoothstep(0.18, -0.50, p.y) * 0.38;

	// 4. Cold glittering silver-white stars
	vec2 cell = floor(rp * 22.0);
	vec2 f = fract(rp * 22.0) - 0.5;
	float star_seed = hash21(cell);
	float star = step(0.94, star_seed) * exp(-length(f) * 16.0) * (0.65 + 0.35 * sin(TIME * 7.0 + star_seed * 42.0));
	star *= smoothstep(0.96, 0.40, r) * (1.0 - moon_outer * 0.92);

	vec3 ash_grey = vec3(0.36, 0.38, 0.42);
	vec3 steel_silver = vec3(0.70, 0.74, 0.80);
	vec3 moon_silver = vec3(0.95, 0.97, 1.0);

	float boost = 1.0 + pulse * 0.55;
	vec3 col = ash_grey * (outer_mist * 0.78 + halo_ring * 0.85 + dark_ring * 0.95)
		+ steel_silver * (halo_ring * 0.45 + inner_rim * 0.85 + star * 1.4)
		+ moon_silver * (moon_surface * 1.18 + outer_rim * 1.95 + star * 2.2);
	col *= (1.0 - veil);

	float alpha = clamp((moon_surface * 0.96 + outer_rim * 0.85 + halo_ring * 0.42 + outer_mist * 0.36 + dark_ring * 0.3 + star) * fade * smoothstep(1.0, 0.80, r), 0.0, 1.0);
	ALBEDO = col;
	EMISSION = col * boost * fade;
	ALPHA = alpha;
}
