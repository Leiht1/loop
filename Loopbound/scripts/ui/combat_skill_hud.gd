class_name CombatSkillHUD
extends Control

## 东方玄幻武侠成品美术风格战斗主 HUD（V1.4 三层中轴血条版）：
## - 底栏居中采用紧凑三层垂直中轴布局：顶层 StatusEffectBar（Buff/状态预留行，空态完全隐藏）→ 中层 PlayerHealthBar（古铜云纹细长血条）→ 底层 1~4 八角槽 + 右键玄玉圆环 + F 六角弹反
## - 血条 100% 绑定成品贴图 hp_bar_bg.png / hp_bar_fill.png，支持瞬时扣血微震、暖骨白延时缓冲条、弹反霸体白金高亮与低血暗红水墨暗角
## - 屏幕左下角保留无硬边横向水墨晕染单兵器铭牌（长剑 / 唐横刀 / 斩马刀，切武器平滑淡入过渡）

const UIStyle: GDScript = preload("res://assets/ui/theme/loopbound_ui_style.gd")
const CALLIGRAPHY_FONT_PATH: String = "res://assets/fonts/MaShanZheng-Regular.ttf"
const SLOTS: Array[String] = ["1", "2", "3", "4"]

const HP_BAR_WIDTH: float = 356.0
const HP_BAR_HEIGHT: float = 20.0
const HP_BAR_SKILL_GAP: float = 12.0
const STATUS_BAR_HP_GAP: float = 8.0
const HP_DELAY_HOLD_SEC: float = 0.25
const HP_DELAY_SHRINK_SEC: float = 0.35
const HP_HEAL_TWEEN_SEC: float = 0.22
const HP_LOW_THRESHOLD: float = 0.25
const HP_DELAY_TINT: Color = Color(0.902, 0.843, 0.722, 0.96)          # #E6D7B8 暖骨白/淡流金
const HP_PARRY_BG_BOOST: Color = Color(1.22, 1.18, 1.06, 1.0)
const HP_PARRY_GLOW_COLOR: Color = Color(1.0, 0.96, 0.84, 1.0)
const LOW_HP_VIGNETTE_COLOR: Color = Color(0.68, 0.10, 0.08, 1.0)

const DELAY_FILL_RECOLOR_SHADER_CODE: String = """
shader_type canvas_item;
uniform vec4 tint_color : source_color = vec4(0.902, 0.843, 0.722, 0.96);
void fragment() {
	vec4 src = texture(TEXTURE, UV);
	float luma = dot(src.rgb, vec3(0.45, 0.35, 0.20));
	float shade = clamp(0.62 + luma * 0.65, 0.55, 1.12);
	COLOR = vec4(tint_color.rgb * shade, src.a * tint_color.a * COLOR.a);
}
"""

const LOW_HP_VIGNETTE_SHADER_CODE: String = """
shader_type canvas_item;
uniform vec4 vignette_color : source_color = vec4(0.58, 0.08, 0.06, 1.0);
void fragment() {
	vec4 src = texture(TEXTURE, UV);
	COLOR = vec4(vignette_color.rgb, src.a * COLOR.a);
}
"""

static var _calligraphy_font_cache: Font = null
static var _delay_fill_shader_cache: Shader = null
static var _low_hp_vignette_shader_cache: Shader = null

var _combat: Node = null
var _player: Node = null
var _current_weapon_id: StringName = &"straight_sword"
var _fx_time: float = 0.0

# 底层低血危机水墨暗角（复用 bg_ink_vignette.png）
var _low_hp_vignette: TextureRect = null
var _low_hp_vignette_alpha: float = 0.0

# 底栏三层结构核心引用
var _bottom_center_bar: Control = null
var _status_effect_bar: HBoxContainer = null
var _status_bar_spacer: Control = null
var _status_items: Dictionary = {}

