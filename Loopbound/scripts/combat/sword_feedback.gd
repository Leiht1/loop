extends Node3D

const LIGHT_SLASH_SHADER := preload("res://assets/vfx/common/light_slash.gdshader")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")
const BASE_TRAIL_LIFE := 0.12
const HEAVY_TRAIL_LIFE := 0.165
const FINISHER_TRAIL_LIFE := 0.215

var weapon: Node3D
var ribbon := ImmediateMesh.new()
var ribbon_visual: MeshInstance3D
var straight_sword_mat: ShaderMaterial
var long_blade_mat: ShaderMaterial
var zanbato_mat: ShaderMaterial
var samples: Array = []
var sound := AudioStreamPlayer.new()
var prev_tip := Vector3.ZERO
var prev_base := Vector3.ZERO
var has_prev_sample := false
var last_swing_dir := Vector3.RIGHT
var last_attack_id := -1
var stage_fx_attack_id := -1
var ribbon_dissolve := 0.0
var ribbon_last_life := 0.14
var ribbon_dissolve_rate := 1.0

func _ready() -> void:
	weapon = get_parent()
	ribbon_visual = MeshInstance3D.new()
	ribbon_visual.mesh = ribbon

	# 直剑：极细冷钢锋线（7%~9%）+ 最轻拉丝风痕
	straight_sword_mat = VFX.create_slash_ribbon_material({
		"weapon_style": &"straight_sword",
		"element_type": &"none",
		"is_light_attack": true,
		"opacity_scale": 1.0,
		"render_priority": 2,
	})

	# 长刀：修长利落冷银细锋 + 流畅拉丝气流（对标参考图 1）
	long_blade_mat = VFX.create_slash_ribbon_material({
		"weapon_style": &"long_blade",
		"element_type": &"none",
		"is_light_attack": true,
		"opacity_scale": 1.0,
		"render_priority": 2,
	})

	# 斩马刀：重铁冷灰锋线（#A8B6C4）+ 略强空气折射劲风
	zanbato_mat = VFX.create_slash_ribbon_material({
		"weapon_style": &"zanbato",
		"element_type": &"none",
		"is_light_attack": true,
		"opacity_scale": 1.0,
		"render_priority": 2,
	})

	ribbon_visual.material_override = straight_sword_mat
	ribbon_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ribbon_visual)
	ribbon_visual.top_level = true
	ribbon_visual.global_transform = Transform3D.IDENTITY
	weapon.hit_confirmed.connect(on_hit)

func _get_actor_origin_and_forward(fallback_blade: Transform3D) -> Dictionary:
	# 沿节点树向上找到角色 CharacterBody3D，读取 body.visual 的真实面朝正前方（-visual.global_basis.z）
	# 避免误取右手 BoneAttachment3D 的骨骼朝向导致刀光飞偏
	var node: Node = get_parent()
	while node != null:
		if node is CharacterBody3D:
			var body_node := node as CharacterBody3D
			var origin_pos := body_node.global_position
			var vis: Variant = body_node.get("visual")
			var fwd: Vector3 = -(vis as Node3D).global_basis.z if (vis is Node3D) else -body_node.global_basis.z
			fwd.y = 0.0
			fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
			return {"origin": origin_pos, "forward": fwd}
		node = node.get_parent()
	var fb := -fallback_blade.basis.z
	fb.y = 0.0
	fb = fb.normalized() if fb.length_squared() > 0.001 else Vector3.FORWARD
	return {"origin": fallback_blade.origin, "forward": fb}

func _exit_tree() -> void:
	pass

