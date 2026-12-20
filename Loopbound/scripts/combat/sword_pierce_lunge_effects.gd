extends Node3D

## 青冥直剑 Q 技能 — 疾影连刺专属无属性特效器（严格还原参考视频质感）：
## - 冲刺起手：贴地细碎银白火星 + 残影
## - 高频 5~6 段连刺：极细锐液银穿刺剑光（双正交薄片 needle_lance.gdshader，任意视角皆锐利）+ 窄扇形高频银星迸溅 + 飘逸冷银风丝带
## - 终结重刺：水平耀眼液银贯穿光束 + 大范围放射状细长银星爆发 + 脚下/前方冷银裂地纹 + 飘散微光残屑
## 全程纯冷钢/液银无属性色调，零元素色偏。

const GROUND_CRATER_SHADER := preload("res://assets/vfx/common/ground_crater_slam.gdshader")
const GROUND_DUST_SHADER := preload("res://assets/vfx/dash_slash/ground_dust.gdshader")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")

const SILVER_CORE := Color(0.98, 0.99, 1.0)
const STEEL_EDGE := Color(0.58, 0.72, 0.86)

var weapon: Node3D
var element_type: StringName = &"none"
var ribbon: ImmediateMesh = ImmediateMesh.new()
var ribbon_visual: MeshInstance3D
var ribbon_mat: ShaderMaterial
var flame_outer_ribbon: ImmediateMesh = ImmediateMesh.new()
var flame_outer_visual: MeshInstance3D
var flame_outer_mat: ShaderMaterial
var flame_outer_samples: Array = []
var flame_outer_dissolve: float = 0.0
var trail_active := false
var trail_life := 0.18
var trail_dissolve := 0.0
var trail_samples: Array = []
var prev_base := Vector3.ZERO
var prev_tip := Vector3.ZERO
var has_prev_sample := false
var _elem_trail_emit_timer: float = 0.0

var active_nodes: Array[Node] = []

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	ribbon_mat = VFX.create_slash_ribbon_material({
		"element_type": element_type,
		"streak_density": 16.0,
		"streak_stretch": 1.8,
		"flow_speed": 4.2,
		"tail_fray": 1.28,
		"razor_position": 0.90,
		"razor_width": 0.042,
		"core_hdr": 3.5,
		"edge_hdr": 1.38,
		"ink_edge_strength": 0.60,
		"opacity_scale": 0.94,
		"render_priority": 2,
	})

	ribbon_visual = MeshInstance3D.new()
	ribbon_visual.mesh = ribbon
	ribbon_visual.material_override = ribbon_mat
	ribbon_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ribbon_visual)
	ribbon_visual.top_level = true
	ribbon_visual.global_transform = Transform3D.IDENTITY

	flame_outer_mat = VFX.create_slash_ribbon_material({
		"element_type": &"fire",
		"fire_layer": 2,
		"streak_density": 14.0,
		"streak_stretch": 1.65,
		"flow_speed": 6.4,
		"tail_fray": 1.48,
		"razor_position": 0.62,
		"razor_width": 0.055,
		"core_hdr": 2.25,
		"edge_hdr": 1.38,
		"ink_edge_strength": 0.88,
		"opacity_scale": 0.92,
		"render_priority": 1,
	})
	flame_outer_visual = MeshInstance3D.new()
	flame_outer_visual.mesh = flame_outer_ribbon
	flame_outer_visual.material_override = flame_outer_mat
	flame_outer_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_outer_visual.visible = false
	add_child(flame_outer_visual)
	flame_outer_visual.top_level = true
	flame_outer_visual.global_transform = Transform3D.IDENTITY

func _exit_tree() -> void:
	if has_meta("_transferring_to_clone") and bool(get_meta("_transferring_to_clone")):
		return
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
	trail_dissolve = 0.0
	flame_outer_dissolve = 0.0
	trail_samples.clear()
	flame_outer_samples.clear()
	if ribbon.get_surface_count() > 0:
		ribbon.clear_surfaces()
	if flame_outer_ribbon.get_surface_count() > 0:
		flame_outer_ribbon.clear_surfaces()
	if is_instance_valid(flame_outer_visual):
		flame_outer_visual.visible = false
	for n in active_nodes:
		if is_instance_valid(n):
			n.queue_free()
	active_nodes.clear()

