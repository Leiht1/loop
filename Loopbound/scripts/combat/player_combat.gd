extends Node
const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")
const SwordFiveComboBuilder = preload("res://scripts/animation/sword_five_combo_builder.gd")
const LongBladeComboBuilder = preload("res://scripts/animation/long_blade_combo_builder.gd")
const CancelProfile = preload("res://scripts/combat/action_cancel_profile.gd")
const WeaponDataScript = preload("res://scripts/combat/weapon_data.gd")
const GROUND_CRATER_SLAM_SHADER := preload("res://assets/vfx/common/ground_crater_slam.gdshader")
const GROUND_DUST_SHADER := preload("res://assets/vfx/dash_slash/ground_dust.gdshader")

const DEFAULT_STRAIGHT_SWORD_PATH := "res://assets/weapons/straight_sword.tres"
const DEFAULT_LONG_BLADE_PATH := "res://assets/weapons/long_blade.tres"
const DEFAULT_ZANBATO_PATH := "res://assets/weapons/zanbato.tres"
const DEFAULT_LONG_BLADE_STUB_PATH := "res://assets/weapons/long_blade_stub.tres"

signal weapon_equipped(weapon_data: WeaponData)
signal hit_landed(target: Node, damage: float, element_type: StringName, is_skill: bool, skill_id: StringName)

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
const CANCEL_TO_LOCOMOTION_XFADE := 0.10
const CANCEL_TO_DODGE_XFADE := 0.08
const CANCEL_TO_SKILL_XFADE := 0.08
const DEFAULT_COMBAT_FADEOUT := 0.16
const SKILL_BUFFER_TIME := 0.15
const LIGHT_DAMAGE_MULT := [1.0, 1.0, 1.0, 1.50, 2.20]
const LIGHT_STAGGER := [0.14, 0.16, 0.22, 0.32, 0.50]
const LIGHT_KNOCKBACK := [0.55, 0.72, 1.10, 1.85, 3.25]
const LIGHT_HITSTOP := [0.024, 0.028, 0.038, 0.058, 0.092]
const LIGHT_PLAYER_HITSTOP := [0.018, 0.022, 0.030, 0.046, 0.072]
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

const SKILL_SLOT_ORDER := ["Q", "E", "R", "F", "G", "T", "V"]
const SKILL_SLOT_ACTIONS := {
	"Q": "dash_slash",
	"E": "spin_slash",
	"R": "energy_thrust",
	"F": "frost_sword_rain",
	"G": "moon_cleave",
	"T": "azure_dragon",
	"V": "phantom_blade_dance",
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
	"zanbato_charge_cleave": "res://scripts/combat/zanbato_charge_cleave.gd",
	"zanbato_earth_slam": "res://scripts/combat/zanbato_earth_slam.gd",
	"zanbato_whirl_cleave": "res://scripts/combat/zanbato_whirl_cleave.gd",
	"sword_pierce_lunge": "res://scripts/combat/sword_pierce_lunge.gd",
	"sword_triple_flurry": "res://scripts/combat/sword_triple_flurry.gd",
	"swallow_return": "res://scripts/combat/swallow_return.gd",
	"blade_rain_dance": "res://scripts/combat/blade_rain_dance.gd",
	"sword_crescent_sweep": "res://scripts/combat/sword_crescent_sweep.gd",
}

@export var default_weapon_data: WeaponData
@export var weapon_loadout: Array[WeaponData] = []
@export var dodge_cancel_time := 0.18
@export var combo_grace_time := 0.35
@export var dodge_attack_buffer_time := 0.28
## 统一取消所有武器的闪避派生攻击：关闭后闪避接左键直接走正常普攻（直剑继续保段，长刀/斩马刀从第 1 段起手）
@export var enable_dodge_attack := false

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
var active_skill_slots: Dictionary = {}
var active_regular_skills: Array[Node] = []
var active_ultimate_skills: Array[Node] = []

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
var finisher_spin2_fired := false
var finisher_slam_fired := false
var sprint_grip_blend := 0.0
var weapon: Node3D
var skeleton: Skeleton3D
var controller: CharacterBody3D

