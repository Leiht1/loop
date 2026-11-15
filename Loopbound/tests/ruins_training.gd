extends SceneTree
## Run headless for checks, or use --write-movie and -- --demo for a live replay.

const FIELD := preload("res://scenes/training/ruins_training_field.tscn")
const GUARD := preload("res://scripts/enemies/ruins_guard.gd")
var arena: Node3D
var player: CharacterBody3D
var guard: CharacterBody3D
var combat: Node
var failures := 0
var stages: Array[int] = []
var last_attack := Vector2i.ZERO

func _initialize() -> void:
	call_deferred("run")

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)

func check(value: bool, title: String) -> void:
	print(("PASS " if value else "FAIL ") + title)
	failures += int(not value)

func open_arena() -> void:
	change_scene_to_packed(FIELD)
	await scene_changed
	arena = current_scene
	player = arena.player
	guard = arena.guard
	combat = player.get_node("Combat")
	stages.clear()
	last_attack = Vector2i.ZERO
	combat.weapon.target_hit.connect(func(target: Node3D, _point: Vector3):
		if target == guard and not combat.dash_slash.active and not combat.spin_slash.active:
			stages.append(combat.weapon.combo_index))
	guard.attack_resolved.connect(func(landed: bool, dodged: bool):
		last_attack = Vector2i(int(landed), int(dodged)))
	await frames(12)

func wait_attack() -> bool:
	for frame in 320:
		if guard.state == GUARD.State.ATTACK and guard.strike_pending:
			return true
		await frames(1)
	return false

func combo() -> void:
	await tap("attack")
	await frames(18)
	await tap("attack")
	await frames(17)
	await tap("attack")
	await frames(104)

func place_for_skill(distance: float, shift := 0.0) -> void:
	player.position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.visual.rotation.y = 0.0
	player.reset_physics_interpolation()
	guard.position = Vector3(shift, 0, -distance)
	guard.reset_physics_interpolation()
	guard.cooldown = 5.0
	await frames(5)

func run() -> void:
	if "--demo" in OS.get_cmdline_user_args():
		await demo()
		quit(failures)
		return
	await open_arena()
	check(player.is_on_floor() and guard.is_on_floor() and guard.state == GUARD.State.IDLE, "spawn grounded; guard waits outside detection")
	var start := player.position
	Input.action_press("move_forward")
	await frames(32)
	check(player.position.z < start.z - 0.6 and player.animation_driver.state == "walk", "walk through the courtyard")
	Input.action_press("sprint")
	await frames(22)
	check(player.animation_driver.state == "run" and player.velocity.z < -3.4, "sprint preserves existing locomotion")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	check(guard.engaged and guard.position.z > -5.0, "guard detects and pursues")
	check(await wait_attack(), "guard starts its melee telegraph")
	await frames(40)
	check(arena.player_health == 80 and last_attack == Vector2i(1,0), "unguarded swing lands once")
	check(await wait_attack(), "guard attacks again after recovery")
	await frames(24)
	Input.action_press("move_backward")
	await tap("dodge")
	Input.action_release("move_backward")
	check(player.dodging, "roll begins during windup")
	await frames(52)
	check(arena.player_health == 80 and last_attack == Vector2i(0,1), "roll avoids the attack without losing health")
	check(player.is_on_floor(), "roll ends grounded")
	await open_arena()
	await place_for_skill(1.23)
	await combo()
	check(stages == [0,1,2] and guard.health == 145.0, "all three light strikes damage the same live guard: %s (%.0f HP)" % [str(stages), guard.health])
	var before: float = guard.health
	await place_for_skill(3.8)
	await tap("dash_slash")
	await frames(58)
	check(guard.health < before, "dash slash hits the guard")
	before = guard.health
	await place_for_skill(8.0, 0.26)
	await tap("energy_thrust")
	await frames(125)
	check(guard.health < before, "sword beam reaches the guard from 8 metres")
	before = guard.health
	await place_for_skill(1.25)
	await tap("spin_slash")
	await frames(315)
	check(guard.health < before, "spin slash hits the guard")
	if guard.health > 0:
		await place_for_skill(1.23)
		await combo()
	check(guard.state == GUARD.State.DEAD and guard.collision_layer == 0 and arena.round_over, "death removes target collision and completes the round")
	await frames(140)
	check(guard.clips.assigned_animation == GUARD.DEATH and not guard.clips.is_playing(), "death animation completes")
	var reset := InputEventKey.new()
	reset.physical_keycode = KEY_F5
	reset.pressed = true
	Input.parse_input_event(reset)
	await scene_changed
	await frames(12)
	var restarted: Node = current_scene
	check(restarted.guard.health == restarted.guard.max_health and restarted.player_health == 100, "F5 reloads a fresh fight")
	var fresh_player: CharacterBody3D = restarted.player
	Input.action_press("move_right")
	await frames(490)
	Input.action_release("move_right")
	check(fresh_player.is_on_floor() and fresh_player.position.x < 14.7, "perimeter keeps the player on the ground")
	await open_arena()
	await place_for_skill(1.3)
	guard.cooldown = 0.0
	await frames(480)
	check(arena.player_health == 0 and arena.round_over and guard.finished_round,
		"player defeat ends the encounter")
	quit(failures)

func capture(filename: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://../local_previews/ruins_training/" + filename)
	root.get_texture().get_image().save_png(path)

func demo() -> void:
	await open_arena()
	await frames(35)
	await capture("courtyard.png")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await frames(58)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	if not await wait_attack():
		check(false, "demo guard approaches")
		return
	await frames(39)
	await wait_attack()
	await frames(24)
	await capture("guard_windup.png")
	Input.action_press("move_backward")
	await tap("dodge")
	Input.action_release("move_backward")
	await frames(49)
	var before: float = guard.health
	await tap("energy_thrust")
	await frames(78)
	check(guard.health < before, "demo sword beam hits")
	before = guard.health
	await tap("dash_slash")
	await frames(60)
	check(guard.health < before, "demo dash slash hits")
	before = guard.health
	await tap("spin_slash")
	await frames(36)
	await capture("spin_slash.png")
	await frames(274)
	check(guard.health < before, "demo spin slash hits")
	await combo()
	await frames(80)
	if guard.health > 0:
		await tap("spin_slash")
		await frames(130)
	check(arena.player_health < 100 and arena.player_health > 0, "demo trades blows with the active guard")
	check(guard.state == GUARD.State.DEAD, "demo kills the active guard")
	await frames(100)




