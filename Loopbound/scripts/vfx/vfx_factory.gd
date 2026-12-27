class_name VFXFactory
extends RefCounted

# 保留用户选择：关闭技能及战斗扬尘，元素烟雾与火星独立保留。
static var ground_dust_enabled := false

## 通用高级战斗特效底座工厂：
## - 统一暴露三色色彩架构（core_color / edge_color / ink_edge_color），默认无属性锐利银白/冷钢色，
##   支持后续秘境附魔（fire / thunder / ice / wind）按需传参一键换色。
## - 提供程序化横向拉伸噪声纹理缓存（FastNoiseLite）、丝缕溶解刀光材质、空气冲击波环（含锥形破风环）、
##   定向命中星芒爆点（hit_spark_burst）、瞬态弧形刀光与极细穿刺光束。

const SLASH_RIBBON_SHADER: Shader = preload("res://assets/shaders/slash_ribbon.gdshader")
const SLASH_CORE_SHADER: Shader = preload("res://assets/shaders/slash_ribbon_core.gdshader")
const VFX_AIR_SLASH_SHADER: Shader = preload("res://assets/shaders/vfx_air_slash.gdshader")
const SHOCKWAVE_RING_SHADER: Shader = preload("res://assets/shaders/shockwave_ring.gdshader")
const HIT_STARBURST_SHADER: Shader = preload("res://assets/shaders/hit_starburst.gdshader")
const INK_AFTERIMAGE_SHADER: Shader = preload("res://assets/vfx/common/ink_afterimage.gdshader")

# 默认无属性锐利银白 / 冷钢 / 水墨暗边（直剑基准）
const DEFAULT_CORE_COLOR := Color(0.98, 0.99, 1.0)
const DEFAULT_EDGE_COLOR := Color(0.56, 0.70, 0.84)
const DEFAULT_INK_EDGE_COLOR := Color(0.08, 0.11, 0.17)

# 长刀默认无属性：银白清辉 + 青灰水墨气浪 + 浓青墨暗边
const LONG_BLADE_CORE_COLOR := Color(0.96, 0.99, 1.0)
const LONG_BLADE_EDGE_COLOR := Color(0.50, 0.64, 0.78)
const LONG_BLADE_INK_EDGE_COLOR := Color(0.05, 0.08, 0.13)

# 斩马刀默认无属性：高亮度暖白金核心 + 深冷钢灰外层 + 玄铁墨暗边
const ZANBATO_CORE_COLOR := Color(1.0, 0.95, 0.84)
const ZANBATO_EDGE_COLOR := Color(0.56, 0.60, 0.68)
const ZANBATO_INK_EDGE_COLOR := Color(0.06, 0.07, 0.10)
const ZANBATO_GOLD_EDGE_COLOR := Color(0.78, 0.70, 0.52)

# 精准弹反专属视觉记忆点：高亮度白金色核心（HDR）+ 鎏金暖金外焰 + 深琥珀墨暗边
const DEFLECT_GOLD_CORE_COLOR := Color(1.0, 0.97, 0.84)
const DEFLECT_GOLD_EDGE_COLOR := Color(1.0, 0.72, 0.18)
const DEFLECT_GOLD_INK_EDGE_COLOR := Color(0.24, 0.13, 0.03)

const GROUND_DUST_SHADER: Shader = preload("res://assets/vfx/dash_slash/ground_dust.gdshader")
const RESONANCE_CONTRAST_SHADER: Shader = preload("res://assets/shaders/resonance_contrast_overlay.gdshader")
const VFX_NB_LUMA_SHADER: Shader = preload("res://assets/shaders/vfx_nb_luma.gdshader")
const VFX_FIRE_SLASH_WAVE_SHADER: Shader = preload("res://assets/shaders/vfx_fire_slash_wave.gdshader")
const VFX_LIGHTNING_SLASH_WAVE_SHADER: Shader = preload("res://assets/shaders/vfx_lightning_slash_wave.gdshader")
const VFX_ICE_SLASH_WAVE_SHADER: Shader = preload("res://assets/shaders/vfx_ice_slash_wave.gdshader")
const VFX_INK_SLASH_WAVE_SHADER: Shader = preload("res://assets/shaders/vfx_ink_slash_wave.gdshader")
const VFX_SWORD_PIERCE_FIRE_SHADER: Shader = preload("res://assets/shaders/vfx_sword_pierce_fire.gdshader")
const VFX_SWORD_PIERCE_LIGHTNING_SHADER: Shader = preload("res://assets/shaders/vfx_sword_pierce_lightning.gdshader")
const VFX_SWORD_PIERCE_ICE_SHADER: Shader = preload("res://assets/shaders/vfx_sword_pierce_ice.gdshader")
const VFX_SWORD_PIERCE_INK_SHADER: Shader = preload("res://assets/shaders/vfx_sword_pierce_ink.gdshader")
const VFX_SLAM_FIRE_WAVE_SHADER: Shader = preload("res://assets/shaders/vfx_slam_fire_wave.gdshader")
const VFX_SLAM_GROUND_CRACKS_SHADER: Shader = preload("res://assets/shaders/vfx_slam_ground_cracks.gdshader")
const VFX_SLAM_LIGHTNING_WAVE_SHADER: Shader = preload("res://assets/shaders/vfx_slam_lightning_wave.gdshader")
const VFX_SLAM_LIGHTNING_GROUND_SHADER: Shader = preload("res://assets/shaders/vfx_slam_lightning_ground.gdshader")
const VFX_SLAM_ICE_FROST_CRACKS_SHADER: Shader = preload("res://assets/shaders/vfx_slam_ice_frost_cracks.gdshader")
const VFX_SLAM_INK_SPLASH_SHADER: Shader = preload("res://assets/shaders/vfx_slam_ink_splash.gdshader")
const SHOCKWAVE_REFRACTION_SHADER: Shader = preload("res://assets/shaders/shockwave_refraction.gdshader")
const SHOCKWAVE_TORN_BLAST_SHADER: Shader = preload("res://assets/shaders/shockwave_torn_blast.gdshader")
const VFX_RES_ICE_SHATTER_BURST_SHADER: Shader = preload("res://assets/shaders/vfx_res_ice_shatter_burst.gdshader")
const VFX_RES_THERMAL_SHOCK_RING_SHADER: Shader = preload("res://assets/shaders/vfx_res_thermal_shock_ring.gdshader")
const VFX_RES_INK_ICE_SPIKE_SHADER: Shader = preload("res://assets/shaders/vfx_res_ink_ice_spike.gdshader")
const VFX_RES_BURST_SHARDS_3D_SHADER: Shader = preload("res://assets/shaders/vfx_res_burst_shards_3d.gdshader")
const VFX_RES_SHOCKWAVE_SKIRT_3D_SHADER: Shader = preload("res://assets/shaders/vfx_res_shockwave_skirt_3d.gdshader")
const VFX_RES_VORTEX_COLUMN_3D_SHADER: Shader = preload("res://assets/shaders/vfx_res_vortex_column_3d.gdshader")
const VFX_RES_FIRE_INK_GROUND_SHADER: Shader = preload("res://assets/shaders/vfx_res_fire_ink_ground.gdshader")
const VFX_RES_FIRE_INK_SKIRT_SHADER: Shader = preload("res://assets/shaders/vfx_res_fire_ink_skirt.gdshader")
const VFX_RES_INK_BOLT_CORE_SHADER: Shader = preload("res://assets/shaders/vfx_res_ink_bolt_core.gdshader")
const VFX_RES_INK_BOLT_ADD_SHADER: Shader = preload("res://assets/shaders/vfx_res_ink_bolt_add.gdshader")
const VFX_RES_LIGHTNING_INK_RING_SHADER: Shader = preload("res://assets/shaders/vfx_res_lightning_ink_ring.gdshader")
const VFX_RES_LIGHTNING_INK_SKIRT_SHADER: Shader = preload("res://assets/shaders/vfx_res_lightning_ink_skirt.gdshader")
const ETERU_RESONANCE_506_HD_SHADER: Shader = preload("res://assets/vfx/eteru_resonance_506_hd/Godot/effect.gdshader")
const ETERU_RESONANCE_506_HD_ATLAS_PATH: String = "res://assets/vfx/eteru_resonance_506_hd/atlas.png"
# 火+雷共鸣（爆雷轰鸣）视觉方案切换：
# &"plan_a_particles" = 方案A（原生 3D 散射高清碎火浪 + 翻滚水墨烟云 + 3D 火浪裙摆 + 双色密集电火粒子）
# &"eteru_hd"         = 方案B（Eteru #506 512px 高清三层立体序列帧，自动避免双地痕重叠）
# &"legacy"           = 原版定稿
const FIRE_LIGHTNING_VFX_MODE: StringName = &"plan_a_particles"

const FIRE_SLASH_FLOW_PATH: String = "res://assets/vfx/fire_slash/fire_slash_flow.png"
const AIR_SLASH_STREAK_PATH: String = "res://assets/vfx/air_slash/tex_air_slash_streak_gray.png"
const FIRE_SLASH_EROSION_PATH: String = "res://assets/vfx/fire_slash/fire_slash_erosion.png"
const FIRE_SLASH_SMOKE_PATH: String = "res://assets/vfx/fire_slash/fire_slash_smoke.png"
const LIGHTNING_SLASH_ARC_PATH: String = "res://assets/vfx/lightning_slash/tex_lightning_slash_arc_gray.png"
const LIGHTNING_SLASH_JITTER_PATH: String = "res://assets/vfx/lightning_slash/tex_lightning_jitter_noise_gray.png"
const ICE_SLASH_ARC_PATH: String = "res://assets/vfx/ice_slash/tex_ice_slash_arc_gray.png"
const ICE_CRYSTAL_NOISE_PATH: String = "res://assets/vfx/ice_slash/tex_ice_crystal_noise_gray.png"
const INK_SLASH_ARC_PATH: String = "res://assets/vfx/ink_slash/tex_ink_slash_arc_gray.png"
const INK_BRUSH_NOISE_PATH: String = "res://assets/vfx/ink_slash/tex_ink_brush_noise_gray.png"
const INK_MARBLE_FLOW_PATH: String = "res://assets/vfx/ink_slash/tex_ink_marble_flow.png"
const SWORD_PIERCE_FIRE_FLOW_PATH: String = "res://assets/vfx/sword_pierce/tex_sword_pierce_fire_flow_gray.png"
const SWORD_PIERCE_LIGHTNING_FLOW_PATH: String = "res://assets/vfx/sword_pierce/tex_sword_pierce_lightning_flow_gray.png"
const SWORD_PIERCE_ICE_SPEAR_PATH: String = "res://assets/vfx/sword_pierce/tex_sword_pierce_ice_spear_gray.png"
const SWORD_PIERCE_INK_SPEAR_PATH: String = "res://assets/vfx/sword_pierce/tex_sword_pierce_ink_gray.png"
const SWORD_PIERCE_NOISE_PATH: String = "res://assets/vfx/sword_pierce/tex_sword_pierce_noise_gray.png"
const SWORD_PIERCE_BURST_PATH: String = "res://assets/vfx/sword_pierce/tex_sword_pierce_burst_gray.png"
const SWORD_PIERCE_DARK_SMOKE_FALLBACK_PATH: String = "res://assets/vfx/fire_slash/tex_dark_smoke_wisp_gray.png"
const SLAM_FIRE_WAVE_PATH: String = "res://assets/vfx/slam_fire/tex_slam_fire_wave_gray.png"
const SLAM_GROUND_CRACKS_PATH: String = "res://assets/vfx/slam_fire/tex_slam_ground_cracks_gray.png"
const SLAM_LIGHTNING_BOLT_PATH: String = "res://assets/vfx/slam_lightning/tex_slam_lightning_bolt_gray.png"
const SLAM_LIGHTNING_GROUND_ARCS_PATH: String = "res://assets/vfx/slam_lightning/tex_slam_lightning_ground_arcs_gray.png"
const SLAM_ICE_FROST_CRACKS_PATH: String = "res://assets/vfx/slam_ice/tex_slam_ice_frost_cracks_gray.png"
const SLAM_INK_SPLASH_PATH: String = "res://assets/vfx/slam_ink/tex_slam_ink_splash_gray.png"
const RES_ICE_SHATTER_BURST_PATH: String = "res://assets/vfx/resonance_ice/tex_res_ice_shatter_burst_gray.png"
const RES_THERMAL_SHOCK_RING_PATH: String = "res://assets/vfx/resonance_ice/tex_res_thermal_shock_ring_gray.png"
const RES_BURN_INK_CRACKS_PATH: String = "res://assets/vfx/resonance_ink/tex_res_burn_ink_cracks_gray.png"
const RES_INK_BRUSH_RING_PATH: String = "res://assets/vfx/resonance_ink/tex_res_ink_brush_ring_gray.png"
const VFX_MESH_CRYSTAL_CLUSTER_PATH: String = "res://assets/vfx/meshes/vfx_mesh_crystal_cluster.glb"
const VFX_MESH_SHOCKWAVE_SKIRT_PATH: String = "res://assets/vfx/meshes/vfx_mesh_shockwave_skirt.glb"
const VFX_MESH_VORTEX_COLUMN_PATH: String = "res://assets/vfx/meshes/vfx_mesh_vortex_column.glb"
const VFX_MESH_BURST_SHARDS_PATH: String = "res://assets/vfx/meshes/vfx_mesh_burst_shards.glb"

const NB_FIRE_RIBBON_PATH: String = "res://assets/vfx/nb_textures/fire_ribbon_strip.png"
const NB_FIRE_PLUME_PATH: String = "res://assets/vfx/nb_textures/fire_burst_plume.png"
const NB_LIGHTNING_SKY_STRIKE_PATH: String = "res://assets/vfx/nb_textures/lightning_sky_strike.png"
const NB_LIGHTNING_BLADE_ARC_PATH: String = "res://assets/vfx/nb_textures/lightning_blade_arc.png"
const NB_LIGHTNING_TARGET_WRAP_PATH: String = "res://assets/vfx/nb_textures/lightning_target_wrap.png"
const NB_LIGHTNING_01_PATH: String = "res://assets/vfx/nb_textures/lightning_bolt_01.png"
const NB_LIGHTNING_02_PATH: String = "res://assets/vfx/nb_textures/lightning_bolt_02.png"
const NB_DARK_SMOKE_PATH: String = "res://assets/vfx/nb_textures/dark_smoke_wisp.png"
const NB_THOR_BOLT_01_PATH: String = "res://assets/vfx/nb_textures/thor_bolt_01.png"
const NB_THOR_BOLT_02_PATH: String = "res://assets/vfx/nb_textures/thor_bolt_02.png"
const NB_THOR_BOLT_03_PATH: String = "res://assets/vfx/nb_textures/thor_bolt_03.png"
const NB_GROUND_DUST_SHOCKWAVE_PATH: String = "res://assets/vfx/nb_textures/ground_dust_shockwave.png"
const SCORCH_ALBEDO_PATH: String = "res://assets/vfx/nb_textures/scorch_fissure_albedo.png"
const SCORCH_EMISSION_PATH: String = "res://assets/vfx/nb_textures/scorch_fissure_emission.png"

static var _resources_cached: bool = false
static var _streak_noise_tex: Texture2D
static var _air_slash_streak_tex: Texture2D
static var _radial_noise_tex: Texture2D
static var _soft_smoke_tex: Texture2D
static var _nb_fire_ribbon_tex: Texture2D
static var _nb_fire_plume_tex: Texture2D
static var _nb_lightning_sky_strike_tex: Texture2D
static var _nb_lightning_blade_arc_tex: Texture2D
static var _nb_lightning_target_wrap_tex: Texture2D
static var _nb_lightning_01_tex: Texture2D
static var _nb_lightning_02_tex: Texture2D
static var _nb_dark_smoke_tex: Texture2D
static var _nb_thor_bolt_textures: Array[Texture2D] = []
static var _nb_ground_dust_shockwave_tex: Texture2D
static var _scorch_albedo_tex: Texture2D
static var _scorch_emission_tex: Texture2D
static var _fire_slash_flow_tex: Texture2D
static var _fire_slash_erosion_tex: Texture2D
static var _fire_slash_smoke_tex: Texture2D
static var _fire_slash_blackbody_lut: GradientTexture1D
static var _fire_slash_3d_mesh_cache: Dictionary = {}
static var _fire_slash_wave_mat_pool: Array[ShaderMaterial] = []
static var _fire_slash_smoke_mat: ShaderMaterial
static var _fire_slash_ember_mat: ShaderMaterial
static var _fire_slash_smoke_quad_mesh: QuadMesh
static var _fire_slash_ember_quad_mesh: ArrayMesh
static var _fire_slash_smoke_proc: ParticleProcessMaterial
static var _fire_slash_ember_proc: ParticleProcessMaterial
static var _fire_slash_ground_spark_proc: ParticleProcessMaterial
static var _lightning_slash_arc_tex: Texture2D
static var _lightning_slash_jitter_tex: Texture2D
static var _lightning_slash_lut: GradientTexture1D
static var _lightning_slash_wave_mat_pool: Array[ShaderMaterial] = []
static var _lightning_slash_ion_mat_pool: Array[ShaderMaterial] = []
static var _lightning_slash_weld_mat: ShaderMaterial
static var _lightning_slash_weld_quad_mesh: ArrayMesh
static var _lightning_slash_weld_proc: ParticleProcessMaterial
static var _lightning_slash_ground_weld_proc: ParticleProcessMaterial
static var _ice_slash_arc_tex: Texture2D
static var _ice_crystal_noise_tex: Texture2D
static var _ice_slash_lut: GradientTexture1D
static var _res_ice_shatter_burst_tex: Texture2D
static var _res_thermal_shock_ring_tex: Texture2D
static var _vfx_glb_mesh_cache: Dictionary = {}
static var _ice_slash_wave_mat_pool: Array[ShaderMaterial] = []
static var _ice_slash_mist_mat: ShaderMaterial
static var _ice_slash_shard_mat: ShaderMaterial
static var _ice_shard_3d_lit_shader: Shader
static var _ice_slash_mist_quad_mesh: QuadMesh
static var _ice_slash_shard_mesh: ArrayMesh
static var _ice_slash_mist_proc: ParticleProcessMaterial
static var _ice_slash_shard_proc: ParticleProcessMaterial
static var _ice_slash_bounce_shard_proc: ParticleProcessMaterial
static var _ice_frost_flake_mat: ShaderMaterial
static var _ice_frost_flake_quad_mesh: Mesh
static var _ice_frost_flake_proc: ParticleProcessMaterial
static var _ice_spike_cluster_mesh: ArrayMesh
static var _ink_slash_arc_tex: Texture2D
static var _ink_brush_noise_tex: Texture2D
static var _ink_marble_flow_tex: Texture2D
static var _sword_pierce_ink_spear_tex: Texture2D
static var _slam_ink_splash_tex: Texture2D
static var _ink_slash_wave_mat_pool: Array[ShaderMaterial] = []
static var _ink_mist_mat: ShaderMaterial
static var _ink_mist_quad_mesh: QuadMesh
static var _ink_mist_proc: ParticleProcessMaterial
static var _ink_droplet_mat: ShaderMaterial
static var _ink_droplet_mesh: ArrayMesh
static var _ink_droplet_proc: ParticleProcessMaterial
static var _ink_rock_mat: ShaderMaterial
static var _ink_splash_wave_mesh: ArrayMesh
static var _sword_pierce_fire_flow_tex: Texture2D
static var _sword_pierce_lightning_flow_tex: Texture2D
static var _sword_pierce_ice_spear_tex: Texture2D
static var _slam_ice_frost_cracks_tex: Texture2D
static var _sword_pierce_noise_tex: Texture2D
static var _sword_pierce_burst_tex: Texture2D
static var _sword_pierce_smoke_tex: Texture2D
static var _element_pierce_carrier_mesh: ArrayMesh
static var _element_pierce_burst_mesh: ArrayMesh
static var _element_pierce_dual_ring_mesh: ArrayMesh
static var _sword_pierce_fire_mat_pool: Array[ShaderMaterial] = []
static var _sword_pierce_burst_mat_pool: Array[ShaderMaterial] = []
static var _sword_pierce_ring_mat_pool: Array[ShaderMaterial] = []
static var _sword_pierce_smoke_mat: ShaderMaterial
static var _sword_pierce_ember_mat: ShaderMaterial
static var _sword_pierce_smoke_quad_mesh: QuadMesh
static var _sword_pierce_ember_mesh: ArrayMesh
static var _sword_pierce_smoke_proc: ParticleProcessMaterial
static var _sword_pierce_ember_proc: ParticleProcessMaterial
static var _sword_pierce_finisher_ember_proc: ParticleProcessMaterial
static var _sword_pierce_radial_needle_proc: ParticleProcessMaterial
static var _sword_pierce_finisher_radial_proc: ParticleProcessMaterial
static var _sword_pierce_lightning_weld_mat: ShaderMaterial
static var _sword_pierce_lightning_weld_mesh: ArrayMesh
static var _sword_pierce_lightning_weld_proc: ParticleProcessMaterial
static var _sword_pierce_lightning_finisher_weld_proc: ParticleProcessMaterial
static var _sword_pierce_lightning_radial_proc: ParticleProcessMaterial
static var _sword_pierce_lightning_finisher_radial_proc: ParticleProcessMaterial
static var _slam_fire_wave_tex: Texture2D
static var _slam_ground_cracks_tex: Texture2D
static var _slam_lightning_bolt_tex: Texture2D
static var _slam_lightning_ground_arcs_tex: Texture2D
static var _res_burn_ink_cracks_tex: Texture2D
static var _res_ink_brush_ring_tex: Texture2D
static var _element_slam_wave_mesh: ArrayMesh
static var _element_slam_pillar_mesh: ArrayMesh
static var _element_slam_bolt_star_mesh: ArrayMesh
static var _element_slam_cracks_mesh: PlaneMesh
static var _slam_wave_mat_pool: Array[ShaderMaterial] = []
static var _slam_pillar_mat_pool: Array[ShaderMaterial] = []
static var _slam_cracks_mat_pool: Array[ShaderMaterial] = []
static var _slam_fire_smoke_mat: ShaderMaterial
static var _slam_fire_smoke_quad_mesh: QuadMesh
static var _slam_fire_smoke_ring_proc: ParticleProcessMaterial
static var _slam_fire_smoke_center_proc: ParticleProcessMaterial
static var _slam_fire_ember_mat: ShaderMaterial
static var _slam_fire_ember_mesh: ArrayMesh
static var _slam_fire_ember_proc: ParticleProcessMaterial
static var _slam_charred_rock_mat: StandardMaterial3D
static var _slam_lightning_weld_mat: ShaderMaterial
static var _slam_lightning_weld_mesh: ArrayMesh
static var _slam_lightning_weld_proc: ParticleProcessMaterial
static var _slam_lightning_weld_bounce_proc: ParticleProcessMaterial
static var _smoke_scale_curve_tex: CurveTexture
static var _smoke_color_ramp_tex: GradientTexture1D

static var _unit_quad_mesh: QuadMesh
static var _bottom_pivot_quad_mesh: ArrayMesh
static var _crossed_lightning_mesh: ArrayMesh
static var _vertical_sky_strike_mesh: ArrayMesh
static var _thor_crossed_bolt_mesh: ArrayMesh
static var _shockwave_refraction_dome_mesh: ArrayMesh
static var _shockwave_torn_cone_mesh: ArrayMesh
static var _dark_smoke_mat: StandardMaterial3D
static var _fire_aftermath_smoke_mat: StandardMaterial3D
static var _fire_ember_mat: StandardMaterial3D
static var _lightning_spark_mat: StandardMaterial3D
static var _weapon_fire_overlay_mat: StandardMaterial3D
static var _weapon_fire_thread_mat: ShaderMaterial
static var _weapon_fire_thread_mesh: ArrayMesh
static var _fire_smoke_quad_mesh: QuadMesh
static var _fire_aftermath_smoke_quad_mesh: QuadMesh
static var _fire_ember_box_mesh: BoxMesh
static var _fire_aftermath_ember_box_mesh: BoxMesh
static var _lightning_spark_box_mesh: BoxMesh

static var _fire_burst_ember_proc: ParticleProcessMaterial
static var _resonance_ember_proc: ParticleProcessMaterial
static var _slash_fire_spark_proc: ParticleProcessMaterial
static var _pierce_fire_spark_proc: ParticleProcessMaterial
static var _lightning_accent_spark_proc: ParticleProcessMaterial
static var _aftermath_smoke_proc: ParticleProcessMaterial
static var _aftermath_ember_proc: ParticleProcessMaterial
static var _shockwave_ground_ember_proc: ParticleProcessMaterial
static var _shockwave_ground_spark_proc: ParticleProcessMaterial

static var _slash_ribbon_mat_pool: Array[ShaderMaterial] = []
static var _slash_core_mat_pool: Array[ShaderMaterial] = []
static var _shockwave_mat_pool: Array[ShaderMaterial] = []
static var _starburst_mat_pool: Array[ShaderMaterial] = []
static var _nb_luma_mat_pool: Array[ShaderMaterial] = []
static var _shockwave_refraction_mat_pool: Array[ShaderMaterial] = []
static var _shockwave_torn_mat_pool: Array[ShaderMaterial] = []
static var _light_pool: Array[Dictionary] = []
static var _scorch_decal_pool: Array[Dictionary] = []
static var _scorch_decal_seq: int = 0
static var _lightning_rig_pool: Array[Dictionary] = []
static var _ambient_vfx_entries: Array[Dictionary] = []

static var _cross_beam_mesh: ArrayMesh
static var _cone_ring_mesh: ArrayMesh
static var _rock_chunk_mesh: ArrayMesh
static var _pillar_mesh: ArrayMesh
static var _arc_mesh_cache: Dictionary = {}
static var _resonance_contrast_layer: CanvasLayer = null
static var _resonance_contrast_rect: ColorRect = null
static var _resonance_contrast_mat: ShaderMaterial = null
static var _resonance_contrast_tween: Tween = null

const LIGHT_POOL_CAPACITY: int = 2
const SCORCH_DECAL_MAX_ACTIVE: int = 3
const LIGHTNING_RIG_POOL_MAX: int = 16

# 火+雷共鸣全套本地高清素材演出模板（总主雷时长 0.58s + 0.26s 同步四层地面爆发 + 2.2s 熔岩地痕与 1.1s 余电）
const RESONANCE_PROFILES: Dictionary = {
	&"fire_lightning": {
		"implemented": true,
		"duck_radius": 4.8,
		"sky_axis": {
			"element": &"lightning",
			"omen_duration": 0.10,
			"main_start_at": 0.10,
			"main_strike_duration": 0.16,
			"main_impact_at": 0.26,
			"main_flicker_duration": 0.24,
			"main_flicker_step": 0.06,
			"main_cut_duration": 0.08,
			"height": 11.5,
			"width_min": 2.55,
			"width_max": 2.95,
			"impact_pop_scale": 1.12,
			"core_hdr": 2.55,
			"impact_core_radius": 1.65,
			"impact_core_duration": 0.18,
			"target_wrap_start_at": 0.24,
			"target_wrap_duration": 0.41,
			"target_wrap_size": 1.80,
		},
		"ground_axis": {
			"smoke_start_at": 0.26,
			"smoke_spread_duration": 0.20,
			"smoke_end_at": 1.48,
			"smoke_count": 10,
			"smoke_alpha_min": 0.88,
			"smoke_alpha_max": 0.96,
			"smoke_radius_min": 1.45,
			"smoke_radius_max": 2.85,
			"smoke_y_min": 0.34,
			"smoke_y_max": 0.72,
			"smoke_rise_max": 0.48,
			"smoke_size_min": 2.85,
			"smoke_size_max": 3.95,
			"plume_start_at": 0.26,
			"plume_plane_count": 5,
			"plume_width": 3.30,
			"plume_height": 3.00,
			"plume_expand_duration": 0.18,
			"plume_hold_duration": 0.22,
			"plume_dissolve_duration": 0.28,
			"plume_emission_boost": 1.64,
			"ember_amount": 18,
			"shockwave_start_at": 0.26,
			"refract_start_radius": 0.50,
			"refract_end_radius": 4.80,
			"refract_duration": 0.54,
			"refract_dome_height": 0.70,
			"refract_strength": 0.032,
			"refract_rim_alpha": 0.11,
			"dust_wave_start_radius": 0.90,
			"dust_wave_end_radius": 5.60,
			"dust_wave_duration": 0.72,
			"dust_wave_peak_alpha": 0.30,
			"ground_ember_count": 10,
			"ground_spark_count": 6,
			"decal_start_at": 0.26,
			"decal_size": 5.80,
			"decal_hot_duration": 0.65,
			"decal_cool_fade_duration": 1.55,
			"residual_wrap_duration": 1.10,
			"residual_wrap_size": 4.40,
		},
		"finish_layer": {
			"lightning_light_energy": 5.8,
			"lightning_light_range": 10.5,
			"fire_light_energy": 5.8,
			"fire_light_range": 10.5,
			"fire_light_duration": 0.66,
		},
	},
	&"fire_ice": {
		"implemented": true,
		"duck_radius": 4.8,
		"container_life": 1.8,
		"skirt_diameter": 5.2,
		"tornado_height": 4.5,
		"tornado_radius_scale": 1.02,
		"tornado_life": 1.45,
		"core_diameter": 2.6,
	},
	&"lightning_ice": {
		"implemented": true,
		"duck_radius": 5.0,
		"container_life": 2.2,
		"burst_diameter": 5.4,
		"frost_diameter": 5.2,
	},
	&"ink_ice": {
		"implemented": true,
		"duck_radius": 4.8,
		"container_life": 2.2,
		"skirt_diameter": 5.2,
		"burst_diameter": 4.2,
		"shatter_delay": 0.35,
	},
	&"fire_ink": {
		"implemented": true,
		"duck_radius": 5.2,
		"container_life": 2.2,
		"ground_diameter": 7.2,
		"skirt_diameter": 5.8,
	},
	&"lightning_ink": {
		"implemented": true,
		"duck_radius": 5.2,
		"container_life": 2.2,
		"ring_diameter": 5.25,
		"skirt_diameter": 4.8,
		"bolt_height": 7.4,
	},
}

# ==============================================================================
# 1. 色彩架构（默认无属性，预留秘境附魔换色接口；雷属性彻底锁死纯自然蓝白、零紫色）
# ==============================================================================

# 元素附魔配置表（V1 实装 &"fire" 真火黑体三段色阶 与 &"lightning" 纯自然蓝白闪电）
const ELEMENT_CONFIGS: Dictionary = {
	&"none": {
		"implemented": true,
		"core_color": DEFAULT_CORE_COLOR,
		"edge_color": DEFAULT_EDGE_COLOR,
		"mid_color": DEFAULT_EDGE_COLOR,
		"ink_edge_color": DEFAULT_INK_EDGE_COLOR,
		"particle_core": DEFAULT_CORE_COLOR,
		"particle_edge": DEFAULT_EDGE_COLOR,
		"effect_mode": 0,
	},
	&"fire": {
		"implemented": true,
		# 白天高对比度黑体色阶：炽金刃芯 #FFF0B8 -> 炽橙主体火舌 #FF6210 -> 深赤暗焦外缘 #4A0A02
		"core_color": Color(1.0, 0.941, 0.722),
		"edge_color": Color(1.0, 0.384, 0.063),
		"mid_color": Color(0.84, 0.18, 0.020),
		"ink_edge_color": Color(0.290, 0.039, 0.008),
		"particle_core": Color(1.0, 0.941, 0.722),
		"particle_edge": Color(1.0, 0.384, 0.063),
		"effect_mode": 1,
	},
	&"lightning": {
		"implemented": true,
		# 纯自然蓝白高对比闪电（彻底去紫）：纯白电芯 #FFFFFF -> 电天蓝 #45B8FF -> 深钴蓝 #0B4CE0 -> 暗钴墨边 #051A52
		"core_color": Color(1.0, 1.0, 1.0),
		"edge_color": Color(0.271, 0.722, 1.0),
		"mid_color": Color(0.043, 0.298, 0.878),
		"ink_edge_color": Color(0.020, 0.102, 0.322),
		"particle_core": Color(0.95, 0.99, 1.0),
		"particle_edge": Color(0.271, 0.722, 1.0),
		"effect_mode": 2,
	},
	&"ice": {
		"implemented": false,
		"core_color": Color(0.94, 0.99, 1.0),
		"edge_color": Color(0.42, 0.82, 1.0),
		"mid_color": Color(0.20, 0.62, 0.92),
		"ink_edge_color": Color(0.06, 0.15, 0.26),
		"particle_core": Color(0.85, 0.97, 1.0),
		"particle_edge": Color(0.38, 0.82, 1.0),
		"effect_mode": 0,
	},
	&"ink": {
		"implemented": true,
		# 高对比黑白玄墨色盘：宣纸白飞白 #EDF1F5 ~ #FFFFFF -> 焦墨灰 #4C525C -> 漆黑浓墨 #040507 ~ #14171D
		"core_color": Color(0.957, 0.969, 0.984),
		"edge_color": Color(0.298, 0.322, 0.361),
		"mid_color": Color(0.078, 0.090, 0.114),
		"ink_edge_color": Color(0.016, 0.020, 0.028),
		"particle_core": Color(0.929, 0.945, 0.961),
		"particle_edge": Color(0.078, 0.090, 0.114),
		"effect_mode": 0,
	},
	&"wind": {
		"implemented": false,
		"core_color": Color(0.94, 1.0, 0.97),
		"edge_color": Color(0.40, 0.88, 0.72),
		"mid_color": Color(0.22, 0.70, 0.56),
		"ink_edge_color": Color(0.06, 0.18, 0.15),
		"particle_core": Color(0.86, 1.0, 0.92),
		"particle_edge": Color(0.36, 0.90, 0.68),
		"effect_mode": 0,
	},
}

static func normalize_element_type(raw_element: Variant) -> StringName:
	var key: StringName = StringName(String(raw_element).strip_edges().to_lower())
	if key == &"thunder":
		return &"lightning"
	if key == &"deflect_gold" or key == &"gold":
		return &"deflect_gold"
	if ELEMENT_CONFIGS.has(key):
		return key
	return &"none"

static func is_element_implemented(element_type: StringName) -> bool:
	var norm: StringName = normalize_element_type(element_type)
	if not ELEMENT_CONFIGS.has(norm):
		return false
	var cfg: Dictionary = ELEMENT_CONFIGS[norm] as Dictionary
	return bool(cfg.get("implemented", false))

static func get_deflect_gold_palette() -> Dictionary:
	return {
		"core_color": DEFLECT_GOLD_CORE_COLOR,
		"edge_color": DEFLECT_GOLD_EDGE_COLOR,
		"mid_color": DEFLECT_GOLD_EDGE_COLOR,
		"ink_edge_color": DEFLECT_GOLD_INK_EDGE_COLOR,
		"effect_mode": 0,
	}

static func get_element_palette(element_type: StringName = &"none") -> Dictionary:
	var norm: StringName = normalize_element_type(element_type)
	if norm == &"deflect_gold":
		return get_deflect_gold_palette()
	if ELEMENT_CONFIGS.has(norm):
		var cfg: Dictionary = ELEMENT_CONFIGS[norm] as Dictionary
		if bool(cfg.get("implemented", false)):
			return {
				"core_color": cfg["core_color"] as Color,
				"edge_color": cfg["edge_color"] as Color,
				"mid_color": cfg.get("mid_color", cfg["edge_color"]) as Color,
				"ink_edge_color": cfg["ink_edge_color"] as Color,
				"effect_mode": int(cfg.get("effect_mode", 0)),
			}
	return {
		"core_color": DEFAULT_CORE_COLOR,
		"edge_color": DEFAULT_EDGE_COLOR,
		"mid_color": DEFAULT_EDGE_COLOR,
		"ink_edge_color": DEFAULT_INK_EDGE_COLOR,
		"effect_mode": 0,
	}

static func get_weapon_palette(weapon_style: StringName = &"straight_sword", element_type: StringName = &"none") -> Dictionary:
	var norm: StringName = normalize_element_type(element_type)
	if norm == &"deflect_gold":
		return get_deflect_gold_palette()
	if norm != &"none" and is_element_implemented(norm):
		return get_element_palette(norm)
	match weapon_style:
		&"long_blade":
			return {
				"core_color": LONG_BLADE_CORE_COLOR,
				"edge_color": LONG_BLADE_EDGE_COLOR,
				"mid_color": LONG_BLADE_EDGE_COLOR,
				"ink_edge_color": LONG_BLADE_INK_EDGE_COLOR,
				"effect_mode": 0,
			}
		&"zanbato":
			return {
				"core_color": ZANBATO_CORE_COLOR,
				"edge_color": ZANBATO_EDGE_COLOR,
				"mid_color": ZANBATO_EDGE_COLOR,
				"ink_edge_color": ZANBATO_INK_EDGE_COLOR,
				"effect_mode": 0,
			}
		_:
			return {
				"core_color": DEFAULT_CORE_COLOR,
				"edge_color": DEFAULT_EDGE_COLOR,
				"mid_color": DEFAULT_EDGE_COLOR,
				"ink_edge_color": DEFAULT_INK_EDGE_COLOR,
				"effect_mode": 0,
			}

static func _resolve_palette(params: Dictionary) -> Dictionary:
	# F 键金色弹反鎏金色特效优先级永远高于属性色
	if bool(params.get("deflect_gold", false)):
		return get_deflect_gold_palette()
	var elem: StringName = normalize_element_type(params.get("element_type", &"none"))
	var style: StringName = StringName(String(params.get("weapon_style", &"straight_sword")))
	var base: Dictionary = get_weapon_palette(style, elem)
	return {
		"core_color": params.get("core_color", base["core_color"]) as Color,
		"edge_color": params.get("edge_color", base["edge_color"]) as Color,
		"mid_color": params.get("mid_color", base.get("mid_color", base["edge_color"])) as Color,
		"ink_edge_color": params.get("ink_edge_color", base["ink_edge_color"]) as Color,
		"effect_mode": int(params.get("effect_mode", base.get("effect_mode", 0))),
	}

static func _load_vfx_texture_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded: Resource = ResourceLoader.load(res_path)
		if loaded is Texture2D:
			return loaded as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

static func get_nb_fire_ribbon_texture() -> Texture2D:
	if _nb_fire_ribbon_tex != null:
		return _nb_fire_ribbon_tex
	_nb_fire_ribbon_tex = _load_vfx_texture_safe(NB_FIRE_RIBBON_PATH)
	if _nb_fire_ribbon_tex == null:
		_nb_fire_ribbon_tex = get_streak_noise_texture()
	return _nb_fire_ribbon_tex

static func get_air_slash_streak_texture() -> Texture2D:
	if _air_slash_streak_tex != null:
		return _air_slash_streak_tex
	_air_slash_streak_tex = _load_vfx_texture_safe(AIR_SLASH_STREAK_PATH)
	if _air_slash_streak_tex == null:
		_air_slash_streak_tex = get_streak_noise_texture()
	return _air_slash_streak_tex

static func get_nb_fire_plume_texture() -> Texture2D:
	if _nb_fire_plume_tex != null:
		return _nb_fire_plume_tex
	_nb_fire_plume_tex = _load_vfx_texture_safe(NB_FIRE_PLUME_PATH)
	if _nb_fire_plume_tex == null:
		_nb_fire_plume_tex = get_soft_smoke_texture()
	return _nb_fire_plume_tex

static func get_nb_lightning_sky_strike_texture() -> Texture2D:
	if _nb_lightning_sky_strike_tex != null:
		return _nb_lightning_sky_strike_tex
	_nb_lightning_sky_strike_tex = _load_vfx_texture_safe(NB_LIGHTNING_SKY_STRIKE_PATH)
	if _nb_lightning_sky_strike_tex != null:
		return _nb_lightning_sky_strike_tex
	return get_nb_lightning_texture(0)

static func get_nb_lightning_blade_arc_texture() -> Texture2D:
	if _nb_lightning_blade_arc_tex != null:
		return _nb_lightning_blade_arc_tex
	_nb_lightning_blade_arc_tex = _load_vfx_texture_safe(NB_LIGHTNING_BLADE_ARC_PATH)
	if _nb_lightning_blade_arc_tex != null:
		return _nb_lightning_blade_arc_tex
	return get_nb_lightning_texture(1)

static func get_nb_lightning_target_wrap_texture() -> Texture2D:
	if _nb_lightning_target_wrap_tex != null:
		return _nb_lightning_target_wrap_tex
	_nb_lightning_target_wrap_tex = _load_vfx_texture_safe(NB_LIGHTNING_TARGET_WRAP_PATH)
	if _nb_lightning_target_wrap_tex != null:
		return _nb_lightning_target_wrap_tex
	return get_nb_lightning_blade_arc_texture()

static func get_nb_lightning_texture(variant_idx: int = 0) -> Texture2D:
	if _nb_lightning_blade_arc_tex == null:
		_nb_lightning_blade_arc_tex = _load_vfx_texture_safe(NB_LIGHTNING_BLADE_ARC_PATH)
	if _nb_lightning_blade_arc_tex != null:
		return _nb_lightning_blade_arc_tex
	if variant_idx % 2 == 0:
		if _nb_lightning_01_tex == null:
			_nb_lightning_01_tex = _load_vfx_texture_safe(NB_LIGHTNING_01_PATH)
		if _nb_lightning_01_tex != null:
			return _nb_lightning_01_tex
	if _nb_lightning_02_tex == null:
		_nb_lightning_02_tex = _load_vfx_texture_safe(NB_LIGHTNING_02_PATH)
	if _nb_lightning_02_tex != null:
		return _nb_lightning_02_tex
	return get_soft_smoke_texture()

static func get_fire_smoke_texture() -> Texture2D:
	if _nb_dark_smoke_tex != null:
		return _nb_dark_smoke_tex
	_nb_dark_smoke_tex = _load_vfx_texture_safe(NB_DARK_SMOKE_PATH)
	if _nb_dark_smoke_tex == null:
		_nb_dark_smoke_tex = get_soft_smoke_texture()
	return _nb_dark_smoke_tex

static func get_nb_thor_bolt_textures() -> Array[Texture2D]:
	if _nb_thor_bolt_textures.size() == 3:
		return _nb_thor_bolt_textures
	_nb_thor_bolt_textures.clear()
	var paths: Array[String] = [NB_THOR_BOLT_01_PATH, NB_THOR_BOLT_02_PATH, NB_THOR_BOLT_03_PATH]
	for p: String in paths:
		var t: Texture2D = _load_vfx_texture_safe(p)
		if t == null:
			t = get_nb_lightning_sky_strike_texture()
		_nb_thor_bolt_textures.append(t)
	return _nb_thor_bolt_textures

static func get_nb_thor_bolt_texture(variant_idx: int = 0) -> Texture2D:
	var list: Array[Texture2D] = get_nb_thor_bolt_textures()
	if list.is_empty():
		return get_nb_lightning_sky_strike_texture()
	return list[posmod(variant_idx, list.size())]

static func get_nb_ground_dust_shockwave_texture() -> Texture2D:
	if _nb_ground_dust_shockwave_tex != null:
		return _nb_ground_dust_shockwave_tex
	_nb_ground_dust_shockwave_tex = _load_vfx_texture_safe(NB_GROUND_DUST_SHOCKWAVE_PATH)
	if _nb_ground_dust_shockwave_tex == null:
		_nb_ground_dust_shockwave_tex = get_fire_smoke_texture()
	return _nb_ground_dust_shockwave_tex

static func get_scorch_decal_albedo_texture() -> Texture2D:
	if _scorch_albedo_tex != null:
		return _scorch_albedo_tex
	_scorch_albedo_tex = _load_vfx_texture_safe(SCORCH_ALBEDO_PATH)
	return _scorch_albedo_tex

static func get_scorch_decal_emission_texture() -> Texture2D:
	if _scorch_emission_tex != null:
		return _scorch_emission_tex
	_scorch_emission_tex = _load_vfx_texture_safe(SCORCH_EMISSION_PATH)
	return _scorch_emission_tex

static func get_fire_slash_flow_texture() -> Texture2D:
	if _fire_slash_flow_tex != null:
		return _fire_slash_flow_tex
	_fire_slash_flow_tex = _load_vfx_texture_safe(FIRE_SLASH_FLOW_PATH)
	return _fire_slash_flow_tex

static func get_fire_slash_erosion_texture() -> Texture2D:
	if _fire_slash_erosion_tex != null:
		return _fire_slash_erosion_tex
	_fire_slash_erosion_tex = _load_vfx_texture_safe(FIRE_SLASH_EROSION_PATH)
	return _fire_slash_erosion_tex

static func get_fire_slash_smoke_texture() -> Texture2D:
	if _fire_slash_smoke_tex != null:
		return _fire_slash_smoke_tex
	_fire_slash_smoke_tex = _load_vfx_texture_safe(FIRE_SLASH_SMOKE_PATH)
	return _fire_slash_smoke_tex

static func get_fire_slash_blackbody_lut() -> GradientTexture1D:
	if _fire_slash_blackbody_lut != null:
		return _fire_slash_blackbody_lut
	# 纯正物理黑体色阶：透明 -> 深焦炭红 -> 深暗红 -> 写实燃烧橙红 -> 亮金橙 -> 白炽浅金（零粉/零紫/零荧光）
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.00, 0.09, 0.25, 0.48, 0.72, 0.89, 1.00])
	grad.colors = PackedColorArray([
		Color(0.04, 0.004, 0.000, 0.00),
		Color(0.18, 0.014, 0.002, 0.34),
		Color(0.48, 0.042, 0.005, 0.80),
		Color(0.90, 0.205, 0.016, 0.93),
		Color(1.00, 0.500, 0.058, 0.98),
		Color(1.00, 0.800, 0.280, 1.00),
		Color(1.00, 0.945, 0.720, 1.00),
	])
	var lut: GradientTexture1D = GradientTexture1D.new()
	lut.width = 256
	lut.gradient = grad
	_fire_slash_blackbody_lut = lut
	return _fire_slash_blackbody_lut

static func get_lightning_slash_arc_texture() -> Texture2D:
	if _lightning_slash_arc_tex != null:
		return _lightning_slash_arc_tex
	_lightning_slash_arc_tex = _load_vfx_texture_safe(LIGHTNING_SLASH_ARC_PATH)
	return _lightning_slash_arc_tex

static func get_lightning_slash_jitter_texture() -> Texture2D:
	if _lightning_slash_jitter_tex != null:
		return _lightning_slash_jitter_tex
	_lightning_slash_jitter_tex = _load_vfx_texture_safe(LIGHTNING_SLASH_JITTER_PATH)
	return _lightning_slash_jitter_tex

static func get_lightning_slash_lut() -> GradientTexture1D:
	if _lightning_slash_lut != null:
		return _lightning_slash_lut
	# 纯自然冷蓝白色阶：透明 -> 深海天蓝 -> 冰亮电蓝 -> 浅冰蓝 -> 仅最亮电芯白炽（压低 R 通道、去紫防糊白）
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.00, 0.12, 0.30, 0.54, 0.76, 0.91, 1.00])
	grad.colors = PackedColorArray([
		Color(0.005, 0.05, 0.20, 0.00),
		Color(0.015, 0.18, 0.58, 0.34),
		Color(0.035, 0.36, 0.88, 0.76),
		Color(0.090, 0.58, 0.98, 0.90),
		Color(0.280, 0.78, 1.00, 0.96),
		Color(0.680, 0.92, 1.00, 1.00),
		Color(0.940, 0.98, 1.00, 1.00),
	])
	var lut: GradientTexture1D = GradientTexture1D.new()
	lut.width = 256
	lut.gradient = grad
	_lightning_slash_lut = lut
	return _lightning_slash_lut

static func get_ice_slash_arc_texture() -> Texture2D:
	if _ice_slash_arc_tex != null:
		return _ice_slash_arc_tex
	_ice_slash_arc_tex = _load_vfx_texture_safe(ICE_SLASH_ARC_PATH)
	return _ice_slash_arc_tex

static func get_ice_crystal_noise_texture() -> Texture2D:
	if _ice_crystal_noise_tex != null:
		return _ice_crystal_noise_tex
	_ice_crystal_noise_tex = _load_vfx_texture_safe(ICE_CRYSTAL_NOISE_PATH)
	return _ice_crystal_noise_tex

static func get_ice_slash_lut() -> GradientTexture1D:
	if _ice_slash_lut != null:
		return _ice_slash_lut
	# 冰川冷银白 + 冷岩青灰阴影色盘（彻底去海水青绿，也远离电光蓝/紫）：
	# 透明 -> 冷岩暗影 #345368 -> 暗面青灰 #4A7088 -> 磨砂冰层 #9AD0E2 -> 浅冰灰青 #BFE8F5 -> 冷霜白 #F7FCFF -> #FFFFFF
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.00, 0.15, 0.36, 0.62, 0.80, 0.93, 1.00])
	grad.colors = PackedColorArray([
		Color(0.140, 0.240, 0.320, 0.00),
		Color(0.204, 0.325, 0.408, 0.88),
		Color(0.290, 0.439, 0.533, 0.92),
		Color(0.604, 0.816, 0.886, 0.96),
		Color(0.749, 0.910, 0.961, 0.98),
		Color(0.969, 0.988, 1.000, 1.00),
		Color(1.000, 1.000, 1.000, 1.00),
	])
	var lut: GradientTexture1D = GradientTexture1D.new()
	lut.width = 256
	lut.gradient = grad
	_ice_slash_lut = lut
	return _ice_slash_lut

static func get_ice_shard_3d_mesh() -> ArrayMesh:
	_ensure_ice_slash_master_resources()
	return _ice_slash_shard_mesh

static func get_ice_mist_quad_mesh() -> QuadMesh:
	_ensure_ice_slash_master_resources()
	return _ice_slash_mist_quad_mesh

static func get_ice_frost_flake_quad_mesh() -> Mesh:
	_ensure_ice_slash_master_resources()
	return _ice_frost_flake_quad_mesh

static func get_ice_spike_cluster_mesh() -> ArrayMesh:
	_ensure_ice_slash_master_resources()
	return _ice_spike_cluster_mesh

static func get_sword_pierce_fire_flow_texture() -> Texture2D:
	if _sword_pierce_fire_flow_tex != null:
		return _sword_pierce_fire_flow_tex
	_sword_pierce_fire_flow_tex = _load_vfx_texture_safe(SWORD_PIERCE_FIRE_FLOW_PATH)
	return _sword_pierce_fire_flow_tex

static func get_sword_pierce_lightning_flow_texture() -> Texture2D:
	if _sword_pierce_lightning_flow_tex != null:
		return _sword_pierce_lightning_flow_tex
	_sword_pierce_lightning_flow_tex = _load_vfx_texture_safe(SWORD_PIERCE_LIGHTNING_FLOW_PATH)
	return _sword_pierce_lightning_flow_tex

static func get_sword_pierce_ice_spear_texture() -> Texture2D:
	if _sword_pierce_ice_spear_tex != null:
		return _sword_pierce_ice_spear_tex
	_sword_pierce_ice_spear_tex = _load_vfx_texture_safe(SWORD_PIERCE_ICE_SPEAR_PATH)
	return _sword_pierce_ice_spear_tex

static func get_slam_ice_frost_cracks_texture() -> Texture2D:
	if _slam_ice_frost_cracks_tex != null:
		return _slam_ice_frost_cracks_tex
	_slam_ice_frost_cracks_tex = _load_vfx_texture_safe(SLAM_ICE_FROST_CRACKS_PATH)
	return _slam_ice_frost_cracks_tex

static func get_ink_slash_arc_texture() -> Texture2D:
	if _ink_slash_arc_tex != null:
		return _ink_slash_arc_tex
	_ink_slash_arc_tex = _load_vfx_texture_safe(INK_SLASH_ARC_PATH)
	return _ink_slash_arc_tex

static func get_ink_brush_noise_texture() -> Texture2D:
	if _ink_brush_noise_tex != null:
		return _ink_brush_noise_tex
	_ink_brush_noise_tex = _load_vfx_texture_safe(INK_BRUSH_NOISE_PATH)
	return _ink_brush_noise_tex

static func get_ink_marble_flow_texture() -> Texture2D:
	if _ink_marble_flow_tex != null:
		return _ink_marble_flow_tex
	_ink_marble_flow_tex = _load_vfx_texture_safe(INK_MARBLE_FLOW_PATH)
	return _ink_marble_flow_tex

static func get_sword_pierce_ink_spear_texture() -> Texture2D:
	if _sword_pierce_ink_spear_tex != null:
		return _sword_pierce_ink_spear_tex
	_sword_pierce_ink_spear_tex = _load_vfx_texture_safe(SWORD_PIERCE_INK_SPEAR_PATH)
	return _sword_pierce_ink_spear_tex

static func get_slam_ink_splash_texture() -> Texture2D:
	if _slam_ink_splash_tex != null:
		return _slam_ink_splash_tex
	_slam_ink_splash_tex = _load_vfx_texture_safe(SLAM_INK_SPLASH_PATH)
	return _slam_ink_splash_tex

static func get_sword_pierce_noise_texture() -> Texture2D:
	if _sword_pierce_noise_tex != null:
		return _sword_pierce_noise_tex
	_sword_pierce_noise_tex = _load_vfx_texture_safe(SWORD_PIERCE_NOISE_PATH)
	return _sword_pierce_noise_tex

static func get_sword_pierce_burst_texture() -> Texture2D:
	if _sword_pierce_burst_tex != null:
		return _sword_pierce_burst_tex
	_sword_pierce_burst_tex = _load_vfx_texture_safe(SWORD_PIERCE_BURST_PATH)
	return _sword_pierce_burst_tex

static func get_sword_pierce_dark_smoke_texture() -> Texture2D:
	if _sword_pierce_smoke_tex != null:
		return _sword_pierce_smoke_tex
	_sword_pierce_smoke_tex = _load_vfx_texture_safe(SWORD_PIERCE_DARK_SMOKE_FALLBACK_PATH)
	if _sword_pierce_smoke_tex == null:
		_sword_pierce_smoke_tex = get_fire_slash_smoke_texture()
	return _sword_pierce_smoke_tex

static func get_slam_fire_wave_texture() -> Texture2D:
	if _slam_fire_wave_tex != null:
		return _slam_fire_wave_tex
	_slam_fire_wave_tex = _load_vfx_texture_safe(SLAM_FIRE_WAVE_PATH)
	return _slam_fire_wave_tex

static func get_slam_ground_cracks_texture() -> Texture2D:
	if _slam_ground_cracks_tex != null:
		return _slam_ground_cracks_tex
	_slam_ground_cracks_tex = _load_vfx_texture_safe(SLAM_GROUND_CRACKS_PATH)
	return _slam_ground_cracks_tex

static func get_slam_lightning_bolt_texture() -> Texture2D:
	if _slam_lightning_bolt_tex != null:
		return _slam_lightning_bolt_tex
	_slam_lightning_bolt_tex = _load_vfx_texture_safe(SLAM_LIGHTNING_BOLT_PATH)
	return _slam_lightning_bolt_tex

static func get_slam_lightning_ground_arcs_texture() -> Texture2D:
	if _slam_lightning_ground_arcs_tex != null:
		return _slam_lightning_ground_arcs_tex
	_slam_lightning_ground_arcs_tex = _load_vfx_texture_safe(SLAM_LIGHTNING_GROUND_ARCS_PATH)
	return _slam_lightning_ground_arcs_tex

static func get_res_ice_shatter_burst_texture() -> Texture2D:
	if _res_ice_shatter_burst_tex != null:
		return _res_ice_shatter_burst_tex
	_res_ice_shatter_burst_tex = _load_vfx_texture_safe(RES_ICE_SHATTER_BURST_PATH)
	return _res_ice_shatter_burst_tex

static func get_res_thermal_shock_ring_texture() -> Texture2D:
	if _res_thermal_shock_ring_tex != null:
		return _res_thermal_shock_ring_tex
	_res_thermal_shock_ring_tex = _load_vfx_texture_safe(RES_THERMAL_SHOCK_RING_PATH)
	return _res_thermal_shock_ring_tex

static func get_res_burn_ink_cracks_texture() -> Texture2D:
	if _res_burn_ink_cracks_tex != null:
		return _res_burn_ink_cracks_tex
	_res_burn_ink_cracks_tex = _load_vfx_texture_safe(RES_BURN_INK_CRACKS_PATH)
	return _res_burn_ink_cracks_tex

static func get_res_ink_brush_ring_texture() -> Texture2D:
	if _res_ink_brush_ring_tex != null:
		return _res_ink_brush_ring_tex
	_res_ink_brush_ring_tex = _load_vfx_texture_safe(RES_INK_BRUSH_RING_PATH)
	return _res_ink_brush_ring_tex

static func _get_unit_quad_mesh() -> QuadMesh:
	if _unit_quad_mesh == null:
		_unit_quad_mesh = QuadMesh.new()
		_unit_quad_mesh.size = Vector2(1.0, 1.0)
	return _unit_quad_mesh

static func _get_bottom_pivot_quad_mesh() -> ArrayMesh:
	if _bottom_pivot_quad_mesh != null:
		return _bottom_pivot_quad_mesh
	# 底部锚定在 y = 0、顶部在 y = 1.0 的单位平面（UV.y = 0 在顶，UV.y = 1 在底，适配 fire_burst_plume.png 向上拔高）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p_bl: Vector3 = Vector3(-0.5, 0.0, 0.0)
	var p_br: Vector3 = Vector3(0.5, 0.0, 0.0)
	var p_tr: Vector3 = Vector3(0.5, 1.0, 0.0)
	var p_tl: Vector3 = Vector3(-0.5, 1.0, 0.0)
	st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
	st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_tl)
	st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)
	st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
	st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)
	st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_br)
	_bottom_pivot_quad_mesh = st.commit()
	return _bottom_pivot_quad_mesh

static func _get_crossed_lightning_mesh() -> ArrayMesh:
	if _crossed_lightning_mesh != null:
		return _crossed_lightning_mesh
	# 立体双交叉面片（互呈 60° 夹角，任意俯仰/环绕镜头下均呈现饱满贴图闪电，杜绝单面纸片感）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var angles: Array[float] = [deg_to_rad(-30.0), deg_to_rad(30.0)]
	for ang: float in angles:
		var c: float = cos(ang)
		var s: float = sin(ang)
		var rx: Vector3 = Vector3(c * 0.5, 0.0, s * 0.5)
		var uy: Vector3 = Vector3(0.0, 0.5, 0.0)
		var p_bl: Vector3 = -rx - uy
		var p_br: Vector3 = rx - uy
		var p_tr: Vector3 = rx + uy
		var p_tl: Vector3 = -rx + uy
		st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_tl)
		st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)
		st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)
		st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_br)
	_crossed_lightning_mesh = st.commit()
	return _crossed_lightning_mesh

static func _get_vertical_sky_strike_mesh() -> ArrayMesh:
	if _vertical_sky_strike_mesh != null:
		return _vertical_sky_strike_mesh
	# 正交十字垂直落雷面片（0° 与 90° 两片垂直交叉），底部锚定 y = 0.0、顶部直冲 y = 1.0，适配 9:16 lightning_sky_strike.png
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var angles: Array[float] = [0.0, PI * 0.5]
	for ang: float in angles:
		var c: float = cos(ang)
		var s: float = sin(ang)
		var rx: Vector3 = Vector3(c * 0.5, 0.0, s * 0.5)
		var p_bl: Vector3 = -rx
		var p_br: Vector3 = rx
		var p_tr: Vector3 = rx + Vector3.UP
		var p_tl: Vector3 = -rx + Vector3.UP
		st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_tl)
		st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)
		st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)
		st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_br)
	_vertical_sky_strike_mesh = st.commit()
	return _vertical_sky_strike_mesh

static func _get_thor_crossed_bolt_mesh() -> ArrayMesh:
	if _thor_crossed_bolt_mesh != null:
		return _thor_crossed_bolt_mesh
	# 居中正交双交叉垂直面片（0° 与 90°，显式写入精准面法线支持掠射角防纸片接缝衰减），
	# 底部锚定 y = 0.0、顶部直冲 y = 1.0，UV.y = 0 在天顶、UV.y = 1 在地面，适配 9:16 thor_bolt_01/02/03.png
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var angles: Array[float] = [0.0, PI * 0.5]
	for ang: float in angles:
		var c: float = cos(ang)
		var s: float = sin(ang)
		var rx: Vector3 = Vector3(c * 0.5, 0.0, s * 0.5)
		var nrm: Vector3 = Vector3(-s, 0.0, c)
		var p_bl: Vector3 = -rx
		var p_br: Vector3 = rx
		var p_tr: Vector3 = rx + Vector3.UP
		var p_tl: Vector3 = -rx + Vector3.UP
		st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_tl)
		st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)
		st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)
		st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_br)
	_thor_crossed_bolt_mesh = st.commit()
	return _thor_crossed_bolt_mesh

static func _get_shockwave_refraction_dome_mesh() -> ArrayMesh:
	if _shockwave_refraction_dome_mesh != null:
		return _shockwave_refraction_dome_mesh
	# 低矮扁球壳圆环网格（单位半径 1.0，中心拱起 y=1.0 归一化，外缘贴地 y=0.05，配合 scale.y = 0.70 实现 0.7m 立体拱形折射波）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ANG_SEGS: int = 36
	const RAD_RINGS: int = 10
	for ri: int in range(RAD_RINGS):
		var r0: float = float(ri) / float(RAD_RINGS)
		var r1: float = float(ri + 1) / float(RAD_RINGS)
		var y0: float = 0.05 + 0.95 * pow(maxf(cos(r0 * PI * 0.5), 0.0), 1.30)
		var y1: float = 0.05 + 0.95 * pow(maxf(cos(r1 * PI * 0.5), 0.0), 1.30)
		for ai: int in range(ANG_SEGS):
			var a0: float = (float(ai) / float(ANG_SEGS)) * TAU
			var a1: float = (float(ai + 1) / float(ANG_SEGS)) * TAU
			var c0: float = cos(a0)
			var s0: float = sin(a0)
			var c1: float = cos(a1)
			var s1: float = sin(a1)
			var p00: Vector3 = Vector3(c0 * r0, y0, s0 * r0)
			var p10: Vector3 = Vector3(c0 * r1, y1, s0 * r1)
			var p11: Vector3 = Vector3(c1 * r1, y1, s1 * r1)
			var p01: Vector3 = Vector3(c1 * r0, y0, s1 * r0)
			var uv00: Vector2 = Vector2(p00.x * 0.5 + 0.5, p00.z * 0.5 + 0.5)
			var uv10: Vector2 = Vector2(p10.x * 0.5 + 0.5, p10.z * 0.5 + 0.5)
			var uv11: Vector2 = Vector2(p11.x * 0.5 + 0.5, p11.z * 0.5 + 0.5)
			var uv01: Vector2 = Vector2(p01.x * 0.5 + 0.5, p01.z * 0.5 + 0.5)
			st.set_color(Color.WHITE); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(uv10); st.add_vertex(p10)
			st.set_color(Color.WHITE); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(uv01); st.add_vertex(p01)
	_shockwave_refraction_dome_mesh = st.commit()
	return _shockwave_refraction_dome_mesh

static func _get_shockwave_torn_cone_mesh() -> ArrayMesh:
	if _shockwave_torn_cone_mesh != null:
		return _shockwave_torn_cone_mesh
	# 略微上翘的低矮锥环面（半径 1.0，内圈贴地 y=0.06 -> 外缘微上翘至 y=0.28，承托不规则撕裂气浪贴图）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ANG_SEGS: int = 36
	const RAD_RINGS: int = 6
	for ri: int in range(RAD_RINGS):
		var r0: float = float(ri) / float(RAD_RINGS)
		var r1: float = float(ri + 1) / float(RAD_RINGS)
		var y0: float = 0.06 + 0.24 * pow(r0, 1.45)
		var y1: float = 0.06 + 0.24 * pow(r1, 1.45)
		for ai: int in range(ANG_SEGS):
			var a0: float = (float(ai) / float(ANG_SEGS)) * TAU
			var a1: float = (float(ai + 1) / float(ANG_SEGS)) * TAU
			var c0: float = cos(a0)
			var s0: float = sin(a0)
			var c1: float = cos(a1)
			var s1: float = sin(a1)
			var p00: Vector3 = Vector3(c0 * r0, y0, s0 * r0)
			var p10: Vector3 = Vector3(c0 * r1, y1, s0 * r1)
			var p11: Vector3 = Vector3(c1 * r1, y1, s1 * r1)
			var p01: Vector3 = Vector3(c1 * r0, y0, s1 * r0)
			var uv00: Vector2 = Vector2(p00.x * 0.5 + 0.5, p00.z * 0.5 + 0.5)
			var uv10: Vector2 = Vector2(p10.x * 0.5 + 0.5, p10.z * 0.5 + 0.5)
			var uv11: Vector2 = Vector2(p11.x * 0.5 + 0.5, p11.z * 0.5 + 0.5)
			var uv01: Vector2 = Vector2(p01.x * 0.5 + 0.5, p01.z * 0.5 + 0.5)
			st.set_color(Color.WHITE); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(uv10); st.add_vertex(p10)
			st.set_color(Color.WHITE); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(uv01); st.add_vertex(p01)
	_shockwave_torn_cone_mesh = st.commit()
	return _shockwave_torn_cone_mesh

static func _get_weapon_fire_thread_mesh() -> ArrayMesh:
	if _weapon_fire_thread_mesh != null:
		return _weapon_fire_thread_mesh
	# 沿武器本地 +Y（剑柄 -> 剑尖）紧贴刀刃的正交薄火丝网格，UV.x 沿剑身 0..1，UV.y 沿刃宽 0..1
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS: int = 8
	for plane_i: int in range(2):
		for i: int in range(SEGS):
			var u0: float = float(i) / float(SEGS)
			var u1: float = float(i + 1) / float(SEGS)
			var y0: float = lerpf(0.14, 1.04, u0)
			var y1: float = lerpf(0.14, 1.04, u1)
			var w0: float = lerpf(0.055, 0.085, sin(u0 * PI))
			var w1: float = lerpf(0.055, 0.085, sin(u1 * PI))
			var ax0: Vector3 = Vector3(w0, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, w0)
			var ax1: Vector3 = Vector3(w1, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, w1)
			var c0: Color = Color(1.0, 1.0, 1.0, clampf(sin(u0 * PI) * 1.15, 0.12, 1.0))
			var c1: Color = Color(1.0, 1.0, 1.0, clampf(sin(u1 * PI) * 1.15, 0.12, 1.0))
			st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(Vector3(0.0, y0, 0.0) - ax0)
			st.set_color(c0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(Vector3(0.0, y0, 0.0) + ax0)
			st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(Vector3(0.0, y1, 0.0) + ax1)
			st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(Vector3(0.0, y0, 0.0) - ax0)
			st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(Vector3(0.0, y1, 0.0) + ax1)
			st.set_color(c1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(Vector3(0.0, y1, 0.0) - ax1)
	_weapon_fire_thread_mesh = st.commit()
	return _weapon_fire_thread_mesh

static func _create_flame_scale_curve(start_s: float = 0.62, peak_s: float = 1.12, end_s: float = 0.84) -> CurveTexture:
	var curve: Curve = Curve.new()
	curve.max_value = 1.6
	curve.add_point(Vector2(0.0, start_s))
	curve.add_point(Vector2(0.24, peak_s))
	curve.add_point(Vector2(0.72, 1.0))
	curve.add_point(Vector2(1.0, end_s))
	var ct: CurveTexture = CurveTexture.new()
	ct.curve = curve
	return ct

static func _create_smoke_color_ramp(peak_alpha: float = 0.72) -> GradientTexture1D:
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.20, 0.65, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, peak_alpha),
		Color(1.0, 1.0, 1.0, peak_alpha * 0.55),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var gt: GradientTexture1D = GradientTexture1D.new()
	gt.gradient = grad
	return gt

## 启动期一次性缓存全部 Nano Banana VFX 纹理、材质、复用网格与粒子处理材质（严禁战斗帧内重复 load/新建）
static func ensure_vfx_resources_cached() -> void:
	if _resources_cached:
		return
	_resources_cached = true

	get_streak_noise_texture()
	get_radial_noise_texture()
	get_soft_smoke_texture()
	get_nb_fire_ribbon_texture()
	get_nb_fire_plume_texture()
	get_nb_lightning_sky_strike_texture()
	get_nb_lightning_blade_arc_texture()
	get_nb_lightning_target_wrap_texture()
	get_nb_lightning_texture(0)
	get_nb_lightning_texture(1)
	get_fire_smoke_texture()
	get_nb_thor_bolt_textures()
	get_nb_ground_dust_shockwave_texture()
	get_scorch_decal_albedo_texture()
	get_scorch_decal_emission_texture()
	get_fire_slash_flow_texture()
	get_fire_slash_erosion_texture()
	get_fire_slash_smoke_texture()
	get_fire_slash_blackbody_lut()
	_ensure_fire_slash_master_resources()
	get_lightning_slash_arc_texture()
	get_lightning_slash_jitter_texture()
	get_lightning_slash_lut()
	_ensure_lightning_slash_master_resources()
	get_ice_slash_arc_texture()
	get_ice_crystal_noise_texture()
	get_ice_slash_lut()
	_ensure_ice_slash_master_resources()
	_get_unit_quad_mesh()
	_get_bottom_pivot_quad_mesh()
	_get_crossed_lightning_mesh()
	_get_vertical_sky_strike_mesh()
	_get_thor_crossed_bolt_mesh()
	_get_shockwave_refraction_dome_mesh()
	_get_shockwave_torn_cone_mesh()
	_get_cross_beam_mesh()
	_get_cone_ring_mesh()
	_get_rock_chunk_mesh()
	_get_pillar_mesh()
	_get_weapon_fire_thread_mesh()

	_smoke_scale_curve_tex = _create_flame_scale_curve(0.56, 1.08, 1.38)
	_smoke_color_ramp_tex = _create_smoke_color_ramp(0.76)

	# 暗炭灰柔边热烟共享材质（使用预处理透明底 dark_smoke_wisp.png，blend_mix 托底绝不出黑块）
	_dark_smoke_mat = StandardMaterial3D.new()
	_dark_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dark_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dark_smoke_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_dark_smoke_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_dark_smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_dark_smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_dark_smoke_mat.billboard_keep_scale = true
	_dark_smoke_mat.vertex_color_use_as_albedo = true
	_dark_smoke_mat.albedo_texture = _nb_dark_smoke_tex
	_dark_smoke_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.36)
	_dark_smoke_mat.render_priority = 2

	_fire_aftermath_smoke_mat = _dark_smoke_mat.duplicate() as StandardMaterial3D
	_fire_aftermath_smoke_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.26)
	_fire_aftermath_smoke_mat.render_priority = 2

	_fire_ember_mat = StandardMaterial3D.new()
	_fire_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fire_ember_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fire_ember_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_fire_ember_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_fire_ember_mat.albedo_color = Color(1.0, 0.88, 0.56, 0.94)
	_fire_ember_mat.emission_enabled = true
	_fire_ember_mat.emission = Color(1.0, 0.40, 0.06)
	_fire_ember_mat.emission_energy_multiplier = 1.45
	_fire_ember_mat.render_priority = 5

	_lightning_spark_mat = StandardMaterial3D.new()
	_lightning_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lightning_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lightning_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_lightning_spark_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_lightning_spark_mat.albedo_color = Color(0.76, 0.92, 1.0, 0.96)
	_lightning_spark_mat.emission_enabled = true
	_lightning_spark_mat.emission = Color(0.043, 0.298, 0.878).lerp(Color(0.271, 0.722, 1.0), 0.68)
	_lightning_spark_mat.emission_energy_multiplier = 2.25
	_lightning_spark_mat.render_priority = 6

	# 武器刃身炽化暖橙边缘微光叠加材质 + 贴刃真实流火薄片材质
	_weapon_fire_overlay_mat = StandardMaterial3D.new()
	_weapon_fire_overlay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_weapon_fire_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_weapon_fire_overlay_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_weapon_fire_overlay_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_weapon_fire_overlay_mat.albedo_color = Color(1.0, 0.42, 0.08, 0.18)
	_weapon_fire_overlay_mat.emission_enabled = true
	_weapon_fire_overlay_mat.emission = Color(1.0, 0.384, 0.063)
	_weapon_fire_overlay_mat.emission_energy_multiplier = 1.65
	_weapon_fire_overlay_mat.rim_enabled = true
	_weapon_fire_overlay_mat.rim = 1.0
	_weapon_fire_overlay_mat.rim_tint = 1.0

	_weapon_fire_thread_mat = ShaderMaterial.new()
	_weapon_fire_thread_mat.shader = SLASH_RIBBON_SHADER
	_weapon_fire_thread_mat.set_shader_parameter("core_color", Color(1.0, 0.965, 0.800))
	_weapon_fire_thread_mat.set_shader_parameter("edge_color", Color(1.0, 0.384, 0.063))
	_weapon_fire_thread_mat.set_shader_parameter("mid_color", Color(0.86, 0.19, 0.025))
	_weapon_fire_thread_mat.set_shader_parameter("ink_edge_color", Color(0.361, 0.047, 0.012))
	_weapon_fire_thread_mat.set_shader_parameter("effect_mode", 1)
	_weapon_fire_thread_mat.set_shader_parameter("fire_layer", 2)
	_weapon_fire_thread_mat.set_shader_parameter("fire_ribbon_tex", _nb_fire_ribbon_tex)
	_weapon_fire_thread_mat.set_shader_parameter("noise_tex", _streak_noise_tex)
	_weapon_fire_thread_mat.set_shader_parameter("dissolve_progress", 0.06)
	_weapon_fire_thread_mat.set_shader_parameter("streak_density", 11.0)
	_weapon_fire_thread_mat.set_shader_parameter("streak_stretch", 1.8)
	_weapon_fire_thread_mat.set_shader_parameter("flow_speed", 7.2)
	_weapon_fire_thread_mat.set_shader_parameter("tail_fray", 1.25)
	_weapon_fire_thread_mat.set_shader_parameter("razor_position", 0.50)
	_weapon_fire_thread_mat.set_shader_parameter("razor_width", 0.08)
	_weapon_fire_thread_mat.set_shader_parameter("core_hdr", 1.42)
	_weapon_fire_thread_mat.set_shader_parameter("edge_hdr", 1.08)
	_weapon_fire_thread_mat.set_shader_parameter("ink_edge_color", Color(0.290, 0.039, 0.008))
	_weapon_fire_thread_mat.set_shader_parameter("ink_edge_strength", 0.72)
	_weapon_fire_thread_mat.set_shader_parameter("opacity_scale", 0.86)
	_weapon_fire_thread_mat.render_priority = 3

	# 共享粒子网格（严禁运行时重复构造 QuadMesh / BoxMesh）
	_fire_smoke_quad_mesh = QuadMesh.new()
	_fire_smoke_quad_mesh.size = Vector2(0.95, 0.85)
	_fire_smoke_quad_mesh.material = _dark_smoke_mat

	_fire_aftermath_smoke_quad_mesh = QuadMesh.new()
	_fire_aftermath_smoke_quad_mesh.size = Vector2(0.76, 0.68)
	_fire_aftermath_smoke_quad_mesh.material = _fire_aftermath_smoke_mat

	_fire_ember_box_mesh = BoxMesh.new()
	_fire_ember_box_mesh.size = Vector3(0.012, 0.14, 0.012)
	_fire_ember_box_mesh.material = _fire_ember_mat

	_fire_aftermath_ember_box_mesh = BoxMesh.new()
	_fire_aftermath_ember_box_mesh.size = Vector3(0.012, 0.038, 0.012)
	_fire_aftermath_ember_box_mesh.material = _fire_ember_mat

	_lightning_spark_box_mesh = BoxMesh.new()
	_lightning_spark_box_mesh.size = Vector3(0.015, 0.24, 0.015)
	_lightning_spark_box_mesh.material = _lightning_spark_mat

	# 预建共享 ParticleProcessMaterial（火星、电花与战后轻烟余烬）
	_fire_burst_ember_proc = ParticleProcessMaterial.new()
	_fire_burst_ember_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	_fire_burst_ember_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_fire_burst_ember_proc.emission_sphere_radius = 0.48
	_fire_burst_ember_proc.direction = Vector3.UP
	_fire_burst_ember_proc.spread = 72.0
	_fire_burst_ember_proc.initial_velocity_min = 3.2
	_fire_burst_ember_proc.initial_velocity_max = 7.2
	_fire_burst_ember_proc.gravity = Vector3(0.0, -5.2, 0.0)
	_fire_burst_ember_proc.damping_min = 3.5
	_fire_burst_ember_proc.damping_max = 5.8
	_fire_burst_ember_proc.scale_min = 0.72
	_fire_burst_ember_proc.scale_max = 1.15
	_fire_burst_ember_proc.color = Color(1.0, 0.94, 0.74)

	_resonance_ember_proc = ParticleProcessMaterial.new()
	_resonance_ember_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	_resonance_ember_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_resonance_ember_proc.emission_sphere_radius = 0.50
	_resonance_ember_proc.direction = Vector3.UP
	_resonance_ember_proc.spread = 68.0
	_resonance_ember_proc.initial_velocity_min = 3.4
	_resonance_ember_proc.initial_velocity_max = 7.6
	_resonance_ember_proc.gravity = Vector3(0.0, -5.8, 0.0)
	_resonance_ember_proc.damping_min = 4.0
	_resonance_ember_proc.damping_max = 6.5
	_resonance_ember_proc.scale_min = 0.72
	_resonance_ember_proc.scale_max = 1.18
	_resonance_ember_proc.color = Color(1.0, 0.95, 0.76)

	# 挥砍/突刺伴生细小拉伸火星（方向统一为 -Z，使用时旋转节点朝切线方向，实现零分配共享）
	_slash_fire_spark_proc = ParticleProcessMaterial.new()
	_slash_fire_spark_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	_slash_fire_spark_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_slash_fire_spark_proc.emission_sphere_radius = 0.24
	_slash_fire_spark_proc.direction = Vector3(0.0, 0.22, -1.0).normalized()
	_slash_fire_spark_proc.spread = 34.0
	_slash_fire_spark_proc.initial_velocity_min = 4.2
	_slash_fire_spark_proc.initial_velocity_max = 9.4
	_slash_fire_spark_proc.gravity = Vector3(0.0, 1.15, 0.0)
	_slash_fire_spark_proc.damping_min = 5.5
	_slash_fire_spark_proc.damping_max = 9.5
	_slash_fire_spark_proc.scale_min = 0.62
	_slash_fire_spark_proc.scale_max = 1.08
	_slash_fire_spark_proc.color = Color(1.0, 0.95, 0.76)

	_pierce_fire_spark_proc = ParticleProcessMaterial.new()
	_pierce_fire_spark_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	_pierce_fire_spark_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pierce_fire_spark_proc.emission_sphere_radius = 0.16
	_pierce_fire_spark_proc.direction = Vector3(0.0, 0.08, -1.0).normalized()
	_pierce_fire_spark_proc.spread = 28.0
	_pierce_fire_spark_proc.initial_velocity_min = 5.6
	_pierce_fire_spark_proc.initial_velocity_max = 11.8
	_pierce_fire_spark_proc.gravity = Vector3(0.0, 0.85, 0.0)
	_pierce_fire_spark_proc.damping_min = 6.5
	_pierce_fire_spark_proc.damping_max = 11.0
	_pierce_fire_spark_proc.scale_min = 0.68
	_pierce_fire_spark_proc.scale_max = 1.15
	_pierce_fire_spark_proc.color = Color(1.0, 0.95, 0.76)

	_lightning_accent_spark_proc = ParticleProcessMaterial.new()
	_lightning_accent_spark_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	_lightning_accent_spark_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_lightning_accent_spark_proc.emission_sphere_radius = 0.28
	_lightning_accent_spark_proc.direction = Vector3(0.0, 0.18, -1.0).normalized()
	_lightning_accent_spark_proc.spread = 78.0
	_lightning_accent_spark_proc.initial_velocity_min = 7.4
	_lightning_accent_spark_proc.initial_velocity_max = 14.2
	_lightning_accent_spark_proc.gravity = Vector3.ZERO
	_lightning_accent_spark_proc.damping_min = 12.0
	_lightning_accent_spark_proc.damping_max = 18.0
	_lightning_accent_spark_proc.scale_min = 0.68
	_lightning_accent_spark_proc.scale_max = 1.18
	_lightning_accent_spark_proc.color = Color(0.95, 0.99, 1.0)

	_aftermath_smoke_proc = ParticleProcessMaterial.new()
	_aftermath_smoke_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_aftermath_smoke_proc.emission_ring_axis = Vector3.UP
	_aftermath_smoke_proc.emission_ring_height = 0.06
	_aftermath_smoke_proc.emission_ring_radius = 1.35
	_aftermath_smoke_proc.emission_ring_inner_radius = 0.25
	_aftermath_smoke_proc.direction = Vector3.UP
	_aftermath_smoke_proc.spread = 22.0
	_aftermath_smoke_proc.initial_velocity_min = 0.18
	_aftermath_smoke_proc.initial_velocity_max = 0.44
	_aftermath_smoke_proc.gravity = Vector3(0.0, 0.18, 0.0)
	_aftermath_smoke_proc.damping_min = 0.6
	_aftermath_smoke_proc.damping_max = 1.4
	_aftermath_smoke_proc.angle_min = -180.0
	_aftermath_smoke_proc.angle_max = 180.0
	_aftermath_smoke_proc.scale_min = 0.55
	_aftermath_smoke_proc.scale_max = 0.92
	_aftermath_smoke_proc.scale_curve = _smoke_scale_curve_tex
	_aftermath_smoke_proc.color_ramp = _smoke_color_ramp_tex

	_aftermath_ember_proc = ParticleProcessMaterial.new()
	_aftermath_ember_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	_aftermath_ember_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_aftermath_ember_proc.emission_ring_axis = Vector3.UP
	_aftermath_ember_proc.emission_ring_height = 0.08
	_aftermath_ember_proc.emission_ring_radius = 1.40
	_aftermath_ember_proc.emission_ring_inner_radius = 0.15
	_aftermath_ember_proc.direction = Vector3.UP
	_aftermath_ember_proc.spread = 28.0
	_aftermath_ember_proc.initial_velocity_min = 0.35
	_aftermath_ember_proc.initial_velocity_max = 0.95
	_aftermath_ember_proc.gravity = Vector3(0.0, 0.45, 0.0)
	_aftermath_ember_proc.damping_min = 0.8
	_aftermath_ember_proc.damping_max = 1.8
	_aftermath_ember_proc.scale_min = 0.60
	_aftermath_ember_proc.scale_max = 1.05
	_aftermath_ember_proc.color = Color(1.0, 0.62, 0.16)

	# 冲击波同步贴地水平 360° 高速外飞炽橙火星与蓝白微电粒（启动期预建共享）
	_shockwave_ground_ember_proc = ParticleProcessMaterial.new()
	_shockwave_ground_ember_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	_shockwave_ground_ember_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_shockwave_ground_ember_proc.emission_ring_axis = Vector3.UP
	_shockwave_ground_ember_proc.emission_ring_height = 0.06
	_shockwave_ground_ember_proc.emission_ring_radius = 0.55
	_shockwave_ground_ember_proc.emission_ring_inner_radius = 0.20
	_shockwave_ground_ember_proc.direction = Vector3(0.0, 0.14, 0.0)
	_shockwave_ground_ember_proc.spread = 180.0
	_shockwave_ground_ember_proc.flatness = 0.88
	_shockwave_ground_ember_proc.initial_velocity_min = 6.2
	_shockwave_ground_ember_proc.initial_velocity_max = 11.4
	_shockwave_ground_ember_proc.gravity = Vector3(0.0, -4.8, 0.0)
	_shockwave_ground_ember_proc.damping_min = 4.2
	_shockwave_ground_ember_proc.damping_max = 7.4
	_shockwave_ground_ember_proc.scale_min = 0.72
	_shockwave_ground_ember_proc.scale_max = 1.18
	_shockwave_ground_ember_proc.color = Color(1.0, 0.82, 0.42)

	_shockwave_ground_spark_proc = ParticleProcessMaterial.new()
	_shockwave_ground_spark_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	_shockwave_ground_spark_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_shockwave_ground_spark_proc.emission_ring_axis = Vector3.UP
	_shockwave_ground_spark_proc.emission_ring_height = 0.08
	_shockwave_ground_spark_proc.emission_ring_radius = 0.50
	_shockwave_ground_spark_proc.emission_ring_inner_radius = 0.18
	_shockwave_ground_spark_proc.direction = Vector3(0.0, 0.12, 0.0)
	_shockwave_ground_spark_proc.spread = 180.0
	_shockwave_ground_spark_proc.flatness = 0.90
	_shockwave_ground_spark_proc.initial_velocity_min = 7.0
	_shockwave_ground_spark_proc.initial_velocity_max = 12.6
	_shockwave_ground_spark_proc.gravity = Vector3(0.0, -2.6, 0.0)
	_shockwave_ground_spark_proc.damping_min = 5.5
	_shockwave_ground_spark_proc.damping_max = 9.0
	_shockwave_ground_spark_proc.scale_min = 0.56
	_shockwave_ground_spark_proc.scale_max = 0.96
	_shockwave_ground_spark_proc.color = Color(0.84, 0.96, 1.0)

static func _schedule_node_free(node: Node, delay_sec: float, ignore_time_scale: bool = false) -> void:
	if not is_instance_valid(node):
		return
	var tw: Tween = node.create_tween()
	if ignore_time_scale:
		tw.set_ignore_time_scale(true)
	tw.tween_interval(maxf(delay_sec, 0.02))
	tw.tween_callback(node.queue_free)

# ==============================================================================
# 1A-Pool. 固定点光源池（强制 shadow_enabled = false）、焦痕 Decal 池（上限 3 张）与闪电网格池
# ==============================================================================

static func _prune_pool_nodes(pool: Array[Dictionary], key: String) -> void:
	for i: int in range(pool.size() - 1, -1, -1):
		var entry: Dictionary = pool[i]
		var obj: Variant = entry.get(key, null)
		if not (obj is Node) or not is_instance_valid(obj):
			pool.remove_at(i)

# ==============================================================================
# 1A-Duck. 共鸣触发「视觉让位（Visual Ducking）」：
#   - 仅追踪普通招式刀光/残留火尾/受击微粒弱引用（绝不登记右键分身本体与共鸣特效本身）
#   - 触发共鸣同一帧调用 duck_ambient_combat_vfx(pos, 4.5)：0.06s 内迅速压暗至 0.15 并加速收尾
# ==============================================================================

static func register_ambient_combat_vfx(node: Node3D, materials: Array[ShaderMaterial] = [],
		is_particle: bool = false, pos_ref: Node3D = null) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(node):
		return
	if _ambient_vfx_entries.size() > 96:
		_prune_ambient_vfx_entries()
	var mat_refs: Array[WeakRef] = []
	for m: ShaderMaterial in materials:
		if m != null:
			mat_refs.append(weakref(m))
	for existing: Dictionary in _ambient_vfx_entries:
		var er: WeakRef = existing.get("node_ref", null) as WeakRef
		if er != null and er.get_ref() == node:
			existing["pos_ref"] = weakref(pos_ref) if is_instance_valid(pos_ref) else weakref(node)
			existing["mat_refs"] = mat_refs
			existing["is_particle"] = is_particle
			existing["ducked"] = false
			return
	_ambient_vfx_entries.append({
		"node_ref": weakref(node),
		"pos_ref": weakref(pos_ref) if is_instance_valid(pos_ref) else weakref(node),
		"mat_refs": mat_refs,
		"is_particle": is_particle,
		"ducked": false,
	})

static func _prune_ambient_vfx_entries() -> void:
	for i: int in range(_ambient_vfx_entries.size() - 1, -1, -1):
		var entry: Dictionary = _ambient_vfx_entries[i]
		var n_ref: WeakRef = entry.get("node_ref", null) as WeakRef
		var n_obj: Object = n_ref.get_ref() if n_ref != null else null
		if not (n_obj is Node3D) or not is_instance_valid(n_obj):
			_ambient_vfx_entries.remove_at(i)

static func duck_ambient_combat_vfx(center: Vector3, radius: float = 4.5) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_prune_ambient_vfx_entries()
	var r_sq: float = maxf(radius, 0.5) * maxf(radius, 0.5)
	for entry: Dictionary in _ambient_vfx_entries:
		if bool(entry.get("ducked", false)):
			continue
		var n_ref: WeakRef = entry.get("node_ref", null) as WeakRef
		var n_obj: Object = n_ref.get_ref() if n_ref != null else null
		if not (n_obj is Node3D) or not is_instance_valid(n_obj):
			continue
		var node: Node3D = n_obj as Node3D
		if not node.is_inside_tree():
			continue
		var p_ref: WeakRef = entry.get("pos_ref", null) as WeakRef
		var p_obj: Object = p_ref.get_ref() if p_ref != null else null
		var check_pos: Vector3 = (p_obj as Node3D).global_position if (p_obj is Node3D and is_instance_valid(p_obj) and (p_obj as Node3D).is_inside_tree()) else node.global_position
		if check_pos.distance_squared_to(center) > r_sq:
			continue

		entry["ducked"] = true
		var is_particle: bool = bool(entry.get("is_particle", false))
		if is_particle:
			if node is GPUParticles3D:
				(node as GPUParticles3D).emitting = false
			elif node is CPUParticles3D:
				(node as CPUParticles3D).emitting = false
			var ptw: Tween = node.create_tween()
			ptw.set_ignore_time_scale(true)
			ptw.tween_property(node, "scale", Vector3.ONE * 0.15, 0.06).set_ease(Tween.EASE_OUT)
			ptw.tween_callback(func() -> void:
				if is_instance_valid(node):
					node.visible = false
			)
			continue

		var live_mats: Array[ShaderMaterial] = []
		var raw_mat_refs: Array = entry.get("mat_refs", []) as Array
		for mr_var: Variant in raw_mat_refs:
			var mr: WeakRef = mr_var as WeakRef
			var m_obj: Object = mr.get_ref() if mr != null else null
			if m_obj is ShaderMaterial:
				live_mats.append(m_obj as ShaderMaterial)

		if not live_mats.is_empty():
			var start_opacities: Array[float] = []
			var start_dissolves: Array[float] = []
			for m: ShaderMaterial in live_mats:
				var op_v: Variant = m.get_shader_parameter("opacity_scale")
				var ds_v: Variant = m.get_shader_parameter("dissolve_progress")
				start_opacities.append(float(op_v) if (op_v is float or op_v is int) else 0.92)
				start_dissolves.append(float(ds_v) if (ds_v is float or ds_v is int) else 0.0)
			var tw: Tween = node.create_tween()
			tw.set_ignore_time_scale(true)
			tw.tween_method(func(u: float) -> void:
				for idx: int in range(live_mats.size()):
					var sm: ShaderMaterial = live_mats[idx]
					if sm != null:
						sm.set_shader_parameter("opacity_scale", lerpf(start_opacities[idx], 0.15, u))
						sm.set_shader_parameter("dissolve_progress", lerpf(start_dissolves[idx], 0.94, u))
			, 0.0, 1.0, 0.06)
			tw.tween_callback(func() -> void:
				if is_instance_valid(node) and not node.is_in_group("persistent_weapon_trail"):
					node.visible = false
			)
		else:
			var ftw: Tween = node.create_tween()
			ftw.set_ignore_time_scale(true)
			ftw.tween_property(node, "scale", node.scale * 0.20, 0.06).set_ease(Tween.EASE_OUT)
			ftw.tween_callback(func() -> void:
				if is_instance_valid(node):
					node.visible = false
			)

static func _ensure_light_pool(parent: Node) -> void:
	_prune_pool_nodes(_light_pool, "light")
	if not is_instance_valid(parent):
		return
	var host: Node = parent
	var tree: SceneTree = parent.get_tree()
	if tree != null and is_instance_valid(tree.current_scene):
		host = tree.current_scene
	while _light_pool.size() < LIGHT_POOL_CAPACITY:
		var light: OmniLight3D = OmniLight3D.new()
		light.name = "VFXPooledOmniLight_%d" % _light_pool.size()
		light.shadow_enabled = false
		light.visible = false
		light.light_energy = 0.0
		host.add_child(light)
		_light_pool.append({
			"light": light,
			"tween": null,
			"in_use": false,
			"stamp": 0,
		})

## 固定点光源池触发器（强制 shadow_enabled = false，杜绝运行时频繁增删 OmniLight3D 导致集群光表重建）
static func trigger_pooled_flash_light(parent: Node, world_pos: Vector3, color: Color, energy: float,
		omni_range: float, duration: float, ignore_time_scale: bool = false,
		second_color: Color = Color(-1.0, -1.0, -1.0), switch_delay: float = 0.0,
		second_energy: float = -1.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent) or energy <= 0.05:
		return
	_ensure_light_pool(parent)
	if _light_pool.is_empty():
		return
	var chosen_idx: int = -1
	var oldest_stamp: int = 2147483647
	for i: int in range(_light_pool.size()):
		var e: Dictionary = _light_pool[i]
		if not bool(e.get("in_use", false)):
			chosen_idx = i
			break
		var stp: int = int(e.get("stamp", 0))
		if stp < oldest_stamp:
			oldest_stamp = stp
			chosen_idx = i
	if chosen_idx < 0:
		chosen_idx = 0
	var slot: Dictionary = _light_pool[chosen_idx]
	var light: OmniLight3D = slot["light"] as OmniLight3D
	if not is_instance_valid(light):
		return
	var prev_tw: Variant = slot.get("tween", null)
	if prev_tw is Tween and is_instance_valid(prev_tw):
		(prev_tw as Tween).kill()

	_scorch_decal_seq += 1
	slot["stamp"] = _scorch_decal_seq
	slot["in_use"] = true
	light.shadow_enabled = false
	light.light_color = color
	light.light_energy = energy
	light.omni_range = omni_range
	light.global_position = world_pos
	light.visible = true

	var tw: Tween = light.create_tween()
	if ignore_time_scale:
		tw.set_ignore_time_scale(true)
	slot["tween"] = tw
	if second_color.r >= 0.0 and switch_delay > 0.005:
		var e2: float = second_energy if second_energy > 0.0 else energy * 0.8
		tw.tween_property(light, "light_color", second_color, switch_delay)
		tw.parallel().tween_property(light, "light_energy", e2, switch_delay)
		var rem_dur: float = maxf(0.04, duration - switch_delay)
		tw.tween_property(light, "light_energy", 0.0, rem_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(light, "light_energy", 0.0, maxf(0.04, duration)).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.light_energy = 0.0
			light.visible = false
		slot["in_use"] = false
		slot["tween"] = null
	)

static func _resolve_decal_ground_cull_mask(host: Node) -> int:
	if is_instance_valid(host) and host.has_meta("decal_ground_cull_mask"):
		var mask_val: int = int(host.get_meta("decal_ground_cull_mask"))
		if mask_val != 0:
			return mask_val
	return 1

static func _acquire_scorch_decal_entry(parent: Node) -> Dictionary:
	_prune_pool_nodes(_scorch_decal_pool, "decal")
	var host: Node = parent
	var tree: SceneTree = parent.get_tree()
	if tree != null and is_instance_valid(tree.current_scene):
		host = tree.current_scene
	var ground_mask: int = _resolve_decal_ground_cull_mask(host)
	# 优先复用非活跃焦痕贴花
	for entry: Dictionary in _scorch_decal_pool:
		if not bool(entry.get("in_use", false)):
			var reuse_decal: Decal = entry.get("decal", null) as Decal
			if is_instance_valid(reuse_decal):
				reuse_decal.sorting_offset = -10.0
				reuse_decal.cull_mask = ground_mask
			return entry
	# 未满上限（3 张）则创建并入池
	if _scorch_decal_pool.size() < SCORCH_DECAL_MAX_ACTIVE:
		var decal: Decal = Decal.new()
		decal.name = "VFXPooledScorchDecal_%d" % _scorch_decal_pool.size()
		decal.texture_albedo = get_scorch_decal_albedo_texture()
		decal.texture_emission = get_scorch_decal_emission_texture()
		decal.albedo_mix = 1.0
		decal.upper_fade = 0.08
		decal.lower_fade = 0.14
		decal.normal_fade = 0.78
		decal.sorting_offset = -10.0
		decal.cull_mask = ground_mask
		decal.visible = false
		host.add_child(decal)
		var new_entry: Dictionary = {
			"decal": decal,
			"tween": null,
			"in_use": false,
			"stamp": 0,
		}
		_scorch_decal_pool.append(new_entry)
		return new_entry
	# 超出上限 3 张时复用最旧一张
	var oldest: Dictionary = _scorch_decal_pool[0]
	var oldest_stp: int = int(oldest.get("stamp", 0))
	for entry: Dictionary in _scorch_decal_pool:
		var stp: int = int(entry.get("stamp", 0))
		if stp < oldest_stp:
			oldest_stp = stp
			oldest = entry
	var old_tw: Variant = oldest.get("tween", null)
	if old_tw is Tween and is_instance_valid(old_tw):
		(old_tw as Tween).kill()
	oldest["tween"] = null
	var oldest_decal: Decal = oldest.get("decal", null) as Decal
	if is_instance_valid(oldest_decal):
		oldest_decal.sorting_offset = -10.0
		oldest_decal.cull_mask = ground_mask
	return oldest

static func _create_lightning_rig(host: Node, idx: int) -> Dictionary:
	# 池化 Nano Banana 贴图闪电立体面片（双交叉 60° 面片 + vfx_nb_luma.gdshader，彻底替代折线管）
	var root: Node3D = Node3D.new()
	root.name = "VFXPooledLightningPlaneRig_%d" % idx
	root.visible = false
	host.add_child(root)

	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = VFX_NB_LUMA_SHADER
	mat.set_shader_parameter("vfx_tex", get_nb_lightning_blade_arc_texture())
	mat.set_shader_parameter("noise_tex", get_streak_noise_texture())
	mat.set_shader_parameter("color_mode", 0)
	mat.set_shader_parameter("emission_boost", 2.32)
	mat.set_shader_parameter("opacity_scale", 0.98)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("upward_dissolve", 0.0)
	mat.set_shader_parameter("uv_flip", Vector2(1.0, 1.0))
	mat.set_shader_parameter("edge_fade", 0.04)
	mat.render_priority = 6

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _get_crossed_lightning_mesh()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

	return {
		"root": root,
		"mi": mi,
		"mat": mat,
		"in_use": false,
		"tween": null,
		"stamp": 0,
	}

static func _acquire_lightning_rig(parent: Node) -> Dictionary:
	_prune_pool_nodes(_lightning_rig_pool, "root")
	var host: Node = parent
	var tree: SceneTree = parent.get_tree()
	if tree != null and is_instance_valid(tree.current_scene):
		host = tree.current_scene
	for rig: Dictionary in _lightning_rig_pool:
		if not bool(rig.get("in_use", false)):
			_scorch_decal_seq += 1
			rig["stamp"] = _scorch_decal_seq
			rig["in_use"] = true
			return rig
	if _lightning_rig_pool.size() < LIGHTNING_RIG_POOL_MAX:
		var created: Dictionary = _create_lightning_rig(host, _lightning_rig_pool.size())
		_scorch_decal_seq += 1
		created["stamp"] = _scorch_decal_seq
		created["in_use"] = true
		_lightning_rig_pool.append(created)
		return created
	# 复用最旧的贴图闪电面片
	var oldest: Dictionary = _lightning_rig_pool[0]
	var oldest_stp: int = int(oldest.get("stamp", 0))
	for rig: Dictionary in _lightning_rig_pool:
		var stp: int = int(rig.get("stamp", 0))
		if stp < oldest_stp:
			oldest_stp = stp
			oldest = rig
	var old_tw: Variant = oldest.get("tween", null)
	if old_tw is Tween and is_instance_valid(old_tw):
		(old_tw as Tween).kill()
	oldest["tween"] = null
	_scorch_decal_seq += 1
	oldest["stamp"] = _scorch_decal_seq
	oldest["in_use"] = true
	return oldest

static func _release_lightning_rig(rig: Dictionary) -> void:
	var root: Node3D = rig.get("root", null) as Node3D
	if is_instance_valid(root):
		root.visible = false
	rig["in_use"] = false
	rig["tween"] = null

static func _acquire_nb_luma_material(color_mode: int, tex: Texture2D, emission_boost: float = 2.32,
		upward_dissolve: float = 0.0, render_prio: int = 4) -> ShaderMaterial:
	var mat: ShaderMaterial = _nb_luma_mat_pool.pop_back() if not _nb_luma_mat_pool.is_empty() else ShaderMaterial.new()
	mat.shader = VFX_NB_LUMA_SHADER
	mat.set_shader_parameter("vfx_tex", tex)
	mat.set_shader_parameter("noise_tex", get_streak_noise_texture())
	mat.set_shader_parameter("color_mode", color_mode)
	var clamped_boost: float = clampf(emission_boost, 2.10, 2.75) if color_mode == 0 else clampf(emission_boost, 1.30, 1.72)
	mat.set_shader_parameter("emission_boost", clamped_boost)
	mat.set_shader_parameter("opacity_scale", 0.98 if color_mode == 0 else 0.96)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("upward_dissolve", upward_dissolve)
	mat.set_shader_parameter("reveal_top_to_bottom", 1.0)
	mat.set_shader_parameter("collapse_top", 0.0)
	mat.set_shader_parameter("vertical_dissolve", 0.0)
	mat.set_shader_parameter("intensity_scale", 1.0)
	mat.set_shader_parameter("uv_flip", Vector2(1.0, 1.0))
	mat.set_shader_parameter("edge_fade", 0.04 if color_mode == 0 else 0.06)
	mat.set_shader_parameter("edge_fade_y", -1.0)
	mat.set_shader_parameter("grazing_fade", 0.0)
	mat.set_shader_parameter("bolt_sharpness", 0.0)
	mat.set_shader_parameter("dark_rim_strength", 0.66 if color_mode == 1 else 0.0)
	mat.render_priority = render_prio
	return mat

static func _release_nb_luma_material(mat: ShaderMaterial) -> void:
	if mat != null and _nb_luma_mat_pool.size() < 24:
		_nb_luma_mat_pool.append(mat)

static func _acquire_shockwave_refraction_material(refract_strength: float = 0.032,
		rim_alpha: float = 0.11, render_prio: int = 9) -> ShaderMaterial:
	var mat: ShaderMaterial = _shockwave_refraction_mat_pool.pop_back() if not _shockwave_refraction_mat_pool.is_empty() else ShaderMaterial.new()
	mat.shader = SHOCKWAVE_REFRACTION_SHADER
	mat.set_shader_parameter("noise_tex", get_radial_noise_texture())
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("refraction_strength", clampf(refract_strength, 0.022, 0.036))
	mat.set_shader_parameter("wave_radius", 0.84)
	mat.set_shader_parameter("wave_width", 0.115)
	mat.set_shader_parameter("glass_rim_alpha", clampf(rim_alpha, 0.0, 0.14))
	mat.render_priority = maxi(2, render_prio)
	return mat

static func _release_shockwave_refraction_material(mat: ShaderMaterial) -> void:
	if mat != null and _shockwave_refraction_mat_pool.size() < 8:
		_shockwave_refraction_mat_pool.append(mat)

static func _acquire_shockwave_torn_material(peak_alpha: float = 0.30, render_prio: int = 4) -> ShaderMaterial:
	var mat: ShaderMaterial = _shockwave_torn_mat_pool.pop_back() if not _shockwave_torn_mat_pool.is_empty() else ShaderMaterial.new()
	mat.shader = SHOCKWAVE_TORN_BLAST_SHADER
	mat.set_shader_parameter("torn_tex", get_nb_ground_dust_shockwave_texture())
	mat.set_shader_parameter("noise_tex", get_radial_noise_texture())
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("peak_alpha", clampf(peak_alpha, 0.15, 0.34))
	mat.set_shader_parameter("dust_color", Color("9A958E"))
	mat.set_shader_parameter("dust_shadow_color", Color("78736D"))
	mat.set_shader_parameter("dark_rim_strength", 0.28)
	mat.render_priority = maxi(2, render_prio)
	return mat

static func _release_shockwave_torn_material(mat: ShaderMaterial) -> void:
	if mat != null and _shockwave_torn_mat_pool.size() < 8:
		_shockwave_torn_mat_pool.append(mat)

static func _release_slash_ribbon_material(mat: ShaderMaterial) -> void:
	if mat != null and _slash_ribbon_mat_pool.size() < 24:
		_slash_ribbon_mat_pool.append(mat)

static func _release_slash_core_material(mat: ShaderMaterial) -> void:
	if mat != null and _slash_core_mat_pool.size() < 16:
		_slash_core_mat_pool.append(mat)

static func _release_shockwave_material(mat: ShaderMaterial) -> void:
	if mat != null and _shockwave_mat_pool.size() < 20:
		_shockwave_mat_pool.append(mat)

static func _release_starburst_material(mat: ShaderMaterial) -> void:
	if mat != null and _starburst_mat_pool.size() < 20:
		_starburst_mat_pool.append(mat)

## 训练场加载期 2 帧着色器预热（消除首次火刀光、贴图闪电与共鸣爆炸 Vulkan PSO 编译卡顿）
static func prewarm_combat_vfx(parent: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	ensure_vfx_resources_cached()
	_ensure_light_pool(parent)
	var tree: SceneTree = parent.get_tree()
	if tree != null:
		_ensure_resonance_contrast_overlay(tree)

	# 预先填充 ShaderMaterial 池与贴图闪电面片池，避免首次技能/共鸣触发帧分配
	while _slash_ribbon_mat_pool.size() < 6:
		var m_r: ShaderMaterial = ShaderMaterial.new()
		m_r.shader = SLASH_RIBBON_SHADER
		_slash_ribbon_mat_pool.append(m_r)
	while _slash_core_mat_pool.size() < 4:
		var m_c: ShaderMaterial = ShaderMaterial.new()
		m_c.shader = SLASH_CORE_SHADER
		_slash_core_mat_pool.append(m_c)
	while _shockwave_mat_pool.size() < 6:
		var m_w: ShaderMaterial = ShaderMaterial.new()
		m_w.shader = SHOCKWAVE_RING_SHADER
		m_w.render_priority = 2
		_shockwave_mat_pool.append(m_w)
	while _starburst_mat_pool.size() < 4:
		var m_s: ShaderMaterial = ShaderMaterial.new()
		m_s.shader = HIT_STARBURST_SHADER
		_starburst_mat_pool.append(m_s)
	while _nb_luma_mat_pool.size() < 14:
		var m_nb: ShaderMaterial = ShaderMaterial.new()
		m_nb.shader = VFX_NB_LUMA_SHADER
		_nb_luma_mat_pool.append(m_nb)
	while _shockwave_refraction_mat_pool.size() < 4:
		var m_sr: ShaderMaterial = ShaderMaterial.new()
		m_sr.shader = SHOCKWAVE_REFRACTION_SHADER
		m_sr.render_priority = 9
		_shockwave_refraction_mat_pool.append(m_sr)
	while _shockwave_torn_mat_pool.size() < 4:
		var m_st: ShaderMaterial = ShaderMaterial.new()
		m_st.shader = SHOCKWAVE_TORN_BLAST_SHADER
		m_st.render_priority = 4
		_shockwave_torn_mat_pool.append(m_st)
	_prune_pool_nodes(_lightning_rig_pool, "root")
	var host: Node = tree.current_scene if (tree != null and is_instance_valid(tree.current_scene)) else parent
	while _lightning_rig_pool.size() < 8:
		_lightning_rig_pool.append(_create_lightning_rig(host, _lightning_rig_pool.size()))
	# 预建首张焦痕 Decal（初始不可见）
	var pre_decal_entry: Dictionary = _acquire_scorch_decal_entry(parent)
	var pre_decal_node: Decal = pre_decal_entry.get("decal", null) as Decal
	if is_instance_valid(pre_decal_node):
		pre_decal_node.visible = false
	pre_decal_entry["in_use"] = false

	# 在相机视锥内放置 0.001 极微缩预热簇，静默渲染 2 帧迫使 Vulkan 完成全部管线编译
	var prewarm_pos: Vector3 = Vector3(0.0, 0.85, 0.0)
	var vp: Viewport = parent.get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null:
		prewarm_pos = cam.global_position - cam.global_basis.z * 2.8

	var root: Node3D = Node3D.new()
	root.name = "CombatVFXPrewarmRig"
	parent.add_child(root)
	root.global_position = prewarm_pos
	root.scale = Vector3(0.001, 0.001, 0.001)
	root.reset_physics_interpolation()

	# 1. 火刀光（采样 fire_ribbon_strip.png）、雷刀光、默认刀光与核心刀光 Shader 预热
	var arc_m: ArrayMesh = _get_arc_mesh(140.0, 0.85, 1.55)
	for mode_cfg: Dictionary in [
		{"element_type": &"fire", "fire_layer": 1},
		{"element_type": &"fire", "fire_layer": 2},
		{"element_type": &"lightning"},
		{"element_type": &"none"},
	]:
		var mi_r: MeshInstance3D = MeshInstance3D.new()
		mi_r.mesh = arc_m
		mi_r.material_override = create_slash_ribbon_material(mode_cfg)
		mi_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi_r)
	var mi_core: MeshInstance3D = MeshInstance3D.new()
	mi_core.mesh = arc_m
	mi_core.material_override = create_slash_core_material({"element_type": &"fire"})
	mi_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi_core)

	# 2. Nano Banana 粗壮天降主雷柱（lightning_sky_strike.png）、横扫电弧（lightning_blade_arc.png）与真实爆心火浪（color_mode = 1）着色器预热
	var pre_sky_mi: MeshInstance3D = MeshInstance3D.new()
	pre_sky_mi.mesh = _get_vertical_sky_strike_mesh()
	pre_sky_mi.material_override = _acquire_nb_luma_material(0, _nb_lightning_sky_strike_tex, 2.38, 0.0, 6)
	pre_sky_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pre_sky_mi)

	var pre_bolt_mi: MeshInstance3D = MeshInstance3D.new()
	pre_bolt_mi.mesh = _get_crossed_lightning_mesh()
	pre_bolt_mi.material_override = _acquire_nb_luma_material(0, _nb_lightning_blade_arc_tex, 2.32, 0.0, 6)
	pre_bolt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pre_bolt_mi)

	var pre_plume_mi: MeshInstance3D = MeshInstance3D.new()
	pre_plume_mi.mesh = _get_bottom_pivot_quad_mesh()
	pre_plume_mi.material_override = _acquire_nb_luma_material(1, _nb_fire_plume_tex, 1.60, 1.0, 4)
	pre_plume_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pre_plume_mi)

	var pre_smoke_mi: MeshInstance3D = MeshInstance3D.new()
	pre_smoke_mi.mesh = _get_unit_quad_mesh()
	pre_smoke_mi.material_override = _dark_smoke_mat
	pre_smoke_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pre_smoke_mi)

	# 2B. 3 形态大折角双交叉天雷面片（thor_bolt_01/02/03，复用 vfx_nb_luma.gdshader）、缠身电弧（lightning_target_wrap）、SCREEN_TEXTURE 空气折射波与贴地扬尘气浪（ground_dust_shockwave）预热
	for bolt_i: int in range(3):
		var pre_thor_mi: MeshInstance3D = MeshInstance3D.new()
		pre_thor_mi.mesh = _get_thor_crossed_bolt_mesh()
		var pre_thor_mat: ShaderMaterial = _acquire_nb_luma_material(0, get_nb_thor_bolt_texture(bolt_i), 2.55, 0.0, 8)
		pre_thor_mat.set_shader_parameter("reveal_top_to_bottom", 0.85)
		pre_thor_mat.set_shader_parameter("edge_fade_y", 0.0)
		pre_thor_mat.set_shader_parameter("grazing_fade", 1.0)
		pre_thor_mat.set_shader_parameter("bolt_sharpness", 1.0)
		pre_thor_mi.material_override = pre_thor_mat
		pre_thor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pre_thor_mi)

	var pre_wrap_mi: MeshInstance3D = MeshInstance3D.new()
	pre_wrap_mi.mesh = _get_unit_quad_mesh()
	pre_wrap_mi.material_override = _acquire_nb_luma_material(0, get_nb_lightning_target_wrap_texture(), 2.38, 0.0, 7)
	pre_wrap_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pre_wrap_mi)

	var pre_refract_mi: MeshInstance3D = MeshInstance3D.new()
	pre_refract_mi.mesh = _get_shockwave_refraction_dome_mesh()
	var pre_refract_mat: ShaderMaterial = _acquire_shockwave_refraction_material(0.030, 0.10, 9)
	pre_refract_mat.set_shader_parameter("progress", 0.35)
	pre_refract_mi.material_override = pre_refract_mat
	pre_refract_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pre_refract_mi)

	var pre_torn_mi: MeshInstance3D = MeshInstance3D.new()
	pre_torn_mi.mesh = _get_shockwave_torn_cone_mesh()
	var pre_torn_mat: ShaderMaterial = _acquire_shockwave_torn_material(0.30, 4)
	pre_torn_mat.set_shader_parameter("progress", 0.35)
	pre_torn_mi.material_override = pre_torn_mat
	pre_torn_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pre_torn_mi)

	# 2C. 电影级纯火挥砍母版（主火浪 3D 弧面 + 暗烟粒子 + 闪烁拉丝火星）预热
	_ensure_fire_slash_master_resources()
	var pre_fsw_mi: MeshInstance3D = MeshInstance3D.new()
	pre_fsw_mi.mesh = _get_fire_slash_3d_arc_mesh(300.0, 0.72, 2.16, -1.0, 0.34)
	var pre_fsw_mat: ShaderMaterial = _acquire_fire_slash_wave_material({})
	pre_fsw_mat.set_shader_parameter("sweep_head", 0.85)
	pre_fsw_mat.set_shader_parameter("dissolve_progress", 0.25)
	pre_fsw_mi.material_override = pre_fsw_mat
	pre_fsw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pre_fsw_mi)

	# 3. 冲击波环（3 种 ring_mode）与十字星芒预热
	for rm: int in range(3):
		var mi_sw: MeshInstance3D = MeshInstance3D.new()
		mi_sw.mesh = _get_unit_quad_mesh() if rm != 0 else _get_cone_ring_mesh()
		mi_sw.material_override = create_shockwave_ring_material({"element_type": &"fire", "ring_mode": rm})
		mi_sw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi_sw)
	var mi_sb: MeshInstance3D = MeshInstance3D.new()
	mi_sb.mesh = _get_unit_quad_mesh()
	mi_sb.material_override = create_starburst_material({"element_type": &"fire"})
	mi_sb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi_sb)

	# 4. 暗烟、拉伸火星与蓝白电花 GPUParticles3D 预热
	var particle_pairs: Array[Array] = [
		[_aftermath_smoke_proc, _fire_aftermath_smoke_quad_mesh],
		[_resonance_ember_proc, _fire_ember_box_mesh],
		[_lightning_accent_spark_proc, _lightning_spark_box_mesh],
		[_shockwave_ground_ember_proc, _fire_ember_box_mesh],
		[_shockwave_ground_spark_proc, _lightning_spark_box_mesh],
		[_fire_slash_smoke_proc, _fire_slash_smoke_quad_mesh],
		[_fire_slash_ember_proc, _fire_slash_ember_quad_mesh],
	]
	for pair: Array in particle_pairs:
		var gp: GPUParticles3D = GPUParticles3D.new()
		gp.amount = 2
		gp.lifetime = 0.20
		gp.one_shot = true
		gp.explosiveness = 1.0
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gp.process_material = pair[0] as ParticleProcessMaterial
		gp.draw_pass_1 = pair[1] as Mesh
		gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		root.add_child(gp)
		gp.restart()
		gp.emitting = true

	# 5. 焦痕 Decal 预热 + 武器火丝材质预热
	var pre_decal: Decal = Decal.new()
	pre_decal.size = Vector3(0.04, 0.04, 0.04)
	pre_decal.texture_albedo = _scorch_albedo_tex
	pre_decal.texture_emission = _scorch_emission_tex
	pre_decal.emission_energy = 1.0
	pre_decal.modulate = Color(1.0, 1.0, 1.0, 0.02)
	root.add_child(pre_decal)

	var thread_mi: MeshInstance3D = MeshInstance3D.new()
	thread_mi.mesh = _weapon_fire_thread_mesh
	thread_mi.material_override = _weapon_fire_thread_mat
	thread_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(thread_mi)

	# 静默渲染 2 帧后立即回收
	if tree != null:
		await tree.process_frame
		await tree.process_frame
	if is_instance_valid(root):
		root.queue_free()

## 武器刃身炽化：火属性技能期间给兵器叠加暖橙边缘微光 + 贴刃薄火丝（让火真正长在兵器上）
static func set_weapon_fire_coat(weapon_node: Node3D, enabled: bool) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(weapon_node):
		return
	ensure_vfx_resources_cached()
	var prev_state: bool = bool(weapon_node.get_meta("_fire_coat_active", false))
	var filament: MeshInstance3D = weapon_node.get_node_or_null("WeaponFireFilament") as MeshInstance3D
	if prev_state == enabled and (not enabled or is_instance_valid(filament)):
		return
	weapon_node.set_meta("_fire_coat_active", enabled)

	# 1. 给武器模型叠加/移除暖橙边缘炽热微光（material_overlay，零破坏原材质）
	var meshes: Array[Node] = weapon_node.find_children("*", "MeshInstance3D", true, false)
	for n: Node in meshes:
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.name == "WeaponFireFilament" or mi.mesh is ImmediateMesh:
			continue
		if enabled:
			mi.material_overlay = _weapon_fire_overlay_mat
		elif mi.material_overlay == _weapon_fire_overlay_mat:
			mi.material_overlay = null

	# 2. 沿剑刃贴附薄火丝网格
	if enabled:
		if not is_instance_valid(filament):
			filament = MeshInstance3D.new()
			filament.name = "WeaponFireFilament"
			filament.mesh = _weapon_fire_thread_mesh
			filament.material_override = _weapon_fire_thread_mat
			filament.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			weapon_node.add_child(filament)
		var blade_len: float = 1.15
		if "blade_length" in weapon_node:
			blade_len = clampf(float(weapon_node.get("blade_length")), 0.85, 2.20)
		filament.scale = Vector3(1.0, blade_len, 1.0)
		filament.visible = true
	elif is_instance_valid(filament):
		filament.visible = false

# ==============================================================================
# 1B. 火属性粒子与地面火柱接口（已彻底移除普通挥砍/弧斩/突刺途中的悬浮火贴图，
#     fire_flipbook 仅保留给重砸、巨月引爆与共鸣爆炸的地面火柱使用）
# ==============================================================================

## 挥砍伴生细小拉伸火星：仅沿切线速度方向甩出少量细小拉伸火星（零悬浮火贴图）
static func spawn_fire_slash_sparks(parent: Node, origin: Vector3, tangent_dir: Vector3,
		amount: int = 10, scale_f: float = 1.0, ignore_time_scale: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	ensure_vfx_resources_cached()
	var dir: Vector3 = tangent_dir.normalized() if tangent_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var sparks: GPUParticles3D = GPUParticles3D.new()
	sparks.emitting = false
	sparks.amount = clampi(amount, 4, 18)
	sparks.lifetime = clampf(0.20 + 0.05 * scale_f, 0.18, 0.30)
	sparks.one_shot = true
	sparks.explosiveness = 0.94
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.process_material = _slash_fire_spark_proc
	sparks.draw_pass_1 = _fire_ember_box_mesh
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	parent.add_child(sparks)
	var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var b: Basis = Basis.looking_at(dir, up_ref)
	sparks.global_transform = Transform3D(b, Vector3(origin.x, clampf(origin.y, 0.16, 1.65), origin.z))
	sparks.reset_physics_interpolation()
	sparks.restart()
	sparks.emitting = true
	register_ambient_combat_vfx(sparks, [], true)
	_schedule_node_free(sparks, sparks.lifetime + 0.10, ignore_time_scale)

## 1) 挥砍/弧斩类火效：改用「内刃 + 外焰」双层流体火焰刀光 + 少量切线拉伸火星（彻底撤除悬浮 fire_flipbook）
static func spawn_fire_arc(parent: Node, origin: Vector3, basis: Basis, config: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	ensure_vfx_resources_cached()
	var arc_cfg: Dictionary = config.duplicate()
	arc_cfg["element_type"] = &"fire"
	arc_cfg["skip_fire_preset"] = true
	if not bool(config.get("sparks_only", false)):
		spawn_arc_slash(parent, origin, basis, arc_cfg)
	var outer_r: float = float(config.get("outer_radius", 1.85))
	var travel_raw: Variant = config.get("travel_dir", -basis.z)
	var travel_dir: Vector3 = travel_raw as Vector3 if travel_raw is Vector3 else -basis.z
	var tangent: Vector3 = (basis.x * 0.72 + travel_dir.normalized() * 0.68).normalized()
	var spark_pt: Vector3 = origin + (-basis.z) * (outer_r * 0.78)
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	spawn_fire_slash_sparks(parent, spark_pt, tangent, 10, clampf(outer_r * 0.55, 0.7, 1.35), ignore_ts)
	if not bool(config.get("skip_light", false)):
		trigger_pooled_flash_light(parent, spark_pt, Color(1.0, 0.48, 0.12), 1.75, 3.6, 0.18, ignore_ts)

## 2) 突刺/命中类火效：仅沿刺击/挥斩方向甩出细长拉伸火星与可选池化点光（严禁贴悬浮火球贴图）
static func spawn_fire_pierce(parent: Node, start_pos: Vector3, direction: Vector3, config: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	ensure_vfx_resources_cached()
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var is_finisher: bool = bool(config.get("is_finisher", false))
	var compact_hit: bool = bool(config.get("compact_hit", false))
	var scale_f: float = clampf(float(config.get("scale", 1.0)), 0.55, 1.65)
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))

	var sparks: GPUParticles3D = GPUParticles3D.new()
	sparks.emitting = false
	sparks.amount = clampi(int(round((14.0 if is_finisher else 9.0) * scale_f)), 6, 18)
	sparks.lifetime = 0.24 if is_finisher else 0.17
	sparks.one_shot = true
	sparks.explosiveness = 0.94
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.process_material = _pierce_fire_spark_proc
	sparks.draw_pass_1 = _fire_ember_box_mesh
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	parent.add_child(sparks)
	var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	sparks.global_transform = Transform3D(Basis.looking_at(dir, up_ref), start_pos)
	sparks.reset_physics_interpolation()
	sparks.restart()
	sparks.emitting = true
	register_ambient_combat_vfx(sparks, [], true)
	_schedule_node_free(sparks, sparks.lifetime + 0.10, ignore_ts)

	if is_finisher and not bool(config.get("skip_light", false)):
		trigger_pooled_flash_light(
			parent,
			start_pos,
			Color(1.0, 0.48, 0.12),
			(1.45 if compact_hit else 2.0) * scale_f,
			(2.8 if compact_hit else 3.8) * scale_f,
			0.16,
			ignore_ts
		)

## 3) 剑气波/刀路尾流火效：仅甩出少量切线拉伸火星（彻底告别沿途大块悬浮火贴图）
static func spawn_fire_trail(parent: Node, point: Vector3, direction: Vector3, config: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var scale_f: float = clampf(float(config.get("scale", 0.90)), 0.45, 1.50)
	var amt: int = clampi(int(config.get("amount", 6)), 4, 12)
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	spawn_fire_slash_sparks(parent, point, (-dir * 0.72 + Vector3.UP * 0.28).normalized(), amt, scale_f, ignore_ts)

## 爆心立体交叉 Nano Banana 真实翻涌火浪（fire_burst_plume.png），支持常规 3 片重砸与共鸣 5 片冲天烈焰爆发（高 2.8~3.2m / 宽 3.2~3.6m）
static func _spawn_nb_fire_plume_cluster(parent: Node, ground_center: Vector3, target_width: float = 1.60,
		target_height: float = 1.24, expand_dur: float = 0.055, dissolve_dur: float = 0.20,
		emission_boost: float = 1.56, ignore_ts: bool = false, hold_dur: float = 0.045,
		plane_count: int = 3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	ensure_vfx_resources_cached()
	# 贴图底部自带 ~12% 纯黑安全边距，锚点轻微下沉使实显火根紧贴地面，高度上限遵循调用方控制
	var clamped_h: float = clampf(target_height, 0.90, 4.40)
	var clamped_w: float = clampf(target_width, 1.00, 4.60)
	var cnt: int = clampi(plane_count, 3, 6)
	var grounded_origin: Vector3 = ground_center - Vector3.UP * (clamped_h * 0.11)

	var root: Node3D = Node3D.new()
	root.name = "NBFirePlumeCluster"
	parent.add_child(root)
	root.global_position = grounded_origin
	root.reset_physics_interpolation()

	var base_yaw: float = randf_range(0.0, TAU)
	var mats: Array[ShaderMaterial] = []
	var meshes: Array[MeshInstance3D] = []

	for i: int in range(cnt):
		var mat: ShaderMaterial = _acquire_nb_luma_material(1, _nb_fire_plume_tex, clampf(emission_boost, 1.30, 1.72), 1.0, 4)
		var flip_x: float = 1.0 if (i % 2 == 0) else -1.0
		mat.set_shader_parameter("uv_flip", Vector2(flip_x, 1.0))
		mat.set_shader_parameter("opacity_scale", 0.98)
		mat.set_shader_parameter("dark_rim_strength", 0.70)
		mats.append(mat)

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _get_bottom_pivot_quad_mesh()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.sorting_offset = 8.0
		var yaw: float = base_yaw + float(i) * (PI / float(cnt))
		var tilt_x: float = deg_to_rad(randf_range(-9.0, 9.0))
		mi.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt_x)
		var rad_off: float = 0.08 if cnt <= 3 else randf_range(0.10, 0.22)
		var local_h_mult: float = 1.0 if i == 0 else randf_range(0.88, 1.06)
		mi.scale = Vector3(randf_range(0.92, 1.06), local_h_mult, 1.0)
		mi.position = Vector3(cos(yaw) * rad_off, 0.0, sin(yaw) * rad_off)
		root.add_child(mi)
		meshes.append(mi)

	var start_scale: Vector3 = Vector3(clamped_w * 0.44, clamped_h * 0.30, clamped_w * 0.44)
	var peak_scale: Vector3 = Vector3(clamped_w, clamped_h, clamped_w)
	var end_scale: Vector3 = Vector3(clamped_w * 1.14, clamped_h * 1.08, clamped_w * 1.14)
	root.scale = start_scale

	var exp_t: float = clampf(expand_dur, 0.035, 0.14)
	var hold_t: float = clampf(hold_dur, 0.0, 0.18)
	var dis_t: float = clampf(dissolve_dur, 0.14, 0.60)
	var drift_y: float = minf(0.28, clamped_h * 0.10)
	var tw: Tween = root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_property(root, "scale", peak_scale, exp_t).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	if hold_t > 0.005:
		tw.tween_property(root, "scale", peak_scale * 1.04, hold_t).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(root):
			return
		var ease_u: float = 1.0 - pow(1.0 - u, 1.8)
		root.scale = (peak_scale * 1.04).lerp(end_scale, ease_u)
		root.global_position = grounded_origin + Vector3.UP * (drift_y * ease_u)
		for m: ShaderMaterial in mats:
			m.set_shader_parameter("dissolve_progress", u)
			m.set_shader_parameter("opacity_scale", 0.98 * (1.0 - smoothstep(0.62, 1.0, u)))
	, 0.0, 1.0, dis_t)
	tw.tween_callback(func() -> void:
		for mi_n: MeshInstance3D in meshes:
			if is_instance_valid(mi_n):
				mi_n.material_override = null
		if is_instance_valid(root):
			root.queue_free()
		for m: ShaderMaterial in mats:
			_release_nb_luma_material(m)
	)

## 贴地浓黑暗炭烟托底画布（dark_smoke_wisp.png，blend_mix，支持 5~6 团宽厚贴地翻滚，高度压在 0.3m ~ 1.4m）
static func _spawn_low_dark_smoke_puffs(parent: Node, ground_center: Vector3, puff_count: int = 4,
		r_min: float = 0.45, r_max: float = 1.25, peak_alpha: float = 0.62,
		duration: float = 1.35, ignore_ts: bool = false, size_min: float = 1.65, size_max: float = 2.25,
		y_min: float = 0.30, y_max: float = 0.80, rise_max: float = 0.55) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	ensure_vfx_resources_cached()
	var cnt: int = clampi(puff_count, 3, 6)
	var base_ang: float = randf_range(0.0, TAU)
	var clamped_a: float = clampf(peak_alpha, 0.34, 0.72)

	for i: int in range(cnt):
		var ang: float = base_ang + (float(i) / float(cnt)) * TAU + randf_range(-0.32, 0.32)
		# 外圈铺满 r_min~r_max，同时首团略靠爆心确保中心亮地砖也被黑烟扎实压黑
		var dist: float = randf_range(r_min * 0.45, r_min * 0.85) if (cnt >= 5 and i == 0) else randf_range(r_min, r_max)
		var start_y: float = clampf(randf_range(y_min, y_max), 0.25, 0.95)
		var end_y: float = clampf(start_y + randf_range(rise_max * 0.45, rise_max), 0.30, 1.40)
		var start_p: Vector3 = ground_center + Vector3(cos(ang) * dist, start_y, sin(ang) * dist)
		var end_p: Vector3 = ground_center + Vector3(cos(ang) * (dist + 0.55), end_y, sin(ang) * (dist + 0.55))
		var puff_sz: float = randf_range(size_min, size_max)
		var puff_dur: float = duration * randf_range(0.88, 1.12)

		var mat: StandardMaterial3D = _dark_smoke_mat.duplicate() as StandardMaterial3D
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _get_unit_quad_mesh()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		mi.global_position = start_p
		mi.scale = Vector3(puff_sz * 0.86, puff_sz * 0.48, 1.0)
		mi.reset_physics_interpolation()

		var tw: Tween = mi.create_tween()
		if ignore_ts:
			tw.set_ignore_time_scale(true)
		tw.tween_method(func(u: float) -> void:
			if not is_instance_valid(mi):
				return
			var ease_u: float = 1.0 - pow(1.0 - u, 2.0)
			mi.global_position = start_p.lerp(end_p, ease_u)
			var cur_w: float = lerpf(puff_sz * 0.86, puff_sz * 1.28, ease_u)
			var cur_h: float = lerpf(puff_sz * 0.48, puff_sz * 0.66, ease_u)
			mi.scale = Vector3(cur_w, cur_h, 1.0)
			var fade_in: float = smoothstep(0.0, 0.09, u)
			var fade_out: float = 1.0 - smoothstep(0.56, 1.0, u)
			mat.albedo_color.a = clamped_a * fade_in * fade_out
		, 0.0, 1.0, puff_dur)
		tw.tween_callback(mi.queue_free)

## 4) 砸地重击/巨月引爆真火爆发（全面改用 Nano Banana 3 片 60° 交叉真实火浪 + 暗炭烟托底，彻底废除蜡烛火片）
static func spawn_fire_burst(parent: Node, center: Vector3, scale: float = 1.0, config: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	ensure_vfx_resources_cached()
	var s: float = clampf(scale, 0.6, 1.6)
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	var ember_amt: int = clampi(int(config.get("ember_amount", 12)), 6, 18)

	# 1. 爆心 3 片 60° 交叉真实火浪（fire_burst_plume.png，收束 HDR 杜绝发白）
	var plume_w: float = clampf(2.65 * s, 1.85, 3.60)
	var plume_h: float = clampf(2.45 * s, 1.70, 3.30)
	_spawn_nb_fire_plume_cluster(parent, center, plume_w, plume_h, 0.070, 0.36, 1.45, ignore_ts, 0.07)

	# 2. 低矮暗炭灰热烟托底（4 团，blend_mix）
	_spawn_low_dark_smoke_puffs(parent, center, 4, 0.55 * s, 1.35 * s, 0.54, 1.15, ignore_ts, 1.75 * s, 2.35 * s)

	# 3. 飞溅拉伸火星（复用共享材质与过程材质）
	var embers: GPUParticles3D = GPUParticles3D.new()
	embers.emitting = false
	embers.amount = ember_amt
	embers.lifetime = clampf(0.36 + 0.06 * s, 0.32, 0.48)
	embers.one_shot = true
	embers.explosiveness = 0.94
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	embers.process_material = _fire_burst_ember_proc
	embers.draw_pass_1 = _fire_ember_box_mesh
	embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	parent.add_child(embers)
	embers.global_position = center + Vector3.UP * 0.22
	embers.reset_physics_interpolation()
	embers.restart()
	embers.emitting = true
	_schedule_node_free(embers, embers.lifetime + 0.12, ignore_ts)

	# 4. 固定池化瞬时暖橙点光（强制 shadow_enabled = false）
	if not bool(config.get("skip_light", false)):
		trigger_pooled_flash_light(
			parent,
			center + Vector3.UP * 0.55,
			Color(1.0, 0.50, 0.12),
			clampf(2.6 * s, 1.8, 4.0),
			clampf(4.6 * s, 3.6, 6.4),
			0.22,
			ignore_ts
		)

static func get_soft_smoke_texture() -> Texture2D:
	if _soft_smoke_tex != null:
		return _soft_smoke_tex
	const TEX_SIZE: int = 64
	var img: Image = Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	var half: float = float(TEX_SIZE - 1) * 0.5
	for y: int in range(TEX_SIZE):
		for x: int in range(TEX_SIZE):
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var r2: float = dx * dx + dy * dy
			var alpha: float = clampf(exp(-r2 * 3.1) * (1.0 - smoothstep(0.62, 1.0, sqrt(r2))), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	_soft_smoke_tex = ImageTexture.create_from_image(img)
	return _soft_smoke_tex

## 火 / 雷附魔元素粒子扩展（全缓存共享资源 + 池化无阴影点光）：
## - &"fire"：仅沿切线/受击方向甩出少量拉伸火星（零悬浮火贴图）
## - &"lightning"：极细极快纯蓝白针状电花（0.12~0.18s）+ 复用缓冲池锯齿分叉闪电
static func spawn_element_accent_particles(parent: Node, point: Vector3, direction: Vector3,
		element_type: StringName = &"none", scale: float = 1.0, is_impact: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var norm: StringName = normalize_element_type(element_type)
	if norm != &"fire" and norm != &"lightning":
		return
	ensure_vfx_resources_cached()
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var clamped_scale: float = clampf(scale, 0.55, 2.0)
	var safe_point: Vector3 = Vector3(point.x, clampf(point.y, 0.16, 1.48), point.z)

	if norm == &"fire":
		spawn_fire_slash_sparks(parent, safe_point, dir, 12 if is_impact else 8, clamped_scale, false)
		if is_impact:
			trigger_pooled_flash_light(parent, safe_point, Color(1.0, 0.50, 0.12), 1.65 * clamped_scale, 3.0 * clamped_scale, 0.15, false)
	elif norm == &"lightning":
		var arcs: GPUParticles3D = GPUParticles3D.new()
		arcs.emitting = false
		arcs.amount = clampi(int(round((10.0 if is_impact else 6.0) * clamped_scale)), 5, 14)
		arcs.lifetime = 0.18 if is_impact else 0.13
		arcs.one_shot = true
		arcs.explosiveness = 0.96
		arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arcs.process_material = _lightning_accent_spark_proc
		arcs.draw_pass_1 = _lightning_spark_box_mesh
		arcs.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		parent.add_child(arcs)
		var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
		arcs.global_transform = Transform3D(Basis.looking_at(dir, up_ref), safe_point)
		arcs.reset_physics_interpolation()
		arcs.restart()
		arcs.emitting = true
		register_ambient_combat_vfx(arcs, [], true)
		_schedule_node_free(arcs, arcs.lifetime + 0.08, false)

		# 雷属性受击：2 片交叉、尺寸 1.2m ~ 1.5m 的清晰蓝白电弧爆闪（持续 0.18s），挥砍伴生 1 片紧凑清晰电弧
		_spawn_lightning_arc_bolts(parent, safe_point, clamped_scale, 2 if is_impact else 1, 0.18 if is_impact else 0.13, is_impact)
		if is_impact:
			trigger_pooled_flash_light(parent, safe_point, Color(0.18, 0.62, 1.0), 1.95 * clamped_scale, 3.4 * clamped_scale, 0.14, false)

## 通用 Nano Banana 贴图闪电立体面片（使用粗壮高对比 lightning_blade_arc.png，blend_mix 蓝边稳压白天、白芯 HDR 2.1~2.5）
static func _spawn_nb_lightning_plane(parent: Node, center: Vector3, base_basis: Basis, size_xy: Vector2,
		duration: float = 0.18, flicker_step: float = 0.045, emission_boost: float = 2.35,
		ignore_time_scale: bool = false, opacity_scale: float = 0.98, is_ambient: bool = true) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	ensure_vfx_resources_cached()
	var rig: Dictionary = _acquire_lightning_rig(parent)
	var root: Node3D = rig["root"] as Node3D
	var mat: ShaderMaterial = rig["mat"] as ShaderMaterial
	if not is_instance_valid(root) or mat == null:
		return

	var dur: float = maxf(duration, 0.06)
	var step_sec: float = clampf(flicker_step, 0.035, 0.12)
	var apply_flicker: Callable = func(_step_idx: int) -> void:
		if not is_instance_valid(root):
			return
		mat.set_shader_parameter("vfx_tex", get_nb_lightning_blade_arc_texture())
		var fx: float = 1.0 if randf() > 0.5 else -1.0
		var fy: float = 1.0 if randf() > 0.5 else -1.0
		mat.set_shader_parameter("uv_flip", Vector2(fx, fy))
		mat.set_shader_parameter("emission_boost", clampf(emission_boost * randf_range(0.95, 1.05), 2.10, 2.50))
		var j_yaw: float = deg_to_rad(randf_range(-10.0, 10.0))
		var j_roll: float = deg_to_rad(randf_range(-8.0, 8.0))
		var jitter_b: Basis = base_basis * Basis(Vector3.UP, j_yaw) * Basis(Vector3.FORWARD, j_roll)
		var scl: Vector3 = Vector3(size_xy.x, size_xy.y, size_xy.x)
		root.global_transform = Transform3D(jitter_b.scaled_local(scl), center)

	mat.set_shader_parameter("color_mode", 0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("upward_dissolve", 0.0)
	mat.set_shader_parameter("opacity_scale", opacity_scale)
	mat.set_shader_parameter("edge_fade", 0.04)
	root.visible = true
	apply_flicker.call(0)
	root.reset_physics_interpolation()
	if is_ambient:
		register_ambient_combat_vfx(root, [mat], false)

	var last_step: Array[int] = [0]
	var tw: Tween = root.create_tween()
	if ignore_time_scale:
		tw.set_ignore_time_scale(true)
	rig["tween"] = tw
	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(root):
			return
		var cur_step: int = int(floor(elapsed_t / step_sec))
		if cur_step != last_step[0]:
			last_step[0] = cur_step
			apply_flicker.call(cur_step)
		var u: float = clampf(elapsed_t / dur, 0.0, 1.0)
		mat.set_shader_parameter("dissolve_progress", smoothstep(0.65, 1.0, u))
		mat.set_shader_parameter("opacity_scale", opacity_scale * (1.0 - smoothstep(0.70, 1.0, u)))
	, 0.0, dur, dur)
	tw.tween_callback(func() -> void:
		_release_lightning_rig(rig)
	)

## 兼容旧调用签名的自然蓝白闪电集群接口（粗壮 lightning_blade_arc.png 立体贴图面片，零折线管）
static func spawn_jagged_lightning_bolts(parent: Node, origin: Vector3, segments_spec: Array[Dictionary],
		duration: float = 0.18, jitter_interval: float = 0.045, ignore_time_scale: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent) or segments_spec.is_empty():
		return
	var max_bolts: int = mini(segments_spec.size(), 2)
	for i: int in range(max_bolts):
		var spec: Dictionary = segments_spec[i]
		var s_pt: Vector3 = spec.get("start", Vector3.ZERO) as Vector3
		var e_pt: Vector3 = spec.get("end", Vector3.UP) as Vector3
		var mid: Vector3 = origin + (s_pt + e_pt) * 0.5
		var span: Vector3 = e_pt - s_pt
		var bolt_len: float = clampf(span.length(), 0.95, 1.65)
		var axis_x: Vector3 = span.normalized() if span.length_squared() > 0.001 else Vector3.RIGHT
		var ref_v: Vector3 = Vector3.UP if absf(axis_x.dot(Vector3.UP)) < 0.90 else Vector3.FORWARD
		var axis_z: Vector3 = axis_x.cross(ref_v).normalized()
		var axis_y: Vector3 = axis_z.cross(axis_x).normalized()
		var b: Basis = Basis(axis_x, axis_y, axis_z)
		var height: float = clampf(bolt_len * 0.62, 0.58, 1.02)
		_spawn_nb_lightning_plane(parent, mid, b, Vector2(bolt_len, height), duration, maxf(jitter_interval, 0.04), 2.35, ignore_time_scale, 0.98, true)

## 雷招受击/伴生蓝白电弧爆闪：受击生成 2 片交叉、尺寸 1.2m ~ 1.5m、持续 0.18s 的清晰蓝白电弧爆闪
static func _spawn_lightning_arc_bolts(parent: Node, center: Vector3, scale: float, bolt_count: int,
		duration: float = 0.18, is_impact: bool = true) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var s: float = clampf(scale, 0.85, 1.25)
	var cnt: int = clampi(bolt_count, 1, 2)
	var base_yaw: float = randf_range(0.0, TAU)
	for i: int in range(cnt):
		var yaw: float = base_yaw + (float(i) * PI * 0.5) + randf_range(-0.22, 0.22)
		var pitch: float = deg_to_rad(randf_range(-24.0, 24.0)) if i == 0 else deg_to_rad(randf_range(38.0, 62.0) * (1.0 if randf() > 0.5 else -1.0))
		var roll: float = deg_to_rad(randf_range(-32.0, 32.0))
		var b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll)
		var off: Vector3 = Vector3(cos(yaw) * 0.10 * s, randf_range(-0.08, 0.12) * s, sin(yaw) * 0.10 * s)
		var w: float = clampf(randf_range(1.22, 1.50) * s, 1.20, 1.55) if is_impact else randf_range(0.95, 1.22) * s
		var h: float = w * 0.64
		_spawn_nb_lightning_plane(parent, center + off, b, Vector2(w, h), duration, 0.045, 2.36, false, 0.98, true)

# ==============================================================================
# 2. 程序化 FastNoiseLite 丝缕噪声纹理（同步生成无缝纹理，首帧立即可用）
# ==============================================================================

static func get_streak_noise_texture() -> Texture2D:
	if _streak_noise_tex != null:
		return _streak_noise_tex
	var noise := FastNoiseLite.new()
	noise.seed = 20261
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.042
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.fractal_lacunarity = 2.15
	noise.fractal_gain = 0.54
	# 生成横向拉伸无缝纹理（宽 256 x 高 128），配合 Shader 的 UV 缩放形成极细密破风气丝
	var img: Image = noise.get_seamless_image(256, 128, false, false, 0.22)
	if img != null:
		img.generate_mipmaps()
		_streak_noise_tex = ImageTexture.create_from_image(img)
		return _streak_noise_tex
	# 回退至 NoiseTexture2D
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 128
	nt.seamless = true
	nt.noise = noise
	_streak_noise_tex = nt
	return _streak_noise_tex

static func get_radial_noise_texture() -> Texture2D:
	if _radial_noise_tex != null:
		return _radial_noise_tex
	var noise := FastNoiseLite.new()
	noise.seed = 90731
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.055
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 3
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.50
	var img: Image = noise.get_seamless_image(128, 128, false, false, 0.25)
	if img != null:
		img.generate_mipmaps()
		_radial_noise_tex = ImageTexture.create_from_image(img)
		return _radial_noise_tex
	var nt := NoiseTexture2D.new()
	nt.width = 128
	nt.height = 128
	nt.seamless = true
	nt.noise = noise
	_radial_noise_tex = nt
	return _radial_noise_tex

# ==============================================================================
# 3. 材质工厂
# ==============================================================================

static func _should_use_air_slash(params: Dictionary) -> bool:
	if bool(params.get("deflect_gold", false)):
		return false
	if bool(params.get("is_resonance_fx", false)):
		return false
	if bool(params.get("keep_legacy_ribbon", false)):
		return false
	var elem: StringName = normalize_element_type(params.get("element_type", &"none"))
	return elem == &"none"

static func _configure_air_slash_material(mat: ShaderMaterial, params: Dictionary, default_shape_mode: int = 0) -> ShaderMaterial:
	var style: StringName = StringName(String(params.get("weapon_style", &"straight_sword")))
	var is_light: bool = bool(params.get("is_light_attack", false))
	var shape_mode: int = int(params.get("shape_mode", default_shape_mode))
	if not params.has("shape_mode") and default_shape_mode == 0:
		var rp: float = float(params.get("razor_position", 0.87))
		if absf(rp - 0.50) < 0.08:
			shape_mode = 1

	var edge_col: Color = Color(0.902, 0.937, 0.973)     # #E6EFF8
	var streak_dark: Color = Color(0.698, 0.753, 0.808)  # #B2C0CE
	var streak_light: Color = Color(0.863, 0.902, 0.941) # #DCE6F0
	var edge_w: float = 0.095
	var edge_boost: float = 0.50
	var u_tiling: float = 1.24
	var flow_spd: float = 2.6
	var peak_a: float = 0.25 if is_light else 0.38
	var refr: float = 0.011 if is_light else 0.018

	if style == &"straight_sword":
		edge_w = 0.078
		edge_boost = 0.48
		u_tiling = 1.38
		flow_spd = 3.2
		peak_a = 0.21 if is_light else 0.34
		refr = 0.009 if is_light else 0.015
	elif style == &"zanbato":
		edge_col = Color(0.659, 0.714, 0.769)            # #A8B6C4 重铁冷灰
		streak_dark = Color(0.60, 0.65, 0.71)
		streak_light = Color(0.75, 0.80, 0.85)
		edge_w = 0.108
		edge_boost = 0.42
		u_tiling = 1.08
		flow_spd = 2.1
		peak_a = 0.27 if is_light else 0.42
		refr = 0.0145 if is_light else 0.0235
	else:
		# long_blade（唐横刀，直接对标参考图 1）
		edge_w = 0.095
		edge_boost = 0.54
		u_tiling = 1.22
		flow_spd = 2.6
		peak_a = 0.26 if is_light else 0.40
		refr = 0.0115 if is_light else 0.0185

	if params.has("air_peak_alpha"):
		peak_a = float(params["air_peak_alpha"])
	if params.has("air_refraction"):
		refr = float(params["air_refraction"])
	if params.has("air_edge_width"):
		edge_w = float(params["air_edge_width"])
	if params.has("air_u_tiling"):
		u_tiling = float(params["air_u_tiling"])
	if shape_mode == 2:
		peak_a *= 0.86

	mat.shader = VFX_AIR_SLASH_SHADER
	mat.set_shader_parameter("streak_tex", get_air_slash_streak_texture())
	mat.set_shader_parameter("shape_mode", shape_mode)
	mat.set_shader_parameter("outer_edge_at_v0", float(params.get("outer_edge_at_v0", 0.0)))
	mat.set_shader_parameter("ground_dust_tint", 1.0 if bool(params.get("is_ground_slam", false)) else 0.0)
	mat.set_shader_parameter("edge_line_color", edge_col)
	mat.set_shader_parameter("streak_color_dark", streak_dark)
	mat.set_shader_parameter("streak_color_light", streak_light)
	mat.set_shader_parameter("edge_width", edge_w)
	mat.set_shader_parameter("edge_alpha_boost", edge_boost)
	mat.set_shader_parameter("u_tiling", clampf(u_tiling, 1.0, 1.6))
	mat.set_shader_parameter("flow_speed", flow_spd)
	mat.set_shader_parameter("peak_alpha", clampf(peak_a, 0.16, 0.48))
	mat.set_shader_parameter("opacity_scale", clampf(float(params.get("opacity_scale", 1.0)), 0.0, 1.0))
	mat.set_shader_parameter("refraction_strength", clampf(refr, 0.006, 0.026))
	mat.set_shader_parameter("soft_depth_fade", float(params.get("soft_depth_fade", 0.30)))
	mat.set_shader_parameter("dissolve_progress", float(params.get("dissolve_progress", 0.0)))
	mat.set_shader_parameter("head_clip", float(params.get("head_clip", 1.0)))
	mat.set_shader_parameter("progress", float(params.get("progress", 0.0)))
	mat.set_shader_parameter("ring_thickness", float(params.get("ring_thickness", 0.085)))
	mat.set_shader_parameter("ring_mode", int(params.get("ring_mode", 0)))
	mat.set_shader_parameter("external_radius_drive", float(params.get("external_radius_drive", 0.0)))
	mat.set_shader_parameter("stage_boost", float(params.get("stage_boost", 0.0)))
	mat.render_priority = int(params.get("render_priority", 2))
	return mat

static func create_air_slash_material(params: Dictionary = {}) -> ShaderMaterial:
	return _configure_air_slash_material(ShaderMaterial.new(), params, int(params.get("shape_mode", 0)))

static func _configure_slash_ribbon_material(mat: ShaderMaterial, params: Dictionary) -> ShaderMaterial:
	if _should_use_air_slash(params):
		return _configure_air_slash_material(mat, params, 0)
	var pal: Dictionary = _resolve_palette(params)
	var is_gold: bool = bool(params.get("deflect_gold", false))
	var eff_mode: int = int(pal.get("effect_mode", 0))
	var fire_layer_val: int = int(params.get("fire_layer", 0)) if eff_mode == 1 else 0
	var raw_core_hdr: float = float(params.get("core_hdr", 1.42 if eff_mode == 1 else (2.32 if eff_mode == 2 else 2.25)))
	var raw_edge_hdr: float = float(params.get("edge_hdr", 1.10))
	var core_hdr_val: float
	if is_gold:
		core_hdr_val = clampf(raw_core_hdr, 1.4, 3.1)
	elif eff_mode == 1:
		core_hdr_val = clampf(raw_core_hdr, 1.25, 1.50)
	elif eff_mode == 2:
		core_hdr_val = clampf(raw_core_hdr, 2.10, 2.50)
	else:
		core_hdr_val = clampf(raw_core_hdr, 1.15, 2.55)
	var edge_hdr_val: float = clampf(raw_edge_hdr, 0.75, 1.80) if is_gold else clampf(raw_edge_hdr, 0.55, 1.35)
	var flow_spd: float = float(params.get("flow_speed", 2.8))
	var ink_str: float = float(params.get("ink_edge_strength", 0.62))
	if eff_mode == 1:
		flow_spd = maxf(flow_spd, 5.6)
		ink_str = clampf(ink_str, 0.45, 0.85)
	elif eff_mode == 2:
		flow_spd = maxf(flow_spd, 6.2)
		ink_str = clampf(ink_str, 0.65, 0.88)

	mat.shader = SLASH_RIBBON_SHADER
	mat.set_shader_parameter("core_color", pal["core_color"])
	mat.set_shader_parameter("edge_color", pal["edge_color"])
	mat.set_shader_parameter("mid_color", pal.get("mid_color", pal["edge_color"]))
	mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
	mat.set_shader_parameter("effect_mode", eff_mode)
	mat.set_shader_parameter("fire_layer", fire_layer_val)
	mat.set_shader_parameter("fire_ribbon_tex", get_nb_fire_ribbon_texture())
	mat.set_shader_parameter("lightning_arc_tex", get_nb_lightning_blade_arc_texture())
	mat.set_shader_parameter("noise_tex", get_streak_noise_texture())
	mat.set_shader_parameter("dissolve_progress", float(params.get("dissolve_progress", 0.0)))
	mat.set_shader_parameter("streak_density", float(params.get("streak_density", 13.0)))
	mat.set_shader_parameter("streak_stretch", float(params.get("streak_stretch", 1.45)))
	mat.set_shader_parameter("flow_speed", flow_spd)
	mat.set_shader_parameter("tail_fray", float(params.get("tail_fray", 1.38 if eff_mode == 1 else 1.15)))
	mat.set_shader_parameter("razor_position", float(params.get("razor_position", 0.87)))
	mat.set_shader_parameter("razor_width", float(params.get("razor_width", 0.048 if eff_mode == 2 else 0.052)))
	mat.set_shader_parameter("core_hdr", core_hdr_val)
	mat.set_shader_parameter("edge_hdr", edge_hdr_val)
	mat.set_shader_parameter("ink_edge_strength", ink_str)
	mat.set_shader_parameter("opacity_scale", float(params.get("opacity_scale", 0.92)))
	mat.set_shader_parameter("stage_boost", float(params.get("stage_boost", 0.0)))
	mat.set_shader_parameter("head_clip", float(params.get("head_clip", 1.0)))
	mat.render_priority = int(params.get("render_priority", 2))
	return mat

static func create_slash_ribbon_material(params: Dictionary = {}) -> ShaderMaterial:
	return _configure_slash_ribbon_material(ShaderMaterial.new(), params)

static func _acquire_slash_ribbon_material(params: Dictionary = {}) -> ShaderMaterial:
	var mat: ShaderMaterial = _slash_ribbon_mat_pool.pop_back() if not _slash_ribbon_mat_pool.is_empty() else ShaderMaterial.new()
	return _configure_slash_ribbon_material(mat, params)

static func _configure_slash_core_material(mat: ShaderMaterial, params: Dictionary) -> ShaderMaterial:
	if _should_use_air_slash(params):
		return _configure_air_slash_material(mat, params, 3)
	var pal: Dictionary = _resolve_palette(params)
	var is_gold: bool = bool(params.get("deflect_gold", false))
	var raw_core_hdr: float = float(params.get("core_hdr", 2.40))
	var raw_edge_hdr: float = float(params.get("edge_hdr", 1.12))
	var core_hdr_val: float = clampf(raw_core_hdr, 1.5, 3.2) if is_gold else clampf(raw_core_hdr, 1.2, 2.55)
	var edge_hdr_val: float = clampf(raw_edge_hdr, 0.70, 1.75) if is_gold else clampf(raw_edge_hdr, 0.55, 1.40)
	mat.shader = SLASH_CORE_SHADER
	mat.set_shader_parameter("core_color", pal["core_color"])
	mat.set_shader_parameter("edge_color", pal["edge_color"])
	mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
	mat.set_shader_parameter("noise_tex", get_streak_noise_texture())
	mat.set_shader_parameter("dissolve_progress", float(params.get("dissolve_progress", 0.0)))
	mat.set_shader_parameter("streak_density", float(params.get("streak_density", 14.0)))
	mat.set_shader_parameter("streak_stretch", float(params.get("streak_stretch", 1.6)))
	mat.set_shader_parameter("flow_speed", float(params.get("flow_speed", 4.5)))
	mat.set_shader_parameter("core_hdr", core_hdr_val)
	mat.set_shader_parameter("edge_hdr", edge_hdr_val)
	mat.set_shader_parameter("core_sharpness", float(params.get("core_sharpness", 11.0)))
	mat.set_shader_parameter("opacity_scale", float(params.get("opacity_scale", 0.90)))
	mat.render_priority = int(params.get("render_priority", 3))
	return mat

static func create_slash_core_material(params: Dictionary = {}) -> ShaderMaterial:
	return _configure_slash_core_material(ShaderMaterial.new(), params)

static func _acquire_slash_core_material(params: Dictionary = {}) -> ShaderMaterial:
	var mat: ShaderMaterial = _slash_core_mat_pool.pop_back() if not _slash_core_mat_pool.is_empty() else ShaderMaterial.new()
	return _configure_slash_core_material(mat, params)

static func _configure_shockwave_ring_material(mat: ShaderMaterial, params: Dictionary) -> ShaderMaterial:
	if _should_use_air_slash(params):
		return _configure_air_slash_material(mat, params, 2)
	var pal: Dictionary = _resolve_palette(params)
	var is_gold: bool = bool(params.get("deflect_gold", false))
	var raw_core_hdr: float = float(params.get("core_hdr", 2.20))
	var raw_edge_hdr: float = float(params.get("edge_hdr", 1.08))
	var core_hdr_val: float = clampf(raw_core_hdr, 1.4, 3.1) if is_gold else clampf(raw_core_hdr, 1.0, 2.55)
	var edge_hdr_val: float = clampf(raw_edge_hdr, 0.70, 1.75) if is_gold else clampf(raw_edge_hdr, 0.50, 1.45)
	mat.shader = SHOCKWAVE_RING_SHADER
	mat.set_shader_parameter("core_color", pal["core_color"])
	mat.set_shader_parameter("edge_color", pal["edge_color"])
	mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
	mat.set_shader_parameter("noise_tex", get_radial_noise_texture())
	mat.set_shader_parameter("ring_mode", int(params.get("ring_mode", 0)))
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("ring_thickness", float(params.get("ring_thickness", 0.085)))
	mat.set_shader_parameter("radial_streaks", float(params.get("radial_streaks", 14.0)))
	mat.set_shader_parameter("core_hdr", core_hdr_val)
	mat.set_shader_parameter("edge_hdr", edge_hdr_val)
	mat.set_shader_parameter("ink_edge_strength", float(params.get("ink_edge_strength", 0.62)))
	mat.set_shader_parameter("opacity_scale", float(params.get("opacity_scale", 0.90)))
	mat.set_shader_parameter("external_radius_drive", float(params.get("external_radius_drive", 0.0)))
	mat.render_priority = maxi(2, int(params.get("render_priority", 2)))
	return mat

static func create_shockwave_ring_material(params: Dictionary = {}) -> ShaderMaterial:
	return _configure_shockwave_ring_material(ShaderMaterial.new(), params)

static func _acquire_shockwave_ring_material(params: Dictionary = {}) -> ShaderMaterial:
	var mat: ShaderMaterial = _shockwave_mat_pool.pop_back() if not _shockwave_mat_pool.is_empty() else ShaderMaterial.new()
	return _configure_shockwave_ring_material(mat, params)

static func _configure_starburst_material(mat: ShaderMaterial, params: Dictionary) -> ShaderMaterial:
	var pal: Dictionary = _resolve_palette(params)
	var is_gold: bool = bool(params.get("deflect_gold", false))
	var is_air_none: bool = _should_use_air_slash(params)
	var raw_core_hdr: float = float(params.get("core_hdr", 2.40))
	var raw_edge_hdr: float = float(params.get("edge_hdr", 1.15))
	var core_hdr_val: float = clampf(raw_core_hdr, 1.5, 3.4) if is_gold else (1.12 if is_air_none else clampf(raw_core_hdr, 1.1, 2.60))
	var edge_hdr_val: float = clampf(raw_edge_hdr, 0.75, 1.85) if is_gold else (0.76 if is_air_none else clampf(raw_edge_hdr, 0.55, 1.50))
	var op_val: float = minf(float(params.get("opacity_scale", 0.94)), 0.52) if is_air_none else float(params.get("opacity_scale", 0.94))
	mat.shader = HIT_STARBURST_SHADER
	mat.set_shader_parameter("core_color", Color(0.902, 0.937, 0.973) if is_air_none else pal["core_color"])
	mat.set_shader_parameter("edge_color", Color(0.698, 0.753, 0.808) if is_air_none else pal["edge_color"])
	mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
	mat.set_shader_parameter("noise_tex", get_streak_noise_texture())
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("core_hdr", core_hdr_val)
	mat.set_shader_parameter("edge_hdr", edge_hdr_val)
	mat.set_shader_parameter("ink_edge_strength", float(params.get("ink_edge_strength", 0.62)))
	mat.set_shader_parameter("opacity_scale", op_val)
	mat.render_priority = int(params.get("render_priority", 4))
	return mat

static func create_starburst_material(params: Dictionary = {}) -> ShaderMaterial:
	return _configure_starburst_material(ShaderMaterial.new(), params)

static func _acquire_starburst_material(params: Dictionary = {}) -> ShaderMaterial:
	var mat: ShaderMaterial = _starburst_mat_pool.pop_back() if not _starburst_mat_pool.is_empty() else ShaderMaterial.new()
	return _configure_starburst_material(mat, params)

# ==============================================================================
# 4. 通用空气冲击波环（支持外扩环、内收环、地面余烬焦环与穿刺锥形破风气环）
# ==============================================================================

static func spawn_shockwave_ring(parent: Node, point: Vector3, normal: Vector3,
		size := 2.6, duration := 0.28, params: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	# 白光替换制：火/雷附魔技能强制跳过原无属性纯白扩散环，仅保留金色弹反或共鸣显式白名单细线
	var is_deflect_gold: bool = bool(params.get("deflect_gold", false))
	var ring_elem: StringName = normalize_element_type(params.get("element_type", &"none"))
	var allow_elem_ring: bool = bool(params.get("allow_element_ring", false))
	if not is_deflect_gold and not allow_elem_ring and (ring_elem == &"fire" or ring_elem == &"lightning"):
		return
	var nrm: Vector3 = normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var cone_depth: float = float(params.get("cone_depth", 0.0))
	var advance_dist: float = float(params.get("advance_dist", 0.0))
	var ring_mode: int = int(params.get("ring_mode", 0))
	var ignore_ts: bool = bool(params.get("ignore_time_scale", false))

	var mi: MeshInstance3D = MeshInstance3D.new()
	if cone_depth > 0.001:
		mi.mesh = _get_cone_ring_mesh()
	else:
		mi.mesh = _get_unit_quad_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.sorting_offset = 10.0
	var mat: ShaderMaterial = _acquire_shockwave_ring_material(params)
	mi.material_override = mat
	parent.add_child(mi)

	var up: Vector3 = Vector3.UP if absf(nrm.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var base_basis: Basis = Basis.looking_at(nrm, up)
	if cone_depth <= 0.001:
		# QuadMesh 法线为 +Z，因此令 +Z 对齐 nrm
		base_basis = Basis.looking_at(-nrm, up)
	var start_scale: Vector3
	var end_scale: Vector3
	if ring_mode == 1:
		start_scale = Vector3(size, size, 1.0)
		end_scale = Vector3(size * 0.90, size * 0.90, 1.0)
	elif ring_mode == 2:
		start_scale = Vector3(size, size, 1.0)
		end_scale = Vector3(size * 1.04, size * 1.04, 1.0)
	else:
		start_scale = Vector3(size * 0.72, size * 0.72, cone_depth if cone_depth > 0.001 else 1.0)
		end_scale = Vector3(size * 1.18, size * 1.18, (cone_depth * 1.35) if cone_depth > 0.001 else 1.0)
	mi.global_transform = Transform3D(base_basis.scaled_local(start_scale), point)
	mi.reset_physics_interpolation()
	if not bool(params.get("is_resonance_fx", false)):
		register_ambient_combat_vfx(mi, [mat], false)

	var end_pos: Vector3 = point + nrm * advance_dist
	var tw: Tween = mi.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void:
		if not is_instance_valid(mi):
			return
		var ease_v: float = 1.0 - pow(1.0 - v, 2.4)
		mat.set_shader_parameter("progress", v)
		var cur_s: Vector3 = start_scale.lerp(end_scale, ease_v)
		mi.global_transform = Transform3D(base_basis.scaled_local(cur_s), point.lerp(end_pos, ease_v))
	, 0.0, 1.0, duration)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mi):
			mi.material_override = null
			mi.queue_free()
		_release_shockwave_material(mat)
	)

# ==============================================================================
# 5. 定向命中星芒爆点（hit_spark_burst）：2~3 道交叉锐利十字星芒 + 高速拉丝火星
# ==============================================================================

static func spawn_hit_spark_burst(parent: Node, point: Vector3, hit_normal: Vector3,
		sweep_dir: Vector3, scale := 1.0, params: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	# 白光替换制：只要命中带有火（&"fire"）或雷（&"lightning"）且非金色弹反，强制跳过白色大十字星芒与泛白受击火花，只渲染干净对应属性受击特效
	var is_deflect_gold: bool = bool(params.get("deflect_gold", false))
	var elem: StringName = normalize_element_type(params.get("element_type", &"none"))
	if not is_deflect_gold and elem == &"ice":
		if not bool(params.get("skip_element_particles", false)):
			spawn_ice_crystal_hit_impact(parent, point, sweep_dir, clampf(scale, 0.65, 1.85))
		return
	if not is_deflect_gold and elem == &"ink":
		if not bool(params.get("skip_element_particles", false)):
			spawn_ink_hit_impact(parent, point, sweep_dir, clampf(scale, 0.65, 1.85))
		return
	if not is_deflect_gold and (elem == &"fire" or elem == &"lightning"):
		if not bool(params.get("skip_element_particles", false)):
			var light_e: float = clampf(float(params.get("light_energy", 1.2 * clampf(scale, 0.7, 1.4))), 0.0, 1.8)
			if elem == &"fire":
				spawn_fire_pierce(parent, point, sweep_dir, {
					"is_finisher": true,
					"compact_hit": true,
					"scale": clampf(scale * 0.86, 0.62, 1.32),
					"skip_light": true,
				})
				if light_e > 0.05:
					trigger_pooled_flash_light(parent, point, Color(1.0, 0.44, 0.10), light_e, 2.4 + scale * 0.8, 0.10, false)
			elif elem == &"lightning":
				spawn_element_accent_particles(parent, point, sweep_dir, elem, clampf(scale, 0.65, 1.25), true)
		return
	var pal: Dictionary = _resolve_palette(params)
	var core_col: Color = pal["core_color"]
	var edge_col: Color = pal["edge_color"]

	var nrm := hit_normal.normalized() if hit_normal.length_squared() > 0.0001 else Vector3.BACK
	var vp := parent.get_viewport()
	var camera := vp.get_camera_3d() if vp != null else null
	var view_dir := (camera.global_position - point).normalized() if camera != null else nrm
	if view_dir.is_zero_approx():
		view_dir = Vector3.BACK

	# 主切向：优先贴合挥砍/穿刺方向并投影到面向镜头的清晰展示面
	var primary_axis := sweep_dir.slide(view_dir)
	if primary_axis.length_squared() < 0.001:
		primary_axis = Vector3.RIGHT.slide(view_dir)
	if primary_axis.length_squared() < 0.001:
		primary_axis = Vector3.RIGHT
	primary_axis = primary_axis.normalized()
	var cross_axis := view_dir.cross(primary_axis).normalized()

	var slash_count := clampi(int(params.get("slash_count", 3)), 2, 3)
	var duration := float(params.get("duration", 0.17))
	var burst_root := Node3D.new()
	parent.add_child(burst_root)
	burst_root.global_position = point + view_dir * 0.22
	burst_root.reset_physics_interpolation()

	# 2~3 道交叉细长锐利十字星芒切割线
	var angle_offsets: Array[float] = [
		randf_range(-0.14, 0.14),
		PI * 0.5 + randf_range(-0.24, 0.24),
		randf_range(0.58, 0.92) * (1.0 if randf() > 0.5 else -1.0),
	]
	var length_mults: Array[float] = [2.25, 1.55, 1.15]
	var width_mults: Array[float] = [0.23, 0.17, 0.13]

	for i in range(slash_count):
		var ang := angle_offsets[i]
		var axis_x := (primary_axis * cos(ang) + cross_axis * sin(ang)).normalized()
		var axis_y := view_dir.cross(axis_x).normalized()
		var blade_basis := Basis(axis_x, axis_y, view_dir)

		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		var len_m := length_mults[i] * scale
		var wid_m := width_mults[i] * scale
		q.size = Vector2(len_m, wid_m)
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var s_params := params.duplicate()
		s_params["core_hdr"] = float(params.get("core_hdr", 5.2)) * (1.0 if i == 0 else (0.86 if i == 1 else 0.72))
		var smat := create_starburst_material(s_params)
		mi.material_override = smat
		burst_root.add_child(mi)
		mi.global_transform = Transform3D(blade_basis, burst_root.global_position + view_dir * (0.015 * float(i)))
		mi.reset_physics_interpolation()

		var line_dur := duration * (1.0 if i == 0 else (0.88 if i == 1 else 0.74))
		var tw := mi.create_tween().set_parallel()
		tw.tween_method(func(v: float) -> void:
			smat.set_shader_parameter("progress", v)
		, 0.0, 1.0, line_dur)
		tw.tween_property(mi, "scale", Vector3(1.28, 0.55, 1.0), line_dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)

	# 清理星芒根节点
	var root_timer := parent.get_tree().create_timer(duration + 0.06)
	root_timer.timeout.connect(func() -> void:
		if is_instance_valid(burst_root):
			burst_root.queue_free())

	# 高速飞溅细碎火花粒子（沿受击法线与挥斩切向高速喷射）
	var spark_amount := int(params.get("spark_amount", maxi(10, int(round(14.0 * scale)))))
	if spark_amount > 0:
		var spark_life := float(params.get("spark_lifetime", clampf(0.18 + scale * 0.07, 0.16, 0.34)))
		var sparks := GPUParticles3D.new()
		sparks.emitting = false
		sparks.amount = spark_amount
		sparks.lifetime = spark_life
		sparks.one_shot = true
		sparks.explosiveness = 0.96
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var emit_dir := (sweep_dir.normalized() * 0.58 + nrm * 0.30 + Vector3.UP * 0.24).normalized()
		var proc := ParticleProcessMaterial.new()
		proc.direction = emit_dir
		proc.spread = float(params.get("spark_spread", 58.0))
		proc.initial_velocity_min = float(params.get("spark_vel_min", 4.8 * clampf(scale, 0.75, 1.6)))
		proc.initial_velocity_max = float(params.get("spark_vel_max", 12.2 * clampf(scale, 0.75, 1.75)))
		proc.gravity = Vector3(0.0, -9.2, 0.0)
		proc.damping_min = 4.5
		proc.damping_max = 8.5
		proc.scale_min = 0.65
		proc.scale_max = 1.25
		proc.color = core_col
		sparks.process_material = proc

		var spark_mesh := BoxMesh.new()
		var streak_len := clampf(0.13 + scale * 0.055, 0.11, 0.26)
		spark_mesh.size = Vector3(0.009, streak_len, 0.009)
		var sp_mat := StandardMaterial3D.new()
		sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sp_mat.albedo_color = Color(core_col.r, core_col.g, core_col.b, 0.95)
		sp_mat.emission_enabled = true
		sp_mat.emission = core_col.lerp(edge_col, 0.25)
		sp_mat.emission_energy_multiplier = 2.25
		spark_mesh.material = sp_mat
		sparks.draw_pass_1 = spark_mesh
		sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		if parent is Node3D:
			sparks.position = (parent as Node3D).to_local(point)
		parent.add_child(sparks)
		sparks.global_position = point
		sparks.reset_physics_interpolation()
		sparks.restart()
		sparks.emitting = true
		register_ambient_combat_vfx(sparks, [], true)

		var st := parent.get_tree().create_timer(spark_life + 0.10)
		st.timeout.connect(func() -> void:
			if is_instance_valid(sparks):
				sparks.queue_free())

	# 克制的命中瞬闪点光源（复用固定点光源池，强制 shadow_enabled = false）
	var light_energy: float = float(params.get("light_energy", 1.8 * clampf(scale, 0.7, 1.8)))
	if light_energy > 0.05:
		trigger_pooled_flash_light(parent, point, core_col.lerp(edge_col, 0.30), light_energy, 2.4 + scale * 1.1, 0.09 + scale * 0.025, false)

# ==============================================================================
# 6. 瞬态弧形丝缕刀光（火属性采用「内刃 + 外焰」双层流体火焰刀光 + 少量切线火星，零悬浮火贴图）
# ==============================================================================

static func spawn_arc_slash(parent: Node, origin: Vector3, basis: Basis, config: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	ensure_vfx_resources_cached()
	var arc_deg: float = float(config.get("arc_deg", 140.0))
	var inner_r: float = float(config.get("inner_radius", 0.92))
	var outer_r: float = float(config.get("outer_radius", 1.48))
	var duration: float = float(config.get("duration", 0.22))
	var travel_dist: float = float(config.get("travel_dist", 0.0))
	var travel_dir_var: Variant = config.get("travel_dir", -basis.z)
	var travel_dir: Vector3 = travel_dir_var as Vector3 if travel_dir_var is Vector3 else -basis.z
	if travel_dir.length_squared() > 0.0001:
		travel_dir = travel_dir.normalized()
	var spin_rad: float = deg_to_rad(float(config.get("spin_deg", 0.0)))
	var start_scale: Vector3 = config.get("start_scale", Vector3.ONE * 0.86) as Vector3
	var end_scale: Vector3 = config.get("end_scale", Vector3.ONE * 1.16) as Vector3
	var dual_layer: bool = bool(config.get("dual_layer", false))
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))

	var is_deflect_gold: bool = bool(config.get("deflect_gold", false))
	var slash_elem: StringName = normalize_element_type(config.get("element_type", &"none"))
	var is_fire_dual: bool = (slash_elem == &"fire" and not is_deflect_gold)
	var is_lightning_slash: bool = (slash_elem == &"lightning" and not is_deflect_gold)
	var base_prio: int = int(config.get("render_priority", 2))

	var arc_mesh: ArrayMesh = _get_arc_mesh(arc_deg, inner_r, outer_r)
	var root: Node3D = Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(basis.scaled_local(start_scale), origin)
	root.reset_physics_interpolation()

	# 1. 主层 / 火属性「内刃层」/ 雷属性极细刃弧电丝（紧贴剑锋平面，绝不叠加白光核心层）
	var mat_cfg: Dictionary = config
	if is_fire_dual:
		mat_cfg = config.duplicate()
		mat_cfg["fire_layer"] = 1
		mat_cfg["razor_width"] = minf(float(config.get("razor_width", 0.050)), 0.044)
		mat_cfg["opacity_scale"] = minf(float(config.get("opacity_scale", 0.94)), 0.94)
		mat_cfg["ink_edge_strength"] = maxf(float(config.get("ink_edge_strength", 0.62)), 0.82)
		mat_cfg["render_priority"] = base_prio + 1
	elif is_lightning_slash:
		# 向已验收火刀光宽幅看齐：双层实底（深钴蓝->电蓝实底 + 高速滚动清晰白芯电弧）稳压白天亮石板
		var elec_band_w: float = maxf(outer_r - inner_r, 0.28)
		var elec_extra_w: float = elec_band_w * 0.42
		var elec_inner_r: float = maxf(0.16, inner_r - elec_extra_w * 0.30)
		var elec_outer_r: float = outer_r + elec_extra_w * 0.70
		arc_mesh = _get_arc_mesh(arc_deg, elec_inner_r, elec_outer_r)
		mat_cfg = config.duplicate()
		mat_cfg["core_hdr"] = clampf(float(config.get("core_hdr", 2.32)), 2.10, 2.50)
		mat_cfg["razor_width"] = clampf(float(config.get("razor_width", 0.048)), 0.036, 0.060)
		mat_cfg["opacity_scale"] = clampf(float(config.get("opacity_scale", 0.96)), 0.88, 0.98)
		mat_cfg["ink_edge_strength"] = maxf(float(config.get("ink_edge_strength", 0.78)), 0.78)
		mat_cfg["render_priority"] = base_prio + 1

	var mat: ShaderMaterial = _acquire_slash_ribbon_material(mat_cfg)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = arc_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

	var core_mat: ShaderMaterial = null
	if dual_layer and not is_fire_dual and not is_lightning_slash and not _should_use_air_slash(mat_cfg):
		var core_cfg: Dictionary = mat_cfg.duplicate()
		core_cfg["core_hdr"] = float(config.get("core_hdr", 3.8)) * 1.25
		core_cfg["core_sharpness"] = float(config.get("core_sharpness", 11.0))
		core_cfg["render_priority"] = base_prio + 1
		core_mat = _acquire_slash_core_material(core_cfg)
		var core_mi: MeshInstance3D = MeshInstance3D.new()
		core_mi.mesh = arc_mesh
		core_mi.material_override = core_mat
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core_mi.scale = Vector3(1.01, 1.0, 1.01)
		root.add_child(core_mi)

	# 2. 火属性「外焰层」：同挥砍平面、宽度 1.75x、生命周期延长 +0.10s，挥过后自然向尾部撕裂燃尽
	var outer_flame_mi: MeshInstance3D = null
	var outer_flame_mat: ShaderMaterial = null
	var flame_extra_dur: float = clampf(float(config.get("fire_outer_extra_duration", 0.10)), 0.08, 0.12)
	var total_dur: float = duration + flame_extra_dur if is_fire_dual else duration
	if is_fire_dual:
		var band_w: float = maxf(outer_r - inner_r, 0.28)
		var flame_width_mult: float = clampf(float(config.get("fire_width_mult", 1.75)), 1.65, 1.85)
		var extra_w: float = band_w * (flame_width_mult - 1.0)
		var flame_inner_r: float = maxf(0.14, inner_r - extra_w * 0.34)
		var flame_outer_r: float = outer_r + extra_w * 0.66
		var outer_arc_mesh: ArrayMesh = _get_arc_mesh(arc_deg, flame_inner_r, flame_outer_r)
		var flame_cfg: Dictionary = config.duplicate()
		flame_cfg["fire_layer"] = 2
		flame_cfg["razor_position"] = clampf((outer_r - flame_inner_r) / maxf(flame_outer_r - flame_inner_r, 0.10) * 0.90, 0.54, 0.74)
		flame_cfg["flow_speed"] = maxf(float(config.get("flow_speed", 6.2)), 6.2)
		flame_cfg["tail_fray"] = maxf(float(config.get("tail_fray", 1.48)), 1.48)
		flame_cfg["ink_edge_strength"] = maxf(float(config.get("ink_edge_strength", 0.88)), 0.88)
		flame_cfg["opacity_scale"] = clampf(float(config.get("opacity_scale", 0.92)), 0.75, 0.94)
		flame_cfg["render_priority"] = base_prio
		outer_flame_mat = _acquire_slash_ribbon_material(flame_cfg)
		outer_flame_mi = MeshInstance3D.new()
		outer_flame_mi.mesh = outer_arc_mesh
		outer_flame_mi.material_override = outer_flame_mat
		outer_flame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(outer_flame_mi)

	var end_pos: Vector3 = origin + travel_dir * travel_dist
	var duck_mats: Array[ShaderMaterial] = [mat]
	if core_mat != null:
		duck_mats.append(core_mat)
	if outer_flame_mat != null:
		duck_mats.append(outer_flame_mat)
	register_ambient_combat_vfx(root, duck_mats, false)
	var dissolve_delay: float = clampf(float(config.get("dissolve_delay", 0.16)), 0.02, 0.85)
	var head_sweep_speed: float = float(config.get("head_sweep_speed", 4.5))
	var tw: Tween = root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(root):
			return
		var inner_u: float = clampf(elapsed_t / maxf(duration, 0.01), 0.0, 1.0)
		var outer_u: float = clampf(elapsed_t / maxf(total_dur, 0.01), 0.0, 1.0)
		var ease_u: float = 1.0 - pow(1.0 - outer_u, 2.3)
		var rot_b: Basis = basis * Basis(Vector3.UP, spin_rad * ease_u)
		var cur_s: Vector3 = start_scale.lerp(end_scale, ease_u)
		root.global_transform = Transform3D(rot_b.scaled_local(cur_s), origin.lerp(end_pos, ease_u))
		var head_c: float = clampf(inner_u * head_sweep_speed, 0.22, 1.0)
		var inner_diss: float = smoothstep(dissolve_delay, 1.0, inner_u)
		mat.set_shader_parameter("head_clip", head_c)
		mat.set_shader_parameter("dissolve_progress", inner_diss)
		mi.visible = inner_u < 0.995
		if core_mat != null:
			core_mat.set_shader_parameter("dissolve_progress", inner_diss)
		if outer_flame_mat != null:
			outer_flame_mat.set_shader_parameter("head_clip", clampf(inner_u * (head_sweep_speed * 0.92), 0.18, 1.0))
			outer_flame_mat.set_shader_parameter("dissolve_progress", smoothstep(dissolve_delay * 0.85, 1.0, outer_u))
	, 0.0, total_dur, total_dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mi):
			mi.material_override = null
		if is_instance_valid(outer_flame_mi):
			outer_flame_mi.material_override = null
		if is_instance_valid(root):
			root.queue_free()
		_release_slash_ribbon_material(mat)
		if core_mat != null:
			_release_slash_core_material(core_mat)
		if outer_flame_mat != null:
			_release_slash_ribbon_material(outer_flame_mat)
	)

	if not is_deflect_gold and not bool(config.get("skip_element_particles", false)):
		if slash_elem == &"fire":
			# 仅沿挥砍切线速度方向甩出少量细小拉伸火星（零悬浮火贴图）
			if not bool(config.get("skip_fire_preset", false)):
				var spark_origin: Vector3 = origin + (-basis.z) * (outer_r * 0.80)
				var tangent_dir: Vector3 = (basis.x * 0.76 + travel_dir * 0.64).normalized()
				spawn_fire_slash_sparks(parent, spark_origin, tangent_dir, 9, clampf(outer_r * 0.55, 0.72, 1.35), ignore_ts)
		elif slash_elem == &"lightning":
			var emit_pos: Vector3 = origin + (-basis.z) * (outer_r * 0.55)
			spawn_element_accent_particles(parent, emit_pos, travel_dir, slash_elem, clampf(outer_r * 0.65, 0.7, 1.6), false)

# ==============================================================================
# 6B. 通用蓄势十字星芒提示点 / 向内聚拢气流丝线 / 定向碎石 / 地面风压尘屑 / 高空下劈光柱
# ==============================================================================

static func spawn_star_glint(parent: Node, point: Vector3, scale := 1.0, duration := 0.24,
		params: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	# 白光替换制：火/雷附魔技能强制跳过无属性白色大十字星芒（保留金色弹反与无属性普攻）
	var is_deflect_gold: bool = bool(params.get("deflect_gold", false))
	var glint_elem: StringName = normalize_element_type(params.get("element_type", &"none"))
	if not is_deflect_gold and (glint_elem == &"fire" or glint_elem == &"lightning"):
		return
	var pal: Dictionary = _resolve_palette(params)
	var core_col: Color = pal["core_color"]
	var vp := parent.get_viewport()
	var camera := vp.get_camera_3d() if vp != null else null
	var view_dir := (camera.global_position - point).normalized() if camera != null else Vector3.BACK
	if view_dir.is_zero_approx():
		view_dir = Vector3.BACK
	var axis_x := Vector3.RIGHT.slide(view_dir)
	if axis_x.length_squared() < 0.001:
		axis_x = Vector3.FORWARD.slide(view_dir)
	axis_x = axis_x.normalized()
	var axis_y := view_dir.cross(axis_x).normalized()

	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = point + view_dir * 0.18
	root.reset_physics_interpolation()

	var tilt_deg: float = float(params.get("tilt_deg", 0.0))
	var horizontal_bias: bool = bool(params.get("horizontal_bias", false))
	var ignore_ts: bool = bool(params.get("ignore_time_scale", false))
	var angles: Array[float] = [deg_to_rad(tilt_deg), deg_to_rad(tilt_deg + 90.0), deg_to_rad(tilt_deg + 45.0)]
	var lengths: Array[float] = [2.65 * scale, 1.05 * scale, 0.90 * scale] if horizontal_bias else [2.25 * scale, 1.65 * scale, 1.10 * scale]
	var widths: Array[float] = [0.15 * scale, 0.13 * scale, 0.11 * scale] if horizontal_bias else [0.22 * scale, 0.18 * scale, 0.13 * scale]
	var ray_count: int = clampi(int(params.get("ray_count", 2)), 2, 3)

	var used_mats: Array[ShaderMaterial] = []
	for i: int in range(ray_count):
		var a: float = angles[i]
		var rx: Vector3 = (axis_x * cos(a) + axis_y * sin(a)).normalized()
		var ry: Vector3 = view_dir.cross(rx).normalized()
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _get_unit_quad_mesh()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var smat: ShaderMaterial = _acquire_starburst_material(params)
		used_mats.append(smat)
		var base_hdr: float = float(params.get("core_hdr", 2.45))
		var max_hdr: float = 3.4 if bool(params.get("deflect_gold", false)) else 2.60
		smat.set_shader_parameter("core_hdr", clampf(base_hdr * (1.0 if i == 0 else 0.85), 1.1, max_hdr))
		mi.material_override = smat
		root.add_child(mi)
		var base_s: Vector3 = Vector3(lengths[i], widths[i], 1.0)
		mi.global_transform = Transform3D(Basis(rx, ry, view_dir), root.global_position + view_dir * (0.01 * float(i)))
		mi.reset_physics_interpolation()
		mi.scale = Vector3(base_s.x * 0.35, base_s.y * 0.35, 1.0)
		var tw: Tween = mi.create_tween().set_parallel()
		if ignore_ts:
			tw.set_ignore_time_scale(true)
		tw.tween_method(func(v: float) -> void:
			smat.set_shader_parameter("progress", v)
		, 0.0, 1.0, duration)
		tw.tween_property(mi, "scale", Vector3(base_s.x * 1.22, base_s.y * 0.72, 1.0), duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)

	var light_e: float = float(params.get("light_energy", 1.8))
	if light_e > 0.05:
		trigger_pooled_flash_light(parent, point, core_col, light_e, 2.8 * scale, duration, ignore_ts)

	var cleanup_tw: Tween = root.create_tween()
	if ignore_ts:
		cleanup_tw.set_ignore_time_scale(true)
	cleanup_tw.tween_interval(duration + 0.05)
	cleanup_tw.tween_callback(func() -> void:
		if is_instance_valid(root):
			root.queue_free()
		for m: ShaderMaterial in used_mats:
			_release_starburst_material(m)
	)

static func spawn_inward_airflow(parent: Node, center: Vector3, radius := 2.6, duration := 0.28,
		params: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var strand_count: int = clampi(int(params.get("strand_count", 6)), 3, 10)
	var ignore_ts: bool = bool(params.get("ignore_time_scale", false))
	var h_span: float = float(params.get("height_span", 0.28))
	var arc_mesh: ArrayMesh = _get_arc_mesh(82.0, 0.88, 1.02)
	for i: int in range(strand_count):
		var start_yaw: float = (float(i) / float(strand_count)) * TAU + randf_range(-0.22, 0.22)
		var tilt_x: float = deg_to_rad(randf_range(-16.0, 16.0))
		var tilt_z: float = deg_to_rad(randf_range(-18.0, 18.0))
		var h_off: float = randf_range(-h_span, h_span)
		var root: Node3D = Node3D.new()
		parent.add_child(root)
		var base_b: Basis = Basis(Vector3.UP, start_yaw) * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
		var start_r: float = radius * randf_range(0.92, 1.12)
		var end_r: float = radius * 0.16
		root.global_transform = Transform3D(base_b.scaled_local(Vector3(start_r, 1.0, start_r)), center + Vector3.UP * h_off)
		root.reset_physics_interpolation()

		var cfg: Dictionary = params.duplicate()
		cfg["streak_density"] = 14.0
		cfg["tail_fray"] = 1.45
		cfg["razor_width"] = 0.052
		cfg["core_hdr"] = float(params.get("core_hdr", 2.2))
		cfg["ink_edge_strength"] = float(params.get("ink_edge_strength", 0.72))
		var mat: ShaderMaterial = _acquire_slash_ribbon_material(cfg)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = arc_mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

		var spin_rad: float = deg_to_rad(randf_range(95.0, 145.0))
		var tw: Tween = root.create_tween()
		if ignore_ts:
			tw.set_ignore_time_scale(true)
		tw.tween_method(func(u: float) -> void:
			if not is_instance_valid(root):
				return
			var ease_u: float = u * u * (3.0 - 2.0 * u)
			var cur_r: float = lerpf(start_r, end_r, ease_u)
			var cur_b: Basis = Basis(Vector3.UP, start_yaw + spin_rad * ease_u) * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
			root.global_transform = Transform3D(cur_b.scaled_local(Vector3(cur_r, 1.0, cur_r)), center + Vector3.UP * (h_off * (1.0 - ease_u * 0.7)))
			mat.set_shader_parameter("dissolve_progress", smoothstep(0.32, 1.0, u))
		, 0.0, 1.0, duration)
		tw.tween_callback(func() -> void:
			if is_instance_valid(mi):
				mi.material_override = null
			if is_instance_valid(root):
				root.queue_free()
			_release_slash_ribbon_material(mat)
		)

static func spawn_rock_debris(parent: Node, point: Vector3, impulse_dir: Vector3,
		count := 14, scale := 1.0, spread := 58.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var rocks := CPUParticles3D.new()
	rocks.emitting = false
	rocks.amount = count
	rocks.lifetime = clampf(0.52 + scale * 0.14, 0.45, 0.92)
	rocks.one_shot = true
	rocks.explosiveness = 0.96
	rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rocks.mesh = _get_rock_chunk_mesh()

	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.34, 0.33, 0.31)
	rmat.roughness = 0.92
	rmat.metallic = 0.08
	rocks.material_override = rmat

	rocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	rocks.emission_sphere_radius = 0.28 * scale
	var dir := impulse_dir.normalized() if impulse_dir.length_squared() > 0.001 else Vector3.UP
	rocks.direction = (dir * 0.65 + Vector3.UP * 0.55).normalized()
	rocks.spread = spread
	rocks.gravity = Vector3(0.0, -16.5, 0.0)
	rocks.initial_velocity_min = 3.8 * scale
	rocks.initial_velocity_max = 9.4 * scale
	rocks.angular_velocity_min = -420.0
	rocks.angular_velocity_max = 420.0
	rocks.scale_amount_min = 0.45 * scale
	rocks.scale_amount_max = 1.25 * scale
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 1.0))
	sc.add_point(Vector2(0.68, 0.95))
	sc.add_point(Vector2(1.0, 0.0))
	rocks.scale_amount_curve = sc
	if parent is Node3D:
		rocks.position = (parent as Node3D).to_local(point)
	parent.add_child(rocks)
	rocks.global_position = point
	rocks.reset_physics_interpolation()
	rocks.restart()
	rocks.emitting = true
	var timer := parent.get_tree().create_timer(rocks.lifetime + 0.14)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(rocks):
			rocks.queue_free())

static func spawn_ground_dust_burst(parent: Node, point: Vector3, forward: Vector3,
		amount := 14, radius := 0.85, vel_max := 3.2, scale_max := 1.2, radial := true) -> void:
	if not ground_dust_enabled:
		return
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var dust: CPUParticles3D = CPUParticles3D.new()
	dust.emitting = false
	dust.amount = amount
	dust.lifetime = clampf(0.42 + scale_max * 0.14, 0.34, 0.72)
	dust.one_shot = true
	dust.explosiveness = 0.94
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.sorting_offset = 6.0
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(1.05, 0.76)
	dust.mesh = quad
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = GROUND_DUST_SHADER
	mat.render_priority = 2
	dust.material_override = mat
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_axis = Vector3.UP
	dust.emission_ring_height = 0.06
	dust.emission_ring_radius = radius
	dust.emission_ring_inner_radius = radius * 0.30
	if radial:
		dust.direction = Vector3(1.0, 0.16, 0.0)
		dust.spread = 180.0
		dust.flatness = 0.86
	else:
		var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd.is_zero_approx():
			fwd = Vector3.FORWARD
		dust.direction = (fwd * 0.72 + Vector3.UP * 0.32).normalized()
		dust.spread = 68.0
	dust.gravity = Vector3(0.0, 0.42, 0.0)
	dust.initial_velocity_min = vel_max * 0.42
	dust.initial_velocity_max = vel_max
	dust.damping_min = 3.2
	dust.damping_max = 5.2
	dust.scale_amount_min = scale_max * 0.50
	dust.scale_amount_max = scale_max
	var curve := Curve.new()
	curve.max_value = 2.0
	curve.add_point(Vector2(0.0, 0.55))
	curve.add_point(Vector2(0.35, 1.35))
	curve.add_point(Vector2(1.0, 1.85))
	dust.scale_amount_curve = curve
	if parent is Node3D:
		dust.position = (parent as Node3D).to_local(point)
	parent.add_child(dust)
	dust.global_position = point
	dust.reset_physics_interpolation()
	dust.restart()
	dust.emitting = true
	var timer := parent.get_tree().create_timer(dust.lifetime + 0.14)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(dust):
			dust.queue_free())

static func spawn_vertical_cleave_pillar(parent: Node, base_point: Vector3, forward: Vector3,
		height := 7.4, width := 1.75, duration := 0.44, params: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	var root := Node3D.new()
	parent.add_child(root)
	var base_b := Basis(Vector3.UP, yaw)
	var start_scl := Vector3(width * 0.65, height * 0.82, width * 0.65)
	var end_scl := Vector3(width * 1.42, height * 1.08, width * 1.42)
	root.global_transform = Transform3D(base_b.scaled_local(start_scl), base_point)
	root.reset_physics_interpolation()

	var outer_cfg := params.duplicate()
	outer_cfg["razor_position"] = 0.50
	outer_cfg["razor_width"] = 0.14
	outer_cfg["streak_density"] = 10.0
	outer_cfg["streak_stretch"] = 2.2
	outer_cfg["flow_speed"] = 6.5
	outer_cfg["core_hdr"] = float(params.get("core_hdr", 4.6))
	outer_cfg["ink_edge_strength"] = float(params.get("ink_edge_strength", 0.72))
	var outer_mat := create_slash_ribbon_material(outer_cfg)

	var core_cfg := params.duplicate()
	core_cfg["core_hdr"] = float(params.get("core_hdr", 4.6)) * 1.45
	core_cfg["core_sharpness"] = 10.0
	core_cfg["flow_speed"] = 8.5
	core_cfg["render_priority"] = 3
	var core_mat := create_slash_core_material(core_cfg)

	var p_mesh := _get_pillar_mesh()
	var outer_mi := MeshInstance3D.new()
	outer_mi.mesh = p_mesh
	outer_mi.material_override = outer_mat
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer_mi)

	var core_mi := MeshInstance3D.new()
	core_mi.mesh = p_mesh
	core_mi.material_override = core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mi.scale = Vector3(0.58, 1.02, 0.58)
	root.add_child(core_mi)

	var tw := root.create_tween()
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(root):
			return
		var ease_u := 1.0 - pow(1.0 - u, 2.4)
		var cur_s := start_scl.lerp(end_scl, ease_u)
		root.global_transform = Transform3D(base_b.scaled_local(cur_s), base_point)
		var diss := smoothstep(0.18, 1.0, u)
		outer_mat.set_shader_parameter("dissolve_progress", diss)
		core_mat.set_shader_parameter("dissolve_progress", diss)
	, 0.0, 1.0, duration)
	tw.tween_callback(root.queue_free)

# ==============================================================================
# 7. 极细银白穿刺光束 + 锥形破风气环（用于直剑 Q 疾影连刺 & R 贯空穿刺）
# ==============================================================================

static func spawn_pierce_beam(parent: Node, start_pos: Vector3, direction: Vector3,
		config: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var length_m := float(config.get("length", 3.8))
	var width_m := float(config.get("width", 0.22))
	var advance_m := float(config.get("advance", 1.15))
	var duration := float(config.get("duration", 0.22))
	var with_cone_ring := bool(config.get("with_cone_ring", true))

	var root := Node3D.new()
	parent.add_child(root)
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var beam_basis := Basis.looking_at(dir, up)
	root.global_transform = Transform3D(beam_basis.scaled_local(Vector3(width_m, width_m, length_m * 0.48)), start_pos)
	root.reset_physics_interpolation()

	var beam_elem: StringName = normalize_element_type(config.get("element_type", &"none"))
	var is_deflect_gold: bool = bool(config.get("deflect_gold", false))
	var is_fire_beam: bool = (beam_elem == &"fire" and not is_deflect_gold)
	var is_lightning_beam: bool = (beam_elem == &"lightning" and not is_deflect_gold)

	# 外层丝缕暗边破风层 / 火属性流体外焰层 / 雷属性极细电丝层
	var outer_cfg: Dictionary = config.duplicate()
	outer_cfg["razor_position"] = 0.50
	outer_cfg["razor_width"] = 0.095
	outer_cfg["streak_density"] = float(config.get("streak_density", 16.0))
	outer_cfg["streak_stretch"] = float(config.get("streak_stretch", 2.0))
	outer_cfg["flow_speed"] = float(config.get("flow_speed", 7.5))
	outer_cfg["core_hdr"] = 1.44 if is_fire_beam else (2.32 if is_lightning_beam else float(config.get("core_hdr", 3.6)))
	outer_cfg["ink_edge_strength"] = maxf(float(config.get("ink_edge_strength", 0.52)), 0.82 if is_fire_beam else (0.76 if is_lightning_beam else 0.52))
	if is_fire_beam:
		outer_cfg["fire_layer"] = 2
	var outer_mat: ShaderMaterial = _acquire_slash_ribbon_material(outer_cfg)

	var outer_mi: MeshInstance3D = MeshInstance3D.new()
	outer_mi.mesh = _get_cross_beam_mesh()
	outer_mi.material_override = outer_mat
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_fire_beam:
		outer_mi.scale = Vector3(1.68, 1.68, 1.0)
	elif is_lightning_beam:
		outer_mi.scale = Vector3(1.24, 1.24, 1.0)
	root.add_child(outer_mi)

	# 内层高 HDR 白金穿刺针芯（火/雷附魔与无属性破空均关闭额外白芯叠加，彻底防过曝发白）
	var core_mat: ShaderMaterial = null
	var core_mi: MeshInstance3D = null
	if not is_fire_beam and not is_lightning_beam and not _should_use_air_slash(outer_cfg):
		var core_cfg: Dictionary = config.duplicate()
		core_cfg["core_hdr"] = float(config.get("core_hdr", 3.6)) * 1.45
		core_cfg["core_sharpness"] = float(config.get("core_sharpness", 15.0))
		core_cfg["flow_speed"] = 9.0
		core_cfg["render_priority"] = 3
		core_mat = _acquire_slash_core_material(core_cfg)

		core_mi = MeshInstance3D.new()
		core_mi.mesh = _get_cross_beam_mesh()
		core_mi.material_override = core_mat
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core_mi.scale = Vector3(0.72, 0.72, 1.02)
		root.add_child(core_mi)

	var beam_duck_mats: Array[ShaderMaterial] = [outer_mat]
	if core_mat != null:
		beam_duck_mats.append(core_mat)
	register_ambient_combat_vfx(root, beam_duck_mats, false)

	var tw: Tween = root.create_tween()
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(root):
			return
		var ease_u: float = 1.0 - pow(1.0 - u, 2.5)
		var pos: Vector3 = start_pos + dir * (advance_m * ease_u)
		var cur_len: float = lerpf(length_m * 0.48, length_m * 1.12, minf(u * 3.6, 1.0))
		var cur_wid: float = width_m * lerpf(1.18, 0.28, u)
		root.global_transform = Transform3D(beam_basis.scaled_local(Vector3(cur_wid, cur_wid, cur_len)), pos)
		var diss: float = smoothstep(0.18, 1.0, u)
		outer_mat.set_shader_parameter("dissolve_progress", diss)
		if core_mat != null:
			core_mat.set_shader_parameter("dissolve_progress", diss)
	, 0.0, 1.0, duration)
	tw.tween_callback(func() -> void:
		if is_instance_valid(outer_mi):
			outer_mi.material_override = null
		if is_instance_valid(core_mi):
			core_mi.material_override = null
		if is_instance_valid(root):
			root.queue_free()
		_release_slash_ribbon_material(outer_mat)
		if core_mat != null:
			_release_slash_core_material(core_mat)
	)

	# 锥形破风气环（穿刺音爆感）
	if with_cone_ring:
		var ring_size := float(config.get("cone_ring_size", clampf(width_m * 4.4, 0.72, 2.2)))
		var ring_depth := float(config.get("cone_depth", clampf(length_m * 0.14, 0.36, 0.85)))
		var ring_params := {
			"element_type": config.get("element_type", &"none"),
			"deflect_gold": bool(config.get("deflect_gold", false)),
			"cone_depth": ring_depth,
			"advance_dist": advance_m * 0.65,
			"ring_thickness": 0.10,
			"core_hdr": float(config.get("core_hdr", 3.6)) * 0.95,
			"edge_hdr": float(config.get("edge_hdr", 1.45)),
			"ink_edge_strength": float(config.get("ink_edge_strength", 0.45)),
		}
		if config.has("core_color"):
			ring_params["core_color"] = config["core_color"]
		if config.has("edge_color"):
			ring_params["edge_color"] = config["edge_color"]
		if config.has("ink_edge_color"):
			ring_params["ink_edge_color"] = config["ink_edge_color"]
		spawn_shockwave_ring(parent, start_pos + dir * (length_m * 0.24), dir, ring_size, duration * 0.85, ring_params)

	if not bool(config.get("deflect_gold", false)) and not bool(config.get("skip_element_particles", false)):
		if beam_elem == &"fire":
			if not bool(config.get("skip_fire_preset", false)):
				var is_fin: bool = bool(config.get("is_finisher", width_m >= 0.30))
				spawn_fire_pierce(parent, start_pos, dir, {
					"is_finisher": is_fin,
					"length": length_m,
					"scale": clampf(width_m * 3.1, 0.68, 1.35),
				})
		elif beam_elem == &"lightning":
			spawn_element_accent_particles(parent, start_pos + dir * (length_m * 0.42), dir, beam_elem, clampf(width_m * 3.2, 0.65, 1.4), false)

# ==============================================================================
# 7B. 精准弹反专属：统一招架起手金芒 / 金白拼刀大爆发 / 双层白金十字星芒
# ==============================================================================

static func spawn_deflect_stance_glint(parent: Node, point: Vector3, forward: Vector3,
		scale := 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	# 1. 弹反招架窗口起手白金十字星芒（全武器统一金色弹反辨识点）
	spawn_star_glint(parent, point, 0.78 * scale, 0.22, {
		"deflect_gold": true,
		"tilt_deg": 18.0,
		"ray_count": 2,
		"core_hdr": 6.4,
		"edge_hdr": 2.35,
		"ink_edge_strength": 0.48,
		"light_energy": 2.1 * scale,
	})
	# 2. 身前紧凑鎏金招架护锋环（仅持续 0.22s 弹反窗口，清晰提示精准格挡时机）
	spawn_shockwave_ring(parent, point + fwd * 0.08, fwd, 1.55 * scale, 0.22, {
		"deflect_gold": true,
		"ring_thickness": 0.085,
		"radial_streaks": 14.0,
		"core_hdr": 4.8,
		"edge_hdr": 2.1,
		"ink_edge_strength": 0.46,
		"opacity_scale": 0.84,
	})

static func spawn_deflect_clash_burst(parent: Node, clash_point: Vector3, forward: Vector3,
		scale := 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var right := fwd.cross(Vector3.UP).normalized()
	var sweep := (right * 0.72 + Vector3.UP * 0.68).normalized()

	# 1. 放大白金色十字星芒爆点（hit_spark_burst 金色变体 + 高速鎏金拉丝火星）
	spawn_hit_spark_burst(parent, clash_point, fwd, sweep, 1.55 * scale, {
		"deflect_gold": true,
		"slash_count": 3,
		"duration": 0.28,
		"core_hdr": 7.6,
		"edge_hdr": 2.6,
		"ink_edge_strength": 0.56,
		"spark_amount": int(round(36.0 * scale)),
		"spark_spread": 96.0,
		"spark_vel_min": 6.5,
		"spark_vel_max": 16.5,
		"spark_lifetime": 0.34,
		"light_energy": 4.4 * scale,
	})

	# 2. 双层叠加锋锐白金十字星芒（交错 45°，强视觉记忆点）
	spawn_star_glint(parent, clash_point, 1.42 * scale, 0.24, {
		"deflect_gold": true,
		"tilt_deg": 12.0,
		"ray_count": 3,
		"core_hdr": 8.4,
		"edge_hdr": 2.8,
		"ink_edge_strength": 0.54,
		"light_energy": 3.2 * scale,
	})
	spawn_star_glint(parent, clash_point, 1.05 * scale, 0.20, {
		"deflect_gold": true,
		"tilt_deg": 57.0,
		"ray_count": 2,
		"core_hdr": 7.2,
		"edge_hdr": 2.5,
		"ink_edge_strength": 0.48,
		"light_energy": 0.0,
	})

	# 3. 鎏金扩散空气冲击波环（shockwave_ring 金色变体：正向迎击主环 + 地面水平回响环）
	spawn_shockwave_ring(parent, clash_point, fwd, 3.6 * scale, 0.30, {
		"deflect_gold": true,
		"ring_thickness": 0.115,
		"radial_streaks": 18.0,
		"core_hdr": 6.2,
		"edge_hdr": 2.45,
		"ink_edge_strength": 0.54,
		"advance_dist": 0.35,
	})
	spawn_shockwave_ring(parent, clash_point - Vector3.UP * 0.22, Vector3.UP, 2.9 * scale, 0.27, {
		"deflect_gold": true,
		"ring_thickness": 0.085,
		"radial_streaks": 16.0,
		"core_hdr": 4.8,
		"edge_hdr": 2.1,
		"ink_edge_strength": 0.48,
	})

static func spawn_deflect_gold_dual_starburst(parent: Node, point: Vector3, forward: Vector3,
		scale := 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var fwd := forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	# 外层白金大十字星芒
	spawn_star_glint(parent, point, 1.38 * scale, 0.26, {
		"deflect_gold": true,
		"tilt_deg": 0.0,
		"ray_count": 2,
		"core_hdr": 8.0,
		"edge_hdr": 2.7,
		"ink_edge_strength": 0.52,
		"light_energy": 3.4 * scale,
	})
	# 内层 45° 鎏金锐芒 + 定向火花
	spawn_star_glint(parent, point + fwd * 0.08, 0.96 * scale, 0.21, {
		"deflect_gold": true,
		"tilt_deg": 45.0,
		"ray_count": 2,
		"core_hdr": 7.0,
		"edge_hdr": 2.5,
		"ink_edge_strength": 0.46,
		"light_energy": 0.0,
	})

# ==============================================================================
# 7C. 右键强化闪避专属：「金蝉脱壳 / 缩地影步」三段式招牌特效（纯冷白 + 墨玄色）
# ==============================================================================

## 阶段 1（0.00s 起手脱壳）：原地分身腰脚处弹开锐利冷白细线空间波纹环（0.18s）+ 细碎水墨银屑
static func spawn_enhanced_dodge_origin_burst(parent: Node, origin: Vector3, dodge_dir: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var st: SceneTree = parent.get_tree()
	if st == null:
		return
	var dir: Vector3 = Vector3(dodge_dir.x, 0.0, dodge_dir.z)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD

	# 1. 锐利冷白细线空间波纹环（0.18s 快扩快消，高度约束在腰脚间）
	spawn_shockwave_ring(parent, origin + Vector3.UP * 0.52, Vector3.UP, 2.30, 0.18, {
		"core_color": Color(0.97, 0.99, 1.0),
		"edge_color": Color(0.74, 0.87, 0.96),
		"ink_edge_color": Color(0.03, 0.04, 0.06),
		"ring_thickness": 0.036,
		"radial_streaks": 18.0,
		"core_hdr": 2.25,
		"edge_hdr": 0.98,
		"ink_edge_strength": 0.80,
		"opacity_scale": 0.92,
		"render_priority": 4,
	})

	# 2. 向四周甩开的细碎玄墨屑（Alpha-Blend 暗墨衬托）
	var ink_flakes: CPUParticles3D = CPUParticles3D.new()
	ink_flakes.emitting = false
	ink_flakes.amount = 10
	ink_flakes.lifetime = 0.24
	ink_flakes.one_shot = true
	ink_flakes.explosiveness = 0.96
	ink_flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink_q: QuadMesh = QuadMesh.new()
	ink_q.size = Vector2(0.085, 0.085)
	var ink_m: StandardMaterial3D = StandardMaterial3D.new()
	ink_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink_m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	ink_m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ink_m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	ink_m.vertex_color_use_as_albedo = true
	ink_m.albedo_texture = get_soft_smoke_texture()
	ink_m.albedo_color = Color(0.04, 0.05, 0.07, 0.82)
	ink_q.material = ink_m
	ink_flakes.mesh = ink_q
	ink_flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	ink_flakes.emission_ring_axis = Vector3.UP
	ink_flakes.emission_ring_height = 0.36
	ink_flakes.emission_ring_radius = 0.34
	ink_flakes.emission_ring_inner_radius = 0.14
	ink_flakes.direction = Vector3(-dir.x * 0.35, 0.18, -dir.z * 0.35).normalized()
	ink_flakes.spread = 155.0
	ink_flakes.gravity = Vector3(0.0, 0.35, 0.0)
	ink_flakes.initial_velocity_min = 2.6
	ink_flakes.initial_velocity_max = 5.4
	ink_flakes.damping_min = 7.0
	ink_flakes.damping_max = 12.0
	ink_flakes.scale_amount_min = 0.55
	ink_flakes.scale_amount_max = 1.15
	var ink_ramp: Gradient = Gradient.new()
	ink_ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	ink_ramp.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.95), Color(1.0, 1.0, 1.0, 0.72), Color(1.0, 1.0, 1.0, 0.0)])
	ink_flakes.color_ramp = ink_ramp
	parent.add_child(ink_flakes)
	ink_flakes.global_position = origin + Vector3.UP * 0.62
	ink_flakes.reset_physics_interpolation()
	ink_flakes.restart()
	ink_flakes.emitting = true
	st.create_timer(ink_flakes.lifetime + 0.10).timeout.connect(func() -> void:
		if is_instance_valid(ink_flakes):
			ink_flakes.queue_free())

	# 3. 细碎冷银闪屑（少量高亮银白微粒）
	var silver_motes: GPUParticles3D = GPUParticles3D.new()
	silver_motes.emitting = false
	silver_motes.amount = 8
	silver_motes.lifetime = 0.22
	silver_motes.one_shot = true
	silver_motes.explosiveness = 0.96
	silver_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sproc: ParticleProcessMaterial = ParticleProcessMaterial.new()
	sproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	sproc.emission_ring_axis = Vector3.UP
	sproc.emission_ring_height = 0.42
	sproc.emission_ring_radius = 0.32
	sproc.direction = Vector3(dir.x * 0.2, 0.25, dir.z * 0.2).normalized()
	sproc.spread = 165.0
	sproc.initial_velocity_min = 3.2
	sproc.initial_velocity_max = 6.8
	sproc.gravity = Vector3.ZERO
	sproc.damping_min = 9.0
	sproc.damping_max = 14.0
	sproc.color = Color(0.94, 0.98, 1.0, 0.90)
	silver_motes.process_material = sproc
	var smesh: BoxMesh = BoxMesh.new()
	smesh.size = Vector3(0.008, 0.075, 0.008)
	var smat: StandardMaterial3D = StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.albedo_color = Color(0.95, 0.98, 1.0, 0.88)
	smat.emission_enabled = true
	smat.emission = Color(0.84, 0.94, 1.0)
	smat.emission_energy_multiplier = 2.1
	smesh.material = smat
	silver_motes.draw_pass_1 = smesh
	silver_motes.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	parent.add_child(silver_motes)
	silver_motes.global_position = origin + Vector3.UP * 0.65
	silver_motes.reset_physics_interpolation()
	silver_motes.restart()
	silver_motes.emitting = true
	st.create_timer(silver_motes.lifetime + 0.10).timeout.connect(func() -> void:
		if is_instance_valid(silver_motes):
			silver_motes.queue_free())

## 阶段 2（0.00s~0.16s 高速瞬步路径）：双层流光丝带（纯白细芯 + 淡墨冷银拖尾）+ 极窄破空流光闪线
static func spawn_enhanced_dodge_trail(parent: Node, actor: Node3D, start_pos: Vector3,
		dodge_dir: Vector3, dash_duration: float = 0.16) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var dir: Vector3 = Vector3(dodge_dir.x, 0.0, dodge_dir.z)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD

	var trail_root: Node3D = Node3D.new()
	trail_root.name = "EnhancedDodgeDualRibbonTrail"
	parent.add_child(trail_root)
	trail_root.global_position = Vector3.ZERO
	trail_root.reset_physics_interpolation()

	# 外层：淡墨冷银衬底流光丝带（Alpha-Blend 玄墨外缘 + 冷银主体，清晰不发白）
	var outer_mesh: ImmediateMesh = ImmediateMesh.new()
	var outer_mat: ShaderMaterial = create_slash_ribbon_material({
		"keep_legacy_ribbon": true,
		"core_color": Color(0.88, 0.95, 1.0),
		"edge_color": Color(0.56, 0.68, 0.80),
		"ink_edge_color": Color(0.03, 0.04, 0.07),
		"streak_density": 14.0,
		"streak_stretch": 2.1,
		"flow_speed": 7.2,
		"tail_fray": 1.45,
		"razor_position": 0.50,
		"razor_width": 0.16,
		"core_hdr": 1.65,
		"edge_hdr": 0.92,
		"ink_edge_strength": 0.68,
		"opacity_scale": 0.82,
		"render_priority": 3,
	})
	var outer_mi: MeshInstance3D = MeshInstance3D.new()
	outer_mi.mesh = outer_mesh
	outer_mi.material_override = outer_mat
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail_root.add_child(outer_mi)

	# 内层：极锐纯白细芯流光丝带
	var core_mesh: ImmediateMesh = ImmediateMesh.new()
	var core_mat: ShaderMaterial = create_slash_ribbon_material({
		"keep_legacy_ribbon": true,
		"core_color": Color(1.0, 1.0, 1.0),
		"edge_color": Color(0.84, 0.94, 1.0),
		"ink_edge_color": Color(0.18, 0.25, 0.34),
		"streak_density": 18.0,
		"streak_stretch": 2.4,
		"flow_speed": 8.5,
		"tail_fray": 1.30,
		"razor_position": 0.50,
		"razor_width": 0.12,
		"core_hdr": 2.35,
		"edge_hdr": 1.15,
		"ink_edge_strength": 0.18,
		"opacity_scale": 0.92,
		"render_priority": 4,
	})
	var core_mi: MeshInstance3D = MeshInstance3D.new()
	core_mi.mesh = core_mesh
	core_mi.material_override = core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail_root.add_child(core_mi)

	# 沿位移方向叠加极窄「破空流光闪线」
	var flash_line: MeshInstance3D = MeshInstance3D.new()
	flash_line.mesh = _get_cross_beam_mesh()
	flash_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flash_mat: ShaderMaterial = create_slash_ribbon_material({
		"keep_legacy_ribbon": true,
		"core_color": Color(1.0, 1.0, 1.0),
		"edge_color": Color(0.76, 0.90, 1.0),
		"ink_edge_color": Color(0.04, 0.06, 0.10),
		"razor_position": 0.50,
		"razor_width": 0.08,
		"streak_density": 20.0,
		"flow_speed": 10.0,
		"core_hdr": 2.40,
		"edge_hdr": 1.10,
		"ink_edge_strength": 0.50,
		"opacity_scale": 0.90,
		"render_priority": 5,
	})
	flash_line.material_override = flash_mat
	trail_root.add_child(flash_line)
	var up_ref_init: Vector3 = Vector3.UP
	var flash_basis: Basis = Basis.looking_at(dir, up_ref_init)
	var flash_origin: Vector3 = start_pos + Vector3.UP * 0.88
	flash_line.global_transform = Transform3D(flash_basis.scaled_local(Vector3(0.075, 0.075, 0.35)), flash_origin)
	flash_line.reset_physics_interpolation()

	var points: Array[Vector3] = [start_pos]
	var fade_dur: float = 0.20
	var total_dur: float = maxf(dash_duration, 0.08) + fade_dur
	var base_spin: float = randf_range(-0.28, 0.28)

	var sample_polyline: Callable = func(pts: Array[Vector3], u: float) -> Vector3:
		var count: int = pts.size()
		if count <= 1:
			return pts[0]
		var scaled: float = clampf(u, 0.0, 1.0) * float(count - 1)
		var idx: int = mini(int(floor(scaled)), count - 2)
		var frac: float = scaled - float(idx)
		return pts[idx].lerp(pts[idx + 1], frac)

	var emit_layer_ribbon: Callable = func(target_im: ImmediateMesh, pts: Array[Vector3], elapsed_t: float, fade_u: float, width_scale: float, rad_scale: float) -> void:
		target_im.clear_surfaces()
		if pts.size() < 2:
			return
		var span_vec: Vector3 = pts[pts.size() - 1] - pts[0]
		if span_vec.length_squared() < 0.002:
			return
		var chord_dir: Vector3 = Vector3(span_vec.x, 0.0, span_vec.z)
		chord_dir = chord_dir.normalized() if chord_dir.length_squared() > 0.0001 else dir
		var side_v: Vector3 = chord_dir.cross(Vector3.UP)
		if side_v.length_squared() < 0.001:
			side_v = Vector3.RIGHT
		side_v = side_v.normalized()
		var up_ref: Vector3 = Vector3.UP

		const SAMPLES: int = 24
		var fade_alpha: float = 1.0 - fade_u
		var expand: float = lerpf(1.0, 1.18, fade_u)
		var twist_phase: float = base_spin + elapsed_t * 4.6
		var turns: float = 0.85

		target_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for s_idx: int in range(2):
			var phase_offset: float = 0.0 if s_idx == 0 else PI
			var s_width: float = (1.0 if s_idx == 0 else 0.78) * width_scale
			var s_rad: float = (1.0 if s_idx == 0 else 0.88) * rad_scale
			var curve_pts: Array[Vector3] = []
			curve_pts.resize(SAMPLES)
			for i: int in range(SAMPLES):
				var u: float = float(i) / float(SAMPLES - 1)
				var base_p: Vector3 = sample_polyline.call(pts, u) as Vector3
				var env: float = sin(u * PI)
				# 高度约束在腰部范围（0.84~0.96m），流线锐利不遮挡上半身
				var arch_y: float = 0.86 + sin(u * PI) * 0.08
				var angle: float = u * TAU * turns + phase_offset + twist_phase
				var r_h: float = (0.02 + 0.20 * pow(env, 0.75)) * s_rad * expand
				var r_v: float = (0.015 + 0.12 * pow(env, 0.82)) * s_rad * expand
				curve_pts[i] = base_p + up_ref * arch_y + side_v * (cos(angle) * r_h) + up_ref * (sin(angle) * r_v)

			for i: int in range(SAMPLES - 1):
				var p0: Vector3 = curve_pts[i]
				var p1: Vector3 = curve_pts[i + 1]
				var prev_p: Vector3 = curve_pts[maxi(i - 1, 0)]
				var next_p: Vector3 = curve_pts[mini(i + 2, SAMPLES - 1)]
				var t0: Vector3 = (p1 - prev_p).normalized()
				var t1: Vector3 = (next_p - p0).normalized()
				if t0.is_zero_approx():
					t0 = chord_dir
				if t1.is_zero_approx():
					t1 = chord_dir

				var n0_a: Vector3 = t0.cross(up_ref)
				if n0_a.length_squared() < 0.001:
					n0_a = side_v
				n0_a = n0_a.normalized()
				var n0_b: Vector3 = n0_a.cross(t0).normalized()

				var n1_a: Vector3 = t1.cross(up_ref)
				if n1_a.length_squared() < 0.001:
					n1_a = side_v
				n1_a = n1_a.normalized()
				var n1_b: Vector3 = n1_a.cross(t1).normalized()

				var u0: float = float(i) / float(SAMPLES - 1)
				var u1: float = float(i + 1) / float(SAMPLES - 1)
				var w0: float = (0.005 + 0.044 * pow(sin(u0 * PI), 0.65)) * s_width
				var w1: float = (0.005 + 0.044 * pow(sin(u1 * PI), 0.65)) * s_width
				var a0: float = clampf(pow(sin(u0 * PI), 0.45) * (0.28 + 0.72 * u0) * fade_alpha * 0.92, 0.0, 1.0)
				var a1: float = clampf(pow(sin(u1 * PI), 0.45) * (0.28 + 0.72 * u1) * fade_alpha * 0.92, 0.0, 1.0)
				var c0: Color = Color(1.0, 1.0, 1.0, a0)
				var c1: Color = Color(1.0, 1.0, 1.0, a1)

				for plane_i: int in range(2):
					var scale_w: float = 1.0 if plane_i == 0 else 0.56
					var ax0: Vector3 = (n0_b if plane_i == 0 else n0_a) * (w0 * scale_w)
					var ax1: Vector3 = (n1_b if plane_i == 0 else n1_a) * (w1 * scale_w)
					target_im.surface_set_color(c0); target_im.surface_set_uv(Vector2(u0, 0.0)); target_im.surface_add_vertex(p0 - ax0)
					target_im.surface_set_color(c0); target_im.surface_set_uv(Vector2(u0, 1.0)); target_im.surface_add_vertex(p0 + ax0)
					target_im.surface_set_color(c1); target_im.surface_set_uv(Vector2(u1, 1.0)); target_im.surface_add_vertex(p1 + ax1)
					target_im.surface_set_color(c0); target_im.surface_set_uv(Vector2(u0, 0.0)); target_im.surface_add_vertex(p0 - ax0)
					target_im.surface_set_color(c1); target_im.surface_set_uv(Vector2(u1, 1.0)); target_im.surface_add_vertex(p1 + ax1)
					target_im.surface_set_color(c1); target_im.surface_set_uv(Vector2(u1, 0.0)); target_im.surface_add_vertex(p1 - ax1)
		target_im.surface_end()

	var tw: Tween = trail_root.create_tween()
	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(trail_root):
			return
		if elapsed_t <= dash_duration and is_instance_valid(actor):
			var cur_pt: Vector3 = actor.global_position
			var last_pt: Vector3 = points[points.size() - 1]
			if cur_pt.distance_squared_to(last_pt) > 0.004:
				points.append(cur_pt)
			elif points.size() == 1:
				points.append(cur_pt + dir * 0.08)
		var fade_u: float = clampf((elapsed_t - dash_duration) / maxf(fade_dur, 0.01), 0.0, 1.0)
		var diss: float = smoothstep(0.0, 1.0, fade_u)
		outer_mat.set_shader_parameter("dissolve_progress", diss)
		core_mat.set_shader_parameter("dissolve_progress", clampf(diss * 1.15, 0.0, 1.0))
		emit_layer_ribbon.call(outer_mesh, points, elapsed_t, fade_u, 1.15, 1.05)
		emit_layer_ribbon.call(core_mesh, points, elapsed_t, fade_u, 0.44, 0.86)

		# 破空流光闪线随角色瞬步距离拉长并快速收细消散
		var travel_len: float = maxf(0.45, points[points.size() - 1].distance_to(points[0]) + 0.35)
		var flash_u: float = clampf(elapsed_t / 0.17, 0.0, 1.0)
		var flash_w: float = lerpf(0.088, 0.018, flash_u)
		var fl_dir: Vector3 = points[points.size() - 1] - points[0]
		fl_dir.y = 0.0
		fl_dir = fl_dir.normalized() if fl_dir.length_squared() > 0.001 else dir
		var fl_b: Basis = Basis.looking_at(fl_dir, Vector3.UP)
		flash_line.global_transform = Transform3D(fl_b.scaled_local(Vector3(flash_w, flash_w, travel_len)), start_pos + Vector3.UP * 0.88)
		flash_mat.set_shader_parameter("dissolve_progress", smoothstep(0.22, 1.0, flash_u))
		flash_line.visible = flash_u < 0.99
	, 0.0, total_dur, total_dur)
	tw.tween_callback(trail_root.queue_free)

## 阶段 2 路径定格残像：极速渐隐的冷白描边玄墨定格残影（2~3 帧铺设在 0.5x 短距路径上）
static func spawn_enhanced_dodge_afterimage(source_visual: Node3D, parent: Node,
		drift_dir: Vector3 = Vector3.ZERO, duration: float = 0.17) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(source_visual) or not is_instance_valid(parent):
		return
	var ghost_root: Node3D = Node3D.new()
	ghost_root.name = "EnhancedDodgeInkEcho"
	parent.add_child(ghost_root)
	ghost_root.global_position = Vector3.ZERO
	ghost_root.reset_physics_interpolation()

	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = INK_AFTERIMAGE_SHADER
	mat.set_shader_parameter("ink_core_color", Color(0.012, 0.016, 0.025))
	mat.set_shader_parameter("ink_mid_color", Color(0.045, 0.058, 0.080))
	mat.set_shader_parameter("dry_brush_color", Color(0.86, 0.94, 1.0))
	mat.set_shader_parameter("rim_color", Color(0.94, 0.98, 1.0))
	mat.set_shader_parameter("rim_strength", 2.10)
	mat.set_shader_parameter("rim_power", 2.35)
	mat.set_shader_parameter("rim_hdr", 2.05)
	mat.set_shader_parameter("core_opacity", 0.34)
	mat.set_shader_parameter("dissolve_bottom_up", 1.0)
	mat.set_shader_parameter("drift_dir", drift_dir.normalized() * 0.35 if drift_dir.length_squared() > 0.001 else Vector3.ZERO)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 42.0))
	mat.set_shader_parameter("opacity_scale", 0.86)
	mat.set_shader_parameter("progress", 0.04)

	var added: int = 0
	var mesh_nodes: Array[Node] = source_visual.find_children("*", "MeshInstance3D", true, false)
	for n: Node in mesh_nodes:
		var src_mi: MeshInstance3D = n as MeshInstance3D
		if src_mi == null or not src_mi.is_visible_in_tree() or src_mi.mesh == null or src_mi.mesh is ImmediateMesh:
			continue
		var baked: Mesh = null
		if src_mi.skin != null and src_mi.has_method("bake_mesh_from_current_skeleton_pose"):
			var res: Variant = src_mi.call("bake_mesh_from_current_skeleton_pose")
			if res is Mesh:
				baked = res as Mesh
		if baked == null:
			baked = src_mi.mesh
		var copy_mi: MeshInstance3D = MeshInstance3D.new()
		copy_mi.mesh = baked
		copy_mi.material_override = mat
		copy_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost_root.add_child(copy_mi)
		copy_mi.global_transform = src_mi.global_transform
		copy_mi.reset_physics_interpolation()
		added += 1

	if added == 0:
		ghost_root.queue_free()
		return

	var tw: Tween = ghost_root.create_tween()
	tw.tween_method(func(v: float) -> void:
		mat.set_shader_parameter("progress", v)
	, 0.04, 1.0, maxf(duration, 0.08)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(ghost_root.queue_free)

## 阶段 3（0.14s~0.16s 落点凝形）：紧凑冷白内收光环 + 极短水平十字星芒闪光
static func spawn_enhanced_dodge_arrival_burst(parent: Node, arrival_pos: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	# 1. 紧凑冷白内收凝形光环（ring_mode = 1）
	spawn_shockwave_ring(parent, arrival_pos + Vector3.UP * 0.90, Vector3.UP, 1.65, 0.15, {
		"ring_mode": 1,
		"core_color": Color(1.0, 1.0, 1.0),
		"edge_color": Color(0.76, 0.90, 1.0),
		"ink_edge_color": Color(0.04, 0.06, 0.10),
		"ring_thickness": 0.055,
		"radial_streaks": 16.0,
		"core_hdr": 2.25,
		"edge_hdr": 1.05,
		"ink_edge_strength": 0.72,
		"opacity_scale": 0.90,
		"render_priority": 4,
	})
	# 2. 极短水平十字星芒闪光（纯冷白 + 墨影暗边，干脆收束）
	spawn_star_glint(parent, arrival_pos + Vector3.UP * 0.94, 0.68, 0.13, {
		"core_color": Color(1.0, 1.0, 1.0),
		"edge_color": Color(0.74, 0.89, 1.0),
		"ink_edge_color": Color(0.04, 0.06, 0.10),
		"horizontal_bias": true,
		"tilt_deg": 0.0,
		"ray_count": 2,
		"core_hdr": 2.40,
		"edge_hdr": 1.10,
		"ink_edge_strength": 0.68,
		"light_energy": 1.05,
	})

# ==============================================================================
# 7D. 成品级三拍元素共鸣大爆发：火 + 雷「爆雷共鸣」
#     - 严禁慢镜头（不改 Engine.time_scale）、严禁 3D 飘字、天雷纯自然蓝白零紫色
#     - 瞬时压暗反差全屏层（0.00~0.08s 压暗蓄势 -> 0.08s 2 帧高反差瞬闪 + 8.5m 强动态点光 -> 0.24s 退净）
#     - 地面 2.2s 动态冷却焦痕 Decal + 低遮挡贴地余烟与零星火星 + 敌人周身 0.8s 蓝白微电弧
# ==============================================================================

static func _ensure_resonance_contrast_overlay(tree: SceneTree) -> bool:
	if tree == null or tree.root == null:
		return false
	if not is_instance_valid(_resonance_contrast_layer):
		_resonance_contrast_layer = CanvasLayer.new()
		_resonance_contrast_layer.name = "ResonanceContrastOverlayLayer"
		_resonance_contrast_layer.layer = 96
		tree.root.add_child(_resonance_contrast_layer)
	if not is_instance_valid(_resonance_contrast_rect):
		_resonance_contrast_rect = ColorRect.new()
		_resonance_contrast_rect.name = "ResonanceContrastRect"
		_resonance_contrast_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_resonance_contrast_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_resonance_contrast_rect.color = Color(1.0, 1.0, 1.0, 1.0)
		_resonance_contrast_mat = ShaderMaterial.new()
		_resonance_contrast_mat.shader = RESONANCE_CONTRAST_SHADER
		_resonance_contrast_mat.set_shader_parameter("vignette_strength", 0.0)
		_resonance_contrast_mat.set_shader_parameter("darken_amount", 0.0)
		_resonance_contrast_mat.set_shader_parameter("flash_strength", 0.0)
		_resonance_contrast_mat.set_shader_parameter("focus_uv", Vector2(0.5, 0.48))
		_resonance_contrast_rect.material = _resonance_contrast_mat
		_resonance_contrast_rect.visible = false
		_resonance_contrast_layer.add_child(_resonance_contrast_rect)
	return is_instance_valid(_resonance_contrast_rect) and _resonance_contrast_mat != null

## 爆雷共鸣「瞬时压暗反差」轻量全屏层：与 90ms 顿帧及 0.08s 头顶双印合体严丝合缝
static func spawn_resonance_contrast_overlay(parent: Node, focus_world_pos: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return
	var tree: SceneTree = loop as SceneTree
	if not _ensure_resonance_contrast_overlay(tree):
		return

	# 将爆点/头顶双印位置温和投影为暗角焦点 UV（限幅防止偏出屏幕）
	var focus_uv: Vector2 = Vector2(0.5, 0.46)
	var vp: Viewport = parent.get_viewport() if is_instance_valid(parent) else tree.root
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null and not cam.is_position_behind(focus_world_pos):
			var vp_sz: Vector2 = vp.get_visible_rect().size
			if vp_sz.x > 1.0 and vp_sz.y > 1.0:
				var scr: Vector2 = cam.unproject_position(focus_world_pos)
				focus_uv = Vector2(
					clampf(scr.x / vp_sz.x, 0.28, 0.72),
					clampf(scr.y / vp_sz.y, 0.25, 0.70)
				)

	if is_instance_valid(_resonance_contrast_tween):
		_resonance_contrast_tween.kill()
		_resonance_contrast_tween = null

	_resonance_contrast_rect.visible = true
	_resonance_contrast_mat.set_shader_parameter("focus_uv", focus_uv)
	_resonance_contrast_mat.set_shader_parameter("vignette_strength", 0.0)
	_resonance_contrast_mat.set_shader_parameter("darken_amount", 0.0)
	_resonance_contrast_mat.set_shader_parameter("flash_strength", 0.0)

	var tw: Tween = _resonance_contrast_rect.create_tween()
	tw.set_ignore_time_scale(true)
	_resonance_contrast_tween = tw

	# 第 1 拍先导引雷锁定（0.00s ~ 0.14s）：拉深风暴降临前的压迫感暗角
	tw.tween_method(func(u: float) -> void:
		if _resonance_contrast_mat == null:
			return
		var ease_u: float = 1.0 - pow(1.0 - u, 2.2)
		_resonance_contrast_mat.set_shader_parameter("vignette_strength", 0.36 * ease_u)
		_resonance_contrast_mat.set_shader_parameter("darken_amount", 0.19 * ease_u)
	, 0.0, 1.0, 0.12)
	# 0.12s ~ 0.30s：维持风暴暗角，极致衬托 0.14s~0.30s 主雷柱从天砸落过程
	tw.tween_interval(0.18)

	# 0.30s 主雷触地引爆瞬间：0.05s 克制冷白高反差瞬闪（绝不泛白糊屏）
	tw.tween_callback(func() -> void:
		if _resonance_contrast_mat != null:
			_resonance_contrast_mat.set_shader_parameter("flash_strength", 0.28)
	)
	tw.tween_method(func(u: float) -> void:
		if _resonance_contrast_mat == null:
			return
		_resonance_contrast_mat.set_shader_parameter("flash_strength", 0.28 * (1.0 - u))
	, 0.0, 1.0, 0.05)

	# 0.35s ~ 0.62s：维持克制轻暗角衬托高压持续灌注、爆心火浪与空气折射冲击波
	tw.tween_interval(0.27)

	# 退场（0.62s ~ 0.88s，0.26s 内平滑退净）
	tw.tween_method(func(u: float) -> void:
		if _resonance_contrast_mat == null:
			return
		var remain: float = 1.0 - (u * u * (3.0 - 2.0 * u))
		_resonance_contrast_mat.set_shader_parameter("vignette_strength", 0.36 * remain)
		_resonance_contrast_mat.set_shader_parameter("darken_amount", 0.19 * remain)
		_resonance_contrast_mat.set_shader_parameter("flash_strength", 0.0)
	, 0.0, 1.0, 0.26)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_resonance_contrast_rect):
			_resonance_contrast_rect.visible = false
		if _resonance_contrast_mat != null:
			_resonance_contrast_mat.set_shader_parameter("vignette_strength", 0.0)
			_resonance_contrast_mat.set_shader_parameter("darken_amount", 0.0)
			_resonance_contrast_mat.set_shader_parameter("flash_strength", 0.0)
		_resonance_contrast_tween = null
	)

## 方案 B 地面水平轴底层与战后余韵：
## - 第一层（先压黑地砖）：3~4 团高浓度暗炭黑烟（dark_smoke_wisp.png，blend_mix，透明度 0.58~0.68，高度严格压低在 0.2m~0.85m）
## - 第四层（2.2s 战后双元素余韵）：射线贴地池化 2.2s 龟裂冷却焦痕 Decal（上限 3 张）+ 焦痕最外缘贴地 1.0s 极微小针状深蓝电丝微闪
static func spawn_resonance_scorch_aftermath(parent: Node, burst_pos: Vector3, ground_cfg: Dictionary = {}) -> Vector3:
	var hit_pos: Vector3 = Vector3(burst_pos.x, maxf(0.02, burst_pos.y - 1.05), burst_pos.z)
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return hit_pos
	ensure_vfx_resources_cached()

	# 1. 爆点正下方贴地射线检测，获取精确地面高度与法线
	var hit_normal: Vector3 = Vector3.UP
	var world: World3D = null
	if parent is Node3D:
		world = (parent as Node3D).get_world_3d()
	elif parent.get_viewport() != null:
		world = parent.get_viewport().find_world_3d()
	if world != null:
		var ray_from: Vector3 = burst_pos + Vector3.UP * 1.2
		var ray_to: Vector3 = burst_pos - Vector3.UP * 5.0
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_from, ray_to, 1)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit_dict: Dictionary = world.direct_space_state.intersect_ray(query)
		if not hit_dict.is_empty():
			var p_var: Variant = hit_dict.get("position", hit_pos)
			var n_var: Variant = hit_dict.get("normal", Vector3.UP)
			if p_var is Vector3:
				hit_pos = p_var as Vector3
			if n_var is Vector3:
				var raw_n: Vector3 = n_var as Vector3
				if raw_n.length_squared() > 0.001:
					hit_normal = raw_n.normalized()

	var up_n: Vector3 = hit_normal
	var ref_fwd: Vector3 = Vector3.FORWARD if absf(up_n.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right_n: Vector3 = ref_fwd.cross(up_n).normalized()
	var fwd_n: Vector3 = up_n.cross(right_n).normalized()
	var align_basis: Basis = Basis(right_n, up_n, fwd_n) * Basis(Vector3.UP, randf_range(0.0, TAU))

	# 2. 池化动态冷却焦痕贴花（5.5m ~ 6.2m 霸气尺寸，2.4s 三段冷却曲线，场上上限 3 张）
	var decal_min: float = float(ground_cfg.get("decal_size_min", float(ground_cfg.get("decal_size", 5.6))))
	var decal_max: float = float(ground_cfg.get("decal_size_max", maxf(decal_min, 6.2)))
	var decal_sz: float = clampf(randf_range(decal_min, decal_max), 5.5, 6.2)
	var decal_entry: Dictionary = _acquire_scorch_decal_entry(parent)
	var decal: Decal = decal_entry.get("decal", null) as Decal
	if is_instance_valid(decal):
		_scorch_decal_seq += 1
		decal_entry["stamp"] = _scorch_decal_seq
		decal_entry["in_use"] = true
		decal.sorting_offset = -10.0
		decal.size = Vector3(decal_sz, 0.42, decal_sz)
		decal.global_transform = Transform3D(align_basis, hit_pos)
		decal.reset_physics_interpolation()
		decal.emission_energy = 2.6
		decal.modulate = Color(1.0, 1.0, 1.0, 0.96)
		decal.visible = true
		var dtw: Tween = decal.create_tween()
		decal_entry["tween"] = dtw
		dtw.tween_property(decal, "emission_energy", 1.9, 0.40).set_ease(Tween.EASE_OUT)
		dtw.tween_property(decal, "emission_energy", 0.12, 1.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		dtw.tween_property(decal, "modulate:a", 0.0, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		dtw.tween_callback(func() -> void:
			if is_instance_valid(decal):
				decal.visible = false
			decal_entry["in_use"] = false
			decal_entry["tween"] = null
		)

	# 3. 第一层（先压黑地砖）：5 ~ 6 团更宽厚贴地翻滚暗炭烟（半径 2.2~3.4m，透明度 0.55~0.65，高度 0.3~1.4m）
	_spawn_low_dark_smoke_puffs(
		parent,
		hit_pos,
		int(ground_cfg.get("smoke_count", 6)),
		float(ground_cfg.get("smoke_radius_min", 2.20)),
		float(ground_cfg.get("smoke_radius_max", 3.40)),
		float(ground_cfg.get("smoke_alpha", 0.62)),
		float(ground_cfg.get("smoke_duration", 1.55)),
		true,
		float(ground_cfg.get("smoke_size_min", 2.80)),
		float(ground_cfg.get("smoke_size_max", 3.80)),
		float(ground_cfg.get("smoke_y_min", 0.30)),
		float(ground_cfg.get("smoke_y_max", 0.82)),
		float(ground_cfg.get("smoke_rise_max", 0.55))
	)

	# 4. 焦痕边缘残留 1.2s 清晰可见的蓝白游走地电弧，强化余震感
	var perim_dur: float = float(ground_cfg.get("residual_duration", 1.20))
	if perim_dur > 0.05:
		var r_min: float = float(ground_cfg.get("residual_radius_min", 2.20))
		var r_max: float = float(ground_cfg.get("residual_radius_max", 3.05))
		var r_slots: int = int(ground_cfg.get("residual_slots", 3))
		_spawn_scorch_perimeter_arcs(parent, hit_pos, r_min, r_max, perim_dur, r_slots)

	return hit_pos

## 焦痕边缘 1.2s 清晰可见的蓝白游走地电弧（复用池化贴图面片 + 粗壮 lightning_blade_arc.png）
static func _spawn_scorch_perimeter_arcs(parent: Node, ground_center: Vector3,
		r_min: float, r_max: float, duration: float = 1.20, slot_count: int = 3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	ensure_vfx_resources_cached()
	var dur: float = clampf(duration, 0.45, 1.45)
	var slots: int = clampi(slot_count, 2, 4)
	for slot_i: int in range(slots):
		var rig: Dictionary = _acquire_lightning_rig(parent)
		var root: Node3D = rig["root"] as Node3D
		var mat: ShaderMaterial = rig["mat"] as ShaderMaterial
		if not is_instance_valid(root) or mat == null:
			continue

		var place_micro_spark: Callable = func(_step_idx: int) -> void:
			if not is_instance_valid(root):
				return
			var ang: float = randf_range(0.0, TAU)
			var dist: float = randf_range(r_min, r_max)
			# 紧贴地面焦痕外缘游走（y = 0.08m ~ 0.28m），在白天石板地上清晰可见
			var pos: Vector3 = ground_center + Vector3(cos(ang) * dist, randf_range(0.08, 0.28), sin(ang) * dist)
			var yaw: float = ang + PI * 0.5 + randf_range(-0.45, 0.45)
			var pitch: float = deg_to_rad(randf_range(-20.0, 20.0))
			var roll: float = deg_to_rad(randf_range(-24.0, 24.0))
			var b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll)
			var w: float = randf_range(0.95, 1.38)
			var h: float = w * 0.56
			root.global_transform = Transform3D(b.scaled_local(Vector3(w, h, w)), pos)
			mat.set_shader_parameter("vfx_tex", get_nb_lightning_blade_arc_texture())
			mat.set_shader_parameter("uv_flip", Vector2(1.0 if randf() > 0.5 else -1.0, 1.0 if randf() > 0.5 else -1.0))
			mat.set_shader_parameter("emission_boost", randf_range(2.18, 2.42))

		mat.set_shader_parameter("color_mode", 0)
		mat.set_shader_parameter("dissolve_progress", 0.0)
		mat.set_shader_parameter("upward_dissolve", 0.0)
		mat.set_shader_parameter("edge_fade", 0.04)
		mat.set_shader_parameter("opacity_scale", 0.96)
		root.visible = true
		place_micro_spark.call(0)
		root.reset_physics_interpolation()

		var tick_sec: float = 0.085
		var last_tick: Array[int] = [0]
		var tw: Tween = root.create_tween()
		rig["tween"] = tw
		tw.tween_method(func(elapsed_t: float) -> void:
			if not is_instance_valid(root):
				return
			var cur_tick: int = int(floor(elapsed_t / tick_sec))
			if cur_tick != last_tick[0]:
				last_tick[0] = cur_tick
				root.visible = (cur_tick % 4) != 3
				if root.visible:
					place_micro_spark.call(cur_tick)
			var u: float = clampf(elapsed_t / dur, 0.0, 1.0)
			mat.set_shader_parameter("opacity_scale", 0.96 * (1.0 - smoothstep(0.65, 1.0, u)))
		, 0.0, dur, dur)
		tw.tween_callback(func() -> void:
			_release_lightning_rig(rig)
		)

## 被爆雷共鸣命中的敌人周身 0.9s 清晰蓝白余电微闪（lightning_blade_arc.png，蓝边稳压白天、白芯锐利）
static func spawn_enemy_residual_lightning(enemy: Node3D, duration: float = 0.90, delay_sec: float = 0.08) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(enemy):
		return
	ensure_vfx_resources_cached()
	var rig: Dictionary = _acquire_lightning_rig(enemy)
	var root: Node3D = rig["root"] as Node3D
	var mat: ShaderMaterial = rig["mat"] as ShaderMaterial
	if not is_instance_valid(root) or mat == null:
		return

	var dur: float = maxf(duration, 0.25)
	var refresh_enemy_spark: Callable = func(_step_idx: int) -> void:
		if not is_instance_valid(root) or not is_instance_valid(enemy):
			return
		var ang: float = randf_range(0.0, TAU)
		var off: Vector3 = Vector3(cos(ang) * randf_range(0.14, 0.34), randf_range(0.45, 1.30), sin(ang) * randf_range(0.14, 0.34))
		var b: Basis = Basis(Vector3.UP, randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, deg_to_rad(randf_range(-24.0, 24.0))) * Basis(Vector3.FORWARD, deg_to_rad(randf_range(-30.0, 30.0)))
		var w: float = randf_range(0.82, 1.12)
		var h: float = w * 0.56
		root.global_transform = Transform3D(b.scaled_local(Vector3(w, h, w)), enemy.global_position + off)
		mat.set_shader_parameter("vfx_tex", get_nb_lightning_blade_arc_texture())
		mat.set_shader_parameter("uv_flip", Vector2(1.0 if randf() > 0.5 else -1.0, 1.0 if randf() > 0.5 else -1.0))
		mat.set_shader_parameter("emission_boost", randf_range(2.18, 2.40))

	root.visible = false
	var tick_step: float = 0.085
	var last_tick: Array[int] = [-1]
	var tw: Tween = root.create_tween()
	rig["tween"] = tw
	if delay_sec > 0.001:
		tw.tween_interval(delay_sec)
	tw.tween_callback(func() -> void:
		if is_instance_valid(root) and is_instance_valid(enemy):
			mat.set_shader_parameter("color_mode", 0)
			mat.set_shader_parameter("dissolve_progress", 0.0)
			mat.set_shader_parameter("upward_dissolve", 0.0)
			mat.set_shader_parameter("edge_fade", 0.04)
			mat.set_shader_parameter("opacity_scale", 0.95)
			root.visible = true
			refresh_enemy_spark.call(0)
			root.reset_physics_interpolation()
			last_tick[0] = 0
	)
	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(root) or not is_instance_valid(enemy):
			return
		var cur_tick: int = int(floor(elapsed_t / tick_step))
		if cur_tick != last_tick[0]:
			last_tick[0] = cur_tick
			refresh_enemy_spark.call(cur_tick)
		var u: float = clampf(elapsed_t / dur, 0.0, 1.0)
		mat.set_shader_parameter("opacity_scale", 0.95 * (1.0 - smoothstep(0.64, 1.0, u)))
	, 0.0, dur, dur)
	tw.tween_callback(func() -> void:
		_release_lightning_rig(rig)
	)

# ==============================================================================
# 7E. 火+雷共鸣「雷神单道贯顶天雷 + 空气折射震荡冲击波」三拍因果演出
#     - 第 1 拍（0.00s ~ 0.62s）：
#       * 0.00s ~ 0.14s：先导引雷锁定（极细 0.06m 高频抖动白蓝引雷线 0.12s 从天顶疾速贯下锁中怪物头顶 + 屏幕暗角拉深）
#       * 0.14s ~ 0.30s：居中唯一 1 道 3D 双层套筒垂直天雷柱（高 12m，外层 0.58->0.42m + 内芯 0.24->0.18m）
#         驱动 strike_progress 耗时 0.16s 完整可见从天砸落（带亮白雷锋尖端，彻底告别斜劈辅雷与静态树杈面片）
#       * 0.30s 触地引爆瞬间：落点白蓝电核闪光 + 强竖向震屏 + 无阴影点光爆照 + 引燃第 2 拍爆心火浪与暗炭烟
#       * 0.30s ~ 0.62s：高压持续向下奔流灌注 0.22s（半径高频 0.92x~1.18x 脉动 + 脚下 3~4 条极短贴地细电丝）
#         -> 0.52s ~ 0.62s 驱动 collapse_top 自上而下急速收细切断熄灭
#     - 第 2 拍（0.30s ~ 1.00s）：复用已验收的浓黑底烟与 5 片立体爆心火浪（fire_burst_plume.png）
#     - 第 3 拍（0.30s ~ 1.05s + 余韵至 2.60s）：彻底废除粗硬双圆环，改为：
#       1) 屏幕空间 SCREEN_TEXTURE 空气折射冲击波（低矮扁球壳拱高 0.7m，0.5m -> 4.8m，0.48s）
#       2) 单层不规则撕裂火尘冲击波（shockwave_torn_radial.png 贴上翘锥环，0.6m -> 4.2m，0.52s，peak_alpha <= 0.68）
#       3) 贴地物理扬尘（高度 < 0.55m）与 16 颗高速水平 360° 炽橙火星/蓝白微电粒 + 2.2s 地面龟裂焦痕 Decal
# ==============================================================================

## 采样共鸣爆点正下方精确地面坐标与法线（单次射线检测供三拍复用）
static func _sample_resonance_ground_hit(parent: Node, burst_pos: Vector3) -> Dictionary:
	var hit_pos: Vector3 = Vector3(burst_pos.x, maxf(0.02, burst_pos.y - 1.05), burst_pos.z)
	var hit_normal: Vector3 = Vector3.UP
	var world: World3D = null
	if parent is Node3D:
		world = (parent as Node3D).get_world_3d()
	elif parent.get_viewport() != null:
		world = parent.get_viewport().find_world_3d()
	if world != null:
		var ray_from: Vector3 = burst_pos + Vector3.UP * 1.2
		var ray_to: Vector3 = burst_pos - Vector3.UP * 5.0
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_from, ray_to, 1)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit_dict: Dictionary = world.direct_space_state.intersect_ray(query)
		if not hit_dict.is_empty():
			var p_var: Variant = hit_dict.get("position", hit_pos)
			var n_var: Variant = hit_dict.get("normal", Vector3.UP)
			if p_var is Vector3:
				hit_pos = p_var as Vector3
			if n_var is Vector3:
				var raw_n: Vector3 = n_var as Vector3
				if raw_n.length_squared() > 0.001:
					hit_normal = raw_n.normalized()
	return {"position": hit_pos, "normal": hit_normal}

## 主雷触地引爆瞬间触发强竖向震屏（安全查找相机组件 impulse_shake，避免硬编码路径）
static func _trigger_resonance_vertical_shake(host: Node) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	var vp: Viewport = host.get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null:
		return
	var cur: Node = cam
	for _i: int in range(5):
		if cur == null:
			break
		if cur.has_method("impulse_shake"):
			cur.call("impulse_shake", 0.62, 0.18, Vector3(0.0, -0.18, 0.0), 0.30)
			return
		cur = cur.get_parent()

## 落雷撞击核（0.30s 主雷砸地瞬间）：紧凑强烈落点白蓝电核闪光（纯真实电弧交叉电团，绝无生硬几何双圆环）
static func _spawn_resonance_lightning_impact_core(host: Node, ground_pos: Vector3, core_radius: float = 1.65,
		duration: float = 0.18, emission_boost: float = 2.38) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()
	var dur: float = clampf(duration, 0.12, 0.26)
	var diameter: float = clampf(core_radius * 2.0, 2.4, 3.8)
	var center: Vector3 = ground_pos + Vector3.UP * (core_radius * 0.38)

	var core_root: Node3D = Node3D.new()
	core_root.name = "ResonanceLightningImpactCore"
	host.add_child(core_root)
	core_root.global_position = center
	core_root.reset_physics_interpolation()

	var base_yaw: float = randf_range(0.0, TAU)
	var mats: Array[ShaderMaterial] = []
	var meshes: Array[MeshInstance3D] = []
	var orientations: Array[Basis] = [
		Basis(Vector3.UP, base_yaw) * Basis(Vector3.RIGHT, deg_to_rad(14.0)),
		Basis(Vector3.UP, base_yaw + PI * 0.33) * Basis(Vector3.RIGHT, deg_to_rad(-38.0)),
		Basis(Vector3.UP, base_yaw + PI * 0.67) * Basis(Vector3.FORWARD, deg_to_rad(46.0)),
	]
	for idx: int in range(orientations.size()):
		var mat: ShaderMaterial = _acquire_nb_luma_material(0, get_nb_lightning_blade_arc_texture(), clampf(emission_boost, 2.20, 2.48), 0.0, 8)
		mat.set_shader_parameter("edge_fade", 0.05)
		mat.set_shader_parameter("opacity_scale", 0.98)
		mat.set_shader_parameter("uv_flip", Vector2(1.0 if idx % 2 == 0 else -1.0, 1.0 if idx != 1 else -1.0))
		mats.append(mat)

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _get_crossed_lightning_mesh()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.sorting_offset = 9.0
		mi.basis = orientations[idx]
		core_root.add_child(mi)
		meshes.append(mi)

	var start_s: Vector3 = Vector3.ONE * (diameter * 0.24)
	var peak_s: Vector3 = Vector3.ONE * (diameter * 0.96)
	var end_s: Vector3 = Vector3.ONE * (diameter * 1.08)
	core_root.scale = start_s

	var tw: Tween = core_root.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(core_root):
			return
		var expand_u: float = 1.0 - pow(1.0 - minf(u * 2.5, 1.0), 3.0)
		var cur_s: Vector3 = start_s.lerp(peak_s, expand_u).lerp(end_s, maxf(0.0, (u - 0.40) / 0.60))
		core_root.scale = cur_s
		var fade_out: float = 1.0 - smoothstep(0.42, 1.0, u)
		for m: ShaderMaterial in mats:
			m.set_shader_parameter("opacity_scale", 0.98 * fade_out)
			m.set_shader_parameter("dissolve_progress", smoothstep(0.36, 1.0, u))
	, 0.0, 1.0, dur)
	tw.tween_callback(func() -> void:
		for mi_n: MeshInstance3D in meshes:
			if is_instance_valid(mi_n):
				mi_n.material_override = null
		if is_instance_valid(core_root):
			core_root.queue_free()
		for m: ShaderMaterial in mats:
			_release_nb_luma_material(m)
	)

## 0.00s ~ 0.10s 引雷预兆：怪物脚下紧凑定位电光微缩（lightning_target_wrap.png 平贴地面快速内缩锁点）
static func _spawn_thor_omen_ground_lock(host: Node, ground_pos: Vector3, ground_nrm: Vector3, omen_dur: float = 0.10) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()

	var dur: float = clampf(omen_dur, 0.06, 0.16)
	var up_n: Vector3 = ground_nrm.normalized() if ground_nrm.length_squared() > 0.001 else Vector3.UP
	var ref_fwd: Vector3 = Vector3.FORWARD if absf(up_n.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right_n: Vector3 = ref_fwd.cross(up_n).normalized()
	var fwd_n: Vector3 = up_n.cross(right_n).normalized()
	# QuadMesh 默认朝 +Z，绕 X 转 -90° 使其平贴地面（法线朝 +Y）
	var flat_basis: Basis = Basis(right_n, up_n, fwd_n) * Basis(Vector3.RIGHT, -PI * 0.5)

	var mat: ShaderMaterial = _acquire_nb_luma_material(0, get_nb_lightning_target_wrap_texture(), 2.35, 0.0, 7)
	mat.set_shader_parameter("edge_fade", 0.05)
	mat.set_shader_parameter("opacity_scale", 0.92)
	mat.set_shader_parameter("intensity_scale", 1.15)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "ThorOmenGroundLock"
	mi.mesh = _get_unit_quad_mesh()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.sorting_offset = 8.0
	host.add_child(mi)
	mi.global_transform = Transform3D(flat_basis, ground_pos + up_n * 0.055)
	mi.scale = Vector3(1.85, 1.85, 1.0)
	mi.reset_physics_interpolation()

	var start_ang: float = randf_range(0.0, TAU)
	var tw: Tween = mi.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(mi):
			return
		var shrink_s: float = lerpf(1.85, 0.78, pow(u, 0.85))
		var cur_b: Basis = Basis(right_n, up_n, fwd_n) * Basis(Vector3.UP, start_ang + u * 2.4) * Basis(Vector3.RIGHT, -PI * 0.5)
		mi.global_transform = Transform3D(cur_b.scaled_local(Vector3(shrink_s, shrink_s, 1.0)), ground_pos + up_n * 0.055)
		mat.set_shader_parameter("intensity_scale", 1.05 + 0.40 * absf(sin(u * 26.0)))
		mat.set_shader_parameter("opacity_scale", 0.92 * (1.0 - smoothstep(0.75, 1.0, u)))
	, 0.0, 1.0, dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mi):
			mi.material_override = null
			mi.queue_free()
		_release_nb_luma_material(mat)
	)

## 0.24s ~ 0.65s 缠身细电弧：在怪物躯干中央叠加 2 片微倾正交的 lightning_target_wrap.png（尺寸 1.8m，旋转闪烁）
static func spawn_thor_target_wrap_arcs(host: Node, target_node: Node3D, fallback_ground_pos: Vector3,
		wrap_size: float = 1.80, duration: float = 0.41) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()

	var sz: float = clampf(wrap_size, 1.40, 2.20)
	var dur: float = clampf(duration, 0.25, 0.60)
	var follow_target: bool = is_instance_valid(target_node)

	var wrap_root: Node3D = Node3D.new()
	wrap_root.name = "ThorTargetWrapArcs"
	host.add_child(wrap_root)
	var init_anchor: Vector3 = (target_node.global_position if follow_target else fallback_ground_pos) + Vector3.UP * 1.05
	wrap_root.global_position = init_anchor
	wrap_root.reset_physics_interpolation()

	var mats: Array[ShaderMaterial] = []
	var planes: Array[MeshInstance3D] = []
	var plane_tilts: Array[Vector2] = [Vector2(deg_to_rad(18.0), deg_to_rad(12.0)), Vector2(deg_to_rad(-16.0), deg_to_rad(-14.0))]
	var base_yaws: Array[float] = [randf_range(0.0, TAU), 0.0]
	base_yaws[1] = base_yaws[0] + PI * 0.5

	for i: int in range(2):
		var mat: ShaderMaterial = _acquire_nb_luma_material(0, get_nb_lightning_target_wrap_texture(), 2.42, 0.0, 7)
		mat.set_shader_parameter("edge_fade", 0.05)
		mat.set_shader_parameter("opacity_scale", 0.96)
		mat.set_shader_parameter("intensity_scale", 1.15)
		mat.set_shader_parameter("uv_flip", Vector2(1.0 if i == 0 else -1.0, 1.0))
		mats.append(mat)

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "TargetWrapPlane_%d" % i
		mi.mesh = _get_unit_quad_mesh()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(sz, sz, 1.0)
		var t_ang: Vector2 = plane_tilts[i]
		mi.basis = Basis(Vector3.UP, base_yaws[i]) * Basis(Vector3.RIGHT, t_ang.x) * Basis(Vector3.FORWARD, t_ang.y)
		wrap_root.add_child(mi)
		planes.append(mi)

	var last_step: Array[int] = [-1]
	var tw: Tween = wrap_root.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(wrap_root):
			return
		var anchor: Vector3 = (target_node.global_position if (follow_target and is_instance_valid(target_node)) else fallback_ground_pos) + Vector3.UP * 1.05
		wrap_root.global_position = anchor
		var u: float = clampf(elapsed_t / dur, 0.0, 1.0)
		var step_i: int = int(floor(elapsed_t / 0.06))
		var do_flip: bool = step_i != last_step[0]
		if do_flip:
			last_step[0] = step_i
		for i: int in range(planes.size()):
			var mi_p: MeshInstance3D = planes[i]
			var mat_p: ShaderMaterial = mats[i]
			if not is_instance_valid(mi_p):
				continue
			var spin_dir: float = 1.0 if i == 0 else -1.0
			var t_ang: Vector2 = plane_tilts[i]
			var cur_b: Basis = Basis(Vector3.UP, base_yaws[i] + elapsed_t * 3.8 * spin_dir) \
				* Basis(Vector3.RIGHT, t_ang.x) \
				* Basis(Vector3.FORWARD, t_ang.y + elapsed_t * 5.2 * spin_dir)
			mi_p.basis = cur_b.scaled_local(Vector3(sz, sz, 1.0))
			if do_flip:
				mat_p.set_shader_parameter("uv_flip", Vector2(1.0 if ((step_i + i) % 2 == 0) else -1.0, 1.0 if (step_i % 3 != 0) else -1.0))
			var env_in: float = smoothstep(0.0, 0.08, u)
			var env_out: float = 1.0 - smoothstep(0.66, 1.0, u)
			var flicker: float = 0.85 + 0.35 * absf(sin(elapsed_t * 58.0 + float(i) * 1.7))
			mat_p.set_shader_parameter("intensity_scale", flicker)
			mat_p.set_shader_parameter("opacity_scale", 0.96 * env_in * env_out)
			mat_p.set_shader_parameter("dissolve_progress", smoothstep(0.62, 1.0, u))
	, 0.0, dur, dur)
	tw.tween_callback(func() -> void:
		for mi_p: MeshInstance3D in planes:
			if is_instance_valid(mi_p):
				mi_p.material_override = null
		if is_instance_valid(wrap_root):
			wrap_root.queue_free()
		for mat_p: ShaderMaterial in mats:
			_release_nb_luma_material(mat_p)
	)

## 主雷灌注期间脚下爆心溅射 3~4 条极短贴地细电丝（复用池化贴图闪电面片）
static func _spawn_thor_ground_filaments(host: Node, ground_pos: Vector3, count: int = 4, duration: float = 0.24) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()
	var cnt: int = clampi(count, 3, 4)
	var dur: float = clampf(duration, 0.16, 0.34)
	var base_ang: float = randf_range(0.0, TAU)
	for i: int in range(cnt):
		var rig: Dictionary = _acquire_lightning_rig(host)
		var root: Node3D = rig["root"] as Node3D
		var mat: ShaderMaterial = rig["mat"] as ShaderMaterial
		if not is_instance_valid(root) or mat == null:
			continue
		var ang: float = base_ang + (float(i) / float(cnt)) * TAU + randf_range(-0.35, 0.35)
		var radial: Vector3 = Vector3(cos(ang), 0.0, sin(ang)).normalized()
		var dist: float = randf_range(0.62, 1.08)
		var pos: Vector3 = ground_pos + radial * dist + Vector3.UP * randf_range(0.09, 0.20)
		var yaw: float = atan2(radial.x, radial.z) + PI * 0.5
		var pitch: float = deg_to_rad(randf_range(-16.0, 16.0))
		var b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
		var w: float = randf_range(0.78, 1.18)
		var h: float = w * 0.34
		root.global_transform = Transform3D(b.scaled_local(Vector3(w, h, w * 0.65)), pos)
		root.visible = true
		root.reset_physics_interpolation()

		mat.set_shader_parameter("vfx_tex", get_nb_lightning_blade_arc_texture())
		mat.set_shader_parameter("color_mode", 0)
		mat.set_shader_parameter("emission_boost", 2.35)
		mat.set_shader_parameter("dissolve_progress", 0.0)
		mat.set_shader_parameter("upward_dissolve", 0.0)
		mat.set_shader_parameter("reveal_top_to_bottom", 1.0)
		mat.set_shader_parameter("vertical_dissolve", 0.0)
		mat.set_shader_parameter("edge_fade", 0.05)
		mat.set_shader_parameter("opacity_scale", 0.96)
		mat.set_shader_parameter("uv_flip", Vector2(1.0 if (i % 2 == 0) else -1.0, 1.0 if randf() > 0.5 else -1.0))

		var tw: Tween = root.create_tween()
		tw.set_ignore_time_scale(true)
		rig["tween"] = tw
		var last_step: Array[int] = [0]
		tw.tween_method(func(elapsed_t: float) -> void:
			if not is_instance_valid(root):
				return
			var step_i: int = int(floor(elapsed_t / 0.055))
			if step_i != last_step[0]:
				last_step[0] = step_i
				mat.set_shader_parameter("uv_flip", Vector2(1.0 if ((step_i + i) % 2 == 0) else -1.0, 1.0 if (step_i % 3 != 0) else -1.0))
			var u: float = clampf(elapsed_t / dur, 0.0, 1.0)
			mat.set_shader_parameter("opacity_scale", 0.96 * (1.0 - smoothstep(0.55, 1.0, u)))
			mat.set_shader_parameter("dissolve_progress", smoothstep(0.45, 1.0, u))
		, 0.0, dur, dur)
		tw.tween_callback(func() -> void:
			_release_lightning_rig(rig)
		)

## 3 形态大折角双交叉天降闪电（总时长 0.58s，彻底废除 CylinderMesh，使用 vfx_nb_luma.gdshader + bolt_sharpness = 1.0）：
## - 主干：居中正交双交叉垂直面片（收紧至宽 2.55m ~ 2.95m、高 11.5m，彻底消除中间肥粗感，展现锐利自然大折角骨架）
## - 单道居中大折角主雷（宽 2.55m ~ 2.95m，彻底移除左右并行副雷，构图干净利落）
## - 0.10s ~ 0.26s（0.16s）：挂载 thor_bolt_01.png，驱动 reveal_top_to_bottom 0.0 -> 1.0 自上而下狠狠劈落（带高亮雷锋）
## - 0.26s（狠狠砸地引爆）：切至自带底部触地爆闪的 thor_bolt_03.png + 瞬时弹出 1.12x 峰值冲击 + 无阴影点光 + 引爆地面 4 层爆发
## - 0.26s ~ 0.50s（0.24s）：每 0.06s 快速轮切 thor_bolt_03 -> 02 -> 01 -> 02 并交替镜像 UV.x
## - 0.50s ~ 0.58s（0.08s）：驱动 collapse_top 0.0 -> 1.16 配合宽度收细自上而下骤然熄灭
static func _spawn_thor_main_column(host: Node, ground_pos: Vector3, sky_cfg: Dictionary,
		finish_cfg: Dictionary, on_ground_impact: Callable = Callable()) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()

	var col_h: float = float(sky_cfg.get("height", 11.5))
	var w_min: float = float(sky_cfg.get("width_min", 2.55))
	var w_max: float = float(sky_cfg.get("width_max", 2.95))
	var bolt_w: float = clampf(randf_range(w_min, w_max), 2.30, 3.20)
	var pop_scale: float = clampf(float(sky_cfg.get("impact_pop_scale", 1.12)), 1.06, 1.20)
	var strike_dur: float = clampf(float(sky_cfg.get("main_strike_duration", 0.16)), 0.14, 0.20)
	var flicker_dur: float = clampf(float(sky_cfg.get("main_flicker_duration", 0.24)), 0.18, 0.30)
	var flicker_step: float = clampf(float(sky_cfg.get("main_flicker_step", 0.06)), 0.045, 0.08)
	var cut_dur: float = clampf(float(sky_cfg.get("main_cut_duration", 0.08)), 0.06, 0.12)
	var core_hdr: float = clampf(float(sky_cfg.get("core_hdr", 2.55)), 2.20, 2.75)

	var col_root: Node3D = Node3D.new()
	col_root.name = "ThorMainCrossedBolt"
	host.add_child(col_root)
	# 根节点底端锁死 ground_pos，仅保留居中 1 道大折角主雷
	col_root.global_position = ground_pos
	var base_yaw: float = randf_range(0.0, TAU)
	col_root.rotation.y = base_yaw
	col_root.reset_physics_interpolation()

	# 居中主雷：启用 bolt_sharpness = 1.0 彻底收紧蓝晕膨胀，展现瘦削锐利大折角自然闪电
	var bolt_mat: ShaderMaterial = _acquire_nb_luma_material(0, get_nb_thor_bolt_texture(0), core_hdr, 0.0, 8)
	bolt_mat.set_shader_parameter("reveal_top_to_bottom", 0.0)
	bolt_mat.set_shader_parameter("collapse_top", 0.0)
	bolt_mat.set_shader_parameter("uv_flip", Vector2(1.0, 1.0))
	bolt_mat.set_shader_parameter("edge_fade", 0.05)
	bolt_mat.set_shader_parameter("edge_fade_y", 0.0)
	bolt_mat.set_shader_parameter("grazing_fade", 1.0)
	bolt_mat.set_shader_parameter("bolt_sharpness", 1.0)
	bolt_mat.set_shader_parameter("opacity_scale", 0.98)

	var bolt_mi: MeshInstance3D = MeshInstance3D.new()
	bolt_mi.name = "ThorCrossedBoltPlanes"
	bolt_mi.mesh = _get_thor_crossed_bolt_mesh()
	bolt_mi.material_override = bolt_mat
	bolt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt_mi.scale = Vector3(bolt_w, col_h, bolt_w)
	col_root.add_child(bolt_mi)

	var tw: Tween = col_root.create_tween()
	tw.set_ignore_time_scale(true)

	# 阶段 1（0.10s ~ 0.26s，耗时整整 0.16s）：挂载 thor_bolt_01.png，驱动 reveal_top_to_bottom 0.0 -> 1.0 自上而下狠狠劈落
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(col_root):
			return
		var progress_val: float = pow(u, 1.06)
		bolt_mat.set_shader_parameter("reveal_top_to_bottom", progress_val)
		var width_dyn: float = bolt_w * lerpf(0.90, 1.02, u)
		bolt_mi.scale = Vector3(width_dyn, col_h, width_dyn)
		bolt_mat.set_shader_parameter("intensity_scale", lerpf(1.08, 1.38, u))
	, 0.0, 1.0, strike_dur)

	# 阶段 2（0.26s 狠狠砸地引爆）：切至自带触地爆闪的 thor_bolt_03.png + 瞬时弹出 1.12x 峰值冲击 + 无阴影点光 + 立即引爆 4 层地面爆发
	tw.tween_callback(func() -> void:
		if not is_instance_valid(host):
			return
		bolt_mat.set_shader_parameter("vfx_tex", get_nb_thor_bolt_texture(2))
		bolt_mat.set_shader_parameter("reveal_top_to_bottom", 1.05)
		bolt_mat.set_shader_parameter("uv_flip", Vector2(1.0, 1.0))
		bolt_mat.set_shader_parameter("intensity_scale", 1.54)
		if is_instance_valid(bolt_mi):
			var pop_w: float = bolt_w * pop_scale
			bolt_mi.scale = Vector3(pop_w, col_h, pop_w)
		_trigger_resonance_vertical_shake(host)
		trigger_pooled_flash_light(
			host,
			ground_pos + Vector3.UP * 1.35,
			Color(0.52, 0.86, 1.0),
			float(finish_cfg.get("lightning_light_energy", 5.8)),
			float(finish_cfg.get("lightning_light_range", 10.5)),
			0.22,
			true
		)
		var core_r: float = float(sky_cfg.get("impact_core_radius", 1.65))
		var core_dur: float = float(sky_cfg.get("impact_core_duration", 0.18))
		_spawn_resonance_lightning_impact_core(host, ground_pos, core_r, core_dur, core_hdr + 0.05)
		if on_ground_impact.is_valid():
			on_ground_impact.call()
	)

	# 阶段 3（0.26s ~ 0.50s，耗时 0.24s）：每 0.06s 快速轮切 thor_bolt_03 -> 02 -> 01 -> 02 并交替镜像 UV.x
	var cycle_seq: Array[int] = [2, 1, 0, 1]
	var last_step: Array[int] = [0]
	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(col_root):
			return
		var step_i: int = int(floor(elapsed_t / flicker_step))
		if step_i != last_step[0]:
			last_step[0] = step_i
			var seq_idx: int = cycle_seq[step_i % cycle_seq.size()]
			var flip_x: float = 1.0 if (step_i % 2 == 0) else -1.0
			bolt_mat.set_shader_parameter("vfx_tex", get_nb_thor_bolt_texture(seq_idx))
			bolt_mat.set_shader_parameter("uv_flip", Vector2(flip_x, 1.0))
			col_root.rotation.y = base_yaw + deg_to_rad(randf_range(-20.0, 20.0))
		# 触地首拍 1.12x 峰值弹性回落至瘦削锐利灌注宽度
		var pop_relax: float = lerpf(pop_scale, 1.0, smoothstep(0.0, 0.075, elapsed_t))
		var cur_w: float = bolt_w * pop_relax * (0.97 + 0.05 * absf(sin(elapsed_t * 64.0)))
		bolt_mi.scale = Vector3(cur_w, col_h, cur_w)
		var pulse_wave: float = 0.5 + 0.5 * sin(elapsed_t * 72.0) * cos(elapsed_t * 29.0)
		bolt_mat.set_shader_parameter("intensity_scale", lerpf(1.04, 1.48, pulse_wave))
	, 0.0, flicker_dur, flicker_dur)

	# 阶段 4（0.50s ~ 0.58s，耗时 0.08s）：自上而下骤然收细熄灭
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(col_root):
			return
		var cut_t: float = pow(u, 0.80) * 1.16
		var fade_a: float = 1.0 - smoothstep(0.35, 1.0, u)
		bolt_mat.set_shader_parameter("collapse_top", cut_t)
		bolt_mat.set_shader_parameter("opacity_scale", 0.98 * fade_a)
		bolt_mat.set_shader_parameter("intensity_scale", lerpf(1.24, 0.16, u))
		var shrink_w: float = bolt_w * lerpf(1.0, 0.18, u * u)
		bolt_mi.scale = Vector3(shrink_w, col_h, shrink_w)
	, 0.0, 1.0, cut_dur)

	tw.tween_callback(func() -> void:
		if is_instance_valid(bolt_mi):
			bolt_mi.material_override = null
		if is_instance_valid(col_root):
			col_root.queue_free()
		_release_nb_luma_material(bolt_mat)
	)

## 第 3 拍核心震荡层：屏幕空间 SCREEN_TEXTURE 空气折射冲击波（低矮扁球壳拱高 0.7m，0.5m -> 4.8m，0.48s）
static func _spawn_resonance_refraction_shockwave(host: Node, ground_pos: Vector3, ground_nrm: Vector3, ground_cfg: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()

	var start_r: float = float(ground_cfg.get("refract_start_radius", 0.50))
	var end_r: float = float(ground_cfg.get("refract_end_radius", 4.80))
	var dur: float = clampf(float(ground_cfg.get("refract_duration", 0.48)), 0.34, 0.65)
	var dome_h: float = clampf(float(ground_cfg.get("refract_dome_height", 0.70)), 0.45, 0.95)
	var refract_str: float = clampf(float(ground_cfg.get("refract_strength", 0.032)), 0.022, 0.036)
	var rim_alpha: float = clampf(float(ground_cfg.get("refract_rim_alpha", 0.11)), 0.0, 0.14)

	var up_n: Vector3 = ground_nrm.normalized() if ground_nrm.length_squared() > 0.001 else Vector3.UP
	var ref_fwd: Vector3 = Vector3.FORWARD if absf(up_n.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right_n: Vector3 = ref_fwd.cross(up_n).normalized()
	var fwd_n: Vector3 = up_n.cross(right_n).normalized()
	var align_basis: Basis = Basis(right_n, up_n, fwd_n)

	var mat: ShaderMaterial = _acquire_shockwave_refraction_material(refract_str, rim_alpha, 9)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "ResonanceAirRefractionWave"
	mi.mesh = _get_shockwave_refraction_dome_mesh()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.sorting_offset = 10.0
	host.add_child(mi)

	# Shader 波峰锚定在 r = 0.84，换算节点半径使波峰精准从 0.5m 推至 4.8m
	var s_scale: float = start_r / 0.84
	var e_scale: float = end_r / 0.84
	mi.global_transform = Transform3D(align_basis, ground_pos + up_n * 0.02)
	mi.scale = Vector3(s_scale, dome_h * 0.65, s_scale)
	mi.reset_physics_interpolation()

	var tw: Tween = mi.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(e_scale, dome_h, e_scale), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(p: float) -> void:
		if is_instance_valid(mi):
			mat.set_shader_parameter("progress", p)
	, 0.0, 1.0, dur)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(mi):
			mi.material_override = null
			mi.queue_free()
		_release_shockwave_refraction_material(mat)
	)

## 第 3 拍单层贴地柔和暖灰石尘气浪（ground_dust_shockwave.png，#9A958E，峰值透明度 0.24~0.34，绝不遮盖熔岩地裂）
static func _spawn_resonance_torn_blast_wave(host: Node, ground_pos: Vector3, ground_nrm: Vector3, ground_cfg: Dictionary) -> void:
	if not ground_dust_enabled:
		return
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()

	var start_r: float = float(ground_cfg.get("dust_wave_start_radius", 0.90))
	var end_r: float = float(ground_cfg.get("dust_wave_end_radius", 5.60))
	var dur: float = clampf(float(ground_cfg.get("dust_wave_duration", 0.72)), 0.48, 0.90)
	var peak_a: float = clampf(float(ground_cfg.get("dust_wave_peak_alpha", 0.30)), 0.24, 0.34)

	var up_n: Vector3 = ground_nrm.normalized() if ground_nrm.length_squared() > 0.001 else Vector3.UP
	var ref_fwd: Vector3 = Vector3.FORWARD if absf(up_n.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right_n: Vector3 = ref_fwd.cross(up_n).normalized()
	var fwd_n: Vector3 = up_n.cross(right_n).normalized()
	var base_yaw: float = randf_range(0.0, TAU)

	var align_basis: Basis = Basis(right_n, up_n, fwd_n) * Basis(Vector3.UP, base_yaw)
	var mat: ShaderMaterial = _acquire_shockwave_torn_material(peak_a, 4)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "ResonanceGroundDustShockwave"
	mi.mesh = _get_shockwave_torn_cone_mesh()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.sorting_offset = 10.0
	host.add_child(mi)

	# 锥面局部最高 0.30，scale.y <= 0.95 保证贴地微拱；外沿半径锚定 0.85
	var s_scale: float = start_r / 0.85
	var e_scale: float = end_r / 0.85
	mi.global_transform = Transform3D(align_basis, ground_pos + up_n * 0.04)
	mi.scale = Vector3(s_scale, 0.72, s_scale)
	mi.reset_physics_interpolation()

	var tw: Tween = mi.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(e_scale, 0.95, e_scale), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(p: float) -> void:
		if is_instance_valid(mi):
			mat.set_shader_parameter("progress", p)
	, 0.0, 1.0, dur)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(mi):
			mi.material_override = null
			mi.queue_free()
		_release_shockwave_torn_material(mat)
	)

## 第 3 拍高速水平 360° 炽橙火星与蓝白微电粒溅射（贴地扬尘由 ground_dust_shockwave.png 专属微拱锥面承担，彻底杜绝立牌灰团）
static func _spawn_resonance_ground_dust_and_sparks(host: Node, ground_pos: Vector3, ground_cfg: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()

	# 14 ~ 18 颗高速水平外飞炽橙火星 + 蓝白微电粒
	var ember_cnt: int = clampi(int(ground_cfg.get("ground_ember_count", 10)), 8, 12)
	var spark_cnt: int = clampi(int(ground_cfg.get("ground_spark_count", 6)), 4, 8)

	var g_embers: GPUParticles3D = GPUParticles3D.new()
	g_embers.emitting = false
	g_embers.amount = ember_cnt
	g_embers.lifetime = 0.52
	g_embers.one_shot = true
	g_embers.explosiveness = 0.96
	g_embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g_embers.sorting_offset = 10.0
	g_embers.process_material = _shockwave_ground_ember_proc
	g_embers.draw_pass_1 = _fire_ember_box_mesh
	g_embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	host.add_child(g_embers)
	g_embers.global_position = ground_pos + Vector3.UP * 0.18
	g_embers.reset_physics_interpolation()
	g_embers.restart()
	g_embers.emitting = true
	_schedule_node_free(g_embers, 0.68, true)

	var g_sparks: GPUParticles3D = GPUParticles3D.new()
	g_sparks.emitting = false
	g_sparks.amount = spark_cnt
	g_sparks.lifetime = 0.44
	g_sparks.one_shot = true
	g_sparks.explosiveness = 0.98
	g_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g_sparks.sorting_offset = 10.0
	g_sparks.process_material = _shockwave_ground_spark_proc
	g_sparks.draw_pass_1 = _lightning_spark_box_mesh
	g_sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	host.add_child(g_sparks)
	g_sparks.global_position = ground_pos + Vector3.UP * 0.22
	g_sparks.reset_physics_interpolation()
	g_sparks.restart()
	g_sparks.emitting = true
	_schedule_node_free(g_sparks, 0.60, true)

## 压黑地砖画布：10 团浓密新版 dark_smoke_wisp.png 环绕火浪厚实贴地翻滚（高浓度 0.88~0.96，饱满云团墙稳压白天浅色石板）
static func _spawn_resonance_blast_smoke_puffs(host: Node, ground_center: Vector3, ground_cfg: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()
	var cnt: int = clampi(int(ground_cfg.get("smoke_count", 10)), 8, 12)
	var r_min: float = float(ground_cfg.get("smoke_radius_min", 1.45))
	var r_max: float = float(ground_cfg.get("smoke_radius_max", 2.85))
	var alpha_min: float = clampf(float(ground_cfg.get("smoke_alpha_min", 0.88)), 0.72, 0.96)
	var alpha_max: float = clampf(float(ground_cfg.get("smoke_alpha_max", 0.96)), alpha_min, 0.98)
	var size_min: float = float(ground_cfg.get("smoke_size_min", 2.85))
	var size_max: float = float(ground_cfg.get("smoke_size_max", 3.95))
	var y_min: float = float(ground_cfg.get("smoke_y_min", 0.34))
	var y_max: float = float(ground_cfg.get("smoke_y_max", 0.72))
	var rise_max: float = float(ground_cfg.get("smoke_rise_max", 0.48))
	var spread_dur: float = clampf(float(ground_cfg.get("smoke_spread_duration", 0.20)), 0.14, 0.26)
	var total_dur: float = maxf(0.95, float(ground_cfg.get("smoke_end_at", 1.48)) - float(ground_cfg.get("smoke_start_at", 0.26)))
	var linger_dur: float = maxf(0.65, total_dur - spread_dur)
	var base_ang: float = randf_range(0.0, TAU)

	for i: int in range(cnt):
		var is_inner_bed: bool = i < 2
		var ring_idx: int = i - 2
		var ring_total: int = maxi(1, cnt - 2)
		var ang: float = (base_ang + float(i) * PI + randf_range(-0.35, 0.35)) if is_inner_bed else (base_ang + (float(ring_idx) / float(ring_total)) * TAU + randf_range(-0.20, 0.20))
		var target_dist: float = randf_range(0.45, 1.05) if is_inner_bed else randf_range(r_min, r_max)
		var start_dist: float = target_dist * 0.24
		var start_y: float = clampf(randf_range(y_min, y_max * 0.78), 0.30, 0.65)
		var mid_y: float = clampf(start_y + randf_range(0.16, 0.32), 0.42, 0.96)
		var end_y: float = clampf(mid_y + randf_range(rise_max * 0.42, rise_max), 0.62, 1.32)

		var start_p: Vector3 = ground_center + Vector3(cos(ang) * start_dist, start_y, sin(ang) * start_dist)
		var mid_p: Vector3 = ground_center + Vector3(cos(ang) * target_dist, mid_y, sin(ang) * target_dist)
		var end_p: Vector3 = ground_center + Vector3(cos(ang) * (target_dist + 0.55), end_y, sin(ang) * (target_dist + 0.55))
		var puff_sz: float = randf_range(size_min, size_max) * (1.10 if is_inner_bed else 1.0)
		var peak_a: float = randf_range(alpha_min, alpha_max)

		var mat: StandardMaterial3D = _dark_smoke_mat.duplicate() as StandardMaterial3D
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.render_priority = 2
		# 微压深炭黑底色，让白天强光石板地上稳稳显出参考图同款厚重乌黑浓烟墙
		mat.albedo_color = Color(0.68, 0.65, 0.62, 0.0)

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _get_unit_quad_mesh()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.sorting_offset = 4.0
		host.add_child(mi)
		mi.global_position = start_p
		mi.scale = Vector3(puff_sz * 0.46, puff_sz * 0.42, 1.0)
		mi.reset_physics_interpolation()

		var tw: Tween = mi.create_tween()
		tw.set_ignore_time_scale(true)
		# 高速滚开砸出厚重饱满浓烟环墙
		tw.tween_method(func(u: float) -> void:
			if not is_instance_valid(mi):
				return
			var ease_u: float = 1.0 - pow(1.0 - u, 3.0)
			mi.global_position = start_p.lerp(mid_p, ease_u)
			mi.scale = Vector3(lerpf(puff_sz * 0.46, puff_sz * 1.08, ease_u), lerpf(puff_sz * 0.42, puff_sz * 0.78, ease_u), 1.0)
			mat.albedo_color.a = peak_a * smoothstep(0.0, 0.18, u)
		, 0.0, 1.0, spread_dur)
		# 前半段保持峰值厚实黑烟衬托火浪与天雷，后半段柔和翻涌散开
		var p_linger: float = linger_dur * randf_range(0.92, 1.08)
		tw.tween_method(func(u: float) -> void:
			if not is_instance_valid(mi):
				return
			var ease_u: float = 1.0 - pow(1.0 - u, 1.6)
			mi.global_position = mid_p.lerp(end_p, ease_u)
			mi.scale = Vector3(lerpf(puff_sz * 1.08, puff_sz * 1.38, ease_u), lerpf(puff_sz * 0.78, puff_sz * 0.94, ease_u), 1.0)
			mat.albedo_color.a = peak_a * (1.0 - smoothstep(0.42, 1.0, u))
		, 0.0, 1.0, p_linger)
		tw.tween_callback(mi.queue_free)

## 第 2 拍专属火星喷涌辅助（复用缓存粒子材质与网格）
static func _spawn_resonance_fire_embers(host: Node, ground_pos: Vector3, amount: int, lifetime_sec: float = 0.52) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	var embers: GPUParticles3D = GPUParticles3D.new()
	embers.emitting = false
	embers.amount = clampi(amount, 8, 24)
	embers.lifetime = clampf(lifetime_sec, 0.30, 0.72)
	embers.one_shot = true
	embers.explosiveness = 0.92
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	embers.sorting_offset = 10.0
	embers.process_material = _resonance_ember_proc
	embers.draw_pass_1 = _fire_ember_box_mesh
	embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	host.add_child(embers)
	embers.global_position = ground_pos + Vector3.UP * 0.34
	embers.reset_physics_interpolation()
	embers.restart()
	embers.emitting = true
	_schedule_node_free(embers, embers.lifetime + 0.14, true)

## 第 2 拍爆心 5 片立体交叉烈焰（0.24s~0.94s）：
## - 0.24s~0.44s：由 Vector3(0.25, 0.15, 0.25) 经 TRANS_EXPO/EASE_OUT 猛烈冲天绽放至全尺寸（宽 3.4m、高 3.1m）
## - 0.44s~0.66s：高潮滞空翻涌 0.22s（微涨 1.0x->1.12x + 亮度呼吸脉冲 + 火星向上喷涌）
## 方案 A V2：精准对齐 Eteru #506 尺度与外观（7.2m 宽幅贴地炽红火浪毯 + 浓墨翻涌火烟柱 + 广域垂直升腾微粒幕 + 精修双色电火）
static func _spawn_resonance_plan_a_burst(host: Node, ground_pos: Vector3, ground_nrm: Vector3, ground_cfg: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()

	var root := Node3D.new()
	root.name = "ResonanceFireLightningPlanA"
	host.add_child(root)
	root.global_position = ground_pos
	root.reset_physics_interpolation()

	var n_up: Vector3 = ground_nrm.normalized()
	if n_up.length_squared() < 0.01:
		n_up = Vector3.UP
	var gx: Vector3 = Vector3.RIGHT.cross(n_up)
	if gx.length_squared() < 0.001:
		gx = Vector3.FORWARD.cross(n_up)
	gx = gx.normalized()
	var gz: Vector3 = n_up.cross(gx).normalized()
	var ground_basis := Basis(gx, n_up, gz)

	# ------------------------------------------------------------------
	# 1. 贴地超宽幅 3D 炽红墨浪裙摆（直径 7.2m，对齐 Eteru #506 地面横向爆破尺度）
	# ------------------------------------------------------------------
	var skirt_mesh: Mesh = _get_vfx_shockwave_skirt_mesh()
	if skirt_mesh != null:
		var skirt_mat := ShaderMaterial.new()
		skirt_mat.shader = VFX_RES_FIRE_INK_SKIRT_SHADER
		skirt_mat.set_shader_parameter("erosion_tex", get_fire_slash_erosion_texture())
		skirt_mat.set_shader_parameter("dissolve_progress", 0.0)
		skirt_mat.set_shader_parameter("opacity_scale", 0.92)
		skirt_mat.set_shader_parameter("depth_softness", 0.30)
		skirt_mat.set_shader_parameter("flow_time", 0.0)
		skirt_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
		skirt_mat.render_priority = 6

		var skirt_mi := MeshInstance3D.new()
		skirt_mi.name = "PlanAShockwaveSkirt3D"
		skirt_mi.mesh = skirt_mesh
		skirt_mi.material_override = skirt_mat
		skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		skirt_mi.basis = ground_basis * Basis(Vector3.UP, randf_range(0.0, TAU))
		skirt_mi.position = Vector3(0.0, 0.03, 0.0)
		var start_xz: float = 1.1 / 4.8
		var target_xz: float = 7.2 / 4.8
		skirt_mi.scale = Vector3(start_xz, 0.36, start_xz)
		root.add_child(skirt_mi)

		var sk_tw: Tween = root.create_tween()
		sk_tw.set_ignore_time_scale(true)
		sk_tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(skirt_mi):
				return
			var exp_e: float = 1.0 - pow(1.0 - clampf(t / 0.22, 0.0, 1.0), 2.8)
			var cur_xz: float = lerpf(start_xz, target_xz, exp_e)
			var cur_y: float = lerpf(0.36, 0.96, exp_e) * (1.0 - smoothstep(0.48, 0.98, t) * 0.32)
			skirt_mi.scale = Vector3(cur_xz, cur_y, cur_xz)
			skirt_mat.set_shader_parameter("flow_time", t * 0.90)
			skirt_mat.set_shader_parameter("dissolve_progress", clampf((t - 0.18) / 0.80, 0.0, 1.0))
		, 0.0, 0.98, 0.98)
		sk_tw.tween_callback(func() -> void:
			if is_instance_valid(skirt_mi):
				skirt_mi.visible = false
		)

	# ------------------------------------------------------------------
	# 2. 贴地横向 360° 翻涌「炽红火浪毯」（40 枚贴地水平径向喷射，铺满 7.0m 范围）
	# ------------------------------------------------------------------
	var ground_carpet := GPUParticles3D.new()
	ground_carpet.name = "PlanAGroundFireCarpet3D"
	ground_carpet.one_shot = true
	ground_carpet.explosiveness = 0.92
	ground_carpet.amount = 40
	ground_carpet.lifetime = 0.88
	ground_carpet.randomness = 0.30

	var carpet_proc := ParticleProcessMaterial.new()
	carpet_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	carpet_proc.emission_ring_axis = Vector3.UP
	carpet_proc.emission_ring_height = 0.18
	carpet_proc.emission_ring_radius = 1.25
	carpet_proc.emission_ring_inner_radius = 0.35
	carpet_proc.direction = Vector3(0.0, 0.16, 0.0)
	carpet_proc.spread = 88.0
	carpet_proc.radial_velocity_min = 4.6
	carpet_proc.radial_velocity_max = 9.2
	carpet_proc.initial_velocity_min = 0.4
	carpet_proc.initial_velocity_max = 1.2
	carpet_proc.gravity = Vector3(0.0, 0.35, 0.0)
	carpet_proc.damping_min = 3.2
	carpet_proc.damping_max = 5.4
	carpet_proc.angle_min = -180.0
	carpet_proc.angle_max = 180.0
	carpet_proc.angular_velocity_min = -32.0
	carpet_proc.angular_velocity_max = 32.0
	carpet_proc.scale_min = 1.55
	carpet_proc.scale_max = 2.65

	var carpet_scale := Curve.new()
	carpet_scale.add_point(Vector2(0.0, 0.40))
	carpet_scale.add_point(Vector2(0.24, 1.05))
	carpet_scale.add_point(Vector2(0.76, 1.38))
	carpet_scale.add_point(Vector2(1.0, 1.52))
	var carpet_scale_tex := CurveTexture.new()
	carpet_scale_tex.curve = carpet_scale
	carpet_proc.scale_curve = carpet_scale_tex

	var carpet_grad := Gradient.new()
	carpet_grad.offsets = PackedFloat32Array([0.0, 0.18, 0.52, 0.80, 1.0])
	carpet_grad.colors = PackedColorArray([
		Color(1.00, 0.52, 0.10, 0.62),   # 爆开炽橙红
		Color(0.92, 0.24, 0.03, 0.58),   # 深炽红火浪毯（对齐 Eteru 地面红浪）
		Color(0.56, 0.12, 0.03, 0.44),   # 暗红余烟
		Color(0.18, 0.10, 0.09, 0.22),   # 贴地散烟
		Color(0.12, 0.10, 0.12, 0.0),    # 消散
	])
	var carpet_grad_tex := GradientTexture1D.new()
	carpet_grad_tex.gradient = carpet_grad
	carpet_proc.color_ramp = carpet_grad_tex
	ground_carpet.process_material = carpet_proc

	var carpet_quad := QuadMesh.new()
	carpet_quad.size = Vector2(1.75, 1.35)
	var carpet_mat := StandardMaterial3D.new()
	carpet_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	carpet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	carpet_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	carpet_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	carpet_mat.billboard_keep_scale = true
	carpet_mat.vertex_color_use_as_albedo = true
	carpet_mat.albedo_texture = _nb_dark_smoke_tex
	carpet_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	carpet_mat.proximity_fade_enabled = true
	carpet_mat.proximity_fade_distance = 0.70
	carpet_mat.render_priority = 5
	carpet_quad.material = carpet_mat
	ground_carpet.draw_pass_1 = carpet_quad
	ground_carpet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground_carpet.position = Vector3(0.0, 0.32, 0.0)
	root.add_child(ground_carpet)
	ground_carpet.emitting = true

	# ------------------------------------------------------------------
	# 3. 中心翻滚「浓墨烟柱」与「控光炽橙火舌」交织（彻底去除过曝白黄球，还原 Eteru 黑烟裹橙火质感）
	# ------------------------------------------------------------------
	var smoke_burst := GPUParticles3D.new()
	smoke_burst.name = "PlanAInkSmokeParticles3D"
	smoke_burst.one_shot = true
	smoke_burst.explosiveness = 0.85
	smoke_burst.amount = 34
	smoke_burst.lifetime = 1.42
	smoke_burst.randomness = 0.32

	var smoke_proc := ParticleProcessMaterial.new()
	smoke_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	smoke_proc.emission_sphere_radius = 0.95
	smoke_proc.direction = Vector3.UP
	smoke_proc.spread = 56.0
	smoke_proc.initial_velocity_min = 2.6
	smoke_proc.initial_velocity_max = 6.2
	smoke_proc.gravity = Vector3(0.0, 1.05, 0.0)
	smoke_proc.damping_min = 2.4
	smoke_proc.damping_max = 4.2
	smoke_proc.angle_min = -180.0
	smoke_proc.angle_max = 180.0
	smoke_proc.angular_velocity_min = -36.0
	smoke_proc.angular_velocity_max = 36.0
	smoke_proc.scale_min = 1.85
	smoke_proc.scale_max = 3.25

	var smoke_scale_curve := Curve.new()
	smoke_scale_curve.add_point(Vector2(0.0, 0.45))
	smoke_scale_curve.add_point(Vector2(0.26, 1.08))
	smoke_scale_curve.add_point(Vector2(0.75, 1.45))
	smoke_scale_curve.add_point(Vector2(1.0, 1.65))
	var smoke_scale_tex := CurveTexture.new()
	smoke_scale_tex.curve = smoke_scale_curve
	smoke_proc.scale_curve = smoke_scale_tex

	var smoke_grad := Gradient.new()
	smoke_grad.offsets = PackedFloat32Array([0.0, 0.14, 0.46, 0.78, 1.0])
	smoke_grad.colors = PackedColorArray([
		Color(0.36, 0.16, 0.07, 0.15),   # 同步起烟（微透焦橙）
		Color(0.20, 0.11, 0.09, 0.82),   # 浓墨烟体衬托橙火
		Color(0.09, 0.09, 0.12, 0.74),   # 深墨烟柱高潮
		Color(0.14, 0.14, 0.17, 0.36),   # 散逸墨灰
		Color(0.16, 0.16, 0.19, 0.0),    # 完全消散
	])
	var smoke_grad_tex := GradientTexture1D.new()
	smoke_grad_tex.gradient = smoke_grad
	smoke_proc.color_ramp = smoke_grad_tex
	smoke_burst.process_material = smoke_proc

	var smoke_quad := QuadMesh.new()
	smoke_quad.size = Vector2(1.65, 1.65)
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smoke_mat.billboard_keep_scale = true
	smoke_mat.vertex_color_use_as_albedo = true
	smoke_mat.albedo_texture = _nb_dark_smoke_tex
	smoke_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	smoke_mat.proximity_fade_enabled = true
	smoke_mat.proximity_fade_distance = 0.80
	smoke_mat.render_priority = 6
	smoke_quad.material = smoke_mat
	smoke_burst.draw_pass_1 = smoke_quad
	smoke_burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke_burst.position = Vector3(0.0, 0.65, 0.0)
	root.add_child(smoke_burst)
	smoke_burst.emitting = true

	# 控光饱和炽橙火舌（24 枚，低叠加透明度防中心泛白，嵌在浓墨烟云里向上翻卷）
	var fire_burst := GPUParticles3D.new()
	fire_burst.name = "PlanAFirePlumeParticles3D"
	fire_burst.one_shot = true
	fire_burst.explosiveness = 0.88
	fire_burst.amount = 24
	fire_burst.lifetime = 0.82
	fire_burst.randomness = 0.35

	var fire_proc := ParticleProcessMaterial.new()
	fire_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	fire_proc.emission_ring_axis = Vector3.UP
	fire_proc.emission_ring_height = 0.45
	fire_proc.emission_ring_radius = 1.65
	fire_proc.emission_ring_inner_radius = 0.25
	fire_proc.direction = Vector3.UP
	fire_proc.spread = 52.0
	fire_proc.radial_velocity_min = 1.4
	fire_proc.radial_velocity_max = 3.8
	fire_proc.initial_velocity_min = 2.8
	fire_proc.initial_velocity_max = 6.4
	fire_proc.gravity = Vector3(0.0, 1.2, 0.0)
	fire_proc.damping_min = 3.0
	fire_proc.damping_max = 5.2
	fire_proc.angle_min = -36.0
	fire_proc.angle_max = 36.0
	fire_proc.angular_velocity_min = -42.0
	fire_proc.angular_velocity_max = 42.0
	fire_proc.scale_min = 1.35
	fire_proc.scale_max = 2.40

	var fire_scale_curve := Curve.new()
	fire_scale_curve.add_point(Vector2(0.0, 0.38))
	fire_scale_curve.add_point(Vector2(0.24, 1.05))
	fire_scale_curve.add_point(Vector2(0.70, 1.28))
	fire_scale_curve.add_point(Vector2(1.0, 0.85))
	var fire_scale_tex := CurveTexture.new()
	fire_scale_tex.curve = fire_scale_curve
	fire_proc.scale_curve = fire_scale_tex

	var fire_grad := Gradient.new()
	fire_grad.offsets = PackedFloat32Array([0.0, 0.16, 0.48, 0.78, 1.0])
	fire_grad.colors = PackedColorArray([
		Color(1.00, 0.70, 0.24, 0.56),   # 控光金橙（不加爆泛白）
		Color(1.00, 0.44, 0.05, 0.62),   # 饱和炽橙火舌
		Color(0.86, 0.22, 0.02, 0.50),   # 炽红翻涌
		Color(0.48, 0.09, 0.01, 0.22),   # 余火暗红
		Color(0.22, 0.04, 0.01, 0.0),    # 柔顺燃尽
	])
	var fire_grad_tex := GradientTexture1D.new()
	fire_grad_tex.gradient = fire_grad
	fire_proc.color_ramp = fire_grad_tex
	fire_burst.process_material = fire_proc

	var fire_quad := QuadMesh.new()
	fire_quad.size = Vector2(1.45, 1.65)
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fire_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fire_mat.billboard_keep_scale = true
	fire_mat.vertex_color_use_as_albedo = true
	fire_mat.albedo_texture = _nb_fire_plume_tex
	fire_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fire_mat.proximity_fade_enabled = true
	fire_mat.proximity_fade_distance = 0.70
	fire_mat.render_priority = 8
	fire_quad.material = fire_mat
	fire_burst.draw_pass_1 = fire_quad
	fire_burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire_burst.position = Vector3(0.0, 0.50, 0.0)
	root.add_child(fire_burst)
	fire_burst.emitting = true

	# ------------------------------------------------------------------
	# 4. 广域「垂直升腾发光微粒幕」（110 枚，覆盖半径 3.4m 全场，复刻 Eteru 满地升腾星火雨）
	# ------------------------------------------------------------------
	var rising_sparks := GPUParticles3D.new()
	rising_sparks.name = "PlanARisingSparkCurtain3D"
	rising_sparks.one_shot = true
	rising_sparks.explosiveness = 0.78
	rising_sparks.amount = 110
	rising_sparks.lifetime = 0.92
	rising_sparks.randomness = 0.45

	var rs_proc := ParticleProcessMaterial.new()
	rs_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	rs_proc.emission_ring_axis = Vector3.UP
	rs_proc.emission_ring_height = 0.35
	rs_proc.emission_ring_radius = 3.45
	rs_proc.emission_ring_inner_radius = 0.45
	rs_proc.direction = Vector3.UP
	rs_proc.spread = 16.0
	rs_proc.radial_velocity_min = 0.6
	rs_proc.radial_velocity_max = 2.0
	rs_proc.initial_velocity_min = 1.4
	rs_proc.initial_velocity_max = 3.8
	rs_proc.gravity = Vector3(0.0, -0.8, 0.0)
	rs_proc.damping_min = 1.2
	rs_proc.damping_max = 2.6
	rs_proc.scale_min = 0.55
	rs_proc.scale_max = 1.25

	var rs_grad := Gradient.new()
	rs_grad.offsets = PackedFloat32Array([0.0, 0.25, 0.72, 1.0])
	rs_grad.colors = PackedColorArray([
		Color(0.85, 0.98, 1.0, 1.0),     # 初起青白微粒
		Color(1.00, 0.92, 0.65, 1.0),    # 亮暖金星火
		Color(1.00, 0.62, 0.18, 0.85),   # 炽橙余粒
		Color(0.95, 0.35, 0.08, 0.0),    # 淡出
	])
	var rs_grad_tex := GradientTexture1D.new()
	rs_grad_tex.gradient = rs_grad
	rs_proc.color_ramp = rs_grad_tex
	rising_sparks.process_material = rs_proc

	var rs_mesh := BoxMesh.new()
	rs_mesh.size = Vector3(0.026, 0.14, 0.026)
	var rs_mat := StandardMaterial3D.new()
	rs_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rs_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rs_mat.vertex_color_use_as_albedo = true
	rs_mat.emission_enabled = true
	rs_mat.emission = Color(1.0, 0.90, 0.65, 1.0)
	rs_mat.emission_energy_multiplier = 2.2
	rs_mesh.material = rs_mat
	rising_sparks.draw_pass_1 = rs_mesh
	rising_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rising_sparks.position = Vector3(0.0, 0.22, 0.0)
	root.add_child(rising_sparks)
	rising_sparks.emitting = true

	# ------------------------------------------------------------------
	# 5. 精修外射青蓝电火花（28 枚细锐电粒）+ 炽橙火星
	# ------------------------------------------------------------------
	_spawn_resonance_fire_embers(host, ground_pos, int(ground_cfg.get("ember_amount", 22)), 0.68)
	var elec_sparks := GPUParticles3D.new()
	elec_sparks.name = "PlanACyanSparks3D"
	elec_sparks.one_shot = true
	elec_sparks.explosiveness = 0.92
	elec_sparks.amount = 28
	elec_sparks.lifetime = 0.56
	elec_sparks.randomness = 0.35
	var elec_proc := ParticleProcessMaterial.new()
	elec_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	elec_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	elec_proc.emission_sphere_radius = 0.65
	elec_proc.direction = Vector3.UP
	elec_proc.spread = 82.0
	elec_proc.initial_velocity_min = 4.6
	elec_proc.initial_velocity_max = 10.8
	elec_proc.gravity = Vector3(0.0, -6.5, 0.0)
	elec_proc.damping_min = 3.2
	elec_proc.damping_max = 5.4
	elec_proc.scale_min = 0.60
	elec_proc.scale_max = 1.15
	elec_sparks.process_material = elec_proc
	var elec_mesh := BoxMesh.new()
	elec_mesh.size = Vector3(0.022, 0.18, 0.022)
	var elec_mat := StandardMaterial3D.new()
	elec_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	elec_mat.albedo_color = Color(0.50, 0.96, 1.0, 1.0)
	elec_mat.emission_enabled = true
	elec_mat.emission = Color(0.32, 0.92, 1.0, 1.0)
	elec_mat.emission_energy_multiplier = 2.6
	elec_mesh.material = elec_mat
	elec_sparks.draw_pass_1 = elec_mesh
	elec_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elec_sparks.position = Vector3(0.0, 0.42, 0.0)
	root.add_child(elec_sparks)
	elec_sparks.emitting = true

	var cleanup_tw: Tween = root.create_tween()
	cleanup_tw.set_ignore_time_scale(true)
	cleanup_tw.tween_interval(1.65)
	cleanup_tw.tween_callback(root.queue_free)

static var _eteru_resonance_506_hd_atlas: Texture2D = null

## Eteru-ThreeJS-VFX #506 高清版（512px/帧 · 3072×3072 · 36帧）多层 3D 立体错位爆破演出
static func _spawn_resonance_eteru_506_hd_burst(host: Node, ground_pos: Vector3, ground_cfg: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	if _eteru_resonance_506_hd_atlas == null:
		_eteru_resonance_506_hd_atlas = load(ETERU_RESONANCE_506_HD_ATLAS_PATH) as Texture2D
	if _eteru_resonance_506_hd_atlas == null:
		_spawn_resonance_fire_plume_sequence(host, ground_pos, ground_cfg)
		return

	var root := Node3D.new()
	root.name = "ResonanceEteru506HDBurst"
	host.add_child(root)
	root.global_position = ground_pos
	root.reset_physics_interpolation()

	# 三层立体编排：
	# 0: 主核 Y轴公告板（任意视角正面清晰）
	# 1~2: ±58° 立体交叉 3D 面片（带视角柔边、水平镜像与时间微错位，转视角时呈现真实 3D 视差厚度）
	var base_yaw: float = randf_range(0.0, TAU)
	var layer_specs: Array[Dictionary] = [
		{"size": 6.3, "y": 2.35, "bb": true,  "yaw": 0.0,                  "off": Vector3.ZERO,                  "flip": false, "op": 0.96, "delay": 0.00, "prio": 9},
		{"size": 5.9, "y": 2.20, "bb": false, "yaw": base_yaw,             "off": Vector3(0.24, 0.0, -0.18),     "flip": true,  "op": 0.62, "delay": 0.04, "prio": 8},
		{"size": 5.9, "y": 2.20, "bb": false, "yaw": base_yaw + PI * 0.52, "off": Vector3(-0.24, 0.0, 0.18),     "flip": false, "op": 0.62, "delay": 0.07, "prio": 8},
	]

	var layers: Array[Dictionary] = []
	for idx: int in range(layer_specs.size()):
		var sp: Dictionary = layer_specs[idx]
		var mat := ShaderMaterial.new()
		mat.shader = ETERU_RESONANCE_506_HD_SHADER
		mat.set_shader_parameter("atlas", _eteru_resonance_506_hd_atlas)
		mat.set_shader_parameter("duration_seconds", 2.08)
		mat.set_shader_parameter("looping", false)
		mat.set_shader_parameter("interpolate_frames", true)
		mat.set_shader_parameter("billboard_y", bool(sp["bb"]))
		mat.set_shader_parameter("uv_flip_x", bool(sp["flip"]))
		mat.set_shader_parameter("emission_boost", 1.72)
		mat.set_shader_parameter("opacity_scale", float(sp["op"]))
		mat.set_shader_parameter("soft_fade_distance", 0.85)
		mat.set_shader_parameter("age_seconds", 0.06)
		mat.render_priority = int(sp["prio"])

		var quad := QuadMesh.new()
		var sz: float = float(sp["size"])
		quad.size = Vector2(sz, sz)

		var mi := MeshInstance3D.new()
		mi.name = "Eteru506HDLayer_%d" % idx
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = (sp["off"] as Vector3) + Vector3.UP * float(sp["y"])
		if not bool(sp["bb"]):
			mi.rotation = Vector3(0.0, float(sp["yaw"]), 0.0)
		mi.scale = Vector3(0.84, 0.84, 0.84)
		root.add_child(mi)
		layers.append({"mi": mi, "mat": mat, "op": float(sp["op"]), "delay": float(sp["delay"])})

	# 保留 3D 空间炽烈火星 + 青蓝电火花飞溅，进一步强化 3D 纵深
	_spawn_resonance_fire_embers(host, ground_pos, int(ground_cfg.get("ember_amount", 20)), 0.58)
	var elec_sparks := GPUParticles3D.new()
	elec_sparks.name = "ResonanceCyanSparksHD"
	elec_sparks.one_shot = true
	elec_sparks.explosiveness = 0.94
	elec_sparks.amount = 18
	elec_sparks.lifetime = 0.50
	var elec_proc := ParticleProcessMaterial.new()
	elec_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	elec_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	elec_proc.emission_sphere_radius = 0.48
	elec_proc.direction = Vector3.UP
	elec_proc.spread = 76.0
	elec_proc.initial_velocity_min = 4.6
	elec_proc.initial_velocity_max = 9.2
	elec_proc.gravity = Vector3(0.0, -7.2, 0.0)
	elec_proc.damping_min = 3.8
	elec_proc.damping_max = 6.2
	elec_proc.scale_min = 0.65
	elec_proc.scale_max = 1.20
	elec_sparks.process_material = elec_proc
	var elec_mesh := BoxMesh.new()
	elec_mesh.size = Vector3(0.030, 0.22, 0.030)
	var elec_mat := StandardMaterial3D.new()
	elec_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	elec_mat.albedo_color = Color(0.42, 0.95, 1.0, 1.0)
	elec_mat.emission_enabled = true
	elec_mat.emission = Color(0.35, 0.92, 1.0, 1.0)
	elec_mat.emission_energy_multiplier = 2.4
	elec_mesh.material = elec_mat
	elec_sparks.draw_pass_1 = elec_mesh
	elec_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(elec_sparks)
	elec_sparks.global_position = ground_pos + Vector3.UP * 0.45
	elec_sparks.reset_physics_interpolation()
	elec_sparks.emitting = true
	var sp_tw: Tween = elec_sparks.create_tween()
	sp_tw.set_ignore_time_scale(true)
	sp_tw.tween_interval(0.72)
	sp_tw.tween_callback(elec_sparks.queue_free)

	var play_dur: float = 1.56
	var tw: Tween = root.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(root):
			return
		var u_exp: float = 1.0 - pow(1.0 - clampf(t / 0.16, 0.0, 1.0), 3.0)
		var cur_s: float = lerpf(0.84, 1.06, u_exp)
		for lyr: Dictionary in layers:
			var mi_l: MeshInstance3D = lyr["mi"] as MeshInstance3D
			var mat_l: ShaderMaterial = lyr["mat"] as ShaderMaterial
			if not is_instance_valid(mi_l):
				continue
			mi_l.scale = Vector3(cur_s, cur_s, cur_s)
			var local_t: float = maxf(0.0, t - float(lyr["delay"]))
			var u: float = clampf(local_t / maxf(0.20, play_dur - float(lyr["delay"])), 0.0, 1.0)
			mat_l.set_shader_parameter("age_seconds", lerpf(0.06, 1.84, u))
			var base_op: float = float(lyr["op"])
			var fade_op: float = base_op * (1.0 if u <= 0.80 else clampf(1.0 - (u - 0.80) / 0.20, 0.0, 1.0))
			mat_l.set_shader_parameter("opacity_scale", fade_op)
	, 0.0, play_dur, play_dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(root):
			root.queue_free()
	)

## - 0.66s~0.94s：驱动 vertical_dissolve 0.0->1.0 配合轻向上位移自底向上燃尽溶解
static func _spawn_resonance_fire_plume_sequence(host: Node, ground_pos: Vector3, ground_cfg: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()

	var cnt: int = clampi(int(ground_cfg.get("plume_plane_count", 5)), 5, 6)
	var target_w: float = clampf(float(ground_cfg.get("plume_width", 3.40)), 3.20, 3.65)
	var target_h: float = clampf(float(ground_cfg.get("plume_height", 3.10)), 2.90, 3.30)
	var exp_dur: float = clampf(float(ground_cfg.get("plume_expand_duration", 0.20)), 0.14, 0.26)
	var hold_dur: float = clampf(float(ground_cfg.get("plume_hold_duration", 0.22)), 0.16, 0.30)
	var dis_dur: float = clampf(float(ground_cfg.get("plume_dissolve_duration", 0.28)), 0.20, 0.38)
	var plume_boost: float = clampf(float(ground_cfg.get("plume_emission_boost", 1.64)), 1.35, 1.72)

	var grounded_origin: Vector3 = ground_pos - Vector3.UP * (target_h * 0.11)
	var root: Node3D = Node3D.new()
	root.name = "ResonanceFirePlumeSequence"
	host.add_child(root)
	root.global_position = grounded_origin
	root.reset_physics_interpolation()

	var base_yaw: float = randf_range(0.0, TAU)
	var mats: Array[ShaderMaterial] = []
	var meshes: Array[MeshInstance3D] = []

	for i: int in range(cnt):
		var mat: ShaderMaterial = _acquire_nb_luma_material(1, _nb_fire_plume_tex, plume_boost, 0.0, 5)
		mat.set_shader_parameter("uv_flip", Vector2(1.0 if (i % 2 == 0) else -1.0, 1.0))
		mat.set_shader_parameter("opacity_scale", 0.98)
		mat.set_shader_parameter("dark_rim_strength", 0.72)
		mat.set_shader_parameter("vertical_dissolve", 0.0)
		mat.set_shader_parameter("intensity_scale", 1.18)
		mats.append(mat)

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _get_bottom_pivot_quad_mesh()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.sorting_offset = 8.0
		var yaw: float = base_yaw + float(i) * (PI / float(cnt))
		var tilt_x: float = deg_to_rad(randf_range(-8.5, 8.5))
		mi.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt_x)
		var rad_off: float = randf_range(0.08, 0.18)
		var local_w_mult: float = randf_range(0.94, 1.06)
		var local_h_mult: float = 1.0 if i == 0 else randf_range(0.90, 1.06)
		# 子面片自身承载全尺寸（宽 3.4m、高 3.1m），root.scale 严格从 Vector3(0.25, 0.15, 0.25) 炸到 Vector3.ONE -> 1.12x
		mi.scale = Vector3(target_w * local_w_mult, target_h * local_h_mult, 1.0)
		mi.position = Vector3(cos(yaw) * rad_off, 0.0, sin(yaw) * rad_off)
		root.add_child(mi)
		meshes.append(mi)

	var core_scale: Vector3 = Vector3(0.25, 0.15, 0.25)
	var peak_scale: Vector3 = Vector3.ONE
	var hold_end_scale: Vector3 = Vector3.ONE * 1.12
	var dissolve_end_scale: Vector3 = Vector3(1.18, 1.20, 1.18)
	root.scale = core_scale

	# 首波炽烈火星随火爆开同步炸出
	_spawn_resonance_fire_embers(host, ground_pos, int(ground_cfg.get("ember_amount", 18)), 0.56)

	var tw: Tween = root.create_tween()
	tw.set_ignore_time_scale(true)

	# 阶段 1（0.24s ~ 0.44s，0.20s）：TRANS_EXPO / EASE_OUT 猛烈冲天绽放
	tw.tween_property(root, "scale", peak_scale, exp_dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	# 阶段 2（0.44s ~ 0.66s，0.22s）：高潮滞空翻涌（缓慢微涨 1.0x->1.12x + 轻微亮度呼吸脉冲 + 补喷上飘火星）
	tw.tween_callback(func() -> void:
		if is_instance_valid(host):
			_spawn_resonance_fire_embers(host, ground_pos + Vector3.UP * 0.25, 12, 0.46)
	)
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(root):
			return
		var swell: float = 1.0 - pow(1.0 - u, 1.45)
		root.scale = peak_scale.lerp(hold_end_scale, swell)
		var breath: float = 1.04 + 0.18 * sin(u * PI * 3.0)
		for m: ShaderMaterial in mats:
			m.set_shader_parameter("intensity_scale", breath)
	, 0.0, 1.0, hold_dur)

	# 阶段 3（0.66s ~ 0.94s，0.28s）：驱动 vertical_dissolve 0.0->1.0 配合向上漂移自然燃尽断裂
	var drift_up: float = 0.36
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(root):
			return
		var ease_u: float = 1.0 - pow(1.0 - u, 1.7)
		root.scale = hold_end_scale.lerp(dissolve_end_scale, ease_u)
		root.global_position = grounded_origin + Vector3.UP * (drift_up * ease_u)
		var fade_i: float = lerpf(1.06, 0.52, u)
		for m: ShaderMaterial in mats:
			m.set_shader_parameter("vertical_dissolve", u)
			m.set_shader_parameter("intensity_scale", fade_i)
	, 0.0, 1.0, dis_dur)

	tw.tween_callback(func() -> void:
		for mi_n: MeshInstance3D in meshes:
			if is_instance_valid(mi_n):
				mi_n.material_override = null
		if is_instance_valid(root):
			root.queue_free()
		for m: ShaderMaterial in mats:
			_release_nb_luma_material(m)
	)

## 2.2s 熔岩冷却地痕 Decal（scorch_fissure_albedo + scorch_fissure_emission，5.8m：前 0.65s 炽亮 + 后 1.55s 冷却暗沉淡出）+ 贴地慢转余电（lightning_target_wrap.png，1.1s）
static func _spawn_resonance_scorch_decal_and_arcs(host: Node, hit_pos: Vector3, hit_normal: Vector3, ground_cfg: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()

	var up_n: Vector3 = hit_normal.normalized() if hit_normal.length_squared() > 0.001 else Vector3.UP
	var ref_fwd: Vector3 = Vector3.FORWARD if absf(up_n.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right_n: Vector3 = ref_fwd.cross(up_n).normalized()
	var fwd_n: Vector3 = up_n.cross(right_n).normalized()
	var align_basis: Basis = Basis(right_n, up_n, fwd_n) * Basis(Vector3.UP, randf_range(0.0, TAU))

	var decal_sz: float = clampf(float(ground_cfg.get("decal_size", 5.80)), 5.4, 6.2)
	var hot_dur: float = clampf(float(ground_cfg.get("decal_hot_duration", 0.65)), 0.45, 0.85)
	var cool_fade_dur: float = clampf(float(ground_cfg.get("decal_cool_fade_duration", 1.55)), 1.10, 1.85)

	var decal_entry: Dictionary = _acquire_scorch_decal_entry(host)
	var decal: Decal = decal_entry.get("decal", null) as Decal
	if is_instance_valid(decal):
		_scorch_decal_seq += 1
		decal_entry["stamp"] = _scorch_decal_seq
		decal_entry["in_use"] = true
		decal.texture_albedo = get_scorch_decal_albedo_texture()
		decal.texture_emission = get_scorch_decal_emission_texture()
		decal.sorting_offset = -10.0
		decal.size = Vector3(decal_sz, 0.42, decal_sz)
		decal.global_transform = Transform3D(align_basis, hit_pos)
		decal.reset_physics_interpolation()
		decal.emission_energy = 2.85
		decal.modulate = Color(1.0, 1.0, 1.0, 0.0)
		decal.visible = true
		var dtw: Tween = decal.create_tween()
		dtw.set_ignore_time_scale(true)
		decal_entry["tween"] = dtw
		# 前 0.65s：极快浮现并维持熔岩裂纹高热炽亮
		dtw.tween_method(func(u: float) -> void:
			if not is_instance_valid(decal):
				return
			decal.modulate.a = 0.96 * smoothstep(0.0, 0.14, u)
			decal.emission_energy = lerpf(2.85, 2.15, u)
		, 0.0, 1.0, hot_dur)
		# 后 1.55s：熔岩裂纹冷却暗沉至熄灭，焦痕本体于后半段自然淡出（总时长严格 2.20s）
		dtw.tween_method(func(u: float) -> void:
			if not is_instance_valid(decal):
				return
			decal.emission_energy = lerpf(2.15, 0.0, pow(u, 0.72))
			decal.modulate.a = 0.96 * (1.0 - smoothstep(0.56, 1.0, u))
		, 0.0, 1.0, cool_fade_dur)
		dtw.tween_callback(func() -> void:
			if is_instance_valid(decal):
				decal.visible = false
			decal_entry["in_use"] = false
			decal_entry["tween"] = null
		)

	# 战后余电：焦痕贴地平面叠一片低调慢转闪烁的 lightning_target_wrap.png（持续 1.1s）
	var wrap_dur: float = clampf(float(ground_cfg.get("residual_wrap_duration", 1.10)), 0.70, 1.40)
	var wrap_sz: float = clampf(float(ground_cfg.get("residual_wrap_size", 4.40)), 3.60, 5.20)
	var wmat: ShaderMaterial = _acquire_nb_luma_material(0, get_nb_lightning_target_wrap_texture(), 2.22, 0.0, 4)
	wmat.set_shader_parameter("edge_fade", 0.06)
	wmat.set_shader_parameter("opacity_scale", 0.64)
	wmat.set_shader_parameter("intensity_scale", 0.85)

	var wmi: MeshInstance3D = MeshInstance3D.new()
	wmi.name = "ResonanceScorchResidualWrap"
	wmi.mesh = _get_unit_quad_mesh()
	wmi.material_override = wmat
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wmi.sorting_offset = 6.0
	host.add_child(wmi)
	var init_ang: float = randf_range(0.0, TAU)
	var flat_b: Basis = Basis(right_n, up_n, fwd_n) * Basis(Vector3.UP, init_ang) * Basis(Vector3.RIGHT, -PI * 0.5)
	wmi.global_transform = Transform3D(flat_b.scaled_local(Vector3(wrap_sz, wrap_sz, 1.0)), hit_pos + up_n * 0.045)
	wmi.reset_physics_interpolation()

	var last_tick: Array[int] = [-1]
	var wtw: Tween = wmi.create_tween()
	wtw.set_ignore_time_scale(true)
	wtw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(wmi):
			return
		var u: float = clampf(elapsed_t / wrap_dur, 0.0, 1.0)
		var cur_b: Basis = Basis(right_n, up_n, fwd_n) * Basis(Vector3.UP, init_ang + elapsed_t * 0.58) * Basis(Vector3.RIGHT, -PI * 0.5)
		wmi.global_transform = Transform3D(cur_b.scaled_local(Vector3(wrap_sz, wrap_sz, 1.0)), hit_pos + up_n * 0.045)
		var tick_i: int = int(floor(elapsed_t / 0.14))
		if tick_i != last_tick[0]:
			last_tick[0] = tick_i
			wmat.set_shader_parameter("uv_flip", Vector2(1.0 if (tick_i % 2 == 0) else -1.0, 1.0 if (tick_i % 3 != 0) else -1.0))
		var pulse: float = 0.55 + 0.45 * absf(sin(elapsed_t * 22.0))
		var fade_env: float = smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.45, 1.0, u))
		wmat.set_shader_parameter("intensity_scale", 0.78 * pulse)
		wmat.set_shader_parameter("opacity_scale", 0.66 * fade_env * (0.65 + 0.35 * pulse))
		wmat.set_shader_parameter("dissolve_progress", smoothstep(0.55, 1.0, u))
	, 0.0, wrap_dur, wrap_dur)
	wtw.tween_callback(func() -> void:
		if is_instance_valid(wmi):
			wmi.material_override = null
			wmi.queue_free()
		_release_nb_luma_material(wmat)
	)

## 共鸣主入口：0.00s~0.58s 雷神式 3 形态大折角双交叉天雷 + 0.24s~0.65s 缠身细电弧 + 0.26s 同步四层地面爆发（不改全局 time_scale）
static func spawn_resonance_burst(resonance_type: StringName, pos: Vector3, parent: Node = null, target_node: Node3D = null) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host: Node = parent
	if not is_instance_valid(host):
		var loop: MainLoop = Engine.get_main_loop()
		if loop is SceneTree:
			var tree: SceneTree = loop as SceneTree
			host = tree.current_scene if tree.current_scene != null else tree.root
	if not is_instance_valid(host):
		return

	if not RESONANCE_PROFILES.has(resonance_type):
		return
	var profile: Dictionary = RESONANCE_PROFILES[resonance_type] as Dictionary
	if not bool(profile.get("implemented", false)):
		return
	ensure_vfx_resources_cached()

	# 共鸣触发瞬间执行「视觉让位（Visual Ducking）」：压暗 4.8m 内常规刀光与残留微粒，留出干净舞台
	var duck_r: float = float(profile.get("duck_radius", 4.8))
	duck_ambient_combat_vfx(pos, duck_r)

	# 冰系 3 组共鸣独立分流（绝不影响下方已定稿的 fire_lightning 管线）
	if resonance_type == &"fire_ice":
		_spawn_resonance_fire_ice_burst(host, pos, target_node, profile)
		return
	elif resonance_type == &"lightning_ice":
		_spawn_resonance_lightning_ice_burst(host, pos, target_node, profile)
		return
	elif resonance_type == &"ink_ice":
		_spawn_resonance_ink_ice_burst(host, pos, target_node, profile)
		return
	elif resonance_type == &"fire_ink":
		_spawn_resonance_fire_ink_burst(host, pos, target_node, profile)
		return
	elif resonance_type == &"lightning_ink":
		_spawn_resonance_lightning_ink_burst(host, pos, target_node, profile)
		return

	var sky_cfg: Dictionary = profile.get("sky_axis", {}) as Dictionary
	var ground_cfg: Dictionary = profile.get("ground_axis", {}) as Dictionary
	var finish_cfg: Dictionary = profile.get("finish_layer", {}) as Dictionary

	# 0.00s 采样唯一精确地面坐标与法线，供全部层次共享对齐
	var ground_hit: Dictionary = _sample_resonance_ground_hit(host, pos)
	var ground_pos: Vector3 = ground_hit["position"] as Vector3
	var ground_nrm: Vector3 = ground_hit["normal"] as Vector3

	var burst_ctrl: Node3D = Node3D.new()
	burst_ctrl.name = "ResonanceThreeBeatDirector"
	host.add_child(burst_ctrl)
	burst_ctrl.global_position = ground_pos
	burst_ctrl.reset_physics_interpolation()

	# ==========================================================================
	# 0.00s ~ 0.10s（引雷预兆）：屏幕暗角微深 + 怪物脚下紧凑定位电光微缩
	# ==========================================================================
	var omen_dur: float = float(sky_cfg.get("omen_duration", 0.10))
	spawn_resonance_contrast_overlay(host, pos + Vector3.UP * 0.95)
	_spawn_thor_omen_ground_lock(host, ground_pos, ground_nrm, omen_dur)

	var main_start_at: float = float(sky_cfg.get("main_start_at", 0.10))
	var wrap_start_at: float = float(sky_cfg.get("target_wrap_start_at", 0.24))
	var impact_at: float = float(sky_cfg.get("main_impact_at", 0.26))

	# 0.26s 主雷狠狠砸地瞬间：严格同步引爆 4 层地面爆发（浓黑底烟、冲天火浪、空气折射+扬尘气浪、2.2s 熔岩地痕与 1.1s 余电）
	var on_impact_cb: Callable = func() -> void:
		if not is_instance_valid(host):
			return
		if FIRE_LIGHTNING_VFX_MODE == &"plan_a_particles":
			# 方案 A：原生 Godot 4 高清 3D 散射碎火浪 + 翻滚水墨烟云 + 3D 火浪裙摆 + 双色密集电火粒子
			_spawn_resonance_plan_a_burst(host, ground_pos, ground_nrm, ground_cfg)
		elif FIRE_LIGHTNING_VFX_MODE == &"eteru_hd":
			# 方案 B：Eteru #506 512px 高清三层立体序列帧 + 少量底烟 + 双色 3D 火星电粒
			var light_smoke_cfg: Dictionary = ground_cfg.duplicate()
			light_smoke_cfg["smoke_count"] = 4
			light_smoke_cfg["smoke_alpha_min"] = 0.36
			light_smoke_cfg["smoke_alpha_max"] = 0.48
			_spawn_resonance_blast_smoke_puffs(host, ground_pos, light_smoke_cfg)
			_spawn_resonance_eteru_506_hd_burst(host, ground_pos, ground_cfg)
		else:
			# 原版定稿：浓黑底烟 + 5 片立体交叉冲天火浪
			_spawn_resonance_blast_smoke_puffs(host, ground_pos, ground_cfg)
			_spawn_resonance_fire_plume_sequence(host, ground_pos, ground_cfg)
		trigger_pooled_flash_light(
			host,
			ground_pos + Vector3.UP * 1.30,
			Color(1.0, 0.44, 0.08),
			float(finish_cfg.get("fire_light_energy", 5.8)),
			float(finish_cfg.get("fire_light_range", 10.5)),
			float(finish_cfg.get("fire_light_duration", 0.66)),
			true,
			Color(1.0, 0.34, 0.05),
			0.34,
			3.4
		)
		# 3. 空气折射震荡 + 贴地微拱扬尘气浪 + 水平火星电粒
		_spawn_resonance_refraction_shockwave(host, ground_pos, ground_nrm, ground_cfg)
		_spawn_resonance_torn_blast_wave(host, ground_pos, ground_nrm, ground_cfg)
		_spawn_resonance_ground_dust_and_sparks(host, ground_pos, ground_cfg)
		# 4. 地面熔岩冷却地痕 Decal + 余电（Eteru HD 自带地面印记，避免双印记重叠仅在非 eteru_hd 模式生成）
		if FIRE_LIGHTNING_VFX_MODE != &"eteru_hd":
			_spawn_resonance_scorch_decal_and_arcs(host, ground_pos, ground_nrm, ground_cfg)

	var timeline: Tween = burst_ctrl.create_tween()
	timeline.set_ignore_time_scale(true)

	# t = 0.10s：居中正交双交叉 3 形态大折角主雷劈落（0.16s 砸地 -> 0.26s 切 thor_bolt_03 引爆 -> 0.26s~0.50s 轮切 -> 0.50s~0.58s 骤灭）
	timeline.tween_interval(main_start_at)
	timeline.tween_callback(func() -> void:
		if is_instance_valid(host):
			_spawn_thor_main_column(host, ground_pos, sky_cfg, finish_cfg, on_impact_cb)
	)

	# t = 0.24s：怪物躯干中央叠加 2 片微倾正交 lightning_target_wrap.png（1.8m，持续 0.41s 至 0.65s）
	timeline.tween_interval(maxf(0.01, wrap_start_at - main_start_at))
	timeline.tween_callback(func() -> void:
		if is_instance_valid(host):
			spawn_thor_target_wrap_arcs(
				host,
				target_node,
				ground_pos,
				float(sky_cfg.get("target_wrap_size", 1.80)),
				float(sky_cfg.get("target_wrap_duration", 0.41))
			)
	)

	# 守候至 1.30s 后回收主导演空节点（各阶段子演出独立生命周期自清理）
	timeline.tween_interval(maxf(0.20, maxf(1.30, impact_at + 0.96) - wrap_start_at))
	timeline.tween_callback(burst_ctrl.queue_free)

# ==============================================================================
# 8. 柔和弧形实时刀光丝带重建（Catmull-Rom 样条细分 + 曲率柔化 + 急折自动分段）
# ==============================================================================

static func _catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)

static func rebuild_smooth_arc_ribbon(ribbon: ImmediateMesh, raw_samples: Array,
		substeps := 8, smooth_passes := 3, break_dot_threshold := 0.08) -> void:
	ribbon.clear_surfaces()
	if raw_samples.size() < 2:
		return

	# 1. 去重过滤（剔除顿帧/停顿导致的重合点，避免样条回弹与尖刺）
	var filtered: Array[Dictionary] = []
	for s in raw_samples:
		var p_in: Vector3 = s[0]
		var p_out: Vector3 = s[1]
		var life: float = float(s[2])
		var max_life: float = maxf(float(s[3]), 0.001)
		var a := clampf(life / max_life, 0.0, 1.0)
		if not filtered.is_empty():
			var prev: Dictionary = filtered[filtered.size() - 1]
			var prev_out: Vector3 = prev["out"]
			if p_out.distance_squared_to(prev_out) < 0.0009:
				# 仅更新最新生命值，不堆积重合点
				prev["alpha"] = maxf(float(prev["alpha"]), a)
				continue
		filtered.append({"in": p_in, "out": p_out, "alpha": a})

	if filtered.size() < 2:
		return

	# 2. 急折返检测与拆分：当剑身突然反向急折（夹角 > ~85°）时，彻底断开为独立柔和弧段，绝不共用尖角顶点
	var segments: Array = []
	var cur_seg: Array[Dictionary] = [filtered[0]]
	for i in range(1, filtered.size()):
		var pt: Dictionary = filtered[i]
		if cur_seg.size() >= 2:
			var p_prev2: Vector3 = cur_seg[cur_seg.size() - 2]["out"]
			var p_prev1: Vector3 = cur_seg[cur_seg.size() - 1]["out"]
			var p_curr: Vector3 = pt["out"]
			var d1 := p_prev1 - p_prev2
			var d2 := p_curr - p_prev1
			if d1.length_squared() > 0.0001 and d2.length_squared() > 0.0001:
				var dot_v := d1.normalized().dot(d2.normalized())
				if dot_v < break_dot_threshold:
					# 仅保留已成型弧段，新弧段直接从转折后的新位置起笔，不共用尖角拐点
					if cur_seg.size() >= 3:
						segments.append(cur_seg)
					cur_seg = [pt]
					continue
		cur_seg.append(pt)
	if cur_seg.size() >= 2:
		segments.append(cur_seg)

	if segments.is_empty():
		return

	# 3. 对每段连续弧线进行多轮 Chaikin/Laplacian 曲率柔化 + 高密度 Catmull-Rom 样条弧面细分 + 按真实弧长映射 UV
	var started_surface := false
	for seg_var in segments:
		var seg: Array = seg_var
		if seg.size() < 2:
			continue

		# 3a. 多轮保端曲率柔化（把所有生硬折角磨圆为自然柔和的大弧线）
		var smoothed: Array[Dictionary] = []
		for item in seg:
			smoothed.append({"in": item["in"], "out": item["out"], "alpha": item["alpha"]})
		if smoothed.size() >= 3:
			for _pass in range(smooth_passes):
				var next_pts: Array[Dictionary] = [smoothed[0]]
				for k in range(1, smoothed.size() - 1):
					var p_prev: Dictionary = smoothed[k - 1]
					var p_cur: Dictionary = smoothed[k]
					var p_next: Dictionary = smoothed[k + 1]
					var avg_in: Vector3 = ((p_prev["in"] as Vector3) + (p_next["in"] as Vector3)) * 0.5
					var avg_out: Vector3 = ((p_prev["out"] as Vector3) + (p_next["out"] as Vector3)) * 0.5
					var s_in: Vector3 = (p_cur["in"] as Vector3).lerp(avg_in, 0.55)
					var s_out: Vector3 = (p_cur["out"] as Vector3).lerp(avg_out, 0.55)
					# 保持与原剑身相近的刀幅宽度，防止柔化后刀带变窄或扭曲
					var orig_len := (p_cur["out"] as Vector3).distance_to(p_cur["in"] as Vector3)
					var new_dir := s_out - s_in
					if new_dir.length_squared() > 0.0001 and orig_len > 0.01:
						var n_dir := new_dir.normalized()
						s_in = s_out - n_dir * orig_len
					next_pts.append({"in": s_in, "out": s_out, "alpha": p_cur["alpha"]})
				next_pts.append(smoothed[smoothed.size() - 1])
				smoothed = next_pts

		# 3b. Catmull-Rom 样条高密度弧形细分
		var dense: Array[Dictionary] = []
		var n := smoothed.size()
		for i in range(n - 1):
			var p0: Dictionary = smoothed[maxi(i - 1, 0)]
			var p1: Dictionary = smoothed[i]
			var p2: Dictionary = smoothed[i + 1]
			var p3: Dictionary = smoothed[mini(i + 2, n - 1)]

			var in0: Vector3 = p0["in"]; var in1: Vector3 = p1["in"]; var in2: Vector3 = p2["in"]; var in3: Vector3 = p3["in"]
			var out0: Vector3 = p0["out"]; var out1: Vector3 = p1["out"]; var out2: Vector3 = p2["out"]; var out3: Vector3 = p3["out"]
			var w1 := out1.distance_to(in1)
			var w2 := out2.distance_to(in2)
			var a1: float = float(p1["alpha"])
			var a2: float = float(p2["alpha"])

			# 弯曲较大处进一步加密细分，保证肉眼绝对顺滑无折线
			var local_steps := substeps
			var v_prev := out1 - out0
			var v_cur := out2 - out1
			if v_prev.length_squared() > 0.0001 and v_cur.length_squared() > 0.0001:
				if v_prev.normalized().dot(v_cur.normalized()) < 0.88:
					local_steps = maxi(substeps + 4, 12)

			for st_i in range(local_steps):
				var t := float(st_i) / float(local_steps)
				var b_pt := _catmull_rom(in0, in1, in2, in3, t)
				var t_pt := _catmull_rom(out0, out1, out2, out3, t)
				var target_w := lerpf(w1, w2, t)
				var span_v := t_pt - b_pt
				if span_v.length_squared() > 0.0001 and target_w > 0.01:
					b_pt = t_pt - span_v.normalized() * target_w
				dense.append({"in": b_pt, "out": t_pt, "alpha": lerpf(a1, a2, t)})

		var last_p: Dictionary = smoothed[n - 1]
		dense.append({"in": last_p["in"], "out": last_p["out"], "alpha": last_p["alpha"]})
		if dense.size() < 2:
			continue

		# 3c. 按真实外刃弧长计算均匀 UV.x，并在头尾做柔和弯月收尖
		var cum_lens: PackedFloat32Array = PackedFloat32Array()
		cum_lens.resize(dense.size())
		cum_lens[0] = 0.0
		var total_len := 0.0
		for k in range(1, dense.size()):
			total_len += (dense[k]["out"] as Vector3).distance_to(dense[k - 1]["out"] as Vector3)
			cum_lens[k] = total_len
		if total_len < 0.03:
			continue

		if not started_surface:
			ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			started_surface = true

		for k in range(1, dense.size()):
			var da: Dictionary = dense[k - 1]
			var db: Dictionary = dense[k]
			var u0 := cum_lens[k - 1] / total_len
			var u1 := cum_lens[k] / total_len

			# 尾部与极前沿微幅向剑尖弧形收束，避免方头切口
			var taper0 := lerpf(0.24, 1.0, smoothstep(0.0, 0.28, u0)) * lerpf(0.55, 1.0, smoothstep(1.0, 0.92, u0))
			var taper1 := lerpf(0.24, 1.0, smoothstep(0.0, 0.28, u1)) * lerpf(0.55, 1.0, smoothstep(1.0, 0.92, u1))
			var a_out: Vector3 = da["out"]
			var a_in: Vector3 = a_out.lerp(da["in"] as Vector3, taper0)
			var b_out: Vector3 = db["out"]
			var b_in: Vector3 = b_out.lerp(db["in"] as Vector3, taper1)

			var c0 := Color(1.0, 1.0, 1.0, float(da["alpha"]))
			var c1 := Color(1.0, 1.0, 1.0, float(db["alpha"]))

			ribbon.surface_set_color(c0); ribbon.surface_set_uv(Vector2(u0, 0.0)); ribbon.surface_add_vertex(a_in)
			ribbon.surface_set_color(c0); ribbon.surface_set_uv(Vector2(u0, 1.0)); ribbon.surface_add_vertex(a_out)
			ribbon.surface_set_color(c1); ribbon.surface_set_uv(Vector2(u1, 1.0)); ribbon.surface_add_vertex(b_out)

			ribbon.surface_set_color(c0); ribbon.surface_set_uv(Vector2(u0, 0.0)); ribbon.surface_add_vertex(a_in)
			ribbon.surface_set_color(c1); ribbon.surface_set_uv(Vector2(u1, 1.0)); ribbon.surface_add_vertex(b_out)
			ribbon.surface_set_color(c1); ribbon.surface_set_uv(Vector2(u1, 0.0)); ribbon.surface_add_vertex(b_in)

	if started_surface:
		ribbon.surface_end()

## 实时火属性双层刀光外焰构建器：在原挥砍平面内将刀幅向外扩展 1.65x~1.85x，供三武器实时技能刀迹复用
static func rebuild_widened_fire_ribbon(outer_ribbon: ImmediateMesh, raw_samples: Array,
		width_scale: float = 1.75, substeps: int = 8, smooth_passes: int = 3, break_dot_threshold: float = 0.08) -> void:
	if raw_samples.size() < 2:
		outer_ribbon.clear_surfaces()
		return
	var mult: float = clampf(width_scale, 1.65, 1.85)
	var extra_ratio: float = mult - 1.0
	var widened: Array = []
	for s_var: Variant in raw_samples:
		var s: Array = s_var as Array
		var p_in: Vector3 = s[0] as Vector3
		var p_out: Vector3 = s[1] as Vector3
		var span_v: Vector3 = p_out - p_in
		var w_in: Vector3 = p_in - span_v * (extra_ratio * 0.32)
		var w_out: Vector3 = p_out + span_v * (extra_ratio * 0.68)
		widened.append([w_in, w_out, s[2], s[3]])
	rebuild_smooth_arc_ribbon(outer_ribbon, widened, substeps, smooth_passes, break_dot_threshold)

# ==============================================================================
# 9. 程序化几何体缓存
# ==============================================================================

static func _get_arc_mesh(arc_deg: float, inner_r: float, outer_r: float) -> ArrayMesh:
	var key := "%d_%d_%d" % [int(round(arc_deg)), int(round(inner_r * 100.0)), int(round(outer_r * 100.0))]
	if _arc_mesh_cache.has(key):
		return _arc_mesh_cache[key] as ArrayMesh
	# 弧形丝带网格（沿 -Z 展开）：
	# UV.x: 0 = 尾端 -> 1 = 刀头前沿
	# UV.y: 0 = 内缘 -> 1 = 外刃刀锋（严格对齐 slash_ribbon.gdshader）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := clampi(int(round(arc_deg / 5.5)), 18, 48)
	var span_rad := deg_to_rad(arc_deg)
	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := lerpf(-span_rad * 0.5, span_rad * 0.5, u0)
		var a1 := lerpf(-span_rad * 0.5, span_rad * 0.5, u1)
		var taper0 := pow(sin(u0 * PI), 0.48)
		var taper1 := pow(sin(u1 * PI), 0.48)

		var r_out0 := outer_r + (outer_r - inner_r) * 0.10 * taper0
		var r_in0 := lerpf(r_out0 - 0.04, inner_r, taper0)
		var r_out1 := outer_r + (outer_r - inner_r) * 0.10 * taper1
		var r_in1 := lerpf(r_out1 - 0.04, inner_r, taper1)

		var d0 := Vector3(sin(a0), 0.0, -cos(a0))
		var d1 := Vector3(sin(a1), 0.0, -cos(a1))

		var p0_in := d0 * r_in0
		var p0_out := d0 * r_out0
		var p1_in := d1 * r_in1
		var p1_out := d1 * r_out1

		var c0 := Color(1.0, 1.0, 1.0, clampf(pow(u0, 0.35), 0.08, 1.0))
		var c1 := Color(1.0, 1.0, 1.0, clampf(pow(u1, 0.35), 0.08, 1.0))

		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_in)
		st.set_color(c0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0_out)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_out)

		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_in)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_out)
		st.set_color(c1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1_in)
	var mesh := st.commit()
	_arc_mesh_cache[key] = mesh
	return mesh

static func _get_cross_beam_mesh() -> ArrayMesh:
	if _cross_beam_mesh != null:
		return _cross_beam_mesh
	# 沿 -Z 方向延伸 1.0m 的正交双薄片穿刺光束，任意视角皆呈现极细锐利剑芒
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 14
	for plane_i in 2:
		for i in range(SEGS):
			var u0 := float(i) / float(SEGS)
			var u1 := float(i + 1) / float(SEGS)
			var z0 := -u0
			var z1 := -u1
			var hw := 0.5
			var off := Vector3(hw, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, hw, 0.0)
			var p00 := Vector3(0.0, 0.0, z0) - off
			var p01 := Vector3(0.0, 0.0, z0) + off
			var p10 := Vector3(0.0, 0.0, z1) - off
			var p11 := Vector3(0.0, 0.0, z1) + off
			var c0 := Color(1.0, 1.0, 1.0, 1.0)
			var c1 := Color(1.0, 1.0, 1.0, 1.0)
			st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_color(c0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p01)
			st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_color(c1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p10)
	_cross_beam_mesh = st.commit()
	return _cross_beam_mesh

static func _get_cone_ring_mesh() -> ArrayMesh:
	if _cone_ring_mesh != null:
		return _cone_ring_mesh
	# 面向 -Z 突进的锥形破风气环网格：中心向 -Z 凸起，外缘向 +Z 后掠，UV 映射与 shockwave_ring.gdshader 完全一致
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RAD_SEGS := 28
	const RING_SEGS := 4
	for r_i in range(RING_SEGS):
		var r0 := float(r_i) / float(RING_SEGS)
		var r1 := float(r_i + 1) / float(RING_SEGS)
		# 中心在 z = -0.35（锥尖朝前 -Z），外缘后掠至 z = +0.65
		var z0 := lerpf(-0.35, 0.65, pow(r0, 1.15))
		var z1 := lerpf(-0.35, 0.65, pow(r1, 1.15))
		for s in range(RAD_SEGS):
			var a0 := (float(s) / float(RAD_SEGS)) * TAU
			var a1 := (float(s + 1) / float(RAD_SEGS)) * TAU
			var c0 := cos(a0)
			var s0 := sin(a0)
			var c1 := cos(a1)
			var s1 := sin(a1)

			var p00 := Vector3(c0 * r0 * 0.5, s0 * r0 * 0.5, z0)
			var p01 := Vector3(c1 * r0 * 0.5, s1 * r0 * 0.5, z0)
			var p10 := Vector3(c0 * r1 * 0.5, s0 * r1 * 0.5, z1)
			var p11 := Vector3(c1 * r1 * 0.5, s1 * r1 * 0.5, z1)

			var uv00 := Vector2(0.5 + c0 * r0 * 0.5, 0.5 + s0 * r0 * 0.5)
			var uv01 := Vector2(0.5 + c1 * r0 * 0.5, 0.5 + s1 * r0 * 0.5)
			var uv10 := Vector2(0.5 + c0 * r1 * 0.5, 0.5 + s0 * r1 * 0.5)
			var uv11 := Vector2(0.5 + c1 * r1 * 0.5, 0.5 + s1 * r1 * 0.5)

			st.set_color(Color.WHITE); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(uv10); st.add_vertex(p10)
			st.set_color(Color.WHITE); st.set_uv(uv11); st.add_vertex(p11)

			st.set_color(Color.WHITE); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(uv01); st.add_vertex(p01)
	_cone_ring_mesh = st.commit()
	return _cone_ring_mesh

static func _get_rock_chunk_mesh() -> ArrayMesh:
	if _rock_chunk_mesh != null:
		return _rock_chunk_mesh
	# 棱角不规则碎岩块
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [
		Vector3(0.0, 0.095, 0.0),
		Vector3(0.082, 0.015, 0.042),
		Vector3(-0.074, 0.025, 0.068),
		Vector3(-0.062, 0.010, -0.076),
		Vector3(0.070, -0.010, -0.058),
		Vector3(0.0, -0.088, 0.0),
	]
	for tri in [
		[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 1],
		[5, 2, 1], [5, 3, 2], [5, 4, 3], [5, 1, 4],
	]:
		st.add_vertex(pts[tri[0]])
		st.add_vertex(pts[tri[1]])
		st.add_vertex(pts[tri[2]])
	st.generate_normals()
	_rock_chunk_mesh = st.commit()
	return _rock_chunk_mesh

static func _get_pillar_mesh() -> ArrayMesh:
	if _pillar_mesh != null:
		return _pillar_mesh
	# 沿 +Y 延展 0..1 的正交双面高空下劈光柱片（UV.x 沿垂直方向 0=顶端 -> 1=落地核心，UV.y 沿宽度 0..1）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 12
	for plane_i in 2:
		for i in range(SEGS):
			var u0 := float(i) / float(SEGS)
			var u1 := float(i + 1) / float(SEGS)
			# y0 从顶部 1.0 劈向底部 0.0，使 UV.x = 1 落在劈地最亮核心处
			var y0 := 1.0 - u0
			var y1 := 1.0 - u1
			var hw0 := lerpf(0.28, 0.54, u0)
			var hw1 := lerpf(0.28, 0.54, u1)
			var off0 := Vector3(hw0, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, hw0)
			var off1 := Vector3(hw1, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, hw1)
			var p00 := Vector3(0.0, y0, 0.0) - off0
			var p01 := Vector3(0.0, y0, 0.0) + off0
			var p10 := Vector3(0.0, y1, 0.0) - off1
			var p11 := Vector3(0.0, y1, 0.0) + off1
			st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p01)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p10)
	_pillar_mesh = st.commit()
	return _pillar_mesh

# ==============================================================================
# 10. 电影级纯火挥砍母版管线（四层组装：3D 流火浪 + Alpha 暗烟底 + 切线/擦地火星 + 扫掠动态光）
# ==============================================================================

static func _ensure_fire_slash_master_resources() -> void:
	if _fire_slash_smoke_mat != null and _fire_slash_ember_mat != null and _fire_slash_smoke_proc != null:
		return

	# 层 2 暗烟材质（shader_role = 1，严格 Alpha blend_mix，采样专属灰度图 fire_slash_smoke.png + 深度软化）
	_fire_slash_smoke_mat = ShaderMaterial.new()
	_fire_slash_smoke_mat.shader = VFX_FIRE_SLASH_WAVE_SHADER
	_fire_slash_smoke_mat.set_shader_parameter("shader_role", 1)
	_fire_slash_smoke_mat.set_shader_parameter("smoke_tex", get_fire_slash_smoke_texture())
	_fire_slash_smoke_mat.set_shader_parameter("erosion_tex", get_fire_slash_erosion_texture())
	_fire_slash_smoke_mat.set_shader_parameter("smoke_dark_color", Color(0.075, 0.062, 0.058))
	_fire_slash_smoke_mat.set_shader_parameter("smoke_warm_color", Color(0.28, 0.125, 0.055))
	_fire_slash_smoke_mat.set_shader_parameter("smoke_opacity", 0.42)
	_fire_slash_smoke_mat.set_shader_parameter("depth_softness", 0.34)
	_fire_slash_smoke_mat.render_priority = 2

	_fire_slash_smoke_quad_mesh = QuadMesh.new()
	_fire_slash_smoke_quad_mesh.size = Vector2(1.28, 1.28)
	_fire_slash_smoke_quad_mesh.material = _fire_slash_smoke_mat

	# 暗烟粒子动力学：低速后上方翻涌、慢旋、渐进放大、平滑淡入淡出
	_fire_slash_smoke_proc = ParticleProcessMaterial.new()
	_fire_slash_smoke_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_fire_slash_smoke_proc.emission_sphere_radius = 0.26
	_fire_slash_smoke_proc.direction = Vector3(0.0, 0.78, 0.62)
	_fire_slash_smoke_proc.spread = 52.0
	_fire_slash_smoke_proc.initial_velocity_min = 0.45
	_fire_slash_smoke_proc.initial_velocity_max = 1.35
	_fire_slash_smoke_proc.gravity = Vector3(0.0, 1.25, 0.0)
	_fire_slash_smoke_proc.damping_min = 1.4
	_fire_slash_smoke_proc.damping_max = 2.8
	_fire_slash_smoke_proc.angular_velocity_min = -34.0
	_fire_slash_smoke_proc.angular_velocity_max = 34.0
	_fire_slash_smoke_proc.angle_min = -180.0
	_fire_slash_smoke_proc.angle_max = 180.0
	_fire_slash_smoke_proc.scale_min = 0.82
	_fire_slash_smoke_proc.scale_max = 1.32
	_fire_slash_smoke_proc.scale_curve = _create_flame_scale_curve(0.68, 1.12, 1.56)
	var smoke_grad: Gradient = Gradient.new()
	smoke_grad.offsets = PackedFloat32Array([0.0, 0.18, 0.58, 1.0])
	smoke_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.92),
		Color(1.0, 1.0, 1.0, 0.76),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var smoke_ramp: GradientTexture1D = GradientTexture1D.new()
	smoke_ramp.gradient = smoke_grad
	_fire_slash_smoke_proc.color_ramp = smoke_ramp

	# 层 3 余烬火星材质（shader_role = 2，椭球软边无方框 + 黑体高频闪烁）
	_fire_slash_ember_mat = ShaderMaterial.new()
	_fire_slash_ember_mat.shader = VFX_FIRE_SLASH_WAVE_SHADER
	_fire_slash_ember_mat.set_shader_parameter("shader_role", 2)
	_fire_slash_ember_mat.set_shader_parameter("blackbody_lut", get_fire_slash_blackbody_lut())
	_fire_slash_ember_mat.render_priority = 5

	# 紧凑正交双交叉拉丝火星网格（沿 +Y 对齐速度方向，360° 任意视角皆饱满可见且软边无方框、无长飞线）
	var est: SurfaceTool = SurfaceTool.new()
	est.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = 0.011
	var hh: float = 0.048
	for plane_i: int in range(2):
		var rx: Vector3 = Vector3(hw, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, hw)
		var uy: Vector3 = Vector3(0.0, hh, 0.0)
		var p_bl: Vector3 = -rx - uy
		var p_br: Vector3 = rx - uy
		var p_tr: Vector3 = rx + uy
		var p_tl: Vector3 = -rx + uy
		est.set_color(Color.WHITE); est.set_uv(Vector2(0.0, 1.0)); est.add_vertex(p_bl)
		est.set_color(Color.WHITE); est.set_uv(Vector2(0.0, 0.0)); est.add_vertex(p_tl)
		est.set_color(Color.WHITE); est.set_uv(Vector2(1.0, 0.0)); est.add_vertex(p_tr)
		est.set_color(Color.WHITE); est.set_uv(Vector2(0.0, 1.0)); est.add_vertex(p_bl)
		est.set_color(Color.WHITE); est.set_uv(Vector2(1.0, 0.0)); est.add_vertex(p_tr)
		est.set_color(Color.WHITE); est.set_uv(Vector2(1.0, 1.0)); est.add_vertex(p_br)
	_fire_slash_ember_quad_mesh = est.commit()
	_fire_slash_ember_quad_mesh.surface_set_material(0, _fire_slash_ember_mat)

	var ember_grad: Gradient = Gradient.new()
	ember_grad.offsets = PackedFloat32Array([0.0, 0.14, 0.68, 1.0])
	ember_grad.colors = PackedColorArray([
		Color(1.0, 0.95, 0.80, 0.98),
		Color(1.0, 0.78, 0.35, 1.00),
		Color(0.95, 0.38, 0.08, 0.86),
		Color(0.45, 0.08, 0.01, 0.00),
	])
	var ember_ramp: GradientTexture1D = GradientTexture1D.new()
	ember_ramp.gradient = ember_grad

	_fire_slash_ember_proc = ParticleProcessMaterial.new()
	_fire_slash_ember_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_fire_slash_ember_proc.emission_sphere_radius = 0.16
	_fire_slash_ember_proc.direction = Vector3(0.0, 0.0, -1.0)
	_fire_slash_ember_proc.spread = 28.0
	_fire_slash_ember_proc.initial_velocity_min = 3.6
	_fire_slash_ember_proc.initial_velocity_max = 7.8
	_fire_slash_ember_proc.gravity = Vector3(0.0, -7.8, 0.0)
	_fire_slash_ember_proc.damping_min = 4.8
	_fire_slash_ember_proc.damping_max = 8.6
	_fire_slash_ember_proc.scale_min = 0.70
	_fire_slash_ember_proc.scale_max = 1.28
	_fire_slash_ember_proc.color_ramp = ember_ramp

	_fire_slash_ground_spark_proc = ParticleProcessMaterial.new()
	_fire_slash_ground_spark_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_fire_slash_ground_spark_proc.emission_box_extents = Vector3(0.18, 0.03, 0.18)
	_fire_slash_ground_spark_proc.direction = Vector3(0.0, 0.42, -0.91)
	_fire_slash_ground_spark_proc.spread = 34.0
	_fire_slash_ground_spark_proc.initial_velocity_min = 4.2
	_fire_slash_ground_spark_proc.initial_velocity_max = 8.4
	_fire_slash_ground_spark_proc.gravity = Vector3(0.0, -13.2, 0.0)
	_fire_slash_ground_spark_proc.damping_min = 5.6
	_fire_slash_ground_spark_proc.damping_max = 9.4
	_fire_slash_ground_spark_proc.scale_min = 0.68
	_fire_slash_ground_spark_proc.scale_max = 1.22
	_fire_slash_ground_spark_proc.color_ramp = ember_ramp

static func _acquire_fire_slash_wave_material(config: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial = _fire_slash_wave_mat_pool.pop_back() if not _fire_slash_wave_mat_pool.is_empty() else ShaderMaterial.new()
	mat.shader = VFX_FIRE_SLASH_WAVE_SHADER
	mat.set_shader_parameter("shader_role", 0)
	mat.set_shader_parameter("flow_tex", get_fire_slash_flow_texture())
	mat.set_shader_parameter("erosion_tex", get_fire_slash_erosion_texture())
	mat.set_shader_parameter("smoke_tex", get_fire_slash_smoke_texture())
	mat.set_shader_parameter("blackbody_lut", get_fire_slash_blackbody_lut())
	mat.set_shader_parameter("flow_tile_u", float(config.get("flow_tile_u", 2.45)))
	mat.set_shader_parameter("erosion_tile_u", float(config.get("erosion_tile_u", 2.90)))
	mat.set_shader_parameter("erosion_tile_v", float(config.get("erosion_tile_v", 1.45)))
	mat.set_shader_parameter("flow_speed_a", float(config.get("flow_speed_a", 2.25)))
	mat.set_shader_parameter("flow_speed_b", float(config.get("flow_speed_b", 3.60)))
	mat.set_shader_parameter("distortion_strength", float(config.get("distortion_strength", 0.115)))
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 48.0))
	mat.set_shader_parameter("sweep_head", 0.06)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("core_hdr", clampf(float(config.get("core_hdr", 1.72)), 1.25, 2.15))
	mat.set_shader_parameter("lead_edge_boost", clampf(float(config.get("lead_edge_boost", 0.36)), 0.10, 0.65))
	mat.set_shader_parameter("depth_softness", clampf(float(config.get("depth_softness", 0.24)), 0.08, 0.60))
	mat.render_priority = int(config.get("render_priority", 4))
	return mat

static func _release_fire_slash_wave_material(mat: ShaderMaterial) -> void:
	if mat != null and _fire_slash_wave_mat_pool.size() < 10:
		_fire_slash_wave_mat_pool.append(mat)

## 构建高分段连续立体 3D Arc Mesh：
## - U (UV.x): 沿挥砍方向弧长 0 -> 1（居中对称锁定在 -Z 正前朝向 [-arc_deg/2, +arc_deg/2]）
## - V (UV.y): 外锋 0 (outer_r) -> 内尾 1 (inner_r)
## - 同一连续网格内由共脊主拱弧面 + 上扬/下沉双斜交火舌立体面组成，共享 V=0 刀锋外缘，俯视/平视皆饱满立体不成细线
static func _get_fire_slash_3d_arc_mesh(arc_deg: float, inner_r: float, outer_r: float,
		sweep_dir_sign: float = -1.0, stereo_thickness: float = 0.34) -> ArrayMesh:
	var dir_key: int = 1 if sweep_dir_sign >= 0.0 else -1
	var key: String = "fsw_%d_%d_%d_%d_%d" % [
		int(round(arc_deg)),
		int(round(inner_r * 100.0)),
		int(round(outer_r * 100.0)),
		dir_key,
		int(round(stereo_thickness * 100.0)),
	]
	if _fire_slash_3d_mesh_cache.has(key):
		return _fire_slash_3d_mesh_cache[key] as ArrayMesh

	var u_segs: int = clampi(int(round(arc_deg / 3.6)), 36, 92)
	const V_RINGS: int = 6
	var span_rad: float = deg_to_rad(arc_deg)
	var start_ang: float = -span_rad * 0.5 if dir_key > 0 else span_rad * 0.5
	var end_ang: float = span_rad * 0.5 if dir_key > 0 else -span_rad * 0.5

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 3 层共脊连续立体曲面：sheet 0 主拱火浪，sheet 1 上翻火冠，sheet 2 下涌火腹（全部锚死同一 V=0 外锋线）
	var sheet_phases: Array[float] = [0.0, 0.37, 0.73]
	var sheet_canted: Array[float] = [0.0, 1.0, 1.0]
	var sheet_weights: Array[float] = [1.0, 0.84, 0.76]

	for s_idx: int in range(3):
		var col_meta: Color = Color(sheet_phases[s_idx], sheet_canted[s_idx], 0.0, sheet_weights[s_idx])
		for ui: int in range(u_segs):
			var u0: float = float(ui) / float(u_segs)
			var u1: float = float(ui + 1) / float(u_segs)
			var a0: float = lerpf(start_ang, end_ang, u0)
			var a1: float = lerpf(start_ang, end_ang, u1)
			var d0: Vector3 = Vector3(sin(a0), 0.0, -cos(a0))
			var d1: Vector3 = Vector3(sin(a1), 0.0, -cos(a1))
			# 两端起止角极轻微向刀锋收束，避免扇区首尾出现几何硬边，同时保持 92% 主弧段满幅厚度
			var end_env0: float = pow(sin(clampf(u0, 0.001, 0.999) * PI), 0.24)
			var end_env1: float = pow(sin(clampf(u1, 0.001, 0.999) * PI), 0.24)

			for vi: int in range(V_RINGS):
				var v0: float = float(vi) / float(V_RINGS)
				var v1: float = float(vi + 1) / float(V_RINGS)

				var p00: Vector3 = _eval_fire_arc_3d_point(d0, u0, v0, inner_r, outer_r, end_env0, stereo_thickness, s_idx)
				var p01: Vector3 = _eval_fire_arc_3d_point(d0, u0, v1, inner_r, outer_r, end_env0, stereo_thickness, s_idx)
				var p10: Vector3 = _eval_fire_arc_3d_point(d1, u1, v0, inner_r, outer_r, end_env1, stereo_thickness, s_idx)
				var p11: Vector3 = _eval_fire_arc_3d_point(d1, u1, v1, inner_r, outer_r, end_env1, stereo_thickness, s_idx)

				st.set_color(col_meta); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
				st.set_color(col_meta); st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
				st.set_color(col_meta); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)

				st.set_color(col_meta); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
				st.set_color(col_meta); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
				st.set_color(col_meta); st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_fire_slash_3d_mesh_cache[key] = mesh
	return mesh

static func _eval_fire_arc_3d_point(radial_dir: Vector3, u: float, v: float, inner_r: float,
		outer_r: float, end_env: float, stereo_h: float, sheet_idx: int) -> Vector3:
	# V = 0 严格锁死在 outer_r（1:1 对齐判定外径），V -> 1 向 inner_r 延展并带三维起伏厚度
	var eff_inner: float = lerpf(outer_r - 0.14, inner_r, end_env)
	var radial_t: float = v
	var y_off: float = 0.0
	if sheet_idx == 0:
		# 主拱火浪：中腹微拱 + 内焰热流微上扬 + 沿弧长柔和起伏
		var arch: float = sin(pow(v, 0.76) * PI) * 0.36
		var lift: float = v * v * 0.32
		var wave: float = sin(u * PI * 5.0 + v * 2.1) * 0.11 * v
		y_off = stereo_h * (arch + lift + wave) * end_env
	elif sheet_idx == 1:
		# 上扬立体火冠：从 V=0 锋脊向内上方斜翻，保证平视/低机位与俯视同样丰满
		radial_t = pow(v, 0.92) * 0.88
		var crown: float = pow(v, 0.80) * 0.94 + cos(u * PI * 6.0 + 0.4) * 0.13 * v
		y_off = stereo_h * crown * end_env
	else:
		# 下涌立体火腹：从 V=0 锋脊向内下方包裹，消除挥砍平面下方单薄感
		radial_t = pow(v, 0.94) * 0.82
		var belly: float = pow(v, 0.84) * 0.66 + sin(u * PI * 4.5 + 1.1) * 0.10 * v
		y_off = -stereo_h * belly * end_env

	var r: float = lerpf(outer_r, eff_inner, radial_t)
	return radial_dir * r + Vector3(0.0, y_off, 0.0)

## 可复用电影级纯火挥砍四层母版入口：
## 1) 主火浪（高分段 3D Arc Mesh + vfx_fire_slash_wave.gdshader）
## 2) 暗烟底（GPUParticles3D Alpha blend_mix 紧贴后上方翻涌托底）
## 3) 余烬火星（GPUParticles3D 沿外缘切线甩出 + 挥砍平面低点擦地火星）
## 4) 动态光（暖橙 OmniLight3D 随弧中段扫过，高频微闪并快速衰减）
static func spawn_cinematic_fire_slash_wave(parent: Node, origin: Vector3, basis: Basis,
		config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_fire_slash_master_resources()

	var arc_deg: float = float(config.get("arc_deg", 300.0))
	var hit_radius: float = maxf(float(config.get("hit_radius", 2.12)), 0.40)
	# 外锋线严格限制在判定外径 1.00x ~ 1.04x（上限 <= +5%，绝不缩水或偏移）
	var outer_mult: float = clampf(float(config.get("outer_expand_ratio", 1.022)), 1.00, 1.045)
	var outer_r: float = hit_radius * outer_mult
	var inner_r: float = clampf(float(config.get("inner_radius", hit_radius * 0.35)), 0.22, outer_r - 0.35)
	var sweep_sign: float = -1.0 if float(config.get("sweep_dir_sign", -1.0)) < 0.0 else 1.0
	var stereo_h: float = clampf(float(config.get("stereo_thickness", 0.35)), 0.20, 0.56)

	var total_dur: float = clampf(float(config.get("duration", 0.48)), 0.24, 1.10)
	var sweep_dur: float = clampf(float(config.get("sweep_duration", total_dur * 0.36)), 0.08, total_dur * 0.60)
	var hold_until: float = clampf(float(config.get("erode_start_time", sweep_dur + 0.045)), sweep_dur, total_dur * 0.72)
	var height_offset: float = float(config.get("height_offset", 1.00))
	var ground_y: float = float(config.get("ground_y", origin.y - height_offset))
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	var anchor_getter_raw: Variant = config.get("anchor_getter", Callable())
	var anchor_getter: Callable = anchor_getter_raw as Callable if anchor_getter_raw is Callable else Callable()

	var root: Node3D = Node3D.new()
	root.name = "CinematicFireSlashWave"
	parent.add_child(root)
	root.global_transform = Transform3D(basis, origin)
	root.reset_physics_interpolation()

	# --- 层 1：高分段连续 3D 主火浪 ---
	var arc_mesh: ArrayMesh = _get_fire_slash_3d_arc_mesh(arc_deg, inner_r, outer_r, sweep_sign, stereo_h)
	var fire_mat: ShaderMaterial = _acquire_fire_slash_wave_material(config)
	var fire_mi: MeshInstance3D = MeshInstance3D.new()
	fire_mi.name = "FireWaveArcMesh"
	fire_mi.mesh = arc_mesh
	fire_mi.material_override = fire_mat
	fire_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fire_mi)
	register_ambient_combat_vfx(root, [fire_mat], false)

	var span_rad: float = deg_to_rad(arc_deg)
	var start_ang: float = -span_rad * 0.5 if sweep_sign > 0.0 else span_rad * 0.5
	var end_ang: float = span_rad * 0.5 if sweep_sign > 0.0 else -span_rad * 0.5

	# --- 层 2：紧贴后上方的 Alpha 暗烟底（GPUParticles3D，world space 随火浪扫掠铺开）---
	var smoke_gp: GPUParticles3D = GPUParticles3D.new()
	smoke_gp.name = "FireSlashDarkSmoke"
	smoke_gp.local_coords = false
	smoke_gp.amount = clampi(int(config.get("smoke_amount", 24)), 14, 36)
	smoke_gp.lifetime = clampf(float(config.get("smoke_lifetime", 0.62)), 0.42, 0.88)
	smoke_gp.one_shot = false
	smoke_gp.explosiveness = 0.16
	smoke_gp.randomness = 0.35
	smoke_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke_gp.process_material = _fire_slash_smoke_proc
	smoke_gp.draw_pass_1 = _fire_slash_smoke_quad_mesh
	var init_dir_local: Vector3 = Vector3(sin(start_ang), 0.0, -cos(start_ang))
	var init_smoke_pos: Vector3 = origin + basis * (init_dir_local * (outer_r * 0.70) + Vector3(0.0, 0.18, 0.0))
	smoke_gp.global_position = init_smoke_pos
	parent.add_child(smoke_gp)
	smoke_gp.reset_physics_interpolation()
	smoke_gp.restart()
	smoke_gp.emitting = true
	register_ambient_combat_vfx(smoke_gp, [], true)

	# --- 层 3A：沿外锋切线甩出的拉丝亮橙余烬火星（GPUParticles3D）---
	var ember_gp: GPUParticles3D = GPUParticles3D.new()
	ember_gp.name = "FireSlashTangentialEmbers"
	ember_gp.local_coords = false
	ember_gp.amount = clampi(int(config.get("ember_amount", 34)), 18, 52)
	ember_gp.lifetime = clampf(float(config.get("ember_lifetime", 0.40)), 0.25, 0.56)
	ember_gp.one_shot = false
	ember_gp.explosiveness = 0.12
	ember_gp.randomness = 0.40
	ember_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ember_gp.process_material = _fire_slash_ember_proc
	ember_gp.draw_pass_1 = _fire_slash_ember_quad_mesh
	ember_gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var init_tan_local: Vector3 = Vector3(cos(start_ang) * sweep_sign, 0.0, sin(start_ang) * sweep_sign).normalized()
	var init_throw_world: Vector3 = (basis * (init_tan_local * 0.84 + init_dir_local * 0.34 + Vector3(0.0, 0.12, 0.0))).normalized()
	var up_ref0: Vector3 = Vector3.UP if absf(init_throw_world.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	ember_gp.global_transform = Transform3D(Basis.looking_at(init_throw_world, up_ref0), origin + basis * (init_dir_local * (outer_r * 0.96)))
	parent.add_child(ember_gp)
	ember_gp.reset_physics_interpolation()
	ember_gp.restart()
	ember_gp.emitting = true
	register_ambient_combat_vfx(ember_gp, [], true)

	# 预计算倾斜挥砍弧面上的最低点，用于刀锋扫过低点时触发短暂擦地火星
	var lowest_u: float = 0.5
	var lowest_world_y: float = 9999.0
	for sample_i: int in range(25):
		var su: float = float(sample_i) / 24.0
		var sa: float = lerpf(start_ang, end_ang, su)
		var spt: Vector3 = origin + basis * (Vector3(sin(sa), 0.0, -cos(sa)) * outer_r)
		if spt.y < lowest_world_y:
			lowest_world_y = spt.y
			lowest_u = su
	var should_scrape_ground: bool = (lowest_world_y - ground_y) <= 0.96
	var scrape_fired: Array[bool] = [false]

	# --- 层 4：随弧中段扫过的暖橙高频微闪动态光（OmniLight3D）---
	var peak_light_energy: float = clampf(float(config.get("light_energy", 3.45)), 1.6, 4.8)
	var light_range: float = clampf(float(config.get("light_range", outer_r * 2.55)), 4.2, 7.2)
	var fire_light: OmniLight3D = OmniLight3D.new()
	fire_light.name = "FireSlashSweepLight"
	fire_light.shadow_enabled = false
	fire_light.light_color = Color(1.0, 0.45, 0.10)
	fire_light.light_energy = peak_light_energy * 0.45
	fire_light.omni_range = light_range
	fire_light.omni_attenuation = 1.22
	fire_light.global_position = origin + basis * (init_dir_local * (outer_r * 0.62) + Vector3(0.0, 0.14, 0.0))
	parent.add_child(fire_light)
	fire_light.reset_physics_interpolation()

	var emitters_stopped: Array[bool] = [false]
	var tw: Tween = root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)

	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(root):
			return
		var cur_origin: Vector3 = origin
		# 在扫出至命中帧期间锁定施法者（或接管分身）水平锚点，确保命中帧与 _query_arc_targets 1:1 同心对齐
		if elapsed_t <= hold_until and anchor_getter.is_valid():
			var dyn_pos_v: Variant = anchor_getter.call()
			if dyn_pos_v is Vector3:
				var dyn_pos: Vector3 = dyn_pos_v as Vector3
				cur_origin = Vector3(dyn_pos.x, dyn_pos.y + height_offset, dyn_pos.z)
				root.global_position = cur_origin

		var active_origin: Vector3 = root.global_position
		var sweep_raw: float = clampf(elapsed_t / maxf(sweep_dur, 0.01), 0.0, 1.0)
		var sweep_eased: float = 1.0 - pow(1.0 - sweep_raw, 2.05)
		var head_val: float = lerpf(0.08, 1.07, sweep_eased)
		var tail_u: float = clampf((elapsed_t - sweep_dur * 0.55) / maxf(total_dur - sweep_dur * 0.55, 0.05), 0.0, 1.0)
		var tail_val: float = lerpf(0.0, 0.34, pow(tail_u, 1.25))
		var diss_val: float = 0.0
		if elapsed_t > hold_until:
			var diss_u: float = clampf((elapsed_t - hold_until) / maxf(total_dur - hold_until, 0.04), 0.0, 1.0)
			diss_val = pow(diss_u, 0.92)

		fire_mat.set_shader_parameter("sweep_head", head_val)
		fire_mat.set_shader_parameter("sweep_tail", tail_val)
		fire_mat.set_shader_parameter("dissolve_progress", diss_val)

		# 推进暗烟发射点（略滞后于火锋并偏后上方）与外锋切线火星发射器
		var track_u: float = clampf(sweep_eased, 0.0, 1.0)
		var cur_ang: float = lerpf(start_ang, end_ang, track_u)
		var cur_radial_local: Vector3 = Vector3(sin(cur_ang), 0.0, -cos(cur_ang))
		var cur_tan_local: Vector3 = Vector3(cos(cur_ang) * sweep_sign, 0.0, sin(cur_ang) * sweep_sign).normalized()

		if is_instance_valid(smoke_gp):
			var smoke_ang: float = lerpf(start_ang, end_ang, clampf(track_u - 0.10, 0.0, 1.0))
			var smoke_rad_l: Vector3 = Vector3(sin(smoke_ang), 0.0, -cos(smoke_ang))
			smoke_gp.global_position = active_origin + basis * (smoke_rad_l * (outer_r * 0.68) + Vector3(0.0, 0.20, 0.0))

		if is_instance_valid(ember_gp):
			var throw_w: Vector3 = (basis * (cur_tan_local * 0.84 + cur_radial_local * 0.34 + Vector3(0.0, 0.12, 0.0))).normalized()
			var up_r: Vector3 = Vector3.UP if absf(throw_w.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
			var ember_pos: Vector3 = active_origin + basis * (cur_radial_local * (outer_r * 0.97))
			ember_gp.global_transform = Transform3D(Basis.looking_at(throw_w, up_r), ember_pos)

		# 刀锋扫过倾斜弧最低点时触发一次短暂擦地弹跳火星
		if should_scrape_ground and not scrape_fired[0] and track_u >= maxf(0.12, lowest_u - 0.06):
			scrape_fired[0] = true
			var low_ang: float = lerpf(start_ang, end_ang, lowest_u)
			var low_rad_l: Vector3 = Vector3(sin(low_ang), 0.0, -cos(low_ang))
			var low_tan_l: Vector3 = Vector3(cos(low_ang) * sweep_sign, 0.0, sin(low_ang) * sweep_sign).normalized()
			var low_world: Vector3 = active_origin + basis * (low_rad_l * (outer_r * 0.92))
			low_world.y = ground_y + 0.05
			var scrape_dir: Vector3 = (basis * (low_tan_l * 0.82 + low_rad_l * 0.24) + Vector3(0.0, 0.42, 0.0)).normalized()
			_spawn_fire_slash_ground_scrape_sparks(parent, low_world, scrape_dir, ignore_ts)

		if not emitters_stopped[0] and elapsed_t >= (sweep_dur + 0.07):
			emitters_stopped[0] = true
			if is_instance_valid(smoke_gp):
				smoke_gp.emitting = false
			if is_instance_valid(ember_gp):
				ember_gp.emitting = false

		# 动态暖橙点光沿当前最亮火腹中段扫掠 + 高频燃烧微闪 + 快速衰减
		if is_instance_valid(fire_light):
			var light_u: float = lerpf(clampf(track_u * 0.82, 0.12, 0.88), 0.52, diss_val * 0.65)
			var light_ang: float = lerpf(start_ang, end_ang, light_u)
			var light_rad_l: Vector3 = Vector3(sin(light_ang), 0.0, -cos(light_ang))
			fire_light.global_position = active_origin + basis * (light_rad_l * (outer_r * 0.60) + Vector3(0.0, 0.14, 0.0))
			var flicker: float = 1.0 + 0.19 * sin(elapsed_t * 71.0) * cos(elapsed_t * 43.0) + 0.09 * sin(elapsed_t * 113.0)
			var rise_env: float = smoothstep(0.0, 0.055, elapsed_t)
			var decay_env: float = pow(clampf(1.0 - diss_val, 0.0, 1.0), 1.65)
			fire_light.light_energy = maxf(0.0, peak_light_energy * rise_env * decay_env * flicker)
	, 0.0, total_dur, total_dur)

	tw.tween_callback(func() -> void:
		if is_instance_valid(smoke_gp):
			smoke_gp.emitting = false
			_schedule_node_free(smoke_gp, smoke_gp.lifetime + 0.12, ignore_ts)
		if is_instance_valid(ember_gp):
			ember_gp.emitting = false
			_schedule_node_free(ember_gp, ember_gp.lifetime + 0.10, ignore_ts)
		if is_instance_valid(fire_light):
			fire_light.queue_free()
		if is_instance_valid(fire_mi):
			fire_mi.material_override = null
		if is_instance_valid(root):
			root.queue_free()
		_release_fire_slash_wave_material(fire_mat)
	)
	return root

static func _spawn_fire_slash_ground_scrape_sparks(parent: Node, at_pos: Vector3, scrape_dir: Vector3,
		ignore_ts: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var sparks: GPUParticles3D = GPUParticles3D.new()
	sparks.name = "FireSlashGroundScrapeSparks"
	sparks.emitting = false
	sparks.amount = 16
	sparks.lifetime = 0.30
	sparks.one_shot = true
	sparks.explosiveness = 0.92
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.process_material = _fire_slash_ground_spark_proc
	sparks.draw_pass_1 = _fire_slash_ember_quad_mesh
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var dir_n: Vector3 = scrape_dir.normalized() if scrape_dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_r: Vector3 = Vector3.UP if absf(dir_n.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	sparks.global_transform = Transform3D(Basis.looking_at(dir_n, up_r), at_pos)
	parent.add_child(sparks)
	sparks.reset_physics_interpolation()
	sparks.restart()
	sparks.emitting = true
	register_ambient_combat_vfx(sparks, [], true)
	_schedule_node_free(sparks, sparks.lifetime + 0.10, ignore_ts)

# ==============================================================================
# 11. 电影级纯雷挥砍管线（严格克隆火弧母版：1:1 同 3D 弧带 + 蓝白雷弧 + 电离气浪 + 金属焊花 + 冷白瞬光）
# ==============================================================================

static func _ensure_lightning_slash_master_resources() -> void:
	if _lightning_slash_weld_mat != null and _lightning_slash_weld_proc != null and _lightning_slash_ground_weld_proc != null:
		return

	# 层 3 高温金属焊花材质（shader_role = 2，细长白金/浅蓝亮丝 + 高频闪烁熄灭）
	_lightning_slash_weld_mat = ShaderMaterial.new()
	_lightning_slash_weld_mat.shader = VFX_LIGHTNING_SLASH_WAVE_SHADER
	_lightning_slash_weld_mat.set_shader_parameter("shader_role", 2)
	_lightning_slash_weld_mat.set_shader_parameter("lightning_lut", get_lightning_slash_lut())
	_lightning_slash_weld_mat.render_priority = 5

	# 细长正交双交叉金属焊花丝网格（沿 +Y 对齐速度方向，锐利丝感、无硬框无飞线）
	var wst: SurfaceTool = SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = 0.0065
	var hh: float = 0.068
	for plane_i: int in range(2):
		var rx: Vector3 = Vector3(hw, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, hw)
		var uy: Vector3 = Vector3(0.0, hh, 0.0)
		var p_bl: Vector3 = -rx - uy
		var p_br: Vector3 = rx - uy
		var p_tr: Vector3 = rx + uy
		var p_tl: Vector3 = -rx + uy
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(0.0, 1.0)); wst.add_vertex(p_bl)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(0.0, 0.0)); wst.add_vertex(p_tl)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(1.0, 0.0)); wst.add_vertex(p_tr)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(0.0, 1.0)); wst.add_vertex(p_bl)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(1.0, 0.0)); wst.add_vertex(p_tr)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(1.0, 1.0)); wst.add_vertex(p_br)
	_lightning_slash_weld_quad_mesh = wst.commit()
	_lightning_slash_weld_quad_mesh.surface_set_material(0, _lightning_slash_weld_mat)

	var weld_grad: Gradient = Gradient.new()
	weld_grad.offsets = PackedFloat32Array([0.0, 0.16, 0.62, 1.0])
	weld_grad.colors = PackedColorArray([
		Color(1.00, 0.99, 0.94, 1.00),
		Color(0.76, 0.93, 1.00, 0.96),
		Color(0.24, 0.68, 1.00, 0.72),
		Color(0.06, 0.34, 0.86, 0.00),
	])
	var weld_ramp: GradientTexture1D = GradientTexture1D.new()
	weld_ramp.gradient = weld_grad

	# 高速切线飞溅金属焊花（高初速 + 重力下坠 + 快速熄灭）
	_lightning_slash_weld_proc = ParticleProcessMaterial.new()
	_lightning_slash_weld_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_lightning_slash_weld_proc.emission_sphere_radius = 0.14
	_lightning_slash_weld_proc.direction = Vector3(0.0, 0.0, -1.0)
	_lightning_slash_weld_proc.spread = 24.0
	_lightning_slash_weld_proc.initial_velocity_min = 5.8
	_lightning_slash_weld_proc.initial_velocity_max = 11.8
	_lightning_slash_weld_proc.gravity = Vector3(0.0, -14.5, 0.0)
	_lightning_slash_weld_proc.damping_min = 3.2
	_lightning_slash_weld_proc.damping_max = 6.4
	_lightning_slash_weld_proc.scale_min = 0.65
	_lightning_slash_weld_proc.scale_max = 1.25
	_lightning_slash_weld_proc.color_ramp = weld_ramp

	# 擦地高速弹跳金属焊花
	_lightning_slash_ground_weld_proc = ParticleProcessMaterial.new()
	_lightning_slash_ground_weld_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_lightning_slash_ground_weld_proc.emission_box_extents = Vector3(0.16, 0.03, 0.16)
	_lightning_slash_ground_weld_proc.direction = Vector3(0.0, 0.45, -0.89)
	_lightning_slash_ground_weld_proc.spread = 32.0
	_lightning_slash_ground_weld_proc.initial_velocity_min = 6.2
	_lightning_slash_ground_weld_proc.initial_velocity_max = 12.2
	_lightning_slash_ground_weld_proc.gravity = Vector3(0.0, -16.8, 0.0)
	_lightning_slash_ground_weld_proc.damping_min = 3.8
	_lightning_slash_ground_weld_proc.damping_max = 7.2
	_lightning_slash_ground_weld_proc.scale_min = 0.62
	_lightning_slash_ground_weld_proc.scale_max = 1.18
	_lightning_slash_ground_weld_proc.color_ramp = weld_ramp

static func _acquire_lightning_slash_wave_material(config: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial = _lightning_slash_wave_mat_pool.pop_back() if not _lightning_slash_wave_mat_pool.is_empty() else ShaderMaterial.new()
	mat.shader = VFX_LIGHTNING_SLASH_WAVE_SHADER
	mat.set_shader_parameter("shader_role", 0)
	mat.set_shader_parameter("arc_tex", get_lightning_slash_arc_texture())
	mat.set_shader_parameter("jitter_noise_tex", get_lightning_slash_jitter_texture())
	mat.set_shader_parameter("lightning_lut", get_lightning_slash_lut())
	mat.set_shader_parameter("flow_tile_u", float(config.get("flow_tile_u", 2.40)))
	mat.set_shader_parameter("jitter_tile_u", float(config.get("jitter_tile_u", 3.80)))
	mat.set_shader_parameter("jitter_tile_v", float(config.get("jitter_tile_v", 2.10)))
	mat.set_shader_parameter("flow_speed_a", float(config.get("flow_speed_a", 4.35)))
	mat.set_shader_parameter("flow_speed_b", float(config.get("flow_speed_b", 6.90)))
	mat.set_shader_parameter("distortion_strength", float(config.get("distortion_strength", 0.072)))
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 48.0))
	mat.set_shader_parameter("sweep_head", 0.06)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("core_hdr", clampf(float(config.get("core_hdr", 1.38)), 1.05, 1.75))
	mat.set_shader_parameter("lead_edge_boost", clampf(float(config.get("lead_edge_boost", 0.18)), 0.06, 0.36))
	mat.set_shader_parameter("depth_softness", clampf(float(config.get("depth_softness", 0.24)), 0.08, 0.60))
	mat.render_priority = int(config.get("render_priority", 4))
	return mat

static func _release_lightning_slash_wave_material(mat: ShaderMaterial) -> void:
	if mat != null and _lightning_slash_wave_mat_pool.size() < 10:
		_lightning_slash_wave_mat_pool.append(mat)

static func _acquire_lightning_slash_ion_material(config: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial = _lightning_slash_ion_mat_pool.pop_back() if not _lightning_slash_ion_mat_pool.is_empty() else ShaderMaterial.new()
	mat.shader = VFX_LIGHTNING_SLASH_WAVE_SHADER
	mat.set_shader_parameter("shader_role", 1)
	mat.set_shader_parameter("jitter_noise_tex", get_lightning_slash_jitter_texture())
	mat.set_shader_parameter("jitter_tile_u", float(config.get("jitter_tile_u", 3.40)))
	mat.set_shader_parameter("flow_speed_a", float(config.get("flow_speed_a", 4.35)))
	mat.set_shader_parameter("flow_speed_b", float(config.get("flow_speed_b", 6.90)))
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 48.0))
	mat.set_shader_parameter("sweep_head", 0.06)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("ion_deep_color", Color(0.03, 0.24, 0.72))
	mat.set_shader_parameter("ion_bright_color", Color(0.24, 0.66, 0.96))
	mat.set_shader_parameter("ion_opacity", clampf(float(config.get("ion_opacity", 0.14)), 0.04, 0.24))
	mat.set_shader_parameter("depth_softness", clampf(float(config.get("depth_softness", 0.26)), 0.08, 0.60))
	mat.render_priority = int(config.get("render_priority", 4)) - 1
	return mat

static func _release_lightning_slash_ion_material(mat: ShaderMaterial) -> void:
	if mat != null and _lightning_slash_ion_mat_pool.size() < 10:
		_lightning_slash_ion_mat_pool.append(mat)

## 电影级纯雷挥砍四层管线（1:1 复用火弧母版 3D 弧带网格与时序）：
## 1) 主雷弧（同高分段 3D Arc Mesh + vfx_lightning_slash_wave.gdshader shader_role=0）
## 2) 电离气浪（同 3D Arc Mesh 极淡冷蓝半透明气浪 shader_role=1，彻底去除黑灰浓烟）
## 3) 金属焊花（GPUParticles3D 高速细长白金/浅蓝亮丝，带重力与快速闪烁熄灭）
## 4) 冷白瞬光（冷蓝白 OmniLight3D，0.06s~0.08s 极速衰减，照亮衣摆/刀身/石板）
static func spawn_cinematic_lightning_slash_wave(parent: Node, origin: Vector3, basis: Basis,
		config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_lightning_slash_master_resources()

	var arc_deg: float = float(config.get("arc_deg", 300.0))
	var hit_radius: float = maxf(float(config.get("hit_radius", 2.12)), 0.40)
	var outer_mult: float = clampf(float(config.get("outer_expand_ratio", 1.022)), 1.00, 1.045)
	var outer_r: float = hit_radius * outer_mult
	var inner_r: float = clampf(float(config.get("inner_radius", hit_radius * 0.35)), 0.22, outer_r - 0.35)
	var sweep_sign: float = -1.0 if float(config.get("sweep_dir_sign", -1.0)) < 0.0 else 1.0
	var stereo_h: float = clampf(float(config.get("stereo_thickness", 0.35)), 0.20, 0.56)

	var total_dur: float = clampf(float(config.get("duration", 0.48)), 0.24, 1.10)
	var sweep_dur: float = clampf(float(config.get("sweep_duration", total_dur * 0.36)), 0.08, total_dur * 0.60)
	var hold_until: float = clampf(float(config.get("erode_start_time", sweep_dur + 0.045)), sweep_dur, total_dur * 0.72)
	var height_offset: float = float(config.get("height_offset", 1.00))
	var ground_y: float = float(config.get("ground_y", origin.y - height_offset))
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	var anchor_getter_raw: Variant = config.get("anchor_getter", Callable())
	var anchor_getter: Callable = anchor_getter_raw as Callable if anchor_getter_raw is Callable else Callable()

	var root: Node3D = Node3D.new()
	root.name = "CinematicLightningSlashWave"
	parent.add_child(root)
	root.global_transform = Transform3D(basis, origin)
	root.reset_physics_interpolation()

	# 1:1 严格复用火弧母版高分段连续立体 3D Arc Mesh（内外径/起止角/居中朝向完全一致）
	var arc_mesh: ArrayMesh = _get_fire_slash_3d_arc_mesh(arc_deg, inner_r, outer_r, sweep_sign, stereo_h)

	# --- 层 2：极淡冷蓝半透明电离气浪（替代黑灰浓烟，撑住大弧面连贯度）---
	var ion_mat: ShaderMaterial = _acquire_lightning_slash_ion_material(config)
	var ion_mi: MeshInstance3D = MeshInstance3D.new()
	ion_mi.name = "LightningIonWaveMesh"
	ion_mi.mesh = arc_mesh
	ion_mi.material_override = ion_mat
	ion_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ion_mi)

	# --- 层 1：高分段连续 3D 主雷弧 ---
	var arc_mat: ShaderMaterial = _acquire_lightning_slash_wave_material(config)
	var arc_mi: MeshInstance3D = MeshInstance3D.new()
	arc_mi.name = "LightningWaveArcMesh"
	arc_mi.mesh = arc_mesh
	arc_mi.material_override = arc_mat
	arc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(arc_mi)
	register_ambient_combat_vfx(root, [arc_mat, ion_mat], false)

	var span_rad: float = deg_to_rad(arc_deg)
	var start_ang: float = -span_rad * 0.5 if sweep_sign > 0.0 else span_rad * 0.5
	var end_ang: float = span_rad * 0.5 if sweep_sign > 0.0 else -span_rad * 0.5
	var init_dir_local: Vector3 = Vector3(sin(start_ang), 0.0, -cos(start_ang))

	# --- 层 3A：沿外锋切线高速飞溅的高温金属焊花（细长白金/浅蓝亮丝）---
	var weld_gp: GPUParticles3D = GPUParticles3D.new()
	weld_gp.name = "LightningSlashWeldSparks"
	weld_gp.local_coords = false
	weld_gp.amount = clampi(int(config.get("weld_spark_amount", 40)), 20, 60)
	weld_gp.lifetime = clampf(float(config.get("weld_spark_lifetime", 0.24)), 0.16, 0.36)
	weld_gp.one_shot = false
	weld_gp.explosiveness = 0.14
	weld_gp.randomness = 0.42
	weld_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	weld_gp.process_material = _lightning_slash_weld_proc
	weld_gp.draw_pass_1 = _lightning_slash_weld_quad_mesh
	weld_gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var init_tan_local: Vector3 = Vector3(cos(start_ang) * sweep_sign, 0.0, sin(start_ang) * sweep_sign).normalized()
	var init_throw_world: Vector3 = (basis * (init_tan_local * 0.86 + init_dir_local * 0.32 + Vector3(0.0, 0.14, 0.0))).normalized()
	var up_ref0: Vector3 = Vector3.UP if absf(init_throw_world.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	weld_gp.global_transform = Transform3D(Basis.looking_at(init_throw_world, up_ref0), origin + basis * (init_dir_local * (outer_r * 0.96)))
	parent.add_child(weld_gp)
	weld_gp.reset_physics_interpolation()
	weld_gp.restart()
	weld_gp.emitting = true
	register_ambient_combat_vfx(weld_gp, [], true)

	# 预计算倾斜挥砍弧面上的最低点，用于刀锋扫过低点时触发短暂擦地金属焊花
	var lowest_u: float = 0.5
	var lowest_world_y: float = 9999.0
	for sample_i: int in range(25):
		var su: float = float(sample_i) / 24.0
		var sa: float = lerpf(start_ang, end_ang, su)
		var spt: Vector3 = origin + basis * (Vector3(sin(sa), 0.0, -cos(sa)) * outer_r)
		if spt.y < lowest_world_y:
			lowest_world_y = spt.y
			lowest_u = su
	var should_scrape_ground: bool = (lowest_world_y - ground_y) <= 0.96
	var scrape_fired: Array[bool] = [false]

	# --- 层 4：短促高亮冷蓝白瞬光（0.06s~0.08s 极速衰减，照亮衣摆/刀身/石板）---
	var peak_light_energy: float = clampf(float(config.get("light_energy", 5.40)), 2.8, 7.2)
	var light_range: float = clampf(float(config.get("light_range", outer_r * 2.70)), 4.6, 7.6)
	var flash_dur: float = clampf(float(config.get("light_flash_duration", 0.072)), 0.06, 0.08)
	var arc_light: OmniLight3D = OmniLight3D.new()
	arc_light.name = "LightningSlashFlashLight"
	arc_light.shadow_enabled = false
	arc_light.light_color = Color(0.68, 0.88, 1.00)
	arc_light.light_energy = peak_light_energy
	arc_light.omni_range = light_range
	arc_light.omni_attenuation = 1.18
	arc_light.global_position = origin + basis * (Vector3(0.0, 0.16, -outer_r * 0.42))
	parent.add_child(arc_light)
	arc_light.reset_physics_interpolation()

	var emitters_stopped: Array[bool] = [false]
	var tw: Tween = root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)

	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(root):
			return
		var cur_origin: Vector3 = origin
		# 在扫出至命中帧期间锁定施法者（或接管分身）水平锚点，确保与 _query_arc_targets 1:1 同心对齐
		if elapsed_t <= hold_until and anchor_getter.is_valid():
			var dyn_pos_v: Variant = anchor_getter.call()
			if dyn_pos_v is Vector3:
				var dyn_pos: Vector3 = dyn_pos_v as Vector3
				cur_origin = Vector3(dyn_pos.x, dyn_pos.y + height_offset, dyn_pos.z)
				root.global_position = cur_origin

		var active_origin: Vector3 = root.global_position
		var sweep_raw: float = clampf(elapsed_t / maxf(sweep_dur, 0.01), 0.0, 1.0)
		var sweep_eased: float = 1.0 - pow(1.0 - sweep_raw, 2.05)
		var head_val: float = lerpf(0.08, 1.07, sweep_eased)
		var tail_u: float = clampf((elapsed_t - sweep_dur * 0.55) / maxf(total_dur - sweep_dur * 0.55, 0.05), 0.0, 1.0)
		var tail_val: float = lerpf(0.0, 0.34, pow(tail_u, 1.25))
		var diss_val: float = 0.0
		if elapsed_t > hold_until:
			var diss_u: float = clampf((elapsed_t - hold_until) / maxf(total_dur - hold_until, 0.04), 0.0, 1.0)
			diss_val = pow(diss_u, 0.90)

		arc_mat.set_shader_parameter("sweep_head", head_val)
		arc_mat.set_shader_parameter("sweep_tail", tail_val)
		arc_mat.set_shader_parameter("dissolve_progress", diss_val)
		ion_mat.set_shader_parameter("sweep_head", head_val)
		ion_mat.set_shader_parameter("sweep_tail", tail_val)
		ion_mat.set_shader_parameter("dissolve_progress", diss_val)

		var track_u: float = clampf(sweep_eased, 0.0, 1.0)
		var cur_ang: float = lerpf(start_ang, end_ang, track_u)
		var cur_radial_local: Vector3 = Vector3(sin(cur_ang), 0.0, -cos(cur_ang))
		var cur_tan_local: Vector3 = Vector3(cos(cur_ang) * sweep_sign, 0.0, sin(cur_ang) * sweep_sign).normalized()

		if is_instance_valid(weld_gp):
			var throw_w: Vector3 = (basis * (cur_tan_local * 0.86 + cur_radial_local * 0.32 + Vector3(0.0, 0.14, 0.0))).normalized()
			var up_r: Vector3 = Vector3.UP if absf(throw_w.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
			var weld_pos: Vector3 = active_origin + basis * (cur_radial_local * (outer_r * 0.97))
			weld_gp.global_transform = Transform3D(Basis.looking_at(throw_w, up_r), weld_pos)

		if should_scrape_ground and not scrape_fired[0] and track_u >= maxf(0.12, lowest_u - 0.06):
			scrape_fired[0] = true
			var low_ang: float = lerpf(start_ang, end_ang, lowest_u)
			var low_rad_l: Vector3 = Vector3(sin(low_ang), 0.0, -cos(low_ang))
			var low_tan_l: Vector3 = Vector3(cos(low_ang) * sweep_sign, 0.0, sin(low_ang) * sweep_sign).normalized()
			var low_world: Vector3 = active_origin + basis * (low_rad_l * (outer_r * 0.92))
			low_world.y = ground_y + 0.05
			var scrape_dir: Vector3 = (basis * (low_tan_l * 0.84 + low_rad_l * 0.24) + Vector3(0.0, 0.45, 0.0)).normalized()
			_spawn_lightning_slash_ground_weld_sparks(parent, low_world, scrape_dir, ignore_ts)

		if not emitters_stopped[0] and elapsed_t >= (sweep_dur + 0.05):
			emitters_stopped[0] = true
			if is_instance_valid(weld_gp):
				weld_gp.emitting = false

		# 冷蓝白瞬光：0.06s~0.08s 极速脉冲衰减后立即归零释放
		if is_instance_valid(arc_light):
			if elapsed_t >= flash_dur:
				arc_light.light_energy = 0.0
				arc_light.visible = false
			else:
				var light_u: float = clampf(track_u * 0.85, 0.10, 0.85)
				var light_ang: float = lerpf(start_ang, end_ang, light_u)
				var light_rad_l: Vector3 = Vector3(sin(light_ang), 0.0, -cos(light_ang))
				arc_light.global_position = active_origin + basis * (light_rad_l * (outer_r * 0.48) + Vector3(0.0, 0.14, 0.0))
				var ft: float = clampf(elapsed_t / flash_dur, 0.0, 1.0)
				var env: float = pow(1.0 - ft, 2.2)
				arc_light.light_energy = maxf(0.0, peak_light_energy * env)
	, 0.0, total_dur, total_dur)

	tw.tween_callback(func() -> void:
		if is_instance_valid(weld_gp):
			weld_gp.emitting = false
			_schedule_node_free(weld_gp, weld_gp.lifetime + 0.08, ignore_ts)
		if is_instance_valid(arc_light):
			arc_light.queue_free()
		if is_instance_valid(arc_mi):
			arc_mi.material_override = null
		if is_instance_valid(ion_mi):
			ion_mi.material_override = null
		if is_instance_valid(root):
			root.queue_free()
		_release_lightning_slash_wave_material(arc_mat)
		_release_lightning_slash_ion_material(ion_mat)
	)
	return root

static func _spawn_lightning_slash_ground_weld_sparks(parent: Node, at_pos: Vector3, scrape_dir: Vector3,
		ignore_ts: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var sparks: GPUParticles3D = GPUParticles3D.new()
	sparks.name = "LightningSlashGroundWeldSparks"
	sparks.emitting = false
	sparks.amount = 18
	sparks.lifetime = 0.22
	sparks.one_shot = true
	sparks.explosiveness = 0.94
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.process_material = _lightning_slash_ground_weld_proc
	sparks.draw_pass_1 = _lightning_slash_weld_quad_mesh
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var dir_n: Vector3 = scrape_dir.normalized() if scrape_dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_r: Vector3 = Vector3.UP if absf(dir_n.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	sparks.global_transform = Transform3D(Basis.looking_at(dir_n, up_r), at_pos)
	parent.add_child(sparks)
	sparks.reset_physics_interpolation()
	sparks.restart()
	sparks.emitting = true
	register_ambient_combat_vfx(sparks, [], true)
	_schedule_node_free(sparks, sparks.lifetime + 0.08, ignore_ts)

# ==============================================================================
# 11B. 极寒碎晶挥砍母版管线（沿用长刀 2 3D 连续弧带架构：极白冰川锋刃 + 晶格折光 + 短暂凝滞 + 硬边脆裂 + 低沉寒雾 + 3D 棱形弹跳冰碴）
# ==============================================================================

static func _get_ice_shard_3d_lit_shader() -> Shader:
	if _ice_shard_3d_lit_shader != null:
		return _ice_shard_3d_lit_shader
	# 真实受光 3D 低面数多面体碎冰着色器（非 unshaded，flat 硬棱面 + 镜面反射 + 半透明 + 随机粗楔形/细长尖晶长宽比）
	var sh: Shader = Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx;

uniform vec3 shadow_color : source_color = vec3(0.204, 0.325, 0.408); // #345368 深冷灰背光面
uniform vec3 mid_color : source_color = vec3(0.604, 0.816, 0.886);    // #9AD0E2 浅冰蓝受光面
uniform vec3 bright_color : source_color = vec3(0.749, 0.910, 0.961); // #BFE8F5 冰川浅灰青
uniform vec3 frost_color : source_color = vec3(0.969, 0.988, 1.000);  // #F7FCFF 霜白高光棱脊

varying float v_life_alpha;
varying float v_facet_tint;
varying vec3 v_world_n;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	// 按粒子实例随机微调长宽比：一半偏向粗楔形硬块，一半偏向细长尖晶
	float id_f = float(INSTANCE_ID) + INSTANCE_CUSTOM.x * 13.7 + INSTANCE_CUSTOM.y * 29.3;
	float r_aspect = hash11(id_f);
	float r_slant = hash11(id_f + 17.13);
	vec3 aspect_scale = (r_aspect < 0.48)
		? vec3(mix(1.10, 1.55, r_slant), mix(0.62, 0.92, r_aspect * 2.0), mix(0.85, 1.35, 1.0 - r_slant))
		: vec3(mix(0.55, 0.88, r_slant), mix(1.15, 1.78, (r_aspect - 0.48) * 1.92), mix(0.55, 0.88, 1.0 - r_slant));
	VERTEX *= aspect_scale;
	v_life_alpha = clamp(COLOR.a, 0.0, 1.0);
	v_facet_tint = clamp(UV.y, 0.0, 1.0);
	v_world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (v_life_alpha < 0.015) {
		discard;
	}
	// 逐面硬切面法线（flat_shaded 立体棱面反差）
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = flat_n;
	vec3 v_dir = normalize(VIEW);
	float ndv = abs(dot(flat_n, v_dir));
	float fresnel = pow(clamp(1.0 - ndv, 0.0, 1.0), 2.2);

	// 结合世界法线高度建立清晰的受光面/背光面基础明暗，再叠加场景真实光照与镜面反射
	vec3 sun_hint = normalize(vec3(0.42, 0.84, 0.34));
	float lit_t = clamp(dot(v_world_n, sun_hint) * 0.5 + 0.5, 0.0, 1.0);
	float facet_step = smoothstep(0.18, 0.82, lit_t * 0.78 + (1.0 - v_facet_tint) * 0.22);

	vec3 base_rgb = mix(shadow_color, mid_color, smoothstep(0.15, 0.62, facet_step));
	base_rgb = mix(base_rgb, bright_color, smoothstep(0.54, 0.88, facet_step));
	base_rgb = mix(base_rgb, frost_color, clamp(fresnel * 0.58 + smoothstep(0.86, 1.0, facet_step) * 0.35, 0.0, 1.0));

	ALBEDO = base_rgb;
	ROUGHNESS = 0.14;
	METALLIC = 0.08;
	SPECULAR = 0.78;
	CLEARCOAT = 0.82;
	CLEARCOAT_ROUGHNESS = 0.09;
	BACKLIGHT = shadow_color * 0.55;
	EMISSION = frost_color * clamp(fresnel * 0.14, 0.0, 0.16);
	ALPHA = clamp(mix(0.82, 0.94, fresnel * 0.55 + facet_step * 0.25) * v_life_alpha, 0.0, 0.94);
}
"""
	_ice_shard_3d_lit_shader = sh
	return _ice_shard_3d_lit_shader

static func _build_sharp_ice_crystal_shard_mesh(scale_mult: float = 1.0) -> ArrayMesh:
	# 程序化尖锐六面棱形双锥冰晶（真实 3D 低面数多面体与逐面硬法线，严禁扁平纯色纸片）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_pt: Vector3 = Vector3(0.006, 0.135, -0.004) * scale_mult
	var bot_pt: Vector3 = Vector3(-0.005, -0.072, 0.005) * scale_mult
	var ring: Array[Vector3] = []
	var radii: Array[float] = [0.040, 0.026, 0.044, 0.029, 0.036, 0.023]
	var y_jit: Array[float] = [0.016, -0.010, 0.018, -0.008, 0.012, -0.014]
	for i: int in range(6):
		var ang: float = (float(i) / 6.0) * TAU + 0.18
		var r: float = radii[i] * scale_mult
		ring.append(Vector3(cos(ang) * r, y_jit[i] * scale_mult, sin(ang) * r))
	for i: int in range(6):
		var p0: Vector3 = ring[i]
		var p1: Vector3 = ring[(i + 1) % 6]
		var u0: float = float(i) / 6.0
		var u1: float = float(i + 1) / 6.0
		# 上棱锥尖锋面（独立硬法线，不平滑插值）
		var n_top: Vector3 = (p1 - top_pt).cross(p0 - top_pt).normalized()
		st.set_normal(n_top); st.set_color(Color.WHITE); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(top_pt)
		st.set_normal(n_top); st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 0.56)); st.add_vertex(p0)
		st.set_normal(n_top); st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 0.56)); st.add_vertex(p1)
		# 下棱锥截断面（独立硬法线，形成清晰暗面）
		var n_bot: Vector3 = (p0 - bot_pt).cross(p1 - bot_pt).normalized()
		st.set_normal(n_bot); st.set_color(Color.WHITE); st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(bot_pt)
		st.set_normal(n_bot); st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 0.62)); st.add_vertex(p1)
		st.set_normal(n_bot); st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 0.62)); st.add_vertex(p0)
	return st.commit()

static func _append_faceted_ice_cone(st: SurfaceTool, base_offset: Vector3, tilt_euler: Vector3,
		height: float, base_r: float, sides: int, phase_r: float) -> void:
	var b_rot: Basis = Basis.from_euler(tilt_euler)
	var tip: Vector3 = base_offset + b_rot * Vector3(0.0, height, 0.0)
	var mid_h: float = height * 0.42
	var base_ring: Array[Vector3] = []
	var mid_ring: Array[Vector3] = []
	for i: int in range(sides):
		var ang: float = (float(i) / float(sides)) * TAU + phase_r
		var r_var: float = 0.82 + 0.34 * absf(sin(float(i) * 2.1 + phase_r))
		var r0: float = base_r * r_var
		var r1: float = base_r * 0.68 * r_var
		base_ring.append(base_offset + b_rot * Vector3(cos(ang) * r0, -0.04, sin(ang) * r0))
		mid_ring.append(base_offset + b_rot * Vector3(cos(ang + 0.14) * r1, mid_h, sin(ang + 0.14) * r1))
	var col: Color = Color(phase_r * 0.15, 0.0, 0.0, 1.0)
	for i: int in range(sides):
		var ni: int = (i + 1) % sides
		var u0: float = float(i) / float(sides)
		var u1: float = float(i + 1) / float(sides)
		var b0: Vector3 = base_ring[i]
		var b1: Vector3 = base_ring[ni]
		var m0: Vector3 = mid_ring[i]
		var m1: Vector3 = mid_ring[ni]
		# 下段六棱柱斜切面
		var n_low: Vector3 = (m0 - b0).cross(b1 - b0).normalized()
		st.set_normal(n_low); st.set_color(col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(b0)
		st.set_normal(n_low); st.set_color(col); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(b1)
		st.set_normal(n_low); st.set_color(col); st.set_uv(Vector2(u1, 0.48)); st.add_vertex(m1)
		st.set_normal(n_low); st.set_color(col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(b0)
		st.set_normal(n_low); st.set_color(col); st.set_uv(Vector2(u1, 0.48)); st.add_vertex(m1)
		st.set_normal(n_low); st.set_color(col); st.set_uv(Vector2(u0, 0.48)); st.add_vertex(m0)
		# 上段尖锐冰棱锥面
		var n_top: Vector3 = (tip - m0).cross(m1 - m0).normalized()
		st.set_normal(n_top); st.set_color(col); st.set_uv(Vector2(u0, 0.48)); st.add_vertex(m0)
		st.set_normal(n_top); st.set_color(col); st.set_uv(Vector2(u1, 0.48)); st.add_vertex(m1)
		st.set_normal(n_top); st.set_color(col); st.set_uv(Vector2((u0 + u1) * 0.5, 1.0)); st.add_vertex(tip)

static func _build_ice_spike_cluster_mesh() -> ArrayMesh:
	# 低面数 3D 尖锐冰刺晶簇（1 根倾斜主棱锥 + 2 根错落副冰棱，真实多面体法线，非方块）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_faceted_ice_cone(st, Vector3(0.0, 0.0, 0.0), Vector3(deg_to_rad(-22.0), 0.12, deg_to_rad(6.0)), 1.00, 0.22, 5, 0.20)
	_append_faceted_ice_cone(st, Vector3(0.14, 0.0, 0.06), Vector3(deg_to_rad(-34.0), 0.95, deg_to_rad(-18.0)), 0.64, 0.15, 5, 1.45)
	_append_faceted_ice_cone(st, Vector3(-0.13, 0.0, 0.08), Vector3(deg_to_rad(-16.0), -1.10, deg_to_rad(24.0)), 0.52, 0.13, 5, 2.70)
	return st.commit()

static func _ensure_ice_slash_master_resources() -> void:
	if _ice_slash_mist_mat != null and _ice_slash_shard_mat != null and _ice_slash_shard_mesh != null and _ice_spike_cluster_mesh != null and _ice_frost_flake_quad_mesh != null:
		return

	# 贴地克制冷霜寒雾材质（shader_role = 1，复用 tex_dark_smoke_wisp_gray.png 重染，去浪花水汽感）
	_ice_slash_mist_mat = ShaderMaterial.new()
	_ice_slash_mist_mat.shader = VFX_ICE_SLASH_WAVE_SHADER
	_ice_slash_mist_mat.set_shader_parameter("shader_role", 1)
	_ice_slash_mist_mat.set_shader_parameter("mist_tex", get_sword_pierce_dark_smoke_texture())
	_ice_slash_mist_mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
	_ice_slash_mist_mat.set_shader_parameter("mist_deep_color", Color(0.749, 0.910, 0.961))
	_ice_slash_mist_mat.set_shader_parameter("mist_bright_color", Color(0.969, 0.988, 1.000))
	_ice_slash_mist_mat.set_shader_parameter("mist_opacity", 0.13)
	_ice_slash_mist_mat.set_shader_parameter("depth_softness", 0.34)
	_ice_slash_mist_mat.render_priority = 2

	_ice_slash_mist_quad_mesh = QuadMesh.new()
	_ice_slash_mist_quad_mesh.size = Vector2(0.62, 0.62)
	_ice_slash_mist_quad_mesh.material = _ice_slash_mist_mat

	# 3D 真实受光多面体碎冰碴材质（非 unshaded，flat 硬棱面 + 霜白高光 + 浅冰蓝受光面 + 深冷灰背光面）
	_ice_slash_shard_mat = ShaderMaterial.new()
	_ice_slash_shard_mat.shader = _get_ice_shard_3d_lit_shader()
	_ice_slash_shard_mat.render_priority = 5

	_ice_slash_shard_mesh = _build_sharp_ice_crystal_shard_mesh(1.0)
	_ice_slash_shard_mesh.surface_set_material(0, _ice_slash_shard_mat)

	# 细小 3D 受光多面体微冰晶（彻底取代 unshaded 纯白平涂菱形/六角广告牌纸片）
	_ice_frost_flake_mat = _ice_slash_shard_mat

	var small_crystal_mesh: ArrayMesh = _build_sharp_ice_crystal_shard_mesh(0.46)
	small_crystal_mesh.surface_set_material(0, _ice_slash_shard_mat)
	_ice_frost_flake_quad_mesh = small_crystal_mesh

	# 3D 固态半透明冰刺晶簇网格
	_ice_spike_cluster_mesh = _build_ice_spike_cluster_mesh()

	var flake_grad: Gradient = Gradient.new()
	flake_grad.offsets = PackedFloat32Array([0.0, 0.12, 0.76, 1.0])
	flake_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.92),
		Color(0.88, 0.95, 0.98, 0.74),
		Color(0.60, 0.82, 0.89, 0.0),
	])
	var flake_ramp: GradientTexture1D = GradientTexture1D.new()
	flake_ramp.gradient = flake_grad

	_ice_frost_flake_proc = ParticleProcessMaterial.new()
	_ice_frost_flake_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_ice_frost_flake_proc.emission_sphere_radius = 0.26
	_ice_frost_flake_proc.direction = Vector3(0.0, 0.30, -0.95).normalized()
	_ice_frost_flake_proc.spread = 82.0
	_ice_frost_flake_proc.initial_velocity_min = 0.95
	_ice_frost_flake_proc.initial_velocity_max = 3.1
	_ice_frost_flake_proc.gravity = Vector3(0.0, -3.4, 0.0)
	_ice_frost_flake_proc.damping_min = 1.4
	_ice_frost_flake_proc.damping_max = 2.8
	_ice_frost_flake_proc.particle_flag_rotate_y = true
	_ice_frost_flake_proc.angle_min = -180.0
	_ice_frost_flake_proc.angle_max = 180.0
	_ice_frost_flake_proc.angular_velocity_min = -280.0
	_ice_frost_flake_proc.angular_velocity_max = 280.0
	_ice_frost_flake_proc.scale_min = 0.65
	_ice_frost_flake_proc.scale_max = 1.35
	_ice_frost_flake_proc.color_ramp = flake_ramp

	var mist_grad: Gradient = Gradient.new()
	mist_grad.offsets = PackedFloat32Array([0.0, 0.20, 0.66, 1.0])
	mist_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.72),
		Color(1.0, 1.0, 1.0, 0.42),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var mist_ramp: GradientTexture1D = GradientTexture1D.new()
	mist_ramp.gradient = mist_grad

	_ice_slash_mist_proc = ParticleProcessMaterial.new()
	_ice_slash_mist_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_ice_slash_mist_proc.emission_sphere_radius = 0.16
	_ice_slash_mist_proc.direction = Vector3(0.0, -0.55, -0.83).normalized()
	_ice_slash_mist_proc.spread = 42.0
	_ice_slash_mist_proc.initial_velocity_min = 0.28
	_ice_slash_mist_proc.initial_velocity_max = 0.85
	_ice_slash_mist_proc.gravity = Vector3(0.0, -0.75, 0.0)
	_ice_slash_mist_proc.damping_min = 1.4
	_ice_slash_mist_proc.damping_max = 2.4
	_ice_slash_mist_proc.angular_velocity_min = -20.0
	_ice_slash_mist_proc.angular_velocity_max = 20.0
	_ice_slash_mist_proc.scale_min = 0.52
	_ice_slash_mist_proc.scale_max = 0.92
	_ice_slash_mist_proc.color_ramp = mist_ramp

	var shard_grad: Gradient = Gradient.new()
	shard_grad.offsets = PackedFloat32Array([0.0, 0.10, 0.76, 1.0])
	shard_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.98),
		Color(0.82, 0.96, 1.0, 0.82),
		Color(0.45, 0.86, 1.0, 0.0),
	])
	var shard_ramp: GradientTexture1D = GradientTexture1D.new()
	shard_ramp.gradient = shard_grad

	# 沿切线甩出并坠落翻滚的 3D 棱形碎冰碴（启用刚体碰撞弹跳）
	_ice_slash_shard_proc = ParticleProcessMaterial.new()
	_ice_slash_shard_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_ice_slash_shard_proc.emission_sphere_radius = 0.18
	_ice_slash_shard_proc.direction = Vector3(0.0, 0.22, -0.97).normalized()
	_ice_slash_shard_proc.spread = 32.0
	_ice_slash_shard_proc.initial_velocity_min = 3.8
	_ice_slash_shard_proc.initial_velocity_max = 8.6
	_ice_slash_shard_proc.gravity = Vector3(0.0, -13.5, 0.0)
	_ice_slash_shard_proc.damping_min = 1.4
	_ice_slash_shard_proc.damping_max = 2.8
	_ice_slash_shard_proc.particle_flag_rotate_y = true
	_ice_slash_shard_proc.angle_min = -180.0
	_ice_slash_shard_proc.angle_max = 180.0
	_ice_slash_shard_proc.angular_velocity_min = -360.0
	_ice_slash_shard_proc.angular_velocity_max = 360.0
	_ice_slash_shard_proc.scale_min = 0.72
	_ice_slash_shard_proc.scale_max = 1.55
	_ice_slash_shard_proc.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	_ice_slash_shard_proc.collision_bounce = 0.48
	_ice_slash_shard_proc.collision_friction = 0.22
	_ice_slash_shard_proc.color_ramp = shard_ramp

	# 贴地弹跳飞溅的 3D 棱形碎冰碴（高弹起弧线 + 翻滚）
	_ice_slash_bounce_shard_proc = ParticleProcessMaterial.new()
	_ice_slash_bounce_shard_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_ice_slash_bounce_shard_proc.emission_box_extents = Vector3(0.28, 0.04, 0.28)
	_ice_slash_bounce_shard_proc.direction = Vector3(0.0, 0.72, -0.69).normalized()
	_ice_slash_bounce_shard_proc.spread = 46.0
	_ice_slash_bounce_shard_proc.initial_velocity_min = 3.4
	_ice_slash_bounce_shard_proc.initial_velocity_max = 7.4
	_ice_slash_bounce_shard_proc.gravity = Vector3(0.0, -13.8, 0.0)
	_ice_slash_bounce_shard_proc.damping_min = 1.2
	_ice_slash_bounce_shard_proc.damping_max = 2.6
	_ice_slash_bounce_shard_proc.particle_flag_rotate_y = true
	_ice_slash_bounce_shard_proc.angle_min = -180.0
	_ice_slash_bounce_shard_proc.angle_max = 180.0
	_ice_slash_bounce_shard_proc.angular_velocity_min = -420.0
	_ice_slash_bounce_shard_proc.angular_velocity_max = 420.0
	_ice_slash_bounce_shard_proc.scale_min = 0.68
	_ice_slash_bounce_shard_proc.scale_max = 1.48
	_ice_slash_bounce_shard_proc.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	_ice_slash_bounce_shard_proc.collision_bounce = 0.52
	_ice_slash_bounce_shard_proc.collision_friction = 0.20
	_ice_slash_bounce_shard_proc.color_ramp = shard_ramp

static func _acquire_ice_slash_wave_material(config: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial = _ice_slash_wave_mat_pool.pop_back() if not _ice_slash_wave_mat_pool.is_empty() else ShaderMaterial.new()
	mat.shader = VFX_ICE_SLASH_WAVE_SHADER
	mat.set_shader_parameter("shader_role", 0)
	mat.set_shader_parameter("ice_arc_tex", get_ice_slash_arc_texture())
	mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
	mat.set_shader_parameter("ice_lut", get_ice_slash_lut())
	mat.set_shader_parameter("flow_tile_u", clampf(float(config.get("flow_tile_u", 1.35)), 1.0, 2.0))
	mat.set_shader_parameter("crystal_tile_u", clampf(float(config.get("crystal_tile_u", 1.45)), 0.9, 2.2))
	mat.set_shader_parameter("crystal_tile_v", float(config.get("crystal_tile_v", 0.88)))
	mat.set_shader_parameter("flow_speed_a", minf(float(config.get("flow_speed_a", 0.025)), 0.05))
	mat.set_shader_parameter("flow_speed_b", minf(float(config.get("flow_speed_b", 0.04)), 0.08))
	mat.set_shader_parameter("refraction_strength", minf(float(config.get("refraction_strength", 0.004)), 0.008))
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 48.0))
	mat.set_shader_parameter("sweep_head", 0.06)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("freeze_glint", 0.0)
	mat.set_shader_parameter("core_hdr", clampf(float(config.get("core_hdr", 1.06)), 1.00, 1.12))
	mat.set_shader_parameter("lead_edge_boost", clampf(float(config.get("lead_edge_boost", 0.14)), 0.04, 0.24))
	mat.set_shader_parameter("depth_softness", clampf(float(config.get("depth_softness", 0.22)), 0.08, 0.60))
	mat.render_priority = int(config.get("render_priority", 4))
	return mat

static func create_ice_spike_material(core_hdr_val: float = 1.14) -> ShaderMaterial:
	_ensure_ice_slash_master_resources()
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = VFX_ICE_SLASH_WAVE_SHADER
	mat.set_shader_parameter("shader_role", 5)
	mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("freeze_glint", 0.0)
	mat.set_shader_parameter("core_hdr", clampf(core_hdr_val, 1.00, 1.24))
	mat.render_priority = 4
	return mat

## 固态青白 3D 尖锐冰刺晶簇（瞬间破土生长 -> 冻结定格 -> 大块多边形剥落脆裂 + 弹跳碎冰碴）
static func spawn_ice_spike_cluster(parent: Node, pos: Vector3, forward_dir: Vector3,
		scale_v: Vector3 = Vector3.ONE, grow_dur: float = 0.075, freeze_hold: float = 0.15,
		shatter_dur: float = 0.26, delay_s: float = 0.0, emit_shards: bool = true) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ice_slash_master_resources()

	var fwd: Vector3 = Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw: float = atan2(-fwd.x, -fwd.z) + randf_range(-0.32, 0.32)
	var pitch: float = deg_to_rad(randf_range(-14.0, 8.0))
	var roll: float = deg_to_rad(randf_range(-16.0, 16.0))
	var base_b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll)

	var root: Node3D = Node3D.new()
	root.name = "IceSpikeCluster"
	_attach_node_at_global_xform(parent, root, Transform3D(base_b, pos))

	var mat: ShaderMaterial = create_ice_spike_material(1.14)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _ice_spike_cluster_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(scale_v.x * 0.25, 0.02, scale_v.z * 0.25)
	mi.visible = (delay_s <= 0.001)
	root.add_child(mi)

	var fade_dur: float = maxf(shatter_dur, 0.55)
	var total_t: float = delay_s + grow_dur + freeze_hold + fade_dur
	var shatter_fired: Array[bool] = [false]
	var tw: Tween = root.create_tween()
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(mi):
			return
		if el < delay_s:
			mi.visible = false
			return
		mi.visible = true
		var lt: float = el - delay_s
		if lt < grow_dur:
			var gu: float = clampf(lt / maxf(grow_dur, 0.01), 0.0, 1.0)
			var ease_g: float = 1.0 - pow(1.0 - gu, 2.8)
			mi.scale = Vector3(
				lerpf(scale_v.x * 0.45, scale_v.x, ease_g),
				lerpf(0.04, scale_v.y, ease_g),
				lerpf(scale_v.z * 0.45, scale_v.z, ease_g)
			)
			mat.set_shader_parameter("dissolve_progress", 0.0)
			mat.set_shader_parameter("spike_fade_alpha", 1.0)
			mat.set_shader_parameter("freeze_glint", ease_g * 0.45)
		elif lt < grow_dur + freeze_hold:
			# 固态冰刺冻结定格期
			var hu: float = clampf((lt - grow_dur) / maxf(freeze_hold, 0.01), 0.0, 1.0)
			mi.scale = scale_v
			mat.set_shader_parameter("dissolve_progress", 0.0)
			mat.set_shader_parameter("spike_fade_alpha", 1.0)
			mat.set_shader_parameter("freeze_glint", 0.25 + 0.40 * sin(hu * PI))
		else:
			if emit_shards and not shatter_fired[0]:
				shatter_fired[0] = true
				_spawn_ice_slash_bounce_shards(root, pos + Vector3.UP * (scale_v.y * 0.42), (fwd * 0.35 + Vector3.UP * 0.90).normalized(), 4, 1.18)
			# 普通缓慢平滑淡出隐藏（关闭噪点溶解）
			var su: float = clampf((lt - grow_dur - freeze_hold) / fade_dur, 0.0, 1.0)
			mat.set_shader_parameter("freeze_glint", 0.0)
			mat.set_shader_parameter("dissolve_progress", 0.0)
			mat.set_shader_parameter("spike_fade_alpha", pow(1.0 - su, 1.35))
	, 0.0, total_t, total_t)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mi):
			mi.visible = false)

	_schedule_node_free(root, maxf(total_t + 0.45, 2.2), false)
	return root

## 纯冰系固态命中反馈（3D 棱形碎冰碴 + 细小片状雪花/霜屑 + 低沉冷白寒雾，彻底消灭细长白线火花）
static func spawn_ice_crystal_hit_impact(parent: Node, pos: Vector3, dir: Vector3,
		scale_f: float = 1.0) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ice_slash_master_resources()

	var fwd: Vector3 = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_r: Vector3 = Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var root: Node3D = Node3D.new()
	root.name = "IceCrystalHitImpact"
	_attach_node_at_global_xform(parent, root, Transform3D(Basis.looking_at(fwd, up_r), pos))

	var sc: float = clampf(scale_f, 0.65, 1.85)
	_spawn_ice_slash_bounce_shards(root, pos, (fwd * 0.55 + Vector3.UP * 0.72).normalized(), clampi(int(round(5.0 * sc)), 3, 10), 1.12)

	var flakes: GPUParticles3D = GPUParticles3D.new()
	flakes.name = "IceHitFrostFlakes"
	flakes.emitting = false
	flakes.local_coords = false
	flakes.amount = clampi(int(round(2.0 * sc)), 1, 4)
	flakes.lifetime = 1.18
	flakes.one_shot = true
	flakes.explosiveness = 0.88
	flakes.randomness = 0.45
	flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flakes.process_material = _ice_frost_flake_proc
	flakes.draw_pass_1 = _ice_frost_flake_quad_mesh
	root.add_child(flakes)
	flakes.restart()
	flakes.emitting = true

	var mist: GPUParticles3D = GPUParticles3D.new()
	mist.name = "IceHitMist"
	mist.emitting = false
	mist.local_coords = false
	mist.amount = clampi(int(round(6.0 * sc)), 4, 12)
	mist.lifetime = 1.22
	mist.one_shot = true
	mist.explosiveness = 0.86
	mist.randomness = 0.40
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.process_material = _ice_slash_mist_proc
	mist.draw_pass_1 = _ice_slash_mist_quad_mesh
	root.add_child(mist)
	mist.restart()
	mist.emitting = true

	var light: OmniLight3D = OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(0.78, 0.92, 0.98)
	light.light_energy = 2.4 * sc
	light.omni_range = 3.8 * sc
	root.add_child(light)
	var ltw: Tween = light.create_tween()
	ltw.tween_property(light, "light_energy", 0.0, 0.22).set_ease(Tween.EASE_OUT)
	ltw.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.visible = false)

	_schedule_node_free(root, 2.0, false)
	return root

static func _release_ice_slash_wave_material(mat: ShaderMaterial) -> void:
	if mat != null and _ice_slash_wave_mat_pool.size() < 12:
		_ice_slash_wave_mat_pool.append(mat)

## 极寒碎晶挥砍母版管线（1:1 对齐火弧母版 3D 弧带与范围）：
## 1) 主冰晶弧（同高分段 3D Arc Mesh + vfx_ice_slash_wave.gdshader shader_role=0，短暂凝滞后硬边块状脆裂）
## 2) 贴近弧尾下沉的极淡冷白/霜青寒雾（GPUParticles3D，1.25s~1.48s 余韵）
## 3) 沿切线甩出并弹跳的 3D 尖锐棱形碎冰碴（GPUParticles3D，1.25s~1.48s 余韵）
## 4) 清冷冰青 OmniLight3D 瞬态打光；外层容器自动销毁统一放宽至 2.0s
static func spawn_cinematic_ice_slash_wave(parent: Node, origin: Vector3, basis: Basis,
		config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ice_slash_master_resources()

	var arc_deg: float = float(config.get("arc_deg", 300.0))
	var hit_radius: float = maxf(float(config.get("hit_radius", 2.12)), 0.40)
	var outer_mult: float = clampf(float(config.get("outer_expand_ratio", 1.024)), 1.00, 1.045)
	var outer_r: float = hit_radius * outer_mult
	var inner_r: float = clampf(float(config.get("inner_radius", hit_radius * 0.34)), 0.22, outer_r - 0.35)
	var sweep_sign: float = -1.0 if float(config.get("sweep_dir_sign", -1.0)) < 0.0 else 1.0
	var stereo_h: float = clampf(float(config.get("stereo_thickness", 0.38)), 0.22, 0.62)

	var total_dur: float = clampf(float(config.get("duration", 0.74)), 0.56, 0.98)
	var sweep_dur: float = clampf(float(config.get("sweep_duration", 0.15)), 0.09, total_dur * 0.40)
	var freeze_hold: float = clampf(float(config.get("freeze_hold", 0.14)), 0.10, 0.20)
	var hold_until: float = clampf(float(config.get("erode_start_time", sweep_dur + freeze_hold)), sweep_dur + 0.08, total_dur * 0.72)
	var spawn_arc_spikes: bool = bool(config.get("spawn_arc_spikes", true))
	var arc_spike_count: int = clampi(int(config.get("spike_count", 6)), 0, 12)
	var arc_spike_scale: float = clampf(float(config.get("spike_scale", 0.76)), 0.35, 1.85)
	var height_offset: float = float(config.get("height_offset", 1.00))
	var ground_y: float = float(config.get("ground_y", origin.y - height_offset))
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	var anchor_getter_raw: Variant = config.get("anchor_getter", Callable())
	var anchor_getter: Callable = anchor_getter_raw as Callable if anchor_getter_raw is Callable else Callable()

	var root: Node3D = Node3D.new()
	root.name = "CinematicIceSlashWave"
	_attach_node_at_global_xform(parent, root, Transform3D(basis, origin))

	var arc_mesh: ArrayMesh = _get_fire_slash_3d_arc_mesh(arc_deg, inner_r, outer_r, sweep_sign, stereo_h)
	var arc_mat: ShaderMaterial = _acquire_ice_slash_wave_material(config)
	var arc_mi: MeshInstance3D = MeshInstance3D.new()
	arc_mi.name = "IceWaveArcMesh"
	arc_mi.mesh = arc_mesh
	arc_mi.material_override = arc_mat
	arc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(arc_mi)
	register_ambient_combat_vfx(root, [arc_mat], false)

	var span_rad: float = deg_to_rad(arc_deg)
	var start_ang: float = -span_rad * 0.5 if sweep_sign > 0.0 else span_rad * 0.5
	var end_ang: float = span_rad * 0.5 if sweep_sign > 0.0 else -span_rad * 0.5
	var init_dir_local: Vector3 = Vector3(sin(start_ang), 0.0, -cos(start_ang))
	var init_tan_local: Vector3 = Vector3(cos(start_ang) * sweep_sign, 0.0, sin(start_ang) * sweep_sign).normalized()

	# 层 2：紧贴地面缓慢扩散的克制冷霜寒雾（压低高度、尺寸与不透明度，不翻涌成拍岸水花）
	var mist_gp: GPUParticles3D = GPUParticles3D.new()
	mist_gp.name = "IceSlashSinkingMist"
	mist_gp.local_coords = false
	mist_gp.amount = clampi(int(round(float(config.get("mist_amount", 14)) * 0.65)), 6, 20)
	mist_gp.lifetime = clampf(float(config.get("mist_lifetime", 1.28)), 1.05, 1.42)
	mist_gp.one_shot = false
	mist_gp.explosiveness = 0.14
	mist_gp.randomness = 0.42
	mist_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist_gp.process_material = _ice_slash_mist_proc
	mist_gp.draw_pass_1 = _ice_slash_mist_quad_mesh
	var mist_init_pos: Vector3 = origin + basis * (init_dir_local * (lerpf(inner_r, outer_r, 0.58)))
	mist_init_pos.y = ground_y + 0.16
	_attach_node_at_global_xform(root, mist_gp, Transform3D(basis, mist_init_pos))
	mist_gp.restart()
	mist_gp.emitting = true
	register_ambient_combat_vfx(mist_gp, [], true)

	# 层 3A：沿外锋切线甩出的 3D 尖锐棱形碎冰碴（1.25s~1.48s 余韵）
	var shard_amt_cfg: int = clampi(int(config.get("shard_amount", 32)), 0, 60)
	var shard_gp: GPUParticles3D = null
	if shard_amt_cfg > 0:
		shard_gp = GPUParticles3D.new()
		shard_gp.name = "IceSlashTangentShards"
		shard_gp.local_coords = false
		shard_gp.amount = shard_amt_cfg
		shard_gp.lifetime = clampf(float(config.get("shard_lifetime", 1.36)), 1.18, 1.52)
		shard_gp.one_shot = false
		shard_gp.explosiveness = 0.18
		shard_gp.randomness = 0.44
		shard_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shard_gp.process_material = _ice_slash_shard_proc
		shard_gp.draw_pass_1 = _ice_slash_shard_mesh
		var init_throw_w: Vector3 = (basis * (init_tan_local * 0.84 + init_dir_local * 0.34 + Vector3(0.0, 0.22, 0.0))).normalized()
		var up_ref0: Vector3 = Vector3.UP if absf(init_throw_w.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
		_attach_node_at_global_xform(root, shard_gp, Transform3D(Basis.looking_at(init_throw_w, up_ref0), origin + basis * (init_dir_local * (outer_r * 0.94))))
		shard_gp.restart()
		shard_gp.emitting = true
		register_ambient_combat_vfx(shard_gp, [], true)

	# 层 3B：细小片状雪花/霜屑粒子（彻底取代细长白线火花）
	var flake_amt_cfg: int = clampi(int(config.get("flake_amount", 22)), 0, 44)
	var flake_gp: GPUParticles3D = null
	if flake_amt_cfg > 0:
		flake_gp = GPUParticles3D.new()
		flake_gp.name = "IceSlashFrostFlakes"
		flake_gp.local_coords = false
		flake_gp.amount = flake_amt_cfg
		flake_gp.lifetime = clampf(float(config.get("flake_lifetime", 1.32)), 1.10, 1.50)
		flake_gp.one_shot = false
		flake_gp.explosiveness = 0.16
		flake_gp.randomness = 0.46
		flake_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flake_gp.process_material = _ice_frost_flake_proc
		flake_gp.draw_pass_1 = _ice_frost_flake_quad_mesh
		_attach_node_at_global_xform(root, flake_gp, Transform3D(basis, origin + basis * (init_dir_local * (outer_r * 0.82))))
		flake_gp.restart()
		flake_gp.emitting = true
		register_ambient_combat_vfx(flake_gp, [], true)

	# 沿主弧外缘瞬时凝结的 3D 固态青白冰棘簇（在扫出至对应角度时破土/破空生长，定格后随冰弧一同剥落碎裂）
	var arc_spike_fired: Array[bool] = []
	for _si: int in range(arc_spike_count):
		arc_spike_fired.append(false)

	# 预计算弧带最低点，用于刀锋扫过时触发贴地弹跳 3D 棱形碎冰碴
	var lowest_u: float = 0.5
	var lowest_world_y: float = 9999.0
	for sample_i: int in range(25):
		var su: float = float(sample_i) / 24.0
		var sa: float = lerpf(start_ang, end_ang, su)
		var spt: Vector3 = origin + basis * (Vector3(sin(sa), 0.0, -cos(sa)) * outer_r)
		if spt.y < lowest_world_y:
			lowest_world_y = spt.y
			lowest_u = su
	var scrape_fired: Array[bool] = [false]
	var shatter_burst_fired: Array[bool] = [false]

	# 层 4：冰川冷银白 OmniLight3D 瞬态打光（低刺眼度、去海水青绿）
	var peak_light_energy: float = clampf(float(config.get("light_energy", 2.4)), 1.4, 3.8)
	var light_range: float = clampf(float(config.get("light_range", outer_r * 2.55)), 4.4, 8.0)
	var arc_light: OmniLight3D = OmniLight3D.new()
	arc_light.name = "IceSlashFlashLight"
	arc_light.shadow_enabled = false
	arc_light.light_color = Color(0.78, 0.92, 0.98)
	arc_light.light_energy = peak_light_energy
	arc_light.omni_range = light_range
	arc_light.omni_attenuation = 1.18
	_attach_node_at_global_xform(root, arc_light, Transform3D(Basis.IDENTITY, origin + basis * Vector3(0.0, 0.14, -outer_r * 0.42)))

	var emitters_stopped: Array[bool] = [false]
	var tw: Tween = root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)

	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(root):
			return
		# 扫出与短暂凝滞期锚定施法者（或分身）水平圆心，保证 1:1 覆盖范围
		if elapsed_t <= hold_until and anchor_getter.is_valid():
			var dyn_pos_v: Variant = anchor_getter.call()
			if dyn_pos_v is Vector3:
				var dyn_pos: Vector3 = dyn_pos_v as Vector3
				root.global_position = Vector3(dyn_pos.x, dyn_pos.y + height_offset, dyn_pos.z)

		var active_origin: Vector3 = root.global_position
		var sweep_raw: float = clampf(elapsed_t / maxf(sweep_dur, 0.01), 0.0, 1.0)
		var sweep_eased: float = 1.0 - pow(1.0 - sweep_raw, 2.2)
		var head_val: float = lerpf(0.08, 1.08, sweep_eased)

		# 凝滞冻结感：扫满后在 [sweep_dur, hold_until] 期间定格弧带并拉高晶格折光闪耀
		var freeze_g: float = 0.0
		if elapsed_t >= sweep_dur * 0.85 and elapsed_t <= hold_until + 0.04:
			var fu: float = clampf((elapsed_t - sweep_dur * 0.85) / maxf(hold_until - sweep_dur * 0.85 + 0.04, 0.02), 0.0, 1.0)
			freeze_g = sin(fu * PI)

		var tail_val: float = 0.0
		var diss_val: float = 0.0
		if elapsed_t > hold_until:
			var diss_u: float = clampf((elapsed_t - hold_until) / maxf(total_dur - hold_until, 0.05), 0.0, 1.0)
			diss_val = pow(diss_u, 0.92)
			tail_val = lerpf(0.0, 0.28, pow(diss_u, 1.15))

		arc_mat.set_shader_parameter("sweep_head", head_val)
		arc_mat.set_shader_parameter("sweep_tail", tail_val)
		arc_mat.set_shader_parameter("dissolve_progress", diss_val)
		arc_mat.set_shader_parameter("freeze_glint", freeze_g)

		var track_u: float = clampf(sweep_eased, 0.0, 1.0)
		var cur_ang: float = lerpf(start_ang, end_ang, track_u)
		var cur_radial_local: Vector3 = Vector3(sin(cur_ang), 0.0, -cos(cur_ang))
		var cur_tan_local: Vector3 = Vector3(cos(cur_ang) * sweep_sign, 0.0, sin(cur_ang) * sweep_sign).normalized()

		if is_instance_valid(mist_gp):
			var mist_pos: Vector3 = active_origin + basis * (cur_radial_local * lerpf(inner_r, outer_r, 0.56))
			mist_pos.y = ground_y + 0.16
			mist_gp.global_position = mist_pos

		if is_instance_valid(shard_gp):
			var throw_w: Vector3 = (basis * (cur_tan_local * 0.84 + cur_radial_local * 0.34 + Vector3(0.0, 0.22, 0.0))).normalized()
			var up_r: Vector3 = Vector3.UP if absf(throw_w.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
			var shard_pos: Vector3 = active_origin + basis * (cur_radial_local * (outer_r * 0.95))
			shard_gp.global_transform = Transform3D(Basis.looking_at(throw_w, up_r), shard_pos)

		if is_instance_valid(flake_gp):
			flake_gp.global_position = active_origin + basis * (cur_radial_local * (outer_r * 0.82))

		# 沿主弧外缘瞬时凝结错落倾斜的 3D 半透明青白冰棘簇
		if spawn_arc_spikes and arc_spike_count > 0:
			for si: int in range(arc_spike_count):
				if arc_spike_fired[si]:
					continue
				var target_u: float = lerpf(0.12, 0.88, float(si) / maxf(float(arc_spike_count - 1), 1.0))
				if track_u >= target_u:
					arc_spike_fired[si] = true
					var s_ang: float = lerpf(start_ang, end_ang, target_u)
					var s_rad_l: Vector3 = Vector3(sin(s_ang), 0.0, -cos(s_ang))
					var s_world: Vector3 = active_origin + basis * (s_rad_l * (outer_r * 0.94))
					# 冰棘扎根地面，随主冰弧定格片刻后一同大块剥落碎裂
					s_world.y = ground_y
					var s_fwd: Vector3 = (basis * s_rad_l)
					s_fwd.y = 0.0
					var rem_hold: float = maxf(hold_until - elapsed_t, 0.08)
					var rem_shatter: float = maxf(total_dur - hold_until, 0.22)
					var size_var: float = arc_spike_scale * randf_range(0.78, 1.24)
					spawn_ice_spike_cluster(parent, s_world, s_fwd, Vector3(size_var, size_var * randf_range(0.88, 1.28), size_var), 0.06, rem_hold, rem_shatter, 0.0, true)

		# 弧带经过低点时触发贴地弹跳 3D 碎冰碴
		var bounce_amt_cfg: int = clampi(int(config.get("bounce_shard_amount", 16)), 0, 32)
		if bounce_amt_cfg > 0 and not scrape_fired[0] and track_u >= maxf(0.16, lowest_u - 0.05):
			scrape_fired[0] = true
			var low_ang: float = lerpf(start_ang, end_ang, lowest_u)
			var low_rad_l: Vector3 = Vector3(sin(low_ang), 0.0, -cos(low_ang))
			var low_tan_l: Vector3 = Vector3(cos(low_ang) * sweep_sign, 0.0, sin(low_ang) * sweep_sign).normalized()
			var low_world: Vector3 = active_origin + basis * (low_rad_l * (outer_r * 0.88))
			low_world.y = ground_y + 0.06
			var bounce_dir: Vector3 = (basis * (low_tan_l * 0.72 + low_rad_l * 0.28) + Vector3(0.0, 0.65, 0.0)).normalized()
			_spawn_ice_slash_bounce_shards(root, low_world, bounce_dir, bounce_amt_cfg, 1.38)

		# 凝滞结束开始脆裂瞬间，在弧中段补一组集中崩碎的 3D 棱形碎冰碴
		var shatter_amt_cfg: int = clampi(int(config.get("shatter_shard_amount", 14)), 0, 28)
		if shatter_amt_cfg > 0 and not shatter_burst_fired[0] and elapsed_t >= hold_until:
			shatter_burst_fired[0] = true
			var mid_ang: float = lerpf(start_ang, end_ang, 0.55)
			var mid_rad: Vector3 = Vector3(sin(mid_ang), 0.0, -cos(mid_ang))
			var mid_world: Vector3 = active_origin + basis * (mid_rad * (outer_r * 0.78))
			_spawn_ice_slash_bounce_shards(root, mid_world, (basis * mid_rad + Vector3(0.0, 0.45, 0.0)).normalized(), shatter_amt_cfg, 1.32)

		if not emitters_stopped[0] and elapsed_t >= (sweep_dur + 0.05):
			emitters_stopped[0] = true
			if is_instance_valid(mist_gp):
				mist_gp.emitting = false
			if is_instance_valid(shard_gp):
				shard_gp.emitting = false
			if is_instance_valid(flake_gp):
				flake_gp.emitting = false

		if is_instance_valid(arc_light):
			var light_u: float = clampf(elapsed_t / maxf(hold_until + 0.14, 0.18), 0.0, 1.0)
			var light_ang: float = lerpf(start_ang, end_ang, clampf(track_u * 0.85, 0.12, 0.85))
			var light_rad_l: Vector3 = Vector3(sin(light_ang), 0.0, -cos(light_ang))
			arc_light.global_position = active_origin + basis * (light_rad_l * (outer_r * 0.50) + Vector3(0.0, 0.14, 0.0))
			var env: float = (1.0 + freeze_g * 0.25) * pow(1.0 - light_u, 1.55)
			arc_light.light_energy = maxf(0.0, peak_light_energy * env)
	, 0.0, total_dur, total_dur)

	tw.tween_callback(func() -> void:
		if is_instance_valid(mist_gp):
			mist_gp.emitting = false
		if is_instance_valid(shard_gp):
			shard_gp.emitting = false
		if is_instance_valid(flake_gp):
			flake_gp.emitting = false
		if is_instance_valid(arc_light):
			arc_light.light_energy = 0.0
			arc_light.visible = false
		if is_instance_valid(arc_mi):
			arc_mi.visible = false
			arc_mi.material_override = null
		_release_ice_slash_wave_material(arc_mat)
	)
	# 外层容器自动销毁统一放宽至 2.0s，确保 1.2s~1.5s 弹跳冰碴与下沉寒雾自然散尽
	_schedule_node_free(root, maxf(float(config.get("container_life", 2.0)), 2.0), ignore_ts)
	return root

static func _spawn_ice_slash_bounce_shards(parent: Node, at_pos: Vector3, bounce_dir: Vector3,
		amount: int = 16, life_s: float = 1.38) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var shards: GPUParticles3D = GPUParticles3D.new()
	shards.name = "IceSlashBounceShards"
	shards.emitting = false
	shards.local_coords = false
	shards.amount = amount
	shards.lifetime = clampf(life_s, 1.20, 1.52)
	shards.one_shot = true
	shards.explosiveness = 0.92
	shards.randomness = 0.45
	shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shards.process_material = _ice_slash_bounce_shard_proc
	shards.draw_pass_1 = _ice_slash_shard_mesh
	var dir_n: Vector3 = bounce_dir.normalized() if bounce_dir.length_squared() > 0.001 else Vector3.UP
	var up_r: Vector3 = Vector3.UP if absf(dir_n.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	_attach_node_at_global_xform(parent, shards, Transform3D(Basis.looking_at(dir_n, up_r), at_pos))
	shards.restart()
	shards.emitting = true
	register_ambient_combat_vfx(shards, [], true)

# ==============================================================================
# 12. 通用元素穿刺载体母版管线（当前启用 &"fire"，后续 &"lightning" 可直接克隆换图）
# 四层组装：
#   1) 3D 穿刺载体（十字交叉纵长光带 + 细长枪锥，U: 剑根 0 -> 枪尖 1，V: 横向 0 -> 1）
#   2) 主火枪 Shader（静态 fire_flow 轮廓 + 双速前喷 pierce_noise 湍流相乘 + 黑体 LUT）
#   3) 定向爆发星芒（3D 十字定向载体，非 Billboard，9 刺节奏分级）
#   4) 剑根至中段 Alpha 暗烟 + 前向拉丝火星 GPUParticles3D + 闪烁暖橙 OmniLight3D（终结附地面瞬时热光）
# ==============================================================================

static func _attach_node_at_global_xform(parent: Node, node: Node3D, target_xform: Transform3D) -> void:
	# 生成前重置并预置精准局部坐标，彻底防止首帧连接世界原点 (0, 0, 0) 的异常飞线
	node.transform = Transform3D.IDENTITY
	if parent is Node3D:
		var p_xform: Transform3D = (parent as Node3D).global_transform
		node.transform = p_xform.affine_inverse() * target_xform
	else:
		node.transform = target_xform
	parent.add_child(node)
	node.global_transform = target_xform
	node.reset_physics_interpolation()

static func _get_element_pierce_carrier_mesh() -> ArrayMesh:
	if _element_pierce_carrier_mesh != null:
		return _element_pierce_carrier_mesh
	# 严格沿 -Z 正前方向延伸 1.0m（z = 0 剑根 U=0 -> z = -1 枪尖 U=1，V = 0..1 对称居中）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# A. 十字交叉纵长光带（水平 + 竖直双正交长带，锁死中心轴高能锐度与外缘撕裂轮廓）
	const RIBBON_SEGS: int = 16
	for plane_i: int in range(2):
		var phase_col: Color = Color(0.0 if plane_i == 0 else 0.37, 0.0, 0.0, 1.0)
		for i: int in range(RIBBON_SEGS):
			var u0: float = float(i) / float(RIBBON_SEGS)
			var u1: float = float(i + 1) / float(RIBBON_SEGS)
			var z0: float = -u0
			var z1: float = -u1
			var hw: float = 0.50
			var off: Vector3 = Vector3(hw, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, hw, 0.0)
			var p00: Vector3 = Vector3(0.0, 0.0, z0) - off
			var p01: Vector3 = Vector3(0.0, 0.0, z0) + off
			var p10: Vector3 = Vector3(0.0, 0.0, z1) - off
			var p11: Vector3 = Vector3(0.0, 0.0, z1) + off
			st.set_color(phase_col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_color(phase_col); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p01)
			st.set_color(phase_col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_color(phase_col); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_color(phase_col); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_color(phase_col); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p10)

	# B. 细长 3D 枪锥（任意视角补足穿刺体积厚度，shader 中以 COLOR.g=1.0 启用视角柔化）
	const CONE_U_SEGS: int = 14
	const CONE_RAD_SEGS: int = 12
	var cone_col: Color = Color(0.71, 1.0, 0.0, 0.78)
	for ui: int in range(CONE_U_SEGS):
		var u0: float = float(ui) / float(CONE_U_SEGS)
		var u1: float = float(ui + 1) / float(CONE_U_SEGS)
		var z0: float = -u0
		var z1: float = -u1
		var r0: float = (0.16 * sin(u0 * PI * 0.85 + 0.22) + 0.03) * (1.0 - pow(u0, 1.45) * 0.94)
		var r1: float = (0.16 * sin(u1 * PI * 0.85 + 0.22) + 0.03) * (1.0 - pow(u1, 1.45) * 0.94)
		for ri: int in range(CONE_RAD_SEGS):
			var a0: float = (float(ri) / float(CONE_RAD_SEGS)) * TAU
			var a1: float = (float(ri + 1) / float(CONE_RAD_SEGS)) * TAU
			var v0: float = 0.50 + 0.16 * sin(a0 * 2.0)
			var v1: float = 0.50 + 0.16 * sin(a1 * 2.0)
			var c00: Vector3 = Vector3(cos(a0) * r0, sin(a0) * r0, z0)
			var c01: Vector3 = Vector3(cos(a1) * r0, sin(a1) * r0, z0)
			var c10: Vector3 = Vector3(cos(a0) * r1, sin(a0) * r1, z1)
			var c11: Vector3 = Vector3(cos(a1) * r1, sin(a1) * r1, z1)
			st.set_color(cone_col); st.set_uv(Vector2(u0, v0)); st.add_vertex(c00)
			st.set_color(cone_col); st.set_uv(Vector2(u0, v1)); st.add_vertex(c01)
			st.set_color(cone_col); st.set_uv(Vector2(u1, v1)); st.add_vertex(c11)
			st.set_color(cone_col); st.set_uv(Vector2(u0, v0)); st.add_vertex(c00)
			st.set_color(cone_col); st.set_uv(Vector2(u1, v1)); st.add_vertex(c11)
			st.set_color(cone_col); st.set_uv(Vector2(u1, v0)); st.add_vertex(c10)

	st.generate_normals()
	_element_pierce_carrier_mesh = st.commit()
	return _element_pierce_carrier_mesh

static func _get_element_pierce_burst_mesh() -> ArrayMesh:
	if _element_pierce_burst_mesh != null:
		return _element_pierce_burst_mesh
	# 定向爆发星芒 3D 十字载体（非 Billboard，星芒核心对齐 z=0，主射束严格沿 -Z 前喷）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for plane_i: int in range(2):
		var col: Color = Color(0.11 if plane_i == 0 else 0.53, 0.0, 0.0, 1.0)
		var off: Vector3 = Vector3(0.50, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.50, 0.0)
		var p_back_0: Vector3 = Vector3(0.0, 0.0, 0.28) - off
		var p_back_1: Vector3 = Vector3(0.0, 0.0, 0.28) + off
		var p_fwd_0: Vector3 = Vector3(0.0, 0.0, -0.72) - off
		var p_fwd_1: Vector3 = Vector3(0.0, 0.0, -0.72) + off
		st.set_color(col); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_back_0)
		st.set_color(col); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_back_1)
		st.set_color(col); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_fwd_1)
		st.set_color(col); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_back_0)
		st.set_color(col); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_fwd_1)
		st.set_color(col); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_fwd_0)
	st.generate_normals()
	_element_pierce_burst_mesh = st.commit()
	return _element_pierce_burst_mesh

static func _get_element_pierce_dual_ring_mesh() -> ArrayMesh:
	if _element_pierce_dual_ring_mesh != null:
		return _element_pierce_dual_ring_mesh
	# 垂直于 -Z 刺击轴的极细双层炽火破空锋线（1:1 对齐原版外径 <= 0.50，厚度缩至极细防甜甜圈感）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ANG_SEGS: int = 32
	const RAD_SEGS: int = 2
	var layers: Array = [
		{"r_in": 0.34, "r_out": 0.42, "z_in": -0.14, "z_out": 0.12, "col": Color(0.13, 0.0, 0.0, 1.0)},
		{"r_in": 0.43, "r_out": 0.50, "z_in": -0.04, "z_out": 0.26, "col": Color(0.61, 1.0, 0.0, 0.85)},
	]
	for layer in layers:
		var r_in: float = float(layer["r_in"])
		var r_out: float = float(layer["r_out"])
		var z_in: float = float(layer["z_in"])
		var z_out: float = float(layer["z_out"])
		var col: Color = layer["col"] as Color
		for ri: int in range(RAD_SEGS):
			var v0: float = float(ri) / float(RAD_SEGS)
			var v1: float = float(ri + 1) / float(RAD_SEGS)
			var r0: float = lerpf(r_in, r_out, v0)
			var r1: float = lerpf(r_in, r_out, v1)
			var z0: float = lerpf(z_in, z_out, pow(v0, 1.15))
			var z1: float = lerpf(z_in, z_out, pow(v1, 1.15))
			for ai: int in range(ANG_SEGS):
				var u0: float = float(ai) / float(ANG_SEGS)
				var u1: float = float(ai + 1) / float(ANG_SEGS)
				var a0: float = u0 * TAU
				var a1: float = u1 * TAU
				var p00: Vector3 = Vector3(cos(a0) * r0, sin(a0) * r0, z0)
				var p01: Vector3 = Vector3(cos(a0) * r1, sin(a0) * r1, z1)
				var p10: Vector3 = Vector3(cos(a1) * r0, sin(a1) * r0, z0)
				var p11: Vector3 = Vector3(cos(a1) * r1, sin(a1) * r1, z1)
				st.set_color(col); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
				st.set_color(col); st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
				st.set_color(col); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
				st.set_color(col); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
				st.set_color(col); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
				st.set_color(col); st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
	st.generate_normals()
	_element_pierce_dual_ring_mesh = st.commit()
	return _element_pierce_dual_ring_mesh

static func _ensure_sword_pierce_fire_master_resources() -> void:
	if _sword_pierce_smoke_mat != null and _sword_pierce_ember_mat != null and _sword_pierce_smoke_proc != null:
		return

	# 暗炭灰浓烟材质（shader_role = 2，Alpha blend_mix、低透、深度软化）
	_sword_pierce_smoke_mat = ShaderMaterial.new()
	_sword_pierce_smoke_mat.shader = VFX_SWORD_PIERCE_FIRE_SHADER
	_sword_pierce_smoke_mat.set_shader_parameter("shader_role", 2)
	_sword_pierce_smoke_mat.set_shader_parameter("smoke_tex", get_sword_pierce_dark_smoke_texture())
	_sword_pierce_smoke_mat.set_shader_parameter("pierce_noise_tex", get_sword_pierce_noise_texture())
	_sword_pierce_smoke_mat.set_shader_parameter("dark_floor", 0.045)
	_sword_pierce_smoke_mat.set_shader_parameter("smoke_dark_color", Color(0.072, 0.060, 0.056))
	_sword_pierce_smoke_mat.set_shader_parameter("smoke_warm_color", Color(0.245, 0.112, 0.052))
	_sword_pierce_smoke_mat.set_shader_parameter("smoke_opacity", 0.30)
	_sword_pierce_smoke_mat.set_shader_parameter("depth_softness", 0.30)
	_sword_pierce_smoke_mat.render_priority = 2

	_sword_pierce_smoke_quad_mesh = QuadMesh.new()
	_sword_pierce_smoke_quad_mesh.size = Vector2(0.88, 0.88)
	_sword_pierce_smoke_quad_mesh.material = _sword_pierce_smoke_mat

	_sword_pierce_smoke_proc = ParticleProcessMaterial.new()
	_sword_pierce_smoke_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_sword_pierce_smoke_proc.emission_box_extents = Vector3(0.14, 0.14, 0.55)
	_sword_pierce_smoke_proc.direction = Vector3(0.0, 0.42, -0.90)
	_sword_pierce_smoke_proc.spread = 32.0
	_sword_pierce_smoke_proc.initial_velocity_min = 0.65
	_sword_pierce_smoke_proc.initial_velocity_max = 1.95
	_sword_pierce_smoke_proc.gravity = Vector3(0.0, 1.15, 0.0)
	_sword_pierce_smoke_proc.damping_min = 1.8
	_sword_pierce_smoke_proc.damping_max = 3.2
	_sword_pierce_smoke_proc.angular_velocity_min = -42.0
	_sword_pierce_smoke_proc.angular_velocity_max = 42.0
	_sword_pierce_smoke_proc.angle_min = -180.0
	_sword_pierce_smoke_proc.angle_max = 180.0
	_sword_pierce_smoke_proc.scale_min = 0.62
	_sword_pierce_smoke_proc.scale_max = 1.12
	_sword_pierce_smoke_proc.scale_curve = _create_flame_scale_curve(0.62, 1.08, 1.48)
	var smoke_grad: Gradient = Gradient.new()
	smoke_grad.offsets = PackedFloat32Array([0.0, 0.16, 0.56, 1.0])
	smoke_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.88),
		Color(1.0, 1.0, 1.0, 0.68),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var smoke_ramp: GradientTexture1D = GradientTexture1D.new()
	smoke_ramp.gradient = smoke_grad
	_sword_pierce_smoke_proc.color_ramp = smoke_ramp

	# 高速前向拉丝亮橙火星材质（shader_role = 3，无硬框 + 黑体闪烁）
	_sword_pierce_ember_mat = ShaderMaterial.new()
	_sword_pierce_ember_mat.shader = VFX_SWORD_PIERCE_FIRE_SHADER
	_sword_pierce_ember_mat.set_shader_parameter("shader_role", 3)
	_sword_pierce_ember_mat.set_shader_parameter("blackbody_lut", get_fire_slash_blackbody_lut())
	_sword_pierce_ember_mat.render_priority = 5

	var est: SurfaceTool = SurfaceTool.new()
	est.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = 0.012
	var hh: float = 0.105
	for plane_i: int in range(2):
		var rx: Vector3 = Vector3(hw, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, hw)
		var uy: Vector3 = Vector3(0.0, hh, 0.0)
		est.set_color(Color.WHITE); est.set_uv(Vector2(0.0, 1.0)); est.add_vertex(-rx - uy)
		est.set_color(Color.WHITE); est.set_uv(Vector2(0.0, 0.0)); est.add_vertex(-rx + uy)
		est.set_color(Color.WHITE); est.set_uv(Vector2(1.0, 0.0)); est.add_vertex(rx + uy)
		est.set_color(Color.WHITE); est.set_uv(Vector2(0.0, 1.0)); est.add_vertex(-rx - uy)
		est.set_color(Color.WHITE); est.set_uv(Vector2(1.0, 0.0)); est.add_vertex(rx + uy)
		est.set_color(Color.WHITE); est.set_uv(Vector2(1.0, 1.0)); est.add_vertex(rx - uy)
	_sword_pierce_ember_mesh = est.commit()
	_sword_pierce_ember_mesh.surface_set_material(0, _sword_pierce_ember_mat)

	var ember_grad: Gradient = Gradient.new()
	ember_grad.offsets = PackedFloat32Array([0.0, 0.16, 0.66, 1.0])
	ember_grad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.80, 1.00),
		Color(1.0, 0.78, 0.34, 1.00),
		Color(0.96, 0.36, 0.06, 0.88),
		Color(0.45, 0.08, 0.01, 0.00),
	])
	var ember_ramp: GradientTexture1D = GradientTexture1D.new()
	ember_ramp.gradient = ember_grad

	_sword_pierce_ember_proc = ParticleProcessMaterial.new()
	_sword_pierce_ember_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_sword_pierce_ember_proc.emission_box_extents = Vector3(0.11, 0.11, 0.45)
	_sword_pierce_ember_proc.direction = Vector3(0.0, 0.0, -1.0)
	_sword_pierce_ember_proc.spread = 32.0
	_sword_pierce_ember_proc.initial_velocity_min = 6.8
	_sword_pierce_ember_proc.initial_velocity_max = 15.5
	_sword_pierce_ember_proc.gravity = Vector3(0.0, -5.2, 0.0)
	_sword_pierce_ember_proc.damping_min = 3.4
	_sword_pierce_ember_proc.damping_max = 6.4
	_sword_pierce_ember_proc.scale_min = 0.72
	_sword_pierce_ember_proc.scale_max = 1.38
	_sword_pierce_ember_proc.color_ramp = ember_ramp

	_sword_pierce_finisher_ember_proc = _sword_pierce_ember_proc.duplicate() as ParticleProcessMaterial
	_sword_pierce_finisher_ember_proc.emission_box_extents = Vector3(0.18, 0.18, 0.65)
	_sword_pierce_finisher_ember_proc.spread = 28.0
	_sword_pierce_finisher_ember_proc.initial_velocity_min = 10.5
	_sword_pierce_finisher_ember_proc.initial_velocity_max = 22.0
	_sword_pierce_finisher_ember_proc.scale_min = 0.90
	_sword_pierce_finisher_ember_proc.scale_max = 1.65

	# 环周向四周放射飞溅的高速拉丝火针（对齐并强化原版四周银星短针芒）
	_sword_pierce_radial_needle_proc = ParticleProcessMaterial.new()
	_sword_pierce_radial_needle_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_sword_pierce_radial_needle_proc.emission_sphere_radius = 0.18
	_sword_pierce_radial_needle_proc.direction = Vector3(0.0, 0.0, -1.0)
	_sword_pierce_radial_needle_proc.spread = 68.0
	_sword_pierce_radial_needle_proc.initial_velocity_min = 6.2
	_sword_pierce_radial_needle_proc.initial_velocity_max = 14.5
	_sword_pierce_radial_needle_proc.gravity = Vector3(0.0, -4.8, 0.0)
	_sword_pierce_radial_needle_proc.damping_min = 3.2
	_sword_pierce_radial_needle_proc.damping_max = 6.0
	_sword_pierce_radial_needle_proc.scale_min = 0.78
	_sword_pierce_radial_needle_proc.scale_max = 1.45
	_sword_pierce_radial_needle_proc.color_ramp = ember_ramp

	_sword_pierce_finisher_radial_proc = _sword_pierce_radial_needle_proc.duplicate() as ParticleProcessMaterial
	_sword_pierce_finisher_radial_proc.emission_sphere_radius = 0.34
	_sword_pierce_finisher_radial_proc.direction = Vector3(0.0, 0.22, -0.45)
	_sword_pierce_finisher_radial_proc.spread = 115.0
	_sword_pierce_finisher_radial_proc.initial_velocity_min = 7.2
	_sword_pierce_finisher_radial_proc.initial_velocity_max = 18.2
	_sword_pierce_finisher_radial_proc.scale_min = 0.92
	_sword_pierce_finisher_radial_proc.scale_max = 1.72

static func _acquire_sword_pierce_material(shader: Shader, role: int, profile: Dictionary, config: Dictionary) -> ShaderMaterial:
	var pool: Array[ShaderMaterial] = _sword_pierce_ring_mat_pool if role == 4 else (_sword_pierce_burst_mat_pool if role == 1 else _sword_pierce_fire_mat_pool)
	var mat: ShaderMaterial = pool.pop_back() if not pool.is_empty() else ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("shader_role", role)
	mat.set_shader_parameter("fire_flow_tex", profile["flow_tex"])
	mat.set_shader_parameter("pierce_noise_tex", profile["noise_tex"])
	mat.set_shader_parameter("burst_tex", profile["burst_tex"])
	mat.set_shader_parameter("smoke_tex", profile["smoke_tex"])
	mat.set_shader_parameter("blackbody_lut", profile["lut"])
	mat.set_shader_parameter("dark_floor", float(config.get("dark_floor", 0.045)))
	mat.set_shader_parameter("noise_tile_u", float(config.get("noise_tile_u", 2.40)))
	mat.set_shader_parameter("noise_tile_v", float(config.get("noise_tile_v", 1.60)))
	mat.set_shader_parameter("flow_speed_a", float(config.get("flow_speed_a", 6.20)))
	mat.set_shader_parameter("flow_speed_b", float(config.get("flow_speed_b", 10.40)))
	mat.set_shader_parameter("distortion_strength", float(config.get("distortion_strength", 0.072)))
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 48.0))
	mat.set_shader_parameter("thrust_head", 0.08)
	mat.set_shader_parameter("thrust_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("core_hdr", clampf(float(config.get("core_hdr", 1.86)), 1.20, 2.55))
	mat.set_shader_parameter("burst_intensity", clampf(float(config.get("burst_intensity", 1.55)), 0.50, 2.50))
	mat.set_shader_parameter("depth_softness", clampf(float(config.get("depth_softness", 0.22)), 0.06, 0.60))
	mat.render_priority = int(config.get("render_priority", 5 if (role == 1 or role == 4) else 4))
	return mat

static func _release_sword_pierce_material(mat: ShaderMaterial, role: int) -> void:
	if mat == null:
		return
	var pool: Array[ShaderMaterial] = _sword_pierce_ring_mat_pool if role == 4 else (_sword_pierce_burst_mat_pool if role == 1 else _sword_pierce_fire_mat_pool)
	if pool.size() < 20:
		pool.append(mat)

static func _get_fire_pierce_profile() -> Dictionary:
	return {
		"shader": VFX_SWORD_PIERCE_FIRE_SHADER,
		"flow_tex": get_sword_pierce_fire_flow_texture(),
		"noise_tex": get_sword_pierce_noise_texture(),
		"burst_tex": get_sword_pierce_burst_texture(),
		"smoke_tex": get_fire_slash_smoke_texture(),
		"lut": get_fire_slash_blackbody_lut(),
		"light_color": Color(1.0, 0.46, 0.10),
		"ground_light_color": Color(1.0, 0.38, 0.08),
		"smoke_proc": _sword_pierce_smoke_proc,
		"smoke_mesh": _sword_pierce_smoke_quad_mesh,
		"ember_proc": _sword_pierce_ember_proc,
		"finisher_ember_proc": _sword_pierce_finisher_ember_proc,
		"radial_proc": _sword_pierce_radial_needle_proc,
		"finisher_radial_proc": _sword_pierce_finisher_radial_proc,
		"ember_mesh": _sword_pierce_ember_mesh,
	}

## 独立双层炽火爆燃环（内白炽亮金火环 + 外撕裂橙红热浪环，支持垂直破空环与地面水平热浪环）
static func spawn_cinematic_fire_pierce_ring(parent: Node, center_pos: Vector3, normal_dir: Vector3,
		size_m: float = 1.45, duration: float = 0.24, config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_sword_pierce_fire_master_resources()

	var profile: Dictionary = config.get("profile", {}) as Dictionary
	if profile.is_empty():
		profile = _get_fire_pierce_profile()
	var n_dir: Vector3 = normal_dir.normalized() if normal_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var up_ref: Vector3 = Vector3.UP if absf(n_dir.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var ring_basis: Basis = Basis.looking_at(n_dir, up_ref)
	var cone_depth: float = float(config.get("cone_depth", 0.48))
	var advance_dist: float = float(config.get("advance_dist", 0.32))
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))

	var ring_root: Node3D = Node3D.new()
	ring_root.name = "PierceDualFireRing"
	var init_s: float = size_m * 0.34
	_attach_node_at_global_xform(parent, ring_root, Transform3D(ring_basis.scaled_local(Vector3(init_s, init_s, maxf(cone_depth * 0.5, 0.06))), center_pos))

	var shader: Shader = profile["shader"] as Shader
	var ring_mat: ShaderMaterial = _acquire_sword_pierce_material(shader, 4, profile, config)
	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.name = "DualFireRingMesh"
	ring_mi.mesh = _get_element_pierce_dual_ring_mesh()
	ring_mi.material_override = ring_mat
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_root.add_child(ring_mi)
	register_ambient_combat_vfx(ring_root, [ring_mat], false)

	var tw: Tween = ring_root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(ring_root):
			return
		var ease_u: float = 1.0 - pow(1.0 - u, 2.5)
		var cur_s: float = lerpf(size_m * 0.38, size_m * 1.00, ease_u)
		var cur_d: float = maxf(lerpf(cone_depth * 0.50, cone_depth * 0.95, ease_u), 0.04)
		var cur_pos: Vector3 = center_pos + n_dir * (advance_dist * ease_u)
		ring_root.global_transform = Transform3D(ring_basis.scaled_local(Vector3(cur_s, cur_s, cur_d)), cur_pos)
		ring_mat.set_shader_parameter("dissolve_progress", smoothstep(0.10, 0.92, u))
	, 0.0, 1.0, duration)
	tw.tween_callback(func() -> void:
		if is_instance_valid(ring_mi):
			ring_mi.material_override = null
		if is_instance_valid(ring_root):
			ring_root.queue_free()
		_release_sword_pierce_material(ring_mat, 4)
	)
	return ring_root

## 通用元素穿刺载体母版入口（后续 &"lightning" 仅需传入雷属性 profile 即可直接复用全部 3D 骨架与生命周期）
static func spawn_cinematic_element_pierce(parent: Node, start_pos: Vector3, direction: Vector3,
		config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_sword_pierce_fire_master_resources()

	var profile: Dictionary = config.get("profile", {}) as Dictionary
	if profile.is_empty():
		profile = _get_fire_pierce_profile()

	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var lance_basis: Basis = Basis.looking_at(dir, up_ref)

	var is_finisher: bool = bool(config.get("is_finisher", false))
	var is_companion: bool = bool(config.get("is_companion", false))
	var length_m: float = float(config.get("length", 5.4 if is_finisher else 3.8))
	var width_m: float = float(config.get("width", 2.15 if is_finisher else 1.14))
	var advance_m: float = float(config.get("advance", 0.56 if is_finisher else 0.36))
	var total_dur: float = clampf(float(config.get("duration", 0.38 if is_finisher else 0.28)), 0.14, 0.72)
	var thrust_dur: float = clampf(total_dur * (0.22 if is_finisher else 0.24), 0.04, 0.12)
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	var ground_y: float = float(config.get("ground_y", start_pos.y - 1.02))
	var with_fire_ring: bool = bool(config.get("with_fire_ring", not is_companion))
	var with_burst: bool = bool(config.get("with_burst", not is_companion))
	var with_particles: bool = bool(config.get("with_particles", not is_companion))
	var with_smoke: bool = bool(config.get("with_smoke", profile.get("with_smoke", true)))
	var with_light: bool = bool(config.get("with_light", not is_companion))
	var light_flash_dur: float = float(config.get("light_flash_duration", profile.get("light_flash_duration", 0.0)))

	# --- 1) 3D 穿刺主载体根节点（生成前重置局部坐标并严格锁死正前方向 dir）---
	var root: Node3D = Node3D.new()
	root.name = "CinematicElementPierceFinisher" if is_finisher else "CinematicElementPierce"
	var init_xform: Transform3D = Transform3D(lance_basis.scaled_local(Vector3(width_m, width_m, length_m)), start_pos)
	_attach_node_at_global_xform(parent, root, init_xform)

	var shader: Shader = profile["shader"] as Shader
	var lance_mat: ShaderMaterial = _acquire_sword_pierce_material(shader, 0, profile, config)
	var lance_mi: MeshInstance3D = MeshInstance3D.new()
	lance_mi.name = "PierceFireLanceMesh"
	lance_mi.mesh = _get_element_pierce_carrier_mesh()
	lance_mi.material_override = lance_mat
	lance_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lance_mi)

	# --- 2) 核心高能定向爆发星芒（双层 45° 错角十字载体，匹配内环尺寸，非 Billboard）---
	var burst_mat: ShaderMaterial = null
	var burst_root: Node3D = null
	var burst_mi: MeshInstance3D = null
	var burst_mi_alt: MeshInstance3D = null
	var burst_offset: float = float(config.get("burst_offset", 0.18 if is_finisher else 0.14))
	var burst_w: float = float(config.get("burst_width", 2.65 if is_finisher else 1.25))
	var burst_len: float = float(config.get("burst_length", 3.40 if is_finisher else 1.65))
	var burst_dur: float = clampf(float(config.get("burst_duration", 0.28 if is_finisher else 0.17)), 0.08, total_dur)
	if with_burst:
		burst_mat = _acquire_sword_pierce_material(shader, 1, profile, config)
		burst_root = Node3D.new()
		burst_root.name = "PierceDirectionalBurst"
		var burst_start_pos: Vector3 = start_pos + dir * burst_offset
		var burst_init_xform: Transform3D = Transform3D(lance_basis.scaled_local(Vector3(burst_w * 0.72, burst_w * 0.72, burst_len * 0.65)), burst_start_pos)
		_attach_node_at_global_xform(parent, burst_root, burst_init_xform)

		burst_mi = MeshInstance3D.new()
		burst_mi.name = "BurstCrossMain"
		burst_mi.mesh = _get_element_pierce_burst_mesh()
		burst_mi.material_override = burst_mat
		burst_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		burst_root.add_child(burst_mi)

		burst_mi_alt = MeshInstance3D.new()
		burst_mi_alt.name = "BurstCrossRoll45"
		burst_mi_alt.mesh = _get_element_pierce_burst_mesh()
		burst_mi_alt.material_override = burst_mat
		burst_mi_alt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		burst_mi_alt.rotation = Vector3(0.0, 0.0, PI * 0.25)
		burst_mi_alt.scale = Vector3(0.86, 0.86, 0.88)
		burst_root.add_child(burst_mi_alt)

	var duck_mats: Array[ShaderMaterial] = [lance_mat]
	if burst_mat != null:
		duck_mats.append(burst_mat)
	register_ambient_combat_vfx(root, duck_mats, false)

	# --- 2B) 垂直于刺击方向的极细断续炽火破空锋线（紧凑半径 + 更快消散，只做配角）---
	if with_fire_ring:
		var ring_size: float = float(config.get("cone_ring_size", 2.05 if is_finisher else 1.15))
		var ring_depth: float = float(config.get("cone_depth", 0.65 if is_finisher else 0.44))
		var ring_pos: Vector3 = start_pos + dir * float(config.get("ring_offset", length_m * 0.18))
		spawn_cinematic_fire_pierce_ring(parent, ring_pos, dir, ring_size, total_dur * (0.68 if is_finisher else 0.64), {
			"profile": profile,
			"cone_depth": ring_depth,
			"advance_dist": advance_m * 0.65,
			"core_hdr": 1.35,
			"ignore_time_scale": ignore_ts,
		})

	# --- 3) 剑根至中段轻量暗炭灰浓烟（Alpha 混合、低透、深度软化，托出亮火对比；雷属性关闭）---
	var smoke_gp: GPUParticles3D = null
	var ember_gp: GPUParticles3D = null
	var radial_gp: GPUParticles3D = null
	if with_particles:
		if with_smoke and profile.get("smoke_proc", null) != null and profile.get("smoke_mesh", null) != null:
			smoke_gp = GPUParticles3D.new()
			smoke_gp.name = "PierceDarkSmoke"
			smoke_gp.emitting = false
			smoke_gp.local_coords = false
			smoke_gp.amount = clampi(int(config.get("smoke_amount", 14 if is_finisher else 5)), 3, 20)
			smoke_gp.lifetime = 0.48 if is_finisher else 0.34
			smoke_gp.one_shot = true
			smoke_gp.explosiveness = 0.88
			smoke_gp.randomness = 0.32
			smoke_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			smoke_gp.process_material = profile["smoke_proc"] as ParticleProcessMaterial
			smoke_gp.draw_pass_1 = profile["smoke_mesh"] as Mesh
			var smoke_xform: Transform3D = Transform3D(lance_basis, start_pos + dir * (0.52 if is_finisher else 0.32) + Vector3.UP * 0.04)
			_attach_node_at_global_xform(parent, smoke_gp, smoke_xform)
			smoke_gp.restart()
			smoke_gp.emitting = true
			register_ambient_combat_vfx(smoke_gp, [], true)

		# --- 4A) 高速前向拉丝亮橙火针（GPUParticles3D，严格沿 dir 前喷）---
		ember_gp = GPUParticles3D.new()
		ember_gp.name = "PierceForwardEmbers"
		ember_gp.emitting = false
		ember_gp.local_coords = false
		ember_gp.amount = clampi(int(config.get("ember_amount", 28 if is_finisher else 12)), 4, 42)
		ember_gp.lifetime = 0.34 if is_finisher else 0.24
		ember_gp.one_shot = true
		ember_gp.explosiveness = 0.94
		ember_gp.randomness = 0.35
		ember_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ember_gp.process_material = (profile["finisher_ember_proc"] if is_finisher else profile["ember_proc"]) as ParticleProcessMaterial
		ember_gp.draw_pass_1 = profile["ember_mesh"] as Mesh
		ember_gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		var ember_xform: Transform3D = Transform3D(lance_basis, start_pos + dir * (0.42 if is_finisher else 0.26))
		_attach_node_at_global_xform(parent, ember_gp, ember_xform)
		ember_gp.restart()
		ember_gp.emitting = true
		register_ambient_combat_vfx(ember_gp, [], true)

		# --- 4B) 环周向四周放射飞溅的高速短火针芒（补全原版四周星芒密度）---
		radial_gp = GPUParticles3D.new()
		radial_gp.name = "PierceRadialNeedles"
		radial_gp.emitting = false
		radial_gp.local_coords = false
		radial_gp.amount = clampi(int(config.get("radial_amount", 56 if is_finisher else 14)), 6, 72)
		radial_gp.lifetime = 0.52 if is_finisher else 0.26
		radial_gp.one_shot = true
		radial_gp.explosiveness = 0.95
		radial_gp.randomness = 0.38
		radial_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		radial_gp.process_material = (profile["finisher_radial_proc"] if is_finisher else profile["radial_proc"]) as ParticleProcessMaterial
		radial_gp.draw_pass_1 = profile["ember_mesh"] as Mesh
		radial_gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		var radial_xform: Transform3D = Transform3D(lance_basis, start_pos + dir * (0.95 if is_finisher else 0.45))
		_attach_node_at_global_xform(parent, radial_gp, radial_xform)
		radial_gp.restart()
		radial_gp.emitting = true
		register_ambient_combat_vfx(radial_gp, [], true)

	# --- 5) 短命闪烁暖橙 OmniLight3D（照亮主角衣摆、剑身与前方地面；终结附地面瞬时热光）---
	var peak_light_energy: float = clampf(float(config.get("light_energy", 4.4 if is_finisher else 2.2)), 0.8, 5.8)
	var light_range: float = clampf(float(config.get("light_range", 6.4 if is_finisher else 3.8)), 2.4, 7.6)
	var thrust_light: OmniLight3D = null
	var ground_light: OmniLight3D = null
	if with_light:
		thrust_light = OmniLight3D.new()
		thrust_light.name = "PierceThrustLight"
		thrust_light.shadow_enabled = false
		thrust_light.light_color = profile["light_color"] as Color
		thrust_light.light_energy = peak_light_energy
		thrust_light.omni_range = light_range
		thrust_light.omni_attenuation = 1.28
		_attach_node_at_global_xform(parent, thrust_light, Transform3D(Basis.IDENTITY, start_pos + dir * (1.05 if is_finisher else 0.72)))

		if is_finisher:
			ground_light = OmniLight3D.new()
			ground_light.name = "PierceFinisherGroundHeatLight"
			ground_light.shadow_enabled = false
			ground_light.light_color = profile["ground_light_color"] as Color
			ground_light.light_energy = peak_light_energy * 0.92
			ground_light.omni_range = light_range * 1.12
			ground_light.omni_attenuation = 1.35
			var g_pos: Vector3 = Vector3(start_pos.x + dir.x * 1.75, ground_y + 0.32, start_pos.z + dir.z * 1.75)
			_attach_node_at_global_xform(parent, ground_light, Transform3D(Basis.IDENTITY, g_pos))

	var tw: Tween = root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(root):
			return
		var u: float = clampf(elapsed_t / total_dur, 0.0, 1.0)
		var thrust_raw: float = clampf(elapsed_t / thrust_dur, 0.0, 1.0)
		var thrust_eased: float = 1.0 - pow(1.0 - thrust_raw, 2.4)

		var head_val: float = lerpf(0.10, 1.08, thrust_eased)
		var tail_u: float = clampf((elapsed_t - thrust_dur * 0.72) / maxf(total_dur - thrust_dur * 0.72, 0.04), 0.0, 1.0)
		var tail_val: float = lerpf(0.0, 0.74, pow(tail_u, 1.45))
		var diss_val: float = smoothstep(0.36, 1.0, u)

		var pos: Vector3 = start_pos + dir * (advance_m * thrust_eased)
		var cur_len: float = lerpf(length_m * 0.80, length_m * 1.05, thrust_eased)
		var cur_wid: float = width_m * lerpf(1.06, 0.82, pow(u, 1.40))
		root.global_transform = Transform3D(lance_basis.scaled_local(Vector3(cur_wid, cur_wid, cur_len)), pos)

		lance_mat.set_shader_parameter("thrust_head", head_val)
		lance_mat.set_shader_parameter("thrust_tail", tail_val)
		lance_mat.set_shader_parameter("dissolve_progress", diss_val)

		if is_instance_valid(burst_root) and burst_mat != null:
			var bu: float = clampf(elapsed_t / burst_dur, 0.0, 1.0)
			if bu >= 1.0:
				burst_root.visible = false
			else:
				var b_ease: float = 1.0 - pow(1.0 - bu, 2.6)
				var bw: float = lerpf(burst_w * 0.72, burst_w * 1.12, b_ease)
				var bl: float = lerpf(burst_len * 0.65, burst_len * 1.16, b_ease)
				var b_pos: Vector3 = pos + dir * burst_offset
				burst_root.global_transform = Transform3D(lance_basis.scaled_local(Vector3(bw, bw, bl)), b_pos)
				burst_mat.set_shader_parameter("dissolve_progress", pow(bu, 1.15))

		var flicker: float = 1.0 + 0.22 * sin(elapsed_t * 89.0) * cos(elapsed_t * 53.0)
		var light_env: float = 0.0
		if light_flash_dur > 0.001:
			var fu: float = clampf(elapsed_t / light_flash_dur, 0.0, 1.0)
			light_env = pow(1.0 - fu, 2.2) if elapsed_t < light_flash_dur else 0.0
		else:
			light_env = pow(clampf(1.0 - u, 0.0, 1.0), 1.85) * flicker
		if is_instance_valid(thrust_light):
			thrust_light.global_position = pos + dir * (1.15 if is_finisher else 0.78)
			thrust_light.light_energy = maxf(0.0, peak_light_energy * light_env)
			if light_flash_dur > 0.001 and elapsed_t >= light_flash_dur:
				thrust_light.visible = false
		if is_instance_valid(ground_light):
			var g_env: float = light_env if light_flash_dur > 0.001 else (pow(clampf(1.0 - u, 0.0, 1.0), 1.45) * flicker)
			ground_light.light_energy = maxf(0.0, peak_light_energy * 0.92 * g_env)
			if light_flash_dur > 0.001 and elapsed_t >= light_flash_dur:
				ground_light.visible = false
	, 0.0, total_dur, total_dur)

	tw.tween_callback(func() -> void:
		if is_instance_valid(smoke_gp):
			smoke_gp.emitting = false
			_schedule_node_free(smoke_gp, smoke_gp.lifetime + 0.08, ignore_ts)
		if is_instance_valid(ember_gp):
			ember_gp.emitting = false
			_schedule_node_free(ember_gp, ember_gp.lifetime + 0.08, ignore_ts)
		if is_instance_valid(radial_gp):
			radial_gp.emitting = false
			_schedule_node_free(radial_gp, radial_gp.lifetime + 0.08, ignore_ts)
		if is_instance_valid(thrust_light):
			thrust_light.queue_free()
		if is_instance_valid(ground_light):
			ground_light.queue_free()
		if is_instance_valid(burst_mi):
			burst_mi.material_override = null
		if is_instance_valid(burst_mi_alt):
			burst_mi_alt.material_override = null
		if is_instance_valid(burst_root):
			burst_root.queue_free()
		if is_instance_valid(lance_mi):
			lance_mi.material_override = null
		if is_instance_valid(root):
			root.queue_free()
		_release_sword_pierce_material(lance_mat, 0)
		if burst_mat != null:
			_release_sword_pierce_material(burst_mat, 1)
	)
	return root

static func spawn_cinematic_fire_pierce(parent: Node, start_pos: Vector3, direction: Vector3,
		config: Dictionary = {}) -> Node3D:
	return spawn_cinematic_element_pierce(parent, start_pos, direction, config)

static func _ensure_sword_pierce_lightning_master_resources() -> void:
	if _sword_pierce_lightning_weld_mat != null and _sword_pierce_lightning_weld_proc != null:
		return

	_sword_pierce_lightning_weld_mat = ShaderMaterial.new()
	_sword_pierce_lightning_weld_mat.shader = VFX_SWORD_PIERCE_LIGHTNING_SHADER
	_sword_pierce_lightning_weld_mat.set_shader_parameter("shader_role", 3)
	_sword_pierce_lightning_weld_mat.set_shader_parameter("blackbody_lut", get_lightning_slash_lut())
	_sword_pierce_lightning_weld_mat.render_priority = 5

	var wst: SurfaceTool = SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = 0.010
	var hh: float = 0.115
	for plane_i: int in range(2):
		var rx: Vector3 = Vector3(hw, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, hw)
		var uy: Vector3 = Vector3(0.0, hh, 0.0)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(0.0, 1.0)); wst.add_vertex(-rx - uy)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(0.0, 0.0)); wst.add_vertex(-rx + uy)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(1.0, 0.0)); wst.add_vertex(rx + uy)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(0.0, 1.0)); wst.add_vertex(-rx - uy)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(1.0, 0.0)); wst.add_vertex(rx + uy)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(1.0, 1.0)); wst.add_vertex(rx - uy)
	_sword_pierce_lightning_weld_mesh = wst.commit()
	_sword_pierce_lightning_weld_mesh.surface_set_material(0, _sword_pierce_lightning_weld_mat)

	var weld_grad: Gradient = Gradient.new()
	weld_grad.offsets = PackedFloat32Array([0.0, 0.18, 0.68, 1.0])
	weld_grad.colors = PackedColorArray([
		Color(1.00, 0.98, 0.90, 1.00),
		Color(0.74, 0.92, 1.00, 0.96),
		Color(0.24, 0.72, 1.00, 0.78),
		Color(0.06, 0.32, 0.80, 0.00),
	])
	var weld_ramp: GradientTexture1D = GradientTexture1D.new()
	weld_ramp.gradient = weld_grad

	_sword_pierce_lightning_weld_proc = ParticleProcessMaterial.new()
	_sword_pierce_lightning_weld_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_sword_pierce_lightning_weld_proc.emission_box_extents = Vector3(0.10, 0.10, 0.44)
	_sword_pierce_lightning_weld_proc.direction = Vector3(0.0, 0.0, -1.0)
	_sword_pierce_lightning_weld_proc.spread = 32.0
	_sword_pierce_lightning_weld_proc.initial_velocity_min = 8.0
	_sword_pierce_lightning_weld_proc.initial_velocity_max = 17.5
	_sword_pierce_lightning_weld_proc.gravity = Vector3(0.0, -6.5, 0.0)
	_sword_pierce_lightning_weld_proc.damping_min = 3.6
	_sword_pierce_lightning_weld_proc.damping_max = 6.8
	_sword_pierce_lightning_weld_proc.scale_min = 0.72
	_sword_pierce_lightning_weld_proc.scale_max = 1.38
	_sword_pierce_lightning_weld_proc.color_ramp = weld_ramp

	_sword_pierce_lightning_finisher_weld_proc = _sword_pierce_lightning_weld_proc.duplicate() as ParticleProcessMaterial
	_sword_pierce_lightning_finisher_weld_proc.emission_box_extents = Vector3(0.18, 0.18, 0.65)
	_sword_pierce_lightning_finisher_weld_proc.spread = 28.0
	_sword_pierce_lightning_finisher_weld_proc.initial_velocity_min = 11.5
	_sword_pierce_lightning_finisher_weld_proc.initial_velocity_max = 24.0
	_sword_pierce_lightning_finisher_weld_proc.scale_min = 0.88
	_sword_pierce_lightning_finisher_weld_proc.scale_max = 1.65

	_sword_pierce_lightning_radial_proc = ParticleProcessMaterial.new()
	_sword_pierce_lightning_radial_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_sword_pierce_lightning_radial_proc.emission_sphere_radius = 0.18
	_sword_pierce_lightning_radial_proc.direction = Vector3(0.0, 0.0, -1.0)
	_sword_pierce_lightning_radial_proc.spread = 70.0
	_sword_pierce_lightning_radial_proc.initial_velocity_min = 7.0
	_sword_pierce_lightning_radial_proc.initial_velocity_max = 16.0
	_sword_pierce_lightning_radial_proc.gravity = Vector3(0.0, -6.0, 0.0)
	_sword_pierce_lightning_radial_proc.damping_min = 3.5
	_sword_pierce_lightning_radial_proc.damping_max = 6.5
	_sword_pierce_lightning_radial_proc.scale_min = 0.78
	_sword_pierce_lightning_radial_proc.scale_max = 1.45
	_sword_pierce_lightning_radial_proc.color_ramp = weld_ramp

	_sword_pierce_lightning_finisher_radial_proc = _sword_pierce_lightning_radial_proc.duplicate() as ParticleProcessMaterial
	_sword_pierce_lightning_finisher_radial_proc.emission_sphere_radius = 0.34
	_sword_pierce_lightning_finisher_radial_proc.direction = Vector3(0.0, 0.24, -0.45)
	_sword_pierce_lightning_finisher_radial_proc.spread = 118.0
	_sword_pierce_lightning_finisher_radial_proc.initial_velocity_min = 8.2
	_sword_pierce_lightning_finisher_radial_proc.initial_velocity_max = 20.5
	_sword_pierce_lightning_finisher_radial_proc.scale_min = 0.90
	_sword_pierce_lightning_finisher_radial_proc.scale_max = 1.72

static func _get_lightning_pierce_profile() -> Dictionary:
	_ensure_sword_pierce_lightning_master_resources()
	var jitter_tex: Texture2D = get_lightning_slash_jitter_texture()
	if jitter_tex == null:
		jitter_tex = get_sword_pierce_noise_texture()
	return {
		"shader": VFX_SWORD_PIERCE_LIGHTNING_SHADER,
		"flow_tex": get_sword_pierce_lightning_flow_texture(),
		"noise_tex": jitter_tex,
		"burst_tex": get_sword_pierce_burst_texture(),
		"smoke_tex": get_fire_slash_smoke_texture(),
		"lut": get_lightning_slash_lut(),
		"with_smoke": false,
		"light_color": Color(0.54, 0.84, 1.00),
		"ground_light_color": Color(0.42, 0.78, 1.00),
		"light_flash_duration": 0.075,
		"smoke_proc": null,
		"smoke_mesh": null,
		"ember_proc": _sword_pierce_lightning_weld_proc,
		"finisher_ember_proc": _sword_pierce_lightning_finisher_weld_proc,
		"radial_proc": _sword_pierce_lightning_radial_proc,
		"finisher_radial_proc": _sword_pierce_lightning_finisher_radial_proc,
		"ember_mesh": _sword_pierce_lightning_weld_mesh,
	}

static func spawn_cinematic_lightning_pierce(parent: Node, start_pos: Vector3, direction: Vector3,
		config: Dictionary = {}) -> Node3D:
	var cfg: Dictionary = config.duplicate()
	cfg["profile"] = _get_lightning_pierce_profile()
	return spawn_cinematic_element_pierce(parent, start_pos, direction, cfg)

static func spawn_cinematic_lightning_pierce_ring(parent: Node, center_pos: Vector3, normal_dir: Vector3,
		size_m: float = 1.45, duration: float = 0.20, config: Dictionary = {}) -> Node3D:
	var cfg: Dictionary = config.duplicate()
	cfg["profile"] = _get_lightning_pierce_profile()
	return spawn_cinematic_fire_pierce_ring(parent, center_pos, normal_dir, size_m, duration, cfg)

# ==============================================================================
# 13. 通用砸地载体母版（carrier_type = &"slam"，四层立体纯火组装，后续 &"lightning" 可直接克隆 profile）
# ==============================================================================

static func _get_element_slam_wave_mesh() -> ArrayMesh:
	if _element_slam_wave_mesh != null:
		return _element_slam_wave_mesh
	# 高分段向外张开的 3D 环壁/倒扣弧形碗状网格（双层错相位立体壁面，严禁平铺地面圆环）
	# 半径归一化至最外缘 = 1.0，使根节点按 aoe_radius 缩放时 1:1 咬死真实 AOE 边界
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RADIAL_SEGS: int = 64
	const HEIGHT_SEGS: int = 12
	var layers: Array[Dictionary] = [
		# 仅保留唯一外圈立体火浪主壁（彻底移除内侧副壁，杜绝双层交错圆弧）
		{"r_base": 0.70, "r_mid": 1.00, "r_top": 0.90, "y_min": -0.04, "h_scale": 1.00, "phase": 0.00, "secondary": 0.0, "weight": 1.00},
	]
	for layer: Dictionary in layers:
		var r_base: float = float(layer["r_base"])
		var r_mid: float = float(layer["r_mid"])
		var r_top: float = float(layer["r_top"])
		var y_min: float = float(layer["y_min"])
		var h_scale: float = float(layer["h_scale"])
		var phase: float = float(layer["phase"])
		var sec_flag: float = float(layer["secondary"])
		var weight: float = float(layer["weight"])
		var vcol: Color = Color(phase, sec_flag, 0.0, weight)

		for j: int in range(HEIGHT_SEGS):
			var v0: float = float(j) / float(HEIGHT_SEGS)
			var v1: float = float(j + 1) / float(HEIGHT_SEGS)
			var r0_base: float = _eval_slam_bowl_radius(v0, r_base, r_mid, r_top)
			var r1_base: float = _eval_slam_bowl_radius(v1, r_base, r_mid, r_top)
			var y0: float = lerpf(y_min, 1.00, sin(v0 * PI * 0.5)) * h_scale
			var y1: float = lerpf(y_min, 1.00, sin(v1 * PI * 0.5)) * h_scale

			for i: int in range(RADIAL_SEGS):
				var u0: float = float(i) / float(RADIAL_SEGS)
				var u1: float = float(i + 1) / float(RADIAL_SEGS)
				var a0: float = u0 * TAU
				var a1: float = u1 * TAU
				var c0: float = cos(a0)
				var s0: float = sin(a0)
				var c1: float = cos(a1)
				var s1: float = sin(a1)

				# 圆周多频有机起伏扰动：从几何上打碎完美数学正圆，外缘均值仍紧贴 aoe_radius
				var wob0: float = 1.0 + 0.048 * sin(a0 * 5.0 + phase * 6.0) + 0.030 * cos(a0 * 9.0 - phase * 4.0)
				var wob1: float = 1.0 + 0.048 * sin(a1 * 5.0 + phase * 6.0) + 0.030 * cos(a1 * 9.0 - phase * 4.0)
				var r0_a: float = r0_base * wob0
				var r0_b: float = r0_base * wob1
				var r1_a: float = r1_base * wob0
				var r1_b: float = r1_base * wob1

				var p00: Vector3 = Vector3(c0 * r0_a, y0, s0 * r0_a)
				var p10: Vector3 = Vector3(c1 * r0_b, y0, s1 * r0_b)
				var p01: Vector3 = Vector3(c0 * r1_a, y1, s0 * r1_a)
				var p11: Vector3 = Vector3(c1 * r1_b, y1, s1 * r1_b)

				var n0: Vector3 = Vector3(c0, 0.35, s0).normalized()
				var n1: Vector3 = Vector3(c1, 0.35, s1).normalized()

				st.set_color(vcol); st.set_normal(n0); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
				st.set_color(vcol); st.set_normal(n0); st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
				st.set_color(vcol); st.set_normal(n1); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)

				st.set_color(vcol); st.set_normal(n0); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
				st.set_color(vcol); st.set_normal(n1); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
				st.set_color(vcol); st.set_normal(n1); st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
	_element_slam_wave_mesh = st.commit()
	return _element_slam_wave_mesh

static func _eval_slam_bowl_radius(v: float, r_base: float, r_mid: float, r_top: float) -> float:
	# 二次贝塞尔弧线：底部收束贴地 -> 中腹向外鼓起翻卷 -> 顶部自然收冠
	var inv: float = 1.0 - v
	return inv * inv * r_base + 2.0 * inv * v * r_mid + v * v * r_top

static func _get_element_slam_pillar_mesh() -> ArrayMesh:
	if _element_slam_pillar_mesh != null:
		return _element_slam_pillar_mesh
	# 短促中心冲击火柱：双层微张锥柱（底宽 -> 腰部微收 -> 顶端喷散）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RADIAL_SEGS: int = 36
	const HEIGHT_SEGS: int = 8
	var layers: Array[Dictionary] = [
		{"r_base": 0.62, "r_mid": 0.44, "r_top": 0.82, "h_scale": 1.00, "phase": 0.12, "secondary": 0.0, "weight": 1.00},
		{"r_base": 0.38, "r_mid": 0.28, "r_top": 0.56, "h_scale": 0.92, "phase": 0.61, "secondary": 1.0, "weight": 0.86},
	]
	for layer: Dictionary in layers:
		var r_base: float = float(layer["r_base"])
		var r_mid: float = float(layer["r_mid"])
		var r_top: float = float(layer["r_top"])
		var h_scale: float = float(layer["h_scale"])
		var vcol: Color = Color(float(layer["phase"]), float(layer["secondary"]), 0.0, float(layer["weight"]))
		for j: int in range(HEIGHT_SEGS):
			var v0: float = float(j) / float(HEIGHT_SEGS)
			var v1: float = float(j + 1) / float(HEIGHT_SEGS)
			var r0: float = _eval_slam_bowl_radius(v0, r_base, r_mid, r_top)
			var r1: float = _eval_slam_bowl_radius(v1, r_base, r_mid, r_top)
			var y0: float = lerpf(-0.04, 1.00, v0) * h_scale
			var y1: float = lerpf(-0.04, 1.00, v1) * h_scale
			for i: int in range(RADIAL_SEGS):
				var u0: float = float(i) / float(RADIAL_SEGS)
				var u1: float = float(i + 1) / float(RADIAL_SEGS)
				var a0: float = u0 * TAU
				var a1: float = u1 * TAU
				var c0: float = cos(a0)
				var s0: float = sin(a0)
				var c1: float = cos(a1)
				var s1: float = sin(a1)
				var p00: Vector3 = Vector3(c0 * r0, y0, s0 * r0)
				var p10: Vector3 = Vector3(c1 * r0, y0, s1 * r0)
				var p01: Vector3 = Vector3(c0 * r1, y1, s0 * r1)
				var p11: Vector3 = Vector3(c1 * r1, y1, s1 * r1)
				var n0: Vector3 = Vector3(c0, 0.18, s0).normalized()
				var n1: Vector3 = Vector3(c1, 0.18, s1).normalized()
				st.set_color(vcol); st.set_normal(n0); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
				st.set_color(vcol); st.set_normal(n0); st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
				st.set_color(vcol); st.set_normal(n1); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
				st.set_color(vcol); st.set_normal(n0); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
				st.set_color(vcol); st.set_normal(n1); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
				st.set_color(vcol); st.set_normal(n1); st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
	_element_slam_pillar_mesh = st.commit()
	return _element_slam_pillar_mesh

static func _get_element_slam_cracks_mesh() -> PlaneMesh:
	if _element_slam_cracks_mesh != null:
		return _element_slam_cracks_mesh
	_element_slam_cracks_mesh = PlaneMesh.new()
	_element_slam_cracks_mesh.size = Vector2(1.0, 1.0)
	return _element_slam_cracks_mesh

static func _ensure_slam_fire_master_resources() -> void:
	if _slam_fire_smoke_mat != null and _slam_fire_ember_mat != null and _slam_charred_rock_mat != null:
		return

	# 滚涌暗灰浓烟材质（shader_role = 2，严格 Alpha blend_mix + 深度软化）
	_slam_fire_smoke_mat = ShaderMaterial.new()
	_slam_fire_smoke_mat.shader = VFX_SLAM_FIRE_WAVE_SHADER
	_slam_fire_smoke_mat.set_shader_parameter("shader_role", 2)
	_slam_fire_smoke_mat.set_shader_parameter("smoke_tex", get_fire_slash_smoke_texture())
	_slam_fire_smoke_mat.set_shader_parameter("erosion_tex", get_fire_slash_erosion_texture())
	_slam_fire_smoke_mat.set_shader_parameter("smoke_dark_color", Color(0.055, 0.050, 0.048))
	_slam_fire_smoke_mat.set_shader_parameter("smoke_warm_color", Color(0.220, 0.095, 0.042))
	_slam_fire_smoke_mat.set_shader_parameter("smoke_opacity", 0.58)
	_slam_fire_smoke_mat.set_shader_parameter("depth_softness", 0.40)
	_slam_fire_smoke_mat.render_priority = 2

	_slam_fire_smoke_quad_mesh = QuadMesh.new()
	_slam_fire_smoke_quad_mesh.size = Vector2(2.15, 2.15)
	_slam_fire_smoke_quad_mesh.material = _slam_fire_smoke_mat

	var smoke_grad: Gradient = Gradient.new()
	smoke_grad.offsets = PackedFloat32Array([0.0, 0.16, 0.56, 1.0])
	smoke_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.94),
		Color(1.0, 1.0, 1.0, 0.78),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var smoke_ramp: GradientTexture1D = GradientTexture1D.new()
	smoke_ramp.gradient = smoke_grad

	# 外缘环形滚涌浓烟：沿火浪外环向外缓慢扩散并上浮
	_slam_fire_smoke_ring_proc = ParticleProcessMaterial.new()
	_slam_fire_smoke_ring_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_slam_fire_smoke_ring_proc.emission_ring_axis = Vector3.UP
	_slam_fire_smoke_ring_proc.emission_ring_height = 0.24
	_slam_fire_smoke_ring_proc.emission_ring_radius = 2.95
	_slam_fire_smoke_ring_proc.emission_ring_inner_radius = 1.65
	_slam_fire_smoke_ring_proc.direction = Vector3(0.0, 0.55, 0.0)
	_slam_fire_smoke_ring_proc.spread = 85.0
	_slam_fire_smoke_ring_proc.radial_velocity_min = 1.65
	_slam_fire_smoke_ring_proc.radial_velocity_max = 3.45
	_slam_fire_smoke_ring_proc.initial_velocity_min = 0.45
	_slam_fire_smoke_ring_proc.initial_velocity_max = 1.35
	_slam_fire_smoke_ring_proc.gravity = Vector3(0.0, 1.15, 0.0)
	_slam_fire_smoke_ring_proc.damping_min = 2.2
	_slam_fire_smoke_ring_proc.damping_max = 3.8
	_slam_fire_smoke_ring_proc.angular_velocity_min = -32.0
	_slam_fire_smoke_ring_proc.angular_velocity_max = 32.0
	_slam_fire_smoke_ring_proc.angle_min = -180.0
	_slam_fire_smoke_ring_proc.angle_max = 180.0
	_slam_fire_smoke_ring_proc.scale_min = 0.85
	_slam_fire_smoke_ring_proc.scale_max = 1.48
	_slam_fire_smoke_ring_proc.scale_curve = _create_flame_scale_curve(0.62, 1.18, 1.72)
	_slam_fire_smoke_ring_proc.color_ramp = smoke_ramp

	# 砸击中心厚重浓烟：垂直升腾翻卷
	_slam_fire_smoke_center_proc = ParticleProcessMaterial.new()
	_slam_fire_smoke_center_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_slam_fire_smoke_center_proc.emission_sphere_radius = 0.85
	_slam_fire_smoke_center_proc.direction = Vector3(0.0, 1.0, 0.0)
	_slam_fire_smoke_center_proc.spread = 48.0
	_slam_fire_smoke_center_proc.initial_velocity_min = 1.10
	_slam_fire_smoke_center_proc.initial_velocity_max = 2.65
	_slam_fire_smoke_center_proc.gravity = Vector3(0.0, 1.45, 0.0)
	_slam_fire_smoke_center_proc.damping_min = 2.0
	_slam_fire_smoke_center_proc.damping_max = 3.4
	_slam_fire_smoke_center_proc.angular_velocity_min = -38.0
	_slam_fire_smoke_center_proc.angular_velocity_max = 38.0
	_slam_fire_smoke_center_proc.angle_min = -180.0
	_slam_fire_smoke_center_proc.angle_max = 180.0
	_slam_fire_smoke_center_proc.scale_min = 0.92
	_slam_fire_smoke_center_proc.scale_max = 1.56
	_slam_fire_smoke_center_proc.scale_curve = _create_flame_scale_curve(0.58, 1.15, 1.78)
	_slam_fire_smoke_center_proc.color_ramp = smoke_ramp

	# 高速拉丝炽热火星材质（shader_role = 3）
	_slam_fire_ember_mat = ShaderMaterial.new()
	_slam_fire_ember_mat.shader = VFX_SLAM_FIRE_WAVE_SHADER
	_slam_fire_ember_mat.set_shader_parameter("shader_role", 3)
	_slam_fire_ember_mat.set_shader_parameter("blackbody_lut", get_fire_slash_blackbody_lut())
	_slam_fire_ember_mat.render_priority = 6

	var est: SurfaceTool = SurfaceTool.new()
	est.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = 0.008
	var hh: float = 0.072
	for plane_i: int in range(2):
		var rx: Vector3 = Vector3(hw, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, hw)
		var uy: Vector3 = Vector3(0.0, hh, 0.0)
		var p_bl: Vector3 = -rx - uy
		var p_br: Vector3 = rx - uy
		var p_tr: Vector3 = rx + uy
		var p_tl: Vector3 = -rx + uy
		est.set_color(Color.WHITE); est.set_uv(Vector2(0.0, 1.0)); est.add_vertex(p_bl)
		est.set_color(Color.WHITE); est.set_uv(Vector2(0.0, 0.0)); est.add_vertex(p_tl)
		est.set_color(Color.WHITE); est.set_uv(Vector2(1.0, 0.0)); est.add_vertex(p_tr)
		est.set_color(Color.WHITE); est.set_uv(Vector2(0.0, 1.0)); est.add_vertex(p_bl)
		est.set_color(Color.WHITE); est.set_uv(Vector2(1.0, 0.0)); est.add_vertex(p_tr)
		est.set_color(Color.WHITE); est.set_uv(Vector2(1.0, 1.0)); est.add_vertex(p_br)
	_slam_fire_ember_mesh = est.commit()
	_slam_fire_ember_mesh.surface_set_material(0, _slam_fire_ember_mat)

	var ember_grad: Gradient = Gradient.new()
	ember_grad.offsets = PackedFloat32Array([0.0, 0.14, 0.66, 1.0])
	ember_grad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.82, 1.00),
		Color(1.0, 0.74, 0.28, 1.00),
		Color(0.96, 0.34, 0.06, 0.88),
		Color(0.42, 0.06, 0.01, 0.00),
	])
	var ember_ramp: GradientTexture1D = GradientTexture1D.new()
	ember_ramp.gradient = ember_grad

	_slam_fire_ember_proc = ParticleProcessMaterial.new()
	_slam_fire_ember_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_slam_fire_ember_proc.emission_ring_axis = Vector3.UP
	_slam_fire_ember_proc.emission_ring_height = 0.22
	_slam_fire_ember_proc.emission_ring_radius = 1.65
	_slam_fire_ember_proc.emission_ring_inner_radius = 0.25
	_slam_fire_ember_proc.direction = Vector3(0.0, 0.72, 0.0)
	_slam_fire_ember_proc.spread = 78.0
	_slam_fire_ember_proc.radial_velocity_min = 4.2
	_slam_fire_ember_proc.radial_velocity_max = 10.8
	_slam_fire_ember_proc.initial_velocity_min = 4.8
	_slam_fire_ember_proc.initial_velocity_max = 11.6
	_slam_fire_ember_proc.gravity = Vector3(0.0, -13.8, 0.0)
	_slam_fire_ember_proc.damping_min = 2.6
	_slam_fire_ember_proc.damping_max = 5.2
	_slam_fire_ember_proc.scale_min = 0.62
	_slam_fire_ember_proc.scale_max = 1.18
	_slam_fire_ember_proc.color_ramp = ember_ramp

	# 暗炭黑/深灰不规则多面体碎石材质（严禁亮红自发光纸片感，仅靠场景暖光与微弱 rim 勾勒焦边）
	_slam_charred_rock_mat = StandardMaterial3D.new()
	_slam_charred_rock_mat.albedo_color = Color(0.085, 0.080, 0.078)
	_slam_charred_rock_mat.roughness = 0.95
	_slam_charred_rock_mat.metallic = 0.04
	_slam_charred_rock_mat.emission_enabled = false
	_slam_charred_rock_mat.rim_enabled = true
	_slam_charred_rock_mat.rim = 0.26
	_slam_charred_rock_mat.rim_tint = 0.12

static func _acquire_slam_wave_material(shader: Shader, role: int, profile: Dictionary, config: Dictionary) -> ShaderMaterial:
	var pool: Array[ShaderMaterial] = _slam_pillar_mat_pool if role == 1 else _slam_wave_mat_pool
	var mat: ShaderMaterial = pool.pop_back() if not pool.is_empty() else ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("shader_role", role)
	mat.set_shader_parameter("fire_wave_tex", profile["wave_tex"])
	if profile.get("bolt_tex", null) != null:
		mat.set_shader_parameter("bolt_tex", profile["bolt_tex"])
	mat.set_shader_parameter("erosion_tex", profile["erosion_tex"])
	if profile.get("smoke_tex", null) != null:
		mat.set_shader_parameter("smoke_tex", profile["smoke_tex"])
	mat.set_shader_parameter("blackbody_lut", profile["lut"])
	mat.set_shader_parameter("wave_tile_u", float(config.get("wave_tile_u", 2.0 if role == 1 else 4.0)))
	mat.set_shader_parameter("erosion_tile_u", float(config.get("erosion_tile_u", 3.0 if role == 1 else 5.0)))
	mat.set_shader_parameter("erosion_tile_v", float(config.get("erosion_tile_v", 1.85 if role == 1 else 1.55)))
	mat.set_shader_parameter("rise_speed", float(config.get("rise_speed", 3.85 if role == 1 else 2.95)))
	mat.set_shader_parameter("swirl_speed", float(config.get("swirl_speed", 0.55 if role == 1 else 0.42)))
	mat.set_shader_parameter("distortion_strength", float(config.get("distortion_strength", 0.095 if role == 1 else 0.085)))
	mat.set_shader_parameter("luma_floor", float(config.get("luma_floor", 0.042)))
	mat.set_shader_parameter("bottom_crop", float(config.get("bottom_crop", 0.020)))
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 48.0))
	mat.set_shader_parameter("surge_progress", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("core_hdr", clampf(float(config.get("core_hdr", 1.76 if role == 1 else 1.66)), 1.15, 2.20))
	mat.set_shader_parameter("base_heat_boost", clampf(float(config.get("base_heat_boost", 0.18 if role == 1 else 0.08)), 0.0, 0.50))
	mat.set_shader_parameter("depth_softness", clampf(float(config.get("depth_softness", 0.42 if role == 1 else 0.56)), 0.12, 0.95))
	mat.render_priority = int(config.get("render_priority", 5 if role == 1 else 4))
	return mat

static func _release_slam_wave_material(mat: ShaderMaterial, role: int) -> void:
	if mat == null:
		return
	var pool: Array[ShaderMaterial] = _slam_pillar_mat_pool if role == 1 else _slam_wave_mat_pool
	if pool.size() < 16:
		pool.append(mat)

static func _acquire_slam_cracks_material(shader: Shader, profile: Dictionary, config: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial = _slam_cracks_mat_pool.pop_back() if not _slam_cracks_mat_pool.is_empty() else ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("cracks_tex", profile["cracks_tex"])
	if profile.get("char_cracks_tex", null) != null:
		mat.set_shader_parameter("char_cracks_tex", profile["char_cracks_tex"])
	mat.set_shader_parameter("erosion_tex", profile["erosion_tex"])
	mat.set_shader_parameter("blackbody_lut", profile["lut"])
	mat.set_shader_parameter("luma_floor", float(config.get("cracks_luma_floor", 0.045)))
	mat.set_shader_parameter("reveal_progress", 0.0)
	mat.set_shader_parameter("cool_progress", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("core_hdr", clampf(float(config.get("cracks_core_hdr", 1.88)), 1.10, 2.30))
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 48.0))
	mat.set_shader_parameter("radial_soft_inner", 0.36)
	mat.set_shader_parameter("radial_hard_outer", 0.455)
	mat.render_priority = 1
	return mat

static func _release_slam_cracks_material(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	if _slam_cracks_mat_pool.size() < 16:
		_slam_cracks_mat_pool.append(mat)

static func _spawn_slam_charred_debris(parent: Node, point: Vector3, count: int, debris_scale: float,
		rock_mat: Material, ignore_ts: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	# 1) 主抛物线喷溅焦黑碎石块
	var rocks: CPUParticles3D = CPUParticles3D.new()
	rocks.name = "SlamCharredDebrisMain"
	rocks.amount = clampi(count, 8, 56)
	rocks.lifetime = 1.55
	rocks.one_shot = true
	rocks.explosiveness = 0.96
	rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rocks.mesh = _get_rock_chunk_mesh()
	rocks.material_override = rock_mat
	rocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	rocks.emission_ring_axis = Vector3.UP
	rocks.emission_ring_height = 0.10
	rocks.emission_ring_radius = 1.05 * debris_scale
	rocks.emission_ring_inner_radius = 0.15
	rocks.direction = Vector3(0.0, 1.0, 0.0)
	rocks.spread = 68.0
	rocks.gravity = Vector3(0.0, -18.8, 0.0)
	rocks.initial_velocity_min = 4.6 * debris_scale
	rocks.initial_velocity_max = 10.6 * debris_scale
	rocks.angular_velocity_min = -480.0
	rocks.angular_velocity_max = 480.0
	rocks.scale_amount_min = 0.36 * debris_scale
	rocks.scale_amount_max = 0.92 * debris_scale
	var sc: Curve = Curve.new()
	sc.add_point(Vector2(0.0, 1.0))
	sc.add_point(Vector2(0.74, 0.96))
	sc.add_point(Vector2(1.0, 0.0))
	rocks.scale_amount_curve = sc
	_attach_node_at_global_xform(parent, rocks, Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.14))
	rocks.emitting = true
	_schedule_node_free(rocks, rocks.lifetime + 0.14, ignore_ts)

	# 2) 外圈贴地短程二次弹跳碎石（模拟碎岩落地微弹）
	var bounce_count: int = clampi(int(round(float(count) * 0.52)), 6, 26)
	var bounce_timer: SceneTreeTimer = parent.get_tree().create_timer(0.24, true, false, ignore_ts)
	bounce_timer.timeout.connect(func() -> void:
		if not is_instance_valid(parent):
			return
		var bounce: CPUParticles3D = CPUParticles3D.new()
		bounce.name = "SlamCharredDebrisBounce"
		bounce.amount = bounce_count
		bounce.lifetime = 1.25
		bounce.one_shot = true
		bounce.explosiveness = 0.92
		bounce.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bounce.mesh = _get_rock_chunk_mesh()
		bounce.material_override = rock_mat
		bounce.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		bounce.emission_ring_axis = Vector3.UP
		bounce.emission_ring_height = 0.06
		bounce.emission_ring_radius = 2.75 * debris_scale
		bounce.emission_ring_inner_radius = 1.35 * debris_scale
		bounce.direction = Vector3(0.0, 1.0, 0.0)
		bounce.spread = 54.0
		bounce.gravity = Vector3(0.0, -21.0, 0.0)
		bounce.initial_velocity_min = 2.1 * debris_scale
		bounce.initial_velocity_max = 4.6 * debris_scale
		bounce.angular_velocity_min = -360.0
		bounce.angular_velocity_max = 360.0
		bounce.scale_amount_min = 0.24 * debris_scale
		bounce.scale_amount_max = 0.60 * debris_scale
		bounce.scale_amount_curve = sc
		_attach_node_at_global_xform(parent, bounce, Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.08))
		bounce.emitting = true
		_schedule_node_free(bounce, bounce.lifetime + 0.12, ignore_ts)
	)

static func _get_fire_slam_profile() -> Dictionary:
	_ensure_slam_fire_master_resources()
	return {
		"carrier_type": &"slam",
		"element_type": &"fire",
		"wave_shader": VFX_SLAM_FIRE_WAVE_SHADER,
		"cracks_shader": VFX_SLAM_GROUND_CRACKS_SHADER,
		"wave_tex": get_slam_fire_wave_texture(),
		"cracks_tex": get_slam_ground_cracks_texture(),
		"erosion_tex": get_fire_slash_erosion_texture(),
		"smoke_tex": get_fire_slash_smoke_texture(),
		"lut": get_fire_slash_blackbody_lut(),
		"with_smoke": true,
		"smoke_ring_proc": _slam_fire_smoke_ring_proc,
		"smoke_center_proc": _slam_fire_smoke_center_proc,
		"smoke_mesh": _slam_fire_smoke_quad_mesh,
		"ember_proc": _slam_fire_ember_proc,
		"ember_mesh": _slam_fire_ember_mesh,
		"rock_mat": _slam_charred_rock_mat,
		"light_color": Color(1.0, 0.44, 0.09),
		"light_energy": 5.8,
		"light_range": 9.2,
	}

## 通用砸地载体母版入口（carrier_type = &"slam"，后续 &"lightning" 仅需替换 profile 即可直接复用全部 3D 骨架与生命周期）
static func spawn_cinematic_element_slam(parent: Node, slam_pos: Vector3, forward: Vector3,
		config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_slam_fire_master_resources()

	var profile: Dictionary = config.get("profile", {}) as Dictionary
	if profile.is_empty():
		profile = _get_fire_slam_profile()

	var fwd: Vector3 = Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw: float = atan2(-fwd.x, -fwd.z)
	var yaw_basis: Basis = Basis(Vector3.UP, yaw)

	var aoe_radius: float = maxf(float(config.get("aoe_radius", 3.8)), 1.5)
	var wave_height: float = float(config.get("wave_height", 1.88))
	var wave_dur: float = clampf(float(config.get("wave_duration", 1.00)), 0.28, 1.80)
	var pillar_dur: float = clampf(float(config.get("pillar_duration", 0.42)), 0.16, 1.00)
	var cracks_dur: float = clampf(float(config.get("cracks_duration", 1.85)), 0.60, 2.80)
	var light_dur: float = clampf(float(config.get("light_duration", profile.get("light_duration", 1.10))), 0.12, 2.00)
	var master_dur: float = maxf(float(config.get("master_duration", 2.20)), maxf(wave_dur, maxf(pillar_dur, light_dur)))
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	var with_wave: bool = bool(config.get("with_wave", profile.get("with_wave", true)))
	var with_pillar: bool = bool(config.get("with_pillar", false))
	var with_cracks: bool = bool(config.get("with_cracks", true))
	var with_debris: bool = bool(config.get("with_debris", true))
	var with_smoke: bool = bool(config.get("with_smoke", profile.get("with_smoke", true)))
	var with_embers: bool = bool(config.get("with_embers", true))
	var with_light: bool = bool(config.get("with_light", true))

	var wave_shader: Shader = profile["wave_shader"] as Shader
	var cracks_shader: Shader = profile["cracks_shader"] as Shader

	# --- 层 1A：3D 立体环形翻涌火浪（雷属性 with_wave = false 时彻底不生成任何闭合圆环/波浪圈）---
	var wave_root: Node3D = Node3D.new()
	wave_root.name = "CinematicElementSlamWave"
	wave_root.set_meta("carrier_type", profile.get("carrier_type", &"slam"))
	wave_root.set_meta("element_type", profile.get("element_type", &"fire"))
	var wave_origin: Vector3 = slam_pos + Vector3.UP * 0.02
	var start_r: float = aoe_radius * 0.24
	var start_h: float = wave_height * 0.36
	var spin_init: Basis = Basis(Vector3.UP, randf_range(0.0, TAU))
	if with_wave:
		_attach_node_at_global_xform(parent, wave_root, Transform3D(spin_init.scaled_local(Vector3(start_r, start_h, start_r)), wave_origin))
	else:
		_attach_node_at_global_xform(parent, wave_root, Transform3D(Basis.IDENTITY, wave_origin))

	var wave_mat: ShaderMaterial = null
	var wave_mi: MeshInstance3D = null
	var duck_mats: Array[ShaderMaterial] = []
	if with_wave:
		wave_mat = _acquire_slam_wave_material(wave_shader, 0, profile, config)
		wave_mi = MeshInstance3D.new()
		wave_mi.name = "SlamFireWaveBowlMesh"
		wave_mi.mesh = _get_element_slam_wave_mesh()
		wave_mi.material_override = wave_mat
		wave_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wave_root.add_child(wave_mi)
		duck_mats.append(wave_mat)

	# --- 层 1B：短促中心冲击火柱 / 天降垂直主落雷（3 面星形纵长 3D 载体）---
	var pillar_root: Node3D = null
	var pillar_mi: MeshInstance3D = null
	var pillar_mat: ShaderMaterial = null
	var is_sky_bolt: bool = (profile.get("bolt_tex", null) != null)
	var bolt_width: float = float(config.get("bolt_width", 3.4))
	var bolt_height: float = float(config.get("bolt_height", 10.8))
	var bolt_basis: Basis = Basis(Vector3.UP, randf_range(0.0, TAU))
	if with_pillar:
		pillar_mat = _acquire_slam_wave_material(wave_shader, 1, profile, config)
		pillar_root = Node3D.new()
		pillar_root.name = "SlamSkyLightningBolt" if is_sky_bolt else "SlamCenterFirePillar"
		var init_p_scale: Vector3 = Vector3(bolt_width, bolt_height, bolt_width) if is_sky_bolt else Vector3(0.68, 0.85, 0.68)
		_attach_node_at_global_xform(parent, pillar_root, Transform3D(bolt_basis.scaled_local(init_p_scale), wave_origin))
		pillar_mi = MeshInstance3D.new()
		pillar_mi.name = "SlamSkyBoltStarMesh" if is_sky_bolt else "SlamFirePillarMesh"
		pillar_mi.mesh = profile["pillar_mesh"] as Mesh if profile.get("pillar_mesh", null) != null else _get_element_slam_pillar_mesh()
		pillar_mi.material_override = pillar_mat
		pillar_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pillar_root.add_child(pillar_mi)
		duck_mats.append(pillar_mat)

	# 砸地主技能特效不注册进 ambient_vfx 清场列表，避免同帧触发火雷共鸣时被 duck_ambient_combat_vfx 在 0.06s 内吞掉隐藏

	# --- 层 2：无方框地面层（火=单层熔岩裂地，雷=双层错时非对称贴地雷网撑满 1:1 AOE）---
	if with_cracks:
		var is_dual_ground_arcs: bool = bool(profile.get("dual_ground_arcs", false))
		var base_ground_yaw: float = randf_range(0.0, TAU) if bool(profile.get("full_random_ground_yaw", false)) else randf_range(-0.35, 0.35)
		if is_dual_ground_arcs:
			# 雷砸地双层贴地雷网：前 0.25s 全范围高亮击穿，后 0.85s 断续高频窜电与噪点脆裂消散（总电弧 1.10s），暗焦底纹留存 1.70s
			var arc_span: float = aoe_radius * 2.48
			var arc_total_dur: float = clampf(float(config.get("ground_arc_duration", 1.10)), 0.50, 1.60)
			for layer_i: int in range(2):
				var layer_delay: float = 0.0 if layer_i == 0 else 0.05
				var layer_yaw: float = base_ground_yaw if layer_i == 0 else (base_ground_yaw + randf_range(1.65, 2.85))
				var layer_y: float = 0.022 if layer_i == 0 else 0.029
				var layer_char_op: float = 0.44 if layer_i == 0 else 0.0
				var layer_dur: float = cracks_dur if layer_i == 0 else arc_total_dur
				var spawn_layer: Callable = func() -> void:
					if not is_instance_valid(parent):
						return
					var g_mat: ShaderMaterial = _acquire_slam_cracks_material(cracks_shader, profile, config)
					g_mat.set_shader_parameter("char_opacity", layer_char_op)
					g_mat.set_shader_parameter("flash_pulse", 1.35)
					var g_mi: MeshInstance3D = MeshInstance3D.new()
					g_mi.name = "SlamLightningGroundArcsA" if layer_i == 0 else "SlamLightningGroundArcsB"
					g_mi.mesh = _get_element_slam_cracks_mesh()
					g_mi.material_override = g_mat
					g_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					var g_basis: Basis = yaw_basis * Basis(Vector3.UP, layer_yaw)
					_attach_node_at_global_xform(parent, g_mi, Transform3D(g_basis.scaled_local(Vector3(arc_span, 1.0, arc_span)), slam_pos + Vector3.UP * layer_y))
					var g_tw: Tween = g_mi.create_tween()
					if ignore_ts:
						g_tw.set_ignore_time_scale(true)
					g_tw.tween_method(func(elapsed_c: float) -> void:
						if not is_instance_valid(g_mi):
							return
						# 0.05s 全范围瞬间击穿，前 0.25s 保持高亮击穿，0.25s..1.10s 断续高频窜电与噪点脆裂消散
						var rev_u: float = clampf(elapsed_c / 0.05, 0.0, 1.0)
						var arc_decay_u: float = clampf((elapsed_c - 0.25) / maxf(arc_total_dur - 0.25, 0.20), 0.0, 1.0)
						var arc_norm_u: float = clampf(elapsed_c / arc_total_dur, 0.0, 1.0)
						var diss_u: float = clampf((elapsed_c - layer_dur * 0.62) / maxf(layer_dur * 0.38, 0.16), 0.0, 1.0)
						g_mat.set_shader_parameter("reveal_progress", rev_u)
						g_mat.set_shader_parameter("cool_progress", arc_decay_u)
						g_mat.set_shader_parameter("dissolve_progress", diss_u)
						g_mat.set_shader_parameter("flash_pulse", _eval_lightning_ground_flicker(arc_norm_u, elapsed_c))
					, 0.0, layer_dur, layer_dur)
					g_tw.tween_callback(func() -> void:
						if is_instance_valid(g_mi):
							g_mi.material_override = null
							g_mi.queue_free()
						_release_slam_cracks_material(g_mat)
					)
				if layer_delay <= 0.001:
					spawn_layer.call()
				else:
					var l_timer: SceneTreeTimer = parent.get_tree().create_timer(layer_delay, true, false, ignore_ts)
					l_timer.timeout.connect(spawn_layer)
		else:
			var cracks_mat: ShaderMaterial = _acquire_slam_cracks_material(cracks_shader, profile, config)
			var cracks_mi: MeshInstance3D = MeshInstance3D.new()
			cracks_mi.name = "SlamMoltenGroundCracks"
			cracks_mi.mesh = _get_element_slam_cracks_mesh()
			cracks_mi.material_override = cracks_mat
			cracks_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# 有效裂纹半径锁死在 UV 0.45，因此平面边长 = aoe_radius * 2.22 -> 0.45 * 2.22 = 1.00 * aoe_radius
			var plane_span: float = aoe_radius * 2.22
			var crack_basis: Basis = yaw_basis * Basis(Vector3.UP, base_ground_yaw)
			_attach_node_at_global_xform(parent, cracks_mi, Transform3D(crack_basis.scaled_local(Vector3(plane_span, 1.0, plane_span)), slam_pos + Vector3.UP * 0.022))

			var c_tw: Tween = cracks_mi.create_tween()
			if ignore_ts:
				c_tw.set_ignore_time_scale(true)
			c_tw.tween_method(func(elapsed_c: float) -> void:
				if not is_instance_valid(cracks_mi):
					return
				# 前 0.50s 高亮白金橙，后 1.2s~1.5s 逐渐冷却转暗红并自然侵蚀熄灭
				var rev_u: float = clampf(elapsed_c / 0.14, 0.0, 1.0)
				var cool_u: float = clampf((elapsed_c - 0.50) / maxf(cracks_dur - 0.50, 0.35), 0.0, 1.0)
				var diss_u: float = clampf((elapsed_c - cracks_dur * 0.62) / maxf(cracks_dur * 0.38, 0.25), 0.0, 1.0)
				cracks_mat.set_shader_parameter("reveal_progress", rev_u)
				cracks_mat.set_shader_parameter("cool_progress", cool_u)
				cracks_mat.set_shader_parameter("dissolve_progress", diss_u)
			, 0.0, cracks_dur, cracks_dur)
			c_tw.tween_callback(func() -> void:
				if is_instance_valid(cracks_mi):
					cracks_mi.material_override = null
					cracks_mi.queue_free()
				_release_slam_cracks_material(cracks_mat)
			)

	# --- 可选：外圈 3~5 道非对称次级小落雷（雷砸地专属差异化核心，勾勒 65%~95% AOE 边界）---
	if bool(profile.get("with_secondary_bolts", false)):
		_spawn_slam_secondary_lightning_bolts(parent, slam_pos, aoe_radius, profile, config, ignore_ts)

	# --- 层 3A：焦黑物理碎石块喷溅 + 外圈轻微落地弹跳 ---
	if with_debris:
		var rock_mat: Material = profile["rock_mat"] as Material
		var debris_count: int = int(config.get("debris_count", 34))
		var debris_scale: float = float(config.get("debris_scale", 1.32))
		_spawn_slam_charred_debris(parent, slam_pos, debris_count, debris_scale, rock_mat, ignore_ts)

	# --- 层 3B：滚涌暗灰浓烟（外缘环形浓烟 + 砸击中心浓烟，严格 Alpha 混合、低透、深度软化）---
	var smoke_ring_gp: GPUParticles3D = null
	var smoke_center_gp: GPUParticles3D = null
	if with_smoke and profile.get("smoke_ring_proc", null) != null and profile.get("smoke_mesh", null) != null:
		smoke_ring_gp = GPUParticles3D.new()
		smoke_ring_gp.name = "SlamDarkSmokeRing"
		smoke_ring_gp.emitting = false
		smoke_ring_gp.local_coords = false
		smoke_ring_gp.amount = clampi(int(config.get("smoke_ring_amount", 22)), 8, 36)
		smoke_ring_gp.lifetime = 1.65
		smoke_ring_gp.one_shot = true
		smoke_ring_gp.explosiveness = 0.88
		smoke_ring_gp.randomness = 0.34
		smoke_ring_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke_ring_gp.process_material = profile["smoke_ring_proc"] as ParticleProcessMaterial
		smoke_ring_gp.draw_pass_1 = profile["smoke_mesh"] as Mesh
		_attach_node_at_global_xform(parent, smoke_ring_gp, Transform3D(Basis.IDENTITY, slam_pos + Vector3.UP * 0.24))
		smoke_ring_gp.restart()
		smoke_ring_gp.emitting = true

		smoke_center_gp = GPUParticles3D.new()
		smoke_center_gp.name = "SlamDarkSmokeCenter"
		smoke_center_gp.emitting = false
		smoke_center_gp.local_coords = false
		smoke_center_gp.amount = clampi(int(config.get("smoke_center_amount", 12)), 4, 24)
		smoke_center_gp.lifetime = 1.55
		smoke_center_gp.one_shot = true
		smoke_center_gp.explosiveness = 0.86
		smoke_center_gp.randomness = 0.36
		smoke_center_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke_center_gp.process_material = profile["smoke_center_proc"] as ParticleProcessMaterial
		smoke_center_gp.draw_pass_1 = profile["smoke_mesh"] as Mesh
		_attach_node_at_global_xform(parent, smoke_center_gp, Transform3D(Basis.IDENTITY, slam_pos + Vector3.UP * 0.32))
		smoke_center_gp.restart()
		smoke_center_gp.emitting = true

	# --- 层 3C：高速向外向上甩出拉丝亮橙火星微粒 ---
	var ember_gp: GPUParticles3D = null
	if with_embers and profile.get("ember_proc", null) != null and profile.get("ember_mesh", null) != null:
		ember_gp = GPUParticles3D.new()
		ember_gp.name = "SlamHotEmbers"
		ember_gp.emitting = false
		ember_gp.local_coords = false
		ember_gp.amount = clampi(int(config.get("ember_amount", 44)), 12, 72)
		ember_gp.lifetime = 1.55
		ember_gp.one_shot = true
		ember_gp.explosiveness = 0.95
		ember_gp.randomness = 0.36
		ember_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ember_gp.process_material = profile["ember_proc"] as ParticleProcessMaterial
		ember_gp.draw_pass_1 = profile["ember_mesh"] as Mesh
		ember_gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		_attach_node_at_global_xform(parent, ember_gp, Transform3D(Basis.IDENTITY, slam_pos + Vector3.UP * 0.22))
		ember_gp.restart()
		ember_gp.emitting = true

		# 可选：外圈贴地落地弹跳闪烁焊花（雷属性专属，火属性不启用）
		var bounce_ember_proc: ParticleProcessMaterial = profile.get("ember_bounce_proc", null) as ParticleProcessMaterial
		if bounce_ember_proc != null:
			var bounce_amount: int = clampi(int(round(float(ember_gp.amount) * 0.55)), 10, 42)
			var bounce_mesh: Mesh = profile["ember_mesh"] as Mesh
			var b_timer: SceneTreeTimer = parent.get_tree().create_timer(0.15, true, false, ignore_ts)
			b_timer.timeout.connect(func() -> void:
				if not is_instance_valid(parent):
					return
				var bounce_gp: GPUParticles3D = GPUParticles3D.new()
				bounce_gp.name = "SlamBounceWeldSparks"
				bounce_gp.emitting = false
				bounce_gp.local_coords = false
				bounce_gp.amount = bounce_amount
				bounce_gp.lifetime = 1.15
				bounce_gp.one_shot = true
				bounce_gp.explosiveness = 0.92
				bounce_gp.randomness = 0.42
				bounce_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				bounce_gp.process_material = bounce_ember_proc
				bounce_gp.draw_pass_1 = bounce_mesh
				bounce_gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
				_attach_node_at_global_xform(parent, bounce_gp, Transform3D(Basis.IDENTITY, slam_pos + Vector3.UP * 0.10))
				bounce_gp.restart()
				bounce_gp.emitting = true
				_schedule_node_free(bounce_gp, bounce_gp.lifetime + 0.10, ignore_ts)
			)

	# --- 层 4：环境暖橙爆闪 / 瞬态冷白强闪光 ---
	var slam_light: OmniLight3D = null
	var peak_energy: float = clampf(float(config.get("light_energy", profile.get("light_energy", 5.8))), 1.5, 9.5)
	var light_flash_dur: float = float(config.get("light_flash_duration", profile.get("light_flash_duration", 0.0)))
	if with_light:
		slam_light = OmniLight3D.new()
		slam_light.name = "SlamWarmFlashLight"
		slam_light.shadow_enabled = false
		slam_light.light_color = profile["light_color"] as Color
		slam_light.light_energy = peak_energy
		slam_light.omni_range = clampf(float(config.get("light_range", profile.get("light_range", 9.2))), 4.0, 12.5)
		slam_light.omni_attenuation = 1.25
		_attach_node_at_global_xform(parent, slam_light, Transform3D(Basis.IDENTITY, slam_pos + Vector3.UP * 0.68))

	# --- 主生命周期驱动：统一放宽至 master_dur (2.2s) 防父节点硬截断 ---
	var tw: Tween = wave_root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(wave_root):
			return
		var expand_raw: float = clampf(elapsed_t / 0.25, 0.0, 1.0)
		var expand_ease: float = 1.0 - pow(1.0 - expand_raw, 3.2)
		if with_wave and wave_mat != null and is_instance_valid(wave_mi):
			if elapsed_t >= wave_dur:
				wave_mi.visible = false
			else:
				# 三段阶梯：0..0.25s 极速外推不发软 -> 0.25..0.60s 维持翻涌燃烧 -> 后 0.40s 噪点缓慢侵蚀烧尽
				var u: float = clampf(elapsed_t / wave_dur, 0.0, 1.0)
				var cur_r: float = lerpf(start_r, aoe_radius, expand_ease)
				var h_rise: float = 1.0 - pow(1.0 - clampf(elapsed_t / 0.22, 0.0, 1.0), 2.6)
				var h_settle: float = lerpf(1.0, 0.80, smoothstep(0.35, 1.0, u))
				var cur_h: float = lerpf(start_h, wave_height, h_rise) * h_settle
				var rot_b: Basis = spin_init * Basis(Vector3.UP, u * 0.55)
				wave_root.global_transform = Transform3D(rot_b.scaled_local(Vector3(cur_r, cur_h, cur_r)), wave_origin)
				wave_mat.set_shader_parameter("surge_progress", clampf(elapsed_t / 0.14, 0.0, 1.0))
				var diss_start: float = maxf(wave_dur - 0.40, 0.25)
				wave_mat.set_shader_parameter("dissolve_progress", smoothstep(diss_start, wave_dur, elapsed_t))

		if is_instance_valid(pillar_root) and pillar_mat != null:
			var pu: float = clampf(elapsed_t / pillar_dur, 0.0, 1.0)
			if pu >= 1.0:
				pillar_root.visible = false
			elif is_sky_bolt:
				# 天降主落雷：瞬时劈落 + 2~3 次锐利高频明暗闪烁后脆裂熄灭（0.38s~0.45s）
				var bw: float = lerpf(bolt_width * 0.96, bolt_width * 1.14, pu)
				pillar_root.global_transform = Transform3D(bolt_basis.scaled_local(Vector3(bw, bolt_height, bw)), wave_origin)
				pillar_mat.set_shader_parameter("surge_progress", clampf(elapsed_t / 0.045, 0.0, 1.0))
				pillar_mat.set_shader_parameter("dissolve_progress", smoothstep(0.45, 1.0, pu))
				pillar_mat.set_shader_parameter("flash_pulse", _eval_lightning_strobe_pulse(pu))
			else:
				var p_ease: float = 1.0 - pow(1.0 - pu, 2.8)
				var pr: float = lerpf(0.68, aoe_radius * 0.36, p_ease)
				var ph: float = lerpf(0.95, wave_height * 1.68, p_ease)
				pillar_root.global_transform = Transform3D(Basis(Vector3.UP, pu * 0.85).scaled_local(Vector3(pr, ph, pr)), wave_origin)
				pillar_mat.set_shader_parameter("surge_progress", clampf(pu / 0.22, 0.0, 1.0))
				pillar_mat.set_shader_parameter("dissolve_progress", smoothstep(0.24, 1.0, pu))

		if is_instance_valid(slam_light):
			if elapsed_t >= light_dur:
				slam_light.light_energy = 0.0
				slam_light.visible = false
			elif light_flash_dur > 0.001:
				# 雷属性：0.12s 瞬时强闪峰值 -> 0.12s..0.80s 微弱频闪余光衰减
				if elapsed_t < light_flash_dur:
					var fu: float = clampf(elapsed_t / light_flash_dur, 0.0, 1.0)
					var strobe_l: float = 0.80 + 0.30 * sin(elapsed_t * 145.0)
					slam_light.light_energy = maxf(0.0, peak_energy * lerpf(1.0, 0.55, fu) * strobe_l)
				else:
					var tail_u: float = clampf((elapsed_t - light_flash_dur) / maxf(light_dur - light_flash_dur, 0.10), 0.0, 1.0)
					var after_flicker: float = 0.65 + 0.35 * sin(elapsed_t * 68.0) * cos(elapsed_t * 43.0)
					slam_light.light_energy = maxf(0.0, peak_energy * 0.28 * pow(1.0 - tail_u, 1.65) * after_flicker)
			else:
				# 火属性：前 0.20s 爆发峰值 -> 0.20s..1.10s 保留柔和暖橙余光衰减
				var flicker: float = 1.0 + 0.18 * sin(elapsed_t * 72.0) * cos(elapsed_t * 43.0)
				var light_env: float = 1.0
				if elapsed_t < 0.20:
					light_env = lerpf(1.0, 0.82, elapsed_t / 0.20)
				else:
					var tail_f: float = clampf((elapsed_t - 0.20) / maxf(light_dur - 0.20, 0.15), 0.0, 1.0)
					light_env = 0.62 * pow(1.0 - tail_f, 1.55)
				slam_light.light_energy = maxf(0.0, peak_energy * light_env * flicker)
				slam_light.global_position = slam_pos + Vector3.UP * lerpf(0.68, 1.15, expand_ease)
	, 0.0, master_dur, master_dur)

	tw.tween_callback(func() -> void:
		if is_instance_valid(smoke_ring_gp):
			smoke_ring_gp.emitting = false
			smoke_ring_gp.queue_free()
		if is_instance_valid(smoke_center_gp):
			smoke_center_gp.emitting = false
			smoke_center_gp.queue_free()
		if is_instance_valid(ember_gp):
			ember_gp.emitting = false
			ember_gp.queue_free()
		if is_instance_valid(slam_light):
			slam_light.queue_free()
		if is_instance_valid(pillar_mi):
			pillar_mi.material_override = null
		if is_instance_valid(pillar_root):
			pillar_root.queue_free()
		if is_instance_valid(wave_mi):
			wave_mi.material_override = null
		if is_instance_valid(wave_root):
			wave_root.queue_free()
		if wave_mat != null:
			_release_slam_wave_material(wave_mat, 0)
		if pillar_mat != null:
			_release_slam_wave_material(pillar_mat, 1)
	)
	return wave_root

static func spawn_cinematic_fire_slam(parent: Node, slam_pos: Vector3, forward: Vector3,
		config: Dictionary = {}) -> Node3D:
	var cfg: Dictionary = config.duplicate()
	if not cfg.has("profile"):
		cfg["profile"] = _get_fire_slam_profile()
	return spawn_cinematic_element_slam(parent, slam_pos, forward, cfg)

# ==============================================================================
# 13B. 通用砸地载体母版 — &"lightning" 蓝白落雷克隆配置（1:1 复用火母版骨架与 AOE 半径）
# ==============================================================================

static func _get_element_slam_bolt_star_mesh() -> ArrayMesh:
	if _element_slam_bolt_star_mesh != null:
		return _element_slam_bolt_star_mesh
	# 3 面星形纵长 3D 载体（每片夹角 60°，UV.y = 0 在天顶、UV.y = 1 在砸地接地点）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var phases: Array[float] = [0.00, 0.37, 0.71]
	var weights: Array[float] = [1.00, 0.90, 0.85]
	for p_i: int in range(3):
		var ang: float = float(p_i) * (PI / 3.0)
		var right_v: Vector3 = Vector3(cos(ang), 0.0, sin(ang)) * 0.5
		var norm_v: Vector3 = Vector3(-sin(ang), 0.0, cos(ang))
		var vcol: Color = Color(phases[p_i], 0.0, 0.0, weights[p_i])
		var p_bl: Vector3 = -right_v + Vector3(0.0, -0.04, 0.0)
		var p_br: Vector3 = right_v + Vector3(0.0, -0.04, 0.0)
		var p_tr: Vector3 = right_v + Vector3(0.0, 1.00, 0.0)
		var p_tl: Vector3 = -right_v + Vector3(0.0, 1.00, 0.0)
		st.set_color(vcol); st.set_normal(norm_v); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_color(vcol); st.set_normal(norm_v); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_tl)
		st.set_color(vcol); st.set_normal(norm_v); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)
		st.set_color(vcol); st.set_normal(norm_v); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
		st.set_color(vcol); st.set_normal(norm_v); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)
		st.set_color(vcol); st.set_normal(norm_v); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_br)
	_element_slam_bolt_star_mesh = st.commit()
	return _element_slam_bolt_star_mesh

static func _ensure_slam_lightning_master_resources() -> void:
	_ensure_slam_fire_master_resources()
	if _slam_lightning_weld_mat != null and _slam_lightning_weld_proc != null and _slam_lightning_weld_bounce_proc != null:
		return

	# 高温金属焊花材质（shader_role = 3，极细白金/浅蓝亮丝 + 高频闪烁）
	_slam_lightning_weld_mat = ShaderMaterial.new()
	_slam_lightning_weld_mat.shader = VFX_SLAM_LIGHTNING_WAVE_SHADER
	_slam_lightning_weld_mat.set_shader_parameter("shader_role", 3)
	_slam_lightning_weld_mat.set_shader_parameter("blackbody_lut", get_lightning_slash_lut())
	_slam_lightning_weld_mat.render_priority = 6

	var wst: SurfaceTool = SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = 0.007
	var hh: float = 0.092
	for plane_i: int in range(2):
		var rx: Vector3 = Vector3(hw, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, hw)
		var uy: Vector3 = Vector3(0.0, hh, 0.0)
		var p_bl: Vector3 = -rx - uy
		var p_br: Vector3 = rx - uy
		var p_tr: Vector3 = rx + uy
		var p_tl: Vector3 = -rx + uy
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(0.0, 1.0)); wst.add_vertex(p_bl)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(0.0, 0.0)); wst.add_vertex(p_tl)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(1.0, 0.0)); wst.add_vertex(p_tr)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(0.0, 1.0)); wst.add_vertex(p_bl)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(1.0, 0.0)); wst.add_vertex(p_tr)
		wst.set_color(Color.WHITE); wst.set_uv(Vector2(1.0, 1.0)); wst.add_vertex(p_br)
	_slam_lightning_weld_mesh = wst.commit()
	_slam_lightning_weld_mesh.surface_set_material(0, _slam_lightning_weld_mat)

	var weld_grad: Gradient = Gradient.new()
	weld_grad.offsets = PackedFloat32Array([0.0, 0.16, 0.65, 1.0])
	weld_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.00),
		Color(0.84, 0.95, 1.0, 1.00),
		Color(0.36, 0.78, 1.0, 0.86),
		Color(0.08, 0.36, 0.85, 0.00),
	])
	var weld_ramp: GradientTexture1D = GradientTexture1D.new()
	weld_ramp.gradient = weld_grad

	# 主四散高速高温金属焊花
	_slam_lightning_weld_proc = ParticleProcessMaterial.new()
	_slam_lightning_weld_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_slam_lightning_weld_proc.emission_ring_axis = Vector3.UP
	_slam_lightning_weld_proc.emission_ring_height = 0.24
	_slam_lightning_weld_proc.emission_ring_radius = 1.45
	_slam_lightning_weld_proc.emission_ring_inner_radius = 0.18
	_slam_lightning_weld_proc.direction = Vector3(0.0, 0.62, 0.0)
	_slam_lightning_weld_proc.spread = 82.0
	_slam_lightning_weld_proc.radial_velocity_min = 6.2
	_slam_lightning_weld_proc.radial_velocity_max = 15.5
	_slam_lightning_weld_proc.initial_velocity_min = 6.5
	_slam_lightning_weld_proc.initial_velocity_max = 15.8
	_slam_lightning_weld_proc.gravity = Vector3(0.0, -17.5, 0.0)
	_slam_lightning_weld_proc.damping_min = 2.8
	_slam_lightning_weld_proc.damping_max = 5.6
	_slam_lightning_weld_proc.scale_min = 0.68
	_slam_lightning_weld_proc.scale_max = 1.32
	_slam_lightning_weld_proc.color_ramp = weld_ramp

	# 外圈落地弹跳闪烁焊花
	_slam_lightning_weld_bounce_proc = ParticleProcessMaterial.new()
	_slam_lightning_weld_bounce_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_slam_lightning_weld_bounce_proc.emission_ring_axis = Vector3.UP
	_slam_lightning_weld_bounce_proc.emission_ring_height = 0.08
	_slam_lightning_weld_bounce_proc.emission_ring_radius = 3.20
	_slam_lightning_weld_bounce_proc.emission_ring_inner_radius = 1.25
	_slam_lightning_weld_bounce_proc.direction = Vector3(0.0, 0.85, 0.0)
	_slam_lightning_weld_bounce_proc.spread = 68.0
	_slam_lightning_weld_bounce_proc.radial_velocity_min = 2.4
	_slam_lightning_weld_bounce_proc.radial_velocity_max = 6.4
	_slam_lightning_weld_bounce_proc.initial_velocity_min = 3.2
	_slam_lightning_weld_bounce_proc.initial_velocity_max = 7.4
	_slam_lightning_weld_bounce_proc.gravity = Vector3(0.0, -19.5, 0.0)
	_slam_lightning_weld_bounce_proc.damping_min = 3.2
	_slam_lightning_weld_bounce_proc.damping_max = 6.2
	_slam_lightning_weld_bounce_proc.scale_min = 0.56
	_slam_lightning_weld_bounce_proc.scale_max = 1.12
	_slam_lightning_weld_bounce_proc.color_ramp = weld_ramp

## 高压放电 2~3 次锐利高频明暗闪烁曲线（主击炸亮 -> 3 次短促明暗回击闪 -> 脆裂熄灭）
static func _eval_lightning_strobe_pulse(u: float) -> float:
	if u < 0.16:
		return 1.38
	if u < 0.26:
		return 0.22
	if u < 0.42:
		return 1.26
	if u < 0.52:
		return 0.24
	if u < 0.66:
		return 1.12
	if u < 0.76:
		return 0.28
	if u < 0.86:
		return 0.86
	return lerpf(0.68, 0.0, clampf((u - 0.86) / 0.14, 0.0, 1.0))

## 贴地雷网断续高频窜电衰减脉动（前 0.25s 高亮击穿，后段保持衰减中的断续高频窜电）
static func _eval_lightning_ground_flicker(norm_u: float, elapsed_s: float) -> float:
	if norm_u < 0.23:
		return 1.22 + 0.18 * sin(elapsed_s * 120.0)
	var decay: float = clampf(1.0 - (norm_u - 0.23) / 0.77, 0.0, 1.0)
	var pulse_wave: float = 0.52 + 0.48 * sin(elapsed_s * 54.0) * cos(elapsed_s * 33.0)
	var crisp_burst: float = 1.0 if pulse_wave > 0.34 else 0.24
	return lerpf(0.18, 1.18, decay) * crisp_burst

## 外圈非对称次级小落雷：砸地后 0.06s~0.28s 陆续补劈 3~5 道，每道 0.32s~0.42s（形成约 0.7s 连锁落雷感）
static func _spawn_slam_secondary_lightning_bolts(parent: Node, slam_pos: Vector3, aoe_radius: float,
		profile: Dictionary, config: Dictionary, ignore_ts: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var bolt_count: int = clampi(int(config.get("secondary_bolt_count", randi_range(3, 5))), 3, 5)
	var base_ang: float = randf_range(0.0, TAU)
	var wave_shader: Shader = profile["wave_shader"] as Shader
	var bolt_mesh: Mesh = profile["pillar_mesh"] as Mesh
	var spark_mesh: Mesh = profile.get("ember_mesh", null) as Mesh
	var spark_proc: ParticleProcessMaterial = profile.get("ember_bounce_proc", null) as ParticleProcessMaterial

	for i: int in range(bolt_count):
		var sector_ang: float = base_ang + (float(i) / float(bolt_count)) * TAU + randf_range(-0.42, 0.42)
		var dist_r: float = aoe_radius * randf_range(0.65, 0.95)
		var strike_pos: Vector3 = slam_pos + Vector3(cos(sector_ang) * dist_r, 0.02, sin(sector_ang) * dist_r)
		var step_delay: float = lerpf(0.06, 0.28, float(i) / float(maxi(bolt_count - 1, 1)))
		var delay_s: float = clampf(step_delay + randf_range(-0.02, 0.02), 0.06, 0.28)
		var scale_f: float = randf_range(0.45, 0.65)
		var sub_w: float = 3.8 * scale_f
		var sub_h: float = 11.0 * scale_f
		var sub_dur: float = randf_range(0.32, 0.42)
		var tilt_x: float = deg_to_rad(randf_range(-11.0, 11.0))
		var tilt_z: float = deg_to_rad(randf_range(-11.0, 11.0))
		var sub_basis: Basis = Basis(Vector3.UP, randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)

		var t_sub: SceneTreeTimer = parent.get_tree().create_timer(delay_s, true, false, ignore_ts)
		t_sub.timeout.connect(func() -> void:
			if not is_instance_valid(parent):
				return
			var sub_mat: ShaderMaterial = _acquire_slam_wave_material(wave_shader, 1, profile, {
				"core_hdr": 1.92,
				"depth_softness": 0.24,
			})
			var sub_root: Node3D = Node3D.new()
			sub_root.name = "SlamSecondaryLightningBolt"
			_attach_node_at_global_xform(parent, sub_root, Transform3D(sub_basis.scaled_local(Vector3(sub_w, sub_h, sub_w)), strike_pos))
			var sub_mi: MeshInstance3D = MeshInstance3D.new()
			sub_mi.mesh = bolt_mesh
			sub_mi.material_override = sub_mat
			sub_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sub_root.add_child(sub_mi)

			# 极小落地电花，自然勾勒外围落雷点
			if spark_mesh != null and spark_proc != null:
				var sp_gp: GPUParticles3D = GPUParticles3D.new()
				sp_gp.name = "SlamSecondaryBoltSparks"
				sp_gp.emitting = false
				sp_gp.local_coords = false
				sp_gp.amount = 10
				sp_gp.lifetime = 0.55
				sp_gp.one_shot = true
				sp_gp.explosiveness = 0.96
				sp_gp.randomness = 0.40
				sp_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				sp_gp.process_material = spark_proc
				sp_gp.draw_pass_1 = spark_mesh
				sp_gp.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
				_attach_node_at_global_xform(parent, sp_gp, Transform3D(Basis.IDENTITY, strike_pos + Vector3.UP * 0.08))
				sp_gp.restart()
				sp_gp.emitting = true
				_schedule_node_free(sp_gp, sp_gp.lifetime + 0.08, ignore_ts)

			var s_tw: Tween = sub_root.create_tween()
			if ignore_ts:
				s_tw.set_ignore_time_scale(true)
			s_tw.tween_method(func(el: float) -> void:
				if not is_instance_valid(sub_root):
					return
				var su: float = clampf(el / sub_dur, 0.0, 1.0)
				sub_mat.set_shader_parameter("surge_progress", clampf(su / 0.16, 0.0, 1.0))
				sub_mat.set_shader_parameter("dissolve_progress", smoothstep(0.32, 1.0, su))
				sub_mat.set_shader_parameter("flash_pulse", _eval_lightning_strobe_pulse(su))
			, 0.0, sub_dur, sub_dur)
			s_tw.tween_callback(func() -> void:
				if is_instance_valid(sub_mi):
					sub_mi.material_override = null
				if is_instance_valid(sub_root):
					sub_root.queue_free()
				_release_slam_wave_material(sub_mat, 1)
			)
		)

static func _get_lightning_slam_profile() -> Dictionary:
	_ensure_slam_lightning_master_resources()
	return {
		"carrier_type": &"slam",
		"element_type": &"lightning",
		"wave_shader": VFX_SLAM_LIGHTNING_WAVE_SHADER,
		"cracks_shader": VFX_SLAM_LIGHTNING_GROUND_SHADER,
		"wave_tex": get_lightning_slash_arc_texture(),
		"bolt_tex": get_slam_lightning_bolt_texture(),
		"cracks_tex": get_slam_lightning_ground_arcs_texture(),
		"char_cracks_tex": get_slam_ground_cracks_texture(),
		"erosion_tex": get_lightning_slash_jitter_texture(),
		"smoke_tex": null,
		"lut": get_lightning_slash_lut(),
		"pillar_mesh": _get_element_slam_bolt_star_mesh(),
		"with_wave": false,
		"dual_ground_arcs": true,
		"with_secondary_bolts": true,
		"full_random_ground_yaw": true,
		"with_smoke": false,
		"smoke_ring_proc": null,
		"smoke_center_proc": null,
		"smoke_mesh": null,
		"ember_proc": _slam_lightning_weld_proc,
		"ember_bounce_proc": _slam_lightning_weld_bounce_proc,
		"ember_mesh": _slam_lightning_weld_mesh,
		"rock_mat": _slam_charred_rock_mat,
		"light_color": Color(0.56, 0.86, 1.00),
		"light_energy": 7.6,
		"light_range": 10.6,
		"light_flash_duration": 0.12,
		"light_duration": 0.80,
	}

static func spawn_cinematic_lightning_slam(parent: Node, slam_pos: Vector3, forward: Vector3,
		config: Dictionary = {}) -> Node3D:
	var cfg: Dictionary = config.duplicate()
	if not cfg.has("profile"):
		cfg["profile"] = _get_lightning_slam_profile()
	cfg["with_wave"] = false
	if not cfg.has("with_pillar"):
		cfg["with_pillar"] = true
	if not cfg.has("pillar_duration"):
		cfg["pillar_duration"] = 0.42
	if not cfg.has("wave_duration"):
		cfg["wave_duration"] = 0.45
	if not cfg.has("master_duration"):
		cfg["master_duration"] = 2.20
	if not cfg.has("with_smoke"):
		cfg["with_smoke"] = false
	return spawn_cinematic_element_slam(parent, slam_pos, forward, cfg)

# ==============================================================================
# 14. 固态冰晶穿刺与 360° 冰封砸地（仅斩马刀槽位 2 专属）管线
# 严格对齐已定稿 vfx_ice_slash_wave.gdshader 固态磨砂冰层范式：
# - blend_mix 固态冰层、低 HDR、#F2FFFF/#B5F7F2/#8CEEE8/#2B7A8C/#1D5B6E 固定色盘
# - 彻底禁止细长白线火花粒子；仅用 3D 棱形碎冰碴 + 片状雪屑 + 低沉冷白寒雾
# - 外层容器自动 queue_free() 统一放宽至 2.2s
# ==============================================================================

static func spawn_cinematic_ice_pierce_ring(parent: Node, center_pos: Vector3, normal_dir: Vector3,
		size_m: float = 1.45, duration: float = 0.30, config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ice_slash_master_resources()

	var n_dir: Vector3 = normal_dir.normalized() if normal_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var up_ref: Vector3 = Vector3.UP if absf(n_dir.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var ring_basis: Basis = Basis.looking_at(n_dir, up_ref)
	var cone_depth: float = float(config.get("cone_depth", 0.44))
	var advance_dist: float = float(config.get("advance_dist", 0.28))
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))

	var ring_root: Node3D = Node3D.new()
	ring_root.name = "PierceBrokenFrostRing"
	var init_s: float = size_m * 0.38
	_attach_node_at_global_xform(parent, ring_root, Transform3D(ring_basis.scaled_local(Vector3(init_s, init_s, maxf(cone_depth * 0.5, 0.06))), center_pos))

	var ring_mat: ShaderMaterial = ShaderMaterial.new()
	ring_mat.shader = VFX_SWORD_PIERCE_ICE_SHADER
	ring_mat.set_shader_parameter("shader_role", 4)
	ring_mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
	ring_mat.set_shader_parameter("ice_lut", get_ice_slash_lut())
	ring_mat.set_shader_parameter("core_hdr", clampf(float(config.get("core_hdr", 1.12)), 1.00, 1.24))
	ring_mat.set_shader_parameter("depth_softness", 0.20)
	ring_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	ring_mat.set_shader_parameter("dissolve_progress", 0.0)
	ring_mat.render_priority = 4

	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.name = "BrokenFrostRingMesh"
	ring_mi.mesh = _get_element_pierce_dual_ring_mesh()
	ring_mi.material_override = ring_mat
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_root.add_child(ring_mi)
	register_ambient_combat_vfx(ring_root, [ring_mat], false)

	var tw: Tween = ring_root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(ring_root):
			return
		var ease_u: float = 1.0 - pow(1.0 - u, 2.4)
		var cur_s: float = lerpf(size_m * 0.40, size_m * 1.00, ease_u)
		var cur_d: float = maxf(lerpf(cone_depth * 0.50, cone_depth * 0.92, ease_u), 0.04)
		var cur_pos: Vector3 = center_pos + n_dir * (advance_dist * ease_u)
		ring_root.global_transform = Transform3D(ring_basis.scaled_local(Vector3(cur_s, cur_s, cur_d)), cur_pos)
		ring_mat.set_shader_parameter("dissolve_progress", smoothstep(0.28, 1.0, u))
	, 0.0, 1.0, duration)
	tw.tween_callback(func() -> void:
		if is_instance_valid(ring_root):
			ring_root.queue_free())
	return ring_root

static func spawn_cinematic_ice_pierce(parent: Node, start_pos: Vector3, direction: Vector3,
		config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ice_slash_master_resources()

	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var lance_basis: Basis = Basis.looking_at(dir, up_ref)

	var is_finisher: bool = bool(config.get("is_finisher", false))
	var is_companion: bool = bool(config.get("is_companion", false))
	var length_m: float = float(config.get("length", 5.4 if is_finisher else 3.8))
	var width_m: float = float(config.get("width", 2.15 if is_finisher else 1.14))
	var advance_m: float = float(config.get("advance", 0.52 if is_finisher else 0.34))
	var total_dur: float = clampf(float(config.get("duration", 0.68 if is_finisher else 0.48)), 0.42, 0.80)
	var thrust_dur: float = clampf(float(config.get("thrust_duration", 0.09 if is_finisher else 0.075)), 0.05, 0.14)
	var freeze_hold: float = clampf(float(config.get("freeze_hold", 0.16 if is_finisher else 0.13)), 0.12, 0.18)
	var hold_until: float = minf(thrust_dur + freeze_hold, total_dur * 0.68)
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	var with_ring: bool = bool(config.get("with_ring", not is_companion))
	var with_burst: bool = bool(config.get("with_burst", not is_companion))
	var with_particles: bool = bool(config.get("with_particles", not is_companion))
	var with_light: bool = bool(config.get("with_light", not is_companion))
	var container_life: float = maxf(float(config.get("container_life", 2.2)), 2.2)

	var container: Node3D = Node3D.new()
	container.name = "CinematicIcePierceFinisher" if is_finisher else "CinematicIcePierce"
	_attach_node_at_global_xform(parent, container, Transform3D(lance_basis, start_pos))

	# 1) 固态棱面冰晶主矛（tex_sword_pierce_ice_spear_gray.png 不滚动，峰值凝滞后大块多边形剥落）
	var spear_pivot: Node3D = Node3D.new()
	spear_pivot.name = "IceSpearPivot"
	spear_pivot.scale = Vector3(width_m, width_m, length_m)
	container.add_child(spear_pivot)

	var lance_mat: ShaderMaterial = ShaderMaterial.new()
	lance_mat.shader = VFX_SWORD_PIERCE_ICE_SHADER
	lance_mat.set_shader_parameter("shader_role", 0)
	lance_mat.set_shader_parameter("ice_spear_tex", get_sword_pierce_ice_spear_texture())
	lance_mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
	lance_mat.set_shader_parameter("ice_lut", get_ice_slash_lut())
	lance_mat.set_shader_parameter("dark_floor", 0.048)
	lance_mat.set_shader_parameter("crystal_tile_u", float(config.get("crystal_tile_u", 2.15)))
	lance_mat.set_shader_parameter("crystal_tile_v", float(config.get("crystal_tile_v", 1.35)))
	lance_mat.set_shader_parameter("flow_speed_a", 0.08)
	lance_mat.set_shader_parameter("flow_speed_b", 0.14)
	lance_mat.set_shader_parameter("refraction_strength", 0.010)
	lance_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	lance_mat.set_shader_parameter("thrust_head", 0.12)
	lance_mat.set_shader_parameter("thrust_tail", 0.0)
	lance_mat.set_shader_parameter("dissolve_progress", 0.0)
	lance_mat.set_shader_parameter("freeze_glint", 0.0)
	lance_mat.set_shader_parameter("core_hdr", clampf(float(config.get("core_hdr", 1.14)), 1.00, 1.24))
	lance_mat.set_shader_parameter("depth_softness", 0.22)
	lance_mat.render_priority = 4

	var lance_mi: MeshInstance3D = MeshInstance3D.new()
	lance_mi.name = "PierceIceSpearMesh"
	lance_mi.mesh = _get_element_pierce_carrier_mesh()
	lance_mi.material_override = lance_mat
	lance_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spear_pivot.add_child(lance_mi)

	# 2) 冷白定向星芒爆闪（tex_sword_pierce_burst_gray.png）
	var burst_pivot: Node3D = null
	var burst_mat: ShaderMaterial = null
	var burst_offset: float = float(config.get("burst_offset", 0.18 if is_finisher else 0.14))
	var burst_w: float = float(config.get("burst_width", 2.45 if is_finisher else 1.20))
	var burst_len: float = float(config.get("burst_length", 3.10 if is_finisher else 1.56))
	var burst_dur: float = clampf(float(config.get("burst_duration", 0.34 if is_finisher else 0.24)), 0.14, total_dur)
	if with_burst:
		burst_mat = ShaderMaterial.new()
		burst_mat.shader = VFX_SWORD_PIERCE_ICE_SHADER
		burst_mat.set_shader_parameter("shader_role", 1)
		burst_mat.set_shader_parameter("burst_tex", get_sword_pierce_burst_texture())
		burst_mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
		burst_mat.set_shader_parameter("ice_lut", get_ice_slash_lut())
		burst_mat.set_shader_parameter("dark_floor", 0.048)
		burst_mat.set_shader_parameter("core_hdr", 1.14)
		burst_mat.set_shader_parameter("burst_intensity", float(config.get("burst_intensity", 1.16 if is_finisher else 1.08)))
		burst_mat.set_shader_parameter("depth_softness", 0.22)
		burst_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		burst_mat.set_shader_parameter("dissolve_progress", 0.0)
		burst_mat.render_priority = 4

		burst_pivot = Node3D.new()
		burst_pivot.name = "IcePierceBurstPivot"
		burst_pivot.position = Vector3(0.0, 0.0, -burst_offset)
		container.add_child(burst_pivot)

		var b_mesh: ArrayMesh = _get_element_pierce_burst_mesh()
		for bi: int in range(2):
			var bmi: MeshInstance3D = MeshInstance3D.new()
			bmi.mesh = b_mesh
			bmi.material_override = burst_mat
			bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if bi == 1:
				bmi.rotation = Vector3(0.0, 0.0, PI * 0.25)
				bmi.scale = Vector3(0.86, 0.86, 0.88)
			burst_pivot.add_child(bmi)

	var duck_mats: Array[ShaderMaterial] = [lance_mat]
	if burst_mat != null:
		duck_mats.append(burst_mat)
	register_ambient_combat_vfx(container, duck_mats, false)

	# 2B) 紧凑肩宽垂直破空断续碎霜细弧（无脚底水平环，alpha 0.45~0.55）
	if with_ring:
		var ring_size: float = float(config.get("cone_ring_size", 1.95 if is_finisher else 1.12))
		var ring_depth: float = float(config.get("cone_depth", 0.58 if is_finisher else 0.42))
		var ring_pos: Vector3 = start_pos + dir * float(config.get("ring_offset", length_m * 0.18))
		spawn_cinematic_ice_pierce_ring(parent, ring_pos, dir, ring_size, clampf(total_dur * 0.62, 0.24, 0.44), {
			"cone_depth": ring_depth,
			"advance_dist": advance_m * 0.60,
			"core_hdr": 1.12,
			"ignore_time_scale": ignore_ts,
		})

	# 3) 粒子层：3D 棱形碎冰碴 + 片状雪屑 + 极轻下沉冷白寒雾（零细长白线火花）
	if with_particles:
		var shard_amt: int = clampi(int(config.get("shard_amount", 10 if is_finisher else 3)), 0, 48)
		var shard_life: float = clampf(float(config.get("shard_lifetime", 1.36 if is_finisher else 1.18)), 0.95, 1.52)
		if shard_amt > 0:
			var shard_gp: GPUParticles3D = GPUParticles3D.new()
			shard_gp.name = "IcePierceShards"
			shard_gp.emitting = false
			shard_gp.local_coords = false
			shard_gp.amount = shard_amt
			shard_gp.lifetime = shard_life
			shard_gp.one_shot = true
			shard_gp.explosiveness = 0.92
			shard_gp.randomness = 0.45
			shard_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var spm: ParticleProcessMaterial = _ice_slash_shard_proc.duplicate() as ParticleProcessMaterial
			spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
			spm.emission_box_extents = Vector3(0.22 if is_finisher else 0.12, 0.22 if is_finisher else 0.12, length_m * 0.28)
			spm.direction = Vector3(0.0, 0.12, -1.0).normalized()
			spm.spread = 46.0 if is_finisher else 34.0
			spm.initial_velocity_min = 4.2 if is_finisher else 3.0
			spm.initial_velocity_max = 11.2 if is_finisher else 7.8
			spm.scale_min = 0.65 if is_finisher else 0.48
			spm.scale_max = 1.45 if is_finisher else 1.05
			shard_gp.process_material = spm
			shard_gp.draw_pass_1 = _ice_slash_shard_mesh
			shard_gp.position = Vector3(0.0, 0.0, -length_m * 0.35)
			container.add_child(shard_gp)
			shard_gp.restart()
			shard_gp.emitting = true
			register_ambient_combat_vfx(shard_gp, [], true)

		var flake_amt: int = clampi(int(config.get("flake_amount", 3 if is_finisher else 0)), 0, 24)
		if flake_amt > 0:
			var flake_gp: GPUParticles3D = GPUParticles3D.new()
			flake_gp.name = "IcePierceFlakes"
			flake_gp.emitting = false
			flake_gp.local_coords = false
			flake_gp.amount = flake_amt
			flake_gp.lifetime = clampf(shard_life * 0.96, 1.05, 1.48)
			flake_gp.one_shot = true
			flake_gp.explosiveness = 0.88
			flake_gp.randomness = 0.46
			flake_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flake_gp.process_material = _ice_frost_flake_proc
			flake_gp.draw_pass_1 = _ice_frost_flake_quad_mesh
			flake_gp.position = Vector3(0.0, 0.0, -length_m * 0.32)
			container.add_child(flake_gp)
			flake_gp.restart()
			flake_gp.emitting = true
			register_ambient_combat_vfx(flake_gp, [], true)

		var mist_amt: int = clampi(int(config.get("mist_amount", 10 if is_finisher else 4)), 2, 20)
		var mist_gp: GPUParticles3D = GPUParticles3D.new()
		mist_gp.name = "IcePierceLightMist"
		mist_gp.emitting = false
		mist_gp.local_coords = false
		mist_gp.amount = mist_amt
		mist_gp.lifetime = clampf(float(config.get("mist_lifetime", 1.45 if is_finisher else 1.24)), 1.15, 1.52)
		mist_gp.one_shot = true
		mist_gp.explosiveness = 0.84
		mist_gp.randomness = 0.42
		mist_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mist_gp.process_material = _ice_slash_mist_proc
		mist_gp.draw_pass_1 = _ice_slash_mist_quad_mesh
		mist_gp.position = Vector3(0.0, -0.06, -length_m * 0.25)
		container.add_child(mist_gp)
		mist_gp.restart()
		mist_gp.emitting = true
		register_ambient_combat_vfx(mist_gp, [], true)

	# 4) 轻柔青白 OmniLight3D
	var peak_light: float = clampf(float(config.get("light_energy", 3.4 if is_finisher else 1.9)), 0.8, 4.6)
	var light_range: float = clampf(float(config.get("light_range", 6.0 if is_finisher else 3.8)), 2.4, 7.6)
	var thrust_light: OmniLight3D = null
	if with_light:
		thrust_light = OmniLight3D.new()
		thrust_light.name = "IcePierceLight"
		thrust_light.shadow_enabled = false
		thrust_light.light_color = Color(0.62, 0.96, 0.94)
		thrust_light.light_energy = peak_light
		thrust_light.omni_range = light_range
		thrust_light.omni_attenuation = 1.22
		thrust_light.position = Vector3(0.0, 0.0, -(1.10 if is_finisher else 0.72))
		container.add_child(thrust_light)

	var shatter_shards_fired: Array[bool] = [false]
	var tw: Tween = container.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(container):
			return
		var thrust_raw: float = clampf(el / thrust_dur, 0.0, 1.0)
		var thrust_eased: float = 1.0 - pow(1.0 - thrust_raw, 2.5)
		var head_val: float = lerpf(0.12, 1.08, thrust_eased)

		var freeze_g: float = 0.0
		if el >= thrust_dur * 0.85 and el <= hold_until + 0.03:
			var fu: float = clampf((el - thrust_dur * 0.85) / maxf(hold_until - thrust_dur * 0.85 + 0.03, 0.02), 0.0, 1.0)
			freeze_g = sin(fu * PI)

		var tail_val: float = 0.0
		var diss_val: float = 0.0
		if el > hold_until:
			var p_shatter_amt: int = clampi(int(config.get("shatter_shard_amount", 5 if is_finisher else 0)), 0, 24)
			if p_shatter_amt > 0 and not shatter_shards_fired[0] and with_particles:
				shatter_shards_fired[0] = true
				_spawn_ice_slash_bounce_shards(container, start_pos + dir * (length_m * 0.52), (dir * 0.65 + Vector3.UP * 0.45).normalized(), p_shatter_amt, 1.24)
			var du: float = clampf((el - hold_until) / maxf(total_dur - hold_until, 0.05), 0.0, 1.0)
			diss_val = pow(du, 0.90)
			tail_val = lerpf(0.0, 0.48, pow(du, 1.25))

		var cur_len: float = lerpf(length_m * 0.84, length_m * 1.04, thrust_eased)
		spear_pivot.position = Vector3(0.0, 0.0, -advance_m * thrust_eased)
		spear_pivot.scale = Vector3(width_m, width_m, cur_len)

		lance_mat.set_shader_parameter("thrust_head", head_val)
		lance_mat.set_shader_parameter("thrust_tail", tail_val)
		lance_mat.set_shader_parameter("dissolve_progress", diss_val)
		lance_mat.set_shader_parameter("freeze_glint", freeze_g)

		if is_instance_valid(burst_pivot) and burst_mat != null:
			var bu: float = clampf(el / burst_dur, 0.0, 1.0)
			if bu >= 1.0:
				burst_pivot.visible = false
			else:
				var b_ease: float = 1.0 - pow(1.0 - bu, 2.4)
				var bw: float = lerpf(burst_w * 0.65, burst_w * 1.12, b_ease)
				var bl: float = lerpf(burst_len * 0.62, burst_len * 1.16, b_ease)
				burst_pivot.position = Vector3(0.0, 0.0, -(advance_m * thrust_eased + burst_offset))
				burst_pivot.scale = Vector3(bw, bw, bl)
				burst_mat.set_shader_parameter("dissolve_progress", smoothstep(0.24, 1.0, bu))
				burst_mat.set_shader_parameter("freeze_glint", freeze_g)

		if is_instance_valid(thrust_light):
			var lu: float = clampf(el / maxf(hold_until + 0.14, 0.18), 0.0, 1.0)
			thrust_light.light_energy = maxf(0.0, peak_light * (1.0 + freeze_g * 0.22) * pow(1.0 - lu, 1.6))
			if lu >= 1.0:
				thrust_light.visible = false
	, 0.0, total_dur, total_dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(spear_pivot):
			spear_pivot.visible = false
		if is_instance_valid(burst_pivot):
			burst_pivot.visible = false
		if is_instance_valid(thrust_light):
			thrust_light.visible = false)

	_schedule_node_free(container, container_life, ignore_ts)
	return container

## 斩马刀槽位 2 专属：唯一 360° 冰封重砸（1:1 咬死 AOE 半径）
## - 沿 AOE 边缘向外斜向刺出的 3D 多面体错落尖锐冰刺/冰墙簇（绝非平滑发光圆环呼啦圈，绝非彩色方块）
## - 地面贴地冰裂霜花图（tex_slam_ice_frost_cracks_gray.png + 数学径向遮罩 0.42~0.46 外硬压 alpha=0，零方框）
## - 重型 3D 碎冰块 + 暗炭灰碎石 + 厚实低沉冷白寒雾 + 细小雪屑 + 青白动态光
## - 节奏：瞬结（0.08s）-> 冻结定格 0.25s~0.35s -> 冰刺簇大块崩碎飞溅至 1.0s~1.2s -> 冰裂/碎冰/寒雾余韵至 1.85s~2.0s，容器 2.2s 销毁
static func spawn_cinematic_ice_slam(parent: Node, slam_pos: Vector3, forward: Vector3,
		config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ice_slash_master_resources()
	_ensure_slam_fire_master_resources()

	var fwd: Vector3 = Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw: float = atan2(-fwd.x, -fwd.z)

	var aoe_radius: float = maxf(float(config.get("aoe_radius", 3.8)), 1.4)
	var grow_dur: float = 0.095
	var freeze_hold: float = clampf(float(config.get("freeze_hold", 0.95)), 0.50, 1.30)
	var shatter_dur: float = clampf(float(config.get("shatter_duration", 0.85)), 0.55, 1.15)
	var cracks_dur: float = clampf(float(config.get("cracks_duration", 2.10)), 1.85, 2.30)
	var master_dur: float = maxf(float(config.get("master_duration", 2.45)), 2.45)
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))

	var root: Node3D = Node3D.new()
	root.name = "CinematicIceSlam360"
	_attach_node_at_global_xform(parent, root, Transform3D(Basis(Vector3.UP, yaw), slam_pos))

	# 1) 地面径向冰封霜花裂纹（tex_slam_ice_frost_cracks_gray.png，数学径向遮罩 <= 0.455 零方框）
	var cracks_mat: ShaderMaterial = ShaderMaterial.new()
	cracks_mat.shader = VFX_SLAM_ICE_FROST_CRACKS_SHADER
	cracks_mat.set_shader_parameter("crack_mode", 0)
	cracks_mat.set_shader_parameter("frost_cracks_tex", get_slam_ice_frost_cracks_texture())
	cracks_mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
	cracks_mat.set_shader_parameter("ice_lut", get_ice_slash_lut())
	cracks_mat.set_shader_parameter("luma_floor", 0.050)
	cracks_mat.set_shader_parameter("reveal_progress", 0.0)
	cracks_mat.set_shader_parameter("freeze_glint", 0.0)
	cracks_mat.set_shader_parameter("dissolve_progress", 0.0)
	cracks_mat.set_shader_parameter("core_hdr", 1.12)
	cracks_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	cracks_mat.set_shader_parameter("radial_soft_inner", 0.35)
	cracks_mat.set_shader_parameter("radial_hard_outer", 0.455)
	cracks_mat.render_priority = 2

	var cracks_plane: PlaneMesh = PlaneMesh.new()
	var cracks_size: float = aoe_radius * 2.26
	cracks_plane.size = Vector2(cracks_size, cracks_size)
	var cracks_mi: MeshInstance3D = MeshInstance3D.new()
	cracks_mi.name = "IceSlamFrostCracks"
	cracks_mi.mesh = cracks_plane
	cracks_mi.material_override = cracks_mat
	cracks_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cracks_mi.position = Vector3(0.0, 0.042, 0.0)
	cracks_mi.rotation.y = randf_range(0.0, TAU)
	root.add_child(cracks_mi)

	# 2) 360° 错落尖锐 3D 多面体冰刺/冰墙簇（沿 AOE 边缘向外斜向刺出，1:1 咬死 AOE 半径）
	var spike_count: int = clampi(int(config.get("wall_spike_count", 16)), 12, 20)
	var spike_entries: Array[Dictionary] = []
	for si: int in range(spike_count):
		var frac: float = float(si) / float(spike_count)
		var ang: float = frac * TAU + randf_range(-0.11, 0.11)
		var radial_dir: Vector3 = Vector3(sin(ang), 0.0, -cos(ang))
		var ring_r: float = aoe_radius * randf_range(0.82, 0.98)
		var sp_mat: ShaderMaterial = create_ice_spike_material(1.14)
		var sp_mi: MeshInstance3D = MeshInstance3D.new()
		sp_mi.name = "IceWallSpike_%d" % si
		sp_mi.mesh = _ice_spike_cluster_mesh
		sp_mi.material_override = sp_mat
		sp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sp_yaw: float = atan2(-radial_dir.x, -radial_dir.z) + randf_range(-0.18, 0.18)
		# 向外倾斜 18°~34° 形成锯齿冰墙爆发剪影
		var outward_pitch: float = deg_to_rad(randf_range(-34.0, -18.0))
		var sp_roll: float = deg_to_rad(randf_range(-14.0, 14.0))
		var sp_basis: Basis = Basis(Vector3.UP, sp_yaw) * Basis(Vector3.RIGHT, outward_pitch) * Basis(Vector3.FORWARD, sp_roll)
		var is_tall: bool = (si % 2 == 0)
		var target_scale: Vector3 = Vector3(
			randf_range(1.15, 1.65) if is_tall else randf_range(0.88, 1.28),
			randf_range(1.65, 2.35) if is_tall else randf_range(1.15, 1.62),
			randf_range(1.15, 1.65) if is_tall else randf_range(0.88, 1.28)
		)
		sp_mi.transform = Transform3D(sp_basis, radial_dir * ring_r + Vector3(0.0, -0.06, 0.0))
		sp_mi.scale = Vector3(target_scale.x * 0.35, 0.03, target_scale.z * 0.35)
		root.add_child(sp_mi)
		spike_entries.append({
			"mi": sp_mi,
			"mat": sp_mat,
			"target_scale": target_scale,
			"local_pos": radial_dir * ring_r,
			"radial": radial_dir,
			"shatter_delay": randf_range(0.0, 0.14),
		})

	# 内圈点缀 6 簇矮尖冰棱增强中心砸击层次
	for inner_i: int in range(6):
		var i_ang: float = (float(inner_i) / 6.0) * TAU + randf_range(-0.25, 0.25)
		var i_rad: Vector3 = Vector3(sin(i_ang), 0.0, -cos(i_ang))
		var i_r: float = aoe_radius * randf_range(0.32, 0.56)
		var i_mat: ShaderMaterial = create_ice_spike_material(1.13)
		var i_mi: MeshInstance3D = MeshInstance3D.new()
		i_mi.mesh = _ice_spike_cluster_mesh
		i_mi.material_override = i_mat
		i_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var i_yaw: float = atan2(-i_rad.x, -i_rad.z)
		var i_basis: Basis = Basis(Vector3.UP, i_yaw) * Basis(Vector3.RIGHT, deg_to_rad(randf_range(-24.0, -10.0)))
		var i_scale: Vector3 = Vector3(randf_range(0.75, 1.05), randf_range(0.85, 1.32), randf_range(0.75, 1.05))
		i_mi.transform = Transform3D(i_basis, i_rad * i_r + Vector3(0.0, -0.05, 0.0))
		i_mi.scale = Vector3(i_scale.x * 0.35, 0.03, i_scale.z * 0.35)
		root.add_child(i_mi)
		spike_entries.append({
			"mi": i_mi,
			"mat": i_mat,
			"target_scale": i_scale,
			"local_pos": i_rad * i_r,
			"radial": i_rad,
			"shatter_delay": randf_range(0.04, 0.18),
		})

	# 3) 重型 3D 碎冰块（初始砸击迸射 + 冰墙崩碎二次飞溅）
	var heavy_shards: GPUParticles3D = GPUParticles3D.new()
	heavy_shards.name = "IceSlamHeavyShards"
	heavy_shards.emitting = false
	heavy_shards.local_coords = false
	heavy_shards.amount = clampi(int(config.get("shard_amount", 44)), 24, 68)
	heavy_shards.lifetime = 1.85
	heavy_shards.one_shot = true
	heavy_shards.explosiveness = 0.94
	heavy_shards.randomness = 0.42
	heavy_shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hsp: ParticleProcessMaterial = _ice_slash_bounce_shard_proc.duplicate() as ParticleProcessMaterial
	hsp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	hsp.emission_ring_axis = Vector3.UP
	hsp.emission_ring_height = 0.22
	hsp.emission_ring_radius = aoe_radius * 0.88
	hsp.emission_ring_inner_radius = aoe_radius * 0.25
	hsp.direction = Vector3.UP
	hsp.spread = 76.0
	hsp.initial_velocity_min = 4.6
	hsp.initial_velocity_max = 11.4
	hsp.gravity = Vector3(0.0, -16.8, 0.0)
	hsp.scale_min = 1.10
	hsp.scale_max = 2.25
	heavy_shards.process_material = hsp
	heavy_shards.draw_pass_1 = _ice_slash_shard_mesh
	heavy_shards.position = Vector3(0.0, 0.18, 0.0)
	root.add_child(heavy_shards)
	heavy_shards.restart()
	heavy_shards.emitting = true
	register_ambient_combat_vfx(heavy_shards, [], true)

	# 4) 暗炭灰碎石（无红/亮色方块）
	var debris_rocks: CPUParticles3D = CPUParticles3D.new()
	debris_rocks.name = "IceSlamCharredRocks"
	debris_rocks.amount = clampi(int(config.get("debris_count", 30)), 14, 48)
	debris_rocks.lifetime = 1.72
	debris_rocks.one_shot = true
	debris_rocks.explosiveness = 0.96
	debris_rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	debris_rocks.mesh = _get_rock_chunk_mesh()
	debris_rocks.material_override = _slam_charred_rock_mat
	debris_rocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	debris_rocks.emission_ring_axis = Vector3.UP
	debris_rocks.emission_ring_height = 0.16
	debris_rocks.emission_ring_radius = aoe_radius * 0.72
	debris_rocks.emission_ring_inner_radius = aoe_radius * 0.18
	debris_rocks.direction = Vector3.UP
	debris_rocks.spread = 72.0
	debris_rocks.gravity = Vector3(0.0, -18.5, 0.0)
	debris_rocks.initial_velocity_min = 4.8
	debris_rocks.initial_velocity_max = 11.5
	debris_rocks.angular_velocity_min = -480.0
	debris_rocks.angular_velocity_max = 480.0
	debris_rocks.scale_amount_min = 0.42
	debris_rocks.scale_amount_max = 1.15
	var rsc: Curve = Curve.new()
	rsc.add_point(Vector2(0.0, 1.0))
	rsc.add_point(Vector2(0.76, 0.92))
	rsc.add_point(Vector2(1.0, 0.0))
	debris_rocks.scale_amount_curve = rsc
	debris_rocks.position = Vector3(0.0, 0.14, 0.0)
	root.add_child(debris_rocks)
	debris_rocks.restart()
	debris_rocks.emitting = true

	# 5) 厚实低沉冷白寒雾（贴地向外平铺沉降，余韵 1.92s）+ 片状雪屑
	var mist_ring: GPUParticles3D = GPUParticles3D.new()
	mist_ring.name = "IceSlamLowMist"
	mist_ring.emitting = false
	mist_ring.local_coords = false
	mist_ring.amount = clampi(int(config.get("mist_amount", 34)), 16, 52)
	mist_ring.lifetime = 1.92
	mist_ring.one_shot = true
	mist_ring.explosiveness = 0.88
	mist_ring.randomness = 0.42
	mist_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mpm: ParticleProcessMaterial = _ice_slash_mist_proc.duplicate() as ParticleProcessMaterial
	mpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	mpm.emission_ring_axis = Vector3.UP
	mpm.emission_ring_height = 0.25
	mpm.emission_ring_radius = aoe_radius * 0.82
	mpm.emission_ring_inner_radius = aoe_radius * 0.15
	mpm.direction = Vector3(0.0, -0.35, 0.0)
	mpm.spread = 115.0
	mpm.radial_velocity_min = 1.2
	mpm.radial_velocity_max = 2.8
	mpm.gravity = Vector3(0.0, -0.45, 0.0)
	mpm.scale_min = 1.35
	mpm.scale_max = 2.35
	mist_ring.process_material = mpm
	mist_ring.draw_pass_1 = _ice_slash_mist_quad_mesh
	mist_ring.position = Vector3(0.0, 0.32, 0.0)
	root.add_child(mist_ring)
	mist_ring.restart()
	mist_ring.emitting = true
	register_ambient_combat_vfx(mist_ring, [], true)

	var flakes_gp: GPUParticles3D = GPUParticles3D.new()
	flakes_gp.name = "IceSlamFlakes"
	flakes_gp.emitting = false
	flakes_gp.local_coords = false
	flakes_gp.amount = 32
	flakes_gp.lifetime = 1.82
	flakes_gp.one_shot = true
	flakes_gp.explosiveness = 0.90
	flakes_gp.randomness = 0.46
	flakes_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fpm: ParticleProcessMaterial = _ice_frost_flake_proc.duplicate() as ParticleProcessMaterial
	fpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	fpm.emission_ring_axis = Vector3.UP
	fpm.emission_ring_height = 0.45
	fpm.emission_ring_radius = aoe_radius * 0.92
	fpm.emission_ring_inner_radius = aoe_radius * 0.18
	fpm.initial_velocity_min = 2.2
	fpm.initial_velocity_max = 6.4
	flakes_gp.process_material = fpm
	flakes_gp.draw_pass_1 = _ice_frost_flake_quad_mesh
	flakes_gp.position = Vector3(0.0, 0.45, 0.0)
	root.add_child(flakes_gp)
	flakes_gp.restart()
	flakes_gp.emitting = true
	register_ambient_combat_vfx(flakes_gp, [], true)

	# 6) 轻柔青白动态光
	var slam_light: OmniLight3D = OmniLight3D.new()
	slam_light.name = "IceSlamLight"
	slam_light.shadow_enabled = false
	slam_light.light_color = Color(0.62, 0.96, 0.94)
	slam_light.light_energy = clampf(float(config.get("light_energy", 4.6)), 2.4, 6.2)
	slam_light.omni_range = clampf(float(config.get("light_range", aoe_radius * 2.4)), 6.0, 11.0)
	slam_light.position = Vector3(0.0, 1.10, 0.0)
	root.add_child(slam_light)

	# 主节奏驱动：砸地瞬结 -> 冻结定格 0.25s~0.35s -> 冰墙大块崩碎并爆散碎冰碴 -> 地面冰裂余韵至 1.92s
	var wall_shatter_burst_fired: Array[bool] = [false]
	var peak_l: float = slam_light.light_energy
	var tw: Tween = root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(root):
			return
		# 地面霜裂：0.16s 极速向外冰封 -> 定格 -> 后半段大块晶格剥落
		var rev: float = clampf(el / 0.16, 0.0, 1.0)
		var c_glint: float = 0.0
		if el >= 0.08 and el <= grow_dur + freeze_hold + 0.06:
			c_glint = sin(clampf((el - 0.08) / maxf(grow_dur + freeze_hold - 0.02, 0.05), 0.0, 1.0) * PI)
		var c_diss: float = clampf((el - cracks_dur * 0.54) / maxf(cracks_dur * 0.46, 0.10), 0.0, 1.0)
		cracks_mat.set_shader_parameter("reveal_progress", rev)
		cracks_mat.set_shader_parameter("freeze_glint", c_glint)
		cracks_mat.set_shader_parameter("dissolve_progress", pow(c_diss, 0.92))

		# 360° 冰刺墙簇：瞬结 -> 冻结定格 0.25s~0.35s -> 大块多边形崩碎至 ~1.10s
		var wall_shatter_start: float = grow_dur + freeze_hold
		if not wall_shatter_burst_fired[0] and el >= wall_shatter_start:
			wall_shatter_burst_fired[0] = true
			# 冰墙崩碎瞬间沿整圈爆出大量 3D 棱形碎冰碴
			var burst_shards: GPUParticles3D = GPUParticles3D.new()
			burst_shards.name = "IceWallShatterBurst"
			burst_shards.emitting = false
			burst_shards.local_coords = false
			burst_shards.amount = 48
			burst_shards.lifetime = 1.48
			burst_shards.one_shot = true
			burst_shards.explosiveness = 0.95
			burst_shards.randomness = 0.44
			burst_shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var bsp: ParticleProcessMaterial = _ice_slash_bounce_shard_proc.duplicate() as ParticleProcessMaterial
			bsp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
			bsp.emission_ring_axis = Vector3.UP
			bsp.emission_ring_height = 0.70
			bsp.emission_ring_radius = aoe_radius * 0.92
			bsp.emission_ring_inner_radius = aoe_radius * 0.72
			bsp.radial_velocity_min = 3.2
			bsp.radial_velocity_max = 8.4
			bsp.direction = Vector3.UP
			bsp.spread = 88.0
			bsp.initial_velocity_min = 2.8
			bsp.initial_velocity_max = 7.4
			bsp.scale_min = 0.95
			bsp.scale_max = 1.95
			burst_shards.process_material = bsp
			burst_shards.draw_pass_1 = _ice_slash_shard_mesh
			burst_shards.position = Vector3(0.0, 0.78, 0.0)
			root.add_child(burst_shards)
			burst_shards.restart()
			burst_shards.emitting = true
			register_ambient_combat_vfx(burst_shards, [], true)

		for entry: Dictionary in spike_entries:
			var sp_mi: MeshInstance3D = entry["mi"] as MeshInstance3D
			var sp_mat: ShaderMaterial = entry["mat"] as ShaderMaterial
			var t_sc: Vector3 = entry["target_scale"] as Vector3
			var s_del: float = float(entry["shatter_delay"])
			if not is_instance_valid(sp_mi):
				continue
			if el < grow_dur:
				var gu: float = clampf(el / grow_dur, 0.0, 1.0)
				var eg: float = 1.0 - pow(1.0 - gu, 2.8)
				sp_mi.scale = Vector3(lerpf(t_sc.x * 0.42, t_sc.x, eg), lerpf(0.04, t_sc.y, eg), lerpf(t_sc.z * 0.42, t_sc.z, eg))
				sp_mat.set_shader_parameter("dissolve_progress", 0.0)
				sp_mat.set_shader_parameter("spike_fade_alpha", 1.0)
				sp_mat.set_shader_parameter("freeze_glint", eg * 0.45)
			elif el < wall_shatter_start + s_del:
				var hu: float = clampf((el - grow_dur) / maxf(freeze_hold + s_del, 0.05), 0.0, 1.0)
				sp_mi.scale = t_sc
				sp_mat.set_shader_parameter("dissolve_progress", 0.0)
				sp_mat.set_shader_parameter("spike_fade_alpha", 1.0)
				sp_mat.set_shader_parameter("freeze_glint", 0.25 + 0.40 * sin(hu * PI))
			else:
				# 冰柱采用普通缓慢淡出隐藏（绝不做噪点溶解）
				var su: float = clampf((el - (wall_shatter_start + s_del)) / maxf(shatter_dur, 0.15), 0.0, 1.0)
				sp_mat.set_shader_parameter("freeze_glint", 0.0)
				sp_mat.set_shader_parameter("dissolve_progress", 0.0)
				sp_mat.set_shader_parameter("spike_fade_alpha", pow(1.0 - su, 1.35))
				if su >= 1.0:
					sp_mi.visible = false

		if is_instance_valid(slam_light):
			var lu: float = clampf(el / 1.05, 0.0, 1.0)
			slam_light.light_energy = maxf(0.0, peak_l * pow(1.0 - lu, 1.55))
			if lu >= 1.0:
				slam_light.visible = false
	, 0.0, cracks_dur, cracks_dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(cracks_mi):
			cracks_mi.visible = false
		for entry: Dictionary in spike_entries:
			var sp_mi: MeshInstance3D = entry["mi"] as MeshInstance3D
			if is_instance_valid(sp_mi):
				sp_mi.visible = false)

	_schedule_node_free(root, master_dur, ignore_ts)
	return root


# ==============================================================================
# 玄墨（水墨 &"ink"）统一母版管线（blend_mix + unshaded 漆黑浓墨 + 宣白飞白 + 严控粒子上限）
# ==============================================================================

static func _build_ink_droplet_3d_mesh() -> ArrayMesh:
	# 深黑拉长水滴/甩墨片 3D 网格（沿飞行速度 Y 轴拉长，前端厚润、尾端尖锐甩墨）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lat_seg: int = 6
	var lon_seg: int = 8
	var r_xz: float = 0.018
	var r_y: float = 0.105
	for i: int in range(lat_seg):
		var v0: float = float(i) / float(lat_seg)
		var v1: float = float(i + 1) / float(lat_seg)
		var theta0: float = v0 * PI
		var theta1: float = v1 * PI
		var taper0: float = lerpf(1.22, 0.24, v0)
		var taper1: float = lerpf(1.22, 0.24, v1)
		for j: int in range(lon_seg):
			var u0: float = float(j) / float(lon_seg)
			var u1: float = float(j + 1) / float(lon_seg)
			var phi0: float = u0 * TAU
			var phi1: float = u1 * TAU

			var p00: Vector3 = Vector3(sin(theta0) * cos(phi0) * r_xz * taper0, cos(theta0) * r_y, sin(theta0) * sin(phi0) * r_xz * taper0)
			var p10: Vector3 = Vector3(sin(theta1) * cos(phi0) * r_xz * taper1, cos(theta1) * r_y, sin(theta1) * sin(phi0) * r_xz * taper1)
			var p11: Vector3 = Vector3(sin(theta1) * cos(phi1) * r_xz * taper1, cos(theta1) * r_y, sin(theta1) * sin(phi1) * r_xz * taper1)
			var p01: Vector3 = Vector3(sin(theta0) * cos(phi1) * r_xz * taper0, cos(theta0) * r_y, sin(theta0) * sin(phi1) * r_xz * taper0)

			st.set_uv(Vector2(u0, v0))
			st.set_normal(p00.normalized())
			st.add_vertex(p00)
			st.set_uv(Vector2(u0, v1))
			st.set_normal(p10.normalized())
			st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1))
			st.set_normal(p11.normalized())
			st.add_vertex(p11)

			st.set_uv(Vector2(u0, v0))
			st.set_normal(p00.normalized())
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1))
			st.set_normal(p11.normalized())
			st.add_vertex(p11)
			st.set_uv(Vector2(u1, v0))
			st.set_normal(p01.normalized())
			st.add_vertex(p01)
	return st.commit()

static func _build_ink_splash_wave_mesh() -> ArrayMesh:
	# 斩马刀槽位 2 专属：围绕冲击圈向外舒展翻卷的 4 道低矮斜向 3D 水墨泼浪（外缘柔和淡白水晕，与地面泼墨融为一体）
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wave_configs: Array[Dictionary] = [
		{"ang": 0.18, "span": 1.38, "h": 0.56, "r_in": 0.40, "r_out": 1.24, "tilt": 0.24, "phase": 0.05},
		{"ang": 1.72, "span": 1.22, "h": 0.44, "r_in": 0.46, "r_out": 1.32, "tilt": -0.20, "phase": 0.31},
		{"ang": 3.35, "span": 1.46, "h": 0.62, "r_in": 0.36, "r_out": 1.20, "tilt": 0.28, "phase": 0.58},
		{"ang": 4.92, "span": 1.28, "h": 0.48, "r_in": 0.44, "r_out": 1.30, "tilt": -0.22, "phase": 0.84},
	]
	var seg_u: int = 10
	var seg_v: int = 6
	for wc: Dictionary in wave_configs:
		var base_ang: float = float(wc["ang"])
		var lobe_span: float = float(wc["span"])
		var lobe_h: float = float(wc["h"])
		var r_in: float = float(wc["r_in"])
		var r_out: float = float(wc["r_out"])
		var tilt: float = float(wc["tilt"])
		var phase_f: float = float(wc["phase"])
		for i: int in range(seg_u):
			var u0: float = float(i) / float(seg_u)
			var u1: float = float(i + 1) / float(seg_u)
			var a0: float = base_ang + (u0 - 0.5) * lobe_span
			var a1: float = base_ang + (u1 - 0.5) * lobe_span
			var arch0: float = pow(sin(u0 * PI), 0.72)
			var arch1: float = pow(sin(u1 * PI), 0.72)
			var skew0: float = (u0 - 0.5) * tilt
			var skew1: float = (u1 - 0.5) * tilt
			for j: int in range(seg_v):
				var v0: float = float(j) / float(seg_v)
				var v1: float = float(j + 1) / float(seg_v)
				# 斜向外翻卷的舒展剖面：贴地起势，中段低伏舒展，外梢微扬外泼
				var curl0: float = sin(v0 * PI * 0.62) * (0.72 + 0.28 * v0)
				var curl1: float = sin(v1 * PI * 0.62) * (0.72 + 0.28 * v1)
				var r0: float = lerpf(r_in, r_out, pow(v0, 0.68))
				var r1: float = lerpf(r_in, r_out, pow(v1, 0.68))
				var y0_a: float = maxf(0.01, curl0 * arch0 * lobe_h * (1.0 + skew0))
				var y1_a: float = maxf(0.01, curl1 * arch0 * lobe_h * (1.0 + skew0))
				var y0_b: float = maxf(0.01, curl0 * arch1 * lobe_h * (1.0 + skew1))
				var y1_b: float = maxf(0.01, curl1 * arch1 * lobe_h * (1.0 + skew1))

				var p00: Vector3 = Vector3(sin(a0) * r0, y0_a, -cos(a0) * r0)
				var p10: Vector3 = Vector3(sin(a1) * r0, y0_b, -cos(a1) * r0)
				var p11: Vector3 = Vector3(sin(a1) * r1, y1_b, -cos(a1) * r1)
				var p01: Vector3 = Vector3(sin(a0) * r1, y1_a, -cos(a0) * r1)
				var n0: Vector3 = Vector3(sin(a0) * 0.45, 0.89, -cos(a0) * 0.45).normalized()
				var n1: Vector3 = Vector3(sin(a1) * 0.45, 0.89, -cos(a1) * 0.45).normalized()

				st.set_color(Color(phase_f, 0.0, 0.0, 1.0))
				st.set_uv(Vector2(u0, v0))
				st.set_normal(n0)
				st.add_vertex(p00)
				st.set_uv(Vector2(u1, v0))
				st.set_normal(n1)
				st.add_vertex(p10)
				st.set_uv(Vector2(u1, v1))
				st.set_normal(n1)
				st.add_vertex(p11)

				st.set_color(Color(phase_f, 0.0, 0.0, 1.0))
				st.set_uv(Vector2(u0, v0))
				st.set_normal(n0)
				st.add_vertex(p00)
				st.set_uv(Vector2(u1, v1))
				st.set_normal(n1)
				st.add_vertex(p11)
				st.set_uv(Vector2(u0, v1))
				st.set_normal(n0)
				st.add_vertex(p01)
	return st.commit()

static func _ensure_ink_slash_master_resources() -> void:
	if _ink_droplet_mesh != null and _ink_mist_quad_mesh != null and _ink_rock_mat != null and _ink_splash_wave_mesh != null:
		return

	# 1) 贴地低矮淡灰墨烟（blend_mix 复用 tex_dark_smoke_wisp_gray.png，重染半透明淡灰墨烟）
	_ink_mist_mat = ShaderMaterial.new()
	_ink_mist_mat.shader = VFX_INK_SLASH_WAVE_SHADER
	_ink_mist_mat.set_shader_parameter("shader_role", 1)
	_ink_mist_mat.set_shader_parameter("mist_tex", get_sword_pierce_dark_smoke_texture())
	_ink_mist_mat.set_shader_parameter("marble_flow_tex", get_ink_marble_flow_texture())
	_ink_mist_mat.set_shader_parameter("erosion_noise_tex", get_fire_slash_erosion_texture())
	_ink_mist_mat.set_shader_parameter("brush_noise_tex", get_ink_brush_noise_texture())
	_ink_mist_mat.set_shader_parameter("dark_floor", 0.030)
	_ink_mist_mat.set_shader_parameter("mist_deep_color", Color(0.020, 0.024, 0.031))
	_ink_mist_mat.set_shader_parameter("mist_bright_color", Color(0.820, 0.850, 0.895))
	_ink_mist_mat.set_shader_parameter("mist_opacity", 0.32)
	_ink_mist_mat.set_shader_parameter("depth_softness", 0.32)
	_ink_mist_mat.render_priority = 3

	_ink_mist_quad_mesh = QuadMesh.new()
	_ink_mist_quad_mesh.size = Vector2(1.28, 0.78)
	_ink_mist_quad_mesh.material = _ink_mist_mat

	_ink_mist_proc = ParticleProcessMaterial.new()
	_ink_mist_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_ink_mist_proc.emission_sphere_radius = 0.22
	_ink_mist_proc.direction = Vector3(0.0, 0.08, 0.0)
	_ink_mist_proc.spread = 115.0
	_ink_mist_proc.initial_velocity_min = 0.16
	_ink_mist_proc.initial_velocity_max = 0.50
	_ink_mist_proc.gravity = Vector3(0.0, -0.45, 0.0)
	_ink_mist_proc.damping_min = 1.8
	_ink_mist_proc.damping_max = 2.6
	_ink_mist_proc.angle_min = -180.0
	_ink_mist_proc.angle_max = 180.0
	_ink_mist_proc.angular_velocity_min = -14.0
	_ink_mist_proc.angular_velocity_max = 14.0
	_ink_mist_proc.scale_min = 0.80
	_ink_mist_proc.scale_max = 1.32
	var mist_scale_curve: Curve = Curve.new()
	mist_scale_curve.add_point(Vector2(0.0, 0.45))
	mist_scale_curve.add_point(Vector2(0.28, 1.0))
	mist_scale_curve.add_point(Vector2(1.0, 1.34))
	var mist_scale_tex: CurveTexture = CurveTexture.new()
	mist_scale_tex.curve = mist_scale_curve
	_ink_mist_proc.scale_curve = mist_scale_tex
	var mist_grad: Gradient = Gradient.new()
	mist_grad.offsets = PackedFloat32Array([0.0, 0.16, 0.62, 1.0])
	mist_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.90),
		Color(1.0, 1.0, 1.0, 0.66),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var mist_ramp: GradientTexture1D = GradientTexture1D.new()
	mist_ramp.gradient = mist_grad
	_ink_mist_proc.color_ramp = mist_ramp

	# 2) 3D 飞溅拉长黑墨滴（unshaded 漆黑带极细宣白边反光，高重力快速甩落地面）
	_ink_droplet_mat = ShaderMaterial.new()
	_ink_droplet_mat.shader = VFX_INK_SLASH_WAVE_SHADER
	_ink_droplet_mat.set_shader_parameter("shader_role", 2)
	_ink_droplet_mat.render_priority = 4

	_ink_droplet_mesh = _build_ink_droplet_3d_mesh()
	_ink_droplet_mesh.surface_set_material(0, _ink_droplet_mat)

	_ink_droplet_proc = ParticleProcessMaterial.new()
	_ink_droplet_proc.particle_flag_align_y = true
	_ink_droplet_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_ink_droplet_proc.emission_sphere_radius = 0.14
	_ink_droplet_proc.direction = Vector3(0.0, 0.35, -1.0).normalized()
	_ink_droplet_proc.spread = 36.0
	_ink_droplet_proc.initial_velocity_min = 3.8
	_ink_droplet_proc.initial_velocity_max = 7.6
	_ink_droplet_proc.gravity = Vector3(0.0, -25.0, 0.0)
	_ink_droplet_proc.damping_min = 0.35
	_ink_droplet_proc.damping_max = 0.85
	_ink_droplet_proc.scale_min = 0.62
	_ink_droplet_proc.scale_max = 1.15
	var drop_sc: Curve = Curve.new()
	drop_sc.add_point(Vector2(0.0, 0.88))
	drop_sc.add_point(Vector2(0.18, 1.08))
	drop_sc.add_point(Vector2(0.75, 0.72))
	drop_sc.add_point(Vector2(1.0, 0.0))
	var drop_st: CurveTexture = CurveTexture.new()
	drop_st.curve = drop_sc
	_ink_droplet_proc.scale_curve = drop_st
	var drop_grad: Gradient = Gradient.new()
	drop_grad.offsets = PackedFloat32Array([0.0, 0.10, 0.78, 1.0])
	drop_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.96),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.86),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var drop_ramp: GradientTexture1D = GradientTexture1D.new()
	drop_ramp.gradient = drop_grad
	_ink_droplet_proc.color_ramp = drop_ramp

	# 3) 沾墨黑岩碎石材质（unshaded 深黑岩面 + 极细冷白棱边）
	_ink_rock_mat = ShaderMaterial.new()
	_ink_rock_mat.shader = VFX_INK_SLASH_WAVE_SHADER
	_ink_rock_mat.set_shader_parameter("shader_role", 4)
	_ink_rock_mat.render_priority = 4

	# 4) 斩马刀槽位 2 专属不对称 3D 弧形泼墨浪卷网格
	_ink_splash_wave_mesh = _build_ink_splash_wave_mesh()

static func _acquire_ink_slash_wave_material(config: Dictionary, layer_mode: int = 0) -> ShaderMaterial:
	var mat: ShaderMaterial = _ink_slash_wave_mat_pool.pop_back() if not _ink_slash_wave_mat_pool.is_empty() else ShaderMaterial.new()
	mat.shader = VFX_INK_SLASH_WAVE_SHADER
	mat.set_shader_parameter("shader_role", 0)
	mat.set_shader_parameter("arc_layer_mode", clampi(layer_mode, 0, 2))
	mat.set_shader_parameter("ink_arc_tex", get_ink_slash_arc_texture())
	mat.set_shader_parameter("marble_flow_tex", get_ink_marble_flow_texture())
	mat.set_shader_parameter("erosion_noise_tex", get_fire_slash_erosion_texture())
	mat.set_shader_parameter("brush_noise_tex", get_ink_brush_noise_texture())
	# 严格锁死低 U 轴平铺倍率 1.0 ~ 1.5
	mat.set_shader_parameter("flow_tile_u", clampf(float(config.get("flow_tile_u", 1.25)), 1.00, 1.50))
	mat.set_shader_parameter("brush_tile_u", clampf(float(config.get("brush_tile_u", 1.20)), 0.85, 2.40))
	mat.set_shader_parameter("brush_tile_v", clampf(float(config.get("brush_tile_v", 3.20)), 2.20, 4.80))
	mat.set_shader_parameter("flow_speed_a", clampf(float(config.get("flow_speed_a", 0.030)), 0.005, 0.08))
	mat.set_shader_parameter("flow_speed_b", clampf(float(config.get("flow_speed_b", 0.018)), 0.005, 0.08))
	mat.set_shader_parameter("brush_wobble", clampf(float(config.get("brush_wobble", 0.008)), 0.001, 0.014))
	mat.set_shader_parameter("seed_offset", float(config.get("seed_offset", randf_range(0.0, 56.0))))
	mat.set_shader_parameter("dark_floor", 0.030)
	mat.set_shader_parameter("sweep_head", 0.08)
	mat.set_shader_parameter("sweep_tail", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("white_edge_boost", clampf(float(config.get("white_edge_boost", 0.16)), 0.0, 0.45))
	mat.set_shader_parameter("depth_softness", clampf(float(config.get("depth_softness", 0.22)), 0.06, 0.55))
	mat.render_priority = 3 if layer_mode == 1 else 4
	return mat

static func _release_ink_slash_wave_material(mat: ShaderMaterial) -> void:
	if mat != null and _ink_slash_wave_mat_pool.size() < 16:
		_ink_slash_wave_mat_pool.append(mat)

## 3D 飞溅黑墨滴发射器（严格受重力甩落地面，轻招 8~12 / 重招 12~16 / 斩马刀 2 16~20 硬上限）
static func spawn_ink_droplets_burst(parent: Node, pos: Vector3, throw_dir: Vector3,
		amount: int = 10, life_s: float = 1.15, spread_deg: float = 40.0,
		vel_min: float = 3.2, vel_max: float = 6.8, scale_mult: float = 1.0,
		ring_radius: float = 0.0) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent) or amount <= 0:
		return null
	ensure_vfx_resources_cached()
	_ensure_ink_slash_master_resources()

	var fwd: Vector3 = throw_dir.normalized() if throw_dir.length_squared() > 0.0001 else Vector3.UP
	var up_r: Vector3 = Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var gp: GPUParticles3D = GPUParticles3D.new()
	gp.name = "InkDropletsBurst"
	gp.emitting = false
	gp.local_coords = false
	gp.amount = clampi(amount, 1, 20)
	gp.lifetime = clampf(life_s * 0.65, 0.44, 0.92)
	gp.one_shot = true
	gp.explosiveness = 0.94
	gp.randomness = 0.38
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm: ParticleProcessMaterial = _ink_droplet_proc.duplicate() as ParticleProcessMaterial
	if ring_radius > 0.05:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_height = 0.12
		pm.emission_ring_radius = ring_radius
		pm.emission_ring_inner_radius = ring_radius * 0.25
		pm.direction = Vector3.UP
	else:
		pm.direction = Vector3(0.0, 0.22, -1.0).normalized()
	pm.spread = clampf(spread_deg, 12.0, 88.0)
	pm.initial_velocity_min = vel_min
	pm.initial_velocity_max = vel_max
	pm.gravity = Vector3(0.0, -25.0, 0.0)
	pm.scale_min = 0.58 * scale_mult
	pm.scale_max = 1.08 * scale_mult
	gp.process_material = pm
	gp.draw_pass_1 = _ink_droplet_mesh
	var xform: Transform3D = Transform3D(Basis.IDENTITY, pos) if ring_radius > 0.05 else Transform3D(Basis.looking_at(fwd, up_r), pos)
	_attach_node_at_global_xform(parent, gp, xform)
	gp.restart()
	gp.emitting = true
	register_ambient_combat_vfx(gp, [], true)
	return gp

## 贴地低矮淡灰墨烟（克制数量 3~6 团，压低高度不遮挡人物）
static func spawn_ink_mist_burst(parent: Node, pos: Vector3, amount: int = 4,
		life_s: float = 1.45, radius_m: float = 0.65, scale_mult: float = 1.0) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent) or amount <= 0:
		return null
	ensure_vfx_resources_cached()
	_ensure_ink_slash_master_resources()

	var gp: GPUParticles3D = GPUParticles3D.new()
	gp.name = "InkLowMist"
	gp.emitting = false
	gp.local_coords = false
	gp.amount = clampi(amount, 1, 6)
	gp.lifetime = clampf(life_s, 0.90, 1.75)
	gp.one_shot = true
	gp.explosiveness = 0.88
	gp.randomness = 0.40
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm: ParticleProcessMaterial = _ink_mist_proc.duplicate() as ParticleProcessMaterial
	if radius_m > 0.25:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_height = 0.14
		pm.emission_ring_radius = radius_m
		pm.emission_ring_inner_radius = radius_m * 0.15
	pm.scale_min = 0.72 * scale_mult
	pm.scale_max = 1.18 * scale_mult
	gp.process_material = pm
	gp.draw_pass_1 = _ink_mist_quad_mesh
	_attach_node_at_global_xform(parent, gp, Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 0.18, 0.0)))
	gp.restart()
	gp.emitting = true
	register_ambient_combat_vfx(gp, [], true)
	return gp

## 沾墨黑岩碎石（不规则多面体，斩马刀 2 8~10 块 / 斩马刀 4 6~8 块）
static func spawn_ink_rocks_burst(parent: Node, pos: Vector3, amount: int = 8,
		life_s: float = 1.40, radius_m: float = 0.60, vel_min: float = 3.8, vel_max: float = 8.4) -> CPUParticles3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent) or amount <= 0:
		return null
	ensure_vfx_resources_cached()
	_ensure_ink_slash_master_resources()

	var rocks: CPUParticles3D = CPUParticles3D.new()
	rocks.name = "InkCharredRocks"
	rocks.amount = clampi(amount, 1, 10)
	rocks.lifetime = clampf(life_s, 0.90, 1.70)
	rocks.one_shot = true
	rocks.explosiveness = 0.95
	rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rocks.mesh = _get_rock_chunk_mesh()
	rocks.material_override = _ink_rock_mat
	if radius_m > 0.25:
		rocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		rocks.emission_ring_axis = Vector3.UP
		rocks.emission_ring_height = 0.14
		rocks.emission_ring_radius = radius_m
		rocks.emission_ring_inner_radius = radius_m * 0.20
	else:
		rocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		rocks.emission_sphere_radius = 0.20
	rocks.direction = Vector3.UP
	rocks.spread = 66.0
	rocks.gravity = Vector3(0.0, -19.5, 0.0)
	rocks.initial_velocity_min = vel_min
	rocks.initial_velocity_max = vel_max
	rocks.angular_velocity_min = -420.0
	rocks.angular_velocity_max = 420.0
	rocks.scale_amount_min = 0.36
	rocks.scale_amount_max = 0.86
	var rsc: Curve = Curve.new()
	rsc.add_point(Vector2(0.0, 1.0))
	rsc.add_point(Vector2(0.76, 0.90))
	rsc.add_point(Vector2(1.0, 0.0))
	rocks.scale_amount_curve = rsc
	_attach_node_at_global_xform(parent, rocks, Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 0.12, 0.0)))
	rocks.restart()
	rocks.emitting = true
	return rocks

## 玄墨受击反馈（少量 3D 黑墨滴 + 极轻淡墨烟 + 极轻冷月白微光，绝无白焊花线）
static func spawn_ink_hit_impact(parent: Node, pos: Vector3, dir: Vector3,
		scale_f: float = 1.0) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ink_slash_master_resources()

	var fwd: Vector3 = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_r: Vector3 = Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var root: Node3D = Node3D.new()
	root.name = "InkHitImpact"
	_attach_node_at_global_xform(parent, root, Transform3D(Basis.looking_at(fwd, up_r), pos))

	var sc: float = clampf(scale_f, 0.65, 1.65)
	spawn_ink_droplets_burst(root, pos, (fwd * 0.65 + Vector3.UP * 0.55).normalized(), clampi(int(round(6.0 * sc)), 4, 10), 0.92, 48.0, 3.0, 6.4, 0.88 * sc)
	spawn_ink_mist_burst(root, pos - Vector3(0.0, 0.25, 0.0), clampi(int(round(2.0 * sc)), 2, 3), 1.05, 0.35, 0.72 * sc)

	var light: OmniLight3D = OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(0.86, 0.90, 0.96) # 极轻冷月白微光
	light.light_energy = 0.62 * sc
	light.omni_range = 1.6 * sc
	light.omni_attenuation = 1.85
	root.add_child(light)
	var ltw: Tween = light.create_tween()
	ltw.tween_property(light, "light_energy", 0.0, 0.16).set_ease(Tween.EASE_OUT)
	ltw.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.visible = false)

	_schedule_node_free(root, 1.6, false)
	return root

## 玄墨狂草挥砍母版管线（双层漆黑浓墨底弧 + 高对比宣白飞白主弧，低 U 平铺 1.0~1.6，严格粒子上限）
static func spawn_cinematic_ink_slash_wave(parent: Node, origin: Vector3, basis: Basis,
		config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ink_slash_master_resources()

	var arc_deg: float = float(config.get("arc_deg", 300.0))
	var hit_radius: float = maxf(float(config.get("hit_radius", 2.12)), 0.40)
	var outer_mult: float = clampf(float(config.get("outer_expand_ratio", 1.024)), 1.00, 1.045)
	var outer_r: float = hit_radius * outer_mult
	var inner_r: float = clampf(float(config.get("inner_radius", hit_radius * 0.34)), 0.22, outer_r - 0.35)
	var sweep_sign: float = -1.0 if float(config.get("sweep_dir_sign", -1.0)) < 0.0 else 1.0
	var stereo_h: float = clampf(float(config.get("stereo_thickness", 0.40)), 0.22, 0.68)

	# 分段时长：主墨弧 0.50s~0.80s（斩出利落 + 短促书法顿笔感 + 枯笔飞白拉丝侵蚀）
	var total_dur: float = clampf(float(config.get("duration", 0.66)), 0.50, 0.80)
	var sweep_dur: float = clampf(float(config.get("sweep_duration", 0.13)), 0.07, total_dur * 0.34)
	var brush_hold: float = clampf(float(config.get("brush_hold", 0.09)), 0.05, 0.20)
	var hold_until: float = clampf(float(config.get("erode_start_time", sweep_dur + brush_hold)), sweep_dur + 0.05, total_dur * 0.62)
	var height_offset: float = float(config.get("height_offset", 1.00))
	var ground_y: float = float(config.get("ground_y", origin.y - height_offset))
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	var anchor_getter_raw: Variant = config.get("anchor_getter", Callable())
	var anchor_getter: Callable = anchor_getter_raw as Callable if anchor_getter_raw is Callable else Callable()

	var root: Node3D = Node3D.new()
	root.name = "CinematicInkSlashWave"
	_attach_node_at_global_xform(parent, root, Transform3D(basis, origin))

	var shared_seed: float = randf_range(0.0, 56.0)
	var cfg_dark: Dictionary = config.duplicate()
	cfg_dark["seed_offset"] = shared_seed
	var cfg_main: Dictionary = config.duplicate()
	cfg_main["seed_offset"] = shared_seed + 0.12

	# 双层刀弧强化（复刻参考图立体笔势）：
	# 层 A：宽厚实心漆黑浓墨底弧（100% 漆黑浓墨，强力遮挡深灰地砖）
	var dark_mesh: ArrayMesh = _get_fire_slash_3d_arc_mesh(arc_deg, maxf(inner_r * 0.90, 0.16), outer_r * 1.04, sweep_sign, stereo_h * 1.16)
	var dark_mat: ShaderMaterial = _acquire_ink_slash_wave_material(cfg_dark, 1)
	var dark_mi: MeshInstance3D = MeshInstance3D.new()
	dark_mi.name = "InkDarkBaseArcMesh"
	dark_mi.mesh = dark_mesh
	dark_mi.material_override = dark_mat
	dark_mi.position = Vector3(0.0, -0.02, 0.0)
	dark_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dark_mi)

	# 层 B：外缘与笔锋高对比宣白飞白叠加弧（仅飞白处显白，其余透明完全透出底层漆黑浓墨！）
	var main_mesh: ArrayMesh = _get_fire_slash_3d_arc_mesh(arc_deg, inner_r, outer_r, sweep_sign, stereo_h)
	var main_mat: ShaderMaterial = _acquire_ink_slash_wave_material(cfg_main, 2)
	var main_mi: MeshInstance3D = MeshInstance3D.new()
	main_mi.name = "InkMainFeibaiArcMesh"
	main_mi.mesh = main_mesh
	main_mi.material_override = main_mat
	main_mi.position = Vector3(0.0, 0.02, 0.0)
	main_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(main_mi)
	register_ambient_combat_vfx(root, [dark_mat, main_mat], false)

	var span_rad: float = deg_to_rad(arc_deg)
	var start_ang: float = -span_rad * 0.5 if sweep_sign > 0.0 else span_rad * 0.5
	var end_ang: float = span_rad * 0.5 if sweep_sign > 0.0 else -span_rad * 0.5

	# 3D 飞溅黑墨点（沿实际挥斩中段切线甩出，轻招 8~12 / 重招 12~16）
	var droplet_amt: int = clampi(int(config.get("droplet_amount", 10)), 0, 16)
	var droplet_life: float = clampf(float(config.get("droplet_lifetime", 1.25)), 0.95, 1.55)
	var droplet_scale: float = clampf(float(config.get("droplet_scale", 1.0)), 0.72, 1.50)
	var droplet_fired: Array[bool] = [false]

	# 低矮淡墨烟雾（严格 3~6 团）
	var mist_amt: int = clampi(int(config.get("mist_amount", 4)), 0, 6)
	var mist_life: float = clampf(float(config.get("mist_lifetime", 1.45)), 1.20, 1.65)
	if mist_amt > 0:
		var mid_ang0: float = lerpf(start_ang, end_ang, 0.50)
		var mid_rad0: Vector3 = Vector3(sin(mid_ang0), 0.0, -cos(mid_ang0))
		var mist_pos0: Vector3 = origin + basis * (mid_rad0 * lerpf(inner_r, outer_r, 0.56))
		mist_pos0.y = ground_y
		spawn_ink_mist_burst(root, mist_pos0, mist_amt, mist_life, outer_r * 0.42, clampf(float(config.get("mist_scale", 0.92)), 0.65, 1.30))

	# 可选沾墨暗岩碎石（重招按需 6~8 块）
	var rock_amt: int = clampi(int(config.get("rock_amount", 0)), 0, 10)
	if rock_amt > 0:
		var rock_ang: float = lerpf(start_ang, end_ang, 0.52)
		var rock_rad: Vector3 = Vector3(sin(rock_ang), 0.0, -cos(rock_ang))
		var rock_pos: Vector3 = origin + basis * (rock_rad * (outer_r * 0.78))
		rock_pos.y = ground_y
		spawn_ink_rocks_burst(root, rock_pos, rock_amt, 1.38, outer_r * 0.35, 3.6, 7.6)

	# 极轻冷月白微光 OmniLight3D（短促提亮刀锋与角色背影轮廓，绝不把地板染白）
	var peak_light_energy: float = clampf(float(config.get("light_energy", 0.85)), 0.35, 1.15)
	var light_range: float = clampf(float(config.get("light_range", 2.6)), 1.6, 3.4)
	var arc_light: OmniLight3D = OmniLight3D.new()
	arc_light.name = "InkSlashMoonLight"
	arc_light.shadow_enabled = false
	arc_light.light_color = Color(0.86, 0.90, 0.96)
	arc_light.light_energy = peak_light_energy
	arc_light.omni_range = light_range
	arc_light.omni_attenuation = 1.85
	_attach_node_at_global_xform(root, arc_light, Transform3D(Basis.IDENTITY, origin + basis * Vector3(0.0, 0.16, -outer_r * 0.38)))

	var tw: Tween = root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(root):
			return
		if elapsed_t <= hold_until and anchor_getter.is_valid():
			var dyn_pos_v: Variant = anchor_getter.call()
			if dyn_pos_v is Vector3:
				var dyn_pos: Vector3 = dyn_pos_v as Vector3
				root.global_position = Vector3(dyn_pos.x, dyn_pos.y + height_offset, dyn_pos.z)

		var active_origin: Vector3 = root.global_position
		var sweep_raw: float = clampf(elapsed_t / maxf(sweep_dur, 0.01), 0.0, 1.0)
		var sweep_eased: float = 1.0 - pow(1.0 - sweep_raw, 2.3)
		var head_val: float = lerpf(0.08, 1.08, sweep_eased)

		var tail_val: float = 0.0
		var diss_val: float = 0.0
		if elapsed_t > hold_until:
			var diss_u: float = clampf((elapsed_t - hold_until) / maxf(total_dur - hold_until, 0.05), 0.0, 1.0)
			diss_val = pow(diss_u, 0.92)
			tail_val = lerpf(0.0, 0.28, pow(diss_u, 1.15))

		dark_mat.set_shader_parameter("sweep_head", head_val)
		dark_mat.set_shader_parameter("sweep_tail", tail_val)
		dark_mat.set_shader_parameter("dissolve_progress", clampf(diss_val * 1.06, 0.0, 1.0))

		main_mat.set_shader_parameter("sweep_head", head_val)
		main_mat.set_shader_parameter("sweep_tail", tail_val)
		main_mat.set_shader_parameter("dissolve_progress", diss_val)

		var track_u: float = clampf(sweep_eased, 0.0, 1.0)
		if droplet_amt > 0 and not droplet_fired[0] and track_u >= 0.42:
			droplet_fired[0] = true
			var d_ang: float = lerpf(start_ang, end_ang, 0.50)
			var d_rad: Vector3 = Vector3(sin(d_ang), 0.0, -cos(d_ang))
			var d_tan: Vector3 = Vector3(cos(d_ang) * sweep_sign, 0.0, sin(d_ang) * sweep_sign).normalized()
			var d_world: Vector3 = active_origin + basis * (d_rad * (outer_r * 0.86))
			var throw_w: Vector3 = (basis * (d_tan * 0.78 + d_rad * 0.42) + Vector3(0.0, 0.28, 0.0)).normalized()
			spawn_ink_droplets_burst(root, d_world, throw_w, droplet_amt, droplet_life, 38.0, 3.2, 6.6, droplet_scale)

		if is_instance_valid(arc_light):
			var light_u: float = clampf(elapsed_t / maxf(hold_until + 0.14, 0.18), 0.0, 1.0)
			var l_ang: float = lerpf(start_ang, end_ang, clampf(track_u * 0.85, 0.12, 0.85))
			var l_rad: Vector3 = Vector3(sin(l_ang), 0.0, -cos(l_ang))
			arc_light.global_position = active_origin + basis * (l_rad * (outer_r * 0.44) + Vector3(0.0, 0.16, 0.0))
			arc_light.light_energy = maxf(0.0, peak_light_energy * pow(1.0 - light_u, 1.7))
	, 0.0, total_dur, total_dur)

	tw.tween_callback(func() -> void:
		if is_instance_valid(arc_light):
			arc_light.light_energy = 0.0
			arc_light.visible = false
		if is_instance_valid(dark_mi):
			dark_mi.visible = false
			dark_mi.material_override = null
		if is_instance_valid(main_mi):
			main_mi.visible = false
			main_mi.material_override = null
		_release_ink_slash_wave_material(dark_mat)
		_release_ink_slash_wave_material(main_mat)
	)
	_schedule_node_free(root, clampf(float(config.get("container_life", 2.20)), 2.20, 2.35), ignore_ts)
	return root

## 紧凑肩宽极细垂直破空断续墨丝环（直剑槽位 1 专属，alpha 0.45~0.55，绝无脚底水平环）
static func spawn_cinematic_ink_pierce_ring(parent: Node, center_pos: Vector3, normal_dir: Vector3,
		size_m: float = 1.10, duration: float = 0.30, config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ink_slash_master_resources()

	var n_dir: Vector3 = normal_dir.normalized() if normal_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var up_ref: Vector3 = Vector3.UP if absf(n_dir.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var ring_basis: Basis = Basis.looking_at(n_dir, up_ref)
	var cone_depth: float = float(config.get("cone_depth", 0.40))
	var advance_dist: float = float(config.get("advance_dist", 0.24))
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))

	var ring_root: Node3D = Node3D.new()
	ring_root.name = "PierceInkSilkRing"
	var init_s: float = size_m * 0.38
	_attach_node_at_global_xform(parent, ring_root, Transform3D(ring_basis.scaled_local(Vector3(init_s, init_s, maxf(cone_depth * 0.5, 0.06))), center_pos))

	var ring_mat: ShaderMaterial = ShaderMaterial.new()
	ring_mat.shader = VFX_SWORD_PIERCE_INK_SHADER
	ring_mat.set_shader_parameter("shader_role", 4)
	ring_mat.set_shader_parameter("marble_flow_tex", get_ink_marble_flow_texture())
	ring_mat.set_shader_parameter("erosion_noise_tex", get_fire_slash_erosion_texture())
	ring_mat.set_shader_parameter("brush_noise_tex", get_ink_brush_noise_texture())
	ring_mat.set_shader_parameter("dark_floor", 0.030)
	ring_mat.set_shader_parameter("depth_softness", 0.22)
	ring_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	ring_mat.set_shader_parameter("dissolve_progress", 0.0)
	ring_mat.render_priority = 4

	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.name = "InkSilkRingMesh"
	ring_mi.mesh = _get_element_pierce_dual_ring_mesh()
	ring_mi.material_override = ring_mat
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_root.add_child(ring_mi)
	register_ambient_combat_vfx(ring_root, [ring_mat], false)

	var tw: Tween = ring_root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(ring_root):
			return
		var ease_u: float = 1.0 - pow(1.0 - u, 2.4)
		var cur_s: float = lerpf(size_m * 0.40, size_m * 1.00, ease_u)
		var cur_d: float = maxf(lerpf(cone_depth * 0.50, cone_depth * 0.92, ease_u), 0.04)
		var cur_pos: Vector3 = center_pos + n_dir * (advance_dist * ease_u)
		ring_root.global_transform = Transform3D(ring_basis.scaled_local(Vector3(cur_s, cur_s, cur_d)), cur_pos)
		ring_mat.set_shader_parameter("dissolve_progress", smoothstep(0.28, 1.0, u))
	, 0.0, 1.0, duration)
	tw.tween_callback(func() -> void:
		if is_instance_valid(ring_root):
			ring_root.queue_free())
	return ring_root

## 狼毫穿刺主墨枪（直剑槽位 1/4：tex_sword_pierce_ink_gray.png 矛尖 +U 严格朝向前方目标，绝不滚动主图）
static func spawn_cinematic_ink_pierce(parent: Node, start_pos: Vector3, direction: Vector3,
		config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ink_slash_master_resources()

	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	# Basis.looking_at(dir) 使局部 -Z 指向 dir；_get_element_pierce_carrier_mesh 沿局部 -Z 从 U=0(根部) 映射到 U=1(矛尖 +U)
	var lance_basis: Basis = Basis.looking_at(dir, up_ref)

	var is_finisher: bool = bool(config.get("is_finisher", false))
	var is_companion: bool = bool(config.get("is_companion", false))
	var length_m: float = float(config.get("length", 5.4 if is_finisher else 3.8))
	var width_m: float = float(config.get("width", 2.05 if is_finisher else 1.10))
	var advance_m: float = float(config.get("advance", 0.52 if is_finisher else 0.34))
	var total_dur: float = clampf(float(config.get("duration", 0.70 if is_finisher else 0.54)), 0.50, 0.80)
	var thrust_dur: float = clampf(float(config.get("thrust_duration", 0.085 if is_finisher else 0.070)), 0.05, 0.14)
	var brush_hold: float = clampf(float(config.get("brush_hold", 0.12 if is_finisher else 0.09)), 0.06, 0.18)
	var hold_until: float = minf(thrust_dur + brush_hold, total_dur * 0.62)
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	var with_ring: bool = bool(config.get("with_ring", not is_companion))
	var with_burst: bool = bool(config.get("with_burst", not is_companion))
	var with_particles: bool = bool(config.get("with_particles", not is_companion))
	var with_light: bool = bool(config.get("with_light", not is_companion))
	var container_life: float = clampf(float(config.get("container_life", 2.20)), 2.20, 2.35)

	var container: Node3D = Node3D.new()
	container.name = "CinematicInkPierceFinisher" if is_finisher else "CinematicInkPierce"
	_attach_node_at_global_xform(parent, container, Transform3D(lance_basis, start_pos))

	# 1) 狼毫穿刺主墨枪（静态采样不滚动，矛尖 +U 指向前方目标）
	var spear_pivot: Node3D = Node3D.new()
	spear_pivot.name = "InkSpearPivot"
	spear_pivot.scale = Vector3(width_m, width_m, length_m)
	container.add_child(spear_pivot)

	var lance_mat: ShaderMaterial = ShaderMaterial.new()
	lance_mat.shader = VFX_SWORD_PIERCE_INK_SHADER
	lance_mat.set_shader_parameter("shader_role", 0)
	lance_mat.set_shader_parameter("ink_spear_tex", get_sword_pierce_ink_spear_texture())
	lance_mat.set_shader_parameter("marble_flow_tex", get_ink_marble_flow_texture())
	lance_mat.set_shader_parameter("erosion_noise_tex", get_fire_slash_erosion_texture())
	lance_mat.set_shader_parameter("brush_noise_tex", get_ink_brush_noise_texture())
	lance_mat.set_shader_parameter("dark_floor", 0.030)
	lance_mat.set_shader_parameter("brush_tile_u", float(config.get("brush_tile_u", 1.25)))
	lance_mat.set_shader_parameter("brush_tile_v", float(config.get("brush_tile_v", 3.20)))
	lance_mat.set_shader_parameter("flow_speed_a", 0.032)
	lance_mat.set_shader_parameter("flow_speed_b", 0.020)
	lance_mat.set_shader_parameter("brush_wobble", 0.006)
	lance_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	lance_mat.set_shader_parameter("thrust_head", 0.12)
	lance_mat.set_shader_parameter("thrust_tail", 0.0)
	lance_mat.set_shader_parameter("dissolve_progress", 0.0)
	lance_mat.set_shader_parameter("white_edge_boost", clampf(float(config.get("white_edge_boost", 0.16)), 0.0, 0.45))
	lance_mat.set_shader_parameter("depth_softness", 0.22)
	lance_mat.render_priority = 4

	var lance_mi: MeshInstance3D = MeshInstance3D.new()
	lance_mi.name = "PierceInkSpearMesh"
	lance_mi.mesh = _get_element_pierce_carrier_mesh()
	lance_mi.material_override = lance_mat
	lance_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spear_pivot.add_child(lance_mi)

	# 2) 黑白墨芒爆闪（复用 tex_sword_pierce_burst_gray.png）
	var burst_pivot: Node3D = null
	var burst_mat: ShaderMaterial = null
	var burst_offset: float = float(config.get("burst_offset", 0.18 if is_finisher else 0.14))
	var burst_w: float = float(config.get("burst_width", 2.30 if is_finisher else 1.15))
	var burst_len: float = float(config.get("burst_length", 2.90 if is_finisher else 1.48))
	var burst_dur: float = clampf(float(config.get("burst_duration", 0.34 if is_finisher else 0.25)), 0.16, total_dur)
	if with_burst:
		burst_mat = ShaderMaterial.new()
		burst_mat.shader = VFX_SWORD_PIERCE_INK_SHADER
		burst_mat.set_shader_parameter("shader_role", 1)
		burst_mat.set_shader_parameter("burst_tex", get_sword_pierce_burst_texture())
		burst_mat.set_shader_parameter("marble_flow_tex", get_ink_marble_flow_texture())
		burst_mat.set_shader_parameter("erosion_noise_tex", get_fire_slash_erosion_texture())
		burst_mat.set_shader_parameter("brush_noise_tex", get_ink_brush_noise_texture())
		burst_mat.set_shader_parameter("dark_floor", 0.035)
		burst_mat.set_shader_parameter("burst_intensity", float(config.get("burst_intensity", 1.08 if is_finisher else 1.02)))
		burst_mat.set_shader_parameter("depth_softness", 0.20)
		burst_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
		burst_mat.set_shader_parameter("dissolve_progress", 0.0)
		burst_mat.render_priority = 4

		burst_pivot = Node3D.new()
		burst_pivot.name = "InkPierceBurstPivot"
		burst_pivot.position = Vector3(0.0, 0.0, -burst_offset)
		container.add_child(burst_pivot)

		var b_mesh: ArrayMesh = _get_element_pierce_burst_mesh()
		for bi: int in range(2):
			var bmi: MeshInstance3D = MeshInstance3D.new()
			bmi.mesh = b_mesh
			bmi.material_override = burst_mat
			bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if bi == 1:
				bmi.rotation = Vector3(0.0, 0.0, PI * 0.25)
				bmi.scale = Vector3(0.86, 0.86, 0.88)
			burst_pivot.add_child(bmi)

	var duck_mats: Array[ShaderMaterial] = [lance_mat]
	if burst_mat != null:
		duck_mats.append(burst_mat)
	register_ambient_combat_vfx(container, duck_mats, false)

	# 2B) 紧凑肩宽极细垂直破空断续墨丝环（绝无脚底水平环）
	if with_ring:
		var ring_size: float = float(config.get("cone_ring_size", 1.75 if is_finisher else 1.05))
		var ring_depth: float = float(config.get("cone_depth", 0.54 if is_finisher else 0.38))
		var ring_pos: Vector3 = start_pos + dir * float(config.get("ring_offset", length_m * 0.18))
		spawn_cinematic_ink_pierce_ring(parent, ring_pos, dir, ring_size, clampf(total_dur * 0.56, 0.24, 0.42), {
			"cone_depth": ring_depth,
			"advance_dist": advance_m * 0.56,
			"ignore_time_scale": ignore_ts,
		})

	# 3) 克制粒子层：少量细锐拉长黑墨刺点 + 极少量淡墨烟
	if with_particles:
		var drop_amt: int = clampi(int(config.get("droplet_amount", 10 if is_finisher else 4)), 0, 12)
		var drop_life: float = clampf(float(config.get("droplet_lifetime", 1.15 if is_finisher else 0.92)), 0.72, 1.35)
		if drop_amt > 0:
			spawn_ink_droplets_burst(container, start_pos + dir * (length_m * 0.42), dir, drop_amt, drop_life, 34.0 if is_finisher else 24.0, 3.8, 8.4 if is_finisher else 6.4, 1.05 if is_finisher else 0.80)
		var mist_amt: int = clampi(int(config.get("mist_amount", 3 if is_finisher else 0)), 0, 5)
		if mist_amt > 0:
			var m_pos: Vector3 = start_pos + dir * (length_m * 0.35)
			m_pos.y = float(config.get("ground_y", start_pos.y - 0.95))
			spawn_ink_mist_burst(container, m_pos, mist_amt, 1.40, 0.60, 0.88)

	# 4) 极轻冷月白微光（绝不染白地板）
	var peak_light: float = clampf(float(config.get("light_energy", 0.95 if is_finisher else 0.60)), 0.30, 1.15)
	var light_range: float = clampf(float(config.get("light_range", 2.8 if is_finisher else 2.0)), 1.4, 3.2)
	var thrust_light: OmniLight3D = null
	if with_light:
		thrust_light = OmniLight3D.new()
		thrust_light.name = "InkPierceMoonLight"
		thrust_light.shadow_enabled = false
		thrust_light.light_color = Color(0.86, 0.90, 0.96)
		thrust_light.light_energy = peak_light
		thrust_light.omni_range = light_range
		thrust_light.omni_attenuation = 1.85
		thrust_light.position = Vector3(0.0, 0.0, -(1.05 if is_finisher else 0.70))
		container.add_child(thrust_light)

	var tw: Tween = container.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(container):
			return
		var thrust_raw: float = clampf(el / thrust_dur, 0.0, 1.0)
		var thrust_eased: float = 1.0 - pow(1.0 - thrust_raw, 2.5)
		var head_val: float = lerpf(0.12, 1.08, thrust_eased)

		var tail_val: float = 0.0
		var diss_val: float = 0.0
		if el > hold_until:
			var du: float = clampf((el - hold_until) / maxf(total_dur - hold_until, 0.05), 0.0, 1.0)
			diss_val = pow(du, 0.92)
			tail_val = lerpf(0.0, 0.42, pow(du, 1.25))

		var cur_len: float = lerpf(length_m * 0.84, length_m * 1.04, thrust_eased)
		spear_pivot.position = Vector3(0.0, 0.0, -advance_m * thrust_eased)
		spear_pivot.scale = Vector3(width_m, width_m, cur_len)

		lance_mat.set_shader_parameter("thrust_head", head_val)
		lance_mat.set_shader_parameter("thrust_tail", tail_val)
		lance_mat.set_shader_parameter("dissolve_progress", diss_val)

		if is_instance_valid(burst_pivot) and burst_mat != null:
			var bu: float = clampf(el / burst_dur, 0.0, 1.0)
			if bu >= 1.0:
				burst_pivot.visible = false
			else:
				var b_ease: float = 1.0 - pow(1.0 - bu, 2.4)
				var bw: float = lerpf(burst_w * 0.65, burst_w * 1.12, b_ease)
				var bl: float = lerpf(burst_len * 0.62, burst_len * 1.16, b_ease)
				burst_pivot.position = Vector3(0.0, 0.0, -(advance_m * thrust_eased + burst_offset))
				burst_pivot.scale = Vector3(bw, bw, bl)
				burst_mat.set_shader_parameter("dissolve_progress", smoothstep(0.24, 1.0, bu))

		if is_instance_valid(thrust_light):
			var lu: float = clampf(el / maxf(hold_until + 0.14, 0.18), 0.0, 1.0)
			thrust_light.light_energy = maxf(0.0, peak_light * pow(1.0 - lu, 1.7))
			if lu >= 1.0:
				thrust_light.visible = false
	, 0.0, total_dur, total_dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(spear_pivot):
			spear_pivot.visible = false
		if is_instance_valid(burst_pivot):
			burst_pivot.visible = false
		if is_instance_valid(thrust_light):
			thrust_light.visible = false)

	_schedule_node_free(container, container_life, ignore_ts)
	return container

## 紧凑点墨泼洒印记（直剑槽位 2 后撤地面几笔断续点墨；全程锁死 scale = 1.0，干笔侵蚀消散）
static func spawn_ink_compact_splat(parent: Node, ground_pos: Vector3, radius_m: float = 0.68,
		duration_s: float = 1.45, ignore_ts: bool = false) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ink_slash_master_resources()

	var root: Node3D = Node3D.new()
	root.name = "InkCompactSplat"
	_attach_node_at_global_xform(parent, root, Transform3D(Basis(Vector3.UP, randf_range(0.0, TAU)), ground_pos + Vector3(0.0, 0.036, 0.0)))

	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = VFX_SLAM_INK_SPLASH_SHADER
	mat.set_shader_parameter("splash_mode", 2)
	mat.set_shader_parameter("ink_splash_tex", get_slam_ink_splash_texture())
	mat.set_shader_parameter("marble_flow_tex", get_ink_marble_flow_texture())
	mat.set_shader_parameter("erosion_noise_tex", get_fire_slash_erosion_texture())
	mat.set_shader_parameter("brush_noise_tex", get_ink_brush_noise_texture())
	mat.set_shader_parameter("dark_floor", 0.030)
	mat.set_shader_parameter("reveal_progress", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	mat.render_priority = 2

	var plane: PlaneMesh = PlaneMesh.new()
	var sz: float = maxf(radius_m, 0.25) * 2.20
	plane.size = Vector2(sz, sz)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	register_ambient_combat_vfx(root, [mat], false)

	var dur: float = clampf(duration_s, 1.30, 1.70)
	var tw: Tween = root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(root):
			return
		# 0.08s 泼开到位后全程锁死 scale = 1.0，靠干笔噪点侵蚀渗干
		mat.set_shader_parameter("reveal_progress", clampf(el / 0.08, 0.0, 1.0))
		mat.set_shader_parameter("dissolve_progress", pow(clampf((el - dur * 0.44) / maxf(dur * 0.56, 0.10), 0.0, 1.0), 0.92))
	, 0.0, dur, dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mi):
			mi.visible = false)
	_schedule_node_free(root, maxf(dur + 0.45, 2.20), ignore_ts)
	return root

## 正前方狭长直线干笔墨拖痕 / 斩马刀 4 前向浓墨飞白墨沟（裁剪泼墨图 + 噪点软边零方框、全程锁死 scale = 1.0）
static func spawn_ink_linear_streak(parent: Node, start_pos: Vector3, forward_dir: Vector3,
		length_m: float = 5.4, width_m: float = 1.15, duration_s: float = 1.55,
		config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ink_slash_master_resources()

	var fwd: Vector3 = Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw: float = atan2(-fwd.x, -fwd.z)
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))
	var dur: float = clampf(duration_s, 1.30, 1.70)

	var root: Node3D = Node3D.new()
	root.name = "InkLinearBrushStreak"
	_attach_node_at_global_xform(parent, root, Transform3D(Basis(Vector3.UP, yaw), start_pos + Vector3(0.0, 0.038, 0.0)))

	# 沿局部 -Z（前向）延伸的狭长平面，UV.x = 0(起点) -> 1(远端)，UV.y = 0..1(横向)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = maxf(width_m * 0.5, 0.20)
	var len_z: float = maxf(length_m, 0.80)
	var p00: Vector3 = Vector3(-hw, 0.0, 0.0)
	var p10: Vector3 = Vector3(hw, 0.0, 0.0)
	var p11: Vector3 = Vector3(hw, 0.0, -len_z)
	var p01: Vector3 = Vector3(-hw, 0.0, -len_z)
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p00)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p10)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p11)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p00)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p11)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p01)
	var streak_mesh: ArrayMesh = st.commit()

	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = VFX_SLAM_INK_SPLASH_SHADER
	mat.set_shader_parameter("splash_mode", 1)
	mat.set_shader_parameter("ink_splash_tex", get_slam_ink_splash_texture())
	mat.set_shader_parameter("marble_flow_tex", get_ink_marble_flow_texture())
	mat.set_shader_parameter("erosion_noise_tex", get_fire_slash_erosion_texture())
	mat.set_shader_parameter("brush_noise_tex", get_ink_brush_noise_texture())
	mat.set_shader_parameter("dark_floor", 0.030)
	mat.set_shader_parameter("tile_u", clampf(length_m * 0.40, 1.1, 3.2))
	mat.set_shader_parameter("reveal_progress", 0.0)
	mat.set_shader_parameter("dissolve_progress", 0.0)
	mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	mat.render_priority = 2

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = streak_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	register_ambient_combat_vfx(root, [mat], false)

	var tw: Tween = root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(root):
			return
		# 0.08s 迅速刷出后全程锁死 scale = 1.0，干笔拉丝渗干
		mat.set_shader_parameter("reveal_progress", clampf(el / 0.08, 0.0, 1.0))
		mat.set_shader_parameter("dissolve_progress", pow(clampf((el - dur * 0.46) / maxf(dur * 0.54, 0.10), 0.0, 1.0), 0.92))
	, 0.0, dur, dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mi):
			mi.visible = false)

	_schedule_node_free(root, clampf(float(config.get("container_life", 2.20)), 2.20, 2.35), ignore_ts)
	return root

## 斩马刀槽位 2 专属：唯一 360° 立体泼墨砸地（1:1 咬死原 AOE 半径）
## - 地面层：tex_slam_ink_splash_gray.png 配数学径向防方框遮罩，0.08s 泼开后全程锁死 scale = 1.0，余韵 1.8s~2.0s 枯笔淡渗
## - 3D 立体层：4 道不对称高低错落 3D 弧形泼墨浪卷（vfx_ink_slash_wave shader_role=5）+ 16~20 滴重黑墨滴 + 8~10 块沾墨暗岩碎石 + 5~6 团贴地淡灰墨烟
static func spawn_cinematic_ink_slam(parent: Node, slam_pos: Vector3, forward: Vector3,
		config: Dictionary = {}) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	ensure_vfx_resources_cached()
	_ensure_ink_slash_master_resources()

	var fwd: Vector3 = Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw: float = atan2(-fwd.x, -fwd.z)

	var aoe_radius: float = maxf(float(config.get("aoe_radius", 3.8)), 1.4)
	var splash_dur: float = clampf(float(config.get("splash_duration", 1.92)), 1.80, 2.00)
	var master_dur: float = clampf(float(config.get("master_duration", 2.20)), 2.20, 2.35)
	var ignore_ts: bool = bool(config.get("ignore_time_scale", false))

	var root: Node3D = Node3D.new()
	root.name = "CinematicInkSlam360"
	_attach_node_at_global_xform(parent, root, Transform3D(Basis(Vector3.UP, yaw), slam_pos))

	# 1) 地面层：tex_slam_ink_splash_gray.png 0.08s 猛然泼开后全程锁死 scale = 1.0
	var splash_mat: ShaderMaterial = ShaderMaterial.new()
	splash_mat.shader = VFX_SLAM_INK_SPLASH_SHADER
	splash_mat.set_shader_parameter("splash_mode", 0)
	splash_mat.set_shader_parameter("ink_splash_tex", get_slam_ink_splash_texture())
	splash_mat.set_shader_parameter("marble_flow_tex", get_ink_marble_flow_texture())
	splash_mat.set_shader_parameter("erosion_noise_tex", get_fire_slash_erosion_texture())
	splash_mat.set_shader_parameter("brush_noise_tex", get_ink_brush_noise_texture())
	splash_mat.set_shader_parameter("dark_floor", 0.030)
	splash_mat.set_shader_parameter("reveal_progress", 0.0)
	splash_mat.set_shader_parameter("dissolve_progress", 0.0)
	splash_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	splash_mat.set_shader_parameter("radial_soft_inner", 0.37)
	splash_mat.set_shader_parameter("radial_hard_outer", 0.47)
	splash_mat.render_priority = 2

	var splash_plane: PlaneMesh = PlaneMesh.new()
	var splash_size: float = aoe_radius * 2.26
	splash_plane.size = Vector2(splash_size, splash_size)
	var splash_mi: MeshInstance3D = MeshInstance3D.new()
	splash_mi.name = "InkSlamGroundSplash"
	splash_mi.mesh = splash_plane
	splash_mi.material_override = splash_mat
	splash_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splash_mi.position = Vector3(0.0, 0.042, 0.0)
	splash_mi.rotation.y = randf_range(0.0, TAU)
	root.add_child(splash_mi)

	# 2) 3D 立体层：4 道压低外卷的斜向水墨泼浪（套用新版水墨融合 Shader，外缘自带柔和淡白水晕，与地面泼墨融为一体）
	var wave_mat: ShaderMaterial = ShaderMaterial.new()
	wave_mat.shader = VFX_INK_SLASH_WAVE_SHADER
	wave_mat.set_shader_parameter("shader_role", 5)
	wave_mat.set_shader_parameter("ink_arc_tex", get_ink_slash_arc_texture())
	wave_mat.set_shader_parameter("marble_flow_tex", get_ink_marble_flow_texture())
	wave_mat.set_shader_parameter("erosion_noise_tex", get_fire_slash_erosion_texture())
	wave_mat.set_shader_parameter("brush_noise_tex", get_ink_brush_noise_texture())
	wave_mat.set_shader_parameter("flow_tile_u", 1.25)
	wave_mat.set_shader_parameter("dark_floor", 0.030)
	wave_mat.set_shader_parameter("seed_offset", randf_range(0.0, 56.0))
	wave_mat.set_shader_parameter("dissolve_progress", 0.0)
	wave_mat.set_shader_parameter("wave_fade_alpha", 1.0)
	wave_mat.render_priority = 4

	var wave_mi: MeshInstance3D = MeshInstance3D.new()
	wave_mi.name = "InkSlam3DWaves"
	wave_mi.mesh = _ink_splash_wave_mesh
	wave_mi.material_override = wave_mat
	wave_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wave_mi.position = Vector3(0.0, 0.025, 0.0)
	wave_mi.rotation.y = randf_range(0.0, TAU)
	wave_mi.scale = Vector3(aoe_radius * 0.48, 0.14, aoe_radius * 0.48)
	root.add_child(wave_mi)
	register_ambient_combat_vfx(root, [splash_mat, wave_mat], false)

	# 3) 向外弧线甩出 16~20 滴重黑墨滴
	var drop_amt: int = clampi(int(config.get("droplet_amount", 18)), 16, 20)
	spawn_ink_droplets_burst(root, slam_pos + Vector3(0.0, 0.14, 0.0), Vector3.UP, drop_amt, 0.80, 68.0, 4.4, 8.6, 1.18, aoe_radius * 0.30)

	# 4) 沾墨暗岩碎石（8~10 块）
	var rock_amt: int = clampi(int(config.get("debris_count", 9)), 8, 10)
	spawn_ink_rocks_burst(root, slam_pos, rock_amt, 1.45, aoe_radius * 0.66, 4.2, 8.8)

	# 5) 贴地缓散的淡灰墨烟（5~6 团）
	var mist_amt: int = clampi(int(config.get("mist_amount", 5)), 5, 6)
	spawn_ink_mist_burst(root, slam_pos, mist_amt, 1.72, aoe_radius * 0.66, 1.08)

	# 6) 极轻冷月白微光（绝不把地板染白）
	var slam_light: OmniLight3D = OmniLight3D.new()
	slam_light.name = "InkSlamMoonLight"
	slam_light.shadow_enabled = false
	slam_light.light_color = Color(0.86, 0.90, 0.96)
	slam_light.light_energy = clampf(float(config.get("light_energy", 1.05)), 0.55, 1.20)
	slam_light.omni_range = clampf(float(config.get("light_range", 3.4)), 2.4, 4.0)
	slam_light.omni_attenuation = 1.80
	slam_light.position = Vector3(0.0, 1.10, 0.0)
	root.add_child(slam_light)

	var peak_l: float = slam_light.light_energy
	var wave_dur: float = 0.72
	var tw: Tween = root.create_tween()
	if ignore_ts:
		tw.set_ignore_time_scale(true)
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(root):
			return
		# 地面层：0.08s 猛然泼开 -> 全程锁定 scale = 1.0 -> 后半段干笔拉丝与淡墨渗干
		splash_mat.set_shader_parameter("reveal_progress", clampf(el / 0.08, 0.0, 1.0))
		var p_diss: float = clampf((el - splash_dur * 0.46) / maxf(splash_dur * 0.54, 0.10), 0.0, 1.0)
		splash_mat.set_shader_parameter("dissolve_progress", p_diss)

		# 3D 立体浪卷：0.12s 掀起到位 -> 随后保持尺寸并干笔拉丝散尽
		if is_instance_valid(wave_mi):
			if el >= wave_dur:
				wave_mi.visible = false
			else:
				var rise_u: float = clampf(el / 0.12, 0.0, 1.0)
				var rise_e: float = 1.0 - pow(1.0 - rise_u, 2.6)
				var r_cur: float = lerpf(aoe_radius * 0.48, aoe_radius * 1.04, rise_e)
				var h_cur: float = lerpf(0.14, 0.72, rise_e)
				wave_mi.scale = Vector3(r_cur, h_cur, r_cur)
				var w_diss: float = clampf((el - 0.18) / maxf(wave_dur - 0.18, 0.08), 0.0, 1.0)
				wave_mat.set_shader_parameter("dissolve_progress", pow(w_diss, 0.92))
				wave_mat.set_shader_parameter("wave_fade_alpha", 1.0 - smoothstep(0.80, 1.0, w_diss))

		if is_instance_valid(slam_light):
			var lu: float = clampf(el / 0.55, 0.0, 1.0)
			slam_light.light_energy = maxf(0.0, peak_l * pow(1.0 - lu, 1.65))
			if lu >= 1.0:
				slam_light.visible = false
	, 0.0, splash_dur, splash_dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(splash_mi):
			splash_mi.visible = false
		if is_instance_valid(wave_mi):
			wave_mi.visible = false)

	_schedule_node_free(root, master_dur, ignore_ts)
	return root


# ==============================================================================
# 冰系 3 组元素共鸣 VFX 管线（4 个 Blender 真 3D GLB 模型 + 大事件体量 + 无飘字状态微粒）
# ==============================================================================

static func _extract_first_mesh_from_node(node: Node) -> Mesh:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for child: Node in node.get_children():
		var found: Mesh = _extract_first_mesh_from_node(child)
		if found != null:
			return found
	return null

static func _load_vfx_glb_mesh(res_path: String) -> Mesh:
	if _vfx_glb_mesh_cache.has(res_path):
		return _vfx_glb_mesh_cache[res_path] as Mesh
	var resolved: Mesh = null
	if ResourceLoader.exists(res_path):
		var res: Resource = load(res_path)
		if res is Mesh:
			resolved = res as Mesh
		elif res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			if inst != null:
				resolved = _extract_first_mesh_from_node(inst)
				inst.free()
	if resolved == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var doc: GLTFDocument = GLTFDocument.new()
			var state: GLTFState = GLTFState.new()
			if doc.append_from_file(abs_path, state) == OK:
				var gen_scene: Node = doc.generate_scene(state)
				if gen_scene != null:
					resolved = _extract_first_mesh_from_node(gen_scene)
					gen_scene.free()
	if resolved != null:
		_vfx_glb_mesh_cache[res_path] = resolved
	return resolved

static func _get_vfx_crystal_cluster_mesh() -> Mesh:
	return _load_vfx_glb_mesh(VFX_MESH_CRYSTAL_CLUSTER_PATH)

static func _get_vfx_shockwave_skirt_mesh() -> Mesh:
	return _load_vfx_glb_mesh(VFX_MESH_SHOCKWAVE_SKIRT_PATH)

static func _get_vfx_vortex_column_mesh() -> Mesh:
	return _load_vfx_glb_mesh(VFX_MESH_VORTEX_COLUMN_PATH)

static func _get_vfx_burst_shards_mesh() -> Mesh:
	return _load_vfx_glb_mesh(VFX_MESH_BURST_SHARDS_PATH)

static func _spawn_resonance_ice_3d_shards(parent: Node, center_pos: Vector3, amount: int = 14,
		speed_min: float = 5.2, speed_max: float = 10.4, life_s: float = 1.25,
		scale_min_v: float = 0.96, scale_max_v: float = 1.72) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	_ensure_ice_slash_master_resources()
	var gp: GPUParticles3D = GPUParticles3D.new()
	gp.name = "ResonanceIce3DShards"
	gp.emitting = false
	gp.local_coords = false
	gp.amount = clampi(amount, 8, 20)
	gp.lifetime = clampf(life_s, 0.90, 1.45)
	gp.one_shot = true
	gp.explosiveness = 0.96
	gp.randomness = 0.42
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.36
	pm.direction = Vector3(0.0, 0.55, 0.0).normalized()
	pm.spread = 84.0
	pm.initial_velocity_min = speed_min
	pm.initial_velocity_max = speed_max
	pm.gravity = Vector3(0.0, -18.5, 0.0)
	pm.damping_min = 0.7
	pm.damping_max = 2.0
	pm.angular_velocity_min = -340.0
	pm.angular_velocity_max = 340.0
	pm.scale_min = scale_min_v
	pm.scale_max = scale_max_v
	var fade_grad: Gradient = Gradient.new()
	fade_grad.offsets = PackedFloat32Array([0.0, 0.68, 1.0])
	fade_grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.92), Color(1, 1, 1, 0.0)])
	var fade_tex: GradientTexture1D = GradientTexture1D.new()
	fade_tex.gradient = fade_grad
	pm.color_ramp = fade_tex
	gp.process_material = pm
	gp.draw_pass_1 = _ice_slash_shard_mesh
	gp.material_override = _ice_slash_shard_mat
	_attach_node_at_global_xform(parent, gp, Transform3D(Basis.IDENTITY, center_pos))
	gp.restart()
	gp.emitting = true
	return gp

## 炽霜爆龙卷风专属：沿龙卷漏斗轨迹螺旋甩升的亮橙火星 + 3D 碎冰碴
static func _spawn_resonance_tornado_spiral_particles(parent: Node, ground_pos: Vector3,
		ember_amount: int = 14, shard_amount: int = 12, life_s: float = 1.25) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	_ensure_ice_slash_master_resources()

	# 1) 12~16 颗顺龙卷螺旋甩升的亮橙火星
	var embers: GPUParticles3D = GPUParticles3D.new()
	embers.name = "TornadoSpiralEmbers"
	embers.emitting = false
	embers.local_coords = false
	embers.amount = clampi(ember_amount, 12, 16)
	embers.lifetime = clampf(life_s, 0.95, 1.40)
	embers.one_shot = true
	embers.explosiveness = 0.65
	embers.randomness = 0.35
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var epm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	epm.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	epm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	epm.emission_ring_axis = Vector3.UP
	epm.emission_ring_height = 0.55
	epm.emission_ring_radius = 0.95
	epm.emission_ring_inner_radius = 0.35
	epm.direction = Vector3.UP
	epm.spread = 28.0
	epm.initial_velocity_min = 3.2
	epm.initial_velocity_max = 5.6
	epm.orbit_velocity_min = 0.72
	epm.orbit_velocity_max = 1.25
	epm.radial_accel_min = 1.2
	epm.radial_accel_max = 2.6
	epm.gravity = Vector3(0.0, -1.2, 0.0)
	epm.scale_min = 0.85
	epm.scale_max = 1.45
	var egrad: Gradient = Gradient.new()
	egrad.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	egrad.colors = PackedColorArray([
		Color(1.0, 0.92, 0.64, 1.0),
		Color(1.0, 0.44, 0.06, 0.96),
		Color(0.88, 0.22, 0.04, 0.65),
		Color(0.55, 0.08, 0.02, 0.0),
	])
	var egtex: GradientTexture1D = GradientTexture1D.new()
	egtex.gradient = egrad
	epm.color_ramp = egtex
	embers.process_material = epm

	var emesh: BoxMesh = BoxMesh.new()
	emesh.size = Vector3(0.032, 0.095, 0.032)
	var emat: StandardMaterial3D = StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	emat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	emat.vertex_color_use_as_albedo = true
	emat.albedo_color = Color.WHITE
	emat.emission_enabled = true
	emat.emission = Color(1.0, 0.52, 0.12)
	emat.emission_energy_multiplier = 1.85
	emesh.material = emat
	embers.draw_pass_1 = emesh
	embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	_attach_node_at_global_xform(parent, embers, Transform3D(Basis.IDENTITY, ground_pos + Vector3(0.0, 0.45, 0.0)))
	embers.restart()
	embers.emitting = true

	# 2) 10~14 块顺龙卷螺旋甩升的受光 3D 碎冰碴
	var shards: GPUParticles3D = GPUParticles3D.new()
	shards.name = "TornadoSpiralIceShards"
	shards.emitting = false
	shards.local_coords = false
	shards.amount = clampi(shard_amount, 10, 14)
	shards.lifetime = clampf(life_s * 1.05, 1.0, 1.45)
	shards.one_shot = true
	shards.explosiveness = 0.72
	shards.randomness = 0.38
	shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	spm.emission_ring_axis = Vector3.UP
	spm.emission_ring_height = 0.65
	spm.emission_ring_radius = 1.05
	spm.emission_ring_inner_radius = 0.40
	spm.direction = Vector3.UP
	spm.spread = 32.0
	spm.initial_velocity_min = 3.4
	spm.initial_velocity_max = 6.0
	spm.orbit_velocity_min = 0.65
	spm.orbit_velocity_max = 1.15
	spm.radial_accel_min = 1.5
	spm.radial_accel_max = 3.2
	spm.gravity = Vector3(0.0, -4.8, 0.0)
	spm.angular_velocity_min = -320.0
	spm.angular_velocity_max = 320.0
	spm.scale_min = 0.95
	spm.scale_max = 1.68
	var sgrad: Gradient = Gradient.new()
	sgrad.offsets = PackedFloat32Array([0.0, 0.70, 1.0])
	sgrad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.92), Color(1, 1, 1, 0.0)])
	var sgtex: GradientTexture1D = GradientTexture1D.new()
	sgtex.gradient = sgrad
	spm.color_ramp = sgtex
	shards.process_material = spm
	shards.draw_pass_1 = _ice_slash_shard_mesh
	shards.material_override = _ice_slash_shard_mat
	_attach_node_at_global_xform(parent, shards, Transform3D(Basis.IDENTITY, ground_pos + Vector3(0.0, 0.55, 0.0)))
	shards.restart()
	shards.emitting = true

## 炽霜爆专属：沿气旋中上段叠加 6~8 团慢速升腾、边升边膨大淡出的柔和白蒸汽云团（打破规整漏斗几何感）
static func _spawn_resonance_steam_plume_clouds(parent: Node, ground_pos: Vector3, amount: int = 7, life_s: float = 1.32) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return null
	var gp: GPUParticles3D = GPUParticles3D.new()
	gp.name = "ThermalSteamPlumeClouds"
	gp.emitting = false
	gp.local_coords = false
	gp.amount = clampi(amount, 6, 8)
	gp.lifetime = clampf(life_s, 1.05, 1.50)
	gp.one_shot = true
	gp.explosiveness = 0.62
	gp.randomness = 0.35
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_height = 2.45
	pm.emission_ring_radius = 1.15
	pm.emission_ring_inner_radius = 0.22
	pm.direction = Vector3.UP
	pm.spread = 26.0
	pm.initial_velocity_min = 0.95
	pm.initial_velocity_max = 1.85
	pm.orbit_velocity_min = 0.22
	pm.orbit_velocity_max = 0.45
	pm.gravity = Vector3(0.0, 0.35, 0.0)
	pm.damping_min = 0.9
	pm.damping_max = 1.6
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -32.0
	pm.angular_velocity_max = 32.0
	pm.scale_min = 1.15
	pm.scale_max = 1.65
	# 边升腾边膨大淡出
	var sc_curve: Curve = Curve.new()
	sc_curve.add_point(Vector2(0.0, 0.55))
	sc_curve.add_point(Vector2(0.35, 1.05))
	sc_curve.add_point(Vector2(1.0, 1.68))
	var sc_tex: CurveTexture = CurveTexture.new()
	sc_tex.curve = sc_curve
	pm.scale_curve = sc_tex
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.18, 0.58, 1.0])
	grad.colors = PackedColorArray([
		Color(0.863, 0.894, 0.933, 0.0),
		Color(0.863, 0.894, 0.933, 0.42),
		Color(0.680, 0.735, 0.790, 0.26),
		Color(0.620, 0.671, 0.722, 0.0),
	])
	var gtex: GradientTexture1D = GradientTexture1D.new()
	gtex.gradient = grad
	pm.color_ramp = gtex
	gp.process_material = pm

	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(1.45, 1.45)
	var smat: StandardMaterial3D = StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	smat.disable_fog = true
	smat.vertex_color_use_as_albedo = true
	smat.albedo_texture = get_sword_pierce_dark_smoke_texture()
	qm.material = smat
	gp.draw_pass_1 = qm
	_attach_node_at_global_xform(parent, gp, Transform3D(Basis.IDENTITY, ground_pos + Vector3(0.0, 2.05, 0.0)))
	gp.restart()
	gp.emitting = true
	return gp

## 1. 冰 + 火：「炽霜爆」（紧凑轻盈透气高压白蒸汽涡 + 7 团升腾云团 + 柔化蒸汽裙摆 + 螺旋火星碎冰）
static func _spawn_resonance_fire_ice_burst(host: Node, pos: Vector3, _target_node: Node3D, profile: Dictionary) -> void:
	var ground_hit: Dictionary = _sample_resonance_ground_hit(host, pos)
	var ground_pos: Vector3 = ground_hit["position"] as Vector3
	var ground_nrm: Vector3 = ground_hit["normal"] as Vector3
	var chest_pos: Vector3 = ground_pos + Vector3.UP * 1.10
	var container_life: float = float(profile.get("container_life", 1.8))
	var skirt_diam: float = float(profile.get("skirt_diameter", 5.0))
	var tornado_h: float = float(profile.get("tornado_height", 3.25))
	var tornado_r_scale: float = float(profile.get("tornado_radius_scale", 0.66))
	var tornado_life: float = float(profile.get("tornado_life", 1.38))
	var core_diam: float = float(profile.get("core_diameter", 2.4))

	var root: Node3D = Node3D.new()
	root.name = "ResonanceFireIceBurst"
	_attach_node_at_global_xform(host, root, Transform3D(Basis.IDENTITY, ground_pos))
	spawn_resonance_contrast_overlay(host, chest_pos)

	# 层 1：底部瞬爆热核（vfx_mesh_burst_shards.glb 直径 2.4m，短促白金->炽橙红热爆 + 暖橙瞬闪）
	var burst_mesh: Mesh = _get_vfx_burst_shards_mesh()
	if burst_mesh != null:
		var core_mat: ShaderMaterial = ShaderMaterial.new()
		core_mat.shader = VFX_RES_BURST_SHARDS_3D_SHADER
		core_mat.set_shader_parameter("burst_mode", 0)
		core_mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
		core_mat.set_shader_parameter("burst_luma_tex", get_res_ice_shatter_burst_texture())
		core_mat.set_shader_parameter("reveal_progress", 0.0)
		core_mat.set_shader_parameter("dissolve_progress", 0.0)
		core_mat.set_shader_parameter("opacity_scale", 0.92)
		core_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
		core_mat.render_priority = 9

		var core_mi: MeshInstance3D = MeshInstance3D.new()
		core_mi.name = "ThermalCoreBurstShards3D"
		core_mi.mesh = burst_mesh
		core_mi.material_override = core_mat
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core_mi.position = Vector3(0.0, 0.88, 0.0)
		core_mi.rotation = Vector3(randf_range(-0.25, 0.25), randf_range(0.0, TAU), randf_range(-0.25, 0.25))
		var core_target_s: float = core_diam / 3.6
		core_mi.scale = Vector3.ONE * (core_target_s * 0.25)
		root.add_child(core_mi)

		var core_tw: Tween = root.create_tween()
		core_tw.set_ignore_time_scale(true)
		core_tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(core_mi):
				return
			var u: float = clampf(t / 0.30, 0.0, 1.0)
			var pop: float = 1.0 - pow(1.0 - minf(t / 0.08, 1.0), 2.8)
			core_mi.scale = Vector3.ONE * lerpf(core_target_s * 0.25, core_target_s, pop)
			core_mat.set_shader_parameter("reveal_progress", clampf(t / 0.07, 0.0, 1.0))
			core_mat.set_shader_parameter("dissolve_progress", smoothstep(0.24, 1.0, u))
		, 0.0, 0.30, 0.30)
		core_tw.tween_callback(func() -> void:
			if is_instance_valid(core_mi):
				core_mi.visible = false
		)

	trigger_pooled_flash_light(
		host,
		chest_pos,
		Color(1.0, 0.54, 0.14),
		5.2,
		9.5,
		0.40,
		true,
		Color(1.0, 0.36, 0.06),
		0.18,
		2.6
	)

	# 层 1B：气旋中心叠加雷火共鸣同款冲天火焰爆炸（100% 复用 _spawn_resonance_fire_plume_sequence）
	var fl_profile: Dictionary = RESONANCE_PROFILES.get(&"fire_lightning", {}) as Dictionary
	var fl_ground_cfg: Dictionary = (fl_profile.get("ground_axis", {}) as Dictionary).duplicate()
	_spawn_resonance_fire_plume_sequence(host, ground_pos, fl_ground_cfg)

	# 层 2：主角视觉 —— 紧凑轻盈透气高压白蒸汽涡（恢复 4.5m 完整龙卷体量，Fresnel 柔边 + ALPHA 0.35~0.54）
	var col_mesh: Mesh = _get_vfx_vortex_column_mesh()
	if col_mesh != null:
		var col_mat: ShaderMaterial = ShaderMaterial.new()
		col_mat.shader = VFX_RES_VORTEX_COLUMN_3D_SHADER
		col_mat.set_shader_parameter("flow_noise_tex", get_fire_slash_erosion_texture())
		col_mat.set_shader_parameter("detail_noise_tex", get_sword_pierce_dark_smoke_texture())
		col_mat.set_shader_parameter("fade_out", 0.0)
		col_mat.set_shader_parameter("heat_intensity", 0.85)
		col_mat.set_shader_parameter("opacity_scale", 0.52)
		col_mat.set_shader_parameter("depth_softness", 0.45)
		col_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
		col_mat.render_priority = 7

		var col_mi: MeshInstance3D = MeshInstance3D.new()
		col_mi.name = "ThermalSteamVortex3D"
		col_mi.mesh = col_mesh
		col_mi.material_override = col_mat
		col_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var start_yaw: float = randf_range(0.0, TAU)
		col_mi.rotation = Vector3(0.0, start_yaw, 0.0)
		# 模型原生高 4.5m / 顶半径 1.92m -> 收矮至 3.25m、收瘦至顶半径 ~1.27m
		var target_y: float = tornado_h / 4.5
		col_mi.scale = Vector3(tornado_r_scale * 0.45, 0.14, tornado_r_scale * 0.45)
		root.add_child(col_mi)

		var col_tw: Tween = root.create_tween()
		col_tw.set_ignore_time_scale(true)
		col_tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(col_mi):
				return
			var form_e: float = 1.0 - pow(1.0 - clampf(t / 0.18, 0.0, 1.0), 2.8)
			var disperse_u: float = clampf((t - 0.78) / maxf(tornado_life - 0.78, 0.15), 0.0, 1.0)
			var cur_xz: float = lerpf(tornado_r_scale * 0.45, tornado_r_scale, form_e) * lerpf(1.0, 1.14, disperse_u)
			var cur_y: float = lerpf(0.14, target_y, form_e) * lerpf(1.0, 1.08, disperse_u)
			col_mi.scale = Vector3(cur_xz, cur_y, cur_xz)
			col_mi.rotation.y = start_yaw + t * 4.6
			col_mat.set_shader_parameter("flow_time", t * 1.40)
			col_mat.set_shader_parameter("heat_intensity", lerpf(0.85, 0.12, clampf(t / (tornado_life * 0.55), 0.0, 1.0)))
			col_mat.set_shader_parameter("fade_out", disperse_u)
		, 0.0, tornado_life, tornado_life)
		col_tw.tween_callback(func() -> void:
			if is_instance_valid(col_mi):
				col_mi.visible = false
		)

	# 层 3：接地处柔和透气蒸汽冲击裙摆（中心调轻防聚成死白，前 0.2s 内缘短促炽橙余温）
	var skirt_mesh: Mesh = _get_vfx_shockwave_skirt_mesh()
	if skirt_mesh != null:
		var skirt_mat: ShaderMaterial = ShaderMaterial.new()
		skirt_mat.shader = VFX_RES_SHOCKWAVE_SKIRT_3D_SHADER
		skirt_mat.set_shader_parameter("skirt_mode", 0)
		skirt_mat.set_shader_parameter("ring_tex", get_res_thermal_shock_ring_texture())
		skirt_mat.set_shader_parameter("erosion_tex", get_fire_slash_erosion_texture())
		skirt_mat.set_shader_parameter("ink_marble_tex", get_ink_marble_flow_texture())
		skirt_mat.set_shader_parameter("ink_splash_tex", get_slam_ink_splash_texture())
		skirt_mat.set_shader_parameter("luma_floor", 0.045)
		skirt_mat.set_shader_parameter("dissolve_progress", 0.0)
		skirt_mat.set_shader_parameter("heat_flash", 0.85)
		skirt_mat.set_shader_parameter("opacity_scale", 0.62)
		skirt_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
		skirt_mat.render_priority = 6

		var skirt_mi: MeshInstance3D = MeshInstance3D.new()
		skirt_mi.name = "ThermalShockwaveSkirt3D"
		skirt_mi.mesh = skirt_mesh
		skirt_mi.material_override = skirt_mat
		skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var n_up: Vector3 = ground_nrm.normalized() if ground_nrm.length_squared() > 0.001 else Vector3.UP
		var ref_z: Vector3 = Vector3.FORWARD if absf(n_up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var gx: Vector3 = n_up.cross(ref_z).normalized()
		var gz: Vector3 = gx.cross(n_up).normalized()
		var base_skirt_basis: Basis = Basis(gx, n_up, gz)
		var skirt_yaw0: float = randf_range(0.0, TAU)
		skirt_mi.basis = base_skirt_basis * Basis(Vector3.UP, skirt_yaw0)
		skirt_mi.position = Vector3(0.0, 0.03, 0.0)
		var target_xz: float = skirt_diam / 4.8
		skirt_mi.scale = Vector3(target_xz * 0.24, 0.28, target_xz * 0.24)
		root.add_child(skirt_mi)

		var skirt_dur: float = 1.22
		var skirt_tw: Tween = root.create_tween()
		skirt_tw.set_ignore_time_scale(true)
		skirt_tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(skirt_mi):
				return
			var exp_e: float = 1.0 - pow(1.0 - clampf(t / 0.18, 0.0, 1.0), 2.8)
			var cur_xz: float = lerpf(target_xz * 0.24, target_xz, exp_e)
			skirt_mi.scale = Vector3(cur_xz, lerpf(0.30, 1.02, exp_e), cur_xz)
			skirt_mi.basis = base_skirt_basis * Basis(Vector3.UP, skirt_yaw0 + t * 2.4)
			skirt_mat.set_shader_parameter("heat_flash", pow(1.0 - clampf(t / 0.20, 0.0, 1.0), 1.6))
			skirt_mat.set_shader_parameter("dissolve_progress", smoothstep(0.36, 1.0, clampf(t / skirt_dur, 0.0, 1.0)))
			skirt_mat.set_shader_parameter("flow_time", t * 1.45)
		, 0.0, skirt_dur, skirt_dur)
		skirt_tw.tween_callback(func() -> void:
			if is_instance_valid(skirt_mi):
				skirt_mi.visible = false
		)

	# 层 4：7 团慢速升腾膨大淡出的柔和白蒸汽云团（打破规整漏斗几何感）+ 螺旋甩升火星与碎冰
	_spawn_resonance_steam_plume_clouds(root, ground_pos, 7, 1.32)
	_spawn_resonance_tornado_spiral_particles(root, ground_pos, 14, 12, 1.24)
	_schedule_node_free(root, container_life, true)

## 2. 冰 + 雷：「寒雷碎甲」（100% 复用火雷折线落雷管线 + 5.4m 超大固态棱面立体冰爆 + 5.2m 霜裂 + 18 块大碎冰）
static func _spawn_resonance_lightning_ice_burst(host: Node, pos: Vector3, target_node: Node3D, profile: Dictionary) -> void:
	var ground_hit: Dictionary = _sample_resonance_ground_hit(host, pos)
	var ground_pos: Vector3 = ground_hit["position"] as Vector3
	var ground_nrm: Vector3 = ground_hit["normal"] as Vector3
	var chest_pos: Vector3 = ground_pos + Vector3.UP * 1.20
	var container_life: float = float(profile.get("container_life", 2.2))
	var burst_diam: float = float(profile.get("burst_diameter", 5.4))
	var frost_diam: float = float(profile.get("frost_diameter", 5.2))

	var root: Node3D = Node3D.new()
	root.name = "ResonanceLightningIceBurst"
	_attach_node_at_global_xform(host, root, Transform3D(Basis.IDENTITY, ground_pos))
	spawn_resonance_contrast_overlay(host, chest_pos)

	# 100% 复用已验收的火+雷折线落雷管线（纯白电芯 + 冷电光蓝外辉，零橙、零紫）
	var fl_profile: Dictionary = RESONANCE_PROFILES.get(&"fire_lightning", {}) as Dictionary
	var sky_cfg: Dictionary = (fl_profile.get("sky_axis", {}) as Dictionary).duplicate()
	sky_cfg["main_strike_duration"] = 0.14
	sky_cfg["main_flicker_duration"] = 0.22
	var finish_cfg: Dictionary = (fl_profile.get("finish_layer", {}) as Dictionary).duplicate()
	finish_cfg["lightning_light_energy"] = 6.2
	finish_cfg["lightning_light_range"] = 11.0

	var base_yaw: float = randf_range(0.0, TAU)

	# 落雷触地瞬间爆发绝对主角：5.4m 超大固态棱面立体冰爆 + 地面放射电弧 + 5.2m 霜裂 + 18 块大号 3D 碎冰碴
	var on_ice_impact: Callable = func() -> void:
		if not is_instance_valid(root):
			return
		# 地面放射折线电弧（复用火雷管线）+ 敌身缠绕细电弧
		_spawn_thor_ground_filaments(host, ground_pos, 5, 0.34)
		spawn_thor_target_wrap_arcs(host, target_node, ground_pos, 1.90, 0.42)

		# 主角 1：5.4m 超大立体放射碎晶星爆网（压低 HDR 去过曝白坨，固态棱面冰晶着色，定格 0.08s 后硬边碎裂）
		var burst_mesh: Mesh = _get_vfx_burst_shards_mesh()
		if burst_mesh != null:
			var burst_mat: ShaderMaterial = ShaderMaterial.new()
			burst_mat.shader = VFX_RES_BURST_SHARDS_3D_SHADER
			burst_mat.set_shader_parameter("burst_mode", 1)
			burst_mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
			burst_mat.set_shader_parameter("burst_luma_tex", get_res_ice_shatter_burst_texture())
			burst_mat.set_shader_parameter("reveal_progress", 0.0)
			burst_mat.set_shader_parameter("dissolve_progress", 0.0)
			burst_mat.set_shader_parameter("freeze_glint", 0.0)
			burst_mat.set_shader_parameter("opacity_scale", 0.95)
			burst_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
			burst_mat.render_priority = 8

			var burst_mi: MeshInstance3D = MeshInstance3D.new()
			burst_mi.name = "IceShatterBurstShards3D"
			burst_mi.mesh = burst_mesh
			burst_mi.material_override = burst_mat
			burst_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			burst_mi.position = Vector3(0.0, 1.35, 0.0)
			burst_mi.rotation = Vector3(randf_range(-0.18, 0.18), base_yaw, randf_range(-0.18, 0.18))
			# 原模型直径 3.6m -> 放大至 5.4m (1.50x)，立体高度约 3.0m
			var sxz: float = burst_diam / 3.6
			var sy: float = sxz * 0.92
			burst_mi.scale = Vector3(sxz * 0.25, sy * 0.25, sxz * 0.25)
			root.add_child(burst_mi)

			var b_tw: Tween = root.create_tween()
			b_tw.set_ignore_time_scale(true)
			b_tw.tween_method(func(t: float) -> void:
				if not is_instance_valid(burst_mi):
					return
				# 0.00~0.08s 极速撑满 -> 0.08~0.16s 峰值定格 0.08s -> 0.16~0.50s 按晶格大块硬边碎裂
				var pop: float = 1.0 - pow(1.0 - clampf(t / 0.08, 0.0, 1.0), 2.8)
				burst_mi.scale = Vector3(lerpf(sxz * 0.25, sxz, pop), lerpf(sy * 0.25, sy, pop), lerpf(sxz * 0.25, sxz, pop))
				burst_mat.set_shader_parameter("reveal_progress", clampf(t / 0.08, 0.0, 1.0))
				var glint: float = sin(clampf((t - 0.06) / 0.12, 0.0, 1.0) * PI) if (t >= 0.06 and t <= 0.18) else 0.0
				burst_mat.set_shader_parameter("freeze_glint", glint)
				burst_mat.set_shader_parameter("dissolve_progress", clampf((t - 0.16) / 0.34, 0.0, 1.0))
			, 0.0, 0.50, 0.50)
			b_tw.tween_callback(func() -> void:
				if is_instance_valid(burst_mi):
					burst_mi.visible = false
			)

		# 主角 1B：叠加一层低 HDR 固态棱面 tex_res_ice_shatter_burst_gray 强化碎晶星爆外轮廓（不糊白）
		var star_mat: ShaderMaterial = ShaderMaterial.new()
		star_mat.shader = VFX_RES_ICE_SHATTER_BURST_SHADER
		star_mat.set_shader_parameter("color_mode", 0)
		star_mat.set_shader_parameter("burst_tex", get_res_ice_shatter_burst_texture())
		star_mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
		star_mat.set_shader_parameter("ink_marble_tex", get_ink_marble_flow_texture())
		star_mat.set_shader_parameter("luma_floor", 0.050)
		star_mat.set_shader_parameter("reveal_progress", 0.0)
		star_mat.set_shader_parameter("dissolve_progress", 0.0)
		star_mat.set_shader_parameter("opacity_scale", 0.72)
		star_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
		star_mat.render_priority = 7

		var star_mi: MeshInstance3D = MeshInstance3D.new()
		star_mi.name = "IceShatterStarRim"
		star_mi.mesh = _get_unit_quad_mesh()
		star_mi.material_override = star_mat
		star_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var n_up_s: Vector3 = ground_nrm.normalized() if ground_nrm.length_squared() > 0.001 else Vector3.UP
		var ref_zs: Vector3 = Vector3.FORWARD if absf(n_up_s.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var gxs: Vector3 = n_up_s.cross(ref_zs).normalized()
		var gzs: Vector3 = gxs.cross(n_up_s).normalized()
		star_mi.basis = Basis(gxs, gzs, n_up_s) * Basis(Vector3.FORWARD, base_yaw)
		star_mi.position = Vector3(0.0, 0.14, 0.0)
		star_mi.scale = Vector3(burst_diam * 0.92, burst_diam * 0.92, 1.0)
		root.add_child(star_mi)

		var st_tw: Tween = root.create_tween()
		st_tw.set_ignore_time_scale(true)
		st_tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(star_mi):
				return
			star_mat.set_shader_parameter("reveal_progress", clampf(t / 0.08, 0.0, 1.0))
			star_mat.set_shader_parameter("dissolve_progress", clampf((t - 0.16) / 0.30, 0.0, 1.0))
		, 0.0, 0.46, 0.46)
		st_tw.tween_callback(func() -> void:
			if is_instance_valid(star_mi):
				star_mi.visible = false
		)

		# 主角 2：地面 5.2m 固态霜裂（锁死尺寸脆裂消散，零方框）
		var cracks_mat: ShaderMaterial = ShaderMaterial.new()
		cracks_mat.shader = VFX_SLAM_ICE_FROST_CRACKS_SHADER
		cracks_mat.set_shader_parameter("crack_mode", 0)
		cracks_mat.set_shader_parameter("frost_cracks_tex", get_slam_ice_frost_cracks_texture())
		cracks_mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
		cracks_mat.set_shader_parameter("ice_lut", get_ice_slash_lut())
		cracks_mat.set_shader_parameter("luma_floor", 0.045)
		cracks_mat.set_shader_parameter("reveal_progress", 0.0)
		cracks_mat.set_shader_parameter("freeze_glint", 0.0)
		cracks_mat.set_shader_parameter("dissolve_progress", 0.0)
		cracks_mat.set_shader_parameter("core_hdr", 1.06)
		cracks_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
		cracks_mat.render_priority = 4

		var cracks_mi: MeshInstance3D = MeshInstance3D.new()
		cracks_mi.name = "SuperconductFrostCracks"
		cracks_mi.mesh = _get_unit_quad_mesh()
		cracks_mi.material_override = cracks_mat
		cracks_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cracks_mi.basis = Basis(gxs, gzs, n_up_s) * Basis(Vector3.FORWARD, randf_range(0.0, TAU))
		cracks_mi.position = Vector3(0.0, 0.04, 0.0)
		cracks_mi.scale = Vector3(frost_diam, frost_diam, 1.0)
		root.add_child(cracks_mi)

		var c_tw: Tween = root.create_tween()
		c_tw.set_ignore_time_scale(true)
		c_tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(cracks_mi):
				return
			cracks_mat.set_shader_parameter("reveal_progress", clampf(t / 0.12, 0.0, 1.0))
			var cg: float = sin(clampf((t - 0.06) / 0.24, 0.0, 1.0) * PI) if (t >= 0.06 and t <= 0.30) else 0.0
			cracks_mat.set_shader_parameter("freeze_glint", cg)
			cracks_mat.set_shader_parameter("dissolve_progress", clampf((t - 0.72) / 0.68, 0.0, 1.0))
		, 0.0, 1.40, 1.40)
		c_tw.tween_callback(func() -> void:
			if is_instance_valid(cracks_mi):
				cracks_mi.visible = false
		)

		# 主角 3：向四周狂飙 18 块大号受光 3D 棱面碎冰碴
		_spawn_resonance_ice_3d_shards(root, chest_pos, 18, 6.2, 11.8, 1.32, 1.18, 2.08)

	# 立即劈落已验收的火雷折线主雷（0.14s 狠狠劈中目标并同步触发上述冰爆）
	_spawn_thor_omen_ground_lock(host, ground_pos, ground_nrm, 0.06)
	_spawn_thor_main_column(host, ground_pos, sky_cfg, finish_cfg, on_ice_impact)
	_schedule_node_free(root, container_life, true)

## 3. 冰 + 玄墨：「寒江雪」（锁死第一段 5 簇墨晶柱，重构第二段：墨骨霜锋纯净渐变 + 大块丝滑水墨霜浪）
static func _spawn_resonance_ink_ice_burst(host: Node, pos: Vector3, target_node: Node3D, profile: Dictionary) -> void:
	var ground_hit: Dictionary = _sample_resonance_ground_hit(host, pos)
	var ground_pos: Vector3 = ground_hit["position"] as Vector3
	var ground_nrm: Vector3 = ground_hit["normal"] as Vector3
	var container_life: float = float(profile.get("container_life", 2.2))
	var skirt_diam: float = float(profile.get("skirt_diameter", 5.2))
	var burst_diam: float = float(profile.get("burst_diameter", 4.2))
	var shatter_delay: float = float(profile.get("shatter_delay", 0.35))

	var root: Node3D = Node3D.new()
	root.name = "ResonanceInkIceBurst"
	_attach_node_at_global_xform(host, root, Transform3D(Basis.IDENTITY, ground_pos))
	spawn_resonance_contrast_overlay(host, ground_pos + Vector3.UP * 1.15)

	# 第一段（已通过，严格锁死造型与材质！）：5 簇 2.8m ~ 3.6m 巨型玄墨晶簇牢笼
	var cluster_holder: Node3D = Node3D.new()
	cluster_holder.name = "InkIceCrystalPrison3D"
	root.add_child(cluster_holder)

	var cluster_mesh: Mesh = _get_vfx_crystal_cluster_mesh()
	var spike_mat: ShaderMaterial = ShaderMaterial.new()
	spike_mat.shader = VFX_RES_INK_ICE_SPIKE_SHADER
	spike_mat.set_shader_parameter("ink_marble_tex", get_ink_marble_flow_texture())
	spike_mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
	spike_mat.set_shader_parameter("shatter_dissolve", 0.0)
	spike_mat.set_shader_parameter("frost_glint", 0.0)
	spike_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
	spike_mat.render_priority = 7

	var cluster_specs: Array[Dictionary] = [
		{"ang": 0.25, "r": 1.15, "h_scale": 1.42, "w_scale": 1.05, "tilt_in": 22.0},
		{"ang": 1.52, "r": 1.32, "h_scale": 1.24, "w_scale": 0.96, "tilt_in": 26.0},
		{"ang": 2.78, "r": 1.18, "h_scale": 1.36, "w_scale": 1.02, "tilt_in": 20.0},
		{"ang": 4.02, "r": 1.38, "h_scale": 1.14, "w_scale": 0.92, "tilt_in": 28.0},
		{"ang": 5.26, "r": 1.24, "h_scale": 1.30, "w_scale": 0.98, "tilt_in": 24.0},
	]
	var base_yaw: float = randf_range(0.0, TAU)
	var clusters: Array[MeshInstance3D] = []
	var target_h_scales: Array[float] = []
	var target_w_scales: Array[float] = []
	if cluster_mesh != null:
		for sp: Dictionary in cluster_specs:
			var ang: float = base_yaw + float(sp["ang"]) + randf_range(-0.16, 0.16)
			var r_off: float = float(sp["r"])
			var hs: float = float(sp["h_scale"])
			var ws: float = float(sp["w_scale"])
			var cmi: MeshInstance3D = MeshInstance3D.new()
			cmi.mesh = cluster_mesh
			cmi.material_override = spike_mat
			cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var radial: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
			cmi.position = radial * r_off + Vector3(0.0, -0.06, 0.0)
			var tangent: Vector3 = Vector3(-radial.z, 0.0, radial.x)
			cmi.basis = Basis(tangent, deg_to_rad(float(sp["tilt_in"]))) * Basis(Vector3.UP, ang + randf_range(-0.5, 0.5))
			cmi.scale = Vector3(ws, 0.08, ws)
			cluster_holder.add_child(cmi)
			clusters.append(cmi)
			target_h_scales.append(hs)
			target_w_scales.append(ws)

	# 晶簇巨牢 0.08s 破土刺出 -> 定格顿挫至 0.35s -> 轰然崩碎
	var sp_tw: Tween = root.create_tween()
	sp_tw.set_ignore_time_scale(true)
	sp_tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(cluster_holder):
			return
		var grow_e: float = 1.0 - pow(1.0 - clampf(t / 0.08, 0.0, 1.0), 2.8)
		for idx: int in range(clusters.size()):
			var cmi: MeshInstance3D = clusters[idx]
			if is_instance_valid(cmi):
				var w_v: float = target_w_scales[idx]
				cmi.scale = Vector3(w_v, lerpf(0.08, target_h_scales[idx], grow_e), w_v)
		var glint: float = clampf((t - 0.14) / maxf(shatter_delay - 0.14, 0.05), 0.0, 1.0)
		spike_mat.set_shader_parameter("frost_glint", glint)
	, 0.0, shatter_delay, shatter_delay)

	sp_tw.tween_callback(func() -> void:
		if not is_instance_valid(root):
			return
		if is_instance_valid(cluster_holder):
			cluster_holder.visible = false
		var live_base: Vector3 = target_node.global_position if is_instance_valid(target_node) else ground_pos
		var burst_center: Vector3 = live_base + Vector3.UP * 1.15

		# 第二段 A：立体碎晶星爆（vfx_mesh_burst_shards.glb，“墨骨霜锋”纯净顺滑渐变，严禁波纹迷彩）
		var burst_mesh: Mesh = _get_vfx_burst_shards_mesh()
		if burst_mesh != null:
			var b_mat: ShaderMaterial = ShaderMaterial.new()
			b_mat.shader = VFX_RES_BURST_SHARDS_3D_SHADER
			b_mat.set_shader_parameter("burst_mode", 2)
			b_mat.set_shader_parameter("crystal_noise_tex", get_ice_crystal_noise_texture())
			b_mat.set_shader_parameter("burst_luma_tex", get_res_ice_shatter_burst_texture())
			b_mat.set_shader_parameter("reveal_progress", 0.0)
			b_mat.set_shader_parameter("dissolve_progress", 0.0)
			b_mat.set_shader_parameter("freeze_glint", 0.55)
			b_mat.set_shader_parameter("opacity_scale", 0.96)
			b_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
			b_mat.render_priority = 8

			var b_mi: MeshInstance3D = MeshInstance3D.new()
			b_mi.name = "InkIceBurstShards3D"
			b_mi.mesh = burst_mesh
			b_mi.material_override = b_mat
			b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var target_s: float = burst_diam / 3.6
			b_mi.scale = Vector3.ONE * (target_s * 0.25)
			_attach_node_at_global_xform(root, b_mi, Transform3D(Basis(Vector3.UP, base_yaw), burst_center))

			var bt: Tween = b_mi.create_tween()
			bt.set_ignore_time_scale(true)
			bt.tween_method(func(el: float) -> void:
				if not is_instance_valid(b_mi):
					return
				var pop: float = 1.0 - pow(1.0 - clampf(el / 0.08, 0.0, 1.0), 2.8)
				b_mi.scale = Vector3.ONE * lerpf(target_s * 0.25, target_s, pop)
				b_mat.set_shader_parameter("reveal_progress", clampf(el / 0.07, 0.0, 1.0))
				b_mat.set_shader_parameter("freeze_glint", maxf(0.0, 0.55 * (1.0 - clampf(el / 0.16, 0.0, 1.0))))
				b_mat.set_shader_parameter("dissolve_progress", clampf((el - 0.14) / 0.30, 0.0, 1.0))
			, 0.0, 0.44, 0.44)
			bt.tween_callback(func() -> void:
				if is_instance_valid(b_mi):
					b_mi.visible = false
			)

		# 第二段 B：真正的水墨晕染由贴地 3D 气浪裙摆承担（极低平铺 0.52 ink_marble + slam_ink_splash 羽化）
		var skirt_mesh: Mesh = _get_vfx_shockwave_skirt_mesh()
		if skirt_mesh != null:
			var skirt_mat: ShaderMaterial = ShaderMaterial.new()
			skirt_mat.shader = VFX_RES_SHOCKWAVE_SKIRT_3D_SHADER
			skirt_mat.set_shader_parameter("skirt_mode", 1)
			skirt_mat.set_shader_parameter("ring_tex", get_res_thermal_shock_ring_texture())
			skirt_mat.set_shader_parameter("erosion_tex", get_fire_slash_erosion_texture())
			skirt_mat.set_shader_parameter("ink_marble_tex", get_ink_marble_flow_texture())
			skirt_mat.set_shader_parameter("ink_splash_tex", get_slam_ink_splash_texture())
			skirt_mat.set_shader_parameter("luma_floor", 0.045)
			skirt_mat.set_shader_parameter("dissolve_progress", 0.0)
			skirt_mat.set_shader_parameter("opacity_scale", 0.86)
			skirt_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
			skirt_mat.render_priority = 5

			var skirt_mi: MeshInstance3D = MeshInstance3D.new()
			skirt_mi.name = "InkFrostSkirtWave3D"
			skirt_mi.mesh = skirt_mesh
			skirt_mi.material_override = skirt_mat
			skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var n_up: Vector3 = ground_nrm.normalized() if ground_nrm.length_squared() > 0.001 else Vector3.UP
			var ref_z: Vector3 = Vector3.FORWARD if absf(n_up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
			var gx: Vector3 = n_up.cross(ref_z).normalized()
			var gz: Vector3 = gx.cross(n_up).normalized()
			var target_xz: float = skirt_diam / 4.8
			skirt_mi.scale = Vector3(target_xz * 0.25, 0.25, target_xz * 0.25)
			_attach_node_at_global_xform(root, skirt_mi, Transform3D(Basis(gx, n_up, gz) * Basis(Vector3.UP, randf_range(0.0, TAU)), live_base + Vector3(0.0, 0.03, 0.0)))

			var skirt_dur: float = 1.38
			var skirt_tw: Tween = skirt_mi.create_tween()
			skirt_tw.set_ignore_time_scale(true)
			skirt_tw.tween_method(func(t: float) -> void:
				if not is_instance_valid(skirt_mi):
					return
				var exp_e: float = 1.0 - pow(1.0 - clampf(t / 0.16, 0.0, 1.0), 2.6)
				var cur_xz: float = lerpf(target_xz * 0.25, target_xz, exp_e)
				skirt_mi.scale = Vector3(cur_xz, lerpf(0.28, 1.05, exp_e), cur_xz)
				skirt_mat.set_shader_parameter("dissolve_progress", clampf((t - 0.50) / (skirt_dur - 0.50), 0.0, 1.0))
				skirt_mat.set_shader_parameter("flow_time", t * 0.72)
			, 0.0, skirt_dur, skirt_dur)
			skirt_tw.tween_callback(func() -> void:
				if is_instance_valid(skirt_mi):
					skirt_mi.visible = false
			)

		trigger_pooled_flash_light(host, burst_center, Color(0.84, 0.93, 1.0), 4.6, 8.8, 0.28, false)

		# 第二段 C：6 团柔化淡黑灰墨烟 + 14 滴漆黑 3D 墨滴 + 12 块冷白 3D 碎冰碴
		spawn_ink_mist_burst(root, live_base, 6, 1.32, 1.25, 1.15)
		spawn_ink_droplets_burst(root, burst_center, Vector3.UP, 14, 1.20, 82.0, 4.4, 8.8, 1.15, 0.32)
		_spawn_resonance_ice_3d_shards(root, burst_center, 12, 5.4, 10.2, 1.24, 1.02, 1.78)
	)

	_schedule_node_free(root, container_life, true)

## 无飘字状态微粒 1：寒雷碎甲易伤提示（极克制的冷白/电蓝细碎冰电微粒环绕敌身）
static func create_armor_shatter_status_vfx() -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "ArmorShatterStatusVfx"
	if DisplayServer.get_name() == "headless":
		return holder
	var gp: GPUParticles3D = GPUParticles3D.new()
	gp.name = "IceElecOrbitMotes"
	gp.emitting = true
	gp.local_coords = true
	gp.amount = 8
	gp.lifetime = 0.85
	gp.randomness = 0.35
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_height = 0.95
	pm.emission_ring_radius = 0.58
	pm.emission_ring_inner_radius = 0.42
	pm.direction = Vector3.UP
	pm.spread = 22.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.65
	pm.orbit_velocity_min = 0.38
	pm.orbit_velocity_max = 0.62
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.65
	pm.scale_max = 1.15
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.72, 1.0])
	grad.colors = PackedColorArray([
		Color(0.969, 0.988, 1.0, 0.0),
		Color(0.969, 0.988, 1.0, 0.92),
		Color(0.24, 0.72, 1.0, 0.82),
		Color(0.24, 0.72, 1.0, 0.0),
	])
	var gtex: GradientTexture1D = GradientTexture1D.new()
	gtex.gradient = grad
	pm.color_ramp = gtex
	gp.process_material = pm

	var msh: BoxMesh = BoxMesh.new()
	msh.size = Vector3(0.024, 0.064, 0.024)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.88, 1.0)
	mat.emission_energy_multiplier = 1.35
	msh.material = mat
	gp.draw_pass_1 = msh
	gp.position = Vector3(0.0, 1.05, 0.0)
	holder.add_child(gp)
	return holder

## 无飘字状态微粒 2：寒江雪迟缓提示（极克制的低矮淡墨冷霜微粒缓流）
static func create_ink_frost_slow_status_vfx() -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "InkFrostSlowStatusVfx"
	if DisplayServer.get_name() == "headless":
		return holder
	var gp: GPUParticles3D = GPUParticles3D.new()
	gp.name = "InkFrostBindMotes"
	gp.emitting = true
	gp.local_coords = true
	gp.amount = 7
	gp.lifetime = 1.05
	gp.randomness = 0.40
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_height = 0.55
	pm.emission_ring_radius = 0.56
	pm.emission_ring_inner_radius = 0.30
	pm.direction = Vector3.DOWN
	pm.spread = 28.0
	pm.initial_velocity_min = 0.12
	pm.initial_velocity_max = 0.35
	pm.gravity = Vector3(0.0, -0.35, 0.0)
	pm.scale_min = 0.70
	pm.scale_max = 1.25
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	grad.colors = PackedColorArray([
		Color(0.06, 0.08, 0.11, 0.0),
		Color(0.06, 0.08, 0.11, 0.88),
		Color(0.749, 0.910, 0.961, 0.76),
		Color(0.969, 0.988, 1.0, 0.0),
	])
	var gtex: GradientTexture1D = GradientTexture1D.new()
	gtex.gradient = grad
	pm.color_ramp = gtex
	gp.process_material = pm

	var msh: BoxMesh = BoxMesh.new()
	msh.size = Vector3(0.032, 0.032, 0.032)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.disable_fog = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	msh.material = mat
	gp.draw_pass_1 = msh
	gp.position = Vector3(0.0, 0.52, 0.0)
	holder.add_child(gp)
	return holder

# ==============================================================================
# 玄墨收官 2 组共鸣：火+玄墨「焚墨爆」 & 雷+玄墨「墨雷劫」
# ==============================================================================

## 无飘字状态微粒 3：焚墨爆「焚烬灼烧」（4.0s 期间目标周身持续飘起极克制的暗黑焦灰片 + 微小亮橙火星）
static func create_burn_ink_status_vfx() -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "BurnInkStatusVfx"
	if DisplayServer.get_name() == "headless":
		return holder

	# 1) 暗黑焦灰片（4 粒克制上升）
	var gp_ash: GPUParticles3D = GPUParticles3D.new()
	gp_ash.name = "BurnInkAshFlakes"
	gp_ash.emitting = true
	gp_ash.local_coords = true
	gp_ash.amount = 4
	gp_ash.lifetime = 1.15
	gp_ash.randomness = 0.40
	gp_ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm_ash: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm_ash.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm_ash.emission_ring_axis = Vector3.UP
	pm_ash.emission_ring_height = 0.72
	pm_ash.emission_ring_radius = 0.52
	pm_ash.emission_ring_inner_radius = 0.24
	pm_ash.direction = Vector3.UP
	pm_ash.spread = 24.0
	pm_ash.initial_velocity_min = 0.35
	pm_ash.initial_velocity_max = 0.75
	pm_ash.gravity = Vector3(0.0, 0.12, 0.0)
	pm_ash.angular_velocity_min = -180.0
	pm_ash.angular_velocity_max = 180.0
	pm_ash.scale_min = 0.72
	pm_ash.scale_max = 1.20
	var grad_ash: Gradient = Gradient.new()
	grad_ash.offsets = PackedFloat32Array([0.0, 0.20, 0.78, 1.0])
	grad_ash.colors = PackedColorArray([
		Color(0.03, 0.03, 0.04, 0.0),
		Color(0.04, 0.04, 0.05, 0.90),
		Color(0.14, 0.11, 0.10, 0.72),
		Color(0.14, 0.11, 0.10, 0.0),
	])
	var gtex_ash: GradientTexture1D = GradientTexture1D.new()
	gtex_ash.gradient = grad_ash
	pm_ash.color_ramp = gtex_ash
	gp_ash.process_material = pm_ash
	var ash_mesh: BoxMesh = BoxMesh.new()
	ash_mesh.size = Vector3(0.042, 0.012, 0.034)
	var ash_mat: StandardMaterial3D = StandardMaterial3D.new()
	ash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	ash_mat.disable_fog = true
	ash_mat.vertex_color_use_as_albedo = true
	ash_mat.albedo_color = Color.WHITE
	ash_mesh.material = ash_mat
	gp_ash.draw_pass_1 = ash_mesh
	gp_ash.position = Vector3(0.0, 0.92, 0.0)
	holder.add_child(gp_ash)

	# 2) 微小亮橙火星（4 粒克制上升）
	var gp_emb: GPUParticles3D = GPUParticles3D.new()
	gp_emb.name = "BurnInkEmberMotes"
	gp_emb.emitting = true
	gp_emb.local_coords = true
	gp_emb.amount = 4
	gp_emb.lifetime = 0.85
	gp_emb.randomness = 0.35
	gp_emb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm_emb: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm_emb.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm_emb.emission_ring_axis = Vector3.UP
	pm_emb.emission_ring_height = 0.80
	pm_emb.emission_ring_radius = 0.50
	pm_emb.emission_ring_inner_radius = 0.22
	pm_emb.direction = Vector3.UP
	pm_emb.spread = 28.0
	pm_emb.initial_velocity_min = 0.55
	pm_emb.initial_velocity_max = 1.15
	pm_emb.gravity = Vector3(0.0, 0.25, 0.0)
	pm_emb.scale_min = 0.65
	pm_emb.scale_max = 1.10
	var grad_emb: Gradient = Gradient.new()
	grad_emb.offsets = PackedFloat32Array([0.0, 0.20, 0.72, 1.0])
	grad_emb.colors = PackedColorArray([
		Color(1.0, 0.92, 0.68, 0.0),
		Color(1.0, 0.78, 0.36, 0.95),
		Color(1.0, 0.30, 0.02, 0.82),
		Color(1.0, 0.22, 0.0, 0.0),
	])
	var gtex_emb: GradientTexture1D = GradientTexture1D.new()
	gtex_emb.gradient = grad_emb
	pm_emb.color_ramp = gtex_emb
	gp_emb.process_material = pm_emb
	var emb_mesh: BoxMesh = BoxMesh.new()
	emb_mesh.size = Vector3(0.020, 0.036, 0.020)
	var emb_mat: StandardMaterial3D = StandardMaterial3D.new()
	emb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	emb_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	emb_mat.disable_fog = true
	emb_mat.vertex_color_use_as_albedo = true
	emb_mat.albedo_color = Color.WHITE
	emb_mat.emission_enabled = true
	emb_mat.emission = Color(1.0, 0.44, 0.06)
	emb_mat.emission_energy_multiplier = 1.6
	emb_mesh.material = emb_mat
	gp_emb.draw_pass_1 = emb_mesh
	gp_emb.position = Vector3(0.0, 0.96, 0.0)
	holder.add_child(gp_emb)
	return holder

## 1. 火 + 玄墨：「焚墨烈焰横扫」（纯横向 7.2m 载体 5.5m 可见焦墨熔裂 + 低矮黑炎浪横扫，总清理 2.2s）
static func _spawn_resonance_fire_ink_burst(host: Node, pos: Vector3, _target_node: Node3D, profile: Dictionary) -> void:
	var ground_hit: Dictionary = _sample_resonance_ground_hit(host, pos)
	var ground_pos: Vector3 = ground_hit["position"] as Vector3
	var ground_nrm: Vector3 = ground_hit["normal"] as Vector3
	var chest_pos: Vector3 = ground_pos + Vector3.UP * 1.10
	var container_life: float = float(profile.get("container_life", 2.2))
	var ground_diam: float = float(profile.get("ground_diameter", 7.2))
	var skirt_diam: float = float(profile.get("skirt_diameter", 5.8))

	var root: Node3D = Node3D.new()
	root.name = "ResonanceFireInkBurst"
	_attach_node_at_global_xform(host, root, Transform3D(Basis.IDENTITY, ground_pos))
	spawn_resonance_contrast_overlay(host, chest_pos)

	var n_up: Vector3 = ground_nrm.normalized() if ground_nrm.length_squared() > 0.001 else Vector3.UP
	var ref_z: Vector3 = Vector3.FORWARD if absf(n_up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var gx: Vector3 = n_up.cross(ref_z).normalized()
	var gz: Vector3 = gx.cross(n_up).normalized()
	var base_yaw: float = randf_range(0.0, TAU)
	var ground_basis: Basis = Basis(gx, gz, n_up) * Basis(Vector3.FORWARD, base_yaw)

	# 强暖炽橙 OmniLight3D（半径 10.5m > 7.5m）+ 短促微震屏
	trigger_pooled_flash_light(host, chest_pos, Color(1.0, 0.38, 0.05), 6.2, 10.5, 0.32, true)
	_trigger_resonance_vertical_shake(host)

	# 视觉主角 A（底层 y = 0.03m）：漆黑实心焦墨池（7.2m 载体，0.06s 铺开到位后全程锁死 scale = 1.0）
	var seed_val: float = randf_range(0.0, 32.0)
	var ground_quad: QuadMesh = QuadMesh.new()
	ground_quad.size = Vector2(ground_diam, ground_diam)

	var pool_mat: ShaderMaterial = ShaderMaterial.new()
	pool_mat.shader = VFX_RES_FIRE_INK_GROUND_SHADER
	pool_mat.set_shader_parameter("layer_mode", 0)
	pool_mat.set_shader_parameter("ink_splash_tex", get_slam_ink_splash_texture())
	pool_mat.set_shader_parameter("burn_cracks_tex", get_res_burn_ink_cracks_texture())
	pool_mat.set_shader_parameter("erosion_tex", get_fire_slash_erosion_texture())
	pool_mat.set_shader_parameter("luma_floor", 0.04)
	pool_mat.set_shader_parameter("reveal_progress", 0.0)
	pool_mat.set_shader_parameter("cool_progress", 0.0)
	pool_mat.set_shader_parameter("fade_progress", 0.0)
	pool_mat.set_shader_parameter("opacity_scale", 0.94)
	pool_mat.set_shader_parameter("seed_offset", seed_val)
	pool_mat.render_priority = 4

	var pool_mi: MeshInstance3D = MeshInstance3D.new()
	pool_mi.name = "FireInkPoolGround"
	pool_mi.mesh = ground_quad
	pool_mi.material_override = pool_mat
	pool_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool_mi.basis = ground_basis
	pool_mi.position = Vector3(0.0, 0.03, 0.0)
	pool_mi.scale = Vector3.ONE
	root.add_child(pool_mi)

	# 视觉主角 A（上层 y = 0.05m）：熔金炽橙裂纹（7.2m 载体，前 0.22s 径向烧开 -> 冷却为暗红余烬 -> 同墨池淡渗）
	var cracks_mat: ShaderMaterial = ShaderMaterial.new()
	cracks_mat.shader = VFX_RES_FIRE_INK_GROUND_SHADER
	cracks_mat.set_shader_parameter("layer_mode", 1)
	cracks_mat.set_shader_parameter("ink_splash_tex", get_slam_ink_splash_texture())
	cracks_mat.set_shader_parameter("burn_cracks_tex", get_res_burn_ink_cracks_texture())
	cracks_mat.set_shader_parameter("erosion_tex", get_fire_slash_erosion_texture())
	cracks_mat.set_shader_parameter("luma_floor", 0.04)
	cracks_mat.set_shader_parameter("reveal_progress", 0.0)
	cracks_mat.set_shader_parameter("cool_progress", 0.0)
	cracks_mat.set_shader_parameter("fade_progress", 0.0)
	cracks_mat.set_shader_parameter("opacity_scale", 0.96)
	cracks_mat.set_shader_parameter("seed_offset", seed_val)
	cracks_mat.render_priority = 5

	var cracks_mi: MeshInstance3D = MeshInstance3D.new()
	cracks_mi.name = "FireInkBurnCracksGround"
	cracks_mi.mesh = ground_quad
	cracks_mi.material_override = cracks_mat
	cracks_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cracks_mi.basis = ground_basis
	cracks_mi.position = Vector3(0.0, 0.05, 0.0)
	cracks_mi.scale = Vector3.ONE
	root.add_child(cracks_mi)

	var g_tw: Tween = root.create_tween()
	g_tw.set_ignore_time_scale(true)
	g_tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(pool_mi) or not is_instance_valid(cracks_mi):
			return
		pool_mat.set_shader_parameter("reveal_progress", clampf(t / 0.06, 0.0, 1.0))
		cracks_mat.set_shader_parameter("reveal_progress", clampf(t / 0.22, 0.0, 1.0))
		var cool_p: float = clampf((t - 0.72) / 0.78, 0.0, 1.0)
		var fade_p: float = clampf((t - 1.20) / 0.80, 0.0, 1.0)
		cracks_mat.set_shader_parameter("cool_progress", cool_p)
		pool_mat.set_shader_parameter("fade_progress", fade_p)
		cracks_mat.set_shader_parameter("fade_progress", fade_p)
	, 0.0, 2.00, 2.00)
	g_tw.tween_callback(func() -> void:
		if is_instance_valid(pool_mi):
			pool_mi.visible = false
		if is_instance_valid(cracks_mi):
			cracks_mi.visible = false
	)

	# 视觉主角 B：低矮狂暴贴地黑炎浪（vfx_mesh_shockwave_skirt.glb，0.0s ~ 0.90s）
	# 高度压扁控制在 0.58m ~ 0.78m，从 1.0m 猛烈横扫膨胀至 5.8m（低倍率 1.20 平滑流体，零沙点）
	var skirt_mesh: Mesh = _get_vfx_shockwave_skirt_mesh()
	if skirt_mesh != null:
		var skirt_mat: ShaderMaterial = ShaderMaterial.new()
		skirt_mat.shader = VFX_RES_FIRE_INK_SKIRT_SHADER
		skirt_mat.set_shader_parameter("erosion_tex", get_fire_slash_erosion_texture())
		skirt_mat.set_shader_parameter("dissolve_progress", 0.0)
		skirt_mat.set_shader_parameter("opacity_scale", 0.94)
		skirt_mat.set_shader_parameter("depth_softness", 0.24)
		skirt_mat.set_shader_parameter("flow_time", 0.0)
		skirt_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
		skirt_mat.render_priority = 6

		var skirt_mi: MeshInstance3D = MeshInstance3D.new()
		skirt_mi.name = "FireInkSkirtWave3D"
		skirt_mi.mesh = skirt_mesh
		skirt_mi.material_override = skirt_mat
		skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		skirt_mi.basis = Basis(gx, n_up, gz) * Basis(Vector3.UP, randf_range(0.0, TAU))
		skirt_mi.position = Vector3(0.0, 0.025, 0.0)
		var start_xz: float = 1.0 / 4.8
		var target_xz: float = skirt_diam / 4.8
		skirt_mi.scale = Vector3(start_xz, 0.32, start_xz)
		root.add_child(skirt_mi)

		var s_tw: Tween = root.create_tween()
		s_tw.set_ignore_time_scale(true)
		s_tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(skirt_mi):
				return
			var exp_e: float = 1.0 - pow(1.0 - clampf(t / 0.18, 0.0, 1.0), 2.8)
			var cur_xz: float = lerpf(start_xz, target_xz, exp_e)
			# 原模型高 0.35~0.85m -> Y 缩放 0.86 压在 0.55~0.75m 低矮横扫
			var cur_y: float = lerpf(0.32, 0.86, exp_e) * (1.0 - smoothstep(0.45, 0.90, t) * 0.28)
			skirt_mi.scale = Vector3(cur_xz, cur_y, cur_xz)
			skirt_mat.set_shader_parameter("flow_time", t * 0.85)
			skirt_mat.set_shader_parameter("dissolve_progress", clampf((t - 0.16) / 0.74, 0.0, 1.0))
		, 0.0, 0.90, 0.90)
		s_tw.tween_callback(func() -> void:
			if is_instance_valid(skirt_mi):
				skirt_mi.visible = false
		)

	# 层 3：中心瞬爆（0.0s ~ 0.24s，平铺 tex_sword_pierce_burst_gray 炽金红瞬爆，干脆收尽不挡怪）
	var burst_mat: StandardMaterial3D = StandardMaterial3D.new()
	burst_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	burst_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	burst_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	burst_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	burst_mat.disable_fog = true
	burst_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	burst_mat.albedo_texture = get_sword_pierce_burst_texture()
	burst_mat.albedo_color = Color(1.0, 0.68, 0.24, 0.95)
	burst_mat.emission_enabled = true
	burst_mat.emission = Color(1.0, 0.42, 0.08)
	burst_mat.emission_energy_multiplier = 1.85
	burst_mat.render_priority = 7

	var burst_mi: MeshInstance3D = MeshInstance3D.new()
	burst_mi.name = "FireInkCenterBurstFlash"
	burst_mi.mesh = _get_unit_quad_mesh()
	burst_mi.material_override = burst_mat
	burst_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst_mi.basis = ground_basis
	burst_mi.position = Vector3(0.0, 0.52, 0.0)
	burst_mi.scale = Vector3(1.2, 1.2, 1.0)
	root.add_child(burst_mi)

	var b_tw: Tween = root.create_tween()
	b_tw.set_ignore_time_scale(true)
	b_tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(burst_mi):
			return
		var u: float = clampf(t / 0.24, 0.0, 1.0)
		var s: float = lerpf(1.2, 3.8, 1.0 - pow(1.0 - u, 2.6))
		burst_mi.scale = Vector3(s, s, 1.0)
		var a: float = (1.0 - smoothstep(0.22, 1.0, u)) * 0.92
		burst_mat.albedo_color = Color(1.0, lerpf(0.76, 0.28, u), lerpf(0.32, 0.04, u), a)
		burst_mat.emission_energy_multiplier = 1.85 * (1.0 - u)
	, 0.0, 0.24, 0.24)
	b_tw.tween_callback(func() -> void:
		if is_instance_valid(burst_mi):
			burst_mi.visible = false
	)

	# 层 4A：满场 4.8m 焦墨地阵范围缓缓卷升 22 片暗黑焦灰片（12）与亮橙火星（10）（0.2m ~ 2.8m，绝不堆在怪身上）
	var gp_ashes: GPUParticles3D = GPUParticles3D.new()
	gp_ashes.name = "FireInkBurstAshFlakes"
	gp_ashes.emitting = false
	gp_ashes.one_shot = true
	gp_ashes.explosiveness = 0.65
	gp_ashes.amount = 12
	gp_ashes.lifetime = 1.52
	gp_ashes.randomness = 0.42
	gp_ashes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm_a: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm_a.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm_a.emission_ring_axis = Vector3.UP
	pm_a.emission_ring_height = 0.30
	pm_a.emission_ring_radius = 2.35
	pm_a.emission_ring_inner_radius = 0.35
	pm_a.direction = Vector3.UP
	pm_a.spread = 26.0
	pm_a.initial_velocity_min = 1.15
	pm_a.initial_velocity_max = 2.35
	pm_a.gravity = Vector3(0.0, -0.25, 0.0)
	pm_a.damping_min = 1.6
	pm_a.damping_max = 2.4
	pm_a.angular_velocity_min = -200.0
	pm_a.angular_velocity_max = 200.0
	pm_a.scale_min = 0.78
	pm_a.scale_max = 1.38
	var ga: Gradient = Gradient.new()
	ga.offsets = PackedFloat32Array([0.0, 0.14, 0.76, 1.0])
	ga.colors = PackedColorArray([
		Color(0.03, 0.03, 0.04, 0.0),
		Color(0.04, 0.04, 0.05, 0.94),
		Color(0.14, 0.11, 0.10, 0.76),
		Color(0.14, 0.11, 0.10, 0.0),
	])
	var gta: GradientTexture1D = GradientTexture1D.new()
	gta.gradient = ga
	pm_a.color_ramp = gta
	gp_ashes.process_material = pm_a
	var am: BoxMesh = BoxMesh.new()
	am.size = Vector3(0.070, 0.014, 0.052)
	var amat: StandardMaterial3D = StandardMaterial3D.new()
	amat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	amat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	amat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	amat.disable_fog = true
	amat.vertex_color_use_as_albedo = true
	amat.albedo_color = Color.WHITE
	am.material = amat
	gp_ashes.draw_pass_1 = am
	gp_ashes.position = Vector3(0.0, 0.25, 0.0)
	root.add_child(gp_ashes)
	gp_ashes.restart()
	gp_ashes.emitting = true

	var gp_sparks: GPUParticles3D = GPUParticles3D.new()
	gp_sparks.name = "FireInkBurstEmbers"
	gp_sparks.emitting = false
	gp_sparks.one_shot = true
	gp_sparks.explosiveness = 0.68
	gp_sparks.amount = 10
	gp_sparks.lifetime = 1.42
	gp_sparks.randomness = 0.38
	gp_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm_e: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm_e.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm_e.emission_ring_axis = Vector3.UP
	pm_e.emission_ring_height = 0.35
	pm_e.emission_ring_radius = 2.25
	pm_e.emission_ring_inner_radius = 0.30
	pm_e.direction = Vector3.UP
	pm_e.spread = 30.0
	pm_e.initial_velocity_min = 1.35
	pm_e.initial_velocity_max = 2.60
	pm_e.gravity = Vector3(0.0, -0.28, 0.0)
	pm_e.damping_min = 1.8
	pm_e.damping_max = 2.6
	pm_e.scale_min = 0.70
	pm_e.scale_max = 1.22
	var ge: Gradient = Gradient.new()
	ge.offsets = PackedFloat32Array([0.0, 0.16, 0.72, 1.0])
	ge.colors = PackedColorArray([
		Color(1.0, 0.95, 0.74, 0.0),
		Color(1.0, 0.76, 0.30, 0.96),
		Color(1.0, 0.28, 0.02, 0.86),
		Color(1.0, 0.20, 0.0, 0.0),
	])
	var gte: GradientTexture1D = GradientTexture1D.new()
	gte.gradient = ge
	pm_e.color_ramp = gte
	gp_sparks.process_material = pm_e
	var em: BoxMesh = BoxMesh.new()
	em.size = Vector3(0.028, 0.032, 0.028)
	var emat: StandardMaterial3D = StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	emat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	emat.disable_fog = true
	emat.vertex_color_use_as_albedo = true
	emat.albedo_color = Color.WHITE
	emat.emission_enabled = true
	emat.emission = Color(1.0, 0.42, 0.04)
	emat.emission_energy_multiplier = 1.90
	em.material = emat
	gp_sparks.draw_pass_1 = em
	gp_sparks.position = Vector3(0.0, 0.28, 0.0)
	root.add_child(gp_sparks)
	gp_sparks.restart()
	gp_sparks.emitting = true

	# 层 4B：6 团极低透明度（峰值 0.32）贴地微熏黑墨烟（底端微映暖橙火光，不挡人）
	var smoke_tex: Texture2D = get_fire_smoke_texture()
	for s_i: int in range(6):
		var ang_s: float = (float(s_i) / 6.0) * TAU + randf_range(-0.35, 0.35)
		var r_s: float = randf_range(0.85, 2.05)
		var start_p: Vector3 = Vector3(cos(ang_s) * r_s, randf_range(0.24, 0.48), sin(ang_s) * r_s)
		var end_p: Vector3 = start_p + Vector3(cos(ang_s) * randf_range(0.35, 0.65), randf_range(0.85, 1.45), sin(ang_s) * randf_range(0.35, 0.65))
		var sm_mat: StandardMaterial3D = StandardMaterial3D.new()
		sm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		sm_mat.disable_fog = true
		sm_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		sm_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm_mat.albedo_texture = smoke_tex
		sm_mat.albedo_color = Color(0.10, 0.08, 0.08, 0.0)
		sm_mat.emission_enabled = true
		sm_mat.emission = Color(0.65, 0.20, 0.02)
		sm_mat.emission_energy_multiplier = 0.32
		sm_mat.render_priority = 5

		var sm_mi: MeshInstance3D = MeshInstance3D.new()
		sm_mi.name = "FireInkSmokePlume_%d" % s_i
		sm_mi.mesh = _get_unit_quad_mesh()
		sm_mi.material_override = sm_mat
		sm_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sm_mi.position = start_p
		var s0: float = randf_range(1.05, 1.35)
		var s1: float = s0 * randf_range(1.65, 2.05)
		sm_mi.scale = Vector3.ONE * s0
		root.add_child(sm_mi)

		var dur_s: float = randf_range(1.15, 1.50)
		var delay_s: float = 0.08 + float(s_i) * 0.03
		var sm_tw: Tween = root.create_tween()
		sm_tw.set_ignore_time_scale(true)
		sm_tw.tween_interval(delay_s)
		sm_tw.tween_method(func(u: float) -> void:
			if not is_instance_valid(sm_mi):
				return
			var ease_u: float = 1.0 - pow(1.0 - u, 1.8)
			sm_mi.position = start_p.lerp(end_p, ease_u)
			sm_mi.scale = Vector3.ONE * lerpf(s0, s1, ease_u)
			var a_in: float = smoothstep(0.0, 0.18, u)
			var a_out: float = 1.0 - smoothstep(0.42, 1.0, u)
			var fire_cool: float = 1.0 - smoothstep(0.0, 0.48, u)
			sm_mat.albedo_color = Color(lerpf(0.07, 0.18, fire_cool), lerpf(0.07, 0.09, fire_cool), 0.08, 0.32 * a_in * a_out)
			sm_mat.emission_energy_multiplier = 0.35 * fire_cool * a_out
		, 0.0, 1.0, dur_s)
		sm_tw.tween_callback(func() -> void:
			if is_instance_valid(sm_mi):
				sm_mi.visible = false
		)

	_schedule_node_free(root, container_life, true)

## 雷+玄墨专属双层折线玄墨天雷生成器（100% 复用火雷折线网格与 thor_bolt_01/02/03 贴图，严禁圆柱/漏斗）：
## - 底层：略粗高不透明漆黑折线墨雷（blend_mix, unshaded, fog_disabled, #030406）
## - 表层：紧贴叠加更锐利刺眼的纯白电芯 + 冰冷电光蓝外辉（blend_add, 零紫零橙）
static func _spawn_dual_ink_lightning_bolt(host: Node, ground_pos: Vector3, height_m: float, width_m: float,
		strike_dur: float, flicker_dur: float, cut_dur: float, tilt_deg: float = 0.0,
		on_impact: Callable = Callable()) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()

	var col_root: Node3D = Node3D.new()
	col_root.name = "DualInkLightningBolt"
	host.add_child(col_root)
	col_root.global_position = ground_pos
	var base_yaw: float = randf_range(0.0, TAU)
	var tilt_rad: float = deg_to_rad(tilt_deg)
	col_root.basis = Basis(Vector3.UP, base_yaw) * Basis(Vector3.RIGHT, tilt_rad)
	col_root.reset_physics_interpolation()

	var bolt_mesh: ArrayMesh = _get_thor_crossed_bolt_mesh()

	# 底层：略粗高不透明漆黑折线墨雷（blend_mix, #030406）
	var ink_mat: ShaderMaterial = ShaderMaterial.new()
	ink_mat.shader = VFX_RES_INK_BOLT_CORE_SHADER
	ink_mat.set_shader_parameter("vfx_tex", get_nb_thor_bolt_texture(0))
	ink_mat.set_shader_parameter("reveal_top_to_bottom", 0.0)
	ink_mat.set_shader_parameter("collapse_top", 0.0)
	ink_mat.set_shader_parameter("uv_flip", Vector2(1.0, 1.0))
	ink_mat.set_shader_parameter("edge_fade", 0.04)
	ink_mat.set_shader_parameter("edge_fade_y", 0.0)
	ink_mat.set_shader_parameter("grazing_fade", 0.85)
	ink_mat.set_shader_parameter("opacity_scale", 0.96)
	ink_mat.render_priority = 8

	var ink_mi: MeshInstance3D = MeshInstance3D.new()
	ink_mi.name = "InkBoltBlackLayer"
	ink_mi.mesh = bolt_mesh
	ink_mi.material_override = ink_mat
	ink_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink_mi.scale = Vector3(width_m * 1.18, height_m, width_m * 1.18)
	col_root.add_child(ink_mi)

	# 表层：紧贴叠加更锐利刺眼的纯白电芯 + 冰冷电光蓝外辉（blend_add，零紫零橙）
	var add_mat: ShaderMaterial = ShaderMaterial.new()
	add_mat.shader = VFX_RES_INK_BOLT_ADD_SHADER
	add_mat.set_shader_parameter("vfx_tex", get_nb_thor_bolt_texture(0))
	add_mat.set_shader_parameter("reveal_top_to_bottom", 0.0)
	add_mat.set_shader_parameter("collapse_top", 0.0)
	add_mat.set_shader_parameter("uv_flip", Vector2(1.0, 1.0))
	add_mat.set_shader_parameter("edge_fade", 0.04)
	add_mat.set_shader_parameter("edge_fade_y", 0.0)
	add_mat.set_shader_parameter("grazing_fade", 0.85)
	add_mat.set_shader_parameter("intensity_scale", 1.32)
	add_mat.set_shader_parameter("opacity_scale", 0.96)
	add_mat.render_priority = 9

	var add_mi: MeshInstance3D = MeshInstance3D.new()
	add_mi.name = "InkBoltElecAddLayer"
	add_mi.mesh = bolt_mesh
	add_mi.material_override = add_mat
	add_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_mi.scale = Vector3(width_m * 0.92, height_m, width_m * 0.92)
	col_root.add_child(add_mi)

	var tw: Tween = col_root.create_tween()
	tw.set_ignore_time_scale(true)

	# 阶段 1：极速自上而下劈落
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(col_root):
			return
		var prog: float = pow(u, 1.05)
		ink_mat.set_shader_parameter("reveal_top_to_bottom", prog)
		add_mat.set_shader_parameter("reveal_top_to_bottom", prog)
		add_mat.set_shader_parameter("intensity_scale", lerpf(1.15, 1.55, u))
	, 0.0, 1.0, strike_dur)

	# 阶段 2：砸地瞬爆
	tw.tween_callback(func() -> void:
		if not is_instance_valid(col_root):
			return
		var impact_tex: Texture2D = get_nb_thor_bolt_texture(2)
		ink_mat.set_shader_parameter("vfx_tex", impact_tex)
		add_mat.set_shader_parameter("vfx_tex", impact_tex)
		ink_mat.set_shader_parameter("reveal_top_to_bottom", 1.06)
		add_mat.set_shader_parameter("reveal_top_to_bottom", 1.06)
		add_mat.set_shader_parameter("intensity_scale", 1.75)
		if is_instance_valid(ink_mi):
			ink_mi.scale = Vector3(width_m * 1.30, height_m, width_m * 1.30)
		if is_instance_valid(add_mi):
			add_mi.scale = Vector3(width_m * 1.02, height_m, width_m * 1.02)
		if on_impact.is_valid():
			on_impact.call()
	)

	# 阶段 3：快速轮切 thor_bolt_03 -> 02 -> 01 并同步镜像翻转
	var cycle_seq: Array[int] = [2, 1, 0, 1]
	var last_step: Array[int] = [0]
	var step_sec: float = 0.055
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(col_root):
			return
		var step_i: int = int(floor(el / step_sec))
		if step_i != last_step[0]:
			last_step[0] = step_i
			var tex_i: Texture2D = get_nb_thor_bolt_texture(cycle_seq[step_i % cycle_seq.size()])
			var flip_v: Vector2 = Vector2(1.0 if (step_i % 2 == 0) else -1.0, 1.0)
			ink_mat.set_shader_parameter("vfx_tex", tex_i)
			add_mat.set_shader_parameter("vfx_tex", tex_i)
			ink_mat.set_shader_parameter("uv_flip", flip_v)
			add_mat.set_shader_parameter("uv_flip", flip_v)
		var relax: float = lerpf(1.10, 1.0, smoothstep(0.0, 0.08, el))
		if is_instance_valid(ink_mi):
			ink_mi.scale = Vector3(width_m * 1.18 * relax, height_m, width_m * 1.18 * relax)
		if is_instance_valid(add_mi):
			add_mi.scale = Vector3(width_m * 0.92 * relax, height_m, width_m * 0.92 * relax)
		var pulse: float = 0.5 + 0.5 * sin(el * 68.0)
		add_mat.set_shader_parameter("intensity_scale", lerpf(1.12, 1.62, pulse))
	, 0.0, flicker_dur, flicker_dur)

	# 阶段 4：自上而下骤然熄灭
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(col_root):
			return
		ink_mat.set_shader_parameter("collapse_top", u * 1.16)
		add_mat.set_shader_parameter("collapse_top", u * 1.16)
		var fade_a: float = 1.0 - smoothstep(0.65, 1.0, u)
		ink_mat.set_shader_parameter("opacity_scale", 0.96 * fade_a)
		add_mat.set_shader_parameter("opacity_scale", 0.96 * fade_a)
	, 0.0, 1.0, cut_dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(col_root):
			col_root.queue_free()
	)

## 雷+玄墨：枝状放射双层电弧（4 ~ 6 道，长 3.5m ~ 4.2m，底层漆黑墨弧 + 表层冷白蓝电弧）
static func _spawn_dual_ink_branch_arcs(host: Node, origin_pos: Vector3, count: int = 5,
		length_min: float = 3.5, length_max: float = 4.2, duration: float = 0.30) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()
	var arc_tex: Texture2D = get_nb_lightning_blade_arc_texture()
	var arc_mesh: ArrayMesh = _get_crossed_lightning_mesh()
	var base_ang: float = randf_range(0.0, TAU)
	for i: int in range(count):
		var ang: float = base_ang + (float(i) / float(maxi(count, 1))) * TAU + randf_range(-0.32, 0.32)
		var radial: Vector3 = Vector3(cos(ang), 0.0, sin(ang)).normalized()
		var len_m: float = randf_range(length_min, length_max)
		var mid_pos: Vector3 = origin_pos + radial * (len_m * 0.5) + Vector3.UP * randf_range(0.28, 0.85)
		var yaw: float = atan2(radial.x, radial.z) + PI * 0.5
		var pitch: float = deg_to_rad(randf_range(-20.0, 14.0))
		var b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)

		var arc_root: Node3D = Node3D.new()
		arc_root.name = "DualInkBranchArc_%d" % i
		_attach_node_at_global_xform(host, arc_root, Transform3D(b, mid_pos))

		var ink_mat: ShaderMaterial = ShaderMaterial.new()
		ink_mat.shader = VFX_RES_INK_BOLT_CORE_SHADER
		ink_mat.set_shader_parameter("vfx_tex", arc_tex)
		ink_mat.set_shader_parameter("edge_fade", 0.06)
		ink_mat.set_shader_parameter("edge_fade_y", 0.06)
		ink_mat.set_shader_parameter("grazing_fade", 0.55)
		ink_mat.set_shader_parameter("opacity_scale", 0.92)
		ink_mat.render_priority = 8

		var ink_mi: MeshInstance3D = MeshInstance3D.new()
		ink_mi.mesh = arc_mesh
		ink_mi.material_override = ink_mat
		ink_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ink_mi.scale = Vector3(len_m, len_m * 0.28, len_m * 0.24)
		arc_root.add_child(ink_mi)

		var add_mat: ShaderMaterial = ShaderMaterial.new()
		add_mat.shader = VFX_RES_INK_BOLT_ADD_SHADER
		add_mat.set_shader_parameter("vfx_tex", arc_tex)
		add_mat.set_shader_parameter("edge_fade", 0.06)
		add_mat.set_shader_parameter("edge_fade_y", 0.06)
		add_mat.set_shader_parameter("grazing_fade", 0.55)
		add_mat.set_shader_parameter("intensity_scale", 1.48)
		add_mat.set_shader_parameter("opacity_scale", 0.94)
		add_mat.render_priority = 9

		var add_mi: MeshInstance3D = MeshInstance3D.new()
		add_mi.mesh = arc_mesh
		add_mi.material_override = add_mat
		add_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_mi.scale = Vector3(len_m, len_m * 0.21, len_m * 0.18)
		arc_root.add_child(add_mi)

		var tw: Tween = arc_root.create_tween()
		tw.set_ignore_time_scale(true)
		var last_s: Array[int] = [0]
		tw.tween_method(func(el: float) -> void:
			if not is_instance_valid(arc_root):
				return
			var si: int = int(floor(el / 0.055))
			if si != last_s[0]:
				last_s[0] = si
				var fv: Vector2 = Vector2(1.0 if ((si + i) % 2 == 0) else -1.0, 1.0 if (si % 3 != 0) else -1.0)
				ink_mat.set_shader_parameter("uv_flip", fv)
				add_mat.set_shader_parameter("uv_flip", fv)
			var u: float = clampf(el / duration, 0.0, 1.0)
			var fade: float = 1.0 - smoothstep(0.45, 1.0, u)
			ink_mat.set_shader_parameter("opacity_scale", 0.92 * fade)
			add_mat.set_shader_parameter("opacity_scale", 0.94 * fade)
		, 0.0, duration, duration)
		tw.tween_callback(arc_root.queue_free)

## 雷+玄墨：链式黑白墨雷弧（传导至 5.5m 内邻近目标，双层漆黑墨弧 + 电白冷蓝弧）
static func spawn_resonance_lightning_ink_chain_arc(host: Node, from_pos: Vector3, to_pos: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	ensure_vfx_resources_cached()
	var diff: Vector3 = to_pos - from_pos
	var dist: float = diff.length()
	if dist < 0.15:
		return
	var dir: Vector3 = diff / dist
	var mid_pos: Vector3 = (from_pos + to_pos) * 0.5
	var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var side: Vector3 = up_ref.cross(dir).normalized()
	var true_up: Vector3 = dir.cross(side).normalized()
	# _get_crossed_lightning_mesh 沿局部 X 轴拉长
	var b: Basis = Basis(dir, true_up, side)

	var arc_root: Node3D = Node3D.new()
	arc_root.name = "ResonanceInkChainArc"
	_attach_node_at_global_xform(host, arc_root, Transform3D(b, mid_pos))

	var arc_tex: Texture2D = get_nb_lightning_blade_arc_texture()
	var arc_mesh: ArrayMesh = _get_crossed_lightning_mesh()

	var ink_mat: ShaderMaterial = ShaderMaterial.new()
	ink_mat.shader = VFX_RES_INK_BOLT_CORE_SHADER
	ink_mat.set_shader_parameter("vfx_tex", arc_tex)
	ink_mat.set_shader_parameter("edge_fade", 0.04)
	ink_mat.set_shader_parameter("edge_fade_y", 0.05)
	ink_mat.set_shader_parameter("grazing_fade", 0.40)
	ink_mat.set_shader_parameter("opacity_scale", 0.95)
	ink_mat.render_priority = 8

	var ink_mi: MeshInstance3D = MeshInstance3D.new()
	ink_mi.mesh = arc_mesh
	ink_mi.material_override = ink_mat
	ink_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink_mi.scale = Vector3(dist, clampf(dist * 0.22, 0.55, 1.05), clampf(dist * 0.18, 0.45, 0.85))
	arc_root.add_child(ink_mi)

	var add_mat: ShaderMaterial = ShaderMaterial.new()
	add_mat.shader = VFX_RES_INK_BOLT_ADD_SHADER
	add_mat.set_shader_parameter("vfx_tex", arc_tex)
	add_mat.set_shader_parameter("edge_fade", 0.04)
	add_mat.set_shader_parameter("edge_fade_y", 0.05)
	add_mat.set_shader_parameter("grazing_fade", 0.40)
	add_mat.set_shader_parameter("intensity_scale", 1.72)
	add_mat.set_shader_parameter("opacity_scale", 0.98)
	add_mat.render_priority = 9

	var add_mi: MeshInstance3D = MeshInstance3D.new()
	add_mi.mesh = arc_mesh
	add_mi.material_override = add_mat
	add_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_mi.scale = Vector3(dist, clampf(dist * 0.16, 0.42, 0.78), clampf(dist * 0.14, 0.35, 0.65))
	arc_root.add_child(add_mi)

	trigger_pooled_flash_light(host, to_pos, Color(0.62, 0.88, 1.0), 3.6, 6.2, 0.16, false)

	var dur: float = 0.28
	var tw: Tween = arc_root.create_tween()
	tw.set_ignore_time_scale(true)
	var last_s: Array[int] = [0]
	tw.tween_method(func(el: float) -> void:
		if not is_instance_valid(arc_root):
			return
		var si: int = int(floor(el / 0.05))
		if si != last_s[0]:
			last_s[0] = si
			var fv: Vector2 = Vector2(1.0 if (si % 2 == 0) else -1.0, 1.0 if (si % 3 != 0) else -1.0)
			ink_mat.set_shader_parameter("uv_flip", fv)
			add_mat.set_shader_parameter("uv_flip", fv)
		var u: float = clampf(el / dur, 0.0, 1.0)
		var fade: float = 1.0 - smoothstep(0.48, 1.0, u)
		ink_mat.set_shader_parameter("opacity_scale", 0.95 * fade)
		add_mat.set_shader_parameter("opacity_scale", 0.98 * fade)
	, 0.0, dur, dur)
	tw.tween_callback(arc_root.queue_free)

## 雷+玄墨：单敌 0.22s 精悍二段余雷（双层玄墨折线雷 + 短放射电弧 + 冷白瞬闪）
static func spawn_resonance_lightning_ink_second_strike(host: Node, pos: Vector3, _target_node: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	var ground_hit: Dictionary = _sample_resonance_ground_hit(host, pos)
	var ground_pos: Vector3 = ground_hit["position"] as Vector3
	var on_hit: Callable = func() -> void:
		if not is_instance_valid(host):
			return
		trigger_pooled_flash_light(host, ground_pos + Vector3.UP * 1.3, Color(0.66, 0.90, 1.0), 4.8, 8.5, 0.18, true)
		_spawn_dual_ink_branch_arcs(host, ground_pos + Vector3.UP * 0.35, 3, 2.2, 3.0, 0.24)
	_spawn_dual_ink_lightning_bolt(host, ground_pos, 7.0, 2.15, 0.08, 0.18, 0.07, randf_range(-5.0, 5.0), on_hit)

## 2. 雷 + 玄墨：「墨雷劫」（黑芯天雷、狂草断脉，总容器清理 2.2s）
static func _spawn_resonance_lightning_ink_burst(host: Node, pos: Vector3, target_node: Node3D, profile: Dictionary) -> void:
	var ground_hit: Dictionary = _sample_resonance_ground_hit(host, pos)
	var ground_pos: Vector3 = ground_hit["position"] as Vector3
	var ground_nrm: Vector3 = ground_hit["normal"] as Vector3
	var chest_pos: Vector3 = ground_pos + Vector3.UP * 1.18
	var container_life: float = float(profile.get("container_life", 2.2))
	var ring_diam: float = float(profile.get("ring_diameter", 5.25))
	var skirt_diam: float = float(profile.get("skirt_diameter", 4.8))
	var bolt_h: float = float(profile.get("bolt_height", 7.4))

	var root: Node3D = Node3D.new()
	root.name = "ResonanceLightningInkBurst"
	_attach_node_at_global_xform(host, root, Transform3D(Basis.IDENTITY, ground_pos))
	spawn_resonance_contrast_overlay(host, chest_pos)

	var n_up: Vector3 = ground_nrm.normalized() if ground_nrm.length_squared() > 0.001 else Vector3.UP
	var ref_z: Vector3 = Vector3.FORWARD if absf(n_up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var gx: Vector3 = n_up.cross(ref_z).normalized()
	var gz: Vector3 = gx.cross(n_up).normalized()
	var base_yaw: float = randf_range(0.0, TAU)

	# 落雷触地回调：强瞬闪 + 5 道 3.5m~4.2m 枝状放射双层电弧 + 地面狂草破阵环 + 低矮黑白水墨气浪 + 16 滴甩墨 + 5 团低矮淡灰墨雾
	var on_main_impact: Callable = func() -> void:
		if not is_instance_valid(root):
			return
		_trigger_resonance_vertical_shake(host)
		trigger_pooled_flash_light(host, ground_pos + Vector3.UP * 1.45, Color(0.62, 0.88, 1.0), 6.2, 11.0, 0.24, true)
		_spawn_dual_ink_branch_arcs(host, ground_pos + Vector3.UP * 0.22, 5, 3.5, 4.2, 0.34)
		spawn_thor_target_wrap_arcs(host, target_node, ground_pos, 1.85, 0.36)

		# 地面主角·狂草水墨破阵环（0.02s ~ 1.65s，直径 5.0m ~ 5.5m，展开到位后全程锁死 scale = 1.0）
		var ring_mat: ShaderMaterial = ShaderMaterial.new()
		ring_mat.shader = VFX_RES_LIGHTNING_INK_RING_SHADER
		ring_mat.set_shader_parameter("brush_ring_tex", get_res_ink_brush_ring_texture())
		ring_mat.set_shader_parameter("ink_marble_tex", get_ink_marble_flow_texture())
		ring_mat.set_shader_parameter("brush_noise_tex", get_ink_brush_noise_texture())
		ring_mat.set_shader_parameter("luma_floor", 0.04)
		ring_mat.set_shader_parameter("sweep_progress", 0.0)
		ring_mat.set_shader_parameter("elec_flash", 1.0)
		ring_mat.set_shader_parameter("dissolve_progress", 0.0)
		ring_mat.set_shader_parameter("opacity_scale", 0.94)
		ring_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
		ring_mat.render_priority = 4

		var ring_quad: QuadMesh = QuadMesh.new()
		ring_quad.size = Vector2(ring_diam, ring_diam)
		var ring_mi: MeshInstance3D = MeshInstance3D.new()
		ring_mi.name = "LightningInkBrushRingGround"
		ring_mi.mesh = ring_quad
		ring_mi.material_override = ring_mat
		ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_mi.basis = Basis(gx, gz, n_up) * Basis(Vector3.FORWARD, base_yaw)
		ring_mi.position = Vector3(0.0, 0.035, 0.0)
		# 全程锁死 scale = Vector3.ONE（绝不缩放消失）
		ring_mi.scale = Vector3.ONE
		root.add_child(ring_mi)

		var r_tw: Tween = root.create_tween()
		r_tw.set_ignore_time_scale(true)
		r_tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(ring_mi):
				return
			ring_mat.set_shader_parameter("sweep_progress", clampf(t / 0.12, 0.0, 1.0))
			var elec_w: float = (1.0 - smoothstep(0.10, 0.35, t)) * (0.72 + 0.28 * absf(sin(t * 78.0))) if t <= 0.35 else 0.0
			ring_mat.set_shader_parameter("elec_flash", elec_w)
			ring_mat.set_shader_parameter("dissolve_progress", clampf((t - 0.68) / 0.95, 0.0, 1.0))
		, 0.0, 1.63, 1.63)
		r_tw.tween_callback(func() -> void:
			if is_instance_valid(ring_mi):
				ring_mi.visible = false
		)

		# 贴地墨浪：低矮宽幅 vfx_mesh_shockwave_skirt.glb（直径 4.6m ~ 5.0m，低不透明度 + Fresnel 柔边）
		var skirt_mesh: Mesh = _get_vfx_shockwave_skirt_mesh()
		if skirt_mesh != null:
			var skirt_mat: ShaderMaterial = ShaderMaterial.new()
			skirt_mat.shader = VFX_RES_LIGHTNING_INK_SKIRT_SHADER
			skirt_mat.set_shader_parameter("ink_marble_tex", get_ink_marble_flow_texture())
			skirt_mat.set_shader_parameter("ink_splash_tex", get_slam_ink_splash_texture())
			skirt_mat.set_shader_parameter("brush_noise_tex", get_ink_brush_noise_texture())
			skirt_mat.set_shader_parameter("luma_floor", 0.04)
			skirt_mat.set_shader_parameter("dissolve_progress", 0.0)
			skirt_mat.set_shader_parameter("opacity_scale", 0.60)
			skirt_mat.set_shader_parameter("flow_time", 0.0)
			skirt_mat.set_shader_parameter("seed_offset", randf_range(0.0, 32.0))
			skirt_mat.render_priority = 5

			var skirt_mi: MeshInstance3D = MeshInstance3D.new()
			skirt_mi.name = "LightningInkSkirtWave3D"
			skirt_mi.mesh = skirt_mesh
			skirt_mi.material_override = skirt_mat
			skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			skirt_mi.basis = Basis(gx, n_up, gz) * Basis(Vector3.UP, randf_range(0.0, TAU))
			skirt_mi.position = Vector3(0.0, 0.025, 0.0)
			var target_xz: float = skirt_diam / 4.8
			skirt_mi.scale = Vector3(target_xz * 0.24, 0.20, target_xz * 0.24)
			root.add_child(skirt_mi)

			var sk_tw: Tween = root.create_tween()
			sk_tw.set_ignore_time_scale(true)
			sk_tw.tween_method(func(t: float) -> void:
				if not is_instance_valid(skirt_mi):
					return
				var exp_e: float = 1.0 - pow(1.0 - clampf(t / 0.18, 0.0, 1.0), 2.6)
				var cur_xz: float = lerpf(target_xz * 0.24, target_xz, exp_e)
				skirt_mi.scale = Vector3(cur_xz, lerpf(0.20, 0.54, exp_e), cur_xz)
				skirt_mat.set_shader_parameter("flow_time", t * 0.95)
				skirt_mat.set_shader_parameter("dissolve_progress", clampf((t - 0.14) / 0.72, 0.0, 1.0))
			, 0.0, 0.86, 0.86)
			sk_tw.tween_callback(func() -> void:
				if is_instance_valid(skirt_mi):
					skirt_mi.visible = false
			)

		# 四散崩出 16 滴漆黑 3D 甩墨滴 + 5 团低矮淡灰墨雾
		spawn_ink_droplets_burst(root, ground_pos + Vector3.UP * 0.85, Vector3.UP, 16, 1.15, 84.0, 4.6, 9.2, 1.12, 0.36)
		spawn_ink_mist_burst(root, ground_pos, 5, 1.22, 1.18, 1.05)

	# 纵向主角·3 道双层玄墨天雷（6.8m ~ 7.8m 高空猛劈，0.0s ~ 0.45s）
	_spawn_dual_ink_lightning_bolt(host, ground_pos, bolt_h, 2.65, 0.10, 0.24, 0.08, 0.0, on_main_impact)
	var sub_tw: Tween = root.create_tween()
	sub_tw.set_ignore_time_scale(true)
	sub_tw.tween_interval(0.03)
	sub_tw.tween_callback(func() -> void:
		if not is_instance_valid(host):
			return
		var off1: Vector3 = Vector3(cos(base_yaw), 0.0, sin(base_yaw)) * 0.42
		_spawn_dual_ink_lightning_bolt(host, ground_pos + off1, bolt_h * 0.94, 2.05, 0.09, 0.20, 0.07, 7.5)
	)
	sub_tw.tween_interval(0.035)
	sub_tw.tween_callback(func() -> void:
		if not is_instance_valid(host):
			return
		var off2: Vector3 = Vector3(cos(base_yaw + 2.35), 0.0, sin(base_yaw + 2.35)) * 0.48
		_spawn_dual_ink_lightning_bolt(host, ground_pos + off2, bolt_h * 0.90, 1.95, 0.09, 0.18, 0.07, -8.5)
	)

	_schedule_node_free(root, container_life, true)
