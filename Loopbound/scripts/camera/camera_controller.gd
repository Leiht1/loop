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
var shake_decay := 6.5
var shake_amp := 0.075
var punch_offset := Vector3.ZERO
var roll_impulse := 0.0
var base_fov := 75.0
var fov_offset := 0.0
var fov_tween: Tween
var parry_fov_offset: float = 0.0
var parry_fov_tween: Tween = null
var parry_dist_offset: float = 0.0
var parry_dist_tween: Tween = null
var dodge_fov_offset: float = 0.0
var dodge_fov_tween: Tween = null
var roll_follow_weight := 0.0
var cinematic_yaw_offset := 0.0
var cinematic_distance_offset := 0.0
var cinematic_anchor_offset := Vector3.ZERO
var cinematic_blend := 0.0
var input_blocked: bool = false

func _ready() -> void:
	var skip_capture := (
		"--no-mouse-capture" in OS.get_cmdline_user_args()
		or "--script" in OS.get_cmdline_args()
		or "-s" in OS.get_cmdline_args()
	)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if skip_capture else Input.MOUSE_MODE_CAPTURED
	global_position = target.global_position + Vector3.UP * 1.25
	distance = clampf(distance, min_distance, max_distance)
	arm.spring_length = distance
	var camera := arm.get_child(0) as Camera3D
	if camera != null:
		base_fov = camera.fov

func _unhandled_input(event: InputEvent) -> void:
	if input_blocked:
		return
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
	impulse_shake(0.58, 0.18, Vector3.ZERO, 0.65)
	impulse_fov(-1.8, 0.04, 0.18)

func impulse_shake(strength: float, duration := 0.20, world_punch := Vector3.ZERO, roll_deg := 0.0) -> void:
	impact_strength = maxf(impact_strength, clampf(strength, 0.0, 2.0))
	shake_decay = maxf(2.0, impact_strength / maxf(duration, 0.05))
	shake_amp = 0.062
	impact_phase = 0.0
	if not world_punch.is_zero_approx():
		punch_offset += world_punch.limit_length(0.24)
	if not is_zero_approx(roll_deg):
		roll_impulse = deg_to_rad(roll_deg) * (1.0 if randf() > 0.5 else -1.0)