func set_blade_trail(enabled: bool, life := 0.18) -> void:
	trail_active = enabled
	trail_life = life
	if not enabled:
		has_prev_sample = false
	elif ribbon_mat != null:
		trail_dissolve = 0.0
		flame_outer_dissolve = 0.0
		var pal: Dictionary = VFX.get_element_palette(element_type)
		ribbon_mat.set_shader_parameter("core_color", pal["core_color"])
		ribbon_mat.set_shader_parameter("edge_color", pal["edge_color"])
		ribbon_mat.set_shader_parameter("mid_color", pal.get("mid_color", pal["edge_color"]))
		ribbon_mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
		ribbon_mat.set_shader_parameter("effect_mode", int(pal.get("effect_mode", 0)))
		ribbon_mat.set_shader_parameter("fire_layer", 1 if element_type == &"fire" else 0)
		ribbon_mat.set_shader_parameter("dissolve_progress", 0.0)
		if is_instance_valid(flame_outer_visual):
			flame_outer_visual.visible = (element_type == &"fire")
		if flame_outer_mat != null:
			flame_outer_mat.set_shader_parameter("dissolve_progress", 0.0)

func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_update_ribbon(delta)

func _update_ribbon(delta: float) -> void:
	for s in trail_samples:
		s[2] -= delta
	while not trail_samples.is_empty() and trail_samples[0][2] <= 0.0:
		trail_samples.pop_front()
	for fs in flame_outer_samples:
		fs[2] -= delta
	while not flame_outer_samples.is_empty() and flame_outer_samples[0][2] <= 0.0:
		flame_outer_samples.pop_front()

	if trail_active and is_instance_valid(weapon):
		trail_dissolve = 0.0
		flame_outer_dissolve = 0.0
		var blade: Transform3D = weapon.get_global_transform_interpolated()
		var inner: Vector3 = blade * Vector3(0.0, 0.30, 0.0)
		var tip_y: float = maxf(0.98, float(weapon.blade_length) + 0.22)
		var outer: Vector3 = blade * Vector3(0.0, tip_y, 0.0)
		var prev_tip_snap: Vector3 = prev_tip
		var had_prev: bool = has_prev_sample
		trail_samples.append([inner, outer, trail_life, trail_life])
		if element_type == &"fire":
			var outer_life: float = trail_life + 0.10
			flame_outer_samples.append([inner, outer, outer_life, outer_life])
		prev_base = inner
		prev_tip = outer
		has_prev_sample = true
		if element_type == &"fire":
			_elem_trail_emit_timer -= delta
			if _elem_trail_emit_timer <= 0.0:
				_elem_trail_emit_timer = 0.075
				var host: Node = _get_world_host()
				if host != null:
					var tangent: Vector3 = (outer - prev_tip_snap).normalized() if (had_prev and outer.distance_squared_to(prev_tip_snap) > 0.0004) else (outer - inner).normalized()
					VFX.spawn_fire_slash_sparks(host, outer, tangent, 6, 0.72, false)
		elif element_type == &"lightning":
			_elem_trail_emit_timer -= delta
			if _elem_trail_emit_timer <= 0.0:
				_elem_trail_emit_timer = 0.075
				var host: Node = _get_world_host()
				if host != null:
					VFX.spawn_element_accent_particles(host, outer, (outer - inner).normalized(), element_type, 0.72, false)
	else:
		has_prev_sample = false
		_elem_trail_emit_timer = 0.0
		if not trail_samples.is_empty():
			trail_dissolve = clampf(trail_dissolve + delta / maxf(trail_life, 0.06), 0.0, 1.0)
		else:
			trail_dissolve = 0.0
		if not flame_outer_samples.is_empty():
			flame_outer_dissolve = clampf(flame_outer_dissolve + delta / maxf(trail_life + 0.10, 0.12), 0.0, 1.0)
		else:
			flame_outer_dissolve = 0.0

	if ribbon_mat != null:
		ribbon_mat.set_shader_parameter("dissolve_progress", trail_dissolve)
	VFX.rebuild_smooth_arc_ribbon(ribbon, trail_samples, 8, 3, 0.08)

	if is_instance_valid(flame_outer_visual):
		var show_outer: bool = (element_type == &"fire" or not flame_outer_samples.is_empty()) and not flame_outer_samples.is_empty()
		flame_outer_visual.visible = show_outer
		if flame_outer_mat != null:
			flame_outer_mat.set_shader_parameter("dissolve_progress", flame_outer_dissolve)
		if show_outer:
			VFX.rebuild_widened_fire_ribbon(flame_outer_ribbon, flame_outer_samples, 1.75, 8, 3, 0.08)
		elif flame_outer_ribbon.get_surface_count() > 0:
			flame_outer_ribbon.clear_surfaces()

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
# 2. 高频连刺：极细银白穿刺光束 + 锥形破风气环 + 窄扇形高频银星
# ==============================================================================
func spawn_rapid_needle(origin: Vector3, thrust_dir: Vector3, lateral_offset: Vector3, length_m := 3.8, width_m := 0.20, intensity := 3.6) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var dir := thrust_dir.normalized() if thrust_dir.length_squared() > 0.001 else Vector3.FORWARD
	var start_pt := origin + Vector3.UP * 1.02 + lateral_offset + dir * 0.35

	VFX.spawn_pierce_beam(host, start_pt, dir, {
		"element_type": element_type,
		"is_finisher": false,
		"length": length_m,
		"width": minf(width_m, 0.22),
		"advance": 1.15,
		"duration": 0.22,
		"core_hdr": intensity,
		"streak_density": 18.0,
		"with_cone_ring": true,
		"cone_ring_size": clampf(width_m * 4.6, 0.85, 1.55),
		"cone_depth": 0.48,
	})

	# 沿单刺方向喷射细长银白火星
	_spawn_silver_sparks(host, start_pt + dir * 1.10, dir, 12, 0.24, 5.2, 12.5, 30.0, 0.16)
	_spawn_flash_light(host, start_pt + dir * 1.0, SILVER_CORE, 1.9, 3.4, 0.08)

