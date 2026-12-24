extends RefCounted

## 唐横刀（long_blade.tres）槽位 1 / 3 / 4 专用火/雷差异化特效组装器。
## 100% 复用工程已有挥砍/穿刺母版 Shader 与黑底灰度贴图（严禁调用任何砸地火壁/圆盘裂地/天降落雷资源）：
## - 挥砍母版：vfx_fire_slash_wave.gdshader / vfx_lightning_slash_wave.gdshader
## - 穿刺/爆闪母版：vfx_sword_pierce_fire.gdshader / vfx_sword_pierce_lightning.gdshader
## 所有新建特效容器统一放宽自动销毁计时至 1.92s ~ 1.96s，防止余韵被硬截断。

const VFX := preload("res://scripts/vfx/vfx_factory.gd")

const SHADER_FIRE_SLASH := preload("res://assets/shaders/vfx_fire_slash_wave.gdshader")
const SHADER_LIGHTNING_SLASH := preload("res://assets/shaders/vfx_lightning_slash_wave.gdshader")
const SHADER_ICE_SLASH := preload("res://assets/shaders/vfx_ice_slash_wave.gdshader")
const SHADER_INK_SLASH := preload("res://assets/shaders/vfx_ink_slash_wave.gdshader")
const SHADER_PIERCE_LIGHTNING := preload("res://assets/shaders/vfx_sword_pierce_lightning.gdshader")

const CONTAINER_SAFE_LIFE := 1.95
const ICE_CONTAINER_SAFE_LIFE := 2.00
const INK_CONTAINER_SAFE_LIFE := 2.25

static var _cached_ember_quad: QuadMesh
static var _cached_smoke_quad: QuadMesh
static var _cached_weld_quad: QuadMesh
static var _cached_ground_ribbon_mesh: ArrayMesh
static var _cached_straight_bolt_mesh: ArrayMesh
static var _cached_burst_cross_mesh: ArrayMesh
static var _cached_gale_wave_3d_mesh: ArrayMesh
static var _cached_colossal_3d_mesh: ArrayMesh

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
		_fire_ember_mat.set_shader_parameter("core_hdr", 1.92)
		_fire_ember_mat.render_priority = 4
	if _fire_smoke_mat == null:
		_fire_smoke_mat = ShaderMaterial.new()
		_fire_smoke_mat.shader = SHADER_FIRE_SLASH
		_fire_smoke_mat.set_shader_parameter("shader_role", 1)
		_fire_smoke_mat.set_shader_parameter("smoke_tex", VFX.get_fire_slash_smoke_texture())
		_fire_smoke_mat.set_shader_parameter("erosion_tex", VFX.get_fire_slash_erosion_texture())
		_fire_smoke_mat.set_shader_parameter("smoke_dark_color", Color(0.075, 0.062, 0.058))
		_fire_smoke_mat.set_shader_parameter("smoke_warm_color", Color(0.25, 0.115, 0.055))
		_fire_smoke_mat.set_shader_parameter("smoke_opacity", 0.34)
		_fire_smoke_mat.set_shader_parameter("depth_softness", 0.32)
		_fire_smoke_mat.render_priority = 1
	if _lightning_weld_mat == null:
		_lightning_weld_mat = ShaderMaterial.new()
		_lightning_weld_mat.shader = SHADER_LIGHTNING_SLASH
		_lightning_weld_mat.set_shader_parameter("shader_role", 2)
		_lightning_weld_mat.set_shader_parameter("lightning_lut", VFX.get_lightning_slash_lut())
		_lightning_weld_mat.set_shader_parameter("core_hdr", 1.72)
		_lightning_weld_mat.render_priority = 4
	if _cached_ember_quad == null:
		_cached_ember_quad = QuadMesh.new()
		_cached_ember_quad.size = Vector2(0.044, 0.30)
		_cached_ember_quad.material = _fire_ember_mat
	if _cached_smoke_quad == null:
		_cached_smoke_quad = QuadMesh.new()
		_cached_smoke_quad.size = Vector2(0.88, 0.88)
		_cached_smoke_quad.material = _fire_smoke_mat
	if _cached_weld_quad == null:
		_cached_weld_quad = QuadMesh.new()
		_cached_weld_quad.size = Vector2(0.026, 0.34)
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
	var safe_delay := maxf(delay_s, 1.88)
	st.create_timer(safe_delay).timeout.connect(func() -> void:
		if is_instance_valid(node):
			node.queue_free())

static func _eval_lightning_strobe(u: float) -> float:
	var p1 := exp(-pow((u - 0.06) / 0.055, 2.0)) * 1.45
	var p2 := exp(-pow((u - 0.28) / 0.060, 2.0)) * 1.24
	var p3 := exp(-pow((u - 0.56) / 0.065, 2.0)) * 1.08
	var p4 := exp(-pow((u - 0.82) / 0.055, 2.0)) * 0.86
	return clampf(0.14 + p1 + p2 + p3 + p4, 0.10, 1.50)

static func _get_ground_ribbon_mesh() -> ArrayMesh:
	if _cached_ground_ribbon_mesh != null:
		return _cached_ground_ribbon_mesh
	# 狭长贴地灼热余焰带（沿 -Z 延展 0..1，非圆形地面圈；UV.x 沿长 0..1，UV.y 外锋 0 -> 内尾 1）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 24
	for layer_i in range(2):
		var col := Color(float(layer_i) * 0.42, float(layer_i), 0.0, 1.0 if layer_i == 0 else 0.72)
		for i in range(SEGS):
			var u0 := float(i) / float(SEGS)
			var u1 := float(i + 1) / float(SEGS)
			var z0 := -u0
			var z1 := -u1
			var env0 := pow(sin(u0 * PI), 0.52)
			var env1 := pow(sin(u1 * PI), 0.52)
			var hw0 := 0.5 * env0
			var hw1 := 0.5 * env1
			var p0_a: Vector3
			var p0_b: Vector3
			var p1_a: Vector3
			var p1_b: Vector3
			if layer_i == 0:
				# 贴地水平狭长带
				p0_a = Vector3(-hw0, 0.02, z0)
				p0_b = Vector3(hw0, 0.02, z0)
				p1_a = Vector3(-hw1, 0.02, z1)
				p1_b = Vector3(hw1, 0.02, z1)
			else:
				# 贴地微翘火舌脊面
				p0_a = Vector3(0.0, 0.01, z0)
				p0_b = Vector3(0.0, 0.34 * env0, z0)
				p1_a = Vector3(0.0, 0.01, z1)
				p1_b = Vector3(0.0, 0.34 * env1, z1)
			st.set_color(col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_a)
			st.set_color(col); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0_b)
			st.set_color(col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_b)
			st.set_color(col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_a)
			st.set_color(col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_b)
			st.set_color(col); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1_a)
	st.generate_normals()
	_cached_ground_ribbon_mesh = st.commit()
	return _cached_ground_ribbon_mesh

static func _get_straight_bolt_mesh() -> ArrayMesh:
	if _cached_straight_bolt_mesh != null:
		return _cached_straight_bolt_mesh
	# 极细笔直水平高压电丝残线（双正交交叉长带，沿 -Z 延展 0..1，UV.x 0..1，UV.y 横向 0..1）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 24
	for plane_i in range(2):
		var col := Color(float(plane_i) * 0.47, 0.0, 0.0, 1.0)
		for i in range(SEGS):
			var u0 := float(i) / float(SEGS)
			var u1 := float(i + 1) / float(SEGS)
			var z0 := -u0
			var z1 := -u1
			# 极轻微高频锯齿微颤，整体保持笔直高压电丝张力
			var j0 := sin(u0 * PI) * (0.018 * sin(u0 * 27.0) + 0.011 * cos(u0 * 43.0))
			var j1 := sin(u1 * PI) * (0.018 * sin(u1 * 27.0) + 0.011 * cos(u1 * 43.0))
			var off := Vector3(0.5, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.5, 0.0)
			var c0 := Vector3(j0, j0 * 0.55, z0)
			var c1 := Vector3(j1, j1 * 0.55, z1)
			st.set_color(col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(c0 - off)
			st.set_color(col); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(c0 + off)
			st.set_color(col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(c1 + off)
			st.set_color(col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(c0 - off)
			st.set_color(col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(c1 + off)
			st.set_color(col); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(c1 - off)
	st.generate_normals()
	_cached_straight_bolt_mesh = st.commit()
	return _cached_straight_bolt_mesh

static func _get_burst_cross_mesh() -> ArrayMesh:
	if _cached_burst_cross_mesh != null:
		return _cached_burst_cross_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for plane_i in range(2):
		var col := Color(0.12 if plane_i == 0 else 0.58, 0.0, 0.0, 1.0)
		var off := Vector3(0.50, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.50, 0.0)
		var p_b0 := Vector3(0.0, 0.0, 0.30) - off
		var p_b1 := Vector3(0.0, 0.0, 0.30) + off
		var p_f0 := Vector3(0.0, 0.0, -0.70) - off
		var p_f1 := Vector3(0.0, 0.0, -0.70) + off
		st.set_color(col); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_b0)
		st.set_color(col); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_b1)
		st.set_color(col); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_f1)
		st.set_color(col); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_b0)
		st.set_color(col); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_f1)
		st.set_color(col); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_f0)
	st.generate_normals()
	_cached_burst_cross_mesh = st.commit()
	return _cached_burst_cross_mesh

static func _get_gale_wave_3d_mesh() -> ArrayMesh:
	if _cached_gale_wave_3d_mesh != null:
		return _cached_gale_wave_3d_mesh
	# 槽位 3 飞出半月刀波 3 层立体连续弧带：
	# UV.x 沿弧长 0..1，UV.y = 0 外锋领锋线 -> 1 内尾（严格匹配 vfx_fire_slash_wave / vfx_lightning_slash_wave）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 40
	var span_rad := deg_to_rad(164.0)
	var inner_r := 0.62
	var outer_r := 1.76
	var layers := [
		{"y_out": 0.00, "y_in": 0.00, "phase": 0.00, "canted": 0.0, "weight": 1.00},
		{"y_out": 0.05, "y_in": 0.24, "phase": 0.37, "canted": 1.0, "weight": 0.78},
		{"y_out": -0.05, "y_in": -0.24, "phase": 0.71, "canted": 1.0, "weight": 0.78},
	]
	for l_cfg in layers:
		var y_out: float = float(l_cfg["y_out"])
		var y_in: float = float(l_cfg["y_in"])
		var col := Color(float(l_cfg["phase"]), float(l_cfg["canted"]), 0.0, float(l_cfg["weight"]))
		for i in range(SEGS):
			var u0 := float(i) / float(SEGS)
			var u1 := float(i + 1) / float(SEGS)
			var a0 := lerpf(-span_rad * 0.5, span_rad * 0.5, u0)
			var a1 := lerpf(-span_rad * 0.5, span_rad * 0.5, u1)
			var t0 := pow(sin(u0 * PI), 0.46)
			var t1 := pow(sin(u1 * PI), 0.46)
			var r_out0 := outer_r + 0.22 * t0
			var r_in0 := lerpf(r_out0 - 0.06, inner_r, t0)
			var r_out1 := outer_r + 0.22 * t1
			var r_in1 := lerpf(r_out1 - 0.06, inner_r, t1)
			var d0 := Vector3(sin(a0), 0.0, -cos(a0))
			var d1 := Vector3(sin(a1), 0.0, -cos(a1))

			var p0_out := d0 * r_out0 + Vector3(0.0, y_out * t0, 0.0)
			var p0_in := d0 * r_in0 + Vector3(0.0, y_in * t0, 0.0)
			var p1_out := d1 * r_out1 + Vector3(0.0, y_out * t1, 0.0)
			var p1_in := d1 * r_in1 + Vector3(0.0, y_in * t1, 0.0)

			st.set_color(col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_out)
			st.set_color(col); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0_in)
			st.set_color(col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_in)

			st.set_color(col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_out)
			st.set_color(col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_in)
			st.set_color(col); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1_out)
	st.generate_normals()
	_cached_gale_wave_3d_mesh = st.commit()
	return _cached_gale_wave_3d_mesh

static func _get_colossal_3d_mesh() -> ArrayMesh:
	if _cached_colossal_3d_mesh != null:
		return _cached_colossal_3d_mesh
	# 槽位 4 断岳·巨月 3 层立体连续巨弧（1:1 锁死原半径 8.60m、120°、z_shift = 8.60 * 0.84）
	# UV.x 由两翼向正前方中心对称映射（0.16 -> 0.90 -> 0.16），避免着色器单侧 tail_mask 吃掉左翼导致视觉偏右
	# UV.y = 0 外锋领锋线 -> 1 内尾
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 72
	var span_rad := deg_to_rad(120.0)
	const OUTER_RADIUS := 8.60
	const MID_CHORD := 1.85
	var z_shift := OUTER_RADIUS * 0.84
	var layers := [
		{"y_out": 0.00, "y_in": 0.00, "chord_m": 1.00, "phase": 0.00, "canted": 0.0, "weight": 1.00},
		{"y_out": 0.08, "y_in": 0.42, "chord_m": 0.92, "phase": 0.34, "canted": 1.0, "weight": 0.76},
		{"y_out": -0.08, "y_in": -0.36, "chord_m": 0.92, "phase": 0.68, "canted": 1.0, "weight": 0.72},
	]
	for l_cfg in layers:
		var y_out: float = float(l_cfg["y_out"])
		var y_in: float = float(l_cfg["y_in"])
		var chord_m: float = float(l_cfg["chord_m"])
		var col := Color(float(l_cfg["phase"]), float(l_cfg["canted"]), 0.0, float(l_cfg["weight"]))
		for i in range(SEGS):
			var u0 := float(i) / float(SEGS)
			var u1 := float(i + 1) / float(SEGS)
			var a0 := lerpf(-span_rad * 0.5, span_rad * 0.5, u0)
			var a1 := lerpf(-span_rad * 0.5, span_rad * 0.5, u1)
			var t0 := pow(sin(u0 * PI), 0.66)
			var t1 := pow(sin(u1 * PI), 0.66)
			var uv_x0 := lerpf(0.16, 0.90, pow(sin(u0 * PI), 0.55))
			var uv_x1 := lerpf(0.16, 0.90, pow(sin(u1 * PI), 0.55))
			var r_out0 := OUTER_RADIUS + 0.16 * t0
			var r_out1 := OUTER_RADIUS + 0.16 * t1
			var r_in0 := r_out0 - maxf(0.05, MID_CHORD * chord_m * t0)
			var r_in1 := r_out1 - maxf(0.05, MID_CHORD * chord_m * t1)
			var d0 := Vector3(sin(a0), 0.0, -cos(a0))
			var d1 := Vector3(sin(a1), 0.0, -cos(a1))

			var p0_out := Vector3(d0.x * r_out0, y_out * t0, d0.z * r_out0 + z_shift)
			var p0_in := Vector3(d0.x * r_in0, y_in * t0, d0.z * r_in0 + z_shift)
			var p1_out := Vector3(d1.x * r_out1, y_out * t1, d1.z * r_out1 + z_shift)
			var p1_in := Vector3(d1.x * r_in1, y_in * t1, d1.z * r_in1 + z_shift)

			st.set_color(col); st.set_uv(Vector2(uv_x0, 0.0)); st.add_vertex(p0_out)
			st.set_color(col); st.set_uv(Vector2(uv_x0, 1.0)); st.add_vertex(p0_in)
			st.set_color(col); st.set_uv(Vector2(uv_x1, 1.0)); st.add_vertex(p1_in)

			st.set_color(col); st.set_uv(Vector2(uv_x0, 0.0)); st.add_vertex(p0_out)
			st.set_color(col); st.set_uv(Vector2(uv_x1, 1.0)); st.add_vertex(p1_in)
			st.set_color(col); st.set_uv(Vector2(uv_x1, 0.0)); st.add_vertex(p1_out)
	st.generate_normals()
	_cached_colossal_3d_mesh = st.commit()
	return _cached_colossal_3d_mesh

