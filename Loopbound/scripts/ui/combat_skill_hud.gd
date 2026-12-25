class_name CombatSkillHUD
extends Control

## 东方玄幻武侠成品美术风格战斗主 HUD（V1.3 去矩形通透版）：
## - 移除外层大黑矩形底板与矩形金边框，1~4 八角槽 + 右键玄玉圆环 + F 六角弹反通透贴底居中排列
## - 仅在技能组下方垫一层四周羽化透明水墨渐变暗影（无任何可见直边），在亮石板地上自然贴合
## - 移除图标内拥挤技能名称，仅保留清晰的八角/圆形 SDF 裁剪招式图标；1~4 键标统一为深玄铁底 + 暗金细边 + 象牙白字
## - 屏幕左下角无硬边横向水墨晕染单兵器铭牌（仅显示当前装备武器：长剑 / 唐横刀 / 斩马刀，切武器平滑淡入过渡）
## - 全程不显示玩家血条；天雷严格纯自然蓝白（#57C4FF / #EDF9FF），零紫色

const UIStyle: GDScript = preload("res://assets/ui/theme/loopbound_ui_style.gd")
const CALLIGRAPHY_FONT_PATH: String = "res://assets/fonts/MaShanZheng-Regular.ttf"
const SLOTS: Array[String] = ["1", "2", "3", "4"]

static var _calligraphy_font_cache: Font = null

var _combat: Node = null
var _current_weapon_id: StringName = &"straight_sword"
var _fx_time: float = 0.0

# 1~4 主动技能槽引用
var _slot_roots: Dictionary = {}
var _slot_icons: Dictionary = {}
var _slot_fx_rects: Dictionary = {}
var _slot_badges: Dictionary = {}
var _slot_flash_rects: Dictionary = {}
var _slot_elements: Dictionary = {}
var _slot_cd_masks: Dictionary = {}
var _slot_cd_labels: Dictionary = {}
var _slot_was_on_cd: Dictionary = {}
var _slot_flash_tweens: Dictionary = {}

# 右键圆形玄玉强化闪避槽引用
var _dodge_root: Control = null
var _dodge_ring_rect: TextureRect = null
var _dodge_icon: TextureRect = null
var _dodge_cd_mask: TextureProgressBar = null
var _dodge_cd_label: Label = null
var _dodge_flash_rect: TextureRect = null
var _dodge_ready_tween: Tween = null
var _dodge_was_on_cd: bool = false
var _dodge_cd_max: float = 5.0

# F 古铜六角弹反徽章引用
var _deflect_root: Control = null

# 左下角单兵器水墨铭牌引用（仅显示当前装备武器）
var _weapon_plate_root: Control = null
var _weapon_sil_rect: TextureRect = null
var _weapon_name_label: Label = null
var _weapon_switch_tween: Tween = null


func _ready() -> void:
	name = "CombatSkillHUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIStyle.get_theme()
	_build_bottom_skill_bar()
	_build_bottom_left_weapon_plate()
	_apply_weapon_plate(_current_weapon_id, false)


func bind_combat(combat_node: Node) -> void:
	_combat = combat_node
	if _combat == null:
		return
	if _combat.has_signal("weapon_equipped") and not _combat.weapon_equipped.is_connected(_on_weapon_equipped):
		_combat.weapon_equipped.connect(_on_weapon_equipped)
	if _combat.has_signal("skill_slot_element_changed") and not _combat.skill_slot_element_changed.is_connected(_on_slot_element_changed):
		_combat.skill_slot_element_changed.connect(_on_slot_element_changed)
	if _combat.has_signal("enhanced_dodge_triggered") and not _combat.enhanced_dodge_triggered.is_connected(_on_enhanced_dodge_triggered):
		_combat.enhanced_dodge_triggered.connect(_on_enhanced_dodge_triggered)
	refresh_all_slots()


