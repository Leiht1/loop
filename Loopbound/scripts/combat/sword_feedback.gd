extends Node3D

const LIGHT_SLASH_SHADER := preload("res://assets/vfx/common/light_slash.gdshader")
const BASE_TRAIL_LIFE := 0.12
const HEAVY_TRAIL_LIFE := 0.165
const FINISHER_TRAIL_LIFE := 0.215

var weapon: Node3D
var ribbon := ImmediateMesh.new()
var ribbon_mat: ShaderMaterial
var samples: Array = []
var sound := AudioStreamPlayer.new()
var prev_tip := Vector3.ZERO
var prev_base := Vector3.ZERO
var has_prev_sample := false
var last_swing_dir := Vector3.RIGHT

func _ready() -> void:
	weapon = get_parent()
	var visual := MeshInstance3D.new()
	visual.mesh = ribbon
	ribbon_mat = ShaderMaterial.new()
	ribbon_mat.shader = LIGHT_SLASH_SHADER
	ribbon_mat.set_shader_parameter("core_color", Color(0.95, 0.98, 1.0))
	ribbon_mat.set_shader_parameter("edge_color", Color(0.56, 0.84, 0.98))
	ribbon_mat.set_shader_parameter("emission_strength", 1.85)
	ribbon_mat.set_shader_parameter("opacity_scale", 0.72)
	visual.material_override = ribbon_mat
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	visual.top_level = true
	visual.global_transform = Transform3D.IDENTITY
	weapon.hit_confirmed.connect(on_hit)

func _exit_tree() -> void:
	pass

