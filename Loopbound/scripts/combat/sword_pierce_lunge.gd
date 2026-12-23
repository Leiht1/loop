extends "res://scripts/combat/active_sword_skill.gd"

## 青冥直剑 Q 技能 — 疾影连刺（无属性冷钢，对标参考视频 `长剑q.mp4`）：
## - 机制：短距离前冲贴身（3.2m）-> 紧接着朝前方窄扇形瞬间刺出 6 道极速连刺
##   （前 5 刺每刺 0.28x = 7.0 且几乎不击退 0.12，防打飞断连；第 6 刺终结重刺 0.90x = 22.5，总倍率 2.30x = 57.5）。
## - 手感：连刺期间按住方向键可平滑微调刺击朝向；第 3 刺之后（0.42s 起）随时可闪避或衔接其他技能取消；收尾支持 move_cancel_at。
## - 动作防扭曲：仅用 1 套干净的“前冲贴身 -> 弓步平刺定姿 -> 利落收剑”基础动作，其余高频连刺由银色穿刺剑光 + 残影驱动，动作绝对稳。

const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")

const ACTION := "sword_pierce_lunge"
const RUN_ANIM := preload("res://assets/animations/Library_Run.tres")
const THRUST_ANIM := preload("res://assets/animations/EnergyThrust.tres")
const PIERCE_FX := preload("res://scripts/combat/sword_pierce_lunge_effects.gd")

const DURATION := 1.52
const DASH_START := 0.02
const DASH_END := 0.26
const DASH_DISTANCE := 3.2
const FLURRY_START := 0.26
const FLURRY_END := 1.10
const TRAIL_START := 0.14
const TRAIL_END := 1.20

# 9 道高频连刺时刻（前 8 刺每 90ms 一刺，短暂蓄势 130ms 后第 9 刺 1.04s 终结重刺爆裂）
const THRUST_TIMES := [0.28, 0.37, 0.46, 0.55, 0.64, 0.73, 0.82, 0.91, 1.04]
# 窄扇形偏航角（度）与俯仰角（度），最后第 9 刺正中贯穿
const THRUST_YAW_DEG := [-12.0, 11.0, -7.0, 13.0, -10.0, 8.0, -13.0, 9.0, 0.0]
const THRUST_PITCH_DEG := [4.0, -3.0, 5.5, -4.0, 2.5, -2.0, 4.5, -3.5, 0.0]
const THRUST_LAT_OFF := [-0.14, 0.14, -0.07, 0.16, -0.11, 0.09, -0.15, 0.11, 0.0]
const STEER_TURN_RATE_RAD := deg_to_rad(135.0)
const STEEL_TINT := Color(0.96, 0.98, 1.0)

@export_range(0.10, 0.8, 0.02) var rapid_hit_multiplier := 0.18
@export_range(0.5, 2.0, 0.05) var finisher_hit_multiplier := 0.92
@export_range(0.0, 8.0, 0.1) var cooldown := 0.0
@export_range(0.0, 0.5, 0.02) var rapid_knockback := 0.10
@export_range(0.5, 6.0, 0.1) var finisher_knockback := 2.2
@export_range(0.0, 0.2, 0.005) var finisher_hitstop := 0.065

