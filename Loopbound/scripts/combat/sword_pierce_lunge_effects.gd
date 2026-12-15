extends Node3D

## 青冥直剑 Q 技能 — 疾影连刺专属无属性特效器（严格还原参考视频质感）：
## - 冲刺起手：贴地细碎银白火星 + 残影
## - 高频 5~6 段连刺：极细锐液银穿刺剑光（双正交薄片 needle_lance.gdshader，任意视角皆锐利）+ 窄扇形高频银星迸溅 + 飘逸冷银风丝带
## - 终结重刺：水平耀眼液银贯穿光束 + 大范围放射状细长银星爆发 + 脚下/前方冷银裂地纹 + 飘散微光残屑
## 全程纯冷钢/液银无属性色调，零元素色偏。

const NEEDLE_SHADER := preload("res://assets/vfx/sword_pierce/needle_lance.gdshader")
const LIGHT_SLASH_SHADER := preload("res://assets/vfx/common/light_slash.gdshader")
const WIND_BLADE_SHADER := preload("res://assets/vfx/spin_slash/wind_blade.gdshader")
const GROUND_CRATER_SHADER := preload("res://assets/vfx/common/ground_crater_slam.gdshader")
const GROUND_DUST_SHADER := preload("res://assets/vfx/dash_slash/ground_dust.gdshader")

const SILVER_CORE := Color(0.97, 0.99, 1.0)
const STEEL_EDGE := Color(0.68, 0.74, 0.82)

var weapon: Node3D
var needle_mesh: ArrayMesh
var ribbon := ImmediateMesh.new()
var ribbon_visual: MeshInstance3D
var ribbon_mat: ShaderMaterial
var trail_active := false
var trail_life := 0.22
var trail_samples: Array = []
var prev_base := Vector3.ZERO
var prev_tip := Vector3.ZERO
var has_prev_sample := false

var active_lances: Array[Dictionary] = []
var active_nodes: Array[Node] = []

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	needle_mesh = _build_cross_needle_mesh()

	ribbon_mat = ShaderMaterial.new()
	ribbon_mat.shader = LIGHT_SLASH_SHADER
	ribbon_mat.set_shader_parameter("core_color", SILVER_CORE)
	ribbon_mat.set_shader_parameter("edge_color", STEEL_EDGE)
	ribbon_mat.set_shader_parameter("emission_strength", 2.35)
	ribbon_mat.set_shader_parameter("opacity_scale", 0.85)
	ribbon_mat.set_shader_parameter("stage_boost", 0.65)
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

static func _build_cross_needle_mesh() -> ArrayMesh:
	# 沿 -Z 方向延伸 1.0m 的正交双面穿刺光束片（水平 + 竖直双片，任意视角均为极细锐枪尖剑光）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 12
	for plane_i in 2:
		for i in range(SEGS):
			var u0 := float(i) / float(SEGS)
			var u1 := float(i + 1) / float(SEGS)
			var z0 := -u0
			var z1 := -u1
			var hw := 0.5
			var off_a := Vector3(hw, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, hw, 0.0)
			var p00 := Vector3(0.0, 0.0, z0) - off_a
			var p01 := Vector3(0.0, 0.0, z0) + off_a
			var p10 := Vector3(0.0, 0.0, z1) - off_a
			var p11 := Vector3(0.0, 0.0, z1) + off_a
			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p01)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p10)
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
	for e in active_lances:
		if is_instance_valid(e.node):
			e.node.queue_free()
	active_lances.clear()
	for n in active_nodes:
		if is_instance_valid(n):
			n.queue_free()
	active_nodes.clear()

func set_blade_trail(enabled: bool, life := 0.22) -> void:
	trail_active = enabled
	trail_life = life
	if not enabled:
		has_prev_sample = false

func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_update_ribbon(delta)
	_update_lances(delta)

func _update_ribbon(delta: float) -> void:
	for s in trail_samples:
		s[2] -= delta
	while not trail_samples.is_empty() and trail_samples[0][2] <= 0.0:
		trail_samples.pop_front()

	if trail_active and is_instance_valid(weapon):
		var blade := weapon.get_global_transform_interpolated()
		var inner := blade * Vector3(0.0, 0.14, 0.0)
		var tip_y := maxf(0.95, float(weapon.blade_length) + 0.22)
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
		ribbon.surface_set_color(c0); ribbon.surface_set_uv(Vector2(u0, 0.0)); ribbon.surface_add_vertex(a[0])
		ribbon.surface_set_color(c0); ribbon.surface_set_uv(Vector2(u0, 1.0)); ribbon.surface_add_vertex(a[1])
		ribbon.surface_set_color(c1); ribbon.surface_set_uv(Vector2(u1, 1.0)); ribbon.surface_add_vertex(b[1])
		ribbon.surface_set_color(c0); ribbon.surface_set_uv(Vector2(u0, 0.0)); ribbon.surface_add_vertex(a[0])
		ribbon.surface_set_color(c1); ribbon.surface_set_uv(Vector2(u1, 1.0)); ribbon.surface_add_vertex(b[1])
		ribbon.surface_set_color(c1); ribbon.surface_set_uv(Vector2(u1, 0.0)); ribbon.surface_add_vertex(b[0])
	ribbon.surface_end()

