class_name EnchantSelectionOverlay
extends CanvasLayer

## 成品级四段式附魔选择与演出界面（全屏 CanvasLayer，严禁关窗再弹新窗）：
## - 100% 绑定 assets/ui/enchant/ 与 assets/ui/icons/skills/ 成品 PNG，零 StyleBoxFlat/几何方框
## - 阶段 1（收招沉幕 ~0.35s）→ 阶段 2（灵石卡扇形出场 ~0.55s）→ 阶段 3（择技附魔 + 路线B共鸣预览 ~0.45s）→ 阶段 4（聚灵飞坠 + 嵌合爆发 + 重铸定格 ~1.1s）

signal selection_finished(chosen_element: StringName, chosen_slot: String, skipped: bool)

const UIStyle: GDScript = preload("res://assets/ui/theme/loopbound_ui_style.gd")
const CARD_SHEEN_SHADER: Shader = preload("res://assets/shaders/ui/enchant_card_sheen.gdshader")
const BACKDROP_BLUR_SHADER: Shader = preload("res://assets/shaders/ui/enchant_backdrop_blur.gdshader")
const CALLIGRAPHY_FONT_PATH: String = "res://assets/fonts/MaShanZheng-Regular.ttf"

const SLOTS: Array[String] = ["1", "2", "3", "4"]

# 技能卡原图尺寸 336x481，镂空槽位实测为 x: 88..248, y: 83..243 (160x160)
const SKILL_ICON_ANCHOR_LEFT: float = 87.0 / 336.0
const SKILL_ICON_ANCHOR_TOP: float = 82.0 / 481.0
const SKILL_ICON_ANCHOR_RIGHT: float = 249.0 / 336.0
const SKILL_ICON_ANCHOR_BOTTOM: float = 244.0 / 481.0

const STONE_CARD_SIZE: Vector2 = Vector2(218.0, 326.0)
const SKILL_CARD_SIZE: Vector2 = Vector2(210.0, 300.0)

const ELEMENT_INFO: Dictionary = {
	&"fire": {
		"name": "赤炎",
		"tagline": "炽焰灼裂 · 刚猛破势",
		"glow": Color(1.0, 0.45, 0.12, 1.0),
		"core": Color(1.0, 0.84, 0.52, 1.0),
		"sfx_hit": &"sfx_elem_fire_hit",
		"sfx_cast": &"sfx_elem_fire_cast",
		"vfx_tex": "res://assets/vfx/fire_slash/tex_fire_embers_alpha.png",
	},
	&"lightning": {
		"name": "天雷",
		"tagline": "沧溟雷弧 · 疾电感震",
		"glow": Color(0.36, 0.78, 1.0, 1.0),
		"core": Color(0.92, 0.98, 1.0, 1.0),
		"sfx_hit": &"sfx_elem_lightning_hit",
		"sfx_cast": &"sfx_elem_lightning_cast",
		"vfx_tex": "res://assets/vfx/lightning/tex_lightning_sparks_alpha.png",
	},
	&"ice": {
		"name": "玄冰",
		"tagline": "寒玉凝霜 · 迟滞碎甲",
		"glow": Color(0.55, 0.94, 0.92, 1.0),
		"core": Color(0.94, 1.0, 1.0, 1.0),
		"sfx_hit": &"sfx_elem_ice_hit",
		"sfx_cast": &"sfx_elem_ice_cast",
		"vfx_tex": "res://assets/vfx/ice_slash/tex_ice_shards_alpha.png",
	},
	&"ink": {
		"name": "太虚墨",
		"tagline": "狂草浓墨 · 飞白断形",
		"glow": Color(0.84, 0.87, 0.92, 1.0),
		"core": Color(0.97, 0.98, 1.0, 1.0),
		"sfx_hit": &"sfx_elem_ink_hit",
		"sfx_cast": &"sfx_elem_ink_cast",
		"vfx_tex": "res://assets/vfx/ink_slash/tex_ink_splatter_alpha.png",
	},
}

const RESONANCE_NAMES: Dictionary = {
	"fire_lightning": "爆雷共鸣",
	"fire_ice": "炽霜共鸣",
	"lightning_ice": "寒雷共鸣",
	"ice_ink": "寒江共鸣",
	"fire_ink": "焚墨共鸣",
	"ink_lightning": "墨雷共鸣",
}

enum Phase { HIDDEN, CURTAIN_IN, SELECT_STONE, SELECT_SKILL, INFUSING }

static var _calligraphy_font_cache: Font = null

var _phase: Phase = Phase.HIDDEN
var _combat: Node = null
var _offered_elements: Array[StringName] = []
var _locked_elements: Array[StringName] = []
var _allow_skip: bool = false
var _chosen_element: StringName = &""
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _pulse_time: float = 0.0

# 核心节点
var _root: Control = null
var _blur_backdrop: ColorRect = null
var _vignette_rect: TextureRect = null
var _banner_root: Control = null
var _banner_title: Label = null
var _banner_sub: Label = null

var _stone_stage: Control = null
var _stone_cards: Array[Dictionary] = []

var _floating_core_root: Control = null
var _floating_core_glow: TextureRect = null
var _floating_core_stone: TextureRect = null
var _floating_core_label: Label = null

var _skill_stage: Control = null
var _skill_cards: Dictionary = {}

var _resonance_bar: Control = null
var _res_badge_a: TextureRect = null
var _res_badge_b: TextureRect = null
var _res_label: Label = null

var _skip_btn: Button = null
var _back_btn: Button = null

var _vfx_layer: Control = null
var _active_tweens: Array[Tween] = []
var _soft_disc_tex: ImageTexture = null
var _ring_burst_tex: ImageTexture = null


func _ready() -> void:
	name = "EnchantSelectionOverlay"
	layer = 35
	process_mode = Node.PROCESS_MODE_ALWAYS
	_soft_disc_tex = _create_radial_glow_tex(96)
	_ring_burst_tex = _create_ring_tex(128)
	_build_ui()
	_root.visible = false


func is_active() -> bool:
	return _phase != Phase.HIDDEN


func get_phase() -> int:
	return int(_phase)


func _process(delta: float) -> void:
	if _phase == Phase.HIDDEN:
		return
	_pulse_time += delta
	if is_instance_valid(_floating_core_root) and _floating_core_root.visible and _phase == Phase.SELECT_SKILL:
		var bob: float = sin(_pulse_time * 3.1) * 5.0
		_floating_core_stone.position.y = bob
		if is_instance_valid(_floating_core_glow):
			var s: float = 1.0 + 0.08 * sin(_pulse_time * 3.6)
			_floating_core_glow.scale = Vector2(s, s)


