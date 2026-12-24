extends "res://scripts/combat/active_sword_skill.gd"

## 长刀 Q 技能 — 居合破军（无属性冷钢）：
## 源动画：Quaternius UAL2 Standard (CC0 1.0) Sword_Dash 重定向至 Ranger71。
## 低伏蓄势 -> 高速突进横斩（倍率 2.2x），强击退与重顿帧，开启 allow_hit_confirm_cancel = true。

const ACTION := "long_blade_iai_dash"
const ANIMATION := preload("res://assets/animations/long_blade/long_blade_iai_dash.tres")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")
const LB_ELEM_VFX := preload("res://scripts/vfx/long_blade_element_vfx.gd")
const DURATION := 1.05
const TRAVEL_START := 0.12
const TRAVEL_END := 0.36
const HIT_WINDOW := Vector2(0.24, 0.50)
const IMPACT_HOLD := 0.095
const AFTERIMAGE_INTERVAL := 0.042
const STEEL_TINT := Color(0.90, 0.94, 0.98)
const FIRE_HIT_TINT := Color(1.0, 0.54, 0.16)
const LIGHTNING_HIT_TINT := Color(0.42, 0.82, 1.0)
const ICE_HIT_TINT := Color(0.55, 0.93, 0.91)

@export_range(3.0, 7.0, 0.1) var distance := 5.2
@export_range(1.5, 3.0, 0.05) var damage_multiplier := 2.2
@export_range(0.0, 8.0, 0.1) var cooldown := 0.0
@export_range(0.0, 8.0, 0.1) var knockback := 4.8
@export_range(0.0, 0.8, 0.02) var stagger := 0.45

var impact_hold_remaining := 0.0
var impact_hold_used := false
var afterimage_timer := 0.0
var slash_cue_fired := false
var cast_start_pos := Vector3.ZERO
var sweep_hit_targets := {}
var sweep_shape := BoxShape3D.new()
var sweep_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	controls_motion = true
	sweep_shape.size = Vector3(3.4, 2.2, 3.2)
	sweep_query.shape = sweep_shape
	sweep_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(0.66, 0.70, 0.72, 0.72, true, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	var clip := ANIMATION.duplicate() as Animation
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.06, 0.16),
		preload("res://scripts/combat/long_blade_skill_effects.gd"))

func try_cast(facing: Vector3) -> bool:
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	var cast_tint: Color = FIRE_HIT_TINT if norm_elem == &"fire" else (LIGHTNING_HIT_TINT if norm_elem == &"lightning" else (ICE_HIT_TINT if norm_elem == &"ice" else (Color(0.86, 0.90, 0.96) if norm_elem == &"ink" else STEEL_TINT)))
	if not begin_cast(facing, cooldown, HIT_WINDOW, damage_multiplier, stagger, knockback, IMPACT_HOLD, cast_tint):
		return false
	impact_hold_remaining = 0.0
	impact_hold_used = false
	afterimage_timer = 0.0
	slash_cue_fired = false
	cast_start_pos = body.global_position
	sweep_hit_targets.clear()
	if (norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink") and effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(false)
	CombatSFX.play(self, &"dodge_qinggong", 0.92, -4.5, 0.03)
	if DisplayServer.get_name() != "headless":
		if (norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink") and body != null and body.get_parent() != null:
			var hilt_pos: Vector3 = weapon.to_global(Vector3(0.0, 0.14, 0.0)) if is_instance_valid(weapon) else (body.global_position + Vector3.UP * 0.92 + direction * 0.18)
			LB_ELEM_VFX.spawn_iai_charge_cue(body.get_parent(), hilt_pos, direction, norm_elem)
		if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(4.2, 0.08, 0.28)
	return true

func travel_at(time: float) -> float:
	var phase := clampf(inverse_lerp(TRAVEL_START, TRAVEL_END, time), 0.0, 1.0)
	var ease_out := 1.0 - pow(1.0 - phase, 3.0)
	return distance * ease_out

func _scan_iai_horizontal_cleave() -> void:
	var world := body.get_world_3d()
	if world == null:
		return
	var center := body.global_position + direction * 1.55 + Vector3.UP * 1.05
	sweep_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var dmg := float(weapon.damage) * damage_multiplier
	for res in world.direct_space_state.intersect_shape(sweep_query):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid := target.get_instance_id()
		if sweep_hit_targets.has(tid) or weapon.hit_targets.has(tid):
			continue
		sweep_hit_targets[tid] = true
		weapon.hit_targets[tid] = INF
		var t_node := target as Node3D
		t_node.receive_hit(dmg)
		if stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stagger)
		var norm_elem: StringName = VFX.normalize_element_type(element_type)
		var react_tint: Color = FIRE_HIT_TINT if norm_elem == &"fire" else (LIGHTNING_HIT_TINT if norm_elem == &"lightning" else (ICE_HIT_TINT if norm_elem == &"ice" else (Color(0.86, 0.90, 0.96) if norm_elem == &"ink" else STEEL_TINT)))
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, knockback, IMPACT_HOLD, react_tint)
		var hit_point := t_node.global_position + Vector3.UP * 1.05
		if (norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink") and body != null and body.get_parent() != null:
			LB_ELEM_VFX.spawn_iai_hit_impact(body.get_parent(), hit_point, direction, direction.cross(Vector3.UP), norm_elem)
		elif effects != null and effects.has_method("spawn_iai_impact"):
			effects.spawn_iai_impact(hit_point, direction, direction.cross(Vector3.UP))
		else:
			effects.impact(hit_point, direction, direction.cross(Vector3.UP))
		if not impact_hold_used:
			impact_hold_used = true
			impact_hold_remaining = IMPACT_HOLD
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.76, 0.22, direction * 0.14, 1.1)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-2.8, 0.04, 0.20)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)

