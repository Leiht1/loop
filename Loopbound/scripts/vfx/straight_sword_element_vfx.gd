extends RefCounted

## 青冥直剑槽位 2/3/4（燕返·回风 / 骤雨剑舞 / 万剑归宗·穿云式）专用火/雷差异化特效组装器。
## 100% 复用工程已有挥砍/穿刺母版 Shader 与黑底灰度贴图（彻底不调用任何重武器砸地火壁/裂地/天降落雷组件）：
## - 挥砍母版：vfx_fire_slash_wave.gdshader / vfx_lightning_slash_wave.gdshader
## - 穿刺母版：vfx_sword_pierce_fire.gdshader / vfx_sword_pierce_lightning.gdshader
## 所有新建特效容器统一放宽自动销毁计时至 1.92s，防未播完被硬截断。

const VFX := preload("res://scripts/vfx/vfx_factory.gd")

const SHADER_FIRE_SLASH := preload("res://assets/shaders/vfx_fire_slash_wave.gdshader")
const SHADER_LIGHTNING_SLASH := preload("res://assets/shaders/vfx_lightning_slash_wave.gdshader")
const SHADER_PIERCE_FIRE := preload("res://assets/shaders/vfx_sword_pierce_fire.gdshader")
const SHADER_PIERCE_LIGHTNING := preload("res://assets/shaders/vfx_sword_pierce_lightning.gdshader")

const CONTAINER_SAFE_LIFE := 1.92

static var _cached_bridge_mesh: ArrayMesh
static var _cached_burst_cross_mesh: ArrayMesh
static var _cached_ember_quad: QuadMesh
static var _cached_smoke_quad: QuadMesh
static var _cached_weld_quad: QuadMesh
static var _cached_x_blade_mesh: ArrayMesh

static var _fire_ember_mat: ShaderMaterial
static var _fire_smoke_mat: ShaderMaterial
static var _lightning_weld_mat: ShaderMaterial

static func _ensure_shared_resources() -> void:
	VFX.ensure_vfx_resources_cached()
	if _fire_ember_mat == null:
		_fire_ember_mat = ShaderMaterial.new()
		_fire_ember_mat.shader = SHADER_FIRE_SLASH
		_fire_ember_mat.set_shader_parameter("shader_role", 2)
		_fire_ember_mat.set_shader_parameter("blackbody_lut", VFX.get_fire_slash_blackbody_lut())
		_fire_ember_mat.set_shader_parameter("core_hdr", 1.88)
		_fire_ember_mat.render_priority = 4
	if _fire_smoke_mat == null:
		_fire_smoke_mat = ShaderMaterial.new()
		_fire_smoke_mat.shader = SHADER_FIRE_SLASH
		_fire_smoke_mat.set_shader_parameter("shader_role", 1)
		_fire_smoke_mat.set_shader_parameter("smoke_tex", VFX.get_fire_slash_smoke_texture())
		_fire_smoke_mat.set_shader_parameter("smoke_dark_color", Color(0.08, 0.065, 0.06))
		_fire_smoke_mat.set_shader_parameter("smoke_warm_color", Color(0.24, 0.11, 0.055))
		_fire_smoke_mat.set_shader_parameter("smoke_opacity", 0.30)
		_fire_smoke_mat.set_shader_parameter("depth_softness", 0.32)
		_fire_smoke_mat.render_priority = 1
	if _lightning_weld_mat == null:
		_lightning_weld_mat = ShaderMaterial.new()
		_lightning_weld_mat.shader = SHADER_LIGHTNING_SLASH
		_lightning_weld_mat.set_shader_parameter("shader_role", 2)
		_lightning_weld_mat.set_shader_parameter("lightning_lut", VFX.get_lightning_slash_lut())
		_lightning_weld_mat.set_shader_parameter("core_hdr", 1.76)
		_lightning_weld_mat.render_priority = 4
	if _cached_ember_quad == null:
		_cached_ember_quad = QuadMesh.new()
		_cached_ember_quad.size = Vector2(0.042, 0.28)
		_cached_ember_quad.material = _fire_ember_mat
	if _cached_smoke_quad == null:
		_cached_smoke_quad = QuadMesh.new()
		_cached_smoke_quad.size = Vector2(0.84, 0.84)
		_cached_smoke_quad.material = _fire_smoke_mat
	if _cached_weld_quad == null:
		_cached_weld_quad = QuadMesh.new()
		_cached_weld_quad.size = Vector2(0.028, 0.32)
		_cached_weld_quad.material = _lightning_weld_mat

static func _attach_global(parent: Node, node: Node3D, xform: Transform3D) -> void:
	if parent is Node3D:
		node.transform = (parent as Node3D).global_transform.affine_inverse() * xform
	else:
		node.transform = xform
	parent.add_child(node)
	node.global_transform = xform
	node.reset_physics_interpolation()

