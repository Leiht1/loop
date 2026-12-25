extends SceneTree

## 本轮庭院修复 4 张静态复核截图 + 兵器架交互自检脚本（严禁录制视频）

const SCENE_PATH: String = "res://scenes/courtyard/courtyard_hub.tscn"
const OUT_DIR: String = "D:/codex项目/3D/Loopbound/tools/captures"


func _initialize() -> void:
	call_deferred("_run_verify")


func _run_verify() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var err: Error = change_scene_to_file(SCENE_PATH)
	if err != OK:
		push_error("Failed to load %s: %d" % [SCENE_PATH, int(err)])
		quit(1)
		return

	await _wait_frames(22)
	var hub: Node3D = current_scene as Node3D
	if hub == null:
		push_error("Current scene is null")
		quit(1)
		return

	var fade_rect: ColorRect = hub.get_node_or_null("CourtyardInteractUI/ColorRect") as ColorRect
	if fade_rect != null:
		fade_rect.color.a = 0.0
		fade_rect.visible = false

	# 临时创建一个干净的取景相机用于 01/02/03 建筑与光照视角验收（保留 HUD 以与实机一致）
	var shot_cam: Camera3D = Camera3D.new()
	shot_cam.name = "VerifyShotCam"
	shot_cam.near = 0.1
	shot_cam.far = 340.0
	hub.add_child(shot_cam)
	shot_cam.current = true

	# 1. courtyard_fix_01_south_path.jpg：朝南背面视角（站在中庭偏北朝南俯视，核验东土坡/矮墙/南侧上山石阶/树石云雾与 360° 逆光平衡）
	shot_cam.fov = 66.0
	shot_cam.look_at_from_position(Vector3(0.4, 2.85, -4.6), Vector3(-0.1, 0.85, 13.5), Vector3.UP)
	await _wait_frames(12)
	await _save_shot("courtyard_fix_01_south_path.jpg")

	# 2. courtyard_fix_02_north_check.jpg：朝北正面视角（核验光照校准后正面观感、北牌坊、东土坡与青石板无黑坑）
	shot_cam.fov = 66.0
	shot_cam.look_at_from_position(Vector3(-0.2, 2.65, 7.6), Vector3(0.2, 3.15, -11.0), Vector3.UP)
	await _wait_frames(12)
	await _save_shot("courtyard_fix_02_north_check.jpg")

	# 3. courtyard_fix_03_south_stairs_closeup.jpg：走上南侧石阶入口近景（核验石阶质感、树石云雾遮挡自然度与空气墙边界）
	shot_cam.fov = 62.0
	shot_cam.look_at_from_position(Vector3(-0.55, 1.55, 7.35), Vector3(0.55, -0.75, 16.5), Vector3.UP)
	await _wait_frames(12)
	await _save_shot("courtyard_fix_03_south_stairs_closeup.jpg")

	# 4. courtyard_fix_04_weapon_select_ui.jpg：切回玩家在西侧兵器架前的视角，打开兵器架选武器界面
	var player: CharacterBody3D = hub.get("player") as CharacterBody3D
	if player != null:
		player.global_position = Vector3(-4.1, 0.06, 0.35)
		if player.get("visual") != null:
			(player.get("visual") as Node3D).rotation.y = deg_to_rad(78.0)
	shot_cam.fov = 62.0
	shot_cam.look_at_from_position(Vector3(-1.4, 2.05, 2.45), Vector3(-5.6, 1.25, 0.05), Vector3.UP)
	await _wait_frames(10)

	hub.call("open_weapon_select_overlay")
	await _wait_frames(24)
	await _save_shot("courtyard_fix_04_weapon_select_ui.jpg")

	# 验证按键 2 快选切换至唐横刀 (long_blade) 并自动关闭面板
	var key2 := InputEventKey.new()
	key2.pressed = true
	key2.physical_keycode = KEY_2
	key2.keycode = KEY_2
	Input.parse_input_event(key2)
	await _wait_frames(16)

	var combat: Node = hub.get("_combat") as Node
	var cur_wid: StringName = combat.call("get_current_weapon_id") if combat != null and combat.has_method("get_current_weapon_id") else &""
	var overlay: Node = hub.get("_weapon_overlay") as Node
	var still_open: bool = bool(overlay.call("is_open")) if overlay != null and overlay.has_method("is_open") else true
	print("VERIFY_WEAPON_SWITCH_KEY2_ID=%s OVERLAY_OPEN=%s" % [String(cur_wid), str(still_open)])

	if cur_wid != &"long_blade" or still_open:
		push_error("Weapon switch via KEY_2 failed: id=%s open=%s" % [String(cur_wid), str(still_open)])
		quit(1)
		return

	print("VERIFY_COURTYARD_FIX=OK")
	quit(0)


func _wait_frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var full_path: String = OUT_DIR + "/" + filename
	var err: Error = img.save_jpg(full_path, 0.92)
	if err == OK:
		print("[VERIFY] Saved %s (%dx%d)" % [full_path, img.get_width(), img.get_height()])
	else:
		push_error("Failed to save %s: %d" % [full_path, int(err)])
