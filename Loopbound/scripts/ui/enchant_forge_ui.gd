class_name EnchantForgeUI
extends CanvasLayer

## E 键灵兵附魔打造台模态界面（V1.3 去矩形通透版）：
## - 主底框采用成品雕花回纹祥云玄铁窗框（forge_window_frame.png）
## - 打开模态框瞬间自动隐藏底层战斗 HUD 与左上角试炼信息，关闭时恢复，彻底杜绝穿帮透字
## - 左栏（炽火石/天雷石/卸下附魔）与右栏（1~4 招式条）统一为斜切角半透明深墨暗金卡片，右侧 1~4 键标改为玄铁暗金徽标
## - 中栏双八角槽之间彻底移除实心黑矩形，改为无底色透明镂空的细古铜双轨导流槽，透出背后旋转圆阵，附魔时仅在细轨内涌出属性流光

const UIStyle: GDScript = preload("res://assets/ui/theme/loopbound_ui_style.gd")
const CALLIGRAPHY_FONT_PATH: String = "res://assets/fonts/MaShanZheng-Regular.ttf"

static var _calligraphy_font_cache: Font = null

const ELEMENT_META: Dictionary = {
	&"none": {
		"name": "无附魔",
		"short": "无",
		"color": Color(0.5490, 0.6275, 0.6902, 1.0),
		"core": Color(0.9255, 0.9059, 0.8627, 1.0),
		"desc": "未附魔常规兵势",
	},
	&"fire": {
		"name": "炽火",
		"stone_name": "炽火石",
		"short": "火",
		"color": Color(1.0, 0.4314, 0.0784, 1.0),
		"core": Color(1.0, 0.8235, 0.4902, 1.0),
		"desc": "蕴含炽烈火力，附带灼烧之效",
	},
	&"lightning": {
		"name": "天雷",
		"stone_name": "天雷石",
		"short": "雷",
		"color": Color(0.3412, 0.7686, 1.0, 1.0),
		"core": Color(0.9294, 0.9765, 1.0, 1.0),
		"desc": "蕴含天劫雷威，附带感电震击",
	},
	&"ice": {
		"name": "玄冰",
		"stone_name": "玄冰石",
		"short": "冰",
		"color": Color(0.5490, 0.9333, 0.9098, 1.0),
		"core": Color(0.9490, 1.0000, 1.0000, 1.0),
		"desc": "蕴含极寒霜力，凝滞脆裂破敌",
	},
	&"ink": {
		"name": "玄墨",
		"stone_name": "玄墨石",
		"short": "墨",
		"color": Color(0.7608, 0.7922, 0.8353, 1.0),
		"core": Color(0.9569, 0.9686, 0.9843, 1.0),
		"desc": "蕴含狂草玄墨，浓墨泼洒飞白破势",
	},
}

const AVAILABLE_STONES: Array[StringName] = [&"fire", &"lightning", &"ice", &"ink"]
const SLOTS: Array[String] = ["1", "2", "3", "4"]
const FORGE_ANIM_DURATION: float = 0.65

var _combat: Node = null
var _is_open: bool = false
var _is_forging: bool = false
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _hidden_hud_nodes: Array[CanvasItem] = []
var _hidden_hud_prev_visible: Dictionary = {}

var _selected_element: StringName = &""
var _selected_slot: String = ""

var _root: Control = null
var _window_root: Control = null
var _right_weapon_header: Label = null
var _rune_wheel_rect: TextureRect = null

# 左栏附魔石卡片
var _stone_buttons: Dictionary = {}
var _stone_card_mats: Dictionary = {}
var _unequip_btn: Button = null
var _unequip_card_mat: ShaderMaterial = null

# 中栏锻造区
var _left_slot_root: Control = null
var _left_slot_fx: TextureRect = null
var _left_slot_icon: TextureRect = null
var _left_slot_empty_lbl: Label = null
var _left_slot_caption: Label = null

var _conduit_track: Control = null
var _conduit_clip: Control = null
var _conduit_beam: TextureRect = null
var _conduit_head: TextureRect = null

var _right_slot_root: Control = null
var _right_slot_fx: TextureRect = null
var _right_slot_flash: TextureRect = null
var _right_slot_icon: TextureRect = null
var _right_slot_empty_lbl: Label = null
var _right_slot_caption: Label = null
var _right_slot_sub: Label = null
var _ring_vfx: TextureRect = null
var _star_particles: CPUParticles2D = null

var _forge_btn: Button = null
var _toast_label: Label = null

# 右栏 1~4 招式卡片
var _skill_buttons: Dictionary = {}
var _skill_card_mats: Dictionary = {}
var _skill_slot_icons: Dictionary = {}
var _skill_slot_fx: Dictionary = {}
var _skill_name_labels: Dictionary = {}
var _skill_elem_labels: Dictionary = {}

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


func _process(delta: float) -> void:
	if _is_open and is_instance_valid(_rune_wheel_rect):
		_rune_wheel_rect.rotation += delta * 0.055


func bind_combat(combat_node: Node) -> void:
	_combat = combat_node
	if _combat != null and _combat.has_signal("weapon_equipped"):
		if not _combat.weapon_equipped.is_connected(_on_weapon_equipped):
			_combat.weapon_equipped.connect(_on_weapon_equipped)
	_refresh_weapon_and_slots()


func bind_hud_nodes(nodes: Array[CanvasItem]) -> void:
	_hidden_hud_nodes.clear()
	for node: CanvasItem in nodes:
		if is_instance_valid(node) and not _hidden_hud_nodes.has(node):
			_hidden_hud_nodes.append(node)


func _collect_underlying_hud_nodes() -> Array[CanvasItem]:
	var result: Array[CanvasItem] = []
	for node: CanvasItem in _hidden_hud_nodes:
		if is_instance_valid(node) and not result.has(node):
			result.append(node)
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null and tree.current_scene != null:
			for target_name: String in ["CombatSkillHUD", "TrainingInfoPanel"]:
				var found: Node = tree.current_scene.find_child(target_name, true, false)
				if found is CanvasItem:
					var ci: CanvasItem = found as CanvasItem
					if is_instance_valid(ci) and not result.has(ci):
						result.append(ci)
	return result


