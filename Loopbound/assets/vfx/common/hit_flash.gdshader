shader_type spatial;
render_mode unshaded, cull_back, blend_add, depth_draw_never, shadows_disabled;

uniform vec4 flash_color : source_color = vec4(0.35, 0.90, 1.0, 1.0);
uniform float strength : hint_range(0.0, 2.0) = 1.0;

void fragment() {
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, 2.0);
	// Crisp HDR rim highlight with gentle interior wash so enemy details never clip into a white blob.
	vec3 core = mix(flash_color.rgb, vec3(1.0, 0.98, 0.94), rim * 0.72);
	ALBEDO = core;
	EMISSION = core * (0.42 + rim * 3.1) * strength;
	ALPHA = clamp((0.22 + rim * 0.78) * strength, 0.0, 1.0);
}