static func _schedule_free(parent: Node, node: Node, delay_s: float) -> void:
	if not is_instance_valid(parent) or not is_instance_valid(node):
		return
	var st := parent.get_tree()
	if st == null:
		return
	var safe_delay := maxf(delay_s, 1.85)
	st.create_timer(safe_delay).timeout.connect(func() -> void:
		if is_instance_valid(node):
			node.queue_free())

static func _eval_lightning_strobe(u: float) -> float:
	var p1 := exp(-pow((u - 0.08) / 0.07, 2.0)) * 1.42
	var p2 := exp(-pow((u - 0.34) / 0.08, 2.0)) * 1.18
	var p3 := exp(-pow((u - 0.66) / 0.09, 2.0)) * 0.92
	return clampf(0.18 + p1 + p2 + p3, 0.12, 1.48)

static func _get_bridge_ribbon_mesh() -> ArrayMesh:
	if _cached_bridge_mesh != null:
		return _cached_bridge_mesh
	# 沿 -Z 延展 0..1 的双正交折线电弧带（UV.x 沿长 0..1，UV.y 横向 0..1）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 20
	for plane_i in range(2):
		var phase_col := Color(float(plane_i) * 0.43, float(plane_i), 0.0, 1.0)
		for i in range(SEGS):
			var u0 := float(i) / float(SEGS)
			var u1 := float(i + 1) / float(SEGS)
			var z0 := -u0
			var z1 := -u1
			var zig0 := sin(u0 * PI) * (0.045 * sin(u0 * 19.0) + 0.025 * cos(u0 * 31.0))
			var zig1 := sin(u1 * PI) * (0.045 * sin(u1 * 19.0) + 0.025 * cos(u1 * 31.0))
			var half_w := 0.5
			var off_a := Vector3(half_w, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, half_w, 0.0)
			var c0 := Vector3(zig0, zig0 * 0.6, z0)
			var c1 := Vector3(zig1, zig1 * 0.6, z1)
			st.set_color(phase_col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(c0 - off_a)
			st.set_color(phase_col); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(c0 + off_a)
			st.set_color(phase_col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(c1 + off_a)
			st.set_color(phase_col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(c0 - off_a)
			st.set_color(phase_col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(c1 + off_a)
			st.set_color(phase_col); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(c1 - off_a)
	_cached_bridge_mesh = st.commit()
	return _cached_bridge_mesh

static func _get_burst_cross_mesh() -> ArrayMesh:
	if _cached_burst_cross_mesh != null:
		return _cached_burst_cross_mesh
	# 定向爆发星芒 3D 十字载体（适配 vfx_sword_pierce_* shader_role = 1）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for plane_i in range(2):
		var col := Color(0.11 if plane_i == 0 else 0.53, 0.0, 0.0, 1.0)
		var off := Vector3(0.50, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.50, 0.0)
		var p_back_0 := Vector3(0.0, 0.0, 0.28) - off
		var p_back_1 := Vector3(0.0, 0.0, 0.28) + off
		var p_fwd_0 := Vector3(0.0, 0.0, -0.72) - off
		var p_fwd_1 := Vector3(0.0, 0.0, -0.72) + off
		st.set_color(col); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_back_0)
		st.set_color(col); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_back_1)
		st.set_color(col); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_fwd_1)
		st.set_color(col); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_back_0)
		st.set_color(col); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_fwd_1)
		st.set_color(col); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_fwd_0)
	st.generate_normals()
	_cached_burst_cross_mesh = st.commit()
	return _cached_burst_cross_mesh

static func _get_x_blade_mesh() -> ArrayMesh:
	if _cached_x_blade_mesh != null:
		return _cached_x_blade_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 20
	var half_len := 1.15
	var max_hw := 0.24
	for i in range(SEGS):
		var u0 := float(i) / float(SEGS)
		var u1 := float(i + 1) / float(SEGS)
		var x0 := lerpf(-half_len, half_len, u0)
		var x1 := lerpf(-half_len, half_len, u1)
		var env0 := pow(sin(u0 * PI), 0.58)
		var env1 := pow(sin(u1 * PI), 0.58)
		var arc0 := 0.08 * env0
		var arc1 := 0.08 * env1
		var w0 := max_hw * env0
		var w1 := max_hw * env1
		var c := Color(0.15, 0.0, 0.0, 1.0)
		st.set_color(c); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(Vector3(x0, arc0 + w0, 0.0))
		st.set_color(c); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(Vector3(x0, arc0 - w0, 0.0))
		st.set_color(c); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(Vector3(x1, arc1 - w1, 0.0))
		st.set_color(c); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(Vector3(x0, arc0 + w0, 0.0))
		st.set_color(c); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(Vector3(x1, arc1 - w1, 0.0))
		st.set_color(c); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(Vector3(x1, arc1 + w1, 0.0))
	_cached_x_blade_mesh = st.commit()
	return _cached_x_blade_mesh

