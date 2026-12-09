shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 deep_color : source_color = vec4(0.45, 0.02, 0.05, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 0.16, 0.08, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.94, 0.76, 1.0);
uniform float strength = 1.0;
uniform float energy = 2.8;
uniform int shape = 0;
uniform bool billboard = false;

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

void vertex() {
	if (billboard) {
		vec3 origin = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
		MODELVIEW_MATRIX = mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(origin, 1.0)
		);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float intensity = 0.0;
	float hot = 0.0;
	vec3 light_color = tint.rgb;

	if (shape == 0) {
		// UV.x = 1 at the needle tip. Layer a molten incandescent core, crimson flame shell, and ember fringe.
		float u = UV.x;
		float width = max(0.024, pow(sin(u * PI), 0.68));
		float n = noise2(vec2(u * 14.0 - TIME * 28.0, p.y * 6.0));
		float turbulence = sin(u * 31.0 - TIME * 47.0) * sin(u * 17.0 + TIME * 33.0);
		float y = abs(p.y + turbulence * 0.08 * (1.0 - u)) / width;
		float core = exp(-y * y * 24.0);
		float shell = exp(-y * y * 5.2) * (0.68 + 0.32 * n);
		float fringe = exp(-y * y * 1.55) * 0.26;
		float mask = smoothstep(0.0, 0.58, u) * (1.0 - smoothstep(0.96, 1.0, u));
		intensity = (core * 1.15 + shell * 0.62 + fringe) * mask;
		hot = core * mask;
		light_color = mix(mix(deep_color.rgb, tint.rgb, 0.68), core_color.rgb, clamp(core * 1.15, 0.0, 1.0));
	} else if (shape == 3) {
		// Cross-beam swept crescent flame-rift: molten leading edge + roaring scarlet plasma sheet.
		float span = abs(p.x);
		float n1 = noise2(vec2(UV.x * 16.0, UV.y * 8.0 - TIME * 22.0));
		float n2 = noise2(vec2(UV.x * 34.0 + n1 * 1.8, UV.y * 14.0 - TIME * 36.0));
		float edge = (1.0 - smoothstep(0.28, 1.0, UV.y)) * (0.65 + 0.45 * n1);
		float cutting_line = exp(-UV.y * UV.y * 86.0);
		float echo_line = exp(-abs(UV.y - 0.17 + (n1 - 0.5) * 0.05) * 34.0) * 0.55;
		float streaks = pow(clamp(n2 * 0.85 + 0.15, 0.0, 1.0), 2.4) * (1.0 - smoothstep(0.45, 1.0, UV.y));
		float tip_mask = 1.0 - smoothstep(0.72, 1.0, span);
		intensity = (edge * 0.68 + cutting_line * 1.25 + echo_line + streaks * 0.42) * tip_mask;
		hot = clamp(cutting_line * 1.1 + echo_line * 0.4, 0.0, 1.0) * tip_mask;
		light_color = mix(mix(deep_color.rgb, tint.rgb, 0.72 + 0.28 * n2), core_color.rgb, clamp(hot, 0.0, 1.0));
	} else if (shape == 1) {
		// Convergence / shock halo ring with fiery jagged modulation.
		float angle = atan(p.y, p.x);
		float jag = sin(angle * 7.0 + TIME * 24.0) * 0.038 + cos(angle * 13.0 - TIME * 19.0) * 0.018;
		float edge = abs(length(p) - 0.75 + jag);
		float ripple = 0.64 + 0.36 * sin(angle * 9.0 - TIME * 22.0);
		float core_ring = exp(-edge * 28.0);
		float halo = exp(-edge * 9.0) * 0.35;
		intensity = (core_ring + halo) * ripple;
		hot = core_ring;
		light_color = mix(tint.rgb, core_color.rgb, clamp(core_ring * 0.85, 0.0, 1.0));
	} else {
		// Incandescent 4-point cross star flare + molten core.
		float radius = length(p);
		float cross_flare = exp(-abs(p.x * p.y) * 34.0) * exp(-radius * 3.4);
		float axis_spikes = (exp(-abs(p.y) * 26.0) + exp(-abs(p.x) * 26.0)) * exp(-radius * 4.2) * 0.62;
		float orb = exp(-radius * radius * 14.0);
		float clip = 1.0 - smoothstep(0.58, 1.0, radius);
		intensity = (orb * 1.2 + cross_flare * 0.95 + axis_spikes) * clip;
		hot = clamp(orb * 1.2 + axis_spikes * 0.7, 0.0, 1.0) * clip;
		light_color = mix(tint.rgb, core_color.rgb, clamp(hot, 0.0, 1.0));
	}

	ALBEDO = light_color;
	EMISSION = light_color * (energy * (0.85 + 1.45 * hot)) * intensity * strength;
	ALPHA = clamp(intensity * strength, 0.0, 1.0);
}
