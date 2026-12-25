extends CharacterBody3D

signal attack_resolved(landed: bool, dodged: bool)
signal health_changed
signal defeated
signal posture_broken
signal weakened_recovered

enum EnemyRole { MELEE_MOB, RANGED_ARCHER, ELITE, BOSS }
enum State { IDLE, CHASE, ATTACK, HURT, WEAKENED, DEAD }

const IDLE := &"Idle"
const RUN := &"Running_A"
const ATTACK := &"1H_Melee_Attack_Chop"
const HEAVY_SLAM_ANIM := &"1H_Melee_Attack_Jump_Chop"
const HEAVY_CLEAVE_ANIM := &"2H_Melee_Attack_Chop"
const RANGED_AIM_ANIM := &"2H_Ranged_Aiming"
const RANGED_SHOOT_ANIM := &"2H_Ranged_Shoot"
const HURT := &"Hit_A"
const HURT_HEAVY := &"Hit_B"
const WEAKENED_POSE_ANIM := &"Skeleton_Inactive_Standing_Pose"
const DEATH := &"Death_A"
# 1H_Melee_Attack_Chop 动作轨迹：0.00..0.64s 高举蓄力，0.70..0.77s 刀锋劈落至玩家胸腹受击点（z=+1.13..1.24m）
const WINDUP := 0.75
const ATTACK_END := 1.28
const REACH := 2.05
const RESONANCE_IMMUNITY_DURATION: float = 2.5
const HP_BAR_TEX_W: int = 512
const HP_BAR_TEX_H: int = 56
const HP_TRAIL_HOLD_SEC: float = 0.25
const HP_TRAIL_DECAY_SPEED: float = 1.65
const UIStyle: GDScript = preload("res://assets/ui/theme/loopbound_ui_style.gd")
const VFXFactoryScript: GDScript = preload("res://scripts/vfx/vfx_factory.gd")
const CombatSFXScript: GDScript = preload("res://scripts/audio/combat_sfx.gd")
const ArrowRainStrikeScript: GDScript = preload("res://scripts/enemies/arrow_rain_strike.gd")
const ROLE_TINT_SHADER: Shader = preload("res://assets/vfx/combat/enemy_role_tint.gdshader")
const ARROW_RING_SHADER: Shader = preload("res://assets/vfx/combat/arrow_warning_ring.gdshader")
const HP_BAR_BG_PATH: String = "res://assets/ui/hud/hp_bar_bg.png"
const HP_BAR_FILL_PATH: String = "res://assets/ui/hud/hp_bar_fill.png"
const ICON_WEAKENED_PATH: String = "res://assets/ui/hud/icon_status_weakened.png"
const ARROW_RING_TEX_PATH: String = "res://assets/vfx/combat/vfx_arrow_warning_ring.png"
const POSTURE_FILL_COLOR: Color = Color(0.902, 0.843, 0.722, 0.98) # 素骨淡金色 #E6D7B8
const MAIN_FONT_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"
const CALLIGRAPHY_FONT_PATH: String = "res://assets/fonts/MaShanZheng-Regular.ttf"
const MARK_FIRE_CHAR_COLOR: Color = Color(1.0, 0.93, 0.74, 1.0)
const MARK_LIGHTNING_CHAR_COLOR: Color = Color(0.929, 0.976, 1.0, 1.0)
const MARK_ICE_CHAR_COLOR: Color = Color(0.969, 0.988, 1.0, 1.0)
const MARK_INK_CHAR_COLOR: Color = Color(0.925, 0.918, 0.894, 1.0)
const MARK_MERGE_SPLIT_OFFSET: float = 0.32
const MARK_MERGE_IMPACT_TIME: float = 0.08
const MARK_IMMUNITY_REVEAL_DELAY: float = 0.30

@export_group("Role & Base Stats")
@export var enemy_role: EnemyRole = EnemyRole.MELEE_MOB
@export var display_name: String = "荒墟守卫"
@export var max_health: float = 3000.0
@export var awareness := 10.0
@export var speed := 2.35
@export var role_scale_melee: float = 1.0
@export var role_scale_archer: float = 0.92
@export var role_scale_elite: float = 1.28
@export var role_scale_boss: float = 1.55

@export_group("Role Visual Colors")
@export var archer_body_tint: Color = Color(0.16, 0.30, 0.34, 1.0)
@export var archer_rim_color: Color = Color(0.36, 0.62, 0.68, 1.0)
@export var elite_armor_body_tint: Color = Color(0.24, 0.19, 0.14, 1.0)
@export var elite_armor_rim_color: Color = Color(0.82, 0.68, 0.38, 1.0)
@export var boss_armor_body_tint: Color = Color(0.08, 0.06, 0.08, 1.0)
@export var boss_armor_rim_color: Color = Color(0.88, 0.20, 0.14, 1.0)
@export var weakened_body_tint: Color = Color(0.74, 0.66, 0.64, 1.0)
@export var weakened_rim_color: Color = Color(0.92, 0.34, 0.28, 1.0)

@export_group("Posture & Weakened")
@export var elite_max_posture: float = 100.0
@export var boss_max_posture: float = 180.0
@export_range(0.15, 1.0, 0.05) var armored_damage_taken_mult: float = 0.45
@export_range(1.0, 2.5, 0.05) var weakened_damage_taken_mult: float = 1.55
@export_range(2.0, 12.0, 0.1) var weakened_duration: float = 6.5
@export_range(0.5, 3.0, 0.1) var weakened_blink_threshold: float = 1.5
@export_range(0.0, 3.0, 0.1) var weakened_knockback_cap: float = 1.1
@export_range(0.005, 0.10, 0.005) var posture_chip_light_ratio: float = 0.025
@export_range(0.01, 0.20, 0.005) var posture_chip_skill_ratio: float = 0.065
@export_range(0.10, 0.60, 0.01) var posture_parry_elite_ratio: float = 0.32
@export_range(0.08, 0.50, 0.01) var posture_parry_boss_ratio: float = 0.20
@export_range(0.05, 0.30, 0.01) var posture_counter_ratio: float = 0.11

@export_group("Boss Unparryable Attacks")
@export_range(3.0, 15.0, 0.5) var boss_unparryable_cooldown: float = 7.2
@export_range(0.55, 1.00, 0.02) var boss_unparryable_windup: float = 0.72
@export_range(2.5, 8.0, 0.2) var boss_unparryable_slam_radius: float = 4.4
@export_range(10.0, 60.0, 2.0) var boss_unparryable_damage: float = 28.0

@export_group("Ranged Archer")
@export_range(1.5, 6.0, 0.1) var archer_attack_interval: float = 3.2
@export_range(0.8, 2.0, 0.05) var archer_warning_duration: float = 1.20
@export_range(0.15, 0.45, 0.02) var archer_impact_lead_time: float = 0.25
@export_range(0.8, 3.5, 0.05) var archer_ring_radius: float = 1.50
@export_range(5.0, 40.0, 1.0) var archer_damage: float = 16.0
@export_range(1, 5, 1) var archer_volley_count: int = 3
@export_range(12.0, 40.0, 1.0) var archer_attack_range: float = 30.0

var health: float
var max_posture: float = 0.0
var current_posture: float = 0.0
var weakened_timer: float = 0.0
var _weakened_time_accum: float = 0.0
var _attack_is_unparryable: bool = false
var _attack_is_boss_slam: bool = false
var _attack_windup_current: float = WINDUP
var _attack_end_current: float = ATTACK_END
var _boss_unparryable_cd: float = 4.2
var _boss_unparryable_toggle: int = 0
var _boss_warn_ring: MeshInstance3D = null
var _boss_warn_ring_mat: ShaderMaterial = null
var _archer_phase: int = 0 # 0=idle, 1=aiming, 2=shoot_recovery
var _archer_aim_timer: float = 0.0
var _role_overlay_mat: ShaderMaterial = null
var _weapon_grip_node: BoneAttachment3D = null
var _weakened_icon_sprite: Sprite3D = null
var _posture_bar_root: Node3D = null
var _posture_bg_sprite: Sprite3D = null
var _posture_fill_sprite: Sprite3D = null
var _posture_fill_full_w: float = 0.0
var _posture_fill_tex_w: int = 1
var _posture_fill_tex_h: int = 1
var _armored_spark_proc: ParticleProcessMaterial = null
var _armored_spark_mesh: BoxMesh = null
var _shatter_ink_proc: ParticleProcessMaterial = null
var _shatter_ink_mesh: BoxMesh = null

static var _posture_bg_tex_cache: Texture2D = null
static var _posture_fill_tex_cache: Texture2D = null
static var _weakened_icon_tex_cache: Texture2D = null
static var _arrow_ring_tex_cache: Texture2D = null
var target: CharacterBody3D
var state := State.IDLE
var timer := 0.0
var cooldown := 0.0
var strike_pending := false
var engaged := false
var finished_round := false
var flash_timer := 0.0
var flash_duration := 0.14
var hitstop_timer := 0.0
var hit_shake_timer := 0.0
var hit_shake_phase := 0.0
var _elec_stun_shake_timer: float = 0.0
var _elec_stun_shake_phase: float = 0.0
var knockback_velocity := Vector3.ZERO
var rig_base_pos := Vector3.ZERO
var _rig_base_rot_x: float = 0.0
var _recoil_tilt_tween: Tween = null
var flash_material := ShaderMaterial.new()
var meshes: Array[Node] = []

## 元素印记与 2.5s 共鸣免疫冷却状态
var active_element_mark: StringName = &""
var mark_source_cast_id: int = 0
var resonance_immunity_timer: float = 0.0
var _mark_pulse_time: float = 0.0
## 冰系共鸣衍生状态（无飘字，全靠敌身克制状态微粒与动作/受击反馈传达）
var armor_shatter_timer: float = 0.0
var armor_shatter_damage_mult: float = 1.25
var _armor_shatter_vfx: Node3D = null
var frost_slow_timer: float = 0.0
var frost_slow_scale: float = 0.45
var _ink_frost_slow_vfx: Node3D = null
## 火+玄墨「焚烬灼烧」持续掉血状态（4.0s 期间目标周身飘起暗黑焦灰片与微小亮橙火星，无飘字）
var burn_ink_timer: float = 0.0
var burn_ink_tick_accum: float = 0.0
var burn_ink_dps: float = 30.0
var _burn_ink_vfx: Node3D = null
var _hp_trail_ratio: float = 1.0
var _hp_trail_hold_timer: float = 0.0
var _hp_last_drawn_ratio: float = -1.0
var _hp_last_drawn_trail: float = -1.0

var _hp_bar_sprite: Sprite3D = null
var _hp_bar_image: Image = null
var _hp_bar_texture: ImageTexture = null
var _hp_name_label: Label3D = null
var _hp_text_label: Label3D = null
var _mark_anchor: Node3D = null
var _mark_seal_sprite: Sprite3D = null
var _mark_char_label: Label3D = null
var _immunity_cd_label: Label3D = null
var _mark_pop_tween: Tween = null
var _resonance_merge_active: bool = false
var _resonance_merge_root: Node3D = null
var _resonance_merge_tween: Tween = null

static var _hp_frame_img_cache: Image = null
static var _seal_tex_fire: Texture2D = null
static var _seal_tex_lightning: Texture2D = null
static var _seal_tex_ice: Texture2D = null
static var _seal_tex_ink: Texture2D = null
static var _seal_tex_immune: Texture2D = null
static var _main_font_cache: Font = null
static var _calligraphy_font_cache: Font = null
static var _merge_spark_procs: Array[ParticleProcessMaterial] = []
static var _merge_spark_meshes: Array[BoxMesh] = []

@onready var rig: Node3D = $Rig
@onready var clips: AnimationPlayer = rig.find_child("AnimationPlayer", true, false)
@onready var tell: MeshInstance3D = $Windup

func _ready() -> void:
	add_to_group("enemies")
	health = max_health
	_init_role_stats_and_scale()
	rig_base_pos = rig.position
	_rig_base_rot_x = rig.rotation.x
	flash_material.shader = preload("res://assets/vfx/common/hit_flash.gdshader")
	flash_material.set_shader_parameter("flash_color", Color(1.0, 0.85, 0.65))
	flash_material.set_shader_parameter("strength", 0.0)
	_role_overlay_mat = ShaderMaterial.new()
	_role_overlay_mat.shader = ROLE_TINT_SHADER
	var skeleton := rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_weapon_grip_node = BoneAttachment3D.new()
	if enemy_role == EnemyRole.RANGED_ARCHER:
		_weapon_grip_node.bone_name = "handslot.l"
		skeleton.add_child(_weapon_grip_node)
		_weapon_grip_node.add_child(_build_archer_bow_visual())
	else:
		_weapon_grip_node.bone_name = "handslot.r"
		skeleton.add_child(_weapon_grip_node)
		_weapon_grip_node.add_child(preload("res://assets/enemies/skeleton/Skeleton_Blade.gltf").instantiate())
	meshes = rig.find_children("*", "MeshInstance3D", true, false)
	for anim_name in [IDLE, RUN]:
		if clips.has_animation(anim_name):
			var animation := clips.get_animation(anim_name)
			animation.loop_mode = Animation.LOOP_LINEAR
	if clips.has_animation(RANGED_AIM_ANIM):
		clips.get_animation(RANGED_AIM_ANIM).loop_mode = Animation.LOOP_LINEAR
	if clips.has_animation(WEAKENED_POSE_ANIM):
		clips.get_animation(WEAKENED_POSE_ANIM).loop_mode = Animation.LOOP_LINEAR
	_apply_role_visual_state()
	_build_overhead_status_ui()
	_refresh_overhead_hp_bar(true)
	_refresh_posture_bar()
	_refresh_weakened_icon()
	_refresh_element_mark_visual()
	play(IDLE)

