extends "res://scripts/main.gd"

## Loopbound 秘境唯一主场景（5 关多变体大演武台）强类型主控制器
## - 调用 apply_stage_preset(stage_index: int) -> void（支持 1..5）可一次性驱动：
##   1) 3 档电影感天色 + BackgroundPeaksRoot 远山高度爬层 + 云海高度/色彩联动
##   2) 出生点、进场镜头朝向与出口牌坊传送门方位轮换（0° / 120° / 240° / 60° / 0°）
##   3) 4 套战斗掩体分组显隐与碰撞体联动开关
##   4) 外圈 8 座石柱/火炉锚点氛围光与符文色调联动

const COMBAT_SCRIPT: Script = preload("res://scripts/combat/player_combat.gd")
const COMBAT_SKILL_HUD_SCRIPT: Script = preload("res://scripts/ui/combat_skill_hud.gd")
const ENCHANT_OVERLAY_SCENE: PackedScene = preload("res://scenes/ui/EnchantSelectionOverlay.tscn")
const RUN_SUMMARY_SCENE: PackedScene = preload("res://scenes/ui/RunSummaryOverlay.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/ruins_guard.tscn")
const GUARD_SCRIPT: GDScript = preload("res://scripts/enemies/ruins_guard.gd")
const SPAWN_PORTAL_SCRIPT: GDScript = preload("res://scripts/enemies/enemy_spawn_portal.gd")
const UIStyle: GDScript = preload("res://assets/ui/theme/loopbound_ui_style.gd")
const CALLIGRAPHY_FONT_PATH: String = "res://assets/fonts/MaShanZheng-Regular.ttf"
const DECAL_GROUND_VISUAL_LAYER_BIT: int = 1 << 9

@export_range(1, 5, 1) var initial_stage_index: int = 1
@export var portal_min_player_distance: float = 4.5
@export var boss_reinforce_hp_ratio: float = 0.55

var current_stage_index: int = 1
var _combat: Node = null
var _hud_layer: CanvasLayer = null
var _skill_hud: Control = null
var _enchant_overlay: EnchantSelectionOverlay = null
var _summary_overlay: RunSummaryOverlay = null
var _stage_banner_root: Control = null
var _stage_banner_label: Label = null
var _stage_banner_tween: Tween = null
var _portal_hint_wrap: Control = null
var _portal_hint_label: Label = null
var _transition_layer: CanvasLayer = null
var _transition_black: ColorRect = null
var _transition_vignette: TextureRect = null
var _portal_rift_vfx: MeshInstance3D = null

var _stage_enemies: Array[CharacterBody3D] = []
var _active_portals: Array[Node3D] = []
var _current_wave_index: int = 0
var _boss_enemy: CharacterBody3D = null
var _boss_reinforce_triggered: bool = false
var _portal_unlocked: bool = false
var _stage_cleared_handled: bool = false
var _is_transitioning: bool = false
var _run_ended: bool = false

var _world_env: WorldEnvironment = null
var _env: Environment = null
var _sky_mat: ShaderMaterial = null
var _sun_light: DirectionalLight3D = null
var _fill_light: DirectionalLight3D = null
var _peaks_root: Node3D = null
var _exit_portal_root: Node3D = null
var _cloud_rim: MeshInstance3D = null
var _cloud_mid: MeshInstance3D = null
var _cloud_deep: MeshInstance3D = null
var _fog_rim: FogVolume = null
var _fog_abyss: FogVolume = null

var _obstacle_groups: Dictionary = {}
var _brazier_lights: Array[OmniLight3D] = []
var _brazier_base_energies: Array[float] = []
var _brazier_phases: Array[float] = []
var _brazier_rune_mats: Array[StandardMaterial3D] = []
var _rim_rocks_root: Node3D = null
var _balustrade_root: Node3D = null
var _brazier_anchors_root: Node3D = null
var _portal_light: OmniLight3D = null
var _camera_barriers: Array[StaticBody3D] = []
var _time_accum: float = 0.0

## 5 关轮换角度（度）：第 1 关 0°、第 2 关 120°、第 3 关 240°、第 4 关 60°、第 5 关 0°
const STAGE_ROTATION_DEGREES: Dictionary = {
	1: 0.0,
	2: 120.0,
	3: 240.0,
	4: 60.0,
	5: 0.0,
}

## 5 关对应战斗掩体分组名
const STAGE_OBSTACLE_MAP: Dictionary = {
	1: "Obstacles_Open",
	2: "Obstacles_FourPillars",
	3: "Obstacles_SwordSteles",
	4: "Obstacles_RuinCorners",
	5: "Obstacles_Open",
}


