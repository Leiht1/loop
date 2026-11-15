shader_type spatial;

uniform sampler2D rock_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world;
varying vec3 world_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = abs(normalize(world_normal));
	vec3 w = pow(n, vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.001);
	vec3 strata = vec3(world.x, world.y * 1.5, world.z) * 0.21;
	vec3 stone = texture(rock_color, strata.yz, 1.1).rgb * w.x
		+ texture(rock_color, strata.xz, 1.1).rgb * w.y
		+ texture(rock_color, strata.xy, 1.1).rgb * w.z;
	float mottling = sin(world.x * 0.48 + cos(world.z * 0.66)) * sin(world.z * 0.51);
	float detail = texture(rock_color, world.xz * 0.58).r;
	vec3 earth = mix(vec3(0.045, 0.081, 0.032), vec3(0.15, 0.22, 0.072), mottling * 0.36 + 0.47);
	earth *= 0.69 + detail * 0.53;
	float soil = smoothstep(0.48, 0.83, n.y + mottling * 0.14);
	ALBEDO = mix(stone * vec3(0.74, 0.80, 0.83), earth, soil);
	ROUGHNESS = 0.93;
}
