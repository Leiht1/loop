extends CharacterBody3D

signal player_damaged(amount: float, current_hp: float, max_hp: float)
signal player_health_changed(current_hp: float, max_hp: float, is_damage: bool)
signal player_health_reset(current_hp: float, max_hp: float)
signal player_died()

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
const VFX := preload("res://scripts/vfx/vfx_factory.gd")
const ENHANCED_DODGE_RIM_SHADER: Shader = preload("res://assets/vfx/common/enhanced_dodge_rim.gdshader")
const PARRY_ARMOR_RIM_SHADER: Shader = preload("res://assets/vfx/common/parry_armor_rim.gdshader")
const DODGE_DURATION := 0.64
const ENHANCED_DODGE_DURATION: float = 0.16
const ENHANCED_DODGE_DISTANCE_SCALE: float = 0.5
const MOVE_INPUT_MEMORY_DURATION: float = 0.25
const DODGE_TURN_START := 0.54
const DODGE_AFTERIMAGE_INTERVAL := 0.062
const MOVE_CANCEL_BLEND_DURATION := 0.14
const MOVE_CANCEL_INERTIA_RATE := 16.0
var dodge_elapsed := 0.0
var current_dodge_duration: float = DODGE_DURATION
var dodging := false
var is_enhanced_dodge: bool = false
var ui_input_blocked: bool = false
var last_move_input_dir: Vector3 = Vector3.ZERO
var last_move_input_timer: float = 0.0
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
var enhanced_afterimage_stage: int = 0
var enhanced_arrival_fx_fired: bool = false
var visual_lean_pitch := 0.0
var visual_lean_roll := 0.0
var prev_visual_yaw := 0.0
var camera_rig: Node3D
var visual: Node3D
var animation_driver: Node
var _enhanced_rim_mat: ShaderMaterial = null
var _enhanced_rim_timer: float = 0.0
var _enhanced_rim_duration: float = 0.18
var _enhanced_rim_meshes: Array[MeshInstance3D] = []
var _parry_rim_mat: ShaderMaterial = null
var _parry_rim_meshes: Array[MeshInstance3D] = []
var _parry_rim_intensity: float = 0.0
var _parry_rim_target: float = 0.0
var _parry_rim_fade_speed: float = 16.0
var _parry_rim_last_usec: int = 0
var enable_player_health: bool = false
var max_hp: float = 100.0
var current_hp: float = 100.0
var is_dead: bool = false

func combat_locked() -> bool:
	var combat := get_node_or_null("Combat")
	return combat != null and combat.weapon != null and combat.weapon.attacking

## 玩家受击框（Hurtbox）伤害结算最前端拦截入口：
## 供敌方近战 Hitbox 与远程飞行道具命中玩家瞬间调用；返回 true 表示已被弹反或无敌帧阻断，本次伤害失效。
## 当 unparryable = true 时，严格禁止 F 键弹反，只能靠走位或闪避无敌帧躲避。
func receive_incoming_hit(attacker: Node = null, impact_point: Vector3 = Vector3(INF, INF, INF),
		attack_dir: Vector3 = Vector3.ZERO, damage: float = 0.0, is_projectile: bool = false,
		unparryable: bool = false) -> bool:
	if is_dead:
		return true
	# 滞空判定（如斩马刀 4 技能断空霸斩腾空期间）：在天上只受远程攻击伤害，不受地面敌人近战伤害
	if not is_projectile and attacker is Node3D and is_instance_valid(attacker):
		var height_above_attacker: float = global_position.y - (attacker as Node3D).global_position.y
		if height_above_attacker > 0.90:
			return true
	var combat := get_node_or_null("Combat")
	if combat != null and combat.has_method("try_intercept_incoming_hit"):
		if bool(combat.try_intercept_incoming_hit(attacker, impact_point, attack_dir, damage, is_projectile, unparryable)):
			return true
	if dodging:
		return true
	if enable_player_health and damage > 0.0:
		current_hp = maxf(0.0, current_hp - damage)
		player_damaged.emit(damage, current_hp, max_hp)
		player_health_changed.emit(current_hp, max_hp, true)
		if current_hp <= 0.0:
			is_dead = true
			ui_input_blocked = true
			player_died.emit()
	return false