func on_hit(hit_position: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var is_skill := weapon.attack_owner != null
	var is_zanbato: bool = weapon.weapon_data != null and weapon.weapon_data.weapon_id == &"zanbato"
	var is_long_blade: bool = weapon.weapon_data != null and weapon.weapon_data.weapon_id == &"long_blade"
	var stage := clampi(weapon.combo_index, 0, 4)
	if is_skill:
		CombatSFX.play(self, &"attack_hit_heavy", 0.94, -3.0, 0.04)
	elif is_zanbato:
		var zb_stage := clampi(stage, 0, 2)
		if zb_stage == 2:
			# 斩马刀第 3 击重劈：沉重金属击打 + 清脆锋刃叠层
			CombatSFX.play(self, &"attack_hit_heavy", 0.78, -0.8, 0.02)
			CombatSFX.play(self, &"attack_hit_heavy", 1.08, -5.5, 0.03)
		else:
			CombatSFX.play(self, &"attack_hit_heavy", [1.04, 0.94][zb_stage], [-3.2, -2.2][zb_stage], 0.03)
	elif is_long_blade:
		var lb_stage := clampi(stage, 0, 3)
		if lb_stage <= 1:
			CombatSFX.play(self, &"attack_hit_light", [1.04, 0.96][lb_stage], [-5.2, -4.4][lb_stage], 0.03)
		else:
			CombatSFX.play(self, &"attack_hit_heavy", [1.06, 0.90][lb_stage - 2], [-3.0, -1.5][lb_stage - 2], 0.025)
	elif stage <= 2:
		CombatSFX.play(self, &"attack_hit_light", [1.06, 1.00, 0.94][stage], [-6.5, -5.8, -5.0][stage], 0.035)
	else:
		CombatSFX.play(self, &"attack_hit_heavy", [1.00, 0.86][stage - 3], [-3.2, -1.2][stage - 3], 0.03)
	if is_skill:
		return
	var parent := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	if parent == null:
		return
	var swing_axis := last_swing_dir.normalized() if last_swing_dir.length_squared() > 0.001 else Vector3.RIGHT
	if is_zanbato:
		# 斩马刀 3 段重斩命中：重型暖白金星芒爆点 + 定向飞溅碎石粒子；第 3 段重劈附加地面震裂冲击波环
		var zb_stage := clampi(stage, 0, 2)
		var zb_scale: float = [1.05, 1.28, 1.68][zb_stage]
		var zb_dur: float = [0.19, 0.22, 0.28][zb_stage]
		var zb_sparks: int = [18, 24, 38][zb_stage]
		var zb_edge_col: Color = VFX.ZANBATO_GOLD_EDGE_COLOR if zb_stage == 2 else VFX.ZANBATO_EDGE_COLOR
		VFX.spawn_hit_spark_burst(parent, hit_position, Vector3.FORWARD, swing_axis, zb_scale * 0.82, {
			"weapon_style": &"zanbato",
			"element_type": &"none",
			"is_light_attack": true,
			"edge_color": zb_edge_col,
			"slash_count": 3,
			"duration": zb_dur,
			"spark_amount": zb_sparks,
			"core_hdr": 1.15,
			"ink_edge_strength": 0.55,
			"light_energy": 0.0,
		})
		VFX.spawn_rock_debris(parent, hit_position, swing_axis, [10, 14, 24][zb_stage], [0.78, 0.95, 1.30][zb_stage])
		VFX.spawn_element_accent_particles(parent, hit_position, swing_axis, &"none", zb_scale)
		if zb_stage == 2:
			var ground_pt := Vector3(hit_position.x, maxf(0.08, hit_position.y - 0.85), hit_position.z)
			VFX.spawn_shockwave_ring(parent, ground_pt, Vector3.UP, 3.45, 0.24, {
				"weapon_style": &"zanbato",
				"element_type": &"none",
				"is_light_attack": true,
				"is_ground_slam": true,
				"ring_thickness": 0.105,
			})
			VFX.spawn_ground_dust_burst(parent, ground_pt + Vector3.UP * 0.08, swing_axis, 16, 0.95, 3.8, 1.35, true)
		return
	if is_long_blade:
		# 长刀 4 段普攻命中：克制冷银细芒爆点；第 4 段纳刀弧月斩附加横向破空气浪环
		var lb_stage := clampi(stage, 0, 3)
		var lb_scale: float = [0.80, 0.88, 1.02, 1.20][lb_stage]
		var lb_dur: float = [0.15, 0.16, 0.18, 0.22][lb_stage]
		var lb_sparks: int = [10, 14, 18, 24][lb_stage]
		VFX.spawn_hit_spark_burst(parent, hit_position, Vector3.FORWARD, swing_axis, lb_scale, {
			"weapon_style": &"long_blade",
			"element_type": &"none",
			"is_light_attack": true,
			"slash_count": 2 if lb_stage == 0 else 3,
			"duration": lb_dur,
			"spark_amount": lb_sparks,
			"core_hdr": 1.15,
			"ink_edge_strength": 0.55,
			"light_energy": 0.0,
		})
		VFX.spawn_element_accent_particles(parent, hit_position, swing_axis, &"none", lb_scale)
		if lb_stage == 3:
			VFX.spawn_shockwave_ring(parent, hit_position, Vector3.UP, 2.65, 0.22, {
				"weapon_style": &"long_blade",
				"element_type": &"none",
				"is_light_attack": true,
				"ring_thickness": 0.072,
			})
		return
	# 直剑 5 段普攻：统一使用克制冷钢定向命中星芒爆点，关闭多余白光点源
	var burst_scale: float = [0.66, 0.72, 0.82, 0.96, 1.14][stage]
	var burst_dur: float = [0.13, 0.14, 0.15, 0.17, 0.20][stage]
	var burst_sparks: int = [8, 10, 14, 18, 24][stage]
	VFX.spawn_hit_spark_burst(parent, hit_position, Vector3.FORWARD, swing_axis, burst_scale, {
		"weapon_style": &"straight_sword",
		"element_type": &"none",
		"is_light_attack": true,
		"slash_count": 2 if stage < 2 else 3,
		"duration": burst_dur,
		"spark_amount": burst_sparks,
		"core_hdr": 1.12,
		"light_energy": 0.0,
	})
	if stage == 4:
		VFX.spawn_shockwave_ring(parent, hit_position, Vector3.UP, 1.98, 0.20, {
			"weapon_style": &"straight_sword",
			"element_type": &"none",
			"is_light_attack": true,
			"ring_thickness": 0.075,
		})

func spawn_zanbato_finisher_sparks(parent: Node, at: Vector3, swing_dir: Vector3) -> void:
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.amount = 36
	particles.lifetime = 0.36
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.direction = (swing_dir * 0.58 + Vector3.UP * 0.42).normalized()
	proc.spread = 72.0
	proc.initial_velocity_min = 5.0
	proc.initial_velocity_max = 12.0
	proc.gravity = Vector3(0.0, -12.0, 0.0)
	proc.damping_min = 4.0
	proc.damping_max = 8.0
	proc.scale_min = 0.85
	proc.scale_max = 1.55
	proc.color = Color(1.0, 0.96, 0.86, 1.0)
	particles.process_material = proc

	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.016, 0.016, 0.22)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.95, 0.84, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.86, 0.54)
	mat.emission_energy_multiplier = 3.8
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	spark_mesh.material = mat
	particles.draw_pass_1 = spark_mesh
	particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	if parent is Node3D:
		particles.position = (parent as Node3D).to_local(at)
	parent.add_child(particles)
	particles.global_position = at
	particles.reset_physics_interpolation()
	particles.restart()
	particles.emitting = true
	var timer := parent.get_tree().create_timer(particles.lifetime + 0.12)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free())

