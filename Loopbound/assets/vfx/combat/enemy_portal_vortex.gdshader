shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 分波刷怪水墨朱砂传送门（严格使用成品贴图 vfx_enemy_portal.png）
uniform sampler2D portal_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float open_progress : hint_range(0.0, 1.0) = 1.0;
uniform float spin_speed : hint_range(-6.0, 6.0) = 1.65;
uniform float hdr_boost : hint_range(0.5, 3.0) = 1.35;

void fragment() {
	vec2 uv_c = UV - vec2(0.5);
	float dist = length(uv_c) * 2.0;
	float angle = TIME * spin_speed + (1.0 - clamp(dist, 0.0, 1.0)) * 0.45;
	float ca = cos(angle);
	float sa = sin(angle);
	vec2 rot_uv = vec2(uv_c.x * ca - uv_c.y * sa, uv_c.x * sa + uv_c.y * ca) + vec2(0.5);

	vec4 tex = texture(portal_tex, rot_uv);
	float edge_clip = 1.0 - smoothstep(max(open_progress - 0.12, 0.0), open_progress + 0.05, dist);
	float alpha = tex.a * edge_clip * clamp(open_progress * 1.35, 0.0, 1.0);
	if (alpha < 0.015) {
		discard;
	}

	float cinnabar_boost = smoothstep(0.15, 0.65, tex.r - tex.b);
	vec3 col = tex.rgb * (1.0 + cinnabar_boost * hdr_boost);
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.98);
}