static func _spawn_lightning_burst_flash(parent: Node, pos: Vector3, dir: Vector3, scale_f := 1.0, dur := 0.24) -> Node3D:
	_ensure_shared_resources()
	var fwd := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_ref := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var root := Node3D.new()
	root.name = "LongBladeLightningBurst"
	_attach_global(parent, root, Transform3D(Basis.looking_at(fwd, up_ref), pos))

	var b_mat := ShaderMaterial.new()
	b_mat.shader = SHADER_PIERCE_LIGHTNING
	b_mat.set_shader_parameter("shader_role", 1)
	b_mat.set_shader_parameter("burst_tex", VFX.get_sword_pierce_burst_texture())
	b_mat.set_shader_parameter("pierce_noise_tex", VFX.get_lightning_slash_jitter_texture())
	b_mat.set_shader_parameter("blackbody_lut", VFX.get_lightning_slash_lut())
	b_mat.set_shader_parameter("core_hdr", 1.62)
	b_mat.set_shader_parameter("burst_intensity", 1.72)
	b_mat.set_shader_parameter("depth_softness", 0.20)
	b_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	b_mat.set_shader_parameter("dissolve_progress", 0.0)
	b_mat.render_priority = 4

	var pivot := Node3D.new()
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

	var bw := 1.95 * scale_f
	var bl := 2.40 * scale_f
	var tw := pivot.create_tween()
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(pivot):
			return
		var u := clampf(el / dur, 0.0, 1.0)
		var ease_u := 1.0 - pow(1.0 - u, 2.8)
		var cw := lerpf(bw * 0.48, bw * 1.16, ease_u)
		var cl := lerpf(bl * 0.48, bl * 1.20, ease_u)
		pivot.scale = Vector3(cw, cw, cl)
		b_mat.set_shader_parameter("dissolve_progress", pow(u, 1.15))
		b_mat.set_shader_parameter("burst_intensity", 1.25 + 0.65 * _eval_lightning_strobe(u))
	, 0.0, dur, dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(pivot):
			pivot.visible = false)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

static func _spawn_ice_burst_flash(parent: Node, pos: Vector3, dir: Vector3, scale_f := 1.0, dur := 0.28) -> Node3D:
	_ensure_shared_resources()
	var fwd := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_ref := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var root := Node3D.new()
	root.name = "LongBladeIceBurst"
	_attach_global(parent, root, Transform3D(Basis.looking_at(fwd, up_ref), pos))

	var b_mat := ShaderMaterial.new()
	b_mat.shader = SHADER_ICE_SLASH
	b_mat.set_shader_parameter("shader_role", 3)
	b_mat.set_shader_parameter("burst_tex", VFX.get_sword_pierce_burst_texture())
	b_mat.set_shader_parameter("crystal_noise_tex", VFX.get_ice_crystal_noise_texture())
	b_mat.set_shader_parameter("ice_lut", VFX.get_ice_slash_lut())
	b_mat.set_shader_parameter("core_hdr", 1.12)
	b_mat.set_shader_parameter("burst_intensity", 1.05)
	b_mat.set_shader_parameter("depth_softness", 0.20)
	b_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	b_mat.set_shader_parameter("dissolve_progress", 0.0)
	b_mat.render_priority = 4

	var pivot := Node3D.new()
	root.add_child(pivot)
	var b_mesh := _get_burst_cross_mesh()
	for i in range(2):
		var mi := MeshInstance3D.new()
		mi.mesh = b_mesh
		mi.material_override = b_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i == 1:
			mi.rotation = Vector3(0.0, 0.0, PI * 0.25)
			mi.scale = Vector3(0.84, 0.84, 0.90)
		pivot.add_child(mi)

	var bw := 1.85 * scale_f
	var bl := 2.35 * scale_f
	var tw := pivot.create_tween()
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(pivot):
			return
		var u := clampf(el / dur, 0.0, 1.0)
		var ease_u := 1.0 - pow(1.0 - u, 2.6)
		var cw := lerpf(bw * 0.45, bw * 1.14, ease_u)
		var cl := lerpf(bl * 0.45, bl * 1.18, ease_u)
		pivot.scale = Vector3(cw, cw, cl)
		# 前 25% 凝滞闪寒芒，后 75% 沿晶格脆裂散开
		var diss := smoothstep(0.24, 1.0, u)
		b_mat.set_shader_parameter("dissolve_progress", diss)
	, 0.0, dur, dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(pivot):
			pivot.visible = false)

	_schedule_free(parent, root, ICE_CONTAINER_SAFE_LIFE)
	return root

static func _create_ice_shard_particles(amount: int, life_s: float, direction_v: Vector3,
		spread_deg: float, vel_min: float, vel_max: float, gravity_y: float,
		scale_min: float, scale_max: float, box_extents: Vector3 = Vector3.ZERO,
		sphere_radius: float = 0.22) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.emitting = false
	gp.local_coords = false
	gp.amount = amount
	gp.lifetime = clampf(life_s, 0.40, 1.52)
	gp.one_shot = true
	gp.explosiveness = 0.90
	gp.randomness = 0.46
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pm := ParticleProcessMaterial.new()
	if box_extents.length_squared() > 0.0001:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = box_extents
	else:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = sphere_radius
	pm.direction = direction_v.normalized() if direction_v.length_squared() > 0.0001 else Vector3.UP
	pm.spread = spread_deg
	pm.initial_velocity_min = vel_min
	pm.initial_velocity_max = vel_max
	pm.gravity = Vector3(0.0, gravity_y, 0.0)
	pm.damping_min = 1.4
	pm.damping_max = 2.8
	pm.particle_flag_rotate_y = true
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -420.0
	pm.angular_velocity_max = 420.0
	pm.scale_min = scale_min
	pm.scale_max = scale_max
	pm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	pm.collision_bounce = 0.48
	pm.collision_friction = 0.22
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.12, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.96),
		Color(0.84, 0.96, 1.0, 0.80),
		Color(0.42, 0.86, 1.0, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	gp.process_material = pm
	gp.draw_pass_1 = VFX.get_ice_shard_3d_mesh()
	return gp

static func _create_ice_mist_particles(amount: int, life_s: float, direction_v: Vector3,
		spread_deg: float, vel_min: float, vel_max: float, gravity_y: float,
		scale_min: float, scale_max: float, box_extents: Vector3 = Vector3.ZERO,
		sphere_radius: float = 0.34, radial_accel := 0.0) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.emitting = false
	gp.local_coords = false
	gp.amount = amount
	gp.lifetime = clampf(life_s, 0.45, 1.52)
	gp.one_shot = true
	gp.explosiveness = 0.78
	gp.randomness = 0.40
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pm := ParticleProcessMaterial.new()
	if box_extents.length_squared() > 0.0001:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = box_extents
	else:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = sphere_radius
	pm.direction = direction_v.normalized() if direction_v.length_squared() > 0.0001 else Vector3(0.0, -1.0, 0.0)
	pm.spread = spread_deg
	pm.initial_velocity_min = vel_min
	pm.initial_velocity_max = vel_max
	pm.gravity = Vector3(0.0, gravity_y, 0.0)
	pm.radial_accel_min = radial_accel
	pm.radial_accel_max = radial_accel
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.angular_velocity_min = -32.0
	pm.angular_velocity_max = 32.0
	pm.scale_min = scale_min * 0.68
	pm.scale_max = scale_max * 0.68
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.20, 0.68, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.66),
		Color(1.0, 1.0, 1.0, 0.36),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	gp.process_material = pm
	gp.draw_pass_1 = VFX.get_ice_mist_quad_mesh()
	return gp

static func _create_ice_flake_particles(amount: int, life_s: float, direction_v: Vector3,
		spread_deg: float, vel_min: float, vel_max: float, gravity_y: float,
		scale_min: float, scale_max: float, box_extents: Vector3 = Vector3.ZERO,
		sphere_radius: float = 0.28, radial_accel := 0.0) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.emitting = false
	gp.local_coords = false
	gp.amount = amount
	gp.lifetime = clampf(life_s, 0.45, 1.50)
	gp.one_shot = true
	gp.explosiveness = 0.84
	gp.randomness = 0.46
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pm := ParticleProcessMaterial.new()
	if box_extents.length_squared() > 0.0001:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = box_extents
	else:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = sphere_radius
	pm.direction = direction_v.normalized() if direction_v.length_squared() > 0.0001 else Vector3(0.0, 0.4, 0.0)
	pm.spread = spread_deg
	pm.initial_velocity_min = vel_min
	pm.initial_velocity_max = vel_max
	pm.gravity = Vector3(0.0, gravity_y, 0.0)
	pm.radial_accel_min = radial_accel
	pm.radial_accel_max = radial_accel
	pm.damping_min = 1.6
	pm.damping_max = 3.2
	pm.angular_velocity_min = -180.0
	pm.angular_velocity_max = 180.0
	pm.scale_min = scale_min
	pm.scale_max = scale_max
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.14, 0.76, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(0.95, 1.0, 1.0, 0.92),
		Color(0.71, 0.97, 0.95, 0.72),
		Color(0.55, 0.93, 0.91, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	gp.process_material = pm
	gp.draw_pass_1 = VFX.get_ice_frost_flake_quad_mesh()
	return gp

# ==============================================================================
# 槽位 1：居合破军（突进居合 / 拔刀闪斩）
# ==============================================================================

static func spawn_iai_charge_cue(parent: Node, hilt_pos: Vector3, dir: Vector3, element_type: StringName) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	if element_type == &"ink":
		var fwd_k := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
		var up_k := Vector3.UP if absf(fwd_k.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
		var root_k := Node3D.new()
		root_k.name = "LongBladeIaiChargeInk"
		_attach_global(parent, root_k, Transform3D(Basis.looking_at(fwd_k, up_k), hilt_pos))
		VFX.spawn_ink_mist_burst(root_k, hilt_pos - Vector3(0.0, 0.25, 0.0), 3, 0.95, 0.35, 0.72)
		VFX.spawn_ink_droplets_burst(root_k, hilt_pos, Vector3.UP, 4, 0.55, 85.0, 0.55, 1.45, 0.62)
		var light_k := OmniLight3D.new()
		light_k.shadow_enabled = false
		light_k.light_color = Color(0.86, 0.90, 0.96)
		light_k.light_energy = 0.65
		light_k.omni_range = 1.6
		light_k.omni_attenuation = 1.85
		root_k.add_child(light_k)
		var ltw_k := light_k.create_tween()
		ltw_k.tween_property(light_k, "light_energy", 0.0, 0.22).set_ease(Tween.EASE_OUT)
		ltw_k.tween_callback(func() -> void:
			if is_instance_valid(light_k):
				light_k.visible = false)
		_schedule_free(parent, root_k, INK_CONTAINER_SAFE_LIFE)
		return root_k
	if element_type == &"ice":
		var fwd_i := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
		var up_i := Vector3.UP if absf(fwd_i.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
		var root_i := Node3D.new()
		root_i.name = "LongBladeIaiChargeIce"
		_attach_global(parent, root_i, Transform3D(Basis.looking_at(fwd_i, up_i), hilt_pos))

		# 蓄力收刀聚细碎寒霜星点（小号 3D 棱形冰晶微粒向刀镡轻聚）
		var frost_pts := _create_ice_shard_particles(14, 0.56, Vector3(0.0, 0.25, -0.4), 160.0, 0.35, 1.25, -0.6, 0.28, 0.55, Vector3.ZERO, 0.42)
		(frost_pts.process_material as ParticleProcessMaterial).radial_accel_min = -4.2
		(frost_pts.process_material as ParticleProcessMaterial).radial_accel_max = -2.2
		root_i.add_child(frost_pts)
		frost_pts.restart()
		frost_pts.emitting = true

		var mist_i := _create_ice_mist_particles(6, 0.62, Vector3(0.0, -0.4, 0.0), 120.0, 0.15, 0.55, -0.35, 0.42, 0.72, Vector3.ZERO, 0.32, -1.8)
		root_i.add_child(mist_i)
		mist_i.restart()
		mist_i.emitting = true

		var light_i := OmniLight3D.new()
		light_i.shadow_enabled = false
		light_i.light_color = Color(0.58, 0.93, 1.0)
		light_i.light_energy = 2.6
		light_i.omni_range = 3.8
		root_i.add_child(light_i)
		var ltw_i := light_i.create_tween()
		ltw_i.tween_property(light_i, "light_energy", 0.0, 0.24).set_ease(Tween.EASE_OUT)
		ltw_i.tween_callback(func() -> void:
			if is_instance_valid(light_i):
				light_i.visible = false)
		_schedule_free(parent, root_i, ICE_CONTAINER_SAFE_LIFE)
		return root_i
	var is_fire := (element_type == &"fire")
	var fwd := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_ref := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var root := Node3D.new()
	root.name = "LongBladeIaiChargeFire" if is_fire else "LongBladeIaiChargeLightning"
	_attach_global(parent, root, Transform3D(Basis.looking_at(fwd, up_ref), hilt_pos))

	if is_fire:
		# 蓄力收刀处聚短促暖橙火星
		var embers := GPUParticles3D.new()
		embers.emitting = false
		embers.local_coords = false
		embers.amount = 9
		embers.lifetime = 0.42
		embers.one_shot = true
		embers.explosiveness = 0.72
		embers.randomness = 0.45
		embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ep := ParticleProcessMaterial.new()
		ep.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		ep.emission_sphere_radius = 0.28
		ep.direction = Vector3(0.0, 0.65, -0.35).normalized()
		ep.spread = 95.0
		ep.initial_velocity_min = 0.8
		ep.initial_velocity_max = 2.6
		ep.gravity = Vector3(0.0, 0.8, 0.0)
		ep.damping_min = 2.2
		ep.damping_max = 4.0
		ep.scale_min = 0.55
		ep.scale_max = 1.05
		embers.process_material = ep
		embers.draw_pass_1 = _cached_ember_quad
		embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		root.add_child(embers)
		embers.restart()
		embers.emitting = true

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(1.0, 0.48, 0.12)
		light.light_energy = 2.4
		light.omni_range = 3.6
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_property(light, "light_energy", 0.0, 0.22).set_ease(Tween.EASE_OUT)
		ltw.tween_callback(func() -> void:
			if is_instance_valid(light):
				light.visible = false)
	else:
		# 蓄力闪细锐冷蓝白微电 + 极短微闪
		_spawn_lightning_burst_flash(parent, hilt_pos, fwd, 0.56, 0.16)
		var sparks := GPUParticles3D.new()
		sparks.emitting = false
		sparks.local_coords = false
		sparks.amount = 8
		sparks.lifetime = 0.36
		sparks.one_shot = true
		sparks.explosiveness = 0.90
		sparks.randomness = 0.42
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sp := ParticleProcessMaterial.new()
		sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		sp.emission_sphere_radius = 0.22
		sp.direction = Vector3(0.0, 0.3, -1.0).normalized()
		sp.spread = 140.0
		sp.initial_velocity_min = 2.6
		sp.initial_velocity_max = 6.8
		sp.gravity = Vector3(0.0, -5.0, 0.0)
		sp.damping_min = 3.0
		sp.damping_max = 5.0
		sp.scale_min = 0.48
		sp.scale_max = 0.92
		sparks.process_material = sp
		sparks.draw_pass_1 = _cached_weld_quad
		sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		root.add_child(sparks)
		sparks.restart()
		sparks.emitting = true

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(0.68, 0.90, 1.0)
		light.light_energy = 3.2
		light.omni_range = 4.0
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_property(light, "light_energy", 0.0, 0.12).set_ease(Tween.EASE_OUT)
		ltw.tween_callback(func() -> void:
			if is_instance_valid(light):
				light.visible = false)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

static func spawn_iai_fire_dash_slash(parent: Node, start_pos: Vector3, slash_pos: Vector3,
		dir: Vector3, ground_y: float, anchor_getter: Callable = Callable()) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()

	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	# 1. 出刀连续宽幅 3D 火弧（复用已验收火弧母版，从左到右扫出，0.64s 慢侵蚀消散）
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(8.0))
	VFX.spawn_cinematic_fire_slash_wave(parent, slash_pos + Vector3.UP * 1.04, arc_basis, {
		"arc_deg": 196.0,
		"hit_radius": 2.65,
		"outer_expand_ratio": 1.028,
		"inner_radius": 0.86,
		"sweep_dir_sign": 1.0,
		"stereo_thickness": 0.40,
		"duration": 0.64,
		"sweep_duration": 0.16,
		"erode_start_time": 0.28,
		"height_offset": 1.04,
		"ground_y": ground_y,
		"anchor_getter": anchor_getter,
		"core_hdr": 1.84,
		"lead_edge_boost": 0.42,
		"smoke_amount": 22,
		"smoke_lifetime": 0.86,
		"ember_amount": 20,
		"ember_lifetime": 0.48,
		"light_energy": 3.85,
	})

	# 2. 沿突进直线铺设狭长贴地灼热余焰带 + 火星 + 滚涌暗炭烟雾（非圆形地面圈）
	var end_pos := slash_pos + fwd * 1.45
	return spawn_fire_linear_ember_strip(parent, start_pos, end_pos, ground_y, 0.82, 0.78, 1.38)

static func spawn_fire_linear_ember_strip(parent: Node, start_pos: Vector3, end_pos: Vector3,
		ground_y: float, width_m := 0.82, strip_dur := 0.76, aftermath_life := 1.38) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()

	var delta_xz := Vector3(end_pos.x - start_pos.x, 0.0, end_pos.z - start_pos.z)
	var span_len := maxf(delta_xz.length(), 1.35)
	var fwd := delta_xz.normalized() if delta_xz.length_squared() > 0.001 else Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	var root := Node3D.new()
	root.name = "LongBladeFireLinearEmberStrip"
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), Vector3(start_pos.x, ground_y + 0.04, start_pos.z)))

	# 狭长贴地余焰带（复用 vfx_fire_slash_wave.gdshader，平滑燃烧侵蚀消散）
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_FIRE_SLASH
	mat.set_shader_parameter("shader_role", 0)
	mat.set_shader_parameter("flow_tex", VFX.get_fire_slash_flow_texture())
	mat.set_shader_parameter("erosion_tex", VFX.get_fire_slash_erosion_texture())
	mat.set_shader_parameter("blackbody_lut", VFX.get_fire_slash_blackbody_lut())
	mat.set_shader_parameter("flow_tile_u", clampf(span_len * 0.62, 1.4, 4.8))
	mat.set_shader_parameter("erosion_tile_u", clampf(span_len * 0.75, 1.8, 5.4))
	mat.set_shader_parameter("flow_speed_a", 2.4)
	mat.set_shader_parameter("flow_speed_b", 3.9)
	mat.set_shader_parameter("distortion_strength", 0.13)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	mat.set_shader_parameter("core_hdr", 1.74)
	mat.set_shader_parameter("lead_edge_boost", 0.32)
	mat.set_shader_parameter("depth_softness", 0.24)
	mat.set_shader_parameter("sweep_head", 0.15)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.render_priority = 2

	var strip_mi := MeshInstance3D.new()
	strip_mi.mesh = _get_ground_ribbon_mesh()
	strip_mi.material_override = mat
	strip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strip_mi.scale = Vector3(width_m, 1.0, span_len)
	root.add_child(strip_mi)

	var tw := strip_mi.create_tween()
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(strip_mi):
			return
		var u := clampf(el / strip_dur, 0.0, 1.0)
		mat.set_shader_parameter("sweep_head", lerpf(0.18, 1.14, clampf(u * 3.6, 0.0, 1.0)))
		mat.set_shader_parameter("sweep_tail", lerpf(0.0, 0.36, smoothstep(0.32, 1.0, u)))
		mat.set_shader_parameter("dissolve_progress", smoothstep(0.24, 1.0, u))
	, 0.0, strip_dur, strip_dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(strip_mi):
			strip_mi.visible = false)

	# 沿线升腾的灼热拉丝火星（余韵 1.25s ~ 1.45s）
	var embers := GPUParticles3D.new()
	embers.emitting = false
	embers.local_coords = false
	embers.amount = clampi(int(round(span_len * 4.0)), 9, 20)
	embers.lifetime = clampf(aftermath_life, 1.15, 1.48)
	embers.one_shot = true
	embers.explosiveness = 0.80
	embers.randomness = 0.44
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ep := ParticleProcessMaterial.new()
	ep.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	ep.emission_box_extents = Vector3(width_m * 0.42, 0.08, span_len * 0.48)
	ep.direction = Vector3(0.0, 0.85, -0.35).normalized()
	ep.spread = 56.0
	ep.initial_velocity_min = 1.4
	ep.initial_velocity_max = 4.2
	ep.gravity = Vector3(0.0, 0.65, 0.0)
	ep.damping_min = 1.8
	ep.damping_max = 3.4
	ep.scale_min = 0.68
	ep.scale_max = 1.42
	embers.process_material = ep
	embers.draw_pass_1 = _cached_ember_quad
	embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	embers.position = Vector3(0.0, 0.06, -span_len * 0.5)
	root.add_child(embers)
	embers.restart()
	embers.emitting = true

	# 沿线滚涌暗炭烟雾（余韵 1.30s ~ 1.50s）
	var smoke := GPUParticles3D.new()
	smoke.emitting = false
	smoke.local_coords = false
	smoke.amount = clampi(int(round(span_len * 4.2)), 10, 22)
	smoke.lifetime = clampf(aftermath_life * 1.06, 1.22, 1.52)
	smoke.one_shot = true
	smoke.explosiveness = 0.74
	smoke.randomness = 0.38
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sp := ParticleProcessMaterial.new()
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sp.emission_box_extents = Vector3(width_m * 0.46, 0.10, span_len * 0.46)
	sp.direction = Vector3(0.0, 1.0, -0.15).normalized()
	sp.spread = 42.0
	sp.initial_velocity_min = 0.45
	sp.initial_velocity_max = 1.35
	sp.gravity = Vector3(0.0, 0.32, 0.0)
	sp.damping_min = 1.1
	sp.damping_max = 2.0
	sp.scale_min = 0.72
	sp.scale_max = 1.36
	sp.angular_velocity_min = -44.0
	sp.angular_velocity_max = 44.0
	smoke.process_material = sp
	smoke.draw_pass_1 = _cached_smoke_quad
	smoke.position = Vector3(0.0, 0.12, -span_len * 0.5)
	root.add_child(smoke)
	smoke.restart()
	smoke.emitting = true

	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(1.0, 0.45, 0.10)
	light.light_energy = 2.8
	light.omni_range = 5.0
	light.position = Vector3(0.0, 0.36, -span_len * 0.5)
	root.add_child(light)
	var ltw := light.create_tween()
	ltw.tween_method(func(u: float) -> void:
		if is_instance_valid(light):
			light.light_energy = 2.8 * pow(1.0 - u, 1.5) * (0.85 + 0.15 * sin(u * 48.0))
	, 0.0, 1.0, 0.78)
	ltw.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.visible = false)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

