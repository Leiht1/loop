extends "res://scripts/combat/active_sword_skill.gd"

## 斩马刀 R 技能 — 断浪横扫（无属性冷钢精修版）：
## 定位：大范围清怪 + 爆发扫尾。
## 动画：基于 long_blade_combo 第 2 段水平重斩重定时，沉重蓄势（带霸体）-> 双手抡圆 360° 水平利刃横扫（+Z 刀刃领挥），
##       全程双手握持 IK 稳定贴合，收招沉稳制动。
## 特效：蓄力聚风地面气环 -> 360° 实时金属刀锋拖尾 -> 双层宽幅冷钢月牙刀罡 + 4 道飞白破风弯刃 + 贴地旋风气环与火星。
## 手感：2.3x 大范围判定 + 强横向击退 + 95ms 重顿帧；开启 allow_hit_confirm_cancel = true，命中后可秒接 F 断空霸斩或闪避。

const ACTION := "zanbato_whirl_cleave"
const COMBO_ANIM := preload("res://assets/animations/long_blade/long_blade_combo.tres")
const ZANBATO_FX := preload("res://scripts/combat/zanbato_skill_effects.gd")

const DURATION := 1.32
const CHARGE_END := 0.40
const TRAIL_START := 0.38
const SWEEP_HIT_TIME := 0.54
const SWEEP_END := 0.82
const TRAIL_END := 0.88
const STEEL_TINT := Color(0.94, 0.96, 1.0)
const WARM_STEEL := Color(0.96, 0.92, 0.82)

@export_range(1.0, 4.5, 0.05) var damage_multiplier := 2.3
@export_range(0.0, 12.0, 0.1) var cooldown := 0.0
@export_range(0.0, 10.0, 0.1) var knockback := 5.6
@export_range(0.0, 1.0, 0.02) var stagger := 0.56
@export_range(0.0, 0.25, 0.005) var hitstop := 0.095
@export_range(2.5, 6.5, 0.1) var sweep_radius := 4.6

var base_visual_yaw := 0.0
var sweep_fired := false
var impact_hold_remaining := 0.0
var sweep_shape := CylinderShape3D.new()
var sweep_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	sweep_shape.radius = sweep_radius
	sweep_shape.height = 2.4
	sweep_query.shape = sweep_shape
	sweep_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	# 蓄力至挥出段带霸体 (0.0, 0.62)；开启 allow_hit_confirm_cancel = true，命中顿帧结束可秒接 F 或闪避
	return CancelProfile.create(0.94, 0.96, 1.00, 1.04, true, Vector2(0.0, 0.62))

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _remap_whirl_src_t(dst_t: float) -> float:
	# 0.00..0.40s -> 0.72..1.06s（沉稳扎马蓄力引刀）
	# 0.40..0.82s -> 1.06..1.38s（重刀水平展开，配合 360° 旋身保持 +Z 刀刃全程领挥）
	# 0.82..1.32s -> 1.38..1.54s（沉重惯性制动收势）
	if dst_t <= 0.40:
		return lerpf(0.72, 1.06, dst_t / 0.40)
	if dst_t <= 0.82:
		return lerpf(1.06, 1.38, (dst_t - 0.40) / 0.42)
	var u := clampf((dst_t - 0.82) / maxf(DURATION - 0.82, 0.001), 0.0, 1.0)
	return lerpf(1.38, 1.54, u)

static func _build_whirl_clip(src: Animation) -> Animation:
	var dst := Animation.new()
	dst.length = DURATION
	dst.loop_mode = Animation.LOOP_NONE
	var steps := 44
	for t_idx in range(src.get_track_count()):
		var t_type := src.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, src.track_get_path(t_idx))
		dst.track_set_interpolation_type(new_idx, src.track_get_interpolation_type(t_idx))
		for s in range(steps + 1):
			var dst_t := (float(s) / float(steps)) * DURATION
			var src_t := _remap_whirl_src_t(dst_t)
			if t_type == Animation.TYPE_POSITION_3D:
				dst.position_track_insert_key(new_idx, dst_t, src.position_track_interpolate(t_idx, src_t))
			elif t_type == Animation.TYPE_ROTATION_3D:
				dst.rotation_track_insert_key(new_idx, dst_t, src.rotation_track_interpolate(t_idx, src_t).normalized())
			elif t_type == Animation.TYPE_SCALE_3D:
				dst.scale_track_insert_key(new_idx, dst_t, src.scale_track_interpolate(t_idx, src_t))
	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var clip := _build_whirl_clip(COMBO_ANIM)
	if owner_combat != null and owner_combat.has_method("apply_two_hand_grip_to_clip"):
		owner_combat.apply_two_hand_grip_to_clip(clip)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.08, 0.20), ZANBATO_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), damage_multiplier, stagger, knockback, hitstop, STEEL_TINT):
		return false
	base_visual_yaw = body.visual.rotation.y
	sweep_fired = false
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null:
		if "element_type" in effects:
			effects.element_type = element_type
		if effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
	CombatSFX.play(self, &"ult_moon_sheathe", 0.80, -4.0, 0.02)
	if (element_type == &"fire" or element_type == &"lightning" or element_type == &"ice" or element_type == &"ink") and effects != null and effects.has_method("spawn_whirl_charge_gather"):
		effects.spawn_whirl_charge_gather(body.global_position, direction, 0.40)
	else:
		effects.spawn_charge_gather(body.global_position, 4.4, 0.40)
	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
			Color(0.08, 0.09, 0.12), STEEL_TINT, 0.28, 2.3)
	return true