func spawn_zanbato_finisher_flash(parent: Node, at: Vector3, tint: Color) -> void:
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 3.5
	light.omni_range = 4.2
	parent.add_child(light)
	light.global_position = at
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.15).set_ease(Tween.EASE_OUT)
	tw.tween_callback(light.queue_free)

func spawn_light_sparks(parent: Node, at: Vector3, swing_dir: Vector3, stage: int) -> void:
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.amount = [10, 12, 16, 24, 36][stage]
	particles.lifetime = [0.18, 0.20, 0.22, 0.28, 0.36][stage]
	particles.one_shot = true
	particles.explosiveness = 0.94
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.direction = (swing_dir * 0.65 + Vector3.UP * 0.35).normalized()
	proc.spread = 54.0 + stage * 6.0
	proc.initial_velocity_min = 3.0 + stage * 0.75
	proc.initial_velocity_max = 6.2 + stage * 1.65
	proc.gravity = Vector3(0.0, -9.8, 0.0)
	proc.damping_min = 4.0
	proc.damping_max = 8.0
	proc.scale_min = 0.65 + stage * 0.08
	proc.scale_max = 1.15 + stage * 0.22
	proc.color = Color(1.0, 0.96, 0.86, 1.0)
	particles.process_material = proc

	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.014 + stage * 0.002, 0.014 + stage * 0.002, 0.11 + stage * 0.035)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.95, 0.82, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.92, 0.72) if stage < 3 else (Color(0.55, 0.92, 1.0) if stage == 3 else Color(1.0, 0.82, 0.38))
	mat.emission_energy_multiplier = 2.4 + stage * 0.65
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	spark_mesh.material = mat
	particles.draw_pass_1 = spark_mesh
	particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	if parent is Node3D:
		particles.position = (parent as Node3D).to_local(at)
	parent.add_child(particles)
	particles.global_position = at
	particles.reset_physics_interpolation()
	particles.restart()
	particles.emitting = true
	var timer := parent.get_tree().create_timer(particles.lifetime + 0.12)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free())

