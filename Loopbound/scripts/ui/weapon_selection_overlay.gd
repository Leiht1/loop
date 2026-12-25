class_name WeaponSelectionOverlay
extends CanvasLayer

## 庭院兵器架选武器界面（墨底横排竖卡 + 3D 武器竖置展示）：
## - 严格复用 CombatSkillHUD 左下角同款深墨水晕染底板风格（LoopboundUIStyle）+ 古铜细线
## - 所有已注册兵器横向一排整齐排列，每张竖卡内嵌独立透明 SubViewport 将真实 3D 武器模型竖直居中展示
## - 支持鼠标左键点选、数字键 1/2/3/4（含小键盘 KP_1..4）快选；E / Esc / 右键 / 点击空白处平滑关闭

signal weapon_selected(weapon_data: WeaponData)
signal overlay_closed()

const UIStyle: GDScript = preload("res://assets/ui/theme/loopbound_ui_style.gd")
const CALLIGRAPHY_FONT_PATH: String = "res://assets/fonts/MaShanZheng-Regular.ttf"
const CARD_FRAME_TEX_PATH: String = "res://assets/ui/textures/weapon_select_card_frame.png"
const EQUIP_SFX_PATH: String = "res://assets/audio/sfx/ult_moon_sheathe.ogg"
const HOVER_SFX_PATH: String = "res://assets/audio/sfx/combat/sfx_hit_light.wav"

# 严格对齐 weapon_select_card_frame.png (480x667, 比例 0.720) 避免边框拉伸畸变
const CARD_SIZE: Vector2 = Vector2(268.0, 372.0)
const CARD_SEPARATION: int = 24
const MAX_HOTKEY_SLOTS: int = 4

static var _calligraphy_font_cache: Font = null

var _is_open: bool = false
var _combat: Node = null
var _weapons: Array[WeaponData] = []
var _equipped_weapon_id: StringName = &"straight_sword"
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED

var _root: Control = null
var _backdrop: ColorRect = null
var _vignette: TextureRect = null
var _center_vbox: VBoxContainer = null
var _title_wrap: Control = null
var _cards_row: HBoxContainer = null
var _hint_label: Label = null

var _card_entries: Array[Dictionary] = []
var _active_tweens: Array[Tween] = []
var _sfx_player: AudioStreamPlayer = null
var _hover_stream: AudioStream = null
var _equip_stream: AudioStream = null


func _ready() -> void:
	visible = false
	_load_sfx()
	_build_ui()


func is_open() -> bool:
	return _is_open


func open_for_combat(combat_node: Node) -> void:
	if _is_open:
		return
	_combat = combat_node
	_weapons = _collect_registered_weapons(combat_node)
	if _weapons.is_empty():
		return
	_equipped_weapon_id = _resolve_equipped_weapon_id(combat_node)
	_rebuild_cards()

	_is_open = true
	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	visible = true

	_play_open_animation()


func close_overlay(restore_mouse: bool = true) -> void:
	if not _is_open:
		return
	_is_open = false
	_kill_tweens()

	for entry: Dictionary in _card_entries:
		var vp: SubViewport = entry.get("viewport", null) as SubViewport
		if is_instance_valid(vp):
			vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

	var tw: Tween = create_tween().set_parallel(true)
	_active_tweens.append(tw)
	tw.tween_property(_root, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func() -> void:
		visible = false
		if restore_mouse:
			var skip_capture: bool = (
				"--no-mouse-capture" in OS.get_cmdline_user_args()
				or "--capture-renders" in OS.get_cmdline_user_args()
				or "--script" in OS.get_cmdline_args()
				or "-s" in OS.get_cmdline_args()
			)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if skip_capture else Input.MOUSE_MODE_CAPTURED
		overlay_closed.emit()
	)


func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if not kev.pressed or kev.echo:
			return
		var pk: Key = kev.physical_keycode
		if pk == KEY_ESCAPE or pk == KEY_E:
			get_viewport().set_input_as_handled()
			close_overlay(true)
			return
		var slot_idx: int = _keycode_to_slot_index(pk)
		if slot_idx >= 0:
			get_viewport().set_input_as_handled()
			if slot_idx < _weapons.size():
				_select_weapon_at(slot_idx)
			return
	elif event is InputEventMouseButton:
		var mev: InputEventMouseButton = event as InputEventMouseButton
		if mev.pressed and mev.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			close_overlay(true)
			return


