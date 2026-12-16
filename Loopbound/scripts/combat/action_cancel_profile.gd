class_name ActionCancelProfile
extends Resource

## 统一描述一段普攻或主动技能的动作取消时间窗（单位：当前动作已播放秒数）。
## 同时预留命中确认提前解锁（allow_hit_confirm_cancel）与霸体时间窗（hyper_armor_window）。

enum Intent {
	NONE = 0,
	DODGE = 1,
	ULTIMATE = 2,
	SKILL = 3,
	ATTACK = 4,
	MOVE = 5,
	WEAPON_SWITCH = 6,
	DEFLECT = 7,
	ENHANCED_DODGE = 8,
}

## 允许闪避取消的最早动作秒数
@export var dodge_cancel_at: float = INF
## 允许右键弹反击中断的最早动作秒数（默认 0.0，与闪避同级最高优先级，可在普攻连段与大部分技能前后摇瞬发中断）
@export var deflect_cancel_at: float = 0.0
## 允许切入其他主动技能（常规技 / 终极技）的最早动作秒数
@export var skill_cancel_at: float = INF
## 允许派生下一段普攻的最早动作秒数
@export var combo_cancel_at: float = INF
## 允许 WASD 移动打断收招后摇的软取消最早动作秒数
@export var move_cancel_at: float = INF
## 命中解锁开关：开启后，一旦命中敌人并在顿帧结束瞬间，立即提前解锁闪避与技能取消
@export var allow_hit_confirm_cancel: bool = false
## 霸体起止时间窗（秒），Vector2.ZERO 表示无霸体
@export var hyper_armor_window: Vector2 = Vector2.ZERO


static func create(
		p_dodge_cancel_at: float = INF,
		p_skill_cancel_at: float = INF,
		p_combo_cancel_at: float = INF,
		p_move_cancel_at: float = INF,
		p_allow_hit_confirm_cancel: bool = false,
		p_hyper_armor_window: Vector2 = Vector2.ZERO,
		p_deflect_cancel_at: float = 0.0) -> Resource:
	var profile = new()
	profile.dodge_cancel_at = p_dodge_cancel_at
	profile.deflect_cancel_at = p_deflect_cancel_at
	profile.skill_cancel_at = p_skill_cancel_at
	profile.combo_cancel_at = p_combo_cancel_at
	profile.move_cancel_at = p_move_cancel_at
	profile.allow_hit_confirm_cancel = p_allow_hit_confirm_cancel
	profile.hyper_armor_window = p_hyper_armor_window
	return profile


static func normalize_intent(intent_type: Variant) -> int:
	if intent_type is int:
		return int(intent_type)
	if intent_type is String or intent_type is StringName:
		match String(intent_type).to_lower():
			"dodge":
				return Intent.DODGE
			"deflect", "parry", "counter", "mouse_right", "rmb":
				return Intent.DEFLECT
			"ultimate", "ult":
				return Intent.ULTIMATE
			"skill":
				return Intent.SKILL
			"attack", "combo", "light":
				return Intent.ATTACK
			"move", "locomotion":
				return Intent.MOVE
			"weapon_switch", "switch_weapon", "weapon":
				return Intent.WEAPON_SWITCH
	return Intent.NONE


func get_window_for(intent_type: Variant) -> float:
	match normalize_intent(intent_type):
		Intent.DODGE:
			return dodge_cancel_at
		Intent.DEFLECT:
			return deflect_cancel_at
		Intent.ULTIMATE, Intent.SKILL:
			return skill_cancel_at
		Intent.ATTACK:
			return combo_cancel_at
		Intent.MOVE:
			return move_cancel_at
		Intent.WEAPON_SWITCH:
			return minf(move_cancel_at, skill_cancel_at)
		_:
			return INF


func can_cancel_into(intent_type: Variant, elapsed: float, hit_confirmed: bool = false) -> bool:
	var intent := normalize_intent(intent_type)
	if intent == Intent.NONE:
		return false
	if allow_hit_confirm_cancel and hit_confirmed and (
		intent == Intent.DODGE or intent == Intent.DEFLECT or intent == Intent.ULTIMATE or intent == Intent.SKILL or intent == Intent.WEAPON_SWITCH
	):
		return true
	return elapsed >= get_window_for(intent)


func has_hyper_armor(elapsed: float) -> bool:
	if hyper_armor_window.y <= hyper_armor_window.x:
		return false
	return elapsed >= hyper_armor_window.x and elapsed <= hyper_armor_window.y
