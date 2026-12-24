extends Node3D

## 青冥直剑技能专属通用特效器（服务 E 燕返·回风 / R 骤雨剑舞等技能）：
## - 实时剑刃拖尾丝带全部采用新底座 `slash_ribbon.gdshader`（极细、锐利、丝缕溶解 + 水墨暗边）
## - 命中反馈全面切换为 `VFX.spawn_hit_spark_burst`（定向交叉十字星芒 + 高速飞溅细碎火花）
## - 瞬态弧光采用 `VFX.spawn_arc_slash`，完整透传 `element_type` 色彩架构。

const GROUND_DUST_SHADER := preload("res://assets/vfx/dash_slash/ground_dust.gdshader")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")

var weapon: Node3D
var element_type: StringName = &"none"

var ribbon := ImmediateMesh.new()
var ribbon_visual: MeshInstance3D
var ribbon_mat: ShaderMaterial
var trail_active := false
var trail_life := 0.16
var trail_fade_dissolve := 0.0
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
		"streak_density": 15.0,
		"streak_stretch": 1.6,
		"flow_speed": 3.4,
		"tail_fray": 1.25,
		"razor_position": 0.89,
		"razor_width": 0.044,
		"core_hdr": 3.4,
		"edge_hdr": 1.35,
		"ink_edge_strength": 0.62,
		"opacity_scale": 0.94,
		"render_priority": 2,
	})
	ribbon_visual = MeshInstance3D.new()
	ribbon_visual.mesh = ribbon
	ribbon_visual.material_override = ribbon_mat
	ribbon_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon_visual.add_to_group("persistent_weapon_trail")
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
	for n in active_nodes:
		if is_instance_valid(n):
			n.queue_free()
	active_nodes.clear()

func set_blade_trail(enabled: bool, life := 0.16, core_hdr := 3.4, edge_col: Color = Color(-1, -1, -1),
		deflect_gold := false) -> void:
	if not deflect_gold and (VFX.normalize_element_type(element_type) == &"ice" or VFX.normalize_element_type(element_type) == &"ink"):
		trail_active = false
		has_prev_sample = false
		trail_samples.clear()
		if ribbon.get_surface_count() > 0:
			ribbon.clear_surfaces()
		return
	trail_active = enabled
	trail_life = life
	if not enabled:
		has_prev_sample = false
	elif ribbon_mat != null:
		trail_fade_dissolve = 0.0
		var pal: Dictionary = VFX.get_deflect_gold_palette() if deflect_gold else VFX.get_element_palette(element_type)
		var eff_mode: int = int(pal.get("effect_mode", 0))
		ribbon_mat.set_shader_parameter("core_color", pal["core_color"])
		ribbon_mat.set_shader_parameter("edge_color", edge_col if edge_col.r >= 0.0 else pal["edge_color"])
		ribbon_mat.set_shader_parameter("mid_color", pal.get("mid_color", pal["edge_color"]))
		ribbon_mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
		ribbon_mat.set_shader_parameter("effect_mode", eff_mode)
		ribbon_mat.set_shader_parameter("core_hdr", core_hdr)
		ribbon_mat.set_shader_parameter("edge_hdr", 2.35 if deflect_gold else 1.35)
		ribbon_mat.set_shader_parameter("opacity_scale", 0.94)
		ribbon_mat.set_shader_parameter("dissolve_progress", 0.0)
		if is_instance_valid(ribbon_visual):
			ribbon_visual.visible = true
			VFX.register_ambient_combat_vfx(ribbon_visual, [ribbon_mat], false, weapon)

func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_update_blade_ribbon(delta)

