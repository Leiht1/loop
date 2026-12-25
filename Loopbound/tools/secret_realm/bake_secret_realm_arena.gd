extends SceneTree

## Loopbound 秘境唯一主场景（5 关多变体大演武台）离线静态烘焙脚本
## 生成 res://scenes/secret_realm/secret_realm_arena.tscn
## 严格复用项目高质量 2K PBR 贴图与 3D 资产，零无贴图纯色积木块

const OUT_SCENE: String = "res://scenes/secret_realm/secret_realm_arena.tscn"
const ARENA_SCRIPT: Script = preload("res://scripts/secret_realm/secret_realm_arena.gd")

const SKY_SHADER: Shader = preload("res://assets/shaders/secret_realm_sky.gdshader")
const FLOOR_SHADER: Shader = preload("res://assets/shaders/secret_realm_arena_floor.gdshader")
const CLOUD_SHADER: Shader = preload("res://assets/shaders/secret_realm_cloud_sea.gdshader")
const CLEAN_STONE_SHADER: Shader = preload("res://assets/shaders/courtyard_clean_stone.gdshader")
const RIFT_SHADER: Shader = preload("res://assets/shaders/courtyard_portal_rift.gdshader")

const MESH_FLAGSTONE: PackedScene = preload("res://assets/environments/courtyard/meshes/env_courtyard_flagstone_tile.glb")
const MESH_STAIRS: PackedScene = preload("res://assets/environments/courtyard/meshes/env_stone_stairs.glb")
const MESH_PORTAL: PackedScene = preload("res://assets/environments/courtyard/meshes/env_north_portal_gate.glb")
const MESH_ARCHWAY: PackedScene = preload("res://assets/environments/courtyard/meshes/env_training_archway.glb")
const MESH_WALL: PackedScene = preload("res://assets/environments/courtyard/meshes/env_courtyard_wall.glb")
const MESH_CLIFF_ROCKS: PackedScene = preload("res://assets/environments/courtyard/meshes/env_cliff_rock_kit.glb")
const MESH_CLIFF_PINE: PackedScene = preload("res://assets/environments/courtyard/meshes/env_cliff_pine.glb")
const MESH_BRAZIER: PackedScene = preload("res://assets/environments/courtyard/meshes/prop_iron_brazier.glb")
const MESH_STELE: PackedScene = preload("res://assets/environments/courtyard/meshes/prop_sword_stele.glb")
const MESH_STONE_LANTERN: PackedScene = preload("res://assets/environments/courtyard/meshes/prop_stone_lantern.glb")

const MESH_PILLAR: PackedScene = preload("res://assets/environment/ruins/pillar-stone.glb")
const MESH_WALL_BROKEN: PackedScene = preload("res://assets/environment/ruins/wall-broken.glb")
const MESH_ROCK_LARGE: PackedScene = preload("res://assets/environment/ruins/rock-large.glb")
const MESH_ROCK_WIDE: PackedScene = preload("res://assets/environment/ruins/rock-wide.glb")
const MESH_RUBBLE: PackedScene = preload("res://assets/environment/valley_training/AS_21_Rubble_Pile.glb")

const TEX_FLAG_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/01_flagstone/slate_floor_02_albedo_2k.jpg")
const TEX_FLAG_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/01_flagstone/slate_floor_02_normal_gl_2k.jpg")
const TEX_FLAG_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/01_flagstone/slate_floor_02_roughness_2k.jpg")
const TEX_GRANITE_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/02_granite_moss/lichen_rock_albedo_2k.jpg")
const TEX_GRANITE_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/02_granite_moss/lichen_rock_normal_gl_2k.jpg")
const TEX_GRANITE_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/02_granite_moss/lichen_rock_roughness_2k.jpg")
const TEX_BRICK_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/03_ancient_brick/castle_brick_01_albedo_2k.jpg")
const TEX_BRICK_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/03_ancient_brick/castle_brick_01_normal_gl_2k.jpg")
const TEX_BRICK_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/03_ancient_brick/castle_brick_01_roughness_2k.jpg")
const TEX_ROOF_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/06_roof_tiles/grey_roof_tiles_albedo_2k.jpg")
const TEX_ROOF_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/06_roof_tiles/grey_roof_tiles_normal_gl_2k.jpg")
const TEX_ROOF_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/06_roof_tiles/grey_roof_tiles_roughness_2k.jpg")
const TEX_IRON_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/07_rusted_iron/rusty_metal_03_albedo_2k.jpg")
const TEX_IRON_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/07_rusted_iron/rusty_metal_03_normal_gl_2k.jpg")
const TEX_IRON_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/07_rusted_iron/rusty_metal_03_roughness_2k.jpg")
const TEX_WOOD_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/05_dark_wood/dark_wood_albedo_2k.jpg")
const TEX_WOOD_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/05_dark_wood/dark_wood_normal_gl_2k.jpg")
const TEX_WOOD_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/05_dark_wood/dark_wood_roughness_2k.jpg")
const TEX_PINE_ALPHA: Texture2D = preload("res://assets/environments/courtyard/textures/tex_pine_branch_alpha.png")

const TEX_RIFT_FLOW: Texture2D = preload("res://assets/vfx/ink_slash/tex_ink_marble_flow.png")
const TEX_RIFT_NOISE: Texture2D = preload("res://assets/vfx/ice_slash/tex_ice_crystal_noise_gray.png")
const TEX_FIRE_FLIPBOOK: Texture2D = preload("res://assets/vfx/fire/fire_flipbook_6x6.png")
const TEX_FIRE_SMOKE: Texture2D = preload("res://assets/vfx/fire/fire_smoke_puff.png")
const TEX_SPARK: Texture2D = preload("res://assets/vfx/dash_slash/spark_01.png")

const DECAL_GROUND_VISUAL_LAYER_BIT: int = 1 << 9
const ARENA_RADIUS: float = 27.0  # 有效可战斗直径 54.0m

var _mat_arena_floor: ShaderMaterial
var _mat_masonry_step: ShaderMaterial
var _mat_carved_stone: ShaderMaterial
var _mat_portal_stone: ShaderMaterial
var _mat_cliff_rim: ShaderMaterial
var _mat_mid_peak: ShaderMaterial
var _mat_far_peak: StandardMaterial3D
var _mat_roof_tile: StandardMaterial3D
var _mat_forged_iron: StandardMaterial3D
var _mat_pine_cards: StandardMaterial3D
var _mat_pine_trunk: StandardMaterial3D


func _init() -> void:
	_init_shared_materials()

	var root := Node3D.new()
	root.name = "SecretRealmArena"
	root.set_script(ARENA_SCRIPT)

	# 1. 环境光照、3 档天色 SkyShader 与后期管线
	_build_lighting_and_environment(root)

	# 2. 内圈：54m 大尺度八角分层古演武台、残损石栏、包边崖石、8 座石炉锚点与平滑碰撞
	_build_inner_arena(root)

	# 3. 过关离开的古牌坊漩涡传送门（挂于 ExitPortalRoot，支持随关卡旋转方位）
	_build_exit_portal(root)

	# 4. 4 套战斗掩体分组（含碰撞体联动）与 Tripo3D 英雄资产预留挂点
	_build_combat_obstacles(root)

	# 5. 中圈：断石桥/残阶、半塌古石门、巨岩孤柱与悬崖苍松（台外 15m~55m）
	_build_midground_scenery(root)

	# 6. 多层流动云海与薄烟雾带（外缘柔化遮挡，绝不遮糊台内视野）
	_build_cloud_sea_and_fog(root)

	# 7. 外圈：三层远山群峰（60m~350m+，全部归入 BackgroundPeaksRoot 支持高度爬层）
	_build_outer_mountain_rings(root)

	_set_owner_recursive(root, root)

	DirAccess.make_dir_recursive_absolute("res://scenes/secret_realm")
	var packed := PackedScene.new()
	var err: Error = packed.pack(root)
	if err != OK:
		push_error("Failed to pack SecretRealmArena: %d" % err)
		quit(1)
		return
	err = ResourceSaver.save(packed, OUT_SCENE)
	root.free()
	if err != OK:
		push_error("Failed to save %s: %d" % [OUT_SCENE, err])
		quit(1)
		return
	print("[BAKE] SecretRealmArena saved -> %s" % OUT_SCENE)
	quit(0)