var next_thrust_idx := 0
var dash_spark_fired := false
var dash_afterimage_mid_fired := false
var impact_hold_remaining := 0.0
var fan_shape := BoxShape3D.new()
var fan_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	# 窄扇形穿刺判定盒（宽 2.2m，深 3.8m）
	fan_shape.size = Vector3(2.2, 2.2, 3.8)
	fan_query.shape = fan_shape
	fan_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	# 第 3 刺（0.46s）结束后立即开放闪避与技能取消（0.48s），收尾 1.22s 开放移动软取消
	return CancelProfile.create(0.48, 0.48, 1.18, 1.22, false, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _build_clean_lunge_clip(run_src: Animation, thrust_src: Animation, idle_src: Animation, skel: Skeleton3D) -> Animation:
	# 动作防扭曲构建：
	# 0.00..0.24s：干净前冲步（Library_Run 前半步），右剑低拖身侧
	# 0.24..0.66s：稳固弓步平刺定姿（取 EnergyThrust t=0.50 弓步，右臂+直剑精准水平指向正前方 -Z，仅带极轻微前刺脉冲）
	# 0.66..1.06s：利落收剑回正（经 EnergyThrust t=0.80..0.90 竖剑收招平滑过渡至 idle）
	var dst := Animation.new()
	dst.length = DURATION
	dst.loop_mode = Animation.LOOP_NONE
	var run_tracks := {}
	for i in range(run_src.get_track_count()):
		run_tracks["%d|%s" % [run_src.track_get_type(i), String(run_src.track_get_path(i))]] = i
	var idle_tracks := {}
	if idle_src != null:
		for i in range(idle_src.get_track_count()):
			idle_tracks["%d|%s" % [idle_src.track_get_type(i), String(idle_src.track_get_path(i))]] = i
	var run_len := maxf(run_src.length, 0.001)
	var steps := 60

	for t_idx in range(thrust_src.get_track_count()):
		var t_type := thrust_src.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var path := thrust_src.track_get_path(t_idx)
		var key := "%d|%s" % [t_type, String(path)]
		var r_idx: int = int(run_tracks.get(key, -1))
		var i_idx: int = int(idle_tracks.get(key, -1))
		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, path)
		dst.track_set_interpolation_type(new_idx, thrust_src.track_get_interpolation_type(t_idx))

		if t_type == Animation.TYPE_ROTATION_3D and String(path).get_slice(":", 1) == "Hip":
			# 校正 EnergyThrust 弓步段 Hip 偏右约 16°，使人物持剑定姿正对前方 -Z
			var hip_yaw_fix := Quaternion(Vector3.UP, deg_to_rad(16.0))
			for s in range(steps + 1):
				var dst_t := (float(s) / float(steps)) * DURATION
				var lunge_q: Quaternion = (hip_yaw_fix * thrust_src.rotation_track_interpolate(t_idx, 0.50).normalized()).normalized()
				var val := lunge_q
				if dst_t < 0.26:
					var b := smoothstep(0.15, 0.26, dst_t)
					var rq: Quaternion = run_src.rotation_track_interpolate(r_idx, fposmod(dst_t * 1.1, run_len)).normalized() if r_idx >= 0 else lunge_q
					val = rq.slerp(lunge_q, b).normalized()
				elif dst_t > 1.08:
					var rec_u := clampf((dst_t - 1.08) / (DURATION - 1.08), 0.0, 1.0)
					var rec_t := lerpf(0.78, 0.90, minf(rec_u * 1.25, 1.0))
					var rec_q: Quaternion = (Quaternion.IDENTITY.slerp(hip_yaw_fix, 1.0 - smoothstep(0.0, 0.55, rec_u)) * thrust_src.rotation_track_interpolate(t_idx, rec_t).normalized()).normalized()
					var idle_q: Quaternion = idle_src.rotation_track_interpolate(i_idx, 0.0).normalized() if i_idx >= 0 else rec_q
					val = lunge_q.slerp(rec_q, smoothstep(0.0, 0.38, rec_u)).slerp(idle_q, smoothstep(0.62, 1.0, rec_u)).normalized()
				dst.rotation_track_insert_key(new_idx, dst_t, val)
			continue

		for s in range(steps + 1):
			var dst_t := (float(s) / float(steps)) * DURATION
			if t_type == Animation.TYPE_POSITION_3D:
				var lunge_p: Vector3 = thrust_src.position_track_interpolate(t_idx, 0.50)
				var val := lunge_p
				if dst_t < 0.26:
					var b := smoothstep(0.15, 0.26, dst_t)
					var rp: Vector3 = run_src.position_track_interpolate(r_idx, fposmod(dst_t * 1.1, run_len)) if r_idx >= 0 else lunge_p
					val = rp.lerp(lunge_p, b)
				elif dst_t > 1.08:
					var rec_u := clampf((dst_t - 1.08) / (DURATION - 1.08), 0.0, 1.0)
					var rec_t := lerpf(0.78, 0.90, minf(rec_u * 1.25, 1.0))
					var rec_p: Vector3 = thrust_src.position_track_interpolate(t_idx, rec_t)
					var idle_p: Vector3 = idle_src.position_track_interpolate(i_idx, 0.0) if i_idx >= 0 else rec_p
					val = lunge_p.lerp(rec_p, smoothstep(0.0, 0.35, rec_u)).lerp(idle_p, smoothstep(0.65, 1.0, rec_u))
				dst.position_track_insert_key(new_idx, dst_t, val)
			elif t_type == Animation.TYPE_ROTATION_3D:
				var lunge_q: Quaternion = thrust_src.rotation_track_interpolate(t_idx, 0.50).normalized()
				var val := lunge_q
				if dst_t < 0.26:
					var b := smoothstep(0.15, 0.26, dst_t)
					var rq: Quaternion = run_src.rotation_track_interpolate(r_idx, fposmod(dst_t * 1.1, run_len)).normalized() if r_idx >= 0 else lunge_q
					val = rq.slerp(lunge_q, b).normalized()
				elif dst_t > 1.08:
					var rec_u := clampf((dst_t - 1.08) / (DURATION - 1.08), 0.0, 1.0)
					var rec_t := lerpf(0.78, 0.90, minf(rec_u * 1.25, 1.0))
					var rec_q: Quaternion = thrust_src.rotation_track_interpolate(t_idx, rec_t).normalized()
					var idle_q: Quaternion = idle_src.rotation_track_interpolate(i_idx, 0.0).normalized() if i_idx >= 0 else rec_q
					val = lunge_q.slerp(rec_q, smoothstep(0.0, 0.38, rec_u)).slerp(idle_q, smoothstep(0.62, 1.0, rec_u)).normalized()
				dst.rotation_track_insert_key(new_idx, dst_t, val)
			elif t_type == Animation.TYPE_SCALE_3D:
				dst.scale_track_insert_key(new_idx, dst_t, thrust_src.scale_track_interpolate(t_idx, 0.50))

	# 精准校正右臂与持剑手腕：前冲段低拖剑身侧，连刺定姿段（0.26..1.08s）右臂笔直平伸、剑锋水平直指正前方 -Z
	if skel != null:
		var track_map := {}
		for t in dst.get_track_count():
			if dst.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				track_map[String(dst.track_get_path(t)).get_slice(":", 1)] = t
		if track_map.has("R_Upperarm") and track_map.has("R_Forearm") and track_map.has("R_Hand") and track_map.has("R_Clavicle"):
			var ref_tr: int = track_map["R_Upperarm"]
			var kc := dst.track_get_key_count(ref_tr)
			var times: Array[float] = []
			for k in kc:
				times.append(dst.track_get_key_time(ref_tr, k))
			var solved := {"R_Upperarm": [], "R_Forearm": [], "R_Hand": []}
			for k in kc:
				var t := times[k]
				var clav_g := WuxiaDodgeBuilder.eval_bone_global_basis(dst, track_map, skel, "R_Clavicle", t)
				var w_dash := 1.0 - smoothstep(0.15, 0.26, t)
				var w_lunge := smoothstep(0.20, 0.28, t) * (1.0 - smoothstep(1.06, 1.18, t))
				var up_local: Quaternion = dst.rotation_track_interpolate(track_map["R_Upperarm"], t).normalized()
				var fore_local: Quaternion = dst.rotation_track_interpolate(track_map["R_Forearm"], t).normalized()
				var hand_local: Quaternion = dst.rotation_track_interpolate(track_map["R_Hand"], t).normalized()
				if w_dash > 0.01:
					# 前冲段：右臂微后拉低拖直剑（还原视频 00:01）
					var d_up := WuxiaDodgeBuilder.make_arm_basis(Vector3(0.32, -0.62, 0.72).normalized(), Vector3.UP, false)
					var d_fore := WuxiaDodgeBuilder.make_arm_basis(Vector3(0.24, -0.42, 0.87).normalized(), Vector3.UP, false)
					var d_hand := WuxiaDodgeBuilder.make_rhand_basis(Vector3(0.18, -0.35, 0.92).normalized(), Vector3(0.92, 0.36, 0.14).normalized())
					up_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Upperarm"], t, clav_g, d_up, 0.88 * w_dash)
					var up_g := clav_g * Basis(up_local)
					fore_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Forearm"], t, up_g, d_fore, 0.90 * w_dash)
					var fore_g := up_g * Basis(fore_local)
					hand_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Hand"], t, fore_g, d_hand, 0.92 * w_dash)
				elif w_lunge > 0.01:
					# 连刺定姿段：右臂与剑尖笔直水平前刺 -Z（补偿直剑 78° 握持倾角带来的 12° 右偏，使剑刃严格直指正前 -Z）
					var pulse := 0.03 * sin((t - 0.24) * 58.0)
					var l_up := WuxiaDodgeBuilder.make_arm_basis(Vector3(-0.08, 0.04 + pulse, -0.995).normalized(), Vector3.UP, false)
					var l_fore := WuxiaDodgeBuilder.make_arm_basis(Vector3(-0.02, 0.03 + pulse * 0.5, -0.999).normalized(), Vector3.UP, false)
					var l_hand := WuxiaDodgeBuilder.make_rhand_basis(Vector3(-0.208, 0.02, -0.978).normalized(), Vector3(0.0, 1.0, 0.0))
					up_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Upperarm"], t, clav_g, l_up, 0.96 * w_lunge)
					var up_g := clav_g * Basis(up_local)
					fore_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Forearm"], t, up_g, l_fore, 0.96 * w_lunge)
					var fore_g := up_g * Basis(fore_local)
					hand_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Hand"], t, fore_g, l_hand, 0.98 * w_lunge)
				solved["R_Upperarm"].append(up_local)
				solved["R_Forearm"].append(fore_local)
				solved["R_Hand"].append(hand_local)
			for b in ["R_Upperarm", "R_Forearm", "R_Hand"]:
				var tr: int = track_map[b]
				for k in range(dst.track_get_key_count(tr) - 1, -1, -1):
					dst.track_remove_key(tr, k)
				var prev_q: Quaternion = solved[b][0]
				for k in kc:
					var q: Quaternion = solved[b][k]
					if k > 0 and prev_q.dot(q) < 0.0:
						q = -q
					dst.rotation_track_insert_key(tr, times[k], q)
					prev_q = q
	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var idle_clip: Animation = clips.get_animation("idle") if (clips != null and clips.has_animation("idle")) else null
	var clip := _build_clean_lunge_clip(RUN_ANIM, THRUST_ANIM, idle_clip, owner_combat.skeleton)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.05, 0.16), PIERCE_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), rapid_hit_multiplier, 0.16, finisher_knockback, finisher_hitstop, STEEL_TINT):
		return false
	next_thrust_idx = 0
	dash_spark_fired = false
	dash_afterimage_mid_fired = false
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null:
		if "element_type" in effects:
			effects.element_type = element_type
		if effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
	CombatSFX.play(self, &"dodge_qinggong", 1.12, -5.0, 0.02)
	return true