# 居中细长人物血条引用
var _hp_bar_wrap: Control = null
var _hp_bar_root: Control = null
var _hp_bg_rect: TextureRect = null
var _hp_delay_bar: TextureProgressBar = null
var _hp_main_bar: TextureProgressBar = null
var _hp_parry_glow_rect: TextureRect = null
var _hp_delay_tween: Tween = null
var _hp_heal_tween: Tween = null
var _hp_shake_tween: Tween = null
var _hp_parry_tween: Tween = null
var _current_hp_ratio: float = 1.0
var _max_hp_cached: float = 100.0
var _current_hp_cached: float = 100.0
var _parry_armor_visual_active: bool = false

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
	_build_low_hp_vignette()
	_build_bottom_skill_bar()
	_build_bottom_left_weapon_plate()
	_apply_weapon_plate(_current_weapon_id, false)
	reset_hud_state(_current_hp_cached, _max_hp_cached)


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
	if _combat.has_signal("parry_armor_changed") and not _combat.parry_armor_changed.is_connected(_on_parry_armor_changed):
		_combat.parry_armor_changed.connect(_on_parry_armor_changed)
	_bind_player_from_combat(_combat)
	refresh_all_slots()


func _bind_player_from_combat(combat_node: Node) -> void:
	var candidate: Node = combat_node.get_parent()
	if candidate == null:
		return
	_player = candidate
	if _player.has_signal("player_health_changed") and not _player.player_health_changed.is_connected(_on_player_health_changed):
		_player.player_health_changed.connect(_on_player_health_changed)
	elif _player.has_signal("player_damaged") and not _player.player_damaged.is_connected(_on_player_damaged_legacy):
		_player.player_damaged.connect(_on_player_damaged_legacy)
	if _player.has_signal("player_health_reset") and not _player.player_health_reset.is_connected(_on_player_health_reset):
		_player.player_health_reset.connect(_on_player_health_reset)
	if _player.has_signal("player_died") and not _player.player_died.is_connected(_on_player_died):
		_player.player_died.connect(_on_player_died)
	var cur_hp: float = float(_player.get("current_hp")) if "current_hp" in _player else 100.0
	var max_hp: float = float(_player.get("max_hp")) if "max_hp" in _player else 100.0
	reset_hud_state(cur_hp, max_hp)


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
# 0. 全屏低血危机水墨暗角（复用 bg_ink_vignette.png，暗朱砂红克制呼吸）
# ==============================================================================

func _build_low_hp_vignette() -> void:
	_low_hp_vignette = TextureRect.new()
	_low_hp_vignette.name = "LowHpVignette"
	_low_hp_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_low_hp_vignette.texture = UIStyle.get_enchant_ink_vignette_texture()
	_low_hp_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_low_hp_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_low_hp_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _low_hp_vignette_shader_cache == null:
		_low_hp_vignette_shader_cache = Shader.new()
		_low_hp_vignette_shader_cache.code = LOW_HP_VIGNETTE_SHADER_CODE
	var vig_mat: ShaderMaterial = ShaderMaterial.new()
	vig_mat.shader = _low_hp_vignette_shader_cache
	vig_mat.set_shader_parameter("vignette_color", LOW_HP_VIGNETTE_COLOR)
	_low_hp_vignette.material = vig_mat
	_low_hp_vignette.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_low_hp_vignette.visible = false
	add_child(_low_hp_vignette)


# ==============================================================================
# 1. 底部正中三层战斗仪表（顶层 Buff 预留行 → 中层细长血条 → 底层技能/闪避/弹反槽）
# ==============================================================================

