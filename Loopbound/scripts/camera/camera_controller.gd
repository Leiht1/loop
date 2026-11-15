extends Node3D

@export var sensitivity := 0.0025
@export var distance := 5.0
@export var min_distance := 1.15
@export var max_distance := 8.0
@export var zoom_speed := 14.0
@export var follow_speed := 18.0
@export var min_pitch := -65.0
@export var max_pitch := 35.0
var target: Node3D
var pitch: Node3D
var arm: SpringArm3D
var impact_strength := 0.0
var impact_phase := 0.0
var roll_follow_weight := 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if "--no-mouse-capture" in OS.get_cmdline_user_args() else Input.MOUSE_MODE_CAPTURED
	global_position = target.global_position + Vector3.UP * 1.25
	distance = clampf(distance, min_distance, max_distance)
	arm.spring_length = distance

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * sensitivity
		pitch.rotation.x = clampf(pitch.rotation.x - event.relative.y * sensitivity, deg_to_rad(min_pitch), deg_to_rad(max_pitch))
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				distance = maxf(min_distance, distance * 0.82)
			MOUSE_BUTTON_WHEEL_DOWN:
				distance = minf(max_distance, distance / 0.82)

func dash_impact() -> void:
	impact_strength = 1.0
	impact_phase = 0.0

func _process(delta: float) -> void:
	impact_strength = move_toward(impact_strength, 0.0, delta * 7.0)
	impact_phase += delta * 94.0
	var camera := arm.get_child(0) as Camera3D
	camera.h_offset = sin(impact_phase) * impact_strength * 0.075
	camera.v_offset = cos(impact_phase * 0.8) * impact_strength * 0.04
	var anchor := target.get_global_transform_interpolated().origin + Vector3.UP * 1.25
	var roll_target := 1.0 if target.dodging else 0.0
	roll_follow_weight = lerpf(roll_follow_weight, roll_target, 1.0 - exp(-10.0 * delta))
	var horizontal_speed := follow_speed * lerpf(1.0, 0.68, roll_follow_weight)
	var previous_height := global_position.y
	var next_position := global_position.lerp(anchor, 1.0 - exp(-horizontal_speed * delta))
	next_position.y = lerpf(previous_height, anchor.y, 1.0 - exp(-follow_speed * delta))
	global_position = next_position

func _physics_process(delta: float) -> void:
	arm.spring_length = lerpf(arm.spring_length, distance, 1.0 - exp(-zoom_speed * delta))

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_CLOSE_REQUEST:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
