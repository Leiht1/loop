extends Node3D

## 斩马刀专属无属性精修特效器（冷钢 / 液银 / 烟墨破风 / 碎岩震地，无任何元素色偏）。
## 对齐直剑高阶技能（月华斩 / 旋风斩）的着色器与几何精度：
## - 实时重型刀锋拖尾丝带（沿真实刀刃轨迹采样，含亚帧弧面插值）
## - 单刃大弧形冷钢月牙刀罡（moon_crescent_wave.glb + crescent_wave.gdshader）
## - 裂地重砸多层次特效（竖直单刃劈地月牙 + 7.6m 裂坑贴花 + 刀痕地裂 + 碎岩 + 扬尘 + 火星）
## - 360° 断浪横扫特效（大弧面刀罡环 + 飞白破风弯刃 + 贴地气刃风环 + 卷尘火星）

const LIGHT_SLASH_SHADER := preload("res://assets/vfx/common/light_slash.gdshader")
const CRESCENT_SHADER := preload("res://assets/vfx/moon_cleave/crescent_wave.gdshader")
const CRESCENT_GLB := preload("res://assets/vfx/moon_cleave/moon_crescent_wave.glb")
const WIND_BLADE_SHADER := preload("res://assets/vfx/spin_slash/wind_blade.gdshader")
const GROUND_RING_SHADER := preload("res://assets/vfx/spin_slash/ground_ring.gdshader")
const GROUND_CRATER_SHADER := preload("res://assets/vfx/common/ground_crater_slam.gdshader")
const GROUND_SCAR_SHADER := preload("res://assets/vfx/dash_slash/ground_scar.gdshader")
const GROUND_DUST_SHADER := preload("res://assets/vfx/dash_slash/ground_dust.gdshader")

const SILVER_CORE := Color(0.97, 0.98, 1.0)
const STEEL_EDGE := Color(0.66, 0.72, 0.80)
const WARM_STEEL := Color(0.96, 0.92, 0.82)

var weapon: Node3D
var crescent_mesh: Mesh
var wind_blade_mesh: ArrayMesh
var sweep_arc_mesh: ArrayMesh

# 实时世界空间刀锋拖尾丝带
var ribbon := ImmediateMesh.new()
var ribbon_visual: MeshInstance3D
var ribbon_mat: ShaderMaterial
var trail_active := false
var trail_life := 0.24
var trail_samples: Array = []
var prev_base := Vector3.ZERO
var prev_tip := Vector3.ZERO
var has_prev_sample := false

# 活跃的运动中大弧形刀罡 / 破风弯刃 / 地面气环
var active_waves: Array[Dictionary] = []
var active_blades: Array[Dictionary] = []
var active_nodes: Array[Node] = []

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	crescent_mesh = _extract_first_mesh(CRESCENT_GLB)
	wind_blade_mesh = _build_wind_blade_mesh()
	sweep_arc_mesh = _build_heavy_arc_mesh(240.0, 1.45, 3.15)

	ribbon_mat = ShaderMaterial.new()
	ribbon_mat.shader = LIGHT_SLASH_SHADER
	ribbon_mat.set_shader_parameter("core_color", SILVER_CORE)
	ribbon_mat.set_shader_parameter("edge_color", STEEL_EDGE)
	ribbon_mat.set_shader_parameter("emission_strength", 2.65)
	ribbon_mat.set_shader_parameter("opacity_scale", 0.92)
	ribbon_mat.set_shader_parameter("stage_boost", 0.85)
	ribbon_mat.render_priority = 2

	ribbon_visual = MeshInstance3D.new()
	ribbon_visual.mesh = ribbon
	ribbon_visual.material_override = ribbon_mat
	ribbon_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ribbon_visual)
	ribbon_visual.top_level = true
	ribbon_visual.global_transform = Transform3D.IDENTITY

func _exit_tree() -> void:
	clear_active_vfx()

func _get_world_host() -> Node:
	var p := get_parent()
	if p != null and p.get_parent() != null:
		return p.get_parent()
	return get_tree().current_scene if get_tree() != null else null

static func _extract_first_mesh(scene_res: PackedScene) -> Mesh:
	if scene_res == null:
		return null
	var inst := scene_res.instantiate()
	var found: Mesh = null
	for child in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh != null:
			found = mi.mesh
			break
	inst.free()
	return found

static func _build_wind_blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	const SEGMENTS := 24
	const ARC_SPAN := 1.85
	for i in range(SEGMENTS + 1):
		var u := float(i) / SEGMENTS
		var a := lerpf(-ARC_SPAN * 0.5, ARC_SPAN * 0.5, u)
		var arch := sin(u * PI)
		var outer_r := 1.15 + 0.16 * arch
		var inner_r := outer_r - (0.05 + 0.48 * pow(arch, 0.85))
		var lift := 0.08 * arch
		var dir := Vector3(cos(a), 0.0, sin(a))
		st.set_uv(Vector2(u, 0.0))
		st.add_vertex(dir * outer_r + Vector3.UP * lift)
		st.set_uv(Vector2(u, 1.0))
		st.add_vertex(dir * inner_r - Vector3.UP * (0.04 * arch))
	return st.commit()

static func _build_heavy_arc_mesh(span_deg: float, inner_r: float, outer_r: float) -> ArrayMesh:
	# 单刃宽弧形刀罡曲面：UV.x 沿弧长 0..1（两端收尖成锋芒），UV.y=0 为外缘利刃、UV.y=1 为内缘破风尾流
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	const SEGMENTS := 40
	var span_rad := deg_to_rad(span_deg)
	for i in range(SEGMENTS + 1):
		var u := float(i) / SEGMENTS
		var a := lerpf(-span_rad * 0.5, span_rad * 0.5, u)
		var taper := pow(sin(u * PI), 0.58)
		var r_out := outer_r + 0.14 * taper
		var r_in := lerpf(r_out - 0.06, inner_r, taper)
		# 默认朝 -Z 展开弧面，方便与角色前方对齐
		var dir := Vector3(sin(a), 0.0, -cos(a))
		st.set_uv(Vector2(u, 0.0))
		st.add_vertex(dir * r_out + Vector3.UP * (0.05 * taper))
		st.set_uv(Vector2(u, 1.0))
		st.add_vertex(dir * r_in - Vector3.UP * (0.03 * taper))
	return st.commit()

