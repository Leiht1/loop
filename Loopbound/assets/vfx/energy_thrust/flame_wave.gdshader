shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float strength = 1.0;
uniform float energy = 3.2;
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

float fbm(vec2 p) {
	float v = 0.0;
	v += 0.52 * noise2(p);
	v += 0.31 * noise2(p * 2.13 + vec2(4.1, -2.7));
	v += 0.17 * noise2(p * 4.41 + vec2(-3.3, 6.2));
	return v;
}

// Rich crimson-flame blackbody ramp: charred burgundy -> deep crimson -> roaring flame-orange -> molten gold -> white-hot core.
vec3 fire_ramp(float temp) {
	vec3 char_red = vec3(0.20, 0.012, 0.008);
	vec3 crimson = vec3(0.84, 0.055, 0.015);
	vec3 orange = vec3(1.0, 0.28, 0.02);
	vec3 yellow = vec3(1.0, 0.72, 0.12);
	vec3 white_hot = vec3(1.0, 0.97, 0.84);
	vec3 c = mix(char_red, crimson, smoothstep(0.0, 0.36, temp));
	c = mix(c, orange, smoothstep(0.32, 0.66, temp));
	c = mix(c, yellow, smoothstep(0.64, 0.88, temp));
	c = mix(c, white_hot, smoothstep(0.86, 1.0, temp));
	return c;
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
	float temp = 0.0;
	float mask = 0.0;

	if (shape == 0) {
		// Roaring jet of fire streaming along the lance axis (UV.x = 1 at head).
		float u = UV.x;
		vec2 warp = vec2(fbm(vec2(u * 5.0 - TIME * 12.0, p.y * 3.0)), fbm(vec2(u * 8.0 - TIME * 16.0 + 3.1, p.y * 5.0)));
		float width = max(0.06, pow(sin(u * PI), 0.55) * (0.78 + 0.35 * warp.x));
		float y = abs(p.y + (warp.y - 0.5) * 0.42 * (1.0 - u * 0.6)) / width;
		float body = 1.0 - smoothstep(0.25, 1.05, y + (1.0 - warp.x) * 0.48);
		float env = smoothstep(0.0, 0.32, u) * (1.0 - smoothstep(0.92, 1.0, u));
		float heat_val = clamp((1.0 - y * 0.92) * 0.85 + warp.x * 0.42, 0.0, 1.0) * env;
		mask = smoothstep(0.14, 0.42, body * env);
		temp = clamp(heat_val * 1.15, 0.0, 1.0);
	} else if (shape == 3) {
		// Swept cross flame-wave: molten orange-yellow leading edge shredding back into licking fire tongues!
		float span = abs(p.x);
		float tip_mask = 1.0 - smoothstep(0.68, 1.0, span);
		vec2 flow = vec2(UV.x * 9.0, UV.y * 4.5 - TIME * 14.0);
		float w = fbm(flow);
		float tongues = fbm(vec2(UV.x * 16.0 + (w - 0.5) * 2.4, UV.y * 7.0 - TIME * 22.0));
		// Eroding ragged flame tongues behind the leading fire crest.
		float flame_reach = mix(0.22, 0.98, pow(tongues, 1.15)) * tip_mask;
		float body = smoothstep(flame_reach + 0.10, flame_reach - 0.14, UV.y);
		float leading_fire = exp(-UV.y * UV.y * 28.0) * tip_mask;
		float molten_rim = exp(-UV.y * UV.y * 95.0) * tip_mask;
		float detached_wisps = smoothstep(0.66, 0.80, tongues) * (1.0 - smoothstep(0.45, 0.98, UV.y)) * tip_mask * 0.7;
		mask = clamp(max(body * tip_mask, detached_wisps) + leading_fire * 0.85, 0.0, 1.0);
		temp = clamp((1.0 - UV.y * 1.12) * 0.62 + tongues * 0.28 + molten_rim * 0.62, 0.0, 1.0);
	} else if (shape == 1) {
		// Ragged burning ring of fire (organic flames licking outward, NOT a smooth radar ring).
		float r = length(p);
		float angle = atan(p.y, p.x);
		float n1 = fbm(vec2(cos(angle) * 3.2 + sin(angle) * 1.4, r * 4.5 - TIME * 9.0));
		float n2 = fbm(vec2(angle * 3.0 - TIME * 5.0, r * 7.0 - TIME * 14.0));
		float flames = n1 * 0.55 + n2 * 0.45;
		float target_r = 0.64 + (flames - 0.5) * 0.28;
		float ring = 1.0 - smoothstep(0.05, 0.24, abs(r - target_r));
		float clipped = ring * (1.0 - smoothstep(0.84, 1.0, r));
		mask = smoothstep(0.24, 0.58, clipped + flames * 0.34 * ring);
		temp = clamp(clipped * 0.66 + flames * 0.32, 0.0, 1.0);
	} else {
		// Rising turbulent fireball / charge flame crown (billboard).
		vec2 q = p;
		q.y -= 0.10;
		float n1 = fbm(vec2(q.x * 3.2, q.y * 3.0 + TIME * 6.5));
		float n2 = fbm(vec2(q.x * 6.5 + (n1 - 0.5) * 2.2, q.y * 6.0 + TIME * 11.5));
		float flame_n = n1 * 0.52 + n2 * 0.48;
		// Flame teardrop narrows upward and licks into dancing tips.
		float width_scale = mix(1.0, 1.65, smoothstep(-0.4, 0.85, -q.y));
		vec2 distorted = vec2(q.x * width_scale + (flame_n - 0.5) * 0.48, q.y * 0.88 + (n2 - 0.5) * 0.35);
		float r = length(distorted);
		float field = (1.0 - smoothstep(0.12, 0.92, r)) + (flame_n - 0.46) * 0.55;
		mask = smoothstep(0.24, 0.52, field) * (1.0 - smoothstep(0.78, 1.0, length(p)));
		temp = clamp((1.0 - r * 1.15) * 0.72 + flame_n * 0.36, 0.0, 1.0);
	}

	vec3 col = fire_ramp(temp);
	ALBEDO = col;
	// Hot orange-yellow-white interior blooms richly; deep crimson outer tongues stay saturated and fiery!
	float emit_curve = smoothstep(0.12, 0.95, temp);
	EMISSION = col * energy * (0.28 + 1.85 * emit_curve * emit_curve) * mask * strength;
	ALPHA = clamp(mask * strength, 0.0, 0.96);
}
