shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 敌人类型分层 & 架势/虚弱/红闪状态材质叠加层（material_overlay）
uniform vec3 body_tint : source_color = vec3(0.22, 0.18, 0.14);
uniform float body_opacity : hint_range(0.0, 0.85) = 0.22;
uniform vec3 rim_color : source_color = vec3(0.80, 0.66, 0.38);
uniform float rim_power : hint_range(1.5, 6.0) = 2.8;
uniform float rim_strength : hint_range(0.0, 3.0) = 1.15;
uniform float rim_opacity : hint_range(0.0, 1.0) = 0.72;
uniform float pulse_speed : hint_range(0.0, 16.0) = 0.0;
uniform float pulse_amount : hint_range(0.0, 0.6) = 0.0;
uniform float hit_flash_strength : hint_range(0.0, 1.5) = 0.0;
uniform vec3 hit_flash_color : source_color = vec3(1.0, 0.85, 0.62);

void fragment() {
	vec3 nrm = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	float ndotv = clamp(dot(nrm, view_dir), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, rim_power);

	float pulse = 1.0;
	if (pulse_speed > 0.01 && pulse_amount > 0.001) {
		pulse = 1.0 + sin(TIME * pulse_speed) * pulse_amount;
	}

	float rim_a = clamp(fresnel * rim_opacity * pulse, 0.0, 0.92);
	float base_a = clamp(body_opacity * pulse, 0.0, 0.85);
	float flash_a = clamp(hit_flash_strength, 0.0, 0.92);

	vec3 col = mix(body_tint, rim_color * rim_strength, clamp(fresnel * 1.35, 0.0, 1.0));
	float alpha = max(base_a, rim_a);

	if (flash_a > 0.005) {
		col = mix(col, hit_flash_color * 1.45, clamp(flash_a, 0.0, 1.0));
		alpha = max(alpha, flash_a * 0.78);
	}

	if (alpha < 0.01) {
		discard;
	}

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.94);
}