func _track_transient(node: Node, lifetime: float) -> void:
	active_nodes.append(node)
	var st := get_tree()
	if st == null:
		return
	var timer := st.create_timer(lifetime)
	timer.timeout.connect(func() -> void:
		active_nodes.erase(node)
		if is_instance_valid(node):
			node.queue_free())

func clear_active_vfx() -> void:
	trail_active = false
	has_prev_sample = false
	trail_samples.clear()
	if ribbon.get_surface_count() > 0:
		ribbon.clear_surfaces()
	for entry in active_waves:
		if is_instance_valid(entry.node):
			entry.node.queue_free()
	active_waves.clear()
	for entry in active_blades:
		if is_instance_valid(entry.node):
			entry.node.queue_free()
	active_blades.clear()
	for n in active_nodes:
		if is_instance_valid(n):
			n.queue_free()
	active_nodes.clear()

func set_blade_trail(enabled: bool, life := 0.24, emission := 2.65, edge_col := STEEL_EDGE) -> void:
	trail_active = enabled
	trail_life = life
	if not enabled:
		has_prev_sample = false
	elif ribbon_mat != null:
		ribbon_mat.set_shader_parameter("emission_strength", emission)
		ribbon_mat.set_shader_parameter("edge_color", edge_col)

func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_update_blade_ribbon(delta)
	_update_active_waves(delta)
	_update_active_blades(delta)

func _update_blade_ribbon(delta: float) -> void:
	for s in trail_samples:
		s[2] -= delta
	while not trail_samples.is_empty() and trail_samples[0][2] <= 0.0:
		trail_samples.pop_front()

	if trail_active and is_instance_valid(weapon):
		var blade := weapon.get_global_transform_interpolated()
		var inner := blade * Vector3(0.0, 0.14, 0.0)
		var tip_y := maxf(0.95, float(weapon.blade_length) + 0.24)
		var outer := blade * Vector3(0.0, tip_y, 0.0)
		if has_prev_sample:
			var mid_in := prev_base.lerp(inner, 0.5)
			var mid_out := prev_tip.lerp(outer, 0.5)
			var mid_dir := mid_out - mid_in
			if mid_dir.length_squared() > 0.001:
				mid_out = mid_in + mid_dir.normalized() * inner.distance_to(outer)
			trail_samples.append([mid_in, mid_out, trail_life - delta * 0.5, trail_life])
		trail_samples.append([inner, outer, trail_life, trail_life])
		prev_base = inner
		prev_tip = outer
		has_prev_sample = true
	else:
		has_prev_sample = false

	ribbon.clear_surfaces()
	if trail_samples.size() < 2:
		return
	var count := trail_samples.size()
	ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, count):
		var a = trail_samples[i - 1]
		var b = trail_samples[i]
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

func _update_active_waves(delta: float) -> void:
	for i in range(active_waves.size() - 1, -1, -1):
		var e := active_waves[i]
		e.age += delta
		var p: float = e.age / e.duration
		if p >= 1.0 or not is_instance_valid(e.node):
			if is_instance_valid(e.node):
				e.node.queue_free()
			active_waves.remove_at(i)
			continue
		var ease_p := 1.0 - pow(1.0 - p, 2.2)
		var pos: Vector3 = e.origin + e.vel * (e.travel * ease_p)
		var rot_basis: Basis = e.basis
		if absf(e.spin_rad) > 0.001:
			rot_basis = Basis(Vector3.UP, e.spin_rad * ease_p) * e.basis
		var scl: Vector3 = e.start_scale.lerp(e.end_scale, ease_p)
		e.node.global_transform = Transform3D(rot_basis.scaled_local(scl), pos)
		e.mat.set_shader_parameter("progress", p)

func _update_active_blades(delta: float) -> void:
	for i in range(active_blades.size() - 1, -1, -1):
		var e := active_blades[i]
		e.age += delta
		var p: float = e.age / e.duration
		if p >= 1.0 or not is_instance_valid(e.node):
			if is_instance_valid(e.node):
				e.node.queue_free()
			active_blades.remove_at(i)
			continue
		e.angle += e.spin_rate * delta
		e.radius += e.speed_out * delta * (1.0 - 0.35 * p)
		e.height += e.rise * delta
		e.mat.set_shader_parameter("progress", p)
		var a: float = e.angle
		var radial := Vector3(cos(a), 0.0, sin(a))
		var pos: Vector3 = e.origin + radial * e.radius + Vector3.UP * e.height
		var stretch := lerpf(0.90, 1.55, smoothstep(0.0, 0.78, p))
		var basis := Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, e.tilt) * Basis(Vector3.FORWARD, e.roll)
		e.node.global_transform = Transform3D(basis.scaled_local(Vector3(e.scale * stretch, e.scale, e.scale * stretch)), pos)

