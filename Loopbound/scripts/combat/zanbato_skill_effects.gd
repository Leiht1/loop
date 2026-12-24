extends Node3D

## 斩马刀专属无属性精修特效器（冷钢 / 液银 / 烟墨破风 / 碎岩震地，无任何元素色偏）。
## 对齐直剑高阶技能（月华斩 / 旋风斩）的着色器与几何精度：
## - 实时重型刀锋拖尾丝带（沿真实刀刃轨迹采样，含亚帧弧面插值）
## - 单刃大弧形冷钢月牙刀罡（moon_crescent_wave.glb + crescent_wave.gdshader）
## - 裂地重砸多层次特效（竖直单刃劈地月牙 + 7.6m 裂坑贴花 + 刀痕地裂 + 碎岩 + 扬尘 + 火星）
## - 360° 断浪横扫特效（大弧面刀罡环 + 飞白破风弯刃 + 贴地气刃风环 + 卷尘火星）

const VFX := preload("res://scripts/vfx/vfx_factory.gd")
const ZANBATO_ELEM_VFX := preload("res://scripts/vfx/zanbato_element_vfx.gd")
const WIND_BLADE_SHADER := preload("res://assets/vfx/spin_slash/wind_blade.gdshader")
const GROUND_RING_SHADER := preload("res://assets/vfx/spin_slash/ground_ring.gdshader")
const GROUND_CRATER_SHADER := preload("res://assets/vfx/common/ground_crater_slam.gdshader")
const GROUND_SCAR_SHADER := preload("res://assets/vfx/dash_slash/ground_scar.gdshader")
const GROUND_DUST_SHADER := preload("res://assets/vfx/dash_slash/ground_dust.gdshader")

const SILVER_CORE := Color(1.0, 0.95, 0.84)
const STEEL_EDGE := Color(0.56, 0.60, 0.68)
const WARM_STEEL := Color(0.78, 0.70, 0.52)

var weapon: Node3D
var element_type: StringName = &"none"
var wind_blade_mesh: ArrayMesh

# 实时世界空间厚重刀锋拖尾丝带（新底座 slash_ribbon + 柔和弧形样条重建）
var ribbon: ImmediateMesh = ImmediateMesh.new()
var ribbon_visual: MeshInstance3D
var ribbon_mat: ShaderMaterial
var flame_outer_ribbon: ImmediateMesh = ImmediateMesh.new()
var flame_outer_visual: MeshInstance3D
var flame_outer_mat: ShaderMaterial
var flame_outer_samples: Array = []
var flame_outer_dissolve: float = 0.0
var _trail_deflect_gold: bool = false
var trail_active := false
var trail_life := 0.28
var trail_dissolve := 0.0
var trail_samples: Array = []
var _prev_outer_tip: Vector3 = Vector3.ZERO
var _has_prev_outer: bool = false
var _elem_trail_emit_timer: float = 0.0

