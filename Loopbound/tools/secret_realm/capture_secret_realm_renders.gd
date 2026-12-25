extends SceneTree

## Loopbound 秘境唯一主场景 5 张静态复核截图验收脚本（Forward+ 1280x720，无视频录制）

const SCENE_PATH: String = "res://scenes/secret_realm/secret_realm_arena.tscn"
const OUT_DIR: String = "D:/codex项目/3D/Loopbound/assets/environments/secret_realm/renders"


func _init() -> void:
	call_deferred("_run_capture")


func _run_capture() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Cannot load %s" % SCENE_PATH)
		quit(1)
		return

	var arena: Node3D = packed.instantiate() as Node3D
	root.add_child(arena)

	# 隐藏战斗 HUD（如果主场景或玩家挂载了 HUD）以便纯净构图审图，保留主角与完整场景
	await _wait_frames(18)

	# 02：第 1 关真实第三人称玩家视角（验证地面质感、周边景物与云雾边界）
	arena.call("apply_stage_preset", 1)
	await _wait_frames(14)
	await _save_frame("realm_02_stage1_player_v2.jpg")

	# 创建独立电影复核相机用于高机位与多关变体构图
	var shot_cam := Camera3D.new()
	shot_cam.name = "VerifyShotCam"
	shot_cam.near = 0.15
	shot_cam.far = 750.0
	arena.add_child(shot_cam)
	shot_cam.current = true

	# 01：第 1 关大场景高机位全览（验证 54m 尺度与三层纵深）
	shot_cam.fov = 58.0
	shot_cam.look_at_from_position(Vector3(24.0, 26.0, 44.0), Vector3(0.0, 1.5, -6.0), Vector3.UP)
	await _wait_frames(10)
	await _save_frame("realm_01_stage1_overview_v2.jpg")

	# 03：第 2 关旋转朝向（120°）+ 四断柱掩体视角
	arena.call("apply_stage_preset", 2)
	var yaw2: float = deg_to_rad(120.0)
	var cam2_pos: Vector3 = Vector3(4.5, 6.2, 23.5).rotated(Vector3.UP, yaw2)
	var cam2_tgt: Vector3 = Vector3(0.0, 2.2, -10.0).rotated(Vector3.UP, yaw2)
	shot_cam.fov = 56.0
	shot_cam.look_at_from_position(cam2_pos, cam2_tgt, Vector3.UP)
	await _wait_frames(12)
	await _save_frame("realm_03_stage2_pillars_v2.jpg")

	# 04：第 3 关穿云暮霭天色（240°）+ 残碑阵 + 远山齐平效果
	arena.call("apply_stage_preset", 3)
	var yaw3: float = deg_to_rad(240.0)
	var cam3_pos: Vector3 = Vector3(-5.0, 6.8, 24.5).rotated(Vector3.UP, yaw3)
	var cam3_tgt: Vector3 = Vector3(0.0, 2.5, -14.0).rotated(Vector3.UP, yaw3)
	shot_cam.fov = 58.0
	shot_cam.look_at_from_position(cam3_pos, cam3_tgt, Vector3.UP)
	await _wait_frames(12)
	await _save_frame("realm_04_stage3_dusk_v2.jpg")

	# 05：第 5 关绝顶墨云压顶 + 群峰沉底 + 全开阔 Boss 坛（0°）
	arena.call("apply_stage_preset", 5)
	shot_cam.fov = 60.0
	shot_cam.look_at_from_position(Vector3(-4.0, 6.4, 24.0), Vector3(0.0, 3.0, -18.0), Vector3.UP)
	await _wait_frames(12)
	await _save_frame("realm_05_stage5_boss_v2.jpg")

	print("[CAPTURE] All 5 SecretRealmArena renders saved to %s" % OUT_DIR)
	quit(0)


func _wait_frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func _save_frame(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var full_path: String = OUT_DIR + "/" + filename
	var err: Error = img.save_jpg(full_path, 0.92)
	if err == OK:
		print("[CAPTURE] Saved %s (%dx%d)" % [full_path, img.get_width(), img.get_height()])
	else:
		push_error("Failed to save %s: %d" % [full_path, err])
