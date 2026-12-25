class_name RunSummaryOverlay
extends CanvasLayer

## 局终结算页（通关「破境功成」 / 阵亡「身陨秘境」）：
## - 100% 复用 bg_ink_vignette.png、banner_scroll.png、badge_*.png 与成品三态按钮贴图
## - 严禁使用 StyleBoxFlat / ColorRect 充当卡片或弹窗背景

signal return_to_courtyard_requested()
signal restart_run_requested()

const UIStyle: GDScript = preload("res://assets/ui/theme/loopbound_ui_style.gd")
const BACKDROP_BLUR_SHADER: Shader = preload("res://assets/shaders/ui/enchant_backdrop_blur.gdshader")
const CALLIGRAPHY_FONT_PATH: String = "res://assets/fonts/MaShanZheng-Regular.ttf"

static var _calligraphy_font_cache: Font = null

var _root: Control = null
var _title_label: Label = null
var _stage_label: Label = null
var _weapon_label: Label = null
var _resonance_label: Label = null
var _badges_row: HBoxContainer = null
var _courtyard_btn: Button = null
var _restart_btn: Button = null


func _ready() -> void:
	name = "RunSummaryOverlay"
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_root.visible = false


func show_summary(
	victory: bool,
	stage_title: String,
	weapon_id: StringName,
	locked_elements: Array[StringName],
	resonance_text: String
) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_title_label.text = "破境功成" if victory else "身陨秘境"
	_title_label.add_theme_color_override(
		"font_color",
		UIStyle.COL_READY_GOLD if victory else Color(0.88, 0.36, 0.30, 1.0)
	)
	_stage_label.text = "止步层境：%s" % stage_title if not victory else "已破全境：%s" % stage_title
	_weapon_label.text = "所执兵器：%s" % UIStyle.get_plain_weapon_name(weapon_id)
	_resonance_label.text = "灵蕴组合：%s" % resonance_text

	for child: Node in _badges_row.get_children():
		child.queue_free()
	for elem: StringName in locked_elements:
		var btex: Texture2D = UIStyle.get_enchant_badge_texture(elem)
		if btex == null:
			continue
		var icon: TextureRect = TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = btex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(64.0, 64.0)
		_badges_row.add_child(icon)

	_root.visible = true
	_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(_root, "modulate:a", 1.0, 0.40).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func hide_summary() -> void:
	if is_instance_valid(_root):
		_root.visible = false


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "RunSummaryRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = UIStyle.get_theme()
	add_child(_root)

	# 半透明压暗 + 轻模糊底幕
	var blur_bg: ColorRect = ColorRect.new()
	blur_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blur_bg.color = Color.WHITE
	var blur_mat: ShaderMaterial = ShaderMaterial.new()
	blur_mat.shader = BACKDROP_BLUR_SHADER
	blur_mat.set_shader_parameter("dim_amount", 0.68)
	blur_bg.material = blur_mat
	_root.add_child(blur_bg)

	# 成品水墨暗角幕布
	var vignette: TextureRect = TextureRect.new()
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.texture = UIStyle.get_enchant_ink_vignette_texture()
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(vignette)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)

	# 顶部标题卷轴底条（banner_scroll.png）
	var banner_wrap: Control = Control.new()
	banner_wrap.custom_minimum_size = Vector2(680.0, 130.0)
	vbox.add_child(banner_wrap)

	var banner_tex: TextureRect = TextureRect.new()
	banner_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_tex.texture = UIStyle.get_enchant_banner_scroll_texture()
	banner_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner_wrap.add_child(banner_tex)

	_title_label = UIStyle.make_label("破境功成", 46, UIStyle.COL_READY_GOLD, 3)
	var cal_font: Font = _get_calligraphy_font()
	if cal_font != null:
		_title_label.add_theme_font_override("font", cal_font)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner_wrap.add_child(_title_label)

	# 元素纹章行
	_badges_row = HBoxContainer.new()
	_badges_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_badges_row.add_theme_constant_override("separation", 22)
	vbox.add_child(_badges_row)

	# 羽化水墨信息衬底（非矩形方框）
	var info_wrap: Control = Control.new()
	info_wrap.custom_minimum_size = Vector2(520.0, 132.0)
	vbox.add_child(info_wrap)

	var info_shadow: TextureRect = TextureRect.new()
	info_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_shadow.texture = UIStyle.get_feathered_ink_shadow_texture(256, 96, 0.65)
	info_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	info_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	info_shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	info_wrap.add_child(info_shadow)

	var info_col: VBoxContainer = VBoxContainer.new()
	info_col.alignment = BoxContainer.ALIGNMENT_CENTER
	info_col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	info_col.add_theme_constant_override("separation", 8)
	info_wrap.add_child(info_col)

	_stage_label = UIStyle.make_label("", 20, UIStyle.COL_IVORY_TEXT, 2)
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_col.add_child(_stage_label)

	_weapon_label = UIStyle.make_label("", 18, Color(0.86, 0.84, 0.78, 0.96), 2)
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_col.add_child(_weapon_label)

	_resonance_label = UIStyle.make_label("", 18, UIStyle.COL_READY_GOLD, 2)
	_resonance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_col.add_child(_resonance_label)

	# 双成品贴图按钮行（统一采用同一套雕花主按钮底图与严格等大尺寸，通过微调色温区分主次）
	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 24)
	vbox.add_child(btn_row)

	_courtyard_btn = Button.new()
	_courtyard_btn.text = "重返山门"
	_courtyard_btn.custom_minimum_size = Vector2(244.0, 66.0)
	_courtyard_btn.add_theme_font_size_override("font_size", 20)
	UIStyle.apply_three_state_button(_courtyard_btn, true)
	_courtyard_btn.modulate = Color(0.86, 0.89, 0.94, 1.0)
	_courtyard_btn.pressed.connect(func() -> void: return_to_courtyard_requested.emit())
	btn_row.add_child(_courtyard_btn)

	_restart_btn = Button.new()
	_restart_btn.text = "再入秘境"
	_restart_btn.custom_minimum_size = Vector2(244.0, 66.0)
	_restart_btn.add_theme_font_size_override("font_size", 20)
	UIStyle.apply_three_state_button(_restart_btn, true)
	_restart_btn.pressed.connect(func() -> void: restart_run_requested.emit())
	btn_row.add_child(_restart_btn)


static func _get_calligraphy_font() -> Font:
	if _calligraphy_font_cache != null:
		return _calligraphy_font_cache
	if ResourceLoader.exists(CALLIGRAPHY_FONT_PATH):
		var loaded: Resource = load(CALLIGRAPHY_FONT_PATH)
		if loaded is Font:
			_calligraphy_font_cache = loaded as Font
			return _calligraphy_font_cache
	return UIStyle.get_wuxia_font()
