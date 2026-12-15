shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec3 ember_color : source_color = vec3(1.0, 0.86, 0.56);
uniform vec3 core_color : source_color = vec3(1.0, 0.98, 0.92);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * noise2(p);
		p = p * 2.07 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	// Shift impact center slightly back so the forward cleave trench fits cleanly inside the disc.
	vec2 c = p - vec2(0.0, 0.14);
	float r = length(c);
	float ang = atan(c.y, c.x);

	// Fast radial crack propagation on slam impact.
	float spread_t = smoothstep(0.0, 0.14, progress);
	float reach = mix(0.22, 1.02, pow(max(spread_t, 0.0001), 0.55));
	float reveal = 1.0 - smoothstep(reach - 0.18, reach + 0.06, r);

	// Multi-scale organic warp so every crack zigzags like shattered rock.
	float n_coarse = fbm(c * 4.2 + vec2(3.1, 5.7));
	float n_fine = fbm(c * 11.5 + vec2(11.4, 2.9));
	float warp = (n_coarse - 0.5) * 0.52 + (n_fine - 0.5) * 0.20;
	float ang_w = ang + warp;

	// Uneven per-spoke crack reach so silhouette is jagged and natural, never a circle.
	float spoke_len1 = 0.58 + 0.34 * noise2(vec2(floor((ang + 3.14159) * 1.15), 2.1));
	float spoke_len2 = 0.44 + 0.30 * noise2(vec2(floor((ang + 3.14159) * 2.10), 6.4));

	// Primary radial fractures (7 deep cracks) + secondary hairline fractures (13 branches).
	float ridge1 = 1.0 - abs(sin(ang_w * 3.5 + 0.4));
	float width1 = mix(0.065, 0.018, clamp(r / spoke_len1, 0.0, 1.0));
	float crack1 = smoothstep(1.0 - width1, 1.0, ridge1) * (1.0 - smoothstep(spoke_len1 * 0.22, spoke_len1, r));

	float ridge2 = 1.0 - abs(sin(ang_w * 6.5 - 1.1 + n_coarse * 1.4));
	float width2 = mix(0.042, 0.012, clamp(r / spoke_len2, 0.0, 1.0));
	float crack2 = smoothstep(1.0 - width2, 1.0, ridge2) * (1.0 - smoothstep(spoke_len2 * 0.18, spoke_len2, r)) * 0.78;

	// Concentric fractured stone ring around the impact crater rim.
	float rim_r = 0.30 + (n_coarse - 0.5) * 0.11 + (n_fine - 0.5) * 0.04;
	float rim_crack = exp(-abs(r - rim_r) * 34.0) * smoothstep(0.28, 0.72, n_coarse) * 0.85;

	// Forward jagged blade gouge trench along -Y (local forward of Zanbato cleave).
	float g_wobble = (n_coarse - 0.5) * 0.14 + (n_fine - 0.5) * 0.055;
	float g_dist = abs(c.x - g_wobble);
	float g_span = smoothstep(-0.92, -0.30, c.y) * (1.0 - smoothstep(-0.03, 0.16, c.y));
	float g_width = mix(0.045, 0.010, clamp(-c.y / 0.88, 0.0, 1.0));
	float gouge_crack = exp(-g_dist / max(g_width, 0.004)) * g_span;
	float gouge_scorch = (1.0 - smoothstep(0.02, 0.20, g_dist)) * g_span * 0.65;

	// Impact pit depression & shattered dust scorch.
	float pit_r = r + (n_coarse - 0.5) * 0.14;
	float pit_shadow = (1.0 - smoothstep(0.05, 0.42, pit_r)) * (0.58 + 0.42 * n_fine);
	float outer_scuff = (1.0 - smoothstep(0.20, 0.76, pit_r)) * smoothstep(0.32, 0.78, n_coarse) * 0.34;
	float stone_lip = exp(-abs(r - (rim_r + 0.035)) * 22.0) * smoothstep(0.35, 0.80, n_fine) * 0.45;

	float cracks = clamp(max(max(crack1, crack2), max(rim_crack, gouge_crack)), 0.0, 1.0);
	float deep_core = clamp(gouge_crack * 1.1 + crack1 * 0.85 + (1.0 - smoothstep(0.0, 0.16, pit_r)) * 0.9, 0.0, 1.0);

	// Flash hot at impact, cool quickly into physical dark fractured rock, then erode away cleanly.
	float raw_heat = clamp(1.0 - progress * 2.9, 0.0, 1.0);
	float heat = raw_heat * raw_heat;
	float erode_fade = 1.0 - smoothstep(0.52, 1.0, progress + (n_coarse - 0.5) * 0.22);
	float disc_clip = 1.0 - smoothstep(0.76, 0.98, length(p));

	vec3 crack_dark = vec3(0.035, 0.038, 0.046);
	vec3 scuff_col = vec3(0.14, 0.13, 0.12);
	vec3 lip_col = vec3(0.38, 0.36, 0.33);
	vec3 base_col = mix(scuff_col, crack_dark, clamp(cracks * 1.15 + pit_shadow * 0.65, 0.0, 1.0));
	base_col = mix(base_col, lip_col, stone_lip * (1.0 - cracks));

	vec3 hot_col = mix(ember_color, core_color, smoothstep(0.25, 0.85, deep_core));
	float glow_mask = clamp((cracks * 0.85 + deep_core * 0.65) * heat, 0.0, 1.0);

	ALBEDO = mix(base_col, hot_col, glow_mask);
	EMISSION = hot_col * (cracks * 2.8 + deep_core * 2.4) * heat * reveal * disc_clip;

	float body_alpha = clamp(cracks * 0.94 + pit_shadow * 0.62 + gouge_scorch * 0.58 + outer_scuff + stone_lip * 0.35, 0.0, 0.94);
	ALPHA = clamp(body_alpha * reveal * erode_fade * disc_clip, 0.0, 0.94);
}