func _build_bottom_skill_bar() -> void:
	var bottom_anchor: Control = Control.new()
	bottom_anchor.name = "BottomCenterSkillBar"
	bottom_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_anchor.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_anchor.offset_top = -156.0
	bottom_anchor.offset_bottom = -4.0
	add_child(bottom_anchor)
	_bottom_center_bar = bottom_anchor

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bottom_anchor.add_child(center)

	var stack: VBoxContainer = VBoxContainer.new()
	stack.name = "BottomCenterStack"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.add_theme_constant_override("separation", 0)
	center.add_child(stack)

	# 1) 顶层：StatusEffectBar（Buff / 状态预留容器，空状态时完全隐藏不占位）
	_status_effect_bar = HBoxContainer.new()
	_status_effect_bar.name = "StatusEffectBar"
	_status_effect_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_effect_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_status_effect_bar.add_theme_constant_override("separation", 6)
	_status_effect_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_status_effect_bar.visible = false
	stack.add_child(_status_effect_bar)

	_status_bar_spacer = Control.new()
	_status_bar_spacer.name = "StatusToHealthSpacer"
	_status_bar_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar_spacer.custom_minimum_size = Vector2(0.0, STATUS_BAR_HP_GAP)
	_status_bar_spacer.visible = false
	stack.add_child(_status_bar_spacer)

	# 2) 中层：PlayerHealthBar（居中细长血条，精准对齐下方技能槽组宽度）
	_build_player_health_bar(stack)

	var hp_to_skill_spacer: Control = Control.new()
	hp_to_skill_spacer.name = "HealthToSkillSpacer"
	hp_to_skill_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_to_skill_spacer.custom_minimum_size = Vector2(0.0, HP_BAR_SKILL_GAP)
	stack.add_child(hp_to_skill_spacer)

	# 3) 底层：既有技能槽组与羽化水墨暗影（保持原有节点与外观不变）
	var stage_wrap: Control = Control.new()
	stage_wrap.name = "SkillBarFeatheredStage"
	stage_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_wrap.custom_minimum_size = Vector2(420.0, 80.0)
	stack.add_child(stage_wrap)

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


func _build_player_health_bar(parent: Node) -> void:
	_hp_bar_wrap = Control.new()
	_hp_bar_wrap.name = "PlayerHealthBarWrap"
	_hp_bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar_wrap.custom_minimum_size = Vector2(HP_BAR_WIDTH, HP_BAR_HEIGHT)
	_hp_bar_wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parent.add_child(_hp_bar_wrap)

	_hp_bar_root = Control.new()
	_hp_bar_root.name = "PlayerHealthBar"
	_hp_bar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_bar_wrap.add_child(_hp_bar_root)

	var bg_tex: Texture2D = UIStyle.get_hp_bar_bg_texture()
	var fill_tex: Texture2D = UIStyle.get_hp_bar_fill_texture()

	# 底层：古铜云纹对称底槽（hp_bar_bg.png）
	_hp_bg_rect = TextureRect.new()
	_hp_bg_rect.name = "HealthBarBg"
	_hp_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bg_rect.texture = bg_tex
	_hp_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hp_bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_hp_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_bar_root.add_child(_hp_bg_rect)

	# 中层：受击延时缓冲条（复用 hp_bar_fill.png，染暖骨白/淡流金 #E6D7B8，严丝合缝内嵌于凹槽）
	_hp_delay_bar = TextureProgressBar.new()
	_hp_delay_bar.name = "DelayFillBar"
	_hp_delay_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_delay_bar.anchor_left = 0.059
	_hp_delay_bar.anchor_right = 0.941
	_hp_delay_bar.anchor_top = 0.29
	_hp_delay_bar.anchor_bottom = 0.70
	_hp_delay_bar.offset_left = 0.0
	_hp_delay_bar.offset_right = 0.0
	_hp_delay_bar.offset_top = 0.0
	_hp_delay_bar.offset_bottom = 0.0
	_hp_delay_bar.fill_mode = TextureProgressBar.FILL_LEFT_TO_RIGHT
	_hp_delay_bar.nine_patch_stretch = true
	_hp_delay_bar.texture_progress = fill_tex
	_hp_delay_bar.tint_progress = Color.WHITE
	if _delay_fill_shader_cache == null:
		_delay_fill_shader_cache = Shader.new()
		_delay_fill_shader_cache.code = DELAY_FILL_RECOLOR_SHADER_CODE
	var delay_mat: ShaderMaterial = ShaderMaterial.new()
	delay_mat.shader = _delay_fill_shader_cache
	delay_mat.set_shader_parameter("tint_color", HP_DELAY_TINT)
	_hp_delay_bar.material = delay_mat
	_hp_delay_bar.min_value = 0.0
	_hp_delay_bar.max_value = 1.0
	_hp_delay_bar.step = 0.0001
	_hp_delay_bar.value = 1.0
	_hp_bar_root.add_child(_hp_delay_bar)

	# 顶层：朱砂暗红主血条（与中层像素级重合，直接使用 hp_bar_fill.png 原色）
	_hp_main_bar = TextureProgressBar.new()
	_hp_main_bar.name = "MainFillBar"
	_hp_main_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_main_bar.anchor_left = 0.059
	_hp_main_bar.anchor_right = 0.941
	_hp_main_bar.anchor_top = 0.29
	_hp_main_bar.anchor_bottom = 0.70
	_hp_main_bar.offset_left = 0.0
	_hp_main_bar.offset_right = 0.0
	_hp_main_bar.offset_top = 0.0
	_hp_main_bar.offset_bottom = 0.0
	_hp_main_bar.fill_mode = TextureProgressBar.FILL_LEFT_TO_RIGHT
	_hp_main_bar.nine_patch_stretch = true
	_hp_main_bar.texture_progress = fill_tex
	_hp_main_bar.tint_progress = Color.WHITE
	_hp_main_bar.min_value = 0.0
	_hp_main_bar.max_value = 1.0
	_hp_main_bar.step = 0.0001
	_hp_main_bar.value = 1.0
	_hp_bar_root.add_child(_hp_main_bar)

	# 弹反霸体免伤白金提亮层（复用 hp_bar_bg.png 加法柔辉，绝不用代码画框）
	var add_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_hp_parry_glow_rect = TextureRect.new()
	_hp_parry_glow_rect.name = "ParryArmorGlow"
	_hp_parry_glow_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_parry_glow_rect.texture = bg_tex
	_hp_parry_glow_rect.material = add_mat
	_hp_parry_glow_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hp_parry_glow_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_hp_parry_glow_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_parry_glow_rect.modulate = Color(HP_PARRY_GLOW_COLOR.r, HP_PARRY_GLOW_COLOR.g, HP_PARRY_GLOW_COLOR.b, 0.0)
	_hp_bar_root.add_child(_hp_parry_glow_rect)