func _set_underlying_hud_visible(show_hud: bool) -> void:
	var targets: Array[CanvasItem] = _collect_underlying_hud_nodes()
	if not show_hud:
		_hidden_hud_prev_visible.clear()
		for ci: CanvasItem in targets:
			var iid: int = ci.get_instance_id()
			_hidden_hud_prev_visible[iid] = ci.visible
			ci.visible = false
	else:
		for ci: CanvasItem in targets:
			var iid: int = ci.get_instance_id()
			var prev_vis: bool = bool(_hidden_hud_prev_visible.get(iid, true))
			ci.visible = prev_vis
		_hidden_hud_prev_visible.clear()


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
	_set_underlying_hud_visible(false)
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
	_window_root.pivot_offset = _window_root.size * 0.5
	_window_root.scale = Vector2(0.95, 0.95)
	_open_tween = create_tween().set_parallel(true)
	_open_tween.tween_property(_root, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(_window_root, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_panel() -> void:
	if not _is_open:
		return
	if _is_forging:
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
	_open_tween.tween_property(_window_root, "scale", Vector2(0.96, 0.96), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_open_tween.chain().tween_callback(func() -> void:
		if not _is_open:
			if is_instance_valid(_root):
				_root.visible = false
			_set_underlying_hud_visible(true))


func _on_weapon_equipped(_weapon_data: WeaponData) -> void:
	_refresh_weapon_and_slots()
	_refresh_forge_slots_visual()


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
			var cross: float = maxf(
				exp(-ax * 7.2) * clampf(1.0 - ay, 0.0, 1.0),
				exp(-ay * 7.2) * clampf(1.0 - ax, 0.0, 1.0)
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
			var band: float = exp(-pow((dist - 0.78) / 0.085, 2.0))
			var inner_glow: float = exp(-pow((dist - 0.66) / 0.16, 2.0)) * 0.30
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


static func _get_calligraphy_font() -> Font:
	if _calligraphy_font_cache != null:
		return _calligraphy_font_cache
	if ResourceLoader.exists(CALLIGRAPHY_FONT_PATH):
		var loaded: Resource = load(CALLIGRAPHY_FONT_PATH)
		if loaded is Font:
			_calligraphy_font_cache = loaded as Font
			return _calligraphy_font_cache
	var abs_path: String = ProjectSettings.globalize_path(CALLIGRAPHY_FONT_PATH)
	if FileAccess.file_exists(abs_path):
		var ff: FontFile = FontFile.new()
		if ff.load_dynamic_font(abs_path) == OK:
			ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
			_calligraphy_font_cache = ff
			return _calligraphy_font_cache
	return UIStyle.get_wuxia_font()


func _make_empty_button_styles(btn: Button) -> void:
	var empty: StyleBoxEmpty = StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	btn.add_theme_stylebox_override("focus", empty)
	btn.add_theme_stylebox_override("disabled", empty)


func _connect_soft_card_hover(btn: Button, card_mat: ShaderMaterial) -> void:
	btn.mouse_entered.connect(func() -> void:
		if not btn.disabled and card_mat != null:
			card_mat.set_shader_parameter("hover_amount", 0.85))
	btn.mouse_exited.connect(func() -> void:
		if card_mat != null:
			card_mat.set_shader_parameter("hover_amount", 0.0))


# ==============================================================================
# UI 构建（100% 成品底框与雕花卡片贴图驱动，严格对齐 ui_refs/03）
# ==============================================================================

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "ForgeModalRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = UIStyle.get_theme()
	add_child(_root)

	# 深墨半透明暗幕
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.024, 0.030, 0.042, 0.72)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	# 成品主窗框容器（1120 x 620，完美贴合 forge_window_frame.png 的回纹边框与祥云顶饰）
	_window_root = Control.new()
	_window_root.name = "ForgeWindow"
	_window_root.custom_minimum_size = Vector2(1120.0, 620.0)
	center.add_child(_window_root)

	var win_bg: TextureRect = TextureRect.new()
	win_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win_bg.texture = UIStyle.get_forge_window_frame_texture()
	win_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	win_bg.stretch_mode = TextureRect.STRETCH_SCALE
	win_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window_root.add_child(win_bg)

	# 顶栏标题「灵兵附魔台」（马善政毛笔楷书，精准落于成品底框两侧祥云雕饰正中央）
	var title_lbl: Label = UIStyle.make_label("灵兵附魔台", 34, UIStyle.COL_READY_GOLD, 3)
	var title_font: Font = _get_calligraphy_font()
	if title_font != null:
		title_lbl.add_theme_font_override("font", title_font)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.position = Vector2(420.0, 12.0)
	title_lbl.size = Vector2(280.0, 56.0)
	_window_root.add_child(title_lbl)

	# 右上角极简 [E / ESC] 关闭按钮
	var close_btn: Button = Button.new()
	close_btn.text = "[E / ESC] 关闭"
	close_btn.position = Vector2(944.0, 22.0)
	close_btn.size = Vector2(132.0, 34.0)
	close_btn.add_theme_font_size_override("font_size", 13)
	_make_empty_button_styles(close_btn)
	close_btn.add_theme_color_override("font_color", Color(0.86, 0.84, 0.78, 0.90))
	close_btn.add_theme_color_override("font_hover_color", UIStyle.COL_READY_GOLD)
	close_btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.98, 0.90, 1.0))
	close_btn.pressed.connect(close_panel)
	_window_root.add_child(close_btn)

	# 三栏主体（严格对齐成品底框中的两条暗金分隔线）
	var body_hbox: HBoxContainer = HBoxContainer.new()
	body_hbox.position = Vector2(36.0, 86.0)
	body_hbox.size = Vector2(1048.0, 502.0)
	body_hbox.add_theme_constant_override("separation", 22)
	_window_root.add_child(body_hbox)

	_build_left_stone_column(body_hbox)
	_build_center_forge_column(body_hbox)
	_build_right_skill_column(body_hbox)


func _build_left_stone_column(parent: Node) -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(288.0, 0.0)
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	parent.add_child(vbox)

	var head: Label = UIStyle.make_label("附魔石", 18, UIStyle.COL_IVORY_TEXT, 2)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(head)

	for elem: StringName in AVAILABLE_STONES:
		var meta: Dictionary = ELEMENT_META[elem] as Dictionary
		var elem_col: Color = meta["color"] as Color
		var core_col: Color = meta["core"] as Color

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(288.0, 86.0)
		_make_empty_button_styles(btn)

		# 斜切角半透明深墨暗金卡片（消除生硬实心矩形）
		var card_bg: ColorRect = ColorRect.new()
		card_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_bg.color = Color.WHITE
		card_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var card_mat: ShaderMaterial = UIStyle.create_soft_card_material(
			Vector2(288.0, 86.0),
			false,
			UIStyle.element_name_to_shader_id(elem),
			10.0
		)
		card_bg.material = card_mat
		btn.add_child(card_bg)
		_connect_soft_card_hover(btn, card_mat)

		var row: HBoxContainer = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 14.0
		row.offset_right = -14.0
		row.offset_top = 8.0
		row.offset_bottom = -8.0
		row.add_theme_constant_override("separation", 12)
		btn.add_child(row)

		# 成品八角槽 + 成品晶石贴图（八角 SDF 裁剪）+ 成品火/雷/冰/墨流光框
		var icon_sz: Vector2 = Vector2(62.0, 62.0)
		var icon_slot: Control = Control.new()
		icon_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_slot.custom_minimum_size = icon_sz
		icon_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon_slot)

		var base_tex: TextureRect = TextureRect.new()
		base_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		base_tex.texture = UIStyle.get_slot_base_texture()
		base_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		base_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		base_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		base_tex.offset_left = 6.0
		base_tex.offset_top = 6.0
		base_tex.offset_right = -6.0
		base_tex.offset_bottom = -6.0
		icon_slot.add_child(base_tex)

		var crystal_rect: TextureRect = TextureRect.new()
		crystal_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crystal_rect.texture = UIStyle.get_crystal_icon_texture(elem)
		crystal_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crystal_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crystal_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		crystal_rect.offset_left = 12.0
		crystal_rect.offset_top = 12.0
		crystal_rect.offset_right = -12.0
		crystal_rect.offset_bottom = -12.0
		crystal_rect.material = UIStyle.create_icon_cutout_material(UIStyle.SHAPE_OCTAGON, false, 0.24, 0.95, 0.025)
		icon_slot.add_child(crystal_rect)

		var fx_tex: TextureRect = TextureRect.new()
		fx_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fx_tex.texture = UIStyle.get_slot_element_fx_texture(elem)
		fx_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fx_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fx_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon_slot.add_child(fx_tex)

		var txt_col: VBoxContainer = VBoxContainer.new()
		txt_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_col.alignment = BoxContainer.ALIGNMENT_CENTER
		txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt_col.add_theme_constant_override("separation", 4)
		row.add_child(txt_col)

		var name_lbl: Label = UIStyle.make_label(String(meta["stone_name"]), 17, core_col.lerp(elem_col, 0.20), 2)
		txt_col.add_child(name_lbl)

		var desc_lbl: Label = UIStyle.make_label(String(meta["desc"]), 12, Color(0.80, 0.82, 0.84, 0.94), 1)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt_col.add_child(desc_lbl)

		btn.pressed.connect(_on_select_stone.bind(elem))
		vbox.add_child(btn)
		_stone_buttons[elem] = btn
		_stone_card_mats[elem] = card_mat

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	# 底部柔化斜切角半透明暗金次级按钮「卸下附魔」
	var unequip_center: CenterContainer = CenterContainer.new()
	vbox.add_child(unequip_center)

	var unequip_wrap: Control = Control.new()
	unequip_wrap.custom_minimum_size = Vector2(182.0, 44.0)
	unequip_center.add_child(unequip_wrap)

	var unequip_bg: ColorRect = ColorRect.new()
	unequip_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unequip_bg.color = Color.WHITE
	unequip_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_unequip_card_mat = UIStyle.create_soft_card_material(Vector2(182.0, 44.0), false, UIStyle.ELEM_NONE, 8.0)
	unequip_bg.material = _unequip_card_mat
	unequip_wrap.add_child(unequip_bg)

	_unequip_btn = Button.new()
	_unequip_btn.text = "卸下附魔"
	_unequip_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_unequip_btn.add_theme_font_size_override("font_size", 15)
	_make_empty_button_styles(_unequip_btn)
	_unequip_btn.add_theme_color_override("font_color", UIStyle.COL_IVORY_TEXT)
	_unequip_btn.add_theme_color_override("font_hover_color", UIStyle.COL_READY_GOLD)
	_unequip_btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.98, 0.90, 1.0))
	_unequip_btn.add_theme_color_override("font_disabled_color", Color(UIStyle.COL_MUTED_GRAY.r, UIStyle.COL_MUTED_GRAY.g, UIStyle.COL_MUTED_GRAY.b, 0.72))
	_unequip_btn.add_theme_color_override("font_outline_color", Color(0.025, 0.030, 0.040, 0.94))
	_unequip_btn.add_theme_constant_override("outline_size", 2)
	_connect_soft_card_hover(_unequip_btn, _unequip_card_mat)
	_unequip_btn.pressed.connect(_on_unequip_pressed)
	unequip_wrap.add_child(_unequip_btn)