func _keycode_to_slot_index(pk: Key) -> int:
	match pk:
		KEY_1, KEY_KP_1:
			return 0
		KEY_2, KEY_KP_2:
			return 1
		KEY_3, KEY_KP_3:
			return 2
		KEY_4, KEY_KP_4:
			return 3
		_:
			return -1


func _collect_registered_weapons(combat_node: Node) -> Array[WeaponData]:
	var result: Array[WeaponData] = []
	if is_instance_valid(combat_node):
		var raw_loadout: Variant = combat_node.get("weapon_loadout")
		if raw_loadout is Array:
			for item: Variant in raw_loadout as Array:
				if item is WeaponData:
					result.append(item as WeaponData)
	if result.is_empty():
		var fallback_paths: Array[String] = [
			"res://assets/weapons/straight_sword.tres",
			"res://assets/weapons/long_blade.tres",
			"res://assets/weapons/zanbato.tres",
		]
		for p: String in fallback_paths:
			if ResourceLoader.exists(p):
				var res: Resource = load(p)
				if res is WeaponData:
					result.append(res as WeaponData)
	return result


func _resolve_equipped_weapon_id(combat_node: Node) -> StringName:
	if is_instance_valid(combat_node) and combat_node.has_method("get_current_weapon_id"):
		return UIStyle.normalize_weapon_id(combat_node.get_current_weapon_id())
	return &"straight_sword"


func _load_sfx() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "WeaponSelectSFX"
	_sfx_player.bus = &"SFX" if AudioServer.get_bus_index("SFX") >= 0 else &"Master"
	add_child(_sfx_player)
	if ResourceLoader.exists(EQUIP_SFX_PATH):
		_equip_stream = load(EQUIP_SFX_PATH) as AudioStream
	if ResourceLoader.exists(HOVER_SFX_PATH):
		_hover_stream = load(HOVER_SFX_PATH) as AudioStream


func _play_sfx(stream: AudioStream, vol_db: float, pitch_scale: float) -> void:
	if stream == null or not is_instance_valid(_sfx_player):
		return
	_sfx_player.stream = stream
	_sfx_player.volume_db = vol_db
	_sfx_player.pitch_scale = pitch_scale
	_sfx_player.play()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "WeaponSelectionRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = UIStyle.get_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_on_backdrop_gui_input)
	add_child(_root)

	# 轻柔水墨暗幕（保留庭院背景层次感，点击空白处关闭）
	_backdrop = ColorRect.new()
	_backdrop.name = "InkDimBackdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.025, 0.032, 0.044, 0.56)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_backdrop)

	_vignette = TextureRect.new()
	_vignette.name = "InkVignette"
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.texture = UIStyle.get_enchant_ink_vignette_texture()
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.modulate = Color(1.0, 1.0, 1.0, 0.72)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_vignette)

	# 居中主布局：标题卷轴 + 横排竖卡 + 底部极简提示
	var center: CenterContainer = CenterContainer.new()
	center.name = "CenterStage"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	_center_vbox = VBoxContainer.new()
	_center_vbox.name = "MainColumn"
	_center_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_center_vbox.add_theme_constant_override("separation", 22)
	_center_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_center_vbox)

	# 顶部卷轴标题（复用项目 banner_scroll.png + 马善政书法体）
	var title_center: CenterContainer = CenterContainer.new()
	title_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_vbox.add_child(title_center)

	_title_wrap = Control.new()
	_title_wrap.custom_minimum_size = Vector2(310.0, 58.0)
	_title_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_center.add_child(_title_wrap)

	var title_bg: TextureRect = TextureRect.new()
	title_bg.texture = UIStyle.get_enchant_banner_scroll_texture()
	title_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_bg.stretch_mode = TextureRect.STRETCH_SCALE
	title_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_wrap.add_child(title_bg)

	var title_lbl: Label = UIStyle.make_label("择  兵", 28, UIStyle.COL_READY_GOLD, 2)
	var callig: Font = _get_calligraphy_font()
	if callig != null:
		title_lbl.add_theme_font_override("font", callig)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_wrap.add_child(title_lbl)

	# 横向一排竖版兵器卡容器
	_cards_row = HBoxContainer.new()
	_cards_row.name = "WeaponCardsRow"
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", CARD_SEPARATION)
	_cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_vbox.add_child(_cards_row)

	# 底部极简按键提示
	_hint_label = UIStyle.make_label("点击卡片或按数字键 1 / 2 / 3 换兵    ·    E / Esc / 右键关闭", 13, Color(0.84, 0.82, 0.77, 0.88), 2)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_vbox.add_child(_hint_label)


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseButton:
		var mev: InputEventMouseButton = event as InputEventMouseButton
		if mev.pressed and (mev.button_index == MOUSE_BUTTON_LEFT or mev.button_index == MOUSE_BUTTON_RIGHT):
			close_overlay(true)


