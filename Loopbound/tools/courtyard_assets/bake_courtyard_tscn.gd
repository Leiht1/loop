extends SceneTree

## 阶段 2.5 离线静态场景烘焙脚本：
## 严格按图 1（非矩形弧形边界 + 三级高差 + 偏转分区）与图 2（明月星空 + 亮雾逆光 + 苍劲面片古松）
## 静态精确编排 res://scenes/courtyard/courtyard_hub.tscn（零运行时动态生成建筑/道具）。

const OUT_SCENE: String = "res://scenes/courtyard/courtyard_hub.tscn"
const MAT_OUT_DIR: String = "res://assets/environments/courtyard/materials/"
const MESH_BAKED_DIR: String = "res://assets/environments/courtyard/meshes_baked/"
const HUB_SCRIPT: Script = preload("res://scripts/courtyard/courtyard_hub.gd")
const SKY_SHADER: Shader = preload("res://assets/shaders/courtyard_daylight_sky.gdshader")
const RIFT_SHADER: Shader = preload("res://assets/shaders/courtyard_portal_rift.gdshader")
const FLAGSTONE_SHADER: Shader = preload("res://assets/shaders/courtyard_wet_flagstone.gdshader")
const CLOUD_SEA_SHADER: Shader = preload("res://assets/shaders/courtyard_cloud_sea.gdshader")
const CLEAN_STONE_SHADER: Shader = preload("res://assets/shaders/courtyard_clean_stone.gdshader")

const MESH_FLAGSTONE: PackedScene = preload("res://assets/environments/courtyard/meshes/env_courtyard_flagstone_tile.glb")
const MESH_STAIRS: PackedScene = preload("res://assets/environments/courtyard/meshes/env_stone_stairs.glb")
const MESH_PORTAL: PackedScene = preload("res://assets/environments/courtyard/meshes/env_north_portal_gate.glb")
const MESH_WEST_EAVE: PackedScene = preload("res://assets/environments/courtyard/meshes/env_west_eave_shelter.glb")
const MESH_WEAPON_RACK: PackedScene = preload("res://assets/environments/courtyard/meshes/prop_weapon_rack.glb")
const MESH_BRAZIER: PackedScene = preload("res://assets/environments/courtyard/meshes/prop_iron_brazier.glb")
const MESH_STELE: PackedScene = preload("res://assets/environments/courtyard/meshes/prop_sword_stele.glb")
const MESH_STONE_LANTERN: PackedScene = preload("res://assets/environments/courtyard/meshes/prop_stone_lantern.glb")
const MESH_ARCHWAY: PackedScene = preload("res://assets/environments/courtyard/meshes/env_training_archway.glb")
const MESH_HANG_LANTERN: PackedScene = preload("res://assets/environments/courtyard/meshes/prop_hanging_lantern.glb")
const MESH_WALL: PackedScene = preload("res://assets/environments/courtyard/meshes/env_courtyard_wall.glb")
const MESH_CLIFF_ROCKS: PackedScene = preload("res://assets/environments/courtyard/meshes/env_cliff_rock_kit.glb")
const MESH_CLIFF_PINE: PackedScene = preload("res://assets/environments/courtyard/meshes/env_cliff_pine.glb")
const MESH_ROCK_LARGE: PackedScene = preload("res://assets/environment/ruins/rock-large.glb")
const MESH_ROCK_WIDE: PackedScene = preload("res://assets/environment/ruins/rock-wide.glb")
const MESH_RUBBLE: PackedScene = preload("res://assets/environment/valley_training/AS_21_Rubble_Pile.glb")
const MESH_FERN: PackedScene = preload("res://assets/environment/valley_training/emerald-fern-cluster.glb")

const WEP_ZANBATO: PackedScene = preload("res://assets/weapons/zanbato.glb")
const WEP_LONG_BLADE: PackedScene = preload("res://assets/weapons/long_blade.glb")
const WEP_RANGER_JIAN: PackedScene = preload("res://assets/weapons/ranger_jian.glb")

const TEX_FLAG_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/01_flagstone/slate_floor_02_albedo_2k.jpg")
const TEX_FLAG_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/01_flagstone/slate_floor_02_normal_gl_2k.jpg")
const TEX_FLAG_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/01_flagstone/slate_floor_02_roughness_2k.jpg")
const TEX_GRANITE_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/02_granite_moss/lichen_rock_albedo_2k.jpg")
const TEX_GRANITE_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/02_granite_moss/lichen_rock_normal_gl_2k.jpg")
const TEX_GRANITE_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/02_granite_moss/lichen_rock_roughness_2k.jpg")
const TEX_PLASTER_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/04_weathered_plaster/concrete_wall_008_albedo_2k.jpg")
const TEX_PLASTER_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/04_weathered_plaster/concrete_wall_008_normal_gl_2k.jpg")
const TEX_BRICK_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/03_ancient_brick/castle_brick_01_albedo_2k.jpg")
const TEX_BRICK_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/03_ancient_brick/castle_brick_01_normal_gl_2k.jpg")
const TEX_BRICK_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/03_ancient_brick/castle_brick_01_roughness_2k.jpg")
const TEX_WOOD_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/05_dark_wood/dark_wood_albedo_2k.jpg")
const TEX_WOOD_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/05_dark_wood/dark_wood_normal_gl_2k.jpg")
const TEX_WOOD_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/05_dark_wood/dark_wood_roughness_2k.jpg")
const TEX_ROOF_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/06_roof_tiles/grey_roof_tiles_albedo_2k.jpg")
const TEX_ROOF_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/06_roof_tiles/grey_roof_tiles_normal_gl_2k.jpg")
const TEX_ROOF_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/06_roof_tiles/grey_roof_tiles_roughness_2k.jpg")
const TEX_IRON_ALB: Texture2D = preload("res://assets/environments/courtyard/textures/07_rusted_iron/rusty_metal_03_albedo_2k.jpg")
const TEX_IRON_NOR: Texture2D = preload("res://assets/environments/courtyard/textures/07_rusted_iron/rusty_metal_03_normal_gl_2k.jpg")
const TEX_IRON_RGH: Texture2D = preload("res://assets/environments/courtyard/textures/07_rusted_iron/rusty_metal_03_roughness_2k.jpg")
const TEX_FERN_ALB: Texture2D = preload("res://assets/environment/valley_training/emerald-fern-cluster_texture_0.jpg")
const TEX_FERN_NOR: Texture2D = preload("res://assets/environment/valley_training/emerald-fern-cluster_normal.png")
const TEX_PINE_ALPHA: Texture2D = preload("res://assets/environments/courtyard/textures/tex_pine_branch_alpha.png")

const TEX_RIFT_FLOW: Texture2D = preload("res://assets/vfx/ink_slash/tex_ink_marble_flow.png")
const TEX_RIFT_NOISE: Texture2D = preload("res://assets/vfx/ice_slash/tex_ice_crystal_noise_gray.png")
const TEX_FIRE_FLIPBOOK: Texture2D = preload("res://assets/vfx/fire/fire_flipbook_6x6.png")
const TEX_FIRE_SMOKE: Texture2D = preload("res://assets/vfx/fire/fire_smoke_puff.png")
const TEX_SPARK: Texture2D = preload("res://assets/vfx/dash_slash/spark_01.png")
const TEX_MOSS_DECAL: Texture2D = preload("res://assets/vfx/fire/scorch_decal_albedo.png")

var _mat_wet_flagstone: ShaderMaterial
var _mat_cold_stone: ShaderMaterial
var _mat_near_cliff: ShaderMaterial
var _mat_portal_stone: ShaderMaterial
var _mat_platform_masonry: ShaderMaterial
var _mat_wall_brick: StandardMaterial3D
var _mat_distant_mountain: StandardMaterial3D
var _mat_pine_cards: StandardMaterial3D
var _mat_moss_terrace: ShaderMaterial
var _mat_seam_soil: ShaderMaterial
var _mat_lantern_day_paper: StandardMaterial3D
var _mat_roof_tile_glaze: StandardMaterial3D
var _mat_aged_wood: StandardMaterial3D
var _mat_forged_iron: StandardMaterial3D
var _mat_to_path: Dictionary = {}


func _init() -> void:
	_init_shared_materials()
	_save_shared_materials_to_disk()

	var root := Node3D.new()
	root.name = "CourtyardHub"
	root.set_script(HUB_SCRIPT)

	# 1. 明月 + 薄云 + 星空 SkyShader + 亮雾逆光电影级调光
	_add_environment_and_lights(root)

	# 2. 不规则雨湿冷青灰石坪 + 弧形路缘石 (Curb) + 边缘碎石青苔草坡
	_add_irregular_courtyard_ground(root)

	# 3. 北侧高台 (+1.8m) 独立伸向深渊 + 石牌坊 + 全幅柔和冷银蓝薄雾帷幕 + 远山云海
	_add_north_portal_area(root)

	# 4. 西侧武备区 (内偏 22°) + 兵械架 (清晰三兵器) + 无车轮黑影火盆
	_add_west_weapon_area(root)

	# 5. 东侧藏武碑岩台 (+0.6m) + 冷青灰石碑 + 石灯笼 + 3A 面片苍劲悬崖古松
	_add_east_stele_and_pine(root)

	# 6. 东南演武场侧门 (内偏 32° 前移入镜) + 门外向下夜雾石阶 + [E] 交互触发区
	_add_se_training_archway(root)

	# 7. 贴合悬崖弧线的短段低矮残墙 + 两侧悬崖夹道与 360° 远景雾山（北门正后方完全敞开！）
	_add_curved_walls_and_cliffs(root)

	# 8. 南侧背面「上山风化石阶来路」(约 14.6m) + 岩峰古松云雾遮挡 + 平滑空气墙边界
	_add_south_approach_path(root)

	# 9. 玩家南侧出生点（一屏看全 4 大功能区 + 明月星空 + 古松剪影）
	var spawn := Marker3D.new()
	spawn.name = "PlayerSpawn"
	spawn.position = Vector3(-0.2, 0.06, 5.4)
	root.add_child(spawn)

	# 10. 将重复携带 2K 贴图的 GLB 实例转为共享材质的二进制 .scn（彻底消除启动时解码 90+ 份冗余 2K 贴图）
	_optimize_glb_instances_to_binary_scn(root)

	_set_owner_recursive(root, root)

	DirAccess.make_dir_recursive_absolute("res://scenes/courtyard")
	var packed := PackedScene.new()
	var err: Error = packed.pack(root)
	if err != OK:
		push_error("Failed to pack CourtyardHub: %d" % err)
		quit(1)
		return
	err = ResourceSaver.save(packed, OUT_SCENE)
	if err != OK:
		push_error("Failed to save %s: %d" % [OUT_SCENE, err])
		quit(1)
		return
	print("[BAKE] Stage 2.5 CourtyardHub saved -> %s" % OUT_SCENE)
	quit(0)


