extends SceneTree

var failures := 0
var scene: Node
var player: CharacterBody3D
var guard: CharacterBody3D
var combat: Node
var weapon: Node3D
var hit_stages: Array[int] = []
var hit_damages: Array[float] = []
var last_hp := 0.0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print(("%s %s" % ["PASS" if ok else "FAIL", label]))
	if not ok:
		failures += 1

func wait_frames(n: int) -> void:
	for i in n:
		await physics_frame

func tap(action: String) -> void:
	Input.action_press(action)
	await physics_frame
	Input.action_release(action)

func setup_bout(dist := 1.25) -> void:
	hit_stages.clear()
	hit_damages.clear()
	player.position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.visual.rotation.y = 0.0
	player.reset_physics_interpolation()
	guard.target = null
	guard.max_health = 600.0
	guard.health = 600.0
	guard.position = Vector3(0.0, 0.0, -dist)
	guard.velocity = Vector3.ZERO
	guard.cooldown = 12.0
	guard.reset_physics_interpolation()
	last_hp = guard.health
	await wait_frames(6)

func run() -> void:
	scene = load("res://scenes/training/valley_training_preview.tscn").instantiate()
	root.add_child(scene)
	await wait_frames(12)
	player = scene.player
	guard = scene.guard
	combat = player.get_node("Combat")
	weapon = combat.weapon
	weapon.target_hit.connect(func(_t: Node3D, _p: Vector3):
		if weapon.attack_owner == null:
			hit_stages.append(weapon.combo_index)
			var dealt: float = last_hp - guard.health
			hit_damages.append(dealt)
			last_hp = guard.health)

	# 1. Verify escalating weight constants (light 1-3 -> heavy 4 -> finisher 5)
	check(combat.SWING_ENDS.size() == 5 and combat.HIT_WINDOWS.size() == 5, "5-hit combo defines all 5 stages and hit windows")
	check(combat.LIGHT_DAMAGE_MULT[3] > combat.LIGHT_DAMAGE_MULT[2] and combat.LIGHT_DAMAGE_MULT[4] > combat.LIGHT_DAMAGE_MULT[3],
		"damage multiplier escalates on Hit 4 (heavy) and Hit 5 (finisher)")
	check(combat.LIGHT_HITSTOP[3] > combat.LIGHT_HITSTOP[2] and combat.LIGHT_HITSTOP[4] > combat.LIGHT_HITSTOP[3],
		"hitstop weight escalates on Hit 4 and Hit 5")
	check(combat.LIGHT_KNOCKBACK[3] > combat.LIGHT_KNOCKBACK[2] and combat.LIGHT_KNOCKBACK[4] > combat.LIGHT_KNOCKBACK[3],
		"knockback escalates on Hit 4 and Hit 5")
	check(combat.LIGHT_STAGGER[3] > combat.LIGHT_STAGGER[2] and combat.LIGHT_STAGGER[4] > combat.LIGHT_STAGGER[3],
		"stagger escalates on Hit 4 and Hit 5")

	# 2. Full 5-hit live combo chain against a live Guard
	await setup_bout(1.22)
	await tap("attack") # Hit 1 (0.00..0.42)
	await wait_frames(18)
	await tap("attack") # Hit 2 (0.42..0.76)
	await wait_frames(16)
	await tap("attack") # Hit 3 (0.76..1.18)
	await wait_frames(20)
	await tap("attack") # Hit 4 Heavy (1.18..1.72)
	await wait_frames(26)
	await tap("attack") # Hit 5 Double-Spin Heavy Finisher (1.72..3.44)
	await wait_frames(135)

	check(hit_stages == [0, 1, 2, 3, 4], "all 5 strikes connect in order against live guard: %s" % str(hit_stages))
	if hit_damages.size() == 5:
		check(is_equal_approx(hit_damages[0], 25.0) and is_equal_approx(hit_damages[1], 25.0) and is_equal_approx(hit_damages[2], 25.0),
			"first 3 hits deal consistent light damage (25/25/25): %s" % str(hit_damages))
		check(hit_damages[3] > hit_damages[2] and hit_damages[4] > hit_damages[3],
			"Hit 4 heavy (%.1f) and Hit 5 finisher (%.1f) scale heavier" % [hit_damages[3], hit_damages[4]])
	else:
		check(false, "expected 5 recorded hit damages, got %s" % str(hit_damages))
	check(not weapon.attacking and player.is_on_floor() and absf(player.global_position.y) < 0.15,
		"finisher completes cleanly and ends grounded (y=%.2f)" % player.global_position.y)

	# 3. Stopping after Hit 4 recovers cleanly without auto-firing Hit 5
	await setup_bout(1.22)
	await tap("attack")
	await wait_frames(18)
	await tap("attack")
	await wait_frames(16)
	await tap("attack")
	await wait_frames(20)
	await tap("attack")
	await wait_frames(75)
	check(hit_stages == [0, 1, 2, 3] and not weapon.attacking, "stopping at Hit 4 ends cleanly without firing Hit 5: %s" % str(hit_stages))

	# 4. Dodge after Hit 3 preserves combo into Hit 4!
	await setup_bout(1.22)
	await tap("attack")
	await wait_frames(18)
	await tap("attack")
	await wait_frames(16)
	await tap("attack")
	await wait_frames(28)
	await tap("dodge")
	await wait_frames(38)
	await tap("attack")
	await wait_frames(4)
	check(weapon.attacking and weapon.combo_index == 3, "dodge after Hit 3 preserves combo directly into Heavy Hit 4 (stage=%d)" % weapon.combo_index)
	await wait_frames(60)

	# 5. Clean recast of stage 0 after full finisher recovery
	await setup_bout(1.22)
	await tap("attack")
	await wait_frames(3)
	check(weapon.attacking and weapon.combo_index == 0, "fresh combo restarts cleanly at stage 0 after recovery")

	print("FIVE_HIT_FAILURES=%d" % failures)
	quit(failures)
