shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float intensity = 0.0;
uniform float phase = 0.0;
uniform float layer = 0.0;

void vertex() {
	float h = UV.x;
	vec3 p = VERTEX;
	float radius = length(p.xz);
	float theta = atan(p.z, p.x);
	float yaw = phase * (1.0 - layer * 0.07) + sin(TIME * 4.5 + h * 9.0 + layer) * h * 0.24;
	p.xz = vec2(cos(theta + yaw), sin(theta + yaw)) * (radius + sin(theta * 3.0 + TIME * 5.0) * 0.12);
	p.y += sin(theta * 2.0 + TIME * 7.0) * h * 0.22;
	VERTEX = p;
}

void fragment() {
	float h = UV.x;
	float span = UV.y;
	float sweep = sin(h * 49.0 - TIME * 8.0 + span * 5.0) * sin(h * 21.0 - TIME * 3.0 + layer);
	float edge = abs(span - 0.5) * 2.0 + sweep * 0.16;
	float wisps = pow(0.5 + 0.5 * cos(span * 29.0 + sweep * 2.2), 7.0);
	float mask = (1.0 - smoothstep(0.05, 0.97, edge))
		* smoothstep(0.0, 0.10, h) * (1.0 - smoothstep(0.62, 0.98, h));
	float shear = smoothstep(-0.6, 0.75, sweep);
	ALBEDO = mix(vec3(0.24, 0.39, 0.47), vec3(0.74, 0.91, 0.97), shear);
	EMISSION = vec3(0.23, 0.56, 0.88) * wisps * 0.8;
	ALPHA = intensity * mask * (0.10 + 0.29 * shear + 0.35 * wisps);
}

