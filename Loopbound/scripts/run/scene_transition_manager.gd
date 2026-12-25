extends Node

## Loopbound 全局统一水墨过场管理器（Autoload: SceneTransitionManager）
## - 常驻顶层 CanvasLayer (layer = 100)，跨场景绝不销毁重建，彻底根治黑屏卡死与灰屏闪切
## - 严格使用成品 PNG 贴图：古铜云纹底槽 + 水墨淡金填充流光 + 国风水墨闪避冲刺小人 + 水墨残影
## - 全程真实时间驱动（ignore_time_scale = true / Time.get_ticks_usec()），切换完成后多等 3 帧渲染预热再淡出

const TEX_BAR_BG_PATH: String = "res://assets/ui/loading/loading_bar_bg.png"
const TEX_BAR_FILL_PATH: String = "res://assets/ui/loading/loading_bar_fill.png"
const TEX_RUNNER_PATH: String = "res://assets/ui/loading/loading_dash_runner.png"
const TEX_VIGNETTE_PATH: String = "res://assets/ui/enchant/overlay/bg_ink_vignette.png"
const FONT_TITLE_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"

const FADE_IN_DURATION: float = 0.30
const FADE_OUT_DURATION: float = 0.50
const SCENE_MIN_SHOW_SEC: float = 1.00
const IN_PLACE_DURATION_SEC: float = 0.85
const RUNNER_FINISH_HOLD_SEC: float = 0.10
const RUNNER_DISSIPATE_SEC: float = 0.22
const WARMUP_RENDER_FRAMES: int = 3

const BAR_WIDTH: float = 300.0
const BAR_HEIGHT: float = 18.0
const TRACK_LEFT_PAD: float = 0.0
const TRACK_RIGHT_PAD: float = 0.0
const TRACK_TOP_PAD: float = 0.0
const TRACK_BOTTOM_PAD: float = 0.0
const RUNNER_SIZE: Vector2 = Vector2(48.0, 43.0)
const AFTERIMAGE_STEP_PX: float = 16.0

var _layer: CanvasLayer = null
var _root: Control = null
var _bg_rect: ColorRect = null
var _vignette_rect: TextureRect = null
var _widget_root: Control = null
var _subtitle_label: Label = null
var _bar_bg_rect: TextureRect = null
var _fill_clip: Control = null
var _fill_rect: TextureRect = null
var _afterimage_layer: Control = null
var _runner_rect: TextureRect = null

var _tex_bar_bg: Texture2D = null
var _tex_bar_fill: Texture2D = null
var _tex_runner: Texture2D = null
var _tex_vignette: Texture2D = null
var _font_title: Font = null

var _is_transitioning: bool = false
var _display_progress: float = 0.0
var _runner_anim_time: float = 0.0
var _last_afterimage_x: float = -9999.0
var _track_width: float = BAR_WIDTH - TRACK_LEFT_PAD - TRACK_RIGHT_PAD


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_textures()
	_build_ui()


func is_transitioning() -> bool:
	return _is_transitioning


func _load_textures() -> void:
	_tex_bar_bg = _load_tex_safe(TEX_BAR_BG_PATH)
	_tex_bar_fill = _load_tex_safe(TEX_BAR_FILL_PATH)
	_tex_runner = _load_tex_safe(TEX_RUNNER_PATH)
	_tex_vignette = _load_tex_safe(TEX_VIGNETTE_PATH)
	if ResourceLoader.exists(FONT_TITLE_PATH):
		_font_title = load(FONT_TITLE_PATH) as Font


