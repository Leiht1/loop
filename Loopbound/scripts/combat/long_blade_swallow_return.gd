extends "res://scripts/combat/active_sword_skill.gd"

## 长刀 E 技能 — 燕返二连（无属性冷钢）：
## 定位：中距大弧度二段连斩（上挑 + 回身下劈），延续长刀飘逸灵动与早段取消手感。
## 动画：拼接原生 long_blade_katana_combo 第 2 段（反手上挑）+ 第 4 段（居合回斩下劈），全程 +Z 利刃领挥。
## 数值：第 1 击 1.0x (25.0) + 第 2 击 1.4x (35.0) = 总倍率 2.4x (60.0)，对齐斩马刀小技能强度。
## 特效：两道依次掠过的修长冷钢弧月 + 实时刀锋拖尾 + 轻盈贴地风环。

const ACTION := "long_blade_swallow_return"
const KATANA_COMBO := preload("res://assets/animations/long_blade/long_blade_katana_combo.tres")
const ZANBATO_FX := preload("res://scripts/combat/zanbato_skill_effects.gd")

const DURATION := 1.04
const HIT1_TIME := 0.26
const HIT2_TIME := 0.58
const TRAIL_START := 0.14
const TRAIL_END := 0.76
const STEEL_TINT := Color(0.92, 0.96, 1.0)

@export_range(0.5, 2.5, 0.05) var hit1_multiplier := 1.0
@export_range(0.8, 3.0, 0.05) var hit2_multiplier := 1.4
@export_range(0.0, 8.0, 0.1) var cooldown := 0.0
@export_range(0.0, 8.0, 0.1) var hit2_knockback := 3.8
@export_range(0.0, 1.0, 0.02) var stagger := 0.46
@export_range(0.0, 0.2, 0.005) var hit2_hitstop := 0.070

var hit1_fired := false
var hit2_fired := false
var impact_hold_remaining := 0.0
var slash_shape := BoxShape3D.new()
var slash_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	slash_shape.size = Vector3(3.4, 2.4, 3.6)
	slash_query.shape = slash_shape
	slash_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	# 第 2 击出伤后极早开放取消，开启 allow_hit_confirm_cancel = true，收尾支持 move_cancel_at
	return CancelProfile.create(0.70, 0.72, 0.76, 0.78, true, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _build_swallow_clip(src: Animation) -> Animation:
	var dst := Animation.new()
	dst.length = DURATION
	dst.loop_mode = Animation.LOOP_NONE
	var steps := 36
	for t_idx in range(src.get_track_count()):
		var t_type := src.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, src.track_get_path(t_idx))
		dst.track_set_interpolation_type(new_idx, src.track_get_interpolation_type(t_idx))
		for s in range(steps + 1):
			var dst_t := (float(s) / float(steps)) * DURATION
			# 0.00..0.44s -> Stage 1 上挑 (0.50..0.96s)；0.44..1.04s -> Stage 3 居合下劈 (1.84..2.58s)
			var blend := smoothstep(0.38, 0.48, dst_t)
			var t_a := lerpf(0.50, 0.96, clampf(dst_t / 0.46, 0.0, 1.0))
			var t_b := lerpf(1.84, 2.58, clampf((dst_t - 0.40) / 0.64, 0.0, 1.0))
			if t_type == Animation.TYPE_POSITION_3D:
				var va: Vector3 = src.position_track_interpolate(t_idx, t_a)
				var vb: Vector3 = src.position_track_interpolate(t_idx, t_b)
				dst.position_track_insert_key(new_idx, dst_t, va.lerp(vb, blend))
			elif t_type == Animation.TYPE_ROTATION_3D:
				var qa: Quaternion = src.rotation_track_interpolate(t_idx, t_a).normalized()
				var qb: Quaternion = src.rotation_track_interpolate(t_idx, t_b).normalized()
				dst.rotation_track_insert_key(new_idx, dst_t, qa.slerp(qb, blend).normalized())
			elif t_type == Animation.TYPE_SCALE_3D:
				var sa: Vector3 = src.scale_track_interpolate(t_idx, t_a)
				var sb: Vector3 = src.scale_track_interpolate(t_idx, t_b)
				dst.scale_track_insert_key(new_idx, dst_t, sa.lerp(sb, blend))
	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var clip := _build_swallow_clip(KATANA_COMBO)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.06, 0.16), ZANBATO_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), hit1_multiplier, stagger, hit2_knockback, hit2_hitstop, STEEL_TINT):
		return false
	hit1_fired = false
	hit2_fired = false
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(false)
	CombatSFX.play(self, &"attack_light_swing", 1.04, -3.2, 0.02)
	return true

