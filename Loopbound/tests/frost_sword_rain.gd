extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		failures += 1

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)

func run() -> void:
	var arena: Node = load("res://scenes/test/combat_test_arena.tscn").instantiate()
	root.add_child(arena)
	await frames(10)

	var player: CharacterBody3D = arena.player
	var combat: Node = player.get_node("Combat")
	var skill: Node = combat.frost_sword_rain
	var dummy: Node3D = arena.get_node("TrainingDummy")

	# Place target inside the frost domain ahead of player
	player.global_position = Vector3(0.0, 0.05, 4.0)
	player.visual.rotation.y = 0.0
	player.reset_physics_interpolation()
	dummy.max_health = 500.0
	dummy.health = 500.0
	dummy.global_position = Vector3(0.0, 0.05, -0.5)
	dummy.reset_physics_interpolation()
	await frames(6)

	var hit_count := [0]
	skill.hit.connect(func(_id, _frame, _elapsed, _target, _pos):
		if _target == dummy:
			hit_count[0] += 1)

	await tap("frost_sword_rain")
	check(skill.active and skill.cast_id == 1, "F casts Frost Sword Rain from idle")
	check(skill.domain_center.distance_to(Vector3(0.0, 0.05, -0.5)) < 0.25, "domain locks onto front target")

	# Verify player vaults backward and levitates into mid-air!
	await frames(32)
	check(player.global_position.y > 2.2 and player.global_position.z > 6.2,
		"player vaults backward into mid-air hover (pos=%s)" % player.global_position)
	check(is_equal_approx(dummy.health, 500.0), "summon phase does not deal early damage")

	# Other skills rejected during active ultimate
	await tap("dash_slash")
	await tap("spin_slash")
	await tap("energy_thrust")
	check(skill.active and not combat.dash_slash.active and not combat.spin_slash.active and not combat.energy_thrust.active,
		"active ultimate blocks other skills")

	# Wait through all 8 crescendo rain waves + colossal 14.5m slam + resonance + explosion + landing (4.40s + hitstop)
	await frames(268)
	check(not skill.active and not combat.weapon.attacking, "ultimate finishes and releases weapon lock")
	check(player.is_on_floor(), "player lands cleanly back on floor after airborne ultimate")
	var dealt: float = 500.0 - dummy.health
	var expected: float = skill.RAIN_TICK_TIMES.size() * skill.rain_tick_damage + skill.slam_damage + skill.detonate_damage
	check(hit_count[0] == skill.RAIN_TICK_TIMES.size() + 2 and is_equal_approx(dealt, expected),
		"deals 8 rain waves + greatsword slam + collective explosion (hits=%d dmg=%.1f)" % [hit_count[0], dealt])

	# Verify out-of-range target is missed and late recovery dodge-cancel works after landing
	dummy.health = 500.0
	dummy.global_position = Vector3(14.0, 0.05, 14.0)
	dummy.reset_physics_interpolation()
	player.global_position = Vector3(0.0, 0.05, 3.0)
	player.reset_physics_interpolation()
	await frames(4)
	await tap("frost_sword_rain")
	check(skill.active and skill.cast_id == 2, "ultimate recasts cleanly after recovery")
	await frames(252)
	await tap("dodge")
	check(player.dodging and not skill.active, "late recovery after landing allows dodge cancel")
	check(is_equal_approx(dummy.health, 500.0), "out-of-domain target takes no damage")

	print("FROST_RAIN_FAILURES=", failures)
	quit(1 if failures > 0 else 0)
