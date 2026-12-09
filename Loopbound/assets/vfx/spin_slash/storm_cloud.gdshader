shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float intensity = 0.0;
uniform float cast_time = 0.0;

float hash(float value) {
	return fract(sin(value * 127.1) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float seed = dot(cell, vec2(1.0, 57.0));
	return mix(mix(hash(seed), hash(seed + 1.0), f.x),
		mix(hash(seed + 57.0), hash(seed + 58.0), f.x), f.y);
}

void fragment() {
	vec2 ground = (UV - 0.5) * 9.0;
	float dust = 0.0;
	for (int i = 0; i < 14; i++) {
		float seed = float(i) + 1.0;
		float delay = seed * 0.103 + hash(seed * 7.0) * 0.21;
		float period = mix(0.76, 1.49, hash(seed * 1.9));
		float clock = cast_time - delay;
		float cycle = floor(clock / period);
		float age = fract(clock / period);
		float id = seed * 13.0 + cycle * 5.17;
		float angle = hash(id) * 6.2831853;
		vec2 outward = vec2(cos(angle), sin(angle));
		vec2 sideways = vec2(-outward.y, outward.x);
		float drift = 1.0 - exp(-age * 2.6);
		vec2 center = outward * (mix(0.65, 1.5, hash(id + 4.0)) + drift * mix(0.85, 2.8, hash(id + 9.0)));
		center += sideways * drift * mix(-0.53, 0.65, hash(id + 3.0));
		vec2 relative = ground - center;
		vec2 p = vec2(dot(relative, outward), dot(relative, sideways))
			/ vec2(0.42 + age * 0.79, 0.36 + age * 0.51);
		float flow = noise(p * 2.2 + vec2(id, -age * 1.5));
		flow = flow * 0.73 + 0.27 * noise(p * 5.1 + vec2(age * 2.0, id));
		float edge = length(p) + (0.48 - flow) * 0.50;
		float density = (1.0 - smoothstep(0.16, 1.0, edge)) * mix(0.32, 1.0, flow);
		dust += density * step(0.0, clock) * smoothstep(0.0, 0.14, age)
			* (1.0 - smoothstep(0.29, 1.0, age));
	}
	float opacity = 1.0 - exp(-dust * 1.30);
	ALBEDO = mix(vec3(0.11, 0.13, 0.16), vec3(0.42, 0.46, 0.50), smoothstep(0.0, 0.90, opacity));
	ALPHA = opacity * intensity * 0.86;
}