func has_posture_system() -> bool:
	return enemy_role == EnemyRole.ELITE or enemy_role == EnemyRole.BOSS

func is_armored() -> bool:
	return has_posture_system() and state != State.WEAKENED and state != State.DEAD and current_posture > 0.0

func is_weakened() -> bool:
	return state == State.WEAKENED

func configure_role(role: EnemyRole, custom_hp: float = -1.0, custom_name: String = "", custom_scale: float = -1.0) -> void:
	enemy_role = role
	if custom_hp > 0.0:
		max_health = custom_hp
	if not custom_name.is_empty():
		display_name = custom_name
	if custom_scale > 0.0:
		match role:
			EnemyRole.MELEE_MOB:
				role_scale_melee = custom_scale
			EnemyRole.RANGED_ARCHER:
				role_scale_archer = custom_scale
			EnemyRole.ELITE:
				role_scale_elite = custom_scale
			EnemyRole.BOSS:
				role_scale_boss = custom_scale

func _init_role_stats_and_scale() -> void:
	var target_scale: float = role_scale_melee
	match enemy_role:
		EnemyRole.RANGED_ARCHER:
			target_scale = role_scale_archer
			max_posture = 0.0
			current_posture = 0.0
			awareness = maxf(awareness, archer_attack_range)
			cooldown = randf_range(0.85, 1.55)
		EnemyRole.ELITE:
			target_scale = role_scale_elite
			max_posture = elite_max_posture
			current_posture = max_posture
			awareness = maxf(awareness, 16.0)
			speed = maxf(speed, 2.55)
		EnemyRole.BOSS:
			target_scale = role_scale_boss
			max_posture = boss_max_posture
			current_posture = max_posture
			awareness = maxf(awareness, 24.0)
			speed = maxf(speed, 2.65)
		_:
			target_scale = role_scale_melee
			max_posture = 0.0
			current_posture = 0.0
			awareness = maxf(awareness, 14.0)
	scale = Vector3(target_scale, target_scale, target_scale)

func _build_archer_bow_visual() -> Node3D:
	# 无独立弓兵 3D 模型时的轻量高可读游侠长弓（弯弓弧臂 + 弓把 + 弦 + 搭箭）
	var bow_root: Node3D = Node3D.new()
	bow_root.name = "RangerBow"
	bow_root.rotation_degrees = Vector3(0.0, 90.0, 0.0)

	var wood_mat: StandardMaterial3D = StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.24, 0.16, 0.11, 1.0)
	wood_mat.roughness = 0.65

	var bronze_mat: StandardMaterial3D = StandardMaterial3D.new()
	bronze_mat.albedo_color = Color(0.56, 0.44, 0.24, 1.0)
	bronze_mat.metallic = 0.72
	bronze_mat.roughness = 0.35

	var string_mat: StandardMaterial3D = StandardMaterial3D.new()
	string_mat.albedo_color = Color(0.88, 0.85, 0.78, 0.92)
	string_mat.roughness = 0.5

	# 弓把（中心古铜护握）
	var riser_mesh: CylinderMesh = CylinderMesh.new()
	riser_mesh.top_radius = 0.032
	riser_mesh.bottom_radius = 0.032
	riser_mesh.height = 0.28
	riser_mesh.radial_segments = 8
	riser_mesh.material = bronze_mat
	var riser: MeshInstance3D = MeshInstance3D.new()
	riser.mesh = riser_mesh
	bow_root.add_child(riser)

	# 上下弧形弓臂（分节微弯，呈现经典反曲弓剪影）
	for sign_y: float in [-1.0, 1.0]:
		var seg1_mesh: CylinderMesh = CylinderMesh.new()
		seg1_mesh.top_radius = 0.022
		seg1_mesh.bottom_radius = 0.028
		seg1_mesh.height = 0.46
		seg1_mesh.radial_segments = 7
		seg1_mesh.material = wood_mat
		var seg1: MeshInstance3D = MeshInstance3D.new()
		seg1.mesh = seg1_mesh
		seg1.position = Vector3(0.0, sign_y * 0.34, -0.07)
		seg1.rotation_degrees.x = sign_y * 18.0
		bow_root.add_child(seg1)

		var seg2_mesh: CylinderMesh = CylinderMesh.new()
		seg2_mesh.top_radius = 0.014
		seg2_mesh.bottom_radius = 0.021
		seg2_mesh.height = 0.40
		seg2_mesh.radial_segments = 7
		seg2_mesh.material = wood_mat
		var seg2: MeshInstance3D = MeshInstance3D.new()
		seg2.mesh = seg2_mesh
		seg2.position = Vector3(0.0, sign_y * 0.70, -0.24)
		seg2.rotation_degrees.x = sign_y * 36.0
		bow_root.add_child(seg2)

	# 弓弦
	var str_mesh: CylinderMesh = CylinderMesh.new()
	str_mesh.top_radius = 0.006
	str_mesh.bottom_radius = 0.006
	str_mesh.height = 1.68
	str_mesh.radial_segments = 5
	str_mesh.material = string_mat
	var bow_str: MeshInstance3D = MeshInstance3D.new()
	bow_str.mesh = str_mesh
	bow_str.position = Vector3(0.0, 0.0, -0.35)
	bow_root.add_child(bow_str)

	return bow_root

func _apply_role_visual_state() -> void:
	if DisplayServer.get_name() == "headless" or _role_overlay_mat == null:
		return
	var use_overlay: bool = false
	if state == State.WEAKENED:
		use_overlay = true
		_role_overlay_mat.set_shader_parameter("body_tint", weakened_body_tint)
		_role_overlay_mat.set_shader_parameter("body_opacity", 0.36)
		_role_overlay_mat.set_shader_parameter("rim_color", weakened_rim_color)
		_role_overlay_mat.set_shader_parameter("rim_power", 2.2)
		_role_overlay_mat.set_shader_parameter("rim_strength", 1.55)
		_role_overlay_mat.set_shader_parameter("rim_opacity", 0.85)
		_role_overlay_mat.set_shader_parameter("pulse_speed", 7.5)
		_role_overlay_mat.set_shader_parameter("pulse_amount", 0.25)
	elif state == State.ATTACK and _attack_is_unparryable and strike_pending:
		use_overlay = true
		_role_overlay_mat.set_shader_parameter("body_tint", Color(0.62, 0.08, 0.06, 1.0))
		_role_overlay_mat.set_shader_parameter("body_opacity", 0.42)
		_role_overlay_mat.set_shader_parameter("rim_color", Color(1.0, 0.18, 0.10, 1.0))
		_role_overlay_mat.set_shader_parameter("rim_power", 1.9)
		_role_overlay_mat.set_shader_parameter("rim_strength", 2.45)
		_role_overlay_mat.set_shader_parameter("rim_opacity", 0.95)
		_role_overlay_mat.set_shader_parameter("pulse_speed", 14.0)
		_role_overlay_mat.set_shader_parameter("pulse_amount", 0.28)
	else:
		match enemy_role:
			EnemyRole.RANGED_ARCHER:
				use_overlay = true
				_role_overlay_mat.set_shader_parameter("body_tint", archer_body_tint)
				_role_overlay_mat.set_shader_parameter("body_opacity", 0.34)
				_role_overlay_mat.set_shader_parameter("rim_color", archer_rim_color)
				_role_overlay_mat.set_shader_parameter("rim_power", 2.8)
				_role_overlay_mat.set_shader_parameter("rim_strength", 1.10)
				_role_overlay_mat.set_shader_parameter("rim_opacity", 0.62)
				_role_overlay_mat.set_shader_parameter("pulse_speed", 0.0)
				_role_overlay_mat.set_shader_parameter("pulse_amount", 0.0)
			EnemyRole.ELITE:
				use_overlay = true
				_role_overlay_mat.set_shader_parameter("body_tint", elite_armor_body_tint)
				_role_overlay_mat.set_shader_parameter("body_opacity", 0.32)
				_role_overlay_mat.set_shader_parameter("rim_color", elite_armor_rim_color)
				_role_overlay_mat.set_shader_parameter("rim_power", 2.6)
				_role_overlay_mat.set_shader_parameter("rim_strength", 1.35)
				_role_overlay_mat.set_shader_parameter("rim_opacity", 0.78)
				_role_overlay_mat.set_shader_parameter("pulse_speed", 2.2)
				_role_overlay_mat.set_shader_parameter("pulse_amount", 0.08)
			EnemyRole.BOSS:
				use_overlay = true
				_role_overlay_mat.set_shader_parameter("body_tint", boss_armor_body_tint)
				_role_overlay_mat.set_shader_parameter("body_opacity", 0.42)
				_role_overlay_mat.set_shader_parameter("rim_color", boss_armor_rim_color)
				_role_overlay_mat.set_shader_parameter("rim_power", 2.4)
				_role_overlay_mat.set_shader_parameter("rim_strength", 1.65)
				_role_overlay_mat.set_shader_parameter("rim_opacity", 0.86)
				_role_overlay_mat.set_shader_parameter("pulse_speed", 3.0)
				_role_overlay_mat.set_shader_parameter("pulse_amount", 0.12)
			_:
				use_overlay = false

	for mesh: Node in meshes:
		if mesh is GeometryInstance3D:
			var gi: GeometryInstance3D = mesh as GeometryInstance3D
			if use_overlay:
				gi.material_overlay = _role_overlay_mat
			elif flash_timer <= 0.0:
				gi.material_overlay = null

func play_portal_spawn_entrance() -> void:
	var target_s: Vector3 = scale
	scale = target_s * 0.86
	# 敌人从传送门现身时平滑渐入（transparency 1.0 -> 0.0），不直接硬显示
	for mesh: Node in meshes:
		if mesh is GeometryInstance3D:
			(mesh as GeometryInstance3D).transparency = 1.0
	if is_instance_valid(_hp_bar_sprite):
		_hp_bar_sprite.modulate.a = 0.0
	if is_instance_valid(_hp_name_label):
		_hp_name_label.modulate.a = 0.0
	if is_instance_valid(_hp_text_label):
		_hp_text_label.modulate.a = 0.0
	if is_instance_valid(_posture_bar_root):
		_posture_bar_root.visible = false
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(self, "scale", target_s, 0.46).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(alpha_t: float) -> void:
		var transp: float = clampf(1.0 - alpha_t, 0.0, 1.0)
		for mesh: Node in meshes:
			if is_instance_valid(mesh) and mesh is GeometryInstance3D:
				(mesh as GeometryInstance3D).transparency = transp
		if is_instance_valid(_hp_bar_sprite):
			_hp_bar_sprite.modulate.a = alpha_t
		if is_instance_valid(_hp_name_label):
			_hp_name_label.modulate.a = 0.96 * alpha_t
		if is_instance_valid(_hp_text_label):
			_hp_text_label.modulate.a = 0.92 * alpha_t
	, 0.0, 1.0, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		for mesh: Node in meshes:
			if is_instance_valid(mesh) and mesh is GeometryInstance3D:
				(mesh as GeometryInstance3D).transparency = 0.0
		_refresh_posture_bar()
	)