static func spawn_iai_lightning_dash_slash(parent: Node, start_pos: Vector3, slash_pos: Vector3,
		dir: Vector3, ground_y: float, anchor_getter: Callable = Callable()) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()

	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	# 1. 拔刀点冷白 burst 闪光 + 密集高速金属焊花（去暗烟、去宽焰尾）
	var draw_pt := slash_pos + Vector3.UP * 1.02 + fwd * 0.45
	_spawn_lightning_burst_flash(parent, draw_pt, fwd, 1.12, 0.24)

	# 2. 利落瞬发窄幅主雷弧（从左到右扫出，压低电离雾膜、零暗烟、0.36s 瞬断）
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(8.0))
	VFX.spawn_cinematic_lightning_slash_wave(parent, slash_pos + Vector3.UP * 1.02, arc_basis, {
		"arc_deg": 186.0,
		"hit_radius": 2.60,
		"outer_expand_ratio": 1.022,
		"inner_radius": 1.12,
		"sweep_dir_sign": 1.0,
		"stereo_thickness": 0.26,
		"duration": 0.36,
		"sweep_duration": 0.11,
		"erode_start_time": 0.16,
		"height_offset": 1.02,
		"ground_y": ground_y,
		"anchor_getter": anchor_getter,
		"core_hdr": 1.44,
		"lead_edge_boost": 0.16,
		"ion_opacity": 0.045,
		"weld_spark_amount": 22,
		"weld_spark_lifetime": 0.30,
		"light_energy": 5.6,
		"light_flash_duration": 0.072,
	})

	# 3. 起止点之间拉出极细笔直水平高压电丝残线（延迟 0.08s 后高频频闪脆裂崩断 + 焊花余韵 1.12s）
	var line_start := start_pos + Vector3.UP * 0.98
	var line_end := slash_pos + fwd * 1.55 + Vector3.UP * 0.98
	return spawn_lightning_delayed_wire(parent, line_start, line_end, 0.08, 0.34, 0.24, 1.12)

static func spawn_lightning_delayed_wire(parent: Node, start_pos: Vector3, end_pos: Vector3,
		delay_snap := 0.08, snap_dur := 0.34, width_m := 0.24, weld_life := 1.12) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()

	var delta := end_pos - start_pos
	var wire_len := maxf(delta.length(), 0.65)
	var wire_dir := delta / wire_len
	var up_ref := Vector3.UP if absf(wire_dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var base_basis := Basis.looking_at(wire_dir, up_ref)

	var root := Node3D.new()
	root.name = "LongBladeLightningDelayedWire"
	_attach_global(parent, root, Transform3D(base_basis, start_pos))

	var bolt_mesh := _get_straight_bolt_mesh()
	var total_t := delay_snap + snap_dur

	for strand_i in range(2):
		var mat := ShaderMaterial.new()
		mat.shader = SHADER_PIERCE_LIGHTNING
		mat.set_shader_parameter("shader_role", 0)
		mat.set_shader_parameter("fire_flow_tex", VFX.get_sword_pierce_lightning_flow_texture())
		mat.set_shader_parameter("pierce_noise_tex", VFX.get_lightning_slash_jitter_texture())
		mat.set_shader_parameter("blackbody_lut", VFX.get_lightning_slash_lut())
		mat.set_shader_parameter("noise_tile_u", clampf(wire_len * 0.65, 1.8, 5.2))
		mat.set_shader_parameter("flow_speed_a", 11.5)
		mat.set_shader_parameter("flow_speed_b", 18.0)
		mat.set_shader_parameter("distortion_strength", 0.036 if strand_i == 0 else 0.056)
		mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		mat.set_shader_parameter("core_hdr", 1.56 if strand_i == 0 else 1.38)
		mat.set_shader_parameter("depth_softness", 0.18)
		mat.set_shader_parameter("thrust_head", 0.10)
		mat.set_shader_parameter("thrust_tail", 0.0)
		mat.set_shader_parameter("dissolve_progress", 0.0)
		mat.render_priority = 4

		var mi := MeshInstance3D.new()
		mi.mesh = bolt_mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var w := width_m if strand_i == 0 else width_m * 0.62
		mi.position = Vector3(0.0, 0.0, 0.0) if strand_i == 0 else Vector3(0.06, -0.05, 0.0)
		mi.rotation = Vector3(0.0, 0.0, deg_to_rad(0.0 if strand_i == 0 else 38.0))
		mi.scale = Vector3(w, w, wire_len)
		root.add_child(mi)

		var sub_total := total_t if strand_i == 0 else total_t * 0.88
		var tw := mi.create_tween()
		tw.tween_method(func(el: float) -> void:
			if not is_instance_valid(mi):
				return
			# 先极速拉直（0..0.045s），随后在 delay_snap 期间绷紧微闪，最后高频频闪脆裂崩断
			var head_u := clampf(el / 0.045, 0.0, 1.0)
			mat.set_shader_parameter("thrust_head", lerpf(0.12, 1.18, head_u))
			if el < delay_snap:
				var hum := 0.88 + 0.24 * sin(el * 115.0)
				mat.set_shader_parameter("dissolve_progress", 0.0)
				mat.set_shader_parameter("core_hdr", clampf(1.42 * hum, 1.15, 1.80))
			else:
				var snap_u := clampf((el - delay_snap) / maxf(sub_total - delay_snap, 0.04), 0.0, 1.0)
				var strobe := _eval_lightning_strobe(snap_u)
				mat.set_shader_parameter("thrust_tail", lerpf(0.0, 0.45, smoothstep(0.45, 1.0, snap_u)))
				mat.set_shader_parameter("dissolve_progress", pow(snap_u, 0.88))
				mat.set_shader_parameter("core_hdr", clampf(1.16 + 0.62 * strobe, 1.02, 1.98))
		, 0.0, sub_total, sub_total)
		tw.tween_callback(func() -> void:
			if is_instance_valid(mi):
				mi.visible = false)

	# 沿线密集金属焊花（余韵 1.05s ~ 1.20s，无暗烟）
	var sparks := GPUParticles3D.new()
	sparks.emitting = false
	sparks.local_coords = false
	sparks.amount = clampi(int(round(wire_len * 4.2)), 10, 24)
	sparks.lifetime = clampf(weld_life, 0.95, 1.22)
	sparks.one_shot = true
	sparks.explosiveness = 0.92
	sparks.randomness = 0.45
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sp := ParticleProcessMaterial.new()
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sp.emission_box_extents = Vector3(0.14, 0.14, wire_len * 0.48)
	sp.direction = Vector3(0.0, 0.35, 0.0)
	sp.spread = 160.0
	sp.initial_velocity_min = 4.6
	sp.initial_velocity_max = 12.8
	sp.gravity = Vector3(0.0, -7.8, 0.0)
	sp.damping_min = 3.2
	sp.damping_max = 5.8
	sp.scale_min = 0.56
	sp.scale_max = 1.25
	sparks.process_material = sp
	sparks.draw_pass_1 = _cached_weld_quad
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	sparks.position = Vector3(0.0, 0.0, -wire_len * 0.5)
	root.add_child(sparks)
	sparks.restart()
	sparks.emitting = true

	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(0.66, 0.88, 1.0)
	light.light_energy = 4.8
	light.omni_range = 6.2
	light.position = Vector3(0.0, 0.12, -wire_len * 0.5)
	root.add_child(light)
	var ltw := light.create_tween()
	ltw.tween_method(func(u: float) -> void:
		if is_instance_valid(light):
			light.light_energy = 4.8 * pow(1.0 - u, 1.9) * (0.72 + 0.28 * sin(u * 78.0))
	, 0.0, 1.0, delay_snap + 0.12)
	ltw.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.visible = false)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

static func spawn_iai_ice_dash_slash(parent: Node, start_pos: Vector3, slash_pos: Vector3,
		dir: Vector3, ground_y: float, anchor_getter: Callable = Callable()) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()

	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	# 1. 出刀瞬间在拔刀点触发柔和青白寒霜晶晕（无细长白线）
	var draw_pt := slash_pos + Vector3.UP * 1.02 + fwd * 0.45
	_spawn_ice_burst_flash(parent, draw_pt, fwd, 0.85, 0.24)

	# 2. 固态青白拔刀冰弧（冻结定格 0.14s 后大块多边形剥落，沿外缘生长 3D 青白冰棘）
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(8.0))
	VFX.spawn_cinematic_ice_slash_wave(parent, slash_pos + Vector3.UP * 1.02, arc_basis, {
		"arc_deg": 194.0,
		"hit_radius": 2.62,
		"outer_expand_ratio": 1.024,
		"inner_radius": 0.90,
		"sweep_dir_sign": 1.0,
		"stereo_thickness": 0.40,
		"duration": 0.76,
		"sweep_duration": 0.14,
		"freeze_hold": 0.14,
		"height_offset": 1.02,
		"ground_y": ground_y,
		"anchor_getter": anchor_getter,
		"core_hdr": 1.14,
		"lead_edge_boost": 0.18,
		"flow_speed_a": 0.08,
		"flow_speed_b": 0.14,
		"crystal_tile_u": 1.65,
		"crystal_tile_v": 0.92,
		"spawn_arc_spikes": true,
		"spike_count": 4,
		"spike_scale": 0.66,
		"mist_amount": 18,
		"mist_lifetime": 1.38,
		"shard_amount": 24,
		"shard_lifetime": 1.36,
		"flake_amount": 18,
		"bounce_shard_amount": 16,
		"shatter_shard_amount": 14,
		"light_energy": 2.8,
		"container_life": ICE_CONTAINER_SAFE_LIFE,
	})

	# 3. 沿角色突进直线地面瞬间生长一排斜向尖锐 3D 小冰刺 + 贴地冰霜带与下沉寒雾，停顿 0.15s 后整体大块崩碎
	var end_pos := slash_pos + fwd * 1.48
	return spawn_ice_linear_frost_strip(parent, start_pos, end_pos, ground_y, 0.78, 0.15, 0.78, 1.40)

