shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 6.0) = 3.2;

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
	// UV.x = 0..1 along colossal crescent arc; UV.y = 0 (blazing silver cutting edge) -> 1 (ash-grey wind wake)
	float arc = UV.x;
	float depth = UV.y;
	float life = 1.0 - progress;

	float n1 = noise2(vec2(arc * 12.0, depth * 6.5 - TIME * 15.0));
	float n2 = noise2(vec2(arc * 28.0 + n1 * 2.2, depth * 13.0 - TIME * 26.0));
	float wisps = smoothstep(0.20, 0.84, n1 * 0.55 + n2 * 0.55);

	float horn_fade = smoothstep(0.0, 0.11, arc) * smoothstep(1.0, 0.89, arc);
	float wake_fade = pow(clamp(1.0 - depth, 0.0, 1.0), 1.25);
	// Razor-sharp multi-layered silver sword-qi ribbons!
	float razor_edge = exp(-depth * 22.0) * horn_fade;
	float second_arc = exp(-abs(depth - 0.16 + (n1 - 0.5) * 0.05) * 26.0) * horn_fade;
	float third_arc = exp(-abs(depth - 0.36 + (n2 - 0.5) * 0.08) * 18.0) * horn_fade;
	float dissolve = smoothstep(progress * 0.92, progress * 0.92 + 0.38, wisps * 0.72 + (1.0 - depth) * 0.48 + 0.08);

	// Pure Monochrome Silver & Smoked Steel Grey Palette
	vec3 charcoal_smoke = vec3(0.24, 0.26, 0.29);
	vec3 brushed_steel = vec3(0.62, 0.66, 0.72);
	vec3 liquid_silver = vec3(0.96, 0.98, 1.0);

	vec3 col = mix(brushed_steel, charcoal_smoke, smoothstep(0.10, 0.78, depth));
	vec3 hdr = col * (1.25 + wisps * 1.95) * wake_fade
		+ brushed_steel * (second_arc * 2.9 + third_arc * 1.6)
		+ liquid_silver * (razor_edge * 5.6 + second_arc * 1.4);

	ALBEDO = col;
	EMISSION = hdr * intensity * pow(life, 0.80);
	ALPHA = clamp((wake_fade * (0.42 + wisps * 0.56) + razor_edge * 0.98 + second_arc * 0.65 + third_arc * 0.35) * horn_fade * dissolve * pow(life, 1.0), 0.0, 1.0);
}
