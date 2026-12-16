class_name EnchantForgeUI
extends CanvasLayer

## E 键附魔打造台模态界面：
## - 按 E（或打开时按 Esc）平滑开关，打开时显示鼠标并暂停/屏蔽玩家攻击与镜头旋转
## - 装备打造式双槽布局：左侧附魔石区（炽火/天雷 + 卸下附魔）、中央锻造区（左槽->能量导流条->右槽 + 附魔按钮）、右侧 1~4 技能槽区
## - 0.65s 附魔成功演出动画：导流光流注入 -> 白金转属性色强光闪烁 -> 弹性缩放震动 (1.0->1.24->1.0) -> 2D 星芒粒子与光环扩散 -> 「附魔成功！」浮层

const ELEMENT_META: Dictionary = {
	&"none": {
		"name": "无属性",
		"short": "无",
		"color": Color(0.68, 0.73, 0.78, 1.0),
		"bg": Color(0.11, 0.14, 0.17, 0.94),
		"desc": "纯净冷钢剑意",
	},
	&"fire": {
		"name": "炽火",
		"stone_name": "炽火附魔石",
		"short": "火",
		"color": Color(1.0, 0.44, 0.16, 1.0),
		"bg": Color(0.24, 0.11, 0.06, 0.94),
		"desc": "以炎阳真火淬炼招式，赋予火属性",
	},
	&"lightning": {
		"name": "天雷",
		"stone_name": "天雷附魔石",
		"short": "雷",
		"color": Color(0.66, 0.42, 1.0, 1.0),
		"bg": Color(0.15, 0.10, 0.26, 0.94),
		"desc": "引九霄惊雷凝于兵刃，赋予雷属性",
	},
	&"ice": {
		"name": "玄冰",
		"short": "冰",
		"color": Color(0.42, 0.88, 1.0, 1.0),
		"bg": Color(0.08, 0.17, 0.24, 0.94),
		"desc": "极寒冰魄之力",
	},
	&"wind": {
		"name": "疾风",
		"short": "风",
		"color": Color(0.45, 0.94, 0.68, 1.0),
		"bg": Color(0.08, 0.20, 0.14, 0.94),
		"desc": "凌厉青冥风势",
	},
}

const AVAILABLE_STONES: Array[StringName] = [&"fire", &"lightning"]
const SLOTS: Array[String] = ["1", "2", "3", "4"]
const FORGE_ANIM_DURATION: float = 0.65

var _combat: Node = null
var _is_open: bool = false
var _is_forging: bool = false
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED

var _selected_element: StringName = &""
var _selected_slot: String = ""

var _root: Control = null
var _window_panel: PanelContainer = null
var _weapon_title_label: Label = null
var _stone_buttons: Dictionary = {}
var _stone_styles: Dictionary = {}
var _skill_buttons: Dictionary = {}
var _skill_styles: Dictionary = {}
var _skill_name_labels: Dictionary = {}
var _skill_elem_labels: Dictionary = {}
var _unequip_btn: Button = null

var _left_slot_panel: Panel = null
var _left_slot_style: StyleBoxFlat = null
var _left_slot_badge: Label = null
var _left_slot_title: Label = null

var _conduit_track: Control = null
var _conduit_fill: ColorRect = null
var _conduit_head: TextureRect = null

var _right_slot_panel: Panel = null
var _right_slot_style: StyleBoxFlat = null
var _right_slot_key: Label = null
var _right_slot_title: Label = null
var _right_slot_elem: Label = null
var _right_slot_flash: Panel = null
var _right_slot_flash_style: StyleBoxFlat = null
var _ring_vfx: TextureRect = null
var _star_particles: CPUParticles2D = null

var _forge_btn: Button = null
var _toast_label: Label = null

var _open_tween: Tween = null
var _forge_tween: Tween = null
var _toast_tween: Tween = null
var _star_tex: ImageTexture = null
var _ring_tex: ImageTexture = null
var _glow_dot_tex: ImageTexture = null


func _ready() -> void:
	name = "EnchantForgeUI"
	layer = 20
	_star_tex = _create_star_texture(32)
	_ring_tex = _create_ring_texture(128)
	_glow_dot_tex = _create_glow_dot_texture(24)
	_build_ui()
	_root.visible = false
	_root.modulate = Color(1.0, 1.0, 1.0, 0.0)


func bind_combat(combat_node: Node) -> void:
	_combat = combat_node
	if _combat != null and _combat.has_signal("weapon_equipped"):
		if not _combat.weapon_equipped.is_connected(_on_weapon_equipped):
			_combat.weapon_equipped.connect(_on_weapon_equipped)
	_refresh_weapon_and_slots()


func is_forge_open() -> bool:
	return _is_open


