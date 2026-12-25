extends Node
const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")
const SwordFiveComboBuilder = preload("res://scripts/animation/sword_five_combo_builder.gd")
const LongBladeComboBuilder = preload("res://scripts/animation/long_blade_combo_builder.gd")
const CancelProfile = preload("res://scripts/combat/action_cancel_profile.gd")
const WeaponDataScript = preload("res://scripts/combat/weapon_data.gd")
const ShadowCloneActorScript = preload("res://scripts/combat/shadow_clone_actor.gd")
const VFXFactory = preload("res://scripts/vfx/vfx_factory.gd")
const GROUND_CRATER_SLAM_SHADER := preload("res://assets/vfx/common/ground_crater_slam.gdshader")
const GROUND_DUST_SHADER := preload("res://assets/vfx/dash_slash/ground_dust.gdshader")
const CRESCENT_WAVE_SHADER := preload("res://assets/vfx/moon_cleave/crescent_wave.gdshader")

const DEFAULT_STRAIGHT_SWORD_PATH := "res://assets/weapons/straight_sword.tres"
const DEFAULT_LONG_BLADE_PATH := "res://assets/weapons/long_blade.tres"
const DEFAULT_ZANBATO_PATH := "res://assets/weapons/zanbato.tres"
const DEFAULT_LONG_BLADE_STUB_PATH := "res://assets/weapons/long_blade_stub.tres"
const DEFAULT_DEFLECT_SCRIPT_PATH := "res://scripts/combat/straight_sword_deflect.gd"

const DEFLECT_BASE_COOLDOWN := 0.9
const DEFLECT_WINDOW_DURATION := 0.22
const DEFLECT_COUNTER_INVULN_DURATION := 0.45
const DEFLECT_CLASH_HITSTOP := 0.072
const DEFLECT_FOLLOWUP_WINDOW_STRAIGHT_SWORD: float = 1.05
const DEFLECT_FOLLOWUP_WINDOW_LONG_BLADE: float = 1.10
const DEFLECT_FOLLOWUP_WINDOW_ZANBATO: float = 1.15
const DEFLECT_FOLLOWUP_MOVE_CANCEL_DELAY: float = 0.14
# 弹反三段式变速节奏与镜头默认常量（全部由真实时间 Time.get_ticks_usec() / ignore_time_scale 驱动）
const PARRY_HARD_FREEZE_REAL_SEC: float = 0.075
const PARRY_HARD_FREEZE_SCALE: float = 0.04
const PARRY_SLOWMO_REAL_SEC: float = 0.50
const PARRY_SLOWMO_SCALE: float = 0.18
const PARRY_SLOWMO_RECOVER_REAL_SEC: float = 0.24
const PARRY_SLOWMO_INTERRUPT_RECOVER_SEC: float = 0.11
const PARRY_SLOWMO_DODGE_RECOVER_SEC: float = 0.05
const PARRY_AUDIO_VACUUM_REAL_SEC: float = 0.50
const PARRY_AUDIO_VACUUM_RECOVER_SEC: float = 0.24
const PARRY_RIM_FADE_IN_SEC: float = 0.06
const PARRY_RIM_FADE_OUT_SEC: float = 0.15
const PARRY_RIM_DODGE_CUT_SEC: float = 0.05
const LIGHT_ASSIST_CONE_DEG: float = 65.0
const LIGHT_ASSIST_ORIENT_DURATION: float = 0.09
const LIGHT_ASSIST_RANGE_SWORD: float = 3.2
const LIGHT_ASSIST_RANGE_BLADE: float = 3.6
const LIGHT_ASSIST_RANGE_ZANBATO: float = 3.8
const LIGHT_STOP_DIST_SWORD: float = 1.18
const LIGHT_STOP_DIST_BLADE: float = 1.32
const LIGHT_STOP_DIST_ZANBATO: float = 1.45
const ENHANCED_DODGE_COOLDOWN: float = 5.0
const ENHANCED_DODGE_EARLY_SKILL_CANCEL_AT: float = 0.14
const OVERLOAD_RESONANCE_RADIUS: float = 3.8
const OVERLOAD_RESONANCE_DAMAGE: float = 260.0
const OVERLOAD_RESONANCE_HITSTOP: float = 0.088
const OVERLOAD_RESONANCE_STAGGER: float = 1.05
const OVERLOAD_RESONANCE_KNOCKBACK: float = 6.8
const OVERLOAD_RESONANCE_POSTURE_DAMAGE: float = 55.0

# 冰系 3 组共鸣数值参数（炽霜爆 / 寒雷碎甲 / 寒江雪）
const FIRE_ICE_RESONANCE_RADIUS: float = 3.6
const FIRE_ICE_RESONANCE_DAMAGE: float = 340.0
const FIRE_ICE_RESONANCE_HITSTOP: float = 0.088
const FIRE_ICE_RESONANCE_STAGGER: float = 0.82
const FIRE_ICE_RESONANCE_KNOCKBACK: float = 5.2
const FIRE_ICE_RESONANCE_POSTURE_DAMAGE: float = 50.0

const LIGHTNING_ICE_RESONANCE_RADIUS: float = 3.8
const LIGHTNING_ICE_RESONANCE_DAMAGE: float = 210.0
const LIGHTNING_ICE_RESONANCE_HITSTOP: float = 0.072
const LIGHTNING_ICE_RESONANCE_STAGGER: float = 0.65
const LIGHTNING_ICE_RESONANCE_KNOCKBACK: float = 3.2
const LIGHTNING_ICE_RESONANCE_POSTURE_DAMAGE: float = 45.0
const LIGHTNING_ICE_ARMOR_SHATTER_DURATION: float = 5.5
const LIGHTNING_ICE_ARMOR_SHATTER_MULT: float = 1.25

const INK_ICE_RESONANCE_RADIUS: float = 3.5
const INK_ICE_RESONANCE_STAGE1_DAMAGE: float = 75.0
const INK_ICE_RESONANCE_STAGE2_DAMAGE: float = 220.0
const INK_ICE_RESONANCE_HITSTOP: float = 0.065
const INK_ICE_RESONANCE_FREEZE_SEC: float = 0.35
const INK_ICE_RESONANCE_SLOW_DURATION: float = 3.2
const INK_ICE_RESONANCE_SLOW_SCALE: float = 0.45
const INK_ICE_RESONANCE_SHATTER_DELAY: float = 0.35
const INK_ICE_RESONANCE_STAGGER: float = 0.78
const INK_ICE_RESONANCE_KNOCKBACK: float = 4.2
const INK_ICE_RESONANCE_POSTURE_DAMAGE: float = 45.0

# 玄墨收官 2 组共鸣数值参数（火+玄墨「焚墨爆」 / 雷+玄墨「墨雷劫」）
const FIRE_INK_RESONANCE_RADIUS: float = 4.0
const FIRE_INK_RESONANCE_DAMAGE: float = 320.0
const FIRE_INK_RESONANCE_DOT_DURATION: float = 4.0
const FIRE_INK_RESONANCE_DOT_DPS: float = 30.0
const FIRE_INK_RESONANCE_HITSTOP: float = 0.088
const FIRE_INK_RESONANCE_STAGGER: float = 0.85
const FIRE_INK_RESONANCE_KNOCKBACK: float = 5.4
const FIRE_INK_RESONANCE_POSTURE_DAMAGE: float = 50.0

const LIGHTNING_INK_RESONANCE_RADIUS: float = 3.8
const LIGHTNING_INK_RESONANCE_DAMAGE: float = 295.0
const LIGHTNING_INK_RESONANCE_CHAIN_RADIUS: float = 5.5
const LIGHTNING_INK_RESONANCE_CHAIN_MAX_TARGETS: int = 2
const LIGHTNING_INK_RESONANCE_CHAIN_DAMAGE: float = 145.0
const LIGHTNING_INK_RESONANCE_SOLO_SECOND_DELAY: float = 0.22
const LIGHTNING_INK_RESONANCE_SOLO_SECOND_DAMAGE: float = 135.0
const LIGHTNING_INK_RESONANCE_HITSTOP: float = 0.082
const LIGHTNING_INK_RESONANCE_STAGGER: float = 0.50
const LIGHTNING_INK_RESONANCE_KNOCKBACK: float = 3.6
const LIGHTNING_INK_RESONANCE_POSTURE_DAMAGE: float = 52.0

signal weapon_equipped(weapon_data: WeaponData)
signal hit_landed(target: Node, damage: float, element_type: StringName, is_skill: bool, skill_id: StringName)
signal deflect_started()
signal deflect_succeeded(attacker: Node, clash_point: Vector3, is_projectile: bool)
signal deflect_followup_window_opened(duration: float)
signal deflect_followup_window_closed()
signal parry_armor_changed(active: bool, fast_cut: bool)
signal skill_slot_element_changed(weapon_id: StringName, slot: String, element_type: StringName)
signal enhanced_dodge_triggered(cooldown_duration: float)
signal shadow_clone_spawned(clone: Node)
signal shadow_clone_expired(clone: Node)
signal elemental_resonance_triggered(resonance_type: StringName, target: Node3D, position: Vector3)

# 100% Mocap-Based 5-Hit Combo (defaults for Straight Sword; overridden by WeaponData when provided):
const SWING_ENDS := [0.42, 0.76, 1.18, 1.72, 3.44]
const HIT_WINDOWS := [
	Vector2(0.22, 0.36),
	Vector2(0.48, 0.66),
	Vector2(0.92, 1.12),
	Vector2(1.30, 1.56),
	Vector2(2.48, 2.84),
]
const INPUT_BUFFER_WINDOW := 0.15
const COMBO_ATTACK_BUFFER_WINDOW := 0.26
const CANCEL_TO_LOCOMOTION_XFADE := 0.09
const CANCEL_TO_DODGE_XFADE := 0.07
const CANCEL_TO_SKILL_XFADE := 0.07
const DEFAULT_COMBAT_FADEOUT := 0.14
const SKILL_BUFFER_TIME := 0.15
const LIGHT_DAMAGE_MULT := [1.0, 1.0, 1.0, 1.50, 2.20]
const LIGHT_STAGGER := [0.14, 0.16, 0.22, 0.34, 0.58]
const LIGHT_KNOCKBACK := [0.55, 0.72, 1.12, 1.95, 3.60]
const LIGHT_HITSTOP := [0.022, 0.026, 0.036, 0.056, 0.105]
const LIGHT_PLAYER_HITSTOP := [0.018, 0.022, 0.030, 0.046, 0.082]
const LIGHT_LUNGE_WINDOWS := [
	Vector2(0.04, 0.19),
	Vector2(0.03, 0.17),
	Vector2(0.06, 0.24),
	Vector2(0.10, 0.34),
	Vector2(0.54, 0.96),
]
const LIGHT_LUNGE_SPEEDS := [1.45, 1.75, 1.95, 2.35, 2.85]
const LIGHT_TINTS := [
	Color(0.88, 0.95, 1.0),
	Color(0.84, 0.94, 1.0),
	Color(0.76, 0.92, 1.0),
	Color(0.54, 0.88, 1.0),
	Color(1.0, 0.84, 0.48),
]

const FOREHAND_WEAPON_POS := Vector3(-0.032, 0.070, -0.015)
const FOREHAND_WEAPON_ANGLE_DEG := 78.0
const REVERSE_WEAPON_POS := Vector3(-0.028, 0.068, 0.010)
const REVERSE_WEAPON_ANGLE_DEG := -38.0

const CORE_SKILL_SLOTS: Array[String] = ["1", "2", "3", "4"]
const SKILL_SLOT_ORDER: Array[String] = ["1", "2", "3", "4", "G", "T", "V"]
const LEGACY_SLOT_REMAP: Dictionary = {
	"Q": "1",
	"E": "2",
	"R": "3",
	"F": "4",
}
const SKILL_SLOT_ACTIONS: Dictionary = {
	"1": "skill_slot_1",
	"2": "skill_slot_2",
	"3": "skill_slot_3",
	"4": "skill_slot_4",
	"G": "moon_cleave",
	"T": "azure_dragon",
	"V": "phantom_blade_dance",
}
const SKILL_DISPLAY_NAMES: Dictionary = {
	"sword_pierce_lunge": "疾影连刺",
	"swallow_return": "燕返·回风",
	"blade_rain_dance": "骤雨剑舞",
	"sword_sky_piercer": "万剑归宗·穿云式",
	"long_blade_iai_dash": "惊鸿居合",
	"long_blade_crescent_twin": "挽月·双弧斩",
	"long_blade_gale_waves": "裂风·三连波",
	"long_blade_colossal_iai": "断岳·巨月居合",
	"zanbato_charge_cleave": "霸王突冲",
	"zanbato_earth_slam": "裂地重砸",
	"zanbato_whirl_cleave": "断浪横扫",
	"long_blade_sky_breaker": "断空霸斩",
	"dash_slash": "突进斩",
	"spin_slash": "回旋斩",
	"energy_thrust": "剑气贯刺",
	"frost_sword_rain": "万剑归宗",
	"moon_cleave": "斩月",
	"azure_dragon": "苍龙破云",
	"phantom_blade_dance": "八方剑影",
}
const SKILL_SHORT_NAMES: Dictionary = {
	"sword_pierce_lunge": "连刺",
	"swallow_return": "燕返",
	"blade_rain_dance": "剑雨",
	"sword_sky_piercer": "破空",
	"long_blade_iai_dash": "居合",
	"long_blade_crescent_twin": "双月",
	"long_blade_gale_waves": "疾风",
	"long_blade_colossal_iai": "巨刃",
	"zanbato_charge_cleave": "裂空",
	"zanbato_earth_slam": "裂地",
	"zanbato_whirl_cleave": "旋风",
	"long_blade_sky_breaker": "破天",
}
const SKILL_ID_TO_SCRIPT := {
	"dash_slash": "res://scripts/combat/dash_slash.gd",
	"spin_slash": "res://scripts/combat/spin_slash.gd",
	"energy_thrust": "res://scripts/combat/energy_thrust.gd",
	"frost_sword_rain": "res://scripts/combat/frost_sword_rain.gd",
	"moon_cleave": "res://scripts/combat/moon_cleave.gd",
	"azure_dragon": "res://scripts/combat/azure_dragon.gd",
	"phantom_blade_dance": "res://scripts/combat/phantom_blade_dance.gd",
	"long_blade_iai_dash": "res://scripts/combat/long_blade_iai_dash.gd",
	"long_blade_earth_cleave": "res://scripts/combat/long_blade_earth_cleave.gd",
	"long_blade_sky_breaker": "res://scripts/combat/long_blade_sky_breaker.gd",
	"long_blade_swallow_return": "res://scripts/combat/long_blade_swallow_return.gd",
	"long_blade_crescent_draw": "res://scripts/combat/long_blade_crescent_draw.gd",
	"long_blade_crescent_twin": "res://scripts/combat/long_blade_crescent_twin.gd",
	"long_blade_gale_waves": "res://scripts/combat/long_blade_gale_waves.gd",
	"long_blade_colossal_iai": "res://scripts/combat/long_blade_colossal_iai.gd",
	"zanbato_charge_cleave": "res://scripts/combat/zanbato_charge_cleave.gd",
	"zanbato_earth_slam": "res://scripts/combat/zanbato_earth_slam.gd",
	"zanbato_whirl_cleave": "res://scripts/combat/zanbato_whirl_cleave.gd",
	"sword_pierce_lunge": "res://scripts/combat/sword_pierce_lunge.gd",
	"sword_triple_flurry": "res://scripts/combat/sword_triple_flurry.gd",
	"swallow_return": "res://scripts/combat/swallow_return.gd",
	"blade_rain_dance": "res://scripts/combat/blade_rain_dance.gd",
	"sword_crescent_sweep": "res://scripts/combat/sword_crescent_sweep.gd",
	"sword_sky_piercer": "res://scripts/combat/sword_sky_piercer.gd",
	"straight_sword_deflect": "res://scripts/combat/straight_sword_deflect.gd",
	"long_blade_deflect": "res://scripts/combat/long_blade_deflect.gd",
	"zanbato_deflect": "res://scripts/combat/zanbato_deflect.gd",
}

@export var default_weapon_data: WeaponData
@export var weapon_loadout: Array[WeaponData] = []
@export var dodge_cancel_time := 0.18
@export var combo_grace_time := 0.35
@export var dodge_attack_buffer_time := 0.28
## 统一取消所有武器的闪避派生攻击：关闭后闪避接左键直接走正常普攻（直剑继续保段，长刀/斩马刀从第 1 段起手）
@export var enable_dodge_attack := false

@export_group("Parry Rhythm & Camera")
@export_range(0.02, 0.20, 0.005) var parry_hitstop_duration: float = PARRY_HARD_FREEZE_REAL_SEC
@export_range(0.01, 0.20, 0.01) var parry_hitstop_scale: float = PARRY_HARD_FREEZE_SCALE
@export_range(0.10, 1.20, 0.01) var parry_slowmo_duration: float = PARRY_SLOWMO_REAL_SEC
@export_range(0.05, 0.60, 0.01) var parry_slowmo_scale: float = PARRY_SLOWMO_SCALE
@export_range(0.05, 0.60, 0.01) var parry_slowmo_recover_duration: float = PARRY_SLOWMO_RECOVER_REAL_SEC
@export_range(0.04, 0.30, 0.01) var parry_counter_recover_duration: float = PARRY_SLOWMO_INTERRUPT_RECOVER_SEC
@export_range(0.02, 0.20, 0.01) var parry_dodge_recover_duration: float = PARRY_SLOWMO_DODGE_RECOVER_SEC
@export_range(0.50, 2.00, 0.01) var parry_followup_window_straight_sword: float = DEFLECT_FOLLOWUP_WINDOW_STRAIGHT_SWORD
@export_range(0.50, 2.00, 0.01) var parry_followup_window_long_blade: float = DEFLECT_FOLLOWUP_WINDOW_LONG_BLADE
@export_range(0.50, 2.00, 0.01) var parry_followup_window_zanbato: float = DEFLECT_FOLLOWUP_WINDOW_ZANBATO
@export_range(-8.0, 0.0, 0.1) var parry_fov_delta: float = -3.0
@export_range(0.04, 0.40, 0.01) var parry_fov_in_duration: float = 0.16
@export_range(0.08, 0.60, 0.01) var parry_fov_natural_out_duration: float = 0.30
@export_range(0.08, 0.60, 0.01) var parry_fov_counter_out_duration: float = 0.32
@export_range(0.05, 0.40, 0.01) var parry_fov_dodge_out_duration: float = 0.18
@export_range(0.0, 1.20, 0.02) var parry_clash_shake_strength: float = 0.28
@export_range(0.04, 0.30, 0.01) var parry_clash_shake_duration: float = 0.10
@export_range(0.0, 0.25, 0.01) var parry_clash_shake_punch: float = 0.04
@export_range(0.0, 2.00, 0.02) var parry_clash_shake_roll_deg: float = 0.22
@export_range(0.10, 1.00, 0.01) var parry_audio_lowpass_hold_duration: float = PARRY_AUDIO_VACUUM_REAL_SEC
@export_range(0.06, 0.50, 0.01) var parry_audio_lowpass_recover_duration: float = PARRY_AUDIO_VACUUM_RECOVER_SEC
@export_range(0.04, 0.30, 0.01) var parry_audio_lowpass_counter_recover_duration: float = 0.12
@export_range(0.03, 0.25, 0.01) var parry_audio_lowpass_dodge_recover_duration: float = 0.08
@export_group("")

var tree: AnimationTree
var anim_clips: AnimationPlayer
var light_attack_node: AnimationNodeAnimation
var combat_one_shot: AnimationNodeOneShot
var dodge_attack_anim_node: AnimationNodeAnimation
var dodge_attack_one_shot: AnimationNodeOneShot
var blend_tree_tail := "combat"

var current_weapon: WeaponData
var current_weapon_index := 0
var weapon_socket: BoneAttachment3D
var weapon_model: Node3D
var allow_dodge_preserve_combo := true
var sprint_grip_enabled := true
var sprint_grip_rotation_deg := REVERSE_WEAPON_ANGLE_DEG
var current_combo_ends: Array[float] = []
var current_hit_windows: Array[Vector2] = []
var current_light_damage_mult: Array[float] = []
var current_light_stagger: Array[float] = []
var current_light_knockback: Array[float] = []
var current_light_hitstop: Array[float] = []
var current_light_player_hitstop: Array[float] = []
var current_light_lunge_windows: Array[Vector2] = []
var current_light_lunge_speeds: Array[float] = []
var current_light_tints: Array[Color] = []
var dodge_attack_cancel_profile: Resource

var _installed_skills: Dictionary = {}
var _slot_script_paths: Dictionary = {}
var _weapon_slot_elements: Dictionary = {}
var active_skill_slots: Dictionary = {}
var active_regular_skills: Array[Node] = []
var active_ultimate_skills: Array[Node] = []
var active_deflect_skill: Node
var deflect_cooldown_remaining := 0.0
var deflect_window_remaining := 0.0
var deflect_invuln_remaining := 0.0
# 独立解耦的弹反霸体+无敌状态标记（绝不与闪避无敌帧耦合）
var parry_armor_active: bool = false
var parry_armor_bound_to_counter: bool = false
var parry_armor_real_remaining: float = 0.0
# 统一弹反慢动作/顿帧仲裁器状态（真实时间驱动）
enum ParrySlowmoPhase { NONE, HARD_FREEZE, SLOWMO, RECOVERING }
enum ParryRecoverEase { QUAD_IN, EASE_OUT }
var _parry_slowmo_phase: int = ParrySlowmoPhase.NONE
var _parry_slowmo_elapsed_real: float = 0.0
var _parry_slowmo_recover_dur: float = PARRY_SLOWMO_RECOVER_REAL_SEC
var _parry_slowmo_recover_from: float = 1.0
var _parry_slowmo_recover_ease: int = ParryRecoverEase.QUAD_IN
var _parry_real_last_usec: int = 0
var _parry_fov_holding: bool = false
var _parry_fov_bound_to_counter: bool = false
var deflect_followup_window_remaining: float = 0.0
var deflect_followup_target: Node = null
var deflect_followup_clash_point: Vector3 = Vector3.ZERO
var deflect_followup_is_projectile: bool = false
var deflect_followup_move_hold: float = 0.0
var _deflect_followup_glow_light: OmniLight3D = null
var _light_assist_target: Node3D = null
var _light_orient_timer: float = 0.0
var enhanced_dodge_cooldown_remaining: float = 0.0
var resonance_hitstop_remaining: float = 0.0
var ui_input_blocked: bool = false
var active_shadow_clones: Array[Node] = []
var _next_clone_id: int = 0

var dash_slash: Node
var spin_slash: Node
var energy_thrust: Node
var frost_sword_rain: Node
var moon_cleave: Node
var azure_dragon: Node
var phantom_blade_dance: Node

var light_cancel_profiles: Array[Resource] = []
var input_buffer: Array[Dictionary] = []
var combat_clock := 0.0
var last_input_frame := -1
var last_move_direction := Vector3.ZERO
var buffered_attack := false
var buffered_dodge_attack := false
var buffered_skill: Node
var combo_grace_remaining := 0.0
## 运行时标记：当前这次闪避是否保留了普攻连段
var dodge_preserves_combo := false
## 闪避派生攻击状态（如长刀闪避后拔刀上挑斩）
var in_dodge_attack := false
var dodge_attack_window_remaining := 0.0
var was_dodging := false
var swing_started_at := 0.0
var light_hitstop_remaining := 0.0
var light_hitstop_used := false
var light_hit_pending := false
var light_hit_confirmed := false
var heavy_cue_fired := false
var finisher_spin1_hit_fired := false
var finisher_spin2_fired := false
var finisher_slam_fired := false
var long_blade_sheathe_cue_fired := false
var long_blade_spin_side := 1.0
var _cached_crescent_mesh: Mesh
var sprint_grip_blend := 0.0
var weapon: Node3D
var skeleton: Skeleton3D
var controller: CharacterBody3D

## 上一招主动技能执行记录（预留供“分身复制上一招”读取）
var last_executed_skill_record: Dictionary = {}

func _ready() -> void:
	add_to_group("player_combat")
	controller = get_parent()
	if controller != null:
		controller.set_meta("combat_node", self)
		if controller.has_signal("player_died") and not controller.player_died.is_connected(_on_player_died):
			controller.player_died.connect(_on_player_died)
	_parry_real_last_usec = Time.get_ticks_usec()
	skeleton = controller.visual.find_children("*", "Skeleton3D", true, false)[0]
	weapon_socket = BoneAttachment3D.new()
	weapon_socket.name = "RightHandWeaponSocket"
	weapon_socket.bone_name = "R_Hand"
	assert(skeleton.find_bone(weapon_socket.bone_name) >= 0)
	skeleton.add_child(weapon_socket)

	weapon = Node3D.new()
	weapon.name = "StraightSword"
	weapon.set_script(preload("res://scripts/combat/weapon.gd"))
	weapon_socket.add_child(weapon)
	weapon.add_child(preload("res://scripts/combat/sword_feedback.gd").new())
	weapon.hit_confirmed.connect(on_weapon_hit_confirmed)
	weapon.hit_dealt.connect(_on_weapon_hit_dealt)

	_init_weapon_loadout()
	_ensure_input_actions()
	install_attack()
	equip_weapon(default_weapon_data)

	if DisplayServer.get_name() != "headless":
		call_deferred("_warmup_vfx_once")

