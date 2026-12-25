extends SceneTree

## 物理碰撞双向爬梯实测脚本：验证南侧下山石阶（下→上回庭院）与北侧牌坊石阶（上→下回庭院）双向丝滑通行

const SCENE_PATH: String = "res://scenes/courtyard/courtyard_hub.tscn"


func _initialize() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var err: Error = change_scene_to_file(SCENE_PATH)
	if err != OK:
		push_error("Failed to load scene: %d" % int(err))
		quit(1)
		return

	await _wait_phys(10)
	var hub: Node3D = current_scene as Node3D
	var player: CharacterBody3D = hub.get("player") as CharacterBody3D
	if player == null:
		push_error("Player not found")
		quit(1)
		return
	player.set("ui_input_blocked", true)

	# 测试 1：从南侧入口 (z=7.5) 走下南侧石阶至止步墙，再走回中庭 (z<=7.0)
	player.global_position = Vector3(-0.25, 0.05, 7.5)
	player.velocity = Vector3.ZERO
	await _wait_phys(4)

	await _drive_player(player, Vector3(0.0, 0.0, 4.5), 90) # 向南下楼梯 1.5s
	var south_bottom: Vector3 = player.global_position
	print("SOUTH_DOWN_POS=%s" % str(south_bottom))

	await _drive_player(player, Vector3(0.0, 0.0, -4.5), 110) # 向北上楼梯回庭院 1.8s
	var south_return: Vector3 = player.global_position
	print("SOUTH_UP_RETURN_POS=%s" % str(south_return))

	# 测试 2：从北侧石阶底 (z=-3.5) 走上北牌坊高台 (y≈1.8, z<=-9.5)，再走回中庭 (z>=-4.0)
	player.global_position = Vector3(0.0, 0.05, -3.5)
	player.velocity = Vector3.ZERO
	await _wait_phys(4)

	await _drive_player(player, Vector3(0.0, 0.0, -4.5), 110) # 向北上楼梯
	var north_top: Vector3 = player.global_position
	print("NORTH_UP_POS=%s" % str(north_top))

	await _drive_player(player, Vector3(0.0, 0.0, 4.5), 110) # 向南下楼梯回庭院
	var north_return: Vector3 = player.global_position
	print("NORTH_DOWN_RETURN_POS=%s" % str(north_return))

	var ok_south_down: bool = south_bottom.z > 11.2 and south_bottom.y < -0.5 and south_bottom.y > -1.8
	var ok_south_up: bool = south_return.z < 7.5 and south_return.y > -0.15
	var ok_north_up: bool = north_top.z < -9.2 and north_top.y > 1.65
	var ok_north_down: bool = north_return.z > -4.5 and north_return.y < 0.25

	print("STAIRS_TEST: south_down=%s south_up=%s north_up=%s north_down=%s" % [
		str(ok_south_down), str(ok_south_up), str(ok_north_up), str(ok_north_down)
	])
	if not (ok_south_down and ok_south_up and ok_north_up and ok_north_down):
		push_error("Stairs collision physics test FAILED")
		quit(1)
		return
	print("VERIFY_STAIRS_PHYSICS=OK")
	quit(0)


func _drive_player(player: CharacterBody3D, horiz_vel: Vector3, frames: int) -> void:
	for _i: int in range(frames):
		player.velocity.x = horiz_vel.x
		player.velocity.z = horiz_vel.z
		player.velocity.y = minf(player.velocity.y, 0.0) - 9.8 * (1.0 / 60.0)
		player.move_and_slide()
		await physics_frame


func _wait_phys(frames: int) -> void:
	for _i: int in range(frames):
		await physics_frame
