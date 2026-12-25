shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_lod : hint_range(0.0, 4.0) = 1.6;
uniform float dim_amount : hint_range(0.0, 0.95) = 0.58;
uniform vec4 tint_color : source_color = vec4(0.03, 0.04, 0.055, 1.0);

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 2.0;
	vec3 c = textureLod(screen_tex, SCREEN_UV, blur_lod).rgb * 0.40;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, 0.0), blur_lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV - vec2(px.x, 0.0), blur_lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV + vec2(0.0, px.y), blur_lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV - vec2(0.0, px.y), blur_lod).rgb * 0.15;
	vec3 out_rgb = mix(c, tint_color.rgb, dim_amount);
	COLOR = vec4(out_rgb, COLOR.a);
}