# ==============================================================================
# 1. 火系位移余焰：纯粹的焦热火星 + 极轻暗炭烟雾拖痕（绝不铺裂地贴片/火壁圈）
# ==============================================================================
static func spawn_fire_ground_ember_trail(parent: Node, start_pos: Vector3, end_pos: Vector3,
		ground_y: float, ember_life := 1.25, _unused_cracks := false) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()

	var root := Node3D.new()
	root.name = "SwordFireEmberTrail"
	var mid := start_pos.lerp(end_pos, 0.5)
	mid.y = ground_y + 0.14
	var delta_xz := Vector3(end_pos.x - start_pos.x, 0.0, end_pos.z - start_pos.z)
	var span_len := maxf(delta_xz.length(), 1.1)
	var fwd := delta_xz.normalized() if delta_xz.length_squared() > 0.001 else Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), mid))

	var embers := GPUParticles3D.new()
	embers.emitting = false
	embers.local_coords = false
	embers.amount = clampi(int(round(span_len * 7.5)), 16, 36)
	embers.lifetime = clampf(ember_life, 1.05, 1.38)
	embers.one_shot = true
	embers.explosiveness = 0.84
	embers.randomness = 0.42
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ep := ParticleProcessMaterial.new()
	ep.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	ep.emission_box_extents = Vector3(0.38, 0.08, span_len * 0.46)
	ep.direction = Vector3(0.0, 0.85, 0.0)
	ep.spread = 52.0
	ep.initial_velocity_min = 1.1
	ep.initial_velocity_max = 3.2
	ep.gravity = Vector3(0.0, 0.45, 0.0)
	ep.damping_min = 1.6
	ep.damping_max = 3.2
	ep.scale_min = 0.65
	ep.scale_max = 1.35
	embers.process_material = ep
	embers.draw_pass_1 = _cached_ember_quad
	embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	root.add_child(embers)
	embers.restart()
	embers.emitting = true

	var smoke := GPUParticles3D.new()
	smoke.emitting = false
	smoke.local_coords = false
	smoke.amount = clampi(int(round(span_len * 3.0)), 6, 14)
	smoke.lifetime = clampf(ember_life * 1.02, 1.05, 1.38)
	smoke.one_shot = true
	smoke.explosiveness = 0.78
	smoke.randomness = 0.36
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sp := ParticleProcessMaterial.new()
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sp.emission_box_extents = Vector3(0.36, 0.08, span_len * 0.42)
	sp.direction = Vector3(0.0, 1.0, 0.0)
	sp.spread = 35.0
	sp.initial_velocity_min = 0.4
	sp.initial_velocity_max = 1.1
	sp.gravity = Vector3(0.0, 0.28, 0.0)
	sp.damping_min = 1.0
	sp.damping_max = 1.8
	sp.scale_min = 0.65
	sp.scale_max = 1.25
	sp.angular_velocity_min = -42.0
	sp.angular_velocity_max = 42.0
	smoke.process_material = sp
	smoke.draw_pass_1 = _cached_smoke_quad
	root.add_child(smoke)
	smoke.restart()
	smoke.emitting = true

	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(1.0, 0.44, 0.10)
	light.light_energy = 2.4
	light.omni_range = 4.4
	light.position = Vector3(0.0, 0.35, 0.0)
	root.add_child(light)
	var ltw := light.create_tween()
	ltw.tween_method(func(u: float) -> void:
		if is_instance_valid(light):
			light.light_energy = 2.4 * pow(1.0 - u, 1.55) * (0.86 + 0.14 * sin(u * 46.0))
	, 0.0, 1.0, 0.72)
	ltw.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.visible = false)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