func _update_blade_ribbon(delta: float) -> void:
	for s in trail_samples:
		s[2] -= delta
	while not trail_samples.is_empty() and trail_samples[0][2] <= 0.0:
		trail_samples.pop_front()

	if trail_active and is_instance_valid(weapon):
		trail_fade_dissolve = 0.0
		var blade := weapon.get_global_transform_interpolated()
		# 窄幅极锐直剑刀光采样：收紧内沿，突出纤细锋利感（交由样条平滑生成柔和弧形）
		var inner := blade * Vector3(0.0, 0.30, 0.0)
		var tip_y := maxf(1.02, float(weapon.blade_length) + 0.22)
		var outer := blade * Vector3(0.0, tip_y, 0.0)
		trail_samples.append([inner, outer, trail_life, trail_life])
		var blade_move_dist: float = outer.distance_to(prev_tip) if has_prev_sample else 0.0
		var prev_outer_snap: Vector3 = prev_tip
		prev_base = inner
		prev_tip = outer
		has_prev_sample = true
		if element_type == &"fire":
			_elem_trail_emit_timer -= delta
			if _elem_trail_emit_timer <= 0.0 or blade_move_dist >= 0.34:
				_elem_trail_emit_timer = 0.055
				var host: Node = _get_world_host()
				if host != null:
					var fire_pts: Array[Vector3] = [outer]
					if blade_move_dist >= 0.34:
						fire_pts.append(prev_outer_snap.lerp(outer, 0.5))
					VFX.spawn_fire_trail(host, outer, (outer - inner).normalized(), {
						"world_points": fire_pts,
						"scale": 0.64,
						"lifetime": 0.42,
						"amount": 4 if fire_pts.size() == 1 else 6,
					})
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
			trail_fade_dissolve = clampf(trail_fade_dissolve + delta / maxf(trail_life, 0.06), 0.0, 1.0)
		else:
			trail_fade_dissolve = 0.0

	if ribbon_mat != null:
		ribbon_mat.set_shader_parameter("dissolve_progress", trail_fade_dissolve)

	VFX.rebuild_smooth_arc_ribbon(ribbon, trail_samples, 8, 3, 0.08)

func spawn_slender_crescent(origin: Vector3, forward: Vector3, roll_deg: float,
		start_scale: Vector3, end_scale: Vector3, travel := 2.0, duration := 0.28,
		core_hdr := 3.6, height_offset := 1.06, dual_layer := true, _unused := 0,
		deflect_gold := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(roll_deg))
	VFX.spawn_arc_slash(host, origin + Vector3.UP * height_offset, arc_basis, {
		"element_type": element_type,
		"deflect_gold": deflect_gold,
		"arc_deg": 152.0,
		"inner_radius": 0.92,
		"outer_radius": 1.44,
		"start_scale": start_scale,
		"end_scale": end_scale,
		"travel_dist": travel,
		"travel_dir": fwd,
		"duration": duration,
		"core_hdr": core_hdr,
		"edge_hdr": 2.35 if deflect_gold else 1.35,
		"streak_density": 16.0,
		"tail_fray": 1.28,
		"razor_width": 0.044,
		"ink_edge_strength": 0.62,
		"dual_layer": dual_layer,
	})

func spawn_deflect_gold_pierce(origin: Vector3, forward: Vector3, length_m := 4.5) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var right := fwd.cross(Vector3.UP).normalized()
	var start_pos := origin + Vector3.UP * 1.06 + fwd * 0.42

	# 1. 4.5m 白金色高亮穿透剑气束（主光束 + 双侧极细鎏金破风丝）
	VFX.spawn_pierce_beam(host, start_pos, fwd, {
		"deflect_gold": true,
		"length": length_m,
		"width": 0.34,
		"advance": 0.55,
		"duration": 0.42,
		"core_hdr": 6.6,
		"edge_hdr": 2.55,
		"streak_density": 20.0,
		"ink_edge_strength": 0.56,
		"with_cone_ring": true,
		"cone_ring_size": 2.25,
		"cone_depth": 0.78,
	})
	VFX.spawn_pierce_beam(host, start_pos + right * 0.13 + Vector3.UP * 0.05, (fwd + right * 0.04).normalized(), {
		"deflect_gold": true,
		"length": length_m * 0.88,
		"width": 0.15,
		"advance": 0.45,
		"duration": 0.34,
		"core_hdr": 5.2,
		"edge_hdr": 2.3,
		"with_cone_ring": false,
	})
	VFX.spawn_pierce_beam(host, start_pos - right * 0.13 - Vector3.UP * 0.05, (fwd - right * 0.04).normalized(), {
		"deflect_gold": true,
		"length": length_m * 0.88,
		"width": 0.15,
		"advance": 0.45,
		"duration": 0.34,
		"core_hdr": 5.2,
		"edge_hdr": 2.3,
		"with_cone_ring": false,
	})

	# 2. 双层金色十字星芒（剑尖突刺爆点 + 贯穿中段星芒）
	VFX.spawn_deflect_gold_dual_starburst(host, start_pos + fwd * 0.55, fwd, 1.18)
	VFX.spawn_deflect_gold_dual_starburst(host, start_pos + fwd * (length_m * 0.48), fwd, 0.92)

	# 3. 鎏金穿透空气冲击波环
	VFX.spawn_shockwave_ring(host, start_pos + fwd * 1.15, fwd, 2.85, 0.38, {
		"deflect_gold": true,
		"ring_thickness": 0.095,
		"radial_streaks": 18.0,
		"core_hdr": 5.6,
		"edge_hdr": 2.4,
		"ink_edge_strength": 0.52,
		"cone_depth": 0.62,
		"advance_dist": 0.95,
	})