func _init_shared_materials() -> void:
	# 1. 日间风化青石板（分层微反光：磨损凸面 0.48~0.64 接晨光掠射微光，砖缝 0.85~0.95 哑光）
	_mat_wet_flagstone = ShaderMaterial.new()
	_mat_wet_flagstone.shader = FLAGSTONE_SHADER
	_mat_wet_flagstone.set_shader_parameter("albedo_tex", TEX_FLAG_ALB)
	_mat_wet_flagstone.set_shader_parameter("normal_tex", TEX_FLAG_NOR)
	_mat_wet_flagstone.set_shader_parameter("rough_tex", TEX_FLAG_RGH)
	_mat_wet_flagstone.set_shader_parameter("cold_tint", Color(0.45, 0.49, 0.53))
	_mat_wet_flagstone.set_shader_parameter("uv_scale", 1.25)
	_mat_wet_flagstone.set_shader_parameter("worn_rough_min", 0.48)
	_mat_wet_flagstone.set_shader_parameter("worn_rough_max", 0.64)
	_mat_wet_flagstone.set_shader_parameter("seam_rough_max", 0.92)

	# 2. 真实低频风化石材（路沿、扶手、石碑、石灯笼、门楼/兵器棚柱础：复用 castle_brick_01 三贴图去饱和做旧，rgh 0.66~0.85）
	_mat_cold_stone = _make_clean_stone_mat(
		TEX_BRICK_ALB, TEX_BRICK_NOR, TEX_BRICK_RGH,
		Color(0.52, 0.54, 0.56), Color(0.38, 0.39, 0.38),
		0.58, 0.22, 0.90, 0.72, 0.66, 0.85, 0.22, 1.05, 0.48, 0.45, 0.24, 0.0
	)

	# 2a. 近景山峰哑光岩壁（抬升背光面暗部可读性，保留岩脉层次，哑光 0.84~0.95）
	_mat_near_cliff = _make_clean_stone_mat(
		TEX_GRANITE_ALB, TEX_GRANITE_NOR, TEX_GRANITE_RGH,
		Color(0.39, 0.44, 0.49), Color(0.28, 0.31, 0.35),
		0.16, 0.18, 0.78, 0.58, 0.84, 0.95, 0.12, 0.92, 0.18, 0.45, 0.08, -4.0
	)

	# 2b. 北牌坊主体真实风化雕石（复用 castle_brick_01 三贴图，与台基/青石板同体系，rgh 0.66~0.84）
	_mat_portal_stone = _make_clean_stone_mat(
		TEX_BRICK_ALB, TEX_BRICK_NOR, TEX_BRICK_RGH,
		Color(0.49, 0.52, 0.55), Color(0.36, 0.38, 0.39),
		0.46, 0.20, 0.88, 0.72, 0.66, 0.84, 0.22, 1.00, 0.40, 0.44, 0.24, 1.80
	)

	# 2c. 北牌坊台基大块石材砌面
	_mat_platform_masonry = _make_clean_stone_mat(
		TEX_BRICK_ALB, TEX_BRICK_NOR, TEX_BRICK_RGH,
		Color(0.42, 0.45, 0.48), Color(0.31, 0.33, 0.34),
		0.30, 0.20, 0.90, 0.72, 0.72, 0.88, 0.18, 1.05, 0.36, 0.42, 0.22, -0.2
	)

	# 3. 东侧土坡真实泥土混深苔（抬升反照率明度，背光下依然清晰可读深暗泥土与苔藓纹理，杜绝黑炭块）
	_mat_moss_terrace = _make_clean_stone_mat(
		TEX_GRANITE_ALB, TEX_GRANITE_NOR, TEX_GRANITE_RGH,
		Color(0.41, 0.36, 0.29), Color(0.29, 0.38, 0.24),
		0.52, 0.32, 0.80, 0.64, 0.88, 0.96, 0.10, 1.12, 0.75, 0.72, 0.08, 0.0
	)

	# 4. 两侧矮墙风化古砖材质（哑光 0.84）
	_mat_wall_brick = StandardMaterial3D.new()
	_mat_wall_brick.albedo_color = Color(0.68, 0.71, 0.74, 1.0)
	_mat_wall_brick.albedo_texture = TEX_BRICK_ALB
	_mat_wall_brick.normal_enabled = true
	_mat_wall_brick.normal_texture = TEX_BRICK_NOR
	_mat_wall_brick.normal_scale = 0.82
	_mat_wall_brick.metallic = 0.0
	_mat_wall_brick.roughness = 0.86
	_mat_wall_brick.metallic_specular = 0.16
	_mat_wall_brick.uv1_triplanar = true
	_mat_wall_brick.uv1_world_triplanar = true
	_mat_wall_brick.uv1_scale = Vector3(0.45, 0.45, 0.45)

	# 5. 远景浅天青雾山材质
	_mat_distant_mountain = StandardMaterial3D.new()
	_mat_distant_mountain.albedo_color = Color(0.44, 0.54, 0.62, 1.0)
	_mat_distant_mountain.normal_enabled = true
	_mat_distant_mountain.normal_texture = TEX_GRANITE_NOR
	_mat_distant_mountain.normal_scale = 0.42
	_mat_distant_mountain.metallic = 0.0
	_mat_distant_mountain.roughness = 0.95
	_mat_distant_mountain.metallic_specular = 0.08
	_mat_distant_mountain.uv1_triplanar = true
	_mat_distant_mountain.uv1_world_triplanar = true
	_mat_distant_mountain.uv1_scale = Vector3(0.08, 0.08, 0.08)

	# 5b. 中庭青石板缝与旧苔凹槽底垫（调和为与青石板自然衔接的旧石板/浅苔暗石，彻底消除地板黑洞观感）
	_mat_seam_soil = _make_clean_stone_mat(
		TEX_FLAG_ALB, TEX_FLAG_NOR, TEX_FLAG_RGH,
		Color(0.47, 0.51, 0.55), Color(0.37, 0.42, 0.41),
		0.55, 0.16, 0.76, 0.78, 0.74, 0.88, 0.18, 0.70, 0.58, 0.34, 0.0, 0.0
	)

	# 5c. 日间未点亮灯笼宣纸（柔和暖灰米白，完全关闭自发光）
	_mat_lantern_day_paper = StandardMaterial3D.new()
	_mat_lantern_day_paper.albedo_color = Color(0.62, 0.58, 0.50, 1.0)
	_mat_lantern_day_paper.roughness = 0.92
	_mat_lantern_day_paper.metallic = 0.0
	_mat_lantern_day_paper.metallic_specular = 0.08
	_mat_lantern_day_paper.emission_enabled = false

	# 5d. 青瓦/陶瓦微釉反光（roughness 0.52，接晨光柔和瓦釉微光）
	_mat_roof_tile_glaze = StandardMaterial3D.new()
	_mat_roof_tile_glaze.albedo_color = Color(0.56, 0.61, 0.66, 1.0)
	_mat_roof_tile_glaze.albedo_texture = TEX_ROOF_ALB
	_mat_roof_tile_glaze.normal_enabled = true
	_mat_roof_tile_glaze.normal_texture = TEX_ROOF_NOR
	_mat_roof_tile_glaze.normal_scale = 0.85
	_mat_roof_tile_glaze.metallic = 0.0
	_mat_roof_tile_glaze.roughness = 0.52
	_mat_roof_tile_glaze.roughness_texture = TEX_ROOF_RGH
	_mat_roof_tile_glaze.metallic_specular = 0.38
	_mat_roof_tile_glaze.uv1_triplanar = true
	_mat_roof_tile_glaze.uv1_world_triplanar = true
	_mat_roof_tile_glaze.uv1_scale = Vector3(0.65, 0.65, 0.65)

	# 5e. 漆木老木构（木柱、兵器架、半开木门：roughness 0.58，带柔和木纹微光）
	_mat_aged_wood = StandardMaterial3D.new()
	_mat_aged_wood.albedo_color = Color(0.46, 0.36, 0.30, 1.0)
	_mat_aged_wood.albedo_texture = TEX_WOOD_ALB
	_mat_aged_wood.normal_enabled = true
	_mat_aged_wood.normal_texture = TEX_WOOD_NOR
	_mat_aged_wood.normal_scale = 0.85
	_mat_aged_wood.metallic = 0.0
	_mat_aged_wood.roughness = 0.58
	_mat_aged_wood.roughness_texture = TEX_WOOD_RGH
	_mat_aged_wood.metallic_specular = 0.32

	# 5f. 锻铁金属（火盆框、门钉、兵器架铁件：metallic 0.86 / roughness 0.38 接晨光金属高光）
	_mat_forged_iron = StandardMaterial3D.new()
	_mat_forged_iron.albedo_color = Color(0.42, 0.40, 0.39, 1.0)
	_mat_forged_iron.albedo_texture = TEX_IRON_ALB
	_mat_forged_iron.normal_enabled = true
	_mat_forged_iron.normal_texture = TEX_IRON_NOR
	_mat_forged_iron.normal_scale = 0.75
	_mat_forged_iron.metallic = 0.86
	_mat_forged_iron.roughness = 0.38
	_mat_forged_iron.metallic_specular = 0.50

	# 6. 3A 悬崖苍松面片材质（Alpha Scissor = 0.45，双面渲染，压暗墨绿融入月夜）
	_mat_pine_cards = StandardMaterial3D.new()
	_mat_pine_cards.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat_pine_cards.alpha_scissor_threshold = 0.45
	_mat_pine_cards.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_pine_cards.albedo_texture = TEX_PINE_ALPHA
	_mat_pine_cards.albedo_color = Color(0.46, 0.58, 0.50, 1.0)
	_mat_pine_cards.roughness = 0.92
	_mat_pine_cards.metallic_specular = 0.08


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


func _set_owner_recursive(node: Node, owner_root: Node) -> void:
	for child: Node in node.get_children():
		if child.scene_file_path.is_empty():
			child.owner = owner_root
			_set_owner_recursive(child, owner_root)
		else:
			child.owner = owner_root


func _add_instance(parent: Node, scene: PackedScene, node_name: String, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> Node3D:
	var inst: Node3D = scene.instantiate() as Node3D
	inst.name = node_name
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.scale = scl
	parent.add_child(inst)
	return inst


func _save_shared_materials_to_disk() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MAT_OUT_DIR))
	var mat_map: Dictionary = {
		"mat_wet_flagstone": _mat_wet_flagstone,
		"mat_cold_stone": _mat_cold_stone,
		"mat_near_cliff": _mat_near_cliff,
		"mat_portal_stone": _mat_portal_stone,
		"mat_platform_masonry": _mat_platform_masonry,
		"mat_wall_brick": _mat_wall_brick,
		"mat_distant_mountain": _mat_distant_mountain,
		"mat_pine_cards": _mat_pine_cards,
		"mat_moss_terrace": _mat_moss_terrace,
		"mat_seam_soil": _mat_seam_soil,
		"mat_lantern_day_paper": _mat_lantern_day_paper,
		"mat_roof_tile_glaze": _mat_roof_tile_glaze,
		"mat_aged_wood": _mat_aged_wood,
		"mat_forged_iron": _mat_forged_iron,
	}
	for mname: String in mat_map:
		var mres: Material = mat_map[mname] as Material
		var mpath: String = MAT_OUT_DIR + mname + ".tres"
		ResourceSaver.save(mres, mpath)
		_mat_to_path[mres] = mpath


func _override_all_surfaces(node: Node, mat: Material) -> void:
	# 不调用 set_editable_instance，避免 Godot 将 70 份重复 ArrayMesh 内联进文本 .tscn（会导致 20MB 巨型场景卡加载）
	# 改为仅写入轻量材质路径元数据，由 courtyard_hub.gd 在 _ready() 毫秒级覆写共享材质
	var mpath: String = String(_mat_to_path.get(mat, ""))
	if not mpath.is_empty():
		node.set_meta("mat_all", mpath)


func _override_surface_by_keyword(node: Node, keyword: String, mat: Material) -> void:
	var mpath: String = String(_mat_to_path.get(mat, ""))
	if mpath.is_empty():
		return
	var kw_map: Dictionary = {}
	if node.has_meta("mat_kw"):
		kw_map = (node.get_meta("mat_kw") as Dictionary).duplicate()
	kw_map[keyword] = mpath
	node.set_meta("mat_kw", kw_map)