static func _load_tex_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var res: Resource = load(res_path)
		if res is Texture2D:
			return res as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.new()
		if img.load(abs_path) == OK:
			return ImageTexture.create_from_image(img)
	return null


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "SceneTransitionLayer"
	_layer.layer = 100
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)

	_root = Control.new()
	_root.name = "TransitionRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_root)

	# 底层深墨幕布
	_bg_rect = ColorRect.new()
	_bg_rect.name = "InkBackdrop"
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.color = Color(0.035, 0.043, 0.055, 1.0) # #090B0E
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bg_rect)

	# 叠层水墨暗角
	_vignette_rect = TextureRect.new()
	_vignette_rect.name = "InkVignette"
	_vignette_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.texture = _tex_vignette
	_vignette_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette_rect.modulate = Color(1.0, 1.0, 1.0, 0.92)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_vignette_rect)

	# 右下角极简进度流光与小人容器（无文字、贴近右下角）
	_widget_root = Control.new()
	_widget_root.name = "LoadingBarWidget"
	_widget_root.anchor_left = 1.0
	_widget_root.anchor_top = 1.0
	_widget_root.anchor_right = 1.0
	_widget_root.anchor_bottom = 1.0
	_widget_root.offset_left = -(BAR_WIDTH + 36.0)
	_widget_root.offset_right = -36.0
	_widget_root.offset_top = -(BAR_HEIGHT + 24.0)
	_widget_root.offset_bottom = -24.0
	_widget_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_widget_root)

	# 极简无底框水墨淡金填充流光（宽度按进度展开不拉伸贴图）
	var track_h: float = BAR_HEIGHT - TRACK_TOP_PAD - TRACK_BOTTOM_PAD
	_fill_clip = Control.new()
	_fill_clip.name = "FillClip"
	_fill_clip.clip_contents = true
	_fill_clip.position = Vector2(TRACK_LEFT_PAD, TRACK_TOP_PAD)
	_fill_clip.size = Vector2(0.0, track_h)
	_fill_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_widget_root.add_child(_fill_clip)

	_fill_rect = TextureRect.new()
	_fill_rect.name = "BarFill"
	_fill_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fill_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_fill_rect.position = Vector2.ZERO
	_fill_rect.size = Vector2(_track_width, track_h)
	_fill_rect.texture = _tex_bar_fill
	_fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_clip.add_child(_fill_rect)

	# 水墨残影承载层（位于小人下方，不遮挡小人主体）
	_afterimage_layer = Control.new()
	_afterimage_layer.name = "AfterimageLayer"
	_afterimage_layer.position = Vector2.ZERO
	_afterimage_layer.size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	_afterimage_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_widget_root.add_child(_afterimage_layer)

	# 国风水墨闪避冲刺小人（脚尖轻点进度条上沿，先设 expand_mode 再设 size 确保严格缩放）
	_runner_rect = TextureRect.new()
	_runner_rect.name = "DashRunner"
	_runner_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_runner_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_runner_rect.texture = _tex_runner
	_runner_rect.size = RUNNER_SIZE
	_runner_rect.pivot_offset = Vector2(RUNNER_SIZE.x * 0.5, RUNNER_SIZE.y * 0.85)
	_runner_rect.modulate = Color(1.12, 1.10, 1.06, 1.0)
	_runner_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_widget_root.add_child(_runner_rect)


func _sanitize_before_transition() -> void:
	Engine.time_scale = 1.0
	CombatSFX.reset_parry_audio_vacuum()
	var st: SceneTree = get_tree()
	if st == null:
		return
	for combat_node: Node in st.get_nodes_in_group("player_combat"):
		if is_instance_valid(combat_node):
			if combat_node.has_method("force_reset_parry_systems"):
				combat_node.call("force_reset_parry_systems", true)
			if combat_node.has_method("set_ui_input_blocked"):
				combat_node.call("set_ui_input_blocked", true)
	var cur: Node = st.current_scene
	if is_instance_valid(cur):
		var player_node: Node = cur.find_child("Player", true, false)
		if is_instance_valid(player_node) and "ui_input_blocked" in player_node:
			player_node.set("ui_input_blocked", true)