func _init_weapon_loadout() -> void:
	if weapon_loadout.is_empty():
		var sword_res := load(DEFAULT_STRAIGHT_SWORD_PATH) as WeaponData
		var blade_res := load(DEFAULT_LONG_BLADE_PATH) as WeaponData
		var zanbato_res := load(DEFAULT_ZANBATO_PATH) as WeaponData
		if blade_res == null:
			blade_res = load(DEFAULT_LONG_BLADE_STUB_PATH) as WeaponData
		if sword_res != null:
			weapon_loadout.append(sword_res)
		if blade_res != null:
			weapon_loadout.append(blade_res)
		if zanbato_res != null:
			weapon_loadout.append(zanbato_res)
	if default_weapon_data == null:
		if not weapon_loadout.is_empty():
			default_weapon_data = weapon_loadout[0]
		else:
			default_weapon_data = load(DEFAULT_STRAIGHT_SWORD_PATH) as WeaponData
	elif not weapon_loadout.has(default_weapon_data):
		weapon_loadout.insert(0, default_weapon_data)

func _ensure_input_actions() -> void:
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
		var key: InputEventKey = InputEventKey.new()
		key.physical_keycode = KEY_J
		InputMap.action_add_event("attack", key)
		var mouse: InputEventMouseButton = InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", mouse)
	# 彻底移除旧 Q/E/R/F 技能触发动作与旧右键弹反动作，避免与新键位冲突
	for legacy_action: String in ["dash_slash", "spin_slash", "energy_thrust", "frost_sword_rain", "mouse_right"]:
		if InputMap.has_action(legacy_action):
			InputMap.erase_action(legacy_action)
	_ensure_key_action("skill_slot_1", KEY_1)
	_ensure_key_action("skill_slot_2", KEY_2)
	_ensure_key_action("skill_slot_3", KEY_3)
	_ensure_key_action("skill_slot_4", KEY_4)
	_replace_mouse_action("enhanced_dodge", MOUSE_BUTTON_RIGHT)
	_replace_key_action("deflect", KEY_F)
	_ensure_key_action("toggle_enchant_ui", KEY_E)
	_ensure_key_action("weapon_slot_1", KEY_F1)
	_ensure_key_action("weapon_slot_2", KEY_F2)
	_ensure_key_action("weapon_slot_3", KEY_F3)
	_ensure_key_action("weapon_cycle", KEY_TAB)

static func _replace_key_action(action_name: String, keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	else:
		InputMap.action_erase_events(action_name)
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = keycode
	InputMap.action_add_event(action_name, key)

static func _replace_mouse_action(action_name: String, button_index: MouseButton) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	else:
		InputMap.action_erase_events(action_name)
	var mouse: InputEventMouseButton = InputEventMouseButton.new()
	mouse.button_index = button_index
	InputMap.action_add_event(action_name, mouse)

static func _ensure_key_action(action_name: String, keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
		var key := InputEventKey.new()
		key.physical_keycode = keycode
		InputMap.action_add_event(action_name, key)

static func _ensure_mouse_action(action_name: String, button_index: MouseButton) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
		var mouse := InputEventMouseButton.new()
		mouse.button_index = button_index
		InputMap.action_add_event(action_name, mouse)

func _warmup_vfx_once() -> void:
	# Wait 2 rendered frames so AnimationTree evaluates the armed idle pose (avoiding bind T-pose in cached ghost meshes).
	var st := get_tree()
	if st == null:
		return
	await st.process_frame
	await st.process_frame
	if is_instance_valid(self) and is_instance_valid(controller) and controller.get_parent() != null:
		CombatSFX.warmup()
		VFXFactory.ensure_vfx_resources_cached()
		CombatVFX.warmup_all_vfx(controller.get_parent(), controller.visual, weapon)

func get_blend_tree_tail() -> String:
	return blend_tree_tail

func set_blend_tree_tail(node_name: String) -> void:
	blend_tree_tail = node_name

func notify_hit_landed(target: Node, damage: float, element_type: StringName = &"none",
		is_skill: bool = false, skill_id: StringName = &"", source_cast_id: int = 0) -> void:
	var norm_elem: StringName = VFXFactory.normalize_element_type(element_type)
	hit_landed.emit(target, damage, norm_elem, is_skill, skill_id)
	if is_instance_valid(target) and target.has_method("on_player_attack_hit"):
		target.on_player_attack_hit(is_skill, skill_id)
	var is_res_elem: bool = norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink"
	if is_skill and is_res_elem and is_instance_valid(target) and target.has_method("apply_element_hit"):
		var result: Dictionary = target.apply_element_hit(norm_elem, source_cast_id) as Dictionary
		if bool(result.get("triggered_resonance", false)) and target is Node3D:
			var combo_key: StringName = StringName(String(result.get("combo_key", &"fire_lightning")))
			match combo_key:
				&"fire_lightning":
					_trigger_overload_resonance(target as Node3D, combo_key)
				&"fire_ice":
					_trigger_fire_ice_resonance(target as Node3D)
				&"lightning_ice":
					_trigger_lightning_ice_resonance(target as Node3D)
				&"ink_ice":
					_trigger_ink_ice_resonance(target as Node3D)
				&"fire_ink":
					_trigger_fire_ink_resonance(target as Node3D)
				&"lightning_ink":
					_trigger_lightning_ink_resonance(target as Node3D)
				_:
					_trigger_overload_resonance(target as Node3D, combo_key)

func notify_cast_ended(source_cast_id: int) -> void:
	if source_cast_id <= 0:
		return
	var st: SceneTree = get_tree()
	if st != null:
		st.call_group("enemies", "clear_element_mark_by_source", source_cast_id)

func _collect_resonance_targets(center: Vector3, radius: float, primary_target: Node3D) -> Array[Node3D]:
	var targets: Array[Node3D] = []
	var seen: Dictionary = {}
	if is_instance_valid(primary_target) and primary_target.has_method("receive_hit"):
		seen[primary_target.get_instance_id()] = true
		targets.append(primary_target)
	var world: World3D = controller.get_world_3d() if is_instance_valid(controller) else null
	if world != null:
		var sphere: SphereShape3D = SphereShape3D.new()
		sphere.radius = radius
		var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		query.shape = sphere
		query.transform = Transform3D(Basis.IDENTITY, center)
		query.collision_mask = 4
		query.collide_with_bodies = true
		query.collide_with_areas = true
		var hits: Array[Dictionary] = world.direct_space_state.intersect_shape(query, 32)
		for hit_info: Dictionary in hits:
			var col: Object = hit_info.get("collider", null)
			if col is Node3D and col.has_method("receive_hit"):
				var node3d: Node3D = col as Node3D
				var tid: int = node3d.get_instance_id()
				if not seen.has(tid):
					seen[tid] = true
					targets.append(node3d)
	var st: SceneTree = get_tree()
	if st != null:
		for n: Node in st.get_nodes_in_group("enemies"):
			if not (n is Node3D) or not n.has_method("receive_hit"):
				continue
			var enemy_node: Node3D = n as Node3D
			var tid2: int = enemy_node.get_instance_id()
			if seen.has(tid2):
				continue
			var planar: Vector3 = enemy_node.global_position - center
			planar.y = 0.0
			if planar.length() <= radius + 0.35:
				seen[tid2] = true
				targets.append(enemy_node)
	return targets

func _apply_resonance_camera_blast_pulse() -> void:
	if not is_instance_valid(controller) or not is_instance_valid(controller.camera_rig):
		return
	var cam_rig: Node = controller.camera_rig
	# 沉重低频震屏（克制不晕镜头，与现有震屏通道兼容）
	if cam_rig.has_method("impulse_shake"):
		cam_rig.impulse_shake(0.76, 0.30, Vector3(0.0, -0.09, 0.0), 0.72)
	# FOV 瞬时重量脉冲：先快速微压 -2.2°（0.045s）-> 回弹 +3.5°（0.075s）-> 于 0.160s 内归位（总计 0.28s）
	if "fov_offset" in cam_rig:
		var prev_ftw: Variant = cam_rig.get("fov_tween")
		if prev_ftw is Tween and is_instance_valid(prev_ftw):
			(prev_ftw as Tween).kill()
		var ftw: Tween = cam_rig.create_tween()
		ftw.set_ignore_time_scale(true)
		ftw.tween_property(cam_rig, "fov_offset", -2.2, 0.045).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ftw.tween_property(cam_rig, "fov_offset", 3.5, 0.075).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ftw.tween_property(cam_rig, "fov_offset", 0.0, 0.160).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if "fov_tween" in cam_rig:
			cam_rig.set("fov_tween", ftw)

func _trigger_overload_resonance(center_target: Node3D, resonance_type: StringName) -> void:
	if not is_instance_valid(center_target):
		return
	var center_pos: Vector3 = center_target.global_position
	var burst_pos: Vector3 = center_pos + Vector3.UP * 1.05
	var initial_targets: Array[Node3D] = _collect_resonance_targets(center_pos, OVERLOAD_RESONANCE_RADIUS, center_target)
	var player_pos: Vector3 = controller.global_position if is_instance_valid(controller) else center_pos
	# 保留原有 80ms~90ms 瞬时顿帧（严禁修改 Engine.time_scale 拉慢全局操作）
	resonance_hitstop_remaining = maxf(resonance_hitstop_remaining, OVERLOAD_RESONANCE_HITSTOP)

	var host: Node = null
	if DisplayServer.get_name() != "headless":
		host = controller.get_parent() if is_instance_valid(controller) else null
		if not is_instance_valid(host) and get_tree() != null:
			host = get_tree().current_scene
		VFXFactory.spawn_resonance_burst(resonance_type, burst_pos, host, center_target)

	# 三拍因果受击反馈 + 镜头脉冲 + 音效钩子精确同步（ignore_time_scale，与 1.15s 共鸣 VFX 严丝合缝）：
	# - 0.08s：第 1 拍落雷音效钩子
	# - 0.10s：第 1 拍落雷触身（短暂电麻定身 + 高频微抖 + 冷白瞬闪 + 周身蓝白微电弧）
	# - 0.13s：主雷触地竖向微震屏
	# - 0.24s：第 2 拍火爆音效钩子
	# - 0.26s：第 2 拍火爆兑现高额共鸣伤害（血条拉出暖白延迟段）+ 大幅重受击后仰硬直与清晰击退 + FOV 脉冲(-2.2°->+3.5°->0° / 0.28s) + 沉重震屏
	# - 0.30s：第 3 拍地环震荡音效钩子
	var seq_tw: Tween = create_tween()
	seq_tw.set_ignore_time_scale(true)

	# t = 0.08s：第 1 拍落雷音效
	seq_tw.tween_interval(0.08)
	seq_tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		CombatSFX.play_resonance_beat(self, resonance_type, 1)
	)

	# t = 0.10s：第 1 拍落雷触身 —— 电麻定身、高频微小抖动、冷白瞬闪与周身细碎微电弧
	seq_tw.tween_interval(0.02)
	seq_tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		var elec_tint: Color = Color(0.76, 0.93, 1.0)
		for t_node: Node3D in initial_targets:
			if not is_instance_valid(t_node):
				continue
			if t_node.has_method("apply_lightning_stun_pulse"):
				t_node.apply_lightning_stun_pulse(0.24, 0.16, 0.20, elec_tint)
			elif t_node.has_method("apply_hit_reaction"):
				t_node.apply_hit_reaction(Vector3.ZERO, 0.0, 0.12, elec_tint)
			if DisplayServer.get_name() != "headless":
				VFXFactory.spawn_enemy_residual_lightning(t_node, 0.95, 0.02)
	)

	# t = 0.13s：主雷触地瞬间 —— 干脆竖向微震屏
	seq_tw.tween_interval(0.03)
	seq_tw.tween_callback(func() -> void:
		if DisplayServer.get_name() == "headless":
			return
		if is_instance_valid(controller) and is_instance_valid(controller.camera_rig):
			if controller.camera_rig.has_method("impulse_shake"):
				controller.camera_rig.impulse_shake(0.38, 0.14, Vector3(0.0, -0.10, 0.0), 0.25)
	)

	# t = 0.24s：第 2 拍火爆音效
	seq_tw.tween_interval(0.11)
	seq_tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		CombatSFX.play_resonance_beat(self, resonance_type, 2)
	)

	# t = 0.26s：第 2 拍烈焰爆开 —— 兑现共鸣高额伤害 + 重受击后仰硬直与清晰击退 + 相机重量 FOV 脉冲与沉重震屏
	seq_tw.tween_interval(0.02)
	seq_tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		var blast_targets: Array[Node3D] = []
		var seen: Dictionary = {}
		for old_t: Node3D in initial_targets:
			if is_instance_valid(old_t) and old_t.has_method("receive_hit"):
				var tid: int = old_t.get_instance_id()
				if not seen.has(tid):
					seen[tid] = true
					blast_targets.append(old_t)
		var live_center: Vector3 = center_target.global_position if is_instance_valid(center_target) else center_pos
		var refreshed: Array[Node3D] = _collect_resonance_targets(live_center, OVERLOAD_RESONANCE_RADIUS, center_target if is_instance_valid(center_target) else null)
		for ref_t: Node3D in refreshed:
			if is_instance_valid(ref_t):
				var tid2: int = ref_t.get_instance_id()
				if not seen.has(tid2):
					seen[tid2] = true
					blast_targets.append(ref_t)

		# 炽火白金高亮受击闪色（绝不泛紫）
		var blast_tint: Color = Color(1.0, 0.86, 0.58)
		var origin_from: Vector3 = controller.global_position if is_instance_valid(controller) else player_pos
		for t_node: Node3D in blast_targets:
			if not is_instance_valid(t_node):
				continue
			t_node.receive_hit(OVERLOAD_RESONANCE_DAMAGE)
			var push: Vector3 = t_node.global_position - live_center
			push.y = 0.0
			if push.length_squared() < 0.04:
				push = t_node.global_position - origin_from
				push.y = 0.0
			var push_dir: Vector3 = push.normalized() if push.length_squared() > 0.001 else Vector3.FORWARD
			if t_node.has_method("apply_heavy_blast_knockback"):
				t_node.apply_heavy_blast_knockback(push_dir, OVERLOAD_RESONANCE_KNOCKBACK, OVERLOAD_RESONANCE_STAGGER, 0.06, blast_tint, 22.0)
			else:
				if t_node.has_method("apply_stagger"):
					t_node.apply_stagger(OVERLOAD_RESONANCE_STAGGER)
				if t_node.has_method("apply_hit_reaction"):
					t_node.apply_hit_reaction(push_dir, OVERLOAD_RESONANCE_KNOCKBACK, 0.06, blast_tint)
			if t_node.has_method("apply_posture_damage"):
				t_node.apply_posture_damage(OVERLOAD_RESONANCE_POSTURE_DAMAGE)
			elif "posture" in t_node:
				var cur_posture: float = float(t_node.get("posture"))
				t_node.set("posture", maxf(0.0, cur_posture - OVERLOAD_RESONANCE_POSTURE_DAMAGE))

		if DisplayServer.get_name() != "headless":
			_apply_resonance_camera_blast_pulse()
	)

	# t = 0.30s：第 3 拍地环震荡音效
	seq_tw.tween_interval(0.04)
	seq_tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		CombatSFX.play_resonance_beat(self, resonance_type, 3)
	)

	elemental_resonance_triggered.emit(resonance_type, center_target, burst_pos)

func _resolve_resonance_host() -> Node:
	var host: Node = controller.get_parent() if is_instance_valid(controller) else null
	if not is_instance_valid(host) and get_tree() != null:
		host = get_tree().current_scene
	return host

func _apply_resonance_target_posture(t_node: Node3D, posture_dmg: float) -> void:
	if t_node.has_method("apply_posture_damage"):
		t_node.apply_posture_damage(posture_dmg)
	elif "posture" in t_node:
		var cur_posture: float = float(t_node.get("posture"))
		t_node.set("posture", maxf(0.0, cur_posture - posture_dmg))

## 1. 冰 + 火：「炽霜爆」（高额瞬时爆发伤害 + 短促受击硬直/微击退 + 高压蒸汽冲击）
func _trigger_fire_ice_resonance(center_target: Node3D) -> void:
	if not is_instance_valid(center_target):
		return
	var center_pos: Vector3 = center_target.global_position
	var burst_pos: Vector3 = center_pos + Vector3.UP * 1.02
	var player_pos: Vector3 = controller.global_position if is_instance_valid(controller) else center_pos
	resonance_hitstop_remaining = maxf(resonance_hitstop_remaining, FIRE_ICE_RESONANCE_HITSTOP)

	if DisplayServer.get_name() != "headless":
		var host: Node = _resolve_resonance_host()
		VFXFactory.spawn_resonance_burst(&"fire_ice", burst_pos, host, center_target)
		CombatSFX.play_resonance_beat(self, &"fire_ice", 1)

	var seq_tw: Tween = create_tween()
	seq_tw.set_ignore_time_scale(true)
	seq_tw.tween_interval(0.05)
	seq_tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		CombatSFX.play_resonance_beat(self, &"fire_ice", 2)
		var live_center: Vector3 = center_target.global_position if is_instance_valid(center_target) else center_pos
		var targets: Array[Node3D] = _collect_resonance_targets(live_center, FIRE_ICE_RESONANCE_RADIUS, center_target if is_instance_valid(center_target) else null)
		var origin_from: Vector3 = controller.global_position if is_instance_valid(controller) else player_pos
		var thermal_tint: Color = Color(1.0, 0.88, 0.64)
		for t_node: Node3D in targets:
			if not is_instance_valid(t_node):
				continue
			t_node.receive_hit(FIRE_ICE_RESONANCE_DAMAGE)
			var push: Vector3 = t_node.global_position - live_center
			push.y = 0.0
			if push.length_squared() < 0.04:
				push = t_node.global_position - origin_from
				push.y = 0.0
			var push_dir: Vector3 = push.normalized() if push.length_squared() > 0.001 else Vector3.FORWARD
			if t_node.has_method("apply_heavy_blast_knockback"):
				t_node.apply_heavy_blast_knockback(push_dir, FIRE_ICE_RESONANCE_KNOCKBACK, FIRE_ICE_RESONANCE_STAGGER, 0.055, thermal_tint, 18.0)
			else:
				if t_node.has_method("apply_stagger"):
					t_node.apply_stagger(FIRE_ICE_RESONANCE_STAGGER)
				if t_node.has_method("apply_hit_reaction"):
					t_node.apply_hit_reaction(push_dir, FIRE_ICE_RESONANCE_KNOCKBACK, 0.055, thermal_tint)
			_apply_resonance_target_posture(t_node, FIRE_ICE_RESONANCE_POSTURE_DAMAGE)
		if DisplayServer.get_name() != "headless":
			_apply_resonance_camera_blast_pulse()
	)
	elemental_resonance_triggered.emit(&"fire_ice", center_target, burst_pos)

## 2. 冰 + 雷：「寒雷碎甲」（中等范围震荡伤害 + 5.5s 碎甲易伤 +25% + 超导折线雷弧）
func _trigger_lightning_ice_resonance(center_target: Node3D) -> void:
	if not is_instance_valid(center_target):
		return
	var center_pos: Vector3 = center_target.global_position
	var burst_pos: Vector3 = center_pos + Vector3.UP * 1.05
	var player_pos: Vector3 = controller.global_position if is_instance_valid(controller) else center_pos
	resonance_hitstop_remaining = maxf(resonance_hitstop_remaining, LIGHTNING_ICE_RESONANCE_HITSTOP)

	if DisplayServer.get_name() != "headless":
		var host: Node = _resolve_resonance_host()
		VFXFactory.spawn_resonance_burst(&"lightning_ice", burst_pos, host, center_target)
		CombatSFX.play_resonance_beat(self, &"lightning_ice", 1)

	var seq_tw: Tween = create_tween()
	seq_tw.set_ignore_time_scale(true)
	seq_tw.tween_interval(0.05)
	seq_tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		CombatSFX.play_resonance_beat(self, &"lightning_ice", 2)
		var live_center: Vector3 = center_target.global_position if is_instance_valid(center_target) else center_pos
		var targets: Array[Node3D] = _collect_resonance_targets(live_center, LIGHTNING_ICE_RESONANCE_RADIUS, center_target if is_instance_valid(center_target) else null)
		var origin_from: Vector3 = controller.global_position if is_instance_valid(controller) else player_pos
		var ice_elec_tint: Color = Color(0.75, 0.92, 1.0)
		for t_node: Node3D in targets:
			if not is_instance_valid(t_node):
				continue
			t_node.receive_hit(LIGHTNING_ICE_RESONANCE_DAMAGE)
			if t_node.has_method("apply_armor_shatter"):
				t_node.apply_armor_shatter(LIGHTNING_ICE_ARMOR_SHATTER_DURATION, LIGHTNING_ICE_ARMOR_SHATTER_MULT)
			var push: Vector3 = t_node.global_position - live_center
			push.y = 0.0
			if push.length_squared() < 0.04:
				push = t_node.global_position - origin_from
				push.y = 0.0
			var push_dir: Vector3 = push.normalized() if push.length_squared() > 0.001 else Vector3.FORWARD
			if t_node.has_method("apply_stagger"):
				t_node.apply_stagger(LIGHTNING_ICE_RESONANCE_STAGGER)
			if t_node.has_method("apply_hit_reaction"):
				t_node.apply_hit_reaction(push_dir, LIGHTNING_ICE_RESONANCE_KNOCKBACK, 0.055, ice_elec_tint)
			_apply_resonance_target_posture(t_node, LIGHTNING_ICE_RESONANCE_POSTURE_DAMAGE)
		if DisplayServer.get_name() != "headless" and is_instance_valid(controller) and is_instance_valid(controller.camera_rig):
			if controller.camera_rig.has_method("impulse_shake"):
				controller.camera_rig.impulse_shake(0.76, 0.28, Vector3(0.0, -0.10, 0.0), 0.68)
			_apply_resonance_camera_blast_pulse()
	)
	elemental_resonance_triggered.emit(&"lightning_ice", center_target, burst_pos)

## 3. 冰 + 玄墨：「寒江雪」（立即 0.35s 凝滞 + 3.2s 强力迟缓 + 0.32s 后凝墨碎晶二段爆伤）
func _trigger_ink_ice_resonance(center_target: Node3D) -> void:
	if not is_instance_valid(center_target):
		return
	var center_pos: Vector3 = center_target.global_position
	var burst_pos: Vector3 = center_pos + Vector3.UP * 1.02
	var player_pos: Vector3 = controller.global_position if is_instance_valid(controller) else center_pos
	resonance_hitstop_remaining = maxf(resonance_hitstop_remaining, INK_ICE_RESONANCE_HITSTOP)

	if DisplayServer.get_name() != "headless":
		var host: Node = _resolve_resonance_host()
		VFXFactory.spawn_resonance_burst(&"ink_ice", burst_pos, host, center_target)
		CombatSFX.play_resonance_beat(self, &"ink_ice", 1)

	# 第一段（0.0s）：立即施加 0.35s 冻滞 + 3.2s 强力迟缓，并附带轻触凝墨冰封伤害
	var stage1_targets: Array[Node3D] = _collect_resonance_targets(center_pos, INK_ICE_RESONANCE_RADIUS, center_target)
	for t_node: Node3D in stage1_targets:
		if not is_instance_valid(t_node):
			continue
		t_node.receive_hit(INK_ICE_RESONANCE_STAGE1_DAMAGE)
		if t_node.has_method("apply_ink_frost_bind"):
			t_node.apply_ink_frost_bind(INK_ICE_RESONANCE_FREEZE_SEC, INK_ICE_RESONANCE_SLOW_DURATION, INK_ICE_RESONANCE_SLOW_SCALE)

	# 第二段（0.32s）：墨晶尖刺崩碎瞬间兑现二段爆伤 + 硬直击退
	var seq_tw: Tween = create_tween()
	seq_tw.set_ignore_time_scale(true)
	seq_tw.tween_interval(INK_ICE_RESONANCE_SHATTER_DELAY)
	seq_tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		CombatSFX.play_resonance_beat(self, &"ink_ice", 2)
		var live_center: Vector3 = center_target.global_position if is_instance_valid(center_target) else center_pos
		var stage2_targets: Array[Node3D] = []
		var seen: Dictionary = {}
		for old_t: Node3D in stage1_targets:
			if is_instance_valid(old_t) and old_t.has_method("receive_hit"):
				seen[old_t.get_instance_id()] = true
				stage2_targets.append(old_t)
		for ref_t: Node3D in _collect_resonance_targets(live_center, INK_ICE_RESONANCE_RADIUS, center_target if is_instance_valid(center_target) else null):
			if is_instance_valid(ref_t) and not seen.has(ref_t.get_instance_id()):
				seen[ref_t.get_instance_id()] = true
				stage2_targets.append(ref_t)
		var origin_from: Vector3 = controller.global_position if is_instance_valid(controller) else player_pos
		var ink_frost_tint: Color = Color(0.86, 0.93, 0.98)
		for t_node: Node3D in stage2_targets:
			if not is_instance_valid(t_node):
				continue
			t_node.receive_hit(INK_ICE_RESONANCE_STAGE2_DAMAGE)
			var push: Vector3 = t_node.global_position - live_center
			push.y = 0.0
			if push.length_squared() < 0.04:
				push = t_node.global_position - origin_from
				push.y = 0.0
			var push_dir: Vector3 = push.normalized() if push.length_squared() > 0.001 else Vector3.FORWARD
			if t_node.has_method("apply_heavy_blast_knockback"):
				t_node.apply_heavy_blast_knockback(push_dir, INK_ICE_RESONANCE_KNOCKBACK, INK_ICE_RESONANCE_STAGGER, 0.055, ink_frost_tint, 15.0)
			else:
				if t_node.has_method("apply_stagger"):
					t_node.apply_stagger(INK_ICE_RESONANCE_STAGGER)
				if t_node.has_method("apply_hit_reaction"):
					t_node.apply_hit_reaction(push_dir, INK_ICE_RESONANCE_KNOCKBACK, 0.055, ink_frost_tint)
			_apply_resonance_target_posture(t_node, INK_ICE_RESONANCE_POSTURE_DAMAGE)
		if DisplayServer.get_name() != "headless" and is_instance_valid(controller) and is_instance_valid(controller.camera_rig):
			_apply_resonance_camera_blast_pulse()
	)
	elemental_resonance_triggered.emit(&"ink_ice", center_target, burst_pos)

