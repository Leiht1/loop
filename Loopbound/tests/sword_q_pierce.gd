extends SceneTree

const CancelProfile = preload("res://scripts/combat/action_cancel_profile.gd")

var failures := 0
var arena: Node
var player: CharacterBody3D
var combat: Node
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

func reset_actor(pos := Vector3(0.0, 0.05, 4.4)) -> void:
	for act in ["move_forward", "move_backward", "move_left", "move_right", "dodge", "attack",
			"dash_slash", "spin_slash", "energy_thrust", "weapon_slot_1"]:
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

func run() -> void:
	arena = load("res://scenes/test/combat_test_arena.tscn").instantiate()
	root.add_child(arena)
	await frames(10)

	player = arena.player
	combat = player.get_node("Combat")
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

	await reset_actor()
	await tap("weapon_slot_1")
	await frames(2)
	var skill_q: Node = combat.get_skill_for_slot("Q")
	var skill_e: Node = combat.get_skill_for_slot("E")

	# ------------------------------------------------------------------
	# 1. 短距前冲 3.2m + 9 段高频连刺（8x4.5 + 23.0 = 59.0），前 8 刺几乎不击退
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 4.4))
	var start_pos := player.global_position
	var dummy_start := dummy.global_position
	var dummy_disp_after_8 := 0.0
	await tap("dash_slash")
	for f in 125:
		await frames(1)
		if hit_events.size() == 8 and dummy_disp_after_8 == 0.0:
			dummy_disp_after_8 = dummy.global_position.distance_to(dummy_start)
		if not skill_q.active and f > 20:
			break
	var traveled := start_pos.distance_to(player.global_position)
	var total_dmg := 0.0
	var all_none := true
	for ev in hit_events:
		if ev["target"] == dummy and bool(ev["is_skill"]) and ev["skill_id"] == &"sword_pierce_lunge":
			total_dmg += float(ev["damage"])
			if ev["element_type"] != &"none":
				all_none = false
	check(
		traveled >= 2.8 and traveled <= 3.6
		and hit_events.size() == 9
		and is_equal_approx(total_dmg, 59.0)
		and all_none
		and dummy_disp_after_8 < 0.65
		and combat.last_executed_skill_record.get("skill_id") == &"sword_pierce_lunge",
		"Q dashes %.2fm, lands 9 hits totaling %.1f (none), dummy disp after 8 hits=%.2fm" % [traveled, total_dmg, dummy_disp_after_8]
	)

	# ------------------------------------------------------------------
	# 2. 按住方向键微调刺击朝向
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 4.4))
	await tap("dash_slash")
	for f in 18:
		await frames(1)
		if skill_q.elapsed >= 0.24:
			break
	var yaw_before: float = player.visual.rotation.y
	Input.action_press("move_right")
	await frames(22)
	var yaw_after: float = player.visual.rotation.y
	Input.action_release("move_right")
	var turned_deg := rad_to_deg(absf(angle_difference(yaw_before, yaw_after)))
	check(turned_deg >= 18.0 and turned_deg <= 95.0,
		"holding move_right during flurry smoothly micro-steers aim by %.1f deg" % turned_deg)

	# ------------------------------------------------------------------
	# 3. 第 3 刺之前不可取消，第 3 刺之后随时可闪避或接其他技能取消
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 4.4))
	await tap("dash_slash")
	for f in 28:
		await frames(1)
		if skill_q.elapsed >= 0.36:
			break
	var locked_before_3rd: bool = (
		not combat.can_cancel_current_action(CancelProfile.Intent.DODGE)
		and not combat.can_cancel_current_action(CancelProfile.Intent.SKILL, skill_e)
	)
	for f in 20:
		await frames(1)
		if skill_q.elapsed >= 0.49:
			break
	var open_after_3rd: bool = (
		combat.can_cancel_current_action(CancelProfile.Intent.DODGE)
		and combat.can_cancel_current_action(CancelProfile.Intent.SKILL, skill_e)
	)
	await tap("dodge")
	await frames(1)
	check(locked_before_3rd and open_after_3rd and player.dodging and not skill_q.active,
		"dodge/skill cancel stays locked before 3rd thrust and unlocks right after 3rd thrust")

	# 第 3 刺后直接切 E 技能取消
	await reset_actor(Vector3(0.0, 0.05, 4.4))
	await tap("dash_slash")
	for f in 40:
		await frames(1)
		if skill_q.elapsed >= 0.49:
			break
	await tap("spin_slash")
	await frames(2)
	check(combat.get_active_skill() == skill_e and skill_e.active and not skill_q.active,
		"Q cancels smoothly into E skill immediately after 3rd thrust")

	print("SWORD_Q_PIERCE_FAILURES=%d" % failures)
	quit(int(failures > 0))