func _init_shared_materials() -> void:
	# 1. 主演武台青石板（中心素、外圈丰：细腻冷暖石块微差 + 风化暗古铜阵纹 + 外圈暗苔青绿/微赭石过渡）
	_mat_arena_floor = ShaderMaterial.new()
	_mat_arena_floor.shader = FLOOR_SHADER
	_mat_arena_floor.set_shader_parameter("albedo_tex", TEX_FLAG_ALB)
	_mat_arena_floor.set_shader_parameter("normal_tex", TEX_FLAG_NOR)
	_mat_arena_floor.set_shader_parameter("rough_tex", TEX_FLAG_RGH)
	_mat_arena_floor.set_shader_parameter("stone_cool_tint", Color(0.39, 0.44, 0.49))
	_mat_arena_floor.set_shader_parameter("stone_warm_tint", Color(0.45, 0.45, 0.43))
	_mat_arena_floor.set_shader_parameter("stone_dust_tint", Color(0.32, 0.34, 0.36))
	_mat_arena_floor.set_shader_parameter("bronze_inlay_tint", Color(0.48, 0.42, 0.29))
	_mat_arena_floor.set_shader_parameter("outer_moss_tint", Color(0.24, 0.32, 0.24))
	_mat_arena_floor.set_shader_parameter("outer_ochre_tint", Color(0.40, 0.34, 0.27))
	_mat_arena_floor.set_shader_parameter("world_uv_scale", 0.24)
	_mat_arena_floor.set_shader_parameter("worn_rough_min", 0.52)
	_mat_arena_floor.set_shader_parameter("worn_rough_max", 0.68)
	_mat_arena_floor.set_shader_parameter("seam_rough_max", 0.92)
	_mat_arena_floor.set_shader_parameter("arena_radius", ARENA_RADIUS)

	# 2. 外沿微降石阶与台基砌石（2K 古砖石三平面低频风化）
	_mat_masonry_step = _make_clean_stone_mat(
		TEX_BRICK_ALB, TEX_BRICK_NOR, TEX_BRICK_RGH,
		Color(0.42, 0.45, 0.49), Color(0.31, 0.33, 0.36),
		0.32, 0.18, 0.86, 0.72, 0.68, 0.88, 0.20, 0.98, 0.24, 0.42, 0.22, -0.5
	)

	# 3. 残损古石栏、断柱、古碑、岩垣通用精雕风化石材
	_mat_carved_stone = _make_clean_stone_mat(
		TEX_BRICK_ALB, TEX_BRICK_NOR, TEX_BRICK_RGH,
		Color(0.48, 0.51, 0.54), Color(0.35, 0.37, 0.39),
		0.48, 0.18, 0.86, 0.72, 0.66, 0.86, 0.22, 1.02, 0.36, 0.44, 0.24, 0.0
	)

	# 4. 出口牌坊石材
	_mat_portal_stone = _make_clean_stone_mat(
		TEX_BRICK_ALB, TEX_BRICK_NOR, TEX_BRICK_RGH,
		Color(0.49, 0.52, 0.56), Color(0.36, 0.39, 0.41),
		0.44, 0.18, 0.86, 0.72, 0.66, 0.84, 0.22, 1.00, 0.32, 0.42, 0.24, 0.6
	)

	# 5. 近景包边崖石与中圈孤峰岩壁（拉出深褐/青铁岩微弱色差，与远山青蓝/暖灰雾拉开层次）
	_mat_cliff_rim = _make_clean_stone_mat(
		TEX_GRANITE_ALB, TEX_GRANITE_NOR, TEX_GRANITE_RGH,
		Color(0.32, 0.36, 0.40), Color(0.37, 0.29, 0.24),
		0.14, 0.28, 0.78, 0.50, 0.80, 0.94, 0.14, 0.92, 0.13, 0.56, 0.14, -4.0
	)

	# 6. 近中层远山岩壁（更低对比度与更大 UV 尺度）
	_mat_mid_peak = _make_clean_stone_mat(
		TEX_GRANITE_ALB, TEX_GRANITE_NOR, TEX_GRANITE_RGH,
		Color(0.35, 0.40, 0.45), Color(0.25, 0.29, 0.34),
		0.055, 0.14, 0.62, 0.46, 0.88, 0.96, 0.08, 0.60, 0.04, 0.38, 0.0, -30.0
	)

	# 7. 最外层远山群峰（柔和空气透视剪影材质）
	_mat_far_peak = StandardMaterial3D.new()
	_mat_far_peak.albedo_color = Color(0.38, 0.44, 0.50, 1.0)
	_mat_far_peak.normal_enabled = true
	_mat_far_peak.normal_texture = TEX_GRANITE_NOR
	_mat_far_peak.normal_scale = 0.35
	_mat_far_peak.metallic = 0.0
	_mat_far_peak.roughness = 0.95
	_mat_far_peak.metallic_specular = 0.06
	_mat_far_peak.uv1_triplanar = true
	_mat_far_peak.uv1_world_triplanar = true
	_mat_far_peak.uv1_scale = Vector3(0.035, 0.035, 0.035)

	# 8. 牌坊与残门青瓦
	_mat_roof_tile = StandardMaterial3D.new()
	_mat_roof_tile.albedo_color = Color(0.48, 0.52, 0.57, 1.0)
	_mat_roof_tile.albedo_texture = TEX_ROOF_ALB
	_mat_roof_tile.normal_enabled = true
	_mat_roof_tile.normal_texture = TEX_ROOF_NOR
	_mat_roof_tile.normal_scale = 0.82
	_mat_roof_tile.metallic = 0.0
	_mat_roof_tile.roughness = 0.56
	_mat_roof_tile.roughness_texture = TEX_ROOF_RGH
	_mat_roof_tile.metallic_specular = 0.34
	_mat_roof_tile.uv1_triplanar = true
	_mat_roof_tile.uv1_world_triplanar = true
	_mat_roof_tile.uv1_scale = Vector3(0.65, 0.65, 0.65)

	# 9. 锻铁火炉金属
	_mat_forged_iron = StandardMaterial3D.new()
	_mat_forged_iron.albedo_color = Color(0.38, 0.36, 0.36, 1.0)
	_mat_forged_iron.albedo_texture = TEX_IRON_ALB
	_mat_forged_iron.normal_enabled = true
	_mat_forged_iron.normal_texture = TEX_IRON_NOR
	_mat_forged_iron.normal_scale = 0.75
	_mat_forged_iron.metallic = 0.85
	_mat_forged_iron.roughness = 0.40
	_mat_forged_iron.metallic_specular = 0.48

	# 10. 悬崖古松针叶面片（沉稳深松青/墨翠绿，告别灰蒙蒙）
	_mat_pine_cards = StandardMaterial3D.new()
	_mat_pine_cards.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat_pine_cards.alpha_scissor_threshold = 0.45
	_mat_pine_cards.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_pine_cards.albedo_texture = TEX_PINE_ALPHA
	_mat_pine_cards.albedo_color = Color(0.22, 0.42, 0.29, 1.0)
	_mat_pine_cards.roughness = 0.88
	_mat_pine_cards.metallic_specular = 0.10

	# 11. 悬崖古松树干（自然红褐老松皮，与深松青松针拉开本色层次）
	_mat_pine_trunk = StandardMaterial3D.new()
	_mat_pine_trunk.albedo_color = Color(0.46, 0.30, 0.21, 1.0)
	_mat_pine_trunk.albedo_texture = TEX_WOOD_ALB
	_mat_pine_trunk.normal_enabled = true
	_mat_pine_trunk.normal_texture = TEX_WOOD_NOR
	_mat_pine_trunk.normal_scale = 0.95
	_mat_pine_trunk.roughness = 0.84
	_mat_pine_trunk.roughness_texture = TEX_WOOD_RGH
	_mat_pine_trunk.metallic = 0.0
	_mat_pine_trunk.metallic_specular = 0.16