## 4. 火 + 玄墨：「焚墨爆」（高额瞬时范围爆伤 + 4.0s「焚烬灼烧」持续掉血）
func _trigger_fire_ink_resonance(center_target: Node3D) -> void:
	if not is_instance_valid(center_target):
		return
	var center_pos: Vector3 = center_target.global_position
	var burst_pos: Vector3 = center_pos + Vector3.UP * 1.02
	var player_pos: Vector3 = controller.global_position if is_instance_valid(controller) else center_pos
	resonance_hitstop_remaining = maxf(resonance_hitstop_remaining, FIRE_INK_RESONANCE_HITSTOP)

	if DisplayServer.get_name() != "headless":
		var host: Node = _resolve_resonance_host()
		VFXFactory.spawn_resonance_burst(&"fire_ink", burst_pos, host, center_target)
		CombatSFX.play_resonance_beat(self, &"fire_ink", 1)

	var seq_tw: Tween = create_tween()
	seq_tw.set_ignore_time_scale(true)
	seq_tw.tween_interval(0.05)
	seq_tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		CombatSFX.play_resonance_beat(self, &"fire_ink", 2)
		var live_center: Vector3 = center_target.global_position if is_instance_valid(center_target) else center_pos
		var targets: Array[Node3D] = _collect_resonance_targets(live_center, FIRE_INK_RESONANCE_RADIUS, center_target if is_instance_valid(center_target) else null)
		var origin_from: Vector3 = controller.global_position if is_instance_valid(controller) else player_pos
		var burn_ink_tint: Color = Color(1.0, 0.45, 0.12)
		for t_node: Node3D in targets:
			if not is_instance_valid(t_node):
				continue
			t_node.receive_hit(FIRE_INK_RESONANCE_DAMAGE)
			if t_node.has_method("apply_burn_ink_dot"):
				t_node.apply_burn_ink_dot(FIRE_INK_RESONANCE_DOT_DURATION, FIRE_INK_RESONANCE_DOT_DPS)
			var push: Vector3 = t_node.global_position - live_center
			push.y = 0.0
			if push.length_squared() < 0.04:
				push = t_node.global_position - origin_from
				push.y = 0.0
			var push_dir: Vector3 = push.normalized() if push.length_squared() > 0.001 else Vector3.FORWARD
			if t_node.has_method("apply_heavy_blast_knockback"):
				t_node.apply_heavy_blast_knockback(push_dir, FIRE_INK_RESONANCE_KNOCKBACK, FIRE_INK_RESONANCE_STAGGER, 0.055, burn_ink_tint, 18.0)
			else:
				if t_node.has_method("apply_stagger"):
					t_node.apply_stagger(FIRE_INK_RESONANCE_STAGGER)
				if t_node.has_method("apply_hit_reaction"):
					t_node.apply_hit_reaction(push_dir, FIRE_INK_RESONANCE_KNOCKBACK, 0.055, burn_ink_tint)
			_apply_resonance_target_posture(t_node, FIRE_INK_RESONANCE_POSTURE_DAMAGE)
		if DisplayServer.get_name() != "headless":
			_apply_resonance_camera_blast_pulse()
	)
	elemental_resonance_triggered.emit(&"fire_ink", center_target, burst_pos)

## 5. 雷 + 玄墨：「墨雷劫」（高额瞬时雷墨爆伤 + 0.5s 短促震慑打断 + 至多 2 名邻近目标链式墨雷弧 / 单敌 0.22s 二段余雷）
func _trigger_lightning_ink_resonance(center_target: Node3D) -> void:
	if not is_instance_valid(center_target):
		return
	var center_pos: Vector3 = center_target.global_position
	var burst_pos: Vector3 = center_pos + Vector3.UP * 1.05
	var player_pos: Vector3 = controller.global_position if is_instance_valid(controller) else center_pos
	resonance_hitstop_remaining = maxf(resonance_hitstop_remaining, LIGHTNING_INK_RESONANCE_HITSTOP)

	# 检索 5.5m 范围内除主目标外至多 2 名存活邻近敌人（按距离升序）
	var chain_candidates: Array[Node3D] = []
	var nearby_all: Array[Node3D] = _collect_resonance_targets(center_pos, LIGHTNING_INK_RESONANCE_CHAIN_RADIUS, center_target)
	for cand: Node3D in nearby_all:
		if not is_instance_valid(cand) or cand == center_target:
			continue
		if "health" in cand and float(cand.get("health")) <= 0.0:
			continue
		chain_candidates.append(cand)
	chain_candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(center_pos) < b.global_position.distance_squared_to(center_pos)
	)
	var chain_targets: Array[Node3D] = []
	for ci: int in range(mini(chain_candidates.size(), LIGHTNING_INK_RESONANCE_CHAIN_MAX_TARGETS)):
		chain_targets.append(chain_candidates[ci])

	if DisplayServer.get_name() != "headless":
		var host: Node = _resolve_resonance_host()
		VFXFactory.spawn_resonance_burst(&"lightning_ink", burst_pos, host, center_target)
		CombatSFX.play_resonance_beat(self, &"lightning_ink", 1)

	var seq_tw: Tween = create_tween()
	seq_tw.set_ignore_time_scale(true)
	seq_tw.tween_interval(0.06)
	seq_tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		CombatSFX.play_resonance_beat(self, &"lightning_ink", 2)
		var live_center: Vector3 = center_target.global_position if is_instance_valid(center_target) else center_pos
		var targets: Array[Node3D] = _collect_resonance_targets(live_center, LIGHTNING_INK_RESONANCE_RADIUS, center_target if is_instance_valid(center_target) else null)
		var origin_from: Vector3 = controller.global_position if is_instance_valid(controller) else player_pos
		var ink_elec_tint: Color = Color(0.76, 0.92, 1.0)
		for t_node: Node3D in targets:
			if not is_instance_valid(t_node):
				continue
			t_node.receive_hit(LIGHTNING_INK_RESONANCE_DAMAGE)
			if t_node.has_method("apply_lightning_stun_pulse"):
				t_node.apply_lightning_stun_pulse(LIGHTNING_INK_RESONANCE_STAGGER, 0.16, 0.24, ink_elec_tint)
			elif t_node.has_method("apply_stagger"):
				t_node.apply_stagger(LIGHTNING_INK_RESONANCE_STAGGER)
			var push: Vector3 = t_node.global_position - live_center
			push.y = 0.0
			if push.length_squared() < 0.04:
				push = t_node.global_position - origin_from
				push.y = 0.0
			var push_dir: Vector3 = push.normalized() if push.length_squared() > 0.001 else Vector3.FORWARD
			if t_node.has_method("apply_hit_reaction"):
				t_node.apply_hit_reaction(push_dir, LIGHTNING_INK_RESONANCE_KNOCKBACK, 0.05, ink_elec_tint)
			_apply_resonance_target_posture(t_node, LIGHTNING_INK_RESONANCE_POSTURE_DAMAGE)

		# 若存在邻近目标：立刻传导至多 2 道链式黑白墨雷弧并造成次级伤害
		if not chain_targets.is_empty():
			var host_c: Node = _resolve_resonance_host()
			var chain_from: Vector3 = live_center + Vector3.UP * 1.15
			for ct: Node3D in chain_targets:
				if not is_instance_valid(ct):
					continue
				if "health" in ct and float(ct.get("health")) <= 0.0:
					continue
				if DisplayServer.get_name() != "headless" and is_instance_valid(host_c):
					VFXFactory.spawn_resonance_lightning_ink_chain_arc(host_c, chain_from, ct.global_position + Vector3.UP * 1.15)
				ct.receive_hit(LIGHTNING_INK_RESONANCE_CHAIN_DAMAGE)
				if ct.has_method("apply_lightning_stun_pulse"):
					ct.apply_lightning_stun_pulse(0.38, 0.12, 0.18, ink_elec_tint)
				elif ct.has_method("apply_stagger"):
					ct.apply_stagger(0.38)
				_apply_resonance_target_posture(ct, LIGHTNING_INK_RESONANCE_POSTURE_DAMAGE * 0.55)

		if DisplayServer.get_name() != "headless" and is_instance_valid(controller) and is_instance_valid(controller.camera_rig):
			if controller.camera_rig.has_method("impulse_shake"):
				controller.camera_rig.impulse_shake(0.78, 0.28, Vector3(0.0, -0.11, 0.0), 0.70)
			_apply_resonance_camera_blast_pulse()
	)

	# 若场上仅 1 名敌人（无邻近传导目标）：0.22s 后于同一目标身上补劈一道精悍的二段余雷
	if chain_targets.is_empty():
		var solo_tw: Tween = create_tween()
		solo_tw.set_ignore_time_scale(true)
		solo_tw.tween_interval(LIGHTNING_INK_RESONANCE_SOLO_SECOND_DELAY)
		solo_tw.tween_callback(func() -> void:
			if not is_instance_valid(self) or not is_instance_valid(center_target):
				return
			if "health" in center_target and float(center_target.get("health")) <= 0.0:
				return
			var strike_pos: Vector3 = center_target.global_position + Vector3.UP * 1.05
			if DisplayServer.get_name() != "headless":
				var host_s: Node = _resolve_resonance_host()
				VFXFactory.spawn_resonance_lightning_ink_second_strike(host_s, strike_pos, center_target)
				CombatSFX.play_resonance_beat(self, &"lightning_ink", 3)
			center_target.receive_hit(LIGHTNING_INK_RESONANCE_SOLO_SECOND_DAMAGE)
			if center_target.has_method("apply_lightning_stun_pulse"):
				center_target.apply_lightning_stun_pulse(0.36, 0.10, 0.16, Color(0.82, 0.95, 1.0))
			_apply_resonance_target_posture(center_target, LIGHTNING_INK_RESONANCE_POSTURE_DAMAGE * 0.5)
		)

	elemental_resonance_triggered.emit(&"lightning_ink", center_target, burst_pos)

func record_executed_skill(skill: Node, cast_position: Vector3, cast_direction: Vector3) -> void:
	if skill == null:
		return
	var skill_id: StringName = skill.get_skill_id() if skill.has_method("get_skill_id") else StringName(skill.name)
	var elem: StringName = skill.element_type if "element_type" in skill else &"none"
	var wpn_id: StringName = current_weapon.weapon_id if current_weapon != null else &""
	last_executed_skill_record = {
		"skill_id": skill_id,
		"element_type": elem,
		"weapon_id": wpn_id,
		"cast_position": cast_position,
		"cast_direction": cast_direction,
		"timestamp": combat_clock,
	}

func _on_weapon_hit_dealt(target: Node3D, _pos: Vector3, dealt_damage: float) -> void:
	if weapon != null and weapon.attack_owner == null:
		notify_hit_landed(target, dealt_damage, &"none", false, &"")

func _get_combo_count() -> int:
	return current_combo_ends.size() if not current_combo_ends.is_empty() else SWING_ENDS.size()

func _get_swing_end(stage: int) -> float:
	if not current_combo_ends.is_empty():
		return current_combo_ends[clampi(stage, 0, current_combo_ends.size() - 1)]
	return SWING_ENDS[clampi(stage, 0, SWING_ENDS.size() - 1)]

func _get_hit_window(stage: int) -> Vector2:
	if not current_hit_windows.is_empty():
		return current_hit_windows[clampi(stage, 0, current_hit_windows.size() - 1)]
	return HIT_WINDOWS[clampi(stage, 0, HIT_WINDOWS.size() - 1)]

func _get_damage_mult(stage: int) -> float:
	if not current_light_damage_mult.is_empty():
		return current_light_damage_mult[clampi(stage, 0, current_light_damage_mult.size() - 1)]
	return LIGHT_DAMAGE_MULT[clampi(stage, 0, LIGHT_DAMAGE_MULT.size() - 1)]

func _get_stagger(stage: int) -> float:
	if not current_light_stagger.is_empty():
		return current_light_stagger[clampi(stage, 0, current_light_stagger.size() - 1)]
	return LIGHT_STAGGER[clampi(stage, 0, LIGHT_STAGGER.size() - 1)]

func _get_knockback(stage: int) -> float:
	if not current_light_knockback.is_empty():
		return current_light_knockback[clampi(stage, 0, current_light_knockback.size() - 1)]
	return LIGHT_KNOCKBACK[clampi(stage, 0, LIGHT_KNOCKBACK.size() - 1)]

func _get_hitstop(stage: int) -> float:
	if not current_light_hitstop.is_empty():
		return current_light_hitstop[clampi(stage, 0, current_light_hitstop.size() - 1)]
	return LIGHT_HITSTOP[clampi(stage, 0, LIGHT_HITSTOP.size() - 1)]

func _get_player_hitstop(stage: int) -> float:
	if in_dodge_attack and current_weapon != null:
		return current_weapon.dodge_attack_player_hitstop
	if not current_light_player_hitstop.is_empty():
		return current_light_player_hitstop[clampi(stage, 0, current_light_player_hitstop.size() - 1)]
	return LIGHT_PLAYER_HITSTOP[clampi(stage, 0, LIGHT_PLAYER_HITSTOP.size() - 1)]

func _get_lunge_window(stage: int) -> Vector2:
	if not current_light_lunge_windows.is_empty():
		return current_light_lunge_windows[clampi(stage, 0, current_light_lunge_windows.size() - 1)]
	return LIGHT_LUNGE_WINDOWS[clampi(stage, 0, LIGHT_LUNGE_WINDOWS.size() - 1)]

func _get_lunge_speed(stage: int) -> float:
	if not current_light_lunge_speeds.is_empty():
		return current_light_lunge_speeds[clampi(stage, 0, current_light_lunge_speeds.size() - 1)]
	return LIGHT_LUNGE_SPEEDS[clampi(stage, 0, LIGHT_LUNGE_SPEEDS.size() - 1)]

func _get_tint(stage: int) -> Color:
	if not current_light_tints.is_empty():
		return current_light_tints[clampi(stage, 0, current_light_tints.size() - 1)]
	return LIGHT_TINTS[clampi(stage, 0, LIGHT_TINTS.size() - 1)]

func _is_long_blade_equipped() -> bool:
	return current_weapon != null and current_weapon.weapon_id == &"long_blade"

func _is_zanbato_equipped() -> bool:
	return current_weapon != null and current_weapon.weapon_id == &"zanbato"

func _sync_stage_hitbox_reach(stage: int, is_dodge_atk := false) -> void:
	if weapon == null or current_weapon == null:
		return
	var target_len := current_weapon.blade_length
	var target_rad := current_weapon.hit_radius
	if _is_long_blade_equipped() and not is_dodge_atk:
		var lb_stage := clampi(stage, 0, LongBladeComboBuilder.BLADE_LENGTH_SCALES.size() - 1)
		var len_scale: float = float(LongBladeComboBuilder.BLADE_LENGTH_SCALES[lb_stage])
		var rad_scale: float = [1.15, 1.25, 1.38, 1.48][lb_stage]
		target_len = current_weapon.blade_length * len_scale
		target_rad = current_weapon.hit_radius * rad_scale
	weapon.blade_length = target_len
	weapon.hit_radius = target_rad

func _resolve_skill_script_path(binding_value: Variant) -> String:
	var raw := String(binding_value).strip_edges()
	if raw.is_empty():
		return ""
	if raw.begins_with("res://"):
		return raw
	return String(SKILL_ID_TO_SCRIPT.get(raw, ""))

func _ensure_skill_installed(script_path: String) -> Node:
	if script_path.is_empty():
		return null
	if _installed_skills.has(script_path) and is_instance_valid(_installed_skills[script_path]):
		return _installed_skills[script_path]
	var script_res := load(script_path) as Script
	if script_res == null:
		push_warning("PlayerCombat: failed to load skill script: %s" % script_path)
		return null
	var skill_node: Node = script_res.new()
	var node_name := script_path.get_file().get_basename().to_pascal_case()
	skill_node.name = node_name
	add_child(skill_node)
	if skill_node.has_method("install") and anim_clips != null:
		skill_node.install(self, anim_clips)
		if "action" in skill_node and not String(skill_node.action).is_empty():
			var anim_name := String(skill_node.action)
			if anim_clips.has_animation(anim_name):
				apply_grip_to_clip(anim_clips.get_animation(anim_name))
	_installed_skills[script_path] = skill_node
	_sync_named_skill_alias(skill_node)
	return skill_node

func _sync_named_skill_alias(skill_node: Node) -> void:
	if skill_node == null:
		return
	var act := String(skill_node.action) if "action" in skill_node else ""
	match act:
		"dash_slash":
			dash_slash = skill_node
		"spin_slash":
			spin_slash = skill_node
		"energy_thrust":
			energy_thrust = skill_node
		"frost_sword_rain":
			frost_sword_rain = skill_node
		"moon_cleave":
			moon_cleave = skill_node
		"azure_dragon":
			azure_dragon = skill_node
		"phantom_blade_dance":
			phantom_blade_dance = skill_node

func _normalize_slot_key(raw_slot: String) -> String:
	var upper: String = raw_slot.strip_edges().to_upper()
	if LEGACY_SLOT_REMAP.has(upper):
		return String(LEGACY_SLOT_REMAP[upper])
	return upper


func _ensure_weapon_element_bucket(data: WeaponData) -> Dictionary:
	if data == null:
		return {"1": &"none", "2": &"none", "3": &"none", "4": &"none"}
	var wpn_id: StringName = data.weapon_id if data.weapon_id != &"" else StringName(data.resource_path)
	if not _weapon_slot_elements.has(wpn_id):
		var bucket: Dictionary = {}
		for slot: String in CORE_SKILL_SLOTS:
			bucket[slot] = data.get_slot_element(slot)
		_weapon_slot_elements[wpn_id] = bucket
	return _weapon_slot_elements[wpn_id] as Dictionary


func get_skill_slot_element(slot: String, weapon_data: WeaponData = null) -> StringName:
	var target_weapon: WeaponData = weapon_data if weapon_data != null else current_weapon
	var norm_slot: String = _normalize_slot_key(slot)
	if target_weapon == null:
		return &"none"
	var bucket: Dictionary = _ensure_weapon_element_bucket(target_weapon)
	return WeaponDataScript.normalize_element_type(bucket.get(norm_slot, &"none"))


func set_skill_slot_element(slot: String, element_type: StringName, weapon_data: WeaponData = null) -> void:
	var target_weapon: WeaponData = weapon_data if weapon_data != null else current_weapon
	if target_weapon == null:
		return
	var norm_slot: String = _normalize_slot_key(slot)
	var normalized_elem: StringName = WeaponDataScript.normalize_element_type(element_type)
	var bucket: Dictionary = _ensure_weapon_element_bucket(target_weapon)
	bucket[norm_slot] = normalized_elem
	target_weapon.set_slot_element(norm_slot, normalized_elem)
	if target_weapon == current_weapon:
		var skill_node: Node = active_skill_slots.get(norm_slot, null) as Node
		if is_instance_valid(skill_node):
			if skill_node.has_method("set_element_type"):
				skill_node.set_element_type(normalized_elem)
			elif "element_type" in skill_node:
				skill_node.set("element_type", normalized_elem)
			if "effects" in skill_node and is_instance_valid(skill_node.effects) and "element_type" in skill_node.effects:
				skill_node.effects.element_type = normalized_elem
	skill_slot_element_changed.emit(target_weapon.weapon_id, norm_slot, normalized_elem)


func clear_all_slot_elements() -> void:
	for wpn: WeaponData in weapon_loadout:
		if wpn == null:
			continue
		for slot: String in CORE_SKILL_SLOTS:
			set_skill_slot_element(slot, &"none", wpn)


func get_current_weapon_id() -> StringName:
	if current_weapon != null and current_weapon.weapon_id != &"":
		return current_weapon.weapon_id
	return &"straight_sword"


func get_skill_slot_display_name(slot: String) -> String:
	var norm_slot: String = _normalize_slot_key(slot)
	var skill_node: Node = active_skill_slots.get(norm_slot, null) as Node
	if is_instance_valid(skill_node):
		var sid: String = String(skill_node.get_skill_id()) if skill_node.has_method("get_skill_id") else String(skill_node.name)
		if SKILL_DISPLAY_NAMES.has(sid):
			return String(SKILL_DISPLAY_NAMES[sid])
		return sid
	return "空槽位"


func get_skill_slot_short_name(slot: String) -> String:
	var norm_slot: String = _normalize_slot_key(slot)
	var skill_node: Node = active_skill_slots.get(norm_slot, null) as Node
	if is_instance_valid(skill_node):
		var sid: String = String(skill_node.get_skill_id()) if skill_node.has_method("get_skill_id") else String(skill_node.name)
		if SKILL_SHORT_NAMES.has(sid):
			return String(SKILL_SHORT_NAMES[sid])
		var full_name: String = get_skill_slot_display_name(norm_slot)
		return full_name.substr(0, mini(2, full_name.length()))
	return "--"


func get_current_weapon_name() -> String:
	if current_weapon != null and not current_weapon.display_name.is_empty():
		return current_weapon.display_name
	return "青冥直剑"


func set_ui_input_blocked(blocked: bool) -> void:
	ui_input_blocked = blocked
	if blocked:
		clear_input_buffer()
		_clear_deflect_followup_window()
	if is_instance_valid(controller):
		if "ui_input_blocked" in controller:
			controller.set("ui_input_blocked", blocked)
		if is_instance_valid(controller.camera_rig) and "input_blocked" in controller.camera_rig:
			controller.camera_rig.set("input_blocked", blocked)


func _apply_weapon_skill_bindings(data: WeaponData) -> void:
	active_skill_slots.clear()
	_slot_script_paths.clear()
	active_regular_skills.clear()
	active_ultimate_skills.clear()
	active_deflect_skill = null
	if data == null:
		return

	var normalized_bindings: Dictionary = {}
	for raw_key: Variant in data.skill_bindings.keys():
		var slot: String = _normalize_slot_key(String(raw_key))
		if not normalized_bindings.has(slot):
			normalized_bindings[slot] = data.skill_bindings[raw_key]

	var elem_bucket: Dictionary = _ensure_weapon_element_bucket(data)
	for slot: String in SKILL_SLOT_ORDER:
		if not normalized_bindings.has(slot):
			continue
		var script_path: String = _resolve_skill_script_path(normalized_bindings[slot])
		if script_path.is_empty():
			continue
		var skill_node: Node = _ensure_skill_installed(script_path)
		if skill_node == null:
			continue
		active_skill_slots[slot] = skill_node
		_slot_script_paths[slot] = script_path
		var slot_elem: StringName = WeaponDataScript.normalize_element_type(elem_bucket.get(slot, &"none"))
		if skill_node.has_method("set_element_type"):
			skill_node.set_element_type(slot_elem)
		elif "element_type" in skill_node:
			skill_node.set("element_type", slot_elem)
		if bool(skill_node.is_ultimate):
			active_ultimate_skills.append(skill_node)
		else:
			active_regular_skills.append(skill_node)

	var deflect_path: String = ""
	if normalized_bindings.has("RMB"):
		deflect_path = _resolve_skill_script_path(normalized_bindings["RMB"])
	elif normalized_bindings.has("DEFLECT"):
		deflect_path = _resolve_skill_script_path(normalized_bindings["DEFLECT"])
	if deflect_path.is_empty():
		deflect_path = DEFAULT_DEFLECT_SCRIPT_PATH
	var deflect_node: Node = _ensure_skill_installed(deflect_path)
	if deflect_node != null:
		active_deflect_skill = deflect_node
		active_skill_slots["RMB"] = deflect_node
		_slot_script_paths["RMB"] = deflect_path

	for slot_key: Variant in normalized_bindings.keys():
		var slot: String = String(slot_key)
		if slot == "RMB" or slot == "DEFLECT" or active_skill_slots.has(slot):
			continue
		var script_path: String = _resolve_skill_script_path(normalized_bindings[slot_key])
		if script_path.is_empty():
			continue
		var skill_node: Node = _ensure_skill_installed(script_path)
		if skill_node == null:
			continue
		active_skill_slots[slot] = skill_node
		_slot_script_paths[slot] = script_path
		if bool(skill_node.is_ultimate):
			active_ultimate_skills.append(skill_node)
		else:
			active_regular_skills.append(skill_node)

func _register_weapon_animation(anim_name: String, anim: Animation, two_handed := false) -> void:
	if anim_clips == null or anim == null:
		return
	var lib := anim_clips.get_animation_library("")
	if not lib.has_animation(anim_name):
		var dup := anim.duplicate() as Animation
		dup.loop_mode = Animation.LOOP_NONE
		apply_grip_to_clip(dup)
		if two_handed:
			apply_two_hand_grip_to_clip(dup)
		lib.add_animation(anim_name, dup)