func _make_compact_keycap(text: String, min_width: float = 20.0) -> PanelContainer:
	var badge: PanelContainer = PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2(min_width, 16.0)
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(UIStyle.COL_OBSIDIAN_PANEL.r, UIStyle.COL_OBSIDIAN_PANEL.g, UIStyle.COL_OBSIDIAN_PANEL.b, 0.92)
	st.border_color = Color(UIStyle.COL_ANTIQUE_GOLD.r, UIStyle.COL_ANTIQUE_GOLD.g, UIStyle.COL_ANTIQUE_GOLD.b, 0.88)
	st.set_border_width_all(1)
	st.set_corner_radius_all(2)
	st.content_margin_left = 4.0
	st.content_margin_right = 4.0
	st.content_margin_top = 0.0
	st.content_margin_bottom = 0.0
	badge.add_theme_stylebox_override("panel", st)

	var lbl: Label = UIStyle.make_label(text, 10, UIStyle.COL_IVORY_TEXT, 1)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(lbl)
	return badge


# ==============================================================================
# 1. 底部正中主技能栏（紧凑低矮布局，无矩形底板与硬边框，仅垫四周羽化透明水墨暗影）
# ==============================================================================

func _build_bottom_skill_bar() -> void:
	var bottom_anchor: Control = Control.new()
	bottom_anchor.name = "BottomCenterSkillBar"
	bottom_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_anchor.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_anchor.offset_top = -84.0
	bottom_anchor.offset_bottom = -4.0
	add_child(bottom_anchor)

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bottom_anchor.add_child(center)

	# 仅垫一层极克制的四周羽化透明水墨暗影（四边完全羽化归零，无任何可见直边）
	var stage_wrap: Control = Control.new()
	stage_wrap.name = "SkillBarFeatheredStage"
	stage_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_wrap.custom_minimum_size = Vector2(420.0, 80.0)
	center.add_child(stage_wrap)

	var shadow_wash: TextureRect = TextureRect.new()
	shadow_wash.name = "FeatheredInkShadow"
	shadow_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow_wash.texture = UIStyle.get_feathered_ink_shadow_texture(256, 84, 0.44)
	shadow_wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shadow_wash.stretch_mode = TextureRect.STRETCH_SCALE
	shadow_wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shadow_wash.offset_left = -28.0
	shadow_wash.offset_right = 28.0
	shadow_wash.offset_top = 4.0
	shadow_wash.offset_bottom = 6.0
	stage_wrap.add_child(shadow_wash)

	var row_center: CenterContainer = CenterContainer.new()
	row_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage_wrap.add_child(row_center)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	row_center.add_child(hbox)

	# 1~4 八角成品美术技能槽组
	var skill_row: HBoxContainer = HBoxContainer.new()
	skill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_row.alignment = BoxContainer.ALIGNMENT_CENTER
	skill_row.add_theme_constant_override("separation", 5)
	hbox.add_child(skill_row)

	for i: int in range(SLOTS.size()):
		_build_skill_slot(skill_row, SLOTS[i], i + 1)

	# 两端渐隐的极细古铜竖线分隔（无生硬矩形切口）
	var divider: TextureRect = TextureRect.new()
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.texture = UIStyle.get_vertical_bronze_line_texture(42)
	divider.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	divider.stretch_mode = TextureRect.STRETCH_SCALE
	divider.custom_minimum_size = Vector2(2.0, 38.0)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.modulate = Color(1.0, 1.0, 1.0, 0.72)
	hbox.add_child(divider)

	# 右键圆形玄玉强化闪避槽（内置疾影强化闪避示意图）
	_build_dodge_slot(hbox)

	# F 古铜六角双剑弹反徽章
	_build_deflect_badge(hbox)


