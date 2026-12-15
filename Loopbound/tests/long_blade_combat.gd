extends SceneTree

const CancelProfile = preload("res://scripts/combat/action_cancel_profile.gd")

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
	await frames(6)

func run() -> void:
	arena = load("res://scenes/test/combat_test_arena.tscn").instantiate()
	root.add_child(arena)
	await frames(10)

	player = arena.player
	combat = player.get_node("Combat")
	weapon = combat.weapon
	dummy = arena.get_node("TrainingDummy")
	dummy.max_health = 2000.0
	dummy.health = 2000.0
	dummy.global_position = Vector3(14.0, 0.05, 14.0)
	dummy.reset_physics_interpolation()

	var hit_events: Array[Dictionary] = []
	combat.hit_landed.connect(func(target: Node, dmg: float, elem: StringName, is_sk: bool, sk_id: StringName) -> void:
		hit_events.append({
			"target": target,
			"damage": dmg,
			"element_type": elem,
			"is_skill": is_sk,
			"skill_id": sk_id,
		}))

	# ------------------------------------------------------------------
	# 1. 切换至 long_blade.tres，验证大扇面参数、4 段灵动普攻与仅留 Q 技能
	# ------------------------------------------------------------------
	await reset_actor()
	await tap("weapon_slot_2")
	await frames(2)

	var lb: WeaponData = combat.current_weapon
	check(lb != null and lb.weapon_id == &"long_blade" and lb.display_name == "玄铁长刀",
		"slot 2 loads long_blade.tres (id=%s name=%s)" % [str(lb.weapon_id if lb else &"null"), lb.display_name if lb else ""])
	check(is_instance_valid(combat.weapon_model) and combat.weapon_model.name == "LongBladeModel",
		"long_blade_model.tscn instantiated cleanly under weapon node")
	check(is_equal_approx(weapon.blade_length, 1.32) and is_equal_approx(weapon.hit_radius, 0.24),
		"katana long blade has wide reach (len=%.2f r=%.2f)" % [weapon.blade_length, weapon.hit_radius])
	check(not combat.allow_dodge_preserve_combo and combat.sprint_grip_enabled and is_equal_approx(combat.sprint_grip_rotation_deg, -26.0),
		"long blade keeps dodge_preserves_combo=false and sprint carry=-26 deg")
	check(
		combat.current_light_damage_mult.size() == 4
		and is_equal_approx(combat.current_light_damage_mult[0], 1.0)
		and is_equal_approx(combat.current_light_damage_mult[1], 1.1)
		and is_equal_approx(combat.current_light_damage_mult[2], 1.4)
		and is_equal_approx(combat.current_light_damage_mult[3], 1.8),
		"4-hit agile multipliers are [1.0, 1.1, 1.4, 1.8] (got %s)" % str(combat.current_light_damage_mult)
	)
	check(
		combat.current_light_player_hitstop.size() == 4
		and is_equal_approx(combat.current_light_player_hitstop[0], 0.045)
		and is_equal_approx(combat.current_light_player_hitstop[1], 0.050)
		and is_equal_approx(combat.current_light_player_hitstop[2], 0.060)
		and is_equal_approx(combat.current_light_player_hitstop[3], 0.075),
		"4-hit katana player hitstops are 45ms/50ms/60ms/75ms (got %s)" % str(combat.current_light_player_hitstop)
	)
	var all_early_no_hc: bool = combat.light_cancel_profiles.size() == 4
	for p: Resource in combat.light_cancel_profiles:
		if bool(p.allow_hit_confirm_cancel) or float(p.dodge_cancel_at) > 0.45 or float(p.skill_cancel_at) > 0.48:
			all_early_no_hc = false
	check(all_early_no_hc,
		"all 4 stages open early dodge/skill cancel without relying on allow_hit_confirm_cancel")
	check(
		combat.get_skill_for_slot("Q") != null
		and combat.get_skill_for_slot("E") == null
		and combat.get_skill_for_slot("F") == null,
		"long blade binds ONLY Q skill (E/F migrated to zanbato)"
	)

	# ------------------------------------------------------------------
	# 2. 实战 4 段灵动普攻连招（25 / 27.5 / 35 / 45）+ 第 3 段超大横向范围 + 第 4 段收招移动软取消
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 1.55))
	dummy.health = 2000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	hit_events.clear()

	var stage2_widened := false
	await tap("attack") # Stage 0 (拔刀横斩 1.0x = 25.0)
	for f in 30:
		await frames(1)
		if hit_events.size() >= 1 and combat.get_current_action_elapsed() >= 0.34:
			break
	await tap("attack") # Stage 1 (反手斜撩 1.1x = 27.5)
	for f in 34:
		await frames(1)
		if weapon.combo_index == 1 and hit_events.size() >= 2 and combat.get_current_action_elapsed() >= 0.36:
			break
	await tap("attack") # Stage 2 (旋身大横扫 1.4x = 35.0)
	for f in 45:
		await frames(1)
		if weapon.combo_index == 2:
			if weapon.blade_length > lb.blade_length + 0.1 and weapon.hit_radius > lb.hit_radius + 0.05:
				stage2_widened = true
			if hit_events.size() >= 3 and combat.get_current_action_elapsed() >= 0.54:
				break
	await tap("attack") # Stage 3 (居合收尾斩 1.8x = 45.0)
	for f in 55:
		await frames(1)
		if weapon.combo_index == 3 and hit_events.size() >= 4 and combat.get_current_action_elapsed() >= 0.61:
			break

	var combo_damages: Array[float] = []
	for ev in hit_events:
		if ev["target"] == dummy and not bool(ev["is_skill"]):
			combo_damages.append(float(ev["damage"]))
	check(
		combo_damages.size() == 4
		and is_equal_approx(combo_damages[0], 25.0)
		and is_equal_approx(combo_damages[1], 27.5)
		and is_equal_approx(combo_damages[2], 35.0)
		and is_equal_approx(combo_damages[3], 45.0),
		"4-hit katana combo deals escalating damage 25 / 27.5 / 35 / 45 (got %s)" % str(combo_damages)
	)
	check(stage2_widened,
		"stage 2 spinning sweep dynamically widens horizontal blade reach")

	# 第 4 段收招后摇 WASD 移动软取消与惯性保留测试
	var before_move_pos := player.global_position
	var was_still_in_finisher: bool = weapon.attacking and weapon.combo_index == 3
	Input.action_press("move_right")
	await frames(3)
	var move_cancelled: bool = was_still_in_finisher and not weapon.attacking
	var had_move_blend: bool = player.move_cancel_blend_remaining > 0.0 or player.velocity.length() > 1.0
	await frames(8)
	var move_dist := player.global_position.distance_to(before_move_pos)
	Input.action_release("move_right")
	check(move_cancelled and had_move_blend and move_dist > 0.25,
		"stage 3 recovery supports smooth WASD move cancel with momentum (cancelled=%s dist=%.2f)" % [str(move_cancelled), move_dist])
	check(is_equal_approx(weapon.blade_length, 1.32) and is_equal_approx(weapon.hit_radius, 0.24),
		"hitbox reach restores cleanly after combo finish")

	# ------------------------------------------------------------------
	# 3. 灵动取消验证：挥空无需 hit-confirm 即可早段闪避取消 + 随时丝滑取消衔接 Q 居合
	# ------------------------------------------------------------------
	# 3A. 挥空早段闪避取消
	dummy.global_position = Vector3(14.0, 0.05, 14.0)
	dummy.reset_physics_interpolation()
	await reset_actor(Vector3(0.0, 0.05, 3.0))
	await tap("attack")
	for f in 24:
		await frames(1)
		if weapon.attacking and combat.get_current_action_elapsed() >= 0.25:
			break
	var whiff_elapsed: float = combat.get_current_action_elapsed()
	var whiff_can_dodge: bool = combat.can_cancel_current_action(CancelProfile.Intent.DODGE)
	var whiff_can_skill: bool = combat.can_cancel_current_action(CancelProfile.Intent.SKILL, combat.get_skill_for_slot("Q"))
	await tap("dodge")
	await frames(1)
	check(
		not combat.light_hit_confirmed
		and whiff_elapsed >= 0.22 and whiff_elapsed < 0.36
		and whiff_can_dodge and whiff_can_skill
		and player.dodging and not weapon.attacking,
		"whiffed katana swing unlocks early dodge & Q cancel at %.3fs without hit-confirm" % whiff_elapsed
	)

	# 3B. 普攻中丝滑取消衔接 Q 居合破军 (long_blade_iai_dash: 2.2x = 55.0)
	var skill_q: Node = combat.get_skill_for_slot("Q")
	await reset_actor(Vector3(0.0, 0.05, 4.2))
	dummy.health = 2000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	hit_events.clear()
	await tap("attack")
	for f in 24:
		await frames(1)
		if weapon.attacking and combat.get_current_action_elapsed() >= 0.25:
			break
	var q_start_pos := player.global_position
	var was_attacking_before_q: bool = weapon.attacking
	await tap("dash_slash") # Q 槽位
	await frames(2)
	var q_chained_smoothly: bool = was_attacking_before_q and combat.get_active_skill() == skill_q and skill_q.active
	await frames(46)
	var q_traveled := q_start_pos.distance_to(player.global_position)
	var q_hit_ok := false
	for ev in hit_events:
		if ev["target"] == dummy and bool(ev["is_skill"]) and ev["skill_id"] == &"long_blade_iai_dash" and ev["element_type"] == &"none" and is_equal_approx(float(ev["damage"]), 55.0):
			q_hit_ok = true
			break
	check(
		q_chained_smoothly
		and skill_q.element_type == &"none"
		and q_traveled > 2.0
		and q_hit_ok
		and combat.last_executed_skill_record.get("skill_id") == &"long_blade_iai_dash"
		and combat.last_executed_skill_record.get("element_type") == &"none"
		and combat.last_executed_skill_record.get("weapon_id") == &"long_blade",
		"light attack cancels smoothly into Q Iai Dash (traveled=%.2fm, 55.0 hit=%s)" % [q_traveled, str(q_hit_ok)]
	)

	# ------------------------------------------------------------------
	# 4. 闪避派生 —— 疾风斩 (1.2x = 30.0 + 快速向前突进横扫)
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 7.6))
	dummy.health = 2000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	hit_events.clear()
	await tap("dodge") # 向前轻功滑行 ~6.4m 到达 z ≈ 1.2m
	for f in 45:
		await frames(1)
		if not player.dodging:
			break
	var pos_before_da := player.global_position
	await tap("attack")
	await frames(2)
	var da_active: bool = combat.in_dodge_attack and weapon.attacking and is_equal_approx(weapon.damage_scale, 1.2)
	await frames(26)
	var da_lunge_dist := pos_before_da.distance_to(player.global_position)
	var da_hit_ok := false
	for ev in hit_events:
		if ev["target"] == dummy and not bool(ev["is_skill"]) and is_equal_approx(float(ev["damage"]), 30.0):
			da_hit_ok = true
			break
	check(da_active and da_lunge_dist > 0.35 and da_hit_ok,
		"dodge-derived Gale Slash triggers (active=%s lunge=%.2fm hit_30.0=%s)" % [str(da_active), da_lunge_dist, str(da_hit_ok)])

	print("LONG_BLADE_COMBAT_FAILURES=%d" % failures)
	quit(int(failures > 0))