# ==============================================================================
# 2. 雷系位移电弧：1~2 道水平/斜向细锐瞬断折线电弧桥 + 高速金属焊花（去火痕、去暗烟）
# ==============================================================================
static func spawn_lightning_arc_bridge(parent: Node, start_pos: Vector3, end_pos: Vector3,
		strand_count := 2, arc_dur := 0.34, weld_life := 1.08) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()

	var delta := end_pos - start_pos
	var bridge_len := maxf(delta.length(), 0.45)
	var bridge_dir := delta / bridge_len
	var up_ref := Vector3.UP if absf(bridge_dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var base_basis := Basis.looking_at(bridge_dir, up_ref)

	var root := Node3D.new()
	root.name = "SwordLightningArcBridge"
	_attach_global(parent, root, Transform3D(base_basis, start_pos))

	var bridge_mesh := _get_bridge_ribbon_mesh()
	var count := clampi(strand_count, 1, 2)
	var dur := clampf(arc_dur, 0.24, 0.40)

	for s_i in range(count):
		var mat := ShaderMaterial.new()
		mat.shader = SHADER_LIGHTNING_SLASH
		mat.set_shader_parameter("shader_role", 0)
		mat.set_shader_parameter("arc_tex", VFX.get_lightning_slash_arc_texture())
		mat.set_shader_parameter("jitter_noise_tex", VFX.get_lightning_slash_jitter_texture())
		mat.set_shader_parameter("lightning_lut", VFX.get_lightning_slash_lut())
		mat.set_shader_parameter("flow_tile_u", clampf(bridge_len * 0.55, 1.2, 4.2))
		mat.set_shader_parameter("jitter_tile_u", 4.4)
		mat.set_shader_parameter("flow_speed_a", 7.8)
		mat.set_shader_parameter("flow_speed_b", 12.6)
		mat.set_shader_parameter("distortion_strength", 0.088)
		mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		mat.set_shader_parameter("core_hdr", 1.56)
		mat.set_shader_parameter("lead_edge_boost", 0.22)
		mat.set_shader_parameter("depth_softness", 0.20)
		mat.set_shader_parameter("sweep_head", 0.15)
		mat.set_shader_parameter("sweep_tail", 0.0)
		mat.set_shader_parameter("dissolve_progress", 0.0)
		mat.render_priority = 3

		var mi := MeshInstance3D.new()
		mi.mesh = bridge_mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.14 if s_i == 0 else -0.16, 0.08 if s_i == 0 else -0.06, 0.0)
		mi.rotation = Vector3(0.0, 0.0, deg_to_rad(28.0 if s_i == 0 else -36.0))
		var width_s := 0.28 if s_i == 0 else 0.20
		mi.scale = Vector3(width_s, width_s, bridge_len)
		root.add_child(mi)

		var sub_dur := dur * (1.0 if s_i == 0 else 0.84)
		var tw := mi.create_tween()
		tw.tween_method(func(el: float) -> void:
			if not is_instance_valid(mi):
				return
			var u := clampf(el / sub_dur, 0.0, 1.0)
			var strobe := _eval_lightning_strobe(u)
			mat.set_shader_parameter("sweep_head", lerpf(0.18, 1.15, clampf(u * 4.5, 0.0, 1.0)))
			mat.set_shader_parameter("sweep_tail", lerpf(0.0, 0.65, smoothstep(0.42, 1.0, u)))
			mat.set_shader_parameter("dissolve_progress", smoothstep(0.28, 1.0, u))
			mat.set_shader_parameter("core_hdr", clampf(1.22 + 0.56 * strobe, 1.05, 1.95))
		, 0.0, sub_dur, sub_dur)
		tw.tween_callback(func() -> void:
			if is_instance_valid(mi):
				mi.visible = false)

	var sparks := GPUParticles3D.new()
	sparks.emitting = false
	sparks.local_coords = false
	sparks.amount = clampi(int(round(bridge_len * 8.0)), 18, 42)
	sparks.lifetime = clampf(weld_life, 0.95, 1.25)
	sparks.one_shot = true
	sparks.explosiveness = 0.94
	sparks.randomness = 0.42
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sp := ParticleProcessMaterial.new()
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sp.emission_box_extents = Vector3(0.22, 0.22, bridge_len * 0.48)
	sp.direction = Vector3(0.0, 0.45, 0.0)
	sp.spread = 155.0
	sp.initial_velocity_min = 4.2
	sp.initial_velocity_max = 11.5
	sp.gravity = Vector3(0.0, -7.2, 0.0)
	sp.damping_min = 3.2
	sp.damping_max = 5.8
	sp.scale_min = 0.55
	sp.scale_max = 1.20
	sparks.process_material = sp
	sparks.draw_pass_1 = _cached_weld_quad
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	sparks.position = Vector3(0.0, 0.0, -bridge_len * 0.5)
	root.add_child(sparks)
	sparks.restart()
	sparks.emitting = true

	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(0.66, 0.88, 1.0)
	light.light_energy = 4.2
	light.omni_range = 5.8
	light.position = Vector3(0.0, 0.15, -bridge_len * 0.5)
	root.add_child(light)
	var ltw := light.create_tween()
	ltw.tween_method(func(u: float) -> void:
		if is_instance_valid(light):
			light.light_energy = 4.2 * pow(1.0 - u, 2.0) * (0.75 + 0.25 * sin(u * 62.0))
	, 0.0, 1.0, 0.14)
	ltw.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.visible = false)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