func _optimize_glb_instances_to_binary_scn(root: Node3D) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_BAKED_DIR))
	var targets: Array[Node3D] = []
	_collect_glb_targets(root, targets)
	var baked_cache: Dictionary = {}
	var shared_mat_cache: Dictionary = {}

	for node: Node3D in targets:
		var src_path: String = node.scene_file_path
		var mat_all: String = String(node.get_meta("mat_all")) if node.has_meta("mat_all") else ""
		var mat_kw: Dictionary = (node.get_meta("mat_kw") as Dictionary) if node.has_meta("mat_kw") else {}
		var strip_kw: PackedStringArray = (node.get_meta("strip_kw") as PackedStringArray) if node.has_meta("strip_kw") else PackedStringArray()

		var key_parts: PackedStringArray = PackedStringArray([src_path.get_file().get_basename()])
		if not mat_all.is_empty():
			key_parts.append("all_" + mat_all.get_file().get_basename())
		if not mat_kw.is_empty():
			var ks: Array = mat_kw.keys()
			ks.sort()
			for k: Variant in ks:
				key_parts.append(String(k) + "_" + String(mat_kw[k]).get_file().get_basename())
		if not strip_kw.is_empty():
			key_parts.append("strip_" + "_".join(strip_kw))
		var cache_key: String = "__".join(key_parts)

		var baked_scene: PackedScene = baked_cache.get(cache_key, null) as PackedScene
		if baked_scene == null:
			var out_scn_path: String = MESH_BAKED_DIR + cache_key + ".scn"
			baked_scene = _build_clean_binary_scn(src_path, out_scn_path, mat_all, mat_kw, shared_mat_cache, strip_kw)
			if baked_scene != null:
				baked_cache[cache_key] = baked_scene

		if baked_scene != null:
			var parent: Node = node.get_parent()
			var idx: int = node.get_index()
			var repl: Node3D = baked_scene.instantiate() as Node3D
			repl.name = node.name
			repl.position = node.position
			repl.rotation = node.rotation
			repl.scale = node.scale
			parent.remove_child(node)
			node.free()
			parent.add_child(repl)
			parent.move_child(repl, idx)


func _collect_glb_targets(node: Node, out_list: Array[Node3D]) -> void:
	if node is Node3D and node.scene_file_path.ends_with(".glb"):
		if node.scene_file_path.contains("/courtyard/meshes/") or node.scene_file_path.contains("/ruins/") or node.scene_file_path.contains("/valley_training/"):
			out_list.append(node as Node3D)
			return
	for c: Node in node.get_children():
		_collect_glb_targets(c, out_list)


func _load_shared_mat(mpath: String, cache: Dictionary) -> Material:
	if mpath.is_empty():
		return null
	if cache.has(mpath):
		return cache[mpath] as Material
	var m: Material = load(mpath) as Material
	if m != null:
		cache[mpath] = m
	return m


func _build_clean_binary_scn(src_glb: String, out_scn_path: String, mat_all: String, mat_kw: Dictionary, mat_cache: Dictionary, strip_kw: PackedStringArray = PackedStringArray()) -> PackedScene:
	var src_ps: PackedScene = load(src_glb) as PackedScene
	if src_ps == null:
		return null
	var tmp_root: Node3D = src_ps.instantiate() as Node3D
	if tmp_root == null:
		return null
	tmp_root.scene_file_path = ""

	var all_mat: Material = _load_shared_mat(mat_all, mat_cache)
	var wood_mat: Material = _load_shared_mat(MAT_OUT_DIR + "mat_aged_wood.tres", mat_cache)
	var iron_mat: Material = _load_shared_mat(MAT_OUT_DIR + "mat_forged_iron.tres", mat_cache)
	var brick_mat: Material = _load_shared_mat(MAT_OUT_DIR + "mat_wall_brick.tres", mat_cache)
	var roof_mat: Material = _load_shared_mat(MAT_OUT_DIR + "mat_roof_tile_glaze.tres", mat_cache)
	var stone_mat: Material = _load_shared_mat(MAT_OUT_DIR + "mat_cold_stone.tres", mat_cache)

	_strip_and_replace_mesh_mats(tmp_root, all_mat, mat_kw, mat_cache, wood_mat, iron_mat, brick_mat, roof_mat, stone_mat, strip_kw)
	_set_owner_recursive_flat(tmp_root, tmp_root)

	var ps := PackedScene.new()
	if ps.pack(tmp_root) != OK:
		tmp_root.free()
		return null
	tmp_root.free()
	ResourceSaver.save(ps, out_scn_path)
	return load(out_scn_path) as PackedScene


func _set_owner_recursive_flat(node: Node, owner_root: Node) -> void:
	for c: Node in node.get_children():
		c.scene_file_path = ""
		c.owner = owner_root
		_set_owner_recursive_flat(c, owner_root)


func _strip_and_replace_mesh_mats(
	node: Node,
	all_mat: Material,
	mat_kw: Dictionary,
	mat_cache: Dictionary,
	wood_mat: Material,
	iron_mat: Material,
	brick_mat: Material,
	roof_mat: Material,
	stone_mat: Material,
	strip_kw: PackedStringArray = PackedStringArray()
) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			if not strip_kw.is_empty() and mi.mesh is ArrayMesh:
				var src_am: ArrayMesh = mi.mesh as ArrayMesh
				var rebuilt := ArrayMesh.new()
				for s: int in range(src_am.get_surface_count()):
					var orig_m: Material = src_am.surface_get_material(s)
					var rname: String = orig_m.resource_name if orig_m != null else ""
					var should_strip: bool = false
					for skw: String in strip_kw:
						if rname.contains(skw):
							should_strip = true
							break
					if should_strip:
						continue
					var chosen: Material = all_mat
					if chosen == null:
						for kw: String in mat_kw:
							if rname.contains(kw):
								chosen = _load_shared_mat(String(mat_kw[kw]), mat_cache)
								break
					if chosen == null:
						if rname.contains("Wood") or rname.contains("Bark") or rname.contains("Trunk"):
							chosen = wood_mat
						elif rname.contains("Iron") or rname.contains("Metal"):
							chosen = iron_mat
						elif rname.contains("Brick") or rname.contains("Plaster"):
							chosen = brick_mat
						elif rname.contains("Roof") or rname.contains("Tile"):
							chosen = roof_mat
						elif rname.contains("Stone") or rname.contains("Granite"):
							chosen = stone_mat
					var new_s: int = rebuilt.get_surface_count()
					rebuilt.add_surface_from_arrays(src_am.surface_get_primitive_type(s), src_am.surface_get_arrays(s))
					if chosen != null:
						rebuilt.surface_set_material(new_s, chosen)
					elif orig_m != null:
						rebuilt.surface_set_material(new_s, orig_m)
				mi.mesh = rebuilt
			else:
				var dup_mesh: Mesh = mi.mesh.duplicate(false) as Mesh
				for s: int in range(dup_mesh.get_surface_count()):
					var orig_m: Material = dup_mesh.surface_get_material(s)
					var rname: String = orig_m.resource_name if orig_m != null else ""
					var chosen: Material = all_mat
					if chosen == null:
						for kw: String in mat_kw:
							if rname.contains(kw):
								chosen = _load_shared_mat(String(mat_kw[kw]), mat_cache)
								break
					# 兜底将剩余未显式覆写的 GLB 内嵌 2K 材质也映射到对应共享材质，彻底剥离冗余 2K 贴图
					if chosen == null:
						if rname.contains("Wood") or rname.contains("Bark") or rname.contains("Trunk"):
							chosen = wood_mat
						elif rname.contains("Iron") or rname.contains("Metal"):
							chosen = iron_mat
						elif rname.contains("Brick") or rname.contains("Plaster"):
							chosen = brick_mat
						elif rname.contains("Roof") or rname.contains("Tile"):
							chosen = roof_mat
						elif rname.contains("Stone") or rname.contains("Granite"):
							chosen = stone_mat
					if chosen != null:
						dup_mesh.surface_set_material(s, chosen)
				mi.mesh = dup_mesh
	for c: Node in node.get_children():
		_strip_and_replace_mesh_mats(c, all_mat, mat_kw, mat_cache, wood_mat, iron_mat, brick_mat, roof_mat, stone_mat, strip_kw)


