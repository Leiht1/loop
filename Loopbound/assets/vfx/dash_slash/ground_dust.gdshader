shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(cell), hash21(cell + vec2(1,0)), f.x),
		mix(hash21(cell + vec2(0,1)), hash21(cell + vec2(1,1)), f.x), f.y);
}

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	vec2 curl = vec2(noise2(p * 3.0 + TIME * 0.7), noise2(p * 3.0 - TIME * 0.6));
	vec2 q = p * 4.0 + (curl - 0.5) * 2.0;
	float detail = noise2(q) * 0.60 + noise2(q * 2.1) * 0.27 + noise2(q * 4.3) * 0.13;
	float envelope = 1.0 - smoothstep(0.18, 1.0, length(p));
	float density = smoothstep(0.12, 0.67, detail * envelope * 1.55);
	float raw_depth = texture(scene_depth, SCREEN_UV).r;
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	float soft_depth = smoothstep(0.0, 0.23, VERTEX.z - surface.z / surface.w);
	vec3 shadow = vec3(0.23, 0.18, 0.14);
	vec3 sunlit = vec3(0.44, 0.37, 0.29);
	ALBEDO = mix(shadow, sunlit, clamp(0.54 - p.y * 0.28 + detail * 0.26, 0.0, 1.0));
	ALPHA = density * envelope * COLOR.a * soft_depth;
}
