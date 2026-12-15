extends Node3D
signal hit_confirmed(position: Vector3)
signal target_hit(target: Node3D, position: Vector3)
signal hit_dealt(target: Node3D, position: Vector3, dealt_damage: float)
var damage_scale := 1.0
var hit_stagger := 0.0
var hit_knockback := 0.0
var hit_hitstop := 0.0
var hit_tint := Color(1.0, 0.92, 0.72)
var target_hit_interval := 0.0
var attack_owner: CharacterBody3D
var combo_index := -1
signal attack_event(phase: String, attack_id: int)
@export var damage := 25.0
var hit_window := Vector2.ZERO
@export var hit_radius := 0.12
@export var blade_length := 0.8
@export var hit_center_y := 0.58
var weapon_data: WeaponData
var model_node: Node3D
var collider_node: CollisionShape3D
var last_hit_damage := 0.0
var elapsed := 0.0
var hit_clock := 0.0
var attacking := false
var active := false
var attack_id := 0
var hit_targets := {}
var previous_transform := Transform3D.IDENTITY
var query_shape := CapsuleShape3D.new()
var query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	_rebuild_query_shape()
	query.collision_mask = 4

func _rebuild_query_shape() -> void:
	query_shape = CapsuleShape3D.new()
	query_shape.radius = hit_radius
	query_shape.height = maxf(blade_length, hit_radius * 2.0) + hit_radius * 2.0
	query.shape = query_shape

func apply_weapon_data(data: WeaponData) -> Node3D:
	finish()
	weapon_data = data
	collider_node = null
	if is_instance_valid(model_node):
		if model_node.get_parent() == self:
			remove_child(model_node)
		model_node.queue_free()
	model_node = null

	if data == null:
		return null

	damage = data.base_damage
	hit_radius = data.hit_radius
	blade_length = data.blade_length
	hit_center_y = data.hit_center_y

	if data.weapon_scene != null:
		var inst := data.weapon_scene.instantiate()
		if inst is Node3D:
			model_node = inst as Node3D
			model_node.scale = data.model_scale
			add_child(model_node)
			var shapes := model_node.find_children("*", "CollisionShape3D", true, false)
			if not shapes.is_empty() and shapes[0] is CollisionShape3D:
				collider_node = shapes[0] as CollisionShape3D
				if collider_node.shape is CapsuleShape3D:
					var cap := collider_node.shape as CapsuleShape3D
					hit_radius = cap.radius
					blade_length = maxf(0.1, cap.height - cap.radius * 2.0)
				elif collider_node.shape is BoxShape3D:
					var box := collider_node.shape as BoxShape3D
					hit_radius = maxf(box.size.x, box.size.z) * 0.5
					blade_length = box.size.y
		elif inst != null:
			inst.queue_free()

	_rebuild_query_shape()
	return model_node

func begin(stage: int, window: Vector2, start_time := 0.0, multiplier := 1.0, source: CharacterBody3D = null,
		stagger := 0.0, knockback := 0.0, hitstop := 0.0, tint := Color(1.0, 0.92, 0.72)) -> void:
	damage_scale = multiplier
	hit_stagger = stagger
	hit_knockback = knockback
	hit_hitstop = hitstop
	hit_tint = tint
	target_hit_interval = 0.0
	attack_owner = source
	if attacking:
		finish()
	else:
		elapsed = start_time
	previous_transform = global_transform
	attack_id += 1
	combo_index = stage
	hit_window = window
	attacking = true
	hit_targets.clear()
	hit_clock = 0.0
	attack_event.emit("start", attack_id)

func finish() -> void:
	if not attacking:
		return
	active = false
	attacking = false
	attack_event.emit("end", attack_id)

func sample(delta: float) -> void:
	sample_pose(delta, global_transform)

func sample_pose(delta: float, strike_pose: Transform3D, hit_delta := -1.0) -> void:
	hit_clock += delta if hit_delta < 0.0 else hit_delta
	elapsed += delta
	var enabled := elapsed >= hit_window.x and elapsed < hit_window.y
	if enabled != active:
		active = enabled
		attack_event.emit("active" if active else "recovery", attack_id)
	if active:
		query_shape.radius = hit_radius
		var travel := previous_transform.origin.distance_to(strike_pose.origin)
		var angle := previous_transform.basis.get_rotation_quaternion().angle_to(strike_pose.basis.get_rotation_quaternion())
		var steps := clampi(int(ceil((travel + absf(angle)) / hit_radius)), 1, 64)
		for step in range(steps + 1):
			var sampled := previous_transform.interpolate_with(strike_pose, float(step) / steps)
			query.transform = sampled
			query.transform.origin = sampled * Vector3(0, hit_center_y, 0)
			for result in get_world_3d().direct_space_state.intersect_shape(query):
				var target: Object = result.collider
				if target.has_method("receive_hit") and hit_clock >= hit_targets.get(target.get_instance_id(), -INF):
					var point: Vector3 = query.transform.origin
					if attack_owner != null:
						var origin := attack_owner.global_position
						origin.y = point.y
						var ray := PhysicsRayQueryParameters3D.create(origin, point, attack_owner.collision_mask)
						if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
							continue
					hit_targets[target.get_instance_id()] = hit_clock + target_hit_interval if target_hit_interval > 0.0 else INF
					var dealt := damage * damage_scale
					last_hit_damage = dealt
					target.receive_hit(dealt)
					if hit_stagger > 0.0 and target.has_method("apply_stagger"):
						target.apply_stagger(hit_stagger)
					if target.has_method("apply_hit_reaction") and (hit_knockback > 0.0 or hit_hitstop > 0.0):
						var from_pos: Vector3 = attack_owner.global_position if attack_owner != null else previous_transform.origin
						var impulse_dir: Vector3 = (target.global_position - from_pos)
						impulse_dir.y = 0.0
						if impulse_dir.is_zero_approx():
							impulse_dir = -global_basis.z
						target.apply_hit_reaction(impulse_dir.normalized(), hit_knockback, hit_hitstop, hit_tint)
					hit_confirmed.emit(point)
					target_hit.emit(target, point)
					hit_dealt.emit(target, point, dealt)
	previous_transform = strike_pose
