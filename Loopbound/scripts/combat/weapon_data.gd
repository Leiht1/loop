class_name WeaponData
extends Resource

## 武器数据资源：统一描述武器的 3D 模型、手部挂点校正、奔跑持握姿态、
## 闪避保段特性、基础命中参数、普攻连段配置（含闪避派生）以及主动技能槽位绑定。

## 武器唯一标识（如 &"straight_sword" / &"long_blade"）
@export var weapon_id: StringName = &""
## 武器展示名称
@export var display_name: String = ""
## 武器 3D 模型场景
@export var weapon_scene: PackedScene
## 模型局部缩放比例（用于微调或区分占位模型）
@export var model_scale: Vector3 = Vector3.ONE

## 正手手部挂点位置偏移（相对 BoneAttachment3D R_Hand）
@export var hand_offset_position: Vector3 = Vector3(-0.032, 0.070, -0.015)
## 正手手部挂点欧拉角校正偏移（度：X=俯仰前倾角，Y=绕握柄偏航角，Z=翻滚角）
@export var hand_offset_rotation_deg: Vector3 = Vector3(78.0, 90.0, 0.0)

## 是否启用奔跑持握姿态平滑过渡
@export var sprint_grip_enabled: bool = true
## 奔跑持握时的手部挂点位置偏移
@export var sprint_hand_offset_position: Vector3 = Vector3(-0.028, 0.068, 0.010)
## 奔跑持握时的武器俯仰角（度，直剑反手拖剑 -38.0；长刀侧后沉稳拖刀 -26.0）
@export var sprint_grip_rotation_deg: float = -38.0

## 闪避时是否保留普攻连段进度
@export var dodge_preserves_combo: bool = true

## 基础单次攻击伤害与碰撞判定尺寸
@export var base_damage: float = 25.0
@export var hit_radius: float = 0.12
@export var blade_length: float = 0.80
@export var hit_center_y: float = 0.58

## 可选：武器专属普攻连招动画（留空时回退直剑默认 Sword_Combo_Playback）
@export var combo_animation: Animation
## 普攻连段取消窗口配置（按段数顺序排列）
@export var combo_cancel_profiles: Array[ActionCancelProfile] = []
## 可选：普攻各段动画结束时刻（留空时回退至默认直剑 5 段参数）
@export var combo_swing_ends: PackedFloat32Array = PackedFloat32Array()
## 可选：普攻各段有效命中时间窗（留空时回退至默认直剑 5 段参数）
@export var combo_hit_windows: Array[Vector2] = []
## 可选：普攻各段伤害倍率（留空时回退至默认直剑 5 段参数）
@export var combo_damage_multipliers: PackedFloat32Array = PackedFloat32Array()
## 可选：普攻各段硬直 / 击退 / 受击顿帧 / 玩家顿帧 / 前踏位移 / 受击染色
@export var combo_stagger: PackedFloat32Array = PackedFloat32Array()
@export var combo_knockback: PackedFloat32Array = PackedFloat32Array()
@export var combo_hitstop: PackedFloat32Array = PackedFloat32Array()
@export var combo_player_hitstop: PackedFloat32Array = PackedFloat32Array()
@export var combo_lunge_windows: Array[Vector2] = []
@export var combo_lunge_speeds: PackedFloat32Array = PackedFloat32Array()
@export var combo_tints: PackedColorArray = PackedColorArray()

## 可选：闪避派生攻击配置（如长刀闪避后拔刀上挑斩）
@export var dodge_attack_animation: Animation
@export var dodge_attack_duration: float = 0.0
@export var dodge_attack_hit_window: Vector2 = Vector2.ZERO
@export var dodge_attack_damage_multiplier: float = 1.3
@export var dodge_attack_stagger: float = 0.28
@export var dodge_attack_knockback: float = 1.8
@export var dodge_attack_hitstop: float = 0.06
@export var dodge_attack_player_hitstop: float = 0.055
@export var dodge_attack_lunge_window: Vector2 = Vector2(0.02, 0.22)
@export var dodge_attack_lunge_speed: float = 4.0
@export var dodge_attack_cancel_profile: ActionCancelProfile

## 主动技能槽位绑定：按槽位 "1" / "2" / "3" / "4"（及 "RMB" 弹反、可选扩展槽位）映射到技能 ID 或技能脚本路径
@export var skill_bindings: Dictionary = {}

## 4 个核心技能槽位的独立附魔元素属性（键 "1"~"4"，支持 &"none" / &"fire" / &"lightning" / &"ice" / &"ink"，预留 &"wind"）
@export var skill_slot_elements: Dictionary = {
	"1": &"none",
	"2": &"none",
	"3": &"none",
	"4": &"none",
}

const VALID_ELEMENTS: Array[StringName] = [&"none", &"fire", &"lightning", &"ice", &"ink", &"wind"]


static func normalize_element_type(raw_element: Variant) -> StringName:
	var elem: StringName = StringName(String(raw_element).strip_edges().to_lower())
	if VALID_ELEMENTS.has(elem):
		return elem
	return &"none"


func get_slot_element(slot: String) -> StringName:
	if not skill_slot_elements.has(slot):
		return &"none"
	return normalize_element_type(skill_slot_elements.get(slot, &"none"))


func set_slot_element(slot: String, element_type: StringName) -> void:
	skill_slot_elements[slot] = normalize_element_type(element_type)


func get_hand_basis(override_pitch_deg: float = NAN) -> Basis:
	var pitch_deg := hand_offset_rotation_deg.x if is_nan(override_pitch_deg) else override_pitch_deg
	return (
		Basis(Vector3.RIGHT, deg_to_rad(pitch_deg))
		* Basis(Vector3.UP, deg_to_rad(hand_offset_rotation_deg.y))
		* Basis(Vector3.BACK, deg_to_rad(hand_offset_rotation_deg.z))
	)
