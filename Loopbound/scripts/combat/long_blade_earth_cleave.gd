extends "res://scripts/combat/active_sword_skill.gd"

## 长刀 E 技能 — 裂地纵劈（无属性冷钢）：
## 源动画：KayKit Character Pack: Skeletons 1.0 (CC0 1.0) 1H_Melee_Attack_Jump_Chop 重定向至 Ranger71。
## 蓄力跃起下砸（配置 hyper_armor_window 霸体），落地触发前方扇形/直线震地伤害（倍率 2.6x）与裂纹冲击波。

const ACTION := "long_blade_earth_cleave"
const ANIMATION := preload("res://assets/animations/long_blade/long_blade_earth_cleave.tres")
const DURATION := 1.28
const LEAP_START := 0.08
const SLAM_TIME := 0.68
const LEAP_HEIGHT := 1.45
const IMPACT_HOLD := 0.105
const STEEL_TINT := Color(0.92, 0.95, 1.0)

@export_range(1.0, 4.0, 0.1) var leap_distance := 2.2
@export_range(1.8, 3.5, 0.05) var damage_multiplier := 2.6
@export_range(0.0, 10.0, 0.1) var cooldown := 0.0
@export_range(0.0, 8.0, 0.1) var knockback := 5.4
@export_range(0.0, 0.9, 0.02) var stagger := 0.55

var launch_origin := Vector3.ZERO
var slam_fired := false
var impact_hold_remaining := 0.0
var aoe_shape := BoxShape3D.new()
var aoe_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	controls_motion = true
	freeze_locomotion_anim = true
	aoe_shape.size = Vector3(3.6, 2.8, 5.2)
	aoe_query.shape = aoe_shape
	aoe_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(0.88, 0.92, 0.94, 0.92, true, Vector2(0.12, 0.88))

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	var clip := ANIMATION.duplicate() as Animation
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.07, 0.18),
		preload("res://scripts/combat/long_blade_skill_effects.gd"))

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), damage_multiplier, stagger, knockback, IMPACT_HOLD, STEEL_TINT):
		return false
	launch_origin = body.global_position
	slam_fired = false
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	CombatSFX.play(self, &"dodge_qinggong", 0.84, -4.0, 0.03)
	return true

func _leap_height_at(t: float) -> float:
	if t <= LEAP_START or t >= SLAM_TIME:
		return 0.0
	var u := clampf(inverse_lerp(LEAP_START, SLAM_TIME, t), 0.0, 1.0)
	return LEAP_HEIGHT * sin(u * PI)

func _leap_forward_at(t: float) -> float:
	var u := clampf(inverse_lerp(LEAP_START, SLAM_TIME, t), 0.0, 1.0)
	return leap_distance * (1.0 - pow(1.0 - u, 2.0))

func _apply_earth_slam_damage() -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	var center := body.global_position + direction * 2.3 + Vector3.UP * 1.1
	aoe_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var dmg := float(weapon.damage) * damage_multiplier
	var seen := {}
	var hit_any := false
	for res in world.direct_space_state.intersect_shape(aoe_query):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid := target.get_instance_id()
		if seen.has(tid):
			continue
		seen[tid] = true
		var t_node := target as Node3D
		t_node.receive_hit(dmg)
		if stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stagger)
		if t_node.has_method("apply_hit_reaction"):
			var push_v := Vector3(t_node.global_position.x - body.global_position.x, 0.0, t_node.global_position.z - body.global_position.z)
			var push_dir := push_v.normalized() if push_v.length_squared() > 0.04 else direction
			t_node.apply_hit_reaction(push_dir, knockback, IMPACT_HOLD, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.0
		effects.impact(hit_point, direction, Vector3.DOWN)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)
		hit_any = true
	return hit_any

func step(delta: float) -> void:
	var held := minf(impact_hold_remaining, delta)
	impact_hold_remaining -= held
	var step_delta := delta - held
	if step_delta <= 0.0:
		return

	var prev_t := elapsed
	var next_t := minf(elapsed + step_delta, DURATION)
	var d_fwd := _leap_forward_at(next_t) - _leap_forward_at(prev_t)
	if next_t < SLAM_TIME:
		var target_y := launch_origin.y + _leap_height_at(next_t)
		body.velocity.x = (direction.x * d_fwd) / maxf(step_delta, 0.0001)
		body.velocity.z = (direction.z * d_fwd) / maxf(step_delta, 0.0001)
		body.velocity.y = (target_y - body.global_position.y) / maxf(step_delta, 0.0001)
		body.move_and_slide()
	else:
		if prev_t < SLAM_TIME and body.global_position.y > launch_origin.y + 0.02:
			body.global_position.y = launch_origin.y
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		body.velocity.y = -8.0 if not body.is_on_floor() else -2.0
		body.move_and_slide()

	var step_time := next_t - prev_t
	if step_time > 0.0:
		advance_attack(step_time)

	if not slam_fired and elapsed >= SLAM_TIME:
		slam_fired = true
		effects.spawn_earth_cleave_slam(body.global_position, direction)
		CombatSFX.play(self, &"attack_heavy_swing", 0.76, -0.5, 0.02)
		var hit_any := _apply_earth_slam_damage()
		impact_hold_remaining = IMPACT_HOLD if hit_any else 0.05
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.18, 0.30, Vector3(0.0, -0.22, 0.0) + direction * 0.12, 1.8)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-4.4, 0.04, 0.28)

	if elapsed >= DURATION:
		body.velocity = Vector3.ZERO
		end_cast(true)
		tree.advance(maxf(0.0, delta - held - step_time))

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	impact_hold_remaining = 0.0
	if preserve_momentum:
		body.velocity.y = 0.0
	else:
		body.velocity = Vector3.ZERO
	if not body.is_on_floor() and body.global_position.y > launch_origin.y + 0.05:
		body.global_position.y = launch_origin.y
	end_cast(true, fadeout_time)