# ==============================================================================
# 通用命中反馈：单方向冷钢锋芒 + 金属火星（拒绝 X 交叉贴图）
# ==============================================================================
func impact(position: Vector3, direction: Vector3, sweep: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var axis := sweep.normalized() if sweep.length_squared() > 0.001 else Vector3.RIGHT
	var fwd := direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	CombatVFX.spawn_slash_mark(host, position, fwd, axis, SILVER_CORE, STEEL_EDGE, 1.05, 0.20)
	_spawn_steel_sparks(host, position, (axis * 0.65 + Vector3.UP * 0.35).normalized(), 24, 0.32, 4.5, 11.0)
	_spawn_flash_light(host, position, WARM_STEEL, 3.0, 4.2, 0.14)

# ==============================================================================
# 通用辅助：踏步扬尘 / 拖刀火星 / 地面风环 / 金属火星 / 点光
# ==============================================================================
func spawn_step_dust(origin: Vector3, forward: Vector3, drag_sparks := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	_spawn_ground_dust(host, origin + Vector3.UP * 0.12, 10, 0.42, 0.45, 2.2, 0.85)
	if drag_sparks:
		var right := fwd.cross(Vector3.UP).normalized()
		_spawn_steel_sparks(host, origin + right * 0.45 - fwd * 0.35 + Vector3.UP * 0.10,
			(-fwd * 0.72 + Vector3.UP * 0.55 + right * 0.25).normalized(), 14, 0.26, 2.8, 6.8)

func spawn_charge_gather(origin: Vector3, radius := 3.6, duration := 0.38) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	_spawn_ground_wind_ring(host, origin + Vector3.UP * 0.05, radius, duration, 0.85, 0.25)
	_spawn_ground_dust(host, origin + Vector3.UP * 0.14, 14, duration, 0.85, 2.0, 1.0)

# ==============================================================================
# Q 霸王突冲：单刃巨型弧形刀罡（绝无 X 交叉，贴合重刀挥斩平面的大月牙）
# ==============================================================================
func spawn_charge_crescent_arc(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var slash_origin := origin + Vector3.UP * 1.02 + fwd * 0.75

	# 1. 主体：单刃巨型冷钢弧形月牙刀罡（微微倾斜 11° 贴合重刀横撩弧面）
	var main_mesh: Mesh = crescent_mesh if crescent_mesh != null else sweep_arc_mesh
	if main_mesh != null:
		var wmat := ShaderMaterial.new()
		wmat.shader = CRESCENT_SHADER
		wmat.set_shader_parameter("progress", 0.0)
		wmat.set_shader_parameter("intensity", 3.35)
		wmat.render_priority = 2
		var wnode := MeshInstance3D.new()
		wnode.mesh = main_mesh
		wnode.material_override = wmat
		wnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(wnode)
		var w_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(11.0))
		var start_scl := Vector3(1.25, 0.95, 1.20)
		var end_scl := Vector3(2.35, 1.35, 2.05)
		wnode.global_transform = Transform3D(w_basis.scaled_local(start_scl), slash_origin)
		wnode.reset_physics_interpolation()
		active_waves.append({
			"node": wnode,
			"mat": wmat,
			"origin": slash_origin,
			"vel": fwd,
			"travel": 4.4,
			"basis": w_basis,
			"spin_rad": 0.0,
			"start_scale": start_scl,
			"end_scale": end_scl,
			"age": 0.0,
			"duration": 0.44,
		})

	# 2. 紧贴刀刃外沿的单层细锐破风弧带（同向、同倾角强化单刃锋利度，绝不交叉）
	if sweep_arc_mesh != null:
		var amat := ShaderMaterial.new()
		amat.shader = CRESCENT_SHADER
		amat.set_shader_parameter("progress", 0.0)
		amat.set_shader_parameter("intensity", 2.55)
		amat.render_priority = 3
		var anode := MeshInstance3D.new()
		anode.mesh = sweep_arc_mesh
		anode.material_override = amat
		anode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(anode)
		var a_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(11.0))
		var a_start := Vector3(0.88, 1.0, 0.88)
		var a_end := Vector3(1.42, 1.0, 1.38)
		anode.global_transform = Transform3D(a_basis.scaled_local(a_start), origin + Vector3.UP * 1.00 + fwd * 0.35)
		anode.reset_physics_interpolation()
		active_waves.append({
			"node": anode,
			"mat": amat,
			"origin": origin + Vector3.UP * 1.00 + fwd * 0.35,
			"vel": fwd,
			"travel": 1.85,
			"basis": a_basis,
			"spin_rad": deg_to_rad(-28.0),
			"start_scale": a_start,
			"end_scale": a_end,
			"age": 0.0,
			"duration": 0.34,
		})

	# 3. 贴地前推气浪、弧形扬尘与迸溅冷钢火星
	_spawn_ground_wind_ring(host, origin + Vector3.UP * 0.05 + fwd * 1.10, 5.2, 0.36, 0.90, 0.55)
	_spawn_ground_dust(host, origin + Vector3.UP * 0.16 + fwd * 1.25, 18, 0.50, 0.95, 3.6, 1.25)
	_spawn_steel_sparks(host, slash_origin + fwd * 0.65, (fwd * 0.82 + Vector3.UP * 0.35).normalized(), 26, 0.36, 4.5, 11.5)
	_spawn_flash_light(host, slash_origin + fwd * 0.5, SILVER_CORE, 3.2, 5.2, 0.16)

# ==============================================================================
# E 裂地重砸：竖直单刃劈地月牙 + 7.6m 裂岩弹坑 + 前向刀痕裂隙 + 碎石飞溅 + 强扬尘
# ==============================================================================
func spawn_earth_slam_vfx(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var yaw_basis := Basis(Vector3.UP, yaw)
	var slam_pt := origin + fwd * 1.65

	# 1. 竖直劈落的单刃冷钢月牙刀罡（沿正下方劈进地表并向前犁出气浪）
	if crescent_mesh != null:
		var vmat := ShaderMaterial.new()
		vmat.shader = CRESCENT_SHADER
		vmat.set_shader_parameter("progress", 0.0)
		vmat.set_shader_parameter("intensity", 3.4)
		vmat.render_priority = 2
		var vnode := MeshInstance3D.new()
		vnode.mesh = crescent_mesh
		vnode.material_override = vmat
		vnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(vnode)
		var v_basis := yaw_basis * Basis(Vector3.FORWARD, deg_to_rad(90.0))
		var v_origin := slam_pt + Vector3.UP * 1.15
		var v_start := Vector3(1.10, 0.85, 1.15)
		var v_end := Vector3(2.05, 1.25, 2.25)
		vnode.global_transform = Transform3D(v_basis.scaled_local(v_start), v_origin)
		vnode.reset_physics_interpolation()
		active_waves.append({
			"node": vnode,
			"mat": vmat,
			"origin": v_origin,
			"vel": fwd,
			"travel": 3.4,
			"basis": v_basis,
			"spin_rad": 0.0,
			"start_scale": v_start,
			"end_scale": v_end,
			"age": 0.0,
			"duration": 0.42,
		})

	# 2. 7.6m 程序化破碎岩石弹坑贴花（冷钢余辉瞬间冷却为暗黑裂石）
	var crater := MeshInstance3D.new()
	var crater_plane := PlaneMesh.new()
	crater_plane.size = Vector2(7.6, 7.6)
	crater.mesh = crater_plane
	crater.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var crater_mat := ShaderMaterial.new()
	crater_mat.shader = GROUND_CRATER_SHADER
	crater_mat.set_shader_parameter("progress", 0.0)
	crater_mat.set_shader_parameter("ember_color", Color(0.86, 0.90, 0.96))
	crater_mat.set_shader_parameter("core_color", SILVER_CORE)
	crater.material_override = crater_mat
	host.add_child(crater)
	crater.global_transform = Transform3D(yaw_basis, slam_pt + Vector3.UP * 0.035)
	crater.reset_physics_interpolation()
	var c_tw := crater.create_tween()
	c_tw.tween_method(func(v: float): crater_mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.35)
	c_tw.tween_callback(crater.queue_free)

	# 3. 前向锯齿状刀锋劈地裂痕（纯冷钢银白，无元素色）
	var scar := MeshInstance3D.new()
	var scar_plane := PlaneMesh.new()
	scar_plane.size = Vector2(1.45, 5.2)
	scar.mesh = scar_plane
	scar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var scar_mat := ShaderMaterial.new()
	scar_mat.shader = GROUND_SCAR_SHADER
	scar_mat.set_shader_parameter("progress", 0.0)
	scar_mat.set_shader_parameter("glow_color", Color(0.82, 0.88, 0.96, 1.0))
	scar.material_override = scar_mat
	host.add_child(scar)
	scar.global_transform = Transform3D(yaw_basis, slam_pt + fwd * 1.45 + Vector3.UP * 0.042)
	scar.reset_physics_interpolation()
	var s_tw := scar.create_tween()
	s_tw.tween_method(func(v: float): scar_mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.05)
	s_tw.tween_callback(scar.queue_free)

	# 4. 贴地双层冷钢冲击波 + 飞白破风气环
	CombatVFX.spawn_shock_ring(host, slam_pt + Vector3.UP * 0.07, Vector3.UP, STEEL_EDGE, SILVER_CORE, 7.2, 0.42)
	CombatVFX.spawn_shock_ring(host, slam_pt + Vector3.UP * 0.12, Vector3.UP, WARM_STEEL, SILVER_CORE, 4.4, 0.30)
	_spawn_ground_wind_ring(host, slam_pt + Vector3.UP * 0.055, 7.4, 0.50, 1.0, 0.75)

	# 5. 浓密环形扬尘 + 28 块翻滚碎岩 + 36 道劈地火星 + 点光爆闪
	_spawn_ground_dust(host, slam_pt + Vector3.UP * 0.18, 28, 0.68, 1.15, 4.8, 1.65)
	_spawn_flying_rocks(host, slam_pt + Vector3.UP * 0.12, fwd, 28)
	_spawn_steel_sparks(host, slam_pt + Vector3.UP * 0.12, (Vector3.UP * 0.85 + fwd * 0.35).normalized(), 36, 0.42, 4.6, 12.2)
	_spawn_flash_light(host, slam_pt + Vector3.UP * 0.45, WARM_STEEL, 4.2, 6.8, 0.20)

# ==============================================================================
# R 断浪横扫：360° 超大范围单面重型月牙刀罡 + 飞白破风弯刃 + 贴地旋风气环
# ==============================================================================
func spawn_whirl_cleave_vfx(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var center := origin + Vector3.UP * 0.98

	# 1. 主 240°~360° 重型大弧面冷钢刀罡（随旋身高速扫过整圈并向外扩张至 4.8m 半径）
	if sweep_arc_mesh != null:
		for layer in 2:
			var am := ShaderMaterial.new()
			am.shader = CRESCENT_SHADER
			am.set_shader_parameter("progress", 0.0)
			am.set_shader_parameter("intensity", 3.5 if layer == 0 else 2.4)
			am.render_priority = 2 + layer
			var an := MeshInstance3D.new()
			an.mesh = sweep_arc_mesh
			an.material_override = am
			an.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			host.add_child(an)
			var base_rot := Basis(Vector3.UP, yaw + (0.0 if layer == 0 else PI * 0.85)) * Basis(Vector3.FORWARD, deg_to_rad(5.0 if layer == 0 else -6.0))
			var s_scl := Vector3(0.95, 1.0, 0.95) if layer == 0 else Vector3(0.82, 1.0, 0.82)
			var e_scl := Vector3(1.62, 1.0, 1.62) if layer == 0 else Vector3(1.48, 1.0, 1.48)
			var h_off := Vector3.UP * (0.0 if layer == 0 else 0.14)
			an.global_transform = Transform3D(base_rot.scaled_local(s_scl), center + h_off)
			an.reset_physics_interpolation()
			active_waves.append({
				"node": an,
				"mat": am,
				"origin": center + h_off,
				"vel": Vector3.ZERO,
				"travel": 0.0,
				"basis": base_rot,
				"spin_rad": -TAU * 0.95,
				"start_scale": s_scl,
				"end_scale": e_scl,
				"age": 0.0,
				"duration": 0.46 if layer == 0 else 0.40,
			})

	# 2. 4 道外溢飞白破风弯刃（复用 spin_slash 高精度风刃着色器，纯墨白冷钢无元素色）
	if wind_blade_mesh != null:
		for i in 4:
			var a := yaw + float(i) * (TAU * 0.25)
			var bmat := ShaderMaterial.new()
			bmat.shader = WIND_BLADE_SHADER
			bmat.set_shader_parameter("progress", 0.0)
			bmat.set_shader_parameter("energy", 3.8)
			bmat.render_priority = 3
			var bnode := MeshInstance3D.new()
			bnode.mesh = wind_blade_mesh
			bnode.material_override = bmat
			bnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			host.add_child(bnode)
			var entry := {
				"node": bnode,
				"mat": bmat,
				"origin": origin,
				"angle": a,
				"height": 0.78 + float(i % 2) * 0.34,
				"radius": 1.45,
				"scale": 1.35,
				"age": 0.0,
				"duration": 0.42,
				"speed_out": 6.4,
				"spin_rate": 6.8,
				"rise": 0.35,
				"tilt": deg_to_rad(-8.0 + float(i) * 5.0),
				"roll": deg_to_rad(randf_range(-8.0, 8.0)),
			}
			var init_radial := Vector3(cos(a), 0.0, sin(a))
			var init_pos: Vector3 = origin + init_radial * entry.radius + Vector3.UP * entry.height
			var init_basis := Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, entry.tilt) * Basis(Vector3.FORWARD, entry.roll)
			bnode.global_transform = Transform3D(init_basis.scaled_local(Vector3(entry.scale * 0.90, entry.scale, entry.scale * 0.90)), init_pos)
			bnode.reset_physics_interpolation()
			active_blades.append(entry)

	# 3. 贴地大尺度飞白旋风气环 + 双层冷钢扩散波 + 环形扬尘 + 切线火星
	_spawn_ground_wind_ring(host, origin + Vector3.UP * 0.055, 8.8, 0.56, 1.0, 1.0)
	CombatVFX.spawn_shock_ring(host, center, Vector3.UP, STEEL_EDGE, SILVER_CORE, 7.6, 0.38)
	CombatVFX.spawn_shock_ring(host, origin + Vector3.UP * 0.14, Vector3.UP, WARM_STEEL, SILVER_CORE, 6.4, 0.34)
	_spawn_ground_dust(host, origin + Vector3.UP * 0.16, 26, 0.60, 1.45, 4.6, 1.50)
	_spawn_steel_sparks(host, center, Vector3.UP * 0.25 + fwd * 0.4, 34, 0.40, 5.2, 12.6, 180.0)
	_spawn_flash_light(host, center, SILVER_CORE, 3.8, 6.5, 0.18)

# ==============================================================================
# F 断空霸斩（终极技）：彻底摒弃矩形 BoxMesh，改用巨型竖直月牙刀罡 + 裂地刀痕 + 碎岩二段爆破
# ==============================================================================
func spawn_sky_breaker_takeoff(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	_spawn_ground_wind_ring(host, origin + Vector3.UP * 0.05, 5.2, 0.40, 0.90, 0.45)
	_spawn_ground_dust(host, origin + Vector3.UP * 0.14, 18, 0.48, 0.90, 3.4, 1.20)
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	_spawn_steel_sparks(host, origin + Vector3.UP * 0.20, (Vector3.UP * 0.85 - fwd * 0.35).normalized(), 16, 0.34, 3.0, 7.2)

func spawn_sky_breaker_charge(origin: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	# 凌空聚势双层冷钢风环（光源置于角色头顶上方外部，避免从胸腔内部照透背部衣物）
	CombatVFX.spawn_shock_ring(host, origin + Vector3.UP * 0.25, Vector3.UP, STEEL_EDGE, WARM_STEEL, 4.6, 0.48)
	_spawn_ground_wind_ring(host, origin + Vector3.UP * 0.08, 5.8, 0.62, 0.92, 0.65)
	_spawn_steel_sparks(host, origin + Vector3.UP * 0.20, Vector3.UP, 18, 0.50, 1.8, 4.8, 140.0)
	_spawn_flash_light(host, origin + Vector3.UP * 2.55, SILVER_CORE, 1.8, 5.5, 0.42)

func spawn_sky_breaker_wave(origin: Vector3, forward: Vector3, is_detonation := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var yaw_basis := Basis(Vector3.UP, yaw)

	if not is_detonation:
		# 第 1 段：凌空劈下巨型竖直单刃月牙刀罡（3D 弯月曲面，彻底告别矩形墙体！）
		var wave_start := origin + fwd * 1.45 + Vector3.UP * 1.95
		var main_mesh: Mesh = crescent_mesh if crescent_mesh != null else sweep_arc_mesh
		if main_mesh != null:
			var wmat := ShaderMaterial.new()
			wmat.shader = CRESCENT_SHADER
			wmat.set_shader_parameter("progress", 0.0)
			wmat.set_shader_parameter("intensity", 3.85)
			wmat.render_priority = 2
			var wnode := MeshInstance3D.new()
			wnode.mesh = main_mesh
			wnode.material_override = wmat
			wnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			host.add_child(wnode)
			# 竖直劈斩平面（略带 6° 自然手腕斜角）
			var w_basis := yaw_basis * Basis(Vector3.FORWARD, deg_to_rad(86.0))
			var s_scl := Vector3(2.25, 1.35, 2.10)
			var e_scl := Vector3(3.65, 1.95, 3.45)
			wnode.global_transform = Transform3D(w_basis.scaled_local(s_scl), wave_start)
			wnode.reset_physics_interpolation()
			active_waves.append({
				"node": wnode,
				"mat": wmat,
				"origin": wave_start,
				"vel": fwd,
				"travel": 8.6,
				"basis": w_basis,
				"spin_rad": 0.0,
				"start_scale": s_scl,
				"end_scale": e_scl,
				"age": 0.0,
				"duration": 0.56,
			})

		# 贴地随行的横向破风月牙副弧（强化纵劈贴地犁开的压迫感）
		if sweep_arc_mesh != null:
			var gmat := ShaderMaterial.new()
			gmat.shader = CRESCENT_SHADER
			gmat.set_shader_parameter("progress", 0.0)
			gmat.set_shader_parameter("intensity", 2.65)
			gmat.render_priority = 3
			var gnode := MeshInstance3D.new()
			gnode.mesh = sweep_arc_mesh
			gnode.material_override = gmat
			gnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			host.add_child(gnode)
			var g_origin := origin + fwd * 1.2 + Vector3.UP * 0.24
			var g_start := Vector3(0.95, 1.0, 1.15)
			var g_end := Vector3(1.85, 1.0, 2.05)
			gnode.global_transform = Transform3D(yaw_basis.scaled_local(g_start), g_origin)
			gnode.reset_physics_interpolation()
			active_waves.append({
				"node": gnode,
				"mat": gmat,
				"origin": g_origin,
				"vel": fwd,
				"travel": 7.2,
				"basis": yaw_basis,
				"spin_rad": 0.0,
				"start_scale": g_start,
				"end_scale": g_end,
				"age": 0.0,
				"duration": 0.52,
			})

		# 前向 9.6m 巨型冷钢劈地刀痕裂隙
		var scar := MeshInstance3D.new()
		var scar_plane := PlaneMesh.new()
		scar_plane.size = Vector2(2.15, 9.6)
		scar.mesh = scar_plane
		scar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var scar_mat := ShaderMaterial.new()
		scar_mat.shader = GROUND_SCAR_SHADER
		scar_mat.set_shader_parameter("progress", 0.0)
		scar_mat.set_shader_parameter("glow_color", Color(0.90, 0.94, 1.0, 1.0))
		scar.material_override = scar_mat
		host.add_child(scar)
		scar.global_transform = Transform3D(yaw_basis, origin + fwd * 5.0 + Vector3.UP * 0.045)
		scar.reset_physics_interpolation()
		var s_tw := scar.create_tween()
		s_tw.tween_method(func(v: float): scar_mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.25)
		s_tw.tween_callback(scar.queue_free)

		CombatVFX.spawn_shock_ring(host, origin + fwd * 2.4 + Vector3.UP * 0.12, Vector3.UP, STEEL_EDGE, SILVER_CORE, 6.2, 0.42)
		_spawn_ground_wind_ring(host, origin + fwd * 2.2 + Vector3.UP * 0.055, 7.6, 0.48, 0.95, 0.75)
		_spawn_ground_dust(host, origin + fwd * 3.0 + Vector3.UP * 0.18, 24, 0.58, 1.35, 4.8, 1.50)
		_spawn_steel_sparks(host, origin + fwd * 2.6 + Vector3.UP * 0.9, (fwd * 0.85 + Vector3.UP * 0.42).normalized(), 34, 0.42, 5.5, 13.5)
		_spawn_flash_light(host, origin + fwd * 2.8 + Vector3.UP * 1.4, SILVER_CORE, 4.4, 8.5, 0.20)
	else:
		# 第 2 段：刀罡沿裂隙轰然二段破空爆裂（竖直大月牙余波 + 双重裂岩弹坑 + 破风弯刃 + 碎石雨）
		var det_center := origin + fwd * 4.8
		if crescent_mesh != null:
			for cfg: Array in [
				[90.0, Vector3(2.45, 1.55, 2.35), Vector3(4.35, 2.25, 3.95), 0.48, 4.2, 1.75],
				[0.0, Vector3(1.90, 0.95, 1.80), Vector3(3.80, 1.30, 3.20), 0.44, 3.1, 0.32],
			]:
				var d_roll: float = float(cfg[0])
				var d_start: Vector3 = cfg[1]
				var d_end: Vector3 = cfg[2]
				var d_dur: float = float(cfg[3])
				var d_intensity: float = float(cfg[4])
				var d_y: float = float(cfg[5])
				var dmat := ShaderMaterial.new()
				dmat.shader = CRESCENT_SHADER
				dmat.set_shader_parameter("progress", 0.0)
				dmat.set_shader_parameter("intensity", d_intensity)
				dmat.render_priority = 3
				var dnode := MeshInstance3D.new()
				dnode.mesh = crescent_mesh
				dnode.material_override = dmat
				dnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				host.add_child(dnode)
				var d_basis := yaw_basis * Basis(Vector3.FORWARD, deg_to_rad(d_roll))
				var d_origin: Vector3 = det_center + Vector3.UP * d_y
				dnode.global_transform = Transform3D(d_basis.scaled_local(d_start), d_origin)
				dnode.reset_physics_interpolation()
				active_waves.append({
					"node": dnode,
					"mat": dmat,
					"origin": d_origin,
					"vel": fwd,
					"travel": 4.2,
					"basis": d_basis,
					"spin_rad": 0.0,
					"start_scale": d_start,
					"end_scale": d_end,
					"age": 0.0,
					"duration": d_dur,
				})

		# 前向 9.6m 巨型冷钢劈地刀痕裂隙
		var det_scar := MeshInstance3D.new()
		var det_scar_plane := PlaneMesh.new()
		det_scar_plane.size = Vector2(2.25, 9.6)
		det_scar.mesh = det_scar_plane
		det_scar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var det_scar_mat := ShaderMaterial.new()
		det_scar_mat.shader = GROUND_SCAR_SHADER
		det_scar_mat.set_shader_parameter("progress", 0.0)
		det_scar_mat.set_shader_parameter("glow_color", Color(0.92, 0.95, 1.0, 1.0))
		det_scar.material_override = det_scar_mat
		host.add_child(det_scar)
		det_scar.global_transform = Transform3D(yaw_basis, origin + fwd * 5.0 + Vector3.UP * 0.045)
		det_scar.reset_physics_interpolation()
		var ds_tw := det_scar.create_tween()
		ds_tw.tween_method(func(v: float): det_scar_mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.35)
		ds_tw.tween_callback(det_scar.queue_free)

		# 沿刀罡路径炸开两座冷钢裂岩弹坑
		for dist_m: float in [3.2, 6.4]:
			var c_pt: Vector3 = origin + fwd * dist_m
			var crater := MeshInstance3D.new()
			var plane := PlaneMesh.new()
			var sz := 6.8 if dist_m < 5.0 else 7.8
			plane.size = Vector2(sz, sz)
			crater.mesh = plane
			crater.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var cmat := ShaderMaterial.new()
			cmat.shader = GROUND_CRATER_SHADER
			cmat.set_shader_parameter("progress", 0.0)
			cmat.set_shader_parameter("ember_color", WARM_STEEL)
			cmat.set_shader_parameter("core_color", SILVER_CORE)
			crater.material_override = cmat
			host.add_child(crater)
			crater.global_transform = Transform3D(yaw_basis, c_pt + Vector3.UP * 0.036)
			crater.reset_physics_interpolation()
			var c_tw := crater.create_tween()
			c_tw.tween_method(func(v: float): cmat.set_shader_parameter("progress", v), 0.0, 1.0, 1.45)
			c_tw.tween_callback(crater.queue_free)

		# 4 道外扩飞白破风弯刃
		if wind_blade_mesh != null:
			for i in 4:
				var a := yaw + float(i) * (TAU * 0.25) + 0.35
				var bmat := ShaderMaterial.new()
				bmat.shader = WIND_BLADE_SHADER
				bmat.set_shader_parameter("progress", 0.0)
				bmat.set_shader_parameter("energy", 4.2)
				bmat.render_priority = 3
				var bnode := MeshInstance3D.new()
				bnode.mesh = wind_blade_mesh
				bnode.material_override = bmat
				bnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				host.add_child(bnode)
				var entry := {
					"node": bnode,
					"mat": bmat,
					"origin": det_center,
					"angle": a,
					"height": 0.70 + float(i % 2) * 0.55,
					"radius": 1.4,
					"scale": 1.55,
					"age": 0.0,
					"duration": 0.46,
					"speed_out": 7.6,
					"spin_rate": 6.2,
					"rise": 1.1,
					"tilt": deg_to_rad(-14.0 + float(i) * 8.0),
					"roll": deg_to_rad(randf_range(-10.0, 10.0)),
				}
				var init_r := Vector3(cos(a), 0.0, sin(a))
				var init_p: Vector3 = det_center + init_r * entry.radius + Vector3.UP * entry.height
				var init_b := Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, entry.tilt) * Basis(Vector3.FORWARD, entry.roll)
				bnode.global_transform = Transform3D(init_b.scaled_local(Vector3(entry.scale * 0.90, entry.scale, entry.scale * 0.90)), init_p)
				bnode.reset_physics_interpolation()
				active_blades.append(entry)

		CombatVFX.spawn_shock_ring(host, det_center + Vector3.UP * 0.14, Vector3.UP, WARM_STEEL, SILVER_CORE, 9.2, 0.48)
		_spawn_ground_wind_ring(host, det_center + Vector3.UP * 0.06, 9.6, 0.58, 1.0, 1.0)
		_spawn_ground_dust(host, det_center + Vector3.UP * 0.20, 32, 0.72, 1.85, 5.6, 1.85)
		_spawn_flying_rocks(host, det_center + Vector3.UP * 0.14, fwd, 34)
		_spawn_steel_sparks(host, det_center + Vector3.UP * 0.35, (Vector3.UP * 0.85 + fwd * 0.35).normalized(), 44, 0.48, 5.2, 14.5, 82.0)
		_spawn_flash_light(host, det_center + Vector3.UP * 0.95, WARM_STEEL, 5.2, 10.5, 0.24)

func _spawn_ground_wind_ring(host: Node, at: Vector3, size_m: float, duration: float, intensity := 0.95, finisher := 0.5) -> void:
	var ring := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(size_m, size_m)
	ring.mesh = plane
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_RING_SHADER
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("phase", 0.0)
	mat.set_shader_parameter("burst", 0.85)
	mat.set_shader_parameter("finisher", finisher)
	mat.render_priority = 1
	ring.material_override = mat
	host.add_child(ring)
	ring.global_position = at
	ring.reset_physics_interpolation()
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(v: float): mat.set_shader_parameter("phase", v), 0.0, 5.2, duration)
	tw.tween_method(func(v: float): mat.set_shader_parameter("intensity", v), intensity, 0.0, duration).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(ring.queue_free)

func _spawn_ground_dust(host: Node, at: Vector3, amount: int, lifetime: float, ring_r: float, vel_max: float, scale_max: float) -> void:
	var dust := CPUParticles3D.new()
	dust.amount = amount
	dust.lifetime = lifetime
	dust.one_shot = true
	dust.explosiveness = 0.94
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(1.15, 0.84)
	dust.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_DUST_SHADER
	dust.material_override = mat
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_axis = Vector3.UP
	dust.emission_ring_height = 0.06
	dust.emission_ring_radius = ring_r
	dust.emission_ring_inner_radius = ring_r * 0.35
	dust.direction = Vector3(1.0, 0.14, 0.0)
	dust.spread = 180.0
	dust.flatness = 0.86
	dust.gravity = Vector3(0.0, 0.45, 0.0)
	dust.initial_velocity_min = vel_max * 0.42
	dust.initial_velocity_max = vel_max
	dust.damping_min = 3.2
	dust.damping_max = 5.2
	dust.scale_amount_min = scale_max * 0.52
	dust.scale_amount_max = scale_max
	var curve := Curve.new()
	curve.max_value = 2.0
	curve.add_point(Vector2(0.0, 0.55))
	curve.add_point(Vector2(0.32, 1.38))
	curve.add_point(Vector2(1.0, 1.88))
	dust.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.55, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.34),
		Color(1.0, 1.0, 1.0, 0.80),
		Color(1.0, 1.0, 1.0, 0.42),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	dust.color_ramp = ramp
	host.add_child(dust)
	dust.global_position = at
	dust.emitting = true
	_track_transient(dust, lifetime + 0.14)

func _spawn_flying_rocks(host: Node, at: Vector3, fwd: Vector3, amount: int) -> void:
	var rocks := CPUParticles3D.new()
	rocks.amount = amount
	rocks.lifetime = 0.62
	rocks.one_shot = true
	rocks.explosiveness = 0.96
	rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := SphereMesh.new()
	mesh.radius = 0.068
	mesh.height = 0.105
	mesh.radial_segments = 5
	mesh.rings = 2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.23, 0.21)
	mat.roughness = 0.92
	mat.metallic = 0.05
	mesh.material = mat
	rocks.mesh = mesh
	rocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	rocks.emission_ring_axis = Vector3.UP
	rocks.emission_ring_height = 0.08
	rocks.emission_ring_radius = 0.95
	rocks.emission_ring_inner_radius = 0.22
	rocks.direction = (Vector3.UP * 0.86 + fwd * 0.32).normalized()
	rocks.spread = 62.0
	rocks.gravity = Vector3(0.0, -19.0, 0.0)
	rocks.initial_velocity_min = 3.8
	rocks.initial_velocity_max = 8.4
	rocks.angular_velocity_min = -480.0
	rocks.angular_velocity_max = 480.0
	rocks.scale_amount_min = 0.55
	rocks.scale_amount_max = 1.65
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.72, 0.92))
	curve.add_point(Vector2(1.0, 0.0))
	rocks.scale_amount_curve = curve
	host.add_child(rocks)
	rocks.global_position = at
	rocks.emitting = true
	_track_transient(rocks, rocks.lifetime + 0.14)