func _build_overhead_status_ui() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ensure_overhead_art_assets()

	var main_font: Font = _get_overhead_font(MAIN_FONT_PATH, false)
	var seal_font: Font = _get_overhead_font(CALLIGRAPHY_FONT_PATH, true)

	# 1. 头顶血量数字（有架势条时下移至 y = 1.97 给极细架势条腾出干净间距）
	_hp_text_label = Label3D.new()
	_hp_text_label.name = "OverheadHPText"
	_hp_text_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_text_label.shaded = false
	_hp_text_label.pixel_size = 0.0034
	if main_font != null:
		_hp_text_label.font = main_font
	_hp_text_label.font_size = 22
	_hp_text_label.outline_size = 6
	_hp_text_label.modulate = Color(0.9255, 0.9059, 0.8627, 0.92)
	_hp_text_label.outline_modulate = Color(0.0392, 0.0471, 0.0627, 0.94)
	_hp_text_label.position = Vector3(0.0, 2.01 if has_posture_system() else 2.04, 0.0)
	_hp_text_label.render_priority = 10
	add_child(_hp_text_label)

	# 2. 成品古铜端饰暗朱砂水墨血条 + 0.25s 暖白延迟残影（y = 2.21 / 2.18）
	_hp_bar_image = Image.create(HP_BAR_TEX_W, HP_BAR_TEX_H, false, Image.FORMAT_RGBA8)
	_hp_bar_texture = ImageTexture.create_from_image(_hp_bar_image)
	_hp_bar_sprite = Sprite3D.new()
	_hp_bar_sprite.name = "OverheadHPBar"
	_hp_bar_sprite.texture = _hp_bar_texture
	_hp_bar_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_bar_sprite.shaded = false
	_hp_bar_sprite.pixel_size = 0.0025
	_hp_bar_sprite.position = Vector3(0.0, 2.21 if has_posture_system() else 2.18, 0.0)
	_hp_bar_sprite.render_priority = 11
	add_child(_hp_bar_sprite)

	# 2.5 精英怪 & Boss 专属极细架势条（紧贴血条正下方，复用 hp_bar_bg.png / hp_bar_fill.png，素骨淡金 #E6D7B8）
	if has_posture_system():
		_posture_bar_root = Node3D.new()
		_posture_bar_root.name = "OverheadPostureBar"
		_posture_bar_root.position = Vector3(0.0, 2.115, 0.0)
		add_child(_posture_bar_root)

		var target_w: float = 1.06
		var target_h: float = 0.048
		if _posture_bg_tex_cache != null:
			var bg_w: float = maxf(float(_posture_bg_tex_cache.get_width()), 1.0)
			var bg_h: float = maxf(float(_posture_bg_tex_cache.get_height()), 1.0)
			_posture_bg_sprite = Sprite3D.new()
			_posture_bg_sprite.name = "PostureBarBg"
			_posture_bg_sprite.texture = _posture_bg_tex_cache
			_posture_bg_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_posture_bg_sprite.shaded = false
			_posture_bg_sprite.pixel_size = target_w / bg_w
			_posture_bg_sprite.scale = Vector3(1.0, (target_h / ((target_w / bg_w) * bg_h)), 1.0)
			_posture_bg_sprite.modulate = Color(0.92, 0.88, 0.80, 0.94)
			_posture_bg_sprite.render_priority = 11
			_posture_bar_root.add_child(_posture_bg_sprite)

		if _posture_fill_tex_cache != null:
			_posture_fill_tex_w = maxi(_posture_fill_tex_cache.get_width(), 1)
			_posture_fill_tex_h = maxi(_posture_fill_tex_cache.get_height(), 1)
			var fill_w: float = target_w * 0.96
			var fill_h: float = target_h * 0.72
			var px_s: float = fill_w / float(_posture_fill_tex_w)
			_posture_fill_full_w = fill_w
			_posture_fill_sprite = Sprite3D.new()
			_posture_fill_sprite.name = "PostureBarFill"
			_posture_fill_sprite.texture = _posture_fill_tex_cache
			_posture_fill_sprite.region_enabled = true
			_posture_fill_sprite.region_rect = Rect2(0.0, 0.0, float(_posture_fill_tex_w), float(_posture_fill_tex_h))
			_posture_fill_sprite.centered = false
			_posture_fill_sprite.offset = Vector2(-float(_posture_fill_tex_w) * 0.5, -float(_posture_fill_tex_h) * 0.5)
			_posture_fill_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_posture_fill_sprite.shaded = false
			_posture_fill_sprite.pixel_size = px_s
			_posture_fill_sprite.scale = Vector3(1.0, fill_h / (px_s * float(_posture_fill_tex_h)), 1.0)
			_posture_fill_sprite.modulate = POSTURE_FILL_COLOR
			_posture_fill_sprite.render_priority = 12
			_posture_bar_root.add_child(_posture_fill_sprite)

		# 破招虚弱头顶标记（严格绑定 icon_status_weakened.png，破招期间亮起，最后 1.5s 明显闪烁）
		if _weakened_icon_tex_cache != null:
			_weakened_icon_sprite = Sprite3D.new()
			_weakened_icon_sprite.name = "OverheadWeakenedIcon"
			_weakened_icon_sprite.texture = _weakened_icon_tex_cache
			_weakened_icon_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_weakened_icon_sprite.shaded = false
			_weakened_icon_sprite.no_depth_test = true
			_weakened_icon_sprite.pixel_size = 0.00038
			_weakened_icon_sprite.position = Vector3(0.0, 2.66, 0.0)
			_weakened_icon_sprite.render_priority = 19
			_weakened_icon_sprite.visible = false
			add_child(_weakened_icon_sprite)

	# 3. 敌人名称（y = 2.31，象牙白字，思源宋体）
	_hp_name_label = Label3D.new()
	_hp_name_label.name = "OverheadEnemyName"
	_hp_name_label.text = display_name
	_hp_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_name_label.shaded = false
	_hp_name_label.pixel_size = 0.0038
	if main_font != null:
		_hp_name_label.font = main_font
	_hp_name_label.font_size = 30
	_hp_name_label.outline_size = 8
	_hp_name_label.modulate = Color(0.9255, 0.9059, 0.8627, 0.96)
	_hp_name_label.outline_modulate = Color(0.0392, 0.0471, 0.0627, 0.94)
	_hp_name_label.position = Vector3(0.0, 2.34 if has_posture_system() else 2.31, 0.0)
	_hp_name_label.render_priority = 12
	add_child(_hp_name_label)

	# 4. 血条正上方错层成品石刻印章风印记（y = 2.68，外环石刻底 + 马善政毛笔楷书 3D Label3D「火/雷/免」）
	_mark_anchor = Node3D.new()
	_mark_anchor.name = "OverheadElementMarkAnchor"
	_mark_anchor.position = Vector3(0.0, 2.68, 0.0)
	_mark_anchor.visible = false
	add_child(_mark_anchor)

	_mark_seal_sprite = Sprite3D.new()
	_mark_seal_sprite.name = "OverheadMarkSeal"
	_mark_seal_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark_seal_sprite.shaded = false
	_mark_seal_sprite.pixel_size = 0.0024
	_mark_seal_sprite.render_priority = 14
	_mark_anchor.add_child(_mark_seal_sprite)

	_mark_char_label = Label3D.new()
	_mark_char_label.name = "OverheadMarkChar"
	_mark_char_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark_char_label.shaded = false
	_mark_char_label.no_depth_test = true
	_mark_char_label.pixel_size = 0.0030
	if seal_font != null:
		_mark_char_label.font = seal_font
	_mark_char_label.font_size = 76
	_mark_char_label.outline_size = 16
	_mark_char_label.outline_modulate = Color(0.032, 0.038, 0.050, 0.98)
	_mark_char_label.position = Vector3(0.0, 0.01, 0.0)
	_mark_char_label.render_priority = 15
	_mark_anchor.add_child(_mark_char_label)

	_immunity_cd_label = Label3D.new()
	_immunity_cd_label.name = "OverheadImmunityCD"
	_immunity_cd_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_immunity_cd_label.shaded = false
	_immunity_cd_label.no_depth_test = true
	_immunity_cd_label.pixel_size = 0.0030
	if main_font != null:
		_immunity_cd_label.font = main_font
	_immunity_cd_label.font_size = 34
	_immunity_cd_label.outline_size = 8
	_immunity_cd_label.position = Vector3(0.0, -0.14, 0.0)
	_immunity_cd_label.modulate = Color(0.88, 0.90, 0.92, 0.96)
	_immunity_cd_label.outline_modulate = Color(0.04, 0.05, 0.06, 0.96)
	_immunity_cd_label.render_priority = 16
	_immunity_cd_label.visible = false
	_mark_anchor.add_child(_immunity_cd_label)

static func _get_overhead_font(font_path: String, is_calligraphy: bool) -> Font:
	if is_calligraphy and _calligraphy_font_cache != null:
		return _calligraphy_font_cache
	if not is_calligraphy and _main_font_cache != null:
		return _main_font_cache
	var resolved: Font = null
	if ResourceLoader.exists(font_path):
		var loaded: Resource = load(font_path)
		if loaded is Font:
			resolved = loaded as Font
	if resolved == null:
		var abs_path: String = ProjectSettings.globalize_path(font_path)
		if FileAccess.file_exists(abs_path):
			var ff: FontFile = FontFile.new()
			if ff.load_dynamic_font(abs_path) == OK:
				ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
				resolved = ff
	if resolved == null:
		resolved = UIStyle.get_wuxia_font()
	if is_calligraphy:
		_calligraphy_font_cache = resolved
	else:
		_main_font_cache = resolved
	return resolved

static func _build_seal_medallion_texture(source_tex: Texture2D, center_tint: Color, strip_purple: bool = false) -> Texture2D:
	if source_tex == null:
		return null
	var src_img: Image = source_tex.get_image()
	if src_img == null or src_img.is_empty():
		return source_tex
	var img: Image = src_img.duplicate() as Image
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5
	var inv_r: float = 1.0 / maxf(minf(cx, cy), 1.0)
	for y: int in range(h):
		for x: int in range(w):
			var px: Color = img.get_pixel(x, y)
			if px.a < 0.02:
				continue
			if strip_purple and px.r > px.g * 1.05 and px.b > px.g * 1.05:
				# 彻底清除雷印贴图中任何紫色/品红色相，映射至纯自然电蓝/纯白
				var lum: float = clampf(px.r * 0.30 + px.g * 0.40 + px.b * 0.30, 0.0, 1.0)
				var sky_blue: Color = Color(0.118, 0.533, 1.0, px.a).lerp(Color(0.929, 0.976, 1.0, px.a), smoothstep(0.45, 0.95, lum))
				px = Color(sky_blue.r, sky_blue.g, sky_blue.b, px.a)
			var dx: float = (float(x) - cx) * inv_r
			var dy: float = (float(y) - cy) * inv_r
			var dist: float = sqrt(dx * dx + dy * dy)
			# 保留外圈石刻环、火/雷光效与右上锁扣，柔和压暗中心区以承托马善政书法 3D Label3D 字符（无重影）
			var center_mask: float = 1.0 - smoothstep(0.42, 0.64, dist)
			if center_mask > 0.001:
				var darkened: Color = px.lerp(Color(center_tint.r, center_tint.g, center_tint.b, px.a), center_mask * 0.90)
				img.set_pixel(x, y, darkened)
			elif strip_purple:
				img.set_pixel(x, y, px)
	return ImageTexture.create_from_image(img)

static func _build_recolored_seal_texture(source_tex: Texture2D, rim_tint: Color, center_tint: Color) -> Texture2D:
	if source_tex == null:
		return null
	var src_img: Image = source_tex.get_image()
	if src_img == null or src_img.is_empty():
		return source_tex
	var img: Image = src_img.duplicate() as Image
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5
	var inv_r: float = 1.0 / maxf(minf(cx, cy), 1.0)
	for y: int in range(h):
		for x: int in range(w):
			var px: Color = img.get_pixel(x, y)
			if px.a < 0.02:
				continue
			var lum: float = clampf(px.r * 0.299 + px.g * 0.587 + px.b * 0.114, 0.0, 1.0)
			var dx: float = (float(x) - cx) * inv_r
			var dy: float = (float(y) - cy) * inv_r
			var dist: float = sqrt(dx * dx + dy * dy)
			var center_mask: float = 1.0 - smoothstep(0.42, 0.64, dist)
			var tinted: Color = Color(
				clampf(rim_tint.r * (0.35 + 0.85 * lum), 0.0, 1.0),
				clampf(rim_tint.g * (0.35 + 0.85 * lum), 0.0, 1.0),
				clampf(rim_tint.b * (0.35 + 0.85 * lum), 0.0, 1.0),
				px.a
			)
			if center_mask > 0.001:
				tinted = tinted.lerp(Color(center_tint.r, center_tint.g, center_tint.b, px.a), center_mask * 0.90)
			img.set_pixel(x, y, tinted)
	return ImageTexture.create_from_image(img)

static func _load_tex_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded: Resource = load(res_path)
		if loaded is Texture2D:
			return loaded as Texture2D
	var abs_p: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p):
		var img: Image = Image.load_from_file(abs_p)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

static func _build_grayscale_posture_fill(source_tex: Texture2D) -> Texture2D:
	if source_tex == null:
		return null
	var src_img: Image = source_tex.get_image()
	if src_img == null or src_img.is_empty():
		return source_tex
	var img: Image = src_img.duplicate() as Image
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	# 将 hp_bar_fill.png 的笔触纹理保留并提亮去色，便于 modulate 精准呈现素骨淡金色 #E6D7B8
	var w: int = img.get_width()
	var h: int = img.get_height()
	for y: int in range(h):
		for x: int in range(w):
			var px: Color = img.get_pixel(x, y)
			if px.a < 0.01:
				continue
			var lum: float = clampf(maxf(px.r, maxf(px.g, px.b)) * 0.65 + (px.r * 0.299 + px.g * 0.587 + px.b * 0.114) * 0.35, 0.0, 1.0)
			var v: float = clampf(0.72 + lum * 0.35, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v, px.a))
	return ImageTexture.create_from_image(img)

