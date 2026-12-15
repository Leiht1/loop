extends SceneTree

## 三武器统一 Q/E/R 无属性小技能 & 全武器取消闪避攻击 专项验收测试

var failures := 0
var arena: Node
var player: CharacterBody3D
var combat: Node
var weapon: Node3D
var dummy: Node3D
var hit_events: Array[Dictionary] = []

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
	combat.dodge_attack_window_remaining = 0.0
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
	dummy.health = 2000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	hit_events.clear()
	await frames(6)

func sum_skill_damage(skill_id: StringName) -> Dictionary:
	var total := 0.0
	var count := 0
	var all_none := true
	for ev in hit_events:
		if ev["target"] == dummy and bool(ev["is_skill"]) and ev["skill_id"] == skill_id:
			total += float(ev["damage"])
			count += 1
			if ev["element_type"] != &"none":
				all_none = false
	return {"total": total, "count": count, "all_none": all_none}

func verify_no_dodge_attack(label: String) -> void:
	await reset_actor(Vector3(0.0, 0.05, 7.6))
	await tap("dodge")
	for f in 50:
		await frames(1)
		if not player.dodging:
			break
	await tap("attack")
	await frames(2)
	check(weapon.attacking and not combat.in_dodge_attack and weapon.combo_index == 0,
		"%s dodge->attack enters normal combo stage 0 (in_dodge_attack=%s stage=%d)" % [label, str(combat.in_dodge_attack), weapon.combo_index])

func verify_only_qer_bound(label: String, q_id: StringName, e_id: StringName, r_id: StringName) -> void:
	var sq: Node = combat.get_skill_for_slot("Q")
	var se: Node = combat.get_skill_for_slot("E")
	var sr: Node = combat.get_skill_for_slot("R")
	var no_ults: bool = (
		combat.get_skill_for_slot("F") == null
		and combat.get_skill_for_slot("G") == null
		and combat.get_skill_for_slot("T") == null
		and combat.get_skill_for_slot("V") == null
	)
	check(
		sq != null and sq.get_skill_id() == q_id and sq.element_type == &"none"
		and se != null and se.get_skill_id() == e_id and se.element_type == &"none"
		and sr != null and sr.get_skill_id() == r_id and sr.element_type == &"none"
		and no_ults,
		"%s binds ONLY Q/E/R neutral skills (%s / %s / %s), F/G/T/V unbound" % [label, str(q_id), str(e_id), str(r_id)]
	)

