extends Node3D

## 长刀专属高级特效器（宽幅水墨气浪 + 残影月弧风格）：
## - 统一接入 `VFXFactory` 底座（`slash_ribbon.gdshader` / `shockwave_ring.gdshader` / `hit_spark_burst`）
## - 实时宽幅刀锋丝带采用 `rebuild_smooth_arc_ribbon` 柔和弧形重建，零硬折角
## - 默认 `element_type = &"none"`（银白核心 + 青灰水墨气浪 + 偏浓青墨暗边），完整预留秘境附魔换色与元素粒子位。

const VFX := preload("res://scripts/vfx/vfx_factory.gd")

var weapon: Node3D
var element_type: StringName = &"none"

var ribbon := ImmediateMesh.new()
var ribbon_visual: MeshInstance3D
var ribbon_mat: ShaderMaterial
var trail_active := false
var trail_life := 0.24
var trail_dissolve := 0.0
var trail_samples: Array = []
var _elem_trail_emit_timer: float = 0.0
var active_nodes: Array[Node] = []

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	ribbon_mat = VFX.create_slash_ribbon_material({
		"weapon_style": &"long_blade",
		"element_type": element_type,
		"streak_density": 12.0,
		"streak_stretch": 1.38,
		"flow_speed": 3.0,
		"tail_fray": 1.56,
		"razor_position": 0.87,
		"razor_width": 0.066,
		"core_hdr": 3.55,
		"edge_hdr": 1.45,
		"ink_edge_strength": 0.78,
		"opacity_scale": 0.96,
		"render_priority": 2,
	})
	ribbon_visual = MeshInstance3D.new()
	ribbon_visual.mesh = ribbon
	ribbon_visual.material_override = ribbon_mat
	ribbon_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ribbon_visual)
	ribbon_visual.top_level = true
	ribbon_visual.global_transform = Transform3D.IDENTITY

func _exit_tree() -> void:
	if has_meta("_transferring_to_clone") and bool(get_meta("_transferring_to_clone")):
		return
	clear_active_vfx()

func _get_world_host() -> Node:
	var p := get_parent()
	if p != null and p.get_parent() != null:
		return p.get_parent()
	return get_tree().current_scene if get_tree() != null else null

func _track_transient(node: Node, lifetime: float) -> void:
	active_nodes.append(node)
	var tree := get_tree()
	if tree == null:
		return
	var timer := tree.create_timer(lifetime)
	timer.timeout.connect(func() -> void:
		active_nodes.erase(node)
		if is_instance_valid(node):
			node.queue_free())

func clear_active_vfx() -> void:
	trail_active = false
	trail_dissolve = 0.0
	trail_samples.clear()
	if ribbon.get_surface_count() > 0:
		ribbon.clear_surfaces()
	for n in active_nodes:
		if is_instance_valid(n):
			n.queue_free()
	active_nodes.clear()

func set_blade_trail(enabled: bool, life := 0.24, core_hdr := 3.6, edge_col: Color = Color(-1, -1, -1),
		deflect_gold := false) -> void:
	trail_active = enabled
	trail_life = life
	if enabled and ribbon_mat != null:
		trail_dissolve = 0.0
		var pal := VFX.get_deflect_gold_palette() if deflect_gold else VFX.get_weapon_palette(&"long_blade", element_type)
		ribbon_mat.set_shader_parameter("core_color", pal["core_color"])
		ribbon_mat.set_shader_parameter("edge_color", edge_col if edge_col.r >= 0.0 else pal["edge_color"])
		ribbon_mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
		ribbon_mat.set_shader_parameter("core_hdr", core_hdr)
		ribbon_mat.set_shader_parameter("edge_hdr", 2.45 if deflect_gold else 1.45)
		ribbon_mat.set_shader_parameter("dissolve_progress", 0.0)