func heal_player(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	var prev_hp: float = current_hp
	current_hp = minf(max_hp, current_hp + amount)
	if not is_equal_approx(current_hp, prev_hp):
		player_health_changed.emit(current_hp, max_hp, false)

func set_health(new_hp: float, new_max_hp: float = -1.0, instant: bool = true) -> void:
	if new_max_hp > 0.0:
		max_hp = new_max_hp
	current_hp = clampf(new_hp, 0.0, max_hp)
	is_dead = current_hp <= 0.0
	if instant:
		player_health_reset.emit(current_hp, max_hp)
	else:
		player_health_changed.emit(current_hp, max_hp, false)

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

func _process(_delta: float) -> void:
	_update_parry_armor_rim_real_time()

func _exit_tree() -> void:
	clear_parry_armor_rim_immediate()

func _physics_process(delta: float) -> void:
	_update_enhanced_dodge_rim_sheen(delta)
	if ui_input_blocked:
		velocity.x = move_toward(velocity.x, 0.0, deceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, deceleration * delta)
		if not is_on_floor():
			velocity.y -= 9.8 * delta
		move_and_slide()
		update_body_lean(0.0, 0.0, delta, 16.0)
		if animation_driver != null:
			animation_driver.motion_direction = Vector2.ZERO
			animation_driver.update_motion(0.0, delta)
		prev_visual_yaw = visual.rotation.y
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	animation_driver.fast_strafe = false
	var free_look := Input.is_key_pressed(KEY_ALT)
	var movement_yaw := camera_rig.rotation.y
	if free_look and not spin_active():
		movement_yaw = dodge_facing_before_roll if dodging else visual.rotation.y
	var direction: Vector3 = Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, movement_yaw)
	# 0.25s 方向记忆缓冲：即便处于技能硬直锁移动期间，每帧仍读取 WASD 并刷新记忆计时器
	if direction.length_squared() > 0.01:
		last_move_input_dir = direction.normalized()
		last_move_input_timer = MOVE_INPUT_MEMORY_DURATION
	else:
		last_move_input_timer = maxf(0.0, last_move_input_timer - delta)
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

func trigger_enhanced_dodge_rim_sheen(duration: float = 0.18) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(visual):
		return
	if _enhanced_rim_mat == null:
		_enhanced_rim_mat = ShaderMaterial.new()
		_enhanced_rim_mat.shader = ENHANCED_DODGE_RIM_SHADER
		_enhanced_rim_mat.set_shader_parameter("rim_color", Color(0.94, 0.98, 1.0))
		_enhanced_rim_mat.set_shader_parameter("jade_tint", Color(0.74, 0.90, 0.99))
		_enhanced_rim_mat.set_shader_parameter("rim_power", 2.75)
		_enhanced_rim_mat.set_shader_parameter("rim_hdr", 2.15)
		_enhanced_rim_mat.set_shader_parameter("opacity_scale", 0.92)
	_enhanced_rim_mat.set_shader_parameter("progress", 0.0)
	_enhanced_rim_duration = maxf(duration, 0.06)
	_enhanced_rim_timer = _enhanced_rim_duration
	_enhanced_rim_meshes.clear()
	var nodes: Array[Node] = visual.find_children("*", "MeshInstance3D", true, false)
	for n: Node in nodes:
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.mesh is ImmediateMesh:
			continue
		mi.material_overlay = _enhanced_rim_mat
		_enhanced_rim_meshes.append(mi)

