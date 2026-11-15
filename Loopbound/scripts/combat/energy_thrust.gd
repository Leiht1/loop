extends "res://scripts/combat/active_sword_skill.gd"

const ACTION := "energy_thrust"
const RELEASE_TIME := 0.50
const BLADE_TIP := Vector3(0, 1.02, 0)
const PROJECTILE := preload("res://scripts/combat/energy_thrust_projectile.gd")
const ANIMATION := preload("res://assets/animations/EnergyThrust.tres")

@export var cooldown := 0.0
@export var damage_multiplier := 2.0
@export var projectile_speed := 29.0
@export var projectile_range := 14.0
@export var stagger := 0.23

signal released(id: int, origin: Vector3, travel_direction: Vector3)

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	install_skill(owner_combat, clips, ANIMATION.duplicate(), ACTION, "spin_slash",
		Vector2(0.055, 0.10), preload("res://scripts/combat/energy_thrust_effects.gd"))

func try_cast(facing: Vector3) -> bool:
	# The shared weapon lock drives movement and skill exclusivity. Damage comes from the projectile.
	if not begin_cast(facing, cooldown, Vector2.ZERO, damage_multiplier, stagger):
		return false
	body.velocity.x = 0.0
	body.velocity.z = 0.0
	effects.charge(true, RELEASE_TIME)
	return true

func step(delta: float) -> void:
	var step_time := minf(delta, ANIMATION.length - elapsed)
	var next := elapsed + step_time
	if elapsed < RELEASE_TIME and next >= RELEASE_TIME:
		tree.advance(RELEASE_TIME - elapsed)
		elapsed = RELEASE_TIME
		fire()
	var remaining := next - elapsed
	if remaining > 0.0:
		tree.advance(remaining)
	elapsed = next
	if elapsed >= ANIMATION.length:
		end_cast()
		tree.advance(delta - step_time)

func cancel() -> void:
	effects.charge(false)
	end_cast(true)

func fire() -> void:
	var origin := weapon.to_global(BLADE_TIP)
	var projectile := PROJECTILE.new()
	projectile.direction = direction
	projectile.speed = projectile_speed
	projectile.remaining = projectile_range
	projectile.damage = weapon.damage * damage_multiplier
	projectile.stagger = stagger
	projectile.wall_mask = body.collision_mask
	var id := cast_id
	projectile.target_hit.connect(func(target: Node3D, point: Vector3) -> void:
		hit.emit(id, Engine.get_physics_frames(), projectile.age + RELEASE_TIME, target, point))
	body.get_parent().add_child(projectile)
	var near := body.global_position
	near.y = origin.y
	# Sweep outward from the caster so a wall cannot be skipped by a protruding blade.
	projectile.launch(near + (origin - near).slide(direction), origin)
	effects.charge(false)
	effects.release(origin, direction)
	released.emit(id, origin, direction)