func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for s in trail_samples:
		s[2] -= delta
	while not trail_samples.is_empty() and trail_samples[0][2] <= 0.0:
		trail_samples.pop_front()

	if trail_active and is_instance_valid(weapon):
		trail_dissolve = 0.0
		var blade := weapon.get_global_transform_interpolated()
		# 长刀宽幅水墨气浪采样（弧宽约直剑 1.7x）
		var inner := blade * Vector3(0.0, 0.02, 0.0)
		var tip_y := maxf(1.58, float(weapon.blade_length) + 0.42)
		var outer := blade * Vector3(0.0, tip_y, 0.0)
		trail_samples.append([inner, outer, trail_life, trail_life])
		if element_type == &"fire" or element_type == &"lightning":
			_elem_trail_emit_timer -= delta
			if _elem_trail_emit_timer <= 0.0:
				_elem_trail_emit_timer = 0.075
				var host: Node = _get_world_host()
				if host != null:
					VFX.spawn_element_accent_particles(host, outer, (outer - inner).normalized(), element_type, 0.85, false)
	else:
		_elem_trail_emit_timer = 0.0
		if not trail_samples.is_empty():
			trail_dissolve = clampf(trail_dissolve + (delta * 0.85) / maxf(trail_life, 0.06), 0.0, 1.0)
		else:
			trail_dissolve = 0.0

	if ribbon_mat != null:
		ribbon_mat.set_shader_parameter("dissolve_progress", trail_dissolve)
	VFX.rebuild_smooth_arc_ribbon(ribbon, trail_samples, 8, 3, 0.08)

func impact(position: Vector3, direction: Vector3, sweep: Vector3, burst_scale := 1.15,
		deflect_gold := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var axis := sweep.normalized() if sweep.length_squared() > 0.001 else Vector3.RIGHT
	var fwd := direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	VFX.spawn_hit_spark_burst(host, position, fwd, axis, burst_scale, {
		"weapon_style": &"long_blade",
		"element_type": element_type,
		"deflect_gold": deflect_gold,
		"slash_count": 3,
		"duration": 0.25 if deflect_gold else 0.21,
		"spark_amount": 30 if deflect_gold else 20,
		"core_hdr": 7.2 if deflect_gold else 5.4,
		"edge_hdr": 2.55 if deflect_gold else 1.8,
		"ink_edge_strength": 0.62 if deflect_gold else 0.68,
	})

## 长刀精准弹反反击「金弧·逆刃断月」：240° 宽幅白金鎏金水墨半月刀光 + 鎏金扩散冲击波环 + 双层金色十字星芒
func spawn_deflect_gold_crescent(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var slash_pos := origin + Vector3.UP * 1.06 + fwd * 0.22

	# 1. 主体 240° 宽幅白金鎏金水墨半月刀光（双层 slash_ribbon + slash_ribbon_core）
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(-11.0))
	VFX.spawn_arc_slash(host, slash_pos, arc_basis, {
		"weapon_style": &"long_blade",
		"deflect_gold": true,
		"arc_deg": 240.0,
		"inner_radius": 0.78,
		"outer_radius": 2.85,
		"start_scale": Vector3(0.84, 1.0, 0.84),
		"end_scale": Vector3(1.38, 1.0, 1.34),
		"travel_dist": 0.95,
		"travel_dir": fwd,
		"spin_deg": 32.0,
		"duration": 0.44,
		"dissolve_delay": 0.26,
		"head_sweep_speed": 4.2,
		"streak_density": 14.5,
		"streak_stretch": 1.48,
		"tail_fray": 1.66,
		"razor_position": 0.87,
		"razor_width": 0.072,
		"core_hdr": 5.8,
		"edge_hdr": 2.45,
		"ink_edge_strength": 0.74,
		"dual_layer": true,
	})
	# 外缘错层细芒鎏金弧光，强化水墨逆刃断月的空间层次
	var echo_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(8.0))
	VFX.spawn_arc_slash(host, slash_pos + Vector3.UP * 0.14, echo_basis, {
		"weapon_style": &"long_blade",
		"deflect_gold": true,
		"arc_deg": 210.0,
		"inner_radius": 1.15,
		"outer_radius": 2.55,
		"start_scale": Vector3(0.90, 1.0, 0.90),
		"end_scale": Vector3(1.48, 1.0, 1.42),
		"travel_dist": 1.20,
		"travel_dir": fwd,
		"spin_deg": 24.0,
		"duration": 0.38,
		"dissolve_delay": 0.22,
		"streak_density": 16.0,
		"tail_fray": 1.72,
		"razor_width": 0.056,
		"core_hdr": 4.6,
		"edge_hdr": 2.25,
		"ink_edge_strength": 0.68,
		"dual_layer": false,
	})

	# 2. 双层鎏金空气冲击波环 + 刀锋中心双层白金十字星芒
	VFX.spawn_shockwave_ring(host, origin + Vector3.UP * 0.96 + fwd * 0.45, Vector3.UP, 5.6, 0.36, {
		"deflect_gold": true,
		"ring_thickness": 0.095,
		"radial_streaks": 20.0,
		"core_hdr": 5.4,
		"edge_hdr": 2.35,
		"ink_edge_strength": 0.58,
	})
	VFX.spawn_shockwave_ring(host, origin + Vector3.UP * 0.12 + fwd * 0.45, Vector3.UP, 4.4, 0.32, {
		"deflect_gold": true,
		"ring_thickness": 0.08,
		"radial_streaks": 16.0,
		"core_hdr": 4.4,
		"edge_hdr": 2.05,
		"ink_edge_strength": 0.52,
	})
	VFX.spawn_deflect_gold_dual_starburst(host, slash_pos + fwd * 1.15, fwd, 1.22)
	VFX.spawn_ground_dust_burst(host, origin + Vector3.UP * 0.12 + fwd * 0.65, fwd, 14, 0.90, 3.6, 1.22, true)

