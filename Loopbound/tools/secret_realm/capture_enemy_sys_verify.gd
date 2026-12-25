extends Node

const ARENA_SCENE: PackedScene = preload("res://scenes/secret_realm/secret_realm_arena.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/ruins_guard.tscn")
const GUARD_SCRIPT: GDScript = preload("res://scripts/enemies/ruins_guard.gd")
const PORTAL_SCRIPT: GDScript = preload("res://scripts/enemies/enemy_spawn_portal.gd")
const ARROW_STRIKE_SCRIPT: GDScript = preload("res://scripts/enemies/arrow_rain_strike.gd")
const OUT_DIR: String = "D:/codex项目/3D/Loopbound/assets/environments/secret_realm/renders"

var _failed: int = 0


func _ready() -> void:
	call_deferred("_run_all")


func _assert_ok(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		push_error("ASSERT FAILED: " + msg)
		print("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().process_frame


func _save_jpg(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		var full_path: String = OUT_DIR.path_join(filename)
		img.save_jpg(full_path, 0.92)
		print("SAVED_SHOT: " + full_path)


func _run_all() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var arena: Node3D = ARENA_SCENE.instantiate() as Node3D
	add_child(arena)
	await _wait_frames(8)
	await get_tree().physics_frame

	var player: CharacterBody3D = arena.get("player") as CharacterBody3D
	var combat: Node = arena.get("_combat") as Node
	_assert_ok(is_instance_valid(player) and is_instance_valid(combat), "SecretRealmArena initialized player & combat")

	# ------------------------------------------------------------------
	# PART A: Automated Combat & Role Invariants
	# ------------------------------------------------------------------
	var mob := GUARD_SCENE.instantiate()
	mob.configure_role(GUARD_SCRIPT.EnemyRole.MELEE_MOB, 500.0, "荒墟步卒")
	mob.target = player
	arena.add_child(mob)
	await get_tree().physics_frame
	_assert_ok(not mob.has_posture_system(), "MELEE_MOB has no posture system")
	var hp_before: float = mob.health
	mob.receive_hit(100.0)
	_assert_ok(is_equal_approx(hp_before - mob.health, 100.0), "MELEE_MOB takes 100% damage")
	_assert_ok(mob.state == GUARD_SCRIPT.State.HURT, "MELEE_MOB gets interrupted/hurt by normal hit")
	mob.queue_free()

	var archer := GUARD_SCENE.instantiate()
	archer.configure_role(GUARD_SCRIPT.EnemyRole.RANGED_ARCHER, 360.0, "游墟弓手")
	archer.target = player
	arena.add_child(archer)
	await get_tree().physics_frame
	_assert_ok(not archer.has_posture_system(), "RANGED_ARCHER has no posture system")
	_assert_ok(is_equal_approx(archer.scale.x, 0.92), "RANGED_ARCHER scale is 0.92x")
	archer.receive_hit(60.0)
	_assert_ok(archer.state == GUARD_SCRIPT.State.HURT, "RANGED_ARCHER gets interrupted by normal hit")

	var elite := GUARD_SCENE.instantiate()
	elite.configure_role(GUARD_SCRIPT.EnemyRole.ELITE, 1550.0, "穿云镇守 · 精英")
	elite.target = player
	arena.add_child(elite)
	await get_tree().physics_frame
	_assert_ok(elite.has_posture_system() and is_equal_approx(elite.max_posture, 100.0), "ELITE has posture=100")
	_assert_ok(is_equal_approx(elite.scale.x, 1.28), "ELITE scale is 1.28x")
	_assert_ok(elite.is_armored(), "ELITE starts armored")
	elite.state = GUARD_SCRIPT.State.ATTACK
	var e_hp0: float = elite.health
	elite.receive_hit(100.0)
	_assert_ok(is_equal_approx(e_hp0 - elite.health, 45.0), "ELITE armored takes 45% damage")
	_assert_ok(elite.state == GUARD_SCRIPT.State.ATTACK, "ELITE armored has hyper-armor (not interrupted by hit)")
	elite.on_player_attack_hit(false, &"")
	_assert_ok(is_equal_approx(elite.current_posture, 97.5), "ELITE light attack chips 2.5% posture")
	elite.on_player_attack_hit(true, &"skill_1")
	_assert_ok(is_equal_approx(elite.current_posture, 91.0), "ELITE skill chips 6.5% posture")
	elite.apply_posture_damage_from_source(45.0, &"parry")
	_assert_ok(is_equal_approx(elite.current_posture, 59.0), "ELITE parry chips 32% posture")
	elite.apply_posture_damage_from_source(75.0, &"counter")
	_assert_ok(is_equal_approx(elite.current_posture, 48.0), "ELITE counter chips 11% posture")
	elite.apply_posture_damage_from_source(45.0, &"parry")
	elite.apply_posture_damage_from_source(45.0, &"parry")
	_assert_ok(elite.is_weakened() and is_equal_approx(elite.weakened_timer, 6.5), "ELITE enters WEAKENED (6.5s) on posture break")
	var e_hp_w: float = elite.health
	elite.receive_hit(100.0)
	_assert_ok(is_equal_approx(e_hp_w - elite.health, 155.0), "ELITE weakened takes 155% damage")
	elite.apply_hit_reaction(Vector3.FORWARD, 8.0, 0.05, Color.WHITE)
	_assert_ok(elite.knockback_velocity.length() <= elite.weakened_knockback_cap + 0.01, "ELITE weakened knockback is capped")
	elite.queue_free()

	var boss := GUARD_SCENE.instantiate()
	boss.configure_role(GUARD_SCRIPT.EnemyRole.BOSS, 2800.0, "绝顶玄甲尊 · 统领")
	boss.target = player
	arena.add_child(boss)
	await get_tree().physics_frame
	_assert_ok(boss.has_posture_system() and is_equal_approx(boss.max_posture, 180.0), "BOSS has posture=180")
	_assert_ok(is_equal_approx(boss.scale.x, 1.55), "BOSS scale is 1.55x")
	boss.apply_posture_damage_from_source(45.0, &"parry")
	_assert_ok(is_equal_approx(boss.current_posture, 144.0), "BOSS parry chips 20% posture")
	boss.queue_free()

	# Unparryable check (F key cannot parry, dodge i-frames CAN dodge)
	player.current_hp = 100.0
	player.max_hp = 100.0
	player.dodging = false
	combat.deflect_window_remaining = 0.20
	if combat.active_deflect_skill != null:
		combat.active_deflect_skill.active = true
		if "phase" in combat.active_deflect_skill:
			combat.active_deflect_skill.phase = 1
	var blocked_unparryable: bool = player.receive_incoming_hit(archer, player.global_position, Vector3.DOWN, 16.0, true, true)
	_assert_ok(not blocked_unparryable and is_equal_approx(player.current_hp, 84.0), "Unparryable arrow cannot be parried by F key")
	combat.deflect_window_remaining = 0.0
	player.dodging = true
	var dodged_unparryable: bool = player.receive_incoming_hit(archer, player.global_position, Vector3.DOWN, 16.0, true, true)
	_assert_ok(dodged_unparryable and is_equal_approx(player.current_hp, 84.0), "Unparryable arrow CAN be dodged by dodge i-frames")
	player.dodging = false

	# Airborne immunity check (Zanbato 4 skill in air: immune to ground melee, still hit by ranged projectiles)
	var saved_p_pos: Vector3 = player.global_position
	player.global_position = Vector3(saved_p_pos.x, 2.65, saved_p_pos.z)
	archer.global_position = Vector3(saved_p_pos.x, 0.05, saved_p_pos.z - 1.0)
	player.current_hp = 100.0
	var melee_blocked_in_air: bool = player.receive_incoming_hit(archer, player.global_position, Vector3.FORWARD, 20.0, false, false)
	_assert_ok(melee_blocked_in_air and is_equal_approx(player.current_hp, 100.0), "Airborne player is immune to ground melee damage")
	var ranged_blocked_in_air: bool = player.receive_incoming_hit(archer, player.global_position, Vector3.DOWN, 16.0, true, true)
	_assert_ok(not ranged_blocked_in_air and is_equal_approx(player.current_hp, 84.0), "Airborne player still takes ranged projectile damage")
	player.global_position = saved_p_pos
	archer.queue_free()

	# 5 stages & F9 multi-wave clear check
	for stg: int in range(1, 6):
		arena.call("_start_stage", stg, false)
		await get_tree().physics_frame
		var alive_cnt: int = int(arena.call("_count_alive_enemies"))
		_assert_ok(alive_cnt >= 3, "Stage %d opening wave spawned %d enemies" % [stg, alive_cnt])
	arena.call("_start_stage", 4, false)
	await get_tree().physics_frame
	arena.call("debug_clear_current_stage_enemies")
	await get_tree().physics_frame
	_assert_ok(bool(arena.get("_stage_cleared_handled")), "F9 clears multi-wave stage 4 cleanly")

	# ------------------------------------------------------------------
	# PART B: 3 Static Review Screenshots (1280x720)
	# ------------------------------------------------------------------
	arena.call("_start_stage", 3, false)
	arena.call("_clear_stage_enemies")
	var hud_layer: Node = arena.get("_hud_layer") as Node
	if is_instance_valid(hud_layer):
		hud_layer.visible = false
	var enchant_ov: Node = arena.get("_enchant_overlay") as Node
	if is_instance_valid(enchant_ov) and enchant_ov.has_method("hide"):
		enchant_ov.visible = false
	player.global_position = Vector3(0.0, 0.06, 6.2)
	player.ui_input_blocked = true
	if player.visual != null:
		player.visual.rotation.y = PI

	var shot_cam: Camera3D = Camera3D.new()
	shot_cam.name = "EnemySysVerifyCam"
	shot_cam.fov = 50.0
	shot_cam.near = 0.12
	shot_cam.far = 750.0
	arena.add_child(shot_cam)
	shot_cam.current = true

	# Shot 01: Portal spawning + Ranged Archer drawing/shooting + vfx_arrow_warning_ring.png on ground
	var s1_portal: Node3D = PORTAL_SCRIPT.new() as Node3D
	s1_portal.position = Vector3(-3.2, 0.05, -2.5)
	s1_portal.rotation.y = 0.25
	arena.add_child(s1_portal)

	var s1_archer := GUARD_SCENE.instantiate()
	s1_archer.configure_role(GUARD_SCRIPT.EnemyRole.RANGED_ARCHER, 400.0, "穿云弓手")
	s1_archer.position = Vector3(3.4, 0.05, -3.0)
	s1_archer.rotation.y = -0.55
	s1_archer.target = player
	s1_archer.finished_round = true
	arena.add_child(s1_archer)
	if s1_archer.clips.has_animation(&"2H_Ranged_Aiming"):
		s1_archer.play(&"2H_Ranged_Aiming", 0.0)
	s1_archer.rig.rotation.x = -deg_to_rad(20.0)

	var s1_strike: Node3D = ARROW_STRIKE_SCRIPT.new() as Node3D
	s1_strike.call("configure", s1_archer, player, s1_archer.position + Vector3(0.0, 1.5, 0.4), Vector3(0.2, 0.04, 1.4), 1.25, 0.25, 1.50, 16.0, 3)
	arena.add_child(s1_strike)

	shot_cam.look_at_from_position(Vector3(0.5, 5.2, 10.2), Vector3(0.0, 1.0, -1.2), Vector3.UP)
	# Advance ~0.48s so portal is fully open & ring is glowing brightly
	for _f: int in range(28):
		await get_tree().process_frame
	await _save_jpg("enemy_sys_01_portal_and_archer.jpg")
	s1_portal.queue_free()
	s1_archer.queue_free()
	s1_strike.queue_free()
	await _wait_frames(3)

	# Shot 02: Elite Armored (1.28x, dark iron + gold rim, thin posture bar below HP) vs Melee Mob (1.0x, no posture bar)
	var s2_elite := GUARD_SCENE.instantiate()
	s2_elite.configure_role(GUARD_SCRIPT.EnemyRole.ELITE, 1550.0, "穿云镇守 · 精英")
	s2_elite.position = Vector3(-1.35, 0.05, -0.8)
	s2_elite.rotation.y = 0.15
	s2_elite.target = player
	s2_elite.finished_round = true
	arena.add_child(s2_elite)

	var s2_mob := GUARD_SCENE.instantiate()
	s2_mob.configure_role(GUARD_SCRIPT.EnemyRole.MELEE_MOB, 700.0, "穿云步卒")
	s2_mob.position = Vector3(1.55, 0.05, -0.8)
	s2_mob.rotation.y = -0.15
	s2_mob.target = player
	s2_mob.finished_round = true
	arena.add_child(s2_mob)

	await _wait_frames(6)
	# Chip elite posture to ~68% so pale-gold bar fill + bg contrast is crystal clear
	s2_elite.apply_posture_damage_from_source(45.0, &"parry")
	shot_cam.look_at_from_position(Vector3(0.1, 2.55, 5.0), Vector3(0.0, 1.75, -0.8), Vector3.UP)
	await _wait_frames(8)
	await _save_jpg("enemy_sys_02_elite_posture_armored.jpg")

	# Shot 03: Elite Weakened (pale-crimson vulnerability tint + slumped pose + overhead icon_status_weakened.png)
	s2_mob.queue_free()
	s2_elite.position = Vector3(0.0, 0.05, -0.8)
	s2_elite.rotation.y = 0.0
	s2_elite.finished_round = false
	s2_elite.apply_posture_damage_from_source(45.0, &"parry")
	s2_elite.apply_posture_damage_from_source(45.0, &"parry")
	s2_elite.apply_posture_damage_from_source(45.0, &"parry")
	shot_cam.look_at_from_position(Vector3(0.0, 2.55, 4.4), Vector3(0.0, 1.85, -0.8), Vector3.UP)
	await _wait_frames(18)
	await _save_jpg("enemy_sys_03_elite_weakened.jpg")

	if _failed == 0:
		print("ALL_CHECKS_PASSED")
		get_tree().quit(0)
	else:
		print("CHECKS_FAILED_COUNT=%d" % _failed)
		get_tree().quit(1)