func _build_center_forge_column(parent: Node) -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 8)
	parent.add_child(vbox)

	var toast_holder: Control = Control.new()
	toast_holder.custom_minimum_size = Vector2(0.0, 32.0)
	toast_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(toast_holder)

	_toast_label = UIStyle.make_label("附魔成功！", 20, UIStyle.COL_READY_GOLD, 3)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_toast_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
	toast_holder.add_child(_toast_label)

	var stage_holder: Control = Control.new()
	stage_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_holder.custom_minimum_size = Vector2(416.0, 356.0)
	vbox.add_child(stage_holder)

	# 成品雕纹古铜圆阵底纹（缓慢旋转，精准衬托双大号古铜重槽）
	_rune_wheel_rect = TextureRect.new()
	_rune_wheel_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rune_wheel_rect.texture = UIStyle.get_forge_rune_circle_texture()
	_rune_wheel_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rune_wheel_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_rune_wheel_rect.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_rune_wheel_rect.offset_left = -182.0
	_rune_wheel_rect.offset_top = -182.0
	_rune_wheel_rect.offset_right = 182.0
	_rune_wheel_rect.offset_bottom = 182.0
	_rune_wheel_rect.pivot_offset = Vector2(182.0, 182.0)
	_rune_wheel_rect.modulate = Color(1.0, 0.96, 0.88, 0.78)
	stage_holder.add_child(_rune_wheel_rect)

	var stage_center: CenterContainer = CenterContainer.new()
	stage_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage_holder.add_child(stage_center)

	var forge_row: HBoxContainer = HBoxContainer.new()
	forge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	forge_row.add_theme_constant_override("separation", 0)
	stage_center.add_child(forge_row)

	# 左侧大号成品四尖角古铜重槽（附魔石槽）
	var left_col: VBoxContainer = VBoxContainer.new()
	left_col.alignment = BoxContainer.ALIGNMENT_BEGIN
	left_col.add_theme_constant_override("separation", 2)
	forge_row.add_child(left_col)

	var big_slot_sz: Vector2 = Vector2(146.0, 146.0)
	_left_slot_root = Control.new()
	_left_slot_root.name = "LeftStoneSlot"
	_left_slot_root.custom_minimum_size = big_slot_sz
	_left_slot_root.pivot_offset = big_slot_sz * 0.5
	left_col.add_child(_left_slot_root)

	var left_base: TextureRect = TextureRect.new()
	left_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_base.texture = UIStyle.get_forge_big_slot_frame_texture()
	left_base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left_base.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	left_base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_left_slot_root.add_child(left_base)

	_left_slot_icon = TextureRect.new()
	_left_slot_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_slot_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_left_slot_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_left_slot_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_left_slot_icon.offset_left = 30.0
	_left_slot_icon.offset_top = 30.0
	_left_slot_icon.offset_right = -30.0
	_left_slot_icon.offset_bottom = -30.0
	_left_slot_icon.material = UIStyle.create_icon_cutout_material(UIStyle.SHAPE_OCTAGON, false, 0.24, 0.95, 0.025)
	_left_slot_icon.visible = false
	_left_slot_root.add_child(_left_slot_icon)

	_left_slot_empty_lbl = UIStyle.make_label("◇", 30, Color(UIStyle.COL_ANTIQUE_GOLD.r, UIStyle.COL_ANTIQUE_GOLD.g, UIStyle.COL_ANTIQUE_GOLD.b, 0.56), 2)
	_left_slot_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_slot_empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_left_slot_empty_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_left_slot_root.add_child(_left_slot_empty_lbl)

	_left_slot_fx = TextureRect.new()
	_left_slot_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_slot_fx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_left_slot_fx.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_left_slot_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_left_slot_fx.offset_left = 4.0
	_left_slot_fx.offset_top = 4.0
	_left_slot_fx.offset_right = -4.0
	_left_slot_fx.offset_bottom = -4.0
	_left_slot_fx.visible = false
	_left_slot_root.add_child(_left_slot_fx)

	_left_slot_caption = UIStyle.make_label("选择附魔石", 13, UIStyle.COL_MUTED_GRAY, 2)
	_left_slot_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_col.add_child(_left_slot_caption)

	var left_sub_pad: Control = Control.new()
	left_sub_pad.custom_minimum_size = Vector2(0.0, 18.0)
	left_sub_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(left_sub_pad)

	# 中央无底色透明镂空细古铜双轨导流槽（彻底删除实心黑矩形，完全透出背后旋转圆阵纹路）
	var conduit_wrap: Control = Control.new()
	conduit_wrap.custom_minimum_size = Vector2(118.0, 186.0)
	conduit_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	forge_row.add_child(conduit_wrap)

	_conduit_track = Control.new()
	_conduit_track.position = Vector2(-10.0, 64.0)
	_conduit_track.size = Vector2(138.0, 18.0)
	_conduit_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	conduit_wrap.add_child(_conduit_track)

	var rail_lines: TextureRect = TextureRect.new()
	rail_lines.name = "HollowBronzeDualRails"
	rail_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_lines.texture = UIStyle.get_horizontal_bronze_rail_texture(144, 18)
	rail_lines.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rail_lines.stretch_mode = TextureRect.STRETCH_SCALE
	rail_lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_conduit_track.add_child(rail_lines)

	_conduit_clip = Control.new()
	_conduit_clip.clip_contents = true
	_conduit_clip.position = Vector2(0.0, 3.0)
	_conduit_clip.size = Vector2(0.0, 12.0)
	_conduit_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_conduit_track.add_child(_conduit_clip)

	var beam_add_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	beam_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_conduit_beam = TextureRect.new()
	_conduit_beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_conduit_beam.texture = UIStyle.get_conduit_beam_texture(&"fire")
	_conduit_beam.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_conduit_beam.stretch_mode = TextureRect.STRETCH_SCALE
	_conduit_beam.position = Vector2.ZERO
	_conduit_beam.size = Vector2(138.0, 12.0)
	_conduit_beam.material = beam_add_mat
	_conduit_beam.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_conduit_clip.add_child(_conduit_beam)

	_conduit_head = TextureRect.new()
	_conduit_head.texture = _glow_dot_tex
	_conduit_head.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_conduit_head.size = Vector2(28.0, 28.0)
	_conduit_head.position = Vector2(-14.0, -5.0)
	_conduit_head.material = beam_add_mat
	_conduit_head.modulate = Color(1.0, 0.98, 0.90, 0.0)
	_conduit_track.add_child(_conduit_head)

	# 右侧大号成品四尖角古铜重槽（招式槽）
	var right_col: VBoxContainer = VBoxContainer.new()
	right_col.alignment = BoxContainer.ALIGNMENT_BEGIN
	right_col.add_theme_constant_override("separation", 2)
	forge_row.add_child(right_col)

	_right_slot_root = Control.new()
	_right_slot_root.name = "RightSkillSlot"
	_right_slot_root.custom_minimum_size = big_slot_sz
	_right_slot_root.pivot_offset = big_slot_sz * 0.5
	right_col.add_child(_right_slot_root)

	var right_base: TextureRect = TextureRect.new()
	right_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_base.texture = UIStyle.get_forge_big_slot_frame_texture()
	right_base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	right_base.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	right_base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_right_slot_root.add_child(right_base)

	_right_slot_icon = TextureRect.new()
	_right_slot_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_slot_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_right_slot_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_right_slot_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_right_slot_icon.offset_left = 32.0
	_right_slot_icon.offset_top = 32.0
	_right_slot_icon.offset_right = -32.0
	_right_slot_icon.offset_bottom = -32.0
	_right_slot_icon.material = UIStyle.create_icon_cutout_material(UIStyle.SHAPE_OCTAGON, false, 0.24, 0.95, 0.025)
	_right_slot_icon.visible = false
	_right_slot_root.add_child(_right_slot_icon)

	_right_slot_empty_lbl = UIStyle.make_label("?", 28, Color(UIStyle.COL_ANTIQUE_GOLD.r, UIStyle.COL_ANTIQUE_GOLD.g, UIStyle.COL_ANTIQUE_GOLD.b, 0.56), 2)
	_right_slot_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_right_slot_empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_right_slot_empty_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_right_slot_root.add_child(_right_slot_empty_lbl)

	_right_slot_fx = TextureRect.new()
	_right_slot_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_slot_fx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_right_slot_fx.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_right_slot_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_right_slot_fx.offset_left = 4.0
	_right_slot_fx.offset_top = 4.0
	_right_slot_fx.offset_right = -4.0
	_right_slot_fx.offset_bottom = -4.0
	_right_slot_fx.visible = false
	_right_slot_root.add_child(_right_slot_fx)

	_right_slot_flash = TextureRect.new()
	_right_slot_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_slot_flash.texture = UIStyle.get_slot_ready_flash_texture()
	_right_slot_flash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_right_slot_flash.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_right_slot_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_right_slot_flash.offset_left = -10.0
	_right_slot_flash.offset_top = -10.0
	_right_slot_flash.offset_right = 10.0
	_right_slot_flash.offset_bottom = 10.0
	_right_slot_flash.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_right_slot_root.add_child(_right_slot_flash)

	_ring_vfx = TextureRect.new()
	_ring_vfx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring_vfx.texture = _ring_tex
	_ring_vfx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ring_vfx.size = Vector2(160.0, 160.0)
	_ring_vfx.position = Vector2(-7.0, -7.0)
	_ring_vfx.pivot_offset = Vector2(80.0, 80.0)
	_ring_vfx.scale = Vector2(0.4, 0.4)
	_ring_vfx.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_right_slot_root.add_child(_ring_vfx)

	_star_particles = CPUParticles2D.new()
	_star_particles.position = big_slot_sz * 0.5
	_star_particles.emitting = false
	_star_particles.one_shot = true
	_star_particles.amount = 26
	_star_particles.lifetime = 0.45
	_star_particles.explosiveness = 0.94
	_star_particles.texture = _star_tex
	_star_particles.spread = 180.0
	_star_particles.gravity = Vector2.ZERO
	_star_particles.initial_velocity_min = 90.0
	_star_particles.initial_velocity_max = 210.0
	_star_particles.damping_min = 180.0
	_star_particles.damping_max = 260.0
	_star_particles.scale_amount_min = 0.42
	_star_particles.scale_amount_max = 0.96
	var p_curve: Curve = Curve.new()
	p_curve.add_point(Vector2(0.0, 0.2))
	p_curve.add_point(Vector2(0.18, 1.1))
	p_curve.add_point(Vector2(1.0, 0.0))
	_star_particles.scale_amount_curve = p_curve
	var p_grad: Gradient = Gradient.new()
	p_grad.offsets = PackedFloat32Array([0.0, 0.25, 0.72, 1.0])
	p_grad.colors = PackedColorArray([
		Color(1.0, 0.99, 0.92, 1.0),
		Color(1.0, 1.0, 1.0, 0.95),
		Color(1.0, 1.0, 1.0, 0.50),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_star_particles.color_ramp = p_grad
	_right_slot_root.add_child(_star_particles)

	_right_slot_caption = UIStyle.make_label("选择招式槽", 13, UIStyle.COL_MUTED_GRAY, 2)
	_right_slot_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right_col.add_child(_right_slot_caption)

	_right_slot_sub = UIStyle.make_label("", 11, UIStyle.COL_COLD_STEEL, 1)
	_right_slot_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right_col.add_child(_right_slot_sub)

	# 底部成品雕花古铜切角主操作按钮「附魔」
	var btn_center: CenterContainer = CenterContainer.new()
	vbox.add_child(btn_center)

	_forge_btn = Button.new()
	_forge_btn.name = "ConfirmForgeButton"
	_forge_btn.text = "附  魔"
	_forge_btn.custom_minimum_size = Vector2(248.0, 65.0)
	_forge_btn.disabled = true
	var forge_btn_font: Font = _get_calligraphy_font()
	if forge_btn_font != null:
		_forge_btn.add_theme_font_override("font", forge_btn_font)
	_forge_btn.add_theme_font_size_override("font_size", 26)
	UIStyle.apply_three_state_button(_forge_btn, true)
	_forge_btn.pressed.connect(_on_forge_confirm_pressed)
	btn_center.add_child(_forge_btn)


func _build_right_skill_column(parent: Node) -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(296.0, 0.0)
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	parent.add_child(vbox)

	_right_weapon_header = UIStyle.make_label("长剑 · 招式", 18, UIStyle.COL_IVORY_TEXT, 2)
	_right_weapon_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_right_weapon_header)

	for i: int in range(SLOTS.size()):
		var slot: String = SLOTS[i]
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(296.0, 92.0)
		_make_empty_button_styles(btn)

		# 斜切角半透明深墨暗金招式卡（向右微偏以让左侧八角招式槽半叠突出，告别实心硬矩形）
		var card_bg: ColorRect = ColorRect.new()
		card_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_bg.color = Color.WHITE
		card_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		card_bg.offset_left = 34.0
		card_bg.offset_top = 4.0
		card_bg.offset_bottom = -4.0
		var card_mat: ShaderMaterial = UIStyle.create_soft_card_material(Vector2(262.0, 84.0), false, UIStyle.ELEM_NONE, 10.0)
		card_bg.material = card_mat
		btn.add_child(card_bg)
		_connect_soft_card_hover(btn, card_mat)

		var row: HBoxContainer = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 0.0
		row.offset_right = -14.0
		row.offset_top = 0.0
		row.offset_bottom = 0.0
		row.add_theme_constant_override("separation", 10)
		btn.add_child(row)

		# 左侧突出叠放的成品八角招式槽（冷钢底 + 八角 SDF 裁剪剑/刀图标 + 火焰/纯蓝白雷电外框）
		var icon_sz: Vector2 = Vector2(84.0, 84.0)
		var icon_slot: Control = Control.new()
		icon_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_slot.custom_minimum_size = icon_sz
		icon_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon_slot)

		var base_tex: TextureRect = TextureRect.new()
		base_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		base_tex.texture = UIStyle.get_slot_base_texture()
		base_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		base_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		base_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		base_tex.offset_left = 7.0
		base_tex.offset_top = 7.0
		base_tex.offset_right = -7.0
		base_tex.offset_bottom = -7.0
		icon_slot.add_child(base_tex)

		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.texture = UIStyle.get_skill_icon_texture(i + 1, &"straight_sword")
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon_rect.offset_left = 17.0
		icon_rect.offset_top = 17.0
		icon_rect.offset_right = -17.0
		icon_rect.offset_bottom = -17.0
		icon_rect.material = UIStyle.create_icon_cutout_material(UIStyle.SHAPE_OCTAGON, false, 0.24, 0.95, 0.025)
		icon_slot.add_child(icon_rect)

		var slot_fx: TextureRect = TextureRect.new()
		slot_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_fx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot_fx.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		slot_fx.visible = false
		icon_slot.add_child(slot_fx)

		var txt_col: VBoxContainer = VBoxContainer.new()
		txt_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_col.alignment = BoxContainer.ALIGNMENT_CENTER
		txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt_col.add_theme_constant_override("separation", 5)
		row.add_child(txt_col)

		var top_line: HBoxContainer = HBoxContainer.new()
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_theme_constant_override("separation", 7)
		txt_col.add_child(top_line)

		# 右侧 1~4 键标同样取消纯白实心方块，改为深玄铁暗金徽标
		var key_box: PanelContainer = UIStyle.make_keycap_badge(slot, 22.0)
		top_line.add_child(key_box)

		var name_lbl: Label = UIStyle.make_label("招式", 16, UIStyle.COL_IVORY_TEXT, 2)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_line.add_child(name_lbl)

		var elem_lbl: Label = UIStyle.make_label("无附魔", 12, Color(0.72, 0.75, 0.78, 0.90), 1)
		txt_col.add_child(elem_lbl)

		btn.pressed.connect(_on_select_skill_slot.bind(slot))
		vbox.add_child(btn)
		_skill_buttons[slot] = btn
		_skill_card_mats[slot] = card_mat
		_skill_slot_icons[slot] = icon_rect
		_skill_slot_fx[slot] = slot_fx
		_skill_name_labels[slot] = name_lbl
		_skill_elem_labels[slot] = elem_lbl


