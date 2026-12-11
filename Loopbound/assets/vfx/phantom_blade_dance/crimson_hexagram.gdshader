shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float pulse : hint_range(0.0, 2.0) = 0.0;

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

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);

	// COMPLETELY UNIQUE Eastern Crimson Sword-Saint Duel Field (NO generic magic circles or spoked wheels!):
	// 1. Calligraphic Sumi-e Brushstroke Enso Ring (禅宗水墨泼墨血环 — organic ink-wash brush width & splatter!)
	float brush_n = noise2(vec2(ang * 5.0, r * 7.0));
	float brush_fine = noise2(vec2(ang * 19.0, r * 14.0));
	float ring_w = 0.045 + 0.055 * brush_n + 0.025 * sin(ang * 3.0 + 0.7);
	float ink_ring = smoothstep(ring_w + 0.02, ring_w * 0.35, abs(r - 0.87 + (brush_n - 0.5) * 0.04));
	float ring_red_rim = exp(-abs(r - 0.87 + (brush_n - 0.5) * 0.04) * 38.0) * (0.55 + 0.65 * brush_fine);

	// 2. Blooming 12-Petal Crimson Spider-Lily / Sword-Lotus at Center (盛放彼岸红莲/剑莲!)
	float lotus_ang = ang - TIME * 0.24;
	float petal_r = 0.38 + 0.16 * pow(abs(sin(lotus_ang * 6.0)), 1.6);
	float inner_petal_r = 0.22 + 0.10 * pow(abs(cos(lotus_ang * 6.0)), 1.8);
	float lotus_outline = exp(-abs(r - petal_r) * 34.0) * smoothstep(0.18, 0.30, r);
	float lotus_inner = exp(-abs(r - inner_petal_r) * 38.0);
	float lotus_fill = smoothstep(petal_r + 0.02, petal_r - 0.06, r) * (0.25 + 0.55 * pow(abs(sin(lotus_ang * 6.0)), 1.4));

	// 3. Six Razor-Sharp Glowing Earth Sword-Gash Scars slicing straight across the courtyard!
	float scar_a = mod(ang + 0.523599, 1.047198) - 0.523599;
	float scar_dist = abs(sin(scar_a)) * r;
	float sword_scars = exp(-scar_dist * 46.0) * smoothstep(0.92, 0.74, r) * smoothstep(0.06, 0.24, r);

	// 4. Six Oriental Diamond Vermilion Talismans (朱砂剑符) marking the 6 Phantom Vertices!
	vec2 v_local = vec2(cos(scar_a), sin(scar_a)) * r - vec2(0.84, 0.0);
	float diamond = abs(v_local.x) * 1.4 + abs(v_local.y) * 1.8;
	float talisman = smoothstep(0.11, 0.075, diamond);
	float talisman_rim = exp(-abs(diamond - 0.095) * 42.0);

	// Flicked sumi-e ink splatter flecks around the brush ring
	float splat = step(0.84, noise2(p * 18.0)) * smoothstep(0.98, 0.72, r) * smoothstep(0.56, 0.78, r);

	vec3 sumi_ink = vec3(0.02, 0.004, 0.006);
	vec3 dark_blood = vec3(0.42, 0.02, 0.04);
	vec3 vermilion = vec3(0.98, 0.10, 0.14);
	vec3 gold = vec3(1.0, 0.78, 0.24);
	vec3 hot_w = vec3(1.0, 0.94, 0.88);

	// Blend dark sumi-e ink foundation with blazing vermilion lotus, sword scars & gold talismans!
	vec3 albedo = mix(sumi_ink, dark_blood, clamp(lotus_fill + splat * 0.5, 0.0, 1.0));
	albedo = mix(albedo, vermilion, clamp(lotus_outline + sword_scars + ring_red_rim + talisman * 0.6, 0.0, 1.0));

	vec3 em = dark_blood * (lotus_fill * 0.85)
		+ vermilion * (lotus_outline * 1.85 + lotus_inner * 1.4 + sword_scars * 1.95 + ring_red_rim * 1.45 + talisman * 1.35)
		+ gold * (talisman_rim * 2.2 + lotus_inner * 0.95 + sword_scars * 0.65)
		+ hot_w * (sword_scars * 0.45 + talisman_rim * 0.55);

	float alpha = clamp((ink_ring * 0.88 + splat * 0.65 + lotus_fill * 0.55 + lotus_outline + lotus_inner + sword_scars + talisman + talisman_rim)
		* fade * smoothstep(1.0, 0.92, r), 0.0, 0.95);
	ALBEDO = albedo;
	EMISSION = em * (0.95 + pulse * 0.55) * fade;
	ALPHA = alpha;
}