func _set_current_scene_input_blocked(blocked: bool) -> void:
	var st: SceneTree = get_tree()
	if st == null:
		return
	for combat_node: Node in st.get_nodes_in_group("player_combat"):
		if is_instance_valid(combat_node) and combat_node.has_method("set_ui_input_blocked"):
			combat_node.call("set_ui_input_blocked", blocked)
	var cur: Node = st.current_scene
	if is_instance_valid(cur):
		var player_node: Node = cur.find_child("Player", true, false)
		if is_instance_valid(player_node) and "ui_input_blocked" in player_node:
			player_node.set("ui_input_blocked", blocked)


func _clear_afterimages() -> void:
	if _afterimage_layer == null:
		return
	for child: Node in _afterimage_layer.get_children():
		if is_instance_valid(child):
			child.queue_free()


func _reset_visual_for_start(_subtitle: String) -> void:
	_clear_afterimages()
	_display_progress = 0.0
	_runner_anim_time = 0.0
	_last_afterimage_x = -9999.0
	_root.visible = true
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_runner_rect.visible = true
	_runner_rect.modulate = Color(1.12, 1.10, 1.06, 1.0)
	_runner_rect.scale = Vector2.ONE
	_runner_rect.rotation = 0.0
	_apply_progress_visual(0.0, false)


func _get_runner_base_pos(progress: float) -> Vector2:
	var tip_x: float = TRACK_LEFT_PAD + _track_width * clampf(progress, 0.0, 1.0)
	# 脚尖轻点流光上沿，笔直水平推进
	var rx: float = tip_x - RUNNER_SIZE.x * 0.60
	var ry: float = -RUNNER_SIZE.y + 4.0
	return Vector2(rx, ry)


func _apply_progress_visual(progress: float, allow_afterimage: bool) -> void:
	var p: float = clampf(progress, 0.0, 1.0)
	_fill_clip.size.x = _track_width * p
	_runner_rect.position = _get_runner_base_pos(p)
	_runner_rect.rotation = 0.0

	if allow_afterimage and p > 0.03 and p < 0.985:
		if _last_afterimage_x < -1000.0:
			_last_afterimage_x = _runner_rect.position.x
		elif _runner_rect.position.x - _last_afterimage_x >= AFTERIMAGE_STEP_PX:
			_last_afterimage_x = _runner_rect.position.x
			_spawn_runner_afterimage(_runner_rect.position, 0.0)