# 活跃的破风弯刃 / 瞬态节点
var active_blades: Array[Dictionary] = []
var active_nodes: Array[Node] = []

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	wind_blade_mesh = _build_wind_blade_mesh()

	ribbon_mat = VFX.create_slash_ribbon_material({
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"streak_density": 9.0,
		"streak_stretch": 1.18,
		"flow_speed": 2.3,
		"tail_fray": 1.38,
		"razor_position": 0.85,
		"razor_width": 0.096,
		"core_hdr": 3.85,
		"edge_hdr": 1.52,
		"ink_edge_strength": 0.82,
		"opacity_scale": 0.96,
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

	flame_outer_mat = VFX.create_slash_ribbon_material({
		"weapon_style": &"zanbato",
		"element_type": &"fire",
		"fire_layer": 2,
		"streak_density": 10.0,
		"streak_stretch": 1.32,
		"flow_speed": 6.2,
		"tail_fray": 1.52,
		"razor_position": 0.62,
		"razor_width": 0.072,
		"core_hdr": 2.30,
		"edge_hdr": 1.44,
		"ink_edge_strength": 0.90,
		"opacity_scale": 0.93,
		"render_priority": 1,
	})
	flame_outer_visual = MeshInstance3D.new()
	flame_outer_visual.mesh = flame_outer_ribbon
	flame_outer_visual.material_override = flame_outer_mat
	flame_outer_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_outer_visual.add_to_group("persistent_weapon_trail")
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
	for entry in active_blades:
		if is_instance_valid(entry.node):
			entry.node.queue_free()
	active_blades.clear()
	for n in active_nodes:
		if is_instance_valid(n):
			n.queue_free()
	active_nodes.clear()

func set_blade_trail(enabled: bool, life := 0.28, core_hdr := 3.9, edge_col: Color = Color(-1, -1, -1),
		deflect_gold := false) -> void:
	if not deflect_gold and (VFX.normalize_element_type(element_type) == &"ice" or VFX.normalize_element_type(element_type) == &"ink"):
		trail_active = false
		_has_prev_outer = false
		trail_samples.clear()
		flame_outer_samples.clear()
		if ribbon.get_surface_count() > 0:
			ribbon.clear_surfaces()
		if flame_outer_ribbon.get_surface_count() > 0:
			flame_outer_ribbon.clear_surfaces()
		if is_instance_valid(flame_outer_visual):
			flame_outer_visual.visible = false
		return
	trail_active = enabled
	trail_life = life
	_trail_deflect_gold = deflect_gold
	if enabled and ribbon_mat != null:
		trail_dissolve = 0.0
		flame_outer_dissolve = 0.0
		var is_fire_dual: bool = (element_type == &"fire" and not deflect_gold)
		var pal: Dictionary = VFX.get_deflect_gold_palette() if deflect_gold else VFX.get_weapon_palette(&"zanbato", element_type)
		ribbon_mat.set_shader_parameter("core_color", pal["core_color"])
		ribbon_mat.set_shader_parameter("edge_color", edge_col if edge_col.r >= 0.0 else pal["edge_color"])
		ribbon_mat.set_shader_parameter("mid_color", pal.get("mid_color", pal["edge_color"]))
		ribbon_mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
		var is_lightning_trail: bool = (element_type == &"lightning" and not deflect_gold)
		ribbon_mat.set_shader_parameter("effect_mode", int(pal.get("effect_mode", 0)))
		ribbon_mat.set_shader_parameter("fire_layer", 1 if is_fire_dual else 0)
		ribbon_mat.set_shader_parameter("flow_speed", 6.4 if is_lightning_trail else (6.2 if is_fire_dual else 2.3))
		ribbon_mat.set_shader_parameter("streak_stretch", 1.05 if (is_fire_dual or is_lightning_trail) else 1.18)
		ribbon_mat.set_shader_parameter("core_hdr", core_hdr)
		ribbon_mat.set_shader_parameter("edge_hdr", 2.5 if deflect_gold else 1.52)
		ribbon_mat.set_shader_parameter("opacity_scale", 0.96)
		ribbon_mat.set_shader_parameter("dissolve_progress", 0.0)
		if is_instance_valid(ribbon_visual):
			ribbon_visual.visible = true
			VFX.register_ambient_combat_vfx(ribbon_visual, [ribbon_mat], false, weapon)
		if is_instance_valid(flame_outer_visual):
			flame_outer_visual.visible = is_fire_dual
			if is_fire_dual and flame_outer_mat != null:
				VFX.register_ambient_combat_vfx(flame_outer_visual, [flame_outer_mat], false, weapon)
		if flame_outer_mat != null:
			flame_outer_mat.set_shader_parameter("opacity_scale", 0.93)
			flame_outer_mat.set_shader_parameter("dissolve_progress", 0.0)
	elif not enabled:
		_has_prev_outer = false

func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_update_blade_ribbon(delta)
	_update_active_blades(delta)

func _update_blade_ribbon(delta: float) -> void:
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
		# 斩马刀超厚重宽幅采样：内沿逼近握柄、外沿强势延展
		var inner: Vector3 = blade * Vector3(0.0, -0.05, 0.0)
		var tip_y: float = maxf(1.85, float(weapon.blade_length) + 0.50)
		var outer: Vector3 = blade * Vector3(0.0, tip_y, 0.0)
		trail_samples.append([inner, outer, trail_life, trail_life])
		var is_fire_dual: bool = (element_type == &"fire" and not _trail_deflect_gold)
		if is_fire_dual:
			var outer_life: float = trail_life + 0.11
			flame_outer_samples.append([inner, outer, outer_life, outer_life])
		var tip_step_dist: float = outer.distance_to(_prev_outer_tip) if _has_prev_outer else 0.0
		var prev_snap: Vector3 = _prev_outer_tip
		_prev_outer_tip = outer
		_has_prev_outer = true
		if is_fire_dual:
			_elem_trail_emit_timer -= delta
			if _elem_trail_emit_timer <= 0.0:
				_elem_trail_emit_timer = 0.078
				var host: Node = _get_world_host()
				if host != null:
					var tangent: Vector3 = (outer - prev_snap).normalized() if tip_step_dist > 0.02 else (outer - inner).normalized()
					VFX.spawn_fire_slash_sparks(host, outer, tangent, 8, 0.95, false)
		elif element_type == &"lightning" and not _trail_deflect_gold:
			_elem_trail_emit_timer -= delta
			if _elem_trail_emit_timer <= 0.0:
				_elem_trail_emit_timer = 0.075
				var host: Node = _get_world_host()
				if host != null:
					VFX.spawn_element_accent_particles(host, outer, (outer - inner).normalized(), element_type, 0.95, false)
	else:
		_has_prev_outer = false
		_elem_trail_emit_timer = 0.0
		if not trail_samples.is_empty():
			# 溶解速率偏慢（0.62x）体现重刀千钧沉重拖曳感
			trail_dissolve = clampf(trail_dissolve + (delta * 0.62) / maxf(trail_life, 0.08), 0.0, 1.0)
		else:
			trail_dissolve = 0.0
		if not flame_outer_samples.is_empty():
			flame_outer_dissolve = clampf(flame_outer_dissolve + (delta * 0.62) / maxf(trail_life + 0.11, 0.14), 0.0, 1.0)
		else:
			flame_outer_dissolve = 0.0

	if ribbon_mat != null:
		ribbon_mat.set_shader_parameter("dissolve_progress", trail_dissolve)
	VFX.rebuild_smooth_arc_ribbon(ribbon, trail_samples, 8, 3, 0.08)

	if is_instance_valid(flame_outer_visual):
		var show_outer: bool = not flame_outer_samples.is_empty()
		flame_outer_visual.visible = show_outer
		if flame_outer_mat != null:
			flame_outer_mat.set_shader_parameter("dissolve_progress", flame_outer_dissolve)
		if show_outer:
			VFX.rebuild_widened_fire_ribbon(flame_outer_ribbon, flame_outer_samples, 1.80, 8, 3, 0.08)
		elif flame_outer_ribbon.get_surface_count() > 0:
			flame_outer_ribbon.clear_surfaces()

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
# 通用命中反馈：重型暖白金星芒爆点 + 定向飞溅碎石 + 预留元素粒子位
# ==============================================================================
func impact(position: Vector3, direction: Vector3, sweep: Vector3, burst_scale := 1.42,
		deflect_gold := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var axis := sweep.normalized() if sweep.length_squared() > 0.001 else Vector3.RIGHT
	var fwd := direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	if not deflect_gold and VFX.normalize_element_type(element_type) == &"ice":
		VFX.spawn_ice_crystal_hit_impact(host, position, fwd, burst_scale)
		return
	if not deflect_gold and VFX.normalize_element_type(element_type) == &"ink":
		VFX.spawn_ink_hit_impact(host, position, fwd, burst_scale)
		return
	var params := {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"deflect_gold": deflect_gold,
		"slash_count": 3,
		"duration": 0.28 if deflect_gold else 0.24,
		"spark_amount": 36 if deflect_gold else 28,
		"core_hdr": 7.6 if deflect_gold else 6.2,
		"edge_hdr": 2.6 if deflect_gold else 1.8,
		"ink_edge_strength": 0.64 if deflect_gold else 0.70,
		"light_energy": 4.2 if deflect_gold else 3.4,
	}
	if not deflect_gold:
		params["edge_color"] = VFX.ZANBATO_GOLD_EDGE_COLOR if element_type == &"none" else VFX.get_element_palette(element_type)["edge_color"]
	VFX.spawn_hit_spark_burst(host, position, fwd, axis, burst_scale, params)
	VFX.spawn_rock_debris(host, position, (fwd * 0.6 + axis * 0.4).normalized(), 16 if deflect_gold else 12, 1.05 if deflect_gold else 0.92)

# ==============================================================================
# 斩马刀精准弹反反击「金岳·崩山反震」：白金鎏金厚重垂直刀罡 + 多层鎏金裂地冲击波环 + 碎石粒子
# ==============================================================================
func spawn_deflect_gold_earth_slam(origin: Vector3, forward: Vector3) -> void:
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

	# 1. 白金鎏金厚重垂直劈地光柱 + 竖直双层厚重刀罡
	VFX.spawn_vertical_cleave_pillar(host, slam_pt + Vector3.UP * 0.05, fwd, 6.8, 1.85, 0.48, {
		"weapon_style": &"zanbato",
		"deflect_gold": true,
		"core_hdr": 6.4,
		"edge_hdr": 2.55,
		"ink_edge_strength": 0.68,
	})
	var v_basis := yaw_basis * Basis(Vector3.FORWARD, deg_to_rad(90.0))
	VFX.spawn_arc_slash(host, slam_pt + Vector3.UP * 1.35, v_basis, {
		"weapon_style": &"zanbato",
		"deflect_gold": true,
		"arc_deg": 182.0,
		"inner_radius": 0.68,
		"outer_radius": 2.85,
		"start_scale": Vector3(0.92, 1.0, 0.92),
		"end_scale": Vector3(1.58, 1.0, 1.66),
		"travel_dist": 2.4,
		"travel_dir": fwd,
		"duration": 0.48,
		"dissolve_delay": 0.28,
		"streak_density": 10.0,
		"tail_fray": 1.50,
		"razor_width": 0.112,
		"core_hdr": 6.2,
		"edge_hdr": 2.5,
		"ink_edge_strength": 0.72,
		"dual_layer": true,
	})

	# 2. 鎏金破碎岩石弹坑贴花 + 前向鎏金劈地裂痕
	var crater := MeshInstance3D.new()
	var crater_plane := PlaneMesh.new()
	crater_plane.size = Vector2(7.8, 7.8)
	crater.mesh = crater_plane
	crater.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var crater_mat := ShaderMaterial.new()
	crater_mat.shader = GROUND_CRATER_SHADER
	crater_mat.set_shader_parameter("progress", 0.0)
	crater_mat.set_shader_parameter("ember_color", VFX.DEFLECT_GOLD_EDGE_COLOR)
	crater_mat.set_shader_parameter("core_color", VFX.DEFLECT_GOLD_CORE_COLOR)
	crater.material_override = crater_mat
	host.add_child(crater)
	crater.global_transform = Transform3D(yaw_basis, slam_pt + Vector3.UP * 0.036)
	crater.reset_physics_interpolation()
	var c_tw := crater.create_tween()
	c_tw.tween_method(func(v: float): crater_mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.45)
	c_tw.tween_callback(crater.queue_free)

	var scar := MeshInstance3D.new()
	var scar_plane := PlaneMesh.new()
	scar_plane.size = Vector2(1.75, 5.6)
	scar.mesh = scar_plane
	scar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var scar_mat := ShaderMaterial.new()
	scar_mat.shader = GROUND_SCAR_SHADER
	scar_mat.set_shader_parameter("progress", 0.0)
	scar_mat.set_shader_parameter("glow_color", Color(1.0, 0.84, 0.34, 1.0))
	scar.material_override = scar_mat
	host.add_child(scar)
	scar.global_transform = Transform3D(yaw_basis, slam_pt + fwd * 1.45 + Vector3.UP * 0.044)
	scar.reset_physics_interpolation()
	var s_tw := scar.create_tween()
	s_tw.tween_method(func(v: float): scar_mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.15)
	s_tw.tween_callback(scar.queue_free)

	# 3. 多层鎏金裂地冲击波环（外环 8.2m / 中环 5.6m / 内环 3.4m）
	VFX.spawn_shockwave_ring(host, slam_pt + Vector3.UP * 0.08, Vector3.UP, 8.2, 0.46, {
		"deflect_gold": true,
		"ring_thickness": 0.13,
		"radial_streaks": 20.0,
		"core_hdr": 5.8,
		"edge_hdr": 2.45,
		"ink_edge_strength": 0.62,
	})
	VFX.spawn_shockwave_ring(host, slam_pt + Vector3.UP * 0.15, Vector3.UP, 5.6, 0.36, {
		"deflect_gold": true,
		"ring_thickness": 0.115,
		"radial_streaks": 16.0,
		"core_hdr": 6.2,
		"edge_hdr": 2.55,
		"ink_edge_strength": 0.58,
	})
	VFX.spawn_shockwave_ring(host, slam_pt + Vector3.UP * 0.24, Vector3.UP, 3.4, 0.26, {
		"deflect_gold": true,
		"ring_thickness": 0.095,
		"radial_streaks": 14.0,
		"core_hdr": 5.2,
		"edge_hdr": 2.25,
		"ink_edge_strength": 0.52,
	})

	# 4. 砸地中心白金重星芒 + 双层金色十字星芒 + 崩飞碎石粒子 + 浓密环形扬尘
	VFX.spawn_hit_spark_burst(host, slam_pt + Vector3.UP * 0.40, Vector3.UP, fwd, 1.80, {
		"deflect_gold": true,
		"slash_count": 3,
		"duration": 0.30,
		"spark_amount": 38,
		"core_hdr": 7.8,
		"edge_hdr": 2.65,
		"light_energy": 4.8,
	})
	VFX.spawn_deflect_gold_dual_starburst(host, slam_pt + Vector3.UP * 0.55, fwd, 1.32)
	VFX.spawn_rock_debris(host, slam_pt + Vector3.UP * 0.14, Vector3.UP, 32, 1.42, 82.0)
	VFX.spawn_ground_dust_burst(host, slam_pt + Vector3.UP * 0.18, fwd, 28, 1.20, 5.0, 1.65, true)

# ==============================================================================
# 通用辅助：踏步扬尘 / 连续拖刀擦地火星与贴地气浪 / 跃起蓄力金色星芒 / 蓄力聚风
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
	if VFX.normalize_element_type(element_type) == &"ink":
		VFX.spawn_ink_mist_burst(host, origin, 2, 1.10, 0.42, 0.75)
	else:
		VFX.spawn_ground_dust_burst(host, origin + Vector3.UP * 0.12, fwd, 10, 0.50, 2.4, 0.92, true)
	if drag_sparks:
		spawn_drag_spark_tick(origin, fwd)

func spawn_drag_spark_tick(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		var tip_world := Vector3.INF
		if is_instance_valid(weapon):
			tip_world = weapon.get_global_transform_interpolated() * Vector3(0.0, float(weapon.blade_length), 0.0)
		ZANBATO_ELEM_VFX.spawn_charge_drag_tick(host, origin, fwd, norm_elem, tip_world)
		return
	var right := fwd.cross(Vector3.UP).normalized()

	# 脚下气浪环与扬尘严格居中在角色正脚下微偏后，不再偏右
	var foot_pt := origin - fwd * 0.22 + Vector3.UP * 0.08
	# 拖刀火星优先锚定真实刀尖投影，否则落在角色中轴略偏后位置
	var spark_pt := origin + right * 0.14 - fwd * 0.32 + Vector3.UP * 0.08
	if is_instance_valid(weapon):
		var tip_world := weapon.get_global_transform_interpolated() * Vector3(0.0, float(weapon.blade_length), 0.0)
		var lateral_off := (tip_world - origin).dot(right)
		if absf(lateral_off) < 0.75:
			spark_pt = Vector3(tip_world.x, origin.y + 0.08, tip_world.z)

	_spawn_steel_sparks(host, spark_pt, (-fwd * 0.80 + Vector3.UP * 0.52).normalized(), 12, 0.28, 3.2, 8.0, 30.0)
	VFX.spawn_shockwave_ring(host, foot_pt + Vector3.UP * 0.03, Vector3.UP, 1.55, 0.20, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"ring_thickness": 0.09,
		"core_hdr": 3.0,
		"ink_edge_strength": 0.62,
		"opacity_scale": 0.72,
	})
	VFX.spawn_ground_dust_burst(host, foot_pt, -fwd, 6, 0.34, 2.2, 0.75, false)

func spawn_leap_charge_glint(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	# 跃起蓄力高举重刀处闪出明显暖金色/白金十字星芒提示
	var glint_pt := origin + Vector3.UP * 2.15 + fwd * 0.15
	if VFX.normalize_element_type(element_type) == &"ice":
		VFX.spawn_ice_crystal_hit_impact(host, glint_pt, Vector3.UP, 1.15)
		return
	if VFX.normalize_element_type(element_type) == &"ink":
		VFX.spawn_ink_hit_impact(host, glint_pt, Vector3.UP, 1.05)
		return
	VFX.spawn_star_glint(host, glint_pt, 1.48, 0.30, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR if element_type == &"none" else VFX.get_element_palette(element_type)["edge_color"],
		"ray_count": 3,
		"tilt_deg": 0.0,
		"core_hdr": 6.8,
		"ink_edge_strength": 0.66,
		"light_energy": 4.0,
	})
	VFX.spawn_shockwave_ring(host, glint_pt, Vector3.UP, 2.6, 0.26, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR if element_type == &"none" else VFX.get_element_palette(element_type)["edge_color"],
		"ring_thickness": 0.08,
		"core_hdr": 4.2,
		"ink_edge_strength": 0.60,
	})

func spawn_charge_gather(origin: Vector3, radius := 3.6, duration := 0.38) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	_spawn_ground_wind_ring(host, origin + Vector3.UP * 0.05, radius, duration, 0.85, 0.25)
	VFX.spawn_shockwave_ring(host, origin + Vector3.UP * 0.12, Vector3.UP, radius * 0.92, duration, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"ring_thickness": 0.10,
		"core_hdr": 3.8,
		"ink_edge_strength": 0.68,
	})
	VFX.spawn_ground_dust_burst(host, origin + Vector3.UP * 0.14, Vector3.FORWARD, 14, 0.85, 2.2, 1.05, true)

func spawn_whirl_charge_gather(origin: Vector3, forward: Vector3, duration := 0.40) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		ZANBATO_ELEM_VFX.spawn_whirl_charge_gather(host, origin, forward, norm_elem, duration)

# ==============================================================================
# Q 霸王突冲：厚重双层冷钢暗金斜撩刀弧 + 水平空气压缩环 + 碎石火星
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
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		ZANBATO_ELEM_VFX.spawn_charge_cleave_finish(host, origin, fwd, norm_elem)
		return
	var yaw := atan2(-fwd.x, -fwd.z)
	var slash_origin := origin + Vector3.UP * 1.02 + fwd * 0.55

	# 1. 主体：厚重双层冷钢暗金斜撩重斩刀弧（slash_ribbon + slash_ribbon_core）
	var w_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(14.0))
	VFX.spawn_arc_slash(host, slash_origin, w_basis, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR if element_type == &"none" else VFX.get_element_palette(element_type)["edge_color"],
		"arc_deg": 195.0,
		"inner_radius": 0.72,
		"outer_radius": 2.85,
		"start_scale": Vector3(0.84, 1.0, 0.84),
		"end_scale": Vector3(1.56, 1.0, 1.48),
		"travel_dist": 3.4,
		"travel_dir": fwd,
		"spin_deg": -24.0,
		"duration": 0.44,
		"dissolve_delay": 0.28,
		"streak_density": 9.5,
		"streak_stretch": 1.25,
		"tail_fray": 1.46,
		"razor_position": 0.86,
		"razor_width": 0.102,
		"core_hdr": 4.9,
		"edge_hdr": 1.72,
		"ink_edge_strength": 0.84,
		"dual_layer": true,
	})

	# 2. 双层水平空气压缩环（新底座 shockwave_ring）
	VFX.spawn_shockwave_ring(host, origin + Vector3.UP * 0.98 + fwd * 1.05, Vector3.UP, 5.4, 0.34, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR if element_type == &"none" else VFX.get_element_palette(element_type)["edge_color"],
		"ring_thickness": 0.11,
		"radial_streaks": 16.0,
		"core_hdr": 4.6,
		"ink_edge_strength": 0.70,
	})
	VFX.spawn_shockwave_ring(host, origin + Vector3.UP * 0.12 + fwd * 1.20, Vector3.UP, 4.6, 0.32, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"ring_thickness": 0.10,
		"core_hdr": 3.8,
		"ink_edge_strength": 0.66,
	})

	# 3. 贴地气环、前推扬尘、碎石与冷钢火星
	_spawn_ground_wind_ring(host, origin + Vector3.UP * 0.05 + fwd * 1.10, 5.4, 0.38, 0.92, 0.55)
	VFX.spawn_ground_dust_burst(host, origin + Vector3.UP * 0.16 + fwd * 1.25, fwd, 18, 0.95, 3.8, 1.32, false)
	VFX.spawn_rock_debris(host, origin + Vector3.UP * 0.16 + fwd * 1.35, fwd, 14, 1.0)
	_spawn_steel_sparks(host, slash_origin + fwd * 0.65, (fwd * 0.82 + Vector3.UP * 0.35).normalized(), 26, 0.36, 4.5, 11.5)
	_spawn_flash_light(host, slash_origin + fwd * 0.5, SILVER_CORE, 3.4, 5.6, 0.18)
	if element_type != &"fire":
		VFX.spawn_element_accent_particles(host, slash_origin + fwd * 0.8, fwd, element_type, 1.4)

