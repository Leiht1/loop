class_name CombatVFX
extends RefCounted

const GHOST_SHADER := preload("res://assets/vfx/common/afterimage_ghost.gdshader")
const INK_GHOST_SHADER := preload("res://assets/vfx/common/ink_afterimage.gdshader")
const SLASH_MARK_SHADER := preload("res://assets/vfx/common/slash_mark.gdshader")
const IMPACT_RING_SHADER := preload("res://assets/vfx/dash_slash/impact_burst.gdshader")
const SPARK_TEX := preload("res://assets/vfx/dash_slash/spark_01.png")

const WARMUP_SHADERS := [
	preload("res://assets/shaders/slash_ribbon.gdshader"),
	preload("res://assets/shaders/slash_ribbon_core.gdshader"),
	preload("res://assets/shaders/vfx_air_slash.gdshader"),
	preload("res://assets/shaders/shockwave_ring.gdshader"),
	preload("res://assets/shaders/hit_starburst.gdshader"),
	preload("res://assets/shaders/vfx_nb_luma.gdshader"),
	preload("res://assets/vfx/common/afterimage_ghost.gdshader"),
	preload("res://assets/vfx/common/ink_afterimage.gdshader"),
	preload("res://assets/vfx/common/slash_mark.gdshader"),
	preload("res://assets/vfx/common/hit_flash.gdshader"),
	preload("res://assets/vfx/common/ground_crater_slam.gdshader"),
	preload("res://assets/vfx/dash_slash/ground_dust.gdshader"),
	preload("res://assets/vfx/dash_slash/impact_burst.gdshader"),
	preload("res://assets/vfx/dash_slash/dash_cone.gdshader"),
	preload("res://assets/vfx/energy_thrust/plasma.gdshader"),
	preload("res://assets/vfx/frost_sword_rain/frost_sigil.gdshader"),
	preload("res://assets/vfx/frost_sword_rain/ice_crystal_sword.gdshader"),
	preload("res://assets/vfx/frost_sword_rain/frost_pillar.gdshader"),
	preload("res://assets/vfx/frost_sword_rain/frost_shockwave.gdshader"),
	preload("res://assets/vfx/frost_sword_rain/frost_flake.gdshader"),
	preload("res://assets/vfx/frost_sword_rain/frost_ice_blast.gdshader"),
	preload("res://assets/vfx/moon_cleave/moon_backdrop.gdshader"),
	preload("res://assets/vfx/moon_cleave/crescent_wave.gdshader"),
	preload("res://assets/vfx/moon_cleave/space_rift.gdshader"),
	preload("res://assets/vfx/moon_cleave/space_shard.gdshader"),
	preload("res://assets/vfx/azure_dragon/dragon_scale_energy.gdshader"),
	preload("res://assets/vfx/azure_dragon/cloud_billow.gdshader"),
	preload("res://assets/vfx/azure_dragon/dragon_sigil.gdshader"),
	preload("res://assets/vfx/azure_dragon/dragon_pillar.gdshader"),
	preload("res://assets/vfx/azure_dragon/jade_scale_shard.gdshader"),
	preload("res://assets/vfx/phantom_blade_dance/phantom_clone.gdshader"),
	preload("res://assets/vfx/phantom_blade_dance/crimson_slash_arc.gdshader"),
	preload("res://assets/vfx/phantom_blade_dance/crimson_hexagram.gdshader"),
	preload("res://assets/vfx/phantom_blade_dance/crimson_petal.gdshader"),
	preload("res://assets/vfx/phantom_blade_dance/hexagram_ribbon.gdshader"),
]

const WARMUP_CANVAS_SHADERS := [
	preload("res://assets/vfx/moon_cleave/impact_frame.gdshader"),
	preload("res://assets/vfx/phantom_blade_dance/crimson_impact_frame.gdshader"),
	preload("res://assets/shaders/resonance_contrast_overlay.gdshader"),
]