func _make_clean_stone_mat(
	alb: Texture2D,
	nrm: Texture2D,
	rgh_tex: Texture2D,
	tint: Color,
	sec_tint: Color,
	uv_s: float,
	sat: float,
	contrast: float,
	l_clamp: float,
	rgh_min: float,
	rgh_max: float,
	spec: float,
	n_depth: float,
	m_scale: float,
	m_blend: float,
	g_dark: float,
	g_y: float
) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CLEAN_STONE_SHADER
	m.set_shader_parameter("albedo_tex", alb)
	m.set_shader_parameter("normal_tex", nrm)
	m.set_shader_parameter("rough_tex", rgh_tex)
	m.set_shader_parameter("base_tint", tint)
	m.set_shader_parameter("secondary_tint", sec_tint)
	m.set_shader_parameter("uv_scale", uv_s)
	m.set_shader_parameter("color_saturation", sat)
	m.set_shader_parameter("contrast_compress", contrast)
	m.set_shader_parameter("luma_clamp", l_clamp)
	m.set_shader_parameter("roughness_min", rgh_min)
	m.set_shader_parameter("roughness_max", rgh_max)
	m.set_shader_parameter("specular_val", spec)
	m.set_shader_parameter("normal_depth", n_depth)
	m.set_shader_parameter("macro_scale", m_scale)
	m.set_shader_parameter("macro_blend", m_blend)
	m.set_shader_parameter("base_ground_darken", g_dark)
	m.set_shader_parameter("base_ground_y", g_y)
	return m


func _build_lighting_and_environment(root: Node3D) -> void:
	var lighting := Node3D.new()
	lighting.name = "Lighting"
	root.add_child(lighting)

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.46, 0.58, 0.68, 1.0)
	env.ambient_light_sky_contribution = 0.80
	env.ambient_light_energy = 0.72

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.90
	env.tonemap_white = 6.2

	env.ssao_enabled = true
	env.ssao_radius = 0.85
	env.ssao_intensity = 1.65
	env.ssao_power = 1.75
	env.ssao_detail = 0.72
	env.ssao_horizon = 0.08
	env.ssao_light_affect = 0.18

	env.ssil_enabled = true
	env.ssil_radius = 2.6
	env.ssil_intensity = 0.38

	env.glow_enabled = true
	env.glow_intensity = 0.24
	env.glow_strength = 0.58
	env.glow_bloom = 0.02
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.65
	env.glow_hdr_scale = 1.75

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.62, 0.70, 0.74, 1.0)
	env.fog_light_energy = 0.88
	env.fog_density = 0.0024
	env.fog_sky_affect = 0.22

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0034
	env.volumetric_fog_albedo = Color(0.74, 0.81, 0.85, 1.0)
	env.volumetric_fog_emission = Color(0.30, 0.36, 0.40, 1.0)
	env.volumetric_fog_emission_energy = 0.20
	env.volumetric_fog_gi_inject = 0.60
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 175.0
	env.volumetric_fog_detail_spread = 2.2
	env.volumetric_fog_sky_affect = 0.14

	world_env.environment = env
	lighting.add_child(world_env)

	# 主平行光：校准 4 级联软阴影覆盖整个 54m 演武台，防锯齿与阴影漏缝
	var sun := DirectionalLight3D.new()
	sun.name = "SunDirectionalLight"
	sun.rotation_degrees = Vector3(-28.0, -42.0, 0.0)
	sun.light_color = Color(0.88, 0.92, 0.97, 1.0)
	sun.light_energy = 1.95
	sun.shadow_enabled = true
	sun.shadow_blur = 2.4
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.35
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 86.0
	sun.directional_shadow_split_1 = 0.10
	sun.directional_shadow_split_2 = 0.26
	sun.directional_shadow_split_3 = 0.55
	sun.directional_shadow_blend_splits = true
	lighting.add_child(sun)

	# 反方向无阴影天光反弹辅光
	var fill := DirectionalLight3D.new()
	fill.name = "SkyBounceFill"
	fill.rotation_degrees = Vector3(-36.0, 138.0, 0.0)
	fill.light_color = Color(0.48, 0.62, 0.74, 1.0)
	fill.light_energy = 0.48
	fill.shadow_enabled = false
	lighting.add_child(fill)


