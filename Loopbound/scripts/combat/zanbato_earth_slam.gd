extends "res://scripts/combat/active_sword_skill.gd"

## 斩马刀 E 技能 — 裂地重砸（无属性冷钢精修版）：
## 定位：霸体硬拼 + 范围震地。
## 动画：彻底替换变形的 KayKit 动作，改为基于本骨架原生 long_blade_combo 第 3 段高举过头重砸重定时，
##       腿脚完全自然不畸变，双手清晰高举斩马刀过头并沿 +Z 利刃竖直劈地，砸后沉重拔刀。
## 特效：竖直单刃冷钢月牙刀罡 + 实时过头弧形刀锋拖尾 + 7.6m 破碎裂岩弹坑 + 5.2m 前向刀痕裂隙 + 碎岩扬尘火星。
## 手感：全程霸体（hyper_armor_window = 0..DURATION），2.5x 震地冲击，出伤后开放 dodge_cancel_at 与保留惯性的 move_cancel_at。

const ACTION := "zanbato_earth_slam"
const COMBO_ANIM := preload("res://assets/animations/long_blade/long_blade_combo.tres")
const ZANBATO_FX := preload("res://scripts/combat/zanbato_skill_effects.gd")

const DURATION := 1.46
const LEAP_START := 0.10
const SLAM_TIME := 0.64
const TRAIL_START := 0.44
const TRAIL_END := 0.72
const LEAP_HEIGHT := 0.88
const LEAP_FORWARD := 1.65
const STEEL_TINT := Color(0.95, 0.97, 1.0)
const WARM_STEEL := Color(0.96, 0.91, 0.80)

@export_range(1.0, 4.5, 0.05) var damage_multiplier := 2.5
@export_range(0.0, 12.0, 0.1) var cooldown := 0.0
@export_range(0.0, 10.0, 0.1) var knockback := 5.2
@export_range(0.0, 1.0, 0.02) var stagger := 0.62
@export_range(0.0, 0.25, 0.005) var hitstop := 0.095
@export_range(2.0, 6.0, 0.1) var slam_radius := 3.8

var launch_origin := Vector3.ZERO
var takeoff_fx_fired := false
var charge_glint_fired := false
var slam_fired := false
var impact_hold_remaining := 0.0
var slam_shape := CylinderShape3D.new()
var slam_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	slam_shape.radius = slam_radius
	slam_shape.height = 2.6
	slam_query.shape = slam_shape
	slam_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	# 全程霸体 hyper_armor_window = (0.0, DURATION)；出伤后 0.80s 开放闪避取消，0.98s 开放移动软取消
	return CancelProfile.create(0.80, 0.88, 0.94, 0.98, false, Vector2(0.0, DURATION))

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _remap_slam_src_t(dst_t: float) -> float:
	# 将 0.00..1.46s 精准锚定到 long_blade_combo 第 3 段过头重砸（1.56..3.22s）：
	# 0.00..0.48s -> 1.56..1.90s（屈膝蓄力跃起，双手将斩马刀高举至头顶最高点 2.69m）
	# 0.48..0.64s -> 1.90..2.04s（泰山压顶竖直劈落，+Z 刀刃垂直斩地）
	# 0.64..0.86s -> 2.04..2.58s（重刃深深嵌入裂石地面停顿）
	# 0.86..1.46s -> 2.58..3.22s（发力将重刀拔出地面收势）
	if dst_t <= 0.48:
		return lerpf(1.56, 1.90, dst_t / 0.48)
	if dst_t <= 0.64:
		var u := (dst_t - 0.48) / 0.16
		# 下砸段略带重力加速度感
		return lerpf(1.90, 2.04, u * u * 0.45 + u * 0.55)
	if dst_t <= 0.86:
		return lerpf(2.04, 2.58, (dst_t - 0.64) / 0.22)
	var u := clampf((dst_t - 0.86) / maxf(DURATION - 0.86, 0.001), 0.0, 1.0)
	return lerpf(2.58, 3.22, u)

static func _build_earth_slam_clip(src: Animation) -> Animation:
	var dst := Animation.new()
	dst.length = DURATION
	dst.loop_mode = Animation.LOOP_NONE
	var steps := 48
	for t_idx in range(src.get_track_count()):
		var t_type := src.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, src.track_get_path(t_idx))
		dst.track_set_interpolation_type(new_idx, src.track_get_interpolation_type(t_idx))
		for s in range(steps + 1):
			var dst_t := (float(s) / float(steps)) * DURATION
			var src_t := _remap_slam_src_t(dst_t)
			if t_type == Animation.TYPE_POSITION_3D:
				dst.position_track_insert_key(new_idx, dst_t, src.position_track_interpolate(t_idx, src_t))
			elif t_type == Animation.TYPE_ROTATION_3D:
				dst.rotation_track_insert_key(new_idx, dst_t, src.rotation_track_interpolate(t_idx, src_t).normalized())
			elif t_type == Animation.TYPE_SCALE_3D:
				dst.scale_track_insert_key(new_idx, dst_t, src.scale_track_interpolate(t_idx, src_t))
	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var clip := _build_earth_slam_clip(COMBO_ANIM)
	if owner_combat != null and owner_combat.has_method("apply_two_hand_grip_to_clip"):
		owner_combat.apply_two_hand_grip_to_clip(clip)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.08, 0.20), ZANBATO_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), damage_multiplier, stagger, knockback, hitstop, STEEL_TINT):
		return false
	launch_origin = body.global_position
	takeoff_fx_fired = false
	charge_glint_fired = false
	slam_fired = false
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null:
		if "element_type" in effects:
			effects.element_type = element_type
		if effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
	CombatSFX.play(self, &"dodge_qinggong", 0.72, -3.8, 0.02)
	return true

