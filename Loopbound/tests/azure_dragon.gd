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
	var skill: Node = combat.azure_dragon
	var dummy: Node3D = arena.get_node("TrainingDummy")
	var far_dummy: Node3D = arena.get_node("EnergyThrustTarget")

	player.global_position = Vector3(-5.0, 0.05, 3.0)
	player.visual.rotation.y = 0.0
	player.reset_physics_interpolation()
	dummy.max_health = 600.0
	dummy.health = 600.0
	dummy.global_position = Vector3(-5.0, 0.05, -4.5)
	dummy.reset_physics_interpolation()
	far_dummy.max_health = 500.0
	far_dummy.health = 500.0
	far_dummy.global_position = Vector3(18.0, 0.05, -18.0)
	far_dummy.reset_physics_interpolation()
	await frames(6)

	var hit_count := [0]
	skill.hit.connect(func(_id, _frame, _elapsed, _target, _pos):
		if _target == dummy:
			hit_count[0] += 1)

	await tap("azure_dragon")
	check(skill.active and skill.cast_id == 1, "T casts Azure Dragon from idle")
	check(Vector2(skill.dragon_strike_point.x - dummy.global_position.x, skill.dragon_strike_point.z - dummy.global_position.z).length() < 0.8,
		"dragon dive locks onto front target (strike=%s)" % str(skill.dragon_strike_point))

	# Summon phase (0..0.85s) does not deal early damage (~0.60s = 36 frames)
	await frames(36)
	check(is_equal_approx(dummy.health, 600.0), "summon phase deals no early damage")

	# Active ultimate blocks other skills
	await tap("moon_cleave")
	await tap("dash_slash")
	check(skill.active and not combat.moon_cleave.active and not combat.dash_slash.active,
		"active Azure Dragon blocks other skills")

	# Act 2-3 (~1.85s = +72 frames): Rider soars high in the sky WITH the dragon!
	await frames(72)
	check(player.global_position.y > 3.5, "rider soars airborne with dragon (y=%.2f)" % player.global_position.y)

	# Wait through dive slam (2.72s) + 2 aftershocks (2.96s, 3.22s) + full recovery (4.25s + hitstop)
	await frames(175)
	check(not skill.active and not combat.weapon.attacking, "Azure Dragon completes cleanly and unlocks weapon")
	check(player.is_on_floor(), "player lands cleanly back on floor after dragon dive (y=%.2f)" % player.global_position.y)
	var expected_dmg: float = skill.slam_damage + skill.aftershock_1_damage + skill.aftershock_2_damage
	check(hit_count[0] == 3 and is_equal_approx(dummy.health, 600.0 - expected_dmg),
		"deals dive slam + 2 aftershock waves (hits=%d dmg=%.1f)" % [hit_count[0], 600.0 - dummy.health])
	check(is_equal_approx(far_dummy.health, 500.0), "out-of-range target takes no damage")

	# Wall safety clamp & late recovery dodge cancel (after 3.62s)
	arena.block("DragonWall", Vector3(4, 2.5, 0.25), Vector3(4, 1.2, 1.5), Color.GRAY)
	player.global_position = Vector3(4.0, 0.05, 5.5)
	player.visual.rotation.y = 0.0
	player.reset_physics_interpolation()
	await frames(6)
	await tap("azure_dragon")
	check(skill.active and skill.cast_id == 2, "T recasts cleanly after recovery")
	check(skill.impact_point.z > 2.2, "wall safety clamps landing point in front of barrier (z=%.2f)" % skill.impact_point.z)

	# Advance to late recovery (~3.75s = 225 frames + small hitstop buffer) and dodge cancel!
	await frames(230)
	await tap("dodge")
	await frames(4)
	check(not skill.active and player.dodging, "late recovery after landing allows dodge cancel")

	print("AZURE_DRAGON_FAILURES=%d" % failures)
	quit(failures)
