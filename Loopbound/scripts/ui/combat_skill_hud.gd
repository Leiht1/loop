class_name CombatSkillHUD
extends Control

## 战斗底部技能 HUD：
## - 醒目的 右键 强化闪避技能槽：TextureProgressBar 扇形冷却遮罩 + 0.1s 居中倒计时 + 归零 Ready Flash
## - 旁侧 1 / 2 / 3 / 4 技能键位小槽位：实时显示当前武器技能简称，并用边框色区分附魔属性

const ELEMENT_BORDER_COLORS: Dictionary = {
	&"none": Color(0.68, 0.73, 0.78, 0.92),
	&"fire": Color(1.0, 0.44, 0.16, 1.0),
	&"lightning": Color(0.66, 0.42, 1.0, 1.0),
	&"ice": Color(0.42, 0.88, 1.0, 1.0),
	&"wind": Color(0.45, 0.94, 0.68, 1.0),
}

const ELEMENT_BG_TINTS: Dictionary = {
	&"none": Color(0.08, 0.12, 0.14, 0.82),
	&"fire": Color(0.22, 0.10, 0.06, 0.86),
	&"lightning": Color(0.14, 0.09, 0.24, 0.86),
	&"ice": Color(0.07, 0.16, 0.22, 0.86),
	&"wind": Color(0.07, 0.18, 0.14, 0.86),
}

const ELEMENT_SHORT_LABELS: Dictionary = {
	&"none": "无",
	&"fire": "火",
	&"lightning": "雷",
	&"ice": "冰",
	&"wind": "风",
}

const SLOTS: Array[String] = ["1", "2", "3", "4"]

var _combat: Node = null
var _q_slot_panel: Panel = null
var _q_panel_style: StyleBoxFlat = null
var _q_cd_mask: TextureProgressBar = null
var _q_cd_label: Label = null
var _q_ready_flash: Panel = null
var _q_ready_tween: Tween = null
var _q_was_on_cooldown: bool = false
var _q_cooldown_max: float = 5.0

var _slot_panels: Dictionary = {}
var _slot_styles: Dictionary = {}
var _slot_name_labels: Dictionary = {}
var _slot_elem_labels: Dictionary = {}
var _slot_cd_masks: Dictionary = {}
var _weapon_label: Label = null
var _white_tex: ImageTexture = null


func _ready() -> void:
	name = "CombatSkillHUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_white_tex = _create_solid_white_texture()
	_build_ui()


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


static func _create_solid_white_texture() -> ImageTexture:
	var img: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return ImageTexture.create_from_image(img)


static func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.08, 0.92))
	lbl.add_theme_constant_override("outline_size", 3)
	return lbl


func _build_ui() -> void:
	var anchor_box: MarginContainer = MarginContainer.new()
	anchor_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	anchor_box.offset_top = -148.0
	anchor_box.offset_bottom = -44.0
	add_child(anchor_box)

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_box.add_child(center)

	var outer_panel: PanelContainer = PanelContainer.new()
	outer_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var outer_style: StyleBoxFlat = StyleBoxFlat.new()
	outer_style.bg_color = Color(0.06, 0.10, 0.11, 0.66)
	outer_style.border_color = Color(0.54, 0.66, 0.68, 0.36)
	outer_style.set_border_width_all(1)
	outer_style.set_corner_radius_all(10)
	outer_style.content_margin_left = 14
	outer_style.content_margin_right = 14
	outer_style.content_margin_top = 8
	outer_style.content_margin_bottom = 8
	outer_panel.add_theme_stylebox_override("panel", outer_style)
	center.add_child(outer_panel)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 12)
	outer_panel.add_child(hbox)

	# 1. 右键强化闪避（分身接棒）主技能槽
	_build_q_dodge_slot(hbox)

	# 分隔竖线
	var sep: ColorRect = ColorRect.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sep.custom_minimum_size = Vector2(2.0, 56.0)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sep.color = Color(0.75, 0.84, 0.86, 0.25)
	hbox.add_child(sep)

	# 2. 1 / 2 / 3 / 4 技能键位小槽位
	var skill_row: HBoxContainer = HBoxContainer.new()
	skill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_row.add_theme_constant_override("separation", 8)
	hbox.add_child(skill_row)

	for slot: String in SLOTS:
		_build_skill_slot(skill_row, slot)

	# 3. 右侧极简武器与 [E] 附魔台提示区
	var info_col: VBoxContainer = VBoxContainer.new()
	info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.alignment = BoxContainer.ALIGNMENT_CENTER
	info_col.add_theme_constant_override("separation", 4)
	hbox.add_child(info_col)

	_weapon_label = _make_label("青冥直剑", 13, Color(0.95, 0.90, 0.76))
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_col.add_child(_weapon_label)

	var forge_hint: Label = _make_label("[E] 附魔台", 12, Color(0.72, 0.92, 0.96))
	forge_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_col.add_child(forge_hint)