func _spawn_steel_sparks(host: Node, at: Vector3, dir: Vector3, amount: int, lifetime: float,
		vel_min: float, vel_max: float, spread := 64.0) -> void:
	var sparks := GPUParticles3D.new()
	sparks.amount = amount
	sparks.lifetime = lifetime
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.UP
	proc.spread = spread
	proc.initial_velocity_min = vel_min
	proc.initial_velocity_max = vel_max
	proc.gravity = Vector3(0.0, -13.0, 0.0)
	proc.damping_min = 3.5
	proc.damping_max = 6.5
	proc.scale_min = 0.75
	proc.scale_max = 1.45
	proc.color = Color(0.98, 0.97, 0.92, 1.0)
	sparks.process_material = proc
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.014, 0.014, 0.18)
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sp_mat.albedo_color = Color(0.98, 0.97, 0.92, 0.94)
	sp_mat.emission_enabled = true
	sp_mat.emission = WARM_STEEL
	sp_mat.emission_energy_multiplier = 3.8
	sp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	spark_mesh.material = sp_mat
	sparks.draw_pass_1 = spark_mesh
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	host.add_child(sparks)
	sparks.global_position = at
	sparks.emitting = true
	_track_transient(sparks, lifetime + 0.12)

func _spawn_flash_light(host: Node, at: Vector3, col: Color, energy: float, rng: float, dur: float) -> void:
	var flash := OmniLight3D.new()
	flash.light_color = col
	flash.light_energy = energy
	flash.omni_range = rng
	host.add_child(flash)
	flash.global_position = at
	var tw := flash.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, dur).set_ease(Tween.EASE_OUT)
	tw.tween_callback(flash.queue_free)