# ==============================================================================
# 3. 槽位 2/3 火系凌空收尾：高速前向/径向飞溅亮橙火星 + 极轻暗炭烟雾（零火壁、零裂地）
# ==============================================================================
static func spawn_fire_air_finish_burst(parent: Node, pos: Vector3, dir: Vector3, scale_f := 1.0) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()

	var fwd := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_ref := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var root := Node3D.new()
	root.name = "SwordFireAirFinishBurst"
	_attach_global(parent, root, Transform3D(Basis.looking_at(fwd, up_ref), pos))

	# 高速前向/径向飞溅的亮橙拉丝火星（1.28s 自然散尽）
	var sparks := GPUParticles3D.new()
	sparks.emitting = false
	sparks.local_coords = false
	sparks.amount = clampi(int(round(46.0 * scale_f)), 24, 68)
	sparks.lifetime = 1.28
	sparks.one_shot = true
	sparks.explosiveness = 0.94
	sparks.randomness = 0.42
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ep := ParticleProcessMaterial.new()
	ep.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	ep.emission_sphere_radius = 0.36 * scale_f
	ep.direction = Vector3(0.0, 0.18, -1.0).normalized()
	ep.spread = 82.0
	ep.initial_velocity_min = 5.5
	ep.initial_velocity_max = 14.5
	ep.gravity = Vector3(0.0, -3.2, 0.0)
	ep.damping_min = 3.4
	ep.damping_max = 6.2
	ep.scale_min = 0.72 * scale_f
	ep.scale_max = 1.48 * scale_f
	sparks.process_material = ep
	sparks.draw_pass_1 = _cached_ember_quad
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	root.add_child(sparks)
	sparks.restart()
	sparks.emitting = true

	# 极轻暗炭烟雾（凌空散开，1.32s 自然消散）
	var smoke := GPUParticles3D.new()
	smoke.emitting = false
	smoke.local_coords = false
	smoke.amount = clampi(int(round(12.0 * scale_f)), 8, 18)
	smoke.lifetime = 1.32
	smoke.one_shot = true
	smoke.explosiveness = 0.88
	smoke.randomness = 0.36
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sp := ParticleProcessMaterial.new()
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 0.42 * scale_f
	sp.direction = Vector3(0.0, 0.55, -0.55).normalized()
	sp.spread = 95.0
	sp.initial_velocity_min = 1.2
	sp.initial_velocity_max = 3.2
	sp.gravity = Vector3(0.0, 0.42, 0.0)
	sp.damping_min = 1.8
	sp.damping_max = 3.0
	sp.scale_min = 0.75 * scale_f
	sp.scale_max = 1.38 * scale_f
	sp.angular_velocity_min = -48.0
	sp.angular_velocity_max = 48.0
	smoke.process_material = sp
	smoke.draw_pass_1 = _cached_smoke_quad
	root.add_child(smoke)
	smoke.restart()
	smoke.emitting = true

	# 暖橙短命动态闪光
	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(1.0, 0.48, 0.12)
	light.light_energy = 4.6 * scale_f
	light.omni_range = 6.2 * scale_f
	root.add_child(light)
	var ltw := light.create_tween()
	ltw.tween_method(func(u: float) -> void:
		if is_instance_valid(light):
			light.light_energy = 4.6 * scale_f * pow(1.0 - u, 1.75) * (0.85 + 0.15 * sin(u * 54.0))
	, 0.0, 1.0, 0.42)
	ltw.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.visible = false)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