static func spawn_ice_linear_frost_strip(parent: Node, start_pos: Vector3, end_pos: Vector3,
		ground_y: float, width_m := 0.78, freeze_hold := 0.08, strip_dur := 0.68, aftermath_life := 1.40) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()

	var delta_xz := Vector3(end_pos.x - start_pos.x, 0.0, end_pos.z - start_pos.z)
	var span_len := maxf(delta_xz.length(), 1.35)
	var fwd := delta_xz.normalized() if delta_xz.length_squared() > 0.001 else Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	var root := Node3D.new()
	root.name = "LongBladeIceLinearFrostStrip"
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), Vector3(start_pos.x, ground_y + 0.04, start_pos.z)))

	# 狭长贴地冰霜结晶带（两端尖锐收窄防矩形边，复用 vfx_ice_slash_wave.gdshader）
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_ICE_SLASH
	mat.set_shader_parameter("shader_role", 0)
	mat.set_shader_parameter("ice_arc_tex", VFX.get_ice_slash_arc_texture())
	mat.set_shader_parameter("crystal_noise_tex", VFX.get_ice_crystal_noise_texture())
	mat.set_shader_parameter("ice_lut", VFX.get_ice_slash_lut())
	mat.set_shader_parameter("flow_tile_u", clampf(span_len * 0.32, 1.10, 1.85))
	mat.set_shader_parameter("crystal_tile_u", clampf(span_len * 0.40, 1.20, 2.20))
	mat.set_shader_parameter("flow_speed_a", 0.025)
	mat.set_shader_parameter("flow_speed_b", 0.04)
	mat.set_shader_parameter("refraction_strength", 0.004)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	mat.set_shader_parameter("core_hdr", 1.06)
	mat.set_shader_parameter("lead_edge_boost", 0.14)
	mat.set_shader_parameter("depth_softness", 0.22)
	mat.set_shader_parameter("sweep_head", 0.14)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("freeze_glint", 0.0)
	mat.render_priority = 2

	# 沿突进直线地面瞬间生长出一排斜向尖锐 3D 小冰刺，停顿 freeze_hold (0.15s) 后整体大块剥落崩碎
	var right_xz := fwd.cross(Vector3.UP).normalized()
	var spike_n := clampi(int(round(span_len * 1.45)), 6, 9)
	for si in range(spike_n):
		var u_s := lerpf(0.08, 0.94, float(si) / maxf(float(spike_n - 1), 1.0))
		var lat := (1.0 if (si % 2 == 0) else -1.0) * randf_range(0.08, 0.26)
		var sp_pos := Vector3(start_pos.x, ground_y, start_pos.z) + fwd * (span_len * u_s) + right_xz * lat
		var sp_sc := randf_range(0.52, 0.78) * lerpf(0.82, 1.12, sin(u_s * PI))
		VFX.spawn_ice_spike_cluster(parent, sp_pos, fwd, Vector3(sp_sc, sp_sc * randf_range(0.90, 1.25), sp_sc), 0.06, freeze_hold, 0.26, u_s * 0.065, (si % 2 == 0))

	var strip_mi := MeshInstance3D.new()
	strip_mi.mesh = _get_ground_ribbon_mesh()
	strip_mi.material_override = mat
	strip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strip_mi.scale = Vector3(width_m, 1.0, span_len)
	root.add_child(strip_mi)

	var grow_t := 0.09
	var shatter_start := grow_t + freeze_hold
	var total_t := maxf(strip_dur, shatter_start + 0.42)
	var burst_fired: Array[bool] = [false]

	var tw := strip_mi.create_tween()
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(strip_mi):
			return
		var head_u := clampf(el / grow_t, 0.0, 1.0)
		mat.set_shader_parameter("sweep_head", lerpf(0.14, 1.15, 1.0 - pow(1.0 - head_u, 2.2)))
		if el < shatter_start:
			var hold_u := clampf((el - grow_t) / maxf(freeze_hold, 0.01), 0.0, 1.0)
			mat.set_shader_parameter("freeze_glint", sin(hold_u * PI) * 0.95)
			mat.set_shader_parameter("dissolve_progress", 0.0)
		else:
			if not burst_fired[0]:
				burst_fired[0] = true
				# 凝滞 0.08s 后整条脆裂瞬间：沿直线崩起 3D 棱形弹跳冰碴
				var shatter_shards := _create_ice_shard_particles(
					clampi(int(round(span_len * 5.0)), 14, 28),
					aftermath_life,
					Vector3(0.0, 0.85, -0.25),
					68.0,
					2.8,
					7.2,
					-13.6,
					0.62,
					1.38,
					Vector3(width_m * 0.42, 0.06, span_len * 0.46)
				)
				shatter_shards.position = Vector3(0.0, 0.08, -span_len * 0.5)
				root.add_child(shatter_shards)
				shatter_shards.restart()
				shatter_shards.emitting = true
			var sh_u := clampf((el - shatter_start) / maxf(total_t - shatter_start, 0.05), 0.0, 1.0)
			mat.set_shader_parameter("freeze_glint", 0.0)
			mat.set_shader_parameter("sweep_tail", lerpf(0.0, 0.26, smoothstep(0.35, 1.0, sh_u)))
			mat.set_shader_parameter("dissolve_progress", pow(sh_u, 0.88))
	, 0.0, total_t, total_t)
	tw.tween_callback(func() -> void:
		if is_instance_valid(strip_mi):
			strip_mi.visible = false)

	# 沿线低沉冷白/霜青寒雾（1.35s ~ 1.48s 贴地下沉散尽）
	var mist := _create_ice_mist_particles(
		clampi(int(round(span_len * 4.2)), 10, 22),
		clampf(aftermath_life * 1.04, 1.25, 1.50),
		Vector3(0.0, -0.25, -0.15),
		58.0,
		0.32,
		1.05,
		-0.42,
		0.72,
		1.32,
		Vector3(width_m * 0.46, 0.08, span_len * 0.46)
	)
	mist.position = Vector3(0.0, 0.14, -span_len * 0.5)
	root.add_child(mist)
	mist.restart()
	mist.emitting = true

	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(0.62, 0.96, 0.94)
	light.light_energy = 2.2
	light.omni_range = 5.2
	light.position = Vector3(0.0, 0.34, -span_len * 0.5)
	root.add_child(light)
	var ltw := light.create_tween()
	ltw.tween_method(func(u: float) -> void:
		if is_instance_valid(light):
			light.light_energy = 3.2 * pow(1.0 - u, 1.65)
	, 0.0, 1.0, 0.72)
	ltw.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.visible = false)

	_schedule_free(parent, root, ICE_CONTAINER_SAFE_LIFE)
	return root

static func spawn_iai_ink_dash_slash(parent: Node, start_pos: Vector3, slash_pos: Vector3,
		dir: Vector3, ground_y: float, anchor_getter: Callable = Callable()) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	# 1. 拔刀点爆黑白墨芒（tex_sword_pierce_burst_gray.png 重染黑白高对比）
	var burst_root := Node3D.new()
	burst_root.name = "LongBladeIaiInkBurst"
	var up_ref := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	_attach_global(parent, burst_root, Transform3D(Basis.looking_at(fwd, up_ref), slash_pos + Vector3.UP * 1.02))
	var burst_mat := ShaderMaterial.new()
	burst_mat.shader = SHADER_INK_SLASH
	burst_mat.set_shader_parameter("shader_role", 3)
	burst_mat.set_shader_parameter("burst_tex", VFX.get_sword_pierce_burst_texture())
	burst_mat.set_shader_parameter("marble_flow_tex", VFX.get_ink_marble_flow_texture())
	burst_mat.set_shader_parameter("erosion_noise_tex", VFX.get_fire_slash_erosion_texture())
	burst_mat.set_shader_parameter("brush_noise_tex", VFX.get_ink_brush_noise_texture())
	burst_mat.set_shader_parameter("dark_floor", 0.035)
	burst_mat.set_shader_parameter("burst_intensity", 1.12)
	burst_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	burst_mat.set_shader_parameter("dissolve_progress", 0.0)
	burst_mat.render_priority = 5
	var burst_mi := MeshInstance3D.new()
	burst_mi.mesh = _get_burst_cross_mesh()
	burst_mi.material_override = burst_mat
	burst_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst_root.add_child(burst_mi)
	var btw := burst_root.create_tween()
	btw.tween_method(func(u: float) -> void:
		if not is_instance_valid(burst_root):
			return
		var sc := lerpf(0.65, 1.55, 1.0 - pow(1.0 - u, 2.5))
		burst_mi.scale = Vector3.ONE * sc
		burst_mat.set_shader_parameter("dissolve_progress", smoothstep(0.22, 1.0, u))
	, 0.0, 1.0, 0.28)
	btw.tween_callback(func() -> void:
		if is_instance_valid(burst_mi):
			burst_mi.visible = false)
	_schedule_free(parent, burst_root, 0.65)

	# 2. 锐利飞白拔刀弧（1:1 保留原方向对齐与挥斩半径，低 U 平铺 1.25，墨滴 10 滴 + 淡墨烟 3 团）
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(8.0))
	VFX.spawn_cinematic_ink_slash_wave(parent, slash_pos + Vector3.UP * 1.02, arc_basis, {
		"arc_deg": 194.0,
		"hit_radius": 2.62,
		"outer_expand_ratio": 1.024,
		"inner_radius": 0.90,
		"sweep_dir_sign": 1.0,
		"stereo_thickness": 0.42,
		"duration": 0.66,
		"sweep_duration": 0.13,
		"brush_hold": 0.08,
		"height_offset": 1.02,
		"ground_y": ground_y,
		"anchor_getter": anchor_getter,
		"flow_tile_u": 1.25,
		"white_edge_boost": 0.28,
		"droplet_amount": 10,
		"droplet_lifetime": 1.25,
		"mist_amount": 3,
		"mist_lifetime": 1.45,
		"light_energy": 0.85,
		"container_life": INK_CONTAINER_SAFE_LIFE,
	})

	# 3. 沿突进直线地面留一条狭长狂草干笔墨拖痕与少量淡墨烟（无圆环、无缩放消失）
	var end_pos := slash_pos + fwd * 1.48
	var delta_xz := Vector3(end_pos.x - start_pos.x, 0.0, end_pos.z - start_pos.z)
	var span_len := maxf(delta_xz.length(), 1.35)
	var strip_fwd := delta_xz.normalized() if delta_xz.length_squared() > 0.001 else fwd
	var streak := VFX.spawn_ink_linear_streak(parent, Vector3(start_pos.x, ground_y, start_pos.z), strip_fwd, span_len, 0.88, 1.50, {
		"container_life": INK_CONTAINER_SAFE_LIFE,
	})
	if streak != null:
		VFX.spawn_ink_mist_burst(streak, Vector3(start_pos.x, ground_y, start_pos.z) + strip_fwd * (span_len * 0.5), 3, 1.45, 0.55, 0.85)
	return streak

static func spawn_iai_hit_impact(parent: Node, pos: Vector3, dir: Vector3, sweep: Vector3, element_type: StringName) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	if element_type == &"ink":
		var fwd_k := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
		return VFX.spawn_ink_hit_impact(parent, pos, fwd_k, 1.15)
	if element_type == &"ice":
		var fwd_i := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
		return VFX.spawn_ice_crystal_hit_impact(parent, pos, fwd_i, 1.22)
	var is_fire := (element_type == &"fire")
	var fwd := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var sw := sweep.normalized() if sweep.length_squared() > 0.001 else Vector3.RIGHT
	var up_ref := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var root := Node3D.new()
	root.name = "LongBladeIaiHitFire" if is_fire else "LongBladeIaiHitLightning"
	_attach_global(parent, root, Transform3D(Basis.looking_at(fwd, up_ref), pos))

	if is_fire:
		var sparks := GPUParticles3D.new()
		sparks.emitting = false
		sparks.local_coords = false
		sparks.amount = 16
		sparks.lifetime = 1.18
		sparks.one_shot = true
		sparks.explosiveness = 0.95
		sparks.randomness = 0.42
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ep := ParticleProcessMaterial.new()
		ep.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		ep.emission_sphere_radius = 0.24
		ep.direction = Vector3(0.0, 0.22, -1.0).normalized()
		ep.spread = 88.0
		ep.initial_velocity_min = 4.8
		ep.initial_velocity_max = 13.5
		ep.gravity = Vector3(0.0, -3.6, 0.0)
		ep.damping_min = 3.2
		ep.damping_max = 5.8
		ep.scale_min = 0.65
		ep.scale_max = 1.38
		sparks.process_material = ep
		sparks.draw_pass_1 = _cached_ember_quad
		sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		root.add_child(sparks)
		sparks.restart()
		sparks.emitting = true

		var smoke := GPUParticles3D.new()
		smoke.emitting = false
		smoke.local_coords = false
		smoke.amount = 8
		smoke.lifetime = 1.24
		smoke.one_shot = true
		smoke.explosiveness = 0.88
		smoke.randomness = 0.36
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sm := ParticleProcessMaterial.new()
		sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		sm.emission_sphere_radius = 0.30
		sm.direction = Vector3.UP
		sm.spread = 70.0
		sm.initial_velocity_min = 0.8
		sm.initial_velocity_max = 2.2
		sm.gravity = Vector3(0.0, 0.4, 0.0)
		sm.scale_min = 0.65
		sm.scale_max = 1.20
		smoke.process_material = sm
		smoke.draw_pass_1 = _cached_smoke_quad
		root.add_child(smoke)
		smoke.restart()
		smoke.emitting = true
	else:
		_spawn_lightning_burst_flash(parent, pos, fwd, 0.86, 0.20)
		spawn_lightning_delayed_wire(parent, pos - sw * 0.95, pos + sw * 0.95, 0.05, 0.24, 0.18, 0.96)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

# ==============================================================================
# 槽位 3：裂风·三连波（远程飞出刀波 / 多段连波）
# ==============================================================================