## 秘境 1~5 关多波次刷怪编排（role: "melee" / "archer" / "elite" / "boss"；rim: true 表示固定刷在边缘驻守区）
const STAGE_WAVE_CONFIGS: Dictionary = {
	1: [
		{
			"use_portal": false,
			"enemies": [
				{"role": "melee", "offset": Vector3(-3.6, 0.0, -3.4), "hp": 580.0, "name": "荒墟步卒"},
				{"role": "melee", "offset": Vector3(0.0, 0.0, -5.2), "hp": 580.0, "name": "荒墟步卒"},
				{"role": "melee", "offset": Vector3(3.6, 0.0, -3.4), "hp": 580.0, "name": "荒墟步卒"},
			],
		},
		{
			"use_portal": true,
			"trigger_alive_lte": 1,
			"enemies": [
				{"role": "melee", "offset": Vector3(-5.0, 0.0, -2.5), "hp": 600.0, "name": "荒墟步卒"},
				{"role": "melee", "offset": Vector3(0.0, 0.0, -6.5), "hp": 600.0, "name": "荒墟步卒"},
				{"role": "melee", "offset": Vector3(5.0, 0.0, -2.5), "hp": 600.0, "name": "荒墟步卒"},
				{"role": "archer", "rim": true, "offset": Vector3(-16.5, 0.0, -10.5), "hp": 360.0, "name": "游墟弓手"},
				{"role": "archer", "rim": true, "offset": Vector3(16.5, 0.0, -10.5), "hp": 360.0, "name": "游墟弓手"},
			],
		},
	],
	2: [
		{
			"use_portal": false,
			"enemies": [
				{"role": "melee", "offset": Vector3(-3.2, 0.0, -3.0), "hp": 660.0, "name": "断柱步卒"},
				{"role": "melee", "offset": Vector3(0.0, 0.0, -5.0), "hp": 660.0, "name": "断柱步卒"},
				{"role": "melee", "offset": Vector3(3.2, 0.0, -3.0), "hp": 660.0, "name": "断柱步卒"},
				{"role": "archer", "rim": true, "offset": Vector3(-17.0, 0.0, -9.5), "hp": 380.0, "name": "断柱弓手"},
				{"role": "archer", "rim": true, "offset": Vector3(17.0, 0.0, -9.5), "hp": 380.0, "name": "断柱弓手"},
			],
		},
		{
			"use_portal": true,
			"trigger_alive_lte": 1,
			"enemies": [
				{"role": "melee", "offset": Vector3(-5.8, 0.0, -1.8), "hp": 680.0, "name": "断柱步卒"},
				{"role": "melee", "offset": Vector3(-2.4, 0.0, -6.2), "hp": 680.0, "name": "断柱步卒"},
				{"role": "melee", "offset": Vector3(2.4, 0.0, -6.2), "hp": 680.0, "name": "断柱步卒"},
				{"role": "melee", "offset": Vector3(5.8, 0.0, -1.8), "hp": 680.0, "name": "断柱步卒"},
				{"role": "archer", "rim": true, "offset": Vector3(-17.5, 0.0, 6.5), "hp": 380.0, "name": "断柱弓手"},
				{"role": "archer", "rim": true, "offset": Vector3(17.5, 0.0, 6.5), "hp": 380.0, "name": "断柱弓手"},
			],
		},
	],
	3: [
		{
			"use_portal": false,
			"enemies": [
				{"role": "melee", "offset": Vector3(-3.5, 0.0, -3.2), "hp": 700.0, "name": "穿云步卒"},
				{"role": "melee", "offset": Vector3(0.0, 0.0, -5.2), "hp": 700.0, "name": "穿云步卒"},
				{"role": "melee", "offset": Vector3(3.5, 0.0, -3.2), "hp": 700.0, "name": "穿云步卒"},
				{"role": "archer", "rim": true, "offset": Vector3(-17.0, 0.0, -10.0), "hp": 400.0, "name": "穿云弓手"},
				{"role": "archer", "rim": true, "offset": Vector3(17.0, 0.0, -10.0), "hp": 400.0, "name": "穿云弓手"},
			],
		},
		{
			"use_portal": true,
			"trigger_alive_lte": 1,
			"enemies": [
				{"role": "elite", "offset": Vector3(0.0, 0.0, -6.0), "hp": 1550.0, "name": "穿云镇守 · 精英"},
				{"role": "melee", "offset": Vector3(-4.8, 0.0, -3.2), "hp": 700.0, "name": "穿云护卫"},
				{"role": "melee", "offset": Vector3(4.8, 0.0, -3.2), "hp": 700.0, "name": "穿云护卫"},
				{"role": "archer", "rim": true, "offset": Vector3(0.0, 0.0, -19.5), "hp": 400.0, "name": "穿云弓手"},
			],
		},
	],
	4: [
		{
			"use_portal": false,
			"enemies": [
				{"role": "melee", "offset": Vector3(-4.6, 0.0, -2.6), "hp": 740.0, "name": "残垣步卒"},
				{"role": "melee", "offset": Vector3(-1.8, 0.0, -5.2), "hp": 740.0, "name": "残垣步卒"},
				{"role": "melee", "offset": Vector3(1.8, 0.0, -5.2), "hp": 740.0, "name": "残垣步卒"},
				{"role": "melee", "offset": Vector3(4.6, 0.0, -2.6), "hp": 740.0, "name": "残垣步卒"},
				{"role": "archer", "rim": true, "offset": Vector3(-17.2, 0.0, -9.8), "hp": 420.0, "name": "残垣弓手"},
				{"role": "archer", "rim": true, "offset": Vector3(17.2, 0.0, -9.8), "hp": 420.0, "name": "残垣弓手"},
			],
		},
		{
			"use_portal": true,
			"trigger_alive_lte": 2,
			"enemies": [
				{"role": "elite", "offset": Vector3(-2.8, 0.0, -6.4), "hp": 1680.0, "name": "残垣重甲 · 精英"},
				{"role": "melee", "offset": Vector3(-5.8, 0.0, -2.0), "hp": 740.0, "name": "残垣步卒"},
				{"role": "melee", "offset": Vector3(2.8, 0.0, -5.0), "hp": 740.0, "name": "残垣步卒"},
				{"role": "melee", "offset": Vector3(5.8, 0.0, -2.0), "hp": 740.0, "name": "残垣步卒"},
				{"role": "archer", "rim": true, "offset": Vector3(-18.0, 0.0, 6.0), "hp": 420.0, "name": "残垣弓手"},
				{"role": "archer", "rim": true, "offset": Vector3(18.0, 0.0, 6.0), "hp": 420.0, "name": "残垣弓手"},
			],
		},
		{
			"use_portal": true,
			"trigger_alive_lte": 2,
			"enemies": [
				{"role": "elite", "offset": Vector3(2.8, 0.0, -6.4), "hp": 1750.0, "name": "残垣都统 · 精英"},
				{"role": "melee", "offset": Vector3(-4.5, 0.0, -4.0), "hp": 760.0, "name": "残垣步卒"},
				{"role": "melee", "offset": Vector3(4.5, 0.0, -4.0), "hp": 760.0, "name": "残垣步卒"},
				{"role": "archer", "rim": true, "offset": Vector3(-15.5, 0.0, -13.0), "hp": 420.0, "name": "残垣弓手"},
				{"role": "archer", "rim": true, "offset": Vector3(15.5, 0.0, -13.0), "hp": 420.0, "name": "残垣弓手"},
			],
		},
	],
	5: [
		{
			"use_portal": false,
			"enemies": [
				{"role": "boss", "offset": Vector3(0.0, 0.0, -6.2), "hp": 2800.0, "name": "绝顶玄甲尊 · 统领"},
				{"role": "archer", "rim": true, "offset": Vector3(-17.5, 0.0, -10.0), "hp": 440.0, "name": "绝顶弓卫"},
				{"role": "archer", "rim": true, "offset": Vector3(17.5, 0.0, -10.0), "hp": 440.0, "name": "绝顶弓卫"},
			],
		},
		{
			"use_portal": true,
			"trigger_boss_phase": true,
			"enemies": [
				{"role": "melee", "offset": Vector3(-5.5, 0.0, -3.5), "hp": 760.0, "name": "绝顶禁卫"},
				{"role": "melee", "offset": Vector3(5.5, 0.0, -3.5), "hp": 760.0, "name": "绝顶禁卫"},
				{"role": "archer", "rim": true, "offset": Vector3(-18.0, 0.0, 7.0), "hp": 440.0, "name": "绝顶弓卫"},
				{"role": "archer", "rim": true, "offset": Vector3(18.0, 0.0, 7.0), "hp": 440.0, "name": "绝顶弓卫"},
			],
		},
	],
}


func _ready() -> void:
	_cache_scene_nodes()
	set_meta("decal_ground_cull_mask", DECAL_GROUND_VISUAL_LAYER_BIT)
	super._ready()
	_setup_run_ui()
	if RunManager != null:
		if RunManager.state == RunManager.RunState.COURTYARD:
			RunManager.start_new_run(RunManager.selected_weapon_id)
		RunManager.apply_run_state_to_combat(_combat)
		initial_stage_index = RunManager.current_stage
	_start_stage(initial_stage_index, true)


func build_arena() -> void:
	# 所有演武台、石栏、崖石、中圈景物、云海与三层远山均已静态烘焙于 secret_realm_arena.tscn
	pass


func build_player() -> void:
	super.build_player()
	var combat: Node = COMBAT_SCRIPT.new()
	combat.name = "Combat"
	player.add_child(combat)
	_combat = combat
	if "enable_player_health" in player:
		player.enable_player_health = true
		player.max_hp = RunManager.player_max_hp if RunManager != null else 100.0
		player.current_hp = RunManager.player_hp if RunManager != null else 100.0
		player.is_dead = false
	if player.has_signal("player_damaged"):
		player.player_damaged.connect(_on_player_damaged)
	if player.has_signal("player_died"):
		player.player_died.connect(_on_player_died)


func build_camera() -> void:
	super.build_camera()
	camera_rig.pitch.position.x = 0.55
	camera_rig.pitch.rotation_degrees.x = -12.0
	camera_rig.distance = 5.4
	camera_rig.arm.spring_length = 5.4
	for c: Node in camera_rig.find_children("*", "Camera3D", true, false):
		(c as Camera3D).far = 750.0
	for barrier_body: StaticBody3D in _camera_barriers:
		if is_instance_valid(barrier_body):
			camera_rig.arm.add_excluded_object(barrier_body.get_rid())