## 弹反霸体无敌专属白金边缘光（仅边缘 Fresnel，内部 alpha=0，真实时间驱动）
func set_parry_armor_rim(enabled: bool, fade_duration: float = 0.06) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(visual):
		_parry_rim_intensity = 0.0
		_parry_rim_target = 0.0
		return
	if _parry_rim_mat == null:
		_parry_rim_mat = ShaderMaterial.new()
		_parry_rim_mat.shader = PARRY_ARMOR_RIM_SHADER
		_parry_rim_mat.set_shader_parameter("rim_core_color", VFX.DEFLECT_GOLD_CORE_COLOR)
		_parry_rim_mat.set_shader_parameter("rim_edge_color", Color(0.98, 0.82, 0.44))
		_parry_rim_mat.set_shader_parameter("rim_power", 3.8)
		_parry_rim_mat.set_shader_parameter("edge_min", 0.20)
		_parry_rim_mat.set_shader_parameter("edge_max", 0.78)
		_parry_rim_mat.set_shader_parameter("rim_hdr", 2.35)
		_parry_rim_mat.set_shader_parameter("opacity_scale", 0.88)
	_parry_rim_last_usec = Time.get_ticks_usec()
	if enabled:
		_parry_rim_target = 1.0
		_parry_rim_fade_speed = 1.0 / maxf(fade_duration, 0.01)
		_parry_rim_meshes.clear()
		var body_nodes: Array[Node] = visual.find_children("*", "MeshInstance3D", true, false)
		for n: Node in body_nodes:
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi == null or mi.mesh is ImmediateMesh:
				continue
			# 排除武器挂点上的特效/武器网格，仅覆盖主角身体与服饰 MeshInstance3D
			if mi.get_parent() != null and (mi.get_parent().name == "RightHandWeaponSocket" or mi.name.contains("VFX") or mi.name.contains("Trail")):
				continue
			if _is_under_weapon_socket(mi):
				continue
			mi.material_overlay = _parry_rim_mat
			_parry_rim_meshes.append(mi)
		_parry_rim_mat.set_shader_parameter("intensity", _parry_rim_intensity)
	else:
		_parry_rim_target = 0.0
		if fade_duration <= 0.005:
			clear_parry_armor_rim_immediate()
		else:
			_parry_rim_fade_speed = 1.0 / maxf(fade_duration, 0.01)

func clear_parry_armor_rim_immediate() -> void:
	_parry_rim_intensity = 0.0
	_parry_rim_target = 0.0
	if _parry_rim_mat != null:
		_parry_rim_mat.set_shader_parameter("intensity", 0.0)
	for mi: MeshInstance3D in _parry_rim_meshes:
		if is_instance_valid(mi) and mi.material_overlay == _parry_rim_mat:
			mi.material_overlay = null
	_parry_rim_meshes.clear()

func _is_under_weapon_socket(node: Node) -> bool:
	var cur: Node = node.get_parent()
	while cur != null and cur != visual:
		if cur.name == "RightHandWeaponSocket":
			return true
		cur = cur.get_parent()
	return false

func _update_parry_armor_rim_real_time() -> void:
	if _parry_rim_meshes.is_empty() and is_equal_approx(_parry_rim_intensity, _parry_rim_target):
		return
	var now_usec: int = Time.get_ticks_usec()
	var real_dt: float = 0.016
	if _parry_rim_last_usec > 0:
		real_dt = clampf(float(now_usec - _parry_rim_last_usec) * 0.000001, 0.0, 0.08)
	_parry_rim_last_usec = now_usec
	_parry_rim_intensity = move_toward(_parry_rim_intensity, _parry_rim_target, _parry_rim_fade_speed * real_dt)
	if _parry_rim_mat != null:
		_parry_rim_mat.set_shader_parameter("intensity", _parry_rim_intensity)
	if _parry_rim_target <= 0.0 and _parry_rim_intensity <= 0.001:
		clear_parry_armor_rim_immediate()

func _update_enhanced_dodge_rim_sheen(delta: float) -> void:
	if _enhanced_rim_timer <= 0.0:
		return
	_enhanced_rim_timer = maxf(0.0, _enhanced_rim_timer - delta)
	var u: float = 1.0 - clampf(_enhanced_rim_timer / maxf(_enhanced_rim_duration, 0.01), 0.0, 1.0)
	if _enhanced_rim_mat != null:
		_enhanced_rim_mat.set_shader_parameter("progress", u)
	if _enhanced_rim_timer <= 0.0:
		for mi: MeshInstance3D in _enhanced_rim_meshes:
			if is_instance_valid(mi) and mi.material_overlay == _enhanced_rim_mat:
				mi.material_overlay = null
		_enhanced_rim_meshes.clear()