static func _ensure_overhead_art_assets() -> void:
	if _posture_bg_tex_cache == null:
		_posture_bg_tex_cache = _load_tex_safe(HP_BAR_BG_PATH)
	if _posture_fill_tex_cache == null:
		_posture_fill_tex_cache = _build_grayscale_posture_fill(_load_tex_safe(HP_BAR_FILL_PATH))
	if _weakened_icon_tex_cache == null:
		_weakened_icon_tex_cache = _load_tex_safe(ICON_WEAKENED_PATH)
	if _arrow_ring_tex_cache == null:
		_arrow_ring_tex_cache = _load_tex_safe(ARROW_RING_TEX_PATH)
	if _seal_tex_fire == null:
		_seal_tex_fire = _build_seal_medallion_texture(UIStyle.get_ui_texture("seal_fire.png"), Color(0.18, 0.08, 0.04, 1.0), false)
	if _seal_tex_lightning == null:
		_seal_tex_lightning = _build_seal_medallion_texture(UIStyle.get_ui_texture("seal_lightning.png"), Color(0.04, 0.10, 0.18, 1.0), true)
	if _seal_tex_ice == null:
		_seal_tex_ice = _build_recolored_seal_texture(UIStyle.get_ui_texture("seal_immune.png"), Color(0.749, 0.910, 0.961, 1.0), Color(0.14, 0.24, 0.31, 1.0))
	if _seal_tex_ink == null:
		_seal_tex_ink = _build_recolored_seal_texture(UIStyle.get_ui_texture("seal_immune.png"), Color(0.76, 0.78, 0.80, 1.0), Color(0.045, 0.052, 0.066, 1.0))
	if _seal_tex_immune == null:
		_seal_tex_immune = _build_seal_medallion_texture(UIStyle.get_ui_texture("seal_immune.png"), Color(0.11, 0.12, 0.14, 1.0), false)
	if _hp_frame_img_cache == null:
		var frame_tex: Texture2D = UIStyle.get_ui_texture("enemy_hp_frame.png")
		if frame_tex != null:
			var img: Image = frame_tex.get_image()
			if img != null and not img.is_empty():
				if img.get_width() != HP_BAR_TEX_W or img.get_height() != HP_BAR_TEX_H:
					img.resize(HP_BAR_TEX_W, HP_BAR_TEX_H, Image.INTERPOLATE_LANCZOS)
				if img.get_format() != Image.FORMAT_RGBA8:
					img.convert(Image.FORMAT_RGBA8)
				_hp_frame_img_cache = img

func _refresh_overhead_hp_bar(force_redraw: bool = false) -> void:
	if state == State.DEAD:
		if is_instance_valid(_hp_bar_sprite):
			_hp_bar_sprite.visible = false
		if is_instance_valid(_hp_name_label):
			_hp_name_label.visible = false
		if is_instance_valid(_hp_text_label):
			_hp_text_label.visible = false
		if is_instance_valid(_posture_bar_root):
			_posture_bar_root.visible = false
		if is_instance_valid(_weakened_icon_sprite):
			_weakened_icon_sprite.visible = false
		return
	var ratio: float = clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	if _hp_trail_ratio < ratio:
		_hp_trail_ratio = ratio
	if is_instance_valid(_hp_text_label):
		_hp_text_label.visible = true
		_hp_text_label.text = "%d / %d" % [int(ceil(health)), int(round(max_health))]
	if is_instance_valid(_hp_name_label):
		_hp_name_label.visible = true
	if _hp_bar_image == null or _hp_bar_texture == null or not is_instance_valid(_hp_bar_sprite):
		return
	_hp_bar_sprite.visible = true
	if not force_redraw and absf(ratio - _hp_last_drawn_ratio) < 0.001 and absf(_hp_trail_ratio - _hp_last_drawn_trail) < 0.001:
		return
	_hp_last_drawn_ratio = ratio
	_hp_last_drawn_trail = _hp_trail_ratio
	_ensure_overhead_art_assets()

	_hp_bar_image.fill(Color(0.0, 0.0, 0.0, 0.0))

	# 内槽区域与成品 enemy_hp_frame.png 挖空窗口严格对齐
	var bar_left: int = 44
	var bar_right: int = HP_BAR_TEX_W - 44
	var bar_top: int = 16
	var bar_bottom: int = 38
	var bar_w: int = bar_right - bar_left
	var filled_x: int = bar_left + int(round(float(bar_w) * ratio))
	var trail_x: int = bar_left + int(round(float(bar_w) * _hp_trail_ratio))

	var ink_bg: Color = Color(0.0392, 0.0471, 0.0627, 0.92)
	var cinnabar_dark: Color = Color(0.6000, 0.1333, 0.1333, 1.0)    # #992222
	var cinnabar_bright: Color = Color(0.7882, 0.2314, 0.2314, 1.0)  # #C93B3B
	var trail_warm: Color = Color(0.95, 0.90, 0.80, 0.94)

	# 1. 绘制暗朱砂水墨血条主体与 0.25s 暖白受击延迟残影
	for y: int in range(bar_top, bar_bottom):
		var v: float = clampf(float(y - bar_top) / maxf(float(bar_bottom - bar_top - 1), 1.0), 0.0, 1.0)
		for x: int in range(bar_left, bar_right):
			if x < filled_x:
				var u: float = clampf(float(x - bar_left) / maxf(float(bar_w), 1.0), 0.0, 1.0)
				var c: Color = cinnabar_dark.lerp(cinnabar_bright, 0.30 + 0.70 * u)
				if v < 0.26:
					c = c.lightened(0.18)
				elif v > 0.74:
					c = c.darkened(0.24)
				if filled_x - x <= 3 and ratio < 0.995:
					c = c.lerp(Color(1.0, 0.84, 0.68, 1.0), 0.58)
				_hp_bar_image.set_pixel(x, y, c)
			elif x < trail_x:
				_hp_bar_image.set_pixel(x, y, trail_warm)
			else:
				_hp_bar_image.set_pixel(x, y, ink_bg)

	# 2. 四等分暗金水墨刻度线
	for q: int in range(1, 4):
		var tx: int = bar_left + int(round(float(bar_w) * float(q) * 0.25))
		for y: int in range(bar_top + 1, bar_bottom - 1):
			var prev: Color = _hp_bar_image.get_pixel(tx, y)
			_hp_bar_image.set_pixel(tx, y, prev.darkened(0.32))

	# 3. 将成品雕纹古铜菱形端饰血条外框 Alpha 叠加至顶层
	if _hp_frame_img_cache != null:
		_hp_bar_image.blend_rect(_hp_frame_img_cache, Rect2i(0, 0, HP_BAR_TEX_W, HP_BAR_TEX_H), Vector2i.ZERO)

	_hp_bar_texture.update(_hp_bar_image)

func _refresh_element_mark_visual(pop_in: bool = false) -> void:
	if not is_instance_valid(_mark_anchor) or not is_instance_valid(_mark_seal_sprite):
		return
	if state == State.DEAD:
		_cancel_dual_mark_merge()
		_mark_anchor.visible = false
		return
	if _resonance_merge_active:
		# 双印合体演出期间由合体动画接管头顶显示，0.28s 后再平滑浮现灰色「免」印
		_mark_anchor.visible = false
		return
	_ensure_overhead_art_assets()

	if resonance_immunity_timer > 0.0:
		_mark_anchor.visible = true
		if not is_instance_valid(_mark_pop_tween) or not _mark_pop_tween.is_running():
			_mark_anchor.scale = Vector3.ONE * 0.94
		_mark_seal_sprite.texture = _seal_tex_immune
		_mark_seal_sprite.modulate = Color(0.86, 0.88, 0.91, 0.92)
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = true
			_mark_char_label.text = "免"
			_mark_char_label.font_size = 64
			_mark_char_label.position = Vector3(0.0, 0.045, 0.0)
			_mark_char_label.modulate = Color(0.82, 0.85, 0.88, 0.94)
		if is_instance_valid(_immunity_cd_label):
			_immunity_cd_label.visible = true
			_immunity_cd_label.text = "%.1fs" % maxf(0.1, resonance_immunity_timer)
		return

	if is_instance_valid(_immunity_cd_label):
		_immunity_cd_label.visible = false
	_mark_seal_sprite.modulate = Color.WHITE

	if active_element_mark == &"fire":
		_mark_anchor.visible = true
		_mark_seal_sprite.texture = _seal_tex_fire
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = true
			_mark_char_label.text = "火"
			_mark_char_label.font_size = 76
			_mark_char_label.position = Vector3(0.0, 0.01, 0.0)
			_mark_char_label.modulate = MARK_FIRE_CHAR_COLOR
		if pop_in:
			_play_mark_pop()
	elif active_element_mark == &"lightning":
		_mark_anchor.visible = true
		_mark_seal_sprite.texture = _seal_tex_lightning
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = true
			_mark_char_label.text = "雷"
			_mark_char_label.font_size = 76
			_mark_char_label.position = Vector3(0.0, 0.01, 0.0)
			_mark_char_label.modulate = MARK_LIGHTNING_CHAR_COLOR
		if pop_in:
			_play_mark_pop()
	elif active_element_mark == &"ice":
		_mark_anchor.visible = true
		_mark_seal_sprite.texture = _seal_tex_ice
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = true
			_mark_char_label.text = "冰"
			_mark_char_label.font_size = 76
			_mark_char_label.position = Vector3(0.0, 0.01, 0.0)
			_mark_char_label.modulate = MARK_ICE_CHAR_COLOR
		if pop_in:
			_play_mark_pop()
	elif active_element_mark == &"ink":
		_mark_anchor.visible = true
		_mark_seal_sprite.texture = _seal_tex_ink
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = true
			_mark_char_label.text = "墨"
			_mark_char_label.font_size = 76
			_mark_char_label.position = Vector3(0.0, 0.01, 0.0)
			_mark_char_label.modulate = MARK_INK_CHAR_COLOR
		if pop_in:
			_play_mark_pop()
	else:
		_mark_anchor.visible = false
		_mark_anchor.scale = Vector3.ONE
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = false

