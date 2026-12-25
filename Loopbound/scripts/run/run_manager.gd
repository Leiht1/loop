extends Node

## Loopbound 局内总控状态机（Autoload: RunManager）
## - 串联「庭院 ↔ 秘境 5 关」完整单局循环（纯附魔石版，零数值加点/Buff/飘字）
## - 预留 RewardType 枚举与结构体扩展口，供后续扩充属性祝福、遗物或多槽位掉落

enum RunState {
	COURTYARD,
	IN_STAGE_COMBAT,
	STAGE_REWARD,
	STAGE_CLEARED_PORTAL,
	TRANSITIONING,
	RUN_VICTORY,
	RUN_DEFEAT,
}

## 未来过关奖励扩展口（本轮仅使用 ENCHANT_STONE，其余为预留扩展位）
enum RewardType {
	ENCHANT_STONE,
	STAT_BLESSING,
	RELIC_DROP,
}

const MAX_STAGES: int = 5
const ALL_ELEMENTS: Array[StringName] = [&"fire", &"lightning", &"ice", &"ink"]
const CORE_SLOTS: Array[String] = ["1", "2", "3", "4"]

const COURTYARD_SCENE_PATH: String = "res://scenes/courtyard/courtyard_hub.tscn"
const SECRET_REALM_SCENE_PATH: String = "res://scenes/secret_realm/secret_realm_arena.tscn"

const STAGE_TITLES: Dictionary = {
	1: "第一重 · 问道台",
	2: "第二重 · 断柱坪",
	3: "第三重 · 穿云台",
	4: "第四重 · 残垣阵",
	5: "第五重 · 绝顶坛",
}

const ELEMENT_DISPLAY_NAMES: Dictionary = {
	&"fire": "赤炎",
	&"lightning": "天雷",
	&"ice": "玄冰",
	&"ink": "太虚墨",
}

const RESONANCE_PAIR_NAMES: Dictionary = {
	"fire_lightning": "爆雷共鸣",
	"fire_ice": "炽霜共鸣",
	"lightning_ice": "寒雷共鸣",
	"ice_ink": "寒江共鸣",
	"fire_ink": "焚墨共鸣",
	"ink_lightning": "墨雷共鸣",
}

signal state_changed(new_state: int)

var state: RunState = RunState.COURTYARD
var selected_weapon_id: StringName = &"straight_sword"
var current_stage: int = 1
var locked_elements: Array[StringName] = []
var slot_elements: Dictionary = {
	"1": &"none",
	"2": &"none",
	"3": &"none",
	"4": &"none",
}
var player_max_hp: float = 100.0
var player_hp: float = 100.0


func set_state(next_state: RunState) -> void:
	if state == next_state:
		return
	state = next_state
	state_changed.emit(int(state))


func set_selected_weapon(weapon_id: StringName) -> void:
	if weapon_id != &"":
		selected_weapon_id = weapon_id


func start_new_run(weapon_id: StringName = &"") -> void:
	if weapon_id != &"":
		selected_weapon_id = weapon_id
	current_stage = 1
	locked_elements.clear()
	slot_elements = {
		"1": &"none",
		"2": &"none",
		"3": &"none",
		"4": &"none",
	}
	player_hp = player_max_hp
	set_state(RunState.IN_STAGE_COMBAT)


func reset_to_courtyard() -> void:
	current_stage = 1
	locked_elements.clear()
	slot_elements = {
		"1": &"none",
		"2": &"none",
		"3": &"none",
		"4": &"none",
	}
	player_hp = player_max_hp
	set_state(RunState.COURTYARD)


func get_stage_title(stage_index: int = -1) -> String:
	var idx: int = current_stage if stage_index < 0 else clampi(stage_index, 1, MAX_STAGES)
	return String(STAGE_TITLES.get(idx, "秘境 · 第%d重" % idx))


## 生成本关过关奖励配置（纯附魔石版；结构预留 reward_type 供未来扩展）
func build_stage_reward_offer(stage_index: int = -1) -> Dictionary:
	var idx: int = current_stage if stage_index < 0 else clampi(stage_index, 1, MAX_STAGES)
	var pool: Array[StringName] = []
	var allow_skip: bool = false

	if idx <= 1 or locked_elements.is_empty():
		# 第 1 关：4 选 1，锁定第 1 元素
		pool = ALL_ELEMENTS.duplicate()
		allow_skip = false
	elif idx == 2 or locked_elements.size() == 1:
		# 第 2 关：剩余 3 选 1，选完锁死本局双元素
		for e: StringName in ALL_ELEMENTS:
			if not locked_elements.has(e):
				pool.append(e)
		allow_skip = false
	else:
		# 第 3、4 关：仅展示已锁定的 2 种元素 2 选 1，允许跳过保持当前
		pool = locked_elements.duplicate()
		allow_skip = true

	return {
		"reward_type": RewardType.ENCHANT_STONE,
		"elements": pool,
		"allow_skip": allow_skip,
	}


func record_enchant_choice(chosen_element: StringName, chosen_slot: String, skipped: bool) -> void:
	if skipped or chosen_element == &"" or chosen_element == &"none" or chosen_slot.is_empty():
		return
	slot_elements[chosen_slot] = chosen_element
	if locked_elements.size() < 2 and not locked_elements.has(chosen_element):
		locked_elements.append(chosen_element)


func advance_to_next_stage() -> bool:
	if current_stage >= MAX_STAGES:
		return false
	current_stage += 1
	# 切关微幅恢复部分状态以便测试完整 5 关流畅通关
	player_hp = minf(player_max_hp, player_hp + 25.0)
	set_state(RunState.IN_STAGE_COMBAT)
	return true


func apply_run_state_to_combat(combat: Node) -> void:
	if not is_instance_valid(combat):
		return
	# 1. 切换为局内装备的兵器
	if "weapon_loadout" in combat:
		var loadout: Array = combat.get("weapon_loadout") as Array
		for wpn: Variant in loadout:
			if wpn is WeaponData and (wpn as WeaponData).weapon_id == selected_weapon_id:
				if combat.has_method("equip_weapon"):
					combat.equip_weapon(wpn as WeaponData)
				break
	# 2. 先清空旧附魔残留，再同步当前局内 4 槽位附魔
	if combat.has_method("clear_all_slot_elements"):
		combat.clear_all_slot_elements()
	if combat.has_method("set_skill_slot_element"):
		for slot: String in CORE_SLOTS:
			var elem: StringName = slot_elements.get(slot, &"none") as StringName
			combat.set_skill_slot_element(slot, elem)


func get_active_resonance_label() -> String:
	if locked_elements.size() < 2:
		if locked_elements.size() == 1:
			return String(ELEMENT_DISPLAY_NAMES.get(locked_elements[0], String(locked_elements[0])))
		return "无"
	var a: String = String(locked_elements[0])
	var b: String = String(locked_elements[1])
	var na: String = String(ELEMENT_DISPLAY_NAMES.get(locked_elements[0], a))
	var nb: String = String(ELEMENT_DISPLAY_NAMES.get(locked_elements[1], b))
	return "%s × %s" % [na, nb]
