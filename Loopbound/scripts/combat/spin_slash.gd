extends "res://scripts/combat/active_sword_skill.gd"

const ACTION := "spin_slash"
const DURATION := 5.0
const HIT_WINDOW := Vector2(1.0, 4.0)
const DODGE_CANCEL_TIME := 1.0
const FINISHER_START := 3.36
const BURST_WINDOW := Vector2(1.25, 3.25)
const BURST_TURNS := 4.0
const BASE_TURNS_PER_SECOND := 1.5
const AFTERIMAGE_INTERVAL := 0.105
const CYCLONE_TINT := Color(0.84, 0.90, 0.96)

var cast_yaw := 0.0
var burst_started := false
var afterimage_timer := 0.0
var spin_sfx_timer := 0.0

@export var move_speed := 1.0

@export_range(0.05, 2.0, 0.05) var damage_multiplier := 0.4
@export_range(0.1, 1.5, 0.05) var hit_interval := 0.50
@export_range(0.0, 12.0, 0.1) var cooldown := 0.0
@export_range(0.0, 0.5, 0.01) var stagger := 0.30
@export_range(0.0, 2.5, 0.05) var knockback := 0.45
@export_range(0.0, 0.08, 0.004) var hitstop := 0.024

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(DODGE_CANCEL_TIME, 3.85, 4.02, 4.02, false, Vector2.ZERO)

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	install_skill(owner_combat, clips, preload("res://assets/animations/SpinSlash.tres"),
		ACTION, "dash_slash", Vector2(0.07, 0.16), preload("res://scripts/combat/spin_slash_effects.gd"))

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, HIT_WINDOW, damage_multiplier, stagger, knockback, hitstop, CYCLONE_TINT):
		return false
	cast_yaw = body.visual.rotation.y
	burst_started = false
	afterimage_timer = 0.0
	spin_sfx_timer = 0.0
	weapon.target_hit_interval = hit_interval
	body.velocity.x = 0.0
	body.velocity.z = 0.0
	effects.on_cast_start(body.global_position, direction)
	CombatSFX.play(self, &"skill_spin_slash", 0.92, -4.0, 0.03)
	if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_fov"):
		body.camera_rig.impulse_fov(-2.8, 0.32, 0.48)
	return true

func step(delta: float) -> void:
	var step_time := minf(delta, DURATION - elapsed)
	var previous := elapsed
	elapsed += step_time
	tree.advance(pose_time(elapsed) - pose_time(previous))
	body.visual.rotation.y = cast_yaw + burst_yaw(elapsed)
	var blade := weapon.global_transform as Transform3D
	var radial := (blade.origin - body.global_position) * Vector3(1, 0, 1)
	var outward := radial.normalized()
	# The upright sword drives a visible horizontal cutting wake.
	var strike := Transform3D(Basis.looking_at(Vector3.UP, outward),
		body.global_position + outward * 0.63 + Vector3.UP * 1.05)
	weapon.sample_pose(step_time, strike, hit_progress(elapsed) - hit_progress(previous))
	var burst_weight := sin(clampf(inverse_lerp(BURST_WINDOW.x, BURST_WINDOW.y, elapsed), 0.0, 1.0) * PI)
	effects.update_storm(elapsed, atan2(outward.z, outward.x), step_time, strike, burst_weight)
	if elapsed >= HIT_WINDOW.x and elapsed <= HIT_WINDOW.y:
		spin_sfx_timer -= step_time
		if spin_sfx_timer <= 0.0:
			spin_sfx_timer = lerpf(0.32, 0.16, burst_weight)
			CombatSFX.play(self, &"skill_spin_slash", lerpf(0.96, 1.18, burst_weight), lerpf(-4.5, -2.5, burst_weight), 0.04)
	if not burst_started and elapsed >= BURST_WINDOW.x:
		burst_started = true
		effects.on_burst_start(body.global_position)
		if is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(6.8, 0.16, 1.65)
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.55, 0.22, Vector3.ZERO, 1.0)
	if burst_weight > 0.22:
		afterimage_timer -= step_time
		if afterimage_timer <= 0.0:
			afterimage_timer = AFTERIMAGE_INTERVAL
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.015, 0.02, 0.035), Color(0.88, 0.94, 1.0), 0.26, 2.6)
	if previous < FINISHER_START and elapsed >= FINISHER_START:
		effects.accent_finisher()
		CombatSFX.play(self, &"attack_heavy_swing", 0.88, -1.5, 0.02)
		CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
			Color(0.02, 0.028, 0.045), Color(0.96, 0.99, 1.0), 0.38, 3.8)
		if is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.15, 0.28, Vector3.ZERO, 2.2)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-5.2, 0.05, 0.30)
	if elapsed >= DURATION:
		body.visual.rotation.y = cast_yaw
		end_cast()
		tree.advance(delta - step_time)

func burst_yaw(time: float) -> float:
	var phase := smoothstep(BURST_WINDOW.x, BURST_WINDOW.y, time)
	return -BURST_TURNS * TAU * phase

func hit_progress(time: float) -> float:
	return pose_time(time) - burst_yaw(time) / (TAU * BASE_TURNS_PER_SECOND)

func pose_time(time: float) -> float:
	var phase := clampf(inverse_lerp(HIT_WINDOW.x, HIT_WINDOW.y, time), 0.0, 1.0)
	# Build speed into the last sweep while keeping both hit-window endpoints.
	var weight := sin(phase * PI)
	return time - 0.19 * weight * weight

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	body.visual.rotation.y = wrapf(body.visual.rotation.y, -PI, PI)
	if not preserve_momentum:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
	effects.stop_storm()
	end_cast(true, fadeout_time)

func on_hit(target: Node3D, position: Vector3) -> void:
	if active:
		var radial := ((position - body.global_position) * Vector3(1, 0, 1)).normalized()
		if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.45, 0.12, radial * 0.09, 0.75)
		effects.impact(position, radial, radial.cross(Vector3.UP))
		var dealt := float(weapon.last_hit_damage) if is_instance_valid(weapon) else 0.0
		report_skill_hit(target, dealt)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, target, position)