func _play_mark_pop() -> void:
	if not is_instance_valid(_mark_anchor):
		return
	if is_instance_valid(_mark_pop_tween):
		_mark_pop_tween.kill()
	_mark_anchor.scale = Vector3.ONE * 0.52
	_mark_pop_tween = create_tween()
	_mark_pop_tween.tween_property(_mark_anchor, "scale", Vector3.ONE * 1.16, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_mark_pop_tween.tween_property(_mark_anchor, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _cancel_dual_mark_merge() -> void:
	_resonance_merge_active = false
	if is_instance_valid(_resonance_merge_tween):
		_resonance_merge_tween.kill()
	_resonance_merge_tween = null
	if is_instance_valid(_resonance_merge_root):
		_resonance_merge_root.queue_free()
	_resonance_merge_root = null

func _create_temp_seal_unit(element_type: StringName) -> Dictionary:
	_ensure_overhead_art_assets()
	var seal_font: Font = _get_overhead_font(CALLIGRAPHY_FONT_PATH, true)
	var holder: Node3D = Node3D.new()
	var sprite: Sprite3D = Sprite3D.new()
	var seal_tex: Texture2D = _seal_tex_lightning
	var seal_char: String = "雷"
	var char_col: Color = MARK_LIGHTNING_CHAR_COLOR
	match element_type:
		&"fire":
			seal_tex = _seal_tex_fire
			seal_char = "火"
			char_col = MARK_FIRE_CHAR_COLOR
		&"lightning":
			seal_tex = _seal_tex_lightning
			seal_char = "雷"
			char_col = MARK_LIGHTNING_CHAR_COLOR
		&"ice":
			seal_tex = _seal_tex_ice
			seal_char = "冰"
			char_col = MARK_ICE_CHAR_COLOR
		&"ink":
			seal_tex = _seal_tex_ink
			seal_char = "墨"
			char_col = MARK_INK_CHAR_COLOR
	sprite.texture = seal_tex
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.pixel_size = 0.0024
	sprite.render_priority = 17
	holder.add_child(sprite)

	var lbl: Label3D = Label3D.new()
	lbl.text = seal_char
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.shaded = false
	lbl.no_depth_test = true
	lbl.pixel_size = 0.0030
	if seal_font != null:
		lbl.font = seal_font
	lbl.font_size = 76
	lbl.outline_size = 16
	lbl.outline_modulate = Color(0.032, 0.038, 0.050, 0.98)
	lbl.modulate = char_col
	lbl.position = Vector3(0.0, 0.01, 0.0)
	lbl.render_priority = 18
	holder.add_child(lbl)
	return {"node": holder, "sprite": sprite, "label": lbl}

func _get_camera_horizontal_right() -> Vector3:
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null:
		var r: Vector3 = cam.global_basis.x
		r.y = 0.0
		if r.length_squared() > 0.0001:
			return r.normalized()
	return Vector3.RIGHT

func _spawn_overhead_merge_burst_fx(world_pos: Vector3) -> void:
	var host: Node = get_parent()
	if not is_instance_valid(host) and get_tree() != null:
		host = get_tree().current_scene
	if not is_instance_valid(host):
		return
	# 白光替换制：彻底移除头顶无属性白金圆环与白光十字星芒，仅保留克制的橙红炽火 + 自然蓝白细碎火星
	if _merge_spark_procs.is_empty():
		var spark_colors: Array[Color] = [
			Color(1.0, 0.384, 0.063, 0.95),
			Color(0.341, 0.769, 1.0, 0.95),
		]
		for c_idx: int in range(2):
			var proc: ParticleProcessMaterial = ParticleProcessMaterial.new()
			proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
			proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			proc.emission_sphere_radius = 0.08
			proc.direction = Vector3.UP
			proc.spread = 180.0
			proc.initial_velocity_min = 1.5
			proc.initial_velocity_max = 3.2
			proc.gravity = Vector3.ZERO
			proc.damping_min = 8.5
			proc.damping_max = 12.5
			proc.color = spark_colors[c_idx]
			_merge_spark_procs.append(proc)

			var smesh: BoxMesh = BoxMesh.new()
			smesh.size = Vector3(0.010, 0.056, 0.010)
			var smat: StandardMaterial3D = StandardMaterial3D.new()
			smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			smat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			smat.albedo_color = spark_colors[c_idx]
			smat.emission_enabled = true
			smat.emission = spark_colors[c_idx]
			smat.emission_energy_multiplier = 1.45
			smesh.material = smat
			_merge_spark_meshes.append(smesh)
	for s_idx: int in range(2):
		var sparks: GPUParticles3D = GPUParticles3D.new()
		sparks.emitting = false
		sparks.amount = 6
		sparks.lifetime = 0.18
		sparks.one_shot = true
		sparks.explosiveness = 0.98
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sparks.process_material = _merge_spark_procs[s_idx]
		sparks.draw_pass_1 = _merge_spark_meshes[s_idx]
		sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		host.add_child(sparks)
		sparks.global_position = world_pos
		sparks.reset_physics_interpolation()
		sparks.restart()
		sparks.emitting = true
		var clean_tw: Tween = sparks.create_tween()
		clean_tw.set_ignore_time_scale(true)
		clean_tw.tween_interval(0.24)
		clean_tw.tween_callback(sparks.queue_free)

## 头顶「双印合体炸裂」三拍同步演出（ignore_time_scale，不受 90ms 顿帧卡死）：
## - 第 1 拍（0.00s~0.08s）：旧印 A 与新触发印 B 对称错开 ±0.32m 后强加速弧线猛撞重合，瞬间放大至 1.28 并泛白金核心
## - 第 2 拍（0.08s）：与 3D 爆雷共鸣同一帧炸开白金扩散环 + 橙红/蓝白碎星火花后消散
## - 第 3 拍（0.28s 后）：平滑浮现低调灰色 2.5s 共鸣免疫石印（「免」）
func _play_dual_mark_merge_sequence(mark_a: StringName, mark_b: StringName) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(_mark_anchor):
		_refresh_element_mark_visual(false)
		return
	_cancel_dual_mark_merge()
	_resonance_merge_active = true
	_mark_anchor.visible = false

	var merge_root: Node3D = Node3D.new()
	merge_root.name = "DualMarkMergeFx"
	merge_root.position = _mark_anchor.position
	add_child(merge_root)
	_resonance_merge_root = merge_root

	var unit_a: Dictionary = _create_temp_seal_unit(mark_a)
	var unit_b: Dictionary = _create_temp_seal_unit(mark_b)
	var node_a: Node3D = unit_a["node"] as Node3D
	var node_b: Node3D = unit_b["node"] as Node3D
	var spr_a: Sprite3D = unit_a["sprite"] as Sprite3D
	var spr_b: Sprite3D = unit_b["sprite"] as Sprite3D
	var lbl_a: Label3D = unit_a["label"] as Label3D
	var lbl_b: Label3D = unit_b["label"] as Label3D
	merge_root.add_child(node_a)
	merge_root.add_child(node_b)

	var base_lbl_a: Color = lbl_a.modulate
	var base_lbl_b: Color = lbl_b.modulate
	var white_gold: Color = Color(1.0, 0.97, 0.84, 1.0)

	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	_resonance_merge_tween = tw

	# 第 1 拍（0.00s ~ 0.08s）：先左右错开至 ±0.32m，再强加速弧线猛撞正中心重合
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(merge_root):
			return
		var cam_right: Vector3 = _get_camera_horizontal_right()
		var local_right: Vector3 = global_basis.inverse() * cam_right
		local_right.y = 0.0
		local_right = local_right.normalized() if local_right.length_squared() > 0.0001 else Vector3.RIGHT
		var sep: float
		var arc_y: float
		var scl: float
		var flash_w: float = 0.0
		if t < 0.026:
			# 0.000s ~ 0.026s 迅速左右对称错开至 ±0.32m
			var u_split: float = clampf(t / 0.026, 0.0, 1.0)
			var ease_split: float = 1.0 - pow(1.0 - u_split, 2.2)
			sep = lerpf(0.06, MARK_MERGE_SPLIT_OFFSET, ease_split)
			arc_y = sin(u_split * PI * 0.5) * 0.065
			scl = lerpf(0.92, 1.04, ease_split)
		else:
			# 0.026s ~ 0.080s 强加速弧线猛撞正中心重合，撞击瞬间放大至 1.28 并泛白金核心
			var u_slam: float = clampf((t - 0.026) / maxf(MARK_MERGE_IMPACT_TIME - 0.026, 0.01), 0.0, 1.0)
			var accel: float = pow(u_slam, 2.55)
			sep = lerpf(MARK_MERGE_SPLIT_OFFSET, 0.0, accel)
			arc_y = sin((1.0 - u_slam) * PI) * 0.075
			scl = lerpf(1.02, 1.28, pow(u_slam, 2.2))
			flash_w = smoothstep(0.68, 1.0, u_slam)
		node_a.position = -local_right * sep + Vector3.UP * arc_y
		node_b.position = local_right * sep + Vector3.UP * arc_y
		node_a.scale = Vector3.ONE * scl
		node_b.scale = Vector3.ONE * scl
		spr_a.modulate = Color.WHITE.lerp(white_gold * 1.55, flash_w)
		spr_b.modulate = Color.WHITE.lerp(white_gold * 1.55, flash_w)
		lbl_a.modulate = base_lbl_a.lerp(white_gold, flash_w)
		lbl_b.modulate = base_lbl_b.lerp(white_gold, flash_w)
	, 0.0, MARK_MERGE_IMPACT_TIME, MARK_MERGE_IMPACT_TIME)

	# 第 2 拍（0.08s 同一帧同步爆裂）：炸开白金扩散环 + 橙红蓝白碎星火花，合体双印立刻消散
	tw.tween_callback(func() -> void:
		if not is_instance_valid(self) or state == State.DEAD:
			return
		var burst_world: Vector3 = global_position + _mark_anchor.position
		_spawn_overhead_merge_burst_fx(burst_world)
		if is_instance_valid(merge_root):
			merge_root.visible = false
	)

	# 第 3 拍（0.28s 后）：平滑浮现低调灰色 2.5s 共鸣免疫石印（「免」）
	tw.tween_interval(maxf(0.05, MARK_IMMUNITY_REVEAL_DELAY - MARK_MERGE_IMPACT_TIME))
	tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		if is_instance_valid(_resonance_merge_root):
			_resonance_merge_root.queue_free()
		_resonance_merge_root = null
		_resonance_merge_active = false
		_resonance_merge_tween = null
		if state == State.DEAD:
			return
		_refresh_element_mark_visual(false)
		if is_instance_valid(_mark_anchor) and _mark_anchor.visible:
			if is_instance_valid(_mark_pop_tween):
				_mark_pop_tween.kill()
			_mark_anchor.scale = Vector3.ONE * 0.68
			if is_instance_valid(_mark_seal_sprite):
				_mark_seal_sprite.modulate.a = 0.0
			if is_instance_valid(_mark_char_label):
				_mark_char_label.modulate.a = 0.0
			_mark_pop_tween = create_tween().set_parallel()
			_mark_pop_tween.set_ignore_time_scale(true)
			_mark_pop_tween.tween_property(_mark_anchor, "scale", Vector3.ONE * 0.94, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			if is_instance_valid(_mark_seal_sprite):
				_mark_pop_tween.tween_property(_mark_seal_sprite, "modulate:a", 0.92, 0.14).set_ease(Tween.EASE_OUT)
			if is_instance_valid(_mark_char_label):
				_mark_pop_tween.tween_property(_mark_char_label, "modulate:a", 0.94, 0.14).set_ease(Tween.EASE_OUT)
	)

static func _is_resonance_element(element_type: StringName) -> bool:
	return element_type == &"fire" or element_type == &"lightning" or element_type == &"ice" or element_type == &"ink"

static func _resolve_resonance_combo(mark_a: StringName, mark_b: StringName) -> StringName:
	if (mark_a == &"fire" and mark_b == &"lightning") or (mark_a == &"lightning" and mark_b == &"fire"):
		return &"fire_lightning"
	if (mark_a == &"fire" and mark_b == &"ice") or (mark_a == &"ice" and mark_b == &"fire"):
		return &"fire_ice"
	if (mark_a == &"lightning" and mark_b == &"ice") or (mark_a == &"ice" and mark_b == &"lightning"):
		return &"lightning_ice"
	if (mark_a == &"ink" and mark_b == &"ice") or (mark_a == &"ice" and mark_b == &"ink"):
		return &"ink_ice"
	if (mark_a == &"fire" and mark_b == &"ink") or (mark_a == &"ink" and mark_b == &"fire"):
		return &"fire_ink"
	if (mark_a == &"lightning" and mark_b == &"ink") or (mark_a == &"ink" and mark_b == &"lightning"):
		return &"lightning_ink"
	return &""

## 元素命中结算：
## - 共鸣免疫期内（2.5s）无法挂新标记也无法触发共鸣
## - 无标记时挂载新属性并绑定 source_cast_id
## - 同属性再次命中仅维持原印记、不触发共鸣
## - 已注册双向组合（火+雷、冰+火、冰+雷、冰+玄墨）命中启动头顶双印合体演出、挂上 2.5s 共鸣免疫 CD，并返回 triggered_resonance = true
func apply_element_hit(element_type: StringName, source_cast_id: int) -> Dictionary:
	if state == State.DEAD or finished_round:
		return {"triggered_resonance": false, "combo_key": &""}
	if not _is_resonance_element(element_type):
		return {"triggered_resonance": false, "combo_key": &""}
	if resonance_immunity_timer > 0.0:
		return {"triggered_resonance": false, "combo_key": &""}
	if active_element_mark == &"":
		active_element_mark = element_type
		mark_source_cast_id = source_cast_id
		_mark_pulse_time = 0.0
		_refresh_element_mark_visual(true)
		return {"triggered_resonance": false, "combo_key": &""}
	if active_element_mark == element_type:
		return {"triggered_resonance": false, "combo_key": &""}
	var combo_key: StringName = _resolve_resonance_combo(active_element_mark, element_type)
	if combo_key != &"":
		var prev_mark: StringName = active_element_mark
		active_element_mark = &""
		mark_source_cast_id = 0
		resonance_immunity_timer = RESONANCE_IMMUNITY_DURATION
		_play_dual_mark_merge_sequence(prev_mark, element_type)
		return {"triggered_resonance": true, "combo_key": combo_key}
	return {"triggered_resonance": false, "combo_key": &""}

func _refresh_posture_bar() -> void:
	if not has_posture_system():
		return
	if not is_instance_valid(_posture_bar_root):
		return
	if state == State.DEAD:
		_posture_bar_root.visible = false
		return
	_posture_bar_root.visible = true
	var ratio: float = clampf(current_posture / maxf(max_posture, 1.0), 0.0, 1.0)
	if is_instance_valid(_posture_fill_sprite):
		_posture_fill_sprite.visible = ratio > 0.002
		var rw: float = maxf(1.0, float(_posture_fill_tex_w) * ratio)
		_posture_fill_sprite.region_rect = Rect2(0.0, 0.0, rw, float(_posture_fill_tex_h))
		_posture_fill_sprite.modulate = Color(0.86, 0.28, 0.24, 0.92) if state == State.WEAKENED else POSTURE_FILL_COLOR

func _refresh_weakened_icon() -> void:
	if not is_instance_valid(_weakened_icon_sprite):
		return
	if state == State.WEAKENED and health > 0.0:
		_weakened_icon_sprite.visible = true
		if weakened_timer <= weakened_blink_threshold:
			var blink: float = 0.5 + 0.5 * sin(_weakened_time_accum * 22.0)
			_weakened_icon_sprite.modulate = Color(1.0, 0.85, 0.80, lerpf(0.22, 1.0, blink))
		else:
			var pulse: float = 0.94 + 0.06 * sin(_weakened_time_accum * 6.0)
			_weakened_icon_sprite.modulate = Color(1.0, 1.0, 1.0, pulse)
	else:
		_weakened_icon_sprite.visible = false

func _set_hit_flash(col: Color, strength: float, duration: float) -> void:
	flash_duration = maxf(duration, 0.05)
	flash_timer = maxf(flash_timer, flash_duration)
	if enemy_role != EnemyRole.MELEE_MOB or state == State.WEAKENED:
		if _role_overlay_mat != null:
			_role_overlay_mat.set_shader_parameter("hit_flash_color", col)
			_role_overlay_mat.set_shader_parameter("hit_flash_strength", clampf(strength, 0.0, 1.5))
	else:
		flash_material.set_shader_parameter("flash_color", col)
		flash_material.set_shader_parameter("strength", clampf(strength, 0.0, 1.5))
		for mesh: Node in meshes:
			if mesh is GeometryInstance3D:
				(mesh as GeometryInstance3D).material_overlay = flash_material

func _spawn_armored_clank_sparks() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _armored_spark_proc == null:
		_armored_spark_proc = ParticleProcessMaterial.new()
		_armored_spark_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
		_armored_spark_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		_armored_spark_proc.emission_sphere_radius = 0.16
		_armored_spark_proc.direction = Vector3.UP
		_armored_spark_proc.spread = 165.0
		_armored_spark_proc.initial_velocity_min = 2.4
		_armored_spark_proc.initial_velocity_max = 5.0
		_armored_spark_proc.gravity = Vector3(0.0, -10.0, 0.0)
		_armored_spark_proc.color = Color(0.84, 0.72, 0.48, 0.95)
		_armored_spark_mesh = BoxMesh.new()
		_armored_spark_mesh.size = Vector3(0.016, 0.085, 0.016)
		var smat: StandardMaterial3D = StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.albedo_color = Color(0.88, 0.74, 0.46, 0.95)
		smat.emission_enabled = true
		smat.emission = Color(0.95, 0.78, 0.44, 1.0)
		smat.emission_energy_multiplier = 1.65
		_armored_spark_mesh.material = smat
	var host: Node = get_parent()
	if not is_instance_valid(host):
		return
	var sparks: GPUParticles3D = GPUParticles3D.new()
	sparks.emitting = false
	sparks.amount = 10
	sparks.lifetime = 0.22
	sparks.one_shot = true
	sparks.explosiveness = 0.98
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.process_material = _armored_spark_proc
	sparks.draw_pass_1 = _armored_spark_mesh
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	host.add_child(sparks)
	sparks.global_position = global_position + Vector3.UP * (1.1 * scale.y)
	sparks.restart()
	sparks.emitting = true
	var tw: Tween = sparks.create_tween()
	tw.tween_interval(0.28)
	tw.tween_callback(sparks.queue_free)

func _spawn_posture_shatter_vfx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _shatter_ink_proc == null:
		_shatter_ink_proc = ParticleProcessMaterial.new()
		_shatter_ink_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
		_shatter_ink_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		_shatter_ink_proc.emission_sphere_radius = 0.42
		_shatter_ink_proc.direction = Vector3.UP
		_shatter_ink_proc.spread = 180.0
		_shatter_ink_proc.initial_velocity_min = 3.6
		_shatter_ink_proc.initial_velocity_max = 7.4
		_shatter_ink_proc.gravity = Vector3(0.0, -5.0, 0.0)
		_shatter_ink_proc.damping_min = 4.5
		_shatter_ink_proc.damping_max = 7.5
		_shatter_ink_proc.color = Color(0.92, 0.90, 0.86, 0.95)
		_shatter_ink_mesh = BoxMesh.new()
		_shatter_ink_mesh.size = Vector3(0.024, 0.145, 0.024)
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.10, 0.09, 0.11, 0.94)
		m.emission_enabled = true
		m.emission = Color(0.88, 0.82, 0.72, 1.0)
		m.emission_energy_multiplier = 0.85
		_shatter_ink_mesh.material = m
	var host: Node = get_parent()
	if not is_instance_valid(host):
		return
	var burst: GPUParticles3D = GPUParticles3D.new()
	burst.emitting = false
	burst.amount = 28
	burst.lifetime = 0.48
	burst.one_shot = true
	burst.explosiveness = 0.96
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst.process_material = _shatter_ink_proc
	burst.draw_pass_1 = _shatter_ink_mesh
	burst.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	host.add_child(burst)
	burst.global_position = global_position + Vector3.UP * (1.15 * scale.y)
	burst.restart()
	burst.emitting = true
	var tw: Tween = burst.create_tween()
	tw.tween_interval(0.55)
	tw.tween_callback(burst.queue_free)