func _build_inner_arena(root: Node3D) -> void:
	var inner := Node3D.new()
	inner.name = "ArenaInner"
	root.add_child(inner)

	# 1. 主战斗台面：八角形（外切半径 29.2m，内切半径 27.0m -> 有效直径 54.0m）
	var main_floor := MeshInstance3D.new()
	main_floor.name = "MainArenaFloor"
	var floor_cyl := CylinderMesh.new()
	floor_cyl.top_radius = 29.2
	floor_cyl.bottom_radius = 29.5
	floor_cyl.height = 1.0
	floor_cyl.radial_segments = 8
	main_floor.mesh = floor_cyl
	main_floor.position = Vector3(0.0, -0.5, 0.0)
	main_floor.rotation_degrees = Vector3(0.0, 22.5, 0.0)
	main_floor.material_override = _mat_arena_floor
	main_floor.layers = 1 | DECAL_GROUND_VISUAL_LAYER_BIT
	inner.add_child(main_floor)

	# 平整主战斗台面碰撞体（顶面严格 Y = 0.0）
	var floor_body := StaticBody3D.new()
	floor_body.name = "MainFloorCollider"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var floor_cs := CollisionShape3D.new()
	floor_cs.name = "FloorShape"
	var floor_shape := CylinderShape3D.new()
	floor_shape.radius = 29.5
	floor_shape.height = 1.0
	floor_cs.shape = floor_shape
	floor_cs.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_cs)
	inner.add_child(floor_body)

	# 2. 外沿微降台阶（二级八角石阶 + 深厚台基底座，彻底消除单薄漂浮感）
	var step1 := MeshInstance3D.new()
	step1.name = "OuterStepRing1"
	var s1_cyl := CylinderMesh.new()
	s1_cyl.top_radius = 31.2
	s1_cyl.bottom_radius = 31.8
	s1_cyl.height = 1.6
	s1_cyl.radial_segments = 8
	step1.mesh = s1_cyl
	step1.position = Vector3(0.0, -1.15, 0.0)
	step1.rotation_degrees = Vector3(0.0, 22.5, 0.0)
	step1.material_override = _mat_masonry_step
	inner.add_child(step1)

	var plinth := MeshInstance3D.new()
	plinth.name = "ArenaCliffPlinth"
	var pl_cyl := CylinderMesh.new()
	pl_cyl.top_radius = 33.4
	pl_cyl.bottom_radius = 28.0
	pl_cyl.height = 24.0
	pl_cyl.radial_segments = 16
	plinth.mesh = pl_cyl
	plinth.position = Vector3(0.0, -13.6, 0.0)
	plinth.material_override = _mat_cliff_rim
	inner.add_child(plinth)

	# 3. 16 边形平滑空气墙碰撞（半径 26.2m，收在石栏与柱脚内侧，高速闪避沿切线顺滑不卡脚不跌落）
	var air_walls := Node3D.new()
	air_walls.name = "AirWallColliders"
	inner.add_child(air_walls)
	const WALL_SEGS: int = 16
	var wall_r: float = 26.2
	var seg_len: float = 2.0 * wall_r * tan(PI / float(WALL_SEGS)) + 0.6
	for i: int in range(WALL_SEGS):
		var ang: float = (float(i) / float(WALL_SEGS)) * TAU
		var pos := Vector3(sin(ang) * wall_r, 2.2, cos(ang) * wall_r)
		_add_box_collider(air_walls, "AirWall_%02d" % i, pos, Vector3(seg_len, 4.6, 0.6), Vector3(0.0, rad_to_deg(ang), 0.0))

	# 4. 错落的残损古石栏（预留 HeroAnchor_CarvedBalustradeKit 挂点，复用精雕石墙/残垣覆写 2K 雕石材质）
	var balustrade_root := Node3D.new()
	balustrade_root.name = "HeroAnchor_CarvedBalustradeKit"
	inner.add_child(balustrade_root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40721
	for i: int in range(8):
		var edge_ang_deg: float = float(i) * 45.0
		var edge_ang: float = deg_to_rad(edge_ang_deg)
		var radial := Vector3(sin(edge_ang), 0.0, -cos(edge_ang))
		var tangent := Vector3(cos(edge_ang), 0.0, sin(edge_ang))
		# 每条八角边左右各放一段错落残损矮石栏，中间留豁口衔接牌坊/断桥/视野
		for side: int in [-1, 1]:
			var along: float = float(side) * rng.randf_range(5.4, 6.8)
			var pos: Vector3 = radial * 27.6 + tangent * along + Vector3(0.0, -0.30, 0.0)
			if (i + (1 if side > 0 else 0)) % 3 == 0:
				var bw: Node3D = _add_instance(
					balustrade_root, MESH_WALL_BROKEN, "BrokenRail_%d_%d" % [i, side],
					pos + Vector3(0.0, 0.12, 0.0),
					Vector3(0.0, -edge_ang_deg + rng.randf_range(-5.0, 5.0), 0.0),
					Vector3(2.2, 1.35, 1.45)
				)
				root.set_editable_instance(bw, true)
				_override_all_surfaces(bw, _mat_carved_stone)
			else:
				var cw: Node3D = _add_instance(
					balustrade_root, MESH_WALL, "AncientRail_%d_%d" % [i, side],
					pos + Vector3(0.0, -0.18, 0.0),
					Vector3(0.0, -edge_ang_deg + 90.0, 0.0),
					Vector3(0.95, 0.56, 0.82)
				)
				root.set_editable_instance(cw, true)
				_override_surface_by_keyword(cw, "Plaster", _mat_carved_stone)
				_override_surface_by_keyword(cw, "Brick", _mat_carved_stone)
				_override_surface_by_keyword(cw, "StoneBase", _mat_masonry_step)
				_override_surface_by_keyword(cw, "Roof", _mat_roof_tile)

			# 残栏脚部碎石收边
			if rng.randf() < 0.65:
				var rb: Node3D = _add_instance(
					balustrade_root, MESH_RUBBLE, "RailRubble_%d_%d" % [i, side],
					pos + Vector3(0.0, 0.24, 0.0) - radial * 0.6,
					Vector3(0.0, rng.randf_range(0.0, 360.0), 0.0),
					Vector3(0.55, 0.42, 0.55)
				)
				root.set_editable_instance(rb, true)
				_override_all_surfaces(rb, _mat_carved_stone)

	# 5. 贴合台面外沿的粗大包边崖石（360° 消除 90° 直角悬崖切边，并点缀 4 株悬崖古松）
	var rim_rocks := Node3D.new()
	rim_rocks.name = "CliffRimRocks"
	inner.add_child(rim_rocks)
	const RIM_COUNT: int = 28
	for i: int in range(RIM_COUNT):
		var ang: float = (float(i) / float(RIM_COUNT)) * TAU + rng.randf_range(-0.06, 0.06)
		var dist: float = rng.randf_range(30.4, 34.8)
		var y_off: float = rng.randf_range(-4.2, -1.6)
		var r_pos := Vector3(sin(ang) * dist, y_off, -cos(ang) * dist)
		var r_rot := Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(0.0, 360.0), rng.randf_range(-6.0, 6.0))
		var use_kit: bool = (i % 2 == 0)
		var scene_res: PackedScene = MESH_CLIFF_ROCKS if use_kit else (MESH_ROCK_WIDE if i % 4 == 1 else MESH_ROCK_LARGE)
		var scl: Vector3 = Vector3(rng.randf_range(0.85, 1.35), rng.randf_range(0.75, 1.30), rng.randf_range(0.85, 1.35)) if use_kit else Vector3(rng.randf_range(3.2, 5.4), rng.randf_range(2.6, 4.4), rng.randf_range(3.2, 5.4))
		var rock_inst: Node3D = _add_instance(rim_rocks, scene_res, "RimCliffRock_%02d" % i, r_pos, r_rot, scl)
		root.set_editable_instance(rock_inst, true)
		_override_all_surfaces(rock_inst, _mat_cliff_rim)

	# 崖边苍劲古松（非对称 5 株，增强玄幻轮廓）
	var pine_angles: Array[float] = [32.0, 102.0, 168.0, 224.0, 312.0]
	for pi: int in range(pine_angles.size()):
		var pang: float = deg_to_rad(pine_angles[pi])
		var pdist: float = 31.6 + float(pi % 2) * 1.8
		var ppos := Vector3(sin(pang) * pdist, -0.45 + float(pi % 3) * 0.35, -cos(pang) * pdist)
		var pinst: Node3D = _add_instance(
			rim_rocks, MESH_CLIFF_PINE, "RimCliffPine_%d" % pi,
			ppos, Vector3(0.0, -pine_angles[pi] + 150.0, 0.0), Vector3.ONE * rng.randf_range(0.95, 1.28)
		)
		root.set_editable_instance(pinst, true)
		_override_surface_by_keyword(pinst, "Foliage", _mat_pine_cards)
		_override_surface_by_keyword(pinst, "Wood", _mat_pine_trunk)
		_override_surface_by_keyword(pinst, "Trunk", _mat_pine_trunk)
		_override_surface_by_keyword(pinst, "Bark", _mat_pine_trunk)

	# 6. 外圈等距 8 座石柱/火炉锚点（位于八角台 8 个角点 22.5° + i*45°，半径 26.8m）
	_build_brazier_anchors(root, inner)


func _build_brazier_anchors(root: Node3D, parent: Node3D) -> void:
	var braziers := Node3D.new()
	braziers.name = "BrazierAnchors"
	parent.add_child(braziers)

	for i: int in range(8):
		var ang_deg: float = 22.5 + float(i) * 45.0
		var ang: float = deg_to_rad(ang_deg)
		var anchor := Node3D.new()
		anchor.name = "BrazierAnchor_%d" % i
		anchor.position = Vector3(sin(ang) * 26.8, 0.0, -cos(ang) * 26.8)
		anchor.rotation_degrees = Vector3(0.0, -ang_deg, 0.0)
		braziers.add_child(anchor)

		# 厚实八角风化石墩基座（彻底消除火炉下方的细柱浮空感）
		var base_plinth := MeshInstance3D.new()
		base_plinth.name = "BrazierStonePlinth"
		var bp_cyl := CylinderMesh.new()
		bp_cyl.top_radius = 0.72
		bp_cyl.bottom_radius = 0.98
		bp_cyl.height = 1.35
		bp_cyl.radial_segments = 8
		base_plinth.mesh = bp_cyl
		base_plinth.position = Vector3(0.0, 0.62, 0.0)
		base_plinth.material_override = _mat_carved_stone
		anchor.add_child(base_plinth)

		# 锻铁火炉（稳坐于厚实石墩顶面）
		var brz: Node3D = _add_instance(anchor, MESH_BRAZIER, "IronBrazier", Vector3(0.0, 1.28, 0.0), Vector3.ZERO, Vector3(1.18, 1.18, 1.18))
		root.set_editable_instance(brz, true)
		_override_surface_by_keyword(brz, "Iron", _mat_forged_iron)

		# 侧伴古石灯柱（交替点缀，增强仪式感）
		if i % 2 == 0:
			var lantern: Node3D = _add_instance(anchor, MESH_STONE_LANTERN, "CompanionLantern", Vector3(1.85, -0.05, 0.45), Vector3(0.0, -18.0, 0.0), Vector3(1.05, 1.05, 1.05))
			root.set_editable_instance(lantern, true)
			_override_surface_by_keyword(lantern, "Granite", _mat_carved_stone)

		# 符文光环接口（紧贴石墩腰部镶嵌，克制质感，支持控制器按关卡切换颜色与亮度）
		var rune := MeshInstance3D.new()
		rune.name = "RuneAccentRing"
		var r_torus := TorusMesh.new()
		r_torus.inner_radius = 0.72
		r_torus.outer_radius = 0.78
		r_torus.rings = 16
		r_torus.ring_segments = 8
		rune.mesh = r_torus
		rune.position = Vector3(0.0, 1.06, 0.0)
		var r_mat := StandardMaterial3D.new()
		r_mat.albedo_color = Color(0.24, 0.30, 0.34, 1.0)
		r_mat.roughness = 0.45
		r_mat.emission_enabled = true
		r_mat.emission = Color(0.36, 0.68, 0.82, 1.0)
		r_mat.emission_energy_multiplier = 0.45
		rune.material_override = r_mat
		anchor.add_child(rune)

		# 火炉火焰粒子 + 暖琥珀光池点光源
		_add_brazier_vfx(anchor, Vector3(0.0, 2.25, 0.0))
		var light := OmniLight3D.new()
		light.name = "BrazierLight"
		light.position = Vector3(0.0, 3.05, 0.0)
		light.light_color = Color(1.0, 0.58, 0.22, 1.0)
		light.light_energy = 3.20
		light.omni_range = 14.5
		light.omni_attenuation = 1.25
		light.shadow_enabled = false
		anchor.add_child(light)