func equip_weapon(new_weapon: WeaponData) -> bool:
	if new_weapon == null or weapon == null:
		return false

	# 1. 安全中止当前正在进行的技能或普攻，避免特效残留与状态卡死
	clear_input_buffer()
	_clear_deflect_followup_window()
	_interrupt_parry_slowmo(parry_dodge_recover_duration, ParryRecoverEase.EASE_OUT)
	CombatSFX.recover_parry_audio_vacuum(self, parry_audio_lowpass_dodge_recover_duration)
	_release_parry_fov_focus(parry_fov_dodge_out_duration)
	deflect_window_remaining = 0.0
	deflect_invuln_remaining = 0.0
	deflect_cooldown_remaining = 0.0
	var active_skill := get_active_skill()
	if active_skill != null:
		active_skill.cancel(false, CANCEL_TO_SKILL_XFADE)
	if weapon.attacking:
		finish(CANCEL_TO_SKILL_XFADE)
	else:
		combo_grace_remaining = 0.0
		dodge_preserves_combo = false
		in_dodge_attack = false
		dodge_attack_window_remaining = 0.0
		light_hitstop_remaining = 0.0
		light_hitstop_used = false
		light_hit_pending = false
		light_hit_confirmed = false

	# 2. 安全卸载旧武器模型并替换为新武器模型，刷新碰撞体引用与手部挂点偏移
	current_weapon = new_weapon
	var loadout_idx := weapon_loadout.find(new_weapon)
	if loadout_idx >= 0:
		current_weapon_index = loadout_idx
	if not String(new_weapon.weapon_id).is_empty():
		weapon.name = String(new_weapon.weapon_id).to_pascal_case()
	weapon_model = weapon.apply_weapon_data(new_weapon)
	VFXFactory.set_weapon_fire_coat(weapon, false)
	sprint_grip_blend = 0.0
	weapon.position = new_weapon.hand_offset_position
	weapon.basis = new_weapon.get_hand_basis()
	if controller != null and controller.visual != null and controller.visual.has_meta("_cached_ghost_sword_mesh"):
		controller.visual.remove_meta("_cached_ghost_sword_mesh")

	# 3. 同步武器战斗参数、普攻连段动画与手感配置
	allow_dodge_preserve_combo = new_weapon.dodge_preserves_combo
	sprint_grip_enabled = new_weapon.sprint_grip_enabled
	sprint_grip_rotation_deg = new_weapon.sprint_grip_rotation_deg

	var is_two_handed := new_weapon.weapon_id == &"zanbato"
	var idle_clip: Animation = anim_clips.get_animation("idle") if (anim_clips != null and anim_clips.has_animation("idle")) else null
	if light_attack_node != null:
		if new_weapon.combo_animation != null:
			var combo_anim_name := "combo_" + String(new_weapon.weapon_id)
			var combo_src: Animation = new_weapon.combo_animation
			if new_weapon.weapon_id == &"long_blade":
				combo_src = LongBladeComboBuilder.build_combo_clip(combo_src, idle_clip)
			_register_weapon_animation(combo_anim_name, combo_src, is_two_handed)
			light_attack_node.animation = combo_anim_name
		else:
			light_attack_node.animation = "Sword_Combo_Playback"

	dodge_attack_cancel_profile = null
	if dodge_attack_anim_node != null and new_weapon.dodge_attack_animation != null:
		var dodge_anim_name := "dodge_attack_" + String(new_weapon.weapon_id)
		var dodge_src: Animation = new_weapon.dodge_attack_animation
		_register_weapon_animation(dodge_anim_name, dodge_src, is_two_handed)
		dodge_attack_anim_node.animation = dodge_anim_name
		if new_weapon.dodge_attack_cancel_profile != null:
			dodge_attack_cancel_profile = new_weapon.dodge_attack_cancel_profile.duplicate()
		else:
			dodge_attack_cancel_profile = CancelProfile.create(0.36, 0.38, 0.40, 0.42, true, Vector2.ZERO)

	light_cancel_profiles.clear()
	if not new_weapon.combo_cancel_profiles.is_empty():
		for profile in new_weapon.combo_cancel_profiles:
			if profile != null:
				light_cancel_profiles.append(profile.duplicate())
	else:
		light_cancel_profiles = SwordFiveComboBuilder.build_cancel_profiles()

	current_combo_ends.clear()
	for v in (new_weapon.combo_swing_ends if not new_weapon.combo_swing_ends.is_empty() else SWING_ENDS):
		current_combo_ends.append(float(v))

	current_hit_windows.clear()
	for w in (new_weapon.combo_hit_windows if not new_weapon.combo_hit_windows.is_empty() else HIT_WINDOWS):
		current_hit_windows.append(w)

	current_light_damage_mult.clear()
	for m in (new_weapon.combo_damage_multipliers if not new_weapon.combo_damage_multipliers.is_empty() else LIGHT_DAMAGE_MULT):
		current_light_damage_mult.append(float(m))

	current_light_stagger.clear()
	for s in (new_weapon.combo_stagger if not new_weapon.combo_stagger.is_empty() else LIGHT_STAGGER):
		current_light_stagger.append(float(s))

	current_light_knockback.clear()
	for kb in (new_weapon.combo_knockback if not new_weapon.combo_knockback.is_empty() else LIGHT_KNOCKBACK):
		current_light_knockback.append(float(kb))

	current_light_hitstop.clear()
	for hs in (new_weapon.combo_hitstop if not new_weapon.combo_hitstop.is_empty() else LIGHT_HITSTOP):
		current_light_hitstop.append(float(hs))

	current_light_player_hitstop.clear()
	for phs in (new_weapon.combo_player_hitstop if not new_weapon.combo_player_hitstop.is_empty() else LIGHT_PLAYER_HITSTOP):
		current_light_player_hitstop.append(float(phs))

	current_light_lunge_windows.clear()
	for lw in (new_weapon.combo_lunge_windows if not new_weapon.combo_lunge_windows.is_empty() else LIGHT_LUNGE_WINDOWS):
		current_light_lunge_windows.append(lw)

	current_light_lunge_speeds.clear()
	for ls in (new_weapon.combo_lunge_speeds if not new_weapon.combo_lunge_speeds.is_empty() else LIGHT_LUNGE_SPEEDS):
		current_light_lunge_speeds.append(float(ls))

	current_light_tints.clear()
	for tint in (new_weapon.combo_tints if not new_weapon.combo_tints.is_empty() else LIGHT_TINTS):
		current_light_tints.append(tint)

	# 4. 刷新技能槽位映射并同步武器节点引用
	_apply_weapon_skill_bindings(new_weapon)
	for skill_node: Node in _installed_skills.values():
		if is_instance_valid(skill_node) and skill_node.has_method("rebind_weapon"):
			skill_node.rebind_weapon(weapon)

	_sync_buffer_mirrors()
	weapon_equipped.emit(new_weapon)
	return true

func can_switch_weapon() -> bool:
	if controller != null and controller.dodging:
		return false
	if get_active_skill() != null or (weapon != null and weapon.attacking):
		return (
			can_cancel_current_action(CancelProfile.Intent.MOVE)
			or can_cancel_current_action(CancelProfile.Intent.SKILL)
		)
	return true

func request_weapon_switch(new_weapon: WeaponData) -> bool:
	if new_weapon == null or new_weapon == current_weapon:
		return false
	if can_switch_weapon():
		return equip_weapon(new_weapon)
	buffer_intent(CancelProfile.Intent.WEAPON_SWITCH, null, -1.0, new_weapon)
	return false

func switch_weapon_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= weapon_loadout.size():
		return false
	return request_weapon_switch(weapon_loadout[slot_index])

func cycle_weapon() -> bool:
	if weapon_loadout.size() < 2:
		return false
	var next_idx := (current_weapon_index + 1) % weapon_loadout.size()
	return request_weapon_switch(weapon_loadout[next_idx])

func get_skill_for_slot(slot: String) -> Node:
	return active_skill_slots.get(slot, null) as Node

func on_weapon_hit_confirmed(_pos: Vector3) -> void:
	if weapon.attack_owner != null:
		return
	var stage := clampi(weapon.combo_index, 0, _get_combo_count() - 1)
	if not light_hitstop_used:
		light_hitstop_used = true
		light_hitstop_remaining = _get_player_hitstop(stage)
	light_hit_pending = true
	if light_hitstop_remaining <= 0.0:
		light_hit_confirmed = true
	if DisplayServer.get_name() != "headless" and is_instance_valid(controller.camera_rig):
		var forward: Vector3 = -controller.visual.global_basis.z
		if _is_zanbato_equipped():
			var zb_stage := clampi(stage, 0, 2)
			if controller.camera_rig.has_method("impulse_shake"):
				var shake_amp: float = 0.36 if in_dodge_attack else [0.34, 0.54, 1.08][zb_stage]
				var shake_dur: float = 0.14 if in_dodge_attack else [0.14, 0.19, 0.34][zb_stage]
				var push_mag: float = 0.065 if in_dodge_attack else [0.065, 0.11, 0.22][zb_stage]
				var roll_mag: float = 0.50 if in_dodge_attack else [0.46, 0.80, 1.62][zb_stage]
				var punch_vec: Vector3 = forward * push_mag
				if not in_dodge_attack and zb_stage == 2:
					punch_vec += Vector3(0.0, -0.08, 0.0)
				controller.camera_rig.impulse_shake(shake_amp, shake_dur, punch_vec, roll_mag)
			if controller.camera_rig.has_method("impulse_fov"):
				if not in_dodge_attack and zb_stage == 1:
					controller.camera_rig.impulse_fov(-2.8, 0.04, 0.22)
				elif not in_dodge_attack and zb_stage == 2:
					controller.camera_rig.impulse_fov(-6.2, 0.035, 0.34)
		elif _is_long_blade_equipped():
			var lb_stage := clampi(stage, 0, 3)
			if controller.camera_rig.has_method("impulse_shake"):
				var shake_amp: float = 0.24 if in_dodge_attack else [0.20, 0.24, 0.38, 0.62][lb_stage]
				var shake_dur: float = 0.11 if in_dodge_attack else [0.10, 0.11, 0.15, 0.24][lb_stage]
				var push_mag: float = 0.045 if in_dodge_attack else [0.036, 0.046, 0.075, 0.13][lb_stage]
				var roll_mag: float = 0.34 if in_dodge_attack else [0.26, 0.34, 0.56, 0.94][lb_stage]
				controller.camera_rig.impulse_shake(shake_amp, shake_dur, forward * push_mag, roll_mag)
			if controller.camera_rig.has_method("impulse_fov"):
				if not in_dodge_attack and lb_stage == 2:
					controller.camera_rig.impulse_fov(-2.0, 0.035, 0.16)
				elif not in_dodge_attack and lb_stage == 3:
					controller.camera_rig.impulse_fov(-4.2, 0.032, 0.24)
		else:
			var s_idx := clampi(stage, 0, 4)
			if controller.camera_rig.has_method("impulse_shake"):
				var shake_amp: float = [0.13, 0.17, 0.23, 0.40, 0.68][s_idx]
				var shake_dur: float = [0.08, 0.10, 0.12, 0.17, 0.26][s_idx]
				var push_mag: float = [0.020, 0.028, 0.038, 0.072, 0.128][s_idx]
				var roll_mag: float = [0.14, 0.22, 0.30, 0.58, 1.04][s_idx]
				controller.camera_rig.impulse_shake(shake_amp, shake_dur, forward * push_mag, roll_mag)
			if s_idx >= 3 and controller.camera_rig.has_method("impulse_fov"):
				if s_idx == 3:
					controller.camera_rig.impulse_fov(-2.2, 0.04, 0.18)
				else:
					controller.camera_rig.impulse_fov(-4.8, 0.035, 0.28)

func _get_light_assist_range() -> float:
	if _is_zanbato_equipped():
		return LIGHT_ASSIST_RANGE_ZANBATO
	if _is_long_blade_equipped():
		return LIGHT_ASSIST_RANGE_BLADE
	return LIGHT_ASSIST_RANGE_SWORD

func _get_light_stop_distance() -> float:
	if _is_zanbato_equipped():
		return LIGHT_STOP_DIST_ZANBATO
	if _is_long_blade_equipped():
		return LIGHT_STOP_DIST_BLADE
	return LIGHT_STOP_DIST_SWORD

func _is_valid_assist_target(node: Node) -> bool:
	if not (node is Node3D) or not is_instance_valid(node):
		return false
	if not node.has_method("receive_hit"):
		return false
	if "health" in node and float(node.get("health")) <= 0.0:
		return false
	if "finished_round" in node and bool(node.get("finished_round")):
		return false
	return true

func find_combat_assist_target(max_range: float, cone_deg: float, prefer_dir: Vector3 = Vector3.ZERO) -> Node3D:
	if not is_instance_valid(controller) or not is_instance_valid(controller.visual):
		return null
	var origin: Vector3 = controller.global_position
	var ref_dir: Vector3 = Vector3(prefer_dir.x, 0.0, prefer_dir.z)
	if ref_dir.length_squared() < 0.0025:
		ref_dir = -controller.visual.global_basis.z
		ref_dir.y = 0.0
	if ref_dir.length_squared() < 0.0001:
		ref_dir = Vector3.FORWARD
	ref_dir = ref_dir.normalized()
	var min_dot: float = cos(deg_to_rad(clampf(cone_deg, 10.0, 180.0)))
	var max_dist_sq: float = max_range * max_range

	var candidates: Array[Node3D] = []
	var seen: Dictionary = {}
	var st: SceneTree = get_tree()
	if st != null:
		for n: Node in st.get_nodes_in_group("enemies"):
			if _is_valid_assist_target(n):
				var n3: Node3D = n as Node3D
				var tid: int = n3.get_instance_id()
				if not seen.has(tid):
					seen[tid] = true
					candidates.append(n3)
	var world: World3D = controller.get_world_3d()
	if world != null:
		var sphere: SphereShape3D = SphereShape3D.new()
		sphere.radius = max_range
		var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		q.shape = sphere
		q.transform = Transform3D(Basis.IDENTITY, origin + Vector3.UP * 0.9)
		q.collision_mask = 4
		q.collide_with_bodies = true
		q.collide_with_areas = true
		for hit_info: Dictionary in world.direct_space_state.intersect_shape(q, 24):
			var col: Object = hit_info.get("collider", null)
			if col is Node and _is_valid_assist_target(col as Node):
				var n3: Node3D = col as Node3D
				var tid: int = n3.get_instance_id()
				if not seen.has(tid):
					seen[tid] = true
					candidates.append(n3)

	var best: Node3D = null
	var best_score: float = INF
	for cand: Node3D in candidates:
		var to_t: Vector3 = cand.global_position - origin
		to_t.y = 0.0
		var dist_sq: float = to_t.length_squared()
		if dist_sq > max_dist_sq:
			continue
		var dist: float = sqrt(dist_sq)
		var dot_val: float = 1.0 if dist < 0.35 else ref_dir.dot(to_t / dist)
		if dot_val < min_dot:
			continue
		var score: float = dist - dot_val * 0.85
		if score < best_score:
			best_score = score
			best = cand
	return best

func _compute_light_stage_speed_scale(stage: int, stage_elapsed: float) -> float:
	# 注入「蓄 -> 爆 -> 收」分段变速节奏，告别全程匀速挥舞的木偶感
	var hit_win: Vector2 = _get_hit_window(stage)
	var rel_start: float = maxf(0.03, hit_win.x - swing_started_at)
	var rel_end: float = maxf(rel_start + 0.06, hit_win.y - swing_started_at)
	var is_finisher: bool = stage >= _get_combo_count() - 1

	var windup_rate: float = 0.95
	var burst_rate: float = 1.20
	var recovery_rate: float = 1.04
	if _is_zanbato_equipped():
		windup_rate = 0.78 if is_finisher else 0.84
		burst_rate = 1.38 if is_finisher else 1.30
		recovery_rate = 0.96
	elif _is_long_blade_equipped():
		windup_rate = 0.88 if is_finisher else 0.91
		burst_rate = 1.28 if is_finisher else 1.23
		recovery_rate = 1.00
	else:
		windup_rate = 0.92 if is_finisher else 0.96
		burst_rate = 1.24 if is_finisher else 1.18
		recovery_rate = 1.04

	if stage_elapsed < rel_start:
		var u_in: float = smoothstep(maxf(0.0, rel_start - 0.055), rel_start, stage_elapsed)
		return lerpf(windup_rate, burst_rate, u_in)
	if stage_elapsed <= rel_end:
		return burst_rate
	var u_out: float = smoothstep(rel_end, rel_end + 0.09, stage_elapsed)
	return lerpf(burst_rate, recovery_rate, u_out)

func get_light_lunge_velocity() -> Vector3:
	if not weapon.attacking or weapon.attack_owner != null:
		return Vector3.ZERO
	if get_active_skill() != null:
		return Vector3.ZERO
	var forward: Vector3 = -controller.visual.global_basis.z
	forward.y = 0.0
	if forward.is_zero_approx():
		return Vector3.ZERO
	forward = forward.normalized()
	if in_dodge_attack and current_weapon != null:
		var t_da := float(weapon.elapsed)
		var win := current_weapon.dodge_attack_lunge_window
		if t_da < win.x or t_da > win.y:
			return Vector3.ZERO
		var u := inverse_lerp(win.x, win.y, t_da)
		return forward * (current_weapon.dodge_attack_lunge_speed * sin(clampf(u, 0.0, 1.0) * PI))
	var stage := clampi(weapon.combo_index, 0, _get_combo_count() - 1)
	var stage_elapsed: float = float(weapon.elapsed) - swing_started_at
	var window: Vector2 = _get_lunge_window(stage)
	if stage_elapsed < window.x or stage_elapsed > window.y:
		return Vector3.ZERO
	var t := clampf(inverse_lerp(window.x, window.y, stage_elapsed), 0.0, 1.0)
	var base_vel: Vector3 = Vector3.ZERO
	if _is_long_blade_equipped():
		# 长刀游走滑步：前快后缓的流畅惯性包络，收招衔接 WASD 移动软取消不刹死
		var lb_env := sin(pow(t, 0.72) * PI)
		var move_dir := forward
		if stage == 2:
			# 第 3 段旋身回环斩：挥砍同时向侧前方小幅游走滑步
			var right := move_dir.cross(Vector3.UP).normalized()
			move_dir = (move_dir * 0.80 + right * (long_blade_spin_side * 0.60)).normalized()
		base_vel = move_dir * (_get_lunge_speed(stage) * lb_env)
	else:
		var envelope := sin(t * PI)
		base_vel = forward * (_get_lunge_speed(stage) * envelope)

	# 轻度顺势跟步与防穿模制动：前方存在吸附目标时贴近至安全打击距即停，严禁穿模或滑步过头
	if is_instance_valid(_light_assist_target) and _is_valid_assist_target(_light_assist_target):
		var to_target: Vector3 = _light_assist_target.global_position - controller.global_position
		to_target.y = 0.0
		var dist: float = to_target.length()
		var stop_dist: float = _get_light_stop_distance()
		if dist <= stop_dist:
			return Vector3.ZERO
		var assist_range: float = _get_light_assist_range()
		if dist <= assist_range + 0.6 and to_target.length_squared() > 0.0001:
			var target_dir: Vector3 = to_target / dist
			var gap: float = maxf(0.0, dist - stop_dist)
			var env_mag: float = sin(t * PI)
			var base_spd: float = base_vel.length()
			# 根据剩余间距补足轻度顺势跟步，同时限制最大速率确保贴近即停
			var bonus_spd: float = clampf(gap * 1.55, 0.0, 2.2) * env_mag
			var max_safe_spd: float = gap * 7.5
			var final_spd: float = minf(base_spd + bonus_spd, max_safe_spd)
			if _is_long_blade_equipped() and stage == 2:
				var blended_dir: Vector3 = (base_vel.normalized() * 0.55 + target_dir * 0.45).normalized()
				return blended_dir * final_spd
			return target_dir * final_spd
	return base_vel

func install_attack() -> void:
	tree = controller.animation_driver.animation_tree
	var clips := tree.get_node(tree.anim_player) as AnimationPlayer
	anim_clips = clips
	clips.get_animation_library("").add_animation("sword_light_cut", preload("res://assets/animations/sword_light_cut_legacy.tres"))
	var base_combo := preload("res://assets/animations/Sword_Combo.tres") as Animation
	for idle_name in ["idle", "look_around"]:
		apply_armed_right_pose(clips.get_animation(idle_name),
			Vector3(0.28, -0.94, 0.18),
			Vector3(0.22, -0.86, 0.46),
			Vector3(0.24, -0.46, -0.85),
			Vector3(0.94, 0.30, 0.11),
			0.88)
	var idle := clips.get_animation("idle")
	var playback := SwordFiveComboBuilder.build_clip(base_combo, idle, skeleton)
	clips.get_animation_library("").add_animation("Sword_Combo_Playback", playback)
	var neutral := clips.get_animation("idle")
	for clip_name in ["walk", "walk_left", "walk_right", "walk_back"]:
		var clip := clips.get_animation(clip_name)
		for t in range(clip.get_track_count()):
			if clip.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var bone := String(clip.track_get_path(t)).get_slice(":", 1)
			if bone not in ["R_Upperarm", "R_Forearm", "R_Hand"]:
				continue
			var base_track := neutral.find_track(clip.track_get_path(t), Animation.TYPE_ROTATION_3D)
			if base_track < 0:
				continue
			var base: Quaternion = neutral.track_get_key_value(base_track, 0)
			for k in range(clip.track_get_key_count(t)):
				var source: Quaternion = clip.track_get_key_value(t, k)
				clip.track_set_key_value(t, k, base.slerp(source, 0.22).normalized())
	apply_natural_sword_run_pose(clips.get_animation("run"))
	var graph := tree.tree_root as AnimationNodeBlendTree
	var attack := AnimationNodeAnimation.new()
	attack.animation = "Sword_Combo_Playback"
	light_attack_node = attack
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.05
	shot.fadeout_time = DEFAULT_COMBAT_FADEOUT
	combat_one_shot = shot
	light_cancel_profiles = SwordFiveComboBuilder.build_cancel_profiles()
	graph.add_node("light_attack", attack)
	graph.add_node("combat_seek", AnimationNodeTimeSeek.new())
	graph.add_node("combat_speed", AnimationNodeTimeScale.new())
	graph.add_node("combat", shot)
	graph.disconnect_node("output", 0)
	graph.connect_node("combat", 0, "evasion")
	graph.connect_node("combat_seek", 0, "light_attack")
	graph.connect_node("combat_speed", 0, "combat_seek")
	graph.connect_node("combat", 1, "combat_speed")

	# 闪避派生攻击专用 OneShot 通道（如长刀拔刀上挑斩）
	var da_anim := AnimationNodeAnimation.new()
	da_anim.animation = "sword_light_cut"
	dodge_attack_anim_node = da_anim
	var da_shot := AnimationNodeOneShot.new()
	da_shot.fadein_time = 0.05
	da_shot.fadeout_time = DEFAULT_COMBAT_FADEOUT
	dodge_attack_one_shot = da_shot
	graph.add_node("dodge_attack_clip", da_anim)
	graph.add_node("dodge_attack", da_shot)
	graph.connect_node("dodge_attack", 0, "combat")
	graph.connect_node("dodge_attack", 1, "dodge_attack_clip")
	graph.connect_node("output", 0, "dodge_attack")
	blend_tree_tail = "dodge_attack"

	if default_weapon_data != null:
		_apply_weapon_skill_bindings(default_weapon_data)
	apply_grip(clips)
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func apply_natural_sword_run_pose(clip: Animation) -> void:
	if clip == null or skeleton == null:
		return
	var track_map := {}
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			track_map[String(clip.track_get_path(t)).get_slice(":", 1)] = t
	var arm_bones := ["R_Clavicle", "R_Upperarm", "R_Forearm", "R_Hand"]
	for b in arm_bones:
		if not track_map.has(b) or skeleton.find_bone(b) < 0:
			return
	var ref_track: int = track_map["R_Upperarm"]
	var key_count := clip.track_get_key_count(ref_track)
	var times: Array[float] = []
	for k in key_count:
		times.append(clip.track_get_key_time(ref_track, k))
	var duration: float = maxf(clip.length, 0.1)
	var rev_deg := default_weapon_data.sprint_grip_rotation_deg if default_weapon_data != null else REVERSE_WEAPON_ANGLE_DEG
	var rev_rad := deg_to_rad(rev_deg)

	var solved := {"R_Clavicle": [], "R_Upperarm": [], "R_Forearm": [], "R_Hand": []}
	for k in key_count:
		var t: float = times[k]
		var phase: float = (t / duration) * TAU
		var stride_w: float = 0.5 + 0.5 * cos(phase)
		var bounce: float = cos(phase * 2.0)
		var elbow_wave: float = 0.72 * cos(phase - 0.55) + 0.28 * cos(phase * 2.0 - 0.60)
		var wrist_w: float = clampf(0.5 + 0.38 * cos(phase - 0.95) + 0.12 * cos(phase * 2.0 - 0.90), 0.0, 1.0)

		var spine_g := WuxiaDodgeBuilder.eval_bone_global_basis(clip, track_map, skeleton, "Spine02", t)

		var clav_dir := Vector3(0.91, -0.06 + 0.025 * bounce, lerpf(0.36, 0.26, stride_w)).normalized()
		var clav_t := WuxiaDodgeBuilder.make_arm_basis(clav_dir, Vector3.UP, false)
		var clav_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Clavicle"], t, spine_g, clav_t, 0.42)
		var clav_g := spine_g * Basis(clav_local)

		var up_back := Vector3(0.28, -0.39, 0.88).normalized()
		var up_fwd := Vector3(0.28, -0.47, 0.84).normalized()
		var up_dir := up_back.slerp(up_fwd, stride_w).normalized()

		var elbow_bend_deg: float = 13.5 + 3.5 * elbow_wave
		var elbow_axis := Vector3(0.95, 0.16, -0.25).normalized()
		var fore_dir := up_dir.rotated(elbow_axis, deg_to_rad(elbow_bend_deg)).normalized()

		var blade_back := Vector3(0.18, -0.31, 0.93).normalized()
		var blade_fwd := Vector3(0.20, -0.37, 0.91).normalized()
		var blade_dir := blade_back.slerp(blade_fwd, wrist_w).normalized()
		var hand_up_hint := Vector3(0.92, 0.34, 0.10).normalized()
		var hand_up_x := fore_dir.cross(-blade_dir).normalized()
		if hand_up_x.dot(hand_up_hint) < 0.0:
			hand_up_x = -hand_up_x
		var up_hint := Vector3(0.84, 0.44, 0.31).normalized().lerp(hand_up_x, 0.55).normalized()

		var up_t := WuxiaDodgeBuilder.make_arm_basis(up_dir, up_hint, false)
		var up_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Upperarm"], t, clav_g, up_t, 0.94)
		var up_g := clav_g * Basis(up_local)

		var fore_t := WuxiaDodgeBuilder.make_arm_basis(fore_dir, hand_up_x, false)
		var fore_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Forearm"], t, up_g, fore_t, 0.95)
		var fore_g := up_g * Basis(fore_local)

		var hand_y := blade_dir.rotated(hand_up_x, -rev_rad).normalized()
		var hand_z := hand_up_x.cross(hand_y).normalized()
		var hand_x := hand_y.cross(hand_z).normalized()
		var hand_t := Basis(hand_x, hand_y, hand_z)
		var hand_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Hand"], t, fore_g, hand_t, 0.96)

		solved["R_Clavicle"].append(clav_local)
		solved["R_Upperarm"].append(up_local)
		solved["R_Forearm"].append(fore_local)
		solved["R_Hand"].append(hand_local)

	for b in arm_bones:
		var track: int = track_map[b]
		for k in range(clip.track_get_key_count(track) - 1, -1, -1):
			clip.track_remove_key(track, k)
		var prev_q: Quaternion = solved[b][0]
		for k in key_count:
			var q: Quaternion = solved[b][k]
			if k > 0 and prev_q.dot(q) < 0.0:
				q = -q
			clip.rotation_track_insert_key(track, times[k], q)
			prev_q = q

