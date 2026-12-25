extends "res://scripts/main.gd"

## 悬崖古驿小院主控脚本（严格零动态生成建筑/道具）：
## - 所有建筑、石板、围墙、岩壁、道具、灯光与特效均静态编排于 courtyard_hub.tscn
## - 负责复用主角控制器与兵器系统、轻度火光呼吸、东门「演武场入口」、西侧「兵器架切换」与北牌坊「踏入秘境」闭环

const TRAINING_ARENA_SCENE: String = "res://scenes/training/valley_training_preview.tscn"
const SECRET_REALM_SCENE: String = "res://scenes/secret_realm/secret_realm_arena.tscn"
const WEAPON_SELECT_OVERLAY_SCENE: PackedScene = preload("res://scenes/ui/WeaponSelectionOverlay.tscn")
const COMBAT_SCRIPT: Script = preload("res://scripts/combat/player_combat.gd")
const COMBAT_SKILL_HUD_SCRIPT: Script = preload("res://scripts/ui/combat_skill_hud.gd")
const UIStyle: GDScript = preload("res://assets/ui/theme/loopbound_ui_style.gd")
const PROMPT_FONT: Font = preload("res://assets/fonts/SourceHanSerifCN-SemiBold.otf")

const NORTH_PORTAL_TRIGGER_POS: Vector3 = Vector3(0.0, 0.0, -10.35)
const NORTH_PORTAL_TRIGGER_RADIUS: float = 3.1
const WEST_RACK_TRIGGER_POS: Vector3 = Vector3(-5.55, 0.0, 0.05)
const WEST_RACK_TRIGGER_RADIUS: float = 2.6

var _in_training_zone: bool = false
var _in_portal_zone: bool = false
var _in_weapon_rack_zone: bool = false
var _is_transitioning: bool = false
var _combat: Node = null
var _hud_layer: CanvasLayer = null
var _skill_hud: CombatSkillHUD = null
var _weapon_overlay: CanvasLayer = null
var _prompt_layer: CanvasLayer = null
var _prompt_wrap: Control = null
var _prompt_label: Label = null
var _fade_rect: ColorRect = null
var _vignette_fade: TextureRect = null
var _flicker_lights: Array[Dictionary] = []
var _time_accum: float = 0.0


func _get_run_manager() -> Node:
	return get_node_or_null("/root/RunManager")


func _ready() -> void:
	_apply_baked_material_overrides()
	super._ready()
	var rm: Node = _get_run_manager()
	if rm != null:
		rm.call("reset_to_courtyard")
		if is_instance_valid(_combat):
			rm.call("apply_run_state_to_combat", _combat)
	_setup_courtyard_ui()
	_bind_training_trigger()
	_collect_flicker_lights()
	_play_fade_in()


func build_arena() -> void:
	# 所有小院建筑、石板、围墙、崖岩与灯光已静态手工编排于 courtyard_hub.tscn，严禁代码动态生成。
	pass


func _apply_baked_material_overrides() -> void:
	var mat_cache: Dictionary = {}
	_apply_mat_meta_recursive(self, mat_cache)


func _load_cached_material(mpath: String, mat_cache: Dictionary) -> Material:
	if mat_cache.has(mpath):
		return mat_cache[mpath] as Material
	var res: Material = load(mpath) as Material
	if res != null:
		mat_cache[mpath] = res
	return res


func _apply_mat_meta_recursive(node: Node, mat_cache: Dictionary) -> void:
	if node.has_meta("mat_all"):
		var mpath: String = String(node.get_meta("mat_all"))
		var mat: Material = _load_cached_material(mpath, mat_cache)
		if mat != null:
			_override_all_surfaces_runtime(node, mat)
	if node.has_meta("mat_kw"):
		var kw_map: Dictionary = node.get_meta("mat_kw") as Dictionary
		for kw: String in kw_map:
			var mpath: String = String(kw_map[kw])
			var mat: Material = _load_cached_material(mpath, mat_cache)
			if mat != null:
				_override_keyword_surfaces_runtime(node, kw, mat)
	for c: Node in node.get_children():
		_apply_mat_meta_recursive(c, mat_cache)


