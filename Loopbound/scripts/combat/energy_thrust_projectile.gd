extends Node3D

signal target_hit(target: Node3D, position: Vector3)

const VFX := preload("res://scripts/combat/energy_thrust_effects.gd")
const TARGET_MASK := 4
const RADIUS := 0.24
const MACH_RING_SPACING := 3.2

var direction: Vector3
var speed: float
var remaining: float
var damage: float
var stagger: float
var knockback := 4.2
var hitstop := 0.06
var tint := Color(1.0, 0.34, 0.06)
var wall_mask: int
var age := 0.0
var traveled := 0.0
var next_mach_ring := 2.4
var hit_targets := {}
var hull := BoxShape3D.new()
var launch_origin: Vector3
var target_query := PhysicsShapeQueryParameters3D.new()
var wall_query := PhysicsShapeQueryParameters3D.new()

func launch(near: Vector3, tip: Vector3) -> void:
	launch_origin = near
	global_transform = Transform3D(Basis.looking_at(direction), near)
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS * 0.65
	wall_query.shape = sphere
	wall_query.collision_mask = wall_mask
	target_query.shape = hull
	target_query.collision_mask = TARGET_MASK
	target_query.collide_with_areas = true
	target_query.transform.basis = global_basis
	sweep(tip.distance_to(near))
	reset_physics_interpolation()
	if is_queued_for_deletion():
		return
	VFX.flight(self)

func _physics_process(delta: float) -> void:
	age += delta
	var travel := minf(speed * delta, remaining)
	sweep(travel)
	remaining -= travel
	traveled += travel
	if not is_queued_for_deletion() and traveled >= next_mach_ring and remaining > 1.2:
		next_mach_ring += MACH_RING_SPACING
		VFX.spawn_mach_ring(get_parent(), global_position, direction)
	if remaining <= 0.0 and not is_queued_for_deletion():
		VFX.dissipate(get_parent(), global_position, direction)
		VFX.retire_wake(self)
		queue_free()

func sweep(distance: float) -> void:
	var space := get_world_3d().direct_space_state
	var start := global_position
	wall_query.transform.origin = start
	wall_query.motion = Vector3.ZERO
	if not space.intersect_shape(wall_query, 1).is_empty():
		stop_at_wall()
		return
	wall_query.motion = direction * distance
	var motion := space.cast_motion(wall_query)
	var safe_distance := distance * motion[0]
	var depth := maxf(0.001, safe_distance)
	query_arm(space, start, safe_distance, motion[0] < 1.0,
		Vector3(VFX.CROSS_HALF_WIDTH * 2.0, RADIUS * 2.0, depth))
	query_arm(space, start, safe_distance, motion[0] < 1.0,
		Vector3(RADIUS * 2.0, VFX.CROSS_HALF_HEIGHT * 2.0, depth))
	global_position = start + direction * safe_distance
	if motion[0] < 1.0:
		stop_at_wall()

func query_arm(space: PhysicsDirectSpaceState3D, start: Vector3, safe_distance: float,
		blocked: bool, size: Vector3) -> void:
	hull.size = size
	target_query.transform.origin = start + direction * safe_distance * 0.5
	for result in space.intersect_shape(target_query, 32):
		var target: Node3D = result.collider
		if not target.has_method("receive_hit") or hit_targets.has(target.get_instance_id()):
			continue
		var offset := target.global_position - start
		var along := offset.dot(direction)
		# Keep the broad arms from hitting targets screened by a wall.
		if blocked and along > safe_distance:
			continue
		var point := target.global_position
		point.y = start.y
		var line := PhysicsRayQueryParameters3D.create(launch_origin, point, wall_mask)
		if not space.intersect_ray(line).is_empty():
			continue
		hit_targets[target.get_instance_id()] = true
		target.receive_hit(damage)
		if stagger > 0.0 and target.has_method("apply_stagger"):
			target.apply_stagger(stagger)
		if target.has_method("apply_hit_reaction") and (knockback > 0.0 or hitstop > 0.0):
			target.apply_hit_reaction(direction, knockback, hitstop, tint)
		VFX.impact(get_parent(), point, direction)
		target_hit.emit(target, point)

func stop_at_wall() -> void:
	VFX.wall_impact(get_parent(), global_position, -direction)
	VFX.retire_wake(self)
	queue_free()