# ==============================================================================
# 1.5 Buff / 状态栏位标准预留接口（空状态完全隐藏）
# ==============================================================================

func set_status_icon(status_id: String, icon: Texture2D, stacks: int = 0, duration_ratio: float = 1.0) -> void:
	if status_id.is_empty() or not is_instance_valid(_status_effect_bar):
		return
	var entry: Dictionary = _status_items.get(status_id, {}) as Dictionary
	var item_root: Control = entry.get("root", null) as Control
	var icon_rect: TextureRect = entry.get("icon", null) as TextureRect
	var cd_mask: TextureProgressBar = entry.get("mask", null) as TextureProgressBar
	var stack_lbl: Label = entry.get("stacks", null) as Label

	if not is_instance_valid(item_root):
		item_root = Control.new()
		item_root.name = "StatusIcon_" + status_id
		item_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item_root.custom_minimum_size = Vector2(28.0, 28.0)
		_status_effect_bar.add_child(item_root)

		var base_rect: TextureRect = TextureRect.new()
		base_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		base_rect.texture = UIStyle.get_slot_base_texture()
		base_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		base_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		base_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		item_root.add_child(base_rect)

		icon_rect = TextureRect.new()
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon_rect.offset_left = 4.0
		icon_rect.offset_top = 4.0
		icon_rect.offset_right = -4.0
		icon_rect.offset_bottom = -4.0
		item_root.add_child(icon_rect)

		cd_mask = TextureProgressBar.new()
		cd_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cd_mask.offset_left = 3.0
		cd_mask.offset_top = 3.0
		cd_mask.offset_right = -3.0
		cd_mask.offset_bottom = -3.0
		cd_mask.fill_mode = TextureProgressBar.FILL_COUNTER_CLOCKWISE
		cd_mask.nine_patch_stretch = true
		cd_mask.texture_progress = UIStyle.get_radial_mask_texture(UIStyle.SHAPE_OCTAGON, 48)
		cd_mask.tint_progress = Color(0.039, 0.047, 0.063, 0.68)
		cd_mask.min_value = 0.0
		cd_mask.max_value = 1.0
		cd_mask.step = 0.01
		cd_mask.value = 0.0
		cd_mask.visible = false
		item_root.add_child(cd_mask)

		stack_lbl = UIStyle.make_label("", 11, UIStyle.COL_IVORY_TEXT, 2)
		stack_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stack_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		stack_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stack_lbl.offset_right = -2.0
		stack_lbl.offset_bottom = -1.0
		stack_lbl.visible = false
		item_root.add_child(stack_lbl)

		_status_items[status_id] = {
			"root": item_root,
			"icon": icon_rect,
			"mask": cd_mask,
			"stacks": stack_lbl,
		}

	if is_instance_valid(icon_rect):
		icon_rect.texture = icon
	if is_instance_valid(cd_mask):
		var clamped_ratio: float = clampf(duration_ratio, 0.0, 1.0)
		var elapsed_ratio: float = 1.0 - clamped_ratio
		cd_mask.visible = elapsed_ratio > 0.01
		cd_mask.value = elapsed_ratio
	if is_instance_valid(stack_lbl):
		stack_lbl.visible = stacks > 1
		stack_lbl.text = str(stacks) if stacks > 1 else ""
	_refresh_status_bar_visibility()