func _rebuild_cards() -> void:
	_kill_tweens()
	for child: Node in _cards_row.get_children():
		child.queue_free()
	_card_entries.clear()

	# 动态更新底部数字键提示
	var key_nums: PackedStringArray = PackedStringArray()
	for idx: int in range(mini(_weapons.size(), MAX_HOTKEY_SLOTS)):
		key_nums.append(str(idx + 1))
	if is_instance_valid(_hint_label):
		_hint_label.text = "点击卡片或按数字键 %s 换兵    ·    E / Esc / 右键关闭" % " / ".join(key_nums)

	for i: int in range(_weapons.size()):
		var wdata: WeaponData = _weapons[i]
		var entry: Dictionary = _create_weapon_card(i, wdata)
		_card_entries.append(entry)
		_cards_row.add_child(entry["slot_wrap"] as Control)


func _create_weapon_card(index: int, weapon_data: WeaponData) -> Dictionary:
	var wid: StringName = UIStyle.normalize_weapon_id(weapon_data.weapon_id)
	var is_equipped: bool = (wid == _equipped_weapon_id)
	var plain_name: String = UIStyle.get_plain_weapon_name(wid)

	# 固定占位容器，让卡片本身可以平滑上浮/微缩放而不影响 HBox 排版
	var slot_wrap: Control = Control.new()
	slot_wrap.name = "WeaponCardSlot_%d" % (index + 1)
	slot_wrap.custom_minimum_size = CARD_SIZE
	slot_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var card: Control = Control.new()
	card.name = "WeaponCard_%s" % String(wid)
	card.position = Vector2.ZERO
	card.size = CARD_SIZE
	card.pivot_offset = CARD_SIZE * 0.5
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slot_wrap.add_child(card)

	# 1. 使用成品古风青铜云纹墨底竖卡框素材（weapon_select_card_frame.png）
	var frame_bg: TextureRect = TextureRect.new()
	frame_bg.name = "CardFrameTexture"
	frame_bg.texture = UIStyle.get_texture_by_res_path(CARD_FRAME_TEX_PATH)
	frame_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame_bg.modulate = Color(1.06, 1.03, 0.96, 1.0) if is_equipped else Color(0.95, 0.95, 0.96, 1.0)
	frame_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(frame_bg)

	# 2. 悬停/已装备克制内框金辉高光（贴合内窗，不破坏外框雕纹轮廓）
	var rim_panel: Panel = Panel.new()
	rim_panel.name = "CardRimHighlight"
	rim_panel.position = Vector2(28.0, 32.0)
	rim_panel.size = Vector2(CARD_SIZE.x - 56.0, CARD_SIZE.y - 64.0)
	rim_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rim_style: StyleBoxFlat = StyleBoxFlat.new()
	rim_style.bg_color = Color(0.95, 0.85, 0.61, 0.04 if is_equipped else 0.0)
	rim_style.border_color = Color(UIStyle.COL_READY_GOLD.r, UIStyle.COL_READY_GOLD.g, UIStyle.COL_READY_GOLD.b, 0.55 if is_equipped else 0.0)
	rim_style.set_border_width_all(1)
	rim_style.set_corner_radius_all(2)
	rim_panel.add_theme_stylebox_override("panel", rim_style)
	card.add_child(rim_panel)

	# 3. 中央独立透明 SubViewportContainer：严格落在墨色画心内竖直展示真实 3D 武器
	var vp_container: SubViewportContainer = SubViewportContainer.new()
	vp_container.name = "Weapon3DPreview"
	vp_container.stretch = true
	vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp_container.position = Vector2(34.0, 46.0)
	vp_container.size = Vector2(CARD_SIZE.x - 68.0, 246.0)
	card.add_child(vp_container)

	var vp: SubViewport = _build_weapon_preview_viewport(weapon_data, Vector2i(300, 380))
	vp_container.add_child(vp)

	# 4. 左上角快捷键数字标识（1 / 2 / 3 / 4，内嵌于雕纹内角）
	if index < MAX_HOTKEY_SLOTS:
		var key_badge: PanelContainer = UIStyle.make_keycap_badge(str(index + 1), 24.0)
		key_badge.position = Vector2(38.0, 40.0)
		card.add_child(key_badge)

	# 5. 右上角「已装备」高亮标记
	if is_equipped:
		var eq_badge: PanelContainer = PanelContainer.new()
		eq_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		eq_badge.position = Vector2(CARD_SIZE.x - 98.0, 40.0)
		eq_badge.custom_minimum_size = Vector2(60.0, 20.0)
		var eq_st: StyleBoxFlat = StyleBoxFlat.new()
		eq_st.bg_color = Color(0.16, 0.12, 0.06, 0.92)
		eq_st.border_color = UIStyle.COL_READY_GOLD
		eq_st.set_border_width_all(1)
		eq_st.set_corner_radius_all(2)
		eq_st.content_margin_left = 6.0
		eq_st.content_margin_right = 6.0
		eq_st.content_margin_top = 1.0
		eq_st.content_margin_bottom = 1.0
		eq_badge.add_theme_stylebox_override("panel", eq_st)

		var eq_lbl: Label = UIStyle.make_label("已装备", 11, UIStyle.COL_READY_GOLD, 1)
		eq_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		eq_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		eq_badge.add_child(eq_lbl)
		card.add_child(eq_badge)

	# 6. 底部青铜雕花铭牌槽内居中显示清晰兵器名（马善政毛笔楷书）
	var name_lbl: Label = UIStyle.make_label(plain_name, 26, UIStyle.COL_READY_GOLD if is_equipped else UIStyle.COL_IVORY_TEXT, 2)
	var callig: Font = _get_calligraphy_font()
	if callig != null:
		name_lbl.add_theme_font_override("font", callig)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.position = Vector2(54.0, 297.0)
	name_lbl.size = Vector2(CARD_SIZE.x - 108.0, 40.0)
	card.add_child(name_lbl)

	var entry: Dictionary = {
		"index": index,
		"weapon_data": weapon_data,
		"slot_wrap": slot_wrap,
		"card": card,
		"frame_bg": frame_bg,
		"rim_panel": rim_panel,
		"rim_style": rim_style,
		"viewport": vp,
		"is_equipped": is_equipped,
		"hover_tween": null,
	}

	card.mouse_entered.connect(_on_card_hover.bind(index, true))
	card.mouse_exited.connect(_on_card_hover.bind(index, false))
	card.gui_input.connect(_on_card_gui_input.bind(index))

	return entry