# ==============================================================================
# 通用无属性单刃修长月牙刀/剑气（供长刀 Q/E/R 与直剑 E/R 复用，零元素色偏、零 X 交叉）
# ==============================================================================
func spawn_slender_crescent(origin: Vector3, forward: Vector3, roll_deg := 10.0,
		start_scale := Vector3(0.95, 0.72, 0.95), end_scale := Vector3(1.85, 1.05, 1.75),
		travel := 4.2, duration := 0.38, intensity := 3.1, y_offset := 1.02,
		with_ground_ring := true, sickle_count := 0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var slash_origin := origin + Vector3.UP * y_offset + fwd * 0.65
	var main_mesh: Mesh = crescent_mesh if crescent_mesh != null else sweep_arc_mesh
	if main_mesh != null:
		var wmat := ShaderMaterial.new()
		wmat.shader = CRESCENT_SHADER
		wmat.set_shader_parameter("progress", 0.0)
		wmat.set_shader_parameter("intensity", intensity)
		wmat.render_priority = 2
		var wnode := MeshInstance3D.new()
		wnode.mesh = main_mesh
		wnode.material_override = wmat
		wnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(wnode)
		var w_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(roll_deg))
		wnode.global_transform = Transform3D(w_basis.scaled_local(start_scale), slash_origin)
		wnode.reset_physics_interpolation()
		active_waves.append({
			"node": wnode,
			"mat": wmat,
			"origin": slash_origin,
			"vel": fwd,
			"travel": travel,
			"basis": w_basis,
			"spin_rad": 0.0,
			"start_scale": start_scale,
			"end_scale": end_scale,
			"age": 0.0,
			"duration": duration,
		})
	if sickle_count > 0 and wind_blade_mesh != null:
		for i in sickle_count:
			var a := yaw + (float(i) - float(sickle_count - 1) * 0.5) * 0.95
			var bmat := ShaderMaterial.new()
			bmat.shader = WIND_BLADE_SHADER
			bmat.set_shader_parameter("progress", 0.0)
			bmat.set_shader_parameter("energy", 3.4)
			bmat.render_priority = 3
			var bnode := MeshInstance3D.new()
			bnode.mesh = wind_blade_mesh
			bnode.material_override = bmat
			bnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			host.add_child(bnode)
			var entry := {
				"node": bnode,
				"mat": bmat,
				"origin": origin + fwd * 0.8,
				"angle": a,
				"height": 0.86 + float(i % 2) * 0.24,
				"radius": 1.15,
				"scale": 1.10,
				"age": 0.0,
				"duration": 0.34,
				"speed_out": 5.8,
				"spin_rate": 5.5,
				"rise": 0.25,
				"tilt": deg_to_rad(-6.0 + float(i) * 4.0),
				"roll": deg_to_rad(roll_deg * 0.4),
			}
			var init_r := Vector3(cos(a), 0.0, sin(a))
			var init_p: Vector3 = entry.origin + init_r * entry.radius + Vector3.UP * entry.height
			var init_b := Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, entry.tilt) * Basis(Vector3.FORWARD, entry.roll)
			bnode.global_transform = Transform3D(init_b.scaled_local(Vector3(entry.scale * 0.90, entry.scale, entry.scale * 0.90)), init_p)
			bnode.reset_physics_interpolation()
			active_blades.append(entry)
	if with_ground_ring:
		_spawn_ground_wind_ring(host, origin + Vector3.UP * 0.05 + fwd * 0.95, 4.8, 0.34, 0.82, 0.45)
	_spawn_steel_sparks(host, slash_origin + fwd * 0.5, (fwd * 0.82 + Vector3.UP * 0.32).normalized(), 18, 0.30, 4.0, 9.8)
	_spawn_flash_light(host, slash_origin + fwd * 0.4, SILVER_CORE, 2.4, 4.4, 0.14)

