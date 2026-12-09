shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;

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
	vec2 p = (UV - 0.5) * 2.0;
	float fade = pow(1.0 - progress, 1.25);
	float stretch = mix(0.68, 1.10, smoothstep(0.0, 0.25, progress));
	float sx = abs(p.x) / max(stretch, 0.001);

	float n = noise2(vec2(UV.x * 10.0, UV.y * 28.0));
	float n2 = noise2(vec2(UV.x * 24.0, UV.y * 54.0));
	float fibers = n * 0.6 + n2 * 0.4;

	// Broad jagged black ink calligraphy slash across the target.
	float ink_width = max(0.02, (1.0 - sx * sx) * mix(0.36, 0.14, progress));
	float ink_dist = abs(p.y + (n - 0.5) * 0.10) / ink_width;
	float ink_stroke = (1.0 - smoothstep(0.35, 1.05, ink_dist)) * smoothstep(1.0, 0.12, sx);
	float ink_mask = smoothstep(0.18 + progress * 0.42, 0.58, fibers * 0.72 + ink_stroke * 0.68) * ink_stroke;

	// Spattered ink flecks around the slash stroke.
	float dots = smoothstep(0.78, 0.88, noise2(UV * 22.0)) * (1.0 - smoothstep(0.22, 0.85, length(p))) * fade;

	// Razor-thin moon-silver glint cutting right down the center of the ink stroke.
	float glint_w = max(0.008, (1.0 - sx * sx) * mix(0.075, 0.014, progress));
	float silver_glint = exp(-abs(p.y) / glint_w) * smoothstep(1.0, 0.15, sx) * pow(1.0 - progress, 1.8);

	vec3 sumi = vec3(0.012, 0.016, 0.022);
	vec3 silver = vec3(0.95, 0.98, 1.0);
	ALBEDO = mix(sumi, silver, clamp(silver_glint * 1.2, 0.0, 1.0));
	EMISSION = silver * silver_glint * 5.6;
	ALPHA = clamp((ink_mask * 0.94 + dots * 0.85 + silver_glint * 0.95) * fade, 0.0, 0.98);
}