func _build_q_dodge_slot(parent: Node) -> void:
	_q_slot_panel = Panel.new()
	_q_slot_panel.name = "EnhancedDodgeSlotRMB"
	_q_slot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_q_slot_panel.custom_minimum_size = Vector2(74.0, 74.0)
	_q_slot_panel.pivot_offset = Vector2(37.0, 37.0)

	_q_panel_style = StyleBoxFlat.new()
	_q_panel_style.bg_color = Color(0.08, 0.16, 0.21, 0.90)
	_q_panel_style.border_color = Color(0.56, 0.88, 0.96, 0.95)
	_q_panel_style.set_border_width_all(2)
	_q_panel_style.set_corner_radius_all(8)
	_q_slot_panel.add_theme_stylebox_override("panel", _q_panel_style)
	parent.add_child(_q_slot_panel)

	# 居中技能主标题
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 0)
	_q_slot_panel.add_child(vbox)

	var main_lbl: Label = _make_label("影步", 16, Color(0.88, 0.97, 1.0))
	main_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(main_lbl)

	var sub_lbl: Label = _make_label("分身闪避", 10, Color(0.64, 0.84, 0.92))
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub_lbl)

	# 左上角鼠标右键徽章
	var key_badge: Label = _make_label("右键", 11, Color(1.0, 0.92, 0.68))
	key_badge.position = Vector2(5.0, 2.0)
	_q_slot_panel.add_child(key_badge)

	# 标准扇形冷却暗色遮罩（TextureProgressBar）
	_q_cd_mask = TextureProgressBar.new()
	_q_cd_mask.name = "CooldownMask"
	_q_cd_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_q_cd_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_q_cd_mask.offset_left = 2.0
	_q_cd_mask.offset_top = 2.0
	_q_cd_mask.offset_right = -2.0
	_q_cd_mask.offset_bottom = -2.0
	_q_cd_mask.fill_mode = TextureProgressBar.FILL_CLOCKWISE
	_q_cd_mask.nine_patch_stretch = true
	_q_cd_mask.texture_progress = _white_tex
	_q_cd_mask.tint_progress = Color(0.02, 0.04, 0.07, 0.78)
	_q_cd_mask.min_value = 0.0
	_q_cd_mask.max_value = _q_cooldown_max
	_q_cd_mask.step = 0.01
	_q_cd_mask.value = 0.0
	_q_cd_mask.visible = false
	_q_slot_panel.add_child(_q_cd_mask)

	# 居中倒计时数字（精确到 0.1s）
	_q_cd_label = _make_label("", 22, Color(1.0, 0.96, 0.86))
	_q_cd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_q_cd_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_q_cd_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_q_cd_label.visible = false
	_q_slot_panel.add_child(_q_cd_label)

	# 冷却归零瞬间 Ready Flash 亮边层
	_q_ready_flash = Panel.new()
	_q_ready_flash.name = "ReadyFlash"
	_q_ready_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_q_ready_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var flash_style: StyleBoxFlat = StyleBoxFlat.new()
	flash_style.bg_color = Color(0.85, 0.97, 1.0, 0.34)
	flash_style.border_color = Color(1.0, 0.99, 0.90, 1.0)
	flash_style.set_border_width_all(3)
	flash_style.set_corner_radius_all(8)
	_q_ready_flash.add_theme_stylebox_override("panel", flash_style)
	_q_ready_flash.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_q_slot_panel.add_child(_q_ready_flash)