func _leap_height_at(t: float) -> float:
	if t <= LEAP_START or t >= SLAM_TIME:
		return 0.0
	var u := (t - LEAP_START) / maxf(SLAM_TIME - LEAP_START, 0.001)
	# 慢起势蓄力滞空，末端高速砸落
	var arch := sin(pow(u, 0.85) * PI)
	return LEAP_HEIGHT * arch

func _apply_slam_damage() -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	slam_shape.radius = slam_radius
	var impact_center := body.global_position + direction * 1.55 + Vector3.UP * 0.95
	slam_query.transform = Transform3D(Basis.IDENTITY, impact_center)
	var dmg := float(weapon.damage) * damage_multiplier
	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(slam_query):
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
		var push_dir := outward.normalized() if outward.length_squared() > 0.01 else direction
		t_node.receive_hit(dmg)
		if stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stagger)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(push_dir, knockback, hitstop, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.0
		effects.impact(hit_point, push_dir, Vector3.DOWN)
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

	if not takeoff_fx_fired and elapsed >= LEAP_START:
		takeoff_fx_fired = true
		effects.spawn_step_dust(body.global_position, direction, false)
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.08, 0.09, 0.12), STEEL_TINT, 0.26, 2.4)

	# 跃起蓄力最高点前闪出明显金色/白金星芒提示
	if not charge_glint_fired and elapsed >= 0.26:
		charge_glint_fired = true
		if effects != null and effects.has_method("spawn_leap_charge_glint"):
			effects.spawn_leap_charge_glint(body.global_position, direction)

	if elapsed < SLAM_TIME and step_time > 0.0:
		var leap_dur := maxf(SLAM_TIME - LEAP_START, 0.001)
		var fwd_speed := (LEAP_FORWARD / leap_dur) if elapsed >= LEAP_START else 0.0
		var target_y := launch_origin.y + _leap_height_at(elapsed)
		body.velocity.x = direction.x * fwd_speed
		body.velocity.z = direction.z * fwd_speed
		body.velocity.y = (target_y - body.global_position.y) / step_time
		body.move_and_slide()
	else:
		if prev_t < SLAM_TIME and body.global_position.y > launch_origin.y + 0.02:
			body.global_position.y = launch_origin.y
		var decay := clampf(1.0 - step_time * 9.5, 0.0, 1.0)
		body.velocity.x *= decay
		body.velocity.z *= decay
		body.velocity.y = -6.0
		body.move_and_slide()

	if effects != null and effects.has_method("set_blade_trail"):
		if element_type == &"ice" or element_type == &"ink":
			effects.set_blade_trail(false)
		elif element_type == &"fire" or element_type == &"lightning":
			# 避开头顶停顿折返段（0.44..0.50s），仅在竖直下劈段出元素拖尾，砸地瞬间由竖直元素弧浪接管
			effects.set_blade_trail(elapsed >= 0.51 and elapsed < SLAM_TIME, 0.22, 3.8, Color(-1, -1, -1))
		else:
			effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.34, 4.4, Color(0.78, 0.70, 0.52))

	if not slam_fired and elapsed >= SLAM_TIME:
		slam_fired = true
		CombatSFX.play(self, &"attack_heavy_swing", 0.66, -0.4, 0.02)
		CombatSFX.play(self, &"attack_hit_heavy", 0.70, -2.0, 0.02)
		effects.spawn_earth_slam_vfx(body.global_position, direction, slam_radius)
		var hit_any := _apply_slam_damage()
		if not hit_any:
			impact_hold_remaining = 0.045
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.28 if hit_any else 0.92, 0.36,
					direction * 0.20 + Vector3(0.0, -0.24, 0.0), 2.1 if hit_any else 1.35)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-5.0 if hit_any else -3.0, 0.03, 0.32)

	if elapsed >= DURATION:
		if effects != null and effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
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
		if preserve_momentum:
			body.velocity.y = 0.0
		else:
			body.velocity = Vector3.ZERO
		if not body.is_on_floor() and body.global_position.y > launch_origin.y + 0.05:
			body.global_position.y = launch_origin.y
	end_cast(true, fadeout_time)