func step(delta: float) -> void:
	var held := minf(impact_hold_remaining, delta)
	impact_hold_remaining -= held
	var step_delta := delta - held
	if step_delta <= 0.0:
		return

	var next := minf(elapsed + step_delta, DURATION)
	var travel := travel_at(next) - travel_at(elapsed)
	var prev_mask := body.collision_mask
	var prev_const_speed := body.floor_constant_speed
	var prev_snap := body.floor_snap_length
	body.collision_mask = prev_mask | 4
	body.floor_constant_speed = true
	body.floor_snap_length = 0.30
	if travel > 0.0:
		var spd := travel / maxf(step_delta, 0.0001)
		body.velocity.x = direction.x * spd
		body.velocity.z = direction.z * spd
		body.velocity.y = -4.0 if body.is_on_floor() else body.velocity.y - 9.8 * step_delta
	else:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		body.velocity.y = -9.8 * step_delta if body.is_on_floor() else body.velocity.y - 9.8 * step_delta
	body.move_and_slide()
	body.collision_mask = prev_mask
	body.floor_constant_speed = prev_const_speed
	body.floor_snap_length = prev_snap
	body.velocity.x = 0.0
	body.velocity.z = 0.0

	if travel > 0.002 and DisplayServer.get_name() != "headless":
		afterimage_timer -= step_delta
		if afterimage_timer <= 0.0:
			afterimage_timer = AFTERIMAGE_INTERVAL
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.08, 0.09, 0.11), Color(0.86, 0.90, 0.96), 0.30, 3.0)

	var step_time := next - elapsed
	if step_time > 0.0:
		advance_attack(step_time)

	if not slash_cue_fired and elapsed >= HIT_WINDOW.x:
		slash_cue_fired = true
		var norm_elem: StringName = VFX.normalize_element_type(element_type)
		if norm_elem == &"fire" and body != null and body.get_parent() != null:
			var fallback_p := body.global_position
			var anchor_cb := func() -> Vector3:
				return body.global_position if is_instance_valid(body) else fallback_p
			LB_ELEM_VFX.spawn_iai_fire_dash_slash(body.get_parent(), cast_start_pos, body.global_position, direction, body.global_position.y, anchor_cb)
		elif norm_elem == &"lightning" and body != null and body.get_parent() != null:
			var fallback_p := body.global_position
			var anchor_cb := func() -> Vector3:
				return body.global_position if is_instance_valid(body) else fallback_p
			LB_ELEM_VFX.spawn_iai_lightning_dash_slash(body.get_parent(), cast_start_pos, body.global_position, direction, body.global_position.y, anchor_cb)
		elif norm_elem == &"ice" and body != null and body.get_parent() != null:
			var fallback_p := body.global_position
			var anchor_cb := func() -> Vector3:
				return body.global_position if is_instance_valid(body) else fallback_p
			LB_ELEM_VFX.spawn_iai_ice_dash_slash(body.get_parent(), cast_start_pos, body.global_position, direction, body.global_position.y, anchor_cb)
		elif norm_elem == &"ink" and body != null and body.get_parent() != null:
			var fallback_p := body.global_position
			var anchor_cb := func() -> Vector3:
				return body.global_position if is_instance_valid(body) else fallback_p
			LB_ELEM_VFX.spawn_iai_ink_dash_slash(body.get_parent(), cast_start_pos, body.global_position, direction, body.global_position.y, anchor_cb)
		else:
			effects.spawn_iai_wind_arc(body.global_position, direction)
		CombatSFX.play(self, &"attack_heavy_swing", 0.86, -1.5, 0.02)

	if elapsed >= HIT_WINDOW.x and elapsed <= HIT_WINDOW.y:
		_scan_iai_horizontal_cleave()

	if elapsed >= DURATION:
		end_cast(true)
		tree.advance(maxf(0.0, delta - held - step_time))

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	impact_hold_remaining = 0.0
	if not preserve_momentum:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
	end_cast(true, fadeout_time)

func on_hit(target: Node3D, position: Vector3) -> void:
	if not active:
		return
	var tid := target.get_instance_id()
	if sweep_hit_targets.has(tid):
		return
	sweep_hit_targets[tid] = true
	if not impact_hold_used:
		impact_hold_used = true
		impact_hold_remaining = IMPACT_HOLD
	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.76, 0.22, direction * 0.14, 1.1)
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-2.8, 0.04, 0.20)
	super.on_hit(target, position)