func _add_brazier_vfx(parent: Node3D, pos: Vector3) -> void:
	var vfx_root := Node3D.new()
	vfx_root.name = "BrazierFireVFX"
	vfx_root.position = pos
	parent.add_child(vfx_root)

	var fire := GPUParticles3D.new()
	fire.name = "FirePlumes"
	fire.amount = 14
	fire.lifetime = 0.76
	fire.preprocess = 1.0
	var f_proc := ParticleProcessMaterial.new()
	f_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	f_proc.emission_sphere_radius = 0.24
	f_proc.direction = Vector3(0.0, 1.0, 0.0)
	f_proc.spread = 16.0
	f_proc.initial_velocity_min = 0.55
	f_proc.initial_velocity_max = 1.05
	f_proc.gravity = Vector3(0.08, 0.40, -0.05)
	f_proc.scale_min = 0.46
	f_proc.scale_max = 0.82
	f_proc.anim_speed_min = 1.0
	f_proc.anim_speed_max = 1.25
	var f_grad := GradientTexture1D.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([
		Color(1.0, 0.78, 0.34, 0.0),
		Color(1.0, 0.58, 0.16, 0.92),
		Color(0.86, 0.24, 0.05, 0.55),
		Color(0.35, 0.08, 0.02, 0.0),
	])
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.65, 1.0])
	f_grad.gradient = g
	f_proc.color_ramp = f_grad
	fire.process_material = f_proc
	var f_quad := QuadMesh.new()
	f_quad.size = Vector2(0.75, 0.96)
	var f_mat := StandardMaterial3D.new()
	f_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_mat.vertex_color_use_as_albedo = true
	f_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	f_mat.particles_anim_h_frames = 6
	f_mat.particles_anim_v_frames = 6
	f_mat.particles_anim_loop = false
	f_mat.albedo_texture = TEX_FIRE_FLIPBOOK
	f_quad.material = f_mat
	fire.draw_pass_1 = f_quad
	vfx_root.add_child(fire)

	var sparks := GPUParticles3D.new()
	sparks.name = "FireSparks"
	sparks.amount = 10
	sparks.lifetime = 1.7
	sparks.preprocess = 1.0
	var sp_proc := ParticleProcessMaterial.new()
	sp_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sp_proc.emission_sphere_radius = 0.28
	sp_proc.direction = Vector3(0.10, 1.0, -0.05)
	sp_proc.spread = 28.0
	sp_proc.initial_velocity_min = 0.70
	sp_proc.initial_velocity_max = 1.45
	sp_proc.gravity = Vector3(0.14, 0.28, -0.06)
	sp_proc.scale_min = 0.06
	sp_proc.scale_max = 0.13
	sp_proc.color = Color(1.0, 0.66, 0.24, 0.92)
	sparks.process_material = sp_proc
	var sp_quad := QuadMesh.new()
	sp_quad.size = Vector2(0.22, 0.22)
	var sp_mat := StandardMaterial3D.new()
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.vertex_color_use_as_albedo = true
	sp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sp_mat.albedo_texture = TEX_SPARK
	sp_quad.material = sp_mat
	sparks.draw_pass_1 = sp_quad
	vfx_root.add_child(sparks)


func _build_exit_portal(root: Node3D) -> void:
	# 挂于 ExitPortalRoot（绕原点旋转即可随第 1..5 关轮换出口牌坊方位）
	var portal_root := Node3D.new()
	portal_root.name = "ExitPortalRoot"
	root.add_child(portal_root)

	# 入口连接短石阶（抬升至 +0.65m 牌坊基座）
	var stairs: Node3D = _add_instance(portal_root, MESH_STAIRS, "PortalStairs", Vector3(0.0, -0.05, -24.6), Vector3.ZERO, Vector3(1.35, 0.65, 0.85))
	root.set_editable_instance(stairs, true)
	_override_surface_by_keyword(stairs, "Tread", _mat_arena_floor)
	_override_surface_by_keyword(stairs, "Granite", _mat_carved_stone)

	# 牌坊厚重石基座
	var plinth := MeshInstance3D.new()
	plinth.name = "PortalStonePlinth"
	var p_box := BoxMesh.new()
	p_box.size = Vector3(12.6, 2.2, 5.2)
	plinth.mesh = p_box
	plinth.position = Vector3(0.0, -0.45, -28.0)
	plinth.material_override = _mat_masonry_step
	portal_root.add_child(plinth)

	# 复用庭院已打磨好的古石牌坊
	var gate: Node3D = _add_instance(portal_root, MESH_PORTAL, "ExitPortalGate", Vector3(0.0, 0.65, -27.8), Vector3.ZERO, Vector3(1.18, 1.18, 1.18))
	root.set_editable_instance(gate, true)
	_override_surface_by_keyword(gate, "Granite", _mat_portal_stone)
	_override_surface_by_keyword(gate, "DarkStone", _mat_portal_stone)
	_override_surface_by_keyword(gate, "Roof", _mat_roof_tile)

	# 漩涡传送门 VFX
	var rift := MeshInstance3D.new()
	rift.name = "PortalRiftVFX"
	var quad := QuadMesh.new()
	quad.size = Vector2(3.95, 5.25)
	rift.mesh = quad
	rift.position = Vector3(0.0, 3.30, -27.82)
	var rift_mat := ShaderMaterial.new()
	rift_mat.shader = RIFT_SHADER
	rift_mat.set_shader_parameter("flow_tex", TEX_RIFT_FLOW)
	rift_mat.set_shader_parameter("noise_tex", TEX_RIFT_NOISE)
	rift_mat.set_shader_parameter("core_deep", Color(0.012, 0.045, 0.12))
	rift_mat.set_shader_parameter("mist_outer", Color(0.06, 0.28, 0.52))
	rift_mat.set_shader_parameter("mist_rim", Color(0.48, 0.88, 1.0))
	rift_mat.set_shader_parameter("emission_energy", 1.65)
	rift_mat.set_shader_parameter("overall_alpha", 0.94)
	rift.material_override = rift_mat
	rift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	portal_root.add_child(rift)

	var rift_l := OmniLight3D.new()
	rift_l.name = "PortalRiftLight"
	rift_l.position = Vector3(0.0, 3.0, -26.2)
	rift_l.light_color = Color(0.36, 0.82, 1.0, 1.0)
	rift_l.light_energy = 1.9
	rift_l.omni_range = 10.5
	rift_l.omni_attenuation = 1.35
	rift_l.shadow_enabled = false
	portal_root.add_child(rift_l)