func _input(event: InputEvent) -> void:
	if event == null:
		return
	var is_toggle_key: bool = false
	if InputMap.has_action("toggle_enchant_ui") and event.is_action_pressed("toggle_enchant_ui"):
		is_toggle_key = true
	elif event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.pressed and not kev.echo and kev.physical_keycode == KEY_E:
			is_toggle_key = true

	if is_toggle_key:
		get_viewport().set_input_as_handled()
		toggle_open()
		return

	if _is_open:
		var is_esc: bool = event.is_action_pressed("ui_cancel")
		if not is_esc and event is InputEventKey:
			var kev2: InputEventKey = event as InputEventKey
			if kev2.pressed and not kev2.echo and kev2.physical_keycode == KEY_ESCAPE:
				is_esc = true
		if is_esc:
			get_viewport().set_input_as_handled()
			close_panel()


func toggle_open() -> void:
	if _is_open:
		close_panel()
	else:
		open_panel()


func open_panel() -> void:
	if _is_open:
		return
	_is_open = true
	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_combat) and _combat.has_method("set_ui_input_blocked"):
		_combat.set_ui_input_blocked(true)
	_refresh_weapon_and_slots()
	_refresh_forge_slots_visual()

	if is_instance_valid(_open_tween):
		_open_tween.kill()
	_root.visible = true
	_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_window_panel.pivot_offset = _window_panel.size * 0.5
	_window_panel.scale = Vector2(0.94, 0.94)
	_open_tween = create_tween().set_parallel(true)
	_open_tween.tween_property(_root, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(_window_panel, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_panel() -> void:
	if not _is_open:
		return
	if _is_forging:
		# 若在演出中途强制关闭，安全中止动画并立即提交本次附魔，防止数据丢失或状态卡死
		if is_instance_valid(_forge_tween):
			_forge_tween.kill()
		_commit_enchant_result()
		_reset_conduit_visual()
		_is_forging = false

	_is_open = false
	if is_instance_valid(_combat) and _combat.has_method("set_ui_input_blocked"):
		_combat.set_ui_input_blocked(false)
	Input.mouse_mode = _prev_mouse_mode

	if is_instance_valid(_open_tween):
		_open_tween.kill()
	_open_tween = create_tween().set_parallel(true)
	_open_tween.tween_property(_root, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_open_tween.tween_property(_window_panel, "scale", Vector2(0.96, 0.96), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_open_tween.chain().tween_callback(func() -> void:
		if not _is_open and is_instance_valid(_root):
			_root.visible = false)


func _on_weapon_equipped(_weapon_data: WeaponData) -> void:
	_refresh_weapon_and_slots()
	_refresh_forge_slots_visual()


static func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.08, 0.90))
	lbl.add_theme_constant_override("outline_size", 2)
	return lbl


static func _create_star_texture(tex_size: int) -> ImageTexture:
	var img: Image = Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	var center: float = float(tex_size - 1) * 0.5
	var inv_r: float = 1.0 / maxf(center, 1.0)
	for y: int in range(tex_size):
		for x: int in range(tex_size):
			var dx: float = (float(x) - center) * inv_r
			var dy: float = (float(y) - center) * inv_r
			var ax: float = absf(dx)
			var ay: float = absf(dy)
			var dist: float = sqrt(dx * dx + dy * dy)
			# 四角星芒 + 中心柔光核
			var cross: float = maxf(
				exp(-ax * 7.0) * clampf(1.0 - ay, 0.0, 1.0),
				exp(-ay * 7.0) * clampf(1.0 - ax, 0.0, 1.0)
			)
			var core: float = clampf(1.0 - dist * 1.35, 0.0, 1.0)
			var alpha: float = clampf(cross * 1.15 + core * core * 0.95, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(img)


static func _create_ring_texture(tex_size: int) -> ImageTexture:
	var img: Image = Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	var center: float = float(tex_size - 1) * 0.5
	var inv_r: float = 1.0 / maxf(center, 1.0)
	for y: int in range(tex_size):
		for x: int in range(tex_size):
			var dx: float = (float(x) - center) * inv_r
			var dy: float = (float(y) - center) * inv_r
			var dist: float = sqrt(dx * dx + dy * dy)
			var band: float = exp(-pow((dist - 0.78) / 0.095, 2.0))
			var inner_glow: float = exp(-pow((dist - 0.66) / 0.16, 2.0)) * 0.35
			var alpha: float = clampf(band + inner_glow, 0.0, 1.0)
			if dist > 0.98:
				alpha = 0.0
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(img)


static func _create_glow_dot_texture(tex_size: int) -> ImageTexture:
	var img: Image = Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	var center: float = float(tex_size - 1) * 0.5
	var inv_r: float = 1.0 / maxf(center, 1.0)
	for y: int in range(tex_size):
		for x: int in range(tex_size):
			var dx: float = (float(x) - center) * inv_r
			var dy: float = (float(y) - center) * inv_r
			var dist: float = sqrt(dx * dx + dy * dy)
			var alpha: float = clampf(pow(maxf(0.0, 1.0 - dist), 1.8), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(img)


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "ForgeModalRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# 半透明深色暗幕，拦截点击穿透
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.05, 0.07, 0.72)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	_window_panel = PanelContainer.new()
	_window_panel.name = "ForgeWindow"
	_window_panel.custom_minimum_size = Vector2(920.0, 520.0)
	var win_style: StyleBoxFlat = StyleBoxFlat.new()
	win_style.bg_color = Color(0.07, 0.11, 0.12, 0.96)
	win_style.border_color = Color(0.76, 0.68, 0.48, 0.85)
	win_style.set_border_width_all(2)
	win_style.set_corner_radius_all(12)
	win_style.content_margin_left = 22
	win_style.content_margin_right = 22
	win_style.content_margin_top = 18
	win_style.content_margin_bottom = 20
	_window_panel.add_theme_stylebox_override("panel", win_style)
	center.add_child(_window_panel)

	var main_vbox: VBoxContainer = VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 16)
	_window_panel.add_child(main_vbox)

	# 顶部栏
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	main_vbox.add_child(header)

	var title_lbl: Label = _make_label("灵兵附魔打造台", 24, Color(0.97, 0.91, 0.75))
	header.add_child(title_lbl)

	_weapon_title_label = _make_label("当前兵器：青冥直剑", 15, Color(0.72, 0.88, 0.86))
	_weapon_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weapon_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_weapon_title_label)

	var close_btn: Button = Button.new()
	close_btn.text = "关闭 [E / Esc]"
	close_btn.custom_minimum_size = Vector2(124.0, 34.0)
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	# 分隔横线
	var hsep: ColorRect = ColorRect.new()
	hsep.custom_minimum_size = Vector2(0.0, 2.0)
	hsep.color = Color(0.76, 0.68, 0.48, 0.28)
	main_vbox.add_child(hsep)

	# 三栏主体：左侧附魔石区 | 中央锻造区 | 右侧技能槽区
	var body_hbox: HBoxContainer = HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 18)
	main_vbox.add_child(body_hbox)

	_build_left_stone_panel(body_hbox)
	_build_center_forge_panel(body_hbox)
	_build_right_skill_panel(body_hbox)


