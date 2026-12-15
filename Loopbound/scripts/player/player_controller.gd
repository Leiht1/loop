extends CharacterBody3D

@export var walk_speed := 3.1
@export var run_speed := 6.0
@export var acceleration := 20.0
@export var deceleration := 24.0
@export var turn_speed := 13.0
@export var sprint_turn_speed := 11.5
@export var dodge_forward_distance := 6.4
@export var dodge_backward_distance := 5.6
@export var dodge_side_distance := 6.0
var dodge_distance := 1.6
var dodge_entry_velocity := Vector3.ZERO
const DODGE_DURATION := 0.64
const DODGE_TURN_START := 0.54
const DODGE_AFTERIMAGE_INTERVAL := 0.062
const DODGE_GHOST_BODY := Color(0.28, 0.66, 0.90)
const DODGE_GHOST_RIM := Color(0.90, 0.98, 1.0)
const MOVE_CANCEL_BLEND_DURATION := 0.14
const MOVE_CANCEL_INERTIA_RATE := 16.0
var dodge_elapsed := 0.0
var dodging := false
var move_cancel_blend_remaining := 0.0
var last_move_cancel_entry_speed := 0.0
var dodge_direction := Vector3.ZERO
var dodge_facing_before_roll := 0.0
var dodge_roll_yaw := 0.0
var dodge_return_yaw := 0.0
var dodge_style := "forward"
var dodge_pitch_deg := -7.0
var dodge_roll_deg := 5.0
var dodge_afterimage_timer := 0.0
var dodge_brake_ring_fired := false
var visual_lean_pitch := 0.0
var visual_lean_roll := 0.0
var prev_visual_yaw := 0.0
var camera_rig: Node3D
var visual: Node3D
var animation_driver: Node

func combat_locked() -> bool:
	var combat := get_node_or_null("Combat")
	return combat != null and combat.weapon != null and combat.weapon.attacking

func get_model_socket() -> Node3D:
	return visual.get_node_or_null("ModelSocket") as Node3D if visual != null else null

func update_body_lean(target_pitch: float, target_roll: float, delta: float, rate := 11.0) -> void:
	var socket := get_model_socket()
	if socket == null:
		return
	var k := 1.0 - exp(-rate * delta)
	visual_lean_pitch = lerpf(visual_lean_pitch, target_pitch, k)
	visual_lean_roll = lerpf(visual_lean_roll, target_roll, k)
	socket.rotation.x = visual_lean_pitch
	socket.rotation.z = visual_lean_roll

func on_move_cancel_from_combat(direction: Vector3) -> void:
	# 惯性继承：切回移动时不强制清零水平速度，由后续帧平滑过渡至目标行走/奔跑速度
	last_move_cancel_entry_speed = Vector2(velocity.x, velocity.z).length()
	move_cancel_blend_remaining = MOVE_CANCEL_BLEND_DURATION
	if animation_driver != null and animation_driver.has_method("prime_locomotion_blend"):
		var target_speed := movement_speed() * direction.length()
		var local_motion := direction.rotated(Vector3.UP, -visual.rotation.y) * target_speed
		animation_driver.prime_locomotion_blend(locomotion_blend(local_motion), target_speed)

