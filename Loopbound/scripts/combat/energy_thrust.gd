extends "res://scripts/combat/active_sword_skill.gd"

const ACTION := "energy_thrust"
const RELEASE_TIME := 0.50
const TRAIL_START := 0.42
const TRAIL_END := 0.62
const BLADE_TIP := Vector3(0, 1.02, 0)
const BEAM_TINT := Color(1.0, 0.34, 0.06)
const PROJECTILE := preload("res://scripts/combat/energy_thrust_projectile.gd")
const ANIMATION := preload("res://assets/animations/EnergyThrust.tres")

@export var cooldown := 0.0
@export var damage_multiplier := 2.0
@export var projectile_speed := 29.0
@export var projectile_range := 14.0
@export var stagger := 0.23
@export_range(0.0, 8.0, 0.1) var knockback := 4.2
@export_range(0.0, 0.14, 0.005) var hitstop := 0.06

signal released(id: int, origin: Vector3, travel_direction: Vector3)

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(0.18, 0.58, 0.60, 0.62, false, Vector2.ZERO)

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	install_skill(owner_combat, clips, ANIMATION.duplicate(), ACTION, "spin_slash",
		Vector2(0.055, 0.10), preload("res://scripts/combat/energy_thrust_effects.gd"))

func try_cast(facing: Vector3) -> bool:
	# The shared weapon lock drives movement and skill exclusivity. Damage comes from the projectile.
	if not begin_cast(facing, cooldown, Vector2.ZERO, damage_multiplier, stagger, knockback, hitstop, BEAM_TINT):
		return false
	body.velocity.x = 0.0
	body.velocity.z = 0.0
	effects.clear_trail()
	effects.charge(true, RELEASE_TIME, body.global_position, direction)
	CombatSFX.play(self, &"ult_moon_sheathe", 0.88, -8.5, 0.02)
	if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_fov"):
		body.camera_rig.impulse_fov(-4.2, 0.42, 0.24)
	return true

func step(delta: float) -> void:
	var step_time := minf(delta, ANIMATION.length - elapsed)
	var next := elapsed + step_time
	if elapsed < RELEASE_TIME and next >= RELEASE_TIME:
		var pre_step := RELEASE_TIME - elapsed
		tree.advance(pre_step)
		elapsed = RELEASE_TIME
		effects.sample_slash_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, pre_step, direction)
		fire()
	var remaining := next - elapsed
	if remaining > 0.0:
		tree.advance(remaining)
	elapsed = next
	effects.sample_slash_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, remaining, direction)
	if elapsed >= ANIMATION.length:
		end_cast()
		tree.advance(delta - step_time)

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	if not preserve_momentum:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
	effects.charge(false)
	effects.clear_trail()
	end_cast(true, fadeout_time)

func fire() -> void:
	var origin := weapon.to_global(BLADE_TIP)
	var projectile := PROJECTILE.new()
	projectile.direction = direction
	projectile.speed = projectile_speed
	projectile.remaining = projectile_range
	projectile.damage = weapon.damage * damage_multiplier
	projectile.stagger = stagger
	projectile.knockback = knockback
	projectile.hitstop = hitstop
	projectile.tint = BEAM_TINT
	projectile.wall_mask = body.collision_mask
	var id := cast_id
	var fire_dir := direction
	projectile.target_hit.connect(func(target: Node3D, point: Vector3) -> void:
		if is_instance_valid(weapon):
			weapon.hit_confirmed.emit(point)
		if is_instance_valid(body) and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.95, 0.22, fire_dir * 0.18, 1.6)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-3.6, 0.03, 0.18)
		report_skill_hit(target, projectile.damage)
		hit.emit(id, Engine.get_physics_frames(), projectile.age + RELEASE_TIME, target, point))
	body.get_parent().add_child(projectile)
	var near := body.global_position
	near.y = origin.y
	# Sweep outward from the caster so a wall cannot be skipped by a protruding blade.
	projectile.launch(near + (origin - near).slide(direction), origin)
	effects.charge(false)
	effects.release(origin, direction, body.global_position)
	CombatSFX.play(self, &"skill_energy_thrust", 1.0, -1.0, 0.03)
	CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
		Color(0.10, 0.015, 0.01), Color(1.0, 0.38, 0.08), 0.34, 3.6)
	if is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(5.8, 0.045, 0.24)
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.82, 0.20, -direction * 0.24, 1.5)
	released.emit(id, origin, direction)
