shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float open_amount : hint_range(0.0, 1.0) = 1.0;
uniform float collapse : hint_range(0.0, 1.0) = 0.0;
uniform float crack_glow : hint_range(0.0, 2.5) = 0.25;
uniform float rim_scale : hint_range(0.2, 1.5) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// 100% smooth continuous harmonic fbm (zero floor/fract grid seams!)
float smooth_nebula(vec2 p) {
	float v = 0.0;
	v += sin(p.x * 1.1 + cos(p.y * 1.3 + TIME * 0.25)) * 0.5;
	v += sin(p.y * 2.3 - sin(p.x * 1.9 - TIME * 0.35)) * 0.28;
	v += cos((p.x + p.y) * 3.7 + TIME * 0.45) * 0.14;
	v += sin((p.x - p.y) * 6.1 - TIME * 0.55) * 0.08;
	return v * 0.5 + 0.5;
}

// 100% continuous sharp-crested torn-space profile (triangle waves via abs(sin) — razor angular yet NEVER breaks!)
float torn_profile(float x, float phase) {
	float t1 = (1.0 - abs(sin(x * 11.0 + phase))) - 0.5;
	float t2 = (1.0 - abs(sin(x * 23.0 + phase * 1.7 + 1.1))) - 0.5;
	float t3 = (1.0 - abs(sin(x * 41.0 + phase * 2.3 + 2.4))) - 0.5;
	return t1 * 0.56 + t2 * 0.30 + t3 * 0.14;
}

void fragment() {
	// Pure, Seamless, Monumental Dimensional Space Rift:
	// UV.x: 0..1 along the sweeping slash (~9.5m); UV.y: 0..1 across the gaping rift jaws
	float along = UV.x;
	float v = UV.y - 0.5;

	// Long razor-sharp katana-blade tips smoothly widening to a grand commanding belly
	float arch = sin(clamp(along, 0.0, 1.0) * PI);
	float needle_env = pow(arch, 1.12);
	float tip_fade = smoothstep(0.0, 0.025, along) * smoothstep(1.0, 0.975, along);

	// 100% continuous subtle angular tear path down the center spine
	float spine_kink = torn_profile(along, 0.6) * 0.075 * needle_env;
	float dv = v - spine_kink;
	float across = abs(dv) * 2.0;

	// Smoothly blended asymmetric upper/lower jaws (NO discontinuous step(0, dv) jump!)
	float upper_jag = torn_profile(along, 2.1);
	float lower_jag = torn_profile(along, 5.4);
	float side_blend = smoothstep(-0.08, 0.08, dv);
	float jaw_jag = mix(lower_jag, upper_jag, side_blend) * 0.13 * needle_env;

	// Wide, continuous, unbroken dimensional tear opening
	float rift_half_w = clamp(0.42 * needle_env + jaw_jag, 0.0, 0.68);
	float signed_edge = across - rift_half_w; // < 0 inside deep cosmic void, > 0 outside

	// 1. PURE DEEP PITCH-BLACK COSMIC VOID + SUBTLE DARK SILVER NEBULA + CRISP PINPRICK STARS
	// Zero internal white lines! Clean, deep, ominous torn spacetime!
	vec2 p_uv = SCREEN_UV * vec2(1.78, 1.0);
	float neb_a = smooth_nebula(p_uv * 5.5);
	float neb_b = smooth_nebula(p_uv * 11.0 + vec2(3.1, -2.4));
	float neb = pow(clamp(neb_a * neb_b, 0.0, 1.0), 2.4);

	// Crisp twinkling silver pinprick stars seen through the dimensional window
	vec2 sc1 = floor(p_uv * 68.0);
	vec2 sf1 = fract(p_uv * 68.0) - 0.5;
	float ss1 = hash21(sc1);
	float star1 = step(0.92, ss1) * exp(-length(sf1) * 16.0) * (0.72 + 0.28 * sin(TIME * 6.5 + ss1 * 50.0));

	vec2 sc2 = floor(p_uv * 126.0 + vec2(19.7, 7.3));
	vec2 sf2 = fract(p_uv * 126.0 + vec2(19.7, 7.3)) - 0.5;
	float ss2 = hash21(sc2);
	float star2 = step(0.94, ss2) * exp(-length(sf2) * 18.0) * (0.65 + 0.35 * cos(TIME * 9.0 + ss2 * 40.0));

	// Slight dark inner vignette so the very center of the rift is pitch-black abyssal space
	float center_depth = smoothstep(0.0, -0.18, signed_edge);
	vec3 void_col = vec3(0.004, 0.005, 0.008)
		+ vec3(0.08, 0.095, 0.125) * neb * (0.65 + 0.35 * center_depth)
		+ vec3(0.95, 0.97, 1.0) * (star1 * 2.4 + star2 * 1.4);

	// 2. SINGLE CRISP CHROME-SILVER EVENT-HORIZON RIM (clean outline, ZERO messy extra white lines!)
	float in_void = smoothstep(0.015, -0.018, signed_edge) * tip_fade;
	float rim_soft = exp(-abs(signed_edge) * 34.0) * tip_fade;
	float rim_sharp = exp(-abs(signed_edge) * 115.0) * tip_fade;
	// Subtle dark charcoal outer feather right outside the silver rim so it blends darkly into reality
	float outer_dark = smoothstep(0.16, 0.0, signed_edge) * smoothstep(-0.02, 0.02, signed_edge) * tip_fade;
	// Single blazing surgical flash line ONLY during the final 0.2s collapse right before shatter!
	float collapse_flash = exp(-across * 26.0) * in_void * collapse * collapse * 3.0;

	vec3 steel_silver = vec3(0.50, 0.56, 0.64);
	vec3 pure_silver = vec3(0.96, 0.98, 1.0);

	vec3 rim_glow = (
		steel_silver * (rim_soft * (0.62 + crack_glow * 0.16))
		+ pure_silver * (rim_sharp * (1.35 + collapse * 1.8) + collapse_flash)
	) * rim_scale;

	vec3 final_col = void_col * in_void + rim_glow * open_amount;
	float alpha_out = max(in_void * 0.985, outer_dark * 0.45);
	alpha_out = max(alpha_out, clamp(rim_soft * 0.85 + rim_sharp, 0.0, 1.0));
	alpha_out *= open_amount * tip_fade;

	if (alpha_out < 0.01) {
		discard;
	}

	ALBEDO = final_col;
	ALPHA = clamp(alpha_out, 0.0, 1.0);
}
