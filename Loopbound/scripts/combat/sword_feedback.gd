extends Node3D

const LIGHT_SLASH_SHADER := preload("res://assets/vfx/common/light_slash.gdshader")
const BASE_TRAIL_LIFE := 0.125
const FINISHER_TRAIL_LIFE := 0.155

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
	add_child(sound)
	sound.stream = load("res://assets/animations/sword_hit.wav")
	sound.volume_db = -12
	weapon.hit_confirmed.connect(on_hit)

func _exit_tree() -> void:
	sound.stop()
	sound.stream = null

func on_hit(hit_position: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var is_skill := weapon.attack_owner != null
	sound.pitch_scale = 0.78 if is_skill else 0.96 + weapon.combo_index * 0.08
	sound.volume_db = -5.0 if is_skill else -10.5 + weapon.combo_index * 1.0
	sound.play()
	if is_skill:
		return
	var stage := clampi(weapon.combo_index, 0, 2)
	var parent := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	if parent == null:
		return
	# Subtle crisp sword-glint mark + fine steel sparks + brief micro light flash.
	var swing_axis := last_swing_dir.normalized() if last_swing_dir.length_squared() > 0.001 else Vector3.RIGHT
	var core_col := Color(0.95, 0.98, 1.0)
	var edge_col := Color(0.58, 0.85, 1.0) if stage < 2 else Color(0.45, 0.86, 1.0)
	CombatVFX.spawn_slash_mark(parent, hit_position, Vector3.FORWARD, swing_axis,
		core_col, edge_col, 0.28 + stage * 0.08, 0.14 + stage * 0.02)
	spawn_light_sparks(parent, hit_position, swing_axis, stage)
	spawn_hit_flash(parent, hit_position, edge_col, stage)

func spawn_light_sparks(parent: Node, at: Vector3, swing_dir: Vector3, stage: int) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = 10 + stage * 4
	particles.lifetime = 0.19 + stage * 0.03
	particles.one_shot = true
	particles.explosiveness = 0.94
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.direction = (swing_dir * 0.65 + Vector3.UP * 0.35).normalized()
	proc.spread = 58.0
	proc.initial_velocity_min = 3.2 + stage * 0.6
	proc.initial_velocity_max = 6.8 + stage * 1.4
	proc.gravity = Vector3(0.0, -9.8, 0.0)
	proc.damping_min = 4.0
	proc.damping_max = 8.0
	proc.scale_min = 0.65
	proc.scale_max = 1.2 + stage * 0.2
	proc.color = Color(1.0, 0.96, 0.86, 1.0)
	particles.process_material = proc

	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.014, 0.014, 0.11 + stage * 0.03)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.95, 0.82, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.92, 0.72) if stage < 2 else Color(0.75, 0.94, 1.0)
	mat.emission_energy_multiplier = 2.6 + stage * 0.6
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	spark_mesh.material = mat
	particles.draw_pass_1 = spark_mesh
	particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	particles.global_position = at
	parent.add_child(particles)
	particles.emitting = true
	var timer := parent.get_tree().create_timer(particles.lifetime + 0.12)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free())

func spawn_hit_flash(parent: Node, at: Vector3, tint: Color, stage: int) -> void:
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 1.15 + stage * 0.42
	light.omni_range = 2.2 + stage * 0.5
	light.global_position = at
	parent.add_child(light)
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.075 + stage * 0.015).set_ease(Tween.EASE_OUT)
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

	var stage := clampi(weapon.combo_index, 0, 2)
	var max_life := FINISHER_TRAIL_LIFE if stage == 2 else BASE_TRAIL_LIFE
	ribbon_mat.set_shader_parameter("stage_boost", 1.0 if stage == 2 else 0.0)

	for sample in samples:
		sample[2] -= delta
	while not samples.is_empty() and samples[0][2] <= 0.0:
		samples.pop_front()

	if weapon.active:
		var blade := weapon.get_global_transform_interpolated()
		var inner := blade * Vector3(0.0, 0.20, 0.0)
		var outer := blade * Vector3(0.0, 1.04 + stage * 0.03, 0.0)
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