# ==============================================================================
# 数据刷新与视觉状态同步
# ==============================================================================

func _get_current_weapon_id() -> StringName:
	if is_instance_valid(_combat):
		if _combat.has_method("get_current_weapon_id"):
			return UIStyle.normalize_weapon_id(_combat.get_current_weapon_id())
		if _combat.has_method("get_current_weapon_name"):
			return UIStyle.normalize_weapon_id(_combat.get_current_weapon_name())
	return &"straight_sword"


func _refresh_weapon_and_slots() -> void:
	if not is_instance_valid(_combat):
		return
	var wid: StringName = _get_current_weapon_id()
	if is_instance_valid(_right_weapon_header):
		_right_weapon_header.text = "%s · 招式" % UIStyle.get_plain_weapon_name(wid)

	for i: int in range(SLOTS.size()):
		var slot: String = SLOTS[i]
		var elem: StringName = _combat.get_skill_slot_element(slot) if _combat.has_method("get_skill_slot_element") else &"none"
		var skill_name: String = String(_combat.get_skill_slot_display_name(slot)) if _combat.has_method("get_skill_slot_display_name") else ("招式 " + slot)
		var meta: Dictionary = ELEMENT_META.get(elem, ELEMENT_META[&"none"]) as Dictionary
		var elem_col: Color = meta["color"] as Color

		var icon_rect: TextureRect = _skill_slot_icons.get(slot, null) as TextureRect
		if is_instance_valid(icon_rect):
			icon_rect.texture = UIStyle.get_skill_icon_texture(i + 1, wid)
			if elem == &"ice":
				icon_rect.modulate = Color(0.68, 1.02, 0.98, 1.0)
			elif elem == &"ink":
				icon_rect.modulate = Color(0.84, 0.87, 0.92, 1.0)
			else:
				icon_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)

		var fx_rect: TextureRect = _skill_slot_fx.get(slot, null) as TextureRect
		if is_instance_valid(fx_rect):
			var fx_tex: Texture2D = UIStyle.get_slot_element_fx_texture(elem)
			fx_rect.texture = fx_tex
			fx_rect.visible = (fx_tex != null)

		var name_lbl: Label = _skill_name_labels.get(slot, null) as Label
		if is_instance_valid(name_lbl):
			name_lbl.text = skill_name

		var elem_lbl: Label = _skill_elem_labels.get(slot, null) as Label
		if is_instance_valid(elem_lbl):
			elem_lbl.text = ("已附魔：" + String(meta["name"])) if elem != &"none" else "无附魔"
			elem_lbl.add_theme_color_override("font_color", elem_col.lightened(0.18) if elem != &"none" else Color(0.72, 0.75, 0.78, 0.90))

		var card_mat: ShaderMaterial = _skill_card_mats.get(slot, null) as ShaderMaterial
		if card_mat != null:
			var is_sel: bool = (_selected_slot == slot)
			var shader_elem: int = UIStyle.element_name_to_shader_id(elem)
			card_mat.set_shader_parameter("bg_color", Color(0.082, 0.088, 0.106, 0.82 if is_sel else 0.66))
			card_mat.set_shader_parameter("border_color", UIStyle.COL_READY_GOLD if is_sel else Color(UIStyle.COL_ANTIQUE_GOLD.r, UIStyle.COL_ANTIQUE_GOLD.g, UIStyle.COL_ANTIQUE_GOLD.b, 0.58))
			card_mat.set_shader_parameter("inner_border_color", Color(UIStyle.COL_ANTIQUE_GOLD.r, UIStyle.COL_ANTIQUE_GOLD.g, UIStyle.COL_ANTIQUE_GOLD.b, 0.46 if is_sel else 0.20))
			card_mat.set_shader_parameter("element_type", shader_elem if shader_elem != UIStyle.ELEM_NONE else (UIStyle.ELEM_GOLD if is_sel else UIStyle.ELEM_NONE))
			card_mat.set_shader_parameter("glow_strength", 0.75 if is_sel else (0.28 if shader_elem != UIStyle.ELEM_NONE else 0.08))