func _add_box_collider(parent: Node, col_name: String, pos: Vector3, size: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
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


func _add_cylinder_collider(parent: Node, col_name: String, pos: Vector3, radius: float, height: float) -> StaticBody3D:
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


func _add_environment_and_lights(root: Node3D) -> void:
	var lighting := Node3D.new()
	lighting.name = "Lighting"
	root.add_child(lighting)

	# 1. 暖金晨曦 + 绝壁云海 SkyShader + 电影感冷暖反差 WorldEnvironment
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky_mat.set_shader_parameter("zenith_color", Color(0.16, 0.38, 0.62))
	sky_mat.set_shader_parameter("mid_sky_color", Color(0.40, 0.61, 0.78))
	sky_mat.set_shader_parameter("horizon_color", Color(0.84, 0.83, 0.77))
	sky_mat.set_shader_parameter("ground_color", Color(0.56, 0.65, 0.74))
	sky_mat.set_shader_parameter("sun_dir", Vector3(-0.62, 0.50, 0.60))
	sky_mat.set_shader_parameter("sun_glow_color", Color(0.98, 0.84, 0.64))
	sky.sky_material = sky_mat
	env.sky = sky

	# 360° 清透冷青天光补光：抬升朝南背光面（东侧土坡、矮墙、门楼暗部）可读性，与暖金斜阳保持冷暖层次
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.56, 0.74, 0.92, 1.0)
	env.ambient_light_sky_contribution = 0.78
	env.ambient_light_energy = 1.18

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	env.tonemap_white = 7.2

	env.ssr_enabled = false

	# 精调 SSAO 保持道具稳稳贴地，同时不过度压黑阴影角
	env.ssao_enabled = true
	env.ssao_radius = 0.72
	env.ssao_intensity = 1.35
	env.ssao_power = 1.60
	env.ssao_detail = 0.70
	env.ssao_horizon = 0.08
	env.ssao_light_affect = 0.15

	env.ssil_enabled = true
	env.ssil_radius = 2.8
	env.ssil_intensity = 0.58

	# 远景空气透视雾（降低前向散射各向异性 0.68 -> 0.42，避免朝南逆光过曝成惨白一片）
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0040
	env.volumetric_fog_albedo = Color(0.80, 0.85, 0.89, 1.0)
	env.volumetric_fog_emission = Color(0.28, 0.34, 0.40, 1.0)
	env.volumetric_fog_emission_energy = 0.18
	env.volumetric_fog_gi_inject = 0.62
	env.volumetric_fog_anisotropy = 0.42
	env.volumetric_fog_length = 148.0
	env.volumetric_fog_detail_spread = 2.4
	env.volumetric_fog_sky_affect = 0.12

	# 收紧 Glow 避免暖云或受光砖墙过曝死白
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_strength = 0.48
	env.glow_bloom = 0.015
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.80
	env.glow_hdr_scale = 1.8

	world_env.environment = env
	lighting.add_child(world_env)

	# 2. 清透暖金晨曦斜阳（略抬仰角 24°->30° 柔化逆光长影，保持朝北正面暖金受光观感）
	var sun := DirectionalLight3D.new()
	sun.name = "SunDirectionalLight"
	sun.rotation_degrees = Vector3(-30.0, -46.0, 0.0)
	sun.light_color = Color(1.0, 0.87, 0.66, 1.0)
	sun.light_energy = 2.55
	sun.shadow_enabled = true
	sun.shadow_blur = 3.4
	sun.shadow_opacity = 0.86
	sun.shadow_bias = 0.025
	sun.shadow_normal_bias = 1.25
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 54.0
	sun.directional_shadow_split_1 = 0.09
	sun.directional_shadow_split_2 = 0.24
	sun.directional_shadow_split_3 = 0.52
	sun.directional_shadow_blend_splits = true
	lighting.add_child(sun)

	# 反方向无阴影清透冷青天光反弹辅光（0.40 -> 0.72，柔和照亮朝南背光面的东土坡/矮墙/门楼细节）
	var sky_fill := DirectionalLight3D.new()
	sky_fill.name = "SkyBounceFill"
	sky_fill.rotation_degrees = Vector3(-28.0, 134.0, 0.0)
	sky_fill.light_color = Color(0.58, 0.76, 0.94, 1.0)
	sky_fill.light_energy = 0.72
	sky_fill.shadow_enabled = false
	lighting.add_child(sky_fill)

	# 3. 西侧炭火盆暖光（同步迁至兵器棚北侧外角 (-4.55, 1.32, -3.15)，作区域边界照明锚点）
	var brazier_l := OmniLight3D.new()
	brazier_l.name = "BrazierLight"
	brazier_l.position = Vector3(-4.55, 1.32, -3.15)
	brazier_l.light_color = Color(1.0, 0.58, 0.22, 1.0)
	brazier_l.light_energy = 1.15
	brazier_l.omni_range = 5.5
	brazier_l.omni_attenuation = 1.60
	brazier_l.shadow_enabled = false
	lighting.add_child(brazier_l)

	# 东侧石灯笼（同步迁至石碑侧前方 (3.85, 1.98, -3.85)，日间保持关闭）
	var east_l := OmniLight3D.new()
	east_l.name = "EastLanternLight"
	east_l.position = Vector3(3.85, 1.98, -3.85)
	east_l.light_color = Color(1.0, 0.72, 0.38, 1.0)
	east_l.light_energy = 0.0
	east_l.visible = false
	east_l.omni_range = 2.2
	east_l.omni_attenuation = 1.80
	east_l.shadow_enabled = false
	lighting.add_child(east_l)

	# 东南演武场门楼双提灯（随门楼并排移至圆环边缘，日间保持熄灭）
	var arch_l1 := OmniLight3D.new()
	arch_l1.name = "ArchLanternLightLeft"
	arch_l1.position = Vector3(7.45, 2.28, 1.82)
	arch_l1.light_color = Color(1.0, 0.72, 0.38, 1.0)
	arch_l1.light_energy = 0.0
	arch_l1.visible = false
	arch_l1.omni_range = 2.5
	arch_l1.omni_attenuation = 1.80
	arch_l1.shadow_enabled = false
	lighting.add_child(arch_l1)

	var arch_l2 := OmniLight3D.new()
	arch_l2.name = "ArchLanternLightRight"
	arch_l2.position = Vector3(6.48, 2.28, 4.24)
	arch_l2.light_color = Color(1.0, 0.72, 0.38, 1.0)
	arch_l2.light_energy = 0.0
	arch_l2.visible = false
	arch_l2.omni_range = 2.5
	arch_l2.omni_attenuation = 1.80
	arch_l2.shadow_enabled = false
	lighting.add_child(arch_l2)

	# 北侧传送门青蓝色局部补光（克制照亮内侧石柱与最上方两级踏步）
	var rift_l := OmniLight3D.new()
	rift_l.name = "PortalRiftLight"
	rift_l.position = Vector3(0.0, 3.15, -10.45)
	rift_l.light_color = Color(0.32, 0.78, 1.0, 1.0)
	rift_l.light_energy = 1.85
	rift_l.omni_range = 7.2
	rift_l.omni_attenuation = 1.25
	rift_l.shadow_enabled = false
	lighting.add_child(rift_l)

	# 北门后方深渊云雾（日间浅天青灰白椭球雾，拉开远山层次且无接缝）
	var canyon_fog := FogVolume.new()
	canyon_fog.name = "NorthCanyonBrightMist"
	canyon_fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	canyon_fog.position = Vector3(0.0, -3.5, -46.0)
	canyon_fog.size = Vector3(120.0, 24.0, 62.0)
	var fog_mat := FogMaterial.new()
	fog_mat.density = 0.018
	fog_mat.albedo = Color(0.80, 0.86, 0.89, 1.0)
	fog_mat.emission = Color(0.32, 0.39, 0.44, 1.0)
	fog_mat.edge_fade = 0.85
	canyon_fog.material = fog_mat
	lighting.add_child(canyon_fog)

	var abyss_cloud := FogVolume.new()
	abyss_cloud.name = "AbyssCloudSea"
	abyss_cloud.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	abyss_cloud.position = Vector3(0.0, -8.5, 0.0)
	abyss_cloud.size = Vector3(220.0, 18.0, 220.0)
	var cloud_mat := FogMaterial.new()
	cloud_mat.density = 0.045
	cloud_mat.albedo = Color(0.80, 0.86, 0.90, 1.0)
	cloud_mat.emission = Color(0.28, 0.35, 0.42, 1.0)
	cloud_mat.edge_fade = 0.65
	abyss_cloud.material = cloud_mat
	lighting.add_child(abyss_cloud)

	# 南侧上山石阶尽头拐弯处的柔和山雾团（自然吞没石阶远端，柔化空气墙边界）
	var south_stairs_mist := FogVolume.new()
	south_stairs_mist.name = "SouthStairsMist"
	south_stairs_mist.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	south_stairs_mist.position = Vector3(1.6, -2.0, 21.5)
	south_stairs_mist.size = Vector3(36.0, 12.5, 24.0)
	var s_mist_mat := FogMaterial.new()
	s_mist_mat.density = 0.042
	s_mist_mat.albedo = Color(0.78, 0.84, 0.88, 1.0)
	s_mist_mat.emission = Color(0.28, 0.35, 0.41, 1.0)
	s_mist_mat.edge_fade = 0.72
	south_stairs_mist.material = s_mist_mat
	lighting.add_child(south_stairs_mist)

	# 南侧远景山谷空气雾（与新增南侧远山剪影柔和融合）
	var south_valley_mist := FogVolume.new()
	south_valley_mist.name = "SouthValleyMist"
	south_valley_mist.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	south_valley_mist.position = Vector3(0.0, -4.2, 50.0)
	south_valley_mist.size = Vector3(150.0, 26.0, 72.0)
	var sv_mat := FogMaterial.new()
	sv_mat.density = 0.018
	sv_mat.albedo = Color(0.78, 0.84, 0.88, 1.0)
	sv_mat.emission = Color(0.26, 0.33, 0.39, 1.0)
	sv_mat.edge_fade = 0.82
	south_valley_mist.material = sv_mat
	lighting.add_child(south_valley_mist)

	# 360° 环绕悬崖下方双层低速流动云海平面（北、南、东、西全覆盖，彻底消除悬空圆盘穿帮）
	_add_cloud_sea_layers(lighting)


func _add_cloud_sea_layers(parent: Node3D) -> void:
	# 居中环绕庭院 360°（中庭中心自动镂空淡出），压实逆光亮度呈淡青云岚质感
	var layer_specs: Array[Array] = [
		["CloudSeaUpper", Vector3(0.0, -2.1, 0.0), Vector2(300.0, 300.0), 0.76, 0.013, 0.024, 14.5, 8.5],
		["CloudSeaLower", Vector3(4.0, -5.2, 0.0), Vector2(340.0, 340.0), 0.90, 0.009, 0.018, 11.5, 7.5],
	]
	for spec: Array in layer_specs:
		var mi := MeshInstance3D.new()
		mi.name = String(spec[0])
		var pm := PlaneMesh.new()
		pm.size = spec[2] as Vector2
		pm.subdivide_width = 4
		pm.subdivide_depth = 4
		mi.mesh = pm
		mi.position = spec[1] as Vector3
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cmat := ShaderMaterial.new()
		cmat.shader = CLOUD_SEA_SHADER
		cmat.set_shader_parameter("cloud_deep", Color(0.54, 0.66, 0.76))
		cmat.set_shader_parameter("cloud_crest", Color(0.88, 0.90, 0.89))
		cmat.set_shader_parameter("cloud_opacity", float(spec[3]))
		cmat.set_shader_parameter("drift_speed", float(spec[4]))
		cmat.set_shader_parameter("noise_scale", float(spec[5]))
		cmat.set_shader_parameter("inner_clear_radius", float(spec[6]))
		cmat.set_shader_parameter("inner_fade_width", float(spec[7]))
		mi.material_override = cmat
		parent.add_child(mi)


func _add_irregular_courtyard_ground(root: Node3D) -> void:
	var ground_grp := Node3D.new()
	ground_grp.name = "Ground"
	root.add_child(ground_grp)

	# 1. 不规则多边形/圆弧青石坪（单块缩放 0.78 恢复 0.5~0.8m 真实人体比例，全部冷青灰雨湿着色）
	var tile_scale := Vector3(0.78, 1.0, 0.78)
	var step: float = 3.06
	# 精确静态坐标表（去掉四面死角，贴合图 1 不规则悬崖石坪轮廓）
	var tile_coords: Array[Vector2i] = [
		Vector2i(-2, -1), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
		Vector2i(-2,  0), Vector2i(-1,  0), Vector2i(0,  0), Vector2i(1,  0), Vector2i(2, 0),
		Vector2i(-2,  1), Vector2i(-1,  1), Vector2i(0,  1), Vector2i(1,  1), Vector2i(2, 1),
		Vector2i(-1,  2), Vector2i(0,  2),  Vector2i(1,  2),
		Vector2i(0,  -2), Vector2i(-1, -2), Vector2i(1, -2),
	]
	for idx: int in range(tile_coords.size()):
		var tc: Vector2i = tile_coords[idx]
		var rot_y: float = float(((tc.x * 3 + tc.y * 5) & 3)) * 90.0
		var tile_inst: Node3D = _add_instance(
			ground_grp,
			MESH_FLAGSTONE,
			"Flagstone_%d" % idx,
			Vector3(float(tc.x) * step, -0.145, float(tc.y) * step),
			Vector3(0.0, rot_y, 0.0),
			tile_scale
		)
		_override_surface_by_keyword(tile_inst, "Flagstone", _mat_wet_flagstone)
		_override_surface_by_keyword(tile_inst, "SeamSoil", _mat_seam_soil)

	# 中庭实体平坦连续碰撞地面（宽 20.5m 覆盖 R=9.05m 全圆围墙内地面，南至 +8.95 精确衔接南侧下山石阶顶端）
	_add_box_collider(ground_grp, "CourtyardFloorCollider", Vector3(-0.2, -0.5, -0.125), Vector3(20.5, 1.0, 18.15))

	# 1b. 中庭青石板旧石/浅苔垫层（顶面半径 9.2m，外边缘齐平圆形围墙底座）
	var underfill := MeshInstance3D.new()
	underfill.name = "FlagstoneUnderfill"
	var uf_cyl := CylinderMesh.new()
	uf_cyl.top_radius = 9.2
	uf_cyl.bottom_radius = 9.4
	uf_cyl.height = 0.06
	uf_cyl.radial_segments = 24
	underfill.mesh = uf_cyl
	underfill.material_override = _mat_seam_soil
	underfill.position = Vector3(-0.2, -0.072, 0.35)
	ground_grp.add_child(underfill)

	# 2. 不规则暗青苔草石土基床（与石台同心对齐，托住外缘围墙绝不悬空）
	var earth_base := MeshInstance3D.new()
	earth_base.name = "CliffSoilBase"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 9.15
	cyl.bottom_radius = 10.6
	cyl.height = 5.5
	cyl.radial_segments = 24
	earth_base.mesh = cyl
	earth_base.material_override = _mat_moss_terrace
	earth_base.position = Vector3(-0.2, -2.95, 0.15)
	ground_grp.add_child(earth_base)

	# 3. 清理中庭散乱斜放的游离路沿条石（仅保留紧贴墙脚与土坡边的低矮贴地收边石，无碰撞防绊脚）
	var curbs := Node3D.new()
	curbs.name = "StoneCurbs"
	ground_grp.add_child(curbs)
	var curb_specs: Array[Array] = [
		[Vector3(-4.85, 0.015, -2.55), Vector3(0.26, 0.09, 1.45), Vector3(0.0, 8.0, 0.0)],
		[Vector3(4.15, 0.015, -1.35), Vector3(0.26, 0.09, 1.75), Vector3(0.0, -8.0, 0.0)],
	]
	for i: int in range(curb_specs.size()):
		var cs: Array = curb_specs[i]
		var cm := MeshInstance3D.new()
		cm.name = "CurbStone_%d" % i
		var bm := BoxMesh.new()
		bm.size = cs[1] as Vector3
		cm.mesh = bm
		cm.material_override = _mat_cold_stone
		cm.position = cs[0] as Vector3
		cm.rotation_degrees = cs[2] as Vector3
		curbs.add_child(cm)


