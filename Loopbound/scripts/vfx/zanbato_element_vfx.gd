extends RefCounted

## 玄铁斩马刀（zanbato.tres）槽位 1 / 3 / 4 专用火/雷差异化特效组装器。
## 严格隔离槽位 2（裂地重砸）：绝不使用 360° 圆形火壁、满天多点垂直落雷或圆形铺地雷网。
## 100% 复用工程已有黑底灰度图与母版着色器：
## - 挥砍巨弧：vfx_fire_slash_wave.gdshader / vfx_lightning_slash_wave.gdshader
## - 定向爆闪：vfx_sword_pierce_lightning.gdshader
## - 前向条状地裂/奔雷电沟：vfx_zanbato_linear_fissure.gdshader
## 所有外层容器自动 queue_free() 放宽至 2.12s，确保重武器厚重余韵完整播放不被截断。

const VFX := preload("res://scripts/vfx/vfx_factory.gd")

const SHADER_FIRE_SLASH := preload("res://assets/shaders/vfx_fire_slash_wave.gdshader")
const SHADER_LIGHTNING_SLASH := preload("res://assets/shaders/vfx_lightning_slash_wave.gdshader")
const SHADER_ICE_SLASH := preload("res://assets/shaders/vfx_ice_slash_wave.gdshader")
const SHADER_INK_SLASH := preload("res://assets/shaders/vfx_ink_slash_wave.gdshader")
const SHADER_INK_TAIJI_DISC := preload("res://assets/shaders/vfx_ink_taiji_disc.gdshader")
const SHADER_PIERCE_LIGHTNING := preload("res://assets/shaders/vfx_sword_pierce_lightning.gdshader")
const SHADER_LINEAR_FISSURE := preload("res://assets/shaders/vfx_zanbato_linear_fissure.gdshader")
const SHADER_ICE_FROST_CRACKS := preload("res://assets/shaders/vfx_slam_ice_frost_cracks.gdshader")

const CONTAINER_SAFE_LIFE := 2.12
const ICE_CONTAINER_SAFE_LIFE := 2.20
const INK_CONTAINER_SAFE_LIFE := 2.25

static var _fire_ember_mat: ShaderMaterial
static var _fire_smoke_mat: ShaderMaterial
static var _lightning_weld_mat: ShaderMaterial
static var _charred_rock_mat: StandardMaterial3D

static var _ember_quad: QuadMesh
static var _smoke_quad: QuadMesh
static var _weld_quad: QuadMesh
static var _linear_strip_mesh: ArrayMesh
static var _burst_cross_mesh: ArrayMesh
static var _fire_tongue_mesh: ArrayMesh

static func _ensure_shared_resources() -> void:
	VFX.ensure_vfx_resources_cached()
	if _fire_ember_mat == null:
		_fire_ember_mat = ShaderMaterial.new()
		_fire_ember_mat.shader = SHADER_FIRE_SLASH
		_fire_ember_mat.set_shader_parameter("shader_role", 2)
		_fire_ember_mat.set_shader_parameter("blackbody_lut", VFX.get_fire_slash_blackbody_lut())
		_fire_ember_mat.set_shader_parameter("core_hdr", 2.02)
		_fire_ember_mat.render_priority = 5
	if _fire_smoke_mat == null:
		_fire_smoke_mat = ShaderMaterial.new()
		_fire_smoke_mat.shader = SHADER_FIRE_SLASH
		_fire_smoke_mat.set_shader_parameter("shader_role", 1)
		_fire_smoke_mat.set_shader_parameter("smoke_tex", VFX.get_fire_slash_smoke_texture())
		_fire_smoke_mat.set_shader_parameter("erosion_tex", VFX.get_fire_slash_erosion_texture())
		_fire_smoke_mat.set_shader_parameter("smoke_dark_color", Color(0.055, 0.048, 0.046))
		_fire_smoke_mat.set_shader_parameter("smoke_warm_color", Color(0.25, 0.108, 0.045))
		_fire_smoke_mat.set_shader_parameter("smoke_opacity", 0.54)
		_fire_smoke_mat.set_shader_parameter("depth_softness", 0.38)
		_fire_smoke_mat.render_priority = 2
	if _lightning_weld_mat == null:
		_lightning_weld_mat = ShaderMaterial.new()
		_lightning_weld_mat.shader = SHADER_LIGHTNING_SLASH
		_lightning_weld_mat.set_shader_parameter("shader_role", 2)
		_lightning_weld_mat.set_shader_parameter("lightning_lut", VFX.get_lightning_slash_lut())
		_lightning_weld_mat.set_shader_parameter("core_hdr", 1.82)
		_lightning_weld_mat.render_priority = 5
	if _charred_rock_mat == null:
		_charred_rock_mat = StandardMaterial3D.new()
		_charred_rock_mat.albedo_color = Color(0.085, 0.080, 0.078)
		_charred_rock_mat.roughness = 0.95
		_charred_rock_mat.metallic = 0.04
		_charred_rock_mat.emission_enabled = false
		_charred_rock_mat.rim_enabled = true
		_charred_rock_mat.rim = 0.24
		_charred_rock_mat.rim_tint = 0.10
	if _ember_quad == null:
		_ember_quad = QuadMesh.new()
		_ember_quad.size = Vector2(0.054, 0.36)
		_ember_quad.material = _fire_ember_mat
	if _smoke_quad == null:
		_smoke_quad = QuadMesh.new()
		_smoke_quad.size = Vector2(1.52, 1.52)
		_smoke_quad.material = _fire_smoke_mat
	if _weld_quad == null:
		_weld_quad = QuadMesh.new()
		_weld_quad.size = Vector2(0.030, 0.38)
		_weld_quad.material = _lightning_weld_mat

static func _attach_global(parent: Node, node: Node3D, xform: Transform3D) -> void:
	if parent is Node3D:
		node.transform = (parent as Node3D).global_transform.affine_inverse() * xform
	else:
		node.transform = xform
	parent.add_child(node)
	node.global_transform = xform
	node.reset_physics_interpolation()

static func _schedule_free(parent: Node, node: Node, delay_s: float = CONTAINER_SAFE_LIFE) -> void:
	if not is_instance_valid(parent) or not is_instance_valid(node):
		return
	var st := parent.get_tree()
	if st == null:
		return
	var safe_delay := clampf(delay_s, 2.02, 2.20)
	st.create_timer(safe_delay).timeout.connect(func() -> void:
		if is_instance_valid(node):
			node.queue_free())

static func _eval_lightning_strobe(u: float) -> float:
	var p1 := exp(-pow((u - 0.05) / 0.055, 2.0)) * 1.48
	var p2 := exp(-pow((u - 0.24) / 0.062, 2.0)) * 1.32
	var p3 := exp(-pow((u - 0.50) / 0.068, 2.0)) * 1.16
	var p4 := exp(-pow((u - 0.78) / 0.058, 2.0)) * 0.94
	return clampf(0.24 + p1 + p2 + p3 + p4, 0.20, 1.58)

static func _get_linear_strip_mesh() -> ArrayMesh:
	if _linear_strip_mesh != null:
		return _linear_strip_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 24
	for i in range(SEGS):
		var u0 := float(i) / float(SEGS)
		var u1 := float(i + 1) / float(SEGS)
		var z0 := -u0
		var z1 := -u1
		st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(Vector3(-0.5, 0.0, z0))
		st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(Vector3(0.5, 0.0, z0))
		st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(Vector3(0.5, 0.0, z1))
		st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(Vector3(-0.5, 0.0, z0))
		st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(Vector3(0.5, 0.0, z1))
		st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(Vector3(-0.5, 0.0, z1))
	st.generate_normals()
	_linear_strip_mesh = st.commit()
	return _linear_strip_mesh

static func _get_burst_cross_mesh() -> ArrayMesh:
	if _burst_cross_mesh != null:
		return _burst_cross_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for plane_i in range(2):
		var col := Color(0.14 if plane_i == 0 else 0.62, 0.0, 0.0, 1.0)
		var off := Vector3(0.50, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.50, 0.0)
		var p_b0 := Vector3(0.0, 0.0, 0.25) - off
		var p_b1 := Vector3(0.0, 0.0, 0.25) + off
		var p_f0 := Vector3(0.0, 0.0, -0.75) - off
		var p_f1 := Vector3(0.0, 0.0, -0.75) + off
		st.set_color(col); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_b0)
		st.set_color(col); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_b1)
		st.set_color(col); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_f1)
		st.set_color(col); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_b0)
		st.set_color(col); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_f1)
		st.set_color(col); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_f0)
	st.generate_normals()
	_burst_cross_mesh = st.commit()
	return _burst_cross_mesh

static func _get_fire_tongue_mesh() -> ArrayMesh:
	if _fire_tongue_mesh != null:
		return _fire_tongue_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 16
	for plane_i in range(2):
		var lean := 0.22 if plane_i == 0 else -0.22
		var col := Color(float(plane_i) * 0.43, float(plane_i), 0.0, 1.0 if plane_i == 0 else 0.78)
		for i in range(SEGS):
			var u0 := float(i) / float(SEGS)
			var u1 := float(i + 1) / float(SEGS)
			var z0 := -u0
			var z1 := -u1
			var h0 := pow(sin(u0 * PI), 0.55)
			var h1 := pow(sin(u1 * PI), 0.55)
			var b0 := Vector3(0.0, 0.02, z0)
			var t0 := Vector3(lean * h0, h0, z0)
			var b1 := Vector3(0.0, 0.02, z1)
			var t1 := Vector3(lean * h1, h1, z1)
			st.set_color(col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)
			st.set_color(col); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b0)
			st.set_color(col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
			st.set_color(col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)
			st.set_color(col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
			st.set_color(col); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(t1)
	st.generate_normals()
	_fire_tongue_mesh = st.commit()
	return _fire_tongue_mesh

static func _get_heavy_3d_arc_mesh(arc_deg: float, inner_r: float, outer_r: float, stereo_h: float, sweep_sign: float = -1.0) -> ArrayMesh:
	return VFX._get_fire_slash_3d_arc_mesh(arc_deg, inner_r, outer_r, sweep_sign, stereo_h)

## 重武器火弧材质：压低 flow_tile_u 放大火焰尺度、抬高领锋亮度与厚度，突出双手重刀熔岩爆发感
static func _make_fire_slash_mat(core_hdr := 2.10, lead_boost := 0.64, flow_tile := 1.75, depth_soft := 0.30) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_FIRE_SLASH
	mat.set_shader_parameter("shader_role", 0)
	mat.set_shader_parameter("flow_tex", VFX.get_fire_slash_flow_texture())
	mat.set_shader_parameter("erosion_tex", VFX.get_fire_slash_erosion_texture())
	mat.set_shader_parameter("blackbody_lut", VFX.get_fire_slash_blackbody_lut())
	mat.set_shader_parameter("flow_tile_u", flow_tile)
	mat.set_shader_parameter("erosion_tile_u", 2.20)
	mat.set_shader_parameter("erosion_tile_v", 1.30)
	mat.set_shader_parameter("flow_speed_a", 2.35)
	mat.set_shader_parameter("flow_speed_b", 3.75)
	mat.set_shader_parameter("distortion_strength", 0.130)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	mat.set_shader_parameter("sweep_head", 0.08)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("core_hdr", core_hdr)
	mat.set_shader_parameter("lead_edge_boost", lead_boost)
	mat.set_shader_parameter("depth_softness", depth_soft)
	mat.render_priority = 4
	return mat

## 重武器高压雷弧材质：压低 flow_tile_u 显著加粗主电干、抬高领锋亮度与电浆密度，零紫不糊白
static func _make_lightning_slash_mat(core_hdr := 1.88, lead_boost := 0.54, flow_tile := 1.55, depth_soft := 0.26) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_LIGHTNING_SLASH
	mat.set_shader_parameter("shader_role", 0)
	mat.set_shader_parameter("arc_tex", VFX.get_lightning_slash_arc_texture())
	mat.set_shader_parameter("jitter_noise_tex", VFX.get_lightning_slash_jitter_texture())
	mat.set_shader_parameter("lightning_lut", VFX.get_lightning_slash_lut())
	mat.set_shader_parameter("flow_tile_u", flow_tile)
	mat.set_shader_parameter("jitter_tile_u", 2.35)
	mat.set_shader_parameter("jitter_tile_v", 1.55)
	mat.set_shader_parameter("flow_speed_a", 4.60)
	mat.set_shader_parameter("flow_speed_b", 7.40)
	mat.set_shader_parameter("distortion_strength", 0.074)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	mat.set_shader_parameter("sweep_head", 0.08)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("core_hdr", core_hdr)
	mat.set_shader_parameter("lead_edge_boost", lead_boost)
	mat.set_shader_parameter("depth_softness", depth_soft)
	mat.render_priority = 4
	return mat

## 高压雷电浆托底层：显著加厚电离核心密度，彻底消除“稀疏蓝点感”同时保持清澈冷蓝白
static func _make_lightning_ion_mat(ion_opacity := 0.28, depth_soft := 0.26) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_LIGHTNING_SLASH
	mat.set_shader_parameter("shader_role", 1)
	mat.set_shader_parameter("jitter_noise_tex", VFX.get_lightning_slash_jitter_texture())
	mat.set_shader_parameter("jitter_tile_u", 2.40)
	mat.set_shader_parameter("flow_speed_a", 4.40)
	mat.set_shader_parameter("flow_speed_b", 7.10)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	mat.set_shader_parameter("sweep_head", 0.08)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("ion_deep_color", Color(0.04, 0.34, 0.88))
	mat.set_shader_parameter("ion_bright_color", Color(0.42, 0.82, 1.00))
	mat.set_shader_parameter("ion_opacity", ion_opacity)
	mat.set_shader_parameter("depth_softness", depth_soft)
	mat.render_priority = 3
	return mat

## 统一厚重元素挥砍巨弧组装器（由刀身内径直抵外缘满幅，双层立体叠加，火/雷同一材质语言无两张皮）
static func _add_heavy_element_arc(root: Node3D, is_fire: bool, local_pos: Vector3, local_rot: Vector3,
		arc_deg: float, inner_r: float, outer_r: float, stereo_h: float,
		duration: float, sweep_dur: float, travel_local: Vector3 = Vector3.ZERO,
		spin_y_deg: float = 0.0, start_scale: float = 0.94, end_scale: float = 1.12,
		flow_tile: float = 1.65, sweep_sign: float = -1.0, max_tail: float = 0.34) -> void:
	var pivot := Node3D.new()
	pivot.position = local_pos
	pivot.rotation = local_rot
	root.add_child(pivot)

	var primary_mesh := _get_heavy_3d_arc_mesh(arc_deg, inner_r, outer_r, stereo_h, sweep_sign)
	var mid_inner := lerpf(inner_r, outer_r, 0.22)
	var mid_outer := outer_r * 0.96
	var secondary_mesh := _get_heavy_3d_arc_mesh(minf(arc_deg, 335.0), mid_inner, mid_outer, stereo_h * 0.84, sweep_sign)

	var mats: Array[ShaderMaterial] = []
	var main_mats: Array[ShaderMaterial] = []

	if is_fire:
		var mat_a := _make_fire_slash_mat(2.14, 0.66, flow_tile, 0.32)
		var mat_b := _make_fire_slash_mat(1.94, 0.54, flow_tile * 1.18, 0.32)
		mats.append(mat_a)
		mats.append(mat_b)
		main_mats.append(mat_a)
		main_mats.append(mat_b)

		var mi_a := MeshInstance3D.new()
		mi_a.mesh = primary_mesh
		mi_a.material_override = mat_a
		mi_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi_a)

		var mi_b := MeshInstance3D.new()
		mi_b.mesh = secondary_mesh
		mi_b.material_override = mat_b
		mi_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_b.position = Vector3(0.0, 0.14, 0.0)
		mi_b.rotation = Vector3(deg_to_rad(4.0), deg_to_rad(14.0), deg_to_rad(-6.0))
		pivot.add_child(mi_b)
	else:
		# 高压重雷：双层厚实电离电浆底 + 双层粗壮主雷弧，彻底根治细碎发虚与内外分裂
		var ion_a := _make_lightning_ion_mat(0.30, 0.28)
		var ion_b := _make_lightning_ion_mat(0.24, 0.28)
		var mat_a := _make_lightning_slash_mat(1.94, 0.56, flow_tile, 0.26)
		var mat_b := _make_lightning_slash_mat(1.80, 0.46, flow_tile * 1.15, 0.26)
		mats.append(ion_a)
		mats.append(ion_b)
		mats.append(mat_a)
		mats.append(mat_b)
		main_mats.append(mat_a)
		main_mats.append(mat_b)

		var ion_mi_a := MeshInstance3D.new()
		ion_mi_a.mesh = primary_mesh
		ion_mi_a.material_override = ion_a
		ion_mi_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(ion_mi_a)

		var ion_mi_b := MeshInstance3D.new()
		ion_mi_b.mesh = secondary_mesh
		ion_mi_b.material_override = ion_b
		ion_mi_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ion_mi_b.position = Vector3(0.0, 0.10, 0.0)
		ion_mi_b.rotation = Vector3(deg_to_rad(3.0), deg_to_rad(10.0), deg_to_rad(-5.0))
		pivot.add_child(ion_mi_b)

		var mi_a := MeshInstance3D.new()
		mi_a.mesh = primary_mesh
		mi_a.material_override = mat_a
		mi_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi_a)

		var mi_b := MeshInstance3D.new()
		mi_b.mesh = secondary_mesh
		mi_b.material_override = mat_b
		mi_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_b.position = Vector3(0.0, 0.12, 0.0)
		mi_b.rotation = Vector3(deg_to_rad(-4.0), deg_to_rad(-12.0), deg_to_rad(5.0))
		pivot.add_child(mi_b)

	var base_rot_y := local_rot.y
	var tw := pivot.create_tween()
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(pivot):
			return
		var u := clampf(el / maxf(duration, 0.05), 0.0, 1.0)
		var ease_u := 1.0 - pow(1.0 - u, 2.2)
		pivot.position = local_pos + travel_local * ease_u
		pivot.scale = Vector3.ONE * lerpf(start_scale, end_scale, ease_u)
		if absf(spin_y_deg) > 0.1:
			pivot.rotation.y = base_rot_y + deg_to_rad(spin_y_deg * ease_u)
		var hd := clampf(el / maxf(sweep_dur, 0.04), 0.14, 1.08)
		var tl := clampf((el - sweep_dur * 0.72) / maxf(duration - sweep_dur * 0.72, 0.05), 0.0, max_tail)
		var diss := smoothstep(0.28, 1.0, u)
		for m in mats:
			m.set_shader_parameter("sweep_head", hd)
			m.set_shader_parameter("sweep_tail", tl)
			m.set_shader_parameter("dissolve_progress", diss)
		if not is_fire:
			var strobe := _eval_lightning_strobe(u)
			for mm in main_mats:
				mm.set_shader_parameter("core_hdr", 1.48 + 0.56 * strobe)
	, 0.0, duration, duration)
	tw.tween_callback(func() -> void:
		if is_instance_valid(pivot):
			pivot.visible = false)

