extends SceneTree

## 阶段 2.5：在真实 Godot Forward+ 窗口中加载 courtyard_hub.tscn，输出 5 张 1280x720 实机对比验收图

const SCENE_PATH: String = "res://scenes/courtyard/courtyard_hub.tscn"
const OUT_DIR: String = "D:/codex项目/3D/Loopbound/assets/environments/courtyard/scene_renders"


func _init() -> void:
	call_deferred("_run_capture")


func _run_capture() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Cannot load %s" % SCENE_PATH)
		quit(1)
		return

	var inst: Node3D = packed.instantiate() as Node3D
	root.add_child(inst)

	var fade: ColorRect = inst.get_node_or_null("CourtyardInteractUI/ColorRect") as ColorRect
	if fade != null:
		fade.visible = false

	for _i in range(20):
		await process_frame

	# 02：主角南侧出生点真实第三人称镜头
	await _save_frame("scene_02_player_third_person_final.jpg")

	var shot_cam := Camera3D.new()
	shot_cam.name = "CaptureCam"
	shot_cam.near = 0.1
	shot_cam.far = 320.0
	inst.add_child(shot_cam)
	shot_cam.current = true

	var shots: Array[Array] = [
		# 01 广角主视角朝北
		["scene_01_establishing_north_final.jpg", Vector3(-0.2, 2.65, 7.6), Vector3(0.2, 3.15, -11.0), 66.0],
		# 03 西侧武备区特写
		["scene_03_west_weapon_brazier_final.jpg", Vector3(-1.0, 2.05, 3.25), Vector3(-6.1, 1.25, -0.35), 54.0],
		# 04 东侧藏武碑、古松与东南演武场门外石阶特写
		["scene_04_east_stele_archway_final.jpg", Vector3(-0.8, 2.35, 3.1), Vector3(6.0, 2.25, -0.8), 60.0],
		# 05 北侧石阶、古石牌坊与后方云雾远山特写
		["scene_05_north_portal_cliff_final.jpg", Vector3(-1.8, 3.25, -1.6), Vector3(0.4, 4.15, -12.5), 56.0],
	]

	for s: Array in shots:
		var fname: String = String(s[0])
		var pos: Vector3 = s[1] as Vector3
		var target: Vector3 = s[2] as Vector3
		shot_cam.fov = float(s[3])
		shot_cam.look_at_from_position(pos, target, Vector3.UP)
		for _f in range(8):
			await process_frame
		await _save_frame(fname)

	print("[CAPTURE] Stage 2.5: All 5 Forward+ renders saved to %s" % OUT_DIR)
	quit(0)


func _save_frame(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var full_path: String = OUT_DIR + "/" + filename
	var err: Error = img.save_jpg(full_path, 0.92) if filename.ends_with(".jpg") else img.save_png(full_path)
	if err == OK:
		print("[CAPTURE] Saved %s (%dx%d)" % [full_path, img.get_width(), img.get_height()])
	else:
		push_error("Failed to save %s: %d" % [full_path, err])