func spawn_hit_flash(parent: Node, at: Vector3, tint: Color, stage: int) -> void:
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = [1.05, 1.30, 1.65, 2.35, 3.40][stage]
	light.omni_range = 2.0 + stage * 0.65
	parent.add_child(light)
	light.global_position = at
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.075 + stage * 0.022).set_ease(Tween.EASE_OUT)
	tw.tween_callback(light.queue_free)

func _process(delta: float) -> void:
	var is_zanbato: bool = weapon.weapon_data != null and weapon.weapon_data.weapon_id == &"zanbato"
	var is_long_blade: bool = weapon.weapon_data != null and weapon.weapon_data.weapon_id == &"long_blade"
	var is_straight_sword := not is_zanbato and not is_long_blade
	var active_mat: ShaderMaterial = zanbato_mat if is_zanbato else (long_blade_mat if is_long_blade else straight_sword_mat)
	if ribbon_visual != null and ribbon_visual.material_override != active_mat:
		ribbon_visual.material_override = active_mat

	if not weapon.attacking or weapon.attack_owner != null:
		has_prev_sample = false
		if not samples.is_empty():
			for sample in samples:
				sample[2] -= delta
			while not samples.is_empty() and samples[0][2] <= 0.0:
				samples.pop_front()
			if active_mat != null:
				ribbon_dissolve = clampf(ribbon_dissolve + (delta * ribbon_dissolve_rate) / maxf(ribbon_last_life, 0.06), 0.0, 1.0)
				active_mat.set_shader_parameter("dissolve_progress", ribbon_dissolve)
			rebuild_ribbon(true)
		elif ribbon.get_surface_count() > 0:
			ribbon.clear_surfaces()
			ribbon_dissolve = 0.0
		return

	if weapon.attack_id != last_attack_id:
		last_attack_id = weapon.attack_id
		has_prev_sample = false
		samples.clear()
		ribbon_dissolve = 0.0

	var stage := clampi(weapon.combo_index, 0, 4)
	var max_life: float = [0.14, 0.15, 0.16, 0.18, 0.20][stage]
	var boost: float = [0.0, 0.15, 0.35, 0.60, 0.90][stage]
	if is_zanbato:
		# 玄铁斩马刀 3 段普攻：重铁冷灰锋线 + 略强空气折射，退场压缩至 0.18s ~ 0.24s
		var zb_stage := clampi(stage, 0, 2)
		max_life = [0.18, 0.21, 0.24][zb_stage]
		boost = [0.25, 0.55, 0.90][zb_stage]
		ribbon_last_life = max_life
		ribbon_dissolve_rate = 0.95
		zanbato_mat.set_shader_parameter("stage_boost", boost)
		zanbato_mat.set_shader_parameter("peak_alpha", [0.24, 0.27, 0.31][zb_stage])
		zanbato_mat.set_shader_parameter("refraction_strength", [0.013, 0.014, 0.015][zb_stage])
		zanbato_mat.set_shader_parameter("opacity_scale", 1.0)
	elif is_long_blade:
		# 唐横刀 4 段普攻：对标参考图 1，修长利落的冷银细锋 + 流畅拉丝气流，退场 0.16s ~ 0.22s
		var lb_stage := clampi(stage, 0, 3)
		max_life = [0.16, 0.18, 0.20, 0.22][lb_stage]
		boost = [0.20, 0.40, 0.65, 0.90][lb_stage]
		ribbon_last_life = max_life
		ribbon_dissolve_rate = 1.02
		long_blade_mat.set_shader_parameter("stage_boost", boost)
		long_blade_mat.set_shader_parameter("peak_alpha", [0.22, 0.24, 0.27, 0.30][lb_stage])
		long_blade_mat.set_shader_parameter("refraction_strength", [0.010, 0.011, 0.012, 0.013][lb_stage])
		long_blade_mat.set_shader_parameter("opacity_scale", 1.0)
	else:
		# 青冥直剑 5 段普攻：最细锋线（7%~9%）、最轻风痕、收尾最敏捷（0.14s ~ 0.20s）
		ribbon_last_life = max_life
		ribbon_dissolve_rate = 1.15
		straight_sword_mat.set_shader_parameter("stage_boost", boost)
		straight_sword_mat.set_shader_parameter("peak_alpha", [0.18, 0.19, 0.21, 0.23, 0.26][stage])
		straight_sword_mat.set_shader_parameter("refraction_strength", [0.008, 0.0085, 0.009, 0.010, 0.011][stage])
		straight_sword_mat.set_shader_parameter("opacity_scale", 1.0)

	for sample in samples:
		sample[2] -= delta
	while not samples.is_empty() and samples[0][2] <= 0.0:
		samples.pop_front()

	var draw_trail: bool = (
		weapon.active
		or (is_long_blade and stage == 2 and float(weapon.elapsed) >= 1.18 and float(weapon.elapsed) <= 1.66)
		or (is_long_blade and stage == 3 and float(weapon.elapsed) >= 1.92 and float(weapon.elapsed) <= 2.34)
		or (is_straight_sword and stage == 4 and float(weapon.elapsed) >= 1.92 and float(weapon.elapsed) <= 2.88)
		or (is_zanbato and stage == 2 and float(weapon.elapsed) >= 1.84 and float(weapon.elapsed) <= 2.34)
	)
	if draw_trail:
		ribbon_dissolve = 0.0
		if active_mat != null:
			active_mat.set_shader_parameter("dissolve_progress", 0.0)
		var blade := weapon.get_global_transform_interpolated()
		# 收紧普攻刀光幅宽至贴合真实刀长与挥砍轨迹（约原超标尺寸的 0.72x ~ 0.85x）
		var inner_y: float = [0.44, 0.42, 0.39, 0.35, 0.32][stage]
		var outer_ext: float = [0.00, 0.02, 0.05, 0.08, 0.13][stage]
		if is_zanbato:
			var zb_s := clampi(stage, 0, 2)
			inner_y = [0.16, 0.14, 0.10][zb_s]
			outer_ext = [0.12, 0.18, 0.25][zb_s]
		elif is_long_blade:
			var lb_s := clampi(stage, 0, 3)
			inner_y = [0.22, 0.20, 0.18, 0.16][lb_s]
			outer_ext = [0.06, 0.10, 0.14, 0.18][lb_s]
		var tip_y: float = maxf(0.92, float(weapon.blade_length) + 0.08) + outer_ext
		var inner := blade * Vector3(0.0, inner_y, 0.0)
		var outer := blade * Vector3(0.0, tip_y, 0.0)

		# 触发各武器标志性段位气浪特效（每段仅触发一次）
		if weapon.active and stage_fx_attack_id != weapon.attack_id and DisplayServer.get_name() != "headless":
			var host := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
			if host != null:
				if is_straight_sword and stage == 4:
					stage_fx_attack_id = weapon.attack_id
					var ring_center := blade * Vector3(0.0, 0.55, 0.0)
					VFX.spawn_shockwave_ring(host, ring_center, Vector3.UP, 1.85, 0.20, {
						"weapon_style": &"straight_sword",
						"element_type": &"none",
						"is_light_attack": true,
						"ring_thickness": 0.075,
					})
				elif is_long_blade and stage == 2:
					# 长刀第 3 段旋身回环斩：以角色中心附加横向扩散的细薄破风气环
					stage_fx_attack_id = weapon.attack_id
					var actor_pose_3 := _get_actor_origin_and_forward(blade)
					var ring_pt: Vector3 = (actor_pose_3["origin"] as Vector3) + Vector3.UP * 0.98
					VFX.spawn_shockwave_ring(host, ring_pt, Vector3.UP, 2.95, 0.22, {
						"weapon_style": &"long_blade",
						"element_type": &"none",
						"is_light_attack": true,
						"ring_thickness": 0.058,
					})
				elif is_long_blade and stage == 3:
					# 长刀第 4 段纳刀弧月斩：贴合真实刀长收缩尺寸与残影时长（0.22s，无额外泛光层）
					stage_fx_attack_id = weapon.attack_id
					var actor_pose := _get_actor_origin_and_forward(blade)
					var base_pt: Vector3 = actor_pose["origin"]
					var fwd_lb: Vector3 = actor_pose["forward"]
					var yaw_lb := atan2(-fwd_lb.x, -fwd_lb.z)
					VFX.spawn_arc_slash(host, base_pt + Vector3.UP * 1.04 + fwd_lb * 0.36,
						Basis(Vector3.UP, yaw_lb) * Basis(Vector3.FORWARD, deg_to_rad(-8.0)), {
						"weapon_style": &"long_blade",
						"element_type": &"none",
						"is_light_attack": true,
						"arc_deg": 176.0,
						"inner_radius": 0.72,
						"outer_radius": 1.82,
						"start_scale": Vector3(0.82, 1.0, 0.82),
						"end_scale": Vector3(1.12, 1.0, 1.08),
						"travel_dist": 1.65,
						"travel_dir": fwd_lb,
						"spin_deg": 24.0,
						"duration": 0.22,
						"dual_layer": false,
					})
					VFX.spawn_ground_dust_burst(host, base_pt + Vector3.UP * 0.12 + fwd_lb * 0.90, fwd_lb, 16, 0.90, 3.4, 1.25, false)
				elif is_zanbato and stage == 2:
					# 斩马刀第 3 段重劈：附加贴地暗灰破风冲击波环与扬尘碎石
					stage_fx_attack_id = weapon.attack_id
					var slam_pt := Vector3(outer.x, maxf(0.08, blade.origin.y - 0.90), outer.z)
					VFX.spawn_shockwave_ring(host, slam_pt, Vector3.UP, 3.60, 0.24, {
						"weapon_style": &"zanbato",
						"element_type": &"none",
						"is_light_attack": true,
						"is_ground_slam": true,
						"ring_thickness": 0.105,
					})
					VFX.spawn_ground_dust_burst(host, slam_pt + Vector3.UP * 0.08, Vector3.FORWARD, 18, 1.05, 4.0, 1.45, true)
					VFX.spawn_rock_debris(host, slam_pt + Vector3.UP * 0.10, Vector3.UP, 14, 1.05, 78.0)

		if has_prev_sample:
			var tip_delta := outer - prev_tip
			if tip_delta.length_squared() > 0.0001:
				last_swing_dir = tip_delta.normalized()
		samples.append([inner, outer, max_life, max_life])
		prev_base = inner
		prev_tip = outer
		has_prev_sample = true
	else:
		has_prev_sample = false
		if active_mat != null and not samples.is_empty():
			ribbon_dissolve = clampf(ribbon_dissolve + (delta * ribbon_dissolve_rate) / maxf(max_life, 0.06), 0.0, 1.0)
			active_mat.set_shader_parameter("dissolve_progress", ribbon_dissolve)

	rebuild_ribbon(true)