static func _spawn_charred_rocks(root: Node3D, local_pos: Vector3, dir_local: Vector3, count: int,
		life := 1.50, spread := 58.0, vel_min := 4.0, vel_max := 9.8, scale_f := 1.0,
		box_extents: Vector3 = Vector3.ZERO) -> void:
	var rocks := CPUParticles3D.new()
	rocks.amount = clampi(count, 4, 48)
	rocks.lifetime = life
	rocks.one_shot = true
	rocks.explosiveness = 0.95
	rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rocks.mesh = VFX._get_rock_chunk_mesh()
	rocks.material_override = _charred_rock_mat
	if box_extents.length_squared() > 0.001:
		rocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		rocks.emission_box_extents = box_extents
	else:
		rocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		rocks.emission_sphere_radius = 0.42 * scale_f
	rocks.direction = dir_local.normalized() if dir_local.length_squared() > 0.001 else Vector3.UP
	rocks.spread = spread
	rocks.gravity = Vector3(0.0, -18.5, 0.0)
	rocks.initial_velocity_min = vel_min
	rocks.initial_velocity_max = vel_max
	rocks.angular_velocity_min = -460.0
	rocks.angular_velocity_max = 460.0
	rocks.scale_amount_min = 0.34 * scale_f
	rocks.scale_amount_max = 0.88 * scale_f
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 1.0))
	sc.add_point(Vector2(0.76, 0.94))
	sc.add_point(Vector2(1.0, 0.0))
	rocks.scale_amount_curve = sc
	rocks.position = local_pos
	root.add_child(rocks)
	rocks.restart()
	rocks.emitting = true

static func _spawn_dark_smoke_burst(root: Node3D, local_pos: Vector3, dir_local: Vector3, amount: int,
		life := 1.55, vel_min := 1.0, vel_max := 3.2, spread := 72.0, scale_min := 0.85, scale_max := 1.55,
		box_extents: Vector3 = Vector3.ZERO, ring_radius := 0.0) -> void:
	var gp := GPUParticles3D.new()
	gp.emitting = false
	gp.local_coords = false
	gp.amount = clampi(amount, 4, 42)
	gp.lifetime = life
	gp.one_shot = true
	gp.explosiveness = 0.88
	gp.randomness = 0.35
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	if ring_radius > 0.05:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		proc.emission_ring_axis = Vector3.UP
		proc.emission_ring_height = 0.25
		proc.emission_ring_radius = ring_radius
		proc.emission_ring_inner_radius = ring_radius * 0.45
		proc.radial_velocity_min = 1.4
		proc.radial_velocity_max = 3.2
	elif box_extents.length_squared() > 0.001:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proc.emission_box_extents = box_extents
	else:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		proc.emission_sphere_radius = 0.45
	proc.direction = dir_local.normalized() if dir_local.length_squared() > 0.001 else Vector3.UP
	proc.spread = spread
	proc.initial_velocity_min = vel_min
	proc.initial_velocity_max = vel_max
	proc.gravity = Vector3(0.0, 1.15, 0.0)
	proc.damping_min = 2.0
	proc.damping_max = 3.6
	proc.angular_velocity_min = -36.0
	proc.angular_velocity_max = 36.0
	proc.angle_min = -180.0
	proc.angle_max = 180.0
	proc.scale_min = scale_min
	proc.scale_max = scale_max
	proc.scale_curve = VFX._create_flame_scale_curve(0.60, 1.20, 1.75)
	proc.color_ramp = VFX._create_smoke_color_ramp(0.90)
	gp.process_material = proc
	gp.draw_pass_1 = _smoke_quad
	gp.position = local_pos
	root.add_child(gp)
	gp.restart()
	gp.emitting = true

static func _spawn_fire_embers_burst(root: Node3D, local_pos: Vector3, dir_local: Vector3, amount: int,
		life := 1.25, vel_min := 4.0, vel_max := 11.5, spread := 56.0, scale_min := 0.72, scale_max := 1.45,
		box_extents: Vector3 = Vector3.ZERO, ring_radius := 0.0) -> void:
	var gp := GPUParticles3D.new()
	gp.emitting = false
	gp.local_coords = false
	gp.amount = clampi(amount, 6, 64)
	gp.lifetime = life
	gp.one_shot = true
	gp.explosiveness = 0.90
	gp.randomness = 0.42
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	if ring_radius > 0.05:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		proc.emission_ring_axis = Vector3.UP
		proc.emission_ring_height = 0.24
		proc.emission_ring_radius = ring_radius
		proc.emission_ring_inner_radius = ring_radius * 0.35
		proc.radial_velocity_min = 3.2
		proc.radial_velocity_max = 8.4
	elif box_extents.length_squared() > 0.001:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proc.emission_box_extents = box_extents
	else:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		proc.emission_sphere_radius = 0.36
	proc.direction = dir_local.normalized() if dir_local.length_squared() > 0.001 else Vector3.UP
	proc.spread = spread
	proc.initial_velocity_min = vel_min
	proc.initial_velocity_max = vel_max
	proc.gravity = Vector3(0.0, -9.8, 0.0)
	proc.damping_min = 2.4
	proc.damping_max = 4.6
	proc.scale_min = scale_min
	proc.scale_max = scale_max
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.16, 0.68, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.80, 1.0),
		Color(1.0, 0.72, 0.24, 0.98),
		Color(0.96, 0.32, 0.05, 0.84),
		Color(0.42, 0.06, 0.01, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	proc.color_ramp = ramp
	gp.process_material = proc
	gp.draw_pass_1 = _ember_quad
	gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	gp.position = local_pos
	root.add_child(gp)
	gp.restart()
	gp.emitting = true

static func _spawn_weld_sparks_burst(root: Node3D, local_pos: Vector3, dir_local: Vector3, amount: int,
		life := 1.15, vel_min := 5.8, vel_max := 14.5, spread := 58.0, scale_min := 0.70, scale_max := 1.40,
		box_extents: Vector3 = Vector3.ZERO, ring_radius := 0.0) -> void:
	var gp := GPUParticles3D.new()
	gp.emitting = false
	gp.local_coords = false
	gp.amount = clampi(amount, 8, 72)
	gp.lifetime = life
	gp.one_shot = true
	gp.explosiveness = 0.92
	gp.randomness = 0.44
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	if ring_radius > 0.05:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		proc.emission_ring_axis = Vector3.UP
		proc.emission_ring_height = 0.22
		proc.emission_ring_radius = ring_radius
		proc.emission_ring_inner_radius = ring_radius * 0.35
		proc.radial_velocity_min = 4.6
		proc.radial_velocity_max = 11.2
	elif box_extents.length_squared() > 0.001:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proc.emission_box_extents = box_extents
	else:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		proc.emission_sphere_radius = 0.32
	proc.direction = dir_local.normalized() if dir_local.length_squared() > 0.001 else Vector3.UP
	proc.spread = spread
	proc.initial_velocity_min = vel_min
	proc.initial_velocity_max = vel_max
	proc.gravity = Vector3(0.0, -15.6, 0.0)
	proc.damping_min = 2.8
	proc.damping_max = 5.4
	proc.scale_min = scale_min
	proc.scale_max = scale_max
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.14, 0.58, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.99, 0.94, 1.0),
		Color(0.74, 0.92, 1.0, 0.96),
		Color(0.24, 0.68, 1.0, 0.72),
		Color(0.06, 0.32, 0.84, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	proc.color_ramp = ramp
	gp.process_material = proc
	gp.draw_pass_1 = _weld_quad
	gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	gp.position = local_pos
	root.add_child(gp)
	gp.restart()
	gp.emitting = true

static func _spawn_lightning_directional_burst(root: Node3D, local_pos: Vector3, scale_w: float, scale_l: float, dur := 0.34) -> void:
	var b_mat := ShaderMaterial.new()
	b_mat.shader = SHADER_PIERCE_LIGHTNING
	b_mat.set_shader_parameter("shader_role", 1)
	b_mat.set_shader_parameter("burst_tex", VFX.get_sword_pierce_burst_texture())
	b_mat.set_shader_parameter("pierce_noise_tex", VFX.get_lightning_slash_jitter_texture())
	b_mat.set_shader_parameter("blackbody_lut", VFX.get_lightning_slash_lut())
	b_mat.set_shader_parameter("core_hdr", 1.82)
	b_mat.set_shader_parameter("burst_intensity", 1.92)
	b_mat.set_shader_parameter("depth_softness", 0.22)
	b_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	b_mat.set_shader_parameter("dissolve_progress", 0.0)
	b_mat.render_priority = 5

	var pivot := Node3D.new()
	pivot.position = local_pos
	root.add_child(pivot)
	var b_mesh := _get_burst_cross_mesh()
	for i in range(2):
		var mi := MeshInstance3D.new()
		mi.mesh = b_mesh
		mi.material_override = b_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i == 1:
			mi.rotation = Vector3(0.0, 0.0, PI * 0.25)
			mi.scale = Vector3(0.86, 0.86, 0.90)
		pivot.add_child(mi)

	var tw := pivot.create_tween()
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(pivot):
			return
		var u := clampf(el / dur, 0.0, 1.0)
		var ease_u := 1.0 - pow(1.0 - u, 2.8)
		var cw := lerpf(scale_w * 0.55, scale_w * 1.22, ease_u)
		var cl := lerpf(scale_l * 0.55, scale_l * 1.26, ease_u)
		pivot.scale = Vector3(cw, cw, cl)
		b_mat.set_shader_parameter("dissolve_progress", pow(u, 1.12))
		b_mat.set_shader_parameter("burst_intensity", 1.38 + 0.72 * _eval_lightning_strobe(u))
	, 0.0, dur, dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(pivot):
			pivot.visible = false)

