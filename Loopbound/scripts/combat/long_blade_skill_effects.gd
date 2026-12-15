extends Node3D

## 长刀无属性中性特效器：冷钢破风气浪、白金刀罡、地面裂纹与震地冲击波。
## 全程不带元素色偏，为后续秘境技能附魔留出干净视觉基底。

const STEEL_CORE := Color(0.95, 0.97, 1.0)
const STEEL_EDGE := Color(0.68, 0.74, 0.82)
const WIND_EDGE := Color(0.84, 0.88, 0.94)
const PLATINUM_GOLD := Color(0.96, 0.93, 0.84)

var weapon: Node3D
var active_nodes: Array[Node] = []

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
	for n in active_nodes:
		if is_instance_valid(n):
			n.queue_free()
	active_nodes.clear()

func impact(position: Vector3, direction: Vector3, sweep: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var axis := sweep.normalized() if sweep.length_squared() > 0.001 else Vector3.RIGHT
	var fwd := direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	CombatVFX.spawn_slash_mark(host, position, fwd, axis, STEEL_CORE, STEEL_EDGE, 0.95, 0.22)
	CombatVFX.spawn_shock_ring(host, position, fwd, STEEL_EDGE, STEEL_CORE, 2.2, 0.22)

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
	CombatVFX.spawn_slash_mark(host, origin + Vector3.UP * 1.05 + fwd * 1.1, Vector3.UP, right,
		STEEL_CORE, WIND_EDGE, 2.8, 0.28)
	CombatVFX.spawn_shock_ring(host, origin + Vector3.UP * 0.14, Vector3.UP, STEEL_EDGE, STEEL_CORE, 3.6, 0.30)

func spawn_earth_cleave_slam(origin: Vector3, direction: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(direction.x, 0.0, direction.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var slam_center := origin + fwd * 1.85 + Vector3.UP * 0.08
	CombatVFX.spawn_shock_ring(host, slam_center, Vector3.UP, STEEL_EDGE, STEEL_CORE, 4.8, 0.38)
	CombatVFX.spawn_shock_ring(host, slam_center + Vector3.UP * 0.04, Vector3.UP, PLATINUM_GOLD, STEEL_CORE, 3.2, 0.28)

	# 地面冷钢裂纹光带（无属性钢白裂隙）
	var fissure := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.42, 0.05, 4.6)
	fissure.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.86, 0.90, 0.96, 0.92)
	mat.emission_enabled = true
	mat.emission = STEEL_CORE
	mat.emission_energy_multiplier = 2.6
	fissure.material_override = mat
	fissure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(fissure)
	fissure.global_transform = Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), origin + fwd * 2.4 + Vector3.UP * 0.06)
	var tw := fissure.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.52).set_ease(Tween.EASE_OUT)
	_track_transient(fissure, 0.56)

func spawn_sky_breaker_charge(origin: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	CombatVFX.spawn_shock_ring(host, origin + Vector3.UP * 0.15, Vector3.UP, STEEL_EDGE, PLATINUM_GOLD, 3.8, 0.42)

func spawn_sky_breaker_wave(origin: Vector3, direction: Vector3, is_detonation := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var fwd := Vector3(direction.x, 0.0, direction.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var wave_center := origin + fwd * 4.5 + Vector3.UP * 1.1
	var scale_mult := 1.45 if is_detonation else 1.0
	CombatVFX.spawn_shock_ring(host, origin + fwd * 2.2 + Vector3.UP * 0.12, Vector3.UP,
		PLATINUM_GOLD if is_detonation else STEEL_EDGE, STEEL_CORE, 5.6 * scale_mult, 0.44)
	CombatVFX.spawn_slash_mark(host, wave_center, Vector3.RIGHT, fwd,
		STEEL_CORE, PLATINUM_GOLD if is_detonation else STEEL_EDGE, 4.6 * scale_mult, 0.36)

	# 巨型冷钢白金纵斩刀罡墙体
	var blade_wave := MeshInstance3D.new()
	var wave_mesh := BoxMesh.new()
	wave_mesh.size = Vector3(0.28 * scale_mult, 3.6 * scale_mult, 8.8)
	blade_wave.mesh = wave_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.96, 0.97, 1.0, 0.88)
	mat.emission_enabled = true
	mat.emission = PLATINUM_GOLD if is_detonation else STEEL_CORE
	mat.emission_energy_multiplier = 3.4 if is_detonation else 2.6
	blade_wave.material_override = mat
	blade_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(blade_wave)
	blade_wave.global_transform = Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), wave_center)
	var tw := blade_wave.create_tween()
	tw.set_parallel(true)
	tw.tween_property(blade_wave, "scale", Vector3(2.1, 1.25, 1.08), 0.36).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.42).set_ease(Tween.EASE_OUT)
	_track_transient(blade_wave, 0.46)
