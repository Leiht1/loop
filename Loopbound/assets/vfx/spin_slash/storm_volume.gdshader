shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float intensity = 0.0;
uniform float clock = 0.0;
uniform float blade_phase = 0.0;
uniform float burst = 0.0;
uniform float finisher = 0.0;
varying vec3 world_center;

void vertex() {
	world_center = MODEL_MATRIX[3].xyz;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.13, 0.37, 0.71));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x),
			mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x),
			mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD - world_center;
	vec3 exit_point = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - world_center;
	vec3 ray = normalize(exit_point - eye);
	vec3 inv_ray = 1.0 / (sign(ray + vec3(0.000001)) * max(abs(ray), vec3(0.000001)));
	vec3 bounds = vec3(3.1, 1.9, 3.1);
	vec3 entry_axis = min((-bounds - eye) * inv_ray, (bounds - eye) * inv_ray);
	float entry = max(0.0, max(entry_axis.x, max(entry_axis.y, entry_axis.z)));
	float depth = texture(scene_depth, SCREEN_UV).r;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 hit_world = (INV_VIEW_MATRIX * vec4(hit.xyz / hit.w, 1.0)).xyz;
	float end = min(length(exit_point - eye), dot(hit_world - CAMERA_POSITION_WORLD, ray));
	float travel = max(0.0, end - entry);
	float stride = travel / 28.0;
	float offset = fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)));
	vec4 accumulated = vec4(0.0);
	vec3 glow_acc = vec3(0.0);
	for (int i = 0; i < 28; i++) {
		if (accumulated.a > 0.94 || stride <= 0.0) { break; }
		vec3 p = eye + ray * (entry + (float(i) + offset) * stride);
		float h = p.y + 1.9;
		vec2 bend = vec2(sin(h * 1.4 - clock * 2.2), cos(h * 1.2 - clock * 1.7)) * h * 0.13;
		vec2 ring = p.xz - bend;
		float radius = length(ring);
		float angle = atan(ring.y, ring.x);
		float curl = angle - clock * (2.5 + burst * 1.6 - h * 0.24) + h * 1.76;
		float band = 0.5 + 0.5 * sin(curl * 2.0 + h * 0.7);
		float core = exp(-pow(abs(h - 1.02) / 0.67, 2.0));
		float wall = 0.96 + h * 0.48 + band * 0.26;
		float width = 0.26 + core * 0.30;
		float shell = exp(-pow(abs(radius - wall) / width, 2.0)) * smoothstep(0.68, 1.08, radius);
		vec3 flow = vec3(cos(curl) * radius, h - clock * 0.78, sin(curl) * radius);
		float detail = noise(flow * 3.1) * 0.69 + noise(flow * 7.7 + 9.2) * 0.31;
		float torn = smoothstep(0.34, 0.72, detail + core * 0.08);
		float height_mask = smoothstep(0.06, 0.32, h) * (1.0 - smoothstep(1.98, 3.68, h));
		float density = shell * torn * height_mask * (0.48 + band * 0.76 + core * 1.65);
		float spark = pow(max(0.0, cos(angle - blade_phase + 0.48)), 16.0)
			* exp(-pow(abs(h - 0.96) / 0.42, 2.0));

		// Authentic diluted sumi-ink smoke (浓墨到淡墨晕染) — dark, atmospheric, never milky white!
		float wash = smoothstep(0.20, 0.85, detail * 0.85 + h * 0.12);
		vec3 color = mix(vec3(0.015, 0.018, 0.024), vec3(0.28, 0.31, 0.35), wash);
		vec3 spark_col = vec3(0.92, 0.96, 1.0);
		float alpha = 1.0 - exp(-density * intensity * stride * 0.78);
		float remain = 1.0 - accumulated.a;
		accumulated.rgb += remain * alpha * color;
		glow_acc += remain * alpha * spark_col * (spark * (1.2 + 0.9 * burst + 1.8 * finisher));
		accumulated.a += remain * alpha;
	}
	ALBEDO = accumulated.rgb / max(accumulated.a, 0.0001);
	EMISSION = glow_acc;
	ALPHA = accumulated.a;
}