static func _spawn_linear_fissure_strip(root: Node3D, local_pos: Vector3, width_m: float, length_m: float,
		is_fire: bool, reveal_dur: float, total_dur: float, tile_u := 2.4) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_LINEAR_FISSURE
	mat.set_shader_parameter("element_mode", 0 if is_fire else 1)
	if is_fire:
		mat.set_shader_parameter("cracks_tex", VFX.get_slam_ground_cracks_texture())
		mat.set_shader_parameter("noise_tex", VFX.get_fire_slash_erosion_texture())
		mat.set_shader_parameter("color_lut", VFX.get_fire_slash_blackbody_lut())
		mat.set_shader_parameter("luma_floor", 0.042)
		mat.set_shader_parameter("core_hdr", 1.98)
	else:
		mat.set_shader_parameter("cracks_tex", VFX.get_slam_lightning_ground_arcs_texture())
		mat.set_shader_parameter("char_cracks_tex", VFX.get_slam_ground_cracks_texture())
		mat.set_shader_parameter("noise_tex", VFX.get_lightning_slash_jitter_texture())
		mat.set_shader_parameter("color_lut", VFX.get_lightning_slash_lut())
		mat.set_shader_parameter("luma_floor", 0.036)
		mat.set_shader_parameter("core_hdr", 1.88)
		mat.set_shader_parameter("char_opacity", 0.44)
	mat.set_shader_parameter("tile_u", tile_u)
	mat.set_shader_parameter("reveal_progress", 0.0)
	mat.set_shader_parameter("cool_progress", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("flash_pulse", 1.0)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	mat.set_shader_parameter("depth_softness", 0.24)
	mat.render_priority = 2

	var mi := MeshInstance3D.new()
	mi.mesh = _get_linear_strip_mesh()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = local_pos
	mi.scale = Vector3(width_m, 1.0, length_m)
	root.add_child(mi)

	var tw := mi.create_tween()
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(mi):
			return
		var rev := clampf(el / maxf(reveal_dur, 0.02), 0.0, 1.0)
		mat.set_shader_parameter("reveal_progress", rev)
		if is_fire:
			var cool := clampf((el - 0.30) / maxf(total_dur - 0.30, 0.1), 0.0, 1.0)
			var diss := clampf((el - total_dur * 0.52) / maxf(total_dur * 0.48, 0.1), 0.0, 1.0)
			mat.set_shader_parameter("cool_progress", cool)
			mat.set_shader_parameter("dissolve_progress", diss)
		else:
			var arc_dur := minf(total_dur * 0.72, 0.95)
			var cool := clampf(el / maxf(arc_dur, 0.12), 0.0, 1.0)
			var diss := clampf((el - total_dur * 0.45) / maxf(total_dur * 0.55, 0.1), 0.0, 1.0)
			mat.set_shader_parameter("cool_progress", cool)
			mat.set_shader_parameter("dissolve_progress", diss)
			mat.set_shader_parameter("flash_pulse", _eval_lightning_strobe(cool))
	, 0.0, total_dur, total_dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mi):
			mi.visible = false)

# ==============================================================================
# 槽位 1：霸王突冲（删除僵硬前浮光，改为贴地高速冲锋动态反馈 + 末端统一厚重宽幅爆发）
# ==============================================================================

static func spawn_charge_drag_tick(parent: Node, origin: Vector3, forward: Vector3,
		element_type: StringName, blade_tip_world: Vector3 = Vector3.INF) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	if element_type == &"ink":
		# 霸王突冲沿途：严禁身前浮空放静止十字/伞光；冲锋沿途刀锋甩出动态黑墨与飞白丝、脚下卷起贴地窄长浓墨尘烟与重墨点
		var fwd_k := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_k.is_zero_approx():
			fwd_k = Vector3.FORWARD
		var yaw_k := atan2(-fwd_k.x, -fwd_k.z)
		var root_k := Node3D.new()
		root_k.name = "ZanbatoChargeTickInk"
		_attach_global(parent, root_k, Transform3D(Basis(Vector3.UP, yaw_k), origin))
		var drop_pt := blade_tip_world if blade_tip_world.is_finite() else (origin + Vector3(0.0, 0.65, 0.0))
		VFX.spawn_ink_droplets_burst(root_k, drop_pt, (-fwd_k * 0.72 + Vector3.UP * 0.35).normalized(), 3, 1.12, 42.0, 2.4, 5.4, 0.94)
		VFX.spawn_ink_linear_streak(root_k, origin - fwd_k * 0.65, fwd_k, 1.90, 0.80, 1.45, {"container_life": INK_CONTAINER_SAFE_LIFE})
		VFX.spawn_ink_mist_burst(root_k, origin, 2, 1.38, 0.45, 0.88)
		_schedule_free(parent, root_k, INK_CONTAINER_SAFE_LIFE)
		return root_k
	if element_type == &"ice":
		var fwd_i := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_i.is_zero_approx():
			fwd_i = Vector3.FORWARD
		var yaw_i := atan2(-fwd_i.x, -fwd_i.z)
		var root_i := Node3D.new()
		root_i.name = "ZanbatoChargeTickIce"
		_attach_global(parent, root_i, Transform3D(Basis(Vector3.UP, yaw_i), origin))

		var tip_local_i := Vector3(0.0, 0.65, 0.15)
		if blade_tip_world.is_finite():
			tip_local_i = root_i.to_local(blade_tip_world)

		# 严禁身前浮空十字/伞状光效：仅保留刀锋动态寒霜微光、贴地冷白寒雾、向后甩出暗炭碎石/碎冰碴、沿路径短暂生长即碎的斜向小冰刺
		_spawn_ice_mist_burst(root_i, Vector3(0.0, 0.18, 0.25), Vector3(0.0, -0.22, 0.78), 7, 1.48, 0.8, 2.2, 68.0, 0.88, 1.48, Vector3(0.65, 0.10, 0.28))
		_spawn_ice_shards_burst(root_i, Vector3(0.0, 0.12, 0.20), Vector3(0.0, 0.45, 0.85), 8, 1.38, 3.6, 8.6, 52.0, 0.78, 1.42, Vector3(0.55, 0.08, 0.22))
		_spawn_ice_flakes_burst(root_i, tip_local_i, Vector3(0.0, 0.22, 0.92), 5, 0.55, 1.4, 3.8, 42.0, 0.55, 0.95)
		_spawn_charred_rocks(root_i, Vector3(0.0, 0.10, 0.22), Vector3(0.0, 0.74, 0.60), 6, 1.34, 58.0, 3.2, 7.0, 0.76, Vector3(0.55, 0.06, 0.20))

		# 沿路径贴地短暂生长即碎的斜向小冰刺（向后倾斜）
		var spike_pos := origin - fwd_i * 0.25 + Vector3(randf_range(-0.24, 0.24), 0.0, randf_range(-0.18, 0.18))
		var sp_sc := randf_range(0.52, 0.76)
		VFX.spawn_ice_spike_cluster(parent, spike_pos, -fwd_i, Vector3(sp_sc, sp_sc * randf_range(0.92, 1.25), sp_sc), 0.05, 0.12, 0.22, 0.0, false)

		_schedule_free(parent, root_i, ICE_CONTAINER_SAFE_LIFE)
		return root_i

	var is_fire := (element_type == &"fire")
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var root := Node3D.new()
	root.name = "ZanbatoChargeTickFire" if is_fire else "ZanbatoChargeTickLightning"
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), origin))

	var tip_local := Vector3(0.0, 0.65, 0.15)
	if blade_tip_world.is_finite():
		tip_local = root.to_local(blade_tip_world)

	if is_fire:
		# 脚下向后甩出的暗炭碎石、滚涌暗烟与灼热火星 + 刀锋动态流动火星微光
		_spawn_dark_smoke_burst(root, Vector3(0.0, 0.16, 0.25), Vector3(0.0, 0.35, 0.78), 7, 1.38, 1.4, 3.2, 68.0, 0.78, 1.32, Vector3(0.70, 0.12, 0.28))
		_spawn_fire_embers_burst(root, Vector3(0.0, 0.10, 0.20), Vector3(0.0, 0.42, 0.85), 6, 0.90, 3.4, 8.2, 46.0, 0.68, 1.24, Vector3(0.55, 0.06, 0.22))
		_spawn_fire_embers_burst(root, tip_local, Vector3(0.0, 0.28, 0.92), 3, 0.40, 1.8, 4.6, 38.0, 0.55, 0.95)
		_spawn_charred_rocks(root, Vector3(0.0, 0.10, 0.22), Vector3(0.0, 0.76, 0.60), 6, 1.28, 58.0, 3.2, 7.0, 0.76, Vector3(0.55, 0.06, 0.20))
	else:
		# 雷：去暗烟！脚下贴地短促分叉电丝 + 焊花 + 暗炭碎石 + 刀锋动态电焊花微光
		for side: float in [-1.0, 1.0]:
			var arc_mat := _make_lightning_slash_mat(1.78, 0.42, 1.45, 0.18)
			var arc_mi := MeshInstance3D.new()
			arc_mi.mesh = _get_linear_strip_mesh()
			arc_mi.material_override = arc_mat
			arc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ang_deg: float = side * randf_range(34.0, 62.0)
			arc_mi.position = Vector3(side * 0.22, 0.06, 0.14)
			arc_mi.rotation = Vector3(0.0, deg_to_rad(ang_deg), 0.0)
			arc_mi.scale = Vector3(0.72, 1.0, randf_range(1.45, 2.25))
			root.add_child(arc_mi)
			var dur := 0.26
			var tw := arc_mi.create_tween()
			tw.tween_method(func(el: float) -> void:
				if not is_instance_valid(arc_mi):
					return
				var u := clampf(el / dur, 0.0, 1.0)
				arc_mat.set_shader_parameter("sweep_head", clampf(u * 2.5, 0.16, 1.10))
				arc_mat.set_shader_parameter("dissolve_progress", smoothstep(0.30, 1.0, u))
			, 0.0, dur, dur)
			tw.tween_callback(func() -> void:
				if is_instance_valid(arc_mi):
					arc_mi.visible = false)
		_spawn_weld_sparks_burst(root, Vector3(0.0, 0.12, 0.20), Vector3(0.0, 0.45, 0.80), 8, 0.62, 4.8, 11.0, 66.0, 0.68, 1.22, Vector3(0.50, 0.06, 0.20))
		_spawn_weld_sparks_burst(root, tip_local, Vector3(0.0, 0.25, 0.94), 4, 0.32, 2.4, 6.2, 42.0, 0.56, 0.96)
		_spawn_charred_rocks(root, Vector3(0.0, 0.10, 0.22), Vector3(0.0, 0.74, 0.60), 6, 1.22, 58.0, 3.2, 7.2, 0.74, Vector3(0.55, 0.06, 0.20))

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