func _cache_scene_nodes() -> void:
	_world_env = get_node_or_null("Lighting/WorldEnvironment") as WorldEnvironment
	if _world_env != null:
		_env = _world_env.environment
		if _env != null and _env.sky != null:
			_sky_mat = _env.sky.sky_material as ShaderMaterial

	_sun_light = get_node_or_null("Lighting/SunDirectionalLight") as DirectionalLight3D
	_fill_light = get_node_or_null("Lighting/SkyBounceFill") as DirectionalLight3D
	_peaks_root = get_node_or_null("BackgroundPeaksRoot") as Node3D
	_exit_portal_root = get_node_or_null("ExitPortalRoot") as Node3D
	_portal_rift_vfx = get_node_or_null("ExitPortalRoot/PortalRiftVFX") as MeshInstance3D
	_portal_light = get_node_or_null("ExitPortalRoot/PortalRiftLight") as OmniLight3D

	_cloud_rim = get_node_or_null("CloudSeaRoot/CloudSeaRimMist") as MeshInstance3D
	_cloud_mid = get_node_or_null("CloudSeaRoot/CloudSeaMid") as MeshInstance3D
	_cloud_deep = get_node_or_null("CloudSeaRoot/CloudSeaDeep") as MeshInstance3D
	_fog_rim = get_node_or_null("CloudSeaRoot/RimMistFogVolume") as FogVolume
	_fog_abyss = get_node_or_null("CloudSeaRoot/AbyssFogVolume") as FogVolume

	_obstacle_groups.clear()
	var obs_root: Node3D = get_node_or_null("CombatObstacles") as Node3D
	if obs_root != null:
		for g_name: String in ["Obstacles_Open", "Obstacles_FourPillars", "Obstacles_SwordSteles", "Obstacles_RuinCorners"]:
			var grp: Node3D = obs_root.get_node_or_null(g_name) as Node3D
			if grp != null:
				_obstacle_groups[g_name] = grp

	_brazier_lights.clear()
	_brazier_base_energies.clear()
	_brazier_phases.clear()
	_brazier_rune_mats.clear()
	_rim_rocks_root = get_node_or_null("ArenaInner/CliffRimRocks") as Node3D
	_balustrade_root = get_node_or_null("ArenaInner/HeroAnchor_CarvedBalustradeKit") as Node3D
	_brazier_anchors_root = get_node_or_null("ArenaInner/BrazierAnchors") as Node3D
	var braziers_root: Node3D = _brazier_anchors_root
	if braziers_root != null:
		for i: int in range(8):
			var anchor: Node3D = braziers_root.get_node_or_null("BrazierAnchor_%d" % i) as Node3D
			if anchor == null:
				continue
			var l: OmniLight3D = anchor.get_node_or_null("BrazierLight") as OmniLight3D
			if l != null:
				_brazier_lights.append(l)
				_brazier_base_energies.append(l.light_energy)
				_brazier_phases.append(float(i) * 0.91 + 0.35)
			var rune_ring: MeshInstance3D = anchor.get_node_or_null("RuneAccentRing") as MeshInstance3D
			if rune_ring != null:
				var rmat: StandardMaterial3D = rune_ring.material_override as StandardMaterial3D
				if rmat != null:
					_brazier_rune_mats.append(rmat)

	_camera_barriers.clear()
	var barrier_root: Node3D = get_node_or_null("ArenaInner/AirWallColliders") as Node3D
	if barrier_root != null:
		for child: Node in barrier_root.get_children():
			if child is StaticBody3D:
				_camera_barriers.append(child as StaticBody3D)


## 核心公开接口：一次性切换第 1..5 关的完整天色、远山高度、云海、出生点/镜头/出口门朝向与战斗掩体分组
func apply_stage_preset(stage_index: int) -> void:
	var clamped_stage: int = clampi(stage_index, 1, 5)
	current_stage_index = clamped_stage

	var tier: int = _resolve_atmosphere_tier(clamped_stage)
	_apply_atmosphere_tier(tier)
	_apply_brazier_mood(tier)
	_apply_spawn_and_portal_orientation(clamped_stage)
	_apply_obstacle_group(clamped_stage)


func get_current_stage_index() -> int:
	return current_stage_index


func _resolve_atmosphere_tier(stage_index: int) -> int:
	if stage_index <= 2:
		return 1
	if stage_index <= 4:
		return 2
	return 3