# ==============================================================================
# 3. 终结重刺：耀眼贯穿液银光束 + 双重锥形破风气环 + 放射银星爆发 + 冷银裂地纹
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

	# 主贯穿液银光束 + 左右双伴生极细银丝
	var start_main := origin + Vector3.UP * 1.02 + fwd * 0.35
	VFX.spawn_pierce_beam(host, start_main, fwd, {
		"element_type": element_type,
		"is_finisher": true,
		"length": 5.4,
		"width": 0.36,
		"advance": 1.45,
		"duration": 0.30,
		"core_hdr": 5.0,
		"streak_density": 20.0,
		"with_cone_ring": true,
		"cone_ring_size": 2.15,
		"cone_depth": 0.78,
	})
	VFX.spawn_pierce_beam(host, start_main + right * 0.14 + Vector3.UP * 0.06, (fwd + right * 0.08).normalized(), {
		"element_type": element_type,
		"skip_fire_preset": true,
		"length": 4.2,
		"width": 0.16,
		"advance": 1.20,
		"duration": 0.24,
		"core_hdr": 3.8,
		"with_cone_ring": false,
	})
	VFX.spawn_pierce_beam(host, start_main - right * 0.14 - Vector3.UP * 0.06, (fwd - right * 0.08).normalized(), {
		"element_type": element_type,
		"skip_fire_preset": true,
		"length": 4.2,
		"width": 0.16,
		"advance": 1.20,
		"duration": 0.24,
		"core_hdr": 3.8,
		"with_cone_ring": false,
	})

	# 垂直于刺击方向的清脆银色空气冲击波环（新底座 shockwave_ring）
	var burst_pt := origin + Vector3.UP * 1.02 + fwd * 1.75
	VFX.spawn_shockwave_ring(host, burst_pt, fwd, 3.0, 0.26, {
		"element_type": element_type,
		"ring_thickness": 0.09,
		"core_hdr": 4.4,
		"ink_edge_strength": 0.56,
		"cone_depth": 0.65,
		"advance_dist": 0.85,
	})
	VFX.spawn_shockwave_ring(host, origin + Vector3.UP * 0.12 + fwd * 1.55, Vector3.UP, 3.2, 0.30, {
		"element_type": element_type,
		"ring_thickness": 0.08,
		"core_hdr": 3.6,
		"ink_edge_strength": 0.52,
	})

	# 放射状细长液银星雨爆发 + 漂浮星屑
	_spawn_silver_sparks(host, burst_pt, (fwd * 0.45 + Vector3.UP * 0.25).normalized(), 54, 0.52, 6.0, 15.8, 110.0, 0.22)
	_spawn_drifting_motes(host, burst_pt + fwd * 0.4, 24, 0.90)

	# 脚下/前方冷银裂地纹贴花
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

	_spawn_flash_light(host, burst_pt, SILVER_CORE, 4.0, 6.4, 0.18)

