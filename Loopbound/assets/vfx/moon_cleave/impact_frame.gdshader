shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float phase : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = uv - vec2(0.5);
	float dist = length(centered);
	float ang = atan(centered.y, centered.x);
	vec2 dir = dist > 0.0001 ? centered / dist : vec2(0.0);

	// Subtle radial spatial-tear distortion expanding outward on shatter (monochrome silver-ink!)
	float shift = strength * (0.008 + 0.012 * (1.0 - phase)) * smoothstep(0.10, 0.72, dist);
	vec3 src = texture(screen_tex, uv + dir * shift * 0.35).rgb;
	vec3 src_out = texture(screen_tex, uv - dir * shift * 0.35).rgb;
	vec3 mixed_src = mix(src, src_out, 0.35);

	// Classic Sumi-e Monochrome Anime Impact Frame (pitch-black ink vs blinding moon-silver!)
	float luma = dot(mixed_src, vec3(0.299, 0.587, 0.114));
	float flash_peak = (1.0 - smoothstep(0.0, 0.46, phase)) * strength;
	float cut = smoothstep(0.26, 0.54, luma);
	vec3 ink_black = vec3(0.015, 0.017, 0.020);
	vec3 moon_white = vec3(0.97, 0.98, 1.0);
	vec3 impact_col = mix(ink_black, moon_white, cut);

	// Razor-fine monochrome manga radial speed-lines
	float fine_rays = pow(abs(sin(ang * 82.0 + phase * 3.5) * sin(ang * 33.0 - 1.2)), 10.0)
		* smoothstep(0.22, 0.72, dist);
	impact_col += vec3(0.92, 0.94, 0.98) * fine_rays * 1.15;

	// Iconic razor-thin diagonal moon-silver screen-splitting cut!
	float diag = abs(centered.y + centered.x * 0.22);
	float screen_slash = exp(-diag * 115.0) * flash_peak;
	float slash_halo = exp(-diag * 28.0) * flash_peak * 0.38;

	// Deep charcoal ink vignette (zero purple!)
	float vig = smoothstep(0.32, 0.94, dist) * strength * 0.56;
	vec3 final_col = mix(mixed_src, impact_col, flash_peak * 0.88);
	final_col = mix(final_col, vec3(0.02, 0.022, 0.026), vig);
	final_col += vec3(0.66, 0.70, 0.76) * slash_halo + vec3(0.99, 0.995, 1.0) * screen_slash * 1.7;

	COLOR = vec4(final_col, clamp(strength, 0.0, 1.0));
}
