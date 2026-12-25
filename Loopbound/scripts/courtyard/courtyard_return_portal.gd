extends Area3D

## 演武场边缘返回触发器（独立挂载于测试场景边缘，零干扰现有战斗/技能/AI逻辑）

const COURTYARD_SCENE: String = "res://scenes/courtyard/courtyard_hub.tscn"
const PROMPT_FONT: Font = preload("res://assets/fonts/SourceHanSerifCN-SemiBold.otf")

var _player_inside: bool = false
var _is_transitioning: bool = false
var _ui_layer: CanvasLayer = null
var _prompt_panel: PanelContainer = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_build_ui()


func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "CourtyardReturnUI"
	_ui_layer.layer = 20
	add_child(_ui_layer)

	var center_box := CenterContainer.new()
	center_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	center_box.offset_top = -118.0
	center_box.offset_bottom = -64.0
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(center_box)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.visible = false
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.070, 0.095, 0.84)
	style.border_color = Color(0.76, 0.64, 0.42, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	_prompt_panel.add_theme_stylebox_override("panel", style)
	center_box.add_child(_prompt_panel)

	var lbl := Label.new()
	lbl.text = "[E]  返回古驿小院"
	lbl.add_theme_font_override("font", PROMPT_FONT)
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78, 1.0))
	_prompt_panel.add_child(lbl)


func _on_body_entered(body: Node3D) -> void:
	if body.name == "Player":
		_player_inside = true
		if _prompt_panel != null and not _is_transitioning:
			_prompt_panel.visible = true


func _on_body_exited(body: Node3D) -> void:
	if body.name == "Player":
		_player_inside = false
		if _prompt_panel != null:
			_prompt_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if _is_transitioning or not _player_inside:
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.physical_keycode == KEY_E:
			_return_to_courtyard()
			get_viewport().set_input_as_handled()


func _return_to_courtyard() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	if _prompt_panel != null:
		_prompt_panel.visible = false
	if SceneTransitionManager != null:
		SceneTransitionManager.transition_to_scene(COURTYARD_SCENE, "重返山门")
	else:
		get_tree().change_scene_to_file(COURTYARD_SCENE)