func _fire_enhanced_dodge_arrival_fx() -> void:
	if enhanced_arrival_fx_fired:
		return
	enhanced_arrival_fx_fired = true
	if DisplayServer.get_name() == "headless":
		return
	var parent: Node = get_parent()
	if parent != null:
		VFX.spawn_enhanced_dodge_arrival_burst(parent, global_position)
	# 落点凝形：0.18s 精致冷白菲涅尔边缘轮廓流光（Rim Sheen）替代粗糙整身泛白
	trigger_enhanced_dodge_rim_sheen(0.18)

func resolve_enhanced_dodge_direction(current_direction: Vector3 = Vector3.ZERO) -> Vector3:
	# 方向优先级：当前按住的 WASD -> 0.25s 记忆缓冲方向 -> 角色当前面朝方向
	var flat_cur: Vector3 = Vector3(current_direction.x, 0.0, current_direction.z)
	if flat_cur.length_squared() > 0.01:
		return flat_cur.normalized()
	if last_move_input_timer > 0.0 and last_move_input_dir.length_squared() > 0.01:
		return last_move_input_dir.normalized()
	if visual != null:
		var fwd: Vector3 = -visual.global_basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.0001:
			return fwd.normalized()
	return Vector3.FORWARD

func start_dodge(direction: Vector3, skip_combat_cancel: bool = false, enhanced: bool = false) -> void:
	var combat: Node = get_node_or_null("Combat")
	if combat != null and not skip_combat_cancel:
		combat.cancel_for_dodge()
	is_enhanced_dodge = enhanced
	current_dodge_duration = ENHANCED_DODGE_DURATION if enhanced else DODGE_DURATION
	var forward: Vector3 = -visual.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	var flat_dir: Vector3 = Vector3(direction.x, 0.0, direction.z)
	dodge_direction = flat_dir.normalized() if flat_dir.length_squared() > 0.01 else forward
	var local_direction: Vector3 = visual.global_basis.inverse() * dodge_direction
	dodge_style = "forward"
	dodge_distance = dodge_forward_distance
	dodge_pitch_deg = -4.5
	dodge_roll_deg = 2.5
	dodge_facing_before_roll = visual.rotation.y
	var travel_yaw: float = atan2(-dodge_direction.x, -dodge_direction.z)
	var target_dodge_yaw: float = travel_yaw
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
	if enhanced:
		# 强化闪避：总位移减半（0.5x），时长压缩至 0.16s，瞬发高速贴身位移
		dodge_distance *= ENHANCED_DODGE_DISTANCE_SCALE
		dodge_entry_velocity = Vector3.ZERO
	else:
		dodge_entry_velocity = Vector3(velocity.x, 0.0, velocity.z)
	visual.global_rotation.y = target_dodge_yaw
	dodge_roll_yaw = visual.rotation.y
	dodge_return_yaw = dodge_roll_yaw
	dodge_elapsed = 0.0
	dodge_afterimage_timer = 0.015
	dodge_brake_ring_fired = false
	enhanced_afterimage_stage = 0
	enhanced_arrival_fx_fired = false
	dodging = true
	animation_driver.play_dodge(dodge_style)
	CombatSFX.play(self, &"dodge_qinggong", 1.24 if enhanced else 1.0, -3.5 if enhanced else -4.5, 0.03)
	if DisplayServer.get_name() != "headless":
		var parent: Node = get_parent()
		if parent != null:
			if enhanced:
				# 强化闪避三段式招牌特效：阶段 1（原地脱壳波纹 + 水墨银屑）+ 阶段 2（双层流光丝带 + 破空闪线）
				VFX.spawn_enhanced_dodge_origin_burst(parent, global_position, dodge_direction)
				VFX.spawn_enhanced_dodge_trail(parent, self, global_position, dodge_direction, current_dodge_duration)
			else:
				# 普通闪避：起步瞬间墨雾扩散环（水墨浓暗边 + 淡灰烟芯，呼应水墨残影）
				VFX.spawn_shockwave_ring(parent, global_position + Vector3.UP * 0.10, Vector3.UP, 1.65, 0.28, {
					"core_color": Color(0.76, 0.79, 0.82),
					"edge_color": Color(0.18, 0.21, 0.26),
					"ink_edge_color": Color(0.03, 0.035, 0.045),
					"ring_thickness": 0.11,
					"radial_streaks": 16.0,
					"core_hdr": 1.15,
					"edge_hdr": 0.65,
					"ink_edge_strength": 0.92,
					"opacity_scale": 0.82,
				})
		if is_instance_valid(camera_rig):
			if enhanced:
				# 强化闪避瞬时微 FOV 拉伸（+3.2°，0.16s 平滑回弹，与现有震屏互不冲突）
				if camera_rig.has_method("impulse_dodge_fov"):
					camera_rig.impulse_dodge_fov(3.2, ENHANCED_DODGE_DURATION)
				elif camera_rig.has_method("impulse_fov"):
					camera_rig.impulse_fov(3.2, 0.038, 0.122)
			elif camera_rig.has_method("impulse_fov"):
				camera_rig.impulse_fov(2.6, 0.08, 0.24)