func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	animation_driver.fast_strafe = false
	var free_look := Input.is_key_pressed(KEY_ALT)
	var movement_yaw := camera_rig.rotation.y
	if free_look and not spin_active():
		movement_yaw = dodge_facing_before_roll if dodging else visual.rotation.y
	var direction := Vector3(input.x, 0, input.y).rotated(Vector3.UP, movement_yaw)
	var sprinting := Input.is_action_pressed("sprint") and direction.length_squared() > 0.01
	var skill_combat := get_node_or_null("Combat")
	if skill_combat != null:
		skill_combat.poll_and_arbitrate(direction)
	elif Input.is_action_just_pressed("dodge") and not dodging and is_on_floor():
		start_dodge(direction)
	if not free_look:
		update_facing(delta, direction, sprinting)
	if dodging:
		move_cancel_blend_remaining = 0.0
		update_dodge(delta, direction)
		prev_visual_yaw = visual.rotation.y
		return
	if skill_combat != null:
		var active_skill: Node = skill_combat.get_active_skill()
		if active_skill != null and "controls_motion" in active_skill and bool(active_skill.controls_motion):
			move_cancel_blend_remaining = 0.0
			update_body_lean(0.0, 0.0, delta, 20.0)
			var freeze_anim: bool = "freeze_locomotion_anim" in active_skill and bool(active_skill.freeze_locomotion_anim)
			animation_driver.update_motion(0.0 if freeze_anim else direction.length() * movement_speed(), delta)
			prev_visual_yaw = visual.rotation.y
			return
	if skill_combat != null and skill_combat.dash_slash != null and skill_combat.dash_slash.active:
		move_cancel_blend_remaining = 0.0
		update_body_lean(0.0, 0.0, delta, 20.0)
		animation_driver.update_motion(direction.length() * movement_speed(), delta)
		prev_visual_yaw = visual.rotation.y
		return
	if skill_combat != null and (
		(skill_combat.frost_sword_rain != null and skill_combat.frost_sword_rain.active)
		or (skill_combat.moon_cleave != null and skill_combat.moon_cleave.active)
		or (skill_combat.azure_dragon != null and skill_combat.azure_dragon.active)
		or (skill_combat.phantom_blade_dance != null and skill_combat.phantom_blade_dance.active)
	):
		move_cancel_blend_remaining = 0.0
		update_body_lean(0.0, 0.0, delta, 20.0)
		var freeze_loco: bool = (skill_combat.frost_sword_rain != null and skill_combat.frost_sword_rain.active) or (skill_combat.moon_cleave != null and skill_combat.moon_cleave.active)
		animation_driver.update_motion(0.0 if freeze_loco else direction.length() * movement_speed(), delta)
		prev_visual_yaw = visual.rotation.y
		return
	if combat_locked():
		move_cancel_blend_remaining = 0.0
		update_body_lean(0.0, 0.0, delta, 18.0)
		var target_vx := 0.0
		var target_vz := 0.0
		if spin_active():
			var spin_speed: float = skill_combat.spin_slash.move_speed
			target_vx = direction.x * spin_speed
			target_vz = direction.z * spin_speed
		elif skill_combat != null and skill_combat.has_method("get_light_lunge_velocity"):
			var lunge: Vector3 = skill_combat.get_light_lunge_velocity()
			target_vx = lunge.x
			target_vz = lunge.z
		velocity.x = move_toward(velocity.x, target_vx, deceleration * delta)
		velocity.z = move_toward(velocity.z, target_vz, deceleration * delta)
		animation_driver.update_motion(0.0, delta)
		if not is_on_floor():
			velocity.y -= 9.8 * delta
		move_and_slide()
		prev_visual_yaw = visual.rotation.y
		return
	var speed := movement_speed()
	var target_vx := direction.x * speed
	var target_vz := direction.z * speed
	if move_cancel_blend_remaining > 0.0:
		move_cancel_blend_remaining = maxf(0.0, move_cancel_blend_remaining - delta)
		var blend_k := 1.0 - exp(-MOVE_CANCEL_INERTIA_RATE * delta)
		velocity.x = lerpf(velocity.x, target_vx, blend_k)
		velocity.z = lerpf(velocity.z, target_vz, blend_k)
	else:
		var rate := acceleration if direction.length_squared() > 0 else deceleration
		velocity.x = move_toward(velocity.x, target_vx, rate * delta)
		velocity.z = move_toward(velocity.z, target_vz, rate * delta)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	move_and_slide()
	var horizontal := Vector2(velocity.x, velocity.z).length()
	var local_velocity := Vector3(velocity.x, 0, velocity.z).rotated(Vector3.UP, -visual.rotation.y)
	# Subtle athletic lean into sprint, strafe, and turning arcs so locomotion carries natural weight.
	var yaw_rate := angle_difference(prev_visual_yaw, visual.rotation.y) / maxf(delta, 0.001)
	var forward_ratio := clampf(-local_velocity.z / maxf(run_speed, 0.01), -0.6, 1.0)
	var side_ratio := clampf(local_velocity.x / maxf(walk_speed, 0.01), -1.0, 1.0)
	var target_pitch := -deg_to_rad(7.0) * maxf(forward_ratio, 0.0) + deg_to_rad(2.5) * maxf(-forward_ratio, 0.0)
	var target_roll := clampf(yaw_rate * 0.042, -deg_to_rad(9.5), deg_to_rad(9.5)) if sprinting else -side_ratio * deg_to_rad(4.2)
	if horizontal < 0.25:
		target_pitch = 0.0
		target_roll = 0.0
	update_body_lean(target_pitch, target_roll, delta, 10.5)
	prev_visual_yaw = visual.rotation.y
	animation_driver.motion_direction = locomotion_blend(local_velocity)
	animation_driver.update_motion(horizontal, delta)

