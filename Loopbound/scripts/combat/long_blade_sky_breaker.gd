extends "res://scripts/combat/active_sword_skill.gd"

## 斩马刀 F 终极技能 — 断空霸斩（无属性冷钢）：
## 源动画：Quaternius UAL2 Standard (CC0 1.0) NinjaJump_Start + NinjaJump_Idle_Loop + Sword_Heavy_Combo 过头重砸段拼接重定向。
## 动作精修：
## - 腾空与悬停段（0.00..1.24s）保留自然左手姿态，绝不跨胸/绕背穿模；
## - 高举蓄势至下劈落地段（1.24..1.44s 平滑合手，1.44..2.06s 全程锁紧双手握柄），
##   结合左锁骨前伸 + 向前左外侧肘部极向量（-Z 朝前）精准求解双手过头重劈与落地持握；
## - 下落落地与刀锋劈地精准同步在 1.64s，仅触发单段重击（4.7x）与单段重斩音效。

const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")

const ACTION := "long_blade_sky_breaker"
const ANIMATION := preload("res://assets/animations/long_blade/long_blade_sky_breaker.tres")
const DURATION := 2.30
const ASCENT_END := 0.46
const DESCENT_START := 1.46
const DETONATE_TIME := 1.62
const LAND_TIME := 1.62
const TRAIL_START := 1.40
const TRAIL_END := 1.66
const HOVER_HEIGHT := 2.65
const STEEL_TINT := Color(0.95, 0.96, 1.0)
const WARM_STEEL := Color(0.96, 0.92, 0.82)
const ZANBATO_FX := preload("res://scripts/combat/zanbato_skill_effects.gd")

@export_range(2.0, 6.0, 0.05) var damage_multiplier := 4.7
@export_range(0.0, 14.0, 0.1) var cooldown := 0.0
@export_range(0.0, 10.0, 0.1) var detonate_knockback := 6.8
@export_range(0.0, 1.0, 0.02) var stagger := 0.72

var launch_origin := Vector3.ZERO
var charge_vfx_fired := false
var detonate_fired := false
var land_fx_fired := false
var impact_hold_remaining := 0.0
var aoe_shape := BoxShape3D.new()
var aoe_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	aoe_shape.size = Vector3(4.4, 4.2, 9.6)
	aoe_query.shape = aoe_shape
	aoe_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(1.80, 1.84, 1.88, 1.84, false, Vector2(0.0, LAND_TIME))

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _remap_sky_breaker_src_t(dst_t: float) -> float:
	# 精确对齐腾空悬停 -> 高举过头 -> 随下落同步重劈砸地（1.64s）-> 落地嵌地拔刀
	if dst_t <= 0.46:
		return lerpf(0.00, 0.46, dst_t / 0.46)
	if dst_t <= 1.16:
		return lerpf(0.46, 1.02, (dst_t - 0.46) / 0.70)
	if dst_t <= 1.46:
		return lerpf(1.02, 1.30, (dst_t - 1.16) / 0.30)
	if dst_t <= 1.66:
		var u := (dst_t - 1.46) / 0.20
		return lerpf(1.30, 1.42, u * u * 0.4 + u * 0.6)
	var u := clampf((dst_t - 1.66) / maxf(DURATION - 1.66, 0.001), 0.0, 1.0)
	return lerpf(1.42, 2.30, u)

static func _build_retimed_clip(src: Animation) -> Animation:
	var dst := Animation.new()
	dst.length = DURATION
	dst.loop_mode = Animation.LOOP_NONE
	var steps := 69 # 30fps
	for t_idx in range(src.get_track_count()):
		var t_type := src.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, src.track_get_path(t_idx))
		dst.track_set_interpolation_type(new_idx, src.track_get_interpolation_type(t_idx))
		for s in range(steps + 1):
			var dst_t := (float(s) / float(steps)) * DURATION
			var src_t := _remap_sky_breaker_src_t(dst_t)
			if t_type == Animation.TYPE_POSITION_3D:
				dst.position_track_insert_key(new_idx, dst_t, src.position_track_interpolate(t_idx, src_t))
			elif t_type == Animation.TYPE_ROTATION_3D:
				dst.rotation_track_insert_key(new_idx, dst_t, src.rotation_track_interpolate(t_idx, src_t).normalized())
			elif t_type == Animation.TYPE_SCALE_3D:
				dst.scale_track_insert_key(new_idx, dst_t, src.scale_track_interpolate(t_idx, src_t))
	return dst