func remove_status_icon(status_id: String) -> void:
	if not _status_items.has(status_id):
		return
	var entry: Dictionary = _status_items[status_id] as Dictionary
	var item_root: Control = entry.get("root", null) as Control
	if is_instance_valid(item_root):
		item_root.queue_free()
	_status_items.erase(status_id)
	_refresh_status_bar_visibility()


func clear_status_icons() -> void:
	for status_id: String in _status_items.keys():
		var entry: Dictionary = _status_items[status_id] as Dictionary
		var item_root: Control = entry.get("root", null) as Control
		if is_instance_valid(item_root):
			item_root.queue_free()
	_status_items.clear()
	_refresh_status_bar_visibility()


func _refresh_status_bar_visibility() -> void:
	var has_any: bool = not _status_items.is_empty()
	if is_instance_valid(_status_effect_bar):
		_status_effect_bar.visible = has_any
	if is_instance_valid(_status_bar_spacer):
		_status_bar_spacer.visible = has_any


# ==============================================================================
# 1.6 玩家血条反馈：瞬时扣血微震、暖骨白延时缓冲条、弹反霸体高亮、低血危机暗角与重置
# ==============================================================================

func reset_hud_state(current_hp: float = -1.0, max_hp: float = -1.0) -> void:
	_kill_hp_tweens()
	if max_hp > 0.0:
		_max_hp_cached = max_hp
	if current_hp >= 0.0:
		_current_hp_cached = clampf(current_hp, 0.0, _max_hp_cached)
	else:
		_current_hp_cached = _max_hp_cached
	_current_hp_ratio = clampf(_current_hp_cached / maxf(_max_hp_cached, 0.001), 0.0, 1.0)
	if is_instance_valid(_hp_main_bar):
		_hp_main_bar.value = _current_hp_ratio
		_hp_main_bar.modulate = Color.WHITE
	if is_instance_valid(_hp_delay_bar):
		_hp_delay_bar.value = _current_hp_ratio
	if is_instance_valid(_hp_bar_root):
		_hp_bar_root.position.x = 0.0
	_set_parry_armor_highlight(false, true)
	_low_hp_vignette_alpha = 0.0
	if is_instance_valid(_low_hp_vignette):
		_low_hp_vignette.modulate.a = 0.0
		_low_hp_vignette.visible = false
	clear_status_icons()