# Pre-bakes the Ranger's skinned meshes ONCE into a single merged GPU-resident ArrayMesh (1 draw call!)
# so live combat afterimages NEVER run 35ms CPU software skinning mid-frame!
static func prebake_actor_ghost_meshes(actor_visual: Node3D, weapon: Node3D = null) -> Dictionary:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(actor_visual):
		return {}
	var inv_root := actor_visual.global_transform.affine_inverse()
	var body_st := SurfaceTool.new()
	body_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_body := false
	var sword_st := SurfaceTool.new()
	sword_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_sword := false

	for node in actor_visual.find_children("*", "MeshInstance3D", true, false):
		var src := node as MeshInstance3D
		if not src.visible or src.mesh == null or src.mesh is QuadMesh:
			continue
		var is_wpn := (is_instance_valid(weapon) and weapon.is_ancestor_of(src))
		if not is_wpn:
			var p := src.get_parent()
			while p != null and p != actor_visual:
				if p.name == "RightHandWeaponSocket" or p.name == "StraightSword":
					is_wpn = true
					break
				p = p.get_parent()
		var local_xform := inv_root * src.global_transform
		if is_wpn:
			for s in src.mesh.get_surface_count():
				sword_st.append_from(src.mesh, s, local_xform)
				has_sword = true
		elif (src.skin != null or not src.skeleton.is_empty()) and src.has_method("bake_mesh_from_current_skeleton_pose"):
			var baked: ArrayMesh = src.bake_mesh_from_current_skeleton_pose(ArrayMesh.new())
			if baked != null and baked.get_surface_count() > 0:
				for s in baked.get_surface_count():
					body_st.append_from(baked, s, local_xform)
					has_body = true

	var res := {}
	if has_body:
		var body_mesh := body_st.commit()
		res["body"] = body_mesh
		actor_visual.set_meta("_cached_ghost_body_mesh", body_mesh)
	if has_sword:
		var sword_mesh := sword_st.commit()
		res["sword"] = sword_mesh
		actor_visual.set_meta("_cached_ghost_sword_mesh", sword_mesh)
	return res

static func get_or_bake_ghost_body(actor_visual: Node3D) -> ArrayMesh:
	if not is_instance_valid(actor_visual):
		return null
	if actor_visual.has_meta("_cached_ghost_body_mesh"):
		var m: Variant = actor_visual.get_meta("_cached_ghost_body_mesh")
		if m is ArrayMesh:
			return m as ArrayMesh
	var baked := prebake_actor_ghost_meshes(actor_visual)
	return baked.get("body", null) as ArrayMesh

static func spawn_afterimage(actor_visual: Node3D, parent: Node, body_color: Color,
		rim_color: Color, duration := 0.28, intensity := 2.8) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(actor_visual) or not is_instance_valid(parent):
		return
	var cached_mesh := get_or_bake_ghost_body(actor_visual)
	if cached_mesh == null:
		return
	var material := ShaderMaterial.new()
	material.shader = GHOST_SHADER
	material.set_shader_parameter("body_color", body_color)
	material.set_shader_parameter("rim_color", rim_color)
	material.set_shader_parameter("intensity", intensity)
	material.set_shader_parameter("progress", 0.0)
	var ghost := MeshInstance3D.new()
	ghost.mesh = cached_mesh
	ghost.material_override = material
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ghost)
	ghost.global_transform = actor_visual.global_transform
	ghost.reset_physics_interpolation()
	var tween := ghost.create_tween()
	tween.tween_method(func(v: float): material.set_shader_parameter("progress", v), 0.0, 1.0, duration)
	tween.tween_callback(ghost.queue_free)