func apply_armed_right_pose(clip: Animation, upper_dir: Vector3, fore_dir: Vector3,
		blade_dir: Vector3, hand_up_x: Vector3, blend: float) -> void:
	if clip == null or skeleton == null:
		return
	var track_map := {}
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			track_map[String(clip.track_get_path(t)).get_slice(":", 1)] = t
	for b in ["R_Upperarm", "R_Forearm", "R_Hand"]:
		if not track_map.has(b) or skeleton.find_bone(b) < 0:
			return
	var ref_track: int = track_map["R_Upperarm"]
	var key_count := clip.track_get_key_count(ref_track)
	var times: Array[float] = []
	for k in key_count:
		times.append(clip.track_get_key_time(ref_track, k))
	var solved := {"R_Upperarm": [], "R_Forearm": [], "R_Hand": []}
	var up_t := WuxiaDodgeBuilder.make_arm_basis(upper_dir, Vector3.UP, false)
	var fore_t := WuxiaDodgeBuilder.make_arm_basis(fore_dir, Vector3.UP, false)
	var hand_t := WuxiaDodgeBuilder.make_rhand_basis(blade_dir, hand_up_x)
	for k in key_count:
		var t := times[k]
		var clav_g := WuxiaDodgeBuilder.eval_bone_global_basis(clip, track_map, skeleton, "R_Clavicle", t)
		var up_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Upperarm"], t, clav_g, up_t, blend)
		var up_g := clav_g * Basis(up_local)
		var fore_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Forearm"], t, up_g, fore_t, blend)
		var fore_g := up_g * Basis(fore_local)
		var hand_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Hand"], t, fore_g, hand_t, blend)
		solved["R_Upperarm"].append(up_local)
		solved["R_Forearm"].append(fore_local)
		solved["R_Hand"].append(hand_local)
	for b in ["R_Upperarm", "R_Forearm", "R_Hand"]:
		var track: int = track_map[b]
		for k in range(clip.track_get_key_count(track) - 1, -1, -1):
			clip.track_remove_key(track, k)
		var prev_q: Quaternion = solved[b][0]
		for k in key_count:
			var q: Quaternion = solved[b][k]
			if k > 0 and prev_q.dot(q) < 0.0:
				q = -q
			clip.rotation_track_insert_key(track, times[k], q)
			prev_q = q

func get_regular_skills() -> Array[Node]:
	return active_regular_skills.duplicate()

func get_ultimate_skills() -> Array[Node]:
	return active_ultimate_skills.duplicate()

func get_all_skills() -> Array[Node]:
	var all_list: Array[Node] = []
	all_list.append_array(active_ultimate_skills)
	all_list.append_array(active_regular_skills)
	return all_list

func get_active_skill() -> Node:
	for skill: Node in _installed_skills.values():
		if is_instance_valid(skill) and skill.active:
			return skill
	return null

func get_light_cancel_profile(stage: int) -> Resource:
	if light_cancel_profiles.is_empty():
		light_cancel_profiles = SwordFiveComboBuilder.build_cancel_profiles()
	return light_cancel_profiles[clampi(stage, 0, light_cancel_profiles.size() - 1)]

func get_current_action_profile() -> Resource:
	var active_skill := get_active_skill()
	if active_skill != null:
		return active_skill.get_cancel_profile()
	if in_dodge_attack and dodge_attack_cancel_profile != null:
		return dodge_attack_cancel_profile
	if weapon != null and weapon.attacking:
		return get_light_cancel_profile(weapon.combo_index)
	return null

func get_current_action_elapsed() -> float:
	var active_skill := get_active_skill()
	if active_skill != null:
		return float(active_skill.elapsed)
	if in_dodge_attack and weapon != null:
		return float(weapon.elapsed)
	if weapon != null and weapon.attacking:
		return float(weapon.elapsed) - swing_started_at
	return 0.0

func is_current_action_hit_confirmed() -> bool:
	var active_skill := get_active_skill()
	if active_skill != null:
		return bool(active_skill.hit_confirmed)
	if weapon != null and weapon.attacking:
		return light_hit_confirmed
	return false

func is_in_hyper_armor() -> bool:
	if parry_armor_active or deflect_invuln_remaining > 0.0:
		return true
	var profile := get_current_action_profile()
	if profile == null:
		return false
	return profile.has_hyper_armor(get_current_action_elapsed())

func is_super_armor() -> bool:
	return is_in_hyper_armor()

func is_invulnerable() -> bool:
	var dodge_iframe_active: bool = controller != null and controller.dodging
	if parry_armor_active or dodge_iframe_active:
		return true
	if deflect_invuln_remaining > 0.0:
		return true
	var active_skill := get_active_skill()
	if active_skill != null and active_skill.has_method("is_invulnerable"):
		return bool(active_skill.is_invulnerable())
	return false

func is_deflect_window_active() -> bool:
	if deflect_window_remaining <= 0.0 or active_deflect_skill == null or not bool(active_deflect_skill.active):
		return false
	if active_deflect_skill.has_method("is_in_deflect_stance"):
		return bool(active_deflect_skill.is_in_deflect_stance())
	return true

func is_deflect_invulnerable() -> bool:
	return parry_armor_active or deflect_invuln_remaining > 0.0

func can_cancel_current_action(intent_type: int, target_skill: Node = null) -> bool:
	var active_skill := get_active_skill()
	if active_skill != null:
		if intent_type == CancelProfile.Intent.DEFLECT:
			if active_skill == active_deflect_skill:
				if deflect_cooldown_remaining > 0.0:
					return false
				return active_skill.can_cancel_into(intent_type, active_skill.elapsed, active_skill.hit_confirmed)
			if bool(active_skill.is_ultimate):
				# 终极技在起手前摇极早段或收招段允许弹反中断，不破坏终极技高光定帧
				return active_skill.elapsed <= 0.16 or active_skill.can_cancel_into(CancelProfile.Intent.DODGE, active_skill.elapsed, active_skill.hit_confirmed)
			return active_skill.can_cancel_into(intent_type, active_skill.elapsed, active_skill.hit_confirmed)
		if target_skill != null and target_skill == active_skill:
			return false
		return active_skill.can_cancel_into(intent_type, active_skill.elapsed, active_skill.hit_confirmed)
	if in_dodge_attack and weapon != null and weapon.attacking:
		var da_profile := dodge_attack_cancel_profile if dodge_attack_cancel_profile != null else CancelProfile.create(0.36, 0.38, 0.40, 0.42, true, Vector2.ZERO)
		return da_profile.can_cancel_into(intent_type, float(weapon.elapsed), light_hit_confirmed)
	if weapon != null and weapon.attacking:
		if intent_type == CancelProfile.Intent.ATTACK and weapon.combo_index >= _get_combo_count() - 1:
			return false
		var profile := get_light_cancel_profile(weapon.combo_index)
		var stage_elapsed := float(weapon.elapsed) - swing_started_at
		return profile.can_cancel_into(intent_type, stage_elapsed, light_hit_confirmed)
	return intent_type != CancelProfile.Intent.MOVE

func _prune_input_buffer() -> void:
	for i in range(input_buffer.size() - 1, -1, -1):
		if combat_clock > float(input_buffer[i]["expires_at"]):
			input_buffer.remove_at(i)
	_sync_buffer_mirrors()

func _sync_buffer_mirrors() -> void:
	buffered_skill = null
	var best_skill_entry := _find_buffered_entry([CancelProfile.Intent.ULTIMATE, CancelProfile.Intent.SKILL])
	if not best_skill_entry.is_empty():
		buffered_skill = best_skill_entry["skill"]
	var active_skill := get_active_skill()
	var has_attack := not _find_buffered_entry([CancelProfile.Intent.ATTACK]).is_empty()
	buffered_attack = has_attack and active_skill == null and weapon != null and weapon.attacking and buffered_skill == null
	buffered_dodge_attack = has_attack and controller != null and controller.dodging and buffered_skill == null

func _find_buffered_entry(intents: Array[int]) -> Dictionary:
	for intent in intents:
		for i in range(input_buffer.size() - 1, -1, -1):
			var entry: Dictionary = input_buffer[i]
			if int(entry["intent"]) == intent and combat_clock <= float(entry["expires_at"]):
				return entry
	return {}

func _consume_buffered_entry(entry: Dictionary) -> void:
	var idx := input_buffer.find(entry)
	if idx >= 0:
		input_buffer.remove_at(idx)
	_sync_buffer_mirrors()

func clear_input_buffer() -> void:
	input_buffer.clear()
	_sync_buffer_mirrors()

func buffer_intent(intent_type: int, skill: Node = null, custom_window := -1.0,
		target_weapon: WeaponData = null) -> void:
	var window := INPUT_BUFFER_WINDOW if custom_window < 0.0 else custom_window
	if custom_window < 0.0 and intent_type == CancelProfile.Intent.ATTACK and weapon != null and weapon.attacking and get_active_skill() == null:
		window = maxf(window, COMBO_ATTACK_BUFFER_WINDOW)
	if intent_type == CancelProfile.Intent.ULTIMATE or intent_type == CancelProfile.Intent.SKILL:
		if skill == null or skill.cooldown_remaining > 0.0:
			return
		var active_skill := get_active_skill()
		if active_skill == skill:
			return
	elif intent_type == CancelProfile.Intent.WEAPON_SWITCH:
		if target_weapon == null or target_weapon == current_weapon:
			return
	elif intent_type == CancelProfile.Intent.DEFLECT:
		if active_deflect_skill == null or deflect_cooldown_remaining > window:
			return
	elif intent_type == CancelProfile.Intent.ENHANCED_DODGE:
		if enhanced_dodge_cooldown_remaining > 0.0:
			return
	if controller.dodging and intent_type != CancelProfile.Intent.DODGE and intent_type != CancelProfile.Intent.ENHANCED_DODGE:
		var is_enh_dodge: bool = "is_enhanced_dodge" in controller and bool(controller.get("is_enhanced_dodge"))
		if is_enh_dodge:
			# 强化闪避（0.16s）期间放宽预输入，结束瞬间立刻开放普攻与 1~4 技能无缝衔接
			window = maxf(window, 0.28)
		else:
			var dodge_dur: float = float(controller.get("current_dodge_duration")) if "current_dodge_duration" in controller else float(controller.DODGE_DURATION)
			if controller.dodge_elapsed < dodge_dur - dodge_attack_buffer_time:
				return
			window = maxf(window, dodge_attack_buffer_time)
	for i in range(input_buffer.size() - 1, -1, -1):
		var existing_intent := int(input_buffer[i]["intent"])
		if existing_intent == intent_type:
			input_buffer.remove_at(i)
		elif controller.dodging and intent_type == CancelProfile.Intent.ATTACK and (
			existing_intent == CancelProfile.Intent.SKILL or existing_intent == CancelProfile.Intent.ULTIMATE
		):
			input_buffer.remove_at(i)
		elif controller.dodging and (
			intent_type == CancelProfile.Intent.SKILL or intent_type == CancelProfile.Intent.ULTIMATE
		) and existing_intent == CancelProfile.Intent.ATTACK:
			input_buffer.remove_at(i)
	input_buffer.append({
		"intent": intent_type,
		"timestamp": combat_clock,
		"expires_at": combat_clock + window,
		"skill": skill,
		"weapon": target_weapon,
	})
	_sync_buffer_mirrors()

func capture_inputs() -> void:
	if ui_input_blocked:
		return
	var frame := Engine.get_physics_frames()
	if frame == last_input_frame:
		return
	last_input_frame = frame
	_prune_input_buffer()
	if InputMap.has_action("enhanced_dodge") and Input.is_action_just_pressed("enhanced_dodge"):
		buffer_intent(CancelProfile.Intent.ENHANCED_DODGE)
	if Input.is_action_just_pressed("dodge"):
		buffer_intent(CancelProfile.Intent.DODGE)
	if InputMap.has_action("deflect") and Input.is_action_just_pressed("deflect"):
		buffer_intent(CancelProfile.Intent.DEFLECT, active_deflect_skill)

	if InputMap.has_action("weapon_slot_1") and Input.is_action_just_pressed("weapon_slot_1"):
		if weapon_loadout.size() > 0:
			buffer_intent(CancelProfile.Intent.WEAPON_SWITCH, null, -1.0, weapon_loadout[0])
	elif InputMap.has_action("weapon_slot_2") and Input.is_action_just_pressed("weapon_slot_2"):
		if weapon_loadout.size() > 1:
			buffer_intent(CancelProfile.Intent.WEAPON_SWITCH, null, -1.0, weapon_loadout[1])
	elif InputMap.has_action("weapon_slot_3") and Input.is_action_just_pressed("weapon_slot_3"):
		if weapon_loadout.size() > 2:
			buffer_intent(CancelProfile.Intent.WEAPON_SWITCH, null, -1.0, weapon_loadout[2])
	elif InputMap.has_action("weapon_cycle") and Input.is_action_just_pressed("weapon_cycle"):
		if weapon_loadout.size() >= 2:
			var next_idx: int = (current_weapon_index + 1) % weapon_loadout.size()
			buffer_intent(CancelProfile.Intent.WEAPON_SWITCH, null, -1.0, weapon_loadout[next_idx])

	for slot: String in SKILL_SLOT_ORDER:
		var skill: Node = active_skill_slots.get(slot, null) as Node
		var slot_action: String = String(SKILL_SLOT_ACTIONS.get(slot, ""))
		if skill != null and not slot_action.is_empty() and InputMap.has_action(slot_action) and Input.is_action_just_pressed(slot_action):
			var intent: int = CancelProfile.Intent.ULTIMATE if bool(skill.is_ultimate) else CancelProfile.Intent.SKILL
			buffer_intent(intent, skill)
			break
	if Input.is_action_just_pressed("attack"):
		buffer_intent(CancelProfile.Intent.ATTACK)

func _flush_dodge_combo_grace() -> void:
	if was_dodging and not controller.dodging:
		if enable_dodge_attack and current_weapon != null and current_weapon.dodge_attack_animation != null:
			dodge_attack_window_remaining = dodge_attack_buffer_time
	was_dodging = controller.dodging
	if dodge_preserves_combo and not controller.dodging:
		dodge_preserves_combo = false
		combo_grace_remaining = combo_grace_time

func _cancel_active_for_skill(fadeout_time := CANCEL_TO_SKILL_XFADE) -> void:
	var active_skill := get_active_skill()
	if active_skill != null:
		active_skill.cancel(false, fadeout_time)
	elif weapon.attacking:
		finish(fadeout_time)

func try_consume_buffered_intents(move_direction: Vector3) -> bool:
	if ui_input_blocked:
		return false
	_prune_input_buffer()
	_flush_dodge_combo_grace()
	# 优先级 0（最高取消优先级）：右键强化闪避（全状态均可触发：站立/跑动/普通闪避/普攻/技能前后摇）
	var is_cur_enh_dodge: bool = controller.dodging and ("is_enhanced_dodge" in controller and bool(controller.get("is_enhanced_dodge")))
	var enhanced_entry: Dictionary = _find_buffered_entry([CancelProfile.Intent.ENHANCED_DODGE])
	if not enhanced_entry.is_empty() and not is_cur_enh_dodge:
		_consume_buffered_entry(enhanced_entry)
		if enhanced_dodge_cooldown_remaining <= 0.0:
			_clear_deflect_followup_window()
			if _perform_enhanced_dodge(move_direction):
				return true

	if controller.dodging:
		var is_enh_dodge: bool = "is_enhanced_dodge" in controller and bool(controller.get("is_enhanced_dodge"))
		if is_enh_dodge and float(controller.dodge_elapsed) >= ENHANCED_DODGE_EARLY_SKILL_CANCEL_AT and controller.is_on_floor():
			var early_entry: Dictionary = _find_buffered_entry([CancelProfile.Intent.ULTIMATE, CancelProfile.Intent.SKILL, CancelProfile.Intent.ATTACK, CancelProfile.Intent.DEFLECT])
			if not early_entry.is_empty():
				if controller.has_method("cancel_dodge_for_action"):
					controller.cancel_dodge_for_action()
				else:
					controller.dodging = false
			else:
				return false
		else:
			return false

	# 优先级 1：闪避 (Space) 与 弹反击 (F) 同级最高取消优先级（若同帧并存按最近输入优先）
	var dodge_entry := _find_buffered_entry([CancelProfile.Intent.DODGE])
	var deflect_entry := _find_buffered_entry([CancelProfile.Intent.DEFLECT])
	var can_dodge_now := (
		not dodge_entry.is_empty()
		and controller.is_on_floor()
		and can_cancel_current_action(CancelProfile.Intent.DODGE)
	)
	var can_deflect_now := (
		not deflect_entry.is_empty()
		and controller.is_on_floor()
		and active_deflect_skill != null
		and deflect_cooldown_remaining <= 0.0
		and can_cancel_current_action(CancelProfile.Intent.DEFLECT, active_deflect_skill)
	)
	if can_deflect_now and (not can_dodge_now or float(deflect_entry["timestamp"]) >= float(dodge_entry["timestamp"])):
		_consume_buffered_entry(deflect_entry)
		_clear_deflect_followup_window()
		if _start_deflect():
			return true
	if can_dodge_now:
		_consume_buffered_entry(dodge_entry)
		_clear_deflect_followup_window()
		controller.start_dodge(move_direction)
		return true

	# 优先级 2：终极技 (4 / G / T / V)
	var ult_entry := _find_buffered_entry([CancelProfile.Intent.ULTIMATE])
	if not ult_entry.is_empty() and controller.is_on_floor():
		var ult_skill: Node = ult_entry["skill"]
		if ult_skill != null and ult_skill.cooldown_remaining <= 0.0 and can_cancel_current_action(CancelProfile.Intent.ULTIMATE, ult_skill):
			_consume_buffered_entry(ult_entry)
			_clear_deflect_followup_window()
			_cancel_active_for_skill(CANCEL_TO_SKILL_XFADE)
			if ult_skill.try_cast(-controller.visual.global_basis.z):
				clear_input_buffer()
				return true

	# 优先级 3：常规技能 (1 / 2 / 3)
	var skill_entry := _find_buffered_entry([CancelProfile.Intent.SKILL])
	if not skill_entry.is_empty() and controller.is_on_floor():
		var reg_skill: Node = skill_entry["skill"]
		if reg_skill != null and reg_skill.cooldown_remaining <= 0.0 and can_cancel_current_action(CancelProfile.Intent.SKILL, reg_skill):
			_consume_buffered_entry(skill_entry)
			_clear_deflect_followup_window()
			_cancel_active_for_skill(CANCEL_TO_SKILL_XFADE)
			if reg_skill.try_cast(-controller.visual.global_basis.z):
				clear_input_buffer()
				return true

	# 优先级 3.5：实时武器切换 (F1 / F2 / F3 / Tab)
	var switch_entry := _find_buffered_entry([CancelProfile.Intent.WEAPON_SWITCH])
	if not switch_entry.is_empty():
		var next_weapon := switch_entry.get("weapon", null) as WeaponData
		if next_weapon != null and next_weapon != current_weapon and can_switch_weapon():
			_consume_buffered_entry(switch_entry)
			_clear_deflect_followup_window()
			return equip_weapon(next_weapon)

	# 优先级 4：弹反追击窗口内的主动弹反攻击 / 普通攻击 (LMB / J)
	var attack_entry := _find_buffered_entry([CancelProfile.Intent.ATTACK])
	if not attack_entry.is_empty() and controller.is_on_floor():
		if is_deflect_followup_window_active() and active_deflect_skill != null:
			var cur_skill_for_counter: Node = get_active_skill()
			var in_parry_hold: bool = (
				cur_skill_for_counter == active_deflect_skill
				and active_deflect_skill.has_method("is_in_parry_success")
				and bool(active_deflect_skill.is_in_parry_success())
			)
			var can_fire_followup: bool = (
				cur_skill_for_counter == null
				or in_parry_hold
				or (cur_skill_for_counter == active_deflect_skill and can_cancel_current_action(CancelProfile.Intent.ATTACK))
			)
			if can_fire_followup:
				_consume_buffered_entry(attack_entry)
				if _trigger_active_deflect_counter():
					clear_input_buffer()
					return true
		var active_skill := get_active_skill()
		if active_skill != null:
			if can_cancel_current_action(CancelProfile.Intent.ATTACK):
				_consume_buffered_entry(attack_entry)
				active_skill.cancel(false, CANCEL_TO_SKILL_XFADE)
				_start_combo_stage(0)
				return true
		elif in_dodge_attack and weapon.attacking:
			if can_cancel_current_action(CancelProfile.Intent.ATTACK):
				_consume_buffered_entry(attack_entry)
				finish(CANCEL_TO_SKILL_XFADE)
				_start_combo_stage(0)
				return true
		elif weapon.attacking:
			if weapon.combo_index < _get_combo_count() - 1 and can_cancel_current_action(CancelProfile.Intent.ATTACK):
				_consume_buffered_entry(attack_entry)
				_advance_combo_stage(weapon.combo_index + 1)
				return true
		else:
			_consume_buffered_entry(attack_entry)
			if enable_dodge_attack and dodge_attack_window_remaining > 0.0 and current_weapon != null and current_weapon.dodge_attack_animation != null:
				_start_dodge_attack()
				return true
			var next_stage: int = weapon.combo_index + 1 if combo_grace_remaining > 0.0 else 0
			if next_stage >= _get_combo_count():
				next_stage = 0
			_start_combo_stage(next_stage)
			return true

	# 优先级 5：移动软取消 (WASD) —— 仅在进入 move_cancel_at 后触发
	if move_direction.length_squared() > 0.01 and (get_active_skill() != null or weapon.attacking):
		if can_cancel_current_action(CancelProfile.Intent.MOVE):
			cancel_for_move(move_direction)
			return true

	return false

func poll_and_arbitrate(move_direction: Vector3) -> bool:
	last_move_direction = move_direction
	capture_inputs()
	return try_consume_buffered_intents(move_direction)

func update_skill_input() -> void:
	poll_and_arbitrate(last_move_direction)

func request_skill(skill: Node) -> void:
	if skill == null or skill.cooldown_remaining > 0.0 or not controller.is_on_floor():
		return
	var intent := CancelProfile.Intent.ULTIMATE if bool(skill.is_ultimate) else CancelProfile.Intent.SKILL
	buffer_intent(intent, skill)
	try_consume_buffered_intents(last_move_direction)

func can_chain_skill(skill: Node = null) -> bool:
	var intent := CancelProfile.Intent.ULTIMATE if (skill != null and bool(skill.is_ultimate)) else CancelProfile.Intent.SKILL
	return can_cancel_current_action(intent, skill)

# ==============================================================================
# 全武器通用原地弹反底座（0.22s 弹反窗口 / 0.9s 冷却与成功清零 / 0.45s 反击无敌 / 110ms 拼刀重顿帧）
# ==============================================================================

func _resolve_deflect_facing() -> Vector3:
	if controller == null or controller.visual == null:
		return Vector3.FORWARD
	var locked_target: Node3D = null
	for host in [controller, controller.camera_rig]:
		if host == null:
			continue
		if host.has_method("get_locked_target"):
			var candidate: Variant = host.get_locked_target()
			if candidate is Node3D and is_instance_valid(candidate):
				locked_target = candidate as Node3D
				break
		for prop_name in ["locked_target", "lock_target", "target_lock"]:
			if prop_name in host:
				var val: Variant = host.get(prop_name)
				if val is Node3D and is_instance_valid(val):
					locked_target = val as Node3D
					break
		if locked_target != null:
			break
	if locked_target != null:
		var to_lock := locked_target.global_position - controller.global_position
		to_lock.y = 0.0
		if to_lock.length_squared() > 0.0025:
			return to_lock.normalized()
	var current_fwd: Vector3 = -controller.visual.global_basis.z
	current_fwd.y = 0.0
	return current_fwd.normalized() if current_fwd.length_squared() > 0.0001 else Vector3.FORWARD

func _start_deflect() -> bool:
	if active_deflect_skill == null or controller == null or not controller.is_on_floor():
		return false
	if deflect_cooldown_remaining > 0.0:
		return false
	_cancel_active_for_skill(CANCEL_TO_DODGE_XFADE)
	# 零位移铁律：弹反起手立即锁零水平速度，全程原地出招
	controller.velocity.x = 0.0
	controller.velocity.z = 0.0
	var facing := _resolve_deflect_facing()
	if "cooldown_remaining" in active_deflect_skill:
		active_deflect_skill.cooldown_remaining = 0.0
	deflect_cooldown_remaining = DEFLECT_BASE_COOLDOWN
	deflect_window_remaining = DEFLECT_WINDOW_DURATION
	if active_deflect_skill.try_cast(facing):
		clear_input_buffer()
		deflect_started.emit()
		return true
	deflect_cooldown_remaining = 0.0
	deflect_window_remaining = 0.0
	return false

