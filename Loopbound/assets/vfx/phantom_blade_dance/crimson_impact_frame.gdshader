shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float phase : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = uv - vec2(0.5);
	float dist = length(centered);
	float ang = atan(centered.y, centered.x);

	vec3 src = texture(screen_tex, uv).rgb;
	float luma = dot(src, vec3(0.299, 0.587, 0.114));
	float flash_peak = (1.0 - smoothstep(0.0, 0.44, phase)) * strength;

	// Graphic Kurosawa / Anime Crimson & Sumi-e Ink-Black Finish Flash!
	float cut = smoothstep(0.24, 0.54, luma);
	vec3 ink_black = vec3(0.02, 0.005, 0.008);
	vec3 vermilion = vec3(0.98, 0.10, 0.14);
	vec3 gold_white = vec3(1.0, 0.94, 0.86);
	vec3 impact_col = mix(ink_black, vermilion, smoothstep(0.18, 0.48, luma));
	impact_col = mix(impact_col, gold_white, smoothstep(0.52, 0.78, luma));

	// Razor-thin radial manga speed lines
	float rays = pow(abs(sin(ang * 74.0 + phase * 3.0) * sin(ang * 29.0 - 1.1)), 10.0)
		* smoothstep(0.22, 0.72, dist);
	impact_col += gold_white * rays * 1.15;

	// Dramatic X-cross golden-white screen cut!
	float d1 = abs(centered.y + centered.x * 0.30);
	float d2 = abs(centered.y - centered.x * 0.28);
	float cross_cut = (exp(-d1 * 115.0) + exp(-d2 * 115.0) * 0.75) * flash_peak;

	float vig = smoothstep(0.32, 0.94, dist) * strength * 0.58;
	vec3 final_col = mix(src, impact_col, flash_peak * 0.84);
	final_col = mix(final_col, vec3(0.04, 0.006, 0.010), vig);
	final_col += gold_white * cross_cut * 1.45;

	COLOR = vec4(final_col, clamp(strength, 0.0, 1.0));
}