# ==============================================================================
# E 裂地重砸：厚重竖直劈地弧光 + 三层扩散 shockwave_ring + 裂纹贴花 + 碎石扬尘 + 重星芒
# ==============================================================================
func spawn_earth_slam_vfx(origin: Vector3, forward: Vector3, aoe_radius := 3.8) -> void:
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

	# 纯火砸地母版（carrier_type = &"slam"）：四层立体纯火重构，1:1 保留全部表现层与真实 AOE 半径
	if element_type == &"fire":
		var v_fire_basis := yaw_basis * Basis(Vector3.FORWARD, deg_to_rad(90.0))
		VFX.spawn_cinematic_fire_slash_wave(host, slam_pt + Vector3.UP * 1.25, v_fire_basis, {
			"arc_deg": 176.0,
			"hit_radius": 2.85,
			"inner_radius": 0.76,
			"stereo_thickness": 0.42,
			"duration": 0.45,
			"sweep_duration": 0.14,
			"ground_y": origin.y,
			"core_hdr": 1.88,
			"smoke_amount": 14,
			"ember_amount": 18,
			"light_energy": 2.0,
		})
		VFX.spawn_cinematic_fire_slam(host, slam_pt, fwd, {
			"aoe_radius": aoe_radius,
			"wave_height": 1.92,
			"wave_duration": 1.00,
			"master_duration": 2.20,
			"with_pillar": false,
			"cracks_duration": 1.85,
			"debris_count": 34,
			"debris_scale": 1.35,
			"smoke_ring_amount": 28,
			"smoke_center_amount": 16,
			"ember_amount": 44,
			"light_energy": 5.8,
			"light_range": 9.2,
			"light_duration": 1.10,
		})
		return

	# 纯雷落雷砸地（主落雷 + 双层贴地雷网 1:1 撑满 AOE + 外圈 3~5 道非对称次级落雷 + 高压频闪）
	if element_type == &"lightning":
		VFX.spawn_cinematic_lightning_slam(host, slam_pt, fwd, {
			"aoe_radius": aoe_radius,
			"with_wave": false,
			"wave_duration": 0.45,
			"master_duration": 2.20,
			"with_pillar": true,
			"pillar_duration": 0.42,
			"bolt_width": 4.2,
			"bolt_height": 11.4,
			"core_hdr": 2.08,
			"ground_arc_duration": 1.10,
			"cracks_duration": 1.70,
			"debris_count": 34,
			"debris_scale": 1.35,
			"with_smoke": false,
			"ember_amount": 64,
			"light_energy": 7.6,
			"light_range": 10.6,
			"light_flash_duration": 0.12,
			"light_duration": 0.80,
		})
		return

	# 玄墨唯一 360° 立体泼墨砸地：1:1 咬死原 AOE 半径 + 下劈满幅厚重水墨巨弧 + 地面层 0.08s 泼开锁定 scale=1.0（1.8s~2.0s 枯笔渗干）+ 4 道不对称 3D 泼墨浪卷 + 18 滴重黑墨滴 + 9 块沾墨暗岩碎石 + 5 团贴地淡灰墨烟
	if element_type == &"ink":
		var v_ink_basis := yaw_basis * Basis(Vector3.FORWARD, deg_to_rad(90.0))
		VFX.spawn_cinematic_ink_slash_wave(host, slam_pt + Vector3.UP * 1.25, v_ink_basis, {
			"arc_deg": 176.0,
			"hit_radius": 2.85,
			"inner_radius": 0.60,
			"stereo_thickness": 0.54,
			"duration": 0.70,
			"sweep_duration": 0.13,
			"brush_hold": 0.09,
			"ground_y": origin.y,
			"flow_tile_u": 1.38,
			"white_edge_boost": 0.30,
			"droplet_amount": 0,
			"mist_amount": 0,
			"light_energy": 0.90,
			"container_life": 2.25,
		})
		VFX.spawn_cinematic_ink_slam(host, slam_pt, fwd, {
			"aoe_radius": aoe_radius,
			"splash_duration": 1.92,
			"master_duration": 2.25,
			"droplet_amount": 18,
			"debris_count": 9,
			"mist_amount": 5,
			"light_energy": 1.05,
			"light_range": 3.4,
		})
		return

	# 纯冰唯一 360° 冰封重砸：1:1 咬死原 AOE 半径 + 下劈冰晶巨弧 + 3D 错落冰墙簇 + 径向霜花冰裂 + 碎冰块/暗碎石/厚实低沉寒雾
	if element_type == &"ice":
		var v_ice_basis := yaw_basis * Basis(Vector3.FORWARD, deg_to_rad(90.0))
		VFX.spawn_cinematic_ice_slash_wave(host, slam_pt + Vector3.UP * 1.25, v_ice_basis, {
			"arc_deg": 176.0,
			"hit_radius": 2.85,
			"inner_radius": 0.65,
			"stereo_thickness": 0.48,
			"duration": 0.72,
			"sweep_duration": 0.14,
			"freeze_hold": 0.16,
			"spawn_arc_spikes": false,
			"ground_y": origin.y,
			"core_hdr": 1.15,
			"lead_edge_boost": 0.24,
			"mist_amount": 16,
			"shard_amount": 26,
			"flake_amount": 16,
			"light_energy": 2.4,
			"container_life": 2.2,
		})
		VFX.spawn_cinematic_ice_slam(host, slam_pt, fwd, {
			"aoe_radius": aoe_radius,
			"freeze_hold": 0.95,
			"shatter_duration": 0.85,
			"cracks_duration": 2.10,
			"master_duration": 2.45,
			"wall_spike_count": 16,
			"shard_amount": 44,
			"debris_count": 30,
			"mist_amount": 34,
			"light_energy": 4.6,
			"light_range": 9.4,
		})
		return

	# 1. 竖直劈落厚重双层冷钢暗金刀罡（slash_ribbon）
	var v_basis := yaw_basis * Basis(Vector3.FORWARD, deg_to_rad(90.0))
	VFX.spawn_arc_slash(host, slam_pt + Vector3.UP * 1.25, v_basis, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR if element_type == &"none" else VFX.get_element_palette(element_type)["edge_color"],
		"arc_deg": 176.0,
		"inner_radius": 0.68,
		"outer_radius": 2.65,
		"start_scale": Vector3(0.88, 1.0, 0.88),
		"end_scale": Vector3(1.52, 1.0, 1.62),
		"travel_dist": 2.8,
		"travel_dir": fwd,
		"duration": 0.44,
		"dissolve_delay": 0.28,
		"streak_density": 9.5,
		"tail_fray": 1.48,
		"razor_width": 0.105,
		"core_hdr": 5.0,
		"edge_hdr": 1.75,
		"ink_edge_strength": 0.84,
		"dual_layer": true,
	})

	# 2. 7.6m 程序化破碎岩石弹坑贴花
	var crater := MeshInstance3D.new()
	var crater_plane := PlaneMesh.new()
	crater_plane.size = Vector2(7.6, 7.6)
	crater.mesh = crater_plane
	crater.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var crater_mat := ShaderMaterial.new()
	crater_mat.shader = GROUND_CRATER_SHADER
	crater_mat.set_shader_parameter("progress", 0.0)
	crater_mat.set_shader_parameter("ember_color", Color(0.30, 0.33, 0.37) if element_type == &"none" else WARM_STEEL)
	crater_mat.set_shader_parameter("core_color", Color(0.46, 0.50, 0.55) if element_type == &"none" else SILVER_CORE)
	crater.material_override = crater_mat
	host.add_child(crater)
	crater.global_transform = Transform3D(yaw_basis, slam_pt + Vector3.UP * 0.035)
	crater.reset_physics_interpolation()
	var c_tw := crater.create_tween()
	c_tw.tween_method(func(v: float): crater_mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.45)
	c_tw.tween_callback(crater.queue_free)

	# 3. 前向锯齿状刀锋劈地裂痕
	var scar := MeshInstance3D.new()
	var scar_plane := PlaneMesh.new()
	scar_plane.size = Vector2(1.55, 5.4)
	scar.mesh = scar_plane
	scar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var scar_mat := ShaderMaterial.new()
	scar_mat.shader = GROUND_SCAR_SHADER
	scar_mat.set_shader_parameter("progress", 0.0)
	scar_mat.set_shader_parameter("glow_color", Color(0.42, 0.46, 0.52, 0.72) if element_type == &"none" else Color(0.95, 0.88, 0.72, 1.0))
	scar.material_override = scar_mat
	host.add_child(scar)
	scar.global_transform = Transform3D(yaw_basis, slam_pt + fwd * 1.45 + Vector3.UP * 0.042)
	scar.reset_physics_interpolation()
	var s_tw := scar.create_tween()
	s_tw.tween_method(func(v: float): scar_mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.15)
	s_tw.tween_callback(scar.queue_free)

	# 4. 多层扩散 shockwave_ring 地面冲击波（无属性走贴地暗灰尘波 + 轻微空气折射，绝不泛白光）
	var is_none_slam: bool = (element_type == &"none")
	VFX.spawn_shockwave_ring(host, slam_pt + Vector3.UP * 0.08, Vector3.UP, 7.8, 0.44, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"is_ground_slam": is_none_slam,
		"ring_thickness": 0.125,
		"radial_streaks": 18.0,
		"core_hdr": 4.8,
		"ink_edge_strength": 0.74,
	})
	VFX.spawn_shockwave_ring(host, slam_pt + Vector3.UP * 0.14, Vector3.UP, 5.2, 0.34, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"is_ground_slam": is_none_slam,
		"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR if is_none_slam else VFX.get_element_palette(element_type)["edge_color"],
		"ring_thickness": 0.11,
		"radial_streaks": 14.0,
		"core_hdr": 5.2,
		"ink_edge_strength": 0.68,
	})
	VFX.spawn_shockwave_ring(host, slam_pt + Vector3.UP * 0.22, Vector3.UP, 3.2, 0.24, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"is_ground_slam": is_none_slam,
		"ring_thickness": 0.095,
		"core_hdr": 4.4,
		"ink_edge_strength": 0.62,
	})
	_spawn_ground_wind_ring(host, slam_pt + Vector3.UP * 0.055, 7.6, 0.52, 1.0, 0.78)

	# 5. 砸地中心重型星芒爆点 + 浓密环形扬尘 + 向上飞溅碎石 + 火星
	VFX.spawn_hit_spark_burst(host, slam_pt + Vector3.UP * 0.35, Vector3.UP, fwd, 1.68, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR if is_none_slam else VFX.get_element_palette(element_type)["edge_color"],
		"slash_count": 3,
		"duration": 0.26,
		"spark_amount": 30,
		"core_hdr": 6.4,
		"light_energy": 0.0 if is_none_slam else 4.4,
	})
	VFX.spawn_ground_dust_burst(host, slam_pt + Vector3.UP * 0.18, fwd, 28, 1.15, 4.8, 1.65, true)
	VFX.spawn_rock_debris(host, slam_pt + Vector3.UP * 0.14, Vector3.UP, 28, 1.35, 78.0)
	_spawn_steel_sparks(host, slam_pt + Vector3.UP * 0.12, (Vector3.UP * 0.85 + fwd * 0.35).normalized(), 32, 0.42, 4.6, 12.2)
	if element_type == &"fire":
		VFX.spawn_fire_burst(host, slam_pt + Vector3.UP * 0.14, 1.28, {
			"ring_radius": 1.15,
			"lifetime": 0.54,
		})
	else:
		VFX.spawn_element_accent_particles(host, slam_pt + Vector3.UP * 0.25, Vector3.UP, element_type, 1.7)