func receive_incoming_attack(attacker: Node = null, impact_point: Vector3 = Vector3(INF, INF, INF),
		attack_dir: Vector3 = Vector3.ZERO, damage: float = 0.0, is_projectile: bool = false) -> bool:
	return try_intercept_incoming_hit(attacker, impact_point, attack_dir, damage, is_projectile)

func try_deflect_incoming_attack(attacker: Node = null, impact_point: Vector3 = Vector3(INF, INF, INF),
		attack_dir: Vector3 = Vector3.ZERO, damage: float = 0.0, is_projectile: bool = false) -> bool:
	return try_intercept_incoming_hit(attacker, impact_point, attack_dir, damage, is_projectile)

func is_attack_in_deflect_arc(attacker: Node = null, impact_point: Vector3 = Vector3(INF, INF, INF),
		attack_dir: Vector3 = Vector3.ZERO) -> bool:
	if controller == null or controller.visual == null:
		return true
	var player_fwd: Vector3 = -controller.visual.global_basis.z
	player_fwd.y = 0.0
	if player_fwd.length_squared() < 0.0001:
		return true
	player_fwd = player_fwd.normalized()

	var to_source := Vector3.ZERO
	if attacker is Node3D and is_instance_valid(attacker):
		to_source = (attacker as Node3D).global_position - controller.global_position
	elif is_finite(impact_point.x):
		to_source = impact_point - controller.global_position
	elif attack_dir.length_squared() > 0.0001:
		to_source = -attack_dir
	else:
		return true
	to_source.y = 0.0
	# 贴身重叠时默认计入前方招架扇面；否则校验攻击来源位于玩家前方约 180° 扇面内
	if to_source.length_squared() < 0.04:
		return true
	return player_fwd.dot(to_source.normalized()) >= -0.08

## 受击伤害结算最前端拦截入口：
## 当敌方攻击 Hitbox 或远程飞行道具命中玩家 Hurtbox、即将结算伤害的瞬间调用。
## 返回 true 表示本次攻击已被精准弹反或反击/闪避无敌帧阻断，调用方必须中止后续扣血与受击硬直。
func try_intercept_incoming_hit(attacker: Node = null, impact_point: Vector3 = Vector3(INF, INF, INF),
		attack_dir: Vector3 = Vector3.ZERO, _damage: float = 0.0, is_projectile: bool = false,
		unparryable: bool = false) -> bool:
	if not unparryable and is_deflect_window_active() and is_attack_in_deflect_arc(attacker, impact_point, attack_dir):
		# 1. 弹反成功：完全阻断本次伤害，立即重置冷却为 0.0s（支持连续拼刀弹反），激活独立解耦的弹反霸体+无敌状态
		deflect_window_remaining = 0.0
		deflect_cooldown_remaining = 0.0
		if active_deflect_skill != null and "cooldown_remaining" in active_deflect_skill:
			active_deflect_skill.cooldown_remaining = 0.0
		deflect_invuln_remaining = 0.0
		var followup_dur: float = _get_deflect_followup_duration()
		_activate_parry_armor(followup_dur)

		# 2. 原地对准来袭方向（零水平位移）
		var facing := _resolve_deflect_facing()
		if attacker is Node3D and is_instance_valid(attacker):
			var to_atk: Vector3 = (attacker as Node3D).global_position - controller.global_position
			to_atk.y = 0.0
			if to_atk.length_squared() > 0.01:
				facing = to_atk.normalized()
		elif attack_dir.length_squared() > 0.001:
			var opp := Vector3(-attack_dir.x, 0.0, -attack_dir.z)
			if opp.length_squared() > 0.001:
				facing = opp.normalized()
		if controller != null and controller.visual != null:
			controller.visual.rotation.y = atan2(-facing.x, -facing.z)
			controller.velocity.x = 0.0
			controller.velocity.z = 0.0

		var clash_point := impact_point
		if not is_finite(clash_point.x):
			clash_point = controller.global_position + Vector3.UP * 1.12 + facing * 0.78

		# 3. 大作级高潮反馈：硬定格 -> 短暂战术慢动作 -> 镜头微推近 + 锐利震动 + 音频瞬时抽空 + 双层金铁共鸣
		_begin_parry_climax_feedback(facing)
		if DisplayServer.get_name() != "headless":
			var host := controller.get_parent() if controller != null else null
			if host == null and get_tree() != null:
				host = get_tree().current_scene
			if is_instance_valid(host):
				VFXFactory.spawn_deflect_clash_burst(host, clash_point, facing, 1.08)

		# 4. 压制来袭敌人 / 弹开或中和飞行道具（给予清晰弹反硬直，方便玩家确认安全后主动按左键追击）
		if is_instance_valid(attacker):
			if is_projectile:
				if attacker.has_method("on_deflected"):
					attacker.on_deflected(controller, facing)
				else:
					attacker.queue_free()
			else:
				if "strike_pending" in attacker:
					attacker.set("strike_pending", false)
				if "tell" in attacker:
					var tell_node: Variant = attacker.get("tell")
					if tell_node is Node3D and is_instance_valid(tell_node):
						(tell_node as Node3D).hide()
				apply_deflect_suppression(attacker, facing, 0.95, 1.5, DEFLECT_CLASH_HITSTOP, 45.0, 0.0, &"parry")
				if attacker.has_method("on_deflected"):
					attacker.on_deflected(controller, clash_point)

		# 5. 拆分弹反与弹反攻击：仅执行弹反成功短定势（播完恢复自由，绝不自动出反击），同时开启短促左键追击窗口
		if active_deflect_skill != null and active_deflect_skill.has_method("on_deflect_parry_success"):
			active_deflect_skill.on_deflect_parry_success(attacker, clash_point, is_projectile, DEFLECT_CLASH_HITSTOP)
		_open_deflect_followup_window(attacker, clash_point, is_projectile)

		deflect_succeeded.emit(attacker, clash_point, is_projectile)
		return true

	# 反击无敌帧或闪避无敌帧期间同样阻断本次受击伤害
	if is_invulnerable():
		return true
	return false

func _get_deflect_followup_duration() -> float:
	if _is_zanbato_equipped():
		return parry_followup_window_zanbato
	if _is_long_blade_equipped():
		return parry_followup_window_long_blade
	return parry_followup_window_straight_sword

func is_deflect_followup_window_active() -> bool:
	return deflect_followup_window_remaining > 0.0

func _open_deflect_followup_window(attacker: Node, clash_point: Vector3, is_projectile: bool) -> void:
	var duration: float = _get_deflect_followup_duration()
	deflect_followup_window_remaining = duration
	deflect_followup_target = attacker if is_instance_valid(attacker) else null
	deflect_followup_clash_point = clash_point
	deflect_followup_is_projectile = is_projectile
	deflect_followup_move_hold = 0.0
	if DisplayServer.get_name() != "headless":
		# 克制的既有白金微光余韵 + 轻声剑鸣，提示玩家此刻按左键可主动追击
		if is_instance_valid(weapon):
			if not is_instance_valid(_deflect_followup_glow_light):
				_deflect_followup_glow_light = OmniLight3D.new()
				_deflect_followup_glow_light.name = "DeflectFollowupGoldSheen"
				_deflect_followup_glow_light.light_color = VFXFactory.DEFLECT_GOLD_CORE_COLOR
				_deflect_followup_glow_light.omni_range = 1.65
				_deflect_followup_glow_light.position = Vector3(0.0, 0.55, 0.0)
				weapon.add_child(_deflect_followup_glow_light)
			_deflect_followup_glow_light.visible = true
			_deflect_followup_glow_light.light_energy = 0.85
		CombatSFX.play(self, &"ult_moon_sheathe", 1.36, -12.5, 0.015)
	deflect_followup_window_opened.emit(duration)

func _clear_deflect_followup_window(keep_parry_armor: bool = false) -> void:
	var was_open: bool = deflect_followup_window_remaining > 0.0
	deflect_followup_window_remaining = 0.0
	deflect_followup_target = null
	deflect_followup_is_projectile = false
	deflect_followup_move_hold = 0.0
	if is_instance_valid(_deflect_followup_glow_light):
		_deflect_followup_glow_light.light_energy = 0.0
		_deflect_followup_glow_light.visible = false
	if not keep_parry_armor and parry_armor_active and not parry_armor_bound_to_counter:
		_deactivate_parry_armor(false)
	if was_open:
		deflect_followup_window_closed.emit()

func _update_deflect_followup_window(real_delta: float, move_direction: Vector3) -> void:
	if deflect_followup_window_remaining <= 0.0:
		return
	deflect_followup_window_remaining = maxf(0.0, deflect_followup_window_remaining - real_delta)
	var total_dur: float = maxf(_get_deflect_followup_duration(), 0.05)
	var ratio: float = clampf(deflect_followup_window_remaining / total_dur, 0.0, 1.0)
	if is_instance_valid(_deflect_followup_glow_light):
		_deflect_followup_glow_light.light_energy = 0.85 * pow(ratio, 0.75)
	# 自由态持续移动软取消追击窗口（避免弹反后走开一段再按左键误出反击）
	if get_active_skill() == null and not weapon.attacking:
		if move_direction.length_squared() > 0.04:
			deflect_followup_move_hold += real_delta
			if deflect_followup_move_hold >= DEFLECT_FOLLOWUP_MOVE_CANCEL_DELAY:
				_clear_deflect_followup_window()
				return
		else:
			deflect_followup_move_hold = 0.0
	if deflect_followup_window_remaining <= 0.0:
		_clear_deflect_followup_window()

func _trigger_active_deflect_counter() -> bool:
	if active_deflect_skill == null or not active_deflect_skill.has_method("trigger_deflect_counter"):
		_clear_deflect_followup_window()
		return false
	var target_node: Node = deflect_followup_target if is_instance_valid(deflect_followup_target) else null
	var clash_pt: Vector3 = deflect_followup_clash_point
	var is_proj: bool = deflect_followup_is_projectile
	# 接左键出弹反攻击：在 0.11s 内以 EASE_OUT 顺滑拉回 1.0，音频低通平滑提前回正，镜头继续稳稳托住聚焦直至终结一击或收招开始
	_interrupt_parry_slowmo(parry_counter_recover_duration, ParryRecoverEase.EASE_OUT)
	CombatSFX.recover_parry_audio_vacuum(self, parry_audio_lowpass_counter_recover_duration)
	_clear_deflect_followup_window(true)
	_bind_parry_armor_to_counter()
	if _parry_fov_holding:
		_parry_fov_bound_to_counter = true
	var started: bool = bool(active_deflect_skill.trigger_deflect_counter(target_node, clash_pt, is_proj, 0.0))
	if not started:
		_deactivate_parry_armor(false)
		_release_parry_fov_focus(parry_fov_natural_out_duration)
	return started

# ==============================================================================
# 弹反大作级慢动作/顿帧仲裁器 + 独立霸体无敌状态机（真实时间驱动 + 全出口强制归位）
# ==============================================================================

func _process(_delta: float) -> void:
	_tick_parry_real_time_systems()

func _exit_tree() -> void:
	force_reset_parry_systems(true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		force_reset_parry_systems(true)

func _on_player_died() -> void:
	force_reset_parry_systems(true)

func _activate_parry_armor(real_duration: float) -> void:
	var was_active: bool = parry_armor_active
	parry_armor_active = true
	parry_armor_bound_to_counter = false
	parry_armor_real_remaining = maxf(real_duration, 0.1)
	if controller != null and controller.has_method("set_parry_armor_rim"):
		controller.set_parry_armor_rim(true, PARRY_RIM_FADE_IN_SEC)
	if not was_active:
		parry_armor_changed.emit(true, false)

func _bind_parry_armor_to_counter() -> void:
	var was_active: bool = parry_armor_active
	parry_armor_active = true
	parry_armor_bound_to_counter = true
	parry_armor_real_remaining = 0.0
	if controller != null and controller.has_method("set_parry_armor_rim"):
		controller.set_parry_armor_rim(true, PARRY_RIM_FADE_IN_SEC)
	if not was_active:
		parry_armor_changed.emit(true, false)

func _deactivate_parry_armor(fast_cut: bool = false) -> void:
	var was_active: bool = parry_armor_active
	parry_armor_active = false
	parry_armor_bound_to_counter = false
	parry_armor_real_remaining = 0.0
	deflect_invuln_remaining = 0.0
	if controller != null and controller.has_method("set_parry_armor_rim"):
		controller.set_parry_armor_rim(false, PARRY_RIM_DODGE_CUT_SEC if fast_cut else PARRY_RIM_FADE_OUT_SEC)
	if was_active:
		parry_armor_changed.emit(false, fast_cut)

func _begin_parry_climax_feedback(facing: Vector3) -> void:
	_parry_real_last_usec = Time.get_ticks_usec()
	_parry_slowmo_phase = ParrySlowmoPhase.HARD_FREEZE
	_parry_slowmo_elapsed_real = 0.0
	_parry_slowmo_recover_ease = ParryRecoverEase.QUAD_IN
	Engine.time_scale = parry_hitstop_scale
	if DisplayServer.get_name() != "headless":
		CombatSFX.trigger_parry_audio_vacuum(self, parry_audio_lowpass_hold_duration, parry_audio_lowpass_recover_duration)
		CombatSFX.play_deflect_gold(self, -3.2)
		if controller != null and is_instance_valid(controller.camera_rig):
			if controller.camera_rig.has_method("impulse_shake"):
				controller.camera_rig.impulse_shake(
					parry_clash_shake_strength,
					parry_clash_shake_duration,
					-facing * parry_clash_shake_punch,
					parry_clash_shake_roll_deg
				)
			if controller.camera_rig.has_method("begin_parry_fov_focus"):
				controller.camera_rig.begin_parry_fov_focus(parry_fov_delta, parry_fov_in_duration)
				_parry_fov_holding = true
				_parry_fov_bound_to_counter = false
			elif controller.camera_rig.has_method("impulse_parry_zoom"):
				controller.camera_rig.impulse_parry_zoom(parry_fov_delta, 0.0, parry_fov_in_duration, -1.0, parry_fov_natural_out_duration)
				_parry_fov_holding = true
				_parry_fov_bound_to_counter = false

func _release_parry_fov_focus(out_sec: float) -> void:
	if not _parry_fov_holding and not _parry_fov_bound_to_counter:
		return
	_parry_fov_holding = false
	_parry_fov_bound_to_counter = false
	if controller != null and is_instance_valid(controller.camera_rig):
		if controller.camera_rig.has_method("release_parry_fov"):
			controller.camera_rig.release_parry_fov(out_sec)
		elif controller.camera_rig.has_method("reset_parry_camera_feedback"):
			controller.camera_rig.reset_parry_camera_feedback(false, out_sec)

func _interrupt_parry_slowmo(recover_sec: float = PARRY_SLOWMO_INTERRUPT_RECOVER_SEC,
		recover_ease: int = ParryRecoverEase.EASE_OUT) -> void:
	if _parry_slowmo_phase == ParrySlowmoPhase.NONE:
		return
	if recover_sec <= 0.005:
		_parry_slowmo_phase = ParrySlowmoPhase.NONE
		_parry_slowmo_elapsed_real = 0.0
		_parry_slowmo_recover_ease = ParryRecoverEase.QUAD_IN
		Engine.time_scale = 1.0
		return
	_parry_slowmo_phase = ParrySlowmoPhase.RECOVERING
	_parry_slowmo_elapsed_real = 0.0
	_parry_slowmo_recover_from = Engine.time_scale
	_parry_slowmo_recover_dur = maxf(recover_sec, 0.01)
	_parry_slowmo_recover_ease = recover_ease

func force_reset_parry_systems(immediate_rim: bool = true) -> void:
	_parry_slowmo_phase = ParrySlowmoPhase.NONE
	_parry_slowmo_elapsed_real = 0.0
	_parry_slowmo_recover_ease = ParryRecoverEase.QUAD_IN
	_parry_fov_holding = false
	_parry_fov_bound_to_counter = false
	if not is_equal_approx(Engine.time_scale, 1.0):
		Engine.time_scale = 1.0
	CombatSFX.reset_parry_audio_vacuum()
	if controller != null and is_instance_valid(controller.camera_rig) and controller.camera_rig.has_method("reset_parry_camera_feedback"):
		controller.camera_rig.reset_parry_camera_feedback(immediate_rim, parry_fov_dodge_out_duration)
	var was_parry_active: bool = parry_armor_active
	parry_armor_active = false
	parry_armor_bound_to_counter = false
	parry_armor_real_remaining = 0.0
	deflect_invuln_remaining = 0.0
	if controller != null:
		if immediate_rim and controller.has_method("clear_parry_armor_rim_immediate"):
			controller.clear_parry_armor_rim_immediate()
		elif controller.has_method("set_parry_armor_rim"):
			controller.set_parry_armor_rim(false, PARRY_RIM_DODGE_CUT_SEC)
	if was_parry_active:
		parry_armor_changed.emit(false, true)

func _tick_parry_real_time_systems() -> void:
	var now_usec: int = Time.get_ticks_usec()
	var real_dt: float = 0.016
	if _parry_real_last_usec > 0:
		real_dt = clampf(float(now_usec - _parry_real_last_usec) * 0.000001, 0.0, 0.08)
	_parry_real_last_usec = now_usec

	# 1. 三段式慢动作/硬定格状态机（真实时间驱动，绝不因低 time_scale 卡死）
	match _parry_slowmo_phase:
		ParrySlowmoPhase.HARD_FREEZE:
			_parry_slowmo_elapsed_real += real_dt
			Engine.time_scale = parry_hitstop_scale
			if _parry_slowmo_elapsed_real >= parry_hitstop_duration:
				_parry_slowmo_phase = ParrySlowmoPhase.SLOWMO
				_parry_slowmo_elapsed_real = 0.0
		ParrySlowmoPhase.SLOWMO:
			_parry_slowmo_elapsed_real += real_dt
			var t_blend: float = clampf(_parry_slowmo_elapsed_real / 0.035, 0.0, 1.0)
			Engine.time_scale = lerpf(parry_hitstop_scale, parry_slowmo_scale, t_blend)
			if _parry_slowmo_elapsed_real >= parry_slowmo_duration:
				_parry_slowmo_phase = ParrySlowmoPhase.RECOVERING
				_parry_slowmo_elapsed_real = 0.0
				_parry_slowmo_recover_from = Engine.time_scale
				_parry_slowmo_recover_dur = maxf(parry_slowmo_recover_duration, 0.01)
				_parry_slowmo_recover_ease = ParryRecoverEase.QUAD_IN
				if not _parry_fov_bound_to_counter:
					_release_parry_fov_focus(parry_fov_natural_out_duration)
		ParrySlowmoPhase.RECOVERING:
			_parry_slowmo_elapsed_real += real_dt
			var u: float = clampf(_parry_slowmo_elapsed_real / maxf(_parry_slowmo_recover_dur, 0.01), 0.0, 1.0)
			var eased: float = (1.0 - (1.0 - u) * (1.0 - u)) if _parry_slowmo_recover_ease == ParryRecoverEase.EASE_OUT else (u * u)
			Engine.time_scale = lerpf(_parry_slowmo_recover_from, 1.0, eased)
			if u >= 1.0:
				Engine.time_scale = 1.0
				_parry_slowmo_phase = ParrySlowmoPhase.NONE
				_parry_slowmo_elapsed_real = 0.0
				_parry_slowmo_recover_ease = ParryRecoverEase.QUAD_IN

	# 2. 追击窗口与非绑定态霸体均按真实时间倒计时
	_update_deflect_followup_window(real_dt, last_move_direction)
	if parry_armor_active and not parry_armor_bound_to_counter:
		parry_armor_real_remaining = maxf(0.0, parry_armor_real_remaining - real_dt)
		if parry_armor_real_remaining <= 0.0:
			_deactivate_parry_armor(false)

func apply_deflect_suppression(target: Node, push_dir: Vector3, stagger_sec: float,
		knockback: float, hitstop_sec: float, posture_damage: float, launch_speed: float = 0.0,
		posture_source: StringName = &"counter") -> void:
	if not is_instance_valid(target):
		return
	var dir := Vector3(push_dir.x, 0.0, push_dir.z)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	if stagger_sec > 0.0 and target.has_method("apply_stagger"):
		target.apply_stagger(stagger_sec)
	if target.has_method("apply_hit_reaction") and (knockback > 0.0 or hitstop_sec > 0.0):
		target.apply_hit_reaction(dir, knockback, hitstop_sec, VFXFactory.DEFLECT_GOLD_CORE_COLOR)
	if launch_speed > 0.0 and target.has_method("apply_launch"):
		target.apply_launch(launch_speed)
	if posture_damage > 0.0:
		if target.has_method("apply_posture_damage_from_source"):
			target.apply_posture_damage_from_source(posture_damage, posture_source)
		elif target.has_method("apply_posture_damage"):
			target.apply_posture_damage(posture_damage)
		elif target.has_method("take_posture_damage"):
			target.take_posture_damage(posture_damage)
		elif target.has_method("reduce_posture"):
			target.reduce_posture(posture_damage)
		elif target.has_method("damage_posture"):
			target.damage_posture(posture_damage)
		elif "posture" in target:
			var cur_posture: float = float(target.get("posture"))
			target.set("posture", maxf(0.0, cur_posture - posture_damage))

func _build_grip_rotations() -> Dictionary:
	var hand_rest := skeleton.get_bone_global_rest(skeleton.find_bone("R_Hand")).basis
	var rotations := {}
	for finger in ["Index", "Middle", "Ring", "Little", "Thumb"]:
		for segment in range(3):
			var digit := "R_%s%02d" % [finger, segment + 1]
			var bone := skeleton.find_bone(digit)
			var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
			var hand_to_digit := skeleton.get_bone_global_rest(bone).basis.inverse() * hand_rest
			var curl := [56.0, 78.0, 45.0]
			var axis := Vector3.BACK
			if finger == "Thumb":
				curl = [42.0, 30.0, 26.0]
				axis = Vector3(-0.65, 0.0, 0.75).normalized()
			rotations[digit] = rest * Quaternion((hand_to_digit * axis).normalized(), deg_to_rad(curl[segment]))
	return rotations

func apply_grip_to_clip(clip: Animation, rotations: Dictionary = {}) -> void:
	if clip == null or skeleton == null:
		return
	var rots := rotations if not rotations.is_empty() else _build_grip_rotations()
	for track in range(clip.get_track_count()):
		var digit := String(clip.track_get_path(track)).get_slice(":", 1)
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and rots.has(digit):
			for key in range(clip.track_get_key_count(track)):
				clip.track_set_key_value(track, key, rots[digit])

func apply_grip(clips: AnimationPlayer) -> void:
	var rotations := _build_grip_rotations()
	for clip_name in clips.get_animation_list():
		apply_grip_to_clip(clips.get_animation(clip_name), rotations)

func _eval_bone_global_transform(clip: Animation, rot_tracks: Dictionary, pos_tracks: Dictionary, bone_name: String, time: float) -> Transform3D:
	var chain: Array[int] = []
	var idx := skeleton.find_bone(bone_name)
	while idx >= 0:
		chain.append(idx)
		idx = skeleton.get_bone_parent(idx)
	chain.reverse()
	var xf := Transform3D.IDENTITY
	for b in chain:
		var bname := skeleton.get_bone_name(b)
		var rest := skeleton.get_bone_rest(b)
		var p: Vector3 = clip.position_track_interpolate(pos_tracks[bname], time) if pos_tracks.has(bname) else rest.origin
		var q: Quaternion = clip.rotation_track_interpolate(rot_tracks[bname], time).normalized() if rot_tracks.has(bname) else rest.basis.get_rotation_quaternion()
		xf = xf * Transform3D(Basis(q), p)
	return xf

func apply_two_hand_grip_to_clip(clip: Animation, hilt_offset_y := -0.25) -> void:
	# 为双手斩马刀将左臂与左手五指贴合至长柄下半段，保留成品动捕的右手与全身挥斩轨迹
	if clip == null or skeleton == null:
		return
	var rot_tracks := {}
	var pos_tracks := {}
	for t in clip.get_track_count():
		var bone := String(clip.track_get_path(t)).get_slice(":", 1)
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			rot_tracks[bone] = t
		elif clip.track_get_type(t) == Animation.TYPE_POSITION_3D:
			pos_tracks[bone] = t
	for req in ["L_Clavicle", "L_Upperarm", "L_Forearm", "L_Hand", "R_Hand"]:
		if not rot_tracks.has(req) or skeleton.find_bone(req) < 0:
			return
	var upper_len := skeleton.get_bone_rest(skeleton.find_bone("L_Forearm")).origin.length()
	var fore_len := skeleton.get_bone_rest(skeleton.find_bone("L_Hand")).origin.length()
	if upper_len < 0.05 or fore_len < 0.05:
		return
	var ref_track: int = rot_tracks["L_Upperarm"]
	var key_count := clip.track_get_key_count(ref_track)
	var times: Array[float] = []
	for k in key_count:
		times.append(clip.track_get_key_time(ref_track, k))
	var w_local_pos := Vector3(-0.038, 0.075, -0.020)
	var w_local_basis := Basis(Vector3.RIGHT, deg_to_rad(74.0)) * Basis(Vector3.UP, PI / 2.0)
	var solved := {"L_Upperarm": [], "L_Forearm": [], "L_Hand": []}
	for k in key_count:
		var t := times[k]
		var r_hand_xf := _eval_bone_global_transform(clip, rot_tracks, pos_tracks, "R_Hand", t)
		var weapon_xf := r_hand_xf * Transform3D(w_local_basis, w_local_pos)
		var target_pos: Vector3 = weapon_xf * Vector3(0.0, hilt_offset_y, 0.0)
		var clav_xf := _eval_bone_global_transform(clip, rot_tracks, pos_tracks, "L_Clavicle", t)
		var shoulder_pos: Vector3 = clav_xf * skeleton.get_bone_rest(skeleton.find_bone("L_Upperarm")).origin
		var to_target := target_pos - shoulder_pos
		var max_reach := (upper_len + fore_len) * 0.96
		var dist := clampf(to_target.length(), absf(upper_len - fore_len) + 0.03, max_reach)
		var aim := to_target.normalized() if to_target.length_squared() > 0.0001 else Vector3.FORWARD
		# 肘部极向量偏左下方，避免左臂穿入胸腔
		var pole := Vector3(-0.75, -0.55, 0.35).normalized()
		var bend_normal := aim.cross(pole)
		if bend_normal.length_squared() < 0.001:
			bend_normal = aim.cross(Vector3.DOWN)
		bend_normal = bend_normal.normalized()
		var elbow_dir_perp := bend_normal.cross(aim).normalized()
		var cos_a := clampf((upper_len * upper_len + dist * dist - fore_len * fore_len) / (2.0 * upper_len * dist), -1.0, 1.0)
		var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
		var up_dir := (aim * cos_a + elbow_dir_perp * sin_a).normalized()
		var elbow_pos := shoulder_pos + up_dir * upper_len
		var fore_dir := (target_pos - elbow_pos).normalized()
		var up_t := WuxiaDodgeBuilder.make_arm_basis(up_dir, Vector3.UP, true)
		var up_local := WuxiaDodgeBuilder.blend_local_rot(clip, rot_tracks["L_Upperarm"], t, clav_xf.basis, up_t, 0.92)
		var up_g := clav_xf.basis * Basis(up_local)
		var fore_t := WuxiaDodgeBuilder.make_arm_basis(fore_dir, Vector3.UP, true)
		var fore_local := WuxiaDodgeBuilder.blend_local_rot(clip, rot_tracks["L_Forearm"], t, up_g, fore_t, 0.94)
		var fore_g := up_g * Basis(fore_local)
		var l_hand_t := WuxiaDodgeBuilder.make_arm_basis(fore_dir, weapon_xf.basis.y, true)
		var hand_local := WuxiaDodgeBuilder.blend_local_rot(clip, rot_tracks["L_Hand"], t, fore_g, l_hand_t, 0.85)
		solved["L_Upperarm"].append(up_local)
		solved["L_Forearm"].append(fore_local)
		solved["L_Hand"].append(hand_local)
	for b in ["L_Upperarm", "L_Forearm", "L_Hand"]:
		var tr: int = rot_tracks[b]
		for k in range(clip.track_get_key_count(tr) - 1, -1, -1):
			clip.track_remove_key(tr, k)
		var prev_q: Quaternion = solved[b][0]
		for k in key_count:
			var q: Quaternion = solved[b][k]
			if k > 0 and prev_q.dot(q) < 0.0:
				q = -q
			clip.rotation_track_insert_key(tr, times[k], q)
			prev_q = q
	# 左手五指握持斩马刀长柄
	var l_hand_idx := skeleton.find_bone("L_Hand")
	var l_hand_rest := skeleton.get_bone_global_rest(l_hand_idx).basis
	var l_rots := {}
	for finger in ["Index", "Middle", "Ring", "Little", "Thumb"]:
		for segment in range(3):
			var digit := "L_%s%02d" % [finger, segment + 1]
			var bone := skeleton.find_bone(digit)
			if bone < 0:
				continue
			var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
			var hand_to_digit := skeleton.get_bone_global_rest(bone).basis.inverse() * l_hand_rest
			var curl := [56.0, 78.0, 45.0]
			var axis := Vector3.FORWARD
			if finger == "Thumb":
				curl = [42.0, 30.0, 26.0]
				axis = Vector3(0.65, 0.0, 0.75).normalized()
			l_rots[digit] = rest * Quaternion((hand_to_digit * axis).normalized(), deg_to_rad(curl[segment]))
	for track in range(clip.get_track_count()):
		var digit := String(clip.track_get_path(track)).get_slice(":", 1)
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and l_rots.has(digit):
			for key in range(clip.track_get_key_count(track)):
				clip.track_set_key_value(track, key, l_rots[digit])

func orient_for_light_swing() -> void:
	_light_assist_target = null
	_light_orient_timer = 0.0
	if Input.is_key_pressed(KEY_ALT) or controller.camera_rig == null:
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var prefer_dir: Vector3 = Vector3.ZERO
	if input.length_squared() > 0.04:
		prefer_dir = Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, controller.camera_rig.rotation.y)
		controller.visual.rotation.y = atan2(-prefer_dir.x, -prefer_dir.z)
	else:
		prefer_dir = -controller.visual.global_basis.z
		prefer_dir.y = 0.0
	var assist_target: Node3D = find_combat_assist_target(_get_light_assist_range(), LIGHT_ASSIST_CONE_DEG, prefer_dir)
	if assist_target != null:
		_light_assist_target = assist_target
		_light_orient_timer = LIGHT_ASSIST_ORIENT_DURATION

