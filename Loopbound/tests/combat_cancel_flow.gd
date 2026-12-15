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
			"dash_slash", "spin_slash", "energy_thrust", "frost_sword_rain", "moon_cleave", "azure_dragon", "phantom_blade_dance"]:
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
	await frames(8)

func run() -> void:
	arena = load("res://scenes/test/combat_test_arena.tscn").instantiate()
	root.add_child(arena)
	await frames(10)

	player = arena.player
	combat = player.get_node("Combat")
	weapon = combat.weapon
	dummy = arena.get_node("TrainingDummy")
	# 先将木桩移远，避免测试 1~3 被命中顿帧干扰精确帧计时
	dummy.max_health = 1000.0
	dummy.health = 1000.0
	dummy.global_position = Vector3(14.0, 0.05, 14.0)
	dummy.reset_physics_interpolation()

	# ------------------------------------------------------------------
	# 1. 普攻进行中触发闪避取消，且保留连段（dodge_preserves_combo）
	# ------------------------------------------------------------------
	await reset_actor()
	await tap("attack")
	# Stage 0 的 dodge_cancel_at = 0.18s（约 11 帧），等待 13 帧（~0.217s）后触发闪避
	await frames(13)
	check(weapon.attacking and weapon.combo_index == 0, "stage 0 attack active before dodge cancel")
	await tap("dodge")
	check(player.dodging and not weapon.attacking and combat.dodge_preserves_combo,
		"dodge cancels light attack mid-swing and preserves combo")
	check(player.animation_driver.last_cancel_fadeout >= 0.08 and player.animation_driver.last_cancel_fadeout <= 0.12,
		"dodge cancel applies 0.08s~0.12s short cross-fade (%.3fs)" % player.animation_driver.last_cancel_fadeout)
	# 等待闪避播完（0.64s ≈ 39 帧）后立刻接普攻，应直接派生 Stage 1（第 2 段）
	await frames(40)
	check(not player.dodging, "dodge finishes cleanly")
	await tap("attack")
	check(weapon.attacking and weapon.combo_index == 1,
		"post-dodge attack continues preserved combo at stage 1 (got %d)" % weapon.combo_index)

	# ------------------------------------------------------------------
	# 2A. 普攻进入收招后摇（move_cancel_at）后，WASD 提前打断并平滑位移
	# ------------------------------------------------------------------
	await reset_actor()
	player.animation_driver.last_cancel_fadeout = 0.0
	await tap("attack")
	# Stage 0: move_cancel_at = 0.35s, SWING_ENDS[0] = 0.42s；tap 已过 ~2 帧，再等 19 帧到达 ~0.35s
	var before_cancel_pos := player.global_position
	await frames(19)
	var elapsed_at_move: float = combat.get_current_action_elapsed()
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await frames(2)
	check(not weapon.attacking and elapsed_at_move > 0.30 and elapsed_at_move < combat.SWING_ENDS[0],
		"WASD move cancels light attack recovery early at %.3fs (< %.2fs)" % [elapsed_at_move, combat.SWING_ENDS[0]])
	check(player.animation_driver.last_cancel_fadeout >= 0.08 and player.animation_driver.last_cancel_fadeout <= 0.12,
		"move cancel applies 0.08s~0.12s short cross-fade (%.3fs)" % player.animation_driver.last_cancel_fadeout)
	var speed_after_2f := Vector2(player.velocity.x, player.velocity.z).length()
	await frames(10)
	var speed_after_12f := Vector2(player.velocity.x, player.velocity.z).length()
	var moved_dist := player.global_position.distance_to(before_cancel_pos)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	check(speed_after_2f > 0.2 and speed_after_12f > speed_after_2f and moved_dist > 0.45,
		"move cancel produces immediate smooth displacement (v2=%.2f v12=%.2f dist=%.2f)" % [speed_after_2f, speed_after_12f, moved_dist])

	# ------------------------------------------------------------------
	# 2B. 主动技能进入收招后摇（move_cancel_at）后，WASD 提前打断技能并平滑位移
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 6.0))
	await tap("energy_thrust")
	var thrust: Node = combat.energy_thrust
	check(thrust.active, "EnergyThrust starts for move-cancel check")
	# EnergyThrust 总长 0.917s，RELEASE_TIME = 0.50s，move_cancel_at = 0.62s（~37 帧）
	await frames(38)
	var thrust_elapsed_before: float = thrust.elapsed
	var thrust_pos_before := player.global_position
	Input.action_press("move_right")
	await frames(2)
	check(not thrust.active and thrust_elapsed_before < 0.80,
		"WASD interrupts EnergyThrust recovery early at %.3fs (< 0.917s)" % thrust_elapsed_before)
	await frames(10)
	var thrust_move_dist := player.global_position.distance_to(thrust_pos_before)
	Input.action_release("move_right")
	check(thrust_move_dist > 0.35 and player.velocity.x > 1.0,
		"skill move-cancel transitions smoothly into locomotion (dist=%.2f vx=%.2f)" % [thrust_move_dist, player.velocity.x])

	# ------------------------------------------------------------------
	# 3A. 取消窗口前 0.10s 内预按技能（Q），进入窗口后由 0.15s 输入缓冲自动释放
	# ------------------------------------------------------------------
	await reset_actor()
	await tap("attack")
	# Stage 0: skill_cancel_at = 0.34s。在 ~0.25s（提前 ~0.09s）预按 dash_slash
	await frames(14)
	await tap("dash_slash")
	check(weapon.attacking and not combat.dash_slash.active and combat.buffered_skill == combat.dash_slash,
		"pre-pressing Q ~0.09s before skill_cancel_at buffers skill instead of firing early")
	await frames(8) # 推进 ~0.133s，跨过 0.34s
	check(combat.dash_slash.active,
		"input buffer automatically fires DashSlash upon crossing skill_cancel_at")

	# ------------------------------------------------------------------
	# 3B. 取消窗口前 0.10s 内预按下一段普攻，进入 combo_cancel_at 后自动派生
	# ------------------------------------------------------------------
	await reset_actor()
	await tap("attack")
	# Stage 0: combo_cancel_at = 0.38s。在 ~0.29s（提前 ~0.09s）预按 attack
	await frames(16)
	await tap("attack")
	check(weapon.attacking and weapon.combo_index == 0 and combat.buffered_attack,
		"pre-pressing attack ~0.09s before combo_cancel_at buffers next stage")
	await frames(7) # 推进 ~0.117s，跨过 0.38s
	check(weapon.attacking and weapon.combo_index == 1,
		"input buffer automatically chains into combo stage 1 at combo_cancel_at (stage=%d)" % weapon.combo_index)

	# ------------------------------------------------------------------
	# 3C. 技能后摇窗口前 0.10s 内预按另一技能，跨过 skill_cancel_at 自动衔接
	# ------------------------------------------------------------------
	await reset_actor(Vector3(0.0, 0.05, 6.0))
	await tap("dash_slash")
	# DashSlash: skill_cancel_at = 0.50s，DURATION = 0.74s。在 ~0.41s（提前 ~0.09s）预按 energy_thrust
	await frames(24)
	await tap("energy_thrust")
	check(combat.dash_slash.active and not combat.energy_thrust.active and combat.buffered_skill == combat.energy_thrust,
		"pre-pressing R ~0.09s before DashSlash skill_cancel_at buffers EnergyThrust")
	await frames(8)
	check(combat.energy_thrust.active and not combat.dash_slash.active,
		"input buffer automatically chains DashSlash into EnergyThrust at skill_cancel_at")

	# ------------------------------------------------------------------
	# 4. 全局取消优先级仲裁 & 命中确认提前取消钩子（allow_hit_confirm_cancel）
	# ------------------------------------------------------------------
	await reset_actor()
	# 同时写入低/高优先级缓冲，验证 Dodge > Ultimate > Regular Skill
	combat.buffer_intent(CancelProfile.Intent.SKILL, combat.dash_slash)
	combat.buffer_intent(CancelProfile.Intent.ULTIMATE, combat.frost_sword_rain)
	combat.buffer_intent(CancelProfile.Intent.DODGE)
	combat.try_consume_buffered_intents(Vector3.FORWARD)
	check(player.dodging and not combat.frost_sword_rain.active and not combat.dash_slash.active,
		"priority arbitration picks Dodge over Ultimate and Regular Skill")

	await reset_actor()
	combat.buffer_intent(CancelProfile.Intent.SKILL, combat.dash_slash)
	combat.buffer_intent(CancelProfile.Intent.ULTIMATE, combat.frost_sword_rain)
	combat.try_consume_buffered_intents(Vector3.FORWARD)
	check(combat.frost_sword_rain.active and not combat.dash_slash.active,
		"priority arbitration picks Ultimate over Regular Skill")

	# 验证 allow_hit_confirm_cancel 命中解锁钩子（命中敌人且顿帧结束后立刻提前解锁技能取消）
	await reset_actor(Vector3(0.0, 0.05, 1.15))
	dummy.health = 1000.0
	dummy.global_position = Vector3(0.0, 0.05, 0.0)
	dummy.reset_physics_interpolation()
	var stage0_profile: CancelProfile = combat.get_light_cancel_profile(0)
	var orig_hit_confirm: bool = stage0_profile.allow_hit_confirm_cancel
	var orig_skill_cancel: float = stage0_profile.skill_cancel_at
	stage0_profile.allow_hit_confirm_cancel = true
	stage0_profile.skill_cancel_at = 0.40 # 故意推迟常规技能取消时间，证明是命中解锁提前触发
	await tap("attack")
	var unlocked_early := false
	for f in 24:
		await frames(1)
		if combat.light_hit_confirmed and combat.get_current_action_elapsed() < 0.39:
			if combat.can_cancel_current_action(CancelProfile.Intent.SKILL, combat.dash_slash):
				unlocked_early = true
				break
	stage0_profile.allow_hit_confirm_cancel = orig_hit_confirm
	stage0_profile.skill_cancel_at = orig_skill_cancel
	check(unlocked_early,
		"allow_hit_confirm_cancel unlocks skill cancel immediately after hitstop ends")

	print("COMBAT_CANCEL_FLOW_FAILURES=%d" % failures)
	quit(int(failures > 0))