# ==============================================================================
# R 断浪横扫：330°~360° 超厚重双层环形气浪刀带 + 强空气扭曲波纹 + 全周向气尘外推
# ==============================================================================
func spawn_whirl_cleave_vfx(origin: Vector3, forward: Vector3, sweep_radius := 4.6) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		ZANBATO_ELEM_VFX.spawn_whirl_cleave_element(host, origin, fwd, norm_elem, sweep_radius)
		return
	var yaw := atan2(-fwd.x, -fwd.z)
	var center := origin + Vector3.UP * 0.98

	# 1. 双层 330° 超厚重环形气浪刀带（slash_ribbon + slash_ribbon_core，高速旋扫一整圈并扩张至 4.8m 半径）
	for layer in 2:
		var base_rot := Basis(Vector3.UP, yaw + (0.0 if layer == 0 else PI * 0.85)) * Basis(Vector3.FORWARD, deg_to_rad(5.0 if layer == 0 else -7.0))
		VFX.spawn_arc_slash(host, center + Vector3.UP * (0.0 if layer == 0 else 0.16), base_rot, {
			"weapon_style": &"zanbato",
			"element_type": element_type,
			"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR if (layer == 0 and element_type == &"none") else VFX.get_weapon_palette(&"zanbato", element_type)["edge_color"],
			"arc_deg": 330.0 if layer == 0 else 285.0,
			"inner_radius": 1.15 if layer == 0 else 1.45,
			"outer_radius": 3.10 if layer == 0 else 2.85,
			"start_scale": Vector3(0.92, 1.0, 0.92) if layer == 0 else Vector3(0.84, 1.0, 0.84),
			"end_scale": Vector3(1.62, 1.0, 1.62) if layer == 0 else Vector3(1.48, 1.0, 1.48),
			"spin_deg": -340.0 if layer == 0 else -300.0,
			"duration": 0.52 if layer == 0 else 0.46,
			"dissolve_delay": 0.34,
			"head_sweep_speed": 5.5,
			"streak_density": 9.5,
			"streak_stretch": 1.25,
			"tail_fray": 1.52,
			"razor_position": 0.86,
			"razor_width": 0.108 if layer == 0 else 0.088,
			"core_hdr": 5.0 if layer == 0 else 3.8,
			"edge_hdr": 1.75 if layer == 0 else 1.45,
			"ink_edge_strength": 0.86,
			"dual_layer": layer == 0,
			"skip_fire_preset": layer != 0,
		})

	# 2. 4 道外溢飞白破风弯刃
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

	# 3. 强空气扭曲波纹（三层 shockwave_ring）+ 全周向气尘外推 + 碎石火星
	VFX.spawn_shockwave_ring(host, center, Vector3.UP, 8.2, 0.42, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"ring_thickness": 0.125,
		"radial_streaks": 22.0,
		"core_hdr": 4.8,
		"ink_edge_strength": 0.74,
	})
	VFX.spawn_shockwave_ring(host, origin + Vector3.UP * 0.14, Vector3.UP, 6.6, 0.36, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR if element_type == &"none" else VFX.get_element_palette(element_type)["edge_color"],
		"ring_thickness": 0.11,
		"radial_streaks": 18.0,
		"core_hdr": 5.0,
		"ink_edge_strength": 0.68,
	})
	VFX.spawn_shockwave_ring(host, center + Vector3.UP * 0.25, Vector3.UP, 4.6, 0.28, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"ring_thickness": 0.09,
		"core_hdr": 4.2,
		"ink_edge_strength": 0.64,
	})
	_spawn_ground_wind_ring(host, origin + Vector3.UP * 0.055, 9.0, 0.56, 1.0, 1.0)
	VFX.spawn_ground_dust_burst(host, origin + Vector3.UP * 0.16, fwd, 30, 1.55, 5.2, 1.58, true)
	VFX.spawn_rock_debris(host, origin + Vector3.UP * 0.14, Vector3.UP, 18, 1.05, 130.0)
	_spawn_steel_sparks(host, center, Vector3.UP * 0.25 + fwd * 0.4, 34, 0.40, 5.2, 12.6, 180.0)
	_spawn_flash_light(host, center, SILVER_CORE, 3.8, 6.8, 0.20)
	if element_type != &"fire":
		VFX.spawn_element_accent_particles(host, center, fwd, element_type, 1.6)