func begin_light_stage(stage: int, start_time := 0.0) -> void:
	in_dodge_attack = false
	light_hitstop_used = false
	light_hitstop_remaining = 0.0
	light_hit_pending = false
	light_hit_confirmed = false
	heavy_cue_fired = false
	finisher_spin1_hit_fired = false
	finisher_spin2_fired = false
	finisher_slam_fired = false
	long_blade_sheathe_cue_fired = false
	orient_for_light_swing()
	_sync_stage_hitbox_reach(stage, false)
	if _is_zanbato_equipped():
		var zb_stage := clampi(stage, 0, 2)
		CombatSFX.play(self, &"attack_heavy_swing", [1.02, 0.92, 0.78][zb_stage], [-3.5, -2.5, -1.0][zb_stage], 0.03)
	elif _is_long_blade_equipped():
		var lb_stage := clampi(stage, 0, 3)
		if lb_stage == 2:
			var move_in := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
			long_blade_spin_side = -1.0 if move_in.x < -0.15 else 1.0
		if lb_stage <= 1:
			CombatSFX.play(self, &"attack_light_swing", [0.98, 0.92][lb_stage], [-3.8, -3.0][lb_stage], 0.025)
		elif lb_stage == 2:
			CombatSFX.play(self, &"attack_heavy_swing", 1.08, -2.2, 0.025)
		else:
			CombatSFX.play(self, &"attack_heavy_swing", 0.92, -1.2, 0.02)
	else:
		var fx_stage := clampi(stage, 0, LIGHT_TINTS.size() - 1)
		if fx_stage <= 2:
			CombatSFX.play(self, &"attack_light_swing", [1.06, 1.00, 0.94][fx_stage], [-5.5, -5.0, -4.5][fx_stage], 0.03)
		elif fx_stage == 3:
			CombatSFX.play(self, &"attack_heavy_swing", 0.98, -3.0, 0.03)
	weapon.begin(
		stage,
		_get_hit_window(stage),
		start_time,
		_get_damage_mult(stage),
		null,
		_get_stagger(stage),
		_get_knockback(stage),
		_get_hitstop(stage),
		_get_tint(stage)
	)
	if _is_long_blade_equipped() and current_weapon != null and controller != null and controller.visual != null:
		var lb_idx := clampi(stage, 0, LongBladeComboBuilder.ARC_ANGLES_DEG.size() - 1)
		var arc_deg := float(LongBladeComboBuilder.ARC_ANGLES_DEG[lb_idx])
		var base_len := current_weapon.blade_length
		# 各段扇面判定半径：前 3 段覆盖宽幅控场扇面，第 4 段延伸至物理刀长的 1.5 倍半月刀罡范围
		var arc_radii := [base_len + 0.50, base_len * 1.12 + 0.50, base_len * 1.20 + 0.52, base_len * 1.50 + 0.58]
		weapon.configure_arc_hitbox(controller.visual, arc_deg, float(arc_radii[lb_idx]), 0.95, 1.25)

func _start_dodge_attack() -> void:
	combo_grace_remaining = 0.0
	dodge_attack_window_remaining = 0.0
	in_dodge_attack = true
	swing_started_at = 0.0
	light_hitstop_used = false
	light_hitstop_remaining = 0.0
	light_hit_pending = false
	light_hit_confirmed = false
	heavy_cue_fired = false
	finisher_spin1_hit_fired = false
	finisher_spin2_fired = false
	finisher_slam_fired = false
	orient_for_light_swing()
	_sync_stage_hitbox_reach(0, true)
	if dodge_attack_one_shot != null:
		dodge_attack_one_shot.fadeout_time = DEFAULT_COMBAT_FADEOUT
	tree.set("parameters/idle_variation/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	tree.set("parameters/dodge_attack/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	tree.advance(0.0)
	if _is_long_blade_equipped():
		CombatSFX.play(self, &"attack_light_swing", 1.12, -2.8, 0.02)
		if DisplayServer.get_name() != "headless" and controller.get_parent() != null:
			CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
				Color(0.06, 0.10, 0.15), Color(0.84, 0.95, 1.0), 0.18, 2.1)
	else:
		CombatSFX.play(self, &"attack_heavy_swing", 1.12, -3.0, 0.02)
	weapon.begin(
		0,
		current_weapon.dodge_attack_hit_window,
		0.0,
		current_weapon.dodge_attack_damage_multiplier,
		null,
		current_weapon.dodge_attack_stagger,
		current_weapon.dodge_attack_knockback,
		current_weapon.dodge_attack_hitstop,
		Color(0.92, 0.95, 1.0)
	)
	_sync_buffer_mirrors()

func _start_combo_stage(stage: int) -> void:
	combo_grace_remaining = 0.0
	dodge_attack_window_remaining = 0.0
	in_dodge_attack = false
	swing_started_at = _get_swing_end(stage - 1) if stage > 0 else 0.0
	if combat_one_shot != null:
		combat_one_shot.fadeout_time = DEFAULT_COMBAT_FADEOUT
	tree.set("parameters/idle_variation/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	tree.set("parameters/combat_speed/scale", 1.0)
	tree.set("parameters/combat/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	tree.set("parameters/combat_seek/seek_request", swing_started_at)
	tree.advance(0.0)
	begin_light_stage(stage, swing_started_at)
	_sync_buffer_mirrors()

func _advance_combo_stage(next_stage: int) -> void:
	swing_started_at = _get_swing_end(next_stage - 1)
	if absf(float(weapon.elapsed) - swing_started_at) > 0.002:
		weapon.finish()
		tree.set("parameters/combat_seek/seek_request", swing_started_at)
		tree.advance(0.0)
	begin_light_stage(next_stage, swing_started_at)
	_sync_buffer_mirrors()

func begin() -> void:
	buffer_intent(CancelProfile.Intent.ATTACK)
	try_consume_buffered_intents(last_move_direction)

func finish(fadeout_time := -1.0) -> void:
	var was_dodge_atk := in_dodge_attack
	in_dodge_attack = false
	combo_grace_remaining = 0.0
	dodge_preserves_combo = false
	light_hitstop_remaining = 0.0
	light_hitstop_used = false
	light_hit_pending = false
	light_hit_confirmed = false
	_light_assist_target = null
	_light_orient_timer = 0.0
	tree.set("parameters/combat_speed/scale", 0.0)
	if was_dodge_atk:
		if fadeout_time > 0.0 and controller != null and controller.animation_driver != null and controller.animation_driver.has_method("apply_cancel_fadeout"):
			controller.animation_driver.apply_cancel_fadeout("dodge_attack", fadeout_time)
		else:
			if dodge_attack_one_shot != null:
				dodge_attack_one_shot.fadeout_time = DEFAULT_COMBAT_FADEOUT
			tree.set("parameters/dodge_attack/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	else:
		if fadeout_time > 0.0 and controller != null and controller.animation_driver != null and controller.animation_driver.has_method("apply_cancel_fadeout"):
			controller.animation_driver.apply_cancel_fadeout("combat", fadeout_time)
		else:
			if combat_one_shot != null:
				combat_one_shot.fadeout_time = DEFAULT_COMBAT_FADEOUT
			tree.set("parameters/combat/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	weapon.finish()
	_sync_stage_hitbox_reach(0, true)
	_sync_buffer_mirrors()

func cancel_for_dodge() -> void:
	deflect_window_remaining = 0.0
	_interrupt_parry_slowmo(parry_dodge_recover_duration, ParryRecoverEase.EASE_OUT)
	CombatSFX.recover_parry_audio_vacuum(self, parry_audio_lowpass_dodge_recover_duration)
	_release_parry_fov_focus(parry_fov_dodge_out_duration)
	_deactivate_parry_armor(true)
	_clear_deflect_followup_window()
	var active_skill := get_active_skill()
	if active_skill != null:
		clear_input_buffer()
		active_skill.cancel(false, CANCEL_TO_DODGE_XFADE)
		return
	var can_continue: bool = allow_dodge_preserve_combo and not in_dodge_attack and weapon.combo_index < _get_combo_count() - 1 and (
		weapon.attacking or combo_grace_remaining > 0.0)
	clear_input_buffer()
	finish(CANCEL_TO_DODGE_XFADE)
	dodge_preserves_combo = can_continue

func cancel_for_move(move_direction: Vector3) -> void:
	deflect_window_remaining = 0.0
	_clear_deflect_followup_window()
	var active_skill := get_active_skill()
	clear_input_buffer()
	if active_skill != null:
		active_skill.cancel(true, CANCEL_TO_LOCOMOTION_XFADE)
	elif weapon.attacking:
		finish(CANCEL_TO_LOCOMOTION_XFADE)
	if controller != null and controller.has_method("on_move_cancel_from_combat"):
		controller.on_move_cancel_from_combat(move_direction)

func _update_sprint_weapon_grip(delta: float, force_forehand := false) -> void:
	if weapon == null or controller == null:
		return
	var base_pos := current_weapon.hand_offset_position if current_weapon != null else FOREHAND_WEAPON_POS
	var rev_pos := current_weapon.sprint_hand_offset_position if current_weapon != null else REVERSE_WEAPON_POS
	var base_pitch := current_weapon.hand_offset_rotation_deg.x if current_weapon != null else FOREHAND_WEAPON_ANGLE_DEG
	var rev_pitch := sprint_grip_rotation_deg
	if force_forehand or not sprint_grip_enabled:
		if sprint_grip_blend > 0.0:
			sprint_grip_blend = 0.0
			weapon.position = base_pos
			weapon.basis = current_weapon.get_hand_basis() if current_weapon != null else Basis(Vector3.RIGHT, deg_to_rad(base_pitch)) * Basis(Vector3.UP, PI / 2.0)
		return
	var planar_speed := Vector2(controller.velocity.x, controller.velocity.z).length()
	var want_reverse: bool = (
		not weapon.attacking
		and get_active_skill() == null
		and not controller.dodging
		and planar_speed > controller.walk_speed + 0.9
	)
	var target := 1.0 if want_reverse else 0.0
	var rate := 8.5 if want_reverse else 12.0
	sprint_grip_blend = move_toward(sprint_grip_blend, target, rate * delta)
	var w := smoothstep(0.0, 1.0, sprint_grip_blend)
	weapon.position = base_pos.lerp(rev_pos, w)
	var angle_deg := lerpf(base_pitch, rev_pitch, w)
	weapon.basis = current_weapon.get_hand_basis(angle_deg) if current_weapon != null else Basis(Vector3.RIGHT, deg_to_rad(angle_deg)) * Basis(Vector3.UP, PI / 2.0)

func _find_slot_for_skill(skill: Node) -> String:
	for slot_key: Variant in active_skill_slots.keys():
		if active_skill_slots[slot_key] == skill:
			return String(slot_key)
	return ""


func _find_script_path_for_skill(skill: Node) -> String:
	for path_key: Variant in _installed_skills.keys():
		if _installed_skills[path_key] == skill:
			return String(path_key)
	var slot_key: String = _find_slot_for_skill(skill)
	if not slot_key.is_empty() and _slot_script_paths.has(slot_key):
		return String(_slot_script_paths[slot_key])
	return ""


func _replace_handed_off_skill(old_skill: Node, slot_key: String, script_path: String,
		preserved_cd: float, preserved_elem: StringName) -> void:
	if not script_path.is_empty() and _installed_skills.get(script_path, null) == old_skill:
		_installed_skills.erase(script_path)
	var reg_idx: int = active_regular_skills.find(old_skill)
	if reg_idx >= 0:
		active_regular_skills.remove_at(reg_idx)
	var ult_idx: int = active_ultimate_skills.find(old_skill)
	if ult_idx >= 0:
		active_ultimate_skills.remove_at(ult_idx)
	if active_deflect_skill == old_skill:
		active_deflect_skill = null
	if script_path.is_empty():
		return
	var replacement: Node = _ensure_skill_installed(script_path)
	if replacement == null:
		return
	if "cooldown_remaining" in replacement:
		replacement.set("cooldown_remaining", preserved_cd)
	if replacement.has_method("set_element_type"):
		replacement.set_element_type(preserved_elem)
	elif "element_type" in replacement:
		replacement.set("element_type", preserved_elem)
	if not slot_key.is_empty():
		active_skill_slots[slot_key] = replacement
		if slot_key == "RMB":
			active_deflect_skill = replacement
		elif bool(replacement.is_ultimate):
			active_ultimate_skills.append(replacement)
		else:
			active_regular_skills.append(replacement)
	if replacement.has_method("rebind_weapon"):
		replacement.rebind_weapon(weapon)


func _on_shadow_clone_expired(clone: Node) -> void:
	var idx: int = active_shadow_clones.find(clone)
	if idx >= 0:
		active_shadow_clones.remove_at(idx)
	shadow_clone_expired.emit(clone)


func _perform_enhanced_dodge(move_direction: Vector3) -> bool:
	if controller == null or controller.visual == null or weapon == null:
		return false
	if controller.dodging:
		if controller.has_method("cancel_dodge_for_action"):
			controller.cancel_dodge_for_action()
		else:
			controller.dodging = false

	var active_skill: Node = get_active_skill()
	var is_light_attack: bool = (active_skill == null and bool(weapon.attacking))

	enhanced_dodge_cooldown_remaining = ENHANCED_DODGE_COOLDOWN
	deflect_window_remaining = 0.0
	# 右键闪避最高优先级退出弹反霸体无敌与边缘高亮，并在 0.05s / 0.08s / 0.18s 内顺滑归位时间、音频低通与相机 FOV
	_interrupt_parry_slowmo(parry_dodge_recover_duration, ParryRecoverEase.EASE_OUT)
	CombatSFX.recover_parry_audio_vacuum(self, parry_audio_lowpass_dodge_recover_duration)
	_release_parry_fov_focus(parry_fov_dodge_out_duration)
	_deactivate_parry_armor(true)
	_clear_deflect_followup_window()
	clear_input_buffer()

	# 若被中断的是带电影运镜的大招，立即恢复玩家镜头机位
	if is_instance_valid(controller.camera_rig) and controller.camera_rig.has_method("clear_cinematic_framing"):
		controller.camera_rig.clear_cinematic_framing()

	var spawn_parent: Node = controller.get_parent()
	var spawn_pos: Vector3 = controller.global_position
	var spawn_yaw: float = controller.visual.rotation.y
	var idle_clip: Animation = anim_clips.get_animation("idle") if (anim_clips != null and anim_clips.has_animation("idle")) else null

	var clone_node: ShadowCloneActorScript = null
	if spawn_parent != null:
		_next_clone_id += 1
		clone_node = ShadowCloneActorScript.new()
		clone_node.name = "ShadowClone_%d" % _next_clone_id
		spawn_parent.add_child(clone_node)
		clone_node.clone_expired.connect(_on_shadow_clone_expired)
		active_shadow_clones.append(clone_node)

	if active_skill != null and active_skill == active_deflect_skill:
		# 正在执行弹反/弹反攻击：立刻终止反击状态、动画、Hitbox 与所有未打出的后续连段；分身仅保留静态残影绝不代打反击
		active_skill.cancel(false, 0.06)
		weapon.finish()
		if clone_node != null:
			clone_node.spawn_static_idle_clone(
				self,
				_next_clone_id,
				spawn_pos,
				spawn_yaw,
				current_weapon,
				weapon,
				idle_clip
			)
	elif active_skill != null:
		var slot_key: String = _find_slot_for_skill(active_skill)
		var script_path: String = _find_script_path_for_skill(active_skill)
		var old_cd: float = float(active_skill.cooldown_remaining) if "cooldown_remaining" in active_skill else 0.0
		var old_elem: StringName = active_skill.element_type if "element_type" in active_skill else &"none"
		var act_name: String = String(active_skill.action) if "action" in active_skill else ""
		var req_path: String = String(active_skill.request_path) if "request_path" in active_skill else ""
		var skill_clip: Animation = anim_clips.get_animation(act_name) if (anim_clips != null and not act_name.is_empty() and anim_clips.has_animation(act_name)) else null

		if clone_node != null:
			clone_node.takeover_active_skill(
				self,
				_next_clone_id,
				active_skill,
				spawn_pos,
				spawn_yaw,
				current_weapon,
				weapon,
				idle_clip,
				skill_clip
			)
		else:
			active_skill.cancel(false, CANCEL_TO_DODGE_XFADE)

		# 本体立即中止技能动画与武器判定框，并无缝装回干净的新技能实例
		if not req_path.is_empty() and is_instance_valid(tree):
			if controller.animation_driver != null and controller.animation_driver.has_method("apply_cancel_fadeout") and not act_name.is_empty():
				controller.animation_driver.apply_cancel_fadeout(act_name, CANCEL_TO_DODGE_XFADE)
			else:
				tree.set(req_path, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
		weapon.finish()
		_replace_handed_off_skill(active_skill, slot_key, script_path, old_cd, old_elem)
	elif is_light_attack:
		var stage: int = clampi(int(weapon.combo_index), 0, _get_combo_count() - 1)
		var anim_name: String = dodge_attack_anim_node.animation if (in_dodge_attack and dodge_attack_anim_node != null) else (light_attack_node.animation if light_attack_node != null else "Sword_Combo_Playback")
		var combo_clip: Animation = anim_clips.get_animation(anim_name) if (anim_clips != null and anim_clips.has_animation(anim_name)) else null
		var end_t: float = current_weapon.dodge_attack_duration if (in_dodge_attack and current_weapon != null) else _get_swing_end(stage)
		var lunge_vel: Vector3 = get_light_lunge_velocity()
		var lunge_spd: float = Vector2(lunge_vel.x, lunge_vel.z).length()
		var lunge_dir: Vector3 = Vector3(lunge_vel.x, 0.0, lunge_vel.z).normalized() if lunge_spd > 0.01 else (-controller.visual.global_basis.z).normalized()

		if clone_node != null:
			clone_node.takeover_light_attack(
				self,
				_next_clone_id,
				spawn_pos,
				spawn_yaw,
				current_weapon,
				weapon,
				idle_clip,
				combo_clip,
				float(weapon.elapsed),
				end_t,
				lunge_dir,
				lunge_spd
			)
		finish(CANCEL_TO_DODGE_XFADE)
	else:
		# 非攻击状态（站立/跑动/普通闪避）：原地生成保持朝向与持武待机姿态的静态半透明分身（无伤害），停留 0.8s 后渐隐
		if clone_node != null:
			clone_node.spawn_static_idle_clone(
				self,
				_next_clone_id,
				spawn_pos,
				spawn_yaw,
				current_weapon,
				weapon,
				idle_clip
			)

	if clone_node != null:
		shadow_clone_spawned.emit(clone_node)

	# 0.25s 方向记忆缓冲：当前 WASD -> 记忆方向 -> 面朝方向
	var dash_dir: Vector3 = move_direction
	if controller.has_method("resolve_enhanced_dodge_direction"):
		dash_dir = controller.resolve_enhanced_dodge_direction(move_direction)

	# 清空本体残留速度，高速贴身半距强化闪避
	controller.velocity = Vector3.ZERO
	controller.start_dodge(dash_dir, true, true)
	enhanced_dodge_triggered.emit(ENHANCED_DODGE_COOLDOWN)
	return true


func _physics_process(delta: float) -> void:
	combat_clock += delta
	deflect_cooldown_remaining = maxf(0.0, deflect_cooldown_remaining - delta)
	deflect_invuln_remaining = maxf(0.0, deflect_invuln_remaining - delta)
	enhanced_dodge_cooldown_remaining = maxf(0.0, enhanced_dodge_cooldown_remaining - delta)
	for skill: Node in _installed_skills.values():
		if is_instance_valid(skill):
			skill.tick_cooldown(delta)
	if parry_armor_bound_to_counter or _parry_fov_bound_to_counter:
		var counter_still_running: bool = (
			active_deflect_skill != null
			and bool(active_deflect_skill.active)
			and (not active_deflect_skill.has_method("is_in_deflect_counter") or bool(active_deflect_skill.is_in_deflect_counter()))
		)
		if parry_armor_bound_to_counter and not counter_still_running:
			_deactivate_parry_armor(false)
		if _parry_fov_bound_to_counter:
			var finisher_fired: bool = (
				active_deflect_skill != null
				and "counter_hit_fired" in active_deflect_skill
				and bool(active_deflect_skill.get("counter_hit_fired"))
			)
			if finisher_fired or not counter_still_running:
				_release_parry_fov_focus(parry_fov_counter_out_duration)
	if ui_input_blocked:
		tree.advance(delta)
		return
	capture_inputs()
	if resonance_hitstop_remaining > 0.0:
		var res_held: float = minf(resonance_hitstop_remaining, delta)
		resonance_hitstop_remaining -= res_held
		for entry: Dictionary in input_buffer:
			entry["expires_at"] = float(entry["expires_at"]) + res_held
		if resonance_hitstop_remaining > 0.0:
			return
	var active_skill: Node = get_active_skill()
	if weapon != null:
		var is_fire_skill_active: bool = (
			active_skill != null
			and active_skill != active_deflect_skill
			and "element_type" in active_skill
			and VFXFactory.normalize_element_type(active_skill.get("element_type")) == &"fire"
		)
		VFXFactory.set_weapon_fire_coat(weapon, is_fire_skill_active)
	if active_skill != null:
		if active_skill == active_deflect_skill and deflect_window_remaining > 0.0:
			deflect_window_remaining = maxf(0.0, deflect_window_remaining - delta)
		elif active_skill != active_deflect_skill:
			deflect_window_remaining = 0.0
		var skill_hold := float(active_skill.get_hitstop_remaining()) if active_skill.has_method("get_hitstop_remaining") else 0.0
		if skill_hold > 0.0:
			var held_skill := minf(skill_hold, delta)
			for entry in input_buffer:
				entry["expires_at"] = float(entry["expires_at"]) + held_skill
		_update_sprint_weapon_grip(delta, true)
		active_skill.step(delta)
		if active_skill.active:
			active_skill.refresh_hit_confirm()
		else:
			deflect_window_remaining = 0.0
		try_consume_buffered_intents(last_move_direction)
		return
	deflect_window_remaining = 0.0
	combo_grace_remaining = maxf(0.0, combo_grace_remaining - delta)
	dodge_attack_window_remaining = maxf(0.0, dodge_attack_window_remaining - delta)
	_flush_dodge_combo_grace()
	try_consume_buffered_intents(last_move_direction)
	if get_active_skill() != null:
		_update_sprint_weapon_grip(delta, true)
		return
	_update_sprint_weapon_grip(delta, weapon.attacking)
	if not weapon.attacking:
		tree.advance(delta)
		return
	var held := minf(light_hitstop_remaining, delta)
	light_hitstop_remaining -= held
	if held > 0.0:
		for entry in input_buffer:
			entry["expires_at"] = float(entry["expires_at"]) + held
	if light_hit_pending and light_hitstop_remaining <= 0.0:
		light_hit_confirmed = true
		if try_consume_buffered_intents(last_move_direction):
			return
	var step_delta := delta - held
	if step_delta <= 0.0:
		return

	# 闪避派生攻击步进（例如长刀快速上挑/拔刀斩）
	if in_dodge_attack and current_weapon != null:
		var da_dur := maxf(current_weapon.dodge_attack_duration, 0.1)
		var da_rem := da_dur - float(weapon.elapsed)
		var da_step := minf(da_rem, step_delta)
		tree.advance(da_step)
		weapon.sample(da_step)
		if light_hit_pending and light_hitstop_remaining <= 0.0:
			light_hit_confirmed = true
		if da_rem <= step_delta:
			var next_atk := _find_buffered_entry([CancelProfile.Intent.ATTACK])
			if not next_atk.is_empty():
				_consume_buffered_entry(next_atk)
				finish(CANCEL_TO_SKILL_XFADE)
				_start_combo_stage(0)
			else:
				finish()
			var da_left := step_delta - da_step
			if da_left > 0.0:
				tree.advance(da_left)
				if weapon.attacking:
					weapon.sample(da_left)
		else:
			try_consume_buffered_intents(last_move_direction)
		return

	var stage: int = weapon.combo_index
	var stage_elapsed: float = float(weapon.elapsed) - swing_started_at
	# 长剑第 5 段第一下旋转（stage_elapsed >= 0.26s）同步结算旋斩伤害（与第 2 段普攻倍率一致）
	if stage == 4 and not _is_zanbato_equipped() and not _is_long_blade_equipped() and not finisher_spin1_hit_fired and stage_elapsed >= 0.26:
		finisher_spin1_hit_fired = true
		_fire_straight_sword_finisher_spin1_hit()
	# 起手前几帧平滑轻度面向吸附修正（不生硬瞬转，避免 3D 原地挥空）
	if _light_orient_timer > 0.0:
		_light_orient_timer = maxf(0.0, _light_orient_timer - step_delta)
		if is_instance_valid(_light_assist_target) and _is_valid_assist_target(_light_assist_target) and is_instance_valid(controller) and is_instance_valid(controller.visual):
			var to_assist: Vector3 = _light_assist_target.global_position - controller.global_position
			to_assist.y = 0.0
			if to_assist.length_squared() > 0.01:
				var desired_yaw: float = atan2(-to_assist.x, -to_assist.z)
				controller.visual.rotation.y = lerp_angle(controller.visual.rotation.y, desired_yaw, 1.0 - exp(-22.0 * step_delta))
	if DisplayServer.get_name() != "headless" and controller.get_parent() != null:
		if _is_zanbato_equipped():
			# 斩马刀重斩视觉表现：第 2 段横斩破风残影、第 3 段过头重砸地面裂坑冲击波 + 扬尘碎石
			if stage == 1 and not heavy_cue_fired and stage_elapsed >= 0.24:
				heavy_cue_fired = true
				CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
					Color(0.08, 0.09, 0.11), Color(0.84, 0.88, 0.94), 0.24, 2.5)
			elif stage == 2 and not finisher_slam_fired and stage_elapsed >= 0.49:
				finisher_slam_fired = true
				var fwd_lb: Vector3 = -controller.visual.global_basis.z
				fwd_lb.y = 0.0
				fwd_lb = fwd_lb.normalized() if fwd_lb.length_squared() > 0.001 else Vector3.FORWARD
				_spawn_zanbato_finisher_slam_vfx(controller.get_parent(), controller.global_position, fwd_lb)
				CombatSFX.play(self, &"sfx_swing_zanbato_heavy", 0.96, -4.2, 0.02)
				CombatSFX.play(self, &"sfx_heavy_slam_impact", 0.96, -4.0, 0.02)
				if is_instance_valid(controller.camera_rig):
					if controller.camera_rig.has_method("impulse_shake"):
						controller.camera_rig.impulse_shake(0.56, 0.22, fwd_lb * 0.12 + Vector3(0.0, -0.09, 0.0), 0.75)
					if controller.camera_rig.has_method("impulse_fov"):
						controller.camera_rig.impulse_fov(-2.0, 0.03, 0.18)
		elif _is_long_blade_equipped():
			# 长刀 4 段大弧度游走特效：
			# 第 1 段顺步平撩破风残影、第 2 段 220° 反手大横扫风环、第 3 段 360° 旋身回环气浪、第 4 段 1.5x 半月形刀罡与微收刀余韵
			if stage == 0 and not heavy_cue_fired and stage_elapsed >= 0.14:
				heavy_cue_fired = true
				CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
					Color(0.06, 0.09, 0.13), Color(0.84, 0.94, 1.0), 0.15, 1.8)
			elif stage == 1 and not heavy_cue_fired and stage_elapsed >= 0.16:
				heavy_cue_fired = true
				CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
					Color(0.06, 0.10, 0.14), Color(0.86, 0.96, 1.0), 0.19, 2.1)
				VFXFactory.spawn_shockwave_ring(controller.get_parent(), controller.global_position + Vector3.UP * 0.96,
					Vector3.UP, 2.45, 0.20, {"weapon_style": &"long_blade", "element_type": &"none", "is_light_attack": true})
			elif stage == 2 and not heavy_cue_fired and stage_elapsed >= 0.24:
				heavy_cue_fired = true
				CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
					Color(0.06, 0.12, 0.18), Color(0.78, 0.94, 1.0), 0.23, 2.5)
				VFXFactory.spawn_shockwave_ring(controller.get_parent(), controller.global_position + Vector3.UP * 0.96,
					Vector3.UP, 2.95, 0.22, {"weapon_style": &"long_blade", "element_type": &"none", "is_light_attack": true})
			elif stage == 3:
				if not finisher_slam_fired and stage_elapsed >= 0.22:
					finisher_slam_fired = true
					var fwd_kt: Vector3 = -controller.visual.global_basis.z
					fwd_kt.y = 0.0
					fwd_kt = fwd_kt.normalized() if fwd_kt.length_squared() > 0.001 else Vector3.FORWARD
					CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
						Color(0.10, 0.11, 0.14), Color(1.0, 0.95, 0.82), 0.24, 2.8)
					_spawn_long_blade_crescent_finisher_vfx(controller.get_parent(), controller.global_position, fwd_kt)
					if is_instance_valid(controller.camera_rig) and controller.camera_rig.has_method("impulse_shake"):
						controller.camera_rig.impulse_shake(0.32, 0.17, fwd_kt * 0.11, 0.48)
				if not long_blade_sheathe_cue_fired and stage_elapsed >= 0.62:
					long_blade_sheathe_cue_fired = true
					CombatSFX.play(self, &"ult_moon_sheathe", 1.12, -10.0, 0.02)
		else:
			# 直剑 5 段渐进特效（保持 Phase 1 表现完全不变）
			if stage == 2 and not heavy_cue_fired and stage_elapsed >= 0.16:
				heavy_cue_fired = true
				CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
					Color(0.05, 0.12, 0.20), Color(0.62, 0.90, 1.0), 0.18, 1.9)
			elif stage == 3 and not heavy_cue_fired and stage_elapsed >= 0.14:
				heavy_cue_fired = true
				CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
					Color(0.06, 0.16, 0.26), Color(0.42, 0.88, 1.0), 0.24, 2.6)
			elif stage == 4:
				if not heavy_cue_fired and stage_elapsed >= 0.26:
					heavy_cue_fired = true
					CombatSFX.play(self, &"attack_light_swing", 0.86, -3.5, 0.03)
					CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
						Color(0.06, 0.14, 0.26), Color(0.52, 0.88, 1.0), 0.28, 2.8)
					VFXFactory.spawn_shockwave_ring(controller.get_parent(), controller.global_position + Vector3.UP * 0.95,
						Vector3.UP, 1.95, 0.18, {"weapon_style": &"straight_sword", "element_type": &"none", "is_light_attack": true})
				if not finisher_spin2_fired and stage_elapsed >= 0.58:
					finisher_spin2_fired = true
					CombatSFX.play(self, &"attack_heavy_swing", 1.04, -2.5, 0.03)
					CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
						Color(0.14, 0.12, 0.08), Color(1.0, 0.84, 0.42), 0.30, 3.3)
					VFXFactory.spawn_shockwave_ring(controller.get_parent(), controller.global_position + Vector3.UP * 0.95,
						Vector3.UP, 2.40, 0.20, {"weapon_style": &"straight_sword", "element_type": &"none", "is_light_attack": true})
				if not finisher_slam_fired and stage_elapsed >= 0.88:
					finisher_slam_fired = true
					CombatSFX.play(self, &"attack_heavy_swing", 0.82, -1.5, 0.02)
					var fwd: Vector3 = -controller.visual.global_basis.z
					fwd.y = 0.0
					fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
					var slam_pt: Vector3 = controller.global_position + fwd * 1.15 + Vector3.UP * 0.08
					VFXFactory.spawn_shockwave_ring(controller.get_parent(), slam_pt, Vector3.UP,
						2.95, 0.22, {"weapon_style": &"straight_sword", "element_type": &"none", "is_light_attack": true, "is_ground_slam": true})
					if is_instance_valid(controller.camera_rig) and controller.camera_rig.has_method("impulse_shake"):
						controller.camera_rig.impulse_shake(0.26, 0.15, Vector3(0.0, -0.05, 0.0), 0.38)
	var speed_scale: float = _compute_light_stage_speed_scale(stage, stage_elapsed)
	var scaled_step_delta: float = step_delta * speed_scale
	var remaining: float = _get_swing_end(stage) - weapon.elapsed
	var attack_delta := minf(remaining, scaled_step_delta)
	tree.advance(attack_delta)
	weapon.sample(attack_delta)
	if light_hit_pending and light_hitstop_remaining <= 0.0:
		light_hit_confirmed = true
	if remaining <= scaled_step_delta:
		var attack_entry := _find_buffered_entry([CancelProfile.Intent.ATTACK])
		if not attack_entry.is_empty() and stage < _get_combo_count() - 1:
			_consume_buffered_entry(attack_entry)
			_advance_combo_stage(stage + 1)
		else:
			finish()
			if stage < _get_combo_count() - 1:
				var unscaled_used: float = attack_delta / maxf(speed_scale, 0.1)
				combo_grace_remaining = combo_grace_time - maxf(0.0, step_delta - unscaled_used)
		var leftover := maxf(0.0, scaled_step_delta - attack_delta)
		if leftover > 0.0:
			tree.advance(leftover)
			if weapon.attacking:
				weapon.sample(leftover)
	else:
		try_consume_buffered_intents(last_move_direction)