# ==============================================================================
# 通用无属性笔直破空突刺锥流（供直剑 Q 疾风连刺使用，纯银白冷钢气浪）
# ==============================================================================
func spawn_pierce_thrust_vfx(origin: Vector3, forward: Vector3, length_m := 3.4, duration := 0.28) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var start_pt := origin + Vector3.UP * 1.02 + fwd * 0.55

	# 锥形破风尖刺（沿前方 -Z 拉伸的透明冷钢空心锥 + 细银穿刺线）
	var cone := MeshInstance3D.new()
	var cmesh := CylinderMesh.new()
	cmesh.top_radius = 0.02
	cmesh.bottom_radius = 0.34
	cmesh.height = length_m
	cmesh.radial_segments = 18
	cmesh.cap_top = false
	cmesh.cap_bottom = false
	cone.mesh = cmesh
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cmat.albedo_color = Color(0.92, 0.96, 1.0, 0.72)
	cmat.emission_enabled = true
	cmat.emission = SILVER_CORE
	cmat.emission_energy_multiplier = 2.8
	cone.material_override = cmat
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(cone)
	# CylinderMesh 轴向为 +Y，绕 X 旋转 -90° 令尖端指向 -Z（前方）
	var c_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5)
	cone.global_transform = Transform3D(c_basis, start_pt + fwd * (length_m * 0.5))
	cone.scale = Vector3(0.75, 0.45, 0.75)
	cone.reset_physics_interpolation()
	var tw := cone.create_tween()
	tw.set_parallel(true)
	tw.tween_property(cone, "scale", Vector3(1.15, 1.25, 1.15), duration).set_ease(Tween.EASE_OUT)
	tw.tween_property(cone, "global_position", start_pt + fwd * (length_m * 0.82), duration).set_ease(Tween.EASE_OUT)
	tw.tween_property(cmat, "albedo_color:a", 0.0, duration).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(cone.queue_free)

	# 沿突刺方向垂直展开的突破音障银色气环 + 前喷火星
	CombatVFX.spawn_shock_ring(host, start_pt + fwd * 0.65, fwd, STEEL_EDGE, SILVER_CORE, 2.3, 0.24)
	_spawn_steel_sparks(host, start_pt + fwd * 0.9, fwd, 20, 0.28, 5.5, 12.5, 28.0)
	_spawn_flash_light(host, start_pt + fwd * 1.0, SILVER_CORE, 2.6, 4.2, 0.12)
