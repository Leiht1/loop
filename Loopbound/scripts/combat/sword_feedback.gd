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

	# 直剑：极细锐利高频拉丝
	straight_sword_mat = VFX.create_slash_ribbon_material({
		"weapon_style": &"straight_sword",
		"streak_density": 13.0,
		"streak_stretch": 1.65,
		"flow_speed": 3.4,
		"tail_fray": 1.18,
		"razor_position": 0.89,
		"razor_width": 0.044,
		"core_hdr": 3.1,
		"edge_hdr": 1.32,
		"ink_edge_strength": 0.60,
		"opacity_scale": 0.94,
		"render_priority": 2,
	})

	# 长刀：宽幅水墨气浪 + 银白清辉 + 加重青墨暗边
	long_blade_mat = VFX.create_slash_ribbon_material({
		"weapon_style": &"long_blade",
		"streak_density": 11.0,
		"streak_stretch": 1.35,
		"flow_speed": 2.9,
		"tail_fray": 1.52,
		"razor_position": 0.87,
		"razor_width": 0.064,
		"core_hdr": 3.25,
		"edge_hdr": 1.38,
		"ink_edge_strength": 0.76,
		"opacity_scale": 0.95,
		"render_priority": 2,
	})

	# 斩马刀：厚重高宽度暖白金 + 深冷钢灰外层 + 玄铁重墨暗边
	zanbato_mat = VFX.create_slash_ribbon_material({
		"weapon_style": &"zanbato",
		"streak_density": 8.5,
		"streak_stretch": 1.18,
		"flow_speed": 2.2,
		"tail_fray": 1.36,
		"razor_position": 0.85,
		"razor_width": 0.092,
		"core_hdr": 3.65,
		"edge_hdr": 1.48,
		"ink_edge_strength": 0.80,
		"opacity_scale": 0.96,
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
		VFX.spawn_hit_spark_burst(parent, hit_position, Vector3.FORWARD, swing_axis, zb_scale, {
			"weapon_style": &"zanbato",
			"edge_color": zb_edge_col,
			"slash_count": 3,
			"duration": zb_dur,
			"spark_amount": zb_sparks,
			"core_hdr": [5.2, 5.8, 6.8][zb_stage],
			"ink_edge_strength": 0.68,
			"light_energy": [2.2, 2.8, 3.8][zb_stage],
		})
		VFX.spawn_rock_debris(parent, hit_position, swing_axis, [10, 14, 24][zb_stage], [0.78, 0.95, 1.30][zb_stage])
		VFX.spawn_element_accent_particles(parent, hit_position, swing_axis, &"none", zb_scale)
		if zb_stage == 2:
			var ground_pt := Vector3(hit_position.x, maxf(0.08, hit_position.y - 0.85), hit_position.z)
			VFX.spawn_shockwave_ring(parent, ground_pt, Vector3.UP, 4.4, 0.34, {
				"weapon_style": &"zanbato",
				"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR,
				"ring_thickness": 0.115,
				"radial_streaks": 16.0,
				"core_hdr": 4.8,
				"ink_edge_strength": 0.68,
			})
			VFX.spawn_ground_dust_burst(parent, ground_pt + Vector3.UP * 0.08, swing_axis, 16, 0.95, 3.8, 1.35, true)
		return
	if is_long_blade:
		# 长刀 4 段普攻命中：宽幅银白水墨星芒爆点；第 4 段纳刀弧月斩附加横向气浪冲击环
		var lb_stage := clampi(stage, 0, 3)
		var lb_scale: float = [0.88, 0.98, 1.18, 1.46][lb_stage]
		var lb_dur: float = [0.16, 0.18, 0.21, 0.26][lb_stage]
		var lb_sparks: int = [12, 16, 22, 30][lb_stage]
		VFX.spawn_hit_spark_burst(parent, hit_position, Vector3.FORWARD, swing_axis, lb_scale, {
			"weapon_style": &"long_blade",
			"slash_count": 2 if lb_stage == 0 else 3,
			"duration": lb_dur,
			"spark_amount": lb_sparks,
			"core_hdr": [4.6, 5.0, 5.5, 6.2][lb_stage],
			"ink_edge_strength": 0.68,
			"light_energy": [1.5, 1.8, 2.3, 3.1][lb_stage],
		})
		VFX.spawn_element_accent_particles(parent, hit_position, swing_axis, &"none", lb_scale)
		if lb_stage == 3:
			VFX.spawn_shockwave_ring(parent, hit_position, Vector3.UP, 3.4, 0.28, {
				"weapon_style": &"long_blade",
				"ring_thickness": 0.075,
				"radial_streaks": 16.0,
				"core_hdr": 4.2,
				"ink_edge_strength": 0.64,
			})
		return
	# 直剑 5 段普攻：统一使用无属性冷钢定向命中星芒爆点（hit_spark_burst），第 5 段终结斩附加小型水平空气冲击波环
	var burst_scale: float = [0.72, 0.80, 0.92, 1.12, 1.38][stage]
	var burst_dur: float = [0.14, 0.15, 0.16, 0.19, 0.23][stage]
	var burst_sparks: int = [10, 12, 16, 22, 32][stage]
	var burst_hdr: float = [4.4, 4.7, 5.1, 5.6, 6.4][stage]
	VFX.spawn_hit_spark_burst(parent, hit_position, Vector3.FORWARD, swing_axis, burst_scale, {
		"slash_count": 2 if stage < 2 else 3,
		"duration": burst_dur,
		"spark_amount": burst_sparks,
		"core_hdr": burst_hdr,
		"light_energy": [1.1, 1.35, 1.7, 2.2, 3.0][stage],
	})
	if stage == 4:
		VFX.spawn_shockwave_ring(parent, hit_position, Vector3.UP, 2.55, 0.26, {
			"ring_thickness": 0.085,
			"radial_streaks": 16.0,
			"core_hdr": 4.2,
			"ink_edge_strength": 0.56,
		})

func spawn_zanbato_finisher_sparks(parent: Node, at: Vector3, swing_dir: Vector3) -> void:
	var particles := GPUParticles3D.new()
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
	parent.add_child(particles)
	particles.global_position = at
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
	parent.add_child(particles)
	particles.global_position = at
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
	var max_life: float = [0.115, 0.130, 0.155, 0.185, 0.235][stage]
	var boost: float = [0.0, 0.18, 0.48, 0.85, 1.30][stage]
	if is_zanbato:
		# 斩马刀 3 段重斩：厚重高宽度冷钢暗金光带，溶解速度偏慢（0.62x）体现千钧重量感
		var zb_stage := clampi(stage, 0, 2)
		max_life = [0.22, 0.26, 0.34][zb_stage]
		boost = [0.42, 0.82, 1.35][zb_stage]
		ribbon_last_life = max_life
		ribbon_dissolve_rate = 0.62
		zanbato_mat.set_shader_parameter("stage_boost", boost)
		zanbato_mat.set_shader_parameter("core_color", VFX.ZANBATO_CORE_COLOR)
		zanbato_mat.set_shader_parameter("edge_color", [
			Color(0.54, 0.59, 0.68),
			Color(0.60, 0.64, 0.72),
			VFX.ZANBATO_GOLD_EDGE_COLOR,
		][zb_stage])
		zanbato_mat.set_shader_parameter("ink_edge_color", VFX.ZANBATO_INK_EDGE_COLOR)
		zanbato_mat.set_shader_parameter("streak_density", [7.5, 9.0, 10.5][zb_stage])
		zanbato_mat.set_shader_parameter("streak_stretch", [1.10, 1.18, 1.28][zb_stage])
		zanbato_mat.set_shader_parameter("tail_fray", [1.25, 1.38, 1.52][zb_stage])
		zanbato_mat.set_shader_parameter("razor_position", 0.85)
		zanbato_mat.set_shader_parameter("razor_width", [0.086, 0.095, 0.108][zb_stage])
		zanbato_mat.set_shader_parameter("core_hdr", [3.35, 3.85, 4.85][zb_stage])
		zanbato_mat.set_shader_parameter("edge_hdr", [1.38, 1.52, 1.78][zb_stage])
		zanbato_mat.set_shader_parameter("ink_edge_strength", [0.76, 0.80, 0.86][zb_stage])
		zanbato_mat.set_shader_parameter("opacity_scale", [0.94, 0.96, 0.98][zb_stage])
	elif is_long_blade:
		# 长刀 4 段普攻：宽幅水墨气浪（约为直剑 1.6~1.8 倍弧宽），核心银白带偏浓青灰水墨暗边
		var lb_stage := clampi(stage, 0, 3)
		max_life = [0.185, 0.215, 0.265, 0.255][lb_stage]
		boost = [0.45, 0.72, 1.05, 1.28][lb_stage]
		ribbon_last_life = max_life
		ribbon_dissolve_rate = 0.85
		long_blade_mat.set_shader_parameter("stage_boost", boost)
		long_blade_mat.set_shader_parameter("core_color", VFX.LONG_BLADE_CORE_COLOR)
		long_blade_mat.set_shader_parameter("edge_color", [
			Color(0.50, 0.64, 0.78),
			Color(0.48, 0.63, 0.78),
			Color(0.46, 0.62, 0.80),
			Color(0.56, 0.70, 0.86),
		][lb_stage])
		long_blade_mat.set_shader_parameter("ink_edge_color", VFX.LONG_BLADE_INK_EDGE_COLOR)
		long_blade_mat.set_shader_parameter("streak_density", [9.5, 11.0, 12.8, 14.5][lb_stage])
		long_blade_mat.set_shader_parameter("streak_stretch", [1.28, 1.36, 1.46, 1.58][lb_stage])
		long_blade_mat.set_shader_parameter("tail_fray", [1.45, 1.54, 1.64, 1.72][lb_stage])
		long_blade_mat.set_shader_parameter("razor_position", 0.87)
		long_blade_mat.set_shader_parameter("razor_width", [0.060, 0.064, 0.068, 0.072][lb_stage])
		long_blade_mat.set_shader_parameter("core_hdr", [3.05, 3.35, 3.80, 4.45][lb_stage])
		long_blade_mat.set_shader_parameter("edge_hdr", [1.32, 1.40, 1.52, 1.68][lb_stage])
		long_blade_mat.set_shader_parameter("ink_edge_strength", [0.72, 0.75, 0.78, 0.82][lb_stage])
		long_blade_mat.set_shader_parameter("opacity_scale", [0.92, 0.94, 0.96, 0.97][lb_stage])
	else:
		# 直剑 5 段普攻：极细、锐利、高频拉丝（随连段递增弧度留存、拉丝密度与白金锋刃 HDR）
		ribbon_last_life = max_life
		ribbon_dissolve_rate = 1.0
		straight_sword_mat.set_shader_parameter("stage_boost", boost)
		straight_sword_mat.set_shader_parameter("core_color", VFX.DEFAULT_CORE_COLOR)
		straight_sword_mat.set_shader_parameter("edge_color", [
			Color(0.56, 0.70, 0.82),
			Color(0.58, 0.72, 0.85),
			Color(0.60, 0.74, 0.88),
			Color(0.64, 0.78, 0.92),
			Color(0.72, 0.84, 0.96),
		][stage])
		straight_sword_mat.set_shader_parameter("ink_edge_color", VFX.DEFAULT_INK_EDGE_COLOR)
		straight_sword_mat.set_shader_parameter("streak_density", [11.0, 13.0, 15.5, 18.0, 21.0][stage])
		straight_sword_mat.set_shader_parameter("streak_stretch", [1.45, 1.55, 1.68, 1.82, 2.0][stage])
		straight_sword_mat.set_shader_parameter("tail_fray", [1.05, 1.16, 1.28, 1.40, 1.54][stage])
		straight_sword_mat.set_shader_parameter("razor_width", [0.048, 0.045, 0.042, 0.039, 0.036][stage])
		straight_sword_mat.set_shader_parameter("core_hdr", [2.75, 3.05, 3.45, 3.95, 4.75][stage])
		straight_sword_mat.set_shader_parameter("edge_hdr", [1.22, 1.30, 1.40, 1.52, 1.72][stage])
		straight_sword_mat.set_shader_parameter("ink_edge_strength", [0.55, 0.58, 0.62, 0.66, 0.72][stage])
		straight_sword_mat.set_shader_parameter("opacity_scale", [0.88, 0.91, 0.94, 0.96, 0.98][stage])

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
		var inner_y: float = [0.40, 0.37, 0.33, 0.28, 0.24][stage]
		var outer_ext: float = [0.02, 0.06, 0.12, 0.18, 0.26][stage]
		if is_zanbato:
			var zb_s := clampi(stage, 0, 2)
			# 斩马刀厚重高宽度刀带
			inner_y = [-0.02, -0.05, -0.08][zb_s]
			outer_ext = [0.34, 0.44, 0.58][zb_s]
		elif is_long_blade:
			var lb_s := clampi(stage, 0, 3)
			# 长刀宽幅刀弧（约直剑的 1.6~1.8 倍弧宽）
			inner_y = [0.05, 0.04, 0.02, 0.00][lb_s]
			outer_ext = [0.28, 0.34, 0.40, 0.46][lb_s]
		var tip_y: float = maxf(1.04, float(weapon.blade_length) + 0.18) + outer_ext
		var inner := blade * Vector3(0.0, inner_y, 0.0)
		var outer := blade * Vector3(0.0, tip_y, 0.0)

		# 触发各武器标志性段位气浪特效（每段仅触发一次）
		if weapon.active and stage_fx_attack_id != weapon.attack_id and DisplayServer.get_name() != "headless":
			var host := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
			if host != null:
				if is_straight_sword and stage == 4:
					stage_fx_attack_id = weapon.attack_id
					var ring_center := blade * Vector3(0.0, 0.55, 0.0)
					VFX.spawn_shockwave_ring(host, ring_center, Vector3.UP, 2.35, 0.26, {
						"weapon_style": &"straight_sword",
						"ring_thickness": 0.08,
						"radial_streaks": 16.0,
						"core_hdr": 4.0,
						"ink_edge_strength": 0.54,
					})
				elif is_long_blade and stage == 2:
					# 长刀第 3 段旋身回环斩：以角色中心附加横向扩散的细薄破风气环
					stage_fx_attack_id = weapon.attack_id
					var actor_pose_3 := _get_actor_origin_and_forward(blade)
					var ring_pt: Vector3 = (actor_pose_3["origin"] as Vector3) + Vector3.UP * 0.98
					VFX.spawn_shockwave_ring(host, ring_pt, Vector3.UP, 3.8, 0.28, {
						"weapon_style": &"long_blade",
						"ring_thickness": 0.052,
						"radial_streaks": 18.0,
						"core_hdr": 3.6,
						"ink_edge_strength": 0.68,
					})
				elif is_long_blade and stage == 3:
					# 长刀第 4 段纳刀弧月斩：沿角色真实面朝正前方打出加宽半月刀罡与地面风压尘屑
					stage_fx_attack_id = weapon.attack_id
					var actor_pose := _get_actor_origin_and_forward(blade)
					var base_pt: Vector3 = actor_pose["origin"]
					var fwd_lb: Vector3 = actor_pose["forward"]
					var yaw_lb := atan2(-fwd_lb.x, -fwd_lb.z)
					VFX.spawn_arc_slash(host, base_pt + Vector3.UP * 1.04 + fwd_lb * 0.40,
						Basis(Vector3.UP, yaw_lb) * Basis(Vector3.FORWARD, deg_to_rad(-8.0)), {
						"weapon_style": &"long_blade",
						"arc_deg": 176.0,
						"inner_radius": 0.85,
						"outer_radius": 2.35,
						"start_scale": Vector3(0.84, 1.0, 0.84),
						"end_scale": Vector3(1.34, 1.0, 1.28),
						"travel_dist": 2.2,
						"travel_dir": fwd_lb,
						"spin_deg": 24.0,
						"duration": 0.34,
						"streak_density": 14.0,
						"tail_fray": 1.65,
						"razor_width": 0.068,
						"core_hdr": 4.4,
						"ink_edge_strength": 0.78,
						"dual_layer": true,
					})
					VFX.spawn_ground_dust_burst(host, base_pt + Vector3.UP * 0.12 + fwd_lb * 0.90, fwd_lb, 16, 0.90, 3.4, 1.25, false)
				elif is_zanbato and stage == 2:
					# 斩马刀第 3 段重劈：附加地面震裂冲击波环与扬尘碎石
					stage_fx_attack_id = weapon.attack_id
					var slam_pt := Vector3(outer.x, maxf(0.08, blade.origin.y - 0.90), outer.z)
					VFX.spawn_shockwave_ring(host, slam_pt, Vector3.UP, 4.6, 0.36, {
						"weapon_style": &"zanbato",
						"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR,
						"ring_thickness": 0.115,
						"radial_streaks": 16.0,
						"core_hdr": 4.6,
						"ink_edge_strength": 0.70,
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