# ==============================================================================
# 通用命中反馈：定向锐利十字星芒爆点 + 高速飞溅火花
# ==============================================================================
func impact(position: Vector3, direction: Vector3, sweep: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	var axis := sweep.normalized() if sweep.length_squared() > 0.001 else fwd
	VFX.spawn_hit_spark_burst(host, position, fwd, axis, 0.88, {
		"element_type": element_type,
		"slash_count": 3,
		"duration": 0.16,
		"spark_amount": 14,
		"core_hdr": 5.4,
	})

func _spawn_silver_sparks(host: Node, at: Vector3, dir: Vector3, amount: int, lifetime: float,
		vel_min: float, vel_max: float, spread: float, streak_len: float) -> void:
	var sparks := GPUParticles3D.new()
	sparks.emitting = false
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
	var pal: Dictionary = VFX.get_element_palette(element_type)
	var p_core: Color = pal["core_color"] as Color
	var p_edge: Color = pal["edge_color"] as Color
	proc.color = p_core
	sparks.process_material = proc
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.011, 0.011, streak_len)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(p_core.r, p_core.g, p_core.b, 0.95)
	mat.emission_enabled = true
	mat.emission = SILVER_CORE if element_type == &"none" else p_edge
	mat.emission_energy_multiplier = 4.2
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	mesh.material = mat
	sparks.draw_pass_1 = mesh
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	if host is Node3D:
		sparks.position = (host as Node3D).to_local(at)
	host.add_child(sparks)
	sparks.global_position = at
	sparks.reset_physics_interpolation()
	sparks.restart()
	sparks.emitting = true
	_track_transient(sparks, lifetime + 0.14)

func _spawn_drifting_motes(host: Node, at: Vector3, amount: int, lifetime: float) -> void:
	var motes := CPUParticles3D.new()
	motes.emitting = false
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
	if host is Node3D:
		motes.position = (host as Node3D).to_local(at)
	host.add_child(motes)
	motes.global_position = at
	motes.reset_physics_interpolation()
	motes.restart()
	motes.emitting = true
	_track_transient(motes, lifetime + 0.14)

func _spawn_ground_dust(host: Node, at: Vector3, amount: int, lifetime: float, ring_r: float, vel_max: float, scale_max: float) -> void:
	if not VFX.ground_dust_enabled:
		return
	var dust := CPUParticles3D.new()
	dust.emitting = false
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
	if host is Node3D:
		dust.position = (host as Node3D).to_local(at)
	host.add_child(dust)
	dust.global_position = at
	dust.reset_physics_interpolation()
	dust.restart()
	dust.emitting = true
	_track_transient(dust, lifetime + 0.14)

func _spawn_flash_light(host: Node, at: Vector3, col: Color, energy: float, rng: float, dur: float) -> void:
	VFX.trigger_pooled_flash_light(host, at, col, energy, rng, dur, false)
