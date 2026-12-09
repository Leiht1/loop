shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, shadows_disabled;

uniform vec4 body_color : source_color = vec4(0.02, 0.09, 0.32, 1.0);
uniform vec4 rim_color : source_color = vec4(0.28, 0.94, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 6.0) = 3.6;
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
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.85);
	float n = noise2(UV * 9.0 + vec2(0.0, -TIME * 5.0));
	float bands = smoothstep(0.40, 0.92, 0.5 + 0.5 * sin(UV.y * 30.0 - TIME * 18.0 + n * 3.5));
	float fade = pow(1.0 - progress, 1.3);
	float dissolve = smoothstep(progress * 0.92, progress * 0.92 + 0.24, n * 0.55 + fresnel * 0.55 + 0.26);
	vec3 col = mix(body_color.rgb, rim_color.rgb, clamp(fresnel * 1.25 + bands * 0.25, 0.0, 1.0));
	ALBEDO = body_color.rgb * 0.7;
	EMISSION = col * intensity * (0.28 + fresnel * 1.65 + bands * 0.38) * fade;
	ALPHA = clamp((0.46 + fresnel * 0.54) * fade * dissolve, 0.0, 0.92);
}