func dodge_progress(phase: float) -> float:
	if is_enhanced_dodge:
		# 强化闪避：瞬爆极速贴身半距位移，无拖沓刹车段，结束瞬间即刻开放出招
		var clamped_p: float = clampf(phase, 0.0, 1.0)
		return 1.0 - pow(1.0 - clamped_p, 2.25)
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
	var progress: float = dodge_progress(phase)
	if is_enhanced_dodge:
		return dodge_direction * dodge_distance * progress
	var t: float = clampf(phase / 0.18, 0.0, 1.0)
	# Integrate the incoming velocity while fading it out, then compensate its travel.
	var carry: float = t - t * t * t + 0.5 * t * t * t * t - 0.5 * progress
	return dodge_direction * dodge_distance * progress + dodge_entry_velocity * current_dodge_duration * 0.18 * carry

func update_dodge(delta: float, direction: Vector3) -> void:
	var dur: float = maxf(current_dodge_duration, 0.01)
	var previous: Vector3 = dodge_offset(dodge_elapsed / dur)
	dodge_elapsed = minf(dodge_elapsed + delta, dur)
	var phase: float = dodge_elapsed / dur
	var travel: Vector3 = dodge_offset(phase) - previous
	velocity.x = travel.x / maxf(delta, 0.0001)
	velocity.z = travel.z / maxf(delta, 0.0001)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	move_and_slide()
	# Dynamic Wuxia glide tilt tailored per dodge direction, then rise poised.
	var glide_env: float = sin(clampf(phase / 0.82, 0.0, 1.0) * PI)
	var target_pitch: float = deg_to_rad(dodge_pitch_deg) * glide_env
	var target_roll: float = deg_to_rad(dodge_roll_deg) * glide_env
	update_body_lean(target_pitch, target_roll, delta, 24.0 if is_enhanced_dodge else 18.0)
	# 强化闪避阶段 2 路径定格残像（2~3 帧冷白描边玄墨残影）+ 阶段 3 落点凝形（0.14s~0.16s）
	if DisplayServer.get_name() != "headless":
		if is_enhanced_dodge:
			var parent_node: Node = get_parent()
			if parent_node != null:
				if enhanced_afterimage_stage == 0 and phase >= 0.22:
					enhanced_afterimage_stage = 1
					VFX.spawn_enhanced_dodge_afterimage(visual, parent_node, -dodge_direction, 0.16)
				elif enhanced_afterimage_stage == 1 and phase >= 0.50:
					enhanced_afterimage_stage = 2
					VFX.spawn_enhanced_dodge_afterimage(visual, parent_node, -dodge_direction, 0.17)
				elif enhanced_afterimage_stage == 2 and phase >= 0.78:
					enhanced_afterimage_stage = 3
					VFX.spawn_enhanced_dodge_afterimage(visual, parent_node, -dodge_direction, 0.18)
			if not enhanced_arrival_fx_fired and phase >= 0.875:
				_fire_enhanced_dodge_arrival_fx()
		else:
			if phase < 0.58:
				dodge_afterimage_timer -= delta
				if dodge_afterimage_timer <= 0.0:
					dodge_afterimage_timer = DODGE_AFTERIMAGE_INTERVAL
					CombatVFX.spawn_ink_afterimage(visual, get_parent(), 0.44, -dodge_direction, 0.92)
			elif not dodge_brake_ring_fired and phase >= 0.58:
				dodge_brake_ring_fired = true
				if get_parent() != null:
					VFX.spawn_shockwave_ring(get_parent(), global_position + Vector3.UP * 0.08, Vector3.UP, 1.25, 0.24, {
						"core_color": Color(0.74, 0.77, 0.80),
						"edge_color": Color(0.16, 0.19, 0.24),
						"ink_edge_color": Color(0.03, 0.035, 0.045),
						"ring_thickness": 0.10,
						"radial_streaks": 14.0,
						"core_hdr": 1.05,
						"edge_hdr": 0.58,
						"ink_edge_strength": 0.90,
						"opacity_scale": 0.76,
					})
	# Keep the glide aligned with travel, then turn smoothly back to camera facing during the brake slide.
	var facing: float = dodge_facing_before_roll if Input.is_key_pressed(KEY_ALT) else camera_rig.rotation.y
	dodge_return_yaw += angle_difference(dodge_return_yaw, facing)
	visual.rotation.y = lerpf(dodge_roll_yaw, dodge_return_yaw, smoothstep(DODGE_TURN_START, 1.0, phase))
	var locomotion_speed: float = movement_speed() * direction.length()
	var local_motion: Vector3 = direction.rotated(Vector3.UP, -visual.rotation.y) * locomotion_speed
	animation_driver.motion_direction = locomotion_blend(local_motion)
	animation_driver.update_motion(locomotion_speed, delta)
	if dodge_elapsed >= dur:
		var was_enhanced: bool = is_enhanced_dodge
		if was_enhanced and not enhanced_arrival_fx_fired:
			_fire_enhanced_dodge_arrival_fx()
		dodging = false
		is_enhanced_dodge = false
		current_dodge_duration = DODGE_DURATION
		update_body_lean(0.0, 0.0, delta, 32.0 if was_enhanced else 24.0)
		velocity.x = direction.normalized().x * locomotion_speed if direction.length_squared() > 0.01 else 0.0
		velocity.z = direction.normalized().z * locomotion_speed if direction.length_squared() > 0.01 else 0.0
		if was_enhanced and animation_driver != null and animation_driver.has_method("apply_cancel_fadeout"):
			animation_driver.apply_cancel_fadeout("evasion", 0.05)


