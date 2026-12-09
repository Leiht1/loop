shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float intensity : hint_range(0.0, 2.0) = 0.0;
uniform vec4 outer_color : source_color = vec4(0.10, 0.34, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.68, 0.97, 1.0, 1.0);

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

void fragment() {
	float along = UV.y;
	float streaks = noise2(vec2(UV.x * 22.0, along * 3.8 - TIME * 26.0));
	float fine = noise2(vec2(UV.x * 46.0 + streaks * 1.6, along * 8.0 - TIME * 40.0));
	float wind_lines = pow(clamp(streaks * 0.5 + fine * 0.65, 0.0, 1.0), 2.1);

	// Softly dissolve outer silhouette edges so no hard geometric cone wall shows.
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float soft_edge = smoothstep(0.06, 0.52, ndotv);
	float nose_fade = smoothstep(0.04, 0.22, along);
	float tail_fade = pow(clamp(1.0 - along, 0.0, 1.0), 2.25);

	float ring_band = exp(-abs(along - 0.22) * 18.0) * (0.45 + 0.55 * streaks) * soft_edge;
	float mask = nose_fade * tail_fade * soft_edge * wind_lines;

	vec3 col = mix(outer_color.rgb, core_color.rgb, clamp(wind_lines * 0.85 + ring_band, 0.0, 1.0));
	ALBEDO = col;
	EMISSION = col * (2.4 + ring_band * 3.6) * intensity;
	ALPHA = clamp((mask * 0.85 + ring_band * 0.55) * intensity, 0.0, 0.92);
}