func _build_skill_slot(parent: Node, slot: String) -> void:
	var panel: Panel = Panel.new()
	panel.name = "SkillSlot_" + slot
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(58.0, 62.0)
	panel.pivot_offset = Vector2(29.0, 31.0)

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = ELEMENT_BG_TINTS[&"none"] as Color
	style.border_color = ELEMENT_BORDER_COLORS[&"none"] as Color
	style.set_border_width_all(2)
	style.set_corner_radius_all(7)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)

	var key_lbl: Label = _make_label(slot, 12, Color(0.95, 0.90, 0.76))
	key_lbl.position = Vector2(5.0, 2.0)
	panel.add_child(key_lbl)

	var name_lbl: Label = _make_label("--", 14, Color(0.94, 0.96, 0.98))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	name_lbl.offset_top = 4.0
	name_lbl.offset_bottom = -12.0
	panel.add_child(name_lbl)

	var elem_lbl: Label = _make_label("无", 10, Color(0.76, 0.80, 0.84))
	elem_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	elem_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	elem_lbl.offset_top = -17.0
	elem_lbl.offset_bottom = -2.0
	panel.add_child(elem_lbl)

	var cd_mask: TextureProgressBar = TextureProgressBar.new()
	cd_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cd_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cd_mask.offset_left = 2.0
	cd_mask.offset_top = 2.0
	cd_mask.offset_right = -2.0
	cd_mask.offset_bottom = -2.0
	cd_mask.fill_mode = TextureProgressBar.FILL_BOTTOM_TO_TOP
	cd_mask.nine_patch_stretch = true
	cd_mask.texture_progress = _white_tex
	cd_mask.tint_progress = Color(0.02, 0.04, 0.07, 0.65)
	cd_mask.min_value = 0.0
	cd_mask.max_value = 1.0
	cd_mask.step = 0.01
	cd_mask.value = 0.0
	cd_mask.visible = false
	panel.add_child(cd_mask)

	_slot_panels[slot] = panel
	_slot_styles[slot] = style
	_slot_name_labels[slot] = name_lbl
	_slot_elem_labels[slot] = elem_lbl
	_slot_cd_masks[slot] = cd_mask


func refresh_all_slots() -> void:
	if not is_instance_valid(_combat):
		return
	if is_instance_valid(_weapon_label) and _combat.has_method("get_current_weapon_name"):
		_weapon_label.text = String(_combat.get_current_weapon_name())
	for slot: String in SLOTS:
		_refresh_single_slot(slot, false)