func _build_combat_obstacles(root: Node3D) -> void:
	var obs_root := Node3D.new()
	obs_root.name = "CombatObstacles"
	root.add_child(obs_root)

	# 1. Obstacles_Open（第 1、5 关：全清空大开阔）
	var grp_open := Node3D.new()
	grp_open.name = "Obstacles_Open"
	obs_root.add_child(grp_open)

	# 2. Obstacles_FourPillars（第 2 关：中圈偏外非对称 4 根风化断柱，留足中路与绕柱空间）
	var grp_pillars := Node3D.new()
	grp_pillars.name = "Obstacles_FourPillars"
	obs_root.add_child(grp_pillars)

	var hero_pillars := Node3D.new()
	hero_pillars.name = "HeroAnchor_BrokenCarvedPillars"
	grp_pillars.add_child(hero_pillars)

	var pillar_specs: Array[Array] = [
		[Vector3(-12.2, 0.0, -7.6), Vector3(0.0, 18.0, 2.2), Vector3(6.8, 4.6, 6.8), 2.25],
		[Vector3(13.6, 0.0, -6.2), Vector3(0.0, -34.0, -1.8), Vector3(6.2, 3.5, 6.2), 2.08],
		[Vector3(-10.8, 0.0, 11.0), Vector3(0.0, 62.0, -2.6), Vector3(6.4, 3.1, 6.4), 2.12],
		[Vector3(11.8, 0.0, 10.2), Vector3(0.0, -75.0, 1.8), Vector3(7.4, 4.2, 7.4), 2.38],
	]
	for idx: int in range(pillar_specs.size()):
		var ps: Array = pillar_specs[idx]
		var p_pos: Vector3 = ps[0] as Vector3
		var p_rot: Vector3 = ps[1] as Vector3
		var p_scl: Vector3 = ps[2] as Vector3
		var col_r: float = float(ps[3])

		var p_node := Node3D.new()
		p_node.name = "BrokenPillar_%d" % idx
		p_node.position = p_pos
		hero_pillars.add_child(p_node)

		# 厚重八角风化石柱础（让巨型断柱稳稳扎根演武台石面）
		var plinth_mi := MeshInstance3D.new()
		plinth_mi.name = "PillarOctagonPlinth"
		var pl_c := CylinderMesh.new()
		pl_c.top_radius = col_r * 0.88
		pl_c.bottom_radius = col_r * 1.04
		pl_c.height = 0.72
		pl_c.radial_segments = 8
		plinth_mi.mesh = pl_c
		plinth_mi.position = Vector3(0.0, 0.30, 0.0)
		plinth_mi.material_override = _mat_masonry_step
		p_node.add_child(plinth_mi)

		var p_inst: Node3D = _add_instance(p_node, MESH_PILLAR, "PillarShaft", Vector3(0.0, 0.25, 0.0), p_rot, p_scl)
		root.set_editable_instance(p_inst, true)
		_override_all_surfaces(p_inst, _mat_carved_stone)

		var base_rock: Node3D = _add_instance(p_node, MESH_ROCK_WIDE, "PillarBaseRock", Vector3(1.15, -0.18, -0.75), Vector3(0.0, float(idx) * 70.0, 0.0), Vector3(2.05, 1.05, 1.95))
		root.set_editable_instance(base_rock, true)
		_override_all_surfaces(base_rock, _mat_cliff_rim)

		var rb: Node3D = _add_instance(p_node, MESH_RUBBLE, "PillarBaseRubble", Vector3(-1.35, 0.0, 0.95), Vector3(0.0, float(idx) * 85.0, 0.0), Vector3(1.35, 0.88, 1.35))
		root.set_editable_instance(rb, true)
		_override_all_surfaces(rb, _mat_carved_stone)

		_add_cylinder_collider(p_node, "PillarCollider", Vector3(0.0, 3.8, 0.0), col_r, 7.6)

	# 3. Obstacles_SwordSteles（第 3 关：外中圈 6 组风化古碑/斜岩簇，中央留大块精英对决空地）
	var grp_steles := Node3D.new()
	grp_steles.name = "Obstacles_SwordSteles"
	obs_root.add_child(grp_steles)

	var hero_steles := Node3D.new()
	hero_steles.name = "HeroAnchor_GiantSwordStele"
	grp_steles.add_child(hero_steles)

	var stele_angles: Array[float] = [28.0, 86.0, 148.0, 205.0, 266.0, 326.0]
	var stele_radii: Array[float] = [15.4, 16.8, 15.8, 17.2, 16.0, 16.5]
	for idx: int in range(stele_angles.size()):
		var ang_deg: float = stele_angles[idx]
		var ang: float = deg_to_rad(ang_deg)
		var r: float = stele_radii[idx]
		var s_node := Node3D.new()
		s_node.name = "SteleCluster_%d" % idx
		s_node.position = Vector3(sin(ang) * r, 0.0, -cos(ang) * r)
		s_node.rotation_degrees = Vector3(0.0, -ang_deg + 180.0 + float((idx % 2) * 14 - 7), 0.0)
		hero_steles.add_child(s_node)

		var st: Node3D = _add_instance(s_node, MESH_STELE, "AncientStele", Vector3(0.0, -0.06, 0.0), Vector3(float((idx % 3) - 1) * 4.0, 0.0, float((idx % 2) * 2 - 1) * 3.5), Vector3(1.28, 1.38, 1.28))
		root.set_editable_instance(st, true)
		_override_all_surfaces(st, _mat_carved_stone)

		var rk: Node3D = _add_instance(s_node, MESH_ROCK_LARGE, "SlantedRock", Vector3(1.35, -0.25, 0.35), Vector3(8.0, 42.0, -12.0), Vector3(1.55, 1.65, 1.45))
		root.set_editable_instance(rk, true)
		_override_all_surfaces(rk, _mat_cliff_rim)

		var rb: Node3D = _add_instance(s_node, MESH_RUBBLE, "SteleRubble", Vector3(-0.95, 0.0, 0.45), Vector3(0.0, 36.0, 0.0), Vector3(0.72, 0.50, 0.72))
		root.set_editable_instance(rb, true)
		_override_all_surfaces(rb, _mat_carved_stone)

		_add_cylinder_collider(s_node, "SteleClusterCollider", Vector3(0.35, 1.8, 0.15), 1.85, 3.6)

	# 4. Obstacles_RuinCorners（第 4 关：4 处斜角低矮岩垣掩体，方便群怪风筝拉扯）
	var grp_corners := Node3D.new()
	grp_corners.name = "Obstacles_RuinCorners"
	obs_root.add_child(grp_corners)

	var corner_angles: Array[float] = [42.0, 132.0, 222.0, 312.0]
	for idx: int in range(corner_angles.size()):
		var ang_deg: float = corner_angles[idx]
		var ang: float = deg_to_rad(ang_deg)
		var r: float = 14.8 + float(idx % 2) * 1.4
		var c_node := Node3D.new()
		c_node.name = "RuinCorner_%d" % idx
		c_node.position = Vector3(sin(ang) * r, 0.0, -cos(ang) * r)
		c_node.rotation_degrees = Vector3(0.0, -ang_deg + 15.0, 0.0)
		grp_corners.add_child(c_node)

		var w1: Node3D = _add_instance(c_node, MESH_WALL_BROKEN, "LowWallMain", Vector3(0.0, -0.08, 0.0), Vector3.ZERO, Vector3(2.35, 1.30, 1.50))
		root.set_editable_instance(w1, true)
		_override_all_surfaces(w1, _mat_carved_stone)

		var r_wide: Node3D = _add_instance(c_node, MESH_ROCK_WIDE, "CornerBoulder", Vector3(2.05, -0.18, 0.55), Vector3(0.0, 28.0, 0.0), Vector3(1.65, 1.25, 1.55))
		root.set_editable_instance(r_wide, true)
		_override_all_surfaces(r_wide, _mat_cliff_rim)

		_add_box_collider(c_node, "RuinCornerCollider", Vector3(0.6, 1.2, 0.15), Vector3(4.8, 2.4, 1.65))