func _apply_atmosphere_tier(tier: int) -> void:
	match tier:
		1:
			# 第 1~2 关（初段 · 山腰青岚）：清透青蓝/浅青绿山水调 + 浅暖晨白斜阳 vs 冷青天光阴影，推远起雾还给近景本色
			if _sky_mat != null:
				_sky_mat.set_shader_parameter("zenith_color", Color(0.11, 0.27, 0.42))
				_sky_mat.set_shader_parameter("mid_sky_color", Color(0.26, 0.48, 0.56))
				_sky_mat.set_shader_parameter("horizon_color", Color(0.60, 0.75, 0.77))
				_sky_mat.set_shader_parameter("ground_color", Color(0.30, 0.44, 0.50))
				_sky_mat.set_shader_parameter("sun_dir", Vector3(-0.56, 0.44, 0.70).normalized())
				_sky_mat.set_shader_parameter("sun_glow_color", Color(1.0, 0.92, 0.78))
				_sky_mat.set_shader_parameter("sun_glow_strength", 0.34)
				_sky_mat.set_shader_parameter("horizon_rim_glow_color", Color(0.95, 0.90, 0.76))
				_sky_mat.set_shader_parameter("horizon_rim_strength", 0.08)
				_sky_mat.set_shader_parameter("cloud_shadow_color", Color(0.25, 0.40, 0.50))
				_sky_mat.set_shader_parameter("cloud_lit_color", Color(0.88, 0.90, 0.87))
				_sky_mat.set_shader_parameter("cloud_coverage", 0.50)
				_sky_mat.set_shader_parameter("cloud_density", 0.76)
				_sky_mat.set_shader_parameter("cloud_contrast", 1.15)

			if _sun_light != null:
				_sun_light.rotation_degrees = Vector3(-26.0, -42.0, 0.0)
				_sun_light.light_color = Color(1.0, 0.93, 0.82, 1.0)
				_sun_light.light_energy = 2.05
				_sun_light.shadow_blur = 2.3

			if _fill_light != null:
				_fill_light.rotation_degrees = Vector3(-36.0, 138.0, 0.0)
				_fill_light.light_color = Color(0.32, 0.56, 0.74, 1.0)
				_fill_light.light_energy = 0.48

			if _env != null:
				_env.ambient_light_color = Color(0.34, 0.52, 0.64, 1.0)
				_env.ambient_light_sky_contribution = 0.76
				_env.ambient_light_energy = 0.62
				_env.tonemap_mode = Environment.TONE_MAPPER_ACES
				_env.tonemap_exposure = 0.88
				_env.tonemap_white = 6.2
				_env.fog_enabled = true
				_env.fog_mode = Environment.FOG_MODE_DEPTH
				_env.fog_depth_begin = 40.0
				_env.fog_depth_end = 310.0
				_env.fog_depth_curve = 1.15
				_env.fog_light_color = Color(0.46, 0.64, 0.70, 1.0)
				_env.fog_light_energy = 0.92
				_env.fog_density = 0.82
				_env.fog_sky_affect = 0.16
				_env.volumetric_fog_enabled = true
				_env.volumetric_fog_density = 0.0014
				_env.volumetric_fog_albedo = Color(0.58, 0.74, 0.78, 1.0)
				_env.volumetric_fog_emission = Color(0.20, 0.30, 0.35, 1.0)
				_env.volumetric_fog_emission_energy = 0.16
				_env.volumetric_fog_anisotropy = 0.52
				_env.volumetric_fog_length = 210.0
				_env.volumetric_fog_sky_affect = 0.10
				_apply_shared_post_process(_env)

			if _peaks_root != null:
				_peaks_root.position.y = 22.0
			_set_cloud_sea_state(-3.4, -8.8, -16.5, Color(0.30, 0.46, 0.56), Color(0.74, 0.84, 0.86), 0.84, 0.010)
			_set_fog_volumes(Color(0.56, 0.72, 0.76), Color(0.20, 0.30, 0.36), 0.009, 0.036, -6.0)

		2:
			# 第 3~4 关（中段 · 穿云暮霭）：地平线暖琥珀/淡霞金 -> 顶空冷灰蓝/暮紫灰，暖古铜金主光 vs 冷青靛阴影撞色
			if _sky_mat != null:
				_sky_mat.set_shader_parameter("zenith_color", Color(0.11, 0.16, 0.29))
				_sky_mat.set_shader_parameter("mid_sky_color", Color(0.35, 0.33, 0.47))
				_sky_mat.set_shader_parameter("horizon_color", Color(0.86, 0.58, 0.38))
				_sky_mat.set_shader_parameter("ground_color", Color(0.38, 0.34, 0.42))
				_sky_mat.set_shader_parameter("sun_dir", Vector3(-0.78, 0.28, 0.56).normalized())
				_sky_mat.set_shader_parameter("sun_glow_color", Color(1.0, 0.72, 0.42))
				_sky_mat.set_shader_parameter("sun_glow_strength", 0.44)
				_sky_mat.set_shader_parameter("horizon_rim_glow_color", Color(0.98, 0.68, 0.42))
				_sky_mat.set_shader_parameter("horizon_rim_strength", 0.22)
				_sky_mat.set_shader_parameter("cloud_shadow_color", Color(0.22, 0.24, 0.39))
				_sky_mat.set_shader_parameter("cloud_lit_color", Color(0.92, 0.68, 0.46))
				_sky_mat.set_shader_parameter("cloud_coverage", 0.58)
				_sky_mat.set_shader_parameter("cloud_density", 0.82)
				_sky_mat.set_shader_parameter("cloud_contrast", 1.25)

			if _sun_light != null:
				_sun_light.rotation_degrees = Vector3(-17.0, -56.0, 0.0)
				_sun_light.light_color = Color(1.0, 0.74, 0.44, 1.0)
				_sun_light.light_energy = 2.45
				_sun_light.shadow_blur = 2.5

			if _fill_light != null:
				_fill_light.rotation_degrees = Vector3(-34.0, 124.0, 0.0)
				_fill_light.light_color = Color(0.32, 0.42, 0.74, 1.0)
				_fill_light.light_energy = 0.62

			if _env != null:
				_env.ambient_light_color = Color(0.34, 0.38, 0.58, 1.0)
				_env.ambient_light_sky_contribution = 0.72
				_env.ambient_light_energy = 0.62
				_env.tonemap_mode = Environment.TONE_MAPPER_ACES
				_env.tonemap_exposure = 0.92
				_env.tonemap_white = 6.4
				_env.fog_enabled = true
				_env.fog_mode = Environment.FOG_MODE_DEPTH
				_env.fog_depth_begin = 42.0
				_env.fog_depth_end = 295.0
				_env.fog_depth_curve = 1.18
				_env.fog_light_color = Color(0.56, 0.47, 0.52, 1.0)
				_env.fog_light_energy = 0.88
				_env.fog_density = 0.84
				_env.fog_sky_affect = 0.18
				_env.volumetric_fog_enabled = true
				_env.volumetric_fog_density = 0.0016
				_env.volumetric_fog_albedo = Color(0.66, 0.55, 0.58, 1.0)
				_env.volumetric_fog_emission = Color(0.28, 0.22, 0.28, 1.0)
				_env.volumetric_fog_emission_energy = 0.18
				_env.volumetric_fog_anisotropy = 0.64
				_env.volumetric_fog_length = 210.0
				_env.volumetric_fog_sky_affect = 0.12
				_apply_shared_post_process(_env)

			if _peaks_root != null:
				_peaks_root.position.y = -22.0
			_set_cloud_sea_state(-1.6, -5.2, -12.0, Color(0.28, 0.28, 0.42), Color(0.86, 0.66, 0.50), 0.88, 0.013)
			_set_fog_volumes(Color(0.68, 0.56, 0.54), Color(0.28, 0.22, 0.28), 0.011, 0.042, -4.5)

		_:
			# 第 5 关（绝顶 · 玄青雷云）：深铅蓝/玄青靛明暗厚云 + 远空苍银/淡金穿云微光 + 锐利冷白高空轮廓光 + 外圈强化暖金火炉对撞
			if _sky_mat != null:
				_sky_mat.set_shader_parameter("zenith_color", Color(0.06, 0.10, 0.19))
				_sky_mat.set_shader_parameter("mid_sky_color", Color(0.14, 0.21, 0.32))
				_sky_mat.set_shader_parameter("horizon_color", Color(0.32, 0.40, 0.49))
				_sky_mat.set_shader_parameter("ground_color", Color(0.18, 0.24, 0.32))
				_sky_mat.set_shader_parameter("sun_dir", Vector3(-0.28, 0.74, 0.60).normalized())
				_sky_mat.set_shader_parameter("sun_glow_color", Color(0.84, 0.90, 0.98))
				_sky_mat.set_shader_parameter("sun_glow_strength", 0.36)
				_sky_mat.set_shader_parameter("horizon_rim_glow_color", Color(0.94, 0.84, 0.64))
				_sky_mat.set_shader_parameter("horizon_rim_strength", 0.46)
				_sky_mat.set_shader_parameter("cloud_shadow_color", Color(0.09, 0.13, 0.22))
				_sky_mat.set_shader_parameter("cloud_lit_color", Color(0.62, 0.70, 0.79))
				_sky_mat.set_shader_parameter("cloud_coverage", 0.84)
				_sky_mat.set_shader_parameter("cloud_density", 0.92)
				_sky_mat.set_shader_parameter("cloud_contrast", 1.45)

			if _sun_light != null:
				_sun_light.rotation_degrees = Vector3(-48.0, -24.0, 0.0)
				_sun_light.light_color = Color(0.84, 0.92, 1.0, 1.0)
				_sun_light.light_energy = 2.55
				_sun_light.shadow_blur = 2.0

			if _fill_light != null:
				_fill_light.rotation_degrees = Vector3(-40.0, 156.0, 0.0)
				_fill_light.light_color = Color(0.34, 0.46, 0.66, 1.0)
				_fill_light.light_energy = 0.58

			if _env != null:
				_env.ambient_light_color = Color(0.32, 0.42, 0.56, 1.0)
				_env.ambient_light_sky_contribution = 0.72
				_env.ambient_light_energy = 0.68
				_env.tonemap_mode = Environment.TONE_MAPPER_ACES
				_env.tonemap_exposure = 0.92
				_env.tonemap_white = 6.5
				_env.fog_enabled = true
				_env.fog_mode = Environment.FOG_MODE_DEPTH
				_env.fog_depth_begin = 45.0
				_env.fog_depth_end = 320.0
				_env.fog_depth_curve = 1.20
				_env.fog_light_color = Color(0.28, 0.36, 0.46, 1.0)
				_env.fog_light_energy = 0.86
				_env.fog_density = 0.85
				_env.fog_sky_affect = 0.18
				_env.volumetric_fog_enabled = true
				_env.volumetric_fog_density = 0.0018
				_env.volumetric_fog_albedo = Color(0.42, 0.50, 0.62, 1.0)
				_env.volumetric_fog_emission = Color(0.16, 0.22, 0.30, 1.0)
				_env.volumetric_fog_emission_energy = 0.20
				_env.volumetric_fog_anisotropy = 0.58
				_env.volumetric_fog_length = 210.0
				_env.volumetric_fog_sky_affect = 0.12
				_apply_shared_post_process(_env)

			if _peaks_root != null:
				_peaks_root.position.y = -76.0
			_set_cloud_sea_state(-1.1, -3.6, -9.5, Color(0.16, 0.22, 0.32), Color(0.64, 0.72, 0.80), 0.92, 0.016)
			_set_fog_volumes(Color(0.38, 0.46, 0.58), Color(0.16, 0.21, 0.30), 0.012, 0.048, -4.2)


func _apply_shared_post_process(env: Environment) -> void:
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


func _set_cloud_sea_state(
	rim_y: float,
	mid_y: float,
	deep_y: float,
	deep_col: Color,
	crest_col: Color,
	opacity: float,
	speed: float
) -> void:
	var layers: Array[Array] = [
		[_cloud_rim, rim_y, opacity * 0.74, speed * 1.15],
		[_cloud_mid, mid_y, opacity * 0.90, speed],
		[_cloud_deep, deep_y, minf(opacity + 0.06, 0.95), speed * 0.72],
	]
	for item: Array in layers:
		var mi: MeshInstance3D = item[0] as MeshInstance3D
		if mi == null:
			continue
		mi.position.y = float(item[1])
		var smat: ShaderMaterial = mi.material_override as ShaderMaterial
		if smat != null:
			smat.set_shader_parameter("cloud_deep", deep_col)
			smat.set_shader_parameter("cloud_crest", crest_col)
			smat.set_shader_parameter("cloud_opacity", float(item[2]))
			smat.set_shader_parameter("drift_speed", float(item[3]))