func _refresh_single_slot(slot: String, play_pulse: bool) -> void:
	if not is_instance_valid(_combat):
		return
	var elem: StringName = &"none"
	if _combat.has_method("get_skill_slot_element"):
		elem = _combat.get_skill_slot_element(slot)
	var short_name: String = "--"
	if _combat.has_method("get_skill_slot_short_name"):
		short_name = String(_combat.get_skill_slot_short_name(slot))

	var style: StyleBoxFlat = _slot_styles.get(slot, null) as StyleBoxFlat
	if style != null:
		style.border_color = ELEMENT_BORDER_COLORS.get(elem, ELEMENT_BORDER_COLORS[&"none"]) as Color
		style.bg_color = ELEMENT_BG_TINTS.get(elem, ELEMENT_BG_TINTS[&"none"]) as Color
		style.set_border_width_all(3 if elem != &"none" else 2)

	var name_lbl: Label = _slot_name_labels.get(slot, null) as Label
	if is_instance_valid(name_lbl):
		name_lbl.text = short_name

	var elem_lbl: Label = _slot_elem_labels.get(slot, null) as Label
	if is_instance_valid(elem_lbl):
		elem_lbl.text = String(ELEMENT_SHORT_LABELS.get(elem, "无"))
		var text_col: Color = ELEMENT_BORDER_COLORS.get(elem, Color(0.76, 0.80, 0.84)) as Color
		elem_lbl.add_theme_color_override("font_color", text_col)

	if play_pulse:
		var panel: Panel = _slot_panels.get(slot, null) as Panel
		if is_instance_valid(panel):
			panel.scale = Vector2.ONE
			var tw: Tween = create_tween()
			tw.tween_property(panel, "scale", Vector2(1.16, 1.16), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_weapon_equipped(_weapon_data: WeaponData) -> void:
	refresh_all_slots()


func _on_slot_element_changed(_weapon_id: StringName, slot: String, _element_type: StringName) -> void:
	_refresh_single_slot(slot, true)


func _on_enhanced_dodge_triggered(cooldown_duration: float) -> void:
	_q_cooldown_max = maxf(cooldown_duration, 0.1)
	if is_instance_valid(_q_cd_mask):
		_q_cd_mask.max_value = _q_cooldown_max
	_q_was_on_cooldown = true


func _trigger_q_ready_flash() -> void:
	if not is_instance_valid(_q_ready_flash) or not is_instance_valid(_q_slot_panel):
		return
	if is_instance_valid(_q_ready_tween):
		_q_ready_tween.kill()
	_q_ready_flash.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_q_slot_panel.scale = Vector2.ONE
	_q_ready_tween = create_tween().set_parallel(true)
	_q_ready_tween.tween_property(_q_ready_flash, "modulate:a", 0.0, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_q_ready_tween.tween_property(_q_slot_panel, "scale", Vector2(1.14, 1.14), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_q_ready_tween.chain().tween_property(_q_slot_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(_delta: float) -> void:
	if not is_instance_valid(_combat):
		return
	# 1. 更新 Q 强化闪避冷却遮罩、0.1s 精度倒计时数字与 Ready Flash
	var cd: float = float(_combat.get("enhanced_dodge_cooldown_remaining")) if "enhanced_dodge_cooldown_remaining" in _combat else 0.0
	if cd > 0.005:
		_q_was_on_cooldown = true
		if is_instance_valid(_q_cd_mask):
			_q_cd_mask.visible = true
			_q_cd_mask.value = cd
		if is_instance_valid(_q_cd_label):
			_q_cd_label.visible = true
			_q_cd_label.text = "%.1f" % maxf(0.1, cd)
		if _q_panel_style != null:
			_q_panel_style.border_color = Color(0.36, 0.44, 0.50, 0.72)
	else:
		if is_instance_valid(_q_cd_mask):
			_q_cd_mask.visible = false
			_q_cd_mask.value = 0.0
		if is_instance_valid(_q_cd_label):
			_q_cd_label.visible = false
			_q_cd_label.text = ""
		if _q_panel_style != null:
			_q_panel_style.border_color = Color(0.56, 0.88, 0.96, 0.96)
		if _q_was_on_cooldown:
			_q_was_on_cooldown = false
			_trigger_q_ready_flash()

	# 2. 更新 1~4 技能槽自带冷却（若有）
	for slot: String in SLOTS:
		var cd_mask: TextureProgressBar = _slot_cd_masks.get(slot, null) as TextureProgressBar
		if not is_instance_valid(cd_mask):
			continue
		var skill_node: Node = _combat.get_skill_for_slot(slot) if _combat.has_method("get_skill_for_slot") else null
		if is_instance_valid(skill_node) and "cooldown_remaining" in skill_node:
			var scd: float = float(skill_node.get("cooldown_remaining"))
			var smax: float = float(skill_node.get("cooldown")) if "cooldown" in skill_node else 1.0
			if scd > 0.01 and smax > 0.01:
				cd_mask.visible = true
				cd_mask.max_value = smax
				cd_mask.value = scd
			else:
				cd_mask.visible = false
				cd_mask.value = 0.0
		else:
			cd_mask.visible = false