func _build_midground_scenery(root: Node3D) -> void:
	var mid := Node3D.new()
	mid.name = "MidgroundScenery"
	root.add_child(mid)

	# 1. 3 处伸入云雾的断石桥/残阶（隐约延伸出去、尽头没入浓雾，营造庞大秘境一隅的空间延伸感）
	var bridge_angles: Array[float] = [48.0, 152.0, 262.0]
	for bi: int in range(bridge_angles.size()):
		var b_ang_deg: float = bridge_angles[bi]
		var b_root := Node3D.new()
		b_root.name = "BrokenBridge_%d" % bi
		b_root.rotation_degrees = Vector3(0.0, -b_ang_deg, 0.0)
		mid.add_child(b_root)

		# 3 段渐降断阶 + 悬崖桥墩，从距台心 34m 延伸到 62m 没入云海
		for seg: int in range(3):
			var z_pos: float = -35.5 - float(seg) * 10.5
			var y_pos: float = -1.2 - float(seg) * 1.45
			var tile: Node3D = _add_instance(
				b_root, MESH_FLAGSTONE, "BridgeSpan_%d" % seg,
				Vector3(float((seg % 2) * 2 - 1) * 0.4, y_pos, z_pos),
				Vector3(4.0, float(seg * 90), float((seg - 1) * 2.5)),
				Vector3(1.45, 1.0, 2.15)
			)
			root.set_editable_instance(tile, true)
			_override_surface_by_keyword(tile, "Flagstone", _mat_masonry_step)
			_override_surface_by_keyword(tile, "SeamSoil", _mat_cliff_rim)

			if seg < 2:
				var st: Node3D = _add_instance(
					b_root, MESH_STAIRS, "BridgeStair_%d" % seg,
					Vector3(0.0, y_pos - 0.85, z_pos - 5.2),
					Vector3(0.0, 180.0, 0.0),
					Vector3(1.25, 0.95, 1.15)
				)
				root.set_editable_instance(st, true)
				_override_all_surfaces(st, _mat_carved_stone)

			var pier: Node3D = _add_instance(
				b_root, MESH_CLIFF_ROCKS, "BridgePier_%d" % seg,
				Vector3(0.0, y_pos - 11.5, z_pos),
				Vector3(0.0, float(seg * 110 + bi * 40), 0.0),
				Vector3(0.95, 2.1, 0.95)
			)
			root.set_editable_instance(pier, true)
			_override_all_surfaces(pier, _mat_cliff_rim)

	# 2. 2 座中圈半塌古石门/远景遗迹剪影（距台心 48m~62m）
	var ruin_gate_specs: Array[Array] = [
		["MidRuinArch_East", 88.0, 52.0, -1.8, 1.45],
		["MidRuinArch_West", 296.0, 56.0, 1.4, 1.55],
	]
	for spec: Array in ruin_gate_specs:
		var ang_deg: float = float(spec[1])
		var ang: float = deg_to_rad(ang_deg)
		var dist: float = float(spec[2])
		var y_base: float = float(spec[3])
		var sc: float = float(spec[4])
		var pos := Vector3(sin(ang) * dist, y_base, -cos(ang) * dist)

		var base_rock: Node3D = _add_instance(mid, MESH_CLIFF_ROCKS, String(spec[0]) + "_Cliff", pos + Vector3(0.0, -13.0, 0.0), Vector3(0.0, ang_deg * 0.7, 0.0), Vector3(2.4, 2.8, 2.2))
		root.set_editable_instance(base_rock, true)
		_override_all_surfaces(base_rock, _mat_cliff_rim)

		var arch: Node3D = _add_instance(mid, MESH_ARCHWAY, String(spec[0]), pos, Vector3(2.5, -ang_deg + 16.0, -3.0), Vector3.ONE * sc)
		root.set_editable_instance(arch, true)
		_override_surface_by_keyword(arch, "Stone", _mat_carved_stone)
		_override_surface_by_keyword(arch, "DarkWood", _mat_carved_stone)
		_override_surface_by_keyword(arch, "Roof", _mat_roof_tile)
		_override_surface_by_keyword(arch, "Iron", _mat_forged_iron)

		var pine: Node3D = _add_instance(mid, MESH_CLIFF_PINE, String(spec[0]) + "_Pine", pos + Vector3(4.5, 0.2, 2.2), Vector3(0.0, ang_deg, 0.0), Vector3.ONE * 1.45)
		root.set_editable_instance(pine, true)
		_override_surface_by_keyword(pine, "Foliage", _mat_pine_cards)
		_override_surface_by_keyword(pine, "Wood", _mat_pine_trunk)
		_override_surface_by_keyword(pine, "Trunk", _mat_pine_trunk)
		_override_surface_by_keyword(pine, "Bark", _mat_pine_trunk)

	# 3. 非对称高低错落的巨岩孤柱与斜立崖壁（距台心 44m~78m，控制高度让第 5 关绝顶视野依然开阔）
	var spire_specs: Array[Array] = [
		[18.0, 56.0, -14.0, Vector3(2.0, 2.4, 1.8), Vector3(5.0, 24.0, -8.0)],
		[68.0, 66.0, -15.0, Vector3(2.4, 2.8, 2.1), Vector3(-6.0, 82.0, 7.0)],
		[118.0, 54.0, -12.5, Vector3(1.9, 2.2, 1.7), Vector3(4.0, 145.0, -6.0)],
		[182.0, 62.0, -14.5, Vector3(2.6, 2.9, 2.2), Vector3(-5.0, 210.0, 6.0)],
		[214.0, 48.0, -12.0, Vector3(1.8, 2.0, 1.6), Vector3(6.0, 255.0, -5.0)],
		[244.0, 70.0, -16.0, Vector3(2.8, 3.1, 2.4), Vector3(-4.0, 305.0, 8.0)],
		[332.0, 60.0, -13.5, Vector3(2.2, 2.5, 2.0), Vector3(5.0, 48.0, -7.0)],
	]
	for si: int in range(spire_specs.size()):
		var sp: Array = spire_specs[si]
		var ang: float = deg_to_rad(float(sp[0]))
		var dist: float = float(sp[1])
		var y_v: float = float(sp[2])
		var pos := Vector3(sin(ang) * dist, y_v, -cos(ang) * dist)
		var spire: Node3D = _add_instance(mid, MESH_CLIFF_ROCKS, "MidCliffSpire_%d" % si, pos, sp[4] as Vector3, sp[3] as Vector3)
		root.set_editable_instance(spire, true)
		_override_all_surfaces(spire, _mat_cliff_rim)

		# 孤峰顶部间或点缀残柱/古松，制造玄幻遗迹感
		if si % 2 == 0:
			var top_pillar: Node3D = _add_instance(mid, MESH_PILLAR, "SpireRuinPillar_%d" % si, pos + Vector3(0.0, 6.8, 0.0), Vector3(4.0, float(si * 55), -5.0), Vector3(2.2, 2.5, 2.2))
			root.set_editable_instance(top_pillar, true)
			_override_all_surfaces(top_pillar, _mat_carved_stone)


