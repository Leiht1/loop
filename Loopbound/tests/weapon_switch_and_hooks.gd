extends SceneTree

var failures := 0
var arena: Node
var player: CharacterBody3D
var combat: Node
var weapon: Node3D
var dummy: Node3D

func _initialize() -> void:
	call_deferred("run")

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func tap(action: String, hold_frames := 2) -> void:
	Input.action_press(action)
	await frames(hold_frames)
	Input.action_release(action)

func check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		failures += 1

func reset_actor(pos := Vector3(0.0, 0.05, 3.0)) -> void:
	for act in ["move_forward", "move_backward", "move_left", "move_right", "sprint", "dodge", "attack",
			"dash_slash", "spin_slash", "energy_thrust", "frost_sword_rain", "moon_cleave", "azure_dragon",
			"phantom_blade_dance", "weapon_slot_1", "weapon_slot_2", "weapon_slot_3", "weapon_cycle"]:
		if InputMap.has_action(act):
			Input.action_release(act)
	var active_skill: Node = combat.get_active_skill()
	if active_skill != null:
		active_skill.cancel()
	combat.finish()
	combat.clear_input_buffer()
	for s: Node in combat.get_all_skills():
		s.cooldown_remaining = 0.0
	player.dodging = false
	player.dodge_elapsed = 0.0
	player.move_cancel_blend_remaining = 0.0
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.visual.rotation.y = 0.0
	player.camera_rig.rotation.y = 0.0
	player.reset_physics_interpolation()
	await frames(6)

func count_weapon_model_nodes() -> int:
	var n := 0
	for child in weapon.get_children():
		if child.name.begins_with("SwordModel") or child.find_children("*", "MeshInstance3D", true, false).size() > 0:
			# Exclude SwordFeedback / VFX helper nodes that have no imported weapon scene child
			if child == combat.weapon_model or child.name.begins_with("SwordModel"):
				n += 1
	return n

