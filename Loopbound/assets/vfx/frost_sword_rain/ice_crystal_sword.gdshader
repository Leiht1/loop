shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_opaque, fog_disabled;

uniform vec3 body_color : source_color = vec3(0.14, 0.58, 0.96);
uniform vec3 core_color : source_color = vec3(0.90, 0.98, 1.0);
uniform vec3 deep_color : source_color = vec3(0.02, 0.11, 0.36);
uniform float emission_strength : hint_range(0.4, 8.0) = 1.48;
uniform float alpha_scale : hint_range(0.0, 1.0) = 0.92;
uniform float resonate_flash : hint_range(0.0, 1.0) = 0.0;

varying vec3 local_pos;
varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Crisp flat-faceted crystal normal from screen-space derivatives so every bevel catches sharp diamond glints!
	vec3 flat_n = normalize(cross(dFdx(world_pos), dFdy(world_pos)));
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
	if (dot(flat_n, view_dir) < 0.0) {
		flat_n = -flat_n;
	}

	float ndv = clamp(dot(flat_n, view_dir), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.3);

	// Dual directional lighting (sun + cold sky bounce) for authentic hard-edged glacial crystal reflections
	vec3 sun_dir = normalize(vec3(0.55, 0.72, 0.42));
	vec3 rim_light_dir = normalize(vec3(-0.62, 0.45, -0.64));
	float diff = clamp(dot(flat_n, sun_dir) * 0.55 + 0.45, 0.0, 1.0);
	vec3 half_sun = normalize(sun_dir + view_dir);
	vec3 half_rim = normalize(rim_light_dir + view_dir);
	float spec_sun = pow(max(dot(flat_n, half_sun), 0.0), 56.0);
	float spec_rim = pow(max(dot(flat_n, half_rim), 0.0), 28.0) * 0.65;

	// Internal glacial refraction veins + crystalline fracture cracks that ignite during pre-explosion resonance
	float vein = noise2(vec2(local_pos.x * 10.0 + local_pos.z * 10.0, local_pos.y * 5.2 - TIME * 1.6));
	float crack_n = abs(noise2(vec2(local_pos.y * 12.0, (local_pos.x + local_pos.z) * 14.0)) - 0.5);
	float fracture = smoothstep(0.10, 0.015, crack_n) * (0.28 + resonate_flash * 1.45);
	float frost_shimmer = smoothstep(0.45, 0.88, vein);

	// Razor luminous blade spine & beveled edge frost
	float spine = exp(-pow(abs(local_pos.x) * 15.0, 2.0)) * 0.42;

	// Deep sapphire shadow core -> vivid glacial turquoise body -> crisp diamond specular & frost rim
	vec3 ice_col = mix(deep_color, body_color, clamp(diff * 0.85 + frost_shimmer * 0.30, 0.0, 1.0));
	ice_col = mix(ice_col, vec3(0.42, 0.88, 1.0), clamp(fresnel * 0.85 + spine, 0.0, 1.0));
	ice_col += core_color * (spec_sun * 1.85 + spec_rim * 0.95 + fracture * 1.10 + fresnel * 0.45);
	ice_col = mix(ice_col, core_color * 1.15, resonate_flash * 0.42);

	ALBEDO = ice_col * emission_strength * (1.0 + resonate_flash * 0.38);
	ALPHA = clamp((0.76 + fresnel * 0.24 + spec_sun * 0.3 + resonate_flash * 0.2) * alpha_scale, 0.0, 1.0);
}
