shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled;

uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float power_boost : hint_range(0.0, 3.0) = 1.0;
uniform float flow_speed : hint_range(-8.0, 8.0) = 2.8;

float scale_pattern(vec2 uv) {
	// Crisp overlapping Eastern Dragon imbricated scales flowing down the body!
	vec2 p = uv * vec2(11.0, 15.0);
	float row = floor(p.x);
	p.y += mod(row, 2.0) * 0.5;
	vec2 f = fract(p) - vec2(0.5, 0.5);
	float d = length(vec2(f.x * 1.15, f.y));
	float rim = exp(-abs(d - 0.42) * 20.0);
	float dome = smoothstep(0.48, 0.08, d);
	return rim * 0.78 + dome * 0.22;
}

void fragment() {
	vec3 view_dir = normalize(-VERTEX);
	vec3 norm = normalize(NORMAL);
	float ndv = abs(dot(norm, view_dir));
	float fresnel = pow(1.0 - ndv, 2.3);

	// 3D Sculptural Directional Shading so antlers, snout ridges, claws & muscles read with deep 3D volume!
	float key_lit = clamp(dot(norm, normalize(vec3(0.45, 0.78, 0.42))) * 0.5 + 0.5, 0.0, 1.0);
	float spec = pow(clamp(dot(reflect(-normalize(vec3(0.45, 0.78, 0.42)), norm), view_dir), 0.0, 1.0), 14.0);

	// Vertex color masks baked in Blender:
	// COLOR.r = Liquid Imperial Gold (Antlers, Whiskers, Dorsal Flame Fins, Fangs, Claws)
	// COLOR.g = Deep Jewel Emerald-Jade Dragon Scales
	// COLOR.b = Blinding White-Gold Roaring Eyes & Dragon Breath Throat Core
	float gold_mask = smoothstep(0.45, 0.92, COLOR.r) * (1.0 - smoothstep(0.65, 0.98, COLOR.b));
	float core_mask = smoothstep(0.55, 0.95, COLOR.b);

	vec2 flow_uv = vec2(UV.x - TIME * flow_speed * 0.18, UV.y);
	float scales = scale_pattern(flow_uv);
	float shimmer = 0.74 + 0.26 * sin(UV.x * 24.0 - TIME * 7.5 + UV.y * 6.0);

	// Deep Jewel Emerald-Jade × Rich Burnished Imperial Gold (NO pale mint washout!)
	vec3 shadow_jade = vec3(0.012, 0.11, 0.09);
	vec3 jewel_jade = vec3(0.04, 0.46, 0.34);
	vec3 mint_rim = vec3(0.30, 0.96, 0.72);

	vec3 bronze_gold = vec3(0.48, 0.26, 0.03);
	vec3 imperial_gold = vec3(0.96, 0.64, 0.10);
	vec3 bright_gold = vec3(1.0, 0.88, 0.42);
	vec3 white_core = vec3(1.0, 0.97, 0.84);

	// Jewel-like sculpted emerald dragon body
	vec3 jade_col = mix(shadow_jade, jewel_jade, 0.28 + key_lit * 0.72);
	vec3 jade_em = jade_col * (0.45 + scales * 0.55)
		+ jewel_jade * (scales * 0.62 * shimmer + spec * 0.85)
		+ mint_rim * (fresnel * 1.15 + pow(fresnel, 3.8) * 0.95);

	// Rich metallic Imperial Gold antlers, dorsal fins, whiskers & claws
	vec3 gold_col = mix(bronze_gold, imperial_gold, 0.25 + key_lit * 0.75);
	vec3 gold_em = gold_col * (0.72 + shimmer * 0.25)
		+ bright_gold * (fresnel * 1.15 + spec * 1.35);

	// Blazing golden eyes & dragon-breath roaring throat
	vec3 core_em = white_core * 2.2 + bright_gold * 1.4;

	vec3 final_albedo = mix(jade_col, gold_col, gold_mask);
	final_albedo = mix(final_albedo, white_core, core_mask);

	vec3 final_em = mix(jade_em, gold_em, gold_mask);
	final_em = mix(final_em, core_em, core_mask);

	ALBEDO = final_albedo;
	EMISSION = final_em * (0.68 + 0.34 * power_boost) * alpha_mul;
	ALPHA = clamp((0.90 + fresnel * 0.10 + gold_mask * 0.08) * alpha_mul, 0.0, 1.0);
}