func _apply_slash_hit(mult: float, kb: float, freeze: float, sweep_vec: Vector3, unlock_confirm: bool) -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	var center := body.global_position + Vector3.UP * 1.05 + direction * 1.50
	slash_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var dmg := float(weapon.damage) * mult
	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(slash_query):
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
	impact_hold_remaining = freeze
	for t_node in targets:
		t_node.receive_hit(dmg)
		if stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stagger * (0.6 if not unlock_confirm else 1.0))
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, kb, freeze, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.05
		effects.impact(hit_point, direction, sweep_vec)
		report_skill_hit(t_node, dmg)
		if unlock_confirm:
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

	# 两段飘逸踏步前压（第 1 刀前踏 ~0.85m，第 2 刀顺势回身前踏 ~1.15m）
	var lunge_spd := 0.0
	if elapsed >= 0.06 and elapsed <= 0.28:
		lunge_spd = 4.6 * sin(clampf((elapsed - 0.06) / 0.22, 0.0, 1.0) * PI)
	elif elapsed >= 0.42 and elapsed <= 0.62:
		lunge_spd = 5.4 * sin(clampf((elapsed - 0.42) / 0.20, 0.0, 1.0) * PI)
	if lunge_spd > 0.01:
		body.velocity.x = direction.x * lunge_spd
		body.velocity.z = direction.z * lunge_spd
	else:
		var decay := clampf(1.0 - step_time * 12.0, 0.0, 1.0)
		body.velocity.x *= decay
		body.velocity.z *= decay
	body.velocity.y = -6.0
	body.move_and_slide()

	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.20, 2.75)

	if not hit1_fired and elapsed >= HIT1_TIME:
		hit1_fired = true
		var right := direction.cross(Vector3.UP).normalized()
		effects.spawn_slender_crescent(body.global_position, direction, -34.0,
			Vector3(0.85, 0.65, 0.85), Vector3(1.55, 0.92, 1.50), 2.8, 0.30, 2.8, 1.05, false, 0)
		var h1 := _apply_slash_hit(hit1_multiplier, 1.3, 0.040, (-right + Vector3.UP * 0.65).normalized(), false)
		if h1:
			CombatSFX.play(self, &"attack_hit_light", 1.02, -3.5, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.38 if h1 else 0.20, 0.14, direction * 0.08, 0.55)

	if not hit2_fired and elapsed >= HIT2_TIME:
		hit2_fired = true
		var right := direction.cross(Vector3.UP).normalized()
		CombatSFX.play(self, &"attack_heavy_swing", 0.96, -1.6, 0.02)
		effects.spawn_slender_crescent(body.global_position, direction, 26.0,
			Vector3(1.05, 0.76, 1.00), Vector3(1.95, 1.12, 1.85), 4.0, 0.36, 3.25, 1.02, true, 1)
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.06, 0.09, 0.13), STEEL_TINT, 0.22, 2.4)
		var h2 := _apply_slash_hit(hit2_multiplier, hit2_knockback, hit2_hitstop, (right - Vector3.UP * 0.55).normalized(), true)
		if h2:
			CombatSFX.play(self, &"attack_hit_heavy", 0.94, -2.5, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.72 if h2 else 0.36, 0.22, direction * 0.14, 1.10)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-2.8 if h2 else -1.4, 0.03, 0.20)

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
	end_cast(true, fadeout_time)
