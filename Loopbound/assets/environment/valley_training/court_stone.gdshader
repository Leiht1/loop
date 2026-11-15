shader_type spatial;

uniform sampler2D limestone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D limestone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D limestone_arm : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	vec2 center = p - vec2(0.0, -0.9);
	float radius = length(center);
	float ring_line = min(abs(radius - 4.7), min(abs(radius - 4.48), abs(radius - 3.6)));
	float angle = atan(center.y, center.x);
	float spokes = abs(sin(angle * 12.0)) * radius * 0.065;
	float inlay = max(1.0 - smoothstep(0.018, 0.054, ring_line),
		(1.0 - smoothstep(0.009, 0.04, spokes)) * step(3.6, radius) * step(radius, 4.47));
	float ornament = abs(radius - (0.95 + cos(angle * 8.0) * 0.34));
	inlay = max(inlay, 1.0 - smoothstep(0.019, 0.047, ornament));
	vec2 pattern = p * 0.18;
	vec3 stone = texture(limestone, pattern).rgb;
	stone *= 0.82 + 0.17 * sin(p.x * 0.42 + cos(p.y * 0.51)) * cos(p.y * 0.37);
	ALBEDO = mix(stone, vec3(0.46, 0.35, 0.19) * (0.83 + stone.r * 0.52), inlay * 0.80);
	vec3 normal_dx = texture(limestone_normal, pattern).rgb;
	NORMAL_MAP = vec3(normal_dx.r, 1.0 - normal_dx.g, normal_dx.b);
	NORMAL_MAP_DEPTH = 0.66;
	AO = texture(limestone_arm, pattern).r;
	float damp = smoothstep(0.32, 0.86, sin(p.x * 0.44 - 0.6) * sin(p.y * 0.38));
	ROUGHNESS = mix(0.79, 0.42, damp);
	SPECULAR = 0.36;
}