static func spawn_charge_cleave_finish(parent: Node, origin: Vector3, forward: Vector3, element_type: StringName) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	if element_type == &"ink":
		# 霸王突冲末端重斩：厚重满幅黑白墨巨弧 + 10 滴重墨点 + 6 块沾墨暗碎石 + 4 团淡墨烟
		var fwd_k := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_k.is_zero_approx():
			fwd_k = Vector3.FORWARD
		var yaw_k := atan2(-fwd_k.x, -fwd_k.z)
		var root_k := Node3D.new()
		root_k.name = "ZanbatoChargeCleaveInk"
		_attach_global(parent, root_k, Transform3D(Basis(Vector3.UP, yaw_k), origin))

		var slash_local_k := Vector3(0.0, 1.02, -0.35)
		_add_heavy_ink_arc(
			root_k, slash_local_k, Vector3(0.0, deg_to_rad(-4.0), deg_to_rad(14.0)),
			205.0, 0.35, 3.15, 0.60,
			0.78, 0.14, 0.09,
			Vector3(0.0, 0.0, -0.45), -14.0, 0.94, 1.08, 1.38, 1.0, 0.16
		)
		VFX.spawn_ink_droplets_burst(root_k, origin + fwd_k * 1.15 + Vector3.UP * 0.92, (fwd_k * 0.85 + Vector3.UP * 0.36).normalized(), 10, 1.15, 44.0, 4.2, 8.8, 1.08)
		VFX.spawn_ink_rocks_burst(root_k, origin + fwd_k * 1.45, 6, 1.44, 0.85, 4.4, 9.0)
		VFX.spawn_ink_mist_burst(root_k, origin + fwd_k * 1.45, 4, 1.50, 1.10, 1.08)

		var light_k := OmniLight3D.new()
		light_k.shadow_enabled = false
		light_k.light_color = Color(0.86, 0.90, 0.96)
		light_k.light_energy = 1.05
		light_k.omni_range = 3.2
		light_k.omni_attenuation = 1.85
		light_k.position = slash_local_k + Vector3(0.0, 0.15, -1.4)
		root_k.add_child(light_k)
		var ltw_k := light_k.create_tween()
		ltw_k.tween_property(light_k, "light_energy", 0.0, 0.56).set_ease(Tween.EASE_OUT)
		ltw_k.tween_callback(light_k.queue_free)

		_schedule_free(parent, root_k, INK_CONTAINER_SAFE_LIFE)
		return root_k
	if element_type == &"ice":
		var fwd_i := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_i.is_zero_approx():
			fwd_i = Vector3.FORWARD
		var yaw_i := atan2(-fwd_i.x, -fwd_i.z)
		var root_i := Node3D.new()
		root_i.name = "ZanbatoChargeCleaveIce"
		_attach_global(parent, root_i, Transform3D(Basis(Vector3.UP, yaw_i), origin))

		var slash_local_i := Vector3(0.0, 1.02, -0.35)
		# 厚重宽幅、内外统一的 vfx_ice_slash_wave 巨弧收尾（对齐原版正前方居中位置，消除偏左；定格 0.16s 后大块剥落）
		_add_heavy_ice_arc(
			root_i, slash_local_i, Vector3(0.0, deg_to_rad(-4.0), deg_to_rad(14.0)),
			205.0, 0.35, 3.15, 0.58,
			0.82, 0.15, 0.16,
			Vector3(0.0, 0.0, -0.45), -14.0, 0.94, 1.08, 1.56, 1.0, 0.16
		)
		_spawn_ice_shards_burst(root_i, slash_local_i + Vector3(0.0, -0.10, -0.85), Vector3(0.0, 0.28, -0.95), 32, 1.62, 5.8, 14.5, 48.0, 0.95, 1.85, Vector3(1.10, 0.35, 0.50))
		_spawn_ice_flakes_burst(root_i, slash_local_i + Vector3(0.0, 0.0, -0.95), Vector3(0.0, 0.24, -0.90), 22, 1.56, 2.6, 7.2, 58.0, 0.85, 1.48, Vector3(1.10, 0.35, 0.50))
		_spawn_ice_mist_burst(root_i, Vector3(0.0, 0.28, -1.60), Vector3(0.0, -0.25, -0.85), 22, 1.72, 1.2, 3.4, 65.0, 1.15, 1.95, Vector3(1.40, 0.24, 0.90))
		_spawn_charred_rocks(root_i, Vector3(0.0, 0.16, -1.55), Vector3(0.0, 0.62, -0.78), 22, 1.62, 52.0, 5.0, 11.8, 1.12, Vector3(1.15, 0.14, 0.70))

		var light_i := OmniLight3D.new()
		light_i.shadow_enabled = false
		light_i.light_color = Color(0.62, 0.96, 0.94)
		light_i.light_energy = 4.2
		light_i.omni_range = 8.6
		light_i.position = slash_local_i + Vector3(0.0, 0.15, -1.4)
		root_i.add_child(light_i)
		var ltw_i := light_i.create_tween()
		ltw_i.tween_property(light_i, "light_energy", 0.0, 0.72).set_ease(Tween.EASE_OUT)
		ltw_i.tween_callback(light_i.queue_free)

		_schedule_free(parent, root_i, ICE_CONTAINER_SAFE_LIFE)
		return root_i

	var is_fire := (element_type == &"fire")
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	var root := Node3D.new()
	root.name = "ZanbatoChargeCleaveFire" if is_fire else "ZanbatoChargeCleaveLightning"
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), origin))

	var slash_local := Vector3(0.0, 1.02, 0.05)

	# 统一全径向宽幅重斩巨弧：贴刀挥出（缩短前飞位移）、Y 预偏 +36° 令最亮弧头居中正前方
	_add_heavy_element_arc(
		root, is_fire, slash_local, Vector3(0.0, deg_to_rad(36.0), deg_to_rad(14.0)),
		205.0, 0.35, 3.15, 0.56 if is_fire else 0.50,
		0.78 if is_fire else 0.45, 0.14 if is_fire else 0.11,
		Vector3(0.0, 0.0, -0.45), -12.0, 0.94, 1.08, 1.60 if is_fire else 1.48, 1.0, 0.16
	)

	if is_fire:
		# 向前飞溅的一蓬拉丝火星 + 狭长焦痕 + 厚实暗烟 + 暗炭碎石（绝无圆形火壁）
		_spawn_linear_fissure_strip(root, Vector3(0.0, 0.04, 0.45), 1.65, 4.4, true, 0.16, 1.65, 2.0)
		_spawn_fire_embers_burst(root, slash_local + Vector3(0.0, -0.10, -0.85), Vector3(0.0, 0.24, -0.96), 22, 1.40, 6.4, 15.8, 36.0, 0.88, 1.55, Vector3(1.05, 0.35, 0.45))
		_spawn_dark_smoke_burst(root, Vector3(0.0, 0.26, -1.65), Vector3(0.0, 0.42, -0.85), 22, 1.68, 1.6, 4.4, 62.0, 1.00, 1.72, Vector3(1.40, 0.24, 0.90))
		_spawn_charred_rocks(root, Vector3(0.0, 0.16, -1.55), Vector3(0.0, 0.62, -0.78), 24, 1.60, 52.0, 5.0, 11.8, 1.12, Vector3(1.15, 0.14, 0.70))

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(1.0, 0.45, 0.09)
		light.light_energy = 5.8
		light.omni_range = 8.8
		light.position = slash_local + Vector3(0.0, 0.15, -1.4)
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_property(light, "light_energy", 0.0, 0.68).set_ease(Tween.EASE_OUT)
		ltw.tween_callback(light.queue_free)
	else:
		# 撞停定向冷白 burst 电爆 + 密集金属焊花 + 暗炭碎石（绝不劈天雷）
		_spawn_lightning_directional_burst(root, slash_local + Vector3(0.0, 0.0, -1.30), 3.15, 3.95, 0.34)
		_spawn_weld_sparks_burst(root, slash_local + Vector3(0.0, -0.08, -1.05), Vector3(0.0, 0.25, -0.95), 26, 1.22, 7.0, 16.8, 48.0, 0.80, 1.44, Vector3(1.00, 0.35, 0.45))
		_spawn_charred_rocks(root, Vector3(0.0, 0.16, -1.55), Vector3(0.0, 0.66, -0.75), 22, 1.45, 54.0, 5.0, 11.6, 1.08, Vector3(1.10, 0.14, 0.65))

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(0.56, 0.86, 1.0)
		light.light_energy = 7.4
		light.omni_range = 9.6
		light.position = slash_local + Vector3(0.0, 0.15, -1.4)
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_property(light, "light_energy", 0.0, 0.34).set_ease(Tween.EASE_OUT)
		ltw.tween_callback(light.queue_free)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

# ==============================================================================
# 槽位 3：断浪横扫（360° 全径向满幅厚重横扫，从刀身连贯铺展至最大攻击半径）
# ==============================================================================

static func spawn_whirl_charge_gather(parent: Node, origin: Vector3, forward: Vector3,
		element_type: StringName, duration := 0.40) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	if element_type == &"ink":
		var fwd_k := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_k.is_zero_approx():
			fwd_k = Vector3.FORWARD
		var yaw_k := atan2(-fwd_k.x, -fwd_k.z)
		var root_k := Node3D.new()
		root_k.name = "ZanbatoWhirlGatherInk"
		_attach_global(parent, root_k, Transform3D(Basis(Vector3.UP, yaw_k), origin))
		VFX.spawn_ink_droplets_burst(root_k, origin + Vector3.UP * 0.45, Vector3.UP, 6, 0.78, 85.0, 1.4, 3.6, 0.88, 1.4)
		VFX.spawn_ink_mist_burst(root_k, origin, 3, 1.05, 1.6, 0.92)
		var light_k := OmniLight3D.new()
		light_k.shadow_enabled = false
		light_k.light_color = Color(0.86, 0.90, 0.96)
		light_k.light_energy = 0.75
		light_k.omni_range = 2.6
		light_k.omni_attenuation = 1.85
		light_k.position = Vector3(0.0, 1.0, 0.0)
		root_k.add_child(light_k)
		var tw_k := light_k.create_tween()
		tw_k.tween_property(light_k, "light_energy", 0.0, duration).set_ease(Tween.EASE_OUT)
		tw_k.tween_callback(light_k.queue_free)
		_schedule_free(parent, root_k, INK_CONTAINER_SAFE_LIFE)
		return root_k
	if element_type == &"ice":
		var fwd_i := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_i.is_zero_approx():
			fwd_i = Vector3.FORWARD
		var yaw_i := atan2(-fwd_i.x, -fwd_i.z)
		var root_i := Node3D.new()
		root_i.name = "ZanbatoWhirlGatherIce"
		_attach_global(parent, root_i, Transform3D(Basis(Vector3.UP, yaw_i), origin))

		_spawn_ice_mist_burst(root_i, Vector3(0.0, 0.24, 0.0), Vector3(0.0, -0.25, 0.0), 14, 1.10, 0.5, 1.6, 85.0, 0.90, 1.48, Vector3.ZERO, 2.2)
		_spawn_ice_shards_burst(root_i, Vector3(0.0, 0.45, 0.0), Vector3.UP, 14, 0.85, 1.4, 4.2, 110.0, 0.65, 1.18, Vector3.ZERO, 1.8)

		var light_i := OmniLight3D.new()
		light_i.shadow_enabled = false
		light_i.light_color = Color(0.62, 0.96, 0.94)
		light_i.light_energy = 2.8
		light_i.omni_range = 6.2
		light_i.position = Vector3(0.0, 1.0, 0.0)
		root_i.add_child(light_i)
		var tw_i := light_i.create_tween()
		tw_i.tween_property(light_i, "light_energy", 0.0, duration).set_ease(Tween.EASE_OUT)
		tw_i.tween_callback(light_i.queue_free)

		_schedule_free(parent, root_i, ICE_CONTAINER_SAFE_LIFE)
		return root_i

	var is_fire := (element_type == &"fire")
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	var root := Node3D.new()
	root.name = "ZanbatoWhirlGatherFire" if is_fire else "ZanbatoWhirlGatherLightning"
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), origin))

	if is_fire:
		_spawn_dark_smoke_burst(root, Vector3(0.0, 0.22, 0.0), Vector3.UP, 14, 0.95, 0.6, 2.0, 85.0, 0.78, 1.32, Vector3.ZERO, 2.2)
		_spawn_fire_embers_burst(root, Vector3(0.0, 0.35, 0.0), Vector3.UP, 10, 0.65, 1.4, 4.4, 90.0, 0.68, 1.20, Vector3.ZERO, 1.8)
	else:
		_spawn_weld_sparks_burst(root, Vector3(0.0, 0.55, 0.0), Vector3.UP, 12, 0.46, 2.6, 6.6, 110.0, 0.68, 1.18, Vector3.ZERO, 1.6)

	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(1.0, 0.46, 0.10) if is_fire else Color(0.55, 0.85, 1.0)
	light.light_energy = 3.4 if is_fire else 4.5
	light.omni_range = 6.2
	light.position = Vector3(0.0, 1.0, 0.0)
	root.add_child(light)
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, duration).set_ease(Tween.EASE_OUT)
	tw.tween_callback(light.queue_free)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