## 上一招主动技能执行记录（预留供“分身复制上一招”读取）
var last_executed_skill_record: Dictionary = {}

func _ready() -> void:
	controller = get_parent()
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
		var key := InputEventKey.new()
		key.physical_keycode = KEY_J
		InputMap.action_add_event("attack", key)
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", mouse)
	_ensure_key_action("weapon_slot_1", KEY_1)
	_ensure_key_action("weapon_slot_2", KEY_2)
	_ensure_key_action("weapon_slot_3", KEY_3)
	_ensure_key_action("weapon_cycle", KEY_TAB)

static func _ensure_key_action(action_name: String, keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
		var key := InputEventKey.new()
		key.physical_keycode = keycode
		InputMap.action_add_event(action_name, key)

func _warmup_vfx_once() -> void:
	# Wait 2 rendered frames so AnimationTree evaluates the armed idle pose (avoiding bind T-pose in cached ghost meshes).
	var st := get_tree()
	if st == null:
		return
	await st.process_frame
	await st.process_frame
	if is_instance_valid(self) and is_instance_valid(controller) and controller.get_parent() != null:
		CombatSFX.warmup()
		CombatVFX.warmup_all_vfx(controller.get_parent(), controller.visual, weapon)

func get_blend_tree_tail() -> String:
	return blend_tree_tail

func set_blend_tree_tail(node_name: String) -> void:
	blend_tree_tail = node_name

func notify_hit_landed(target: Node, damage: float, element_type: StringName = &"none",
		is_skill: bool = false, skill_id: StringName = &"") -> void:
	hit_landed.emit(target, damage, element_type, is_skill, skill_id)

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
		if stage == 2:
			# 第 3 段旋身大横扫：超大横向扇面判定范围
			target_len = current_weapon.blade_length * 1.25
			target_rad = current_weapon.hit_radius * 1.45
		elif stage == 3:
			# 第 4 段居合收尾斩：宽弧收尾刀光判定
			target_len = current_weapon.blade_length * 1.14
			target_rad = current_weapon.hit_radius * 1.22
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

func _apply_weapon_skill_bindings(data: WeaponData) -> void:
	active_skill_slots.clear()
	active_regular_skills.clear()
	active_ultimate_skills.clear()
	if data == null:
		return
	for slot: String in SKILL_SLOT_ORDER:
		if not data.skill_bindings.has(slot):
			continue
		var script_path := _resolve_skill_script_path(data.skill_bindings[slot])
		if script_path.is_empty():
			continue
		var skill_node := _ensure_skill_installed(script_path)
		if skill_node == null:
			continue
		active_skill_slots[slot] = skill_node
		if bool(skill_node.is_ultimate):
			active_ultimate_skills.append(skill_node)
		else:
			active_regular_skills.append(skill_node)
	for slot_key in data.skill_bindings.keys():
		var slot := String(slot_key)
		if active_skill_slots.has(slot):
			continue
		var script_path := _resolve_skill_script_path(data.skill_bindings[slot_key])
		if script_path.is_empty():
			continue
		var skill_node := _ensure_skill_installed(script_path)
		if skill_node == null:
			continue
		active_skill_slots[slot] = skill_node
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
		if new_weapon.weapon_id == &"long_blade":
			dodge_src = LongBladeComboBuilder.build_dodge_attack_clip(dodge_src, idle_clip)
		_register_weapon_animation(dodge_anim_name, dodge_src, is_two_handed)
		dodge_attack_anim_node.animation = dodge_anim_name
		if new_weapon.dodge_attack_cancel_profile != null:
			dodge_attack_cancel_profile = new_weapon.dodge_attack_cancel_profile.duplicate()
		elif new_weapon.weapon_id == &"long_blade":
			dodge_attack_cancel_profile = LongBladeComboBuilder.build_dodge_attack_cancel_profile()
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
				var shake_amp: float = 0.36 if in_dodge_attack else [0.34, 0.52, 1.02][zb_stage]
				var shake_dur: float = 0.14 if in_dodge_attack else [0.14, 0.19, 0.32][zb_stage]
				var push_mag: float = 0.065 if in_dodge_attack else [0.065, 0.105, 0.21][zb_stage]
				var roll_mag: float = 0.50 if in_dodge_attack else [0.46, 0.78, 1.55][zb_stage]
				var punch_vec: Vector3 = forward * push_mag
				if not in_dodge_attack and zb_stage == 2:
					punch_vec += Vector3(0.0, -0.07, 0.0)
				controller.camera_rig.impulse_shake(shake_amp, shake_dur, punch_vec, roll_mag)
			if controller.camera_rig.has_method("impulse_fov"):
				if not in_dodge_attack and zb_stage == 1:
					controller.camera_rig.impulse_fov(-2.8, 0.04, 0.22)
				elif not in_dodge_attack and zb_stage == 2:
					controller.camera_rig.impulse_fov(-6.0, 0.035, 0.34)
		elif _is_long_blade_equipped():
			var lb_stage := clampi(stage, 0, 3)
			if controller.camera_rig.has_method("impulse_shake"):
				var shake_amp: float = 0.24 if in_dodge_attack else [0.20, 0.24, 0.36, 0.54][lb_stage]
				var shake_dur: float = 0.11 if in_dodge_attack else [0.10, 0.11, 0.15, 0.22][lb_stage]
				var push_mag: float = 0.045 if in_dodge_attack else [0.036, 0.046, 0.072, 0.115][lb_stage]
				var roll_mag: float = 0.34 if in_dodge_attack else [0.26, 0.34, 0.54, 0.84][lb_stage]
				controller.camera_rig.impulse_shake(shake_amp, shake_dur, forward * push_mag, roll_mag)
			if controller.camera_rig.has_method("impulse_fov"):
				if not in_dodge_attack and lb_stage == 2:
					controller.camera_rig.impulse_fov(-2.0, 0.035, 0.16)
				elif not in_dodge_attack and lb_stage == 3:
					controller.camera_rig.impulse_fov(-3.6, 0.035, 0.24)
		else:
			var s_idx := clampi(stage, 0, 4)
			if controller.camera_rig.has_method("impulse_shake"):
				var shake_amp: float = [0.13, 0.17, 0.23, 0.38, 0.62][s_idx]
				var shake_dur: float = [0.08, 0.10, 0.12, 0.17, 0.25][s_idx]
				var push_mag: float = [0.020, 0.028, 0.038, 0.068, 0.115][s_idx]
				var roll_mag: float = [0.14, 0.22, 0.30, 0.56, 0.95][s_idx]
				controller.camera_rig.impulse_shake(shake_amp, shake_dur, forward * push_mag, roll_mag)
			if s_idx >= 3 and controller.camera_rig.has_method("impulse_fov"):
				if s_idx == 3:
					controller.camera_rig.impulse_fov(-2.2, 0.04, 0.18)
				else:
					controller.camera_rig.impulse_fov(-4.4, 0.04, 0.28)

func get_light_lunge_velocity() -> Vector3:
	if not weapon.attacking or weapon.attack_owner != null:
		return Vector3.ZERO
	if get_active_skill() != null:
		return Vector3.ZERO
	var forward: Vector3 = -controller.visual.global_basis.z
	forward.y = 0.0
	if forward.is_zero_approx():
		return Vector3.ZERO
	if in_dodge_attack and current_weapon != null:
		var t_da := float(weapon.elapsed)
		var win := current_weapon.dodge_attack_lunge_window
		if t_da < win.x or t_da > win.y:
			return Vector3.ZERO
		var u := inverse_lerp(win.x, win.y, t_da)
		return forward.normalized() * (current_weapon.dodge_attack_lunge_speed * sin(clampf(u, 0.0, 1.0) * PI))
	var stage := clampi(weapon.combo_index, 0, _get_combo_count() - 1)
	var stage_elapsed: float = float(weapon.elapsed) - swing_started_at
	var window: Vector2 = _get_lunge_window(stage)
	if stage_elapsed < window.x or stage_elapsed > window.y:
		return Vector3.ZERO
	var t := inverse_lerp(window.x, window.y, stage_elapsed)
	var envelope := sin(clampf(t, 0.0, 1.0) * PI)
	return forward.normalized() * (_get_lunge_speed(stage) * envelope)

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
	shot.fadein_time = 0.04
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
	var profile := get_current_action_profile()
	if profile == null:
		return false
	return profile.has_hyper_armor(get_current_action_elapsed())

func is_invulnerable() -> bool:
	if controller != null and controller.dodging:
		return true
	var active_skill := get_active_skill()
	if active_skill != null and active_skill.has_method("is_invulnerable"):
		return bool(active_skill.is_invulnerable())
	return false

func can_cancel_current_action(intent_type: int, target_skill: Node = null) -> bool:
	var active_skill := get_active_skill()
	if active_skill != null:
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
	if controller.dodging and intent_type != CancelProfile.Intent.DODGE:
		if controller.dodge_elapsed < controller.DODGE_DURATION - dodge_attack_buffer_time:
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
	var frame := Engine.get_physics_frames()
	if frame == last_input_frame:
		return
	last_input_frame = frame
	_prune_input_buffer()
	if Input.is_action_just_pressed("dodge"):
		buffer_intent(CancelProfile.Intent.DODGE)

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
			var next_idx := (current_weapon_index + 1) % weapon_loadout.size()
			buffer_intent(CancelProfile.Intent.WEAPON_SWITCH, null, -1.0, weapon_loadout[next_idx])

	for slot: String in ["F", "G", "T", "V"]:
		var skill: Node = active_skill_slots.get(slot, null)
		var slot_action := String(SKILL_SLOT_ACTIONS.get(slot, ""))
		if skill != null and not slot_action.is_empty() and InputMap.has_action(slot_action) and Input.is_action_just_pressed(slot_action):
			buffer_intent(CancelProfile.Intent.ULTIMATE, skill)
			break
	for slot: String in ["Q", "E", "R"]:
		var skill: Node = active_skill_slots.get(slot, null)
		var slot_action := String(SKILL_SLOT_ACTIONS.get(slot, ""))
		if skill != null and not slot_action.is_empty() and InputMap.has_action(slot_action) and Input.is_action_just_pressed(slot_action):
			buffer_intent(CancelProfile.Intent.SKILL, skill)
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
	_prune_input_buffer()
	_flush_dodge_combo_grace()
	if controller.dodging:
		return false

	# 优先级 1：闪避 (Space)
	var dodge_entry := _find_buffered_entry([CancelProfile.Intent.DODGE])
	if not dodge_entry.is_empty() and controller.is_on_floor():
		if can_cancel_current_action(CancelProfile.Intent.DODGE):
			_consume_buffered_entry(dodge_entry)
			controller.start_dodge(move_direction)
			return true

	# 优先级 2：终极技 (F / G / T / V)
	var ult_entry := _find_buffered_entry([CancelProfile.Intent.ULTIMATE])
	if not ult_entry.is_empty() and controller.is_on_floor():
		var ult_skill: Node = ult_entry["skill"]
		if ult_skill != null and ult_skill.cooldown_remaining <= 0.0 and can_cancel_current_action(CancelProfile.Intent.ULTIMATE, ult_skill):
			_consume_buffered_entry(ult_entry)
			_cancel_active_for_skill(CANCEL_TO_SKILL_XFADE)
			if ult_skill.try_cast(-controller.visual.global_basis.z):
				clear_input_buffer()
				return true

	# 优先级 3：常规技能 (Q / E / R)
	var skill_entry := _find_buffered_entry([CancelProfile.Intent.SKILL])
	if not skill_entry.is_empty() and controller.is_on_floor():
		var reg_skill: Node = skill_entry["skill"]
		if reg_skill != null and reg_skill.cooldown_remaining <= 0.0 and can_cancel_current_action(CancelProfile.Intent.SKILL, reg_skill):
			_consume_buffered_entry(skill_entry)
			_cancel_active_for_skill(CANCEL_TO_SKILL_XFADE)
			if reg_skill.try_cast(-controller.visual.global_basis.z):
				clear_input_buffer()
				return true

	# 优先级 3.5：实时武器切换 (1 / 2 / Tab)
	var switch_entry := _find_buffered_entry([CancelProfile.Intent.WEAPON_SWITCH])
	if not switch_entry.is_empty():
		var next_weapon := switch_entry.get("weapon", null) as WeaponData
		if next_weapon != null and next_weapon != current_weapon and can_switch_weapon():
			_consume_buffered_entry(switch_entry)
			return equip_weapon(next_weapon)

	# 优先级 4：普攻 / 闪避派生 (LMB / J)
	var attack_entry := _find_buffered_entry([CancelProfile.Intent.ATTACK])
	if not attack_entry.is_empty() and controller.is_on_floor():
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
	if Input.is_key_pressed(KEY_ALT) or controller.camera_rig == null:
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	if input.length_squared() > 0.04:
		var aim_dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, controller.camera_rig.rotation.y)
		controller.visual.rotation.y = atan2(-aim_dir.x, -aim_dir.z)