func _refresh_forge_slots_visual() -> void:
	for elem: StringName in AVAILABLE_STONES:
		var card_mat: ShaderMaterial = _stone_card_mats.get(elem, null) as ShaderMaterial
		if card_mat != null:
			var is_sel: bool = (_selected_element == elem)
			card_mat.set_shader_parameter("bg_color", Color(0.082, 0.088, 0.106, 0.82 if is_sel else 0.66))
			card_mat.set_shader_parameter("border_color", UIStyle.COL_READY_GOLD if is_sel else Color(UIStyle.COL_ANTIQUE_GOLD.r, UIStyle.COL_ANTIQUE_GOLD.g, UIStyle.COL_ANTIQUE_GOLD.b, 0.58))
			card_mat.set_shader_parameter("inner_border_color", Color(UIStyle.COL_ANTIQUE_GOLD.r, UIStyle.COL_ANTIQUE_GOLD.g, UIStyle.COL_ANTIQUE_GOLD.b, 0.46 if is_sel else 0.20))
			card_mat.set_shader_parameter("element_type", UIStyle.element_name_to_shader_id(elem))
			card_mat.set_shader_parameter("glow_strength", 0.85 if is_sel else 0.18)

	# 中栏左槽（附魔石）
	if _selected_element != &"" and ELEMENT_META.has(_selected_element):
		var meta: Dictionary = ELEMENT_META[_selected_element] as Dictionary
		var col: Color = meta["core"] as Color
		_left_slot_icon.texture = UIStyle.get_crystal_icon_texture(_selected_element)
		_left_slot_icon.visible = true
		_left_slot_empty_lbl.visible = false
		var fx_tex: Texture2D = UIStyle.get_slot_element_fx_texture(_selected_element)
		_left_slot_fx.texture = fx_tex
		_left_slot_fx.visible = (fx_tex != null)
		_left_slot_caption.text = String(meta.get("stone_name", meta["name"]))
		_left_slot_caption.add_theme_color_override("font_color", col)
	else:
		_left_slot_icon.visible = false
		_left_slot_empty_lbl.visible = true
		_left_slot_fx.visible = false
		_left_slot_caption.text = "选择附魔石"
		_left_slot_caption.add_theme_color_override("font_color", UIStyle.COL_MUTED_GRAY)

	# 中栏右槽（招式）
	var wid: StringName = _get_current_weapon_id()
	if not _selected_slot.is_empty() and is_instance_valid(_combat):
		var elem: StringName = _combat.get_skill_slot_element(_selected_slot) if _combat.has_method("get_skill_slot_element") else &"none"
		var skill_name: String = String(_combat.get_skill_slot_display_name(_selected_slot)) if _combat.has_method("get_skill_slot_display_name") else ("招式 " + _selected_slot)
		var meta: Dictionary = ELEMENT_META.get(elem, ELEMENT_META[&"none"]) as Dictionary
		var col: Color = meta["color"] as Color
		var slot_idx: int = clampi(int(_selected_slot), 1, 4)
		_right_slot_icon.texture = UIStyle.get_skill_icon_texture(slot_idx, wid)
		_right_slot_icon.modulate = Color(0.68, 1.02, 0.98, 1.0) if elem == &"ice" else (Color(0.84, 0.87, 0.92, 1.0) if elem == &"ink" else Color(1.0, 1.0, 1.0, 1.0))
		_right_slot_icon.visible = true
		_right_slot_empty_lbl.visible = false
		var rfx: Texture2D = UIStyle.get_slot_element_fx_texture(elem)
		_right_slot_fx.texture = rfx
		_right_slot_fx.visible = (rfx != null)
		_right_slot_caption.text = "[%s] %s" % [_selected_slot, skill_name]
		_right_slot_caption.add_theme_color_override("font_color", UIStyle.COL_IVORY_TEXT)
		_right_slot_sub.text = ("当前：" + String(meta["name"])) if elem != &"none" else "当前：无附魔"
		_right_slot_sub.add_theme_color_override("font_color", col if elem != &"none" else UIStyle.COL_MUTED_GRAY)
	else:
		_right_slot_icon.visible = false
		_right_slot_empty_lbl.visible = true
		_right_slot_fx.visible = false
		_right_slot_caption.text = "选择招式槽"
		_right_slot_caption.add_theme_color_override("font_color", UIStyle.COL_MUTED_GRAY)
		_right_slot_sub.text = ""

	_refresh_weapon_and_slots()
	_update_action_buttons_state()