static func spawn_whirl_cleave_element(parent: Node, origin: Vector3, forward: Vector3,
		element_type: StringName, sweep_radius := 4.6) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	if element_type == &"ink":
		# 断浪横扫：对标视觉参考图！满幅宽厚、内外一体的双层漆黑浓墨 + 宣白飞白巨弧横扫 + 14 滴黑墨 + 5 团贴地淡墨烟
		var fwd_k := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_k.is_zero_approx():
			fwd_k = Vector3.FORWARD
		var yaw_k := atan2(-fwd_k.x, -fwd_k.z)
		var root_k := Node3D.new()
		root_k.name = "ZanbatoWhirlInk"
		_attach_global(parent, root_k, Transform3D(Basis(Vector3.UP, yaw_k), origin))

		var center_k := Vector3(0.0, 1.00, 0.0)
		var outer_rk := sweep_radius * 1.04
		_add_heavy_ink_arc(
			root_k, center_k, Vector3(0.0, deg_to_rad(25.0), deg_to_rad(5.0)),
			348.0, 0.46, outer_rk, 0.68,
			0.80, 0.18, 0.10,
			Vector3.ZERO, -30.0, 0.94, 1.06, 1.45, 1.0, 0.24
		)
		VFX.spawn_ink_droplets_burst(root_k, origin + Vector3.UP * 0.55, Vector3.UP, 14, 1.24, 84.0, 4.4, 9.4, 1.12, sweep_radius * 0.72)
		VFX.spawn_ink_mist_burst(root_k, origin, 5, 1.55, sweep_radius * 0.74, 1.14)

		var light_k := OmniLight3D.new()
		light_k.shadow_enabled = false
		light_k.light_color = Color(0.86, 0.90, 0.96)
		light_k.light_energy = 1.10
		light_k.omni_range = 3.6
		light_k.omni_attenuation = 1.85
		light_k.position = center_k + Vector3(0.0, 0.25, 0.0)
		root_k.add_child(light_k)
		var ltw_k := light_k.create_tween()
		ltw_k.tween_property(light_k, "light_energy", 0.0, 0.62).set_ease(Tween.EASE_OUT)
		ltw_k.tween_callback(light_k.queue_free)

		_schedule_free(parent, root_k, INK_CONTAINER_SAFE_LIFE)
		return root_k
	if element_type == &"ice":
		var fwd_i := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_i.is_zero_approx():
			fwd_i = Vector3.FORWARD
		var yaw_i := atan2(-fwd_i.x, -fwd_i.z)
		var root_i := Node3D.new()
		root_i.name = "ZanbatoWhirlIce"
		_attach_global(parent, root_i, Transform3D(Basis(Vector3.UP, yaw_i), origin))

		var center_i := Vector3(0.0, 1.00, 0.0)
		var outer_ri := sweep_radius * 1.04
		# 满幅加宽加厚的双层连续 vfx_ice_slash_wave 巨型冰弧，峰值定格 0.15s 后大块剥落脆裂
		_add_heavy_ice_arc(
			root_i, center_i, Vector3(0.0, deg_to_rad(25.0), deg_to_rad(5.0)),
			348.0, 0.46, outer_ri, 0.66,
			0.90, 0.20, 0.15,
			Vector3.ZERO, -30.0, 0.94, 1.06, 1.66, 1.0, 0.24
		)

		# 扫过弧缘顺势迸出少量瞬结 3D 小冰棱（6 簇错落点缀，非 360° 封闭冰墙）
		for si in range(6):
			var ang := deg_to_rad(-135.0 + float(si) * 54.0 + randf_range(-8.0, 8.0))
			var rad_l := Vector3(sin(ang), 0.0, -cos(ang))
			var rad_w := Basis(Vector3.UP, yaw_i) * rad_l
			var sp_pt := origin + rad_w * (sweep_radius * randf_range(0.84, 0.96))
			var sc := randf_range(0.68, 0.96)
			VFX.spawn_ice_spike_cluster(parent, sp_pt, rad_w, Vector3(sc, sc * randf_range(0.95, 1.28), sc), 0.06, 0.15, 0.28, 0.04 + float(si) * 0.025, true)

		# 大撮重型碎冰碴 + 带霜暗碎石 + 下沉寒雾 + 片状雪屑
		_spawn_ice_shards_burst(root_i, Vector3(0.0, 0.52, 0.0), Vector3(0.0, 0.35, 0.0), 42, 1.68, 4.6, 12.2, 130.0, 1.05, 2.05, Vector3.ZERO, sweep_radius * 0.76)
		_spawn_ice_flakes_burst(root_i, Vector3(0.0, 0.55, 0.0), Vector3(0.0, 0.28, 0.0), 28, 1.60, 2.4, 6.8, 140.0, 0.85, 1.50, Vector3.ZERO, sweep_radius * 0.78)
		_spawn_ice_mist_burst(root_i, Vector3(0.0, 0.28, 0.0), Vector3(0.0, -0.32, 0.0), 28, 1.76, 1.0, 2.8, 95.0, 1.18, 1.98, Vector3.ZERO, sweep_radius * 0.78)
		_spawn_charred_rocks(root_i, Vector3(0.0, 0.16, 0.0), Vector3.UP, 28, 1.64, 125.0, 4.8, 11.4, 1.20, Vector3(1.9, 0.10, 1.9))

		var light_i := OmniLight3D.new()
		light_i.shadow_enabled = false
		light_i.light_color = Color(0.62, 0.96, 0.94)
		light_i.light_energy = 4.6
		light_i.omni_range = 10.6
		light_i.position = center_i + Vector3(0.0, 0.25, 0.0)
		root_i.add_child(light_i)
		var ltw_i := light_i.create_tween()
		ltw_i.tween_property(light_i, "light_energy", 0.0, 0.82).set_ease(Tween.EASE_OUT)
		ltw_i.tween_callback(light_i.queue_free)

		_schedule_free(parent, root_i, ICE_CONTAINER_SAFE_LIFE)
		return root_i

	var is_fire := (element_type == &"fire")
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	var root := Node3D.new()
	root.name = "ZanbatoWhirlFire" if is_fire else "ZanbatoWhirlLightning"
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), origin))

	var center := Vector3(0.0, 1.00, 0.0)
	var outer_r := sweep_radius * 1.04

	# 单圈全幅 348° 厚重巨弧：相对上版顺时针向右旋转 90°（base_rot_y = +25° 微旋至 -5°），厚重弧腹居中正前方（-Z）、缺口落于正后方
	_add_heavy_element_arc(
		root, is_fire, center, Vector3(0.0, deg_to_rad(25.0), deg_to_rad(5.0)),
		348.0, 0.46, outer_r, 0.66 if is_fire else 0.58,
		0.88 if is_fire else 0.48, 0.20 if is_fire else 0.14,
		Vector3.ZERO, -30.0, 0.94, 1.06, 1.72 if is_fire else 1.56, 1.0, 0.24
	)

	if is_fire:
		_spawn_dark_smoke_burst(root, Vector3(0.0, 0.26, 0.0), Vector3(0.0, 0.45, 0.0), 30, 1.74, 1.1, 3.0, 95.0, 1.08, 1.85, Vector3.ZERO, sweep_radius * 0.78)
		_spawn_fire_embers_burst(root, Vector3(0.0, 0.42, 0.0), Vector3(0.0, 0.35, 0.0), 26, 1.42, 3.8, 10.2, 120.0, 0.84, 1.52, Vector3.ZERO, sweep_radius * 0.72)
		_spawn_charred_rocks(root, Vector3(0.0, 0.16, 0.0), Vector3.UP, 30, 1.64, 125.0, 4.8, 11.4, 1.22, Vector3(1.9, 0.10, 1.9))

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(1.0, 0.44, 0.08)
		light.light_energy = 6.2
		light.omni_range = 10.8
		light.position = center + Vector3(0.0, 0.25, 0.0)
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_property(light, "light_energy", 0.0, 0.84).set_ease(Tween.EASE_OUT)
		ltw.tween_callback(light.queue_free)
	else:
		# 横扫后沿弧线留下一段高频微闪的碎裂残电丝（1.26s 余韵）
		var res_mat := _make_lightning_slash_mat(1.64, 0.30, 2.2, 0.24)
		res_mat.set_shader_parameter("sweep_head", 1.08)
		res_mat.set_shader_parameter("dissolve_progress", 0.32)
		var res_mi := MeshInstance3D.new()
		res_mi.mesh = _get_heavy_3d_arc_mesh(322.0, outer_r * 0.56, outer_r * 1.00, 0.30, -1.0)
		res_mi.material_override = res_mat
		res_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		res_mi.position = center + Vector3(0.0, -0.08, 0.0)
		res_mi.rotation = Vector3(0.0, deg_to_rad(10.0), deg_to_rad(3.0))
		root.add_child(res_mi)

		var res_dur := 1.26
		var rtw := res_mi.create_tween()
		rtw.tween_method(func(el: float) -> void:
			if not is_instance_valid(res_mi):
				return
			var u := clampf(el / res_dur, 0.0, 1.0)
			var strobe := _eval_lightning_strobe(fmod(u * 2.2, 1.0))
			res_mat.set_shader_parameter("dissolve_progress", lerpf(0.32, 1.0, pow(u, 0.85)))
			res_mat.set_shader_parameter("core_hdr", 1.24 + 0.48 * strobe * (1.0 - u * 0.55))
		, 0.0, res_dur, res_dur)
		rtw.tween_callback(func() -> void:
			if is_instance_valid(res_mi):
				res_mi.visible = false)

		_spawn_weld_sparks_burst(root, Vector3(0.0, 0.55, 0.0), Vector3(0.0, 0.32, 0.0), 30, 1.32, 6.2, 15.8, 140.0, 0.80, 1.44, Vector3.ZERO, sweep_radius * 0.74)
		_spawn_charred_rocks(root, Vector3(0.0, 0.16, 0.0), Vector3.UP, 28, 1.50, 125.0, 5.0, 11.6, 1.18, Vector3(1.9, 0.10, 1.9))

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(0.56, 0.86, 1.0)
		light.light_energy = 7.8
		light.omni_range = 11.2
		light.position = center + Vector3(0.0, 0.25, 0.0)
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_property(light, "light_energy", 0.0, 0.38).set_ease(Tween.EASE_OUT)
		ltw.tween_callback(light.queue_free)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

# ==============================================================================
# 槽位 4：断空霸斩（1:1 保留竖向重劈 + 横向大刀光，双巨弧统一厚重爆发 + 前向直线裂隙/奔雷电沟）
# ==============================================================================

static func spawn_sky_breaker_takeoff_element(parent: Node, origin: Vector3, forward: Vector3,
		element_type: StringName) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	if element_type == &"ink":
		var fwd_k := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_k.is_zero_approx():
			fwd_k = Vector3.FORWARD
		var yaw_k := atan2(-fwd_k.x, -fwd_k.z)
		var root_k := Node3D.new()
		root_k.name = "ZanbatoSkyTakeoffInk"
		_attach_global(parent, root_k, Transform3D(Basis(Vector3.UP, yaw_k), origin))
		VFX.spawn_ink_droplets_burst(root_k, origin + Vector3.UP * 0.24, Vector3.UP, 6, 1.15, 65.0, 3.0, 6.8, 0.96, 0.9)
		VFX.spawn_ink_rocks_burst(root_k, origin, 4, 1.18, 0.65, 3.2, 6.8)
		VFX.spawn_ink_mist_burst(root_k, origin, 3, 1.28, 1.0, 0.92)
		var light_k := OmniLight3D.new()
		light_k.shadow_enabled = false
		light_k.light_color = Color(0.86, 0.90, 0.96)
		light_k.light_energy = 0.80
		light_k.omni_range = 2.6
		light_k.omni_attenuation = 1.85
		light_k.position = Vector3(0.0, 0.65, 0.0)
		root_k.add_child(light_k)
		var tw_k := light_k.create_tween()
		tw_k.tween_property(light_k, "light_energy", 0.0, 0.32).set_ease(Tween.EASE_OUT)
		tw_k.tween_callback(light_k.queue_free)
		_schedule_free(parent, root_k, INK_CONTAINER_SAFE_LIFE)
		return root_k
	if element_type == &"ice":
		var fwd_i := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_i.is_zero_approx():
			fwd_i = Vector3.FORWARD
		var yaw_i := atan2(-fwd_i.x, -fwd_i.z)
		var root_i := Node3D.new()
		root_i.name = "ZanbatoSkyTakeoffIce"
		_attach_global(parent, root_i, Transform3D(Basis(Vector3.UP, yaw_i), origin))

		_spawn_ice_mist_burst(root_i, Vector3(0.0, 0.22, 0.0), Vector3(0.0, -0.25, 0.0), 14, 1.40, 1.0, 2.8, 76.0, 0.96, 1.58, Vector3.ZERO, 1.4)
		_spawn_ice_shards_burst(root_i, Vector3(0.0, 0.24, 0.0), Vector3.UP, 16, 1.32, 3.6, 8.8, 68.0, 0.80, 1.45, Vector3.ZERO, 1.1)
		_spawn_charred_rocks(root_i, Vector3(0.0, 0.14, 0.0), Vector3.UP, 12, 1.25, 62.0, 3.6, 8.2, 0.85)

		var light_i := OmniLight3D.new()
		light_i.shadow_enabled = false
		light_i.light_color = Color(0.62, 0.96, 0.94)
		light_i.light_energy = 3.4
		light_i.omni_range = 6.8
		light_i.position = Vector3(0.0, 0.65, 0.0)
		root_i.add_child(light_i)
		var tw_i := light_i.create_tween()
		tw_i.tween_property(light_i, "light_energy", 0.0, 0.38).set_ease(Tween.EASE_OUT)
		tw_i.tween_callback(light_i.queue_free)

		_schedule_free(parent, root_i, ICE_CONTAINER_SAFE_LIFE)
		return root_i

	var is_fire := (element_type == &"fire")
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	var root := Node3D.new()
	root.name = "ZanbatoSkyTakeoffFire" if is_fire else "ZanbatoSkyTakeoffLightning"
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), origin))

	if is_fire:
		_spawn_dark_smoke_burst(root, Vector3(0.0, 0.20, 0.0), Vector3.UP, 14, 1.35, 1.4, 3.6, 76.0, 0.88, 1.45, Vector3.ZERO, 1.4)
		_spawn_fire_embers_burst(root, Vector3(0.0, 0.22, 0.0), Vector3.UP, 12, 1.00, 3.4, 8.8, 68.0, 0.72, 1.28, Vector3.ZERO, 1.1)
		_spawn_charred_rocks(root, Vector3(0.0, 0.14, 0.0), Vector3.UP, 12, 1.25, 62.0, 3.6, 8.2, 0.85)
	else:
		_spawn_weld_sparks_burst(root, Vector3(0.0, 0.24, 0.0), Vector3.UP, 14, 0.72, 5.2, 12.2, 74.0, 0.70, 1.24, Vector3.ZERO, 1.2)
		_spawn_charred_rocks(root, Vector3(0.0, 0.14, 0.0), Vector3.UP, 12, 1.20, 62.0, 3.8, 8.6, 0.85)

	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(1.0, 0.46, 0.10) if is_fire else Color(0.56, 0.86, 1.0)
	light.light_energy = 4.2 if is_fire else 5.6
	light.omni_range = 6.8
	light.position = Vector3(0.0, 0.65, 0.0)
	root.add_child(light)
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.36 if is_fire else 0.24).set_ease(Tween.EASE_OUT)
	tw.tween_callback(light.queue_free)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