func rebuild_ribbon(use_smooth_arc := false) -> void:
	if use_smooth_arc:
		VFX.rebuild_smooth_arc_ribbon(ribbon, samples, 8, 3, 0.08)
		return
	ribbon.clear_surfaces()
	if samples.size() < 2:
		return
	var count := samples.size()
	ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, count):
		var a = samples[i - 1]
		var b = samples[i]
		var u0 := float(i - 1) / float(count - 1)
		var u1 := float(i) / float(count - 1)
		var a0 := clampf(a[2] / a[3], 0.0, 1.0)
		var a1 := clampf(b[2] / b[3], 0.0, 1.0)
		var c0 := Color(1.0, 1.0, 1.0, a0)
		var c1 := Color(1.0, 1.0, 1.0, a1)
		ribbon.surface_set_color(c0)
		ribbon.surface_set_uv(Vector2(u0, 0.0))
		ribbon.surface_add_vertex(a[0])
		ribbon.surface_set_color(c0)
		ribbon.surface_set_uv(Vector2(u0, 1.0))
		ribbon.surface_add_vertex(a[1])
		ribbon.surface_set_color(c1)
		ribbon.surface_set_uv(Vector2(u1, 1.0))
		ribbon.surface_add_vertex(b[1])

		ribbon.surface_set_color(c0)
		ribbon.surface_set_uv(Vector2(u0, 0.0))
		ribbon.surface_add_vertex(a[0])
		ribbon.surface_set_color(c1)
		ribbon.surface_set_uv(Vector2(u1, 1.0))
		ribbon.surface_add_vertex(b[1])
		ribbon.surface_set_color(c1)
		ribbon.surface_set_uv(Vector2(u1, 0.0))
		ribbon.surface_add_vertex(b[0])
	ribbon.surface_end()