func spin_active() -> bool:
	var combat := get_node_or_null("Combat")
	return combat != null and combat.spin_slash != null and combat.spin_slash.active

func update_facing(delta: float, direction := Vector3.ZERO, sprinting := false) -> void:
	if dodging or combat_locked():
		return
	var target_yaw := camera_rig.rotation.y
	var rate := turn_speed
	if sprinting and direction.length_squared() > 0.01:
		target_yaw = atan2(-direction.x, -direction.z)
		rate = sprint_turn_speed
	visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, 1.0 - exp(-rate * delta))

func movement_speed() -> float:
	return run_speed if Input.is_action_pressed("sprint") else walk_speed

func locomotion_blend(local_velocity: Vector3) -> Vector2:
	# Map both configured speeds to their authored gait poses in the blend space.
	var motion := Vector2(local_velocity.x, -local_velocity.z)
	var speed := motion.length()
	var walk_weight := clampf(speed / maxf(walk_speed, 0.01), 0.0, 1.0)
	var run_weight := clampf((speed - walk_speed) / maxf(run_speed - walk_speed, 0.01), 0.0, 1.0)
	return motion.normalized() * (2.0 * (walk_weight + run_weight))

func start_dodge(direction: Vector3) -> void:
	var combat := get_node_or_null("Combat")
	if combat != null:
		combat.cancel_for_dodge()
	var forward := -visual.global_basis.z
	dodge_direction = direction.normalized() if direction.length_squared() > 0.01 else forward
	var local_direction := visual.global_basis.inverse() * dodge_direction
	dodge_style = "forward"
	dodge_distance = dodge_forward_distance
	dodge_pitch_deg = -4.5
	dodge_roll_deg = 2.5
	dodge_facing_before_roll = visual.rotation.y
	var travel_yaw := atan2(-dodge_direction.x, -dodge_direction.z)
	var target_dodge_yaw := travel_yaw
	if absf(local_direction.x) > absf(local_direction.z):
		dodge_distance = dodge_side_distance
		# Angle gracefully (~34 deg) into the side-skim rather than snapping 90 deg sideways.
		target_dodge_yaw = lerp_angle(dodge_facing_before_roll, travel_yaw, 0.38)
		if local_direction.x < 0.0:
			dodge_style = "left"
			dodge_pitch_deg = -2.5
			dodge_roll_deg = 6.0
		else:
			dodge_style = "right"
			dodge_pitch_deg = -2.5
			dodge_roll_deg = -6.0
	elif local_direction.z > 0.0:
		# Back dodge stays facing forward (no 180 deg turnaround), gliding swiftly backward.
		dodge_style = "back"
		dodge_distance = dodge_backward_distance
		dodge_pitch_deg = 4.5
		dodge_roll_deg = -2.0
		target_dodge_yaw = dodge_facing_before_roll
	visual.global_rotation.y = target_dodge_yaw
	dodge_roll_yaw = visual.rotation.y
	dodge_return_yaw = dodge_roll_yaw
	dodge_entry_velocity = Vector3(velocity.x, 0, velocity.z)
	dodge_elapsed = 0.0
	dodge_afterimage_timer = 0.015
	dodge_brake_ring_fired = false
	dodging = true
	animation_driver.play_dodge(dodge_style)
	CombatSFX.play(self, &"dodge_qinggong", 1.0, -3.5, 0.04)
	if DisplayServer.get_name() != "headless":
		var parent := get_parent()
		if parent != null:
			CombatVFX.spawn_shock_ring(parent, global_position + Vector3.UP * 0.12, Vector3.UP,
				Color(0.55, 0.84, 0.98), Color(0.90, 0.97, 1.0), 1.45, 0.24)
		if is_instance_valid(camera_rig) and camera_rig.has_method("impulse_fov"):
			camera_rig.impulse_fov(2.6, 0.08, 0.24)