static func spawn_sky_breaker_charge_element(parent: Node, origin: Vector3, element_type: StringName) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	if element_type == &"ink":
		# 断空霸斩腾空蓄力：取消头顶掉落墨滴粒子，改为脚下浮现旋转水墨太极圆盘
		var root_k := Node3D.new()
		root_k.name = "ZanbatoSkyChargeInk"
		_attach_global(parent, root_k, Transform3D(Basis.IDENTITY, origin))

		var taiji_mat := ShaderMaterial.new()
		taiji_mat.shader = SHADER_INK_TAIJI_DISC
		taiji_mat.set_shader_parameter("brush_noise_tex", VFX.get_ink_brush_noise_texture())
		taiji_mat.set_shader_parameter("erosion_noise_tex", VFX.get_fire_slash_erosion_texture())
		taiji_mat.set_shader_parameter("reveal_progress", 0.0)
		taiji_mat.set_shader_parameter("dissolve_progress", 0.0)
		taiji_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		taiji_mat.set_shader_parameter("depth_softness", 0.16)
		taiji_mat.render_priority = 3

		var taiji_plane := PlaneMesh.new()
		taiji_plane.size = Vector2(3.6, 3.6)
		var taiji_mi := MeshInstance3D.new()
		taiji_mi.name = "InkTaijiDiscMesh"
		taiji_mi.mesh = taiji_plane
		taiji_mi.material_override = taiji_mat
		taiji_mi.position = Vector3(0.0, 0.04, 0.0)
		taiji_mi.scale = Vector3.ONE * 0.35
		taiji_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_k.add_child(taiji_mi)

		var light_k := OmniLight3D.new()
		light_k.shadow_enabled = false
		light_k.light_color = Color(0.86, 0.90, 0.96)
		light_k.light_energy = 0.82
		light_k.omni_range = 3.2
		light_k.omni_attenuation = 1.85
		light_k.position = Vector3(0.0, 0.35, 0.0)
		root_k.add_child(light_k)

		var disc_dur := 1.24
		var base_rot_y := randf_range(0.0, TAU)
		var tw_k := root_k.create_tween()
		tw_k.tween_method(func(el: float) -> void:
			if not is_instance_valid(root_k):
				return
			var rev_u := clampf(el / 0.15, 0.0, 1.0)
			var rev_ease := 1.0 - pow(1.0 - rev_u, 2.4)
			taiji_mat.set_shader_parameter("reveal_progress", rev_u)
			var diss_u := clampf((el - 0.94) / 0.30, 0.0, 1.0)
			taiji_mat.set_shader_parameter("dissolve_progress", diss_u)
			if is_instance_valid(taiji_mi):
				taiji_mi.scale = Vector3.ONE * lerpf(0.35, 1.0, rev_ease)
				taiji_mi.rotation.y = base_rot_y + el * deg_to_rad(72.0)
			if is_instance_valid(light_k):
				light_k.light_energy = 0.82 * (1.0 - clampf((el - 0.80) / 0.44, 0.0, 1.0))
		, 0.0, disc_dur, disc_dur)
		tw_k.tween_callback(func() -> void:
			if is_instance_valid(taiji_mi):
				taiji_mi.visible = false
			if is_instance_valid(light_k):
				light_k.visible = false)

		_schedule_free(parent, root_k, INK_CONTAINER_SAFE_LIFE)
		return root_k
	if element_type == &"ice":
		var root_i := Node3D.new()
		root_i.name = "ZanbatoSkyChargeIce"
		_attach_global(parent, root_i, Transform3D(Basis.IDENTITY, origin))

		var blade_pt_i := Vector3(0.0, 2.15, 0.0)
		_spawn_ice_mist_burst(root_i, blade_pt_i, Vector3(0.0, -0.35, 0.0), 12, 1.15, 0.5, 1.8, 95.0, 0.88, 1.42)
		_spawn_ice_shards_burst(root_i, blade_pt_i, Vector3.UP, 18, 0.95, 1.6, 5.2, 135.0, 0.72, 1.28)
		_spawn_ice_flakes_burst(root_i, blade_pt_i, Vector3.UP, 16, 1.05, 1.2, 4.0, 145.0, 0.78, 1.32)

		var light_i := OmniLight3D.new()
		light_i.shadow_enabled = false
		light_i.light_color = Color(0.62, 0.96, 0.94)
		light_i.light_energy = 3.8
		light_i.omni_range = 7.4
		light_i.position = blade_pt_i
		root_i.add_child(light_i)
		var ltw_i := light_i.create_tween()
		ltw_i.tween_property(light_i, "light_energy", 0.0, 0.82).set_ease(Tween.EASE_OUT)
		ltw_i.tween_callback(light_i.queue_free)

		_schedule_free(parent, root_i, ICE_CONTAINER_SAFE_LIFE)
		return root_i

	var is_fire := (element_type == &"fire")

	var root := Node3D.new()
	root.name = "ZanbatoSkyChargeFire" if is_fire else "ZanbatoSkyChargeLightning"
	_attach_global(parent, root, Transform3D(Basis.IDENTITY, origin))

	var blade_pt := Vector3(0.0, 2.15, 0.0)
	if is_fire:
		_spawn_dark_smoke_burst(root, blade_pt, Vector3.UP, 14, 1.15, 0.8, 2.4, 95.0, 0.85, 1.42)
		_spawn_fire_embers_burst(root, blade_pt, Vector3.UP, 16, 0.90, 1.8, 5.6, 125.0, 0.78, 1.34)
	else:
		for i in range(3):
			var mat := _make_lightning_slash_mat(1.78, 0.40, 1.7, 0.20)
			var mi := MeshInstance3D.new()
			mi.mesh = _get_heavy_3d_arc_mesh(155.0, 0.38, 1.42, 0.26, -1.0 if i % 2 == 0 else 1.0)
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = blade_pt
			mi.rotation = Vector3(deg_to_rad(30.0 * float(i) - 30.0), float(i) * 2.1, deg_to_rad(45.0 * float(i)))
			root.add_child(mi)
			var dur := 0.72
			var tw := mi.create_tween()
			tw.tween_method(func(el: float) -> void:
				if not is_instance_valid(mi):
					return
				var u := clampf(el / dur, 0.0, 1.0)
				mi.rotation.y += 0.14
				mat.set_shader_parameter("sweep_head", clampf(el / 0.14, 0.2, 1.08))
				mat.set_shader_parameter("dissolve_progress", smoothstep(0.55, 1.0, u))
				mat.set_shader_parameter("core_hdr", 1.35 + 0.52 * _eval_lightning_strobe(u))
			, 0.0, dur, dur)
			tw.tween_callback(func() -> void:
				if is_instance_valid(mi):
					mi.visible = false)
		_spawn_weld_sparks_burst(root, blade_pt, Vector3.UP, 16, 0.80, 2.8, 7.8, 150.0, 0.72, 1.22)

	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(1.0, 0.48, 0.12) if is_fire else Color(0.58, 0.88, 1.0)
	light.light_energy = 4.6 if is_fire else 6.2
	light.omni_range = 7.4
	light.position = blade_pt
	root.add_child(light)
	var ltw := light.create_tween()
	ltw.tween_property(light, "light_energy", 0.0, 0.85 if is_fire else 0.70).set_ease(Tween.EASE_OUT)
	ltw.tween_callback(light.queue_free)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