func _spawn_recovery_wave_vfx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host: Node = get_parent()
	if not is_instance_valid(host):
		return
	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.45
	torus.outer_radius = 0.56
	torus.rings = 24
	torus.ring_segments = 8
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.88, 0.78, 0.56, 0.78)
	torus.material = mat
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(ring)
	ring.global_position = global_position + Vector3.UP * 0.14
	ring.scale = Vector3.ONE * 0.6
	var tw: Tween = ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 4.2, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.34).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ring.queue_free)

## 玩家普攻 / 主动技能命中时触发的差异化架势削减与霸体/虚弱受击反馈
func on_player_attack_hit(is_skill: bool, _skill_id: StringName = &"") -> void:
	if state == State.DEAD or finished_round:
		return
	if is_armored():
		var chip_ratio: float = posture_chip_skill_ratio if is_skill else posture_chip_light_ratio
		apply_posture_damage_from_source(max_posture * chip_ratio, &"skill" if is_skill else &"light")
		if state != State.WEAKENED:
			CombatSFXScript.play(self, &"sfx_deflect_gold", 0.58, -6.8, 0.03)
			_spawn_armored_clank_sparks()
	elif state == State.WEAKENED and is_skill:
		# 虚弱态受到主动技能命中时给出清晰受击抽搐打断反馈（不解除虚弱、不打飞）
		hit_shake_timer = maxf(hit_shake_timer, 0.18)
		if clips.has_animation(HURT):
			play(HURT, 1.15)

func apply_posture_damage(amount: float) -> void:
	apply_posture_damage_from_source(amount, &"generic")

func apply_posture_damage_from_source(amount: float, source: StringName = &"generic") -> void:
	if not is_armored():
		return
	var actual: float = amount
	match source:
		&"parry":
			var ratio: float = posture_parry_boss_ratio if enemy_role == EnemyRole.BOSS else posture_parry_elite_ratio
			actual = max_posture * ratio
		&"counter":
			actual = max_posture * posture_counter_ratio
		&"light", &"skill":
			actual = amount
		_:
			actual = amount
	if actual <= 0.0:
		return
	current_posture = maxf(0.0, current_posture - actual)
	_refresh_posture_bar()
	if current_posture <= 0.0:
		_enter_weakened_state()