func _add_north_portal_area(root: Node3D) -> void:
	var north := Node3D.new()
	north.name = "NorthPortalArea"
	root.add_child(north)

	# 1. 古石阶（三级高差：从中庭 Y=0.0 顺畅抬升至北侧高台 Y=+1.80m）
	var stairs_inst: Node3D = _add_instance(
		north,
		MESH_STAIRS,
		"NorthStoneStairs",
		Vector3(0.0, -0.02, -6.95),
		Vector3.ZERO,
		Vector3(1.0, 1.46, 1.18)
	)
	_override_surface_by_keyword(stairs_inst, "Tread", _mat_wet_flagstone)
	_override_surface_by_keyword(stairs_inst, "Granite", _mat_cold_stone)
	# 平滑斜坡碰撞体（精确解算顶面：南端 (-4.50, 0.00) 齐平中庭，北端 (-8.85, +1.80) 齐平高台，双向零卡顿）
	_add_box_collider(north, "StairsSmoothRampCollider", Vector3(0.0, 0.734, -6.744), Vector3(4.3, 0.36, 4.72), Vector3(22.5, 0.0, 0.0))
	_add_box_collider(north, "StairsCheekLeft", Vector3(-2.35, 1.1, -6.95), Vector3(0.45, 2.2, 4.5))
	_add_box_collider(north, "StairsCheekRight", Vector3(2.35, 1.1, -6.95), Vector3(0.45, 2.2, 4.5))

	# 2. 向深渊独立探出的北侧悬崖石台（大块风化青石砌面，移除左右无碰撞的突兀贴边方碎石）
	var plinth := MeshInstance3D.new()
	plinth.name = "NorthStonePlatform"
	var p_box := BoxMesh.new()
	p_box.size = Vector3(11.6, 4.8, 5.4)
	plinth.mesh = p_box
	plinth.material_override = _mat_platform_masonry
	plinth.position = Vector3(0.0, -0.60, -11.55)
	north.add_child(plinth)
	_add_box_collider(north, "NorthPlatformCollider", Vector3(0.0, -0.60, -11.55), Vector3(11.6, 4.8, 5.4))

	# 3. 视觉核心：北侧宏伟古遗址石牌坊（覆写雕石与微釉青瓦）
	var gate_inst: Node3D = _add_instance(north, MESH_PORTAL, "NorthPortalGate", Vector3(0.0, 1.80, -11.35), Vector3.ZERO)
	_override_surface_by_keyword(gate_inst, "Granite", _mat_portal_stone)
	_override_surface_by_keyword(gate_inst, "DarkStone", _mat_portal_stone)
	_override_surface_by_keyword(gate_inst, "Roof", _mat_roof_tile_glaze)

	_add_box_collider(north, "PortalPillarInnerLeft", Vector3(-1.95, 4.4, -11.35), Vector3(0.85, 5.2, 1.1))
	_add_box_collider(north, "PortalPillarInnerRight", Vector3(1.95, 4.4, -11.35), Vector3(0.85, 5.2, 1.1))
	_add_box_collider(north, "PortalSideLeft", Vector3(-3.6, 4.1, -11.35), Vector3(2.8, 4.6, 1.2))
	_add_box_collider(north, "PortalSideRight", Vector3(3.6, 4.1, -11.35), Vector3(2.8, 4.6, 1.2))
	_add_box_collider(north, "PortalBackBarrier", Vector3(0.0, 3.8, -12.6), Vector3(12.2, 4.8, 0.8))
	_add_box_collider(north, "NorthPlatformSideWest", Vector3(-5.65, 3.2, -10.8), Vector3(0.8, 4.8, 4.8))
	_add_box_collider(north, "NorthPlatformSideEast", Vector3(5.65, 3.2, -10.8), Vector3(0.8, 4.8, 4.8))

	# 4. 嵌入石牌坊内壁的深邃向内吸扯型月蓝传送门（强化门心明暗对比与融合度）
	var rift_mesh := MeshInstance3D.new()
	rift_mesh.name = "PortalRiftVFX"
	var quad := QuadMesh.new()
	quad.size = Vector2(3.35, 4.48)
	rift_mesh.mesh = quad
	rift_mesh.position = Vector3(0.0, 4.02, -11.38)
	var rift_mat := ShaderMaterial.new()
	rift_mat.shader = RIFT_SHADER
	rift_mat.set_shader_parameter("flow_tex", TEX_RIFT_FLOW)
	rift_mat.set_shader_parameter("noise_tex", TEX_RIFT_NOISE)
	rift_mat.set_shader_parameter("core_deep", Color(0.012, 0.045, 0.12))
	rift_mat.set_shader_parameter("mist_outer", Color(0.06, 0.28, 0.52))
	rift_mat.set_shader_parameter("mist_rim", Color(0.48, 0.88, 1.0))
	rift_mat.set_shader_parameter("emission_energy", 1.48)
	rift_mat.set_shader_parameter("overall_alpha", 0.94)
	rift_mesh.material_override = rift_mat
	rift_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	north.add_child(rift_mesh)


func _add_west_weapon_area(root: Node3D) -> void:
	var west := Node3D.new()
	west.name = "WestWeaponArea"
	root.add_child(west)

	# 1. 西侧挑檐雨棚：覆写柱础、微哑漆木与微釉青瓦
	var eave_pos := Vector3(-6.45, 0.0, -0.45)
	var eave_yaw: float = -68.0
	var eave_inst: Node3D = _add_instance(west, MESH_WEST_EAVE, "WestEaveShelter", eave_pos, Vector3(0.0, eave_yaw, 0.0))
	_override_surface_by_keyword(eave_inst, "StoneBase", _mat_cold_stone)
	_override_surface_by_keyword(eave_inst, "DarkWood", _mat_aged_wood)
	_override_surface_by_keyword(eave_inst, "Roof", _mat_roof_tile_glaze)
	# 空气墙已统一外扩至 R=9.05m 石台外缘围墙处，此处不再额外立多余空气墙，亭子与围墙保持净空不重叠

	# 2. 兵械架：居中摆正于挑檐两前柱开阔跨中、正面朝向中庭主轴，零木柱遮挡（同步碰撞体与兵器）
	var rack_pos := Vector3(-5.55, 0.0, 0.05)
	var rack_yaw: float = 104.0
	var rack_inst: Node3D = _add_instance(west, MESH_WEAPON_RACK, "WeaponRack", rack_pos, Vector3(0.0, rack_yaw, 0.0))
	_override_surface_by_keyword(rack_inst, "DarkWood", _mat_aged_wood)
	_override_surface_by_keyword(rack_inst, "Iron", _mat_forged_iron)
	# 兵器架碰撞向后与西侧平滑边界融合，正面留出清晰交互空间、背后无窄缝
	_add_box_collider(west, "WeaponRackCollider", rack_pos + Vector3(-0.22, 0.85, -0.05), Vector3(1.05, 1.7, 1.85), Vector3(0.0, 14.0, 0.0))

	# 水平陈列三把已有写实东方兵器（随兵器架同步位移与朝向）
	var wep_grp := Node3D.new()
	wep_grp.name = "DisplayWeapons"
	wep_grp.position = rack_pos
	wep_grp.rotation_degrees = Vector3(0.0, rack_yaw, 0.0)
	west.add_child(wep_grp)
	var wep_specs: Array[Array] = [
		[WEP_ZANBATO, "DisplayZanbato", Vector3(-0.72, 0.64, -0.15)],
		[WEP_LONG_BLADE, "DisplayLongBlade", Vector3(-0.62, 0.98, -0.15)],
		[WEP_RANGER_JIAN, "DisplayRangerJian", Vector3(-0.48, 1.30, -0.15)],
	]
	for spec: Array in wep_specs:
		var w_scene: PackedScene = spec[0] as PackedScene
		var w_inst: Node3D = w_scene.instantiate() as Node3D
		w_inst.name = String(spec[1])
		w_inst.position = spec[2] as Vector3
		w_inst.rotation_degrees = Vector3(0.0, 0.0, -90.0)
		wep_grp.add_child(w_inst)

	# 檐内极微弱暖橙反弹光（随兵器架同步更新位置）
	var rack_fill := OmniLight3D.new()
	rack_fill.name = "WestEaveRackFill"
	rack_fill.position = Vector3(-4.85, 1.65, 0.55)
	rack_fill.light_color = Color(1.0, 0.68, 0.34, 1.0)
	rack_fill.light_energy = 0.45
	rack_fill.omni_range = 4.2
	rack_fill.omni_attenuation = 1.60
	rack_fill.shadow_enabled = false
	west.add_child(rack_fill)

	# 3. 锻铁炭火盆：移出兵器棚入口，迁至兵器棚北侧外角 (-4.55, 0.0, -3.15)，稳坐青石板且同步碰撞体/火焰/点光
	var brazier_pos := Vector3(-4.55, 0.0, -3.15)
	var brazier_inst: Node3D = _add_instance(west, MESH_BRAZIER, "IronBrazier", brazier_pos, Vector3(0.0, 12.0, 0.0))
	_override_surface_by_keyword(brazier_inst, "Iron", _mat_forged_iron)
	# 火盆改用平滑圆柱碰撞体，主角贴身绕行顺滑不卡棱角
	_add_cylinder_collider(west, "IronBrazierCollider", brazier_pos + Vector3(0.0, 0.65, 0.0), 0.62, 1.3)
	_add_brazier_vfx(west, brazier_pos + Vector3(0.0, 0.78, 0.0))