func _set_fog_volumes(albedo_col: Color, emission_col: Color, rim_density: float, abyss_density: float, rim_y: float) -> void:
	if _fog_rim != null:
		_fog_rim.position.y = rim_y
		var fm1: FogMaterial = _fog_rim.material as FogMaterial
		if fm1 != null:
			fm1.albedo = albedo_col
			fm1.emission = emission_col
			fm1.density = rim_density
	if _fog_abyss != null:
		var fm2: FogMaterial = _fog_abyss.material as FogMaterial
		if fm2 != null:
			fm2.albedo = albedo_col
			fm2.emission = emission_col
			fm2.density = abyss_density


func _apply_brazier_mood(tier: int) -> void:
	# 外圈 8 座火炉暖琥珀光池：照亮外沿石面、底座与旁侧崖石，与冷色天空/青石板形成点缀反差
	var light_col: Color = Color(1.0, 0.58, 0.22, 1.0)
	var base_energy: float = 3.20
	var light_range: float = 14.5
	var light_atten: float = 1.25
	var rune_col: Color = Color(0.95, 0.66, 0.32, 1.0)
	var rune_energy: float = 0.65

	if tier == 2:
		light_col = Color(1.0, 0.52, 0.18, 1.0)
		base_energy = 4.20
		light_range = 16.0
		light_atten = 1.22
		rune_col = Color(1.0, 0.62, 0.26, 1.0)
		rune_energy = 1.05
	elif tier == 3:
		# 第 5 关绝顶：进一步强化 8 座火炉橘金暖光池，与深玄青雷云及青蓝传送门强烈冷暖对撞
		light_col = Color(1.0, 0.56, 0.18, 1.0)
		base_energy = 6.20
		light_range = 19.5
		light_atten = 1.15
		rune_col = Color(1.0, 0.68, 0.28, 1.0)
		rune_energy = 1.90

	for i: int in range(_brazier_lights.size()):
		var l: OmniLight3D = _brazier_lights[i]
		if is_instance_valid(l):
			l.light_color = light_col
			l.light_energy = base_energy
			l.omni_range = light_range
			l.omni_attenuation = light_atten
			_brazier_base_energies[i] = base_energy

	for rmat: StandardMaterial3D in _brazier_rune_mats:
		if rmat != null:
			rmat.emission = rune_col
			rmat.emission_energy_multiplier = rune_energy

	if _portal_light != null:
		_portal_light.light_energy = 3.4 if tier == 3 else 2.2
		_portal_light.omni_range = 14.5 if tier == 3 else 11.5


func _apply_spawn_and_portal_orientation(stage_index: int) -> void:
	var yaw_deg: float = float(STAGE_ROTATION_DEGREES.get(stage_index, 0.0))
	var yaw_rad: float = deg_to_rad(yaw_deg)

	# 出口古牌坊漩涡传送门随关卡方位旋转到玩家出生点正对面
	if _exit_portal_root != null:
		_exit_portal_root.rotation.y = yaw_rad
	_update_portal_rim_clearance(yaw_rad)

	# 玩家出生点绕台心半径 16.5m 处（0° 时位于 +Z 南侧，面朝 -Z 北侧出口牌坊）
	var spawn_offset: Vector3 = Vector3(0.0, 0.06, 16.5).rotated(Vector3.UP, yaw_rad)
	if is_instance_valid(player):
		_reset_player_transition_state()
		player.global_position = spawn_offset
		player.velocity = Vector3.ZERO
		if player.visual != null:
			# 主角模型默认朝 +Z，朝向台心需加 PI
			player.visual.rotation.y = yaw_rad + PI
			if "prev_visual_yaw" in player:
				player.set("prev_visual_yaw", player.visual.rotation.y)

	if is_instance_valid(camera_rig):
		camera_rig.rotation.y = yaw_rad
		camera_rig.pitch.rotation_degrees.x = -12.0


func _update_portal_rim_clearance(yaw_rad: float) -> void:
	var portal_fwd: Vector3 = Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, yaw_rad)
	var portal_right: Vector3 = Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, yaw_rad)
	_apply_rim_group_clearance(_rim_rocks_root, portal_fwd, portal_right, 7.8, 20.0)
	_apply_rim_group_clearance(_balustrade_root, portal_fwd, portal_right, 6.2, 20.0)
	_apply_rim_group_clearance(_brazier_anchors_root, portal_fwd, portal_right, 6.0, 20.0)


func _apply_rim_group_clearance(root_node: Node3D, portal_fwd: Vector3, portal_right: Vector3, half_width: float, min_forward: float) -> void:
	if root_node == null:
		return
	for child: Node in root_node.get_children():
		if not (child is Node3D):
			continue
		var n3d: Node3D = child as Node3D
		var p: Vector3 = n3d.position
		var local_z: float = p.x * portal_fwd.x + p.z * portal_fwd.z
		var local_x: float = p.x * portal_right.x + p.z * portal_right.z
		var blocked: bool = local_z >= min_forward and absf(local_x) <= half_width
		n3d.visible = not blocked
		_set_collisions_recursive(n3d, not blocked)


func _reset_player_transition_state() -> void:
	if is_instance_valid(_combat):
		if _combat.has_method("cancel_for_dodge"):
			_combat.cancel_for_dodge()
		if _combat.has_method("clear_input_buffer"):
			_combat.clear_input_buffer()
	if is_instance_valid(player) and player.has_method("reset_movement_and_dodge_state"):
		player.reset_movement_and_dodge_state()


func _apply_obstacle_group(stage_index: int) -> void:
	var active_name: String = String(STAGE_OBSTACLE_MAP.get(stage_index, "Obstacles_Open"))
	for g_name: String in _obstacle_groups.keys():
		var grp: Node3D = _obstacle_groups[g_name] as Node3D
		if grp == null:
			continue
		var is_active: bool = (g_name == active_name)
		grp.visible = is_active
		_set_collisions_recursive(grp, is_active)


func _set_collisions_recursive(node: Node, enabled: bool) -> void:
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = not enabled
	elif node is StaticBody3D:
		(node as StaticBody3D).collision_layer = 1 if enabled else 0
	for child: Node in node.get_children():
		_set_collisions_recursive(child, enabled)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.pressed and not kev.echo:
			# 仅在 Debug Build 下生效的 F9 清怪快捷键，方便人工快速验收 1→5 关完整流转
			if OS.is_debug_build() and kev.physical_keycode == KEY_F9:
				debug_clear_current_stage_enemies()
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_time_accum += delta
	for i: int in range(_brazier_lights.size()):
		var l: OmniLight3D = _brazier_lights[i]
		if not is_instance_valid(l) or not l.is_visible_in_tree():
			continue
		var base_e: float = _brazier_base_energies[i]
		var ph: float = _brazier_phases[i]
		var wave: float = sin(_time_accum * 4.6 + ph) * 0.65 + sin(_time_accum * 9.8 + ph * 1.7) * 0.35
		l.light_energy = maxf(0.2, base_e * (1.0 + wave * 0.16))

	# 出口牌坊漩涡门激活后，检测玩家步入自动触发切层转场
	if _portal_unlocked and not _is_transitioning and not _run_ended and is_instance_valid(player):
		var portal_world_pos: Vector3 = _get_exit_portal_trigger_world_pos()
		var p_xz: Vector2 = Vector2(player.global_position.x, player.global_position.z)
		var g_xz: Vector2 = Vector2(portal_world_pos.x, portal_world_pos.z)
		if p_xz.distance_to(g_xz) <= 3.8:
			_trigger_next_stage_transition()


# ==============================================================================
# 局内 UI、5 关波次、附魔演出衔接、出口传送门与结算闭环
# ==============================================================================