func _update_lances(delta: float) -> void:
	for i in range(active_lances.size() - 1, -1, -1):
		var e := active_lances[i]
		e.age += delta
		var p: float = e.age / e.duration
		if p >= 1.0 or not is_instance_valid(e.node):
			if is_instance_valid(e.node):
				e.node.queue_free()
			active_lances.remove_at(i)
			continue
		var ease_p := 1.0 - pow(1.0 - p, 2.2)
		var pos: Vector3 = e.origin + e.dir * (e.advance * ease_p)
		var len_cur: float = lerpf(e.length * 0.55, e.length, minf(p * 3.8, 1.0))
		var wid_cur: float = e.width * lerpf(1.15, 0.55, p)
		e.node.global_transform = Transform3D(e.basis.scaled_local(Vector3(wid_cur, wid_cur, len_cur)), pos)
		e.mat.set_shader_parameter("progress", p)

# ==============================================================================
# 1. 短距前冲起手：脚跟与低拖剑尖迸出细碎银星
# ==============================================================================
func spawn_dash_sparks(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	_spawn_silver_sparks(host, origin + Vector3.UP * 0.22, (-fwd * 0.75 + Vector3.UP * 0.45).normalized(),
		16, 0.34, 2.4, 6.2, 42.0, 0.14)
	_spawn_ground_dust(host, origin + Vector3.UP * 0.10, 8, 0.36, 0.35, 2.0, 0.72)

# ==============================================================================
# 2. 高频连刺（第 1~5 刺）：极细锐银色穿刺剑光 + 窄扇形高频银星 + 剑尖微光
# ==============================================================================
func spawn_rapid_needle(origin: Vector3, thrust_dir: Vector3, lateral_offset: Vector3, length_m := 3.6, width_m := 0.24, intensity := 3.5) -> void:
	if DisplayServer.get_name() == "headless" or needle_mesh == null:
		return
	var host := _get_world_host()
	if host == null:
		return
	var dir := thrust_dir.normalized() if thrust_dir.length_squared() > 0.001 else Vector3.FORWARD
	var start_pt := origin + Vector3.UP * 1.02 + lateral_offset + dir * 0.35

	var mat := ShaderMaterial.new()
	mat.shader = NEEDLE_SHADER
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("intensity", intensity)
	mat.render_priority = 3

	var node := MeshInstance3D.new()
	node.mesh = needle_mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(node)
	var basis := Basis.looking_at(dir, Vector3.UP)
	node.global_transform = Transform3D(basis.scaled_local(Vector3(width_m, width_m, length_m * 0.55)), start_pt)
	node.reset_physics_interpolation()
	active_lances.append({
		"node": node,
		"mat": mat,
		"origin": start_pt,
		"dir": dir,
		"basis": basis,
		"length": length_m,
		"width": width_m,
		"advance": 1.05,
		"age": 0.0,
		"duration": 0.28,
	})

	# 沿单刺方向喷射细长银白火星（模拟视频 00:03 高频穿刺银星）
	_spawn_silver_sparks(host, start_pt + dir * 1.15, dir, 14, 0.28, 4.8, 12.0, 34.0, 0.16)
	_spawn_flash_light(host, start_pt + dir * 1.0, SILVER_CORE, 2.0, 3.6, 0.09)

# ==============================================================================
# 3. 终结重刺（第 6 刺，还原视频 00:04）：耀眼贯穿银枪光束 + 放射银星爆发 + 冷银裂地纹
# ==============================================================================
func spawn_finisher_thrust(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var right := fwd.cross(Vector3.UP).normalized()
	var yaw := atan2(-fwd.x, -fwd.z)

	# 主贯穿液银光束 + 左右双伴生细银丝
	spawn_rapid_needle(origin, fwd, Vector3.ZERO, 5.2, 0.44, 4.8)
	spawn_rapid_needle(origin, (fwd + right * 0.08).normalized(), right * 0.12 + Vector3.UP * 0.06, 4.0, 0.18, 3.2)
	spawn_rapid_needle(origin, (fwd - right * 0.08).normalized(), -right * 0.12 - Vector3.UP * 0.06, 4.0, 0.18, 3.2)

	# 垂直于刺击方向的清脆银色破空气环
	var burst_pt := origin + Vector3.UP * 1.02 + fwd * 1.65
	CombatVFX.spawn_shock_ring(host, burst_pt, fwd, STEEL_EDGE, SILVER_CORE, 2.8, 0.26)

	# 放射状细长液银星雨爆发（还原视频 00:04 满屏清脆银星）
	_spawn_silver_sparks(host, burst_pt, (fwd * 0.45 + Vector3.UP * 0.25).normalized(), 58, 0.56, 5.8, 15.5, 118.0, 0.22)
	# 后续缓慢飘散的银白余屑（还原视频 00:05~00:08 收剑漂浮星屑）
	_spawn_drifting_motes(host, burst_pt + fwd * 0.4, 28, 0.95)

	# 脚下/前方冷银裂地纹贴花（纯银白冷色，还原视频 00:04~00:05 地面银裂）
	var crater := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4.2, 4.2)
	crater.mesh = plane
	crater.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cmat := ShaderMaterial.new()
	cmat.shader = GROUND_CRATER_SHADER
	cmat.set_shader_parameter("progress", 0.0)
	cmat.set_shader_parameter("ember_color", Color(0.84, 0.92, 1.0))
	cmat.set_shader_parameter("core_color", SILVER_CORE)
	crater.material_override = cmat
	host.add_child(crater)
	crater.global_transform = Transform3D(Basis(Vector3.UP, yaw), origin + fwd * 1.45 + Vector3.UP * 0.032)
	crater.reset_physics_interpolation()
	var tw := crater.create_tween()
	tw.tween_method(func(v: float): cmat.set_shader_parameter("progress", v), 0.0, 1.0, 1.15)
	tw.tween_callback(crater.queue_free)

	_spawn_flash_light(host, burst_pt, SILVER_CORE, 4.2, 6.8, 0.18)

# ==============================================================================
# 通用命中反馈：利落银星穿透点闪
# ==============================================================================
func impact(position: Vector3, direction: Vector3, sweep: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	var axis := sweep.normalized() if sweep.length_squared() > 0.001 else fwd
	CombatVFX.spawn_slash_mark(host, position, fwd, axis, SILVER_CORE, STEEL_EDGE, 0.65, 0.14)
	_spawn_silver_sparks(host, position, fwd, 10, 0.24, 4.0, 9.5, 48.0, 0.14)

func _spawn_silver_sparks(host: Node, at: Vector3, dir: Vector3, amount: int, lifetime: float,
		vel_min: float, vel_max: float, spread: float, streak_len: float) -> void:
	var sparks := GPUParticles3D.new()
	sparks.amount = amount
	sparks.lifetime = lifetime
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	proc.spread = spread
	proc.initial_velocity_min = vel_min
	proc.initial_velocity_max = vel_max
	proc.gravity = Vector3(0.0, -5.5, 0.0)
	proc.damping_min = 3.2
	proc.damping_max = 6.2
	proc.scale_min = 0.70
	proc.scale_max = 1.35
	proc.color = Color(0.97, 0.99, 1.0, 1.0)
	sparks.process_material = proc
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.011, 0.011, streak_len)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.98, 0.99, 1.0, 0.95)
	mat.emission_enabled = true
	mat.emission = SILVER_CORE
	mat.emission_energy_multiplier = 4.2
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	mesh.material = mat
	sparks.draw_pass_1 = mesh
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	host.add_child(sparks)
	sparks.global_position = at
	sparks.emitting = true
	_track_transient(sparks, lifetime + 0.14)