func _build_section_container(parent: Node, min_width: float) -> VBoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(min_width, 0.0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.08, 0.09, 0.85)
	st.border_color = Color(0.45, 0.56, 0.58, 0.35)
	st.set_border_width_all(1)
	st.set_corner_radius_all(8)
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", st)
	parent.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)
	return vbox


func _build_left_stone_panel(parent: Node) -> void:
	var vbox: VBoxContainer = _build_section_container(parent, 250.0)
	var head: Label = _make_label("附魔灵石", 17, Color(0.94, 0.88, 0.72))
	vbox.add_child(head)

	var sub: Label = _make_label("点击灵石置入左侧锻造槽（无限次）", 12, Color(0.68, 0.76, 0.78))
	vbox.add_child(sub)

	for elem: StringName in AVAILABLE_STONES:
		var meta: Dictionary = ELEMENT_META[elem] as Dictionary
		var elem_col: Color = meta["color"] as Color
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(0.0, 92.0)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = Color(0.09, 0.12, 0.14, 0.92)
		style.border_color = Color(elem_col.r, elem_col.g, elem_col.b, 0.55)
		style.set_border_width_all(2)
		style.set_corner_radius_all(8)
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		btn.add_theme_stylebox_override("normal", style)
		var hover_style: StyleBoxFlat = style.duplicate() as StyleBoxFlat
		hover_style.bg_color = Color(0.14, 0.18, 0.20, 0.96)
		hover_style.border_color = elem_col
		btn.add_theme_stylebox_override("hover", hover_style)
		btn.add_theme_stylebox_override("pressed", hover_style)
		btn.add_theme_stylebox_override("focus", hover_style)

		var row: HBoxContainer = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 10.0
		row.offset_right = -10.0
		row.add_theme_constant_override("separation", 12)
		btn.add_child(row)

		# 晶石图标方块
		var icon_box: Panel = Panel.new()
		icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_box.custom_minimum_size = Vector2(46.0, 46.0)
		icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var icon_style: StyleBoxFlat = StyleBoxFlat.new()
		icon_style.bg_color = meta["bg"] as Color
		icon_style.border_color = elem_col
		icon_style.set_border_width_all(2)
		icon_style.set_corner_radius_all(23)
		icon_box.add_theme_stylebox_override("panel", icon_style)
		row.add_child(icon_box)

		var icon_lbl: Label = _make_label(String(meta["short"]), 20, elem_col)
		icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon_box.add_child(icon_lbl)

		var txt_col: VBoxContainer = VBoxContainer.new()
		txt_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_col.alignment = BoxContainer.ALIGNMENT_CENTER
		txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt_col.add_theme_constant_override("separation", 3)
		row.add_child(txt_col)

		var name_lbl: Label = _make_label(String(meta["stone_name"]), 15, elem_col.lightened(0.18))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_col.add_child(name_lbl)

		var desc_lbl: Label = _make_label(String(meta["desc"]), 11, Color(0.76, 0.82, 0.84))
		desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt_col.add_child(desc_lbl)

		btn.pressed.connect(_on_select_stone.bind(elem))
		vbox.add_child(btn)
		_stone_buttons[elem] = btn
		_stone_styles[elem] = style

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	# 卸下附魔小按钮
	_unequip_btn = Button.new()
	_unequip_btn.text = "卸下附魔"
	_unequip_btn.custom_minimum_size = Vector2(0.0, 36.0)
	_unequip_btn.pressed.connect(_on_unequip_pressed)
	vbox.add_child(_unequip_btn)