func _build_weapon_preview_viewport(weapon_data: WeaponData, vp_size: Vector2i) -> SubViewport:
	var vp: SubViewport = SubViewport.new()
	vp.name = "WeaponSubViewport"
	vp.size = vp_size
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	var stage: Node3D = Node3D.new()
	stage.name = "Stage"
	vp.add_child(stage)

	# 独立洁净展示环境（冷银轮廓展示光，突出金属刃口与锻造质感）
	var world_env: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.78, 0.90, 1.0)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	world_env.environment = env
	stage.add_child(world_env)

	# 主冷银展示光（正面偏左上 32° 照亮剑脊/刀面）
	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-22.0, -34.0, 0.0)
	key_light.light_color = Color(0.92, 0.96, 1.0, 1.0)
	key_light.light_energy = 2.45
	stage.add_child(key_light)

	# 冷银轮廓背光（从右侧后方勾勒锋利金属刃缘）
	var rim_light: DirectionalLight3D = DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-12.0, 146.0, 0.0)
	rim_light.light_color = Color(0.72, 0.88, 1.0, 1.0)
	rim_light.light_energy = 2.15
	stage.add_child(rim_light)

	# 底部微弱暖金衬光（让剑格/刀镡与护手雕刻纹理清晰）
	var warm_fill: DirectionalLight3D = DirectionalLight3D.new()
	warm_fill.rotation_degrees = Vector3(24.0, 38.0, 0.0)
	warm_fill.light_color = Color(0.95, 0.82, 0.62, 1.0)
	warm_fill.light_energy = 0.68
	stage.add_child(warm_fill)

	# 实例化真实 3D 武器模型并自动测量 AABB，严格竖直朝上居中摆放
	var pivot: Node3D = Node3D.new()
	pivot.name = "WeaponPivot"
	stage.add_child(pivot)

	var weapon_height: float = 1.25
	var wid: StringName = UIStyle.normalize_weapon_id(weapon_data.weapon_id)
	if weapon_data.weapon_scene != null:
		var inst: Node3D = weapon_data.weapon_scene.instantiate() as Node3D
		if inst != null:
			pivot.add_child(inst)
			# 长剑正面对齐 +Z，唐横刀与斩马刀宽刃面在侧面，按武器朝向旋转以完整展示宽刃剪影并接住冷银高光
			var preview_yaw: float = 16.0
			if wid == &"long_blade":
				preview_yaw = 76.0
			elif wid == &"zanbato":
				preview_yaw = 74.0
			inst.rotation_degrees = Vector3(0.0, preview_yaw, 0.0)
			var bounds: AABB = _compute_visual_aabb(inst)
			if bounds.size.y > 0.01:
				var center: Vector3 = bounds.position + bounds.size * 0.5
				inst.position = -center
				weapon_height = maxf(bounds.size.y, 0.55)

	var cam: Camera3D = Camera3D.new()
	cam.name = "PreviewCamera"
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 28.0
	cam.near = 0.05
	cam.far = 30.0
	# 按武器实际高度自动拟合相机距离，确保无论长剑、唐横刀还是斩马刀都占满 80% 竖卡高度且不裁切
	var half_fov_rad: float = deg_to_rad(cam.fov * 0.5)
	var dist: float = (weapon_height * 0.62) / maxf(tan(half_fov_rad), 0.1)
	cam.look_at_from_position(Vector3(0.0, 0.0, dist), Vector3.ZERO, Vector3.UP)
	stage.add_child(cam)

	return vp