# ==============================================================================
# 4. 槽位 2/3 雷系凌空电切收尾：空中高频频闪交叉电丝 + 密集金属焊花（零天雷、零铺地雷网）
# ==============================================================================
static func spawn_lightning_air_cross_cut(parent: Node, pos: Vector3, dir: Vector3,
		span := 2.8, scale_f := 1.0) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()

	var fwd := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_ref := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var base_basis := Basis.looking_at(fwd, up_ref)
	var root := Node3D.new()
	root.name = "SwordLightningAirCrossCut"
	_attach_global(parent, root, Transform3D(base_basis, pos))

	var bridge_mesh := _get_bridge_ribbon_mesh()
	var cut_dirs := [
		Vector3(0.82, 0.56, -0.14).normalized(),
		Vector3(-0.82, 0.52, -0.18).normalized(),
		Vector3(0.22, -0.20, -0.95).normalized(),
	]
	for idx in range(cut_dirs.size()):
		var c_dir: Vector3 = cut_dirs[idx]
		var half_len := span * (0.56 if idx < 2 else 0.48)
		var start_l := -c_dir * half_len
		var c_up := Vector3.UP if absf(c_dir.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
		var c_basis := Basis.looking_at(c_dir, c_up)

		var mat := ShaderMaterial.new()
		mat.shader = SHADER_LIGHTNING_SLASH
		mat.set_shader_parameter("shader_role", 0)
		mat.set_shader_parameter("arc_tex", VFX.get_lightning_slash_arc_texture())
		mat.set_shader_parameter("jitter_noise_tex", VFX.get_lightning_slash_jitter_texture())
		mat.set_shader_parameter("lightning_lut", VFX.get_lightning_slash_lut())
		mat.set_shader_parameter("flow_tile_u", 2.2)
		mat.set_shader_parameter("jitter_tile_u", 4.6)
		mat.set_shader_parameter("flow_speed_a", 8.6)
		mat.set_shader_parameter("flow_speed_b", 13.8)
		mat.set_shader_parameter("distortion_strength", 0.092)
		mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		mat.set_shader_parameter("core_hdr", 1.66)
		mat.set_shader_parameter("lead_edge_boost", 0.24)
		mat.set_shader_parameter("depth_softness", 0.20)
		mat.set_shader_parameter("sweep_head", 0.16)
		mat.set_shader_parameter("sweep_tail", 0.0)
		mat.set_shader_parameter("dissolve_progress", 0.0)
		mat.render_priority = 4

		var mi := MeshInstance3D.new()
		mi.mesh = bridge_mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var w_s := (0.28 if idx < 2 else 0.22) * scale_f
		mi.transform = Transform3D(c_basis.scaled_local(Vector3(w_s, w_s, half_len * 2.0)), start_l)
		root.add_child(mi)

		var sub_dur := 0.34 if idx < 2 else 0.28
		var tw := mi.create_tween()
		tw.tween_method(func(el: float) -> void:
			if not is_instance_valid(mi):
				return
			var u := clampf(el / sub_dur, 0.0, 1.0)
			var strobe := _eval_lightning_strobe(u)
			mat.set_shader_parameter("sweep_head", lerpf(0.22, 1.16, clampf(u * 5.0, 0.0, 1.0)))
			mat.set_shader_parameter("sweep_tail", lerpf(0.0, 0.62, smoothstep(0.40, 1.0, u)))
			mat.set_shader_parameter("dissolve_progress", smoothstep(0.26, 1.0, u))
			mat.set_shader_parameter("core_hdr", clampf(1.26 + 0.58 * strobe, 1.05, 2.00))
		, 0.0, sub_dur, sub_dur)
		tw.tween_callback(func() -> void:
			if is_instance_valid(mi):
				mi.visible = false)

	# 密集高速飞溅的金属焊花（1.12s 余韵）
	var sparks := GPUParticles3D.new()
	sparks.emitting = false
	sparks.local_coords = false
	sparks.amount = clampi(int(round(52.0 * scale_f)), 28, 72)
	sparks.lifetime = 1.12
	sparks.one_shot = true
	sparks.explosiveness = 0.96
	sparks.randomness = 0.44
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sp := ParticleProcessMaterial.new()
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 0.42 * scale_f
	sp.direction = Vector3(0.0, 0.20, -1.0).normalized()
	sp.spread = 145.0
	sp.initial_velocity_min = 5.8
	sp.initial_velocity_max = 15.8
	sp.gravity = Vector3(0.0, -7.8, 0.0)
	sp.damping_min = 3.0
	sp.damping_max = 5.6
	sp.scale_min = 0.60 * scale_f
	sp.scale_max = 1.32 * scale_f
	sparks.process_material = sp
	sparks.draw_pass_1 = _cached_weld_quad
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	root.add_child(sparks)
	sparks.restart()
	sparks.emitting = true

	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(0.62, 0.88, 1.0)
	light.light_energy = 5.4 * scale_f
	light.omni_range = 6.6 * scale_f
	root.add_child(light)
	var ltw := light.create_tween()
	ltw.tween_method(func(u: float) -> void:
		if is_instance_valid(light):
			light.light_energy = 5.4 * scale_f * pow(1.0 - u, 2.2) * (0.72 + 0.28 * sin(u * 74.0))
	, 0.0, 1.0, 0.16)
	ltw.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.visible = false)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

# ==============================================================================
# 5. 槽位 4 交汇命中点凌空星芒爆闪（tex_sword_pierce_burst_gray.png，纯空中爆点）
# ==============================================================================
static func spawn_pierce_air_starburst(parent: Node, pos: Vector3, dir: Vector3,
		element_type: StringName, scale_f := 1.25) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()

	var is_fire := (element_type == &"fire")
	var fwd := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_ref := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var base_basis := Basis.looking_at(fwd, up_ref)

	var root := Node3D.new()
	root.name = "SwordFireAirStarburst" if is_fire else "SwordLightningAirStarburst"
	_attach_global(parent, root, Transform3D(base_basis, pos))

	# 强定向 tex_sword_pierce_burst_gray.png 双层 45° 错角十字立体星芒爆闪
	var b_mat := ShaderMaterial.new()
	b_mat.shader = SHADER_PIERCE_FIRE if is_fire else SHADER_PIERCE_LIGHTNING
	b_mat.set_shader_parameter("shader_role", 1)
	b_mat.set_shader_parameter("burst_tex", VFX.get_sword_pierce_burst_texture())
	b_mat.set_shader_parameter("pierce_noise_tex", VFX.get_sword_pierce_noise_texture() if is_fire else VFX.get_lightning_slash_jitter_texture())
	b_mat.set_shader_parameter("blackbody_lut", VFX.get_fire_slash_blackbody_lut() if is_fire else VFX.get_lightning_slash_lut())
	b_mat.set_shader_parameter("core_hdr", 2.08 if is_fire else 1.72)
	b_mat.set_shader_parameter("burst_intensity", 2.15 if is_fire else 1.85)
	b_mat.set_shader_parameter("depth_softness", 0.22)
	b_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	b_mat.set_shader_parameter("dissolve_progress", 0.0)
	b_mat.render_priority = 4

	var burst_pivot := Node3D.new()
	root.add_child(burst_pivot)
	var b_mesh := _get_burst_cross_mesh()
	var b_main := MeshInstance3D.new()
	b_main.mesh = b_mesh
	b_main.material_override = b_mat
	b_main.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst_pivot.add_child(b_main)

	var b_alt := MeshInstance3D.new()
	b_alt.mesh = b_mesh
	b_alt.material_override = b_mat
	b_alt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b_alt.rotation = Vector3(0.0, 0.0, PI * 0.25)
	b_alt.scale = Vector3(0.88, 0.88, 0.90)
	burst_pivot.add_child(b_alt)

	var b_w := (2.65 if is_fire else 2.45) * scale_f
	var b_len := (3.20 if is_fire else 2.95) * scale_f
	var b_dur := 0.38 if is_fire else 0.28
	var btw := burst_pivot.create_tween()
	btw.tween_method(func(el: float) -> void:
		if not is_instance_valid(burst_pivot):
			return
		var u := clampf(el / b_dur, 0.0, 1.0)
		var ease_u := 1.0 - pow(1.0 - u, 2.6)
		var cw := lerpf(b_w * 0.58, b_w * 1.18, ease_u)
		var cl := lerpf(b_len * 0.56, b_len * 1.22, ease_u)
		burst_pivot.scale = Vector3(cw, cw, cl)
		b_mat.set_shader_parameter("dissolve_progress", pow(u, 1.15))
		if not is_fire:
			b_mat.set_shader_parameter("burst_intensity", 1.35 + 0.72 * _eval_lightning_strobe(u))
	, 0.0, b_dur, b_dur)
	btw.tween_callback(func() -> void:
		if is_instance_valid(burst_pivot):
			burst_pivot.visible = false)

	if is_fire:
		# 火：向外爆散的细长拉丝火星 + 一团短促暗灰热烟（纯空中爆点）
		spawn_fire_air_finish_burst(parent, pos, fwd, scale_f * 1.08)
	else:
		# 雷：命中点四周凌空跳动的短促细碎电弧 + 大量飞溅焊花（纯空中爆点，零紫色）
		spawn_lightning_air_cross_cut(parent, pos, fwd, 2.55 * scale_f, scale_f * 1.05)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