## 水墨风轻功残影：焦墨浓淡剪影 + 飞白枯笔轮廓 + 墨烟随风晕染消散（无蓝色霓虹辉光）
static func spawn_ink_afterimage(actor_visual: Node3D, parent: Node,
		duration := 0.44, drift_dir := Vector3.ZERO, opacity := 0.92) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(actor_visual) or not is_instance_valid(parent):
		return
	var cached_mesh := get_or_bake_ghost_body(actor_visual)
	if cached_mesh == null:
		return
	var material := ShaderMaterial.new()
	material.shader = INK_GHOST_SHADER
	material.set_shader_parameter("ink_core_color", Color(0.012, 0.015, 0.022))
	material.set_shader_parameter("ink_mid_color", Color(0.055, 0.065, 0.082))
	material.set_shader_parameter("dry_brush_color", Color(0.76, 0.80, 0.84))
	material.set_shader_parameter("drift_dir", drift_dir)
	material.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
	material.set_shader_parameter("opacity_scale", opacity)
	material.set_shader_parameter("progress", 0.0)
	var ghost := MeshInstance3D.new()
	ghost.mesh = cached_mesh
	ghost.material_override = material
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var start_xform := actor_visual.global_transform
	if parent is Node3D:
		ghost.transform = (parent as Node3D).global_transform.affine_inverse() * start_xform
	parent.add_child(ghost)
	ghost.global_transform = start_xform
	ghost.reset_physics_interpolation()
	var end_pos := start_xform.origin + drift_dir * 0.24 + Vector3.UP * 0.06
	var tween := ghost.create_tween().set_parallel(true)
	tween.tween_method(func(v: float): material.set_shader_parameter("progress", v), 0.0, 1.0, duration)
	tween.tween_property(ghost, "global_position", end_pos, duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.chain().tween_callback(ghost.queue_free)

# Pre-compiles ALL custom VFX Vulkan pipelines once at scene load so 1st skill cast has ZERO hitch!
static func warmup_all_vfx(host: Node, actor_visual: Node3D = null, weapon: Node3D = null) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	if host.has_meta("_vfx_warmed_up"):
		return
	host.set_meta("_vfx_warmed_up", true)
	if is_instance_valid(actor_visual):
		prebake_actor_ghost_meshes(actor_visual, weapon)

	var rig := Node3D.new()
	rig.name = "VFXShaderWarmupRig"
	host.add_child(rig)
	var cam := host.get_viewport().get_camera_3d()
	if cam != null:
		rig.global_position = cam.global_position - cam.global_basis.z * 2.5
	else:
		rig.global_position = Vector3(0.0, 1.2, -2.5)

	var tiny_quad := QuadMesh.new()
	tiny_quad.size = Vector2(0.002, 0.002)
	for sh in WARMUP_SHADERS:
		var mat := ShaderMaterial.new()
		mat.shader = sh
		var mi := MeshInstance3D.new()
		mi.mesh = tiny_quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(mi)

	# Also pre-compile MultiMesh & GPUParticles3D pipelines!
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tiny_quad
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	for sh in [
		preload("res://assets/vfx/moon_cleave/space_shard.gdshader"),
		preload("res://assets/vfx/azure_dragon/jade_scale_shard.gdshader"),
		preload("res://assets/vfx/azure_dragon/dragon_scale_energy.gdshader"),
		preload("res://assets/vfx/phantom_blade_dance/crimson_petal.gdshader"),
	]:
		var mmat := ShaderMaterial.new()
		mmat.shader = sh
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mmat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(mmi)

	var gp := GPUParticles3D.new()
	gp.amount = 1
	gp.lifetime = 0.05
	gp.one_shot = true
	gp.process_material = ParticleProcessMaterial.new()
	gp.draw_pass_1 = tiny_quad
	gp.emitting = true
	rig.add_child(gp)

	# Pre-compile full-screen Impact Frame canvas_item shaders at strength=0 (invisible!)
	var cl := CanvasLayer.new()
	cl.layer = -10
	rig.add_child(cl)
	for csh in WARMUP_CANVAS_SHADERS:
		var cmat := ShaderMaterial.new()
		cmat.shader = csh
		cmat.set_shader_parameter("strength", 0.0)
		var rect := ColorRect.new()
		rect.size = Vector2(4.0, 4.0)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.material = cmat
		cl.add_child(rect)

	var tw := rig.create_tween()
	tw.tween_interval(0.08)
	tw.tween_callback(rig.queue_free)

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
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.42
	env.glow_strength = 0.86
	env.glow_bloom = 0.06
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = 1.25
	env.glow_hdr_scale = 2.0
	env.glow_hdr_luminance_cap = 10.0
	# 仅开启第 2~4 级（0-indexed: 1, 2, 3），抬高阈值与压低泛光，只保留锐光晕绝不把闪电晕成棉花团
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.72)
	env.set_glow_level(2, 0.78)
	env.set_glow_level(3, 0.38)
	env.set_glow_level(4, 0.0)
	env.set_glow_level(5, 0.0)
	env.set_glow_level(6, 0.0)