func _enter_weakened_state() -> void:
	if state == State.DEAD or state == State.WEAKENED:
		return
	tell.hide()
	_clear_boss_warn_ring()
	strike_pending = false
	_attack_is_unparryable = false
	_attack_is_boss_slam = false
	state = State.WEAKENED
	weakened_timer = weakened_duration
	_weakened_time_accum = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	knockback_velocity = Vector3.ZERO
	_apply_role_visual_state()
	_refresh_posture_bar()
	_refresh_weakened_icon()
	if is_instance_valid(_weakened_icon_sprite):
		_weakened_icon_sprite.scale = Vector3.ONE * 0.45
		var pop_tw: Tween = create_tween()
		pop_tw.tween_property(_weakened_icon_sprite, "scale", Vector3.ONE * 1.18, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pop_tw.tween_property(_weakened_icon_sprite, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if clips.has_animation(HURT_HEAVY):
		play(HURT_HEAVY, 0.72)
	else:
		play(HURT, 0.72)
	_spawn_posture_shatter_vfx()
	CombatSFXScript.play(self, &"sfx_res_ice_ink_shatter", 0.92, -3.5, 0.02)
	CombatSFXScript.play(self, &"sfx_deflect_gold", 0.74, -4.5, 0.02)
	posture_broken.emit()

func _recover_from_weakened_state() -> void:
	if state != State.WEAKENED:
		return
	current_posture = max_posture
	weakened_timer = 0.0
	state = State.IDLE
	cooldown = 0.85
	_apply_role_visual_state()
	_refresh_posture_bar()
	_refresh_weakened_icon()
	_spawn_recovery_wave_vfx()
	CombatSFXScript.play(self, &"sfx_elem_ink_cast", 0.86, -5.8, 0.03)
	play(IDLE)
	weakened_recovered.emit()

func _clear_boss_warn_ring() -> void:
	if is_instance_valid(_boss_warn_ring):
		_boss_warn_ring.queue_free()
	_boss_warn_ring = null
	_boss_warn_ring_mat = null

func _spawn_boss_slam_ring() -> void:
	_clear_boss_warn_ring()
	if DisplayServer.get_name() == "headless":
		return
	_ensure_overhead_art_assets()
	_boss_warn_ring_mat = ShaderMaterial.new()
	_boss_warn_ring_mat.shader = ARROW_RING_SHADER
	if _arrow_ring_tex_cache != null:
		_boss_warn_ring_mat.set_shader_parameter("ring_tex", _arrow_ring_tex_cache)
	_boss_warn_ring_mat.set_shader_parameter("progress", 0.0)
	_boss_warn_ring_mat.set_shader_parameter("fade_alpha", 1.0)
	_boss_warn_ring_mat.set_shader_parameter("tint_color", Color(1.0, 0.16, 0.10, 1.0))
	_boss_warn_ring_mat.set_shader_parameter("hdr_boost", 1.75)

	var quad: QuadMesh = QuadMesh.new()
	var local_d: float = (boss_unparryable_slam_radius * 2.0) / maxf(scale.x, 0.1)
	quad.size = Vector2(local_d, local_d)
	quad.orientation = PlaneMesh.FACE_Y
	_boss_warn_ring = MeshInstance3D.new()
	_boss_warn_ring.name = "BossUnparryableWarnRing"
	_boss_warn_ring.mesh = quad
	_boss_warn_ring.material_override = _boss_warn_ring_mat
	_boss_warn_ring.position = Vector3(0.0, 0.05 / maxf(scale.y, 0.1), 0.0)
	_boss_warn_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_boss_warn_ring)

## 寒雷碎甲状态：施加持续碎甲易伤，敌身挂极克制冷白/电蓝细碎冰电微粒环绕（无飘字）
func apply_armor_shatter(duration: float = 5.5, mult: float = 1.25) -> void:
	if state == State.DEAD or finished_round:
		return
	armor_shatter_timer = maxf(armor_shatter_timer, duration)
	armor_shatter_damage_mult = maxf(1.0, mult)
	if DisplayServer.get_name() != "headless" and not is_instance_valid(_armor_shatter_vfx):
		_armor_shatter_vfx = VFXFactoryScript.create_armor_shatter_status_vfx()
		add_child(_armor_shatter_vfx)

## 寒江雪状态：立刻施加短促凝墨冻滞 + 持续强力迟缓，敌身挂极克制淡墨冷霜微粒（无飘字）
func apply_ink_frost_bind(freeze_sec: float = 0.35, slow_duration: float = 3.2, slow_scale: float = 0.45) -> void:
	if state == State.DEAD or finished_round:
		return
	if not is_armored():
		tell.hide()
		_clear_boss_warn_ring()
		strike_pending = false
		hitstop_timer = maxf(hitstop_timer, freeze_sec)
	frost_slow_timer = maxf(frost_slow_timer, slow_duration)
	frost_slow_scale = clampf(slow_scale, 0.25, 0.85)
	_set_hit_flash(Color(0.82, 0.91, 0.96), 0.95, maxf(0.18, freeze_sec * 0.55))
	if DisplayServer.get_name() != "headless" and not is_instance_valid(_ink_frost_slow_vfx):
		_ink_frost_slow_vfx = VFXFactoryScript.create_ink_frost_slow_status_vfx()
		add_child(_ink_frost_slow_vfx)

## 焚墨爆「焚烬灼烧」状态：4.0s 持续掉血，周身飘起极克制的暗黑焦灰片 + 微小亮橙火星（无飘字）
func apply_burn_ink_dot(duration: float = 4.0, dps: float = 30.0) -> void:
	if state == State.DEAD or finished_round:
		return
	burn_ink_timer = maxf(burn_ink_timer, duration)
	burn_ink_dps = maxf(burn_ink_dps, dps)
	if DisplayServer.get_name() != "headless" and not is_instance_valid(_burn_ink_vfx):
		_burn_ink_vfx = VFXFactoryScript.create_burn_ink_status_vfx()
		add_child(_burn_ink_vfx)

func _compute_damage_multiplier() -> float:
	var mult: float = 1.0
	if armor_shatter_timer > 0.0:
		mult *= armor_shatter_damage_mult
	if is_armored():
		mult *= armored_damage_taken_mult
	elif state == State.WEAKENED:
		mult *= weakened_damage_taken_mult
	return mult

func _apply_burn_dot_tick(tick_damage: float) -> void:
	if state == State.DEAD or finished_round or tick_damage <= 0.0:
		return
	var final_damage: float = tick_damage * _compute_damage_multiplier()
	health = maxf(0.0, health - final_damage)
	_hp_trail_hold_timer = maxf(_hp_trail_hold_timer, 0.16)
	if flash_timer <= 0.0:
		_set_hit_flash(Color(1.0, 0.42, 0.10), 0.42, 0.08)
	if health == 0.0:
		_handle_death()
	_refresh_overhead_hp_bar()
	health_changed.emit()

func _handle_death() -> void:
	state = State.DEAD
	collision_layer = 0
	velocity = Vector3.ZERO
	_elec_stun_shake_timer = 0.0
	_clear_boss_warn_ring()
	tell.hide()
	strike_pending = false
	if is_instance_valid(_recoil_tilt_tween):
		_recoil_tilt_tween.kill()
		_recoil_tilt_tween = null
	rig.rotation.x = _rig_base_rot_x
	active_element_mark = &""
	mark_source_cast_id = 0
	resonance_immunity_timer = 0.0
	_clear_resonance_status_effects()
	_refresh_element_mark_visual(false)
	_refresh_posture_bar()
	_refresh_weakened_icon()
	play(DEATH)
	defeated.emit()

func _clear_resonance_status_effects() -> void:
	armor_shatter_timer = 0.0
	frost_slow_timer = 0.0
	burn_ink_timer = 0.0
	burn_ink_tick_accum = 0.0
	if is_instance_valid(_armor_shatter_vfx):
		_armor_shatter_vfx.queue_free()
	_armor_shatter_vfx = null
	if is_instance_valid(_ink_frost_slow_vfx):
		_ink_frost_slow_vfx.queue_free()
	_ink_frost_slow_vfx = null
	if is_instance_valid(_burn_ink_vfx):
		_burn_ink_vfx.queue_free()
	_burn_ink_vfx = null
	if is_instance_valid(clips) and hitstop_timer <= 0.0:
		clips.speed_scale = 1.0

func clear_element_mark_by_source(source_cast_id: int) -> void:
	if source_cast_id <= 0 or active_element_mark == &"":
		return
	if mark_source_cast_id == source_cast_id:
		active_element_mark = &""
		mark_source_cast_id = 0
		_refresh_element_mark_visual(false)

func play(clip: StringName, rate := 1.0) -> void:
	if not clips.has_animation(clip):
		return
	if clips.current_animation == clip:
		clips.stop(true)
	clips.play(clip, 0.10, rate)

func _physics_process(delta: float) -> void:
	# 0.25s 受击暖白延迟血条残影更新
	if state != State.DEAD:
		var cur_ratio: float = clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
		if _hp_trail_ratio > cur_ratio:
			if _hp_trail_hold_timer > 0.0:
				_hp_trail_hold_timer = maxf(0.0, _hp_trail_hold_timer - delta)
			else:
				_hp_trail_ratio = move_toward(_hp_trail_ratio, cur_ratio, delta * HP_TRAIL_DECAY_SPEED)
				_refresh_overhead_hp_bar()

	if resonance_immunity_timer > 0.0:
		resonance_immunity_timer = maxf(0.0, resonance_immunity_timer - delta)
		_refresh_element_mark_visual(false)
	elif active_element_mark != &"" and state != State.DEAD and is_instance_valid(_mark_anchor):
		_mark_pulse_time += delta
		if not is_instance_valid(_mark_pop_tween) or not _mark_pop_tween.is_running():
			var pulse_s: float = 1.0 + 0.05 * sin(_mark_pulse_time * 7.5)
			_mark_anchor.scale = Vector3.ONE * pulse_s
	if armor_shatter_timer > 0.0:
		armor_shatter_timer = maxf(0.0, armor_shatter_timer - delta)
		if armor_shatter_timer <= 0.0 and is_instance_valid(_armor_shatter_vfx):
			_armor_shatter_vfx.queue_free()
			_armor_shatter_vfx = null
	if frost_slow_timer > 0.0:
		frost_slow_timer = maxf(0.0, frost_slow_timer - delta)
		if frost_slow_timer <= 0.0:
			if is_instance_valid(_ink_frost_slow_vfx):
				_ink_frost_slow_vfx.queue_free()
				_ink_frost_slow_vfx = null
			if hitstop_timer <= 0.0 and is_instance_valid(clips):
				clips.speed_scale = 1.0
	if burn_ink_timer > 0.0:
		if state == State.DEAD or finished_round:
			burn_ink_timer = 0.0
			burn_ink_tick_accum = 0.0
			if is_instance_valid(_burn_ink_vfx):
				_burn_ink_vfx.queue_free()
				_burn_ink_vfx = null
		else:
			burn_ink_timer = maxf(0.0, burn_ink_timer - delta)
			burn_ink_tick_accum += delta
			while burn_ink_tick_accum >= 0.5 and state != State.DEAD:
				burn_ink_tick_accum -= 0.5
				_apply_burn_dot_tick(burn_ink_dps * 0.5)
			if burn_ink_timer <= 0.0:
				burn_ink_tick_accum = 0.0
				if is_instance_valid(_burn_ink_vfx):
					_burn_ink_vfx.queue_free()
					_burn_ink_vfx = null
	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)
		var f_strength: float = clampf(flash_timer / maxf(flash_duration, 0.01), 0.0, 1.0)
		if enemy_role != EnemyRole.MELEE_MOB or state == State.WEAKENED:
			if _role_overlay_mat != null:
				_role_overlay_mat.set_shader_parameter("hit_flash_strength", f_strength if flash_timer > 0.0 else 0.0)
		else:
			flash_material.set_shader_parameter("strength", f_strength)
			if flash_timer <= 0.0:
				for mesh: Node in meshes:
					if mesh is GeometryInstance3D:
						(mesh as GeometryInstance3D).material_overlay = null
	if _elec_stun_shake_timer > 0.0:
		_elec_stun_shake_timer = maxf(0.0, _elec_stun_shake_timer - delta)
		_elec_stun_shake_phase += delta * 295.0
		var elec_amp: float = 0.044 * clampf(_elec_stun_shake_timer / 0.16, 0.25, 1.0)
		rig.position = rig_base_pos + Vector3(
			sin(_elec_stun_shake_phase) * elec_amp,
			cos(_elec_stun_shake_phase * 1.43) * (elec_amp * 0.32),
			cos(_elec_stun_shake_phase * 1.21) * elec_amp
		)
	elif hit_shake_timer > 0.0:
		hit_shake_timer = maxf(0.0, hit_shake_timer - delta)
		hit_shake_phase += delta * 185.0
		var amp := 0.068 * clampf(hit_shake_timer / 0.14, 0.0, 1.0)
		rig.position = rig_base_pos + Vector3(sin(hit_shake_phase) * amp, 0.0, cos(hit_shake_phase * 1.27) * amp)
	else:
		rig.position = rig_base_pos
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(0.0, hitstop_timer - delta)
		clips.speed_scale = 0.0
		if hitstop_timer <= 0.0:
			clips.speed_scale = frost_slow_scale if frost_slow_timer > 0.0 else 1.0
		return
	elif frost_slow_timer > 0.0 and is_instance_valid(clips):
		clips.speed_scale = frost_slow_scale
	if state == State.DEAD:
		return

	velocity.x = knockback_velocity.x
	velocity.z = knockback_velocity.z
	knockback_velocity = knockback_velocity.move_toward(Vector3.ZERO, delta * 14.0)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
	cooldown = maxf(0.0, cooldown - delta)
	timer = maxf(0.0, timer - delta)
	if enemy_role == EnemyRole.BOSS:
		_boss_unparryable_cd = maxf(0.0, _boss_unparryable_cd - delta)

	if state == State.WEAKENED:
		_weakened_time_accum += delta
		weakened_timer = maxf(0.0, weakened_timer - delta)
		_refresh_weakened_icon()
		# 低伏喘息姿态（动作播完后定格/慢呼吸，绝不追击也不反击）
		if not clips.is_playing() and clips.has_animation(WEAKENED_POSE_ANIM):
			play(WEAKENED_POSE_ANIM, 0.45)
		rig.rotation.x = lerpf(rig.rotation.x, _rig_base_rot_x + deg_to_rad(14.0) + sin(_weakened_time_accum * 4.2) * 0.035, minf(delta * 6.0, 1.0))
		if weakened_timer <= 0.0:
			rig.rotation.x = _rig_base_rot_x
			_recover_from_weakened_state()
		move_and_slide()
		return

	# 非虚弱态时恢复上半身自然俯仰（弓兵瞄准仰角除外）
	if enemy_role != EnemyRole.RANGED_ARCHER or _archer_phase == 0:
		if not is_instance_valid(_recoil_tilt_tween):
			rig.rotation.x = lerpf(rig.rotation.x, _rig_base_rot_x, minf(delta * 8.0, 1.0))

	if state == State.ATTACK:
		if _attack_is_unparryable and _attack_is_boss_slam and _boss_warn_ring_mat != null:
			var elapsed_atk: float = maxf(0.0, _attack_end_current - timer)
			_boss_warn_ring_mat.set_shader_parameter("progress", clampf(elapsed_atk / maxf(_attack_windup_current, 0.05), 0.0, 1.0))
		if strike_pending and timer <= _attack_end_current - _attack_windup_current:
			strike_pending = false
			tell.hide()
			_clear_boss_warn_ring()
			if _attack_is_unparryable:
				_resolve_boss_unparryable_attack()
			else:
				resolve_attack()
			_apply_role_visual_state()
		if timer <= 0.0:
			_attack_is_unparryable = false
			_attack_is_boss_slam = false
			state = State.IDLE
			_apply_role_visual_state()
			play(IDLE)
	elif state == State.HURT and timer <= 0.0:
		state = State.IDLE
		play(IDLE)
	elif (state == State.IDLE or state == State.CHASE) and is_instance_valid(target) and not finished_round:
		if enemy_role == EnemyRole.RANGED_ARCHER:
			_update_archer_ai(delta)
		else:
			track_target(delta)
	move_and_slide()

func _update_archer_ai(delta: float) -> void:
	var offset: Vector3 = target_offset()
	var distance: float = offset.length()
	if distance > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(offset.x, offset.z), minf(delta * 10.0, 1.0))
	if distance > archer_attack_range:
		_archer_phase = 0
		if clips.current_animation != IDLE:
			play(IDLE)
		return
	if _archer_phase == 0:
		if cooldown <= 0.0:
			_archer_phase = 1
			_archer_aim_timer = 0.58
			if clips.has_animation(RANGED_AIM_ANIM):
				play(RANGED_AIM_ANIM, 1.0)
			else:
				play(IDLE)
			CombatSFXScript.play(self, &"sfx_swing_sword_light", 1.48, -9.5, 0.03)
	elif _archer_phase == 1:
		_archer_aim_timer -= delta
		# 拉弓朝天蓄力：上半身微仰，视觉明确指向天空抛射
		rig.rotation.x = lerpf(rig.rotation.x, _rig_base_rot_x - deg_to_rad(22.0), minf(delta * 8.0, 1.0))
		if _archer_aim_timer <= 0.0:
			_archer_phase = 2
			_archer_aim_timer = 0.42
			if clips.has_animation(RANGED_SHOOT_ANIM):
				play(RANGED_SHOOT_ANIM, 1.15)
			_fire_archer_volley()
	elif _archer_phase == 2:
		_archer_aim_timer -= delta
		rig.rotation.x = lerpf(rig.rotation.x, _rig_base_rot_x, minf(delta * 8.0, 1.0))
		if _archer_aim_timer <= 0.0:
			_archer_phase = 0
			cooldown = archer_attack_interval
			play(IDLE)

func _fire_archer_volley() -> void:
	if not is_instance_valid(target) or finished_round:
		return
	var host: Node = get_parent()
	if not is_instance_valid(host):
		return
	# 锁定玩家当前落点（极微弱预判，绝不锁死跟踪，保证走位/闪避可躲开）
	var lead: Vector3 = Vector3(target.velocity.x, 0.0, target.velocity.z) * 0.14
	var target_pos: Vector3 = target.global_position + lead
	var world_3d: World3D = get_world_3d()
	if world_3d != null:
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(target_pos.x, target_pos.y + 4.0, target_pos.z),
			Vector3(target_pos.x, target_pos.y - 4.0, target_pos.z),
			1
		)
		var hit: Dictionary = world_3d.direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			target_pos.y = (hit["position"] as Vector3).y
	var launch_pos: Vector3 = global_position + Vector3.UP * (1.55 * scale.y) + global_basis.z * 0.45
	var strike: Node3D = ArrowRainStrikeScript.new() as Node3D
	strike.call(
		"configure",
		self,
		target,
		launch_pos,
		target_pos,
		archer_warning_duration,
		archer_impact_lead_time,
		archer_ring_radius,
		archer_damage,
		archer_volley_count
	)
	host.add_child(strike)
	CombatSFXScript.play(self, &"sfx_pierce_thrust", 1.38, -7.2, 0.04)

