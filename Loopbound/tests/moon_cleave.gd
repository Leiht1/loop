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
	var skill: Node = combat.moon_cleave
	var dummy: Node3D = arena.get_node("TrainingDummy")

	player.global_position = Vector3(-5.0, 0.05, 0.6)
	player.visual.rotation.y = 0.0
	player.reset_physics_interpolation()
	dummy.max_health = 500.0
	dummy.health = 500.0
	dummy.global_position = Vector3(-5.0, 0.05, -3.0)
	dummy.reset_physics_interpolation()
	await frames(6)

	var hit_count := [0]
	skill.hit.connect(func(_id, _frame, _elapsed, _target, _pos):
		if _target == dummy:
			hit_count[0] += 1)

	await tap("moon_cleave")
	check(skill.active and skill.cast_id == 1, "G casts Moon Cleave from idle")

	# Charge phase (0..0.92s) does not deal damage yet (~0.70s = 42 frames)
	await frames(42)
	check(is_equal_approx(dummy.health, 500.0), "Iai charge phase deals no early damage")

	# Other skills blocked during active Moon Cleave
	await tap("dash_slash")
	await tap("frost_sword_rain")
	check(skill.active and not combat.dash_slash.active and not combat.frost_sword_rain.active,
		"active Moon Cleave blocks other skills")

	# Flash-cut finishes around 1.16s (currently ~0.77s, wait 34 frames -> ~1.30s): passed THROUGH dummy!
	await frames(34)
	check(player.global_position.z < -4.5,
		"flash-cut passes clean through enemy to behind (z=%.2f)" % player.global_position.z)
	check(is_equal_approx(dummy.health, 500.0 - skill.cut_damage),
		"flash-cut deals stage-1 cut damage (hp=%.1f)" % dummy.health)

	# Wait through Zanshin + flourish + sheathe click (2.26s) + shatter (2.48s) + full recovery (3.85s + hitstop)
	await frames(175)
	check(not skill.active and not combat.weapon.attacking, "Moon Cleave completes cleanly and unlocks weapon")
	var expected_hp: float = 500.0 - skill.cut_damage - skill.shatter_damage
	check(hit_count[0] == 2 and is_equal_approx(dummy.health, expected_hp),
		"deals flash-cut + delayed dimensional shatter (hits=%d hp=%.1f)" % [hit_count[0], dummy.health])

	# Verify wall stops flash-cut & late recovery dodge-cancel works after 3.30s
	arena.block("MoonWall", Vector3(4, 2.5, 0.25), Vector3(4, 1.2, 1.5), Color.GRAY)
	player.global_position = Vector3(4.0, 0.05, 4.0)
	player.visual.rotation.y = 0.0
	player.reset_physics_interpolation()
	await frames(6)
	await tap("moon_cleave")
	check(skill.active and skill.cast_id == 2, "G recasts cleanly after recovery")
	await frames(82)
	check(player.global_position.z > 1.75, "wall cleanly stops flash-cut travel (z=%.2f)" % player.global_position.z)
	# Advance to late recovery (3.30s -> wait 130 more frames from ~1.37s -> ~3.53s) and dodge-cancel!
	await frames(130)
	await tap("dodge")
	await frames(4)
	check(not skill.active and player.dodging, "late recovery allows dodge cancel")

	print("MOON_CLEAVE_FAILURES=%d" % failures)
	quit(failures)