# ==============================================================================
# 6. 火/雷专属悬停 X 型印记（专供燕返·回风槽位 2，彻底替换原冷钢白片）
# ==============================================================================
static func create_element_cross_mark(parent: Node, pos: Vector3, dir: Vector3, element_type: StringName) -> Dictionary:
	var result := {
		"node": null,
		"x_pivot": null,
		"outer_mat": null,
		"core_mat": null,
		"light": null,
		"is_element_mark": true,
		"element_type": element_type,
	}
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return result
	_ensure_shared_resources()

	var is_fire := (element_type == &"fire")
	var root := Node3D.new()
	root.name = "SwallowReturnFireCrossMark" if is_fire else "SwallowReturnLightningCrossMark"
	var yaw := atan2(-dir.x, -dir.z)
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), pos))

	var mat := ShaderMaterial.new()
	if is_fire:
		mat.shader = SHADER_FIRE_SLASH
		mat.set_shader_parameter("shader_role", 0)
		mat.set_shader_parameter("flow_tex", VFX.get_fire_slash_flow_texture())
		mat.set_shader_parameter("erosion_tex", VFX.get_fire_slash_erosion_texture())
		mat.set_shader_parameter("blackbody_lut", VFX.get_fire_slash_blackbody_lut())
		mat.set_shader_parameter("flow_tile_u", 1.8)
		mat.set_shader_parameter("flow_speed_a", 2.6)
		mat.set_shader_parameter("flow_speed_b", 4.1)
		mat.set_shader_parameter("core_hdr", 1.76)
		mat.set_shader_parameter("lead_edge_boost", 0.38)
		mat.set_shader_parameter("depth_softness", 0.22)
		mat.set_shader_parameter("sweep_head", 1.15)
		mat.set_shader_parameter("sweep_tail", 0.0)
		mat.set_shader_parameter("dissolve_progress", 0.0)
	else:
		mat.shader = SHADER_LIGHTNING_SLASH
		mat.set_shader_parameter("shader_role", 0)
		mat.set_shader_parameter("arc_tex", VFX.get_lightning_slash_arc_texture())
		mat.set_shader_parameter("jitter_noise_tex", VFX.get_lightning_slash_jitter_texture())
		mat.set_shader_parameter("lightning_lut", VFX.get_lightning_slash_lut())
		mat.set_shader_parameter("flow_tile_u", 2.4)
		mat.set_shader_parameter("flow_speed_a", 6.2)
		mat.set_shader_parameter("flow_speed_b", 10.4)
		mat.set_shader_parameter("distortion_strength", 0.085)
		mat.set_shader_parameter("core_hdr", 1.52)
		mat.set_shader_parameter("lead_edge_boost", 0.20)
		mat.set_shader_parameter("depth_softness", 0.22)
		mat.set_shader_parameter("sweep_head", 1.15)
		mat.set_shader_parameter("sweep_tail", 0.0)
		mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.render_priority = 3

	var x_pivot := Node3D.new()
	root.add_child(x_pivot)
	var mesh := _get_x_blade_mesh()
	var width_scale := 1.18 if is_fire else 0.72
	for cfg in [
		{"rot": Vector3(0.0, 0.0, deg_to_rad(44.0)), "scale": Vector3(1.16, width_scale, 1.0)},
		{"rot": Vector3(0.0, 0.0, deg_to_rad(-44.0)), "scale": Vector3(1.16, width_scale, 1.0)},
		{"rot": Vector3(0.0, PI * 0.5, deg_to_rad(44.0)), "scale": Vector3(0.92, width_scale * 0.85, 1.0)},
		{"rot": Vector3(0.0, PI * 0.5, deg_to_rad(-44.0)), "scale": Vector3(0.92, width_scale * 0.85, 1.0)},
	]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation = cfg["rot"] as Vector3
		mi.scale = cfg["scale"] as Vector3
		x_pivot.add_child(mi)

	var p_gp := GPUParticles3D.new()
	p_gp.local_coords = false
	p_gp.amount = 18 if is_fire else 22
	p_gp.lifetime = 0.85 if is_fire else 0.42
	p_gp.one_shot = false
	p_gp.randomness = 0.42
	p_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.58
	pm.direction = Vector3.UP
	pm.spread = 160.0
	pm.initial_velocity_min = 0.6 if is_fire else 2.2
	pm.initial_velocity_max = 2.0 if is_fire else 6.4
	pm.gravity = Vector3(0.0, 0.85, 0.0) if is_fire else Vector3(0.0, -3.5, 0.0)
	pm.damping_min = 2.0
	pm.damping_max = 4.0
	pm.scale_min = 0.55
	pm.scale_max = 1.15
	p_gp.process_material = pm
	p_gp.draw_pass_1 = _cached_ember_quad if is_fire else _cached_weld_quad
	p_gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	root.add_child(p_gp)
	p_gp.emitting = true

	if is_fire:
		var sm := GPUParticles3D.new()
		sm.local_coords = false
		sm.amount = 10
		sm.lifetime = 1.05
		sm.one_shot = false
		sm.randomness = 0.38
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var spm := ParticleProcessMaterial.new()
		spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		spm.emission_sphere_radius = 0.48
		spm.direction = Vector3.UP
		spm.spread = 45.0
		spm.initial_velocity_min = 0.4
		spm.initial_velocity_max = 1.1
		spm.gravity = Vector3(0.0, 0.35, 0.0)
		spm.scale_min = 0.65
		spm.scale_max = 1.25
		sm.process_material = spm
		sm.draw_pass_1 = _cached_smoke_quad
		root.add_child(sm)
		sm.emitting = true

	var glow := OmniLight3D.new()
	glow.shadow_enabled = false
	glow.light_color = Color(1.0, 0.46, 0.12) if is_fire else Color(0.62, 0.88, 1.0)
	glow.light_energy = 2.8 if is_fire else 3.6
	glow.omni_range = 4.6
	root.add_child(glow)

	root.scale = Vector3.ONE * 0.42
	result["node"] = root
	result["x_pivot"] = x_pivot
	result["outer_mat"] = mat
	result["light"] = glow
	return result