func _update_action_buttons_state() -> void:
	var can_forge: bool = (not _is_forging) and (_selected_element != &"") and (not _selected_slot.is_empty())
	if is_instance_valid(_forge_btn):
		_forge_btn.disabled = not can_forge
	if is_instance_valid(_unequip_btn):
		var unequip_disabled: bool = _is_forging or _selected_slot.is_empty()
		_unequip_btn.disabled = unequip_disabled
		if _unequip_card_mat != null:
			_unequip_card_mat.set_shader_parameter("disabled_amount", 1.0 if unequip_disabled else 0.0)
			if unequip_disabled:
				_unequip_card_mat.set_shader_parameter("hover_amount", 0.0)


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
	_show_toast("已卸下附魔", UIStyle.COL_COLD_STEEL)


func _reset_conduit_visual() -> void:
	if is_instance_valid(_conduit_clip):
		_conduit_clip.size.x = 0.0
	if is_instance_valid(_conduit_beam):
		_conduit_beam.modulate.a = 0.0
	if is_instance_valid(_conduit_head):
		_conduit_head.position.x = -14.0
		_conduit_head.modulate.a = 0.0
	if is_instance_valid(_right_slot_flash):
		_right_slot_flash.modulate.a = 0.0
	if is_instance_valid(_right_slot_root):
		_right_slot_root.scale = Vector2.ONE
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
	_toast_label.add_theme_color_override("font_color", UIStyle.COL_READY_GOLD.lerp(accent_color, 0.35))
	_toast_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_toast_label.position.y = 10.0
	_toast_tween = create_tween()
	_toast_tween.set_parallel(true)
	_toast_tween.tween_property(_toast_label, "modulate:a", 1.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(_toast_label, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.chain().tween_interval(0.55)
	_toast_tween.chain().set_parallel(true)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_toast_tween.tween_property(_toast_label, "position:y", -8.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# ==============================================================================
# 0.65s 附魔成功演出动画（成品能量导流束 + 右槽亮金强闪弹性震动 + 光环星芒）
# ==============================================================================

func _on_forge_confirm_pressed() -> void:
	if _is_forging or _selected_element == &"" or _selected_slot.is_empty():
		return
	_is_forging = true
	_update_action_buttons_state()
	_reset_conduit_visual()

	var elem_col: Color = UIStyle.get_element_edge_color(_selected_element)
	var core_col: Color = UIStyle.get_element_core_color(_selected_element)
	var track_w: float = maxf(_conduit_track.size.x, 138.0)

	_conduit_beam.texture = UIStyle.get_conduit_beam_texture(_selected_element)
	_conduit_beam.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_conduit_clip.size.x = 0.0
	_conduit_head.modulate = Color(core_col.r, core_col.g, core_col.b, 1.0)
	_conduit_head.position.x = -14.0

	if is_instance_valid(_forge_tween):
		_forge_tween.kill()
	_forge_tween = create_tween()

	_forge_tween.set_parallel(true)
	_forge_tween.tween_property(_left_slot_root, "scale", Vector2(1.07, 1.07), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_forge_tween.tween_property(_left_slot_root, "scale", Vector2.ONE, 0.16).set_delay(0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_forge_tween.tween_property(_conduit_clip, "size:x", track_w, 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	_forge_tween.tween_property(_conduit_head, "position:x", track_w - 16.0, 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)

	_forge_tween.chain().tween_callback(func() -> void:
		_trigger_impact_burst(elem_col, core_col))

	_forge_tween.set_parallel(true)
	_forge_tween.tween_property(_right_slot_root, "scale", Vector2(1.22, 1.22), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_forge_tween.tween_property(_right_slot_root, "scale", Vector2.ONE, 0.29).set_delay(0.08).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_forge_tween.tween_property(_conduit_beam, "modulate:a", 0.0, 0.22).set_delay(0.05)
	_forge_tween.tween_property(_conduit_head, "modulate:a", 0.0, 0.15)

	_forge_tween.chain().tween_callback(func() -> void:
		_commit_enchant_result()
		_reset_conduit_visual()
		_is_forging = false
		_update_action_buttons_state())


func _trigger_impact_burst(elem_col: Color, core_col: Color) -> void:
	if DisplayServer.get_name() != "headless":
		CombatSFX.play(self, &"ult_moon_shatter", 1.46, -6.5, 0.02)

	var rfx: Texture2D = UIStyle.get_slot_element_fx_texture(_selected_element)
	if is_instance_valid(_right_slot_fx):
		_right_slot_fx.texture = rfx
		_right_slot_fx.visible = (rfx != null)

	if is_instance_valid(_right_slot_flash):
		_right_slot_flash.modulate = Color(1.0, 1.0, 1.0, 1.0)
		var f_tw: Tween = create_tween()
		f_tw.tween_property(_right_slot_flash, "modulate:a", 0.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if is_instance_valid(_ring_vfx):
		_ring_vfx.scale = Vector2(0.45, 0.45)
		_ring_vfx.modulate = Color(core_col.r, core_col.g, core_col.b, 0.92)
		var r_tw: Tween = create_tween().set_parallel(true)
		r_tw.tween_property(_ring_vfx, "scale", Vector2(2.05, 2.05), 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		r_tw.tween_property(_ring_vfx, "modulate", Color(elem_col.r, elem_col.g, elem_col.b, 0.0), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if is_instance_valid(_star_particles):
		_star_particles.color = core_col
		_star_particles.restart()
		_star_particles.emitting = true

	_show_toast("附魔成功！", elem_col)