func begin_light_stage(stage: int, start_time := 0.0) -> void:
	in_dodge_attack = false
	light_hitstop_used = false
	light_hitstop_remaining = 0.0
	light_hit_pending = false
	light_hit_confirmed = false
	heavy_cue_fired = false
	finisher_spin2_fired = false
	finisher_slam_fired = false
	orient_for_light_swing()
	_sync_stage_hitbox_reach(stage, false)
	if _is_zanbato_equipped():
		var zb_stage := clampi(stage, 0, 2)
		CombatSFX.play(self, &"attack_heavy_swing", [1.02, 0.92, 0.78][zb_stage], [-3.5, -2.5, -1.0][zb_stage], 0.03)
	elif _is_long_blade_equipped():
		var lb_stage := clampi(stage, 0, 3)
		if lb_stage <= 1:
			CombatSFX.play(self, &"attack_light_swing", [0.96, 1.02][lb_stage], [-4.0, -3.5][lb_stage], 0.025)
		elif lb_stage == 2:
			CombatSFX.play(self, &"attack_heavy_swing", 1.08, -2.5, 0.025)
		else:
			CombatSFX.play(self, &"attack_heavy_swing", 0.94, -1.5, 0.02)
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

func _physics_process(delta: float) -> void:
	combat_clock += delta
	for skill: Node in _installed_skills.values():
		if is_instance_valid(skill):
			skill.tick_cooldown(delta)
	capture_inputs()
	var active_skill := get_active_skill()
	if active_skill != null:
		_update_sprint_weapon_grip(delta, true)
		active_skill.step(delta)
		if active_skill.active:
			active_skill.refresh_hit_confirm()
		try_consume_buffered_intents(last_move_direction)
		return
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
				CombatSFX.play(self, &"attack_heavy_swing", 0.70, -1.5, 0.02)
				CombatSFX.play(self, &"attack_hit_heavy", 0.74, -4.2, 0.02)
				if is_instance_valid(controller.camera_rig):
					if controller.camera_rig.has_method("impulse_shake"):
						controller.camera_rig.impulse_shake(0.56, 0.22, fwd_lb * 0.12 + Vector3(0.0, -0.09, 0.0), 0.75)
					if controller.camera_rig.has_method("impulse_fov"):
						controller.camera_rig.impulse_fov(-2.0, 0.03, 0.18)
		elif _is_long_blade_equipped():
			# 长刀（太刀）灵动 4 段特效：第 2 段前踏破风残影、第 3 段旋身大横扫宽环、第 4 段居合收尾宽弧刀光
			if stage == 1 and not heavy_cue_fired and stage_elapsed >= 0.16:
				heavy_cue_fired = true
				CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
					Color(0.06, 0.10, 0.14), Color(0.84, 0.95, 1.0), 0.18, 2.0)
			elif stage == 2 and not heavy_cue_fired and stage_elapsed >= 0.28:
				heavy_cue_fired = true
				CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
					Color(0.06, 0.12, 0.18), Color(0.78, 0.93, 1.0), 0.22, 2.4)
				CombatVFX.spawn_shock_ring(controller.get_parent(), controller.global_position + Vector3.UP * 0.96,
					Vector3.UP, Color(0.76, 0.90, 1.0), Color(0.96, 0.99, 1.0), 3.4, 0.24)
			elif stage == 3 and not finisher_slam_fired and stage_elapsed >= 0.24:
				finisher_slam_fired = true
				var fwd_kt: Vector3 = -controller.visual.global_basis.z
				fwd_kt.y = 0.0
				fwd_kt = fwd_kt.normalized() if fwd_kt.length_squared() > 0.001 else Vector3.FORWARD
				CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
					Color(0.10, 0.11, 0.14), Color(1.0, 0.94, 0.80), 0.24, 2.8)
				var arc_pt: Vector3 = controller.global_position + fwd_kt * 1.15 + Vector3.UP * 0.92
				CombatVFX.spawn_shock_ring(controller.get_parent(), arc_pt, Vector3.UP,
					Color(0.86, 0.94, 1.0), Color(1.0, 0.94, 0.76), 4.0, 0.28)
				if is_instance_valid(controller.camera_rig) and controller.camera_rig.has_method("impulse_shake"):
					controller.camera_rig.impulse_shake(0.30, 0.16, fwd_kt * 0.10, 0.45)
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
					CombatVFX.spawn_shock_ring(controller.get_parent(), controller.global_position + Vector3.UP * 0.95,
						Vector3.UP, Color(0.42, 0.84, 1.0), Color(0.92, 0.98, 1.0), 2.5, 0.24)
				if not finisher_spin2_fired and stage_elapsed >= 0.58:
					finisher_spin2_fired = true
					CombatSFX.play(self, &"attack_heavy_swing", 1.04, -2.5, 0.03)
					CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
						Color(0.14, 0.12, 0.08), Color(1.0, 0.84, 0.42), 0.30, 3.3)
					CombatVFX.spawn_shock_ring(controller.get_parent(), controller.global_position + Vector3.UP * 0.95,
						Vector3.UP, Color(0.50, 0.86, 1.0), Color(1.0, 0.86, 0.44), 3.1, 0.26)
				if not finisher_slam_fired and stage_elapsed >= 0.88:
					finisher_slam_fired = true
					CombatSFX.play(self, &"attack_heavy_swing", 0.82, -1.5, 0.02)
					var fwd: Vector3 = -controller.visual.global_basis.z
					fwd.y = 0.0
					fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
					var slam_pt: Vector3 = controller.global_position + fwd * 1.15 + Vector3.UP * 0.08
					CombatVFX.spawn_shock_ring(controller.get_parent(), slam_pt, Vector3.UP,
						Color(0.48, 0.86, 1.0), Color(1.0, 0.86, 0.44), 3.9, 0.36)
					if is_instance_valid(controller.camera_rig) and controller.camera_rig.has_method("impulse_shake"):
						controller.camera_rig.impulse_shake(0.26, 0.15, Vector3(0.0, -0.05, 0.0), 0.38)
	var remaining: float = _get_swing_end(stage) - weapon.elapsed
	var attack_delta := minf(remaining, step_delta)
	tree.advance(attack_delta)
	weapon.sample(attack_delta)
	if light_hit_pending and light_hitstop_remaining <= 0.0:
		light_hit_confirmed = true
	if remaining <= step_delta:
		var attack_entry := _find_buffered_entry([CancelProfile.Intent.ATTACK])
		if not attack_entry.is_empty() and stage < _get_combo_count() - 1:
			_consume_buffered_entry(attack_entry)
			_advance_combo_stage(stage + 1)
		else:
			finish()
			if stage < _get_combo_count() - 1:
				combo_grace_remaining = combo_grace_time - (step_delta - attack_delta)
		var leftover := step_delta - attack_delta
		if leftover > 0.0:
			tree.advance(leftover)
			if weapon.attacking:
				weapon.sample(leftover)
	else:
		try_consume_buffered_intents(last_move_direction)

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
	crater_mat.set_shader_parameter("ember_color", Color(1.0, 0.86, 0.56))
	crater_mat.set_shader_parameter("core_color", Color(1.0, 0.98, 0.92))
	crater.material_override = crater_mat
	host.add_child(crater)
	crater.global_transform = Transform3D(yaw_basis, slam_pt + Vector3.UP * 0.032)
	crater.reset_physics_interpolation()
	var c_tw := crater.create_tween()
	c_tw.tween_method(func(v: float): crater_mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.15)
	c_tw.tween_callback(crater.queue_free)

	# 2. 地面冷钢冲击气浪环（克制的 5.2m 地面扩散波，比直剑 3.9m 更有重武器分量，不越界成技能特效）
	CombatVFX.spawn_shock_ring(host, slam_pt + Vector3.UP * 0.06, Vector3.UP,
		Color(0.76, 0.82, 0.90), Color(1.0, 0.96, 0.88), 5.2, 0.34)

	# 3. 贴地环形扬尘气浪（复用软深度混合体积烟尘着色器，呈现真实重劈震地扬尘）
	var dust := CPUParticles3D.new()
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
	host.add_child(dust)
	dust.global_position = slam_pt + Vector3.UP * 0.16
	dust.emitting = true
	var d_timer := host.get_tree().create_timer(dust.lifetime + 0.14)
	d_timer.timeout.connect(func() -> void:
		if is_instance_valid(dust):
			dust.queue_free())

	# 4. 崩飞碎石颗粒（低面数不规则岩石碎块 + 重力翻滚落地，强化实感）
	var rocks := CPUParticles3D.new()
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
	host.add_child(rocks)
	rocks.global_position = slam_pt + Vector3.UP * 0.10
	rocks.emitting = true
	var r_timer := host.get_tree().create_timer(rocks.lifetime + 0.14)
	r_timer.timeout.connect(func() -> void:
		if is_instance_valid(rocks):
			rocks.queue_free())

	# 5. 刀锋劈地迸溅的细碎金钢火星
	var sparks := GPUParticles3D.new()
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
	host.add_child(sparks)
	sparks.global_position = slam_pt + Vector3.UP * 0.09
	sparks.emitting = true
	var p_timer := host.get_tree().create_timer(sparks.lifetime + 0.12)
	p_timer.timeout.connect(func() -> void:
		if is_instance_valid(sparks):
			sparks.queue_free())

	# 6. 克制的落地瞬间暖钢反光点源
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.93, 0.78)
	flash.light_energy = 2.6
	flash.omni_range = 4.2
	host.add_child(flash)
	flash.global_position = slam_pt + Vector3.UP * 0.35
	var f_tw := flash.create_tween()
	f_tw.tween_property(flash, "light_energy", 0.0, 0.15).set_ease(Tween.EASE_OUT)
	f_tw.tween_callback(flash.queue_free)