# ==============================================================================
# 7. 火/雷专属蓄势提示点（替换原冷钢白金星芒/圆环，无甜甜圈）
# ==============================================================================
static func spawn_element_charge_cue(parent: Node, pos: Vector3, element_type: StringName, scale_f := 1.0) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	var is_fire := (element_type == &"fire")

	var root := Node3D.new()
	root.name = "SwordFireChargeCue" if is_fire else "SwordLightningChargeCue"
	_attach_global(parent, root, Transform3D(Basis.IDENTITY, pos))

	var gp := GPUParticles3D.new()
	gp.emitting = false
	gp.local_coords = false
	gp.amount = int(round((14 if is_fire else 18) * scale_f))
	gp.lifetime = 0.58 if is_fire else 0.34
	gp.one_shot = true
	gp.explosiveness = 0.92
	gp.randomness = 0.40
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25 * scale_f
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 1.8 if is_fire else 4.2
	pm.initial_velocity_max = 5.2 if is_fire else 10.5
	pm.gravity = Vector3(0.0, 0.8, 0.0) if is_fire else Vector3(0.0, -3.5, 0.0)
	pm.damping_min = 3.5
	pm.damping_max = 6.0
	pm.scale_min = 0.55 * scale_f
	pm.scale_max = 1.15 * scale_f
	gp.process_material = pm
	gp.draw_pass_1 = _cached_ember_quad if is_fire else _cached_weld_quad
	gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	root.add_child(gp)
	gp.restart()
	gp.emitting = true

	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(1.0, 0.48, 0.12) if is_fire else Color(0.64, 0.88, 1.0)
	light.light_energy = (2.8 if is_fire else 3.8) * scale_f
	light.omni_range = 4.2 * scale_f
	root.add_child(light)
	var ltw := light.create_tween()
	ltw.tween_property(light, "light_energy", 0.0, 0.24 if is_fire else 0.11).set_ease(Tween.EASE_OUT)
	ltw.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.visible = false)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root