func _dash_progress(t: float) -> float:
	if t <= DASH_START:
		return 0.0
	if t >= DASH_END:
		return 1.0
	var u := (t - DASH_START) / maxf(DASH_END - DASH_START, 0.001)
	return 1.0 - pow(1.0 - u, 2.3)

func _update_micro_aim(step_delta: float) -> void:
	# 连刺期间按住方向键平滑微调刺击朝向
	var desired := Vector3.ZERO
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	if input.length_squared() > 0.04 and body.camera_rig != null:
		desired = Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, body.camera_rig.rotation.y)
	elif combat != null and combat.last_move_direction.length_squared() > 0.04:
		desired = Vector3(combat.last_move_direction.x, 0.0, combat.last_move_direction.z)
	desired.y = 0.0
	if desired.length_squared() < 0.01:
		return
	desired = desired.normalized()
	var cur_yaw := atan2(-direction.x, -direction.z)
	var tgt_yaw := atan2(-desired.x, -desired.z)
	var diff := angle_difference(cur_yaw, tgt_yaw)
	var max_turn := STEER_TURN_RATE_RAD * step_delta
	var new_yaw := cur_yaw + clampf(diff, -max_turn, max_turn)
	direction = Vector3(-sin(new_yaw), 0.0, -cos(new_yaw)).normalized()
	body.visual.rotation.y = new_yaw

