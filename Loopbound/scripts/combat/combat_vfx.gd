class_name CombatVFX
extends RefCounted

const GHOST_SHADER := preload("res://assets/vfx/common/afterimage_ghost.gdshader")
const SLASH_MARK_SHADER := preload("res://assets/vfx/common/slash_mark.gdshader")
const IMPACT_RING_SHADER := preload("res://assets/vfx/dash_slash/impact_burst.gdshader")
const SPARK_TEX := preload("res://assets/vfx/dash_slash/spark_01.png")

static func spawn_afterimage(actor_visual: Node3D, parent: Node, body_color: Color,
		rim_color: Color, duration := 0.28, intensity := 2.8) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(actor_visual) or not is_instance_valid(parent):
		return
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_transform = Transform3D.IDENTITY
	var material := ShaderMaterial.new()
	material.shader = GHOST_SHADER
	material.set_shader_parameter("body_color", body_color)
	material.set_shader_parameter("rim_color", rim_color)
	material.set_shader_parameter("intensity", intensity)
	material.set_shader_parameter("progress", 0.0)
	var added := 0
	for node in actor_visual.find_children("*", "MeshInstance3D", true, false):
		var src := node as MeshInstance3D
		if not src.visible or src.mesh == null:
			continue
		if src.get_parent() != null and src.get_parent().name == "StraightSword":
			continue
		var baked: ArrayMesh = null
		if (src.skin != null or not src.skeleton.is_empty()) and src.has_method("bake_mesh_from_current_skeleton_pose"):
			baked = src.bake_mesh_from_current_skeleton_pose(ArrayMesh.new())
		if baked == null or baked.get_surface_count() == 0:
			continue
		var ghost := MeshInstance3D.new()
		ghost.mesh = baked
		ghost.material_override = material
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(ghost)
		ghost.global_transform = src.global_transform
		ghost.reset_physics_interpolation()
		added += 1
	if added == 0:
		holder.queue_free()
		return
	var tween := holder.create_tween()
	tween.tween_method(func(v: float): material.set_shader_parameter("progress", v), 0.0, 1.0, duration)
	tween.tween_callback(holder.queue_free)

static func spawn_slash_mark(parent: Node, point: Vector3, view_forward: Vector3,
		sweep_dir: Vector3, core_color: Color, edge_color: Color, scale := 1.0,
		duration := 0.22) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var camera := parent.get_viewport().get_camera_3d()
	var face := (camera.global_position - point).normalized() if camera != null else -view_forward.normalized()
	if face.is_zero_approx():
		face = Vector3.BACK
	var tangent := sweep_dir.slide(face)
	if tangent.length_squared() < 0.001:
		tangent = Vector3.RIGHT.slide(face)
	tangent = tangent.normalized()
	var bitangent := face.cross(tangent).normalized()
	var mesh_node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(3.15 * scale, 1.35 * scale)
	mesh_node.mesh = quad
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = SLASH_MARK_SHADER
	mat.set_shader_parameter("core_color", core_color)
	mat.set_shader_parameter("edge_color", edge_color)
	mat.set_shader_parameter("energy", 6.4)
	mat.set_shader_parameter("progress", 0.0)
	mesh_node.material_override = mat
	parent.add_child(mesh_node)
	mesh_node.global_transform = Transform3D(Basis(tangent, bitangent, face), point + face * 0.30)
	mesh_node.reset_physics_interpolation()
	var tween := mesh_node.create_tween().set_parallel()
	tween.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, duration)
	tween.tween_property(mesh_node, "scale", Vector3(1.18, 0.82, 1.0), duration).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(mesh_node.queue_free)

static func spawn_shock_ring(parent: Node, point: Vector3, normal: Vector3,
		ring_color: Color, core_color: Color, size := 2.4, duration := 0.28) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var mesh_node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	mesh_node.mesh = quad
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = IMPACT_RING_SHADER
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("ring_color", ring_color)
	mat.set_shader_parameter("core_color", core_color)
	mesh_node.material_override = mat
	parent.add_child(mesh_node)
	var up := Vector3.UP if absf(normal.normalized().dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	mesh_node.look_at_from_position(point, point + normal.normalized(), up)
	mesh_node.reset_physics_interpolation()
	var tween := mesh_node.create_tween()
	tween.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, duration)
	tween.tween_callback(mesh_node.queue_free)

static func configure_hdr_glow(env: Environment) -> void:
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.52
	env.glow_strength = 0.92
	env.glow_bloom = 0.14
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.08
	env.glow_hdr_scale = 2.0
	env.glow_hdr_luminance_cap = 12.0
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.75)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.65)
	env.set_glow_level(4, 0.30)
	env.set_glow_level(5, 0.0)
	env.set_glow_level(6, 0.0)