static func spawn_gale_caster_slash(parent: Node, pos: Vector3, dir: Vector3, roll_deg: float,
		is_heavy: bool, element_type: StringName, ground_y: float, anchor_getter: Callable = Callable()) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	_ensure_shared_resources()
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(roll_deg))
	var hit_r := 2.48 if is_heavy else 1.98
	var arc_d := 174.0 if is_heavy else 154.0
	var sweep_sign := 1.0 if roll_deg >= 0.0 else -1.0

	if element_type == &"fire":
		VFX.spawn_cinematic_fire_slash_wave(parent, pos, arc_basis, {
			"arc_deg": arc_d,
			"hit_radius": hit_r,
			"outer_expand_ratio": 1.030,
			"inner_radius": hit_r * 0.34,
			"sweep_dir_sign": sweep_sign,
			"stereo_thickness": 0.44 if is_heavy else 0.36,
			"duration": 0.66 if is_heavy else 0.54,
			"sweep_duration": 0.16,
			"erode_start_time": 0.28 if is_heavy else 0.23,
			"height_offset": pos.y - ground_y,
			"ground_y": ground_y,
			"anchor_getter": anchor_getter,
			"core_hdr": 1.86 if is_heavy else 1.74,
			"lead_edge_boost": 0.42,
			"smoke_amount": 22 if is_heavy else 14,
			"smoke_lifetime": 0.85,
			"ember_amount": 20 if is_heavy else 14,
			"ember_lifetime": 0.48,
			"light_energy": 4.0 if is_heavy else 3.2,
		})
	elif element_type == &"lightning":
		if is_heavy:
			_spawn_lightning_burst_flash(parent, pos + fwd * 0.55, fwd, 1.08, 0.22)
		VFX.spawn_cinematic_lightning_slash_wave(parent, pos, arc_basis, {
			"arc_deg": arc_d,
			"hit_radius": hit_r,
			"outer_expand_ratio": 1.022,
			"inner_radius": hit_r * 0.44,
			"sweep_dir_sign": sweep_sign,
			"stereo_thickness": 0.28 if is_heavy else 0.24,
			"duration": 0.40 if is_heavy else 0.34,
			"sweep_duration": 0.11,
			"erode_start_time": 0.17,
			"height_offset": pos.y - ground_y,
			"ground_y": ground_y,
			"anchor_getter": anchor_getter,
			"core_hdr": 1.46 if is_heavy else 1.38,
			"lead_edge_boost": 0.16,
			"ion_opacity": 0.045,
			"weld_spark_amount": 22 if is_heavy else 16,
			"weld_spark_lifetime": 0.28,
			"light_energy": 5.4 if is_heavy else 4.2,
			"light_flash_duration": 0.072,
		})
	elif element_type == &"ice":
		VFX.spawn_cinematic_ice_slash_wave(parent, pos, arc_basis, {
			"arc_deg": arc_d,
			"hit_radius": hit_r,
			"outer_expand_ratio": 1.026,
			"inner_radius": hit_r * 0.36,
			"sweep_dir_sign": sweep_sign,
			"stereo_thickness": 0.46 if is_heavy else 0.36,
			"duration": 0.80 if is_heavy else 0.72,
			"sweep_duration": 0.14,
			"freeze_hold": 0.15 if is_heavy else 0.12,
			"height_offset": pos.y - ground_y,
			"ground_y": ground_y,
			"anchor_getter": anchor_getter,
			"core_hdr": 1.16 if is_heavy else 1.12,
			"lead_edge_boost": 0.20,
			"flow_speed_a": 0.08,
			"flow_speed_b": 0.14,
			"crystal_tile_u": 1.65,
			"crystal_tile_v": 0.92,
			"spawn_arc_spikes": true,
			"spike_count": 5 if is_heavy else 3,
			"spike_scale": 0.82 if is_heavy else 0.58,
			"mist_amount": 20 if is_heavy else 12,
			"mist_lifetime": 1.38,
			"shard_amount": 24 if is_heavy else 16,
			"shard_lifetime": 1.34,
			"flake_amount": 18 if is_heavy else 12,
			"bounce_shard_amount": 16 if is_heavy else 10,
			"shatter_shard_amount": 14 if is_heavy else 10,
			"light_energy": 3.0 if is_heavy else 2.2,
			"container_life": ICE_CONTAINER_SAFE_LIFE,
		})
	elif element_type == &"ink":
		VFX.spawn_cinematic_ink_slash_wave(parent, pos, arc_basis, {
			"arc_deg": arc_d,
			"hit_radius": hit_r,
			"outer_expand_ratio": 1.026,
			"inner_radius": hit_r * 0.36,
			"sweep_dir_sign": sweep_sign,
			"stereo_thickness": 0.44 if is_heavy else 0.36,
			"duration": 0.68 if is_heavy else 0.58,
			"sweep_duration": 0.13,
			"brush_hold": 0.09 if is_heavy else 0.07,
			"height_offset": pos.y - ground_y,
			"ground_y": ground_y,
			"anchor_getter": anchor_getter,
			"flow_tile_u": 1.32 if is_heavy else 1.24,
			"white_edge_boost": 0.28,
			"droplet_amount": 10 if is_heavy else 8,
			"droplet_lifetime": 1.25,
			"mist_amount": 4 if is_heavy else 3,
			"mist_lifetime": 1.42,
			"light_energy": 0.88 if is_heavy else 0.68,
			"container_life": INK_CONTAINER_SAFE_LIFE,
		})

static func create_gale_wave_visual(parent: Node, origin: Vector3, rot: Basis, start_scl: Vector3,
		is_heavy: bool, element_type: StringName) -> Dictionary:
	var result := {
		"visual": null,
		"shader_mat": null,
		"core_mat": null,
		"light": null,
		"element_vfx": true,
		"element_type": element_type,
		"base_hdr": 1.85 if element_type == &"fire" else (1.50 if element_type == &"ice" else (1.0 if element_type == &"ink" else 1.40)),
	}
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return result
	_ensure_shared_resources()

	if element_type == &"ink":
		var root_k := Node3D.new()
		root_k.name = "LongBladeGaleInkWave"
		_attach_global(parent, root_k, Transform3D(rot.scaled_local(start_scl), origin))
		var wmesh_k := _get_gale_wave_3d_mesh()
		var seed_k := randf_range(0.0, 56.0)

		var dark_mat_k := ShaderMaterial.new()
		dark_mat_k.shader = SHADER_INK_SLASH
		dark_mat_k.set_shader_parameter("shader_role", 0)
		dark_mat_k.set_shader_parameter("arc_layer_mode", 1)
		dark_mat_k.set_shader_parameter("ink_arc_tex", VFX.get_ink_slash_arc_texture())
		dark_mat_k.set_shader_parameter("marble_flow_tex", VFX.get_ink_marble_flow_texture())
		dark_mat_k.set_shader_parameter("erosion_noise_tex", VFX.get_fire_slash_erosion_texture())
		dark_mat_k.set_shader_parameter("brush_noise_tex", VFX.get_ink_brush_noise_texture())
		dark_mat_k.set_shader_parameter("flow_tile_u", 1.30)
		dark_mat_k.set_shader_parameter("seed_offset", seed_k)
		dark_mat_k.set_shader_parameter("dark_floor", 0.030)
		dark_mat_k.set_shader_parameter("sweep_head", 1.18)
		dark_mat_k.set_shader_parameter("sweep_tail", 0.0)
		dark_mat_k.set_shader_parameter("dissolve_progress", 0.0)
		dark_mat_k.set_shader_parameter("depth_softness", 0.20)
		dark_mat_k.render_priority = 3
		var dark_mi_k := MeshInstance3D.new()
		dark_mi_k.mesh = wmesh_k
		dark_mi_k.material_override = dark_mat_k
		dark_mi_k.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dark_mi_k.scale = Vector3(1.02, 1.24, 1.08)
		root_k.add_child(dark_mi_k)

		var mat_k := ShaderMaterial.new()
		mat_k.shader = SHADER_INK_SLASH
		mat_k.set_shader_parameter("shader_role", 0)
		mat_k.set_shader_parameter("arc_layer_mode", 2)
		mat_k.set_shader_parameter("ink_arc_tex", VFX.get_ink_slash_arc_texture())
		mat_k.set_shader_parameter("marble_flow_tex", VFX.get_ink_marble_flow_texture())
		mat_k.set_shader_parameter("erosion_noise_tex", VFX.get_fire_slash_erosion_texture())
		mat_k.set_shader_parameter("brush_noise_tex", VFX.get_ink_brush_noise_texture())
		mat_k.set_shader_parameter("flow_tile_u", 1.30)
		mat_k.set_shader_parameter("seed_offset", seed_k + 0.14)
		mat_k.set_shader_parameter("dark_floor", 0.030)
		mat_k.set_shader_parameter("white_edge_boost", 0.30 if is_heavy else 0.24)
		mat_k.set_shader_parameter("depth_softness", 0.20)
		mat_k.set_shader_parameter("sweep_head", 1.18)
		mat_k.set_shader_parameter("sweep_tail", 0.0)
		mat_k.set_shader_parameter("dissolve_progress", 0.0)
		mat_k.render_priority = 4
		var mi_k := MeshInstance3D.new()
		mi_k.mesh = wmesh_k
		mi_k.material_override = mat_k
		mi_k.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_k.scale = Vector3(1.0, 1.18, 1.06)
		root_k.add_child(mi_k)

		var glow_k := OmniLight3D.new()
		glow_k.shadow_enabled = false
		glow_k.light_color = Color(0.86, 0.90, 0.96)
		glow_k.light_energy = 0.72 if is_heavy else 0.55
		glow_k.omni_range = 2.2 if is_heavy else 1.8
		glow_k.omni_attenuation = 1.85
		root_k.add_child(glow_k)

		result["visual"] = root_k
		result["shader_mat"] = mat_k
		result["core_mat"] = dark_mat_k
		result["light"] = glow_k
		result["base_hdr"] = 1.0
		return result

	if element_type == &"ice":
		var root_i := Node3D.new()
		root_i.name = "LongBladeGaleIceWave"
		_attach_global(parent, root_i, Transform3D(rot.scaled_local(start_scl), origin))
		var wmesh_i := _get_gale_wave_3d_mesh()
		var mat_i := ShaderMaterial.new()
		mat_i.shader = SHADER_ICE_SLASH
		mat_i.set_shader_parameter("shader_role", 0)
		mat_i.set_shader_parameter("ice_arc_tex", VFX.get_ice_slash_arc_texture())
		mat_i.set_shader_parameter("crystal_noise_tex", VFX.get_ice_crystal_noise_texture())
		mat_i.set_shader_parameter("ice_lut", VFX.get_ice_slash_lut())
		mat_i.set_shader_parameter("flow_tile_u", 1.35)
		mat_i.set_shader_parameter("crystal_tile_u", 1.45)
		mat_i.set_shader_parameter("crystal_tile_v", 0.88)
		mat_i.set_shader_parameter("flow_speed_a", 0.025)
		mat_i.set_shader_parameter("flow_speed_b", 0.04)
		mat_i.set_shader_parameter("refraction_strength", 0.004)
		mat_i.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		mat_i.set_shader_parameter("core_hdr", 1.08 if is_heavy else 1.06)
		mat_i.set_shader_parameter("lead_edge_boost", 0.16 if is_heavy else 0.12)
		mat_i.set_shader_parameter("depth_softness", 0.22)
		mat_i.set_shader_parameter("sweep_head", 1.18)
		mat_i.set_shader_parameter("sweep_tail", 0.0)
		mat_i.set_shader_parameter("dissolve_progress", 0.0)
		mat_i.set_shader_parameter("freeze_glint", 0.16)
		mat_i.render_priority = 3

		var mi_i := MeshInstance3D.new()
		mi_i.mesh = wmesh_i
		mi_i.material_override = mat_i
		mi_i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# 厚度更实的青白实体冰刃
		mi_i.scale = Vector3(1.0, 1.18, 1.06)
		root_i.add_child(mi_i)

		var glow_i := OmniLight3D.new()
		glow_i.shadow_enabled = false
		glow_i.light_color = Color(0.62, 0.96, 0.94)
		glow_i.light_energy = 2.6 if is_heavy else 1.8
		glow_i.omni_range = 5.2 if is_heavy else 4.0
		root_i.add_child(glow_i)

		result["visual"] = root_i
		result["shader_mat"] = mat_i
		result["light"] = glow_i
		result["base_hdr"] = 1.16 if is_heavy else 1.12
		return result

	var is_fire := (element_type == &"fire")
	var root := Node3D.new()
	root.name = "LongBladeGaleFireWave" if is_fire else "LongBladeGaleLightningWave"
	_attach_global(parent, root, Transform3D(rot.scaled_local(start_scl), origin))

	var wmesh := _get_gale_wave_3d_mesh()
	var mat := ShaderMaterial.new()
	if is_fire:
		# 火刀波：厚实翻卷 3D 火弧，外缘高亮金橙领锋线
		mat.shader = SHADER_FIRE_SLASH
		mat.set_shader_parameter("shader_role", 0)
		mat.set_shader_parameter("flow_tex", VFX.get_fire_slash_flow_texture())
		mat.set_shader_parameter("erosion_tex", VFX.get_fire_slash_erosion_texture())
		mat.set_shader_parameter("blackbody_lut", VFX.get_fire_slash_blackbody_lut())
		mat.set_shader_parameter("flow_tile_u", 2.25)
		mat.set_shader_parameter("erosion_tile_u", 2.75)
		mat.set_shader_parameter("flow_speed_a", 3.1)
		mat.set_shader_parameter("flow_speed_b", 5.2)
		mat.set_shader_parameter("distortion_strength", 0.125)
		mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		mat.set_shader_parameter("core_hdr", 1.92 if is_heavy else 1.82)
		mat.set_shader_parameter("lead_edge_boost", 0.46 if is_heavy else 0.40)
		mat.set_shader_parameter("depth_softness", 0.24)
		mat.set_shader_parameter("sweep_head", 1.18)
		mat.set_shader_parameter("sweep_tail", 0.0)
		mat.set_shader_parameter("dissolve_progress", 0.0)
		mat.render_priority = 3
	else:
		# 雷刀波：大幅收窄实体雾膜、压低过曝，让锐利分叉电弧丝清晰透出，无暗烟
		mat.shader = SHADER_LIGHTNING_SLASH
		mat.set_shader_parameter("shader_role", 0)
		mat.set_shader_parameter("arc_tex", VFX.get_lightning_slash_arc_texture())
		mat.set_shader_parameter("jitter_noise_tex", VFX.get_lightning_slash_jitter_texture())
		mat.set_shader_parameter("lightning_lut", VFX.get_lightning_slash_lut())
		mat.set_shader_parameter("flow_tile_u", 2.65)
		mat.set_shader_parameter("jitter_tile_u", 4.60)
		mat.set_shader_parameter("flow_speed_a", 6.8)
		mat.set_shader_parameter("flow_speed_b", 11.4)
		mat.set_shader_parameter("distortion_strength", 0.082)
		mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		mat.set_shader_parameter("core_hdr", 1.44 if is_heavy else 1.36)
		mat.set_shader_parameter("lead_edge_boost", 0.15)
		mat.set_shader_parameter("depth_softness", 0.22)
		mat.set_shader_parameter("sweep_head", 1.18)
		mat.set_shader_parameter("sweep_tail", 0.0)
		mat.set_shader_parameter("dissolve_progress", 0.0)
		mat.render_priority = 3

	var mi := MeshInstance3D.new()
	mi.mesh = wmesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not is_fire:
		# 雷刀波收窄立体厚膜，凸显锐利电丝骨架
		mi.scale = Vector3(1.0, 0.52, 0.94)
	root.add_child(mi)

	var glow := OmniLight3D.new()
	glow.shadow_enabled = false
	glow.light_color = Color(1.0, 0.48, 0.12) if is_fire else Color(0.56, 0.86, 1.0)
	glow.light_energy = (3.4 if is_heavy else 2.2) if is_fire else (4.2 if is_heavy else 2.8)
	glow.omni_range = 5.4 if is_heavy else 4.0
	root.add_child(glow)

	result["visual"] = root
	result["shader_mat"] = mat
	result["light"] = glow
	result["base_hdr"] = (1.92 if is_heavy else 1.82) if is_fire else (1.44 if is_heavy else 1.36)
	return result