func _fire_thrust(idx: int) -> void:
	var is_finisher := (idx == THRUST_TIMES.size() - 1)
	var right := direction.cross(Vector3.UP).normalized()
	var yaw_rad := deg_to_rad(float(THRUST_YAW_DEG[idx]))
	var pitch_rad := deg_to_rad(float(THRUST_PITCH_DEG[idx]))
	var thrust_dir := direction.rotated(Vector3.UP, yaw_rad)
	thrust_dir = (thrust_dir + Vector3.UP * sin(pitch_rad)).normalized()
	var lat_off: Vector3 = right * float(THRUST_LAT_OFF[idx]) + Vector3.UP * (sin(pitch_rad) * 0.25)

	if is_finisher:
		CombatSFX.play(self, &"attack_heavy_swing", 1.08, -1.6, 0.02)
		effects.spawn_finisher_thrust(body.global_position, direction)
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.06, 0.08, 0.12), STEEL_TINT, 0.24, 2.6)
	else:
		CombatSFX.play(self, &"attack_light_swing", 1.18 + float(idx) * 0.03, -4.2, 0.02)
		effects.spawn_rapid_needle(body.global_position, thrust_dir, lat_off, 3.8, 0.25, 3.6, direction)
		if idx % 2 == 0 and DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.06, 0.08, 0.11), STEEL_TINT, 0.20, 2.0)

	var world := body.get_world_3d()
	if world == null:
		return
	var center := body.global_position + Vector3.UP * 1.02 + direction * 1.75
	fan_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var mult := finisher_hit_multiplier if is_finisher else rapid_hit_multiplier
	var dmg := float(weapon.damage) * mult
	var kb := finisher_knockback if is_finisher else rapid_knockback
	var freeze := finisher_hitstop if is_finisher else 0.0
	var stg := 0.44 if is_finisher else 0.14

	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(fan_query):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid := target.get_instance_id()
		if seen.has(tid):
			continue
		seen[tid] = true
		targets.append(target as Node3D)
	if targets.is_empty():
		return
	if is_finisher:
		impact_hold_remaining = finisher_hitstop
		CombatSFX.play(self, &"attack_hit_heavy", 1.08, -2.2, 0.02)
	else:
		CombatSFX.play(self, &"attack_hit_light", 1.20 + float(idx) * 0.03, -5.8, 0.02)
	for t_node in targets:
		t_node.receive_hit(dmg)
		if t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stg)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, kb, freeze, STEEL_TINT)
		var hit_point: Vector3 = t_node.global_position + Vector3.UP * (0.98 + sin(pitch_rad) * 0.35) + lat_off * 0.5
		effects.impact(hit_point, thrust_dir, thrust_dir)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)
	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if is_finisher:
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.64, 0.20, direction * 0.13, 0.95)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-2.8, 0.025, 0.18)
		elif body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.16, 0.07, direction * 0.03, 0.20)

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

	# 连刺期间允许方向键微调朝向
	if elapsed >= FLURRY_START and elapsed <= FLURRY_END:
		_update_micro_aim(step_time)

	# 短距前冲贴身（3.2m），进入连刺后稳稳扎定弓步
	if prev_t < DASH_END and step_time > 0.0:
		var d0 := DASH_DISTANCE * _dash_progress(prev_t)
		var d1 := DASH_DISTANCE * _dash_progress(minf(elapsed, DASH_END))
		var spd := (d1 - d0) / step_time
		body.velocity.x = direction.x * spd
		body.velocity.z = direction.z * spd
	else:
		var decay := clampf(1.0 - step_time * 16.0, 0.0, 1.0)
		body.velocity.x *= decay
		body.velocity.z *= decay
	body.velocity.y = -6.0
	body.move_and_slide()

	if not dash_spark_fired and elapsed >= 0.05:
		dash_spark_fired = true
		effects.spawn_dash_sparks(body.global_position, direction)
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.08, 0.12, 0.18), STEEL_TINT, 0.24, 2.4)

	if not dash_afterimage_mid_fired and elapsed >= 0.15:
		dash_afterimage_mid_fired = true
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.08, 0.12, 0.18), STEEL_TINT, 0.20, 2.2)

	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.22)

	while next_thrust_idx < THRUST_TIMES.size() and elapsed >= THRUST_TIMES[next_thrust_idx]:
		_fire_thrust(next_thrust_idx)
		next_thrust_idx += 1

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
