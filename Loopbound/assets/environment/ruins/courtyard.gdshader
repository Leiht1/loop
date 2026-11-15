shader_type spatial;
render_mode diffuse_burley;
varying vec2 world_xz;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),
		mix(hash(i+vec2(0,1)), hash(i+vec2(1,1)),u.x),u.y);
}

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz;
	float patches = noise(p*0.38);
	float micro = noise(p*11.0);
	vec3 grass = mix(vec3(0.075,0.115,0.048), vec3(0.205,0.235,0.095), patches);
	vec2 tile = p / vec2(1.32, 0.96);
	tile.x += 0.5 * mod(floor(tile.y), 2.0);
	vec2 edge = abs(fract(tile)-0.5);
	float seam = smoothstep(0.448, 0.486, max(edge.x, edge.y) + (noise(p*8.0)-0.5)*0.027);
	float variety = hash(floor(tile));
	vec3 stone = mix(vec3(0.21,0.245,0.223), vec3(0.37,0.365,0.30), variety);
	stone = mix(stone, grass * 0.78, seam * 0.85);
	float court_radius = length((p - vec2(0.0,-1.0)) / vec2(8.2, 12.0));
	float gate_path = abs(p.x / 2.35) + 1.1 * smoothstep(-11.5,-7.2,p.y);
	float courtyard = 1.0 - smoothstep(0.85,1.15,min(court_radius, gate_path) + (patches-0.5)*0.48);
	float ring = 1.0 - smoothstep(0.04,0.11,abs(length(p-vec2(0,-1))-3.25));
	float core = 1.0 - smoothstep(0.045,0.085,abs(p.x)+abs(p.y+1.0)-0.82);
	stone = mix(stone, vec3(0.47,0.30,0.13), max(ring,core)*(0.62-seam*0.34));
	ALBEDO = mix(grass, stone, courtyard) * (0.86 + 0.2*micro + 0.07*patches);
	ROUGHNESS = 0.96;
}


