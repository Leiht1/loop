extends "res://scripts/combat/active_sword_skill.gd"

## 斩马刀 Q 技能 — 霸王突冲（无属性冷钢精修版）：
## 定位：沉稳重步前冲起手 + 单刃大弧形破防重斩。
## 动画：拼接本骨架原生 Library_Run（沉稳前冲两步）+ long_blade_combo 第 2 段重型大横撩（+Z 利刃朝前切割），
##       全程施加双手握持 IK，杜绝灵动轻功感、变形与拍刀面/刀背挥斩。
## 特效：踏步扬尘与拖刀火星 -> 实时金属刀锋拖尾 -> 单刃巨型冷钢月牙弧形刀罡（零 X 交叉贴图）。
## 手感：前冲两步推进 4.5m -> 2.0x 重斩 + 强击退 + 85ms 顿帧；
##       开启 allow_hit_confirm_cancel = true，收尾支持 move_cancel_at 移动软取消。

const ACTION := "zanbato_charge_cleave"
const RUN_ANIM := preload("res://assets/animations/Library_Run.tres")
const COMBO_ANIM := preload("res://assets/animations/long_blade/long_blade_combo.tres")
const ZANBATO_FX := preload("res://scripts/combat/zanbato_skill_effects.gd")

const DURATION := 1.42
const CHARGE_START := 0.04
const CHARGE_END := 0.62
const STEP1_TIME := 0.16
const STEP2_TIME := 0.44
const TRAIL_START := 0.66
const CLEAVE_TIME := 0.86
const TRAIL_END := 1.04
const CHARGE_DISTANCE := 4.5
const STEEL_TINT := Color(0.94, 0.96, 1.0)

const LOWER_BODY_BONES := {
	"Hip": true,
	"L_Thigh": true, "L_Calf": true, "L_Foot": true, "L_ToeBase": true,
	"R_Thigh": true, "R_Calf": true, "R_Foot": true, "R_ToeBase": true,
}

@export_range(1.0, 4.0, 0.05) var damage_multiplier := 2.0
@export_range(0.0, 10.0, 0.1) var cooldown := 0.0
@export_range(0.0, 10.0, 0.1) var knockback := 4.8
@export_range(0.0, 1.0, 0.02) var stagger := 0.48
@export_range(0.0, 0.25, 0.005) var hitstop := 0.085