static func spawn_sky_breaker_cleave_element(parent: Node, origin: Vector3, forward: Vector3,
		element_type: StringName) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	if element_type == &"ink":
		# 断空霸斩：1:1 完整保留横向大斩 + 竖向重劈两道满幅厚重水墨巨弧（绝不漏删横斩）
		# 纵劈触地沿正前方狭长直线劈出一条前向浓墨飞白墨沟（裁剪泼墨图 + 噪点软边零方框、绝不缩小消失）+ 前溅重墨滴 14 滴 + 暗碎石 7 块 + 贴地淡墨烟 5 团
		var fwd_k := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_k.is_zero_approx():
			fwd_k = Vector3.FORWARD
		var yaw_k := atan2(-fwd_k.x, -fwd_k.z)

		var root_k := Node3D.new()
		root_k.name = "ZanbatoSkyCleaveInk"
		_attach_global(parent, root_k, Transform3D(Basis(Vector3.UP, yaw_k), origin))

		# 1) 竖向重劈满幅厚重水墨巨弧
		_add_heavy_ink_arc(
			root_k, Vector3(0.0, 1.98, -1.55), Vector3(0.0, 0.0, deg_to_rad(88.0)),
			186.0, 0.52, 4.25, 0.68,
			0.80, 0.14, 0.10,
			Vector3(0.0, -0.30, -5.8), 0.0, 0.96, 1.34, 1.42
		)
		# 2) 1:1 完整保留横向大斩（左右镜像双弧，绝不漏删横斩）
		_add_heavy_ink_arc(
			root_k, Vector3(0.0, 0.44, -2.55), Vector3(0.0, deg_to_rad(20.0), deg_to_rad(3.0)),
			196.0, 0.56, 4.15, 0.54,
			0.78, 0.15, 0.10,
			Vector3(0.0, 0.0, -3.8), 0.0, 0.92, 1.30, 1.44, 1.0, 0.18
		)
		_add_heavy_ink_arc(
			root_k, Vector3(0.0, 0.48, -2.55), Vector3(0.0, deg_to_rad(-20.0), deg_to_rad(-3.0)),
			196.0, 0.62, 4.10, 0.50,
			0.78, 0.15, 0.10,
			Vector3(0.0, 0.0, -3.8), 0.0, 0.92, 1.30, 1.48, -1.0, 0.18
		)

		# 3) 正前方狭长直线浓墨飞白墨沟（裁剪泼墨图 + 噪点软边零方框，全程锁死 scale = 1.0，禁 360° 泼墨与天降墨柱）
		VFX.spawn_ink_linear_streak(root_k, origin + fwd_k * 0.85, fwd_k, 9.6, 2.20, 1.62, {"container_life": INK_CONTAINER_SAFE_LIFE})

		# 4) 前溅重墨滴（14 滴，12~16 滴）+ 沾墨暗岩碎石（7 块，6~8 块）+ 低矮淡墨烟（5 团）
		VFX.spawn_ink_droplets_burst(root_k, origin + fwd_k * 4.2 + Vector3.UP * 0.35, (fwd_k * 0.72 + Vector3.UP * 0.55).normalized(), 14, 1.24, 56.0, 4.4, 9.8, 1.14)
		VFX.spawn_ink_rocks_burst(root_k, origin + fwd_k * 4.6, 7, 1.50, 1.20, 4.6, 10.2)
		VFX.spawn_ink_mist_burst(root_k, origin + fwd_k * 4.6, 5, 1.56, 1.85, 1.18)

		var light_k := OmniLight3D.new()
		light_k.shadow_enabled = false
		light_k.light_color = Color(0.86, 0.90, 0.96)
		light_k.light_energy = 1.15
		light_k.omni_range = 3.8
		light_k.omni_attenuation = 1.85
		light_k.position = Vector3(0.0, 1.35, -4.4)
		root_k.add_child(light_k)
		var ltw_k := light_k.create_tween()
		ltw_k.tween_property(light_k, "light_energy", 0.0, 0.70).set_ease(Tween.EASE_OUT)
		ltw_k.tween_callback(light_k.queue_free)

		_schedule_free(parent, root_k, INK_CONTAINER_SAFE_LIFE)
		return root_k
	if element_type == &"ice":
		var fwd_i := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd_i.is_zero_approx():
			fwd_i = Vector3.FORWARD
		var yaw_i := atan2(-fwd_i.x, -fwd_i.z)
		var right_i := fwd_i.cross(Vector3.UP).normalized()

		var root_i := Node3D.new()
		root_i.name = "ZanbatoSkyCleaveIce"
		_attach_global(parent, root_i, Transform3D(Basis(Vector3.UP, yaw_i), origin))

		# 1) 1:1 保留竖向重劈巨弧（满幅宽厚统一材质 vfx_ice_slash_wave，定格 0.16s 后大块剥落）
		_add_heavy_ice_arc(
			root_i, Vector3(0.0, 1.98, -1.55), Vector3(0.0, 0.0, deg_to_rad(88.0)),
			186.0, 0.52, 4.25, 0.66,
			0.92, 0.15, 0.16,
			Vector3(0.0, -0.30, -5.8), 0.0, 0.96, 1.34, 1.62
		)

		# 2) 1:1 完整保留横向大刀光（左右镜像对扫，确保以正前方竖劈中轴居中对称，严禁漏删横斩）
		_add_heavy_ice_arc(
			root_i, Vector3(0.0, 0.44, -2.55), Vector3(0.0, deg_to_rad(20.0), deg_to_rad(3.0)),
			196.0, 0.56, 4.15, 0.52,
			0.86, 0.16, 0.16,
			Vector3(0.0, 0.0, -3.8), 0.0, 0.92, 1.30, 1.66, 1.0, 0.18
		)
		_add_heavy_ice_arc(
			root_i, Vector3(0.0, 0.48, -2.55), Vector3(0.0, deg_to_rad(-20.0), deg_to_rad(-3.0)),
			196.0, 0.62, 4.10, 0.48,
			0.86, 0.16, 0.16,
			Vector3(0.0, 0.0, -3.8), 0.0, 0.92, 1.30, 1.70, -1.0, 0.18
		)

		# 3) 纵劈触地沿正前方狭长直线劈出前向冰封裂沟（裁剪 tex_slam_ice_frost_cracks_gray.png，零方框，余韵 1.78s）
		_spawn_ice_linear_fissure_strip(root_i, Vector3(0.0, 0.045, -0.85), 2.50, 9.8, 0.20, 1.78, 2.8)

		# 4) 沿正前方由近及远窜起一排 3D 锯齿冰刺（严禁 360° 圆形冰墙或天降冰柱，定格 0.17s 后整体脆裂）
		for si in range(7):
			var dist_z := 1.65 + float(si) * 1.15
			var lat := randf_range(-0.32, 0.32)
			var sp_world := origin + fwd_i * dist_z + right_i * lat
			var height_t := lerpf(1.45, 0.95, float(si) / 6.0)
			var width_t := lerpf(1.12, 0.78, float(si) / 6.0)
			VFX.spawn_ice_spike_cluster(parent, sp_world, fwd_i, Vector3(width_t, height_t * randf_range(0.92, 1.18), width_t), 0.065, 0.17, 0.34, float(si) * 0.022, true)

		# 5) 沿线重型碎冰碴 + 雪屑 + 厚实低沉冷白寒雾 + 两侧掀飞暗炭碎石 + 轻柔青白光
		_spawn_ice_shards_burst(root_i, Vector3(0.0, 0.32, -5.0), Vector3(0.0, 0.78, -0.45), 42, 1.70, 4.8, 13.5, 68.0, 1.05, 2.05, Vector3(1.15, 0.22, 4.4))
		_spawn_ice_flakes_burst(root_i, Vector3(0.0, 0.42, -5.0), Vector3(0.0, 0.65, -0.35), 28, 1.62, 2.2, 6.8, 76.0, 0.85, 1.52, Vector3(1.15, 0.24, 4.4))
		_spawn_ice_mist_burst(root_i, Vector3(0.0, 0.30, -5.2), Vector3(0.0, -0.32, -0.35), 34, 1.78, 1.0, 3.0, 68.0, 1.18, 2.05, Vector3(1.25, 0.22, 4.4))
		_spawn_charred_rocks(root_i, Vector3(-0.75, 0.18, -5.0), Vector3(-0.68, 0.72, -0.15), 20, 1.68, 48.0, 5.2, 12.2, 1.28, Vector3(0.35, 0.10, 4.2))
		_spawn_charred_rocks(root_i, Vector3(0.75, 0.18, -5.0), Vector3(0.68, 0.72, -0.15), 20, 1.68, 48.0, 5.2, 12.2, 1.28, Vector3(0.35, 0.10, 4.2))

		var light_i := OmniLight3D.new()
		light_i.shadow_enabled = false
		light_i.light_color = Color(0.62, 0.96, 0.94)
		light_i.light_energy = 5.0
		light_i.omni_range = 12.4
		light_i.position = Vector3(0.0, 1.35, -4.4)
		root_i.add_child(light_i)
		var ltw_i := light_i.create_tween()
		ltw_i.tween_property(light_i, "light_energy", 0.0, 0.96).set_ease(Tween.EASE_OUT)
		ltw_i.tween_callback(light_i.queue_free)

		_schedule_free(parent, root_i, ICE_CONTAINER_SAFE_LIFE)
		return root_i

	var is_fire := (element_type == &"fire")
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	var root := Node3D.new()
	root.name = "ZanbatoSkyCleaveFire" if is_fire else "ZanbatoSkyCleaveLightning"
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), origin))

	# 1) 竖向重劈巨弧（全径向宽幅，inner_r = 0.52m -> outer_r = 4.25m，与原 &"none" 竖劈 1:1 对齐并大幅加厚）
	_add_heavy_element_arc(
		root, is_fire, Vector3(0.0, 1.98, -1.55), Vector3(0.0, 0.0, deg_to_rad(88.0)),
		186.0, 0.52, 4.25, 0.66 if is_fire else 0.58,
		0.88 if is_fire else 0.48, 0.15 if is_fire else 0.11,
		Vector3(0.0, -0.30, -5.8), 0.0, 0.96, 1.34, 1.65 if is_fire else 1.50
	)

	# 2) 完整恢复原 &"none" 贴地横向大刀光：左右镜像对扫（+1.0 与 -1.0 各预偏 ±20°），确保以正前方竖劈中轴 100% 左右居中对称
	_add_heavy_element_arc(
		root, is_fire, Vector3(0.0, 0.44, -2.55), Vector3(0.0, deg_to_rad(20.0), deg_to_rad(3.0)),
		196.0, 0.56, 4.15, 0.50 if is_fire else 0.44,
		0.82 if is_fire else 0.46, 0.16 if is_fire else 0.12,
		Vector3(0.0, 0.0, -3.8), 0.0, 0.92, 1.30, 1.70 if is_fire else 1.54, 1.0, 0.18
	)
	_add_heavy_element_arc(
		root, is_fire, Vector3(0.0, 0.48, -2.55), Vector3(0.0, deg_to_rad(-20.0), deg_to_rad(-3.0)),
		196.0, 0.62, 4.10, 0.46 if is_fire else 0.40,
		0.82 if is_fire else 0.46, 0.16 if is_fire else 0.12,
		Vector3(0.0, 0.0, -3.8), 0.0, 0.92, 1.30, 1.74 if is_fire else 1.58, -1.0, 0.18
	)

	if is_fire:
		# 3) 沿正前方劈出狭长直线熔岩焦裂带（2.50m x 9.8m 严格定向直线，余韵 1.78s）
		_spawn_linear_fissure_strip(root, Vector3(0.0, 0.045, -0.85), 2.50, 9.8, true, 0.24, 1.78, 3.0)

		# 4) 沿线翻腾的短促火舌
		var tongue_mesh := _get_fire_tongue_mesh()
		for i in range(4):
			var seg_z := -1.4 - float(i) * 2.15
			var delay_s := float(i) * 0.045
			var t_mat := _make_fire_slash_mat(1.94, 0.48, 1.85, 0.30)
			var t_mi := MeshInstance3D.new()
			t_mi.mesh = tongue_mesh
			t_mi.material_override = t_mat
			t_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			t_mi.position = Vector3(randf_range(-0.18, 0.18), 0.02, seg_z)
			t_mi.scale = Vector3(1.22, lerpf(1.80, 1.20, float(i) / 3.0), 2.50)
			t_mi.visible = false
			root.add_child(t_mi)
			var t_dur := 0.76
			var ttw := t_mi.create_tween()
			if delay_s > 0.001:
				ttw.tween_interval(delay_s)
			ttw.tween_callback(func() -> void:
				if is_instance_valid(t_mi):
					t_mi.visible = true)
			ttw.tween_method(func(el: float) -> void:
				if not is_instance_valid(t_mi):
					return
				var u := clampf(el / t_dur, 0.0, 1.0)
				t_mat.set_shader_parameter("sweep_head", clampf(el / 0.16, 0.14, 1.08))
				t_mat.set_shader_parameter("dissolve_progress", smoothstep(0.26, 1.0, u))
			, 0.0, t_dur, t_dur)
			ttw.tween_callback(func() -> void:
				if is_instance_valid(t_mi):
					t_mi.visible = false)

		# 5) 沿线浓厚暗烟 + 沉重火星 + 两侧掀飞暗炭碎石 + 强暖橙动态光
		_spawn_dark_smoke_burst(root, Vector3(0.0, 0.30, -5.2), Vector3(0.0, 0.85, -0.35), 38, 1.78, 1.4, 3.8, 65.0, 1.08, 1.88, Vector3(1.25, 0.22, 4.4))
		_spawn_fire_embers_burst(root, Vector3(0.0, 0.28, -5.0), Vector3(0.0, 0.78, -0.45), 28, 1.48, 4.6, 13.0, 68.0, 0.86, 1.54, Vector3(1.15, 0.20, 4.4))
		_spawn_charred_rocks(root, Vector3(-0.75, 0.18, -5.0), Vector3(-0.68, 0.72, -0.15), 22, 1.68, 48.0, 5.2, 12.2, 1.30, Vector3(0.35, 0.10, 4.2))
		_spawn_charred_rocks(root, Vector3(0.75, 0.18, -5.0), Vector3(0.68, 0.72, -0.15), 22, 1.68, 48.0, 5.2, 12.2, 1.30, Vector3(0.35, 0.10, 4.2))

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(1.0, 0.44, 0.08)
		light.light_energy = 7.2
		light.omni_range = 12.8
		light.position = Vector3(0.0, 1.35, -4.4)
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_property(light, "light_energy", 0.0, 1.05).set_ease(Tween.EASE_OUT)
		ltw.tween_callback(light.queue_free)
	else:
		# 3) 刀锋触地沿正前方高速窜出狭长定向奔雷电沟（2.40m x 9.8m，余韵 1.44s，严禁圆形雷网或满天落雷）
		_spawn_linear_fissure_strip(root, Vector3(0.0, 0.048, -0.85), 2.40, 9.8, false, 0.10, 1.44, 3.2)

		# 4) 命中点强定向冷白 burst 爆闪 + 沿电沟残留高频脆闪残电丝
		_spawn_lightning_directional_burst(root, Vector3(0.0, 0.88, -2.25), 3.65, 4.60, 0.36)
		var res_mat := _make_lightning_slash_mat(1.66, 0.32, 2.4, 0.22)
		var res_mi := MeshInstance3D.new()
		res_mi.mesh = _get_linear_strip_mesh()
		res_mi.material_override = res_mat
		res_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		res_mi.position = Vector3(0.0, 0.24, -0.95)
		res_mi.scale = Vector3(1.65, 1.0, 9.4)
		root.add_child(res_mi)
		var res_dur := 1.22
		var rtw := res_mi.create_tween()
		rtw.tween_method(func(el: float) -> void:
			if not is_instance_valid(res_mi):
				return
			var u := clampf(el / res_dur, 0.0, 1.0)
			res_mat.set_shader_parameter("sweep_head", clampf(el / 0.10, 0.15, 1.08))
			res_mat.set_shader_parameter("dissolve_progress", lerpf(0.24, 1.0, pow(u, 0.82)))
			res_mat.set_shader_parameter("core_hdr", 1.24 + 0.50 * _eval_lightning_strobe(fmod(u * 2.4, 1.0)))
		, 0.0, res_dur, res_dur)
		rtw.tween_callback(func() -> void:
			if is_instance_valid(res_mi):
				res_mi.visible = false)

		# 5) 两侧掀飞暗炭碎石 + 大面积飞溅金属焊花 + 短促高能冷白动态光（无暗烟）
		_spawn_weld_sparks_burst(root, Vector3(0.0, 0.36, -4.8), Vector3(0.0, 0.65, -0.55), 32, 1.34, 6.6, 16.8, 76.0, 0.82, 1.46, Vector3(1.15, 0.22, 4.4))
		_spawn_charred_rocks(root, Vector3(-0.72, 0.18, -4.8), Vector3(-0.68, 0.72, -0.15), 20, 1.50, 48.0, 5.4, 12.4, 1.26, Vector3(0.35, 0.10, 4.2))
		_spawn_charred_rocks(root, Vector3(0.72, 0.18, -4.8), Vector3(0.68, 0.72, -0.15), 20, 1.50, 48.0, 5.4, 12.4, 1.26, Vector3(0.35, 0.10, 4.2))

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(0.58, 0.88, 1.0)
		light.light_energy = 8.8
		light.omni_range = 13.2
		light.position = Vector3(0.0, 1.35, -3.4)
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_property(light, "light_energy", 1.8, 0.14).set_ease(Tween.EASE_OUT)
		ltw.tween_property(light, "light_energy", 0.0, 0.44).set_ease(Tween.EASE_OUT)
		ltw.tween_callback(light.queue_free)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

# ==============================================================================
# 斩马刀冰系专用组装辅助（严格对齐 vfx_ice_slash_wave.gdshader 固态青白冰晶范式）
# ==============================================================================

static func _make_ice_slash_mat(core_hdr := 1.08, lead_boost := 0.14, flow_tile := 1.35, depth_soft := 0.28) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_ICE_SLASH
	mat.set_shader_parameter("shader_role", 0)
	mat.set_shader_parameter("ice_arc_tex", VFX.get_ice_slash_arc_texture())
	mat.set_shader_parameter("crystal_noise_tex", VFX.get_ice_crystal_noise_texture())
	mat.set_shader_parameter("ice_lut", VFX.get_ice_slash_lut())
	mat.set_shader_parameter("flow_tile_u", clampf(flow_tile, 1.0, 1.90))
	mat.set_shader_parameter("crystal_tile_u", 1.45)
	mat.set_shader_parameter("crystal_tile_v", 0.88)
	mat.set_shader_parameter("flow_speed_a", 0.025)
	mat.set_shader_parameter("flow_speed_b", 0.04)
	mat.set_shader_parameter("refraction_strength", 0.004)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	mat.set_shader_parameter("sweep_head", 0.08)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("freeze_glint", 0.0)
	mat.set_shader_parameter("core_hdr", clampf(core_hdr, 1.00, 1.12))
	mat.set_shader_parameter("lead_edge_boost", clampf(lead_boost, 0.06, 0.24))
	mat.set_shader_parameter("depth_softness", depth_soft)
	mat.render_priority = 4
	return mat

static func _add_heavy_ice_arc(root: Node3D, local_pos: Vector3, local_rot: Vector3,
		arc_deg: float, inner_r: float, outer_r: float, stereo_h: float,
		duration: float, sweep_dur: float, freeze_hold: float = 0.16,
		travel_local: Vector3 = Vector3.ZERO, spin_y_deg: float = 0.0,
		start_scale: float = 0.94, end_scale: float = 1.12,
		flow_tile: float = 1.35, sweep_sign: float = -1.0, max_tail: float = 0.30) -> void:
	var pivot := Node3D.new()
	pivot.position = local_pos
	pivot.rotation = local_rot
	root.add_child(pivot)

	var primary_mesh := _get_heavy_3d_arc_mesh(arc_deg, inner_r, outer_r, stereo_h, sweep_sign)
	var mid_inner := lerpf(inner_r, outer_r, 0.22)
	var mid_outer := outer_r * 0.96
	var secondary_mesh := _get_heavy_3d_arc_mesh(minf(arc_deg, 335.0), mid_inner, mid_outer, stereo_h * 0.84, sweep_sign)

	var mat_a := _make_ice_slash_mat(1.15, 0.24, flow_tile, 0.30)
	var mat_b := _make_ice_slash_mat(1.12, 0.18, flow_tile * 1.15, 0.30)
	var mats: Array[ShaderMaterial] = [mat_a, mat_b]

	var mi_a := MeshInstance3D.new()
	mi_a.mesh = primary_mesh
	mi_a.material_override = mat_a
	mi_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi_a)

	var mi_b := MeshInstance3D.new()
	mi_b.mesh = secondary_mesh
	mi_b.material_override = mat_b
	mi_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi_b.position = Vector3(0.0, 0.14, 0.0)
	mi_b.rotation = Vector3(deg_to_rad(4.0), deg_to_rad(14.0), deg_to_rad(-6.0))
	pivot.add_child(mi_b)

	var base_rot_y := local_rot.y
	var hold_until := clampf(sweep_dur + freeze_hold, sweep_dur + 0.10, duration * 0.72)
	var tw := pivot.create_tween()
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(pivot):
			return
		var sweep_u := clampf(el / maxf(sweep_dur, 0.04), 0.0, 1.0)
		var ease_s := 1.0 - pow(1.0 - sweep_u, 2.2)
		var move_u := clampf(el / maxf(hold_until, 0.08), 0.0, 1.0)
		var ease_m := 1.0 - pow(1.0 - move_u, 2.2)
		pivot.position = local_pos + travel_local * ease_m
		pivot.scale = Vector3.ONE * lerpf(start_scale, end_scale, ease_m)
		if absf(spin_y_deg) > 0.1:
			pivot.rotation.y = base_rot_y + deg_to_rad(spin_y_deg * ease_m)

		var hd := lerpf(0.12, 1.08, ease_s)
		var fg := 0.0
		if el >= sweep_dur * 0.85 and el <= hold_until + 0.04:
			fg = sin(clampf((el - sweep_dur * 0.85) / maxf(hold_until - sweep_dur * 0.85 + 0.04, 0.02), 0.0, 1.0) * PI)
		var tl := 0.0
		var diss := 0.0
		if el > hold_until:
			var du := clampf((el - hold_until) / maxf(duration - hold_until, 0.05), 0.0, 1.0)
			diss = pow(du, 0.90)
			tl = lerpf(0.0, max_tail, pow(du, 1.15))
		for m in mats:
			m.set_shader_parameter("sweep_head", hd)
			m.set_shader_parameter("sweep_tail", tl)
			m.set_shader_parameter("dissolve_progress", diss)
			m.set_shader_parameter("freeze_glint", fg)
	, 0.0, duration, duration)
	tw.tween_callback(func() -> void:
		if is_instance_valid(pivot):
			pivot.visible = false)

