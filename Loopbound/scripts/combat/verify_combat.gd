extends SceneTree
var failures := 0
func check(value: bool, message: String) -> void:
	print(("PASS " if value else "FAIL ") + message)
	if not value:
		failures += 1
func _initialize() -> void:
	call_deferred("run")
func frames(count: int) -> void:
	for frame in range(count):
		await physics_frame
func mouse_attack() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	var release := click.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)
func run() -> void:
	var arena: Node = load("res://scenes/test/combat_test_arena.tscn").instantiate()
	root.add_child(arena)
	await frames(10)
	var player: CharacterBody3D = arena.player
	var combat: Node = player.get_node("Combat")
	var weapon: Node3D = combat.weapon
	check(player.is_on_floor(), "spawn on floor")
	check(combat.skeleton.get_bone_count() == 71, "71 bone rig retained")
	check(InputMap.action_get_events("attack").size() == 2, "mouse and J mapped")
	combat.begin()
	var id: int = weapon.attack_id
	combat.begin()
	check(weapon.attack_id == id and combat.buffered_attack, "early press queues one swing")
	await frames(20)
	check(weapon.active, "active window opens")
	combat.finish()
	check(not weapon.active and not weapon.attacking, "cancel disables damage immediately")
	await frames(10)
	var dummy: Node3D = arena.get_node("TrainingDummy")
	# Position the target at an actual blade sample to exercise the shared query.
	combat.begin()
	await frames(17)
	dummy.global_position = weapon.to_global(Vector3(0,0.55,0)) - Vector3(0,0.85,0)
	await frames(2)
	check(dummy.health == 75, "blade deals one hit")
	await frames(5)
	check(dummy.health == 75, "same swing deduplicates target")
	await frames(50)
	check(not weapon.active and not weapon.attacking, "recovery closes hit window")
	check(weapon.attack_id == id + 1, "cancel clears buffer and one press plays one swing")
	dummy.position = Vector3(-5, 0, -3)

	mouse_attack()
	await frames(8)
	check(weapon.attacking and weapon.combo_index == 0, "left click starts stage one")
	mouse_attack()
	await frames(3)
	mouse_attack()
	await frames(37)
	check(not weapon.attacking and weapon.combo_index == 1, "extra clicks before stage two do not queue stage three")
	await frames(22)

	mouse_attack()
	await frames(24)
	check(weapon.attacking and weapon.combo_index == 0, "late input after timeout restarts stage one")
	mouse_attack()
	await frames(14)
	check(weapon.combo_index == 1 and weapon.active, "late stage one input connects into stage two")
	mouse_attack()
	await frames(43)
	check(weapon.combo_index == 2 and weapon.active, "third press connects into the third hit window")
	await frames(55)
	check(not weapon.attacking and not weapon.active, "third swing recovers")
	mouse_attack()
	await frames(35)
	check(not weapon.attacking and combat.combo_grace_remaining > 0.0, "first recovery leaves a late-input window")
	mouse_attack()
	await frames(5)
	check(weapon.combo_index == 1 and weapon.active, "late second press resumes at stage two hit window")
	await frames(25)
	mouse_attack()
	await frames(34)
	check(weapon.combo_index == 2 and weapon.active, "late third press resumes at stage three hit window")
	combat.finish()

	mouse_attack()
	await frames(50)
	mouse_attack()
	await frames(3)
	check(weapon.attacking and weapon.combo_index == 0, "expired late-input window restarts stage one")
	mouse_attack()
	await frames(13)
	Input.action_press("move_left")
	Input.action_press("dodge")
	await frames(2)
	Input.action_release("dodge")
	Input.action_release("move_left")
	check(player.dodging and not weapon.attacking and not combat.buffered_attack, "dodge cancels damage and clears the old input")
	mouse_attack()
	await frames(26)
	check(player.dodging and not combat.buffered_dodge_attack, "early dodge press does not linger")
	mouse_attack()
	await frames(25)
	check(not player.dodging and weapon.attacking and weapon.combo_index == 1, "first dodge resumes at stage two")
	check((-player.visual.global_basis.z).dot(-player.camera_rig.global_basis.z) > 0.999,
		"side dodge into light attack uses camera facing")
	await frames(8)
	Input.action_press("dodge")
	await frames(2)
	Input.action_release("dodge")
	check(player.dodging and not weapon.attacking, "stage two cancels into a second dodge")
	await frames(35)
	mouse_attack()
	await frames(15)
	check(not player.dodging and weapon.attacking and weapon.combo_index == 2, "second dodge resumes at stage three")
	combat.finish()
	for direction in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		player.velocity = Vector3.ZERO
		player.visual.rotation.y = 0.0
		var origin: Vector3 = player.position
		player.start_dodge(direction)
		await frames(3)
		var tree: AnimationTree = player.animation_driver.animation_tree
		var facing: Vector3 = -player.visual.global_basis.z
		if direction == Vector3.BACK or direction == Vector3.FORWARD:
			check(tree.get("parameters/evasion/active") and facing.dot(Vector3.FORWARD) > 0.999,
				"forward/back glide-dodge keeps facing forward")
		else:
			check(tree.get("parameters/evasion/active") and facing.dot(direction) > 0.45 and facing.dot(Vector3.FORWARD) > 0.70,
				"side glide-dodge angles gracefully into the evade")
		var initial_yaw: float = player.visual.rotation.y
		var previous_yaw := initial_yaw
		var max_turn := 0.0
		var turned_while_rising := false
		for frame in 49:
			await frames(1)
			var yaw: float = player.visual.rotation.y
			max_turn = maxf(max_turn, absf(angle_difference(previous_yaw, yaw)))
			turned_while_rising = turned_while_rising or (player.dodging and absf(angle_difference(initial_yaw, yaw)) > 0.2)
			previous_yaw = yaw
		if direction == Vector3.LEFT or direction == Vector3.RIGHT:
			check(turned_while_rising and max_turn < 0.32, "side dodge turns progressively back before recovery ends")
		check(not player.dodging, "directional dodge completes")
		check(absf(angle_difference(player.visual.rotation.y, player.camera_rig.rotation.y)) < 0.001,
			"dodge restores camera facing after the glide")
		var travel: Vector3 = player.position - origin
		travel.y = 0.0
		check(travel.is_equal_approx(direction * player.dodge_distance), "dodge travels the directional dodge distance")
	Input.action_press("move_forward")
	var start := player.position
	await frames(30)
	Input.action_release("move_forward")
	check(player.position.distance_to(start) > 0.5, "movement restored")
	print("COMBAT_FAILURES=", failures)
	quit(1 if failures else 0)