func _build_center_forge_panel(parent: Node) -> void:
	var vbox: VBoxContainer = _build_section_container(parent, 340.0)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER

	# 上方浮层提示区（「附魔成功！」）
	var toast_holder: Control = Control.new()
	toast_holder.custom_minimum_size = Vector2(0.0, 54.0)
	toast_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(toast_holder)

	_toast_label = _make_label("附魔成功！", 24, Color(1.0, 0.96, 0.82))
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_toast_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
	toast_holder.add_child(_toast_label)

	# 核心双槽 + 能量导流光条横向布局
	var stage_center: CenterContainer = CenterContainer.new()
	stage_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(stage_center)

	var forge_row: HBoxContainer = HBoxContainer.new()
	forge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	forge_row.add_theme_constant_override("separation", 0)
	stage_center.add_child(forge_row)

	# 左侧附魔石槽位
	_left_slot_panel = Panel.new()
	_left_slot_panel.name = "LeftStoneSlot"
	_left_slot_panel.custom_minimum_size = Vector2(108.0, 108.0)
	_left_slot_panel.pivot_offset = Vector2(54.0, 54.0)
	_left_slot_style = StyleBoxFlat.new()
	_left_slot_style.bg_color = Color(0.08, 0.11, 0.13, 0.94)
	_left_slot_style.border_color = Color(0.55, 0.62, 0.66, 0.72)
	_left_slot_style.set_border_width_all(2)
	_left_slot_style.set_corner_radius_all(10)
	_left_slot_panel.add_theme_stylebox_override("panel", _left_slot_style)
	forge_row.add_child(_left_slot_panel)

	var left_vb: VBoxContainer = VBoxContainer.new()
	left_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	left_vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	left_vb.add_theme_constant_override("separation", 4)
	_left_slot_panel.add_child(left_vb)

	_left_slot_badge = _make_label("◇", 28, Color(0.62, 0.68, 0.72))
	_left_slot_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_vb.add_child(_left_slot_badge)

	_left_slot_title = _make_label("选择附魔石", 12, Color(0.66, 0.72, 0.76))
	_left_slot_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_vb.add_child(_left_slot_title)

	# 中央能量导流光条
	var conduit_wrap: Control = Control.new()
	conduit_wrap.custom_minimum_size = Vector2(116.0, 108.0)
	conduit_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	forge_row.add_child(conduit_wrap)

	_conduit_track = Control.new()
	_conduit_track.position = Vector2(0.0, 48.0)
	_conduit_track.size = Vector2(116.0, 12.0)
	_conduit_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	conduit_wrap.add_child(_conduit_track)

	var track_bg: Panel = Panel.new()
	track_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var track_style: StyleBoxFlat = StyleBoxFlat.new()
	track_style.bg_color = Color(0.04, 0.07, 0.08, 0.95)
	track_style.border_color = Color(0.62, 0.68, 0.70, 0.42)
	track_style.set_border_width_all(1)
	track_style.set_corner_radius_all(6)
	track_bg.add_theme_stylebox_override("panel", track_style)
	_conduit_track.add_child(track_bg)

	_conduit_fill = ColorRect.new()
	_conduit_fill.position = Vector2(2.0, 2.0)
	_conduit_fill.size = Vector2(0.0, 8.0)
	_conduit_fill.color = Color(1.0, 0.56, 0.24, 0.0)
	_conduit_track.add_child(_conduit_fill)

	_conduit_head = TextureRect.new()
	_conduit_head.texture = _glow_dot_tex
	_conduit_head.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_conduit_head.size = Vector2(28.0, 28.0)
	_conduit_head.position = Vector2(-14.0, -8.0)
	_conduit_head.modulate = Color(1.0, 0.98, 0.90, 0.0)
	_conduit_track.add_child(_conduit_head)

	# 右侧技能槽位（带强光闪烁层 + 2D 星芒粒子 + 2D 光环扩散）
	_right_slot_panel = Panel.new()
	_right_slot_panel.name = "RightSkillSlot"
	_right_slot_panel.custom_minimum_size = Vector2(108.0, 108.0)
	_right_slot_panel.pivot_offset = Vector2(54.0, 54.0)
	_right_slot_style = StyleBoxFlat.new()
	_right_slot_style.bg_color = Color(0.08, 0.11, 0.13, 0.94)
	_right_slot_style.border_color = Color(0.55, 0.62, 0.66, 0.72)
	_right_slot_style.set_border_width_all(2)
	_right_slot_style.set_corner_radius_all(10)
	_right_slot_panel.add_theme_stylebox_override("panel", _right_slot_style)
	forge_row.add_child(_right_slot_panel)

	var right_vb: VBoxContainer = VBoxContainer.new()
	right_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	right_vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	right_vb.add_theme_constant_override("separation", 4)
	_right_slot_panel.add_child(right_vb)

	_right_slot_key = _make_label("[?]", 14, Color(0.92, 0.88, 0.72))
	_right_slot_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right_vb.add_child(_right_slot_key)

	_right_slot_title = _make_label("选择技能槽", 14, Color(0.72, 0.78, 0.82))
	_right_slot_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right_vb.add_child(_right_slot_title)

	_right_slot_elem = _make_label("无属性", 12, Color(0.68, 0.73, 0.78))
	_right_slot_elem.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right_vb.add_child(_right_slot_elem)

	# 强光闪烁层（白金 -> 属性色）
	_right_slot_flash = Panel.new()
	_right_slot_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_slot_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_right_slot_flash_style = StyleBoxFlat.new()
	_right_slot_flash_style.bg_color = Color(1.0, 0.98, 0.90, 0.95)
	_right_slot_flash_style.border_color = Color(1.0, 1.0, 1.0, 1.0)
	_right_slot_flash_style.set_border_width_all(4)
	_right_slot_flash_style.set_corner_radius_all(10)
	_right_slot_flash.add_theme_stylebox_override("panel", _right_slot_flash_style)
	_right_slot_flash.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_right_slot_panel.add_child(_right_slot_flash)

	# 2D 扩散光环节点
	_ring_vfx = TextureRect.new()
	_ring_vfx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring_vfx.texture = _ring_tex
	_ring_vfx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ring_vfx.size = Vector2(128.0, 128.0)
	_ring_vfx.position = Vector2(-10.0, -10.0)
	_ring_vfx.pivot_offset = Vector2(64.0, 64.0)
	_ring_vfx.scale = Vector2(0.4, 0.4)
	_ring_vfx.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_right_slot_panel.add_child(_ring_vfx)

	# 2D 星芒粒子爆发节点
	_star_particles = CPUParticles2D.new()
	_star_particles.position = Vector2(54.0, 54.0)
	_star_particles.emitting = false
	_star_particles.one_shot = true
	_star_particles.amount = 28
	_star_particles.lifetime = 0.48
	_star_particles.explosiveness = 0.94
	_star_particles.texture = _star_tex
	_star_particles.spread = 180.0
	_star_particles.gravity = Vector2.ZERO
	_star_particles.initial_velocity_min = 95.0
	_star_particles.initial_velocity_max = 220.0
	_star_particles.damping_min = 180.0
	_star_particles.damping_max = 280.0
	_star_particles.scale_amount_min = 0.45
	_star_particles.scale_amount_max = 1.05
	var p_curve: Curve = Curve.new()
	p_curve.add_point(Vector2(0.0, 0.2))
	p_curve.add_point(Vector2(0.18, 1.15))
	p_curve.add_point(Vector2(1.0, 0.0))
	_star_particles.scale_amount_curve = p_curve
	var p_grad: Gradient = Gradient.new()
	p_grad.offsets = PackedFloat32Array([0.0, 0.25, 0.72, 1.0])
	p_grad.colors = PackedColorArray([
		Color(1.0, 0.99, 0.92, 1.0),
		Color(1.0, 1.0, 1.0, 0.95),
		Color(1.0, 1.0, 1.0, 0.55),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_star_particles.color_ramp = p_grad
	_right_slot_panel.add_child(_star_particles)

	# 底部醒目「附魔」确认按钮
	var btn_center: CenterContainer = CenterContainer.new()
	vbox.add_child(btn_center)

	_forge_btn = Button.new()
	_forge_btn.name = "ConfirmForgeButton"
	_forge_btn.text = "附  魔"
	_forge_btn.custom_minimum_size = Vector2(200.0, 48.0)
	_forge_btn.disabled = true
	_forge_btn.add_theme_font_size_override("font_size", 18)
	var forge_normal: StyleBoxFlat = StyleBoxFlat.new()
	forge_normal.bg_color = Color(0.58, 0.38, 0.14, 0.95)
	forge_normal.border_color = Color(1.0, 0.88, 0.58, 0.95)
	forge_normal.set_border_width_all(2)
	forge_normal.set_corner_radius_all(8)
	var forge_hover: StyleBoxFlat = forge_normal.duplicate() as StyleBoxFlat
	forge_hover.bg_color = Color(0.74, 0.48, 0.18, 1.0)
	var forge_disabled: StyleBoxFlat = StyleBoxFlat.new()
	forge_disabled.bg_color = Color(0.16, 0.19, 0.21, 0.78)
	forge_disabled.border_color = Color(0.38, 0.42, 0.45, 0.55)
	forge_disabled.set_border_width_all(2)
	forge_disabled.set_corner_radius_all(8)
	_forge_btn.add_theme_stylebox_override("normal", forge_normal)
	_forge_btn.add_theme_stylebox_override("hover", forge_hover)
	_forge_btn.add_theme_stylebox_override("pressed", forge_hover)
	_forge_btn.add_theme_stylebox_override("disabled", forge_disabled)
	_forge_btn.pressed.connect(_on_forge_confirm_pressed)
	btn_center.add_child(_forge_btn)


func _build_right_skill_panel(parent: Node) -> void:
	var vbox: VBoxContainer = _build_section_container(parent, 250.0)
	var head: Label = _make_label("武器技能槽（1~4）", 17, Color(0.94, 0.88, 0.72))
	vbox.add_child(head)

	var sub: Label = _make_label("选择需要附魔的技能槽位", 12, Color(0.68, 0.76, 0.78))
	vbox.add_child(sub)

	for slot: String in SLOTS:
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(0.0, 74.0)
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = Color(0.09, 0.12, 0.14, 0.92)
		style.border_color = Color(0.55, 0.62, 0.66, 0.65)
		style.set_border_width_all(2)
		style.set_corner_radius_all(8)
		btn.add_theme_stylebox_override("normal", style)
		var hover_st: StyleBoxFlat = style.duplicate() as StyleBoxFlat
		hover_st.bg_color = Color(0.14, 0.19, 0.21, 0.96)
		btn.add_theme_stylebox_override("hover", hover_st)
		btn.add_theme_stylebox_override("pressed", hover_st)
		btn.add_theme_stylebox_override("focus", hover_st)

		var row: HBoxContainer = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 12.0
		row.offset_right = -12.0
		row.add_theme_constant_override("separation", 10)
		btn.add_child(row)

		var key_lbl: Label = _make_label(slot, 18, Color(0.98, 0.91, 0.72))
		key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_lbl.custom_minimum_size = Vector2(24.0, 0.0)
		key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(key_lbl)

		var name_lbl: Label = _make_label("技能", 15, Color(0.93, 0.96, 0.98))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(name_lbl)

		var elem_lbl: Label = _make_label("无属性", 13, Color(0.68, 0.73, 0.78))
		elem_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		elem_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(elem_lbl)

		btn.pressed.connect(_on_select_skill_slot.bind(slot))
		vbox.add_child(btn)
		_skill_buttons[slot] = btn
		_skill_styles[slot] = style
		_skill_name_labels[slot] = name_lbl
		_skill_elem_labels[slot] = elem_lbl


func _refresh_weapon_and_slots() -> void:
	if not is_instance_valid(_combat):
		return
	if is_instance_valid(_weapon_title_label) and _combat.has_method("get_current_weapon_name"):
		_weapon_title_label.text = "当前兵器：%s" % String(_combat.get_current_weapon_name())

	for slot: String in SLOTS:
		var elem: StringName = _combat.get_skill_slot_element(slot) if _combat.has_method("get_skill_slot_element") else &"none"
		var skill_name: String = String(_combat.get_skill_slot_display_name(slot)) if _combat.has_method("get_skill_slot_display_name") else ("技能 " + slot)
		var meta: Dictionary = ELEMENT_META.get(elem, ELEMENT_META[&"none"]) as Dictionary
		var elem_col: Color = meta["color"] as Color

		var name_lbl: Label = _skill_name_labels.get(slot, null) as Label
		if is_instance_valid(name_lbl):
			name_lbl.text = skill_name

		var elem_lbl: Label = _skill_elem_labels.get(slot, null) as Label
		if is_instance_valid(elem_lbl):
			elem_lbl.text = String(meta["name"])
			elem_lbl.add_theme_color_override("font_color", elem_col)

		var style: StyleBoxFlat = _skill_styles.get(slot, null) as StyleBoxFlat
		if style != null:
			var is_sel: bool = (_selected_slot == slot)
			style.border_color = Color(1.0, 0.92, 0.62, 1.0) if is_sel else Color(elem_col.r, elem_col.g, elem_col.b, 0.85)
			style.set_border_width_all(3 if is_sel else 2)
			style.bg_color = (meta["bg"] as Color).lightened(0.08) if is_sel else (meta["bg"] as Color)


func _refresh_forge_slots_visual() -> void:
	# 左侧附魔石按钮与左槽刷新
	for elem: StringName in AVAILABLE_STONES:
		var meta: Dictionary = ELEMENT_META[elem] as Dictionary
		var col: Color = meta["color"] as Color
		var st: StyleBoxFlat = _stone_styles.get(elem, null) as StyleBoxFlat
		if st != null:
			var is_sel: bool = (_selected_element == elem)
			st.border_color = Color(1.0, 0.94, 0.72, 1.0) if is_sel else Color(col.r, col.g, col.b, 0.58)
			st.set_border_width_all(3 if is_sel else 2)
			st.bg_color = (meta["bg"] as Color).lightened(0.08) if is_sel else Color(0.09, 0.12, 0.14, 0.92)

	if _selected_element != &"" and ELEMENT_META.has(_selected_element):
		var meta: Dictionary = ELEMENT_META[_selected_element] as Dictionary
		var col: Color = meta["color"] as Color
		_left_slot_style.border_color = col
		_left_slot_style.bg_color = meta["bg"] as Color
		_left_slot_badge.text = String(meta["short"])
		_left_slot_badge.add_theme_color_override("font_color", col)
		_left_slot_title.text = String(meta.get("stone_name", meta["name"]))
		_left_slot_title.add_theme_color_override("font_color", col.lightened(0.22))
	else:
		_left_slot_style.border_color = Color(0.55, 0.62, 0.66, 0.72)
		_left_slot_style.bg_color = Color(0.08, 0.11, 0.13, 0.94)
		_left_slot_badge.text = "◇"
		_left_slot_badge.add_theme_color_override("font_color", Color(0.62, 0.68, 0.72))
		_left_slot_title.text = "选择附魔石"
		_left_slot_title.add_theme_color_override("font_color", Color(0.66, 0.72, 0.76))

	# 右侧技能槽显示刷新
	if not _selected_slot.is_empty() and is_instance_valid(_combat):
		var elem: StringName = _combat.get_skill_slot_element(_selected_slot) if _combat.has_method("get_skill_slot_element") else &"none"
		var skill_name: String = String(_combat.get_skill_slot_display_name(_selected_slot)) if _combat.has_method("get_skill_slot_display_name") else ("技能 " + _selected_slot)
		var meta: Dictionary = ELEMENT_META.get(elem, ELEMENT_META[&"none"]) as Dictionary
		var col: Color = meta["color"] as Color
		_right_slot_style.border_color = col
		_right_slot_style.bg_color = meta["bg"] as Color
		_right_slot_key.text = "[ %s ]" % _selected_slot
		_right_slot_title.text = skill_name
		_right_slot_title.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
		_right_slot_elem.text = String(meta["name"])
		_right_slot_elem.add_theme_color_override("font_color", col)
	else:
		_right_slot_style.border_color = Color(0.55, 0.62, 0.66, 0.72)
		_right_slot_style.bg_color = Color(0.08, 0.11, 0.13, 0.94)
		_right_slot_key.text = "[ ? ]"
		_right_slot_title.text = "选择技能槽"
		_right_slot_title.add_theme_color_override("font_color", Color(0.72, 0.78, 0.82))
		_right_slot_elem.text = "无属性"
		_right_slot_elem.add_theme_color_override("font_color", Color(0.68, 0.73, 0.78))

	_refresh_weapon_and_slots()
	_update_action_buttons_state()


func _update_action_buttons_state() -> void:
	var can_forge: bool = (not _is_forging) and (_selected_element != &"") and (not _selected_slot.is_empty())
	if is_instance_valid(_forge_btn):
		_forge_btn.disabled = not can_forge
	if is_instance_valid(_unequip_btn):
		_unequip_btn.disabled = _is_forging or _selected_slot.is_empty()


func _on_select_stone(element_type: StringName) -> void:
	if _is_forging:
		return
	_selected_element = element_type
	_refresh_forge_slots_visual()


func _on_select_skill_slot(slot: String) -> void:
	if _is_forging:
		return
	_selected_slot = slot
	_refresh_forge_slots_visual()


func _on_unequip_pressed() -> void:
	if _is_forging or _selected_slot.is_empty() or not is_instance_valid(_combat):
		return
	if _combat.has_method("set_skill_slot_element"):
		_combat.set_skill_slot_element(_selected_slot, &"none")
	_refresh_forge_slots_visual()
	_show_toast("已卸下附魔", Color(0.78, 0.84, 0.88))


func _reset_conduit_visual() -> void:
	if is_instance_valid(_conduit_fill):
		_conduit_fill.size.x = 0.0
		_conduit_fill.color.a = 0.0
	if is_instance_valid(_conduit_head):
		_conduit_head.position.x = -14.0
		_conduit_head.modulate.a = 0.0
	if is_instance_valid(_right_slot_flash):
		_right_slot_flash.modulate.a = 0.0
	if is_instance_valid(_right_slot_panel):
		_right_slot_panel.scale = Vector2.ONE
	if is_instance_valid(_ring_vfx):
		_ring_vfx.modulate.a = 0.0
		_ring_vfx.scale = Vector2(0.4, 0.4)


func _commit_enchant_result() -> void:
	if not is_instance_valid(_combat) or _selected_slot.is_empty() or _selected_element == &"":
		return
	if _combat.has_method("set_skill_slot_element"):
		_combat.set_skill_slot_element(_selected_slot, _selected_element)
	_refresh_forge_slots_visual()


func _show_toast(message: String, accent_color: Color) -> void:
	if not is_instance_valid(_toast_label):
		return
	if is_instance_valid(_toast_tween):
		_toast_tween.kill()
	_toast_label.text = message
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.99, 0.92).lerp(accent_color, 0.32))
	_toast_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_toast_label.position.y = 14.0
	_toast_tween = create_tween()
	_toast_tween.set_parallel(true)
	_toast_tween.tween_property(_toast_label, "modulate:a", 1.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(_toast_label, "position:y", 0.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.chain().tween_interval(0.55)
	_toast_tween.chain().set_parallel(true)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_toast_tween.tween_property(_toast_label, "position:y", -10.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _on_forge_confirm_pressed() -> void:
	if _is_forging or _selected_element == &"" or _selected_slot.is_empty():
		return
	_is_forging = true
	_update_action_buttons_state()
	_reset_conduit_visual()

	var meta: Dictionary = ELEMENT_META.get(_selected_element, ELEMENT_META[&"fire"]) as Dictionary
	var elem_col: Color = meta["color"] as Color
	var track_w: float = maxf(_conduit_track.size.x - 4.0, 112.0)

	# 1. 左侧槽位轻微蓄能 + 中央导流能量光流高速注入右侧槽位 (0.00s -> 0.28s)
	_conduit_fill.color = Color(elem_col.r, elem_col.g, elem_col.b, 0.95)
	_conduit_fill.size.x = 0.0
	_conduit_head.modulate = Color(1.0, 0.98, 0.90, 1.0)
	_conduit_head.position.x = -14.0

	if is_instance_valid(_forge_tween):
		_forge_tween.kill()
	_forge_tween = create_tween()

	# 阶段 1：光流注入 (0.28s)
	_forge_tween.set_parallel(true)
	_forge_tween.tween_property(_left_slot_panel, "scale", Vector2(1.08, 1.08), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_forge_tween.tween_property(_left_slot_panel, "scale", Vector2.ONE, 0.16).set_delay(0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_forge_tween.tween_property(_conduit_fill, "size:x", track_w, 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	_forge_tween.tween_property(_conduit_head, "position:x", track_w - 10.0, 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)

	# 阶段 2：抵达瞬间 (0.28s) -> 白金转属性色强光闪烁 + 弹性缩放震动 (1.0 -> 1.24 -> 1.0) + 星芒粒子 + 光环扩散 + 「附魔成功！」浮层
	_forge_tween.chain().tween_callback(func() -> void:
		_trigger_impact_burst(elem_col))

	# 弹性震动与收尾等待，确保按钮锁定总计约 0.65s (0.28 + 0.37 = 0.65s)
	_forge_tween.set_parallel(true)
	_forge_tween.tween_property(_right_slot_panel, "scale", Vector2(1.24, 1.24), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_forge_tween.tween_property(_right_slot_panel, "scale", Vector2.ONE, 0.29).set_delay(0.08).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_forge_tween.tween_property(_conduit_fill, "color:a", 0.0, 0.24).set_delay(0.05)
	_forge_tween.tween_property(_conduit_head, "modulate:a", 0.0, 0.16)

	# 阶段 3：动画结束 (0.65s) 立即落盘属性并刷新战斗 HUD，解除锁定
	_forge_tween.chain().tween_callback(func() -> void:
		_commit_enchant_result()
		_reset_conduit_visual()
		_is_forging = false
		_update_action_buttons_state())


func _trigger_impact_burst(elem_col: Color) -> void:
	# 音效反馈（安全播放）
	if DisplayServer.get_name() != "headless":
		CombatSFX.play(self, &"ult_moon_shatter", 1.46, -6.5, 0.02)

	# 右侧技能槽白金 -> 属性色强光闪烁
	if is_instance_valid(_right_slot_flash) and _right_slot_flash_style != null:
		_right_slot_flash_style.bg_color = Color(1.0, 0.99, 0.92, 0.94)
		_right_slot_flash_style.border_color = Color(1.0, 1.0, 1.0, 1.0)
		_right_slot_flash.modulate = Color(1.0, 1.0, 1.0, 1.0)
		var f_tw: Tween = create_tween()
		f_tw.tween_property(_right_slot_flash_style, "bg_color", Color(elem_col.r, elem_col.g, elem_col.b, 0.72), 0.10)
		f_tw.parallel().tween_property(_right_slot_flash_style, "border_color", elem_col.lightened(0.25), 0.10)
		f_tw.tween_property(_right_slot_flash, "modulate:a", 0.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# 2D 扩散光环
	if is_instance_valid(_ring_vfx):
		_ring_vfx.scale = Vector2(0.42, 0.42)
		_ring_vfx.modulate = Color(1.0, 0.99, 0.90, 0.95)
		var r_tw: Tween = create_tween().set_parallel(true)
		r_tw.tween_property(_ring_vfx, "scale", Vector2(2.2, 2.2), 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		r_tw.tween_property(_ring_vfx, "modulate", Color(elem_col.r, elem_col.g, elem_col.b, 0.0), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# 2D 星芒粒子爆发
	if is_instance_valid(_star_particles):
		_star_particles.color = elem_col.lightened(0.18)
		_star_particles.restart()
		_star_particles.emitting = true

	# 上方弹出「附魔成功！」浮层
	_show_toast("附魔成功！", elem_col)
