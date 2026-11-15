shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float progress : hint_range(0, 1) = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float angle = atan(p.y, p.x);
	float fade = 1.0 - progress;
	float radius = mix(0.11, 0.86, 1.0 - fade * fade);
	float ring = exp(-abs(r - radius) * 38.0);
	float breakup = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(angle * 7.0 + r * 10.0), 2.0);
	float core = exp(-r * (7.0 + progress * 18.0)) * pow(fade, 5.0);
	float ray = pow(abs(cos(angle + 0.36)), 36.0) * exp(-r * 2.4) * pow(fade, 3.0);
	ALBEDO = vec3(0.06, 0.36, 0.65);
	EMISSION = vec3(0.30, 0.83, 1.0) * ring + vec3(1.0, 0.92, 0.72) * (core * 5.0 + ray * 2.0);
	ALPHA = (ring * breakup * 0.68 + core + ray) * fade * (1.0 - smoothstep(0.88, 1.0, r));
}
