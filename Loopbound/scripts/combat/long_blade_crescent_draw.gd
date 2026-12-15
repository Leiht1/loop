extends "res://scripts/combat/active_sword_skill.gd"

## 长刀 R 技能 — 拔刀月轮（无属性冷钢）：
## 定位：短收刀蓄势 + 大扇面 270° 拔刀横扫与中距月牙刀气（清场 + 爆发收尾）。
## 动画：基于原生 long_blade_katana_combo 第 3 段旋身大横扫（1.00..1.70s）重定时，全程 +Z 利刃领挥。
## 数值：单段 2.3x (57.5)，大范围近身横扫 + 前方 6.5m 刀气统一单次判定，强横向击退 + 75ms 顿帧。
## 手感：开启 allow_hit_confirm_cancel = true，命中顿帧结束后可秒接 Q 居合或闪避拉开；收尾支持 move_cancel_at。

const ACTION := "long_blade_crescent_draw"
const KATANA_COMBO := preload("res://assets/animations/long_blade/long_blade_katana_combo.tres")
const ZANBATO_FX := preload("res://scripts/combat/zanbato_skill_effects.gd")

const DURATION := 1.08
const DRAW_END := 0.24
const TRAIL_START := 0.22
const RELEASE_TIME := 0.38
const TRAIL_END := 0.70
const STEEL_TINT := Color(0.94, 0.97, 1.0)

@export_range(1.2, 4.0, 0.05) var damage_multiplier := 2.3
@export_range(0.0, 10.0, 0.1) var cooldown := 0.0
@export_range(0.0, 10.0, 0.1) var knockback := 4.8
@export_range(0.0, 1.0, 0.02) var stagger := 0.50
@export_range(0.0, 0.2, 0.005) var hitstop := 0.075

var wave_fired := false
var impact_hold_remaining := 0.0
var wave_shape := BoxShape3D.new()
var wave_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	wave_shape.size = Vector3(4.8, 2.2, 6.6)
	wave_query.shape = wave_shape
	wave_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	# 开启 allow_hit_confirm_cancel = true，命中 75ms 顿帧结束瞬间可立刻接 Q 或闪避；0.80s 开放移动软取消
	return CancelProfile.create(0.70, 0.74, 0.78, 0.80, true, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _remap_draw_src_t(dst_t: float) -> float:
	# 0.00..0.24s -> 1.00..1.20s（收刀蓄势）
	# 0.24..0.64s -> 1.20..1.58s（一闪 270° 大扇面拔刀横扫）
	# 0.64..1.08s -> 1.58..1.70s（舒展惯性收势）
	if dst_t <= 0.24:
		return lerpf(1.00, 1.20, dst_t / 0.24)
	if dst_t <= 0.64:
		return lerpf(1.20, 1.58, (dst_t - 0.24) / 0.40)
	var u := clampf((dst_t - 0.64) / maxf(DURATION - 0.64, 0.001), 0.0, 1.0)
	return lerpf(1.58, 1.70, u)

static func _build_draw_clip(src: Animation) -> Animation:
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
			var src_t := _remap_draw_src_t(dst_t)
			if t_type == Animation.TYPE_POSITION_3D:
				dst.position_track_insert_key(new_idx, dst_t, src.position_track_interpolate(t_idx, src_t))
			elif t_type == Animation.TYPE_ROTATION_3D:
				dst.rotation_track_insert_key(new_idx, dst_t, src.rotation_track_interpolate(t_idx, src_t).normalized())
			elif t_type == Animation.TYPE_SCALE_3D:
				dst.scale_track_insert_key(new_idx, dst_t, src.scale_track_interpolate(t_idx, src_t))
	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var clip := _build_draw_clip(KATANA_COMBO)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.06, 0.18), ZANBATO_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), damage_multiplier, stagger, knockback, hitstop, STEEL_TINT):
		return false
	wave_fired = false
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(false)
	CombatSFX.play(self, &"ult_moon_sheathe", 0.96, -4.5, 0.02)
	effects.spawn_charge_gather(body.global_position, 3.6, 0.24)
	return true

func _apply_wave_damage() -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	var center := body.global_position + Vector3.UP * 1.02 + direction * 2.40
	wave_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var dmg := float(weapon.damage) * damage_multiplier
	var right := direction.cross(Vector3.UP).normalized()
	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(wave_query):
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
		var push_dir := (direction * 0.78 + right * 0.62).normalized()
		t_node.receive_hit(dmg)
		if stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stagger)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(push_dir, knockback, hitstop, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.05
		effects.impact(hit_point, push_dir, right)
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

	# 拔刀斩瞬间轻快前压一步，收势后快速止步
	if elapsed >= DRAW_END and elapsed <= 0.48:
		var u := (elapsed - DRAW_END) / 0.24
		var spd := 4.4 * sin(clampf(u, 0.0, 1.0) * PI)
		body.velocity.x = direction.x * spd
		body.velocity.z = direction.z * spd
	else:
		var decay := clampf(1.0 - step_time * 12.0, 0.0, 1.0)
		body.velocity.x *= decay
		body.velocity.z *= decay
	body.velocity.y = -6.0
	body.move_and_slide()

	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.24, 2.90)

	if not wave_fired and elapsed >= RELEASE_TIME:
		wave_fired = true
		CombatSFX.play(self, &"attack_heavy_swing", 0.88, -1.0, 0.02)
		effects.spawn_slender_crescent(body.global_position, direction, 5.0,
			Vector3(1.25, 0.82, 1.20), Vector3(2.55, 1.18, 2.25), 6.2, 0.44, 3.45, 1.00, true, 2)
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.06, 0.09, 0.14), STEEL_TINT, 0.26, 2.6)
		var hit_any := _apply_wave_damage()
		if hit_any:
			CombatSFX.play(self, &"attack_hit_heavy", 0.88, -2.0, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.84 if hit_any else 0.42, 0.24, direction * 0.15, 1.25)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-3.2 if hit_any else -1.6, 0.03, 0.22)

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