func _build_cloud_sea_and_fog(root: Node3D) -> void:
	var cloud_root := Node3D.new()
	cloud_root.name = "CloudSeaRoot"
	root.add_child(cloud_root)

	# 三层不同高度与流速的柔和云海平面（内圈镂空清透，外圈无硬边）
	var layer_specs: Array[Array] = [
		["CloudSeaRimMist", -3.2, Vector2(460.0, 460.0), 0.62, 0.012, 0.018, 28.0, 16.0, 0.52, 0.35],
		["CloudSeaMid", -8.5, Vector2(640.0, 640.0), 0.78, 0.010, 0.014, 29.0, 20.0, 0.56, 0.55],
		["CloudSeaDeep", -16.5, Vector2(820.0, 820.0), 0.90, 0.007, 0.010, 26.0, 24.0, 0.60, 0.45],
	]
	for spec: Array in layer_specs:
		var mi := MeshInstance3D.new()
		mi.name = String(spec[0])
		var pm := PlaneMesh.new()
		pm.size = spec[2] as Vector2
		pm.subdivide_width = 16
		pm.subdivide_depth = 16
		mi.mesh = pm
		mi.position = Vector3(0.0, float(spec[1]), 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cmat := ShaderMaterial.new()
		cmat.shader = CLOUD_SHADER
		cmat.set_shader_parameter("cloud_deep", Color(0.46, 0.55, 0.62))
		cmat.set_shader_parameter("cloud_crest", Color(0.78, 0.84, 0.88))
		cmat.set_shader_parameter("cloud_opacity", float(spec[3]))
		cmat.set_shader_parameter("drift_speed", float(spec[4]))
		cmat.set_shader_parameter("noise_scale", float(spec[5]))
		cmat.set_shader_parameter("inner_clear_radius", float(spec[6]))
		cmat.set_shader_parameter("inner_fade_width", float(spec[7]))
		cmat.set_shader_parameter("outer_fade_start", float(spec[8]))
		cmat.set_shader_parameter("vertical_wave_amp", float(spec[9]))
		mi.material_override = cmat
		cloud_root.add_child(mi)

	# 体积雾仅包裹悬崖外圈台面以下与深渊底座，绝不洗灰近景台面与松树
	var rim_fog := FogVolume.new()
	rim_fog.name = "RimMistFogVolume"
	rim_fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	rim_fog.position = Vector3(0.0, -6.0, 0.0)
	rim_fog.size = Vector3(180.0, 12.0, 180.0)
	var fm1 := FogMaterial.new()
	fm1.density = 0.009
	fm1.albedo = Color(0.56, 0.72, 0.76, 1.0)
	fm1.emission = Color(0.20, 0.30, 0.36, 1.0)
	fm1.edge_fade = 0.85
	rim_fog.material = fm1
	cloud_root.add_child(rim_fog)

	var abyss_fog := FogVolume.new()
	abyss_fog.name = "AbyssFogVolume"
	abyss_fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	abyss_fog.position = Vector3(0.0, -16.0, 0.0)
	abyss_fog.size = Vector3(360.0, 26.0, 360.0)
	var fm2 := FogMaterial.new()
	fm2.density = 0.042
	fm2.albedo = Color(0.72, 0.80, 0.84, 1.0)
	fm2.emission = Color(0.28, 0.35, 0.40, 1.0)
	fm2.edge_fade = 0.65
	abyss_fog.material = fm2
	cloud_root.add_child(abyss_fog)


func _build_outer_mountain_rings(root: Node3D) -> void:
	# 全部归入 BackgroundPeaksRoot，第 1..5 关通过平移其 Y 值实现远山高度爬层
	var peaks_root := Node3D.new()
	peaks_root.name = "BackgroundPeaksRoot"
	peaks_root.position = Vector3(0.0, 22.0, 0.0)
	root.add_child(peaks_root)

	var rng := RandomNumberGenerator.new()
	rng.seed = 90517

	# 近层群峰（90m ~ 140m，12 座）
	var near_ring := Node3D.new()
	near_ring.name = "Peaks_NearRing"
	peaks_root.add_child(near_ring)
	for i: int in range(12):
		var ang: float = (float(i) / 12.0) * TAU + rng.randf_range(-0.14, 0.14)
		var dist: float = rng.randf_range(92.0, 138.0)
		var y_base: float = rng.randf_range(-40.0, -24.0)
		var scl := Vector3(rng.randf_range(4.4, 6.8), rng.randf_range(5.8, 8.2), rng.randf_range(4.2, 6.4))
		var pos := Vector3(sin(ang) * dist, y_base, -cos(ang) * dist)
		var pk: Node3D = _add_instance(near_ring, MESH_CLIFF_ROCKS, "NearPeak_%02d" % i, pos, Vector3(0.0, rng.randf_range(0.0, 360.0), 0.0), scl)
		root.set_editable_instance(pk, true)
		_override_all_surfaces(pk, _mat_mid_peak)

	# 中层群峰（165m ~ 235m，14 座）
	var mid_ring := Node3D.new()
	mid_ring.name = "Peaks_MidRing"
	peaks_root.add_child(mid_ring)
	for i: int in range(14):
		var ang: float = ((float(i) + 0.5) / 14.0) * TAU + rng.randf_range(-0.12, 0.12)
		var dist: float = rng.randf_range(168.0, 232.0)
		var y_base: float = rng.randf_range(-48.0, -28.0)
		var scl := Vector3(rng.randf_range(7.2, 11.2), rng.randf_range(8.5, 11.8), rng.randf_range(6.8, 10.6))
		var pos := Vector3(sin(ang) * dist, y_base, -cos(ang) * dist)
		var pk: Node3D = _add_instance(mid_ring, MESH_CLIFF_ROCKS, "MidPeak_%02d" % i, pos, Vector3(0.0, rng.randf_range(0.0, 360.0), 0.0), scl)
		root.set_editable_instance(pk, true)
		_override_all_surfaces(pk, _mat_mid_peak)

	# 远层群峰（260m ~ 355m，16 座）
	var far_ring := Node3D.new()
	far_ring.name = "Peaks_FarRing"
	peaks_root.add_child(far_ring)
	for i: int in range(16):
		var ang: float = (float(i) / 16.0) * TAU + rng.randf_range(-0.10, 0.10)
		var dist: float = rng.randf_range(265.0, 355.0)
		var y_base: float = rng.randf_range(-56.0, -34.0)
		var scl := Vector3(rng.randf_range(11.0, 17.5), rng.randf_range(11.0, 15.5), rng.randf_range(10.5, 16.5))
		var pos := Vector3(sin(ang) * dist, y_base, -cos(ang) * dist)
		var pk: Node3D = _add_instance(far_ring, MESH_CLIFF_ROCKS, "FarPeak_%02d" % i, pos, Vector3(0.0, rng.randf_range(0.0, 360.0), 0.0), scl)
		root.set_editable_instance(pk, true)
		_override_all_surfaces(pk, _mat_far_peak)


func _set_owner_recursive(node: Node, owner_root: Node) -> void:
	for child: Node in node.get_children():
		if child.scene_file_path.is_empty():
			child.owner = owner_root
			_set_owner_recursive(child, owner_root)
		else:
			child.owner = owner_root


func _add_instance(
	parent: Node,
	scene: PackedScene,
	node_name: String,
	pos: Vector3,
	rot_deg: Vector3 = Vector3.ZERO,
	scl: Vector3 = Vector3.ONE
) -> Node3D:
	var inst: Node3D = scene.instantiate() as Node3D
	inst.name = node_name
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.scale = scl
	parent.add_child(inst)
	return inst


func _override_all_surfaces(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(s, mat)
	for c: Node in node.get_children():
		_override_all_surfaces(c, mat)


func _override_surface_by_keyword(node: Node, keyword: String, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var sm: Material = mi.mesh.surface_get_material(s)
				if sm != null and sm.resource_name.contains(keyword):
					mi.set_surface_override_material(s, mat)
	for c: Node in node.get_children():
		_override_surface_by_keyword(c, keyword, mat)


func _add_box_collider(
	parent: Node,
	col_name: String,
	pos: Vector3,
	size: Vector3,
	rot_deg: Vector3 = Vector3.ZERO
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = col_name
	body.position = pos
	body.rotation_degrees = rot_deg
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	parent.add_child(body)
	return body


func _add_cylinder_collider(
	parent: Node,
	col_name: String,
	pos: Vector3,
	radius: float,
	height: float
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = col_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	cs.shape = cyl
	body.add_child(cs)
	parent.add_child(body)
	return body