func dodge_progress(phase: float) -> float:
	# Instant explosive launch into a silky Wuxia glide, then a poised braking foot-slide.
	var times := [0.0, 0.07, 0.24, 0.56, 0.84, 1.0]
	var positions := [0.0, 0.14, 0.52, 0.88, 1.0, 1.0]
	var slopes := [2.4, 2.35, 1.85, 0.72, 0.0, 0.0]
	for index in range(times.size() - 1):
		if phase <= times[index + 1]:
			var width: float = times[index + 1] - times[index]
			var t := clampf((phase - times[index]) / width, 0.0, 1.0)
			var start_weight := 2 * t * t * t - 3 * t * t + 1
			var start_tangent := t * t * t - 2 * t * t + t
			var end_weight := -2 * t * t * t + 3 * t * t
			var end_tangent := t * t * t - t * t
			return (start_weight * positions[index]
				+ start_tangent * width * slopes[index]
				+ end_weight * positions[index + 1]
				+ end_tangent * width * slopes[index + 1])
	return 1.0

func dodge_offset(phase: float) -> Vector3:
	var progress := dodge_progress(phase)
	var t := clampf(phase / 0.18, 0.0, 1.0)
	# Integrate the incoming velocity while fading it out, then compensate its travel.
	var carry := t - t * t * t + 0.5 * t * t * t * t - 0.5 * progress
	return dodge_direction * dodge_distance * progress + dodge_entry_velocity * DODGE_DURATION * 0.18 * carry

func update_dodge(delta: float, direction: Vector3) -> void:
	var previous := dodge_offset(dodge_elapsed / DODGE_DURATION)
	dodge_elapsed = minf(dodge_elapsed + delta, DODGE_DURATION)
	var phase := dodge_elapsed / DODGE_DURATION
	var travel := dodge_offset(phase) - previous
	velocity.x = travel.x / delta
	velocity.z = travel.z / delta
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	move_and_slide()
	# Dynamic Wuxia glide tilt tailored per dodge direction, then rise poised.
	var glide_env := sin(clampf(phase / 0.82, 0.0, 1.0) * PI)
	var target_pitch := deg_to_rad(dodge_pitch_deg) * glide_env
	var target_roll := deg_to_rad(dodge_roll_deg) * glide_env
	update_body_lean(target_pitch, target_roll, delta, 18.0)
	# Spawn ethereal translucent moon-silver Wuxia afterimages along the glide path.
	if DisplayServer.get_name() != "headless":
		if phase < 0.58:
			dodge_afterimage_timer -= delta
			if dodge_afterimage_timer <= 0.0:
				dodge_afterimage_timer = DODGE_AFTERIMAGE_INTERVAL
				CombatVFX.spawn_afterimage(visual, get_parent(), DODGE_GHOST_BODY, DODGE_GHOST_RIM, 0.36, 3.8)
		elif not dodge_brake_ring_fired and phase >= 0.58:
			dodge_brake_ring_fired = true
			if get_parent() != null:
				CombatVFX.spawn_shock_ring(get_parent(), global_position + Vector3.UP * 0.09, Vector3.UP,
					Color(0.52, 0.80, 0.96), Color(0.88, 0.96, 1.0), 1.10, 0.20)
	# Keep the glide aligned with travel, then turn smoothly back to camera facing during the brake slide.
	var facing := dodge_facing_before_roll if Input.is_key_pressed(KEY_ALT) else camera_rig.rotation.y
	dodge_return_yaw += angle_difference(dodge_return_yaw, facing)
	visual.rotation.y = lerpf(dodge_roll_yaw, dodge_return_yaw, smoothstep(DODGE_TURN_START, 1.0, phase))
	var locomotion_speed := movement_speed() * direction.length()
	var local_motion := direction.rotated(Vector3.UP, -visual.rotation.y) * locomotion_speed
	animation_driver.motion_direction = locomotion_blend(local_motion)
	animation_driver.update_motion(locomotion_speed, delta)
	if dodge_elapsed >= DODGE_DURATION:
		dodging = false
		update_body_lean(0.0, 0.0, delta, 24.0)
		velocity.x = direction.normalized().x * locomotion_speed
		velocity.z = direction.normalized().z * locomotion_speed