func run() -> void:
	arena = load("res://scenes/test/combat_test_arena.tscn").instantiate()
	root.add_child(arena)
	await frames(10)

	player = arena.player
	combat = player.get_node("Combat")
	weapon = combat.weapon
	dummy = arena.get_node("TrainingDummy")
	dummy.max_health = 1000.0
	dummy.health = 1000.0
	dummy.global_position = Vector3(14.0, 0.05, 14.0)
	dummy.reset_physics_interpolation()

	# ------------------------------------------------------------------
	# 1. 默认加载 straight_sword.tres 校验
	# ------------------------------------------------------------------
	var sword_data: WeaponData = combat.current_weapon
	check(sword_data != null and sword_data.weapon_id == &"straight_sword",
		"default weapon loads straight_sword.tres (id=%s)" % str(sword_data.weapon_id if sword_data else &"null"))
	check(is_instance_valid(combat.weapon_socket) and weapon.get_parent() == combat.weapon_socket,
		"weapon node attached under RightHandWeaponSocket")
	check(is_instance_valid(combat.weapon_model) and combat.weapon_model.get_parent() == weapon,
		"straight sword 3D model instantiated under weapon node")
	check(combat.light_cancel_profiles.size() == 5 and combat.current_combo_ends.size() == 5,
		"straight sword loads all 5 combo cancel profiles and swing ends")
	var all_slots_bound := true
	for slot in ["Q", "E", "R", "F", "G", "T", "V"]:
		if combat.get_skill_for_slot(slot) == null:
			all_slots_bound = false
	check(all_slots_bound and combat.get_all_skills().size() == 7,
		"straight sword binds all 7 skill slots (Q/E/R/F/G/T/V)")
	check(combat.allow_dodge_preserve_combo and combat.sprint_grip_enabled and is_equal_approx(combat.sprint_grip_rotation_deg, -38.0),
		"straight sword syncs dodge_preserves_combo=true and reverse sprint grip=-38 deg")

	# ------------------------------------------------------------------
	# 2. 默认三武器切换校验：1 (straight_sword) -> 2 (long_blade 精简仅Q) -> 3 (zanbato 双手斩马刀 + F)
	# ------------------------------------------------------------------
	var default_loadout: Array = combat.weapon_loadout.duplicate()
	check(default_loadout.size() == 3
		and default_loadout[0].weapon_id == &"straight_sword"
		and default_loadout[1].weapon_id == &"long_blade"
		and default_loadout[2].weapon_id == &"zanbato",
		"default weapon_loadout contains 3 weapons: straight_sword, long_blade, zanbato")

	await reset_actor()
	await tap("weapon_slot_2")
	await frames(2)
	check(
		combat.current_weapon.weapon_id == &"long_blade"
		and combat.get_skill_for_slot("Q") != null
		and combat.get_skill_for_slot("E") == null
		and combat.get_skill_for_slot("F") == null,
		"slot 2 switches to trimmed long_blade with only Q skill bound"
	)

	await tap("weapon_slot_3")
	await frames(2)
	check(
		combat.current_weapon.weapon_id == &"zanbato"
		and is_instance_valid(combat.weapon_model)
		and combat.weapon_model.name == "ZanbatoModel"
		and is_equal_approx(weapon.blade_length, 1.45)
		and is_equal_approx(weapon.hit_radius, 0.22)
		and not combat.allow_dodge_preserve_combo
		and combat.get_skill_for_slot("F") != null
		and combat.get_skill_for_slot("Q") == null
		and combat.light_cancel_profiles.size() == 3
		and bool(combat.light_cancel_profiles[0].allow_hit_confirm_cancel),
		"slot 3 switches to zanbato with wide-blade collider, 3-hit hit-confirm combo, dodge attack & F ultimate"
	)

	await tap("weapon_cycle")
	await frames(2)
	check(combat.current_weapon.weapon_id == &"straight_sword",
		"weapon_cycle (Tab) wraps cleanly from zanbato back to straight_sword")

	# ------------------------------------------------------------------
	# 2B. 双武器切换深度校验：straight_sword <-> long_blade_stub
	# ------------------------------------------------------------------
	var stub_res := load("res://assets/weapons/long_blade_stub.tres") as WeaponData
	combat.weapon_loadout.assign([sword_data, stub_res])
	var equipped_history: Array[StringName] = []
	combat.weapon_equipped.connect(func(wd: WeaponData) -> void:
		equipped_history.append(wd.weapon_id))

	var old_sword_model: Node3D = combat.weapon_model
	var old_query_shape: Shape3D = weapon.query_shape
	await reset_actor()
	await tap("weapon_slot_2")
	await frames(2)

	var blade_data: WeaponData = combat.current_weapon
	check(blade_data != null and blade_data.weapon_id == &"long_blade",
		"pressing weapon_slot_2 switches to long_blade_stub (id=%s)" % str(blade_data.weapon_id if blade_data else &"null"))
	check(not is_instance_valid(old_sword_model),
		"previous weapon model node is freed cleanly without orphan leaks")
	check(is_instance_valid(combat.weapon_model) and combat.weapon_model != old_sword_model and count_weapon_model_nodes() == 1,
		"new long blade model replaces old model cleanly (model_count=%d)" % count_weapon_model_nodes())
	check(combat.weapon_model.scale.is_equal_approx(blade_data.model_scale),
		"long blade stub applies distinct model scale (%s)" % str(combat.weapon_model.scale))
	check(weapon.query_shape != old_query_shape and is_equal_approx(weapon.hit_radius, blade_data.hit_radius) and is_equal_approx(weapon.blade_length, blade_data.blade_length),
		"weapon.gd refreshes collider shape reference and dimensions on switch")
	check(weapon.position.is_equal_approx(blade_data.hand_offset_position),
		"weapon hand_offset_position updates to long blade offset")
	check(not combat.allow_dodge_preserve_combo and not combat.sprint_grip_enabled,
		"long blade syncs dodge_preserves_combo=false and sprint_grip_enabled=false")
	check(combat.get_skill_for_slot("Q") != null and combat.get_skill_for_slot("R") != null and combat.get_skill_for_slot("E") == null,
		"long blade updates active skill slot bindings (Q/R bound, E unbound)")

	# 验证长刀未绑定槽位（E 回旋斩）按下不触发
	await tap("spin_slash")
	await frames(2)
	check(not combat.spin_slash.active, "unbound slot E does not fire while wielding long blade")

	# 验证长刀 dodge_preserves_combo = false 生效：普攻中闪避后不保留连段，下一击重回 Stage 0
	await reset_actor()
	await tap("attack")
	await frames(16) # 超过 long_blade stage 0 的 dodge_cancel_at (0.24s)
	check(weapon.attacking and weapon.combo_index == 0, "long blade starts stage 0 attack")
	await tap("dodge")
	check(player.dodging and not weapon.attacking and not combat.dodge_preserves_combo,
		"long blade dodge cancels attack with dodge_preserves_combo=false")
	await frames(42)
	await tap("attack")
	check(weapon.attacking and weapon.combo_index == 0,
		"post-dodge attack with long blade restarts at stage 0 (got %d)" % weapon.combo_index)

	# ------------------------------------------------------------------
	# 3. 武器切换接入 Phase 1 取消窗口校验（硬锁帧禁切，进入取消窗口后可切）
	# ------------------------------------------------------------------
	await reset_actor()
	await tap("attack")
	await frames(4) # ~0.083s，处于硬锁前摇，远早于 skill_cancel_at (0.36s) / move_cancel_at (0.37s)
	check(not combat.can_switch_weapon(), "weapon switch is blocked during hard-locked startup frames")
	await tap("weapon_slot_1")
	await frames(2)
	check(combat.current_weapon.weapon_id == &"long_blade",
		"pressing weapon_slot_1 during hard lock does not swap weapon mid-swing")
	# 等待超过 0.15s 缓冲窗口并进入取消窗口（long_blade stage 0: skill_cancel_at = 0.36s）
	await frames(17) # 总计约 0.38s，已跨过 skill_cancel_at / move_cancel_at
	var in_cancel_window: bool = combat.can_switch_weapon()
	await tap("weapon_slot_1")
	await frames(2)
	check(in_cancel_window and combat.current_weapon.weapon_id == &"straight_sword" and not weapon.attacking,
		"weapon_slot_1 succeeds after entering cancel window and cleanly exits attack")

	# 验证 Tab 循环切换往返并安全中止进行中的主动技能
	await reset_actor()
	await tap("dash_slash")
	await frames(3)
	check(combat.dash_slash.active, "DashSlash active before equip_weapon safety check")
	var switched_during_skill: bool = combat.equip_weapon(blade_data)
	await frames(2)
	check(switched_during_skill and not combat.dash_slash.active and combat.current_weapon.weapon_id == &"long_blade",
		"equip_weapon safely cancels active skill without hanging state")
	await tap("weapon_cycle")
	await frames(2)
	check(combat.current_weapon.weapon_id == &"straight_sword" and count_weapon_model_nodes() == 1 and combat.get_all_skills().size() == 7,
		"weapon_cycle (Tab) cycles back to straight_sword with 7 skills and 0 orphan models")
	check(equipped_history.size() >= 4,
		"weapon_equipped signal fired on each weapon transition (count=%d)" % equipped_history.size())

	# ------------------------------------------------------------------
	# 4. 技能附魔元素属性、hit_landed 统一命中信号、last_executed_skill_record 校验
	# ------------------------------------------------------------------
	var hit_events: Array[Dictionary] = []
	combat.hit_landed.connect(func(target: Node, dmg: float, elem: StringName, is_sk: bool, sk_id: StringName) -> void:
		hit_events.append({
			"target": target,
			"damage": dmg,
			"element_type": elem,
			"is_skill": is_sk,
			"skill_id": sk_id,
		}))

	# 4A. 默认 element_type 为 &"none"，set_element_type 改写生效
	check(combat.dash_slash.element_type == &"none", "active skill defaults element_type to &'none'")
	combat.dash_slash.set_element_type(&"thunder")
	check(combat.dash_slash.element_type == &"thunder", "set_element_type updates dash_slash to &'thunder'")

	# 4B. 普攻命中触发 hit_landed (is_skill=false, element_type=&"none", skill_id=&"")
	await reset_actor(Vector3(0.0, 0.05, 1.15))
	dummy.health = 1000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	hit_events.clear()
	await tap("attack")
	await frames(26)
	var light_hit_ok := false
	for ev in hit_events:
		if ev["target"] == dummy and not bool(ev["is_skill"]) and ev["element_type"] == &"none" and ev["skill_id"] == &"" and is_equal_approx(float(ev["damage"]), 25.0):
			light_hit_ok = true
			break
	check(light_hit_ok, "light attack hit emits hit_landed with is_skill=false and damage=25.0 (events=%s)" % str(hit_events))

	# 4C. 主动技能（突进斩，已附魔 &"thunder"）命中触发 hit_landed 并更新 last_executed_skill_record
	await reset_actor(Vector3(0.0, 0.05, 3.8))
	dummy.health = 1000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	hit_events.clear()
	var cast_pos_expected := player.global_position
	await tap("dash_slash")
	await frames(48)

	var skill_hit_ok := false
	for ev in hit_events:
		if ev["target"] == dummy and bool(ev["is_skill"]) and ev["element_type"] == &"thunder" and ev["skill_id"] == &"dash_slash" and is_equal_approx(float(ev["damage"]), 45.0):
			skill_hit_ok = true
			break
	check(skill_hit_ok, "DashSlash hit emits hit_landed with element_type=&'thunder' and skill_id=&'dash_slash' (events=%s)" % str(hit_events))

	var rec: Dictionary = combat.last_executed_skill_record
	check(
		rec.get("skill_id") == &"dash_slash"
		and rec.get("element_type") == &"thunder"
		and rec.get("weapon_id") == &"straight_sword"
		and (rec.get("cast_position", Vector3.INF) as Vector3).distance_to(cast_pos_expected) < 0.05
		and (rec.get("cast_direction", Vector3.ZERO) as Vector3).length() > 0.99
		and float(rec.get("timestamp", 0.0)) > 0.0,
		"last_executed_skill_record accurately captures skill_id/element/weapon/pos/dir/timestamp (%s)" % str(rec)
	)

	# 4D. 投射物技能（剑气贯刺，附魔 &"fire"）同样稳定触发 hit_landed 并更新记录器
	combat.energy_thrust.set_element_type(&"fire")
	await reset_actor(Vector3(0.0, 0.05, 5.0))
	dummy.health = 1000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	hit_events.clear()
	await tap("energy_thrust")
	await frames(58)

	var proj_hit_ok := false
	for ev in hit_events:
		if ev["target"] == dummy and bool(ev["is_skill"]) and ev["element_type"] == &"fire" and ev["skill_id"] == &"energy_thrust" and is_equal_approx(float(ev["damage"]), 50.0):
			proj_hit_ok = true
			break
	check(proj_hit_ok, "EnergyThrust projectile hit emits hit_landed with element_type=&'fire' and damage=50.0 (events=%s)" % str(hit_events))
	check(combat.last_executed_skill_record.get("skill_id") == &"energy_thrust" and combat.last_executed_skill_record.get("element_type") == &"fire",
		"last_executed_skill_record updates to EnergyThrust on subsequent cast")

	print("WEAPON_SWITCH_AND_HOOKS_FAILURES=%d" % failures)
	quit(int(failures > 0))
