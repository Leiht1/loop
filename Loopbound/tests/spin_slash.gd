extends SceneTree

var failures := 0
var player: CharacterBody3D
var combat: Node
var skill: Node
var arena: Node
var targets: Array[StaticBody3D]
var hits := {}
var last_hit := {}
var last_cast := 0


func _initialize() -> void:
	call_deferred("run")

func frames(count: int) -> void:
	for frame in count:
		await physics_frame

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)

func check(value: bool, message: String) -> void:
	print(("PASS " if value else "FAIL ") + message)
	failures += 0 if value else 1

func on_hit(id: int, _frame: int, elapsed: float, target: Node3D, _point: Vector3) -> void:
	if id != last_cast:
		last_cast = id
		last_hit.clear()
	check(skill.hit_progress(elapsed) - last_hit.get(target, -INF) >= skill.hit_interval - 0.001, "repeat hit respects rotation-scaled interval")
	last_hit[target] = skill.hit_progress(elapsed)
	hits[target] = hits.get(target, 0) + 1

	check(elapsed >= skill.HIT_WINDOW.x and elapsed <= skill.HIT_WINDOW.y, "hit inside animation window")
	check(target.stagger_remaining > 0.0, "target receives stagger")

func run() -> void:
	arena = load("res://scenes/test/combat_test_arena.tscn").instantiate()
	root.add_child(arena)
	player = arena.player
	combat = player.get_node("Combat")
	skill = combat.spin_slash
	skill.hit.connect(on_hit)
	targets = arena.add_spin_targets(Vector3.ZERO)
	for target in targets:
		target.max_health = 250.0
		target.health = target.max_health
	await frames(12)
	await tap("spin_slash")
	check(skill.active and skill.cast_id == 1, "idle input casts once")
	await tap("attack")
	await tap("dash_slash")
	await tap("spin_slash")
	check(skill.cast_id == 1, "active cast rejects repeat")
	check(skill.active and combat.dash_slash.cast_id == 0 and not combat.buffered_attack, "other attacks cannot interrupt spin")
	var tip_max := 0.0
	var min_height := INF
	var max_height := -INF
	var sweep := 0.0
	var previous_angle := INF
	for frame in 300:
		await frames(1)
		if skill.active and combat.weapon.active:
			var tip: Vector3 = combat.weapon.to_global(Vector3(0, 1.02, 0)) - player.global_position
			tip_max = maxf(tip_max, Vector2(tip.x, tip.z).length())
			min_height = minf(min_height, tip.y)
			max_height = maxf(max_height, tip.y)
			var angle := atan2(tip.z, tip.x)
			if is_finite(previous_angle):
				sweep += angle_difference(previous_angle, angle)
			previous_angle = angle
	print("BLADE reach=", tip_max, " height=", Vector2(min_height, max_height), " sweep_degrees=", rad_to_deg(sweep))
	check(absf(sweep) > TAU * 8.0 and absf(sweep) < TAU * 9.0, "blade completes 8.5 rotations during the damage window")
	check(min_height > 2.05 and max_height < 2.55, "blade stays at raised-guard height")
	for i in targets.size():
		var target := targets[i]
		print("TARGET ", i, " HP ", target.health, " COUNT ", hits.get(target, 0))
		check((hits.get(target, 0) >= 6 and target.health == 250.0 - hits[target] * 10.0) if i < 4 else (target.health == 250.0 and not hits.has(target)),
			"direction/range and dedup target %d" % i)
	check(not skill.active and not combat.weapon.attacking, "recovery releases combat")
	check(skill.cooldown_remaining == 0.0, "no cooldown after recovery")
	await tap("spin_slash")
	check(skill.cast_id == 2 and skill.active, "immediate recast after recovery")
	await frames(305)
	await tap("attack")
	check(combat.weapon.attacking and combat.weapon.attack_owner == null, "ordinary attack after spin")
	await frames(60)
	Input.action_press("move_backward")
	await frames(12)
	check(player.velocity.length() > 0.3, "movement resumes after recovery")
	await tap("spin_slash")
	Input.action_release("move_backward")
	check(skill.cast_id == 3 and skill.active, "moving input casts without cooldown")
	var before_move := player.global_position
	Input.action_press("move_backward")
	await frames(65)
	Input.action_release("move_backward")
	var travel := player.global_position - before_move
	check(travel.z > 0.75 and travel.z < 1.25 and absf(travel.x) < 0.03,
		"spin moves slowly in camera-relative direction")
	await tap("dodge")
	check(player.dodging and not skill.active and not combat.weapon.attacking, "dodge immediately closes spin and damage")
	await frames(60)
	check(not player.dodging and skill.effects.strength == 0.0 and not skill.effects.flying_grit.emitting and skill.effects.streaks.is_empty(),
		"dodge recovers and spin particles expire")
	if DisplayServer.get_name() != "headless":
		var camera: Node3D = player.camera_rig
		var mouse := InputEventMouseMotion.new()
		mouse.relative = Vector2(45.0, 25.0)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		await tap("spin_slash")
		var yaw := camera.rotation.y
		var pitch: float = camera.pitch.rotation.x
		camera._unhandled_input(mouse)
		check(not is_equal_approx(camera.rotation.y, yaw) and not is_equal_approx(camera.pitch.rotation.x, pitch),
			"mouse look stays active during spin")
		await frames(105)
		var expected: float = skill.cast_yaw + skill.burst_yaw(skill.elapsed)
		check(skill.active and absf(angle_difference(player.visual.rotation.y, expected)) < 0.001,
			"character follows the cast rotation independently of camera yaw")
	print("SPIN FAILURES ", failures)
	quit(1 if failures else 0)