func _setup_run_ui() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "SecretRealmHUDLayer"
	_hud_layer.layer = 10
	add_child(_hud_layer)

	_skill_hud = COMBAT_SKILL_HUD_SCRIPT.new()
	_hud_layer.add_child(_skill_hud)
	if _skill_hud.has_method("bind_combat"):
		_skill_hud.bind_combat(_combat)

	# 顶部层名横幅（复用 banner_scroll.png，每关开场浮现约 2 秒自动淡出，不打断操作）
	_stage_banner_root = Control.new()
	_stage_banner_root.name = "StageTitleBanner"
	_stage_banner_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_banner_root.anchor_left = 0.5
	_stage_banner_root.anchor_right = 0.5
	_stage_banner_root.anchor_top = 0.0
	_stage_banner_root.anchor_bottom = 0.0
	_stage_banner_root.offset_left = -280.0
	_stage_banner_root.offset_right = 280.0
	_stage_banner_root.offset_top = 24.0
	_stage_banner_root.offset_bottom = 122.0
	_stage_banner_root.visible = false
	_hud_layer.add_child(_stage_banner_root)

	var sb_tex: TextureRect = TextureRect.new()
	sb_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sb_tex.texture = UIStyle.get_enchant_banner_scroll_texture()
	sb_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sb_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sb_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage_banner_root.add_child(sb_tex)

	_stage_banner_label = UIStyle.make_label("", 32, UIStyle.COL_READY_GOLD, 3)
	if ResourceLoader.exists(CALLIGRAPHY_FONT_PATH):
		var f: Resource = load(CALLIGRAPHY_FONT_PATH)
		if f is Font:
			_stage_banner_label.add_theme_font_override("font", f as Font)
	_stage_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stage_banner_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage_banner_root.add_child(_stage_banner_label)

	# 出口门激活提示条（复用 banner_scroll.png 窄条）
	_portal_hint_wrap = Control.new()
	_portal_hint_wrap.name = "PortalUnlockedHint"
	_portal_hint_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portal_hint_wrap.anchor_left = 0.5
	_portal_hint_wrap.anchor_right = 0.5
	_portal_hint_wrap.anchor_top = 0.0
	_portal_hint_wrap.anchor_bottom = 0.0
	_portal_hint_wrap.offset_left = -220.0
	_portal_hint_wrap.offset_right = 220.0
	_portal_hint_wrap.offset_top = 24.0
	_portal_hint_wrap.offset_bottom = 80.0
	_portal_hint_wrap.visible = false
	_hud_layer.add_child(_portal_hint_wrap)

	var ph_bg: TextureRect = TextureRect.new()
	ph_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph_bg.texture = UIStyle.get_enchant_banner_scroll_texture()
	ph_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ph_bg.stretch_mode = TextureRect.STRETCH_SCALE
	ph_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portal_hint_wrap.add_child(ph_bg)

	_portal_hint_label = UIStyle.make_label("北牌坊漩涡门已启 · 步入前往下一重", 16, UIStyle.COL_READY_GOLD, 2)
	_portal_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portal_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_portal_hint_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portal_hint_wrap.add_child(_portal_hint_label)

	# 四段式附魔演出界面
	_enchant_overlay = ENCHANT_OVERLAY_SCENE.instantiate() as EnchantSelectionOverlay
	_enchant_overlay.selection_finished.connect(_on_enchant_selection_finished)
	add_child(_enchant_overlay)

	# 局终结算页
	_summary_overlay = RUN_SUMMARY_SCENE.instantiate() as RunSummaryOverlay
	_summary_overlay.return_to_courtyard_requested.connect(_on_return_to_courtyard_requested)
	_summary_overlay.restart_run_requested.connect(_on_restart_run_requested)
	add_child(_summary_overlay)

	# 水墨切层转场幕布（复用 bg_ink_vignette.png + 柔和暗幕）
	_transition_layer = CanvasLayer.new()
	_transition_layer.name = "StageTransitionLayer"
	_transition_layer.layer = 50
	add_child(_transition_layer)

	_transition_black = ColorRect.new()
	_transition_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transition_black.color = Color(0.02, 0.025, 0.035, 0.0)
	_transition_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_layer.add_child(_transition_black)

	_transition_vignette = TextureRect.new()
	_transition_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transition_vignette.texture = UIStyle.get_enchant_ink_vignette_texture()
	_transition_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_transition_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_transition_vignette.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_transition_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_layer.add_child(_transition_vignette)