static func spawn_gale_wave_trail_step(parent: Node, pos: Vector3, dir: Vector3, ground_y: float,
		is_heavy: bool, element_type: StringName) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	_ensure_shared_resources()
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	if element_type == &"ink":
		# 飞行沿途零星甩落 3~4 滴黑墨点，克制干净防糊屏
		var root_k := Node3D.new()
		root_k.name = "LongBladeGaleInkTrailStep"
		_attach_global(parent, root_k, Transform3D(Basis(Vector3.UP, yaw), pos))
		VFX.spawn_ink_droplets_burst(root_k, pos, (-fwd * 0.55 + Vector3.UP * 0.35).normalized(), 4 if is_heavy else 3, 1.15, 40.0, 2.2, 5.0, 0.90 if is_heavy else 0.78)
		_schedule_free(parent, root_k, INK_CONTAINER_SAFE_LIFE)
		return
	if element_type == &"ice":
		var root_i := Node3D.new()
		root_i.name = "LongBladeGaleIceTrailStep"
		_attach_global(parent, root_i, Transform3D(Basis(Vector3.UP, yaw), pos))

		# 飞行沿途持续抖落弹跳 3D 棱形小冰碴（1.25s~1.40s）+ 极轻下沉冷雾（1.32s~1.46s）
		var shards_i := _create_ice_shard_particles(
			8 if is_heavy else 5,
			1.38 if is_heavy else 1.26,
			Vector3(0.0, 0.35, 0.92),
			66.0,
			2.4,
			6.4,
			-13.2,
			0.52,
			1.18,
			Vector3(0.62 if is_heavy else 0.72, 0.30 if is_heavy else 0.18, 0.26)
		)
		root_i.add_child(shards_i)
		shards_i.restart()
		shards_i.emitting = true

		var mist_i := _create_ice_mist_particles(
			6 if is_heavy else 4,
			1.44 if is_heavy else 1.32,
			Vector3(0.0, -0.42, 0.65),
			56.0,
			0.35,
			1.10,
			-0.48,
			0.62,
			1.15,
			Vector3(0.60, 0.22, 0.32)
		)
		root_i.add_child(mist_i)
		mist_i.restart()
		mist_i.emitting = true

		var flakes_i := _create_ice_flake_particles(
			7 if is_heavy else 5,
			1.30 if is_heavy else 1.20,
			Vector3(0.0, 0.20, 0.88),
			72.0,
			0.9,
			2.6,
			-1.6,
			0.60,
			1.25,
			Vector3(0.58, 0.24, 0.24)
		)
		root_i.add_child(flakes_i)
		flakes_i.restart()
		flakes_i.emitting = true

		_schedule_free(parent, root_i, ICE_CONTAINER_SAFE_LIFE)
		return
	var is_fire := (element_type == &"fire")

	var root := Node3D.new()
	root.name = "LongBladeGaleFireTrailStep" if is_fire else "LongBladeGaleLightningTrailStep"
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), pos))

	if is_fire:
		# 沿轨迹适度洒落飞溅亮橙火星 + 轻暗灰尾烟（1.15s ~ 1.32s 余韵）
		var embers := GPUParticles3D.new()
		embers.emitting = false
		embers.local_coords = false
		embers.amount = 6 if is_heavy else 4
		embers.lifetime = 1.20 if is_heavy else 1.12
		embers.one_shot = true
		embers.explosiveness = 0.86
		embers.randomness = 0.44
		embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ep := ParticleProcessMaterial.new()
		ep.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		ep.emission_box_extents = Vector3(0.62 if is_heavy else 0.72, 0.34 if is_heavy else 0.20, 0.28)
		ep.direction = Vector3(0.0, 0.30, 1.0).normalized()
		ep.spread = 44.0
		ep.initial_velocity_min = 1.6
		ep.initial_velocity_max = 4.6
		ep.gravity = Vector3(0.0, -2.4, 0.0)
		ep.damping_min = 2.0
		ep.damping_max = 3.8
		ep.scale_min = 0.62
		ep.scale_max = 1.28
		embers.process_material = ep
		embers.draw_pass_1 = _cached_ember_quad
		embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		root.add_child(embers)
		embers.restart()
		embers.emitting = true

		var smoke := GPUParticles3D.new()
		smoke.emitting = false
		smoke.local_coords = false
		smoke.amount = 6 if is_heavy else 4
		smoke.lifetime = 1.32 if is_heavy else 1.18
		smoke.one_shot = true
		smoke.explosiveness = 0.82
		smoke.randomness = 0.38
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sp := ParticleProcessMaterial.new()
		sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		sp.emission_box_extents = Vector3(0.65, 0.28, 0.35)
		sp.direction = Vector3(0.0, 0.75, 0.65).normalized()
		sp.spread = 48.0
		sp.initial_velocity_min = 0.5
		sp.initial_velocity_max = 1.4
		sp.gravity = Vector3(0.0, 0.26, 0.0)
		sp.damping_min = 1.2
		sp.damping_max = 2.2
		sp.scale_min = 0.68
		sp.scale_max = 1.22
		sp.angular_velocity_min = -40.0
		sp.angular_velocity_max = 40.0
		smoke.process_material = sp
		smoke.draw_pass_1 = _cached_smoke_quad
		root.add_child(smoke)
		smoke.restart()
		smoke.emitting = true
	else:
		# 雷刀波沿途适度甩出细长白金/浅蓝金属焊花（无暗烟，1.02s 余韵）+ 贴地极细短促残电丝
		var sparks := GPUParticles3D.new()
		sparks.emitting = false
		sparks.local_coords = false
		sparks.amount = 7 if is_heavy else 4
		sparks.lifetime = 1.04 if is_heavy else 0.95
		sparks.one_shot = true
		sparks.explosiveness = 0.94
		sparks.randomness = 0.46
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sp := ParticleProcessMaterial.new()
		sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		sp.emission_box_extents = Vector3(0.58 if is_heavy else 0.70, 0.32 if is_heavy else 0.18, 0.24)
		sp.direction = Vector3(0.0, 0.22, 1.0).normalized()
		sp.spread = 78.0
		sp.initial_velocity_min = 4.2
		sp.initial_velocity_max = 11.4
		sp.gravity = Vector3(0.0, -7.2, 0.0)
		sp.damping_min = 3.0
		sp.damping_max = 5.4
		sp.scale_min = 0.54
		sp.scale_max = 1.18
		sparks.process_material = sp
		sparks.draw_pass_1 = _cached_weld_quad
		sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		root.add_child(sparks)
		sparks.restart()
		sparks.emitting = true

		if is_heavy:
			var g_start := Vector3(pos.x, ground_y + 0.08, pos.z) - fwd * 0.55
			var g_end := Vector3(pos.x, ground_y + 0.08, pos.z) + fwd * 0.65
			spawn_lightning_delayed_wire(parent, g_start, g_end, 0.04, 0.22, 0.14, 0.95)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)

# ==============================================================================
# 槽位 4：断岳·巨月居合（蓄力巨月 / 多段大范围弧斩）
# 严禁调用任何环绕火壁、大面积圆盘裂地、天降垂直落雷！
# ==============================================================================