func _add_brazier_vfx(parent: Node3D, pos: Vector3) -> void:
	var vfx_root := Node3D.new()
	vfx_root.name = "BrazierFireVFX"
	vfx_root.position = pos
	parent.add_child(vfx_root)

	var fire := GPUParticles3D.new()
	fire.name = "FirePlumes"
	fire.amount = 18
	fire.lifetime = 0.72
	fire.preprocess = 1.0
	var f_proc := ParticleProcessMaterial.new()
	f_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	f_proc.emission_sphere_radius = 0.20
	f_proc.direction = Vector3(0.0, 1.0, 0.0)
	f_proc.spread = 14.0
	f_proc.initial_velocity_min = 0.45
	f_proc.initial_velocity_max = 0.85
	f_proc.gravity = Vector3(0.08, 0.35, -0.05)
	f_proc.scale_min = 0.36
	f_proc.scale_max = 0.65
	f_proc.anim_speed_min = 1.0
	f_proc.anim_speed_max = 1.25
	var f_grad := GradientTexture1D.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1.0, 0.72, 0.26, 0.0), Color(1.0, 0.56, 0.14, 0.92), Color(0.85, 0.22, 0.04, 0.55), Color(0.35, 0.08, 0.02, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.65, 1.0])
	f_grad.gradient = g
	f_proc.color_ramp = f_grad
	fire.process_material = f_proc
	var f_quad := QuadMesh.new()
	f_quad.size = Vector2(0.54, 0.70)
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

	var smoke := GPUParticles3D.new()
	smoke.name = "FireSmoke"
	smoke.position = Vector3(0.0, 0.32, 0.0)
	smoke.amount = 10
	smoke.lifetime = 2.2
	smoke.preprocess = 1.5
	var s_proc := ParticleProcessMaterial.new()
	s_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	s_proc.emission_sphere_radius = 0.16
	s_proc.direction = Vector3(0.1, 1.0, -0.05)
	s_proc.spread = 18.0
	s_proc.initial_velocity_min = 0.35
	s_proc.initial_velocity_max = 0.65
	s_proc.gravity = Vector3(0.12, 0.08, 0.0)
	s_proc.scale_min = 0.45
	s_proc.scale_max = 1.0
	var s_grad := GradientTexture1D.new()
	var sg := Gradient.new()
	sg.colors = PackedColorArray([Color(0.24, 0.27, 0.32, 0.0), Color(0.24, 0.27, 0.32, 0.20), Color(0.18, 0.22, 0.28, 0.0)])
	sg.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	s_grad.gradient = sg
	s_proc.color_ramp = s_grad
	smoke.process_material = s_proc
	var s_quad := QuadMesh.new()
	s_quad.size = Vector2(0.72, 0.72)
	var s_mat := StandardMaterial3D.new()
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.vertex_color_use_as_albedo = true
	s_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	s_mat.albedo_texture = TEX_FIRE_SMOKE
	s_quad.material = s_mat
	smoke.draw_pass_1 = s_quad
	vfx_root.add_child(smoke)

	var sparks := GPUParticles3D.new()
	sparks.name = "FireSparks"
	sparks.amount = 14
	sparks.lifetime = 1.6
	sparks.preprocess = 1.0
	var sp_proc := ParticleProcessMaterial.new()
	sp_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sp_proc.emission_sphere_radius = 0.24
	sp_proc.direction = Vector3(0.12, 1.0, -0.05)
	sp_proc.spread = 28.0
	sp_proc.initial_velocity_min = 0.65
	sp_proc.initial_velocity_max = 1.35
	sp_proc.gravity = Vector3(0.15, 0.25, -0.08)
	sp_proc.scale_min = 0.05
	sp_proc.scale_max = 0.11
	sp_proc.color = Color(1.0, 0.62, 0.20, 0.95)
	sparks.process_material = sp_proc
	var sp_quad := QuadMesh.new()
	sp_quad.size = Vector2(0.18, 0.18)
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


func _add_east_stele_and_pine(root: Node3D) -> void:
	var east := Node3D.new()
	east.name = "EastSteleAndPineArea"
	root.add_child(east)

	# 1. 东侧藏武碑抬高青苔岩台（底座下压嵌入石板地面消除底缝漏光，顶面保持 +0.605m 不动松树）
	var terrace1 := MeshInstance3D.new()
	terrace1.name = "EastMossRockTerrace"
	var cyl1 := CylinderMesh.new()
	cyl1.top_radius = 2.75
	cyl1.bottom_radius = 3.40
	cyl1.height = 1.38
	cyl1.radial_segments = 11
	terrace1.mesh = cyl1
	terrace1.material_override = _mat_moss_terrace
	terrace1.position = Vector3(5.35, -0.085, -3.45)
	east.add_child(terrace1)
	# 东侧土坡改用平滑圆柱碰撞体（与圆柱外形一致，消除方角卡人死角）
	_add_cylinder_collider(east, "EastTerraceCollider", Vector3(5.35, 0.65, -3.45), 2.95, 1.6)

	# 岩台后上方托起苍劲古松的崖石基座（外移至围墙外侧悬崖边，绝不与 R=9.05m 围墙重叠穿模）
	var pine_mound := MeshInstance3D.new()
	pine_mound.name = "PineCliffMound"
	var cyl2 := CylinderMesh.new()
	cyl2.top_radius = 2.15
	cyl2.bottom_radius = 2.85
	cyl2.height = 2.2
	cyl2.radial_segments = 10
	pine_mound.mesh = cyl2
	pine_mound.material_override = _mat_moss_terrace
	pine_mound.position = Vector3(8.55, 0.25, -5.85)
	east.add_child(pine_mound)

	# 2. 藏武剑痕古石碑（立于 +0.60m 岩台，覆写冷青灰风化古石，彻底去红棕花斑！）
	var stele_pos := Vector3(5.65, 0.60, -3.65)
	var stele_inst: Node3D = _add_instance(east, MESH_STELE, "SwordStele", stele_pos, Vector3(0.0, -48.0, 0.0))
	_override_all_surfaces(stele_inst, _mat_cold_stone)
	_add_box_collider(east, "SwordSteleCollider", stele_pos + Vector3(0.0, 1.5, 0.0), Vector3(1.2, 3.0, 1.8), Vector3(0.0, -48.0, 0.0))

	# 3. 东方雕刻石灯笼：移至石碑侧前方（靠北台阶斜前角），彻底露出石碑正面形成“碑主灯辅”构图（同步碰撞体）
	var lantern_pos := Vector3(3.85, 0.60, -3.85)
	var l_inst: Node3D = _add_instance(east, MESH_STONE_LANTERN, "EastStoneLantern", lantern_pos, Vector3(0.0, -32.0, 0.0))
	_override_surface_by_keyword(l_inst, "Granite", _mat_cold_stone)
	_override_surface_by_keyword(l_inst, "Core", _mat_lantern_day_paper)
	_add_cylinder_collider(east, "EastStoneLanternCollider", lantern_pos + Vector3(0.0, 1.1, 0.0), 0.55, 2.2)

	# 4. 3A 面片苍劲悬崖古松（稳固植入围墙外侧岩台，盘曲松枝优雅探向院内上空，与围墙零重叠）
	var pine_anchor := Node3D.new()
	pine_anchor.name = "PineTreeAnchor"
	pine_anchor.position = Vector3(8.05, 1.15, -5.65)
	pine_anchor.rotation_degrees = Vector3(0.0, -14.0, 0.0)
	east.add_child(pine_anchor)

	var pine_inst: Node3D = _add_instance(
		pine_anchor,
		MESH_CLIFF_PINE,
		"HeroCliffPine",
		Vector3.ZERO,
		Vector3.ZERO,
		Vector3(0.84, 0.84, 0.84)
	)
	_override_surface_by_keyword(pine_inst, "Foliage", _mat_pine_cards)


const RING_CENTER: Vector2 = Vector2(-0.2, 0.35)
const RING_RADIUS: float = 9.05
const ARCH_ANGLE_DEG: float = 20.0


func _ring_pos(angle_deg: float, radius_offset: float = 0.0, y: float = 0.0) -> Vector3:
	var rad: float = deg_to_rad(angle_deg)
	var r: float = RING_RADIUS + radius_offset
	return Vector3(RING_CENTER.x + cos(rad) * r, y, RING_CENTER.y + sin(rad) * r)


func _ring_tangent_yaw_deg(angle_deg: float) -> float:
	# 令模型本地 +X 沿圆切线方向，本地 +Z 垂直指向圆心，本地 -Z 指向圆外
	return -angle_deg - 90.0


func _add_se_training_archway(root: Node3D) -> void:
	var se := Node3D.new()
	se.name = "SouthEastArchwayArea"
	root.add_child(se)

	# 1. 东南演武场侧门：与圆形围墙严格共环并排（圆心 (0, 0.2), 半径 7.85m, 方位角 +22°）
	var arch_pos: Vector3 = _ring_pos(ARCH_ANGLE_DEG, 0.0, 0.0)
	var arch_yaw: float = _ring_tangent_yaw_deg(ARCH_ANGLE_DEG)
	var rad: float = deg_to_rad(ARCH_ANGLE_DEG)
	var out_dir := Vector3(cos(rad), 0.0, sin(rad))
	var tan_dir := Vector3(-sin(rad), 0.0, cos(rad))

	var arch_inst: Node3D = _add_instance(se, MESH_ARCHWAY, "TrainingArchway", arch_pos, Vector3(0.0, arch_yaw, 0.0))
	_override_surface_by_keyword(arch_inst, "Stone", _mat_cold_stone)
	_override_surface_by_keyword(arch_inst, "DarkWood", _mat_aged_wood)
	_override_surface_by_keyword(arch_inst, "Roof", _mat_roof_tile_glaze)
	_override_surface_by_keyword(arch_inst, "Iron", _mat_forged_iron)

	# 门洞两侧砖垛碰撞体（净宽 2.24m 通道畅通，外缘与相邻围墙无缝咬合）
	_add_box_collider(se, "ArchPierNorth", arch_pos - tan_dir * 1.68 + Vector3(0.0, 1.8, 0.0), Vector3(1.15, 4.2, 1.15), Vector3(0.0, arch_yaw, 0.0))
	_add_box_collider(se, "ArchPierSouth", arch_pos + tan_dir * 1.68 + Vector3(0.0, 1.8, 0.0), Vector3(1.15, 4.2, 1.15), Vector3(0.0, arch_yaw, 0.0))

	# 双盏檐下提灯（紧贴门楼内侧两侧挂点）
	var hl_n: Node3D = _add_instance(se, MESH_HANG_LANTERN, "ArchLanternNorth", arch_pos - tan_dir * 1.32 - out_dir * 0.45 + Vector3(0.0, 2.05, 0.0), Vector3.ZERO)
	_override_surface_by_keyword(hl_n, "Paper", _mat_lantern_day_paper)
	var hl_s: Node3D = _add_instance(se, MESH_HANG_LANTERN, "ArchLanternSouth", arch_pos + tan_dir * 1.32 - out_dir * 0.45 + Vector3(0.0, 2.05, 0.0), Vector3.ZERO)
	_override_surface_by_keyword(hl_s, "Paper", _mat_lantern_day_paper)

	# 2. 门外延伸青石平台、多段向下夜雾石阶与远景山石剪影（沿门洞外法线自然向外延展）
	var outer_walk: Node3D = _add_instance(se, MESH_FLAGSTONE, "ArchOuterWalkway", arch_pos + out_dir * 2.05 + Vector3(0.0, -0.15, 0.0), Vector3(0.0, arch_yaw, 0.0), Vector3(0.78, 1.0, 0.78))
	_override_surface_by_keyword(outer_walk, "Flagstone", _mat_wet_flagstone)

	var outer_stairs: Node3D = _add_instance(se, MESH_STAIRS, "ArchOuterDescentStairs", arch_pos + out_dir * 4.55 + Vector3(0.0, -1.15, 0.0), Vector3(0.0, arch_yaw + 180.0, 0.0), Vector3(0.85, 1.0, 1.0))
	_override_surface_by_keyword(outer_stairs, "Tread", _mat_wet_flagstone)
	_override_surface_by_keyword(outer_stairs, "Granite", _mat_cold_stone)

	var outer_landing: Node3D = _add_instance(se, MESH_FLAGSTONE, "ArchOuterMidLanding", arch_pos + out_dir * 7.25 + Vector3(0.0, -1.65, 0.0), Vector3(0.0, arch_yaw, 0.0), Vector3(0.72, 1.0, 0.72))
	_override_surface_by_keyword(outer_landing, "Flagstone", _mat_wet_flagstone)

	var east_door_rocks: Array[Array] = [
		[MESH_ROCK_LARGE, "ArchOuterRock_Near", arch_pos + out_dir * 9.5 + tan_dir * 1.8 + Vector3(0.0, -2.2, 0.0), Vector3(0.0, -32.0, 0.0), Vector3(1.8, 2.1, 1.6)],
		[MESH_CLIFF_ROCKS, "ArchOuterFarMtn_1", Vector3(26.0, -8.5, -3.5), Vector3(0.0, -72.0, 0.0), Vector3(2.2, 2.4, 2.0)],
		[MESH_CLIFF_ROCKS, "ArchOuterFarMtn_2", Vector3(38.0, -12.0, -12.5), Vector3(0.0, -45.0, 0.0), Vector3(3.0, 3.2, 2.6)],
	]
	for edr: Array in east_door_rocks:
		var eri: Node3D = _add_instance(se, edr[0] as PackedScene, String(edr[1]), edr[2] as Vector3, edr[3] as Vector3, edr[4] as Vector3)
		_override_all_surfaces(eri, _mat_distant_mountain if String(edr[1]).contains("FarMtn") else _mat_cold_stone)

	# 门外平台地面与三面护栏碰撞体（紧随新门位对齐，防止走过门洞后掉崖）
	_add_box_collider(se, "ArchOuterFloorCol", arch_pos + out_dir * 1.85 + Vector3(0.0, -0.5, 0.0), Vector3(4.6, 1.0, 4.4), Vector3(0.0, arch_yaw, 0.0))
	_add_box_collider(se, "ArchOuterEndBarrier", arch_pos + out_dir * 2.55 + Vector3(0.0, 1.8, 0.0), Vector3(4.8, 4.2, 0.8), Vector3(0.0, arch_yaw, 0.0))
	_add_box_collider(se, "ArchOuterSideNorth", arch_pos + out_dir * 1.35 - tan_dir * 2.15 + Vector3(0.0, 1.8, 0.0), Vector3(0.8, 4.2, 3.8), Vector3(0.0, arch_yaw, 0.0))
	_add_box_collider(se, "ArchOuterSideSouth", arch_pos + out_dir * 1.35 + tan_dir * 2.15 + Vector3(0.0, 1.8, 0.0), Vector3(0.8, 4.2, 3.8), Vector3(0.0, arch_yaw, 0.0))

	# 3. 演武场交互触发区（精确对齐新演武门洞，保留双向传送）
	var inter := Node3D.new()
	inter.name = "Interactions"
	root.add_child(inter)

	var trigger := Area3D.new()
	trigger.name = "TrainingArenaTrigger"
	trigger.position = arch_pos - out_dir * 0.45 + Vector3(0.0, 1.2, 0.0)
	trigger.rotation_degrees = Vector3(0.0, arch_yaw, 0.0)
	trigger.collision_layer = 0
	trigger.collision_mask = 2
	trigger.monitoring = true
	var t_cs := CollisionShape3D.new()
	t_cs.name = "TriggerShape"
	var t_box := BoxShape3D.new()
	t_box.size = Vector3(3.2, 2.6, 3.2)
	t_cs.shape = t_box
	trigger.add_child(t_cs)
	inter.add_child(trigger)


