extends SceneTree

var failures := 0
var player: CharacterBody3D
var skill: Node
var combat: Node
var dummy: Node3D

func _initialize() -> void:
	call_deferred("run")

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func check(condition: bool, message: String) -> void:
	print(("PASS " if condition else "FAIL ") + message)
	failures += int(not condition)

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	var actions := {KEY_Q: "dash_slash", KEY_J: "attack", KEY_SPACE: "dodge"}
	var action: String = actions[key]
	assert(InputMap.event_is_action(event, action))
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)

func reset_at(point: Vector3) -> void:
	player.global_position = point
	player.reset_physics_interpolation()
	player.velocity = Vector3.ZERO
	await frames(6)

func run() -> void:
	var arena: Node = load("res://scenes/test/combat_test_arena.tscn").instantiate()
	root.add_child(arena)
	player = arena.player
	combat = player.get_node("Combat")
	skill = combat.dash_slash
	dummy = arena.get_node("TrainingDummy")
	await reset_at(Vector3(-5, 0, 0.8))
	var events: Array[String] = []
	var hit_times: Array[float] = []
	skill.started.connect(func(_id, _frame, _origin, _direction): events.append("start"))
	skill.hit.connect(func(_id, _frame, time, _target, _point):
		events.append("hit")
		hit_times.append(time))
	skill.ended.connect(func(_id, _frame, _elapsed): events.append("end"))
	await press(KEY_Q)
	check(skill.active, "Q casts from idle")
	await frames(10)
	check(dummy.health == 100, "windup does not hit")
	await press(KEY_Q)
	var palm_stayed_down := true
	for i in 43:
		await frames(1)
		if skill.elapsed >= 0.15 and skill.elapsed <= 0.54:
			var skeleton: Skeleton3D = combat.skeleton
			var hand := skeleton.get_bone_global_pose(skeleton.find_bone("R_Hand"))
			# The finger curl points toward the negative X side of this rig's hand.
			palm_stayed_down = palm_stayed_down and (-hand.basis.x).normalized().dot(Vector3.DOWN) > 0.85
		if "--probe" in OS.get_cmdline_user_args():
			print("%.3f body %s blade %s" % [skill.elapsed, player.position,
				combat.weapon.to_global(Vector3(0, 0.58, 0))])
	check(palm_stayed_down, "right palm faces down through dash and swing")
	check(not skill.active and skill.cast_id == 1, "active cast rejects repeat and recovers")
	check(is_equal_approx(dummy.health, 55.0), "training dummy takes exactly 45 damage")
	check(events == ["start", "hit", "end"], "one timed hit between start and end")
	check(hit_times.size() == 1 and hit_times[0] > skill.TRAVEL_END, "blade connects after forward travel has ended")
	await press(KEY_Q)
	check(skill.active and skill.cast_id == 2, "Q recasts immediately after recovery")
	await frames(52)
	await press(KEY_J)
	check(combat.weapon.attacking and combat.weapon.combo_index == 0, "skill to combo stage one")
	await frames(30)

	await reset_at(Vector3(4, 0, 4))
	Input.action_press("move_forward")
	await frames(20)
	check(player.animation_driver.state == "walk", "walking before cast")
	var origin: Array[Vector3] = []
	skill.started.connect(func(_id, _frame, point, _direction): origin.append(point), CONNECT_ONE_SHOT)
	await press(KEY_Q)
	Input.action_release("move_forward")
	await frames(52)
	check(absf(player.position.distance_to(origin[0]) - skill.distance) < 0.03, "walk cast travels configured distance")
	await press(KEY_SPACE)
	check(player.dodging, "skill to dodge")
	await frames(52)

	await reset_at(Vector3(4, 0, 4))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await frames(24)
	check(player.animation_driver.state == "run", "running before cast")
	await press(KEY_Q)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	check(skill.active, "run to skill")
	await frames(51)

	arena.block("DashTestWall", Vector3(3, 2, 0.2), Vector3(4, 1, 2.5), Color.GRAY)
	await reset_at(Vector3(4, 0, 4))
	await press(KEY_J)
	await frames(9)
	await press(KEY_Q)
	check(not skill.active and combat.buffered_skill == skill, "light attack buffers the skill during startup")
	await frames(15)
	check(skill.active, "buffered skill starts after the light attack hit window")
	await frames(51)
	check(player.position.z > 2.94 and player.position.z < 3.05, "wall stops dash")

	await reset_at(Vector3(0, 0, 4))
	Input.action_press("move_right")
	await press(KEY_SPACE)
	Input.action_release("move_right")
	await frames(28)
	await press(KEY_Q)
	check(player.dodging and combat.buffered_skill == skill and not skill.active, "dodge buffers the skill during recovery")
	await frames(22)
	check(not player.dodging and skill.active, "dodge recovery starts the buffered skill")
	check(skill.direction.dot(-player.camera_rig.global_basis.z) > 0.999, "side dodge into skill uses camera facing")
	print("DASH_SLASH_FAILURES=", failures)
	quit(int(failures > 0))