static func spawn_colossal_charge_cue(parent: Node, hilt_pos: Vector3, body_pos: Vector3,
		dir: Vector3, element_type: StringName, is_peak: bool) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_shared_resources()
	if element_type == &"ink":
		var fwd_k := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
		var up_k := Vector3.UP if absf(fwd_k.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
		var root_k := Node3D.new()
		root_k.name = "LongBladeColossalChargeInk"
		_attach_global(parent, root_k, Transform3D(Basis.looking_at(fwd_k, up_k), hilt_pos))
		VFX.spawn_ink_droplets_burst(root_k, hilt_pos, Vector3.UP, 6 if is_peak else 4, 0.65, 95.0, 0.6, 1.8, 0.75)
		VFX.spawn_ink_mist_burst(root_k, Vector3(body_pos.x, body_pos.y, body_pos.z), 3 if is_peak else 2, 0.95, 0.45, 0.82)
		var light_k := OmniLight3D.new()
		light_k.shadow_enabled = false
		light_k.light_color = Color(0.86, 0.90, 0.96)
		light_k.light_energy = 0.85 if is_peak else 0.62
		light_k.omni_range = 2.2
		light_k.omni_attenuation = 1.85
		root_k.add_child(light_k)
		var ltw_k := light_k.create_tween()
		ltw_k.tween_property(light_k, "light_energy", 0.0, 0.24).set_ease(Tween.EASE_OUT)
		ltw_k.tween_callback(func() -> void:
			if is_instance_valid(light_k):
				light_k.visible = false)
		_schedule_free(parent, root_k, INK_CONTAINER_SAFE_LIFE)
		return root_k
	if element_type == &"ice":
		var fwd_i := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
		var up_i := Vector3.UP if absf(fwd_i.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
		var root_i := Node3D.new()
		root_i.name = "LongBladeColossalChargeIce"
		_attach_global(parent, root_i, Transform3D(Basis.looking_at(fwd_i, up_i), hilt_pos))

		if is_peak:
			_spawn_ice_burst_flash(parent, hilt_pos, fwd_i, 0.88, 0.22)
		# 蓄力时刀周聚拢内收冷雾与微霜（radial_accel < 0 向刀周内收）
		var mist_i := _create_ice_mist_particles(12 if is_peak else 10, 0.85 if is_peak else 1.05, Vector3(0.0, -0.25, 0.0), 150.0, 0.25, 0.85, -0.22, 0.68, 1.25, Vector3.ZERO, 0.82 if not is_peak else 0.56, -2.6)
		root_i.add_child(mist_i)
		mist_i.restart()
		mist_i.emitting = true

		var frost_i := _create_ice_shard_particles(16 if is_peak else 12, 0.68 if is_peak else 0.88, Vector3(0.0, 0.15, -0.3), 170.0, 0.35, 1.35, -0.5, 0.32, 0.64, Vector3.ZERO, 0.78 if not is_peak else 0.48)
		(frost_i.process_material as ParticleProcessMaterial).radial_accel_min = -4.6
		(frost_i.process_material as ParticleProcessMaterial).radial_accel_max = -2.4
		root_i.add_child(frost_i)
		frost_i.restart()
		frost_i.emitting = true

		var light_i := OmniLight3D.new()
		light_i.shadow_enabled = false
		light_i.light_color = Color(0.58, 0.93, 1.0)
		light_i.light_energy = 3.8 if is_peak else 2.8
		light_i.omni_range = 5.2
		root_i.add_child(light_i)
		var ltw_i := light_i.create_tween()
		ltw_i.tween_property(light_i, "light_energy", 0.0, 0.24 if is_peak else 0.34).set_ease(Tween.EASE_OUT)
		ltw_i.tween_callback(func() -> void:
			if is_instance_valid(light_i):
				light_i.visible = false)

		_schedule_free(parent, root_i, ICE_CONTAINER_SAFE_LIFE)
		return root_i
	var is_fire := (element_type == &"fire")
	var fwd := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_ref := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var root := Node3D.new()
	root.name = "LongBladeColossalChargeFire" if is_fire else "LongBladeColossalChargeLightning"
	_attach_global(parent, root, Transform3D(Basis.looking_at(fwd, up_ref), hilt_pos))

	if is_fire:
		var embers := GPUParticles3D.new()
		embers.emitting = false
		embers.local_coords = false
		embers.amount = 12 if is_peak else 10
		embers.lifetime = 0.65 if is_peak else 0.85
		embers.one_shot = true
		embers.explosiveness = 0.76
		embers.randomness = 0.42
		embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ep := ParticleProcessMaterial.new()
		ep.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		ep.emission_sphere_radius = 0.48 if is_peak else 0.72
		ep.direction = Vector3(0.0, 0.72, -0.35).normalized()
		ep.spread = 110.0
		ep.initial_velocity_min = 1.0
		ep.initial_velocity_max = 3.2
		ep.gravity = Vector3(0.0, 0.9, 0.0)
		ep.damping_min = 2.0
		ep.damping_max = 3.8
		ep.scale_min = 0.65
		ep.scale_max = 1.28
		embers.process_material = ep
		embers.draw_pass_1 = _cached_ember_quad
		embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		root.add_child(embers)
		embers.restart()
		embers.emitting = true

		if not is_peak:
			var smoke := GPUParticles3D.new()
			smoke.emitting = false
			smoke.local_coords = false
			smoke.amount = 10
			smoke.lifetime = 0.95
			smoke.one_shot = true
			smoke.explosiveness = 0.72
			smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sp := ParticleProcessMaterial.new()
			sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			sp.emission_sphere_radius = 0.65
			sp.direction = Vector3.UP
			sp.spread = 55.0
			sp.initial_velocity_min = 0.4
			sp.initial_velocity_max = 1.2
			sp.gravity = Vector3(0.0, 0.35, 0.0)
			sp.scale_min = 0.75
			sp.scale_max = 1.35
			smoke.process_material = sp
			smoke.draw_pass_1 = _cached_smoke_quad
			smoke.global_position = body_pos + Vector3.UP * 0.45
			root.add_child(smoke)
			smoke.restart()
			smoke.emitting = true

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(1.0, 0.48, 0.12)
		light.light_energy = 3.4 if is_peak else 2.6
		light.omni_range = 4.6
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_property(light, "light_energy", 0.0, 0.24 if is_peak else 0.34).set_ease(Tween.EASE_OUT)
		ltw.tween_callback(func() -> void:
			if is_instance_valid(light):
				light.visible = false)
	else:
		_spawn_lightning_burst_flash(parent, hilt_pos, fwd, 0.92 if is_peak else 0.68, 0.18)
		var sparks := GPUParticles3D.new()
		sparks.emitting = false
		sparks.local_coords = false
		sparks.amount = 10 if is_peak else 8
		sparks.lifetime = 0.52
		sparks.one_shot = true
		sparks.explosiveness = 0.92
		sparks.randomness = 0.45
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sp := ParticleProcessMaterial.new()
		sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		sp.emission_sphere_radius = 0.32
		sp.direction = Vector3(0.0, 0.3, -1.0).normalized()
		sp.spread = 150.0
		sp.initial_velocity_min = 3.6
		sp.initial_velocity_max = 9.2
		sp.gravity = Vector3(0.0, -6.5, 0.0)
		sp.damping_min = 3.0
		sp.damping_max = 5.2
		sp.scale_min = 0.50
		sp.scale_max = 1.05
		sparks.process_material = sp
		sparks.draw_pass_1 = _cached_weld_quad
		sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		root.add_child(sparks)
		sparks.restart()
		sparks.emitting = true

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(0.64, 0.88, 1.0)
		light.light_energy = 4.4 if is_peak else 3.2
		light.omni_range = 5.2
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_property(light, "light_energy", 0.0, 0.14).set_ease(Tween.EASE_OUT)
		ltw.tween_callback(func() -> void:
			if is_instance_valid(light):
				light.visible = false)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

static func spawn_colossal_draw_slash(parent: Node, body_pos: Vector3, dir: Vector3,
		element_type: StringName, anchor_getter: Callable = Callable()) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	_ensure_shared_resources()
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(-6.0))
	var origin := body_pos + Vector3.UP * 1.08

	if element_type == &"fire":
		# 放大 3D 连续火弧母版，强化外翻热浪、暗灰浓烟衬底与大撮向前甩出的拉丝火星（绝不加环绕火壁）
		VFX.spawn_cinematic_fire_slash_wave(parent, origin, arc_basis, {
			"arc_deg": 208.0,
			"hit_radius": 3.25,
			"outer_expand_ratio": 1.035,
			"inner_radius": 0.96,
			"sweep_dir_sign": -1.0,
			"stereo_thickness": 0.48,
			"duration": 0.72,
			"sweep_duration": 0.17,
			"erode_start_time": 0.32,
			"height_offset": 1.08,
			"ground_y": body_pos.y,
			"anchor_getter": anchor_getter,
			"core_hdr": 1.94,
			"lead_edge_boost": 0.46,
			"smoke_amount": 28,
			"smoke_lifetime": 0.88,
			"ember_amount": 24,
			"ember_lifetime": 0.50,
			"light_energy": 4.4,
		})
	elif element_type == &"lightning":
		# 先挥出极锐高亮蓝白巨型主电鞭切开扇面
		_spawn_lightning_burst_flash(parent, origin + fwd * 0.65, fwd, 1.24, 0.24)
		VFX.spawn_cinematic_lightning_slash_wave(parent, origin, arc_basis, {
			"arc_deg": 208.0,
			"hit_radius": 3.25,
			"outer_expand_ratio": 1.025,
			"inner_radius": 1.25,
			"sweep_dir_sign": -1.0,
			"stereo_thickness": 0.32,
			"duration": 0.42,
			"sweep_duration": 0.12,
			"erode_start_time": 0.18,
			"height_offset": 1.08,
			"ground_y": body_pos.y,
			"anchor_getter": anchor_getter,
			"core_hdr": 1.50,
			"lead_edge_boost": 0.18,
			"ion_opacity": 0.055,
			"weld_spark_amount": 26,
			"weld_spark_lifetime": 0.30,
			"light_energy": 6.0,
			"light_flash_duration": 0.076,
		})
		# 紧接着沿同扇面轨迹延迟 0.05s 叠加一层高频闪烁的细碎残电丝网（绝不劈天降落雷）
		var arc_pts: Array[Vector3] = []
		var span := deg_to_rad(188.0)
		for i in range(6):
			var u := float(i) / 5.0
			var ang := lerpf(-span * 0.5, span * 0.5, u)
			var local_p := Vector3(sin(ang) * 3.15, 0.0, -cos(ang) * 3.15)
			arc_pts.append(origin + arc_basis * local_p)
		spawn_lightning_residual_arc_web(parent, arc_pts, 0.05, 0.36, 0.20, 1.12)
	elif element_type == &"ice":
		# 大幅加宽加厚的固态青白巨型冰晶弧，峰值冻结定格 0.16s + 外缘凝结大型 3D 半透明青白冰棘簇，随后大块剥落崩解
		VFX.spawn_cinematic_ice_slash_wave(parent, origin, arc_basis, {
			"arc_deg": 212.0,
			"hit_radius": 3.35,
			"outer_expand_ratio": 1.036,
			"inner_radius": 0.92,
			"sweep_dir_sign": -1.0,
			"stereo_thickness": 0.60,
			"duration": 0.88,
			"sweep_duration": 0.16,
			"freeze_hold": 0.16,
			"height_offset": 1.08,
			"ground_y": body_pos.y,
			"anchor_getter": anchor_getter,
			"core_hdr": 1.18,
			"lead_edge_boost": 0.22,
			"flow_speed_a": 0.06,
			"flow_speed_b": 0.10,
			"crystal_tile_u": 1.55,
			"crystal_tile_v": 0.88,
			"spawn_arc_spikes": true,
			"spike_count": 8,
			"spike_scale": 1.18,
			"mist_amount": 32,
			"mist_lifetime": 1.46,
			"shard_amount": 44,
			"shard_lifetime": 1.44,
			"flake_amount": 30,
			"bounce_shard_amount": 24,
			"shatter_shard_amount": 26,
			"light_energy": 3.6,
			"container_life": ICE_CONTAINER_SAFE_LIFE,
		})
	elif element_type == &"ink":
		# 宽厚饱满的泼墨巨弧（强化黑白笔刷拉丝张力），峰值短促凝顿 0.08s 留出书法顿笔韵味，随后整道巨弧拉出枯笔飞白散去，配 12~16 滴飞溅墨点
		VFX.spawn_cinematic_ink_slash_wave(parent, origin, arc_basis, {
			"arc_deg": 212.0,
			"hit_radius": 3.35,
			"outer_expand_ratio": 1.036,
			"inner_radius": 0.92,
			"sweep_dir_sign": -1.0,
			"stereo_thickness": 0.60,
			"duration": 0.78,
			"sweep_duration": 0.15,
			"brush_hold": 0.08,
			"height_offset": 1.08,
			"ground_y": body_pos.y,
			"anchor_getter": anchor_getter,
			"flow_tile_u": 1.42,
			"white_edge_boost": 0.32,
			"droplet_amount": 14,
			"droplet_lifetime": 1.38,
			"droplet_scale": 1.18,
			"mist_amount": 4,
			"mist_lifetime": 1.50,
			"mist_scale": 1.08,
			"light_energy": 1.05,
			"container_life": INK_CONTAINER_SAFE_LIFE,
		})

static func create_colossal_wave_visual(wave_node: Node3D, element_type: StringName) -> Dictionary:
	var result := {
		"outer_mat": null,
		"core_mat": null,
		"light": null,
	}
	if DisplayServer.get_name() == "headless" or not is_instance_valid(wave_node):
		return result
	_ensure_shared_resources()

	var is_fire := (element_type == &"fire")
	var mesh_3d := _get_colossal_3d_mesh()

	if element_type == &"ink":
		var seed_k := randf_range(0.0, 56.0)
		var dark_mat_k := ShaderMaterial.new()
		dark_mat_k.shader = SHADER_INK_SLASH
		dark_mat_k.set_shader_parameter("shader_role", 0)
		dark_mat_k.set_shader_parameter("arc_layer_mode", 1)
		dark_mat_k.set_shader_parameter("ink_arc_tex", VFX.get_ink_slash_arc_texture())
		dark_mat_k.set_shader_parameter("marble_flow_tex", VFX.get_ink_marble_flow_texture())
		dark_mat_k.set_shader_parameter("erosion_noise_tex", VFX.get_fire_slash_erosion_texture())
		dark_mat_k.set_shader_parameter("brush_noise_tex", VFX.get_ink_brush_noise_texture())
		dark_mat_k.set_shader_parameter("flow_tile_u", 1.42)
		dark_mat_k.set_shader_parameter("seed_offset", seed_k)
		dark_mat_k.set_shader_parameter("dark_floor", 0.030)
		dark_mat_k.set_shader_parameter("depth_softness", 0.24)
		dark_mat_k.set_shader_parameter("sweep_head", 1.18)
		dark_mat_k.set_shader_parameter("sweep_tail", 0.0)
		dark_mat_k.set_shader_parameter("dissolve_progress", 0.0)
		dark_mat_k.render_priority = 3
		var dark_mi_k := MeshInstance3D.new()
		dark_mi_k.mesh = mesh_3d
		dark_mi_k.material_override = dark_mat_k
		dark_mi_k.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dark_mi_k.scale = Vector3(1.02, 1.38, 1.12)
		wave_node.add_child(dark_mi_k)

		var ink_mat := ShaderMaterial.new()
		ink_mat.shader = SHADER_INK_SLASH
		ink_mat.set_shader_parameter("shader_role", 0)
		ink_mat.set_shader_parameter("arc_layer_mode", 2)
		ink_mat.set_shader_parameter("ink_arc_tex", VFX.get_ink_slash_arc_texture())
		ink_mat.set_shader_parameter("marble_flow_tex", VFX.get_ink_marble_flow_texture())
		ink_mat.set_shader_parameter("erosion_noise_tex", VFX.get_fire_slash_erosion_texture())
		ink_mat.set_shader_parameter("brush_noise_tex", VFX.get_ink_brush_noise_texture())
		ink_mat.set_shader_parameter("flow_tile_u", 1.42)
		ink_mat.set_shader_parameter("seed_offset", seed_k + 0.14)
		ink_mat.set_shader_parameter("dark_floor", 0.030)
		ink_mat.set_shader_parameter("white_edge_boost", 0.32)
		ink_mat.set_shader_parameter("depth_softness", 0.24)
		ink_mat.set_shader_parameter("sweep_head", 1.18)
		ink_mat.set_shader_parameter("sweep_tail", 0.0)
		ink_mat.set_shader_parameter("dissolve_progress", 0.0)
		ink_mat.render_priority = 4
		var ink_mi := MeshInstance3D.new()
		ink_mi.mesh = mesh_3d
		ink_mi.material_override = ink_mat
		ink_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ink_mi.scale = Vector3(1.0, 1.32, 1.10)
		wave_node.add_child(ink_mi)

		var ink_light := OmniLight3D.new()
		ink_light.shadow_enabled = false
		ink_light.light_color = Color(0.86, 0.90, 0.96)
		ink_light.light_energy = 0.95
		ink_light.omni_range = 3.4
		ink_light.omni_attenuation = 1.85
		ink_light.position = Vector3(0.0, 0.22, -1.35)
		wave_node.add_child(ink_light)

		result["outer_mat"] = ink_mat
		result["core_mat"] = dark_mat_k
		result["light"] = ink_light
		return result

	if element_type == &"ice":
		var ice_mat := ShaderMaterial.new()
		ice_mat.shader = SHADER_ICE_SLASH
		ice_mat.set_shader_parameter("shader_role", 0)
		ice_mat.set_shader_parameter("ice_arc_tex", VFX.get_ice_slash_arc_texture())
		ice_mat.set_shader_parameter("crystal_noise_tex", VFX.get_ice_crystal_noise_texture())
		ice_mat.set_shader_parameter("ice_lut", VFX.get_ice_slash_lut())
		ice_mat.set_shader_parameter("flow_tile_u", 1.55)
		ice_mat.set_shader_parameter("crystal_tile_u", 1.55)
		ice_mat.set_shader_parameter("crystal_tile_v", 0.88)
		ice_mat.set_shader_parameter("flow_speed_a", 0.025)
		ice_mat.set_shader_parameter("flow_speed_b", 0.04)
		ice_mat.set_shader_parameter("refraction_strength", 0.004)
		ice_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		ice_mat.set_shader_parameter("core_hdr", 1.08)
		ice_mat.set_shader_parameter("lead_edge_boost", 0.16)
		ice_mat.set_shader_parameter("depth_softness", 0.26)
		ice_mat.set_shader_parameter("sweep_head", 1.18)
		ice_mat.set_shader_parameter("sweep_tail", 0.0)
		ice_mat.set_shader_parameter("dissolve_progress", 0.0)
		ice_mat.set_shader_parameter("freeze_glint", 0.16)
		ice_mat.render_priority = 3

		var ice_mi := MeshInstance3D.new()
		ice_mi.mesh = mesh_3d
		ice_mi.material_override = ice_mat
		ice_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ice_mi.scale = Vector3(1.0, 1.32, 1.10)
		wave_node.add_child(ice_mi)

		var ice_light := OmniLight3D.new()
		ice_light.shadow_enabled = false
		ice_light.light_color = Color(0.62, 0.96, 0.94)
		ice_light.light_energy = 2.8
		ice_light.omni_range = 11.5
		ice_light.position = Vector3(0.0, 0.22, -1.35)
		wave_node.add_child(ice_light)

		result["outer_mat"] = ice_mat
		result["core_mat"] = null
		result["light"] = ice_light
		return result

	var main_mat := ShaderMaterial.new()
	if is_fire:
		main_mat.shader = SHADER_FIRE_SLASH
		main_mat.set_shader_parameter("shader_role", 0)
		main_mat.set_shader_parameter("flow_tex", VFX.get_fire_slash_flow_texture())
		main_mat.set_shader_parameter("erosion_tex", VFX.get_fire_slash_erosion_texture())
		main_mat.set_shader_parameter("blackbody_lut", VFX.get_fire_slash_blackbody_lut())
		main_mat.set_shader_parameter("flow_tile_u", 3.40)
		main_mat.set_shader_parameter("erosion_tile_u", 4.10)
		main_mat.set_shader_parameter("flow_speed_a", 2.85)
		main_mat.set_shader_parameter("flow_speed_b", 4.60)
		main_mat.set_shader_parameter("distortion_strength", 0.135)
		main_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		main_mat.set_shader_parameter("core_hdr", 1.92)
		main_mat.set_shader_parameter("lead_edge_boost", 0.46)
		main_mat.set_shader_parameter("depth_softness", 0.28)
		main_mat.set_shader_parameter("sweep_head", 1.18)
		main_mat.set_shader_parameter("sweep_tail", 0.0)
		main_mat.set_shader_parameter("dissolve_progress", 0.0)
		main_mat.render_priority = 3
	else:
		main_mat.shader = SHADER_LIGHTNING_SLASH
		main_mat.set_shader_parameter("shader_role", 0)
		main_mat.set_shader_parameter("arc_tex", VFX.get_lightning_slash_arc_texture())
		main_mat.set_shader_parameter("jitter_noise_tex", VFX.get_lightning_slash_jitter_texture())
		main_mat.set_shader_parameter("lightning_lut", VFX.get_lightning_slash_lut())
		main_mat.set_shader_parameter("flow_tile_u", 4.20)
		main_mat.set_shader_parameter("jitter_tile_u", 6.20)
		main_mat.set_shader_parameter("flow_speed_a", 6.40)
		main_mat.set_shader_parameter("flow_speed_b", 10.80)
		main_mat.set_shader_parameter("distortion_strength", 0.085)
		main_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		main_mat.set_shader_parameter("core_hdr", 1.48)
		main_mat.set_shader_parameter("lead_edge_boost", 0.18)
		main_mat.set_shader_parameter("depth_softness", 0.26)
		main_mat.set_shader_parameter("sweep_head", 1.18)
		main_mat.set_shader_parameter("sweep_tail", 0.0)
		main_mat.set_shader_parameter("dissolve_progress", 0.0)
		main_mat.render_priority = 3

	var main_mi := MeshInstance3D.new()
	main_mi.mesh = mesh_3d
	main_mi.material_override = main_mat
	main_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not is_fire:
		main_mi.scale = Vector3(1.0, 0.58, 1.0)
	wave_node.add_child(main_mi)

	var sub_mat: ShaderMaterial = null
	if not is_fire:
		# 雷巨月极淡冷蓝电离底（压低不透明度，绝不发糊）
		sub_mat = ShaderMaterial.new()
		sub_mat.shader = SHADER_LIGHTNING_SLASH
		sub_mat.set_shader_parameter("shader_role", 1)
		sub_mat.set_shader_parameter("jitter_noise_tex", VFX.get_lightning_slash_jitter_texture())
		sub_mat.set_shader_parameter("jitter_tile_u", 4.4)
		sub_mat.set_shader_parameter("flow_speed_a", 5.2)
		sub_mat.set_shader_parameter("flow_speed_b", 8.6)
		sub_mat.set_shader_parameter("ion_opacity", 0.06)
		sub_mat.set_shader_parameter("depth_softness", 0.28)
		sub_mat.set_shader_parameter("sweep_head", 1.18)
		sub_mat.set_shader_parameter("sweep_tail", 0.0)
		sub_mat.set_shader_parameter("dissolve_progress", 0.0)
		sub_mat.render_priority = 2
		var ion_mi := MeshInstance3D.new()
		ion_mi.mesh = mesh_3d
		ion_mi.material_override = sub_mat
		ion_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ion_mi.scale = Vector3(1.0, 0.50, 1.0)
		wave_node.add_child(ion_mi)

	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(1.0, 0.46, 0.10) if is_fire else Color(0.60, 0.88, 1.0)
	light.light_energy = 3.6 if is_fire else 4.2
	light.omni_range = 11.0
	light.position = Vector3(0.0, 0.20, -1.35)
	wave_node.add_child(light)

	result["outer_mat"] = main_mat
	result["core_mat"] = sub_mat
	result["light"] = light
	return result

static func spawn_colossal_wave_scrape(parent: Node, arc_pts: Array[Vector3], dir: Vector3,
		ground_y: float, element_type: StringName) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent) or arc_pts.is_empty():
		return
	_ensure_shared_resources()
	var is_fire := (element_type == &"fire")
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	var mid_pt := arc_pts[arc_pts.size() / 2]
	var root := Node3D.new()
	root.name = "LongBladeColossalScrapeFire" if is_fire else ("LongBladeColossalScrapeIce" if element_type == &"ice" else ("LongBladeColossalScrapeInk" if element_type == &"ink" else "LongBladeColossalScrapeLightning"))
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), mid_pt))

	if element_type == &"ink":
		# 沿途克制甩落少量重黑墨点（总计 4~6 滴）
		var drop_per_pt: int = maxi(1, int(floor(6.0 / maxf(float(arc_pts.size()), 1.0))))
		for pt in arc_pts:
			VFX.spawn_ink_droplets_burst(root, pt, (fwd * 0.65 + Vector3.UP * 0.35).normalized(), drop_per_pt, 1.25, 44.0, 2.6, 5.8, 1.05)
		_schedule_free(parent, root, INK_CONTAINER_SAFE_LIFE)
		return

	if element_type == &"ice":
		for pt in arc_pts:
			var shards_i := _create_ice_shard_particles(6, 1.36, Vector3(0.0, 0.42, -0.90), 62.0, 2.8, 7.6, -13.4, 0.68, 1.42, Vector3.ZERO, 0.38)
			root.add_child(shards_i)
			shards_i.global_position = pt
			shards_i.restart()
			shards_i.emitting = true

			var mist_i := _create_ice_mist_particles(5, 1.44, Vector3(0.0, -0.35, 0.35), 58.0, 0.40, 1.25, -0.46, 0.85, 1.48, Vector3.ZERO, 0.52)
			root.add_child(mist_i)
			mist_i.global_position = Vector3(pt.x, ground_y + 0.34, pt.z)
			mist_i.restart()
			mist_i.emitting = true
		_schedule_free(parent, root, ICE_CONTAINER_SAFE_LIFE)
		return

	if is_fire:
		for pt in arc_pts:
			var embers := GPUParticles3D.new()
			embers.emitting = false
			embers.local_coords = false
			embers.amount = 4
			embers.lifetime = 1.20
			embers.one_shot = true
			embers.explosiveness = 0.84
			embers.randomness = 0.45
			embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ep := ParticleProcessMaterial.new()
			ep.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			ep.emission_sphere_radius = 0.38
			ep.direction = Vector3(0.0, 0.28, -1.0).normalized()
			ep.spread = 48.0
			ep.initial_velocity_min = 3.2
			ep.initial_velocity_max = 8.4
			ep.gravity = Vector3(0.0, -2.2, 0.0)
			ep.damping_min = 2.0
			ep.damping_max = 3.8
			ep.scale_min = 0.72
			ep.scale_max = 1.48
			embers.process_material = ep
			embers.draw_pass_1 = _cached_ember_quad
			embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
			root.add_child(embers)
			embers.global_position = pt
			embers.restart()
			embers.emitting = true

			var smoke := GPUParticles3D.new()
			smoke.emitting = false
			smoke.local_coords = false
			smoke.amount = 5
			smoke.lifetime = 1.38
			smoke.one_shot = true
			smoke.explosiveness = 0.78
			smoke.randomness = 0.40
			smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sp := ParticleProcessMaterial.new()
			sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			sp.emission_sphere_radius = 0.55
			sp.direction = Vector3(0.0, 0.85, 0.35).normalized()
			sp.spread = 52.0
			sp.initial_velocity_min = 0.5
			sp.initial_velocity_max = 1.5
			sp.gravity = Vector3(0.0, 0.30, 0.0)
			sp.damping_min = 1.2
			sp.damping_max = 2.0
			sp.scale_min = 0.85
			sp.scale_max = 1.55
			sp.angular_velocity_min = -42.0
			sp.angular_velocity_max = 42.0
			smoke.process_material = sp
			smoke.draw_pass_1 = _cached_smoke_quad
			root.add_child(smoke)
			smoke.global_position = Vector3(pt.x, ground_y + 0.36, pt.z)
			smoke.restart()
			smoke.emitting = true
	else:
		for pt in arc_pts:
			var sparks := GPUParticles3D.new()
			sparks.emitting = false
			sparks.local_coords = false
			sparks.amount = 5
			sparks.lifetime = 0.98
			sparks.one_shot = true
			sparks.explosiveness = 0.94
			sparks.randomness = 0.45
			sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sp := ParticleProcessMaterial.new()
			sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			sp.emission_sphere_radius = 0.34
			sp.direction = Vector3(0.0, 0.24, -1.0).normalized()
			sp.spread = 86.0
			sp.initial_velocity_min = 4.6
			sp.initial_velocity_max = 12.6
			sp.gravity = Vector3(0.0, -7.4, 0.0)
			sp.damping_min = 3.0
			sp.damping_max = 5.4
			sp.scale_min = 0.56
			sp.scale_max = 1.24
			sparks.process_material = sp
			sparks.draw_pass_1 = _cached_weld_quad
			sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
			root.add_child(sparks)
			sparks.global_position = pt
			sparks.restart()
			sparks.emitting = true

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)

