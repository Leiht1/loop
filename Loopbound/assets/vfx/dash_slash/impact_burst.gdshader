shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ring_color : source_color = vec4(0.18, 0.86, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.94, 0.78, 1.0);

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float angle = atan(p.y, p.x);
	float fade = 1.0 - progress;
	float ease = 1.0 - pow(fade, 2.6);

	float jag = 0.032 * sin(angle * 11.0 + progress * 8.0) + 0.018 * cos(angle * 19.0 - progress * 12.0);
	float radius = mix(0.12, 0.88, ease);
	float ring = exp(-abs(r - (radius + jag)) * mix(34.0, 56.0, progress));
	float inner_ring = exp(-abs(r - mix(0.06, 0.62, ease)) * 42.0) * fade * 0.75;
	float breakup = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(angle * 9.0 + r * 12.0), 2.0);

	float core = exp(-r * (6.0 + progress * 18.0)) * pow(fade, 3.6);
	float rays = pow(abs(cos(angle * 3.0 + 0.4)), 24.0) * exp(-r * 2.5) * pow(fade, 2.4);

	vec3 col = ring_color.rgb * (ring * 3.8 + inner_ring * 2.4)
		+ core_color.rgb * (core * 6.5 + rays * 3.2);
	ALBEDO = ring_color.rgb;
	EMISSION = col * fade;
	ALPHA = clamp((ring * breakup * 0.85 + inner_ring * 0.55 + core + rays * 0.75) * fade * (1.0 - smoothstep(0.90, 1.0, r)), 0.0, 1.0);
}