func _build_skill_slot(parent: Node, slot: String, slot_idx: int) -> void:
	var col: VBoxContainer = VBoxContainer.new()
	col.name = "SkillColumn_" + slot
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_END
	col.add_theme_constant_override("separation", 2)
	parent.add_child(col)

	var slot_size: Vector2 = Vector2(52.0, 52.0)
	var slot_root: Control = Control.new()
	slot_root.name = "SkillSlot_" + slot
	slot_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_root.custom_minimum_size = slot_size
	slot_root.pivot_offset = slot_size * 0.5
	col.add_child(slot_root)

	# 底层：成品冷钢玄铁八角槽框
	var base_rect: TextureRect = TextureRect.new()
	base_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base_rect.texture = UIStyle.get_slot_base_texture()
	base_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	base_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	base_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base_rect.offset_left = 4.0
	base_rect.offset_top = 4.0
	base_rect.offset_right = -4.0
	base_rect.offset_bottom = -4.0
	slot_root.add_child(base_rect)

	# 中层：成品手绘招式剑/刀图标（居中放大 + 八角 SDF 去矩形裁剪，去掉底部拥挤文字）
	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.texture = UIStyle.get_skill_icon_texture(slot_idx, _current_weapon_id)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_rect.offset_left = 9.0
	icon_rect.offset_top = 9.0
	icon_rect.offset_right = -9.0
	icon_rect.offset_bottom = -9.0
	icon_rect.material = UIStyle.create_icon_cutout_material(UIStyle.SHAPE_OCTAGON, false, 0.24, 0.95, 0.025)
	slot_root.add_child(icon_rect)

	# 附魔流光叠加层（成品火焰八角 / 纯蓝白雷电八角）
	var fx_rect: TextureRect = TextureRect.new()
	fx_rect.name = "ElementFXOverlay"
	fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fx_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fx_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx_rect.visible = false
	slot_root.add_child(fx_rect)

	# 顺时针径向冷却遮罩
	var cd_mask: TextureProgressBar = TextureProgressBar.new()
	cd_mask.name = "CooldownMask"
	cd_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cd_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cd_mask.offset_left = 5.0
	cd_mask.offset_top = 5.0
	cd_mask.offset_right = -5.0
	cd_mask.offset_bottom = -5.0
	cd_mask.fill_mode = TextureProgressBar.FILL_CLOCKWISE
	cd_mask.nine_patch_stretch = true
	cd_mask.texture_progress = UIStyle.get_radial_mask_texture(UIStyle.SHAPE_OCTAGON, 96)
	cd_mask.tint_progress = Color(0.039, 0.047, 0.063, 0.78)
	cd_mask.min_value = 0.0
	cd_mask.max_value = 1.0
	cd_mask.step = 0.01
	cd_mask.value = 0.0
	cd_mask.visible = false
	slot_root.add_child(cd_mask)

	# 居中 0.1s 冷却倒计时数字
	var cd_lbl: Label = UIStyle.make_label("", 14, UIStyle.COL_IVORY_TEXT, 2)
	cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cd_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cd_lbl.visible = false
	slot_root.add_child(cd_lbl)

	# 就绪微闪亮金星芒层
	var flash_rect: TextureRect = TextureRect.new()
	flash_rect.name = "ReadyFlashOverlay"
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.texture = UIStyle.get_slot_ready_flash_texture()
	flash_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flash_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_rect.offset_left = -4.0
	flash_rect.offset_top = -4.0
	flash_rect.offset_right = 4.0
	flash_rect.offset_bottom = 4.0
	flash_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	slot_root.add_child(flash_rect)

	# 右上角成品元素纹章角标（附魔后同步挂载）
	var badge_rect: TextureRect = TextureRect.new()
	badge_rect.name = "ElementBadgeOverlay"
	badge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge_rect.anchor_left = 1.0
	badge_rect.anchor_right = 1.0
	badge_rect.anchor_top = 0.0
	badge_rect.anchor_bottom = 0.0
	badge_rect.offset_left = -19.0
	badge_rect.offset_top = -3.0
	badge_rect.offset_right = 3.0
	badge_rect.offset_bottom = 19.0
	badge_rect.visible = false
	slot_root.add_child(badge_rect)

	# 下方深玄铁暗金键标（#12151B 底 + #C49B5B 细边 + #ECE7DC 象牙白字）
	var key_wrap: CenterContainer = CenterContainer.new()
	key_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(key_wrap)
	key_wrap.add_child(_make_compact_keycap(slot, 18.0))

	_slot_roots[slot] = slot_root
	_slot_icons[slot] = icon_rect
	_slot_fx_rects[slot] = fx_rect
	_slot_badges[slot] = badge_rect
	_slot_flash_rects[slot] = flash_rect
	_slot_elements[slot] = &"none"
	_slot_cd_masks[slot] = cd_mask
	_slot_cd_labels[slot] = cd_lbl
	_slot_was_on_cd[slot] = false