static func _apply_chop_two_hand_grip(clip: Animation, owner_combat: Node) -> void:
	# 仅在高举下劈与落地重砸段（1.24..1.84s）双手紧握刀柄；
	# 1.84..2.12s 在胸前正前方松手并沿前左侧弧线自然收回（绝不拖到右腰后再从背后绕回）；
	# 腾空段（0.00..1.24s）完全保持自然左手姿态。
	if clip == null or owner_combat == null or owner_combat.skeleton == null:
		return
	var skel: Skeleton3D = owner_combat.skeleton
	var rot_tracks := {}
	var pos_tracks := {}
	for t in clip.get_track_count():
		var bone := String(clip.track_get_path(t)).get_slice(":", 1)
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			rot_tracks[bone] = t
		elif clip.track_get_type(t) == Animation.TYPE_POSITION_3D:
			pos_tracks[bone] = t
	for req in ["Spine02", "L_Clavicle", "L_Upperarm", "L_Forearm", "L_Hand", "R_Hand"]:
		if not rot_tracks.has(req) or skel.find_bone(req) < 0:
			return
	var upper_len := skel.get_bone_rest(skel.find_bone("L_Forearm")).origin.length()
	var fore_len := skel.get_bone_rest(skel.find_bone("L_Hand")).origin.length()
	if upper_len < 0.05 or fore_len < 0.05:
		return

	var ref_track: int = rot_tracks["L_Upperarm"]
	var key_count := clip.track_get_key_count(ref_track)
	var times: Array[float] = []
	for k in key_count:
		times.append(clip.track_get_key_time(ref_track, k))

	# 与 zanbato.tres 一致的挂点偏移与刃向（Vector3(74, 180, 0)），目标取长柄下半段（y=-0.34）
	var w_local_pos := Vector3(-0.038, 0.075, -0.020)
	var w_local_basis := Basis(Vector3.RIGHT, deg_to_rad(74.0)) * Basis(Vector3.UP, PI)
	var l_upper_rest_origin := skel.get_bone_rest(skel.find_bone("L_Upperarm")).origin
	var l_clav_rest_origin := skel.get_bone_rest(skel.find_bone("L_Clavicle")).origin

	var solved := {"L_Clavicle": [], "L_Upperarm": [], "L_Forearm": [], "L_Hand": []}
	# 记录悬停结束时刻（t=1.16s）与收尾站立时刻（t=2.28s）的干净左手姿态
	var hover_pose := {
		"L_Clavicle": clip.rotation_track_interpolate(rot_tracks["L_Clavicle"], 1.16).normalized(),
		"L_Upperarm": clip.rotation_track_interpolate(rot_tracks["L_Upperarm"], 1.16).normalized(),
		"L_Forearm": clip.rotation_track_interpolate(rot_tracks["L_Forearm"], 1.16).normalized(),
		"L_Hand": clip.rotation_track_interpolate(rot_tracks["L_Hand"], 1.16).normalized(),
	}
	var end_pose := {
		"L_Clavicle": clip.rotation_track_interpolate(rot_tracks["L_Clavicle"], 2.28).normalized(),
		"L_Upperarm": clip.rotation_track_interpolate(rot_tracks["L_Upperarm"], 2.28).normalized(),
		"L_Forearm": clip.rotation_track_interpolate(rot_tracks["L_Forearm"], 2.28).normalized(),
		"L_Hand": clip.rotation_track_interpolate(rot_tracks["L_Hand"], 2.28).normalized(),
	}
	# 计算 1.82s（落地正面松手点）的刀柄坐标，作为松手向外侧收回的起点
	var release_r_xf: Transform3D = owner_combat._eval_bone_global_transform(clip, rot_tracks, pos_tracks, "R_Hand", 1.82)
	var release_hilt_pos: Vector3 = (release_r_xf * Transform3D(w_local_basis, w_local_pos)) * Vector3(0.0, -0.34, 0.0)

	for k in key_count:
		var t := times[k]
		# 1.24..1.44s 合手，1.44..2.08s 由前向 IK 掌控（1.82s 后松开刀柄并沿胸前左侧弧线收手），2.08..2.28s 平滑归位
		var w := smoothstep(1.24, 1.44, t) * (1.0 - smoothstep(2.08, 2.28, t))
		var orig_clav: Quaternion = clip.rotation_track_interpolate(rot_tracks["L_Clavicle"], t).normalized()
		var orig_up: Quaternion = clip.rotation_track_interpolate(rot_tracks["L_Upperarm"], t).normalized()
		var orig_fore: Quaternion = clip.rotation_track_interpolate(rot_tracks["L_Forearm"], t).normalized()
		var orig_hand: Quaternion = clip.rotation_track_interpolate(rot_tracks["L_Hand"], t).normalized()
		if t >= 1.16 and t <= 1.44:
			orig_clav = hover_pose["L_Clavicle"]
			orig_up = hover_pose["L_Upperarm"]
			orig_fore = hover_pose["L_Forearm"]
			orig_hand = hover_pose["L_Hand"]
		elif t >= 1.82:
			# 收尾阶段目标基姿态直接使用干净的左侧自然垂手（end_pose），跳过原动作中绕背帧
			orig_clav = end_pose["L_Clavicle"]
			orig_up = end_pose["L_Upperarm"]
			orig_fore = end_pose["L_Forearm"]
			orig_hand = end_pose["L_Hand"]
		if w <= 0.001:
			solved["L_Clavicle"].append(orig_clav)
			solved["L_Upperarm"].append(orig_up)
			solved["L_Forearm"].append(orig_fore)
			solved["L_Hand"].append(orig_hand)
			continue

		var r_hand_xf: Transform3D = owner_combat._eval_bone_global_transform(clip, rot_tracks, pos_tracks, "R_Hand", t)
		var weapon_xf := r_hand_xf * Transform3D(w_local_basis, w_local_pos)
		var target_pos: Vector3 = weapon_xf * Vector3(0.0, -0.34, 0.0)
		var clav_blend := 0.55 * w
		# 合手过渡（1.24..1.44s）：目标夹紧在胸前上方，绝不绕背
		if t < 1.44 and target_pos.z > -0.12:
			target_pos = Vector3(clampf(target_pos.x, -0.25, 0.15), maxf(target_pos.y, 1.48), -0.22)
		# 松手收回（1.82..2.28s）：从落地正面刀柄平滑滑向身体左前侧（-X, -Z），绝不跨胸追随右腰或绕背
		elif t > 1.82:
			var rel_u := smoothstep(1.82, 2.12, t)
			var front_left_rest := Vector3(-0.34, 0.88, -0.24)
			target_pos = release_hilt_pos.lerp(front_left_rest, rel_u)
			clav_blend *= (1.0 - rel_u)

		# 1. 左锁骨自然向握柄目标方向前伸
		var spine_xf: Transform3D = owner_combat._eval_bone_global_transform(clip, rot_tracks, pos_tracks, "Spine02", t)
		var clav_origin: Vector3 = spine_xf * l_clav_rest_origin
		var clav_aim := (target_pos - clav_origin).normalized()
		var clav_t := WuxiaDodgeBuilder.make_arm_basis(clav_aim, Vector3.UP, true)
		var clav_local := WuxiaDodgeBuilder.blend_local_rot(clip, rot_tracks["L_Clavicle"], t, spine_xf.basis, clav_t, clav_blend)
		var clav_xf := spine_xf * Transform3D(Basis(clav_local), l_clav_rest_origin)

		# 2. 基于更新后的左肩位置做 2-Bone IK，肘部极向量严格指向前左外侧（-X, -Z）
		var shoulder_pos: Vector3 = clav_xf * l_upper_rest_origin
		var to_target := target_pos - shoulder_pos
		var max_reach := (upper_len + fore_len) * 0.995
		var dist := clampf(to_target.length(), absf(upper_len - fore_len) + 0.02, max_reach)
		var aim := to_target.normalized() if to_target.length_squared() > 0.0001 else Vector3.FORWARD
		var pole := Vector3(-0.72, -0.14, -0.68).normalized()
		var bend_normal := aim.cross(pole)
		if bend_normal.length_squared() < 0.001:
			bend_normal = aim.cross(Vector3.LEFT)
		bend_normal = bend_normal.normalized()
		var elbow_dir_perp := bend_normal.cross(aim).normalized()
		var cos_a := clampf((upper_len * upper_len + dist * dist - fore_len * fore_len) / (2.0 * upper_len * dist), -1.0, 1.0)
		var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
		var up_dir := (aim * cos_a + elbow_dir_perp * sin_a).normalized()
		var elbow_pos := shoulder_pos + up_dir * upper_len
		var fore_dir := (target_pos - elbow_pos).normalized()

		var up_t := WuxiaDodgeBuilder.make_arm_basis(up_dir, Vector3.UP, true)
		var up_ik := WuxiaDodgeBuilder.blend_local_rot(clip, rot_tracks["L_Upperarm"], t, clav_xf.basis, up_t, 1.0)
		var up_local := orig_up.slerp(up_ik, w).normalized()
		var up_g := clav_xf.basis * Basis(up_local)

		var fore_t := WuxiaDodgeBuilder.make_arm_basis(fore_dir, Vector3.UP, true)
		var fore_ik := WuxiaDodgeBuilder.blend_local_rot(clip, rot_tracks["L_Forearm"], t, up_g, fore_t, 1.0)
		var fore_local := orig_fore.slerp(fore_ik, w).normalized()
		var fore_g := up_g * Basis(fore_local)

		var hand_t := WuxiaDodgeBuilder.make_arm_basis(fore_dir, weapon_xf.basis.y, true)
		var hand_ik := WuxiaDodgeBuilder.blend_local_rot(clip, rot_tracks["L_Hand"], t, fore_g, hand_t, 0.92)
		var hand_local := orig_hand.slerp(hand_ik, w).normalized()

		solved["L_Clavicle"].append(clav_local)
		solved["L_Upperarm"].append(up_local)
		solved["L_Forearm"].append(fore_local)
		solved["L_Hand"].append(hand_local)

	for b in ["L_Clavicle", "L_Upperarm", "L_Forearm", "L_Hand"]:
		var tr: int = rot_tracks[b]
		for k in range(clip.track_get_key_count(tr) - 1, -1, -1):
			clip.track_remove_key(tr, k)
		var prev_q: Quaternion = solved[b][0]
		for k in key_count:
			var q: Quaternion = solved[b][k]
			if k > 0 and prev_q.dot(q) < 0.0:
				q = -q
			clip.rotation_track_insert_key(tr, times[k], q)
			prev_q = q

	# 左手五指仅在双手握刀阶段（1.24..1.90s）收拢握柄，腾空与松手收回段自然舒展
	var l_hand_idx := skel.find_bone("L_Hand")
	var l_hand_rest := skel.get_bone_global_rest(l_hand_idx).basis
	var l_rots := {}
	for finger in ["Index", "Middle", "Ring", "Little", "Thumb"]:
		for segment in range(3):
			var digit := "L_%s%02d" % [finger, segment + 1]
			var bone := skel.find_bone(digit)
			if bone < 0:
				continue
			var rest := skel.get_bone_rest(bone).basis.get_rotation_quaternion()
			var hand_to_digit := skel.get_bone_global_rest(bone).basis.inverse() * l_hand_rest
			var curl := [56.0, 78.0, 45.0]
			var axis := Vector3.FORWARD
			if finger == "Thumb":
				curl = [42.0, 30.0, 26.0]
				axis = Vector3(0.65, 0.0, 0.75).normalized()
			l_rots[digit] = rest * Quaternion((hand_to_digit * axis).normalized(), deg_to_rad(curl[segment]))
	for track in range(clip.get_track_count()):
		var digit := String(clip.track_get_path(track)).get_slice(":", 1)
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and l_rots.has(digit):
			var grip_q: Quaternion = l_rots[digit]
			for key in range(clip.track_get_key_count(track)):
				var kt := clip.track_get_key_time(track, key)
				var w := smoothstep(1.24, 1.44, kt) * (1.0 - smoothstep(1.82, 2.02, kt))
				if w > 0.001:
					var nat_q: Quaternion = clip.track_get_key_value(track, key)
					clip.track_set_key_value(track, key, nat_q.slerp(grip_q, w).normalized())

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var clip := _build_retimed_clip(ANIMATION)
	_apply_chop_two_hand_grip(clip, owner_combat)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.08, 0.22), ZANBATO_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), damage_multiplier, stagger, detonate_knockback, 0.115, STEEL_TINT):
		return false
	launch_origin = body.global_position
	charge_vfx_fired = false
	detonate_fired = false
	land_fx_fired = false
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null:
		if "element_type" in effects:
			effects.element_type = element_type
		if effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
	if effects != null and effects.has_method("spawn_sky_breaker_takeoff"):
		effects.spawn_sky_breaker_takeoff(launch_origin, direction)
	CombatSFX.play(self, &"dodge_qinggong", 0.88, -4.0, 0.02)
	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
			Color(0.08, 0.09, 0.12), STEEL_TINT, 0.26, 2.4)
	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_fov"):
		body.camera_rig.impulse_fov(6.8, 0.35, 1.15)
	return true