func _add_curved_walls_and_cliffs(root: Node3D) -> void:
	var bounds := Node3D.new()
	bounds.name = "WallsAndCliffs"
	root.add_child(bounds)

	# 1. 沿圆形石台最外边缘连续围成一圈青瓦院墙（圆心 (-0.2, 0.35), 半径 9.05m，不挡亭子与松树）：
	#    - 正北留出北石阶/秘境牌坊路口：[-105°, -73°]
	#    - 东南偏东与训练场门楼严格并排：[+6°, +34°]（门中心 +20°）
	#    - 正南留出上山石阶来路路口：[+76°, +104°]（两端精准衔接南石阶左右石墩）
	#    - 空气墙碰撞体严格按每一段围墙的位置、朝向与长度一一同步生成，所见即所得、零漏缝！
	var arc_spans: Array[Dictionary] = [
		# 西侧长弧矮墙：从南石阶西侧石墩 (+104°) 经正西 (180°) 至北石阶西侧 (+255° == -105°)，共 151°，分 7 段
		{"prefix": "WallArcWest", "start_deg": 104.0, "end_deg": 255.0, "segments": 7, "y_scale": 0.44},
		# 东北弧矮墙：从北石阶东侧 (-73°) 至训练场门北侧 (+6°)，共 79°，分 4 段
		{"prefix": "WallArcNE", "start_deg": -73.0, "end_deg": 6.0, "segments": 4, "y_scale": 0.44},
		# 东南弧矮墙：从训练场门南侧 (+34°) 至南石阶东侧石墩 (+76°)，共 42°，分 2 段
		{"prefix": "WallArcSE", "start_deg": 34.0, "end_deg": 76.0, "segments": 2, "y_scale": 0.44},
	]
	for span: Dictionary in arc_spans:
		var prefix: String = String(span["prefix"])
		var start_deg: float = float(span["start_deg"])
		var end_deg: float = float(span["end_deg"])
		var seg_count: int = int(span["segments"])
		var y_scl: float = float(span["y_scale"])
		var step_deg: float = (end_deg - start_deg) / float(seg_count)
		var chord_len: float = 2.0 * RING_RADIUS * sin(deg_to_rad(absf(step_deg) * 0.5))
		# 墙体模型原长 4.0m，略加 0.24m 重叠确保转角咬合无黑缝
		var x_scl: float = (chord_len + 0.24) / 4.0
		for i: int in range(seg_count):
			var mid_deg: float = start_deg + (float(i) + 0.5) * step_deg
			var w_pos: Vector3 = _ring_pos(mid_deg, 0.0, -0.04)
			var w_yaw: float = _ring_tangent_yaw_deg(mid_deg)
			var wi: Node3D = _add_instance(bounds, MESH_WALL, "%s_%d" % [prefix, i], w_pos, Vector3(0.0, w_yaw, 0.0), Vector3(x_scl, y_scl, 1.0))
			_override_surface_by_keyword(wi, "Plaster", _mat_wall_brick)
			_override_surface_by_keyword(wi, "Brick", _mat_wall_brick)
			_override_surface_by_keyword(wi, "StoneBase", _mat_cold_stone)
			# 去掉顶部瓦片，改为齐腰古石砖矮墙 + 平整青石压顶
			wi.set_meta("strip_kw", PackedStringArray(["Roof", "Tile"]))

			var cap := MeshInstance3D.new()
			cap.name = "%s_Cap_%d" % [prefix, i]
			var cap_box := BoxMesh.new()
			cap_box.size = Vector3(chord_len + 0.28, 0.09, 0.54)
			cap.mesh = cap_box
			cap.material_override = _mat_cold_stone
			cap.position = _ring_pos(mid_deg, 0.0, 0.90)
			cap.rotation_degrees = Vector3(0.0, w_yaw, 0.0)
			bounds.add_child(cap)

			# 空气墙严格沿着围墙范围同步生成（高 4.4m，厚 0.85m，相邻段轻微重叠防止钻缝）
			var col_pos: Vector3 = _ring_pos(mid_deg, -0.08, 1.9)
			_add_box_collider(bounds, "%s_Col_%d" % [prefix, i], col_pos, Vector3(chord_len + 0.45, 4.4, 0.85), Vector3(0.0, w_yaw, 0.0))

	# 北石阶颊墙与北墙端头短衔接碰撞，防止从石阶外侧斜挤出界
	_add_box_collider(bounds, "NorthStairWallBridgeW", Vector3(-2.55, 1.9, -8.45), Vector3(1.1, 4.4, 1.8), Vector3(0.0, 12.0, 0.0))
	_add_box_collider(bounds, "NorthStairWallBridgeE", Vector3(2.55, 1.9, -8.45), Vector3(1.1, 4.4, 1.8), Vector3(0.0, -12.0, 0.0))
	# 南石阶护栏与南墙端头短衔接碰撞，紧贴石墩收口防掉落
	_add_box_collider(bounds, "SouthStairWallBridgeW", Vector3(-2.45, 1.9, 9.05), Vector3(1.1, 4.4, 1.6), Vector3(0.0, -10.0, 0.0))
	_add_box_collider(bounds, "SouthStairWallBridgeE", Vector3(2.00, 1.9, 9.05), Vector3(1.1, 4.4, 1.6), Vector3(0.0, 10.0, 0.0))

	# 2. 近中景左右两侧悬崖夹道（北门正后方完全敞开，绝不堵门！）
	var near_cliffs: Array[Array] = [
		# 西侧雄伟高崖（对标图 1 & 图 2 左侧高山压迫感）
		["CliffWestHigh", Vector3(-13.8, -1.5, -5.5), Vector3(0.0, 72.0, 0.0), Vector3(1.55, 2.05, 1.45)],
		["CliffNorthWestFlank", Vector3(-14.5, -2.5, -16.5), Vector3(0.0, 32.0, 0.0), Vector3(1.45, 1.75, 1.40)],
		# 东侧远外悬崖（底座下探没入云海，消除 scene_05 右下角远山底部悬空）
		["CliffEastOuterHigh", Vector3(18.5, -6.5, -14.5), Vector3(0.0, -45.0, 0.0), Vector3(1.65, 2.65, 1.55)],
		# 悬崖底座碎岩收边
		["CliffUnderNorth", Vector3(0.0, -8.5, -13.5), Vector3(0.0, 12.0, 0.0), Vector3(1.25, 1.05, 1.15)],
	]
	for nc: Array in near_cliffs:
		var ci: Node3D = _add_instance(bounds, MESH_CLIFF_ROCKS, String(nc[0]), nc[1] as Vector3, nc[2] as Vector3, nc[3] as Vector3)
		_override_all_surfaces(ci, _mat_near_cliff)

	# 3. 北门正后方 55m ~ 135m 错落 3 层低对比度冷蓝剪影远山（消除白斑噪点，融入亮冷银夜雾！）
	var far_mountains: Array[Array] = [
		# 第一层远山（~58m，左右分列留出中轴云海峡谷）
		["FarMtn_L1", Vector3(-28.0, -10.0, -56.0), Vector3(0.0, 28.0, 0.0), Vector3(3.2, 3.6, 2.8)],
		["FarMtn_R1", Vector3(32.0, -11.0, -62.0), Vector3(0.0, -35.0, 0.0), Vector3(3.4, 3.8, 3.0)],
		# 第二层远山（~88m，微露于北门薄雾与古松间隙）
		["FarMtn_C2", Vector3(-6.0, -14.0, -86.0), Vector3(0.0, 160.0, 0.0), Vector3(4.5, 4.2, 3.8)],
		["FarMtn_R2", Vector3(48.0, -15.0, -92.0), Vector3(0.0, -140.0, 0.0), Vector3(4.8, 4.8, 4.0)],
		# 第三层远景主峰（~125m，营造万里群山连绵层次）
		["FarMtn_L3", Vector3(-52.0, -18.0, -122.0), Vector3(0.0, 15.0, 0.0), Vector3(6.2, 5.8, 5.0)],
		["FarMtn_C3", Vector3(18.0, -18.0, -128.0), Vector3(0.0, -18.0, 0.0), Vector3(6.0, 5.4, 4.8)],
		# 南侧与西南/东南 360° 环视连贯远山剪影（消除朝南白纸悬空穿帮）
		["FarMtn_S1_SW", Vector3(-34.0, -12.0, 56.0), Vector3(0.0, 148.0, 0.0), Vector3(3.4, 3.6, 3.0)],
		["FarMtn_S1_SE", Vector3(32.0, -11.5, 54.0), Vector3(0.0, -135.0, 0.0), Vector3(3.3, 3.5, 2.9)],
		["FarMtn_S2_C", Vector3(-2.0, -14.5, 84.0), Vector3(0.0, 18.0, 0.0), Vector3(4.6, 4.2, 3.8)],
		["FarMtn_S2_E", Vector3(52.0, -15.0, 78.0), Vector3(0.0, -52.0, 0.0), Vector3(4.5, 4.3, 3.6)],
		["FarMtn_S2_W", Vector3(-58.0, -15.0, 72.0), Vector3(0.0, 62.0, 0.0), Vector3(4.8, 4.5, 3.8)],
		["FarMtn_S3_L", Vector3(-38.0, -18.0, 118.0), Vector3(0.0, 165.0, 0.0), Vector3(6.0, 5.4, 4.8)],
		["FarMtn_S3_R", Vector3(28.0, -18.0, 122.0), Vector3(0.0, -158.0, 0.0), Vector3(6.2, 5.6, 4.8)],
		["FarMtn_W_Mid", Vector3(-68.0, -13.0, 12.0), Vector3(0.0, 88.0, 0.0), Vector3(4.4, 4.6, 3.6)],
	]
	for fm: Array in far_mountains:
		var fi: Node3D = _add_instance(bounds, MESH_CLIFF_ROCKS, String(fm[0]), fm[1] as Vector3, fm[2] as Vector3, fm[3] as Vector3)
		_override_all_surfaces(fi, _mat_distant_mountain)

	# 4. 晨光斜阳微尘漂浮粒子（复用既有 spark_01.png，极克制暖金浮尘）
	var dust := GPUParticles3D.new()
	dust.name = "NightAmbientDust"
	dust.position = Vector3(0.0, 2.5, -0.5)
	dust.amount = 28
	dust.lifetime = 6.5
	dust.preprocess = 3.0
	var d_proc := ParticleProcessMaterial.new()
	d_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	d_proc.emission_box_extents = Vector3(8.5, 2.4, 8.5)
	d_proc.direction = Vector3(0.55, 0.12, -0.25)
	d_proc.spread = 38.0
	d_proc.initial_velocity_min = 0.12
	d_proc.initial_velocity_max = 0.28
	d_proc.gravity = Vector3(0.0, -0.015, 0.0)
	d_proc.scale_min = 0.018
	d_proc.scale_max = 0.042
	d_proc.color = Color(1.0, 0.94, 0.80, 0.26)
	dust.process_material = d_proc
	var d_quad := QuadMesh.new()
	d_quad.size = Vector2(0.14, 0.14)
	var d_mat := StandardMaterial3D.new()
	d_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	d_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d_mat.vertex_color_use_as_albedo = true
	d_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	d_mat.albedo_texture = TEX_SPARK
	d_quad.material = d_mat
	dust.draw_pass_1 = d_quad
	bounds.add_child(dust)

	# 5. 移除零星突兀小草丛，仅在远外侧路沿与墙脚保留 2 处低矮自然碎石收边（主轴完全干净）
	_add_edge_breakup_props(root, bounds)