func on_hit(hit_position: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var is_skill := weapon.attack_owner != null
	var is_zanbato: bool = weapon.weapon_data != null and weapon.weapon_data.weapon_id == &"zanbato"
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
		var zb_stage := clampi(stage, 0, 2)
		var zb_core := Color(0.96, 0.98, 1.0) if zb_stage < 2 else Color(1.0, 0.97, 0.88)
		var zb_edge: Color = [
			Color(0.76, 0.84, 0.94),
			Color(0.84, 0.90, 0.98),
			Color(0.96, 0.84, 0.54),
		][zb_stage]
		var zb_mark_size: float = [0.42, 0.58, 1.05][zb_stage]
		var zb_mark_dur: float = [0.15, 0.19, 0.26][zb_stage]
		CombatVFX.spawn_slash_mark(parent, hit_position, Vector3.FORWARD, swing_axis,
			zb_core, zb_edge, zb_mark_size, zb_mark_dur)
		if zb_stage == 2:
			var cross_ax_zb := swing_axis.cross(Vector3.FORWARD)
			if cross_ax_zb.length_squared() < 0.01:
				cross_ax_zb = Vector3.RIGHT
			CombatVFX.spawn_slash_mark(parent, hit_position, Vector3.FORWARD, cross_ax_zb.normalized(),
				Color(0.96, 0.98, 1.0), Color(0.82, 0.88, 0.96), 0.72, 0.22)
			CombatVFX.spawn_shock_ring(parent, hit_position, Vector3.FORWARD,
				Color(0.96, 0.84, 0.54), Color(1.0, 0.97, 0.90), 2.8, 0.26)
			spawn_zanbato_finisher_sparks(parent, hit_position, swing_axis)
			spawn_zanbato_finisher_flash(parent, hit_position, zb_edge)
		else:
			spawn_light_sparks(parent, hit_position, swing_axis, zb_stage + 2)
			spawn_hit_flash(parent, hit_position, zb_edge, zb_stage + 2)
		return
	# Escalating hit VFX: crisp glints on 1-3 -> heavy cyan cleave on 4 -> blazing gold-azure finisher on 5!
	var core_col := Color(0.95, 0.98, 1.0) if stage < 4 else Color(1.0, 0.96, 0.82)
	var edge_col: Color = [
		Color(0.62, 0.86, 1.0),
		Color(0.58, 0.86, 1.0),
		Color(0.50, 0.86, 1.0),
		Color(0.32, 0.84, 1.0),
		Color(1.0, 0.76, 0.28),
	][stage]
	var mark_size: float = [0.26, 0.30, 0.36, 0.60, 0.90][stage]
	var mark_dur: float = [0.13, 0.14, 0.16, 0.22, 0.28][stage]
	CombatVFX.spawn_slash_mark(parent, hit_position, Vector3.FORWARD, swing_axis,
		core_col, edge_col, mark_size, mark_dur)
	if stage == 4:
		var cross_ax := swing_axis.cross(Vector3.FORWARD)
		if cross_ax.length_squared() < 0.01:
			cross_ax = Vector3.UP
		CombatVFX.spawn_slash_mark(parent, hit_position, Vector3.FORWARD, cross_ax.normalized(),
			Color(0.92, 0.97, 1.0), Color(0.45, 0.86, 1.0), 0.68, 0.24)
		CombatVFX.spawn_shock_ring(parent, hit_position, Vector3.FORWARD,
			Color(0.48, 0.86, 1.0), Color(1.0, 0.84, 0.42), 2.4, 0.28)
	spawn_light_sparks(parent, hit_position, swing_axis, stage)
	spawn_hit_flash(parent, hit_position, edge_col, stage)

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
	if not weapon.attacking or weapon.attack_owner != null:
		has_prev_sample = false
		if not samples.is_empty():
			for sample in samples:
				sample[2] -= delta
			while not samples.is_empty() and samples[0][2] <= 0.0:
				samples.pop_front()
			rebuild_ribbon()
		elif ribbon.get_surface_count() > 0:
			ribbon.clear_surfaces()
		return

	var is_zanbato: bool = weapon.weapon_data != null and weapon.weapon_data.weapon_id == &"zanbato"
	var is_long_blade: bool = weapon.weapon_data != null and weapon.weapon_data.weapon_id == &"long_blade"
	var stage := clampi(weapon.combo_index, 0, 4)
	var max_life: float = [0.115, 0.125, 0.155, 0.185, 0.235][stage]
	var boost: float = [0.0, 0.05, 0.45, 0.95, 1.45][stage]
	if is_zanbato:
		var zb_stage := clampi(stage, 0, 2)
		if zb_stage == 2:
			max_life = 0.27
			boost = 1.35
			ribbon_mat.set_shader_parameter("stage_boost", boost)
			ribbon_mat.set_shader_parameter("core_color", Color(0.98, 0.98, 1.0))
			ribbon_mat.set_shader_parameter("edge_color", Color(0.92, 0.86, 0.72))
			ribbon_mat.set_shader_parameter("emission_strength", 2.85)
			ribbon_mat.set_shader_parameter("opacity_scale", 0.94)
		else:
			max_life = [0.16, 0.20][zb_stage]
			boost = [0.40, 0.80][zb_stage]
			ribbon_mat.set_shader_parameter("stage_boost", boost)
			ribbon_mat.set_shader_parameter("core_color", Color(0.96, 0.98, 1.0))
			ribbon_mat.set_shader_parameter("edge_color", Color(0.76, 0.82, 0.90))
			ribbon_mat.set_shader_parameter("emission_strength", 2.15 + zb_stage * 0.35)
			ribbon_mat.set_shader_parameter("opacity_scale", 0.86)
	elif is_long_blade:
		max_life = [0.16, 0.19, 0.24][clampi(stage, 0, 2)]
		boost = [0.35, 0.75, 1.25][clampi(stage, 0, 2)]
		ribbon_mat.set_shader_parameter("stage_boost", boost)
		ribbon_mat.set_shader_parameter("core_color", Color(0.96, 0.98, 1.0))
		ribbon_mat.set_shader_parameter("edge_color", Color(0.76, 0.82, 0.90))
		ribbon_mat.set_shader_parameter("emission_strength", 2.15 + clampi(stage, 0, 2) * 0.35)
		ribbon_mat.set_shader_parameter("opacity_scale", 0.86)
	else:
		ribbon_mat.set_shader_parameter("stage_boost", boost)
		if stage == 4:
			ribbon_mat.set_shader_parameter("core_color", Color(1.0, 0.96, 0.80))
			ribbon_mat.set_shader_parameter("edge_color", Color(1.0, 0.72, 0.22))
			ribbon_mat.set_shader_parameter("emission_strength", 2.85)
			ribbon_mat.set_shader_parameter("opacity_scale", 0.94)
		elif stage == 3:
			ribbon_mat.set_shader_parameter("core_color", Color(0.92, 0.98, 1.0))
			ribbon_mat.set_shader_parameter("edge_color", Color(0.28, 0.82, 1.0))
			ribbon_mat.set_shader_parameter("emission_strength", 2.45)
			ribbon_mat.set_shader_parameter("opacity_scale", 0.88)
		elif stage == 2:
			ribbon_mat.set_shader_parameter("core_color", Color(0.94, 0.98, 1.0))
			ribbon_mat.set_shader_parameter("edge_color", Color(0.42, 0.84, 1.0))
			ribbon_mat.set_shader_parameter("emission_strength", 2.15)
			ribbon_mat.set_shader_parameter("opacity_scale", 0.82)
		else:
			ribbon_mat.set_shader_parameter("core_color", Color(0.95, 0.98, 1.0))
			ribbon_mat.set_shader_parameter("edge_color", Color(0.58, 0.85, 0.98))
			ribbon_mat.set_shader_parameter("emission_strength", 1.80)
			ribbon_mat.set_shader_parameter("opacity_scale", 0.70)

	for sample in samples:
		sample[2] -= delta
	while not samples.is_empty() and samples[0][2] <= 0.0:
		samples.pop_front()

	# Also paint the fiery spinning blade trail during Hit 5's double 360-degree spin,
	# and capture Zanbato's full overhead heavy downswing arc on stage 2!
	var draw_trail: bool = (
		weapon.active
		or (not is_long_blade and not is_zanbato and stage == 4 and float(weapon.elapsed) >= 1.92 and float(weapon.elapsed) <= 2.88)
		or (is_zanbato and stage == 2 and float(weapon.elapsed) >= 1.84 and float(weapon.elapsed) <= 2.34)
	)
	if draw_trail:
		var blade := weapon.get_global_transform_interpolated()
		var inner_y: float = 0.14 if (is_zanbato and stage == 2) else 0.20
		var inner := blade * Vector3(0.0, inner_y, 0.0)
		var outer_ext: float = [0.0, 0.02, 0.11, 0.20, 0.30][stage]
		if is_zanbato:
			outer_ext = [0.06, 0.14, 0.34][clampi(stage, 0, 2)]
		var tip_y: float = maxf(1.04, float(weapon.blade_length) + 0.18) + outer_ext
		var outer := blade * Vector3(0.0, tip_y, 0.0)
		if has_prev_sample:
			var tip_delta := outer - prev_tip
			if tip_delta.length_squared() > 0.0001:
				last_swing_dir = tip_delta.normalized()
			# Sub-sample once between frames so fast slashes form a silky curved arc.
			var mid_in := prev_base.lerp(inner, 0.5)
			var mid_out := prev_tip.lerp(outer, 0.5)
			var mid_dir := (mid_out - mid_in)
			if mid_dir.length_squared() > 0.001:
				mid_out = mid_in + mid_dir.normalized() * inner.distance_to(outer)
			samples.append([mid_in, mid_out, max_life - delta * 0.5, max_life])
		samples.append([inner, outer, max_life, max_life])
		prev_base = inner
		prev_tip = outer
		has_prev_sample = true
	else:
		has_prev_sample = false

	rebuild_ribbon()

func rebuild_ribbon() -> void:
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