## 长刀 Q（惊鸿居合）原版命中与拔刀斩波效果（按用户偏好保留原版手感与视觉）
func spawn_iai_impact(position: Vector3, direction: Vector3, sweep: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var axis := sweep.normalized() if sweep.length_squared() > 0.001 else Vector3.RIGHT
	var fwd := direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning":
		var pal: Dictionary = VFX.get_element_palette(norm_elem)
		var core_col: Color = pal["core_color"] as Color
		var edge_col: Color = pal["edge_color"] as Color
		CombatVFX.spawn_slash_mark(host, position, fwd, axis, core_col, edge_col, 0.95, 0.22)
		VFX.spawn_shockwave_ring(host, position, fwd, 2.35, 0.24, {
			"element_type": norm_elem,
			"ring_thickness": 0.09,
			"core_hdr": 4.4,
		})
		VFX.spawn_element_accent_particles(host, position, axis, norm_elem, 1.05, true)
		return
	CombatVFX.spawn_slash_mark(host, position, fwd, axis, Color(0.95, 0.97, 1.0), Color(0.68, 0.74, 0.82), 0.95, 0.22)
	CombatVFX.spawn_shock_ring(host, position, fwd, Color(0.68, 0.74, 0.82), Color(0.95, 0.97, 1.0), 2.2, 0.22)

func spawn_iai_wind_arc(origin: Vector3, direction: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(direction.x, 0.0, direction.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var right := fwd.cross(Vector3.UP).normalized()
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning":
		var pal: Dictionary = VFX.get_element_palette(norm_elem)
		var core_col: Color = pal["core_color"] as Color
		var edge_col: Color = pal["edge_color"] as Color
		CombatVFX.spawn_slash_mark(host, origin + Vector3.UP * 1.05 + fwd * 1.1, Vector3.UP, right,
			core_col, edge_col, 2.8, 0.28)
		VFX.spawn_shockwave_ring(host, origin + Vector3.UP * 0.14, Vector3.UP, 3.8, 0.30, {
			"element_type": norm_elem,
			"ring_thickness": 0.095,
			"core_hdr": 4.5,
		})
		VFX.spawn_element_accent_particles(host, origin + Vector3.UP * 1.0 + fwd * 1.1, fwd, norm_elem, 1.15, false)
		return
	CombatVFX.spawn_slash_mark(host, origin + Vector3.UP * 1.05 + fwd * 1.1, Vector3.UP, right,
		Color(0.95, 0.97, 1.0), Color(0.84, 0.88, 0.94), 2.8, 0.28)
	CombatVFX.spawn_shock_ring(host, origin + Vector3.UP * 0.14, Vector3.UP, Color(0.68, 0.74, 0.82), Color(0.95, 0.97, 1.0), 3.6, 0.30)
