extends "res://scripts/combat/arena.gd"

var skill: Node
var dummy: Node3D
var close_camera: Camera3D
var chase_camera: Camera3D
var status: Label
var spawn := Vector3(-5, 0, 0.8)
var replay_pending := false

func _ready() -> void:
	super._ready()
	skill = player.get_node("Combat").dash_slash
	skill.cooldown = 0.0
	dummy = get_node("TrainingDummy")
	chase_camera = get_viewport().get_camera_3d()
	close_camera = Camera3D.new()
	add_child(close_camera)
	close_camera.fov = 34
	close_camera.look_at_from_position(Vector3(0.7, 2.55, -3.0), Vector3(-5, 0.95, -1.1))
	chase_camera.make_current()
	camera_rig.distance = 4.6
	reset_preview()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var layer := CanvasLayer.new()
	add_child(layer)
	var row := HBoxContainer.new()
	row.position = Vector2(24, 60)
	layer.add_child(row)
	button(row, "重播突进斩", replay)
	button(row, "原速", set_speed.bind(1.0))
	button(row, "1/2 速", set_speed.bind(0.5))
	button(row, "1/4 速", set_speed.bind(0.25))
	button(row, "跟随 / 侧面", toggle_camera)
	button(row, "复位", reset_preview)
	status = Label.new()
	status.position = Vector2(24, 102)
	status.add_theme_color_override("font_outline_color", Color("#19243a"))
	status.add_theme_constant_override("outline_size", 6)
	layer.add_child(status)

func button(row: HBoxContainer, title: String, action: Callable) -> void:
	var control := Button.new()
	control.text = title
	control.focus_mode = Control.FOCUS_NONE
	control.pressed.connect(action)
	row.add_child(control)

func replay() -> void:
	if skill.active or player.dodging or player.get_node("Combat").weapon.attacking:
		return
	reset_preview()
	replay_pending = true

func reset_preview() -> void:
	if skill.active or player.dodging or player.get_node("Combat").weapon.attacking:
		return
	player.global_position = spawn
	player.velocity = Vector3.ZERO
	player.visual.rotation.y = 0.0
	camera_rig.rotation.y = 0.0
	player.reset_physics_interpolation()
	skill.cooldown_remaining = 0.0
	dummy.health = dummy.max_health
	dummy.flash = 0.0
	dummy.recoil = 0.0
	dummy.update_label()

func set_speed(speed: float) -> void:
	Engine.time_scale = speed

func toggle_camera() -> void:
	if close_camera.current:
		chase_camera.make_current()
	else:
		close_camera.make_current()

func _physics_process(_delta: float) -> void:
	if replay_pending and skill.try_cast(Vector3.FORWARD):
		replay_pending = false

func _process(_delta: float) -> void:
	var phase := "待机"
	if skill.active:
		if skill.elapsed < skill.TRAVEL_START:
			phase = "蓄势"
		elif skill.elapsed < skill.TRAVEL_END:
			phase = "冲步"
		elif skill.elapsed < skill.HIT_WINDOW.y:
			phase = "出刀"
		else:
			phase = "收势"
	status.text = "%s · %s · 木桩 %d / %d" % [
		"1/4 速" if Engine.time_scale == 0.25 else ("1/2 速" if Engine.time_scale == 0.5 else "原速"), phase,
		dummy.health, dummy.max_health]

func _exit_tree() -> void:
	Engine.time_scale = 1.0

