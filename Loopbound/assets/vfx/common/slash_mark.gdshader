shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform vec4 core_color : source_color = vec4(1.0, 0.98, 0.90, 1.0);
uniform vec4 edge_color : source_color = vec4(0.18, 0.82, 1.0, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float energy : hint_range(0.5, 10.0) = 4.6;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float fade = pow(1.0 - progress, 1.4);
	// Primary razor-sharp horizontal slash cut (stretched along local X).
	float stretch = mix(0.65, 1.12, smoothstep(0.0, 0.28, progress));
	float sx = abs(p.x) / max(stretch, 0.001);
	float width_taper = max(0.012, (1.0 - sx * sx) * mix(0.16, 0.025, progress));
	float main_cut = exp(-abs(p.y) / width_taper) * smoothstep(1.0, 0.15, sx);

	// Secondary subtle cross glint.
	float cross_cut = exp(-abs(p.x) / mix(0.08, 0.018, progress)) * exp(-abs(p.y) * 3.4) * pow(1.0 - progress, 2.2);

	// Central hot star flash.
	float r = length(p * vec2(1.0, 1.6));
	float core_flash = exp(-r * (6.5 + progress * 14.0)) * pow(1.0 - progress, 2.4);

	float total = clamp(main_cut * 1.15 + cross_cut * 0.55 + core_flash * 1.3, 0.0, 2.2);
	float hot = clamp(main_cut * 0.75 + core_flash * 1.15, 0.0, 1.0);
	vec3 col = mix(edge_color.rgb, core_color.rgb, smoothstep(0.22, 0.85, hot));
	ALBEDO = col;
	EMISSION = col * energy * total * fade;
	ALPHA = clamp(total * fade, 0.0, 1.0);
}