func _add_edge_breakup_props(root: Node3D, parent: Node3D) -> void:
	var grp := Node3D.new()
	grp.name = "EdgeBreakupProps"
	parent.add_child(grp)

	var rubble_spots: Array[Array] = [
		["Rubble_EastTerrace", Vector3(3.65, -0.02, -4.35), Vector3(0.0, -64.0, 0.0), Vector3(0.45, 0.34, 0.45)],
		["Rubble_SEWall", Vector3(4.35, -0.02, 4.35), Vector3(0.0, 128.0, 0.0), Vector3(0.38, 0.28, 0.38)],
	]
	for rs: Array in rubble_spots:
		var ri: Node3D = _add_instance(grp, MESH_RUBBLE, String(rs[0]), rs[1] as Vector3, rs[2] as Vector3, rs[3] as Vector3)
		_override_all_surfaces(ri, _mat_cold_stone)


func _add_south_approach_path(root: Node3D) -> void:
	var south := Node3D.new()
	south.name = "SouthApproachArea"
	root.add_child(south)

	# 1. 南侧缺口衔接青石平台（无缝连接中庭与下山石阶）
	var entry_pad: Node3D = _add_instance(
		south, MESH_FLAGSTONE, "SouthEntryLanding",
		Vector3(-0.35, -0.145, 8.20), Vector3(0.0, 0.0, 0.0), Vector3(0.84, 1.0, 0.74)
	)
	_override_surface_by_keyword(entry_pad, "Flagstone", _mat_wet_flagstone)
	_override_surface_by_keyword(entry_pad, "SeamSoil", _mat_seam_soil)

	# 2. 上段风化石阶（高端朝北衔接中庭 Y=0.0，向南轻微折弯向下延展至 Y=-1.22）
	var stairs_1: Node3D = _add_instance(
		south, MESH_STAIRS, "SouthApproachStairs_1",
		Vector3(-0.25, -1.22, 10.85), Vector3(0.0, 6.0, 0.0), Vector3(0.95, 1.02, 1.06)
	)
	_override_surface_by_keyword(stairs_1, "Tread", _mat_wet_flagstone)
	_override_surface_by_keyword(stairs_1, "Granite", _mat_cold_stone)

	# 3. 中段折弯休整石坪（Y=-1.25，自然微折向东南）
	var mid_pad: Node3D = _add_instance(
		south, MESH_FLAGSTONE, "SouthApproachLanding_Mid",
		Vector3(0.20, -1.39, 14.55), Vector3(0.0, 14.0, 0.0), Vector3(0.86, 1.0, 0.82)
	)
	_override_surface_by_keyword(mid_pad, "Flagstone", _mat_wet_flagstone)
	_override_surface_by_keyword(mid_pad, "SeamSoil", _mat_seam_soil)

	# 4. 下段风化石阶（继续向南折弯下行至 Y=-2.65 并没入浓雾与崖壁拐角）
	var stairs_2: Node3D = _add_instance(
		south, MESH_STAIRS, "SouthApproachStairs_2",
		Vector3(1.05, -2.65, 17.85), Vector3(0.0, 22.0, 0.0), Vector3(0.92, 1.12, 1.08)
	)
	_override_surface_by_keyword(stairs_2, "Tread", _mat_wet_flagstone)
	_override_surface_by_keyword(stairs_2, "Granite", _mat_cold_stone)

	# 5. 远端隐入云雾的石阶收口坪（总来路约 14.6m，被前方岩峰、古松与山雾自然吞没）
	var low_pad: Node3D = _add_instance(
		south, MESH_FLAGSTONE, "SouthApproachLanding_Low",
		Vector3(2.15, -2.79, 21.15), Vector3(0.0, 26.0, 0.0), Vector3(0.82, 1.0, 0.85)
	)
	_override_surface_by_keyword(low_pad, "Flagstone", _mat_wet_flagstone)
	_override_surface_by_keyword(low_pad, "SeamSoil", _mat_seam_soil)

	# 6. 石阶两侧自然低矮崖石与碎石收边（取消两堵石墙后以自然低岩柔和收束悬崖边缘）
	var edge_rocks: Array[Array] = [
		[MESH_ROCK_LARGE, "SouthRimRock_SW", Vector3(-4.55, -0.82, 7.15), Vector3(0.0, 18.0, 0.0), Vector3(1.15, 0.78, 1.05)],
		[MESH_ROCK_LARGE, "SouthRimRock_SE", Vector3(3.95, -0.82, 6.85), Vector3(0.0, -26.0, 0.0), Vector3(1.18, 0.78, 1.05)],
		[MESH_ROCK_LARGE, "SouthEdgeRock_W1", Vector3(-2.85, -0.55, 9.65), Vector3(0.0, 22.0, 0.0), Vector3(1.15, 1.05, 1.10)],
		[MESH_ROCK_LARGE, "SouthEdgeRock_E1", Vector3(2.35, -0.60, 9.55), Vector3(0.0, -34.0, 0.0), Vector3(1.10, 1.00, 1.05)],
		[MESH_ROCK_LARGE, "SouthEdgeRock_W2", Vector3(-2.55, -1.65, 13.60), Vector3(0.0, 65.0, 0.0), Vector3(1.30, 1.25, 1.20)],
		[MESH_ROCK_LARGE, "SouthEdgeRock_E2", Vector3(2.95, -1.55, 13.30), Vector3(0.0, -48.0, 0.0), Vector3(1.25, 1.20, 1.15)],
		[MESH_RUBBLE, "SouthRubble_W1", Vector3(-2.20, -0.18, 8.35), Vector3(0.0, 18.0, 0.0), Vector3(0.55, 0.42, 0.55)],
		[MESH_RUBBLE, "SouthRubble_E1", Vector3(1.70, -0.18, 8.20), Vector3(0.0, -42.0, 0.0), Vector3(0.52, 0.40, 0.52)],
		[MESH_RUBBLE, "SouthRubble_FogEdge", Vector3(0.85, -1.32, 13.25), Vector3(0.0, 28.0, 0.0), Vector3(0.45, 0.32, 0.45)],
	]
	for er: Array in edge_rocks:
		var eri: Node3D = _add_instance(south, er[0] as PackedScene, String(er[1]), er[2] as Vector3, er[3] as Vector3, er[4] as Vector3)
		_override_all_surfaces(eri, _mat_cold_stone)

	# 7. 高低错落的南侧崖壁岩峰（托起石阶基座 + 在拐弯尽头自然遮挡断头）
	var south_cliffs: Array[Array] = [
		["CliffSouthUnder", Vector3(0.4, -9.6, 13.8), Vector3(0.0, -10.0, 0.0), Vector3(1.65, 1.18, 1.50)],
		["CliffSouthWest_Near", Vector3(-8.2, -4.2, 15.2), Vector3(0.0, -24.0, 0.0), Vector3(1.22, 1.42, 1.20)],
		["CliffSouthEast_Near", Vector3(9.4, -4.0, 14.6), Vector3(0.0, 44.0, 0.0), Vector3(1.25, 1.45, 1.18)],
		["CliffSouthBend_Occluder", Vector3(5.6, -4.8, 24.8), Vector3(0.0, 118.0, 0.0), Vector3(1.42, 1.52, 1.30)],
		["CliffSouthWest_Mid", Vector3(-12.2, -5.6, 23.8), Vector3(0.0, 20.0, 0.0), Vector3(1.55, 1.72, 1.42)],
		["CliffSouthEast_Mid", Vector3(15.5, -6.2, 24.5), Vector3(0.0, -56.0, 0.0), Vector3(1.50, 1.68, 1.40)],
	]
	for sc: Array in south_cliffs:
		var sci: Node3D = _add_instance(south, MESH_CLIFF_ROCKS, String(sc[0]), sc[1] as Vector3, sc[2] as Vector3, sc[3] as Vector3)
		_override_all_surfaces(sci, _mat_near_cliff)

	# 8. 复用现有苍劲崖松错落布置于石阶两侧与拐弯云雾尽头（根部深植岩体防悬空）
	var south_pines: Array[Array] = [
		["SouthCliffPine_W1", Vector3(-5.0, -2.25, 13.6), Vector3(0.0, 112.0, 0.0), Vector3(0.78, 0.78, 0.78)],
		["SouthCliffPine_E1", Vector3(5.6, -2.20, 12.8), Vector3(0.0, -68.0, 0.0), Vector3(0.74, 0.74, 0.74)],
		["SouthCliffPine_Bend", Vector3(-1.2, -3.45, 22.0), Vector3(0.0, 32.0, 0.0), Vector3(0.90, 0.90, 0.90)],
		["SouthCliffPine_E2", Vector3(8.6, -2.85, 20.4), Vector3(0.0, -145.0, 0.0), Vector3(0.84, 0.84, 0.84)],
	]
	for sp: Array in south_pines:
		var spi: Node3D = _add_instance(south, MESH_CLIFF_PINE, String(sp[0]), sp[1] as Vector3, sp[2] as Vector3, sp[3] as Vector3)
		_override_surface_by_keyword(spi, "Foliage", _mat_pine_cards)

	# 9. 南侧石阶平滑斜坡碰撞（+17° 绕 X 轴顺坡向南下行，z=8.85 处顶面与中庭 y=0.0 齐平，上下双向丝滑通行）
	_add_box_collider(south, "SouthStairsRamp1", Vector3(-0.25, -0.80, 10.85), Vector3(3.8, 0.40, 4.8), Vector3(17.0, 6.0, 0.0))
	_add_box_collider(south, "SouthStairsRailLeft", Vector3(-2.35, 0.4, 10.15), Vector3(0.75, 4.6, 6.2), Vector3(0.0, 6.0, 0.0))
	_add_box_collider(south, "SouthStairsRailRight", Vector3(1.85, 0.4, 10.15), Vector3(0.75, 4.6, 6.2), Vector3(0.0, 6.0, 0.0))
	_add_box_collider(south, "SouthStairsStopBarrier", Vector3(-0.10, 0.4, 12.65), Vector3(4.8, 4.6, 0.75), Vector3(0.0, 6.0, 0.0))