func _build_dodge_slot(parent: Node) -> void:
	var col: VBoxContainer = VBoxContainer.new()
	col.name = "EnhancedDodgeColumn"
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_END
	col.add_theme_constant_override("separation", 2)
	parent.add_child(col)

	var dodge_size: Vector2 = Vector2(58.0, 58.0)
	_dodge_root = Control.new()
	_dodge_root.name = "EnhancedDodgeSlotRMB"
	_dodge_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dodge_root.custom_minimum_size = dodge_size
	_dodge_root.pivot_offset = dodge_size * 0.5
	col.add_child(_dodge_root)

	# 成品雕纹玄玉圆环贴图
	_dodge_ring_rect = TextureRect.new()
	_dodge_ring_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dodge_ring_rect.texture = UIStyle.get_dodge_ring_texture()
	_dodge_ring_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dodge_ring_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_dodge_ring_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dodge_root.add_child(_dodge_ring_rect)

	# 居中武侠疾影强化闪避身法示意图（圆形 SDF 去矩形裁剪，不使用鼠标图标）
	_dodge_icon = TextureRect.new()
	_dodge_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dodge_icon.texture = UIStyle.get_dodge_icon_texture()
	_dodge_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dodge_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_dodge_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dodge_icon.offset_left = 14.0
	_dodge_icon.offset_top = 14.0
	_dodge_icon.offset_right = -14.0
	_dodge_icon.offset_bottom = -14.0
	_dodge_icon.material = UIStyle.create_icon_cutout_material(UIStyle.SHAPE_CIRCLE, false, 0.0, 0.95, 0.03)
	_dodge_root.add_child(_dodge_icon)

	# 顺时针圆形径向暗幕
	_dodge_cd_mask = TextureProgressBar.new()
	_dodge_cd_mask.name = "CooldownMask"
	_dodge_cd_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dodge_cd_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dodge_cd_mask.offset_left = 8.0
	_dodge_cd_mask.offset_top = 8.0
	_dodge_cd_mask.offset_right = -8.0
	_dodge_cd_mask.offset_bottom = -8.0
	_dodge_cd_mask.fill_mode = TextureProgressBar.FILL_CLOCKWISE
	_dodge_cd_mask.nine_patch_stretch = true
	_dodge_cd_mask.texture_progress = UIStyle.get_radial_mask_texture(UIStyle.SHAPE_CIRCLE, 112)
	_dodge_cd_mask.tint_progress = Color(0.039, 0.047, 0.063, 0.80)
	_dodge_cd_mask.min_value = 0.0
	_dodge_cd_mask.max_value = _dodge_cd_max
	_dodge_cd_mask.step = 0.01
	_dodge_cd_mask.value = 0.0
	_dodge_cd_mask.visible = false
	_dodge_root.add_child(_dodge_cd_mask)

	# 居中 0.1s 精度倒计时
	_dodge_cd_label = UIStyle.make_label("", 15, UIStyle.COL_IVORY_TEXT, 2)
	_dodge_cd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dodge_cd_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dodge_cd_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dodge_cd_label.visible = false
	_dodge_root.add_child(_dodge_cd_label)

	# 冷却归零就绪亮金微闪层
	_dodge_flash_rect = TextureRect.new()
	_dodge_flash_rect.name = "ReadyFlash"
	_dodge_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dodge_flash_rect.texture = UIStyle.get_slot_ready_flash_texture()
	_dodge_flash_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dodge_flash_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_dodge_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dodge_flash_rect.offset_left = -5.0
	_dodge_flash_rect.offset_top = -5.0
	_dodge_flash_rect.offset_right = 5.0
	_dodge_flash_rect.offset_bottom = 5.0
	_dodge_flash_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_dodge_root.add_child(_dodge_flash_rect)

	var key_wrap: CenterContainer = CenterContainer.new()
	key_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(key_wrap)
	key_wrap.add_child(_make_compact_keycap("右键", 36.0))