func _spawn_drifting_motes(host: Node, at: Vector3, amount: int, lifetime: float) -> void:
	var motes := CPUParticles3D.new()
	motes.amount = amount
	motes.lifetime = lifetime
	motes.one_shot = true
	motes.explosiveness = 0.88
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := SphereMesh.new()
	q.radius = 0.018
	q.height = 0.055
	q.radial_segments = 6
	q.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.95, 0.98, 1.0, 0.85)
	mat.emission_enabled = true
	mat.emission = SILVER_CORE
	mat.emission_energy_multiplier = 3.2
	q.material = mat
	motes.mesh = q
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	motes.emission_sphere_radius = 1.45
	motes.direction = Vector3(0.0, 0.35, 0.0)
	motes.spread = 180.0
	motes.gravity = Vector3(0.0, -0.4, 0.0)
	motes.initial_velocity_min = 0.5
	motes.initial_velocity_max = 1.8
	motes.damping_min = 2.0
	motes.damping_max = 3.5
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.0)])
	motes.color_ramp = ramp
	host.add_child(motes)
	motes.global_position = at
	motes.emitting = true
	_track_transient(motes, lifetime + 0.14)

func _spawn_ground_dust(host: Node, at: Vector3, amount: int, lifetime: float, ring_r: float, vel_max: float, scale_max: float) -> void:
	var dust := CPUParticles3D.new()
	dust.amount = amount
	dust.lifetime = lifetime
	dust.one_shot = true
	dust.explosiveness = 0.92
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(0.95, 0.72)
	dust.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_DUST_SHADER
	dust.material_override = mat
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_axis = Vector3.UP
	dust.emission_ring_height = 0.05
	dust.emission_ring_radius = ring_r
	dust.emission_ring_inner_radius = ring_r * 0.3
	dust.direction = Vector3(1.0, 0.14, 0.0)
	dust.spread = 180.0
	dust.flatness = 0.85
	dust.gravity = Vector3(0.0, 0.4, 0.0)
	dust.initial_velocity_min = vel_max * 0.4
	dust.initial_velocity_max = vel_max
	dust.damping_min = 3.5
	dust.damping_max = 5.5
	dust.scale_amount_min = scale_max * 0.5
	dust.scale_amount_max = scale_max
	host.add_child(dust)
	dust.global_position = at
	dust.emitting = true
	_track_transient(dust, lifetime + 0.14)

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
