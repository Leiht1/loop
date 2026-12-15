extends "res://scripts/combat/active_sword_skill.gd"

## 长刀 F 终极技能 — 断空霸斩（无属性冷钢）：
## 源动画：Quaternius UAL2 Standard (CC0 1.0) NinjaJump_Start + NinjaJump_Idle_Loop + Sword_Heavy_Combo 过头重砸段拼接重定向。
## TODO: 后续若接入 Mixamo 单段凌空蓄力重斩动捕，可直接替换 long_blade_sky_breaker.tres。
## 凌空蓄力并开启全程霸体（躲避地面攻击）-> 劈出巨型无属性冷钢刀罡冲击波（二段总倍率 4.7x），
## 配强顿帧、FOV 缩放与震屏，收尾开放 move_cancel_at 与 dodge_cancel_at。

const ACTION := "long_blade_sky_breaker"
const ANIMATION := preload("res://assets/animations/long_blade/long_blade_sky_breaker.tres")
const DURATION := 2.30
const ASCENT_END := 0.46
const CLEAVE_WAVE_TIME := 1.30
const DETONATE_TIME := 1.64
const LAND_TIME := 1.72
const HOVER_HEIGHT := 2.65
const STEEL_TINT := Color(0.95, 0.96, 1.0)

@export_range(1.5, 4.0, 0.05) var wave_damage_multiplier := 2.4
@export_range(1.5, 4.0, 0.05) var detonate_damage_multiplier := 2.3
@export_range(0.0, 14.0, 0.1) var cooldown := 0.0
@export_range(0.0, 10.0, 0.1) var detonate_knockback := 6.8
@export_range(0.0, 1.0, 0.02) var stagger := 0.72

var launch_origin := Vector3.ZERO
var charge_vfx_fired := false
var wave_fired := false
var detonate_fired := false
var impact_hold_remaining := 0.0
var aoe_shape := BoxShape3D.new()
var aoe_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = true
	controls_motion = true
	freeze_locomotion_anim = true
	aoe_shape.size = Vector3(4.4, 4.2, 9.6)
	aoe_query.shape = aoe_shape
	aoe_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(1.80, 1.84, 1.88, 1.84, false, Vector2(0.0, LAND_TIME))

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = true
	var clip := ANIMATION.duplicate() as Animation
	if owner_combat != null and owner_combat.has_method("apply_two_hand_grip_to_clip"):
		owner_combat.apply_two_hand_grip_to_clip(clip)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.08, 0.22),
		preload("res://scripts/combat/long_blade_skill_effects.gd"))

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), wave_damage_multiplier, stagger, detonate_knockback, 0.10, STEEL_TINT):
		return false
	launch_origin = body.global_position
	charge_vfx_fired = false
	wave_fired = false
	detonate_fired = false
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	CombatSFX.play(self, &"dodge_qinggong", 0.80, -3.0, 0.03)
	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_fov"):
		body.camera_rig.impulse_fov(6.8, 0.35, 1.15)
	return true

func _hover_height_at(t: float) -> float:
	if t < ASCENT_END:
		var u := clampf(t / ASCENT_END, 0.0, 1.0)
		return HOVER_HEIGHT * sin(u * PI * 0.5)
	if t < CLEAVE_WAVE_TIME:
		return HOVER_HEIGHT + sin((t - ASCENT_END) * 4.0) * 0.08
	if t < LAND_TIME:
		var u := clampf((t - CLEAVE_WAVE_TIME) / (LAND_TIME - CLEAVE_WAVE_TIME), 0.0, 1.0)
		return HOVER_HEIGHT * (1.0 - u * u)
	return 0.0

func _apply_blade_wave_damage(mult: float, kb: float, hit_freeze: float) -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	var center := Vector3(launch_origin.x, launch_origin.y + 1.5, launch_origin.z) + direction * 4.5
	aoe_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var dmg := float(weapon.damage) * mult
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
			t_node.apply_hit_reaction(direction, kb, hit_freeze, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.15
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
	var step_time := next_t - prev_t
	if step_time > 0.0:
		advance_attack(step_time)

	if elapsed < LAND_TIME:
		var target_y := launch_origin.y + _hover_height_at(elapsed)
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		body.velocity.y = (target_y - body.global_position.y) / maxf(step_delta, 0.0001)
		body.move_and_slide()
	else:
		if prev_t < LAND_TIME and body.global_position.y > launch_origin.y + 0.02:
			body.global_position.y = launch_origin.y
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		body.velocity.y = -6.0
		body.move_and_slide()

	if not charge_vfx_fired and elapsed >= ASCENT_END:
		charge_vfx_fired = true
		effects.spawn_sky_breaker_charge(body.global_position)
		CombatSFX.play(self, &"ult_moon_sheathe", 0.78, -5.0, 0.02)

	# 第 1 段：凌空劈出巨型冷钢刀罡（2.4x）
	if not wave_fired and elapsed >= CLEAVE_WAVE_TIME:
		wave_fired = true
		effects.spawn_sky_breaker_wave(launch_origin, direction, false)
		CombatSFX.play(self, &"attack_heavy_swing", 0.72, 0.0, 0.02)
		var hit_any := _apply_blade_wave_damage(wave_damage_multiplier, 2.8, 0.095)
		impact_hold_remaining = 0.095 if hit_any else 0.05
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.35, 0.34, direction * 0.24 + Vector3(0.0, -0.18, 0.0), 2.4)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-5.8, 0.035, 0.32)

	# 第 2 段：刀罡延迟破空爆伤（2.3x，累计总倍率 4.7x）
	if not detonate_fired and elapsed >= DETONATE_TIME:
		detonate_fired = true
		effects.spawn_sky_breaker_wave(launch_origin, direction, true)
		CombatSFX.play(self, &"attack_heavy_swing", 0.64, 0.5, 0.02)
		var hit_any := _apply_blade_wave_damage(detonate_damage_multiplier, detonate_knockback, 0.115)
		impact_hold_remaining = 0.115 if hit_any else 0.06
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.62, 0.40, direction * 0.30 + Vector3(0.0, -0.22, 0.0), 2.8)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-6.8, 0.03, 0.38)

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
