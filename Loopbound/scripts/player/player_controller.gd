extends CharacterBody3D

@export var walk_speed := 2.8
@export var run_speed := 5.0
@export var acceleration := 18.0
@export var deceleration := 22.0
@export var turn_speed := 12.0
@export var dodge_forward_distance := 6.6
@export var dodge_backward_distance := 5.6
@export var dodge_side_distance := 6.0
var dodge_distance := 1.6
var dodge_entry_velocity := Vector3.ZERO
const DODGE_DURATION := 0.8
const DODGE_TURN_START := 0.64
var dodge_elapsed := 0.0
var dodging := false
var dodge_direction := Vector3.ZERO
var dodge_facing_before_roll := 0.0
var dodge_roll_yaw := 0.0
var dodge_return_yaw := 0.0
var camera_rig: Node3D
var visual: Node3D
var animation_driver: Node

func combat_locked() -> bool:
	var combat := get_node_or_null("Combat")
	return combat != null and combat.weapon != null and combat.weapon.attacking


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	animation_driver.fast_strafe = Input.is_action_pressed("sprint") and input.y >= -0.1
	var free_look := Input.is_key_pressed(KEY_ALT)
	var movement_yaw := camera_rig.rotation.y
	if free_look and not spin_active():
		movement_yaw = dodge_facing_before_roll if dodging else visual.rotation.y
	var direction := Vector3(input.x, 0, input.y).rotated(Vector3.UP, movement_yaw)
	if not free_look:
		update_facing(delta)
	var skill_combat := get_node_or_null("Combat")
	if skill_combat != null and skill_combat.dash_slash.active:
		animation_driver.update_motion(direction.length() * movement_speed(), delta)
		return
	if Input.is_action_just_pressed("dodge") and not dodging and is_on_floor():
		if combat_locked():
			var combat := get_node("Combat")
			var cancel_time: float = combat.spin_slash.DODGE_CANCEL_TIME if combat.spin_slash.active else combat.dodge_cancel_time
			var attack_time: float = combat.spin_slash.elapsed if combat.spin_slash.active else combat.weapon.elapsed - combat.swing_started_at
			if combat.energy_thrust.active:
				attack_time = combat.energy_thrust.elapsed
			if attack_time >= cancel_time:
				start_dodge(direction)
		else:
			start_dodge(direction)
	if skill_combat != null:
		skill_combat.update_skill_input()
	if dodging:
		update_dodge(delta, direction)
		return
	if skill_combat != null and skill_combat.dash_slash.active:
		animation_driver.update_motion(direction.length() * movement_speed(), delta)
		return
	if combat_locked():
		var spin_speed: float = skill_combat.spin_slash.move_speed if spin_active() else 0.0
		velocity.x = move_toward(velocity.x, direction.x * spin_speed, deceleration * delta)
		velocity.z = move_toward(velocity.z, direction.z * spin_speed, deceleration * delta)
		animation_driver.update_motion(0.0, delta)
		if not is_on_floor():
			velocity.y -= 9.8 * delta
		move_and_slide()
		return
	var speed := movement_speed()
	var rate := acceleration if direction.length_squared() > 0 else deceleration
	velocity.x = move_toward(velocity.x, direction.x * speed, rate * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, rate * delta)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	move_and_slide()
	var horizontal := Vector2(velocity.x, velocity.z).length()
	var local_velocity := Vector3(velocity.x, 0, velocity.z).rotated(Vector3.UP, -visual.rotation.y)
	animation_driver.motion_direction = locomotion_blend(local_velocity)
	animation_driver.update_motion(horizontal, delta)

func spin_active() -> bool:
	var combat := get_node_or_null("Combat")
	return combat != null and combat.spin_slash != null and combat.spin_slash.active

func update_facing(delta: float) -> void:
	if dodging or combat_locked():
		return
	visual.rotation.y = lerp_angle(visual.rotation.y, camera_rig.rotation.y, 1.0 - exp(-turn_speed * delta))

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
	dodge_distance = dodge_forward_distance
	if absf(local_direction.x) > absf(local_direction.z):
		dodge_distance = dodge_side_distance
	elif local_direction.z > 0.0:
		dodge_distance = dodge_backward_distance
	dodge_facing_before_roll = visual.rotation.y
	visual.global_rotation.y = atan2(-dodge_direction.x, -dodge_direction.z)
	dodge_roll_yaw = visual.rotation.y
	dodge_return_yaw = dodge_roll_yaw
	dodge_entry_velocity = Vector3(velocity.x, 0, velocity.z)
	dodge_elapsed = 0.0
	dodging = true
	animation_driver.play_dodge()

func dodge_progress(phase: float) -> float:
	# Ease into the roll and settle before returning to locomotion.
	var times := [0.0, 0.12, 0.22, 0.64, 0.84, 1.0]
	var positions := [0.0, 0.0, 0.12, 0.86, 1.0, 1.0]
	var slopes := [0.0, 0.0, 1.8, 1.7, 0.0, 0.0]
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
	# Keep the tuck aligned with travel. Turn as the feet come back under the body.
	var facing := dodge_facing_before_roll if Input.is_key_pressed(KEY_ALT) else camera_rig.rotation.y
	dodge_return_yaw += angle_difference(dodge_return_yaw, facing)
	visual.rotation.y = lerpf(dodge_roll_yaw, dodge_return_yaw, smoothstep(DODGE_TURN_START, 1.0, phase))
	var locomotion_speed := movement_speed() * direction.length()
	var local_motion := direction.rotated(Vector3.UP, -visual.rotation.y) * locomotion_speed
	animation_driver.motion_direction = locomotion_blend(local_motion)
	animation_driver.update_motion(locomotion_speed, delta)
	if dodge_elapsed >= DODGE_DURATION:
		dodging = false
		velocity.x = direction.normalized().x * locomotion_speed
		velocity.z = direction.normalized().z * locomotion_speed