func impulse_fov(delta_fov: float, in_time := 0.06, out_time := 0.22) -> void:
	if is_instance_valid(fov_tween):
		fov_tween.kill()
	fov_tween = create_tween()
	fov_tween.set_ignore_time_scale(true)
	fov_tween.tween_property(self, "fov_offset", delta_fov, maxf(in_time, 0.01)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fov_tween.tween_property(self, "fov_offset", 0.0, maxf(out_time, 0.02)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## 弹反聚焦推入：仅平滑收窄 FOV（移除弹簧臂突跳），到达目标后稳态保持直至动作/慢放结束再缓放
func begin_parry_fov_focus(delta_fov: float = -3.0, in_time: float = 0.16) -> void:
	if is_instance_valid(parry_fov_tween):
		parry_fov_tween.kill()
		parry_fov_tween = null
	if is_instance_valid(parry_dist_tween):
		parry_dist_tween.kill()
		parry_dist_tween = null
	parry_dist_offset = 0.0
	parry_fov_tween = create_tween()
	parry_fov_tween.set_ignore_time_scale(true)
	parry_fov_tween.tween_property(self, "parry_fov_offset", delta_fov, maxf(in_time, 0.02)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## 弹反聚焦柔和放回默认 FOV（真实时间驱动，用于自然回正 / 反击终结 / 闪避退出）
func release_parry_fov(out_time: float = 0.30) -> void:
	if is_instance_valid(parry_fov_tween):
		parry_fov_tween.kill()
		parry_fov_tween = null
	if is_instance_valid(parry_dist_tween):
		parry_dist_tween.kill()
		parry_dist_tween = null
	parry_dist_offset = 0.0
	if absf(parry_fov_offset) <= 0.001 or out_time <= 0.005:
		parry_fov_offset = 0.0
		return
	parry_fov_tween = create_tween()
	parry_fov_tween.set_ignore_time_scale(true)
	parry_fov_tween.tween_property(self, "parry_fov_offset", 0.0, maxf(out_time, 0.02)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## 兼容旧接口：弹反高潮微推近通道（已移除弹簧臂缩短，仅做平滑 FOV 聚焦与可选自动回正）
func impulse_parry_zoom(delta_fov: float = -3.0, _dist_pull: float = 0.0, in_time: float = 0.16, hold_time: float = -1.0, out_time: float = 0.30) -> void:
	if hold_time < 0.0:
		begin_parry_fov_focus(delta_fov, in_time)
		return
	if is_instance_valid(parry_fov_tween):
		parry_fov_tween.kill()
		parry_fov_tween = null
	if is_instance_valid(parry_dist_tween):
		parry_dist_tween.kill()
		parry_dist_tween = null
	parry_dist_offset = 0.0
	parry_fov_tween = create_tween()
	parry_fov_tween.set_ignore_time_scale(true)
	parry_fov_tween.tween_property(self, "parry_fov_offset", delta_fov, maxf(in_time, 0.02)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if hold_time > 0.0:
		parry_fov_tween.tween_interval(hold_time)
	parry_fov_tween.tween_property(self, "parry_fov_offset", 0.0, maxf(out_time, 0.03)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func reset_parry_camera_feedback(immediate: bool = true, out_time: float = 0.18) -> void:
	if immediate:
		if is_instance_valid(parry_fov_tween):
			parry_fov_tween.kill()
			parry_fov_tween = null
		if is_instance_valid(parry_dist_tween):
			parry_dist_tween.kill()
			parry_dist_tween = null
		parry_fov_offset = 0.0
		parry_dist_offset = 0.0
	else:
		release_parry_fov(out_time)

## 强化闪避专属独立微 FOV 拉伸通道（+2.8°~+3.5°，0.16s 平滑回弹，与现有震屏及受击 FOV 互不冲突）
func impulse_dodge_fov(delta_fov: float = 3.2, total_duration: float = 0.16) -> void:
	if is_instance_valid(dodge_fov_tween):
		dodge_fov_tween.kill()
	var dur: float = maxf(total_duration, 0.06)
	var in_t: float = clampf(dur * 0.24, 0.02, 0.05)
	var out_t: float = maxf(dur - in_t, 0.04)
	dodge_fov_tween = create_tween()
	dodge_fov_tween.tween_property(self, "dodge_fov_offset", delta_fov, in_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	dodge_fov_tween.tween_property(self, "dodge_fov_offset", 0.0, out_t).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func set_cinematic_framing(yaw_rad: float, dist_add: float, anchor_shift: Vector3, blend: float) -> void:
	cinematic_yaw_offset = yaw_rad
	cinematic_distance_offset = dist_add
	cinematic_anchor_offset = anchor_shift
	cinematic_blend = clampf(blend, 0.0, 1.0)

func clear_cinematic_framing() -> void:
	cinematic_yaw_offset = 0.0
	cinematic_distance_offset = 0.0
	cinematic_anchor_offset = Vector3.ZERO
	cinematic_blend = 0.0

func _process(delta: float) -> void:
	var real_delta: float = delta / maxf(Engine.time_scale, 0.05) if Engine.time_scale < 0.99 else delta
	real_delta = clampf(real_delta, 0.0, 0.05)
	impact_strength = move_toward(impact_strength, 0.0, real_delta * shake_decay)
	impact_phase += real_delta * 74.0
	punch_offset = punch_offset.lerp(Vector3.ZERO, 1.0 - exp(-18.0 * real_delta))
	roll_impulse = lerpf(roll_impulse, 0.0, 1.0 - exp(-16.0 * real_delta))
	var camera := arm.get_child(0) as Camera3D
	var energy := impact_strength * impact_strength
	var local_punch := camera.global_basis.inverse() * punch_offset
	camera.h_offset = (sin(impact_phase) + 0.35 * sin(impact_phase * 2.1)) * energy * shake_amp + local_punch.x
	camera.v_offset = (cos(impact_phase * 0.87) + 0.25 * cos(impact_phase * 1.8)) * energy * shake_amp * 0.55 + local_punch.y
	camera.rotation.z = roll_impulse
	camera.fov = clampf(base_fov + fov_offset + parry_fov_offset + dodge_fov_offset, 54.0, 88.0)
	var target_pitch_yaw := cinematic_yaw_offset * cinematic_blend
	pitch.rotation.y = lerpf(pitch.rotation.y, target_pitch_yaw, 1.0 - exp(-9.5 * delta))
	var anchor := target.get_global_transform_interpolated().origin + Vector3.UP * 1.25 + cinematic_anchor_offset * cinematic_blend
	var combat := target.get_node_or_null("Combat")
	var fast_travel: bool = bool(target.dodging) or (combat != null and combat.dash_slash != null and bool(combat.dash_slash.active))
	var roll_target := 1.0 if fast_travel else 0.0
	roll_follow_weight = lerpf(roll_follow_weight, roll_target, 1.0 - exp(-10.0 * delta))
	var horizontal_speed := follow_speed * lerpf(1.0, 0.62, roll_follow_weight)
	var vertical_speed := lerpf(12.0, 6.5, roll_follow_weight)
	var previous_height := global_position.y
	var next_position := global_position.lerp(anchor, 1.0 - exp(-horizontal_speed * delta))
	next_position.y = lerpf(previous_height, anchor.y, 1.0 - exp(-vertical_speed * delta))
	global_position = next_position

func _physics_process(delta: float) -> void:
	var target_dist := clampf(distance + cinematic_distance_offset * cinematic_blend + parry_dist_offset, min_distance, max_distance + 4.0)
	var real_delta: float = delta / maxf(Engine.time_scale, 0.05) if Engine.time_scale < 0.99 else delta
	real_delta = clampf(real_delta, 0.0, 0.05)
	arm.spring_length = lerpf(arm.spring_length, target_dist, 1.0 - exp(-zoom_speed * real_delta))

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_CLOSE_REQUEST:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