func _build_deflect_badge(parent: Node) -> void:
	var col: VBoxContainer = VBoxContainer.new()
	col.name = "DeflectColumn"
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_END
	col.add_theme_constant_override("separation", 2)
	parent.add_child(col)

	var hex_size: Vector2 = Vector2(50.0, 50.0)
	_deflect_root = Control.new()
	_deflect_root.name = "DeflectBadgeF"
	_deflect_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deflect_root.custom_minimum_size = hex_size
	_deflect_root.pivot_offset = hex_size * 0.5
	col.add_child(_deflect_root)

	var badge_rect: TextureRect = TextureRect.new()
	badge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_rect.texture = UIStyle.get_deflect_badge_texture()
	badge_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_deflect_root.add_child(badge_rect)

	var key_wrap: CenterContainer = CenterContainer.new()
	key_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(key_wrap)
	key_wrap.add_child(_make_compact_keycap("F 弹反", 40.0))


# ==============================================================================
# 2. 屏幕左下角单兵器横向水墨晕染铭牌（紧凑贴底，无硬边，高墨色不透明度防糊进亮地砖）
# ==============================================================================

func _build_bottom_left_weapon_plate() -> void:
	_weapon_plate_root = Control.new()
	_weapon_plate_root.name = "BottomLeftWeaponPlate"
	_weapon_plate_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_plate_root.anchor_left = 0.0
	_weapon_plate_root.anchor_right = 0.0
	_weapon_plate_root.anchor_top = 1.0
	_weapon_plate_root.anchor_bottom = 1.0
	_weapon_plate_root.offset_left = 16.0
	_weapon_plate_root.offset_right = 236.0
	_weapon_plate_root.offset_top = -76.0
	_weapon_plate_root.offset_bottom = -6.0
	add_child(_weapon_plate_root)

	# 左深右透明横向水墨晕染底衬（上下左右全羽化，无硬直边，保持高墨度压住亮地砖）
	var plate_bg: TextureRect = TextureRect.new()
	plate_bg.name = "WeaponInkWashBG"
	plate_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate_bg.texture = UIStyle.get_horizontal_ink_wash_texture(220, 70, 0.78)
	plate_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate_bg.stretch_mode = TextureRect.STRETCH_SCALE
	plate_bg.position = Vector2(0.0, 0.0)
	plate_bg.size = Vector2(220.0, 70.0)
	_weapon_plate_root.add_child(plate_bg)

	# 左侧极细古铜渐隐竖线（与左上角试炼水墨面板形成上下呼应）
	var left_accent: TextureRect = TextureRect.new()
	left_accent.name = "WeaponLeftBronzeLine"
	left_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_accent.texture = UIStyle.get_vertical_bronze_line_texture(54)
	left_accent.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left_accent.stretch_mode = TextureRect.STRETCH_SCALE
	left_accent.position = Vector2(2.0, 8.0)
	left_accent.size = Vector2(2.0, 54.0)
	_weapon_plate_root.add_child(left_accent)

	# 成品写实金属兵器贴图
	_weapon_sil_rect = TextureRect.new()
	_weapon_sil_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_sil_rect.texture = UIStyle.get_weapon_silhouette_texture(_current_weapon_id)
	_weapon_sil_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weapon_sil_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_weapon_sil_rect.position = Vector2(12.0, 8.0)
	_weapon_sil_rect.size = Vector2(158.0, 30.0)
	_weapon_plate_root.add_child(_weapon_sil_rect)

	# 托盘下方清晰朴素兵器名（长剑 / 唐横刀 / 斩马刀，马善政毛笔楷书 + 1px 深黑投影）
	_weapon_name_label = UIStyle.make_label("长剑", 20, UIStyle.COL_IVORY_TEXT, 2)
	var weapon_calligraphy_font: Font = _get_calligraphy_font()
	if weapon_calligraphy_font != null:
		_weapon_name_label.add_theme_font_override("font", weapon_calligraphy_font)
	_weapon_name_label.position = Vector2(12.0, 40.0)
	_weapon_name_label.size = Vector2(158.0, 26.0)
	_weapon_plate_root.add_child(_weapon_name_label)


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