func _override_all_surfaces_runtime(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(s, mat)
	for c: Node in node.get_children():
		_override_all_surfaces_runtime(c, mat)


func _override_keyword_surfaces_runtime(node: Node, keyword: String, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var sm: Material = mi.mesh.surface_get_material(s)
				if sm != null and sm.resource_name.contains(keyword):
					mi.set_surface_override_material(s, mat)
	for c: Node in node.get_children():
		_override_keyword_surfaces_runtime(c, keyword, mat)


func build_player() -> void:
	super.build_player()
	var spawn: Marker3D = get_node_or_null("PlayerSpawn") as Marker3D
	if spawn != null:
		player.global_position = spawn.global_position
	# 主角初始朝向正北 (-Z)
	if player.visual != null:
		player.visual.rotation.y = PI
	# 挂载战斗节点以保持手持兵器与兵器架换兵同步，但在安全庭院内禁用所有攻击与技能释放
	_combat = COMBAT_SCRIPT.new()
	_combat.name = "Combat"
	player.add_child(_combat)
	_combat.set("ui_input_blocked", true)
	if _combat.has_signal("weapon_equipped"):
		_combat.weapon_equipped.connect(_on_courtyard_weapon_equipped)


func _on_courtyard_weapon_equipped(weapon_data: WeaponData) -> void:
	var rm: Node = _get_run_manager()
	if weapon_data != null and rm != null:
		rm.call("set_selected_weapon", weapon_data.weapon_id)
	_refresh_prompt_text()


func build_camera() -> void:
	super.build_camera()
	# 初始镜头在主角身后朝正北 (-Z)，直接对标 16:9 概念图构图
	camera_rig.rotation.y = 0.0
	camera_rig.pitch.rotation_degrees.x = -11.0
	camera_rig.distance = 4.6
	camera_rig.arm.spring_length = 4.6


func _setup_courtyard_ui() -> void:
	# 挂载庭院主 HUD：仅保留左下角墨色兵器铭牌，隐藏底部战斗技能栏（庭院为非战斗安全区）
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "CourtyardSkillHUDLayer"
	_hud_layer.layer = 12
	add_child(_hud_layer)

	_skill_hud = COMBAT_SKILL_HUD_SCRIPT.new() as CombatSkillHUD
	_hud_layer.add_child(_skill_hud)
	var bottom_skill_bar: Control = _skill_hud.get_node_or_null("BottomCenterSkillBar") as Control
	if bottom_skill_bar != null:
		bottom_skill_bar.visible = false
	if is_instance_valid(_combat):
		_skill_hud.bind_combat(_combat)

	# 挂载兵器架墨底横排竖卡选武器面板
	_weapon_overlay = WEAPON_SELECT_OVERLAY_SCENE.instantiate() as CanvasLayer
	add_child(_weapon_overlay)
	_weapon_overlay.connect("weapon_selected", _on_weapon_overlay_selected)
	_weapon_overlay.connect("overlay_closed", _on_weapon_overlay_closed)

	_prompt_layer = CanvasLayer.new()
	_prompt_layer.name = "CourtyardInteractUI"
	_prompt_layer.layer = 20
	add_child(_prompt_layer)

	# 底部居中东方武侠风交互提示（复用 banner_scroll.png，无几何方框）
	var center_box: CenterContainer = CenterContainer.new()
	center_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	center_box.offset_top = -124.0
	center_box.offset_bottom = -56.0
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_layer.add_child(center_box)

	_prompt_wrap = Control.new()
	_prompt_wrap.custom_minimum_size = Vector2(360.0, 62.0)
	_prompt_wrap.visible = false
	_prompt_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_box.add_child(_prompt_wrap)

	var prompt_bg: TextureRect = TextureRect.new()
	prompt_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_bg.texture = UIStyle.get_enchant_banner_scroll_texture()
	prompt_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prompt_bg.stretch_mode = TextureRect.STRETCH_SCALE
	prompt_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_prompt_wrap.add_child(prompt_bg)

	_prompt_label = Label.new()
	_prompt_label.text = "[E]  进入演武场"
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_prompt_label.add_theme_font_override("font", PROMPT_FONT)
	_prompt_label.add_theme_font_size_override("font_size", 19)
	_prompt_label.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78, 1.0))
	_prompt_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.05, 0.95))
	_prompt_label.add_theme_constant_override("outline_size", 2)
	_prompt_wrap.add_child(_prompt_label)

	# 平滑黑屏 + 水墨暗角淡入淡出遮罩
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_layer.add_child(_fade_rect)

	_vignette_fade = TextureRect.new()
	_vignette_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette_fade.texture = UIStyle.get_enchant_ink_vignette_texture()
	_vignette_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette_fade.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette_fade.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_vignette_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_layer.add_child(_vignette_fade)