func _spawn_runner_afterimage(pos: Vector2, rot_rad: float) -> void:
	if _afterimage_layer == null or _tex_runner == null:
		return
	var ghost := TextureRect.new()
	ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ghost.texture = _tex_runner
	ghost.size = RUNNER_SIZE
	ghost.pivot_offset = _runner_rect.pivot_offset
	ghost.position = pos
	ghost.rotation = rot_rad
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.modulate = Color(0.74, 0.80, 0.86, 0.44)
	_afterimage_layer.add_child(ghost)

	var tw: Tween = ghost.create_tween().set_parallel(true)
	tw.set_ignore_time_scale(true)
	tw.tween_property(ghost, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ghost, "position:x", pos.x - 10.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(ghost.queue_free)


func _tween_root_alpha(target_alpha: float, duration: float, ease_type: Tween.EaseType) -> void:
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(_root, "modulate:a", target_alpha, maxf(duration, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(ease_type)
	await tw.finished


func _play_runner_finish_dissipate() -> void:
	_apply_progress_visual(1.0, false)
	var st: SceneTree = get_tree()
	if st != null:
		await st.create_timer(RUNNER_FINISH_HOLD_SEC, false, false, true).timeout
	var end_pos: Vector2 = _runner_rect.position + Vector2(18.0, -9.0)
	var tw: Tween = create_tween().set_parallel(true)
	tw.set_ignore_time_scale(true)
	tw.tween_property(_runner_rect, "position", end_pos, RUNNER_DISSIPATE_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_runner_rect, "scale", Vector2(1.16, 1.16), RUNNER_DISSIPATE_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_runner_rect, "modulate:a", 0.0, RUNNER_DISSIPATE_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished


func _wait_render_warmup_frames(count: int = WARMUP_RENDER_FRAMES) -> void:
	var st: SceneTree = get_tree()
	if st == null:
		return
	for _i in range(maxi(count, 1)):
		await st.process_frame


## 跨场景异步加载过场（ResourceLoader 后台线程加载 + 平滑进度追赶 + 3 帧预热 + 淡入新场景）
func transition_to_scene(target_scene_path: String, subtitle: String = "", on_scene_ready: Callable = Callable()) -> void:
	if _is_transitioning or target_scene_path.is_empty():
		return
	var st: SceneTree = get_tree()
	if st == null:
		return
	_is_transitioning = true
	_sanitize_before_transition()
	_reset_visual_for_start(subtitle)

	# 1. 深墨幕布淡入盖住当前画面
	await _tween_root_alpha(1.0, FADE_IN_DURATION, Tween.EASE_IN)

	# 2. 发起后台线程异步加载
	var req_err: Error = ResourceLoader.load_threaded_request(target_scene_path, "PackedScene")
	var packed_scene: PackedScene = null
	var progress_arr: Array = []
	var start_usec: int = Time.get_ticks_usec()
	var prev_usec: int = start_usec
	var load_done: bool = false

	if req_err != OK:
		# 回退同步加载（确保永不卡死）
		packed_scene = load(target_scene_path) as PackedScene
		load_done = true

	while true:
		await st.process_frame
		var now_usec: int = Time.get_ticks_usec()
		var real_dt: float = clampf(float(now_usec - prev_usec) * 0.000001, 0.0, 0.05)
		prev_usec = now_usec
		var elapsed_real: float = float(now_usec - start_usec) * 0.000001
		_runner_anim_time += real_dt

		var real_load_p: float = 1.0
		if not load_done:
			var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(target_scene_path, progress_arr)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				packed_scene = ResourceLoader.load_threaded_get(target_scene_path) as PackedScene
				load_done = true
				real_load_p = 1.0
			elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				packed_scene = load(target_scene_path) as PackedScene
				load_done = true
				real_load_p = 1.0
			else:
				real_load_p = float(progress_arr[0]) if not progress_arr.is_empty() else 0.0

		# 结合最小保底时长（1.0s）平滑追赶，防止 SSD 秒读一闪而过
		var time_cap: float = clampf(elapsed_real / SCENE_MIN_SHOW_SEC, 0.0, 1.0)
		var target_p: float = minf(real_load_p, time_cap)
		if load_done and elapsed_real >= SCENE_MIN_SHOW_SEC:
			target_p = 1.0
		_display_progress = move_toward(_display_progress, target_p, real_dt * 1.65)
		_apply_progress_visual(_display_progress, true)

		if load_done and _display_progress >= 0.999 and elapsed_real >= SCENE_MIN_SHOW_SEC:
			break

	# 3. 后台资源已就绪且进度跑满 -> 切换场景树，并在幕布后等待新场景初始化 + 3 帧渲染预热
	if packed_scene != null:
		st.change_scene_to_packed(packed_scene)
	else:
		st.change_scene_to_file(target_scene_path)
	await st.process_frame
	_set_current_scene_input_blocked(true)
	if on_scene_ready.is_valid():
		on_scene_ready.call()
	await _wait_render_warmup_frames(WARMUP_RENDER_FRAMES)

	# 4. 小人终点化墨消散 -> 幕布平滑淡出 -> 淡出尾声归还控制权（单 Tween 顺序编排，杜绝 await 竞态挂起）
	await _play_runner_finish_dissipate()
	var tw_out: Tween = create_tween()
	tw_out.set_ignore_time_scale(true)
	tw_out.tween_property(_root, "modulate:a", 0.28, FADE_OUT_DURATION * 0.72).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw_out.tween_callback(_set_current_scene_input_blocked.bind(false))
	tw_out.tween_property(_root, "modulate:a", 0.0, FADE_OUT_DURATION * 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw_out.finished

	_clear_afterimages()
	_root.visible = false
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_transitioning = false


## 同场景切层过场（秘境 1->5 关 / 局终重开第 1 关，共享完全一致的水墨幕布与闪避小人演出）
func transition_in_place(subtitle: String, on_covered: Callable, on_finished: Callable = Callable()) -> void:
	if _is_transitioning:
		return
	var st: SceneTree = get_tree()
	if st == null:
		return
	_is_transitioning = true
	_sanitize_before_transition()
	_reset_visual_for_start(subtitle)

	# 1. 深墨幕布淡入盖住画面
	await _tween_root_alpha(1.0, FADE_IN_DURATION, Tween.EASE_IN)

	# 2. 遮罩期间快节奏冲刺跑满，在中段安全执行切层逻辑（apply_stage_preset / 重置刷怪）
	var covered_called: bool = false
	var start_usec: int = Time.get_ticks_usec()
	var prev_usec: int = start_usec
	while true:
		await st.process_frame
		var now_usec: int = Time.get_ticks_usec()
		var real_dt: float = clampf(float(now_usec - prev_usec) * 0.000001, 0.0, 0.05)
		prev_usec = now_usec
		var elapsed_real: float = float(now_usec - start_usec) * 0.000001
		_runner_anim_time += real_dt

		var u: float = clampf(elapsed_real / IN_PLACE_DURATION_SEC, 0.0, 1.0)
		# 微加速曲线：起步利落、中段疾驰、终点收势
		_display_progress = smoothstep(0.0, 1.0, u)
		_apply_progress_visual(_display_progress, true)

		if not covered_called and u >= 0.35:
			covered_called = true
			if on_covered.is_valid():
				on_covered.call()
			_set_current_scene_input_blocked(true)

		if u >= 1.0:
			break

	if not covered_called and on_covered.is_valid():
		on_covered.call()
		_set_current_scene_input_blocked(true)

	# 3. 切层完成后等待 3 帧渲染预热，再小人化墨消散 + 幕布淡出（单 Tween 顺序编排）
	await _wait_render_warmup_frames(WARMUP_RENDER_FRAMES)
	await _play_runner_finish_dissipate()
	var tw_out: Tween = create_tween()
	tw_out.set_ignore_time_scale(true)
	tw_out.tween_property(_root, "modulate:a", 0.28, FADE_OUT_DURATION * 0.72).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw_out.tween_callback(_set_current_scene_input_blocked.bind(false))
	tw_out.tween_property(_root, "modulate:a", 0.0, FADE_OUT_DURATION * 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw_out.finished

	_clear_afterimages()
	_root.visible = false
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_transitioning = false
	if on_finished.is_valid():
		on_finished.call()


## 仅供静态复核截图脚本使用：直接展示指定进度的过场画面与残影
func debug_preview_progress(progress: float, subtitle: String = "前往 · 秘境") -> void:
	_reset_visual_for_start(subtitle)
	_root.modulate.a = 1.0
	var p: float = clampf(progress, 0.0, 1.0)
	_display_progress = p
	_runner_anim_time = 1.15
	_apply_progress_visual(p, false)
	# 构造 3 枚阶梯式水墨残影，真实还原冲刺拖尾
	var base_pos: Vector2 = _runner_rect.position
	var rot_rad: float = _runner_rect.rotation
	for i in range(1, 4):
		var ghost := TextureRect.new()
		ghost.texture = _tex_runner
		ghost.size = RUNNER_SIZE
		ghost.pivot_offset = _runner_rect.pivot_offset
		ghost.position = base_pos + Vector2(-float(i) * 24.0, -float(i) * 1.5)
		ghost.rotation = rot_rad
		ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ghost.modulate = Color(0.56, 0.64, 0.70, maxf(0.45 - float(i - 1) * 0.14, 0.12))
		_afterimage_layer.add_child(ghost)


func debug_hide_preview() -> void:
	_clear_afterimages()
	_root.visible = false
	_root.modulate.a = 0.0
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