func update_player_health(current_hp: float, max_hp: float, is_damage: bool) -> void:
	_max_hp_cached = maxf(max_hp, 0.001)
	_current_hp_cached = clampf(current_hp, 0.0, _max_hp_cached)
	var new_ratio: float = clampf(_current_hp_cached / _max_hp_cached, 0.0, 1.0)
	var prev_ratio: float = _current_hp_ratio
	_current_hp_ratio = new_ratio

	if is_damage or new_ratio < prev_ratio - 0.0001:
		if is_instance_valid(_hp_heal_tween):
			_hp_heal_tween.kill()
		if is_instance_valid(_hp_main_bar):
			_hp_main_bar.value = new_ratio
		_play_hp_damage_shake()
		if is_instance_valid(_hp_delay_bar):
			var start_delay: float = maxf(_hp_delay_bar.value, prev_ratio)
			_hp_delay_bar.value = start_delay
			if is_instance_valid(_hp_delay_tween):
				_hp_delay_tween.kill()
			_hp_delay_tween = create_tween()
			_hp_delay_tween.set_ignore_time_scale(true)
			_hp_delay_tween.tween_interval(HP_DELAY_HOLD_SEC)
			_hp_delay_tween.tween_property(_hp_delay_bar, "value", new_ratio, HP_DELAY_SHRINK_SEC).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	elif new_ratio > prev_ratio + 0.0001:
		if is_instance_valid(_hp_delay_tween):
			_hp_delay_tween.kill()
		if is_instance_valid(_hp_heal_tween):
			_hp_heal_tween.kill()
		_hp_heal_tween = create_tween().set_parallel(true)
		_hp_heal_tween.set_ignore_time_scale(true)
		if is_instance_valid(_hp_main_bar):
			_hp_heal_tween.tween_property(_hp_main_bar, "value", new_ratio, HP_HEAL_TWEEN_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if is_instance_valid(_hp_delay_bar):
			_hp_heal_tween.tween_property(_hp_delay_bar, "value", new_ratio, HP_HEAL_TWEEN_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		if is_instance_valid(_hp_main_bar):
			_hp_main_bar.value = new_ratio
		if is_instance_valid(_hp_delay_bar):
			_hp_delay_bar.value = new_ratio


func _play_hp_damage_shake() -> void:
	if not is_instance_valid(_hp_bar_root):
		return
	if is_instance_valid(_hp_shake_tween):
		_hp_shake_tween.kill()
	_hp_bar_root.position.x = 0.0
	_hp_shake_tween = create_tween()
	_hp_shake_tween.set_ignore_time_scale(true)
	_hp_shake_tween.tween_property(_hp_bar_root, "position:x", 4.0, 0.03).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hp_shake_tween.tween_property(_hp_bar_root, "position:x", -3.0, 0.035).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_hp_shake_tween.tween_property(_hp_bar_root, "position:x", 1.5, 0.025).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_hp_shake_tween.tween_property(_hp_bar_root, "position:x", 0.0, 0.03).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_parry_armor_highlight(active: bool, fast_cut: bool = false) -> void:
	_parry_armor_visual_active = active
	if is_instance_valid(_hp_parry_tween):
		_hp_parry_tween.kill()
	var dur: float = 0.05 if fast_cut else (0.06 if active else 0.07)
	var target_bg: Color = HP_PARRY_BG_BOOST if active else Color.WHITE
	var target_glow_a: float = 0.65 if active else 0.0
	if fast_cut and not active:
		_hp_parry_tween = create_tween().set_parallel(true)
		_hp_parry_tween.set_ignore_time_scale(true)
		if is_instance_valid(_hp_bg_rect):
			_hp_parry_tween.tween_property(_hp_bg_rect, "modulate", Color.WHITE, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if is_instance_valid(_hp_parry_glow_rect):
			_hp_parry_tween.tween_property(_hp_parry_glow_rect, "modulate:a", 0.0, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		return
	_hp_parry_tween = create_tween().set_parallel(true)
	_hp_parry_tween.set_ignore_time_scale(true)
	if is_instance_valid(_hp_bg_rect):
		_hp_parry_tween.tween_property(_hp_bg_rect, "modulate", target_bg, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if is_instance_valid(_hp_parry_glow_rect):
		_hp_parry_tween.tween_property(_hp_parry_glow_rect, "modulate:a", target_glow_a, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _kill_hp_tweens() -> void:
	if is_instance_valid(_hp_delay_tween):
		_hp_delay_tween.kill()
	if is_instance_valid(_hp_heal_tween):
		_hp_heal_tween.kill()
	if is_instance_valid(_hp_shake_tween):
		_hp_shake_tween.kill()
	if is_instance_valid(_hp_parry_tween):
		_hp_parry_tween.kill()


func _on_player_health_changed(current_hp: float, max_hp: float, is_damage: bool) -> void:
	update_player_health(current_hp, max_hp, is_damage)


func _on_player_damaged_legacy(_amount: float, current_hp: float, max_hp: float) -> void:
	update_player_health(current_hp, max_hp, true)


func _on_player_health_reset(current_hp: float, max_hp: float) -> void:
	reset_hud_state(current_hp, max_hp)


func _on_player_died() -> void:
	update_player_health(0.0, _max_hp_cached, true)
	_set_parry_armor_highlight(false, true)


func _on_parry_armor_changed(active: bool, fast_cut: bool) -> void:
	_set_parry_armor_highlight(active, fast_cut)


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
		_update_low_hp_feedback(delta)
		return

	# 兜底同步弹反霸体免伤高亮（防止极端时序漏信号）
	if "parry_armor_active" in _combat:
		var armor_now: bool = bool(_combat.get("parry_armor_active"))
		if armor_now != _parry_armor_visual_active:
			_set_parry_armor_highlight(armor_now, not armor_now)

	_update_low_hp_feedback(delta)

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


func _update_low_hp_feedback(delta: float) -> void:
	var hud_active: bool = visible and (not is_instance_valid(_bottom_center_bar) or _bottom_center_bar.visible)
	var is_low_hp: bool = hud_active and _current_hp_ratio > 0.0001 and _current_hp_ratio < HP_LOW_THRESHOLD
	if is_low_hp:
		var pulse_wave: float = 0.5 + 0.5 * sin(_fx_time * 3.2)
		if is_instance_valid(_hp_main_bar):
			var bright: float = lerpf(0.86, 1.16, pulse_wave)
			_hp_main_bar.modulate = Color(bright, lerpf(0.82, 0.96, pulse_wave), lerpf(0.82, 0.94, pulse_wave), 1.0)
		var target_vignette_a: float = lerpf(0.18, 0.32, pulse_wave)
		_low_hp_vignette_alpha = move_toward(_low_hp_vignette_alpha, target_vignette_a, delta * 1.4)
		if is_instance_valid(_low_hp_vignette):
			_low_hp_vignette.visible = true
			_low_hp_vignette.modulate = Color(1.0, 1.0, 1.0, _low_hp_vignette_alpha)
	else:
		if is_instance_valid(_hp_main_bar) and _hp_main_bar.modulate != Color.WHITE:
			_hp_main_bar.modulate = _hp_main_bar.modulate.lerp(Color.WHITE, clampf(delta * 10.0, 0.0, 1.0))
		if _low_hp_vignette_alpha > 0.001:
			_low_hp_vignette_alpha = move_toward(_low_hp_vignette_alpha, 0.0, delta * 1.8)
			if is_instance_valid(_low_hp_vignette):
				_low_hp_vignette.modulate = Color(1.0, 1.0, 1.0, _low_hp_vignette_alpha)
				if _low_hp_vignette_alpha <= 0.001:
					_low_hp_vignette.visible = false
		elif is_instance_valid(_low_hp_vignette) and _low_hp_vignette.visible:
			_low_hp_vignette.visible = false


func _exit_tree() -> void:
	_kill_hp_tweens()