func _hover_height_at(t: float) -> float:
	if t < ASCENT_END:
		var u := clampf(t / ASCENT_END, 0.0, 1.0)
		return HOVER_HEIGHT * sin(u * PI * 0.5)
	if t < DESCENT_START:
		return HOVER_HEIGHT + sin((t - ASCENT_END) * 4.0) * 0.08
	if t < LAND_TIME:
		var u := clampf((t - DESCENT_START) / maxf(LAND_TIME - DESCENT_START, 0.001), 0.0, 1.0)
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
		CombatSFX.play(self, &"ult_moon_sheathe", 0.96, -4.2, 0.02)

	if effects != null and effects.has_method("set_blade_trail"):
		if element_type == &"fire" or element_type == &"lightning" or element_type == &"ice" or element_type == &"ink":
			effects.set_blade_trail(false)
		else:
			effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.36, 4.8, Color(0.78, 0.70, 0.52))

	if not land_fx_fired and elapsed >= LAND_TIME:
		land_fx_fired = true
		if element_type != &"fire" and element_type != &"lightning" and element_type != &"ice" and element_type != &"ink":
			if effects != null and effects.has_method("spawn_step_dust"):
				effects.spawn_step_dust(body.global_position, direction, false)

	# 单段重击：凌空劈落与落地瞬间同步触发（4.7x 单段高伤重击 + 单次重斩音效）
	if not detonate_fired and elapsed >= DETONATE_TIME:
		detonate_fired = true
		effects.spawn_sky_breaker_wave(launch_origin, direction, true)
		CombatSFX.play_skill_cast(self, &"zanbato", element_type, &"slam", -1.0)
		var hit_any := _apply_blade_wave_damage(damage_multiplier, detonate_knockback, 0.115)
		impact_hold_remaining = 0.115 if hit_any else 0.06
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.62, 0.40, direction * 0.30 + Vector3(0.0, -0.22, 0.0), 2.8)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-6.8, 0.03, 0.38)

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
	if preserve_momentum:
		body.velocity.y = 0.0
	else:
		body.velocity = Vector3.ZERO
	if not body.is_on_floor() and body.global_position.y > launch_origin.y + 0.05:
		body.global_position.y = launch_origin.y
	end_cast(true, fadeout_time)