func run() -> void:
	arena = load("res://scenes/test/combat_test_arena.tscn").instantiate()
	root.add_child(arena)
	await frames(10)

	player = arena.player
	combat = player.get_node("Combat")
	weapon = combat.weapon
	dummy = arena.get_node("TrainingDummy")
	dummy.max_health = 2000.0

	combat.hit_landed.connect(func(target: Node, dmg: float, elem: StringName, is_sk: bool, sk_id: StringName) -> void:
		hit_events.append({
			"target": target,
			"damage": dmg,
			"element_type": elem,
			"is_skill": is_sk,
			"skill_id": sk_id,
		}))

	# ==================================================================
	# 1. 青冥直剑（Slot 1）：Q/E/R 无属性新技能 + 无闪避攻击 + 无 F/G/T/V
	# ==================================================================
	await reset_actor()
	await tap("weapon_slot_1")
	await frames(2)
	verify_only_qer_bound("StraightSword", &"sword_pierce_lunge", &"sword_triple_flurry", &"sword_crescent_sweep")
	await verify_no_dodge_attack("StraightSword")

	# Straight Sword Q (9 hits: 8*0.18 + 0.92 = 2.36x = 59.0)
	await reset_actor(Vector3(0.0, 0.05, 4.4))
	await tap("dash_slash")
	await frames(115)
	var sq_res := sum_skill_damage(&"sword_pierce_lunge")
	check(
		sq_res["count"] == 9 and is_equal_approx(sq_res["total"], 59.0) and sq_res["all_none"]
		and combat.last_executed_skill_record.get("skill_id") == &"sword_pierce_lunge",
		"StraightSword Q Pierce Lunge lands 9 hits totaling 59.0 (got %d / %.1f)" % [sq_res["count"], sq_res["total"]]
	)

	# Straight Sword E (2.3x = 57.5)
	await reset_actor(Vector3(0.0, 0.05, 1.8))
	await tap("spin_slash")
	await frames(70)
	var se_res := sum_skill_damage(&"sword_triple_flurry")
	check(
		se_res["count"] == 3 and is_equal_approx(se_res["total"], 57.5) and se_res["all_none"]
		and combat.last_executed_skill_record.get("skill_id") == &"sword_triple_flurry",
		"StraightSword E Triple Flurry lands 3 hits totaling 57.5 (got %d / %.1f)" % [se_res["count"], se_res["total"]]
	)

	# Straight Sword R (2.3x = 57.5)
	await reset_actor(Vector3(0.0, 0.05, 2.4))
	await tap("energy_thrust")
	await frames(70)
	var sr_res := sum_skill_damage(&"sword_crescent_sweep")
	check(
		sr_res["count"] == 1 and is_equal_approx(sr_res["total"], 57.5) and sr_res["all_none"]
		and combat.last_executed_skill_record.get("skill_id") == &"sword_crescent_sweep",
		"StraightSword R Crescent Sweep lands 57.5 (got %d / %.1f)" % [sr_res["count"], sr_res["total"]]
	)

	# ==================================================================
	# 2. 玄铁长刀（Slot 2）：Q/E/R 无属性技能 + 无闪避攻击 + 无 F/G/T/V
	# ==================================================================
	await reset_actor()
	await tap("weapon_slot_2")
	await frames(2)
	verify_only_qer_bound("LongBlade", &"long_blade_iai_dash", &"long_blade_swallow_return", &"long_blade_crescent_draw")
	await verify_no_dodge_attack("LongBlade")

	# Long Blade Q (2.2x = 55.0)
	await reset_actor(Vector3(0.0, 0.05, 4.2))
	await tap("dash_slash")
	await frames(70)
	var lbq_res := sum_skill_damage(&"long_blade_iai_dash")
	check(
		lbq_res["count"] >= 1 and is_equal_approx(lbq_res["total"], 55.0) and lbq_res["all_none"]
		and combat.last_executed_skill_record.get("skill_id") == &"long_blade_iai_dash",
		"LongBlade Q Iai Dash lands 55.0 (got %d / %.1f)" % [lbq_res["count"], lbq_res["total"]]
	)

	# Long Blade E (2.4x = 60.0)
	await reset_actor(Vector3(0.0, 0.05, 2.2))
	await tap("spin_slash")
	await frames(80)
	var lbe_res := sum_skill_damage(&"long_blade_swallow_return")
	check(
		lbe_res["count"] == 2 and is_equal_approx(lbe_res["total"], 60.0) and lbe_res["all_none"]
		and combat.last_executed_skill_record.get("skill_id") == &"long_blade_swallow_return",
		"LongBlade E Swallow Return lands 2 hits totaling 60.0 (got %d / %.1f)" % [lbe_res["count"], lbe_res["total"]]
	)

	# Long Blade R (2.3x = 57.5)
	await reset_actor(Vector3(0.0, 0.05, 3.6))
	await tap("energy_thrust")
	await frames(80)
	var lbr_res := sum_skill_damage(&"long_blade_crescent_draw")
	check(
		lbr_res["count"] == 1 and is_equal_approx(lbr_res["total"], 57.5) and lbr_res["all_none"]
		and combat.last_executed_skill_record.get("skill_id") == &"long_blade_crescent_draw",
		"LongBlade R Crescent Draw lands 57.5 (got %d / %.1f)" % [lbr_res["count"], lbr_res["total"]]
	)

	# ==================================================================
	# 3. 玄铁斩马刀（Slot 3）：Q/E/R（断空霸斩移至 R）+ 无闪避攻击 + 无 F/G/T/V
	# ==================================================================
	await reset_actor()
	await tap("weapon_slot_3")
	await frames(2)
	verify_only_qer_bound("Zanbato", &"zanbato_charge_cleave", &"zanbato_earth_slam", &"long_blade_sky_breaker")
	await verify_no_dodge_attack("Zanbato")

	# Zanbato Q (2.0x = 50.0)
	await reset_actor(Vector3(0.0, 0.05, 5.4))
	await tap("dash_slash")
	await frames(105)
	var zbq_res := sum_skill_damage(&"zanbato_charge_cleave")
	check(
		zbq_res["count"] == 1 and is_equal_approx(zbq_res["total"], 50.0) and zbq_res["all_none"],
		"Zanbato Q Charge Cleave lands 50.0 (got %d / %.1f)" % [zbq_res["count"], zbq_res["total"]]
	)

	# Zanbato E (2.5x = 62.5)
	await reset_actor(Vector3(0.0, 0.05, 3.0))
	await tap("spin_slash")
	await frames(105)
	var zbe_res := sum_skill_damage(&"zanbato_earth_slam")
	check(
		zbe_res["count"] == 1 and is_equal_approx(zbe_res["total"], 62.5) and zbe_res["all_none"],
		"Zanbato E Earth Slam lands 62.5 (got %d / %.1f)" % [zbe_res["count"], zbe_res["total"]]
	)

	# Zanbato R (Sky Breaker 4.7x = 117.5 single hit)
	await reset_actor(Vector3(0.0, 0.05, 4.0))
	await tap("energy_thrust")
	await frames(160)
	var zbr_res := sum_skill_damage(&"long_blade_sky_breaker")
	check(
		zbr_res["count"] == 1 and is_equal_approx(zbr_res["total"], 117.5) and zbr_res["all_none"]
		and combat.last_executed_skill_record.get("skill_id") == &"long_blade_sky_breaker",
		"Zanbato R Sky Breaker lands 1 hit of 117.5 (got %d / %.1f)" % [zbr_res["count"], zbr_res["total"]]
	)

	print("THREE_WEAPONS_QER_FAILURES=%d" % failures)
	quit(int(failures > 0))