func _play_fade_in() -> void:
	if _fade_rect == null:
		return
	# 若由 SceneTransitionManager 过场进入，则由全局幕布统一负责平滑淡出，禁止双层黑幕打架
	if "--capture-renders" in OS.get_cmdline_user_args() or (SceneTransitionManager != null and SceneTransitionManager.is_transitioning()):
		_fade_rect.color.a = 0.0
		return
	var tw: Tween = create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _bind_training_trigger() -> void:
	var area: Area3D = get_node_or_null("Interactions/TrainingArenaTrigger") as Area3D
	if area == null:
		return
	area.body_entered.connect(_on_training_area_entered)
	area.body_exited.connect(_on_training_area_exited)


func _on_training_area_entered(body: Node3D) -> void:
	if body == player:
		_in_training_zone = true
		_refresh_prompt_text()


func _on_training_area_exited(body: Node3D) -> void:
	if body == player:
		_in_training_zone = false
		_refresh_prompt_text()


func _refresh_prompt_text() -> void:
	if _prompt_wrap == null or _prompt_label == null:
		return
	if _is_transitioning or (is_instance_valid(_weapon_overlay) and bool(_weapon_overlay.call("is_open"))):
		_prompt_wrap.visible = false
		return
	var rm: Node = _get_run_manager()
	var selected_wid: StringName = rm.get("selected_weapon_id") if rm != null else &"straight_sword"
	if _in_portal_zone:
		var wname: String = UIStyle.get_plain_weapon_name(selected_wid)
		_prompt_label.text = "[E]  踏入秘境（携 %s）" % wname
		_prompt_wrap.visible = true
	elif _in_weapon_rack_zone:
		var wname2: String = UIStyle.get_plain_weapon_name(selected_wid)
		_prompt_label.text = "[E]  择选兵器（当前：%s）" % wname2
		_prompt_wrap.visible = true
	elif _in_training_zone:
		_prompt_label.text = "[E]  进入演武场"
		_prompt_wrap.visible = true
	else:
		_prompt_wrap.visible = false


func open_weapon_select_overlay() -> void:
	if _is_transitioning or not is_instance_valid(_weapon_overlay) or bool(_weapon_overlay.call("is_open")):
		return
	if is_instance_valid(player):
		player.set("ui_input_blocked", true)
	if is_instance_valid(camera_rig):
		camera_rig.set("input_blocked", true)
	if _prompt_wrap != null:
		_prompt_wrap.visible = false
	_weapon_overlay.call("open_for_combat", _combat)


func _on_weapon_overlay_selected(weapon_data: WeaponData) -> void:
	var rm: Node = _get_run_manager()
	if weapon_data != null and rm != null:
		rm.call("set_selected_weapon", weapon_data.weapon_id)
	if is_instance_valid(_skill_hud):
		_skill_hud.refresh_all_slots()