static func spawn_colossal_wave_detonate(parent: Node, arc_pts: Array[Vector3], dir: Vector3,
		ground_y: float, element_type: StringName) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent) or arc_pts.is_empty():
		return null
	_ensure_shared_resources()
	var is_fire := (element_type == &"fire")
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var mid_pt := arc_pts[arc_pts.size() / 2]

	var root := Node3D.new()
	root.name = "LongBladeColossalDetonateFire" if is_fire else ("LongBladeColossalDetonateIce" if element_type == &"ice" else ("LongBladeColossalDetonateInk" if element_type == &"ink" else "LongBladeColossalDetonateLightning"))
	_attach_global(parent, root, Transform3D(Basis(Vector3.UP, yaw), mid_pt))

	if element_type == &"ink":
		# 终点干笔飞白散去：严格控制在 12~16 滴飞溅墨点 + 4~5 团低矮淡墨烟 + 极轻冷月白微光
		var pt_n: int = maxi(arc_pts.size(), 1)
		var drop_each: int = clampi(int(round(14.0 / float(pt_n))), 2, 4)
		for idx in range(arc_pts.size()):
			var pt := arc_pts[idx]
			VFX.spawn_ink_droplets_burst(root, pt, (fwd * 0.55 + Vector3.UP * 0.55).normalized(), drop_each, 1.35, 60.0, 3.6, 8.2, 1.18)
		VFX.spawn_ink_mist_burst(root, Vector3(mid_pt.x, ground_y, mid_pt.z), 4, 1.55, 2.2, 1.12)
		var light_k := OmniLight3D.new()
		light_k.shadow_enabled = false
		light_k.light_color = Color(0.86, 0.90, 0.96)
		light_k.light_energy = 0.95
		light_k.omni_range = 3.4
		light_k.omni_attenuation = 1.85
		light_k.position = Vector3(0.0, 0.42, 0.0)
		root.add_child(light_k)
		var ltw_k := light_k.create_tween()
		ltw_k.tween_method(func(u: float) -> void:
			if is_instance_valid(light_k):
				light_k.light_energy = 0.95 * pow(1.0 - u, 1.7)
		, 0.0, 1.0, 0.45)
		ltw_k.tween_callback(func() -> void:
			if is_instance_valid(light_k):
				light_k.visible = false)
		_schedule_free(parent, root, INK_CONTAINER_SAFE_LIFE)
		return root

	if element_type == &"ice":
		# 整道 15m 巨弧终点冻结凝滞后：沿弧刃全长破土凝结一排大型错落倾斜 3D 青白冰棘，定格片刻后随巨弧大块剥落崩解（零圆环壁/裂地/落雷/白细线）
		for idx in range(arc_pts.size()):
			var pt := arc_pts[idx]
			var sp_pos := Vector3(pt.x, ground_y, pt.z)
			var sp_sc := randf_range(1.10, 1.48)
			VFX.spawn_ice_spike_cluster(parent, sp_pos, fwd, Vector3(sp_sc, sp_sc * randf_range(0.95, 1.32), sp_sc), 0.07, 0.16, 0.30, 0.0, false)

			var shards_i := _create_ice_shard_particles(11, 1.44, Vector3(0.0, 0.45, -0.89), 86.0, 4.6, 13.2, -13.8, 0.78, 1.65, Vector3.ZERO, 0.58)
			root.add_child(shards_i)
			shards_i.global_position = pt
			shards_i.restart()
			shards_i.emitting = true

			var flakes_i := _create_ice_flake_particles(8, 1.38, Vector3(0.0, 0.35, -0.60), 92.0, 1.2, 3.4, -1.5, 0.72, 1.45, Vector3.ZERO, 0.62)
			root.add_child(flakes_i)
			flakes_i.global_position = pt
			flakes_i.restart()
			flakes_i.emitting = true

			var mist_i := _create_ice_mist_particles(8, 1.48, Vector3(0.0, -0.38, -0.35), 82.0, 0.75, 2.30, -0.50, 1.02, 1.78, Vector3.ZERO, 0.68)
			root.add_child(mist_i)
			mist_i.global_position = Vector3(pt.x, ground_y + 0.48, pt.z)
			mist_i.restart()
			mist_i.emitting = true

		var light_i := OmniLight3D.new()
		light_i.shadow_enabled = false
		light_i.light_color = Color(0.62, 0.96, 0.94)
		light_i.light_energy = 4.0
		light_i.omni_range = 13.0
		light_i.position = Vector3(0.0, 0.42, 0.0)
		root.add_child(light_i)
		var ltw_i := light_i.create_tween()
		ltw_i.tween_method(func(u: float) -> void:
			if is_instance_valid(light_i):
				light_i.light_energy = 4.0 * pow(1.0 - u, 1.65)
		, 0.0, 1.0, 0.56)
		ltw_i.tween_callback(func() -> void:
			if is_instance_valid(light_i):
				light_i.visible = false)

		_schedule_free(parent, root, ICE_CONTAINER_SAFE_LIFE)
		return root

	if is_fire:
		# 大撮向前甩出的拉丝火星 + 暗灰浓烟衬底 + 暖橙 OmniLight3D 收尾（绝不加环绕火壁、绝不加圆盘裂地）
		for idx in range(arc_pts.size()):
			var pt := arc_pts[idx]
			var embers := GPUParticles3D.new()
			embers.emitting = false
			embers.local_coords = false
			embers.amount = 9
			embers.lifetime = 1.36
			embers.one_shot = true
			embers.explosiveness = 0.92
			embers.randomness = 0.44
			embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ep := ParticleProcessMaterial.new()
			ep.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			ep.emission_sphere_radius = 0.62
			ep.direction = Vector3(0.0, 0.24, -1.0).normalized()
			ep.spread = 76.0
			ep.initial_velocity_min = 6.2
			ep.initial_velocity_max = 16.5
			ep.gravity = Vector3(0.0, -3.2, 0.0)
			ep.damping_min = 3.0
			ep.damping_max = 5.6
			ep.scale_min = 0.82
			ep.scale_max = 1.65
			embers.process_material = ep
			embers.draw_pass_1 = _cached_ember_quad
			embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
			root.add_child(embers)
			embers.global_position = pt
			embers.restart()
			embers.emitting = true

			var smoke := GPUParticles3D.new()
			smoke.emitting = false
			smoke.local_coords = false
			smoke.amount = 9
			smoke.lifetime = 1.48
			smoke.one_shot = true
			smoke.explosiveness = 0.85
			smoke.randomness = 0.38
			smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sp := ParticleProcessMaterial.new()
			sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			sp.emission_sphere_radius = 0.72
			sp.direction = Vector3(0.0, 0.65, -0.55).normalized()
			sp.spread = 82.0
			sp.initial_velocity_min = 1.2
			sp.initial_velocity_max = 3.4
			sp.gravity = Vector3(0.0, 0.38, 0.0)
			sp.damping_min = 1.5
			sp.damping_max = 2.6
			sp.scale_min = 1.05
			sp.scale_max = 1.90
			sp.angular_velocity_min = -48.0
			sp.angular_velocity_max = 48.0
			smoke.process_material = sp
			smoke.draw_pass_1 = _cached_smoke_quad
			root.add_child(smoke)
			smoke.global_position = Vector3(pt.x, ground_y + 0.55, pt.z)
			smoke.restart()
			smoke.emitting = true

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(1.0, 0.44, 0.08)
		light.light_energy = 6.2
		light.omni_range = 12.5
		light.position = Vector3(0.0, 0.45, 0.0)
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_method(func(u: float) -> void:
			if is_instance_valid(light):
				light.light_energy = 6.2 * pow(1.0 - u, 1.65) * (0.86 + 0.14 * sin(u * 52.0))
		, 0.0, 1.0, 0.76)
		ltw.tween_callback(func() -> void:
			if is_instance_valid(light):
				light.visible = false)
	else:
		# 雷巨月收尾：沿同 15m 弧轨迹叠加延迟 0.05s 高频闪烁的细碎残电丝网 + 四散焊花 + 短促冷白强闪光（绝不劈天降落雷）
		_spawn_lightning_burst_flash(parent, mid_pt, fwd, 1.45, 0.24)
		spawn_lightning_residual_arc_web(parent, arc_pts, 0.05, 0.40, 0.24, 1.18)

		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_color = Color(0.68, 0.90, 1.0)
		light.light_energy = 7.4
		light.omni_range = 13.0
		light.position = Vector3(0.0, 0.40, 0.0)
		root.add_child(light)
		var ltw := light.create_tween()
		ltw.tween_method(func(u: float) -> void:
			if is_instance_valid(light):
				light.light_energy = 7.4 * pow(1.0 - u, 2.2) * (0.72 + 0.28 * sin(u * 84.0))
		, 0.0, 1.0, 0.18)
		ltw.tween_callback(func() -> void:
			if is_instance_valid(light):
				light.visible = false)

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root

static func spawn_lightning_residual_arc_web(parent: Node, arc_pts: Array[Vector3],
		delay_s := 0.05, web_dur := 0.38, width_m := 0.22, weld_life := 1.14) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent) or arc_pts.size() < 2:
		return null
	_ensure_shared_resources()

	var root := Node3D.new()
	root.name = "LongBladeLightningResidualArcWeb"
	_attach_global(parent, root, Transform3D(Basis.IDENTITY, arc_pts[arc_pts.size() / 2]))

	var bolt_mesh := _get_straight_bolt_mesh()
	var total_t := delay_s + web_dur

	for i in range(arc_pts.size() - 1):
		var p0 := arc_pts[i]
		var p1 := arc_pts[i + 1]
		var seg_d := p1 - p0
		var seg_len := maxf(seg_d.length(), 0.25)
		var seg_dir := seg_d / seg_len
		var up_r := Vector3.UP if absf(seg_dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
		var seg_basis := Basis.looking_at(seg_dir, up_r)

		for sub_i in range(2):
			var mat := ShaderMaterial.new()
			mat.shader = SHADER_LIGHTNING_SLASH
			mat.set_shader_parameter("shader_role", 0)
			mat.set_shader_parameter("arc_tex", VFX.get_lightning_slash_arc_texture())
			mat.set_shader_parameter("jitter_noise_tex", VFX.get_lightning_slash_jitter_texture())
			mat.set_shader_parameter("lightning_lut", VFX.get_lightning_slash_lut())
			mat.set_shader_parameter("flow_tile_u", clampf(seg_len * 0.85, 1.4, 4.4))
			mat.set_shader_parameter("jitter_tile_u", 5.2)
			mat.set_shader_parameter("flow_speed_a", 9.6)
			mat.set_shader_parameter("flow_speed_b", 15.8)
			mat.set_shader_parameter("distortion_strength", 0.095)
			mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
			mat.set_shader_parameter("core_hdr", 1.52 if sub_i == 0 else 1.32)
			mat.set_shader_parameter("lead_edge_boost", 0.16)
			mat.set_shader_parameter("depth_softness", 0.20)
			mat.set_shader_parameter("sweep_head", 1.18)
			mat.set_shader_parameter("sweep_tail", 0.0)
			mat.set_shader_parameter("dissolve_progress", 1.0)
			mat.render_priority = 4

			var mi := MeshInstance3D.new()
			mi.mesh = bolt_mesh
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			var w := width_m if sub_i == 0 else width_m * 0.65
			var jitter_off := Vector3(0.0, 0.0, 0.0) if sub_i == 0 else Vector3(randf_range(-0.14, 0.14), randf_range(-0.12, 0.18), 0.0)
			var local_p0 := root.to_local(p0) + jitter_off
			mi.transform = Transform3D(seg_basis.scaled_local(Vector3(w, w, seg_len)), local_p0)
			root.add_child(mi)

			var tw := mi.create_tween()
			tw.tween_method(func(el: float) -> void:
				if not is_instance_valid(mi):
					return
				if el < delay_s:
					mi.visible = false
					return
				mi.visible = true
				var u := clampf((el - delay_s) / maxf(web_dur, 0.04), 0.0, 1.0)
				var strobe := _eval_lightning_strobe(u)
				mat.set_shader_parameter("dissolve_progress", pow(u, 0.85))
				mat.set_shader_parameter("core_hdr", clampf(1.12 + 0.62 * strobe, 1.0, 1.98))
			, 0.0, total_t, total_t)
			tw.tween_callback(func() -> void:
				if is_instance_valid(mi):
					mi.visible = false)

		# 每个节点四散高速金属焊花（余韵 1.05s ~ 1.20s，无暗烟）
		var mid_seg := p0.lerp(p1, 0.5)
		var sparks := GPUParticles3D.new()
		sparks.emitting = false
		sparks.local_coords = false
		sparks.amount = 7
		sparks.lifetime = clampf(weld_life, 0.96, 1.22)
		sparks.one_shot = true
		sparks.explosiveness = 0.95
		sparks.randomness = 0.46
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sp := ParticleProcessMaterial.new()
		sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		sp.emission_box_extents = Vector3(0.24, 0.24, seg_len * 0.42)
		sp.direction = Vector3(0.0, 0.35, 0.0)
		sp.spread = 165.0
		sp.initial_velocity_min = 5.2
		sp.initial_velocity_max = 14.5
		sp.gravity = Vector3(0.0, -7.8, 0.0)
		sp.damping_min = 3.0
		sp.damping_max = 5.6
		sp.scale_min = 0.56
		sp.scale_max = 1.28
		sparks.process_material = sp
		sparks.draw_pass_1 = _cached_weld_quad
		sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		root.add_child(sparks)
		sparks.global_transform = Transform3D(seg_basis, mid_seg)
		sparks.restart()
		sparks.emitting = true

	_schedule_free(parent, root, CONTAINER_SAFE_LIFE)
	return root