func _resolve_current_weapon_id(weapon_data: WeaponData = null) -> StringName:
	if weapon_data != null:
		var id_v: Variant = weapon_data.get("weapon_id")
		if id_v != null and not String(id_v).is_empty():
			return UIStyle.normalize_weapon_id(id_v)
		var style_v: Variant = weapon_data.get("weapon_style")
		if style_v != null and not String(style_v).is_empty():
			return UIStyle.normalize_weapon_id(style_v)
		var dn_v: Variant = weapon_data.get("display_name")
		if dn_v != null and not String(dn_v).is_empty():
			return UIStyle.normalize_weapon_id(dn_v)
		var name_v: Variant = weapon_data.get("weapon_name")
		if name_v != null and not String(name_v).is_empty():
			return UIStyle.normalize_weapon_id(name_v)
	if is_instance_valid(_combat):
		if _combat.has_method("get_current_weapon_id"):
			return UIStyle.normalize_weapon_id(_combat.get_current_weapon_id())
		if _combat.has_method("get_current_weapon_name"):
			return UIStyle.normalize_weapon_id(_combat.get_current_weapon_name())
	return _current_weapon_id


func _apply_weapon_plate(active_id: StringName, animate: bool) -> void:
	_current_weapon_id = UIStyle.normalize_weapon_id(active_id)
	var plain_name: String = UIStyle.get_plain_weapon_name(_current_weapon_id)
	var weapon_tex: Texture2D = UIStyle.get_weapon_silhouette_texture(_current_weapon_id)

	if is_instance_valid(_weapon_sil_rect):
		_weapon_sil_rect.texture = weapon_tex
	if is_instance_valid(_weapon_name_label):
		_weapon_name_label.text = plain_name

	if animate and is_instance_valid(_weapon_plate_root):
		if is_instance_valid(_weapon_switch_tween):
			_weapon_switch_tween.kill()
		_weapon_plate_root.modulate.a = 0.25
		if is_instance_valid(_weapon_sil_rect):
			_weapon_sil_rect.position.x = 4.0
		_weapon_switch_tween = create_tween().set_parallel(true)
		_weapon_switch_tween.tween_property(_weapon_plate_root, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if is_instance_valid(_weapon_sil_rect):
			_weapon_switch_tween.tween_property(_weapon_sil_rect, "position:x", 12.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ==============================================================================
# 3. 状态刷新、冷却进度与就绪亮金微闪（Ready Flash）
# ==============================================================================

func refresh_all_slots() -> void:
	if not is_instance_valid(_combat):
		return
	var wid: StringName = _resolve_current_weapon_id(null)
	_apply_weapon_plate(wid, false)
	for i: int in range(SLOTS.size()):
		_refresh_single_slot(SLOTS[i], false)


func _refresh_single_slot(slot: String, play_pulse: bool) -> void:
	if not is_instance_valid(_combat):
		return
	var elem: StringName = &"none"
	if _combat.has_method("get_skill_slot_element"):
		elem = _combat.get_skill_slot_element(slot)

	_slot_elements[slot] = elem
	var slot_idx: int = clampi(int(slot), 1, 4)

	var icon_rect: TextureRect = _slot_icons.get(slot, null) as TextureRect
	if is_instance_valid(icon_rect):
		icon_rect.texture = UIStyle.get_skill_icon_texture(slot_idx, _current_weapon_id)
		if elem == &"fire":
			icon_rect.modulate = Color(1.05, 0.88, 0.68, 1.0)
		elif elem == &"lightning":
			icon_rect.modulate = Color(0.86, 0.96, 1.05, 1.0)
		elif elem == &"ice":
			icon_rect.modulate = Color(0.68, 1.02, 0.98, 1.0)
		elif elem == &"ink":
			icon_rect.modulate = Color(0.84, 0.87, 0.92, 1.0)
		else:
			icon_rect.modulate = Color(0.95, 0.97, 1.0, 0.96)

	var fx_rect: TextureRect = _slot_fx_rects.get(slot, null) as TextureRect
	if is_instance_valid(fx_rect):
		var fx_tex: Texture2D = UIStyle.get_slot_element_fx_texture(elem)
		fx_rect.texture = fx_tex
		fx_rect.visible = (fx_tex != null)
		fx_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)

	var badge_rect: TextureRect = _slot_badges.get(slot, null) as TextureRect
	if is_instance_valid(badge_rect):
		var badge_tex: Texture2D = UIStyle.get_enchant_badge_texture(elem)
		badge_rect.texture = badge_tex
		badge_rect.visible = (badge_tex != null)

	if play_pulse:
		_trigger_slot_ready_flash(slot)


func _trigger_slot_ready_flash(slot: String) -> void:
	var slot_root: Control = _slot_roots.get(slot, null) as Control
	var flash_rect: TextureRect = _slot_flash_rects.get(slot, null) as TextureRect
	if not is_instance_valid(slot_root) or not is_instance_valid(flash_rect):
		return
	var prev_tw: Tween = _slot_flash_tweens.get(slot, null) as Tween
	if is_instance_valid(prev_tw):
		prev_tw.kill()
	flash_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
	slot_root.scale = Vector2.ONE
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(flash_rect, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(slot_root, "scale", Vector2(1.09, 1.09), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(slot_root, "scale", Vector2.ONE, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_slot_flash_tweens[slot] = tw


func _trigger_dodge_ready_flash() -> void:
	if not is_instance_valid(_dodge_root) or not is_instance_valid(_dodge_flash_rect):
		return
	if is_instance_valid(_dodge_ready_tween):
		_dodge_ready_tween.kill()
	_dodge_flash_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_dodge_root.scale = Vector2.ONE
	_dodge_ready_tween = create_tween().set_parallel(true)
	_dodge_ready_tween.tween_property(_dodge_flash_rect, "modulate:a", 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_dodge_ready_tween.tween_property(_dodge_root, "scale", Vector2(1.09, 1.09), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_dodge_ready_tween.chain().tween_property(_dodge_root, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_weapon_equipped(weapon_data: WeaponData) -> void:
	var wid: StringName = _resolve_current_weapon_id(weapon_data)
	_apply_weapon_plate(wid, true)
	for slot: String in SLOTS:
		_refresh_single_slot(slot, false)


func _on_slot_element_changed(_weapon_id: StringName, slot: String, _element_type: StringName) -> void:
	_refresh_single_slot(slot, true)


func _on_enhanced_dodge_triggered(cooldown_duration: float) -> void:
	_dodge_cd_max = maxf(cooldown_duration, 0.1)
	if is_instance_valid(_dodge_cd_mask):
		_dodge_cd_mask.max_value = _dodge_cd_max
	_dodge_was_on_cd = true


func _process(delta: float) -> void:
	_fx_time += delta
	for i: int in range(SLOTS.size()):
		var slot: String = SLOTS[i]
		var fx_rect: TextureRect = _slot_fx_rects.get(slot, null) as TextureRect
		if is_instance_valid(fx_rect) and fx_rect.visible:
			var elem: StringName = _slot_elements.get(slot, &"none") as StringName
			if elem == &"fire":
				var breath: float = 0.88 + 0.12 * sin(_fx_time * 3.6 + float(i) * 0.9)
				fx_rect.modulate = Color(1.0, 0.96, 0.90, breath)
			elif elem == &"lightning":
				var crackle: float = 0.86 + 0.14 * sin(_fx_time * 13.5 + float(i) * 2.1)
				fx_rect.modulate = Color(0.95, 0.99, 1.0, crackle)
			elif elem == &"ice":
				var glint: float = 0.88 + 0.12 * sin(_fx_time * 2.2 + float(i) * 1.1)
				fx_rect.modulate = Color(0.88, 1.0, 0.98, glint)
			elif elem == &"ink":
				var wash: float = 0.86 + 0.14 * sin(_fx_time * 2.4 + float(i) * 1.2)
				fx_rect.modulate = Color(0.92, 0.95, 0.98, wash)

	if not is_instance_valid(_combat):
		return

	# 1. 更新右键强化闪避圆形玄玉槽
	var cd: float = float(_combat.get("enhanced_dodge_cooldown_remaining")) if "enhanced_dodge_cooldown_remaining" in _combat else 0.0
	if cd > 0.005:
		_dodge_was_on_cd = true
		if is_instance_valid(_dodge_cd_mask):
			_dodge_cd_mask.visible = true
			_dodge_cd_mask.max_value = maxf(_dodge_cd_max, cd)
			_dodge_cd_mask.value = cd
		if is_instance_valid(_dodge_cd_label):
			_dodge_cd_label.visible = true
			_dodge_cd_label.text = "%.1f" % maxf(0.1, cd)
		if is_instance_valid(_dodge_icon):
			_dodge_icon.modulate = Color(0.50, 0.55, 0.60, 0.32)
		if is_instance_valid(_dodge_ring_rect):
			_dodge_ring_rect.modulate = Color(0.76, 0.78, 0.82, 0.95)
	else:
		if is_instance_valid(_dodge_cd_mask):
			_dodge_cd_mask.visible = false
			_dodge_cd_mask.value = 0.0
		if is_instance_valid(_dodge_cd_label):
			_dodge_cd_label.visible = false
			_dodge_cd_label.text = ""
		if is_instance_valid(_dodge_icon):
			_dodge_icon.modulate = Color(1.0, 0.98, 0.92, 1.0)
		if is_instance_valid(_dodge_ring_rect):
			_dodge_ring_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
		if _dodge_was_on_cd:
			_dodge_was_on_cd = false
			_trigger_dodge_ready_flash()

	# 2. 更新 1~4 主动技能槽冷却遮罩与就绪微闪
	for slot: String in SLOTS:
		var cd_mask: TextureProgressBar = _slot_cd_masks.get(slot, null) as TextureProgressBar
		var cd_lbl: Label = _slot_cd_labels.get(slot, null) as Label
		if not is_instance_valid(cd_mask):
			continue
		var skill_node: Node = _combat.get_skill_for_slot(slot) if _combat.has_method("get_skill_for_slot") else null
		if is_instance_valid(skill_node) and "cooldown_remaining" in skill_node:
			var scd: float = float(skill_node.get("cooldown_remaining"))
			var smax: float = float(skill_node.get("cooldown")) if "cooldown" in skill_node else 1.0
			if scd > 0.01 and smax > 0.01:
				_slot_was_on_cd[slot] = true
				cd_mask.visible = true
				cd_mask.max_value = smax
				cd_mask.value = scd
				if is_instance_valid(cd_lbl):
					cd_lbl.visible = true
					cd_lbl.text = "%.1f" % maxf(0.1, scd)
			else:
				cd_mask.visible = false
				cd_mask.value = 0.0
				if is_instance_valid(cd_lbl):
					cd_lbl.visible = false
					cd_lbl.text = ""
				if bool(_slot_was_on_cd.get(slot, false)):
					_slot_was_on_cd[slot] = false
					_trigger_slot_ready_flash(slot)
		else:
			cd_mask.visible = false
			if is_instance_valid(cd_lbl):
				cd_lbl.visible = false