func _on_weapon_overlay_closed() -> void:
	if is_instance_valid(player):
		player.set("ui_input_blocked", false)
	if is_instance_valid(camera_rig):
		camera_rig.set("input_blocked", false)
	_refresh_prompt_text()


func _unhandled_input(event: InputEvent) -> void:
	if _is_transitioning:
		return
	if is_instance_valid(_weapon_overlay) and bool(_weapon_overlay.call("is_open")):
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.physical_keycode == KEY_E:
			if _in_portal_zone:
				_enter_secret_realm()
				get_viewport().set_input_as_handled()
			elif _in_weapon_rack_zone:
				open_weapon_select_overlay()
				get_viewport().set_input_as_handled()
			elif _in_training_zone:
				_enter_training_arena()
				get_viewport().set_input_as_handled()


func _enter_secret_realm() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	if _prompt_wrap != null:
		_prompt_wrap.visible = false
	var wid: StringName = &"straight_sword"
	if is_instance_valid(_combat) and _combat.has_method("get_current_weapon_id"):
		wid = _combat.get_current_weapon_id()
	var rm: Node = _get_run_manager()
	if rm != null:
		rm.call("start_new_run", wid)
	_transition_to_scene(SECRET_REALM_SCENE, "前往 · 秘境")


func _enter_training_arena() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	if _prompt_wrap != null:
		_prompt_wrap.visible = false
	_transition_to_scene(TRAINING_ARENA_SCENE, "前往 · 演武场")


func _transition_to_scene(scene_path: String, subtitle: String = "") -> void:
	if SceneTransitionManager != null:
		SceneTransitionManager.transition_to_scene(scene_path, subtitle)
	else:
		get_tree().change_scene_to_file(scene_path)


func _collect_flicker_lights() -> void:
	var light_paths: Array[Array] = [
		["Lighting/BrazierLight", 0.24, 5.2],
		["Lighting/EastLanternLight", 0.08, 2.7],
		["Lighting/ArchLanternLightLeft", 0.07, 3.1],
		["Lighting/ArchLanternLightRight", 0.07, 2.9],
		["Lighting/PortalRiftLight", 0.12, 1.8],
	]
	for item: Array in light_paths:
		var l: OmniLight3D = get_node_or_null(String(item[0])) as OmniLight3D
		if l != null:
			_flicker_lights.append({
				"node": l,
				"base": l.light_energy,
				"amp": float(item[1]),
				"freq": float(item[2]),
				"phase": randf() * TAU,
			})


func _process(delta: float) -> void:
	_time_accum += delta
	for entry: Dictionary in _flicker_lights:
		var l: OmniLight3D = entry["node"] as OmniLight3D
		if is_instance_valid(l):
			var base_e: float = float(entry["base"])
			var amp: float = float(entry["amp"])
			var freq: float = float(entry["freq"])
			var ph: float = float(entry["phase"])
			var wave: float = sin(_time_accum * freq + ph) * 0.65 + sin(_time_accum * freq * 2.13 + ph) * 0.35
			l.light_energy = maxf(0.1, base_e * (1.0 + wave * amp))

	if is_instance_valid(player) and not _is_transitioning:
		var p_xz: Vector2 = Vector2(player.global_position.x, player.global_position.z)
		var portal_near: bool = p_xz.distance_to(Vector2(NORTH_PORTAL_TRIGGER_POS.x, NORTH_PORTAL_TRIGGER_POS.z)) <= NORTH_PORTAL_TRIGGER_RADIUS
		var rack_near: bool = p_xz.distance_to(Vector2(WEST_RACK_TRIGGER_POS.x, WEST_RACK_TRIGGER_POS.z)) <= WEST_RACK_TRIGGER_RADIUS
		if portal_near != _in_portal_zone or rack_near != _in_weapon_rack_zone:
			_in_portal_zone = portal_near
			_in_weapon_rack_zone = rack_near
			_refresh_prompt_text()