static func _spawn_ice_linear_fissure_strip(root: Node3D, local_pos: Vector3, width_m: float, length_m: float,
		reveal_dur: float, total_dur: float, tile_u := 2.8) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_ICE_FROST_CRACKS
	mat.set_shader_parameter("crack_mode", 1)
	mat.set_shader_parameter("frost_cracks_tex", VFX.get_slam_ice_frost_cracks_texture())
	mat.set_shader_parameter("crystal_noise_tex", VFX.get_ice_crystal_noise_texture())
	mat.set_shader_parameter("ice_lut", VFX.get_ice_slash_lut())
	mat.set_shader_parameter("luma_floor", 0.050)
	mat.set_shader_parameter("tile_u", tile_u)
	mat.set_shader_parameter("reveal_progress", 0.0)
	mat.set_shader_parameter("freeze_glint", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("core_hdr", 1.13)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	mat.set_shader_parameter("depth_softness", 0.24)
	mat.render_priority = 2

	var mi := MeshInstance3D.new()
	mi.mesh = _get_linear_strip_mesh()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = local_pos
	mi.scale = Vector3(width_m, 1.0, length_m)
	root.add_child(mi)

	var tw := mi.create_tween()
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(mi):
			return
		var rev := clampf(el / maxf(reveal_dur, 0.02), 0.0, 1.0)
		var glint := sin(clampf((el - 0.08) / 0.34, 0.0, 1.0) * PI) if (el >= 0.08 and el <= 0.42) else 0.0
		var diss := clampf((el - total_dur * 0.52) / maxf(total_dur * 0.48, 0.1), 0.0, 1.0)
		mat.set_shader_parameter("reveal_progress", rev)
		mat.set_shader_parameter("freeze_glint", glint)
		mat.set_shader_parameter("dissolve_progress", pow(diss, 0.92))
	, 0.0, total_dur, total_dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mi):
			mi.visible = false)

static func _spawn_ice_shards_burst(root: Node3D, local_pos: Vector3, dir_local: Vector3, amount: int,
		life := 1.60, vel_min := 4.4, vel_max := 12.0, spread := 62.0, scale_min := 0.85, scale_max := 1.75,
		box_extents: Vector3 = Vector3.ZERO, ring_radius := 0.0) -> void:
	var gp := GPUParticles3D.new()
	gp.emitting = false
	gp.local_coords = false
	gp.amount = clampi(amount, 6, 64)
	gp.lifetime = clampf(life, 0.85, 1.80)
	gp.one_shot = true
	gp.explosiveness = 0.92
	gp.randomness = 0.44
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	if ring_radius > 0.05:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		proc.emission_ring_axis = Vector3.UP
		proc.emission_ring_height = 0.24
		proc.emission_ring_radius = ring_radius
		proc.emission_ring_inner_radius = ring_radius * 0.32
		proc.radial_velocity_min = 3.0
		proc.radial_velocity_max = 7.8
	elif box_extents.length_squared() > 0.001:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proc.emission_box_extents = box_extents
	else:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		proc.emission_sphere_radius = 0.38
	proc.direction = dir_local.normalized() if dir_local.length_squared() > 0.001 else Vector3.UP
	proc.spread = spread
	proc.initial_velocity_min = vel_min
	proc.initial_velocity_max = vel_max
	proc.gravity = Vector3(0.0, -14.5, 0.0)
	proc.damping_min = 1.6
	proc.damping_max = 3.2
	proc.particle_flag_rotate_y = true
	proc.angle_min = -180.0
	proc.angle_max = 180.0
	proc.angular_velocity_min = -440.0
	proc.angular_velocity_max = 440.0
	proc.scale_min = scale_min
	proc.scale_max = scale_max
	proc.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	proc.collision_bounce = 0.48
	proc.collision_friction = 0.22
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.14, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.95, 1.0, 1.0, 0.96),
		Color(0.71, 0.97, 0.95, 0.80),
		Color(0.55, 0.93, 0.91, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	proc.color_ramp = ramp
	gp.process_material = proc
	gp.draw_pass_1 = VFX.get_ice_shard_3d_mesh()
	gp.position = local_pos
	root.add_child(gp)
	gp.restart()
	gp.emitting = true

static func _spawn_ice_flakes_burst(root: Node3D, local_pos: Vector3, dir_local: Vector3, amount: int,
		life := 1.50, vel_min := 2.0, vel_max := 6.5, spread := 72.0, scale_min := 0.75, scale_max := 1.40,
		box_extents: Vector3 = Vector3.ZERO, ring_radius := 0.0) -> void:
	var gp := GPUParticles3D.new()
	gp.emitting = false
	gp.local_coords = false
	gp.amount = clampi(amount, 4, 48)
	gp.lifetime = clampf(life, 0.50, 1.75)
	gp.one_shot = true
	gp.explosiveness = 0.88
	gp.randomness = 0.46
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	if ring_radius > 0.05:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		proc.emission_ring_axis = Vector3.UP
		proc.emission_ring_height = 0.26
		proc.emission_ring_radius = ring_radius
		proc.emission_ring_inner_radius = ring_radius * 0.30
	elif box_extents.length_squared() > 0.001:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proc.emission_box_extents = box_extents
	else:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		proc.emission_sphere_radius = 0.34
	proc.direction = dir_local.normalized() if dir_local.length_squared() > 0.001 else Vector3.UP
	proc.spread = spread
	proc.initial_velocity_min = vel_min
	proc.initial_velocity_max = vel_max
	proc.gravity = Vector3(0.0, -1.1, 0.0)
	proc.damping_min = 1.8
	proc.damping_max = 3.4
	proc.angular_velocity_min = -180.0
	proc.angular_velocity_max = 180.0
	proc.scale_min = scale_min
	proc.scale_max = scale_max
	gp.process_material = proc
	gp.draw_pass_1 = VFX.get_ice_frost_flake_quad_mesh()
	gp.position = local_pos
	root.add_child(gp)
	gp.restart()
	gp.emitting = true

static func _spawn_ice_mist_burst(root: Node3D, local_pos: Vector3, dir_local: Vector3, amount: int,
		life := 1.72, vel_min := 0.8, vel_max := 2.8, spread := 72.0, scale_min := 0.95, scale_max := 1.85,
		box_extents: Vector3 = Vector3.ZERO, ring_radius := 0.0) -> void:
	var gp := GPUParticles3D.new()
	gp.emitting = false
	gp.local_coords = false
	gp.amount = clampi(amount, 4, 42)
	gp.lifetime = clampf(life, 0.90, 1.85)
	gp.one_shot = true
	gp.explosiveness = 0.86
	gp.randomness = 0.38
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	if ring_radius > 0.05:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		proc.emission_ring_axis = Vector3.UP
		proc.emission_ring_height = 0.25
		proc.emission_ring_radius = ring_radius
		proc.emission_ring_inner_radius = ring_radius * 0.38
		proc.radial_velocity_min = 1.1
		proc.radial_velocity_max = 2.6
	elif box_extents.length_squared() > 0.001:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proc.emission_box_extents = box_extents
	else:
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		proc.emission_sphere_radius = 0.45
	proc.direction = dir_local.normalized() if dir_local.length_squared() > 0.001 else Vector3(0.0, -0.4, 0.0)
	proc.spread = spread
	proc.initial_velocity_min = vel_min
	proc.initial_velocity_max = vel_max
	proc.gravity = Vector3(0.0, -0.48, 0.0)
	proc.damping_min = 1.4
	proc.damping_max = 2.6
	proc.angular_velocity_min = -30.0
	proc.angular_velocity_max = 30.0
	proc.angle_min = -180.0
	proc.angle_max = 180.0
	proc.scale_min = scale_min * 0.68
	proc.scale_max = scale_max * 0.68
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.20, 0.70, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.64),
		Color(1.0, 1.0, 1.0, 0.34),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	proc.color_ramp = ramp
	gp.process_material = proc
	gp.draw_pass_1 = VFX.get_ice_mist_quad_mesh()
	gp.position = local_pos
	root.add_child(gp)
	gp.restart()
	gp.emitting = true


static func _make_ink_slash_mat(layer_mode := 0, white_boost := 0.16, flow_tile := 1.35, depth_soft := 0.24, seed_val := -1.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_INK_SLASH
	mat.set_shader_parameter("shader_role", 0)
	mat.set_shader_parameter("arc_layer_mode", clampi(layer_mode, 0, 2))
	mat.set_shader_parameter("ink_arc_tex", VFX.get_ink_slash_arc_texture())
	mat.set_shader_parameter("marble_flow_tex", VFX.get_ink_marble_flow_texture())
	mat.set_shader_parameter("erosion_noise_tex", VFX.get_fire_slash_erosion_texture())
	mat.set_shader_parameter("brush_noise_tex", VFX.get_ink_brush_noise_texture())
	mat.set_shader_parameter("flow_tile_u", clampf(flow_tile, 1.00, 1.50))
	mat.set_shader_parameter("brush_tile_u", 1.20)
	mat.set_shader_parameter("brush_tile_v", 3.20)
	mat.set_shader_parameter("flow_speed_a", 0.030)
	mat.set_shader_parameter("flow_speed_b", 0.018)
	mat.set_shader_parameter("brush_wobble", 0.008)
	mat.set_shader_parameter("seed_offset", seed_val if seed_val >= 0.0 else randf_range(0.0, 56.0))
	mat.set_shader_parameter("dark_floor", 0.030)
	mat.set_shader_parameter("white_edge_boost", white_boost)
	mat.set_shader_parameter("depth_softness", depth_soft)
	mat.set_shader_parameter("sweep_head", 0.12)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.render_priority = 3 if layer_mode == 1 else 4
	return mat

static func _add_heavy_ink_arc(root: Node3D, local_pos: Vector3, local_rot: Vector3,
		arc_deg: float, inner_r: float, outer_r: float, stereo_h: float,
		duration: float, sweep_dur: float, brush_hold: float = 0.09,
		travel_local: Vector3 = Vector3.ZERO, spin_y_deg: float = 0.0,
		start_scale: float = 0.94, end_scale: float = 1.12,
		flow_tile: float = 1.35, sweep_sign: float = -1.0, max_tail: float = 0.28) -> void:
	var pivot := Node3D.new()
	pivot.position = local_pos
	pivot.rotation = local_rot
	root.add_child(pivot)

	var shared_seed := randf_range(0.0, 56.0)
	# 双层交错水墨弧（均使用同一套“外柔白水晕 -> 中烟灰 -> 内漆黑浓墨”柔和流体材质，取消纯白硬描边叠层）
	var dark_mesh := _get_heavy_3d_arc_mesh(arc_deg, maxf(inner_r * 0.90, 0.18), outer_r * 1.03, stereo_h * 1.12, sweep_sign)
	var main_mesh := _get_heavy_3d_arc_mesh(arc_deg, inner_r, outer_r, stereo_h, sweep_sign)

	var mat_dark := _make_ink_slash_mat(1, 0.14, clampf(flow_tile, 1.00, 1.50), 0.24, shared_seed)
	var mat_main := _make_ink_slash_mat(2, 0.16, clampf(flow_tile, 1.00, 1.50), 0.24, shared_seed + 0.18)
	var mats: Array[ShaderMaterial] = [mat_dark, mat_main]

	var mi_dark := MeshInstance3D.new()
	mi_dark.mesh = dark_mesh
	mi_dark.material_override = mat_dark
	mi_dark.position = Vector3(0.0, -0.025, 0.0)
	mi_dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi_dark)

	var mi_main := MeshInstance3D.new()
	mi_main.mesh = main_mesh
	mi_main.material_override = mat_main
	mi_main.position = Vector3(0.0, 0.025, 0.0)
	mi_main.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi_main)

	var base_rot_y := local_rot.y
	var hold_until := clampf(sweep_dur + brush_hold, sweep_dur + 0.06, duration * 0.64)
	var tw := pivot.create_tween()
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(pivot):
			return
		var sweep_u := clampf(el / maxf(sweep_dur, 0.04), 0.0, 1.0)
		var ease_s := 1.0 - pow(1.0 - sweep_u, 2.3)
		var move_u := clampf(el / maxf(hold_until, 0.08), 0.0, 1.0)
		var ease_m := 1.0 - pow(1.0 - move_u, 2.2)
		pivot.position = local_pos + travel_local * ease_m
		pivot.scale = Vector3.ONE * lerpf(start_scale, end_scale, ease_m)
		if absf(spin_y_deg) > 0.1:
			pivot.rotation.y = base_rot_y + deg_to_rad(spin_y_deg * ease_m)

		var hd := lerpf(0.12, 1.08, ease_s)
		var tl := 0.0
		var diss := 0.0
		if el > hold_until:
			var du := clampf((el - hold_until) / maxf(duration - hold_until, 0.05), 0.0, 1.0)
			diss = pow(du, 0.92)
			tl = lerpf(0.0, max_tail, pow(du, 1.15))
		for m in mats:
			m.set_shader_parameter("sweep_head", hd)
			m.set_shader_parameter("sweep_tail", tl)
			m.set_shader_parameter("dissolve_progress", diss)
	, 0.0, duration, duration)
	tw.tween_callback(func() -> void:
		if is_instance_valid(pivot):
			pivot.visible = false)