func _fire_straight_sword_finisher_spin1_hit() -> void:
	if controller == null or weapon == null:
		return
	var world: World3D = controller.get_world_3d()
	if world == null:
		return
	var cyl := CylinderShape3D.new()
	cyl.radius = 2.55
	cyl.height = 2.20
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cyl
	q.collision_mask = 4
	q.transform = Transform3D(Basis.IDENTITY, controller.global_position + Vector3.UP * 1.0)
	var dmg: float = float(weapon.damage) * _get_damage_mult(1)
	var stg: float = _get_stagger(1)
	var kb: float = _get_knockback(1) * 0.45
	var hs: float = _get_hitstop(1)
	var tint: Color = _get_tint(1)
	var seen: Dictionary = {}
	var hit_any: bool = false
	for res: Dictionary in world.direct_space_state.intersect_shape(q):
		var target: Object = res.get("collider", null)
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid: int = target.get_instance_id()
		if seen.has(tid):
			continue
		seen[tid] = true
		var t_node: Node3D = target as Node3D
		var push: Vector3 = t_node.global_position - controller.global_position
		push.y = 0.0
		var push_dir: Vector3 = push.normalized() if push.length_squared() > 0.01 else (-controller.visual.global_basis.z).normalized()
		t_node.receive_hit(dmg)
		if stg > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stg)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(push_dir, kb, hs, tint)
		notify_hit_landed(t_node, dmg, &"none", false, &"light_attack")
		hit_any = true
	if hit_any:
		light_hitstop_remaining = maxf(light_hitstop_remaining, _get_player_hitstop(1))
		CombatSFX.play_hit_feedback(self, false, &"none", -4.0)
		if DisplayServer.get_name() != "headless" and is_instance_valid(controller.camera_rig) and controller.camera_rig.has_method("impulse_shake"):
			controller.camera_rig.impulse_shake(0.24, 0.11, Vector3.ZERO, 0.30)

func _spawn_zanbato_finisher_slam_vfx(host: Node, origin: Vector3, fwd: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	var slam_pt: Vector3 = origin + fwd * 1.55
	var yaw_basis := Basis(Vector3.UP, atan2(-fwd.x, -fwd.z))

	# 1. 程序化地面裂坑与碎裂石纹贴花（无任何方块体，瞬时余温闪光后迅速冷却为暗色裂岩并自然消散）
	var crater := MeshInstance3D.new()
	var crater_plane := PlaneMesh.new()
	crater_plane.size = Vector2(5.4, 5.4)
	crater.mesh = crater_plane
	crater.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var crater_mat := ShaderMaterial.new()
	crater_mat.shader = GROUND_CRATER_SLAM_SHADER
	crater_mat.set_shader_parameter("progress", 0.0)
	crater_mat.set_shader_parameter("ember_color", Color(0.32, 0.35, 0.39))
	crater_mat.set_shader_parameter("core_color", Color(0.48, 0.52, 0.57))
	crater.material_override = crater_mat
	host.add_child(crater)
	crater.global_transform = Transform3D(yaw_basis, slam_pt + Vector3.UP * 0.032)
	crater.reset_physics_interpolation()
	var c_tw := crater.create_tween()
	c_tw.tween_method(func(v: float): crater_mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.15)
	c_tw.tween_callback(crater.queue_free)

	# 2. 地面贴地暗灰破风气浪环（收缩至 3.95m / 0.24s，无白光泛光）
	VFXFactory.spawn_shockwave_ring(host, slam_pt + Vector3.UP * 0.06, Vector3.UP,
		3.95, 0.24, {"weapon_style": &"zanbato", "element_type": &"none", "is_light_attack": true, "is_ground_slam": true})

	# 3. 贴地环形扬尘气浪（复用软深度混合体积烟尘着色器，呈现真实重劈震地扬尘）
	var dust := CPUParticles3D.new()
	dust.visible = VFXFactory.ground_dust_enabled
	dust.emitting = false
	dust.amount = 22
	dust.lifetime = 0.56
	dust.one_shot = true
	dust.explosiveness = 0.94
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dust_quad := QuadMesh.new()
	dust_quad.size = Vector2(1.15, 0.82)
	dust.mesh = dust_quad
	var dust_mat := ShaderMaterial.new()
	dust_mat.shader = GROUND_DUST_SHADER
	dust.material_override = dust_mat
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_axis = Vector3.UP
	dust.emission_ring_height = 0.05
	dust.emission_ring_radius = 0.85
	dust.emission_ring_inner_radius = 0.35
	dust.direction = Vector3(1.0, 0.12, 0.0)
	dust.spread = 180.0
	dust.flatness = 0.88
	dust.gravity = Vector3(0.0, 0.45, 0.0)
	dust.initial_velocity_min = 1.6
	dust.initial_velocity_max = 3.8
	dust.damping_min = 3.2
	dust.damping_max = 5.0
	dust.scale_amount_min = 0.75
	dust.scale_amount_max = 1.45
	var dust_scale_curve := Curve.new()
	dust_scale_curve.max_value = 2.0
	dust_scale_curve.add_point(Vector2(0.0, 0.55))
	dust_scale_curve.add_point(Vector2(0.32, 1.35))
	dust_scale_curve.add_point(Vector2(1.0, 1.85))
	dust.scale_amount_curve = dust_scale_curve
	var dust_ramp := Gradient.new()
	dust_ramp.offsets = PackedFloat32Array([0.0, 0.14, 0.52, 1.0])
	dust_ramp.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.35),
		Color(1.0, 1.0, 1.0, 0.82),
		Color(1.0, 1.0, 1.0, 0.44),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	dust.color_ramp = dust_ramp
	var dust_pos := slam_pt + Vector3.UP * 0.16
	if host is Node3D:
		dust.position = (host as Node3D).to_local(dust_pos)
	host.add_child(dust)
	dust.global_position = dust_pos
	dust.reset_physics_interpolation()
	dust.restart()
	dust.emitting = true
	var d_timer := host.get_tree().create_timer(dust.lifetime + 0.14)
	d_timer.timeout.connect(func() -> void:
		if is_instance_valid(dust):
			dust.queue_free())

	# 4. 崩飞碎石颗粒（低面数不规则岩石碎块 + 重力翻滚落地，强化实感）
	var rocks := CPUParticles3D.new()
	rocks.emitting = false
	rocks.amount = 16
	rocks.lifetime = 0.52
	rocks.one_shot = true
	rocks.explosiveness = 0.96
	rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.055
	rock_mesh.height = 0.085
	rock_mesh.radial_segments = 5
	rock_mesh.rings = 2
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.24, 0.23, 0.21)
	rock_mat.roughness = 0.92
	rock_mat.metallic = 0.05
	rock_mesh.material = rock_mat
	rocks.mesh = rock_mesh
	rocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	rocks.emission_ring_axis = Vector3.UP
	rocks.emission_ring_height = 0.06
	rocks.emission_ring_radius = 0.65
	rocks.emission_ring_inner_radius = 0.15
	rocks.direction = (Vector3.UP * 0.85 + fwd * 0.35).normalized()
	rocks.spread = 56.0
	rocks.gravity = Vector3(0.0, -18.0, 0.0)
	rocks.initial_velocity_min = 3.2
	rocks.initial_velocity_max = 6.8
	rocks.angular_velocity_min = -420.0
	rocks.angular_velocity_max = 420.0
	rocks.scale_amount_min = 0.55
	rocks.scale_amount_max = 1.45
	var rock_scale_curve := Curve.new()
	rock_scale_curve.add_point(Vector2(0.0, 1.0))
	rock_scale_curve.add_point(Vector2(0.70, 0.92))
	rock_scale_curve.add_point(Vector2(1.0, 0.0))
	rocks.scale_amount_curve = rock_scale_curve
	var rocks_pos := slam_pt + Vector3.UP * 0.10
	if host is Node3D:
		rocks.position = (host as Node3D).to_local(rocks_pos)
	host.add_child(rocks)
	rocks.global_position = rocks_pos
	rocks.reset_physics_interpolation()
	rocks.restart()
	rocks.emitting = true
	var r_timer := host.get_tree().create_timer(rocks.lifetime + 0.14)
	r_timer.timeout.connect(func() -> void:
		if is_instance_valid(rocks):
			rocks.queue_free())

	# 5. 刀锋劈地迸溅的细碎金钢火星
	var sparks := GPUParticles3D.new()
	sparks.emitting = false
	sparks.amount = 18
	sparks.lifetime = 0.32
	sparks.one_shot = true
	sparks.explosiveness = 0.96
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.direction = (fwd * 0.50 + Vector3.UP * 0.86).normalized()
	proc.spread = 64.0
	proc.initial_velocity_min = 3.6
	proc.initial_velocity_max = 8.8
	proc.gravity = Vector3(0.0, -13.0, 0.0)
	proc.damping_min = 3.5
	proc.damping_max = 6.5
	proc.scale_min = 0.75
	proc.scale_max = 1.35
	proc.color = Color(1.0, 0.95, 0.84, 1.0)
	sparks.process_material = proc
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.012, 0.012, 0.15)
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sp_mat.albedo_color = Color(1.0, 0.95, 0.82, 0.90)
	sp_mat.emission_enabled = true
	sp_mat.emission = Color(1.0, 0.86, 0.54)
	sp_mat.emission_energy_multiplier = 3.6
	sp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	spark_mesh.material = sp_mat
	sparks.draw_pass_1 = spark_mesh
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var sparks_pos := slam_pt + Vector3.UP * 0.09
	if host is Node3D:
		sparks.position = (host as Node3D).to_local(sparks_pos)
	host.add_child(sparks)
	sparks.global_position = sparks_pos
	sparks.reset_physics_interpolation()
	sparks.restart()
	sparks.emitting = true
	var p_timer := host.get_tree().create_timer(sparks.lifetime + 0.12)
	p_timer.timeout.connect(func() -> void:
		if is_instance_valid(sparks):
			sparks.queue_free())

func _get_crescent_wave_mesh() -> Mesh:
	if _cached_crescent_mesh != null:
		return _cached_crescent_mesh
	# 程序化对称半月形刀罡曲面：沿角色正前方 -Z 对称展开 165°，外缘半径 2.25m（匹配 1.5x 物理刀长）、内缘 0.85m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	const SEGMENTS := 36
	var span_rad := deg_to_rad(165.0)
	var inner_r := 0.85
	var outer_r := 2.25
	for i in range(SEGMENTS + 1):
		var u := float(i) / float(SEGMENTS)
		var a := lerpf(-span_rad * 0.5, span_rad * 0.5, u)
		var taper := pow(sin(u * PI), 0.55)
		var r_out := outer_r + 0.12 * taper
		var r_in := lerpf(r_out - 0.08, inner_r, taper)
		var dir := Vector3(sin(a), 0.0, -cos(a))
		st.set_uv(Vector2(u, 0.0))
		st.add_vertex(dir * r_out + Vector3.UP * (0.04 * taper))
		st.set_uv(Vector2(u, 1.0))
		st.add_vertex(dir * r_in - Vector3.UP * (0.02 * taper))
	_cached_crescent_mesh = st.commit()
	return _cached_crescent_mesh

func _spawn_long_blade_crescent_finisher_vfx(host: Node, origin: Vector3, fwd: Vector3) -> void:
	# 长刀第 4 段「纳刀弧月斩」：正对前方的宽阔半月形冷钢刀罡（覆盖 1.5x 物理刀长，左右对称不偏斜、不插地）
	if DisplayServer.get_name() == "headless" or not is_instance_valid(host):
		return
	var yaw := atan2(-fwd.x, -fwd.z)
	var slash_origin: Vector3 = origin + Vector3.UP * 1.06 + fwd * 0.18
	var cmesh := _get_crescent_wave_mesh()
	if cmesh != null:
		var wmat := VFXFactory.create_air_slash_material({
			"weapon_style": &"long_blade",
			"element_type": &"none",
			"is_light_attack": true,
			"outer_edge_at_v0": 1.0,
			"render_priority": 2,
		})
		var wnode := MeshInstance3D.new()
		wnode.mesh = cmesh
		wnode.material_override = wmat
		wnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(wnode)
		# 克制的斜劈微倾角 (-12°)，保留原半月弧形并收紧至贴合真实刀长（~0.78x），残影 0.22s
		var base_rot := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(-12.0))
		var start_scl := Vector3(0.68, 1.0, 0.68)
		var end_scl := Vector3(0.92, 1.0, 0.92)
		wnode.global_transform = Transform3D(base_rot.scaled_local(start_scl), slash_origin)
		wnode.reset_physics_interpolation()
		var w_tw := wnode.create_tween()
		var update_wave := func(p: float) -> void:
			if not is_instance_valid(wnode):
				return
			var ease_p := 1.0 - pow(1.0 - p, 2.2)
			var pos: Vector3 = slash_origin + fwd * (0.52 * ease_p)
			var scl: Vector3 = start_scl.lerp(end_scl, ease_p)
			wnode.global_transform = Transform3D(base_rot.scaled_local(scl), pos)
			wmat.set_shader_parameter("progress", p)
			wmat.set_shader_parameter("dissolve_progress", p)
		w_tw.tween_method(update_wave, 0.0, 1.0, 0.22)
		w_tw.tween_callback(wnode.queue_free)

	var arc_pt: Vector3 = origin + fwd * 1.15 + Vector3.UP * 0.94
	VFXFactory.spawn_shockwave_ring(host, arc_pt, Vector3.UP,
		2.85, 0.20, {"weapon_style": &"long_blade", "element_type": &"none", "is_light_attack": true})