# ==============================================================================
# F 断空霸斩（终极技）：高空下劈光柱 + 巨型双层刀罡 + 巨型裂地冲击波 + 重型星芒爆点
# ==============================================================================
func spawn_sky_breaker_takeoff(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		ZANBATO_ELEM_VFX.spawn_sky_breaker_takeoff_element(host, origin, forward, norm_elem)
		return
	VFX.spawn_shockwave_ring(host, origin + Vector3.UP * 0.10, Vector3.UP, 5.0, 0.36, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"ring_thickness": 0.10,
		"core_hdr": 4.0,
		"ink_edge_strength": 0.68,
	})
	_spawn_ground_wind_ring(host, origin + Vector3.UP * 0.05, 5.2, 0.40, 0.90, 0.45)
	VFX.spawn_ground_dust_burst(host, origin + Vector3.UP * 0.14, forward, 18, 0.90, 3.6, 1.25, true)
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
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		ZANBATO_ELEM_VFX.spawn_sky_breaker_charge_element(host, origin, norm_elem)
		return
	# 凌空高举蓄势：明显暖白金十字星芒 + 双层聚气压缩环
	VFX.spawn_star_glint(host, origin + Vector3.UP * 2.25, 1.65, 0.42, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR if element_type == &"none" else VFX.get_element_palette(element_type)["edge_color"],
		"ray_count": 3,
		"core_hdr": 7.0,
		"ink_edge_strength": 0.66,
		"light_energy": 4.2,
	})
	VFX.spawn_shockwave_ring(host, origin + Vector3.UP * 0.25, Vector3.UP, 5.0, 0.44, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": VFX.ZANBATO_GOLD_EDGE_COLOR if element_type == &"none" else VFX.get_element_palette(element_type)["edge_color"],
		"ring_thickness": 0.105,
		"core_hdr": 4.6,
		"ink_edge_strength": 0.68,
	})
	_spawn_ground_wind_ring(host, origin + Vector3.UP * 0.08, 5.8, 0.62, 0.92, 0.65)
	_spawn_steel_sparks(host, origin + Vector3.UP * 0.20, Vector3.UP, 18, 0.50, 1.8, 4.8, 140.0)

