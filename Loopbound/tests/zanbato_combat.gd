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
	# 1. 切换至 zanbato.tres，校验槽位绑定（Q/E/R 新技能 + F 大招）与 element_type
	# ------------------------------------------------------------------
	await reset_actor()
	await tap("weapon_slot_3")
	await frames(2)

	var zb: WeaponData = combat.current_weapon
	check(zb != null and zb.weapon_id == &"zanbato" and zb.display_name == "玄铁斩马刀",
		"slot 3 equips zanbato.tres (id=%s name=%s)" % [str(zb.weapon_id if zb else &"null"), zb.display_name if zb else ""])

	var skill_q: Node = combat.get_skill_for_slot("Q")
	var skill_e: Node = combat.get_skill_for_slot("E")
	var skill_r: Node = combat.get_skill_for_slot("R")
	var skill_f: Node = combat.get_skill_for_slot("F")
	check(
		skill_q != null and skill_q.get_skill_id() == &"zanbato_charge_cleave" and skill_q.element_type == &"none"
		and skill_e != null and skill_e.get_skill_id() == &"zanbato_earth_slam" and skill_e.element_type == &"none"
		and skill_r != null and skill_r.get_skill_id() == &"long_blade_sky_breaker" and skill_r.element_type == &"none"
		and skill_f == null,
		"zanbato binds Q/E/R neutral skills (Sky Breaker moved to R, F unbound)"
	)

	# ------------------------------------------------------------------
	# 2. 斩马刀 3 段重斩连招验证（1.2x=30 / 1.6x=40 / 2.5x=62.5）
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 1.45))
	dummy.health = 2000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	hit_events.clear()

	await tap("attack") # Stage 0 (30.0)
	for f in 65:
		await frames(1)
		if hit_events.size() >= 1 and combat.get_current_action_elapsed() >= 0.60:
			break
	await tap("attack") # Stage 1 (40.0)
	for f in 70:
		await frames(1)
		if weapon.combo_index == 1 and hit_events.size() >= 2 and combat.get_current_action_elapsed() >= 0.64:
			break
	await tap("attack") # Stage 2 (62.5)
	for f in 85:
		await frames(1)
		if weapon.combo_index == 2 and hit_events.size() >= 3:
			break

	var combo_damages: Array[float] = []
	for ev in hit_events:
		if ev["target"] == dummy and not bool(ev["is_skill"]):
			combo_damages.append(float(ev["damage"]))
	check(
		combo_damages.size() == 3
		and is_equal_approx(combo_damages[0], 30.0)
		and is_equal_approx(combo_damages[1], 40.0)
		and is_equal_approx(combo_damages[2], 62.5),
		"zanbato 3-hit heavy combo deals 30 / 40 / 62.5 (got %s)" % str(combo_damages)
	)

	# ------------------------------------------------------------------
	# 3A. Q 霸王突冲：沉重两步前冲 4.5m + 单刃利锋大弧重斩 2.0x (50.0) + hit_landed + record + move_cancel_at
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 5.4))
	dummy.health = 2000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	hit_events.clear()

	var q_start_pos := player.global_position
	var q_prev_tip := weapon.global_transform * Vector3(0.0, 1.45, 0.0)
	var q_max_edge_dot := -1.0
	await tap("dash_slash") # Q 槽位
	for f in 120:
		await frames(1)
		var tip := weapon.global_transform * Vector3(0.0, 1.45, 0.0)
		if skill_q.active and skill_q.elapsed >= 0.72 and skill_q.elapsed <= 0.96:
			var vel := tip - q_prev_tip
			if vel.length() > 0.08:
				var edge_dot := weapon.global_transform.basis.z.normalized().dot(vel.normalized())
				q_max_edge_dot = maxf(q_max_edge_dot, edge_dot)
		q_prev_tip = tip
		if skill_q.active and skill_q.elapsed >= 1.22:
			break
	var q_traveled := q_start_pos.distance_to(player.global_position)
	var q_active_at_move_window: bool = skill_q.active and skill_q.elapsed >= 1.20
	var q_before_move_pos := player.global_position
	Input.action_press("move_right")
	await frames(3)
	var q_move_cancelled: bool = q_active_at_move_window and not skill_q.active
	var q_move_blend_ok: bool = player.move_cancel_blend_remaining > 0.0 or player.velocity.length() > 1.0
	await frames(8)
	var q_move_dist := player.global_position.distance_to(q_before_move_pos)
	Input.action_release("move_right")

	var q_hit_ok := false
	for ev in hit_events:
		if (
			ev["target"] == dummy
			and bool(ev["is_skill"])
			and ev["skill_id"] == &"zanbato_charge_cleave"
			and ev["element_type"] == &"none"
			and is_equal_approx(float(ev["damage"]), 50.0)
		):
			q_hit_ok = true
			break
	check(
		q_traveled >= 4.0 and q_traveled <= 5.0
		and q_hit_ok
		and q_max_edge_dot >= 0.75
		and combat.last_executed_skill_record.get("skill_id") == &"zanbato_charge_cleave"
		and combat.last_executed_skill_record.get("element_type") == &"none"
		and combat.last_executed_skill_record.get("weapon_id") == &"zanbato",
		"Q Charge Cleave charges %.2fm, edge-leading (+Z dot=%.2f), hits 50.0 (none), updates record" % [q_traveled, q_max_edge_dot]
	)
	check(
		q_move_cancelled and q_move_blend_ok and q_move_dist > 0.25,
		"Q recovery move_cancel_at cancels cleanly into movement (cancelled=%s dist=%.2f)" % [str(q_move_cancelled), q_move_dist]
	)

	# ------------------------------------------------------------------
	# 3B. Q allow_hit_confirm_cancel：命中 85ms 顿帧结束瞬间提前解锁闪避取消（早于 dodge_cancel_at=1.08s）
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 5.4))
	dummy.health = 2000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	await tap("dash_slash")
	for f in 85:
		await frames(1)
		if skill_q.hit_pending:
			break
	var q_blocked_in_hitstop: bool = (
		skill_q.hit_pending
		and skill_q.get_hitstop_remaining() > 0.0
		and not skill_q.hit_confirmed
		and not combat.can_cancel_current_action(CancelProfile.Intent.DODGE)
	)
	for f in 20:
		await frames(1)
		if skill_q.hit_confirmed:
			break
	var q_hc_elapsed: float = skill_q.elapsed
	var q_hc_can_dodge: bool = skill_q.hit_confirmed and combat.can_cancel_current_action(CancelProfile.Intent.DODGE)
	await tap("dodge")
	await frames(1)
	check(
		q_blocked_in_hitstop
		and q_hc_can_dodge
		and q_hc_elapsed < 1.02
		and player.dodging and not skill_q.active,
		"Q allow_hit_confirm_cancel unlocks dodge right after 85ms hitstop (elapsed=%.3fs < 1.08s)" % q_hc_elapsed
	)

	# ------------------------------------------------------------------
	# 4. E 裂地重砸：真高举过头下砸（+Z 利刃劈地）+ 全程霸体 + 2.5x (62.5) + dodge_cancel_at & move_cancel_at
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 3.0))
	dummy.health = 2000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	hit_events.clear()

	await tap("spin_slash") # E 槽位
	var e_armor_in_windup := false
	var e_armor_after_hit := false
	var e_can_dodge_after_hit := false
	var e_peak_tip_rel_y := -10.0
	var e_slam_tip_rel_y := 10.0
	var e_max_edge_dot := -1.0
	var e_prev_tip := weapon.global_transform * Vector3(0.0, 1.45, 0.0)
	for f in 120:
		await frames(1)
		var tip := weapon.global_transform * Vector3(0.0, 1.45, 0.0)
		var rel_y := tip.y - player.global_position.y
		if skill_e.active:
			if skill_e.elapsed >= 0.20 and skill_e.elapsed <= 0.56:
				e_peak_tip_rel_y = maxf(e_peak_tip_rel_y, rel_y)
			if skill_e.elapsed >= 0.48 and skill_e.elapsed <= 0.72:
				var vel := tip - e_prev_tip
				if vel.length() > 0.08:
					var edge_dot := weapon.global_transform.basis.z.normalized().dot(vel.normalized())
					e_max_edge_dot = maxf(e_max_edge_dot, edge_dot)
			if skill_e.elapsed >= 0.62 and skill_e.elapsed <= 0.80:
				e_slam_tip_rel_y = minf(e_slam_tip_rel_y, rel_y)
			if skill_e.elapsed >= 0.14 and skill_e.elapsed < 0.55 and combat.is_in_hyper_armor():
				e_armor_in_windup = true
			if skill_e.elapsed >= 0.82:
				if combat.is_in_hyper_armor():
					e_armor_after_hit = true
				if combat.can_cancel_current_action(CancelProfile.Intent.DODGE):
					e_can_dodge_after_hit = true
			if skill_e.elapsed >= 1.00:
				break
		e_prev_tip = tip
	var e_active_before_move: bool = skill_e.active
	var e_before_move_pos := player.global_position
	Input.action_press("move_left")
	await frames(3)
	var e_move_cancelled: bool = e_active_before_move and not skill_e.active
	await frames(8)
	var e_move_dist := player.global_position.distance_to(e_before_move_pos)
	Input.action_release("move_left")

	var e_hit_ok := false
	for ev in hit_events:
		if (
			ev["target"] == dummy
			and bool(ev["is_skill"])
			and ev["skill_id"] == &"zanbato_earth_slam"
			and ev["element_type"] == &"none"
			and is_equal_approx(float(ev["damage"]), 62.5)
		):
			e_hit_ok = true
			break
	check(
		e_peak_tip_rel_y >= 2.0 and e_slam_tip_rel_y <= 0.65 and e_max_edge_dot >= 0.75,
		"E Earth Slam raises blade overhead (peak=%.2fm) and slams edge-first to ground (low=%.2fm, +Z dot=%.2f)" % [e_peak_tip_rel_y, e_slam_tip_rel_y, e_max_edge_dot]
	)
	check(
		e_armor_in_windup and e_armor_after_hit
		and e_hit_ok
		and e_can_dodge_after_hit
		and e_move_cancelled and e_move_dist > 0.25
		and combat.last_executed_skill_record.get("skill_id") == &"zanbato_earth_slam"
		and combat.last_executed_skill_record.get("element_type") == &"none",
		"E Earth Slam has full hyper armor, hits 62.5 (none), unlocks dodge & move cancel (dist=%.2f)" % e_move_dist
	)

	# ------------------------------------------------------------------
	# 5. R 断空霸斩（由 F 迁至 R）完整施放与单段重击校验（117.5）
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 4.0))
	dummy.health = 2000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	hit_events.clear()

	await tap("energy_thrust") # R 槽位
	for f in 175:
		await frames(1)
		if not skill_r.active:
			break
	var r_hit_count := 0
	var r_total_dmg := 0.0
	for ev in hit_events:
		if (
			ev["target"] == dummy
			and bool(ev["is_skill"])
			and ev["skill_id"] == &"long_blade_sky_breaker"
			and ev["element_type"] == &"none"
		):
			r_hit_count += 1
			r_total_dmg += float(ev["damage"])
	check(
		r_hit_count == 1
		and is_equal_approx(r_total_dmg, 117.5)
		and combat.last_executed_skill_record.get("skill_id") == &"long_blade_sky_breaker"
		and combat.last_executed_skill_record.get("weapon_id") == &"zanbato",
		"R Sky Breaker casts cleanly on zanbato with single heavy hit (hits=%d dmg=%.1f)" % [r_hit_count, r_total_dmg]
	)

	print("ZANBATO_COMBAT_FAILURES=%d" % failures)
	quit(int(failures > 0))
