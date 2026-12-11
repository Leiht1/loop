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
	var skill: Node = combat.phantom_blade_dance
	var dummy: Node3D = arena.get_node("TrainingDummy")
	var far_dummy: Node3D = arena.get_node("EnergyThrustTarget")

	player.global_position = Vector3(-5.0, 0.05, 3.0)
	player.visual.rotation.y = 0.0
	player.reset_physics_interpolation()
	dummy.max_health = 600.0
	dummy.health = 600.0
	dummy.global_position = Vector3(-5.0, 0.05, -2.5)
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

	await tap("phantom_blade_dance")
	check(skill.active and skill.cast_id == 1, "V casts Phantom Blade Dance from idle")
	check(Vector2(skill.arena_center.x - dummy.global_position.x, skill.arena_center.z - dummy.global_position.z).length() < 0.8,
		"hexagram locks onto front target (center=%s)" % str(skill.arena_center))

	# Split phase (0..0.72s) deals no early damage (~0.55s = 33 frames)
	await frames(33)
	check(is_equal_approx(dummy.health, 600.0), "split setup phase deals no early damage")

	# Active ultimate blocks other skills
	await tap("azure_dragon")
	await tap("moon_cleave")
	check(skill.active and not combat.azure_dragon.active and not combat.moon_cleave.active,
		"active Phantom Blade Dance blocks other skills")

	# Mid-dance (~1.65s = +66 frames): rapid multi-hits already ticking!
	await frames(66)
	check(hit_count[0] >= 4 and dummy.health < 560.0,
		"omnidirectional phantom slashes deal rapid multi-hits (hits=%d hp=%.1f)" % [hit_count[0], dummy.health])

	# Wait through convergence leap (2.40s) + Crimson Full-Moon Finale (2.88s) + full recovery (4.25s + hitstop)
	await frames(190)
	check(not skill.active and not combat.weapon.attacking, "Phantom Blade Dance completes cleanly and unlocks weapon")
	check(player.is_on_floor(), "player ends cleanly grounded after finale leap (y=%.2f)" % player.global_position.y)
	var expected_dmg: float = float(skill.STRIKE_TIMES.size()) * skill.strike_damage + skill.finale_damage
	check(hit_count[0] == 9 and is_equal_approx(dummy.health, 600.0 - expected_dmg),
		"deals 8 phantom slashes + crimson finale cleave (hits=%d dmg=%.1f)" % [hit_count[0], 600.0 - dummy.health])
	check(is_equal_approx(far_dummy.health, 500.0), "out-of-range target takes no damage")

	# Wall safety clamp & late recovery dodge cancel (after 3.45s)
	arena.block("PhantomWall", Vector3(4, 2.5, 0.25), Vector3(4, 1.2, 1.5), Color.GRAY)
	player.global_position = Vector3(4.0, 0.05, 5.2)
	player.visual.rotation.y = 0.0
	player.reset_physics_interpolation()
	await frames(6)
	await tap("phantom_blade_dance")
	check(skill.active and skill.cast_id == 2, "V recasts cleanly after recovery")
	check(skill.finale_land_point.z > 2.2, "wall safety clamps landing point before barrier (z=%.2f)" % skill.finale_land_point.z)

	await frames(235)
	await tap("dodge")
	await frames(4)
	check(not skill.active and player.dodging, "late recovery allows dodge cancel")

	print("PHANTOM_DANCE_FAILURES=%d" % failures)
	quit(failures)