var charge_origin := Vector3.ZERO
var step1_fx_fired := false
var step2_fx_fired := false
var cleave_fired := false
var drag_spark_timer := 0.0
var impact_hold_remaining := 0.0
var cleave_shape := BoxShape3D.new()
var cleave_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	cleave_shape.size = Vector3(3.6, 2.4, 3.8)
	cleave_query.shape = cleave_shape
	cleave_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	# 命中解锁 allow_hit_confirm_cancel = true；未命中时 1.08s 开放取消，1.20s 开放 WASD 移动软取消
	return CancelProfile.create(1.08, 1.12, 1.16, 1.20, true, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _remap_cleave_src_t(dst_t: float) -> float:
	# 将 0.60..1.42s 映射至 long_blade_combo 第 2 段重斩（0.84..1.54s）：
	# 沉重蓄势(0.60..0.76) -> 蓄力爆发大弧横撩(0.76..0.98) -> 沉稳惯性收刀(0.98..1.42)
	if dst_t <= 0.60:
		return 0.84
	if dst_t <= 0.76:
		var u := (dst_t - 0.60) / 0.16
		return lerpf(0.84, 1.06, u)
	if dst_t <= 0.98:
		var u := (dst_t - 0.76) / 0.22
		return lerpf(1.06, 1.34, u)
	var u := clampf((dst_t - 0.98) / maxf(DURATION - 0.98, 0.001), 0.0, 1.0)
	return lerpf(1.34, 1.54, u)

static func _build_charge_cleave_clip(run_src: Animation, combo_src: Animation) -> Animation:
	var dst := Animation.new()
	dst.length = DURATION
	dst.loop_mode = Animation.LOOP_NONE
	var run_tracks := {}
	for i in range(run_src.get_track_count()):
		var key := "%d|%s" % [run_src.track_get_type(i), String(run_src.track_get_path(i))]
		run_tracks[key] = i
	var run_len := maxf(run_src.length, 0.001)
	var sample_count := 48

	for c_idx in range(combo_src.get_track_count()):
		var t_type := combo_src.track_get_type(c_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var path := combo_src.track_get_path(c_idx)
		var bone := String(path).get_slice(":", 1)
		var r_key := "%d|%s" % [t_type, String(path)]
		var r_idx: int = int(run_tracks.get(r_key, -1))
		var is_lower := LOWER_BODY_BONES.has(bone)
		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, path)
		dst.track_set_interpolation_type(new_idx, combo_src.track_get_interpolation_type(c_idx))

		for s in range(sample_count + 1):
			var dst_t := (float(s) / float(sample_count)) * DURATION
			var combo_t := _remap_cleave_src_t(dst_t)
			# 两步前冲阶段（0.00..0.56s）采样完整 1 个奔跑循环（左右脚恰好各迈 1 步），0.54..0.68s 平滑过渡至重斩
			var blend_to_combo := smoothstep(0.54, 0.68, dst_t)
			var run_u := clampf(dst_t / 0.62, 0.0, 1.0)
			var run_t := fposmod(run_u * run_len, run_len)

			if t_type == Animation.TYPE_POSITION_3D:
				var c_val: Vector3 = combo_src.position_track_interpolate(c_idx, combo_t)
				var val := c_val
				if r_idx >= 0 and blend_to_combo < 1.0:
					var r_val: Vector3 = run_src.position_track_interpolate(r_idx, run_t)
					# 重装冲锋重心略微下沉
					r_val.y -= 0.04
					val = r_val.lerp(c_val, blend_to_combo)
				dst.position_track_insert_key(new_idx, dst_t, val)
			elif t_type == Animation.TYPE_ROTATION_3D:
				var c_rot: Quaternion = combo_src.rotation_track_interpolate(c_idx, combo_t).normalized()
				var val := c_rot
				if r_idx >= 0 and blend_to_combo < 1.0:
					var r_rot: Quaternion = run_src.rotation_track_interpolate(r_idx, run_t).normalized()
					if is_lower:
						val = r_rot.slerp(c_rot, blend_to_combo).normalized()
					else:
						# 上半身在两步前冲时以重刀侧后低伏蓄势姿态为主，仅保留 18% 奔跑晃动增强沉重惯性感
						var carry_rot: Quaternion = combo_src.rotation_track_interpolate(c_idx, 0.84).normalized()
						var stride_upper := carry_rot.slerp(r_rot, 0.18).normalized()
						val = stride_upper.slerp(c_rot, blend_to_combo).normalized()
				dst.rotation_track_insert_key(new_idx, dst_t, val)
			elif t_type == Animation.TYPE_SCALE_3D:
				var c_scl: Vector3 = combo_src.scale_track_interpolate(c_idx, combo_t)
				dst.scale_track_insert_key(new_idx, dst_t, c_scl)
	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var clip := _build_charge_cleave_clip(RUN_ANIM, COMBO_ANIM)
	if owner_combat != null and owner_combat.has_method("apply_two_hand_grip_to_clip"):
		owner_combat.apply_two_hand_grip_to_clip(clip)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.08, 0.18), ZANBATO_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), damage_multiplier, stagger, knockback, hitstop, STEEL_TINT):
		return false
	charge_origin = body.global_position
	step1_fx_fired = false
	step2_fx_fired = false
	cleave_fired = false
	drag_spark_timer = 0.0
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null:
		if "element_type" in effects:
			effects.element_type = element_type
		if effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
	CombatSFX.play(self, &"attack_heavy_swing", 0.72, -6.5, 0.03)
	return true