func _start_stage(stage_index: int, play_fade_in: bool = false) -> void:
	_clear_stage_enemies()
	_stage_cleared_handled = false
	_run_ended = false
	_set_portal_unlocked(false)
	if is_instance_valid(_portal_hint_wrap):
		_portal_hint_wrap.visible = false
	if is_instance_valid(_summary_overlay):
		_summary_overlay.hide_summary()

	apply_stage_preset(stage_index)
	if is_instance_valid(player):
		player.is_dead = false
		player.ui_input_blocked = false
		if RunManager != null:
			if player.has_method("set_health"):
				player.set_health(RunManager.player_hp, RunManager.player_max_hp, true)
			else:
				player.current_hp = RunManager.player_hp
	if RunManager != null:
		RunManager.current_stage = current_stage_index
		RunManager.set_state(RunManager.RunState.IN_STAGE_COMBAT)
		RunManager.apply_run_state_to_combat(_combat)
	if is_instance_valid(_skill_hud):
		if _skill_hud.has_method("refresh_all_slots"):
			_skill_hud.refresh_all_slots()
		if _skill_hud.has_method("reset_hud_state") and is_instance_valid(player):
			_skill_hud.reset_hud_state(float(player.get("current_hp")), float(player.get("max_hp")))

	_spawn_stage_wave(current_stage_index)
	_show_stage_title_banner(current_stage_index)

	# 若已由全局 SceneTransitionManager 负责淡入淡出，则不再叠加本地黑幕防止双层遮罩打架
	if play_fade_in and not ("--capture-renders" in OS.get_cmdline_user_args()) and not (SceneTransitionManager != null and SceneTransitionManager.is_transitioning()):
		_transition_black.color.a = 1.0
		_transition_vignette.modulate.a = 0.85
		var tw: Tween = create_tween().set_parallel(true)
		tw.tween_property(_transition_black, "color:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(_transition_vignette, "modulate:a", 0.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _show_stage_title_banner(stage_index: int) -> void:
	if not is_instance_valid(_stage_banner_root) or not is_instance_valid(_stage_banner_label):
		return
	if is_instance_valid(_stage_banner_tween):
		_stage_banner_tween.kill()
	var title: String = RunManager.get_stage_title(stage_index) if RunManager != null else "秘境 · 第%d重" % stage_index
	_stage_banner_label.text = title
	_stage_banner_root.visible = true
	_stage_banner_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_stage_banner_root.offset_top = 6.0
	_stage_banner_root.offset_bottom = 104.0

	_stage_banner_tween = create_tween()
	_stage_banner_tween.tween_interval(0.15)
	_stage_banner_tween.tween_property(_stage_banner_root, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_stage_banner_tween.parallel().tween_property(_stage_banner_root, "offset_top", 24.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_stage_banner_tween.parallel().tween_property(_stage_banner_root, "offset_bottom", 122.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_stage_banner_tween.tween_interval(2.0)
	_stage_banner_tween.tween_property(_stage_banner_root, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_stage_banner_tween.tween_callback(func() -> void:
		if is_instance_valid(_stage_banner_root):
			_stage_banner_root.visible = false)


func _spawn_stage_wave(stage_index: int) -> void:
	_current_wave_index = 0
	_boss_enemy = null
	_boss_reinforce_triggered = false
	var waves: Array = STAGE_WAVE_CONFIGS.get(stage_index, STAGE_WAVE_CONFIGS[1]) as Array
	if waves.is_empty():
		return
	_dispatch_wave(stage_index, 0)


func _role_from_string(role_str: String) -> int:
	match role_str:
		"archer":
			return GUARD_SCRIPT.EnemyRole.RANGED_ARCHER
		"elite":
			return GUARD_SCRIPT.EnemyRole.ELITE
		"boss":
			return GUARD_SCRIPT.EnemyRole.BOSS
		_:
			return GUARD_SCRIPT.EnemyRole.MELEE_MOB


func _dispatch_wave(stage_index: int, wave_idx: int) -> void:
	var waves: Array = STAGE_WAVE_CONFIGS.get(stage_index, STAGE_WAVE_CONFIGS[1]) as Array
	if wave_idx < 0 or wave_idx >= waves.size():
		return
	_current_wave_index = wave_idx
	var wave_def: Dictionary = waves[wave_idx] as Dictionary
	var use_portal: bool = bool(wave_def.get("use_portal", wave_idx > 0))
	var enemies_spec: Array = wave_def.get("enemies", []) as Array
	var yaw_rad: float = deg_to_rad(float(STAGE_ROTATION_DEGREES.get(stage_index, 0.0)))
	for spec_var: Variant in enemies_spec:
		var spec: Dictionary = spec_var as Dictionary
		var local_offset: Vector3 = spec.get("offset", Vector3(0.0, 0.0, -3.5)) as Vector3
		var is_rim: bool = bool(spec.get("rim", false)) or String(spec.get("role", "melee")) == "archer"
		var preferred_pos: Vector3 = local_offset.rotated(Vector3.UP, yaw_rad)
		var safe_pos: Vector3 = _resolve_safe_spawn_position(preferred_pos, is_rim)
		if use_portal:
			_spawn_enemy_via_portal(spec, safe_pos)
		else:
			_spawn_single_enemy(spec, safe_pos, false)


func _spawn_enemy_via_portal(spec: Dictionary, world_pos: Vector3) -> void:
	var portal: Node3D = SPAWN_PORTAL_SCRIPT.new() as Node3D
	portal.position = world_pos
	if is_instance_valid(player):
		var to_p: Vector3 = player.global_position - world_pos
		to_p.y = 0.0
		if to_p.length_squared() > 0.01:
			portal.rotation.y = atan2(to_p.x, to_p.z)
	add_child(portal)
	_active_portals.append(portal)
	portal.connect("spawn_ready", func(p: Node3D) -> void:
		if _stage_cleared_handled or _run_ended or not is_instance_valid(p):
			return
		_spawn_single_enemy(spec, world_pos, true)
	)
	portal.connect("portal_finished", func(p: Node3D) -> void:
		_active_portals.erase(p)
		_check_wave_and_stage_progression()
	)


func _spawn_single_enemy(spec: Dictionary, world_pos: Vector3, from_portal: bool) -> CharacterBody3D:
	var enemy: CharacterBody3D = GUARD_SCENE.instantiate() as CharacterBody3D
	var role_enum: int = _role_from_string(String(spec.get("role", "melee")))
	var hp: float = float(spec.get("hp", 650.0))
	var enemy_name: String = String(spec.get("name", "荒墟守卫"))
	var custom_scale: float = float(spec.get("scale", -1.0))
	if enemy.has_method("configure_role"):
		enemy.configure_role(role_enum, hp, enemy_name, custom_scale)
	else:
		enemy.max_health = hp
	enemy.position = world_pos
	enemy.target = player
	if is_instance_valid(player):
		var to_p: Vector3 = player.global_position - world_pos
		to_p.y = 0.0
		if to_p.length_squared() > 0.01:
			enemy.rotation.y = atan2(to_p.x, to_p.z)
	enemy.defeated.connect(_on_stage_enemy_defeated.bind(enemy))
	if role_enum == GUARD_SCRIPT.EnemyRole.BOSS:
		_boss_enemy = enemy
		if enemy.has_signal("health_changed"):
			enemy.health_changed.connect(_on_boss_state_tick)
		if enemy.has_signal("weakened_recovered"):
			enemy.weakened_recovered.connect(_on_boss_weakened_recovered)
	add_child(enemy)
	if from_portal and enemy.has_method("play_portal_spawn_entrance"):
		enemy.play_portal_spawn_entrance()
	_stage_enemies.append(enemy)
	return enemy


func _is_spawn_pos_clear(pos: Vector3, is_rim: bool) -> bool:
	var r_xz: float = Vector2(pos.x, pos.z).length()
	if r_xz > 23.2:
		return false
	if is_rim and r_xz < 15.0:
		return false
	if is_instance_valid(player):
		var p_xz: Vector2 = Vector2(player.global_position.x, player.global_position.z)
		if p_xz.distance_to(Vector2(pos.x, pos.z)) < portal_min_player_distance:
			return false
	var world_3d: World3D = get_world_3d()
	if world_3d != null:
		var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		var sph: SphereShape3D = SphereShape3D.new()
		sph.radius = 1.15
		q.shape = sph
		q.collision_mask = 1
		q.transform = Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y + 1.25, pos.z))
		if not world_3d.direct_space_state.intersect_shape(q, 1).is_empty():
			return false
	return true


func _resolve_safe_spawn_position(preferred: Vector3, is_rim: bool) -> Vector3:
	var base: Vector3 = preferred
	base.y = _sample_ground_y(base)
	if _is_spawn_pos_clear(base, is_rim):
		return base
	var base_angle: float = atan2(preferred.z, preferred.x)
	var base_radius: float = clampf(Vector2(preferred.x, preferred.z).length(), 17.5 if is_rim else 5.0, 22.0)
	for step_i: int in range(1, 16):
		var ang_off: float = float((step_i + 1) / 2) * 0.34 * (1.0 if (step_i % 2 == 0) else -1.0)
		var rad: float = base_radius if is_rim else clampf(base_radius + (float(step_i % 3) - 1.0) * 2.2, 4.5, 19.0)
		var cand: Vector3 = Vector3(cos(base_angle + ang_off) * rad, 0.0, sin(base_angle + ang_off) * rad)
		cand.y = _sample_ground_y(cand)
		if _is_spawn_pos_clear(cand, is_rim):
			return cand
	return base


func _sample_ground_y(pos: Vector3) -> float:
	var world_3d: World3D = get_world_3d()
	if world_3d != null:
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(pos.x, 8.0, pos.z),
			Vector3(pos.x, -4.0, pos.z),
			1
		)
		var hit: Dictionary = world_3d.direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			return (hit["position"] as Vector3).y + 0.03
	return 0.06


func _clear_stage_enemies() -> void:
	for p: Node3D in _active_portals:
		if is_instance_valid(p):
			p.queue_free()
	_active_portals.clear()
	for e: CharacterBody3D in _stage_enemies:
		if is_instance_valid(e):
			e.queue_free()
	_stage_enemies.clear()
	_boss_enemy = null
	_boss_reinforce_triggered = false
	_current_wave_index = 0


func _count_alive_enemies() -> int:
	var alive: int = 0
	for e: CharacterBody3D in _stage_enemies:
		if is_instance_valid(e) and float(e.get("health")) > 0.0:
			alive += 1
	return alive


func _on_boss_state_tick() -> void:
	if _boss_reinforce_triggered or _stage_cleared_handled or _run_ended:
		return
	if not is_instance_valid(_boss_enemy):
		return
	var hp_ratio: float = float(_boss_enemy.get("health")) / maxf(float(_boss_enemy.get("max_health")), 1.0)
	if hp_ratio < boss_reinforce_hp_ratio:
		_trigger_boss_reinforcement_wave()


func _on_boss_weakened_recovered() -> void:
	if _boss_reinforce_triggered or _stage_cleared_handled or _run_ended:
		return
	_trigger_boss_reinforcement_wave()


func _trigger_boss_reinforcement_wave() -> void:
	var waves: Array = STAGE_WAVE_CONFIGS.get(current_stage_index, []) as Array
	if _current_wave_index + 1 < waves.size():
		_boss_reinforce_triggered = true
		_dispatch_wave(current_stage_index, _current_wave_index + 1)


func _on_stage_enemy_defeated(_enemy: CharacterBody3D) -> void:
	if _stage_cleared_handled or _run_ended:
		return
	_check_wave_and_stage_progression()


func _check_wave_and_stage_progression() -> void:
	if _stage_cleared_handled or _run_ended:
		return
	var waves: Array = STAGE_WAVE_CONFIGS.get(current_stage_index, STAGE_WAVE_CONFIGS[1]) as Array
	var alive: int = _count_alive_enemies()

	# 检查是否需要通过传送门触发下一波增援
	if _current_wave_index + 1 < waves.size() and _active_portals.is_empty():
		var next_wave: Dictionary = waves[_current_wave_index + 1] as Dictionary
		if bool(next_wave.get("trigger_boss_phase", false)):
			# 若 Boss 尚未触发增援就已阵亡，也允许兜底清关或触发增援；这里若全灭则触发增援波保证完整节奏
			if alive <= 0 and not _boss_reinforce_triggered:
				_trigger_boss_reinforcement_wave()
				return
		else:
			var threshold: int = int(next_wave.get("trigger_alive_lte", 1))
			if alive <= threshold:
				_dispatch_wave(current_stage_index, _current_wave_index + 1)
				return

	# 仅当所有波次全部派发、所有传送门结束且场上存活敌人归零时才判定过关
	if _current_wave_index >= waves.size() - 1 and _active_portals.is_empty() and alive <= 0:
		_handle_stage_cleared()


func debug_clear_current_stage_enemies() -> void:
	if _stage_cleared_handled or _run_ended:
		return
	# F9 快捷键同步清空所有剩余待刷波次与待开启传送门，避免测关卡死
	var waves: Array = STAGE_WAVE_CONFIGS.get(current_stage_index, STAGE_WAVE_CONFIGS[1]) as Array
	_current_wave_index = maxi(0, waves.size() - 1)
	_boss_reinforce_triggered = true
	for p: Node3D in _active_portals:
		if is_instance_valid(p):
			p.queue_free()
	_active_portals.clear()
	for e: CharacterBody3D in _stage_enemies:
		if is_instance_valid(e) and float(e.get("health")) > 0.0 and e.has_method("receive_hit"):
			e.receive_hit(999999.0)
	_check_wave_and_stage_progression()


func _handle_stage_cleared() -> void:
	_stage_cleared_handled = true
	if current_stage_index >= 5:
		# 第 5 关清怪 -> 破境功成结算
		_run_ended = true
		if RunManager != null:
			RunManager.set_state(RunManager.RunState.RUN_VICTORY)
		if is_instance_valid(_combat) and _combat.has_method("set_ui_input_blocked"):
			_combat.set_ui_input_blocked(true)
		var tw_win: Tween = create_tween()
		tw_win.tween_interval(0.55)
		tw_win.tween_callback(_show_run_summary.bind(true))
		return

	# 第 1..4 关清怪 -> 短暂缓速收招后自动拉起四段式附魔演出界面
	if RunManager != null:
		RunManager.set_state(RunManager.RunState.STAGE_REWARD)
	Engine.time_scale = 0.35
	var slow_tw: Tween = create_tween()
	slow_tw.set_ignore_time_scale(true)
	slow_tw.tween_interval(0.28)
	slow_tw.tween_callback(func() -> void:
		Engine.time_scale = 1.0
		if _run_ended or not is_instance_valid(_enchant_overlay):
			return
		var offer: Dictionary = RunManager.build_stage_reward_offer(current_stage_index) if RunManager != null else {
			"elements": [&"fire", &"lightning", &"ice", &"ink"],
			"allow_skip": false,
		}
		var elems: Array[StringName] = offer.get("elements", []) as Array[StringName]
		var allow_skip: bool = bool(offer.get("allow_skip", false))
		var locked: Array[StringName] = RunManager.locked_elements if RunManager != null else []
		_enchant_overlay.present_for_stage(_combat, elems, locked, allow_skip))


func _on_enchant_selection_finished(chosen_element: StringName, chosen_slot: String, skipped: bool) -> void:
	if RunManager != null:
		RunManager.record_enchant_choice(chosen_element, chosen_slot, skipped)
		RunManager.set_state(RunManager.RunState.STAGE_CLEARED_PORTAL)
	if is_instance_valid(_skill_hud) and _skill_hud.has_method("refresh_all_slots"):
		_skill_hud.refresh_all_slots()
	_set_portal_unlocked(true)
	if is_instance_valid(_portal_hint_wrap):
		_portal_hint_wrap.visible = true
		_portal_hint_wrap.modulate.a = 0.0
		var tw: Tween = create_tween()
		tw.tween_property(_portal_hint_wrap, "modulate:a", 1.0, 0.35)


func _set_portal_unlocked(unlocked: bool) -> void:
	_portal_unlocked = unlocked
	if is_instance_valid(_portal_rift_vfx):
		_portal_rift_vfx.visible = unlocked
	if is_instance_valid(_portal_light):
		_portal_light.visible = unlocked


func _get_exit_portal_trigger_world_pos() -> Vector3:
	var yaw_rad: float = deg_to_rad(float(STAGE_ROTATION_DEGREES.get(current_stage_index, 0.0)))
	return Vector3(0.0, 0.0, -25.2).rotated(Vector3.UP, yaw_rad)


func _trigger_next_stage_transition() -> void:
	if _is_transitioning or _run_ended:
		return
	_is_transitioning = true
	_set_portal_unlocked(false)
	if is_instance_valid(_portal_hint_wrap):
		_portal_hint_wrap.visible = false
	if is_instance_valid(_combat) and _combat.has_method("set_ui_input_blocked"):
		_combat.set_ui_input_blocked(true)
	_reset_player_transition_state()
	if RunManager != null:
		RunManager.set_state(RunManager.RunState.TRANSITIONING)

	var next_stage_preview: int = clampi(current_stage_index + 1, 1, 5)
	var next_title: String = RunManager.get_stage_title(next_stage_preview) if RunManager != null else "秘境 · 第%d重" % next_stage_preview
	if SceneTransitionManager != null:
		SceneTransitionManager.transition_in_place(next_title, func() -> void:
			var next_stage: int = current_stage_index + 1
			if RunManager != null:
				RunManager.advance_to_next_stage()
				next_stage = RunManager.current_stage
			_start_stage(next_stage, false)
		, func() -> void:
			_is_transitioning = false
			if is_instance_valid(_combat) and _combat.has_method("set_ui_input_blocked"):
				_combat.set_ui_input_blocked(false)
		)
	else:
		var next_stage: int = current_stage_index + 1
		if RunManager != null:
			RunManager.advance_to_next_stage()
			next_stage = RunManager.current_stage
		_start_stage(next_stage, false)
		_is_transitioning = false
		if is_instance_valid(_combat) and _combat.has_method("set_ui_input_blocked"):
			_combat.set_ui_input_blocked(false)


func _on_player_damaged(_amount: float, cur_hp: float, _max_hp: float) -> void:
	if RunManager != null:
		RunManager.player_hp = cur_hp


func _on_player_died() -> void:
	if _run_ended:
		return
	_run_ended = true
	Engine.time_scale = 1.0
	if RunManager != null:
		RunManager.set_state(RunManager.RunState.RUN_DEFEAT)
	if is_instance_valid(_combat) and _combat.has_method("set_ui_input_blocked"):
		_combat.set_ui_input_blocked(true)
	_show_run_summary(false)


func _show_run_summary(victory: bool) -> void:
	if not is_instance_valid(_summary_overlay):
		return
	var title: String = RunManager.get_stage_title(current_stage_index) if RunManager != null else "第%d重" % current_stage_index
	var wid: StringName = RunManager.selected_weapon_id if RunManager != null else &"straight_sword"
	var locked: Array[StringName] = RunManager.locked_elements if RunManager != null else []
	var res_txt: String = RunManager.get_active_resonance_label() if RunManager != null else "素石未蕴"
	_summary_overlay.show_summary(victory, title, wid, locked, res_txt)


func _on_return_to_courtyard_requested() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	Engine.time_scale = 1.0
	if RunManager != null:
		RunManager.reset_to_courtyard()
	var courtyard_path: String = RunManager.COURTYARD_SCENE_PATH if RunManager != null else "res://scenes/courtyard/courtyard_hub.tscn"
	if SceneTransitionManager != null:
		SceneTransitionManager.transition_to_scene(courtyard_path, "重返山门")
	else:
		get_tree().change_scene_to_file(courtyard_path)


func _on_restart_run_requested() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	Engine.time_scale = 1.0
	if is_instance_valid(_summary_overlay):
		_summary_overlay.hide_summary()
	if RunManager != null:
		RunManager.start_new_run(RunManager.selected_weapon_id)
	var stage1_title: String = RunManager.get_stage_title(1) if RunManager != null else "第一重 · 问道台"
	if SceneTransitionManager != null:
		SceneTransitionManager.transition_in_place(stage1_title, func() -> void:
			_start_stage(1, false)
		, func() -> void:
			_is_transitioning = false
			if is_instance_valid(_combat) and _combat.has_method("set_ui_input_blocked"):
				_combat.set_ui_input_blocked(false)
		)
	else:
		_start_stage(1, false)
		_is_transitioning = false
		if is_instance_valid(_combat) and _combat.has_method("set_ui_input_blocked"):
			_combat.set_ui_input_blocked(false)