func spawn_sky_breaker_wave(origin: Vector3, forward: Vector3, is_detonation := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		ZANBATO_ELEM_VFX.spawn_sky_breaker_cleave_element(host, origin, fwd, norm_elem)
		return
	var yaw := atan2(-fwd.x, -fwd.z)
	var yaw_basis := Basis(Vector3.UP, yaw)
	var det_center := origin + fwd * (4.4 if is_detonation else 2.2)
	var edge_col: Color = VFX.ZANBATO_GOLD_EDGE_COLOR if element_type == &"none" else VFX.get_element_palette(element_type)["edge_color"]

	# 1. 高空下劈光柱（双层暖白金核心 + 冷钢玄墨丝缕光柱，从高空劈落至砸击中心）
	VFX.spawn_vertical_cleave_pillar(host, origin + fwd * 2.4 + Vector3.UP * 0.05, fwd, 8.2, 2.05, 0.46, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": edge_col,
		"core_hdr": 5.4,
		"ink_edge_strength": 0.76,
	})

	# 2. 巨型竖直下劈月牙刀罡 + 贴地横向破风余波（双层 slash_ribbon）
	VFX.spawn_arc_slash(host, origin + fwd * 1.65 + Vector3.UP * 1.95,
		yaw_basis * Basis(Vector3.FORWARD, deg_to_rad(88.0)), {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": edge_col,
		"arc_deg": 182.0,
		"inner_radius": 0.95,
		"outer_radius": 3.45,
		"start_scale": Vector3(1.12, 1.0, 1.08),
		"end_scale": Vector3(1.92, 1.0, 1.85),
		"travel_dist": 6.4,
		"travel_dir": fwd,
		"duration": 0.52,
		"dissolve_delay": 0.30,
		"streak_density": 10.5,
		"tail_fray": 1.56,
		"razor_width": 0.112,
		"core_hdr": 5.4,
		"edge_hdr": 1.85,
		"ink_edge_strength": 0.86,
		"dual_layer": true,
	})
	VFX.spawn_arc_slash(host, det_center + Vector3.UP * 0.34, yaw_basis, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"arc_deg": 220.0,
		"inner_radius": 1.10,
		"outer_radius": 3.20,
		"start_scale": Vector3(0.95, 1.0, 0.95),
		"end_scale": Vector3(1.85, 1.0, 1.72),
		"travel_dist": 3.8,
		"travel_dir": fwd,
		"duration": 0.46,
		"dissolve_delay": 0.26,
		"streak_density": 9.5,
		"razor_width": 0.095,
		"core_hdr": 4.4,
		"ink_edge_strength": 0.78,
		"dual_layer": false,
	})

	# 3. 前向 9.6m 巨型劈地刀痕裂隙 + 双裂岩弹坑
	var det_scar := MeshInstance3D.new()
	var det_scar_plane := PlaneMesh.new()
	det_scar_plane.size = Vector2(2.30, 9.6)
	det_scar.mesh = det_scar_plane
	det_scar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var det_scar_mat := ShaderMaterial.new()
	det_scar_mat.shader = GROUND_SCAR_SHADER
	det_scar_mat.set_shader_parameter("progress", 0.0)
	det_scar_mat.set_shader_parameter("glow_color", Color(0.98, 0.91, 0.76, 1.0))
	det_scar.material_override = det_scar_mat
	host.add_child(det_scar)
	det_scar.global_transform = Transform3D(yaw_basis, origin + fwd * 5.0 + Vector3.UP * 0.045)
	det_scar.reset_physics_interpolation()
	var ds_tw := det_scar.create_tween()
	ds_tw.tween_method(func(v: float): det_scar_mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.40)
	ds_tw.tween_callback(det_scar.queue_free)

	for dist_m: float in [2.8, 6.2]:
		var c_pt: Vector3 = origin + fwd * dist_m
		var crater := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		var sz := 7.0 if dist_m < 4.5 else 8.0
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
		c_tw.tween_method(func(v: float): cmat.set_shader_parameter("progress", v), 0.0, 1.0, 1.50)
		c_tw.tween_callback(crater.queue_free)

	# 4. 巨型多层裂地冲击波（shockwave_ring）+ 重型星芒爆点 + 碎石雨 + 全场扬尘
	VFX.spawn_shockwave_ring(host, det_center + Vector3.UP * 0.14, Vector3.UP, 9.8, 0.50, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": edge_col,
		"ring_thickness": 0.135,
		"radial_streaks": 22.0,
		"core_hdr": 5.4,
		"ink_edge_strength": 0.78,
	})
	VFX.spawn_shockwave_ring(host, origin + fwd * 2.4 + Vector3.UP * 0.18, Vector3.UP, 6.8, 0.40, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"ring_thickness": 0.115,
		"radial_streaks": 18.0,
		"core_hdr": 5.0,
		"ink_edge_strength": 0.72,
	})
	VFX.spawn_shockwave_ring(host, det_center + Vector3.UP * 1.10, fwd, 5.2, 0.34, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": edge_col,
		"ring_thickness": 0.10,
		"core_hdr": 4.8,
		"cone_depth": 0.95,
		"advance_dist": 2.4,
	})
	VFX.spawn_hit_spark_burst(host, origin + fwd * 2.4 + Vector3.UP * 0.65, Vector3.UP, fwd, 2.15, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"edge_color": edge_col,
		"slash_count": 3,
		"duration": 0.32,
		"spark_amount": 42,
		"core_hdr": 7.0,
		"light_energy": 5.6,
	})
	_spawn_ground_wind_ring(host, det_center + Vector3.UP * 0.06, 9.6, 0.58, 1.0, 1.0)
	VFX.spawn_ground_dust_burst(host, det_center + Vector3.UP * 0.20, fwd, 34, 1.95, 5.8, 1.90, true)
	VFX.spawn_rock_debris(host, det_center + Vector3.UP * 0.16, (Vector3.UP * 0.8 + fwd * 0.4).normalized(), 34, 1.55, 84.0)
	_spawn_steel_sparks(host, det_center + Vector3.UP * 0.35, (Vector3.UP * 0.85 + fwd * 0.35).normalized(), 40, 0.48, 5.2, 14.5, 82.0)
	if element_type == &"fire":
		VFX.spawn_fire_burst(host, det_center + Vector3.UP * 0.16, 1.55, {
			"ring_radius": 1.45,
			"lifetime": 0.58,
		})
	else:
		VFX.spawn_element_accent_particles(host, det_center + Vector3.UP * 0.5, fwd, element_type, 2.0)