func _charge_progress(t: float) -> float:
	if t <= CHARGE_START:
		return 0.0
	if t >= CHARGE_END:
		return 1.0
	var u := (t - CHARGE_START) / maxf(CHARGE_END - CHARGE_START, 0.001)
	# 两步重踏节拍曲线：每步蹬地发力、迈步略蓄势，总位移精准落在 4.5m
	var base := u * u * (3.0 - 2.0 * u)
	var stride_pulse := -0.025 * sin(u * TAU * 2.0)
	return clampf(base + stride_pulse, 0.0, 1.0)

func _apply_cleave_hit() -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	var center := body.global_position + Vector3.UP * 1.05 + direction * 1.55
	cleave_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var dmg := float(weapon.damage) * damage_multiplier
	var right := direction.cross(Vector3.UP).normalized()
	var sweep := (right + Vector3.UP * 0.22).normalized()
	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(cleave_query):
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
		t_node.receive_hit(dmg)
		if stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stagger)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, knockback, hitstop, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.05
		effects.impact(hit_point, direction, sweep)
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

	# 沉重两步前冲位移（0.04s ~ 0.62s 精准覆盖 4.5m），挥刀阶段踏步止势
	if prev_t < CHARGE_END and step_time > 0.0:
		var d0 := CHARGE_DISTANCE * _charge_progress(prev_t)
		var d1 := CHARGE_DISTANCE * _charge_progress(minf(elapsed, CHARGE_END))
		var planar_speed := (d1 - d0) / step_time
		body.velocity.x = direction.x * planar_speed
		body.velocity.z = direction.z * planar_speed
		body.velocity.y = -6.0
		body.move_and_slide()
	else:
		var decay := clampf(1.0 - step_time * 10.5, 0.0, 1.0)
		body.velocity.x *= decay
		body.velocity.z *= decay
		body.velocity.y = -6.0
		body.move_and_slide()

	# 低伏前冲阶段：刀尖拖地连续擦出火星与贴地气浪
	if elapsed >= CHARGE_START + 0.03 and elapsed <= CHARGE_END:
		drag_spark_timer -= step_time
		if drag_spark_timer <= 0.0:
			drag_spark_timer = 0.085
			if effects != null and effects.has_method("spawn_drag_spark_tick"):
				effects.spawn_drag_spark_tick(body.global_position, direction)

	if not step1_fx_fired and elapsed >= STEP1_TIME:
		step1_fx_fired = true
		if element_type == &"fire" or element_type == &"lightning" or element_type == &"ice" or element_type == &"ink":
			if effects != null and effects.has_method("spawn_drag_spark_tick"):
				effects.spawn_drag_spark_tick(body.global_position, direction)
		else:
			effects.spawn_step_dust(body.global_position, direction, true)
		CombatSFX.play(self, &"attack_hit_heavy", 0.62, -9.0, 0.03)

	if not step2_fx_fired and elapsed >= STEP2_TIME:
		step2_fx_fired = true
		if element_type == &"fire" or element_type == &"lightning" or element_type == &"ice" or element_type == &"ink":
			if effects != null and effects.has_method("spawn_drag_spark_tick"):
				effects.spawn_drag_spark_tick(body.global_position, direction)
		else:
			effects.spawn_step_dust(body.global_position, direction, true)
		CombatSFX.play(self, &"attack_hit_heavy", 0.58, -7.5, 0.03)
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.08, 0.09, 0.12), STEEL_TINT, 0.24, 2.2)

	if effects != null and effects.has_method("set_blade_trail"):
		if element_type == &"fire" or element_type == &"lightning" or element_type == &"ice" or element_type == &"ink":
			effects.set_blade_trail(false)
		else:
			effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.30, 4.2)

	if not cleave_fired and elapsed >= CLEAVE_TIME:
		cleave_fired = true
		CombatSFX.play(self, &"attack_heavy_swing", 0.78, -0.8, 0.02)
		effects.spawn_charge_crescent_arc(body.global_position, direction)
		var hit_any := _apply_cleave_hit()
		if hit_any:
			CombatSFX.play(self, &"attack_hit_heavy", 0.82, -2.0, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.92 if hit_any else 0.46, 0.26, direction * 0.18, 1.45 if hit_any else 0.70)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-3.8 if hit_any else -2.0, 0.035, 0.26)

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