func _input(event: InputEvent) -> void:
	if _phase == Phase.HIDDEN or event == null:
		return
	if _phase == Phase.SELECT_SKILL:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				get_viewport().set_input_as_handled()
				_return_to_stone_selection()
				return
		elif event is InputEventKey:
			var kev: InputEventKey = event as InputEventKey
			if kev.pressed and not kev.echo and kev.physical_keycode == KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				_return_to_stone_selection()
				return


## 启动四段式附魔演出流程
func present_for_stage(
	combat_node: Node,
	offered_elements: Array[StringName],
	locked_elements: Array[StringName],
	allow_skip: bool = false
) -> void:
	_kill_active_tweens()
	_combat = combat_node
	_offered_elements = offered_elements.duplicate()
	_locked_elements = locked_elements.duplicate()
	_allow_skip = allow_skip
	_chosen_element = &""
	_phase = Phase.CURTAIN_IN

	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_combat) and _combat.has_method("set_ui_input_blocked"):
		_combat.set_ui_input_blocked(true)

	_clear_vfx_layer()
	_rebuild_stone_cards()
	_rebuild_skill_cards()

	_root.visible = true
	_root.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_blur_backdrop.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_vignette_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_banner_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_banner_root.position.y = -48.0
	_banner_title.text = "择灵蕴兵"
	_banner_sub.text = "择一枚灵石，凝势入招"

	_stone_stage.visible = true
	_stone_stage.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_skill_stage.visible = false
	_skill_stage.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_floating_core_root.visible = false
	_resonance_bar.visible = false
	_back_btn.visible = false
	_skip_btn.visible = false

	# 阶段 1｜收招沉幕（~0.35s）
	_play_ui_sfx(&"sfx_enchant_open", -3.0)
	var tw: Tween = _make_tween()
	tw.set_parallel(true)
	tw.tween_property(_blur_backdrop, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_vignette_rect, "modulate:a", 0.94, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_banner_root, "modulate:a", 1.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_banner_root, "position:y", 18.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(_enter_stage2_stones)


func _enter_stage2_stones() -> void:
	_phase = Phase.SELECT_STONE
	_skip_btn.visible = _allow_skip
	if _allow_skip:
		_skip_btn.modulate.a = 0.0
		var sk_tw: Tween = _make_tween()
		sk_tw.tween_property(_skip_btn, "modulate:a", 1.0, 0.25)

	# 阶段 2｜灵石卡微弧扇形错峰滑入（每张间隔 0.07s，带缓出微回弹与斜向流光扫面）
	var count: int = _stone_cards.size()
	for i: int in range(count):
		var entry: Dictionary = _stone_cards[i]
		var card: Control = entry["root"] as Control
		var mat: ShaderMaterial = entry["mat"] as ShaderMaterial
		var target_pos: Vector2 = entry["base_pos"] as Vector2
		var target_rot: float = float(entry["base_rot"])
		card.position = target_pos + Vector2(0.0, 120.0)
		card.rotation_degrees = target_rot * 1.6
		card.scale = Vector2(0.88, 0.88)
		card.modulate = Color(1.0, 1.0, 1.0, 0.0)

		var delay: float = float(i) * 0.07
		var ctw: Tween = _make_tween()
		ctw.tween_interval(delay)
		ctw.set_parallel(true)
		ctw.tween_property(card, "position", target_pos, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ctw.tween_property(card, "rotation_degrees", target_rot, 0.40).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		ctw.tween_property(card, "scale", Vector2.ONE, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ctw.tween_property(card, "modulate:a", 1.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if mat != null:
			mat.set_shader_parameter("sheen_progress", -0.5)
			var mid: int = mat.get_instance_id()
			ctw.tween_method(_set_mat_sheen_by_id.bind(mid), -0.5, 1.5, 0.55)


func _on_stone_card_hovered(index: int, hovered: bool) -> void:
	if _phase != Phase.SELECT_STONE:
		return
	if hovered:
		_play_ui_sfx(&"sfx_enchant_hover", -4.0)
	for i: int in range(_stone_cards.size()):
		var entry: Dictionary = _stone_cards[i]
		var card: Control = entry["root"] as Control
		var mat: ShaderMaterial = entry["mat"] as ShaderMaterial
		var base_pos: Vector2 = entry["base_pos"] as Vector2
		var base_rot: float = float(entry["base_rot"])
		var tw: Tween = _make_tween().set_parallel(true)
		if hovered and i == index:
			card.z_index = 10
			tw.tween_property(card, "position", base_pos + Vector2(0.0, -24.0), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "scale", Vector2(1.08, 1.08), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "rotation_degrees", 0.0, 0.16)
			tw.tween_property(card, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.14)
			if mat != null:
				mat.set_shader_parameter("hover_strength", 1.0)
				mat.set_shader_parameter("sheen_progress", -0.4)
				var mid: int = mat.get_instance_id()
				tw.tween_method(_set_mat_sheen_by_id.bind(mid), -0.4, 1.4, 0.45)
		elif hovered:
			card.z_index = 1
			tw.tween_property(card, "position", base_pos + Vector2(0.0, 8.0), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "scale", Vector2(0.95, 0.95), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "rotation_degrees", base_rot, 0.16)
			tw.tween_property(card, "modulate", Color(0.72, 0.74, 0.78, 0.88), 0.16)
			if mat != null:
				mat.set_shader_parameter("hover_strength", 0.0)
		else:
			card.z_index = 1
			tw.tween_property(card, "position", base_pos, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "rotation_degrees", base_rot, 0.16)
			tw.tween_property(card, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.16)
			if mat != null:
				mat.set_shader_parameter("hover_strength", 0.0)


func _on_stone_card_pressed(elem: StringName) -> void:
	if _phase != Phase.SELECT_STONE:
		return
	_chosen_element = elem
	_enter_stage3_skills(elem)


func _enter_stage3_skills(elem: StringName) -> void:
	_phase = Phase.SELECT_SKILL
	_skip_btn.visible = false
	var meta: Dictionary = ELEMENT_INFO.get(elem, ELEMENT_INFO[&"fire"]) as Dictionary
	_play_ui_sfx(&"sfx_enchant_select", -2.5)
	_play_ui_sfx(meta.get("sfx_cast", &"sfx_enchant_select") as StringName, -9.0)

	# 顶部标题平滑切换为「择技灌注」
	var title_tw: Tween = _make_tween()
	title_tw.tween_property(_banner_title, "modulate:a", 0.0, 0.12)
	title_tw.tween_callback(func() -> void:
		_banner_title.text = "择技灌注"
		_banner_sub.text = "点击目标招式灌注「%s」，右键可重选灵石" % String(meta["name"]))
	title_tw.tween_property(_banner_title, "modulate:a", 1.0, 0.18)

	# 1. 未选灵石向两侧淡出，已选灵石收缩飞升至屏幕上方居中
	var vp_size: Vector2 = _get_vp_size()
	var target_core_pos: Vector2 = Vector2(vp_size.x * 0.5, 184.0)
	var fly_tw: Tween = _make_tween().set_parallel(true)
	for i: int in range(_stone_cards.size()):
		var entry: Dictionary = _stone_cards[i]
		var card: Control = entry["root"] as Control
		var card_elem: StringName = entry["element"] as StringName
		if card_elem == elem:
			card.z_index = 15
			var dest: Vector2 = target_core_pos - STONE_CARD_SIZE * 0.5
			fly_tw.tween_property(card, "position", dest, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			fly_tw.tween_property(card, "scale", Vector2(0.42, 0.42), 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			fly_tw.tween_property(card, "rotation_degrees", 0.0, 0.25)
			fly_tw.tween_property(card, "modulate:a", 0.0, 0.16).set_delay(0.22)
		else:
			var side_dir: float = -1.0 if float(i) < float(_stone_cards.size() - 1) * 0.5 else 1.0
			fly_tw.tween_property(card, "position:x", card.position.x + side_dir * 130.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			fly_tw.tween_property(card, "modulate:a", 0.0, 0.24)

	# 2. 悬浮灵石核心在上方居中显现
	_floating_core_root.position = target_core_pos
	_floating_core_stone.texture = UIStyle.get_enchant_stone_texture(elem)
	_floating_core_glow.modulate = meta["glow"] as Color
	_floating_core_label.text = String(meta["name"]) + "灵核"
	_floating_core_label.add_theme_color_override("font_color", meta["core"] as Color)
	_floating_core_root.visible = true
	_floating_core_root.scale = Vector2(0.35, 0.35)
	_floating_core_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	fly_tw.tween_property(_floating_core_root, "scale", Vector2.ONE, 0.30).set_delay(0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	fly_tw.tween_property(_floating_core_root, "modulate:a", 1.0, 0.24).set_delay(0.16)

	# 3. 屏幕中下方错峰滑出 4 张技能卡
	_skill_stage.visible = true
	_skill_stage.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_back_btn.visible = true
	_back_btn.modulate.a = 0.0
	fly_tw.tween_property(_back_btn, "modulate:a", 1.0, 0.24).set_delay(0.20)
	fly_tw.chain().tween_callback(func() -> void:
		if _phase == Phase.SELECT_SKILL:
			_stone_stage.visible = false)

	for i: int in range(SLOTS.size()):
		var slot: String = SLOTS[i]
		var s_entry: Dictionary = _skill_cards[slot] as Dictionary
		var s_card: Control = s_entry["root"] as Control
		var base_pos: Vector2 = s_entry["base_pos"] as Vector2
		s_card.position = base_pos + Vector2(0.0, 110.0)
		s_card.scale = Vector2(0.90, 0.90)
		s_card.modulate = Color(1.0, 1.0, 1.0, 0.0)

		var stw: Tween = _make_tween()
		stw.tween_interval(0.14 + float(i) * 0.06)
		stw.set_parallel(true)
		stw.tween_property(s_card, "position", base_pos, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		stw.tween_property(s_card, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		stw.tween_property(s_card, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _return_to_stone_selection() -> void:
	if _phase != Phase.SELECT_SKILL:
		return
	_kill_active_tweens()
	_chosen_element = &""
	_phase = Phase.SELECT_STONE
	_play_ui_sfx(&"sfx_enchant_hover", -3.0)

	_banner_title.text = "择灵蕴兵"
	_banner_sub.text = "择一枚灵石，凝势入招"
	_floating_core_root.visible = false
	_resonance_bar.visible = false
	_back_btn.visible = false
	_skill_stage.visible = false
	_stone_stage.visible = true
	_stone_stage.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_enter_stage2_stones()


func _on_skill_card_hovered(slot: String, hovered: bool) -> void:
	if _phase != Phase.SELECT_SKILL:
		return
	if hovered:
		_play_ui_sfx(&"sfx_enchant_hover", -4.5)
	var meta: Dictionary = ELEMENT_INFO.get(_chosen_element, ELEMENT_INFO[&"fire"]) as Dictionary
	var glow_col: Color = meta["glow"] as Color

	for s: String in SLOTS:
		var entry: Dictionary = _skill_cards[s] as Dictionary
		var card: Control = entry["root"] as Control
		var base_pos: Vector2 = entry["base_pos"] as Vector2
		var mat_base: ShaderMaterial = entry["mat_base"] as ShaderMaterial
		var mat_frame: ShaderMaterial = entry["mat_frame"] as ShaderMaterial
		var tw: Tween = _make_tween().set_parallel(true)
		if hovered and s == slot:
			card.z_index = 10
			tw.tween_property(card, "position", base_pos + Vector2(0.0, -18.0), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "scale", Vector2(1.06, 1.06), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.12)
			for m: ShaderMaterial in [mat_base, mat_frame]:
				if m != null:
					m.set_shader_parameter("glow_color", glow_col)
					m.set_shader_parameter("hover_strength", 0.95)
		elif hovered:
			card.z_index = 1
			tw.tween_property(card, "position", base_pos, 0.16)
			tw.tween_property(card, "scale", Vector2(0.97, 0.97), 0.16)
			tw.tween_property(card, "modulate", Color(0.80, 0.82, 0.85, 0.92), 0.14)
			for m: ShaderMaterial in [mat_base, mat_frame]:
				if m != null:
					m.set_shader_parameter("hover_strength", 0.0)
		else:
			card.z_index = 1
			tw.tween_property(card, "position", base_pos, 0.16)
			tw.tween_property(card, "scale", Vector2.ONE, 0.16)
			tw.tween_property(card, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.14)
			for m: ShaderMaterial in [mat_base, mat_frame]:
				if m != null:
					m.set_shader_parameter("hover_strength", 0.0)

	if hovered:
		_update_resonance_preview(slot)
	else:
		_resonance_bar.visible = false


func _update_resonance_preview(hover_slot: String) -> void:
	# 计算若把 _chosen_element 灌注到 hover_slot 后，4 技能槽将拥有的不同元素
	var distinct: Array[StringName] = []
	for s: String in SLOTS:
		var elem: StringName = _chosen_element if s == hover_slot else _get_slot_element(s)
		if elem != &"none" and elem != &"" and not distinct.has(elem):
			distinct.append(elem)
	if distinct.size() >= 2:
		var ea: StringName = distinct[0]
		var eb: StringName = distinct[1]
		var name_a: String = String((ELEMENT_INFO.get(ea, {}) as Dictionary).get("name", String(ea)))
		var name_b: String = String((ELEMENT_INFO.get(eb, {}) as Dictionary).get("name", String(eb)))
		_res_badge_a.texture = UIStyle.get_enchant_badge_texture(ea)
		_res_badge_b.texture = UIStyle.get_enchant_badge_texture(eb)
		_res_label.text = "%s × %s" % [name_a, name_b]
		_resonance_bar.visible = true
		_resonance_bar.modulate.a = 1.0
	else:
		_resonance_bar.visible = false


func _lookup_resonance_name(ea: StringName, eb: StringName) -> String:
	var pair: Array[String] = [String(ea), String(eb)]
	pair.sort()
	var key: String = "%s_%s" % [pair[0], pair[1]]
	return String(RESONANCE_NAMES.get(key, "双元共鸣"))


func _on_skill_card_pressed(slot: String) -> void:
	if _phase != Phase.SELECT_SKILL:
		return
	_execute_stage4_infusion(slot)


## 阶段 4｜附魔灌注演出（~1.1s 高潮 + 0.45s 定格展示 → 收束淡出）
func _execute_stage4_infusion(target_slot: String) -> void:
	_phase = Phase.INFUSING
	_back_btn.visible = false
	_resonance_bar.visible = false

	var entry: Dictionary = _skill_cards[target_slot] as Dictionary
	var target_card: Control = entry["root"] as Control
	var base_pos: Vector2 = entry["base_pos"] as Vector2
	var meta: Dictionary = ELEMENT_INFO.get(_chosen_element, ELEMENT_INFO[&"fire"]) as Dictionary
	var elem_glow: Color = meta["glow"] as Color
	var elem_core: Color = meta["core"] as Color

	# 非目标技能卡略压暗，突出目标卡
	for s: String in SLOTS:
		var se: Dictionary = _skill_cards[s] as Dictionary
		var sc: Control = se["root"] as Control
		var stw: Tween = _make_tween().set_parallel(true)
		if s == target_slot:
			sc.z_index = 20
			stw.tween_property(sc, "position", base_pos + Vector2(0.0, -14.0), 0.18)
			stw.tween_property(sc, "scale", Vector2(1.06, 1.06), 0.18)
			stw.tween_property(sc, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.12)
		else:
			stw.tween_property(sc, "modulate", Color(0.55, 0.58, 0.62, 0.72), 0.22)
			stw.tween_property(sc, "scale", Vector2(0.95, 0.95), 0.22)

	var start_pt: Vector2 = _floating_core_root.position
	var end_pt: Vector2 = base_pos + SKILL_CARD_SIZE * Vector2(0.5, 0.34)

	# 1. 聚灵飞坠（~0.30s）：上方灵石核心蓄光收缩，化作元素能量流急速坠向目标技能卡中心
	_play_ui_sfx(&"sfx_enchant_select", -2.0)
	_play_ui_sfx(meta.get("sfx_cast", &"sfx_enchant_select") as StringName, -8.0)
	var orb: TextureRect = TextureRect.new()
	orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	orb.texture = _soft_disc_tex
	orb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	orb.size = Vector2(72.0, 72.0)
	orb.pivot_offset = Vector2(36.0, 36.0)
	orb.position = start_pt - Vector2(36.0, 36.0)
	orb.modulate = elem_core
	var add_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	orb.material = add_mat
	_vfx_layer.add_child(orb)

	# 能量流拖尾粒子（复用战斗 VFX 贴图或柔光粒）
	var trail: CPUParticles2D = CPUParticles2D.new()
	trail.position = Vector2(36.0, 36.0)
	trail.amount = 36
	trail.lifetime = 0.28
	trail.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	trail.emission_sphere_radius = 12.0
	trail.gravity = Vector2.ZERO
	trail.initial_velocity_min = 18.0
	trail.initial_velocity_max = 65.0
	trail.scale_amount_min = 0.35
	trail.scale_amount_max = 0.95
	trail.color = elem_glow
	trail.texture = _load_vfx_particle_tex(String(meta.get("vfx_tex", "")))
	trail.material = add_mat
	orb.add_child(trail)

	var seq: Tween = _make_tween()
	seq.tween_property(_floating_core_root, "scale", Vector2(0.15, 0.15), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	seq.parallel().tween_property(_floating_core_root, "modulate:a", 0.0, 0.20)
	seq.parallel().tween_property(orb, "position", end_pt - Vector2(36.0, 36.0), 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	seq.parallel().tween_property(orb, "scale", Vector2(1.45, 1.45), 0.30)

	var orb_id: int = orb.get_instance_id()
	# 2. 嵌合爆发（~0.25s）+ 3. 重铸定格（~0.55s）
	seq.tween_callback(func() -> void:
		var o: Object = instance_from_id(orb_id)
		if o is Node and is_instance_valid(o):
			(o as Node).queue_free()
		_play_ui_sfx(&"sfx_enchant_apply", 0.0)
		_play_ui_sfx(meta.get("sfx_hit", &"sfx_enchant_apply") as StringName, -6.5)
		_spawn_infusion_burst_vfx(end_pt, elem_glow, elem_core, String(meta.get("vfx_tex", "")))
		_shake_card(target_card, base_pos + Vector2(0.0, -14.0))
		# 立即写入实际战斗数据并切换为已附魔元素卡框 + 深墨铭牌字 + 元素角标
		if is_instance_valid(_combat) and _combat.has_method("set_skill_slot_element"):
			_combat.set_skill_slot_element(target_slot, _chosen_element)
		_apply_skill_card_element_visual(target_slot, _chosen_element)
	)
	# 停顿 1.0s（含 0.55s 重铸定格 + 0.45s 看清结果）后收束淡出
	seq.tween_interval(1.0)
	seq.tween_callback(func() -> void:
		_close_and_emit(_chosen_element, target_slot, false))


func _shake_card(card: Control, rest_pos: Vector2) -> void:
	var sh: Tween = _make_tween()
	sh.tween_property(card, "position", rest_pos + Vector2(-9.0, 6.0), 0.04)
	sh.tween_property(card, "position", rest_pos + Vector2(8.0, -5.0), 0.04)
	sh.tween_property(card, "position", rest_pos + Vector2(-5.0, 4.0), 0.04)
	sh.tween_property(card, "position", rest_pos + Vector2(4.0, -2.0), 0.04)
	sh.tween_property(card, "position", rest_pos, 0.06)


func _spawn_infusion_burst_vfx(center: Vector2, elem_glow: Color, elem_core: Color, vfx_tex_path: String) -> void:
	var add_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	# 冲击光环
	var ring: TextureRect = TextureRect.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.texture = _ring_burst_tex
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.size = Vector2(220.0, 220.0)
	ring.pivot_offset = Vector2(110.0, 110.0)
	ring.position = center - Vector2(110.0, 110.0)
	ring.scale = Vector2(0.25, 0.25)
	ring.modulate = elem_core
	ring.material = add_mat
	_vfx_layer.add_child(ring)

	var ring_id: int = ring.get_instance_id()
	var rtw: Tween = _make_tween().set_parallel(true)
	rtw.tween_property(ring, "scale", Vector2(1.75, 1.75), 0.38).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	rtw.tween_property(ring, "modulate:a", 0.0, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rtw.chain().tween_callback(func() -> void:
		var r: Object = instance_from_id(ring_id)
		if r is Node and is_instance_valid(r):
			(r as Node).queue_free())

	# 元素粒子爆发
	var burst: CPUParticles2D = CPUParticles2D.new()
	burst.position = center
	burst.one_shot = true
	burst.explosiveness = 0.92
	burst.amount = 42
	burst.lifetime = 0.55
	burst.direction = Vector2.UP
	burst.spread = 180.0
	burst.gravity = Vector2(0.0, 90.0)
	burst.initial_velocity_min = 90.0
	burst.initial_velocity_max = 260.0
	burst.damping_min = 120.0
	burst.damping_max = 200.0
	burst.scale_amount_min = 0.45
	burst.scale_amount_max = 1.15
	burst.color = elem_glow
	burst.texture = _load_vfx_particle_tex(vfx_tex_path)
	burst.material = add_mat
	_vfx_layer.add_child(burst)
	burst.emitting = true


func _on_skip_pressed() -> void:
	if _phase != Phase.SELECT_STONE:
		return
	_play_ui_sfx(&"sfx_enchant_hover", -3.0)
	_close_and_emit(&"", "", true)


func _close_and_emit(chosen_elem: StringName, chosen_slot: String, skipped: bool) -> void:
	var out_tw: Tween = _make_tween()
	out_tw.tween_property(_root, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	out_tw.tween_callback(func() -> void:
		_root.visible = false
		_phase = Phase.HIDDEN
		_clear_vfx_layer()
		if is_instance_valid(_combat) and _combat.has_method("set_ui_input_blocked"):
			_combat.set_ui_input_blocked(false)
		Input.mouse_mode = _prev_mouse_mode
		selection_finished.emit(chosen_elem, chosen_slot, skipped))


# ==============================================================================
# UI 构建与动态卡片装配
# ==============================================================================

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "EnchantOverlayRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = UIStyle.get_theme()
	add_child(_root)

	# 1. 半透明压暗 + 轻量模糊底层
	_blur_backdrop = ColorRect.new()
	_blur_backdrop.name = "BlurBackdrop"
	_blur_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blur_backdrop.color = Color.WHITE
	var blur_mat: ShaderMaterial = ShaderMaterial.new()
	blur_mat.shader = BACKDROP_BLUR_SHADER
	_blur_backdrop.material = blur_mat
	_root.add_child(_blur_backdrop)

	# 2. 成品水墨暗角幕布（bg_ink_vignette.png，中心透明 RGBA）
	_vignette_rect = TextureRect.new()
	_vignette_rect.name = "InkVignette"
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_rect.texture = UIStyle.get_enchant_ink_vignette_texture()
	_vignette_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_vignette_rect)

	# 3. 顶部标题卷轴底条（banner_scroll.png）
	_banner_root = Control.new()
	_banner_root.name = "BannerRoot"
	_banner_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_root.anchor_left = 0.5
	_banner_root.anchor_right = 0.5
	_banner_root.anchor_top = 0.0
	_banner_root.anchor_bottom = 0.0
	_banner_root.offset_left = -330.0
	_banner_root.offset_right = 330.0
	_banner_root.offset_top = 18.0
	_banner_root.offset_bottom = 144.0
	_root.add_child(_banner_root)

	var banner_tex: TextureRect = TextureRect.new()
	banner_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_tex.texture = UIStyle.get_enchant_banner_scroll_texture()
	banner_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner_root.add_child(banner_tex)

	_banner_title = UIStyle.make_label("择灵蕴兵", 38, UIStyle.COL_READY_GOLD, 3)
	var cal_font: Font = _get_calligraphy_font()
	if cal_font != null:
		_banner_title.add_theme_font_override("font", cal_font)
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner_title.offset_top = 4.0
	_banner_title.offset_bottom = -28.0
	_banner_root.add_child(_banner_title)

	_banner_sub = UIStyle.make_label("择一枚灵石，凝势入招", 14, Color(0.88, 0.85, 0.78, 0.92), 2)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner_sub.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_banner_sub.offset_top = -30.0
	_banner_sub.offset_bottom = -6.0
	_banner_root.add_child(_banner_sub)

	# 4. 灵石卡舞台容器
	_stone_stage = Control.new()
	_stone_stage.name = "StoneStage"
	_stone_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stone_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_stone_stage)

	# 5. 阶段 3 上方居中悬浮灵石核心
	_floating_core_root = Control.new()
	_floating_core_root.name = "FloatingCoreRoot"
	_floating_core_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_floating_core_root.visible = false
	_root.add_child(_floating_core_root)

	var core_add_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	core_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_floating_core_glow = TextureRect.new()
	_floating_core_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_floating_core_glow.texture = _soft_disc_tex
	_floating_core_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_floating_core_glow.size = Vector2(150.0, 150.0)
	_floating_core_glow.pivot_offset = Vector2(75.0, 75.0)
	_floating_core_glow.position = Vector2(-75.0, -75.0)
	_floating_core_glow.material = core_add_mat
	_floating_core_root.add_child(_floating_core_glow)

	_floating_core_stone = TextureRect.new()
	_floating_core_stone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_floating_core_stone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_floating_core_stone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_floating_core_stone.size = Vector2(106.0, 106.0)
	_floating_core_stone.position = Vector2(-53.0, -53.0)
	_floating_core_root.add_child(_floating_core_stone)

	_floating_core_label = UIStyle.make_label("", 15, UIStyle.COL_READY_GOLD, 2)
	_floating_core_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_floating_core_label.position = Vector2(-70.0, 52.0)
	_floating_core_label.size = Vector2(140.0, 24.0)
	_floating_core_root.add_child(_floating_core_label)

	# 6. 路线 B 共鸣实时预览横条（使用 banner_scroll.png 缩小版 + 双 badge_*.png）
	_resonance_bar = Control.new()
	_resonance_bar.name = "ResonancePreviewBar"
	_resonance_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resonance_bar.anchor_left = 0.5
	_resonance_bar.anchor_right = 0.5
	_resonance_bar.anchor_top = 0.0
	_resonance_bar.anchor_bottom = 0.0
	_resonance_bar.offset_left = -235.0
	_resonance_bar.offset_right = 235.0
	_resonance_bar.offset_top = 278.0
	_resonance_bar.offset_bottom = 330.0
	_resonance_bar.visible = false
	_root.add_child(_resonance_bar)

	var res_bg: TextureRect = TextureRect.new()
	res_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_bg.texture = UIStyle.get_enchant_banner_scroll_texture()
	res_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	res_bg.stretch_mode = TextureRect.STRETCH_SCALE
	res_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_resonance_bar.add_child(res_bg)

	var res_hbox: HBoxContainer = HBoxContainer.new()
	res_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	res_hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	res_hbox.add_theme_constant_override("separation", 8)
	_resonance_bar.add_child(res_hbox)

	_res_badge_a = TextureRect.new()
	_res_badge_a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_res_badge_a.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_res_badge_a.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_res_badge_a.custom_minimum_size = Vector2(30.0, 30.0)
	_res_badge_a.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	res_hbox.add_child(_res_badge_a)

	_res_label = UIStyle.make_label("", 16, UIStyle.COL_READY_GOLD, 2)
	_res_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	res_hbox.add_child(_res_label)

	_res_badge_b = TextureRect.new()
	_res_badge_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_res_badge_b.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_res_badge_b.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_res_badge_b.custom_minimum_size = Vector2(30.0, 30.0)
	_res_badge_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	res_hbox.add_child(_res_badge_b)

	# 7. 技能卡舞台容器
	_skill_stage = Control.new()
	_skill_stage.name = "SkillStage"
	_skill_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_skill_stage)

	# 8. 右下角「跳过 / 保持当前」与左下角「重选灵石」成品贴图按钮
	_skip_btn = Button.new()
	_skip_btn.text = "保持当前（跳过）"
	_skip_btn.anchor_left = 1.0
	_skip_btn.anchor_right = 1.0
	_skip_btn.anchor_top = 1.0
	_skip_btn.anchor_bottom = 1.0
	_skip_btn.offset_left = -212.0
	_skip_btn.offset_right = -32.0
	_skip_btn.offset_top = -66.0
	_skip_btn.offset_bottom = -22.0
	_skip_btn.add_theme_font_size_override("font_size", 15)
	UIStyle.apply_three_state_button(_skip_btn, false)
	_skip_btn.pressed.connect(_on_skip_pressed)
	_skip_btn.visible = false
	_root.add_child(_skip_btn)

	_back_btn = Button.new()
	_back_btn.text = "重选灵石（右键）"
	_back_btn.anchor_left = 0.0
	_back_btn.anchor_right = 0.0
	_back_btn.anchor_top = 1.0
	_back_btn.anchor_bottom = 1.0
	_back_btn.offset_left = 32.0
	_back_btn.offset_right = 212.0
	_back_btn.offset_top = -66.0
	_back_btn.offset_bottom = -22.0
	_back_btn.add_theme_font_size_override("font_size", 15)
	UIStyle.apply_three_state_button(_back_btn, false)
	_back_btn.pressed.connect(_return_to_stone_selection)
	_back_btn.visible = false
	_root.add_child(_back_btn)

	# 9. 顶层演出 VFX 容器
	_vfx_layer = Control.new()
	_vfx_layer.name = "InfusionVFXLayer"
	_vfx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vfx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_vfx_layer)


func _rebuild_stone_cards() -> void:
	for child: Node in _stone_stage.get_children():
		child.queue_free()
	_stone_cards.clear()

	var vp: Vector2 = _get_vp_size()
	var count: int = _offered_elements.size()
	var spacing: float = 248.0 if count <= 3 else 238.0
	var total_w: float = float(count - 1) * spacing
	var center_x: float = vp.x * 0.5
	var base_y: float = vp.y * 0.54 - STONE_CARD_SIZE.y * 0.5

	for i: int in range(count):
		var elem: StringName = _offered_elements[i]
		var meta: Dictionary = ELEMENT_INFO.get(elem, ELEMENT_INFO[&"fire"]) as Dictionary
		var rel: float = float(i) - float(count - 1) * 0.5
		var arc_y: float = absf(rel) * absf(rel) * 10.0
		var rot_deg: float = rel * 2.6
		var pos: Vector2 = Vector2(center_x - total_w * 0.5 + float(i) * spacing - STONE_CARD_SIZE.x * 0.5, base_y + arc_y)

		var card: Control = Control.new()
		card.name = "StoneCard_" + String(elem)
		card.size = STONE_CARD_SIZE
		card.pivot_offset = STONE_CARD_SIZE * 0.5
		card.position = pos
		card.rotation_degrees = rot_deg
		_stone_stage.add_child(card)

		# 成品附魔石竖卡底板（card_stone_<element>.png）+ 轻量流光 Shader
		var bg: TextureRect = TextureRect.new()
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.texture = UIStyle.get_enchant_stone_card_texture(elem)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = CARD_SHEEN_SHADER
		mat.set_shader_parameter("glow_color", meta["glow"] as Color)
		mat.set_shader_parameter("hover_strength", 0.0)
		bg.material = mat
		card.add_child(bg)

		# 中上部悬浮灵石主图（stone_<element>.png）
		var stone_rect: TextureRect = TextureRect.new()
		stone_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stone_rect.texture = UIStyle.get_enchant_stone_texture(elem)
		stone_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stone_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		stone_rect.position = Vector2(40.0, 48.0)
		stone_rect.size = Vector2(138.0, 138.0)
		card.add_child(stone_rect)

		# 右上角小号元素纹章角标（badge_<element>.png）
		var badge: TextureRect = TextureRect.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.texture = UIStyle.get_enchant_badge_texture(elem)
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.position = Vector2(STONE_CARD_SIZE.x - 52.0, 14.0)
		badge.size = Vector2(38.0, 38.0)
		card.add_child(badge)

		# 下方元素名与极简特性短语
		var name_lbl: Label = UIStyle.make_label(String(meta["name"]), 24, meta["core"] as Color, 2)
		var cal_font: Font = _get_calligraphy_font()
		if cal_font != null:
			name_lbl.add_theme_font_override("font", cal_font)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.position = Vector2(18.0, 212.0)
		name_lbl.size = Vector2(STONE_CARD_SIZE.x - 36.0, 34.0)
		card.add_child(name_lbl)

		var tag_lbl: Label = UIStyle.make_label(String(meta["tagline"]), 13, Color(0.86, 0.84, 0.79, 0.94), 2)
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.position = Vector2(16.0, 250.0)
		tag_lbl.size = Vector2(STONE_CARD_SIZE.x - 32.0, 24.0)
		card.add_child(tag_lbl)

		# 透明热区按钮（严禁 StyleBoxFlat）
		var hit_btn: Button = Button.new()
		hit_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_clear_button_boxes(hit_btn)
		hit_btn.mouse_entered.connect(_on_stone_card_hovered.bind(i, true))
		hit_btn.mouse_exited.connect(_on_stone_card_hovered.bind(i, false))
		hit_btn.pressed.connect(_on_stone_card_pressed.bind(elem))
		card.add_child(hit_btn)

		_stone_cards.append({
			"root": card,
			"element": elem,
			"mat": mat,
			"base_pos": pos,
			"base_rot": rot_deg,
		})


func _rebuild_skill_cards() -> void:
	for child: Node in _skill_stage.get_children():
		child.queue_free()
	_skill_cards.clear()

	var vp: Vector2 = _get_vp_size()
	var weapon_id: StringName = _get_current_weapon_id()
	var spacing: float = 232.0
	var total_w: float = float(SLOTS.size() - 1) * spacing
	var start_x: float = vp.x * 0.5 - total_w * 0.5 - SKILL_CARD_SIZE.x * 0.5
	var base_y: float = vp.y - SKILL_CARD_SIZE.y - 60.0

	for i: int in range(SLOTS.size()):
		var slot: String = SLOTS[i]
		var pos: Vector2 = Vector2(start_x + float(i) * spacing, base_y)

		var card: Control = Control.new()
		card.name = "SkillCard_" + slot
		card.size = SKILL_CARD_SIZE
		card.pivot_offset = SKILL_CARD_SIZE * 0.5
		card.position = pos
		_skill_stage.add_child(card)

		# 层 1：未附魔素石技能卡底板（card_skill_base.png）
		var base_rect: TextureRect = TextureRect.new()
		base_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		base_rect.texture = UIStyle.get_enchant_skill_card_base_texture()
		base_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		base_rect.stretch_mode = TextureRect.STRETCH_SCALE
		base_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var mat_base: ShaderMaterial = ShaderMaterial.new()
		mat_base.shader = CARD_SHEEN_SHADER
		mat_base.set_shader_parameter("hover_strength", 0.0)
		base_rect.material = mat_base
		card.add_child(base_rect)

		# 层 2：技能图标（锚点与 frame_skill_*.png 镂空洞 88..248 x 83..243 像素级对齐，切换零跳动）
		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.texture = UIStyle.get_skill_icon_texture(i + 1, weapon_id)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_SCALE
		icon_rect.anchor_left = SKILL_ICON_ANCHOR_LEFT
		icon_rect.anchor_top = SKILL_ICON_ANCHOR_TOP
		icon_rect.anchor_right = SKILL_ICON_ANCHOR_RIGHT
		icon_rect.anchor_bottom = SKILL_ICON_ANCHOR_BOTTOM
		icon_rect.offset_left = 0.0
		icon_rect.offset_top = 0.0
		icon_rect.offset_right = 0.0
		icon_rect.offset_bottom = 0.0
		card.add_child(icon_rect)

		# 层 3：已附魔技能卡框（frame_skill_<elem>.png，上半部已镂空透明，覆盖于图标之上）
		var frame_rect: TextureRect = TextureRect.new()
		frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame_rect.stretch_mode = TextureRect.STRETCH_SCALE
		frame_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var mat_frame: ShaderMaterial = ShaderMaterial.new()
		mat_frame.shader = CARD_SHEEN_SHADER
		mat_frame.set_shader_parameter("hover_strength", 0.0)
		frame_rect.material = mat_frame
		card.add_child(frame_rect)

		# 层 4：右上角已附魔元素纹章角标（badge_<elem>.png）
		var badge_rect: TextureRect = TextureRect.new()
		badge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge_rect.position = Vector2(SKILL_CARD_SIZE.x - 48.0, 12.0)
		badge_rect.size = Vector2(36.0, 36.0)
		card.add_child(badge_rect)

		# 键位小标（纯描边文字，无几何方框）
		var key_lbl: Label = UIStyle.make_label("[%s]" % slot, 13, UIStyle.COL_READY_GOLD, 2)
		key_lbl.position = Vector2(18.0, 16.0)
		key_lbl.size = Vector2(34.0, 22.0)
		card.add_child(key_lbl)

		# 下半部铭牌文字（未附魔暖米白 / 已附魔深墨炭黑，自动自适应对比度）
		var skill_name: String = _get_skill_display_name(slot)
		var name_lbl: Label = UIStyle.make_label(skill_name, 17, UIStyle.COL_IVORY_TEXT, 2)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.position = Vector2(22.0, 202.0)
		name_lbl.size = Vector2(SKILL_CARD_SIZE.x - 44.0, 42.0)
		card.add_child(name_lbl)

		var elem_lbl: Label = UIStyle.make_label("素石未附魔", 12, Color(0.76, 0.78, 0.80, 0.92), 1)
		elem_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elem_lbl.position = Vector2(22.0, 244.0)
		elem_lbl.size = Vector2(SKILL_CARD_SIZE.x - 44.0, 22.0)
		card.add_child(elem_lbl)

		# 透明热区按钮
		var hit_btn: Button = Button.new()
		hit_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_clear_button_boxes(hit_btn)
		hit_btn.mouse_entered.connect(_on_skill_card_hovered.bind(slot, true))
		hit_btn.mouse_exited.connect(_on_skill_card_hovered.bind(slot, false))
		hit_btn.pressed.connect(_on_skill_card_pressed.bind(slot))
		card.add_child(hit_btn)

		_skill_cards[slot] = {
			"root": card,
			"base_rect": base_rect,
			"frame_rect": frame_rect,
			"badge_rect": badge_rect,
			"name_lbl": name_lbl,
			"elem_lbl": elem_lbl,
			"mat_base": mat_base,
			"mat_frame": mat_frame,
			"base_pos": pos,
		}

		_apply_skill_card_element_visual(slot, _get_slot_element(slot))


func _apply_skill_card_element_visual(slot: String, elem: StringName) -> void:
	if not _skill_cards.has(slot):
		return
	var entry: Dictionary = _skill_cards[slot] as Dictionary
	var base_rect: TextureRect = entry["base_rect"] as TextureRect
	var frame_rect: TextureRect = entry["frame_rect"] as TextureRect
	var badge_rect: TextureRect = entry["badge_rect"] as TextureRect
	var name_lbl: Label = entry["name_lbl"] as Label
	var elem_lbl: Label = entry["elem_lbl"] as Label

	var is_enchanted: bool = (elem != &"none" and elem != &"")
	base_rect.visible = not is_enchanted
	frame_rect.visible = is_enchanted
	badge_rect.visible = is_enchanted

	if is_enchanted:
		frame_rect.texture = UIStyle.get_enchant_skill_frame_texture(elem)
		badge_rect.texture = UIStyle.get_enchant_badge_texture(elem)
		var meta: Dictionary = ELEMENT_INFO.get(elem, ELEMENT_INFO[&"fire"]) as Dictionary
		# frame_skill_*.png 下半部铭牌为浅宣纸/浅岩色 -> 自动切换为深墨炭黑文字，确保高对比易读
		name_lbl.add_theme_color_override("font_color", Color(0.10, 0.09, 0.08, 1.0))
		name_lbl.add_theme_color_override("font_outline_color", Color(0.95, 0.92, 0.85, 0.45))
		name_lbl.add_theme_constant_override("outline_size", 1)
		name_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.0))

		elem_lbl.text = "已蕴 · " + String(meta["name"])
		elem_lbl.add_theme_color_override("font_color", Color(0.22, 0.19, 0.16, 0.95))
		elem_lbl.add_theme_color_override("font_outline_color", Color(0.95, 0.92, 0.85, 0.35))
		elem_lbl.add_theme_constant_override("outline_size", 1)
		elem_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.0))
	else:
		# card_skill_base.png 下半部铭牌为深炭色 -> 使用暖米白/淡金文字
		name_lbl.add_theme_color_override("font_color", Color(0.95, 0.91, 0.80, 1.0))
		name_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.05, 0.94))
		name_lbl.add_theme_constant_override("outline_size", 2)
		name_lbl.add_theme_color_override("font_shadow_color", Color(0.01, 0.015, 0.02, 0.85))

		elem_lbl.text = "素石未附魔"
		elem_lbl.add_theme_color_override("font_color", Color(0.74, 0.76, 0.78, 0.90))
		elem_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.05, 0.92))
		elem_lbl.add_theme_constant_override("outline_size", 1)
		elem_lbl.add_theme_color_override("font_shadow_color", Color(0.01, 0.015, 0.02, 0.80))


# ==============================================================================
# 调试/验收快捷辅助接口
# ==============================================================================

func debug_hover_stone(index: int) -> void:
	if index >= 0 and index < _stone_cards.size():
		_on_stone_card_hovered(index, true)


func debug_select_stone(elem: StringName) -> void:
	_on_stone_card_pressed(elem)


func debug_hover_skill(slot: String) -> void:
	if _skill_cards.has(slot):
		_on_skill_card_hovered(slot, true)


func debug_infuse_skill(slot: String) -> void:
	if _skill_cards.has(slot):
		_on_skill_card_pressed(slot)


# ==============================================================================
# 内部工具方法
# ==============================================================================

func _get_vp_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp != null:
		var sz: Vector2 = vp.get_visible_rect().size
		if sz.x > 100.0 and sz.y > 100.0:
			return sz
	return Vector2(1280.0, 720.0)


func _get_current_weapon_id() -> StringName:
	if is_instance_valid(_combat) and _combat.has_method("get_current_weapon_id"):
		return UIStyle.normalize_weapon_id(_combat.get_current_weapon_id())
	return &"straight_sword"


func _get_slot_element(slot: String) -> StringName:
	if is_instance_valid(_combat) and _combat.has_method("get_skill_slot_element"):
		return _combat.get_skill_slot_element(slot) as StringName
	return &"none"


func _get_skill_display_name(slot: String) -> String:
	if is_instance_valid(_combat) and _combat.has_method("get_skill_slot_display_name"):
		return String(_combat.get_skill_slot_display_name(slot))
	return "招式 " + slot


func _play_ui_sfx(key: StringName, volume_db: float = -4.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream: AudioStream = CombatSFX.get_stream(key)
	if stream == null:
		return
	var player_audio: AudioStreamPlayer = AudioStreamPlayer.new()
	player_audio.stream = stream
	player_audio.volume_db = volume_db
	player_audio.bus = &"SFX"
	add_child(player_audio)
	player_audio.finished.connect(player_audio.queue_free)
	player_audio.play()


func _load_vfx_particle_tex(res_path: String) -> Texture2D:
	if not res_path.is_empty():
		var t: Texture2D = UIStyle.get_texture_by_res_path(res_path)
		if t != null:
			return t
	return _soft_disc_tex


func _set_mat_sheen_by_id(val: float, mat_id: int) -> void:
	var obj: Object = instance_from_id(mat_id)
	if obj is ShaderMaterial and is_instance_valid(obj):
		(obj as ShaderMaterial).set_shader_parameter("sheen_progress", val)


func _make_tween() -> Tween:
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	_active_tweens.append(tw)
	return tw


func _kill_active_tweens() -> void:
	for tw: Tween in _active_tweens:
		if is_instance_valid(tw):
			tw.kill()
	_active_tweens.clear()


func _clear_vfx_layer() -> void:
	if is_instance_valid(_vfx_layer):
		for child: Node in _vfx_layer.get_children():
			child.queue_free()


static func _clear_button_boxes(btn: Button) -> void:
	var empty: StyleBoxEmpty = StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	btn.add_theme_stylebox_override("focus", empty)
	btn.add_theme_stylebox_override("disabled", empty)


static func _get_calligraphy_font() -> Font:
	if _calligraphy_font_cache != null:
		return _calligraphy_font_cache
	if ResourceLoader.exists(CALLIGRAPHY_FONT_PATH):
		var loaded: Resource = load(CALLIGRAPHY_FONT_PATH)
		if loaded is Font:
			_calligraphy_font_cache = loaded as Font
			return _calligraphy_font_cache
	return UIStyle.get_wuxia_font()


static func _create_radial_glow_tex(tex_size: int) -> ImageTexture:
	var img: Image = Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	var c: float = float(tex_size - 1) * 0.5
	var inv_r: float = 1.0 / maxf(c, 1.0)
	for y: int in range(tex_size):
		for x: int in range(tex_size):
			var dx: float = (float(x) - c) * inv_r
			var dy: float = (float(y) - c) * inv_r
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = clampf(pow(maxf(0.0, 1.0 - d), 2.1), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func _create_ring_tex(tex_size: int) -> ImageTexture:
	var img: Image = Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	var c: float = float(tex_size - 1) * 0.5
	var inv_r: float = 1.0 / maxf(c, 1.0)
	for y: int in range(tex_size):
		for x: int in range(tex_size):
			var dx: float = (float(x) - c) * inv_r
			var dy: float = (float(y) - c) * inv_r
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = exp(-pow((d - 0.76) / 0.09, 2.0))
			if d > 0.98:
				a = 0.0
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)