func _apply_whirl_damage() -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	sweep_shape.radius = sweep_radius
	var center := body.global_position + Vector3.UP * 1.05
	sweep_query.transform = Transform3D(Basis.IDENTITY, center)
	var dmg := float(weapon.damage) * damage_multiplier
	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(sweep_query):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid := target.get_instance_id()
		if seen.has(tid):
			continue
		seen[tid] = true
		targets.append(target as Node3D)
	if targets.is_empty():
		return false
	impact_hold_remaining = hitstop
	for t_node in targets:
		var outward := t_node.global_position - body.global_position
		outward.y = 0.0
		var out_dir := outward.normalized() if outward.length_squared() > 0.01 else direction
		var tangent := Vector3.UP.cross(out_dir).normalized()
		var push_dir := (out_dir * 0.68 + tangent * 0.73).normalized()
		t_node.receive_hit(dmg)
		if stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stagger)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(push_dir, knockback, hitstop, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.05
		effects.impact(hit_point, push_dir, tangent)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)
	return true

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

	# 蓄力稳扎马步，挥出段沉重抡圆 360° 并小幅踏步前压
	if elapsed >= CHARGE_END and elapsed <= SWEEP_END:
		var spin_u := clampf((elapsed - CHARGE_END) / maxf(SWEEP_END - CHARGE_END, 0.001), 0.0, 1.0)
		var ease_u := 1.0 - pow(1.0 - spin_u, 2.15)
		body.visual.rotation.y = base_visual_yaw - TAU * ease_u
		var step_speed := 1.65 * sin(spin_u * PI)
		body.velocity.x = direction.x * step_speed
		body.velocity.z = direction.z * step_speed
	else:
		if elapsed > SWEEP_END:
			body.visual.rotation.y = base_visual_yaw
		var decay := clampf(1.0 - step_time * 10.5, 0.0, 1.0)
		body.velocity.x *= decay
		body.velocity.z *= decay
	body.velocity.y = -6.0
	body.move_and_slide()

	if effects != null and effects.has_method("set_blade_trail"):
		if element_type == &"fire" or element_type == &"lightning" or element_type == &"ice" or element_type == &"ink":
			effects.set_blade_trail(false)
		else:
			effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.36, 4.5, Color(0.78, 0.70, 0.52))

	if not sweep_fired and elapsed >= SWEEP_HIT_TIME:
		sweep_fired = true
		CombatSFX.play(self, &"attack_heavy_swing", 0.68, 0.0, 0.02)
		effects.spawn_whirl_cleave_vfx(body.global_position, direction, sweep_radius)
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.08, 0.10, 0.14), WARM_STEEL, 0.28, 2.8)
		var hit_any := _apply_whirl_damage()
		if hit_any:
			CombatSFX.play(self, &"attack_hit_heavy", 0.78, -1.8, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.14 if hit_any else 0.58, 0.32, direction * 0.18, 1.95 if hit_any else 0.95)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-4.6 if hit_any else -2.2, 0.035, 0.30)

	if elapsed >= DURATION:
		if effects != null and effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
		body.visual.rotation.y = base_visual_yaw
		body.velocity = Vector3.ZERO
		end_cast(true)
		tree.advance(maxf(0.0, delta - held - step_time))

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	impact_hold_remaining = 0.0
	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(false)
	if body != null:
		body.visual.rotation.y = base_visual_yaw
		if preserve_momentum:
			body.velocity.y = 0.0
		else:
			body.velocity = Vector3.ZERO
	end_cast(true, fadeout_time)