func spawn_step_dust(origin: Vector3, forward: Vector3, heavy := false) -> void:
	if not VFX.ground_dust_enabled:
		return
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var dust := CPUParticles3D.new()
	dust.emitting = false
	dust.amount = 14 if heavy else 8
	dust.lifetime = 0.42 if heavy else 0.30
	dust.one_shot = true
	dust.explosiveness = 0.92
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(0.88, 0.66)
	dust.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_DUST_SHADER
	dust.material_override = mat
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_axis = Vector3.UP
	dust.emission_ring_height = 0.05
	dust.emission_ring_radius = 0.48 if heavy else 0.32
	dust.emission_ring_inner_radius = 0.14
	var back_dir := -Vector3(forward.x, 0.0, forward.z).normalized()
	dust.direction = (back_dir + Vector3.UP * 0.25).normalized()
	dust.spread = 115.0
	dust.gravity = Vector3(0.0, 0.35, 0.0)
	dust.initial_velocity_min = 0.8
	dust.initial_velocity_max = 2.6 if heavy else 1.8
	dust.damping_min = 3.5
	dust.damping_max = 5.5
	dust.scale_amount_min = 0.45
	dust.scale_amount_max = 0.92 if heavy else 0.68
	var dust_pos := origin + Vector3.UP * 0.10
	if host is Node3D:
		dust.position = (host as Node3D).to_local(dust_pos)
	host.add_child(dust)
	dust.global_position = dust_pos
	dust.reset_physics_interpolation()
	dust.restart()
	dust.emitting = true
	_track_transient(dust, dust.lifetime + 0.12)

func spawn_charge_gather(origin: Vector3, size := 2.2, duration := 0.17) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	VFX.spawn_shockwave_ring(host, origin + Vector3.UP * 1.02, Vector3.UP, size, duration, {
		"element_type": element_type,
		"ring_thickness": 0.07,
		"core_hdr": 3.2,
		"ink_edge_strength": 0.45,
	})

func impact(position: Vector3, direction: Vector3, sweep: Vector3, burst_scale := 0.95,
		deflect_gold := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	if not deflect_gold and VFX.normalize_element_type(element_type) == &"ice":
		VFX.spawn_ice_crystal_hit_impact(host, position, direction, burst_scale)
		return
	if not deflect_gold and VFX.normalize_element_type(element_type) == &"ink":
		VFX.spawn_ink_hit_impact(host, position, direction, burst_scale)
		return
	VFX.spawn_hit_spark_burst(host, position, direction, sweep, burst_scale, {
		"element_type": element_type,
		"deflect_gold": deflect_gold,
		"slash_count": 3 if (deflect_gold or burst_scale >= 0.9) else 2,
		"core_hdr": 7.0 if deflect_gold else 5.2,
		"edge_hdr": 2.5 if deflect_gold else 1.8,
		"spark_amount": 26 if deflect_gold else maxi(10, int(round(14.0 * burst_scale))),
	})