func target_offset() -> Vector3:
	var offset := target.global_position - global_position
	offset.y = 0
	return offset

func can_see_target() -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.9, target.global_position + Vector3.UP * 0.9, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _start_boss_unparryable_attack(distance: float) -> void:
	state = State.ATTACK
	_attack_is_unparryable = true
	_attack_is_boss_slam = (_boss_unparryable_toggle % 2 == 0) or distance > 2.8
	_boss_unparryable_toggle += 1
	_boss_unparryable_cd = boss_unparryable_cooldown
	_attack_windup_current = boss_unparryable_windup
	_attack_end_current = boss_unparryable_windup + 0.62
	timer = _attack_end_current
	cooldown = 2.15
	strike_pending = true
	_apply_role_visual_state()
	if _attack_is_boss_slam:
		_spawn_boss_slam_ring()
		var anim: StringName = HEAVY_SLAM_ANIM if clips.has_animation(HEAVY_SLAM_ANIM) else ATTACK
		play(anim, clips.get_animation(anim).length / _attack_end_current)
	else:
		tell.show()
		var anim: StringName = HEAVY_CLEAVE_ANIM if clips.has_animation(HEAVY_CLEAVE_ANIM) else ATTACK
		play(anim, clips.get_animation(anim).length / _attack_end_current)
	# 低沉危险红闪警报闷响
	CombatSFXScript.play(self, &"sfx_heavy_slam_impact", 0.56, -4.8, 0.02)

func _resolve_boss_unparryable_attack() -> void:
	if not is_instance_valid(target) or finished_round:
		return
	var offset: Vector3 = target_offset()
	var dist: float = offset.length()
	var height_diff: float = target.global_position.y - global_position.y
	var threatened: bool = false
	if height_diff <= 0.90:
		if _attack_is_boss_slam:
			threatened = dist <= boss_unparryable_slam_radius
			CombatSFXScript.play(self, &"sfx_heavy_slam_impact", 0.76, -3.5, 0.02)
		else:
			var reach_c: float = REACH * scale.x * 1.25
			threatened = dist <= reach_c and offset.normalized().dot(global_basis.z) >= 0.35 and can_see_target()
			CombatSFXScript.play(self, &"sfx_swing_zanbato_heavy", 0.72, -3.8, 0.02)
	else:
		CombatSFXScript.play(self, &"sfx_heavy_slam_impact" if _attack_is_boss_slam else &"sfx_swing_zanbato_heavy", 0.74, -3.8, 0.02)
	if threatened:
		var hit_dir: Vector3 = offset.normalized() if offset.length_squared() > 0.0001 else global_basis.z
		var clash_pt: Vector3 = target.global_position + Vector3.UP * 1.12 - hit_dir * minf(0.85, dist * 0.5)
		if target.has_method("receive_incoming_hit"):
			if bool(target.receive_incoming_hit(self, clash_pt, hit_dir, boss_unparryable_damage, false, true)):
				attack_resolved.emit(false, true)
				return
	var dodged: bool = target.dodging
	attack_resolved.emit(threatened and not dodged, dodged)

func track_target(delta: float) -> void:
	var offset := target_offset()
	var distance := offset.length()
	var visible := distance <= (awareness + 4.0 if engaged else awareness) and can_see_target()
	engaged = visible
	if not visible:
		if state != State.IDLE:
			state = State.IDLE
			play(IDLE)
		return
	if distance > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(offset.x, offset.z), minf(delta * 15.0, 1.0))
	var in_front := offset.normalized().dot(global_basis.z) > 0.8
	var atk_trigger_dist: float = 1.56 * maxf(1.0, scale.x * 0.88)
	if enemy_role == EnemyRole.BOSS and _boss_unparryable_cd <= 0.0 and cooldown <= 0.0 and distance <= boss_unparryable_slam_radius * 0.92 and in_front:
		_start_boss_unparryable_attack(distance)
		return
	if distance < atk_trigger_dist and in_front and cooldown <= 0.0:
		state = State.ATTACK
		_attack_is_unparryable = false
		_attack_is_boss_slam = false
		_attack_windup_current = WINDUP
		_attack_end_current = ATTACK_END
		timer = ATTACK_END
		cooldown = 1.55 if enemy_role == EnemyRole.MELEE_MOB else 1.42
		strike_pending = true
		tell.show()
		play(ATTACK, clips.get_animation(ATTACK).length / ATTACK_END)
	elif distance > atk_trigger_dist * 0.78:
		if state != State.CHASE:
			state = State.CHASE
			play(RUN)
		var eff_speed: float = speed * (frost_slow_scale if frost_slow_timer > 0.0 else 1.0)
		velocity = offset.normalized() * eff_speed + Vector3.UP * velocity.y
	elif state == State.CHASE:
		state = State.IDLE
		play(IDLE)

func resolve_attack() -> void:
	if not is_instance_valid(target) or finished_round:
		return
	var offset := target_offset()
	var height_diff: float = target.global_position.y - global_position.y
	var scaled_reach: float = REACH * maxf(1.0, scale.x * 0.92)
	var threatened := height_diff <= 0.90 and offset.length() <= scaled_reach and offset.normalized().dot(global_basis.z) >= 0.48
	threatened = threatened and can_see_target()
	if threatened:
		# 受击判定结算最前端拦截：在伤害真正结算的这一帧交由玩家 Hurtbox / Combat 判定弹反与无敌帧
		var hit_dir := offset.normalized() if offset.length_squared() > 0.0001 else global_basis.z
		var clash_pt := target.global_position + Vector3.UP * 1.12 - hit_dir * minf(0.82, offset.length() * 0.5)
		var combat := target.get_node_or_null("Combat")
		var was_deflect_window: bool = combat != null and combat.has_method("is_deflect_window_active") and bool(combat.is_deflect_window_active())
		var hit_dmg: float = 20.0
		if enemy_role == EnemyRole.ELITE:
			hit_dmg = 24.0
		elif enemy_role == EnemyRole.BOSS:
			hit_dmg = 28.0
		if target.has_method("receive_incoming_hit"):
			if bool(target.receive_incoming_hit(self, clash_pt, hit_dir, hit_dmg, false, false)):
				if not was_deflect_window:
					attack_resolved.emit(false, true)
				return
		elif combat != null and combat.has_method("try_intercept_incoming_hit"):
			if bool(combat.try_intercept_incoming_hit(self, clash_pt, hit_dir, hit_dmg, false, false)):
				if not was_deflect_window:
					attack_resolved.emit(false, true)
				return
	var dodged: bool = target.dodging
	attack_resolved.emit(threatened and not dodged, dodged)

func on_deflected(_defender: Node3D, _clash_point: Vector3) -> void:
	if state == State.DEAD or finished_round:
		return
	tell.hide()
	_clear_boss_warn_ring()
	strike_pending = false
	_attack_is_unparryable = false
	_attack_is_boss_slam = false
	if state == State.WEAKENED:
		return
	state = State.HURT
	timer = maxf(timer, 0.78)
	_apply_role_visual_state()
	play(HURT)

func apply_launch(upward_speed: float) -> void:
	if state == State.DEAD or finished_round or upward_speed <= 0.0:
		return
	if is_armored() or state == State.WEAKENED:
		return
	velocity.y = maxf(velocity.y, upward_speed)
	if is_on_floor():
		global_position.y += 0.06

func receive_hit(amount: float) -> void:
	if state == State.DEAD or finished_round:
		return
	var final_damage: float = amount * _compute_damage_multiplier()
	health = maxf(0.0, health - final_damage)
	_hp_trail_hold_timer = HP_TRAIL_HOLD_SEC
	var flash_col: Color = Color(0.74, 0.70, 0.62) if is_armored() else Color(1.0, 0.82, 0.56)
	_set_hit_flash(flash_col, 0.65 if is_armored() else 1.0, 0.12)
	if health == 0.0:
		_handle_death()
	elif is_armored():
		# 有架势霸体期间：绝不被常规攻击或技能打断当前动作
		pass
	elif state == State.WEAKENED:
		# 虚弱期间保持虚弱状态，由技能命中回调提供抽搐反馈，不提前结束虚弱
		pass
	else:
		tell.hide()
		strike_pending = false
		_archer_phase = 0
		state = State.HURT
		timer = 0.31
		play(HURT)
	_refresh_overhead_hp_bar()
	health_changed.emit()

func apply_stagger(duration: float) -> void:
	if is_armored() or state == State.WEAKENED:
		return
	if state == State.HURT:
		timer = maxf(timer, duration)

func apply_hit_reaction(impulse_dir: Vector3, knockback: float, hitstop_sec: float, tint: Color) -> void:
	if state == State.DEAD or finished_round:
		return
	if is_armored():
		hit_shake_timer = maxf(hit_shake_timer, 0.07)
		_set_hit_flash(Color(0.80, 0.74, 0.62), 0.55, 0.10)
		return
	hitstop_timer = maxf(hitstop_timer, hitstop_sec)
	hit_shake_timer = maxf(hit_shake_timer, hitstop_sec + 0.09)
	var flat := Vector3(impulse_dir.x, 0.0, impulse_dir.z)
	var eff_kb: float = minf(knockback, weakened_knockback_cap) if state == State.WEAKENED else knockback
	if not flat.is_zero_approx() and eff_kb > 0.0:
		knockback_velocity = flat.normalized() * eff_kb
	_set_hit_flash(tint.lerp(Color.WHITE, 0.35), 1.15, maxf(hitstop_sec + 0.09, 0.14))

## 第 1 拍先导引雷锁定触身受击反馈（0.10s ~ 0.30s）：电麻定身 + 高频微抖 + 冷白瞬闪，无缝衔接 0.30s 主雷砸地引爆
func apply_lightning_stun_pulse(stun_duration: float = 0.28, hitstop_sec: float = 0.18,
		shake_duration: float = 0.24, flash_tint: Color = Color(0.76, 0.93, 1.0)) -> void:
	if state == State.DEAD or finished_round:
		return
	_elec_stun_shake_timer = maxf(_elec_stun_shake_timer, maxf(shake_duration, 0.22))
	_set_hit_flash(flash_tint.lerp(Color.WHITE, 0.58), 1.32, maxf(0.20, hitstop_sec))
	if is_armored() or state == State.WEAKENED:
		return
	tell.hide()
	strike_pending = false
	_archer_phase = 0
	state = State.HURT
	timer = maxf(timer, maxf(stun_duration, 0.26))
	hitstop_timer = maxf(hitstop_timer, maxf(hitstop_sec, 0.18))

## 第 2 拍火爆引燃重受击反馈（0.26s）：大幅后仰硬直 + 清晰击退位移 + 明显血条延迟白段
func apply_heavy_blast_knockback(impulse_dir: Vector3, knockback: float, stagger_sec: float,
		hitstop_sec: float, tint: Color, tilt_deg: float = 22.0) -> void:
	if state == State.DEAD or finished_round:
		return
	_elec_stun_shake_timer = 0.0
	_hp_trail_hold_timer = maxf(_hp_trail_hold_timer, 0.34)
	if is_armored():
		apply_hit_reaction(impulse_dir, 0.0, 0.0, tint)
		return
	if state == State.WEAKENED:
		apply_hit_reaction(impulse_dir, minf(knockback, weakened_knockback_cap), hitstop_sec * 0.6, tint)
		if clips.has_animation(HURT):
			play(HURT, 0.95)
		return
	tell.hide()
	strike_pending = false
	_archer_phase = 0
	state = State.HURT
	timer = maxf(timer, stagger_sec)
	play(HURT, 0.80)
	apply_hit_reaction(impulse_dir, knockback, hitstop_sec, tint)
	if is_instance_valid(_recoil_tilt_tween):
		_recoil_tilt_tween.kill()
	var back_pitch: float = _rig_base_rot_x - deg_to_rad(clampf(tilt_deg, 10.0, 32.0))
	var tilt_tw: Tween = create_tween()
	_recoil_tilt_tween = tilt_tw
	tilt_tw.tween_property(rig, "rotation:x", back_pitch, 0.09).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tilt_tw.tween_interval(0.16)
	tilt_tw.tween_property(rig, "rotation:x", _rig_base_rot_x, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tilt_tw.tween_callback(func() -> void:
		_recoil_tilt_tween = null
	)

func end_round() -> void:
	finished_round = true
	if state == State.DEAD:
		return
	tell.hide()
	_clear_boss_warn_ring()
	strike_pending = false
	_attack_is_unparryable = false
	_attack_is_boss_slam = false
	state = State.IDLE
	play(IDLE)