func cancel_dodge_for_action() -> void:
	if not dodging:
		return
	if is_enhanced_dodge and not enhanced_arrival_fx_fired:
		_fire_enhanced_dodge_arrival_fx()
	dodging = false
	is_enhanced_dodge = false
	current_dodge_duration = DODGE_DURATION
	dodge_elapsed = 0.0
	update_body_lean(0.0, 0.0, 0.016, 40.0)
	if animation_driver != null and animation_driver.has_method("apply_cancel_fadeout"):
		animation_driver.apply_cancel_fadeout("evasion", 0.06)


func reset_movement_and_dodge_state() -> void:
	var was_dodging: bool = dodging
	dodging = false
	is_enhanced_dodge = false
	current_dodge_duration = DODGE_DURATION
	dodge_elapsed = 0.0
	dodge_direction = Vector3.ZERO
	dodge_entry_velocity = Vector3.ZERO
	dodge_afterimage_timer = 0.0
	dodge_brake_ring_fired = false
	enhanced_afterimage_stage = 0
	enhanced_arrival_fx_fired = false
	last_move_input_dir = Vector3.ZERO
	last_move_input_timer = 0.0
	move_cancel_blend_remaining = 0.0
	velocity = Vector3.ZERO
	_enhanced_rim_timer = 0.0
	if not _enhanced_rim_meshes.is_empty():
		for mi: MeshInstance3D in _enhanced_rim_meshes:
			if is_instance_valid(mi) and mi.material_overlay == _enhanced_rim_mat:
				mi.material_overlay = null
		_enhanced_rim_meshes.clear()
	update_body_lean(0.0, 0.0, 1.0, 100.0)
	if animation_driver != null:
		animation_driver.motion_direction = Vector2.ZERO
		if was_dodging and animation_driver.has_method("apply_cancel_fadeout"):
			animation_driver.apply_cancel_fadeout("evasion", 0.01)
		animation_driver.update_motion(0.0, 0.05)