func _spawn_ground_wind_ring(host: Node, at: Vector3, size_m: float, duration: float, intensity := 0.95, finisher := 0.5) -> void:
	# 白光替换制：火/雷/冰附魔技能跳过原无属性白色地面扩散风环
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		return
	var ring: MeshInstance3D = MeshInstance3D.new()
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
	if not VFX.ground_dust_enabled:
		return
	var dust := CPUParticles3D.new()
	dust.emitting = false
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
	if host is Node3D:
		dust.position = (host as Node3D).to_local(at)
	host.add_child(dust)
	dust.global_position = at
	dust.reset_physics_interpolation()
	dust.restart()
	dust.emitting = true
	_track_transient(dust, lifetime + 0.14)

func _spawn_flying_rocks(host: Node, at: Vector3, fwd: Vector3, amount: int) -> void:
	var rocks := CPUParticles3D.new()
	rocks.emitting = false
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
	if host is Node3D:
		rocks.position = (host as Node3D).to_local(at)
	host.add_child(rocks)
	rocks.global_position = at
	rocks.reset_physics_interpolation()
	rocks.restart()
	rocks.emitting = true
	_track_transient(rocks, rocks.lifetime + 0.14)

func _spawn_steel_sparks(host: Node, at: Vector3, dir: Vector3, amount: int, lifetime: float,
		vel_min: float, vel_max: float, spread := 64.0) -> void:
	var sparks := GPUParticles3D.new()
	sparks.emitting = false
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
	var pal: Dictionary = VFX.get_weapon_palette(&"zanbato", element_type)
	var p_core: Color = pal["core_color"] as Color
	var p_edge: Color = pal["edge_color"] as Color
	proc.color = p_core
	sparks.process_material = proc
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.014, 0.014, 0.18)
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sp_mat.albedo_color = Color(p_core.r, p_core.g, p_core.b, 0.94)
	sp_mat.emission_enabled = true
	sp_mat.emission = WARM_STEEL if element_type == &"none" else p_edge
	sp_mat.emission_energy_multiplier = 3.8
	sp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	spark_mesh.material = sp_mat
	sparks.draw_pass_1 = spark_mesh
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	if host is Node3D:
		sparks.position = (host as Node3D).to_local(at)
	host.add_child(sparks)
	sparks.global_position = at
	sparks.reset_physics_interpolation()
	sparks.restart()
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
		travel := 4.2, duration := 0.38, intensity := 3.8, y_offset := 1.02,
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
	var w_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(roll_deg))
	VFX.spawn_arc_slash(host, slash_origin, w_basis, {
		"weapon_style": &"zanbato",
		"element_type": element_type,
		"arc_deg": 176.0,
		"inner_radius": 0.78,
		"outer_radius": 2.35,
		"start_scale": start_scale,
		"end_scale": end_scale,
		"travel_dist": travel,
		"travel_dir": fwd,
		"duration": duration,
		"core_hdr": intensity,
		"ink_edge_strength": 0.80,
		"dual_layer": true,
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