func _compute_visual_aabb(root_node: Node3D) -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_node, meshes)
	if meshes.is_empty():
		return AABB(Vector3(-0.1, -0.6, -0.1), Vector3(0.2, 1.2, 0.2))
	var combined: AABB = AABB()
	var has_first: bool = false
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var local_aabb: AABB = mi.mesh.get_aabb()
		var xform: Transform3D = _get_relative_transform(root_node, mi)
		var transformed: AABB = _transform_aabb(local_aabb, xform)
		if not has_first:
			combined = transformed
			has_first = true
		else:
			combined = combined.merge(transformed)
	return combined


func _collect_meshes(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for c: Node in node.get_children():
		_collect_meshes(c, out_list)


func _get_relative_transform(ancestor: Node3D, node: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _transform_aabb(aabb: AABB, xf: Transform3D) -> AABB:
	var p0: Vector3 = aabb.position
	var sz: Vector3 = aabb.size
	var corners: Array[Vector3] = [
		p0,
		p0 + Vector3(sz.x, 0.0, 0.0),
		p0 + Vector3(0.0, sz.y, 0.0),
		p0 + Vector3(0.0, 0.0, sz.z),
		p0 + Vector3(sz.x, sz.y, 0.0),
		p0 + Vector3(sz.x, 0.0, sz.z),
		p0 + Vector3(0.0, sz.y, sz.z),
		p0 + sz,
	]
	var min_v: Vector3 = xf * corners[0]
	var max_v: Vector3 = min_v
	for i: int in range(1, corners.size()):
		var pt: Vector3 = xf * corners[i]
		min_v = Vector3(minf(min_v.x, pt.x), minf(min_v.y, pt.y), minf(min_v.z, pt.z))
		max_v = Vector3(maxf(max_v.x, pt.x), maxf(max_v.y, pt.y), maxf(max_v.z, pt.z))
	return AABB(min_v, max_v - min_v)


func _on_card_hover(index: int, hovered: bool) -> void:
	if not _is_open or index < 0 or index >= _card_entries.size():
		return
	var entry: Dictionary = _card_entries[index]
	var card: Control = entry["card"] as Control
	var frame_bg: TextureRect = entry.get("frame_bg", null) as TextureRect
	var rim_style: StyleBoxFlat = entry["rim_style"] as StyleBoxFlat
	var is_equipped: bool = bool(entry["is_equipped"])
	if not is_instance_valid(card):
		return

	var prev_tw: Tween = entry["hover_tween"] as Tween
	if is_instance_valid(prev_tw):
		prev_tw.kill()

	var target_y: float = -10.0 if hovered else 0.0
	var target_scale: Vector2 = Vector2(1.04, 1.04) if hovered else Vector2.ONE
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(card, "position:y", target_y, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", target_scale, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	entry["hover_tween"] = tw

	if is_instance_valid(frame_bg):
		if hovered:
			frame_bg.modulate = Color(1.14, 1.09, 1.0, 1.0)
		else:
			frame_bg.modulate = Color(1.06, 1.03, 0.96, 1.0) if is_equipped else Color(0.95, 0.95, 0.96, 1.0)
	if rim_style != null:
		if hovered:
			rim_style.border_color = Color(UIStyle.COL_READY_GOLD.r, UIStyle.COL_READY_GOLD.g, UIStyle.COL_READY_GOLD.b, 0.85)
			rim_style.bg_color = Color(0.95, 0.85, 0.61, 0.08)
		else:
			rim_style.border_color = Color(UIStyle.COL_READY_GOLD.r, UIStyle.COL_READY_GOLD.g, UIStyle.COL_READY_GOLD.b, 0.55 if is_equipped else 0.0)
			rim_style.bg_color = Color(0.95, 0.85, 0.61, 0.04 if is_equipped else 0.0)

	if hovered:
		_play_sfx(_hover_stream, -15.0, 1.48)


func _on_card_gui_input(event: InputEvent, index: int) -> void:
	if not _is_open:
		return
	if event is InputEventMouseButton:
		var mev: InputEventMouseButton = event as InputEventMouseButton
		if mev.pressed and mev.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			_select_weapon_at(index)
		elif mev.pressed and mev.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			close_overlay(true)


func _select_weapon_at(index: int) -> void:
	if index < 0 or index >= _weapons.size():
		return
	var chosen: WeaponData = _weapons[index]
	if is_instance_valid(_combat):
		if _combat.has_method("request_weapon_switch"):
			_combat.request_weapon_switch(chosen)
		elif _combat.has_method("equip_weapon"):
			_combat.equip_weapon(chosen)
	_play_sfx(_equip_stream, -4.5, 1.08)
	weapon_selected.emit(chosen)
	close_overlay(true)


func _play_open_animation() -> void:
	_kill_tweens()
	_root.modulate.a = 0.0
	var base_tw: Tween = create_tween()
	_active_tweens.append(base_tw)
	base_tw.tween_property(_root, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	for i: int in range(_card_entries.size()):
		var entry: Dictionary = _card_entries[i]
		var card: Control = entry["card"] as Control
		if not is_instance_valid(card):
			continue
		card.modulate.a = 0.0
		card.position.y = 24.0
		card.scale = Vector2(0.96, 0.96)
		var ctw: Tween = create_tween().set_parallel(true)
		_active_tweens.append(ctw)
		var delay: float = 0.05 * float(i)
		ctw.tween_property(card, "modulate:a", 1.0, 0.22).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ctw.tween_property(card, "position:y", 0.0, 0.24).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		ctw.tween_property(card, "scale", Vector2.ONE, 0.24).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _kill_tweens() -> void:
	for tw: Tween in _active_tweens:
		if is_instance_valid(tw):
			tw.kill()
	_active_tweens.clear()
	for entry: Dictionary in _card_entries:
		var htw: Tween = entry.get("hover_tween", null) as Tween
		if is_instance_valid(htw):
			htw.kill()


static func _get_calligraphy_font() -> Font:
	if _calligraphy_font_cache != null:
		return _calligraphy_font_cache
	if ResourceLoader.exists(CALLIGRAPHY_FONT_PATH):
		var loaded: Resource = load(CALLIGRAPHY_FONT_PATH)
		if loaded is Font:
			_calligraphy_font_cache = loaded as Font
			return _calligraphy_font_cache
	return UIStyle.get_wuxia_font()
