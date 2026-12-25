extends "res://scripts/combat/active_sword_skill.gd"

## 青冥直剑右键弹反击（Straight Sword Deflect Counter，全程原地零位移）：
## - 0.00s ~ 0.22s（迎击架势 / 精准弹反窗口）：
##   原地摆出沉稳斜架迎击姿态（冷钢银白无金光），保持面朝锁定目标或当前朝向，水平位移严格为 0。
## - 分支 A（直接释放 — 0.22s 内未受到攻击）：
##   原地迅捷斜撩（倍率 0.85x，顿帧 30ms，窄幅银白刀弧，收招极快），出伤后立即开放 dodge / skill / combo / move 取消，可无缝接回左键连段。
## - 分支 B（弹反成功 — 0.22s 内拦截近战或飞行道具攻击）：
##   「金芒·破阵直刺」—— 承接 110ms 金白拼刀重顿帧与 0.45s 反击无敌/霸体，原地稳步沉身向前高速直刺
##   （水平位移严格为 0，倍率 2.2x，顿帧 80ms），刀尖射出 4.5m 白金色高亮穿透剑气束 + 双层金色十字星芒，
##   瞬间贯穿前方敌人并施加高额硬直与 Boss 架势削减；出伤后立刻开放 dodge / skill / move / deflect 取消。

const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")
const STRAIGHT_SWORD_FX := preload("res://scripts/vfx/straight_sword_skill_effects.gd")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")

const SWORD_COMBO := preload("res://assets/animations/Sword_Combo.tres")
const THRUST_ANIM := preload("res://assets/animations/EnergyThrust.tres")

const ACTION := "straight_sword_deflect"
const CLIP_LENGTH := 2.70
const STANCE_DURATION := 0.22

# 分支 A（直接释放：0.22s ~ 1.00s，持续 0.78s；前半段沉稳蓄挥、后半截加速重击至右侧收住；1.00s ~ 1.40s 纯 idle 缓冲）
const DIRECT_DURATION := 0.78
const DIRECT_WHIP_SFX_TIME := 0.34
const DIRECT_HIT_TIME := 0.46
const DIRECT_TRAIL_START := 0.20
const DIRECT_TRAIL_END := 0.58

# 分支 B（瞬步穿心连刺 -> 尾段气爆：剪辑段 1.40s ~ 2.04s，总时长 0.64s；2.04s ~ 2.70s 纯 idle 淡出缓冲段）
const COUNTER_CLIP_START := 1.40
const COUNTER_DURATION := 0.62
const COUNTER_LUNGE_END := 0.08
const COUNTER_HIT1_TIME := 0.10
const COUNTER_HIT2_TIME := 0.20
const COUNTER_CHARGE_TIME := 0.26
const COUNTER_HIT3_TIME := 0.32
const COUNTER_HIT_TIME := 0.32
const COUNTER_TRAIL_START := 0.03
const COUNTER_TRAIL_END := 0.48
const COUNTER_PIERCE_LENGTH := 5.2
const COUNTER_FLURRY_HITSTOP := 0.030
const COUNTER_FINISHER_HITSTOP := 0.120
const COUNTER_HIT1_SHARE := 0.25
const COUNTER_HIT2_SHARE := 0.25
const COUNTER_HIT3_SHARE := 0.50
const PARRY_SUCCESS_DURATION: float = 0.26
const COUNTER_LUNGE_MAX_DIST: float = 3.20
const COUNTER_LUNGE_STOP_DIST: float = 1.20

const STEEL_TINT := Color(0.95, 0.98, 1.0)
const GOLD_TINT := VFX.DEFLECT_GOLD_CORE_COLOR

enum Phase { IDLE, STANCE, DIRECT_SLASH, PARRY_SUCCESS, COUNTER }

@export_range(0.3, 1.5, 0.05) var direct_damage_multiplier := 0.85
@export_range(0.0, 0.10, 0.005) var direct_hitstop := 0.030
@export_range(0.0, 1.0, 0.02) var direct_stagger := 0.22
@export_range(0.0, 3.0, 0.1) var direct_knockback := 0.85

@export_range(1.0, 4.0, 0.1) var counter_damage_multiplier := 2.2
@export_range(0.0, 0.20, 0.005) var counter_hitstop := 0.120
@export_range(0.2, 2.0, 0.05) var counter_stagger := 1.25
@export_range(0.5, 6.0, 0.1) var counter_knockback := 5.2
@export_range(10.0, 150.0, 5.0) var counter_posture_damage := 65.0

var phase := Phase.IDLE
var phase_elapsed := 0.0
var direct_whip_sfx_fired := false
var direct_hit_fired := false
var counter_hit1_fired := false
var counter_hit2_fired := false
var counter_charge_glint_fired := false
var counter_hit_fired := false
var counter_lunge_ghost_fired := false
var impact_hold_remaining := 0.0
var seek_request_path := ""
var _counter_target: Node3D = null
var _counter_lunge_remaining: float = 0.0

var stance_cancel_profile: Resource
var direct_cancel_profile: Resource
var parry_success_cancel_profile: Resource
var counter_cancel_profile: Resource

var direct_shape := BoxShape3D.new()
var direct_query := PhysicsShapeQueryParameters3D.new()
var pierce_shape := BoxShape3D.new()
var pierce_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"

	stance_cancel_profile = CancelProfile.create(0.06, INF, INF, INF, false, Vector2.ZERO, INF)
	direct_cancel_profile = CancelProfile.create(0.49, 0.52, 0.51, 0.56, false, Vector2.ZERO, INF)
	parry_success_cancel_profile = CancelProfile.create(0.0, 0.0, 0.0, 0.14, false, Vector2(0.0, 0.45), 0.0)
	counter_cancel_profile = CancelProfile.create(0.0, 0.36, 0.40, 0.38, false, Vector2(0.0, 0.65), 0.36)

	# 分支 A 原地迅捷斜撩判定盒（近身快捷斜斩）
	direct_shape.size = Vector3(2.25, 2.10, 2.35)
	direct_query.shape = direct_shape
	direct_query.collision_mask = 4

	# 分支 B 金芒·破阵直刺 4.5m 直线穿透判定盒
	pierce_shape.size = Vector3(1.75, 2.20, COUNTER_PIERCE_LENGTH)
	pierce_query.shape = pierce_shape
	pierce_query.collision_mask = 4

func get_skill_id() -> StringName:
	if phase == Phase.COUNTER:
		return &"straight_sword_deflect_counter"
	return &"straight_sword_deflect"

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(0.49, 0.52, 0.51, 0.56, false, Vector2.ZERO, INF)

func get_cancel_profile() -> Resource:
	match phase:
		Phase.STANCE:
			return stance_cancel_profile
		Phase.PARRY_SUCCESS:
			return parry_success_cancel_profile
		Phase.COUNTER:
			return counter_cancel_profile
		_:
			return direct_cancel_profile

func can_cancel_into(intent_type: Variant, _action_elapsed := -1.0, confirmed := false) -> bool:
	var intent := CancelProfile.normalize_intent(intent_type)
	if intent == CancelProfile.Intent.NONE:
		return false
	match phase:
		Phase.STANCE:
			return stance_cancel_profile.can_cancel_into(intent, phase_elapsed, false)
		Phase.DIRECT_SLASH:
			if impact_hold_remaining > 0.0:
				return false
			return direct_cancel_profile.can_cancel_into(intent, phase_elapsed, confirmed or hit_confirmed)
		Phase.PARRY_SUCCESS:
			if impact_hold_remaining > 0.0:
				return false
			return parry_success_cancel_profile.can_cancel_into(intent, phase_elapsed, true)
		Phase.COUNTER:
			# 闪避允许全阶段打断收招；其余意图需等尾段重爆与重顿帧结束
			if intent == CancelProfile.Intent.DODGE or intent == CancelProfile.Intent.ENHANCED_DODGE:
				return true
			if not counter_hit_fired or impact_hold_remaining > 0.0:
				return false
			return counter_cancel_profile.can_cancel_into(intent, phase_elapsed, confirmed or hit_confirmed)
		_:
			return true

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

func is_in_deflect_stance() -> bool:
	return active and phase == Phase.STANCE

func is_in_parry_success() -> bool:
	return active and phase == Phase.PARRY_SUCCESS

func is_in_deflect_counter() -> bool:
	return active and phase == Phase.COUNTER

func is_invulnerable() -> bool:
	if combat != null and combat.has_method("is_deflect_invulnerable"):
		return bool(combat.is_deflect_invulnerable())
	return false

static func _is_root_or_hip_bone(bone_name: String) -> bool:
	return bone_name == "Hip" or bone_name == "Hips" or bone_name == "Root" or bone_name == "Pelvis"

static func _build_deflect_clip(combo_src: Animation, thrust_src: Animation, idle_src: Animation, skel: Skeleton3D) -> Animation:
	# 合成三段原地无位移剪辑（严格锁定 Hip 水平 XZ 至 idle，零滑步、零骨骼扭曲、节奏沉稳舒展）：
	# - 0.00..0.22s：沉稳原地迎击架势（微沉重心 + 斜举直剑护身）
	# - 0.22..0.94s：分支 A 原地斜撩（仅取 Sword_Combo 0.45..0.60 干净斜撩段，避开 0.64+ 连段抬手起势，随后直接自然落回 idle）
	# - 0.94..1.30s：纯 idle 缓冲段（确保分支 A 淡出绝不串入分支 B 引起多余抬手）
	# - 1.30..2.30s：分支 B 金芒·破阵直刺（沉身蓄势 -> 笔直平刺定姿 -> 稳重收剑回 idle）
	# - 2.30..2.60s：纯 idle 淡出缓冲段
	var dst := Animation.new()
	dst.length = CLIP_LENGTH
	dst.loop_mode = Animation.LOOP_NONE

	var combo_tracks := {}
	if combo_src != null:
		for i in range(combo_src.get_track_count()):
			combo_tracks["%d|%s" % [combo_src.track_get_type(i), String(combo_src.track_get_path(i))]] = i
	var idle_tracks := {}
	if idle_src != null:
		for i in range(idle_src.get_track_count()):
			idle_tracks["%d|%s" % [idle_src.track_get_type(i), String(idle_src.track_get_path(i))]] = i

	const STEPS := 136
	const DIRECT_END := STANCE_DURATION + DIRECT_DURATION
	const COUNTER_END := COUNTER_CLIP_START + COUNTER_DURATION
	for t_idx in range(thrust_src.get_track_count()):
		var t_type := thrust_src.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var path := thrust_src.track_get_path(t_idx)
		var path_str := String(path)
		var bone_name := path_str.get_slice(":", 1) if path_str.contains(":") else path_str
		var key := "%d|%s" % [t_type, path_str]
		var c_idx: int = int(combo_tracks.get(key, -1))
		var i_idx: int = int(idle_tracks.get(key, -1))

		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, path)
		dst.track_set_interpolation_type(new_idx, thrust_src.track_get_interpolation_type(t_idx))

		var lock_xz := _is_root_or_hip_bone(bone_name)
		var prev_q := Quaternion.IDENTITY
		var has_prev_q := false

		for s in range(STEPS + 1):
			var dst_t := (float(s) / float(STEPS)) * CLIP_LENGTH
			if t_type == Animation.TYPE_POSITION_3D:
				var idle_p: Vector3 = idle_src.position_track_interpolate(i_idx, 0.0) if i_idx >= 0 else thrust_src.position_track_interpolate(t_idx, 0.0)
				var out_p := idle_p
				if dst_t <= STANCE_DURATION:
					var u := smoothstep(0.0, 0.12, dst_t)
					var guard_p: Vector3 = thrust_src.position_track_interpolate(t_idx, 0.14)
					out_p = idle_p.lerp(guard_p, u * 0.65)
					if lock_xz:
						out_p.x = idle_p.x
						out_p.z = idle_p.z
						out_p.y = clampf(idle_p.y - 0.042 * u, idle_p.y - 0.08, idle_p.y + 0.02)
				elif dst_t <= DIRECT_END:
					var u_a := clampf((dst_t - STANCE_DURATION) / DIRECT_DURATION, 0.0, 1.0)
					# 完整采样 0.46..0.66（左→右全幅斜撩，严格止于 0.66 避开下段抬手起势），并用 ease-in 曲线把爆发重击压在挥剑最后一截
					var swing_u := clampf((u_a - 0.22) / 0.46, 0.0, 1.0)
					var heavy_u := pow(swing_u, 1.65)
					var slash_t := lerpf(0.46, 0.66, heavy_u)
					var slash_p: Vector3 = combo_src.position_track_interpolate(c_idx, slash_t) if c_idx >= 0 else idle_p
					var back_idle := smoothstep(0.76, 0.98, u_a)
					out_p = slash_p.lerp(idle_p, back_idle)
					if lock_xz:
						out_p.x = idle_p.x
						out_p.z = idle_p.z
						var dip := sin(clampf(u_a / 0.82, 0.0, 1.0) * PI)
						out_p.y = idle_p.y - 0.036 * dip
				elif dst_t < COUNTER_CLIP_START:
					# 分支 A 结束后的纯 idle 缓冲段
					out_p = idle_p
				elif dst_t <= COUNTER_END:
					var ct := dst_t - COUNTER_CLIP_START
					var u_b := clampf(ct / COUNTER_DURATION, 0.0, 1.0)
					var sample_t := 0.50
					if ct < COUNTER_HIT1_TIME:
						sample_t = lerpf(0.32, 0.52, clampf(ct / maxf(COUNTER_HIT1_TIME, 0.01), 0.0, 1.0))
					elif ct < COUNTER_HIT2_TIME:
						var sub1 := clampf((ct - COUNTER_HIT1_TIME) / maxf(COUNTER_HIT2_TIME - COUNTER_HIT1_TIME, 0.01), 0.0, 1.0)
						sample_t = lerpf(0.40, 0.54, sub1)
					elif ct < COUNTER_CHARGE_TIME:
						var sub_c := clampf((ct - COUNTER_HIT2_TIME) / maxf(COUNTER_CHARGE_TIME - COUNTER_HIT2_TIME, 0.01), 0.0, 1.0)
						sample_t = lerpf(0.54, 0.34, sub_c)
					elif ct < COUNTER_HIT3_TIME:
						var sub3 := clampf((ct - COUNTER_CHARGE_TIME) / maxf(COUNTER_HIT3_TIME - COUNTER_CHARGE_TIME, 0.01), 0.0, 1.0)
						sample_t = lerpf(0.34, 0.56, sub3)
					else:
						var rec_u := clampf((ct - COUNTER_HIT3_TIME) / maxf(COUNTER_DURATION - COUNTER_HIT3_TIME, 0.01), 0.0, 1.0)
						sample_t = lerpf(0.56, 0.90, rec_u)
					var tp: Vector3 = thrust_src.position_track_interpolate(t_idx, sample_t)
					out_p = tp.lerp(idle_p, smoothstep(0.74, 0.98, u_b))
					if lock_xz:
						out_p.x = idle_p.x
						out_p.z = idle_p.z
						var sink := 1.0 - smoothstep(0.64, 0.98, u_b)
						out_p.y = idle_p.y - 0.064 * sink
				else:
					out_p = idle_p
				dst.position_track_insert_key(new_idx, dst_t, out_p)

			elif t_type == Animation.TYPE_ROTATION_3D:
				var idle_q: Quaternion = (idle_src.rotation_track_interpolate(i_idx, 0.0) if i_idx >= 0 else thrust_src.rotation_track_interpolate(t_idx, 0.0)).normalized()
				var guard_q: Quaternion = thrust_src.rotation_track_interpolate(t_idx, 0.14).normalized()
				var out_q := idle_q
				if dst_t <= STANCE_DURATION:
					var u := smoothstep(0.0, 0.12, dst_t)
					var gq := guard_q if idle_q.dot(guard_q) >= 0.0 else -guard_q
					out_q = idle_q.slerp(gq, u * 0.75).normalized()
				elif dst_t <= DIRECT_END:
					var u_a := clampf((dst_t - STANCE_DURATION) / DIRECT_DURATION, 0.0, 1.0)
					var swing_u := clampf((u_a - 0.22) / 0.46, 0.0, 1.0)
					var heavy_u := pow(swing_u, 1.65)
					var slash_t := lerpf(0.46, 0.66, heavy_u)
					var slash_q: Quaternion = (combo_src.rotation_track_interpolate(c_idx, slash_t) if c_idx >= 0 else idle_q).normalized()
					var start_blend := smoothstep(0.0, 0.22, u_a)
					var sq := slash_q if guard_q.dot(slash_q) >= 0.0 else -slash_q
					var mid_q := guard_q.slerp(sq, start_blend).normalized()
					var iq := idle_q if mid_q.dot(idle_q) >= 0.0 else -idle_q
					out_q = mid_q.slerp(iq, smoothstep(0.76, 0.98, u_a)).normalized()
				elif dst_t < COUNTER_CLIP_START:
					out_q = idle_q
				elif dst_t <= COUNTER_END:
					var ct := dst_t - COUNTER_CLIP_START
					var u_b := clampf(ct / COUNTER_DURATION, 0.0, 1.0)
					var sample_t := 0.50
					if ct < COUNTER_HIT1_TIME:
						sample_t = lerpf(0.32, 0.52, clampf(ct / maxf(COUNTER_HIT1_TIME, 0.01), 0.0, 1.0))
					elif ct < COUNTER_HIT2_TIME:
						var sub1 := clampf((ct - COUNTER_HIT1_TIME) / maxf(COUNTER_HIT2_TIME - COUNTER_HIT1_TIME, 0.01), 0.0, 1.0)
						sample_t = lerpf(0.40, 0.54, sub1)
					elif ct < COUNTER_CHARGE_TIME:
						var sub_c := clampf((ct - COUNTER_HIT2_TIME) / maxf(COUNTER_CHARGE_TIME - COUNTER_HIT2_TIME, 0.01), 0.0, 1.0)
						sample_t = lerpf(0.54, 0.34, sub_c)
					elif ct < COUNTER_HIT3_TIME:
						var sub3 := clampf((ct - COUNTER_CHARGE_TIME) / maxf(COUNTER_HIT3_TIME - COUNTER_CHARGE_TIME, 0.01), 0.0, 1.0)
						sample_t = lerpf(0.34, 0.56, sub3)
					else:
						var rec_u := clampf((ct - COUNTER_HIT3_TIME) / maxf(COUNTER_DURATION - COUNTER_HIT3_TIME, 0.01), 0.0, 1.0)
						sample_t = lerpf(0.56, 0.90, rec_u)
					var tq: Quaternion = thrust_src.rotation_track_interpolate(t_idx, sample_t).normalized()
					var iq := idle_q if tq.dot(idle_q) >= 0.0 else -idle_q
					out_q = tq.slerp(iq, smoothstep(0.74, 0.98, u_b)).normalized()
				else:
					out_q = idle_q
				if has_prev_q and prev_q.dot(out_q) < 0.0:
					out_q = -out_q
				prev_q = out_q
				has_prev_q = true
				dst.rotation_track_insert_key(new_idx, dst_t, out_q)

			elif t_type == Animation.TYPE_SCALE_3D:
				dst.scale_track_insert_key(new_idx, dst_t, thrust_src.scale_track_interpolate(t_idx, 0.50))

	# 精准校正右臂与持剑手腕：
	# - 0.00..0.22s：斜举直剑身前护架姿态（防扭曲、辨识度清晰）
	# - 1.38..1.88s：金芒·破阵直刺段右臂笔直平伸、直剑水平直指正前方 -Z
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
				var up_local: Quaternion = dst.rotation_track_interpolate(track_map["R_Upperarm"], t).normalized()
				var fore_local: Quaternion = dst.rotation_track_interpolate(track_map["R_Forearm"], t).normalized()
				var hand_local: Quaternion = dst.rotation_track_interpolate(track_map["R_Hand"], t).normalized()

				# 迎击护架姿态权重（0.00..0.22s，进入左置蓄势前柔和松开）
				var w_guard := smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.20, 0.36, t))
				# 破阵连刺平伸权重（三段连刺与尾段重爆保持笔直平刺 -Z，随后平稳收剑）
				var w_thrust := smoothstep(COUNTER_CLIP_START + 0.05, COUNTER_CLIP_START + 0.10, t) * (
					1.0 - smoothstep(COUNTER_CLIP_START + 0.44, COUNTER_CLIP_START + 0.58, t)
				)

				if w_guard > 0.01:
					var g_up := WuxiaDodgeBuilder.make_arm_basis(Vector3(0.24, -0.34, -0.91).normalized(), Vector3.UP, false)
					var g_fore := WuxiaDodgeBuilder.make_arm_basis(Vector3(-0.36, 0.36, -0.86).normalized(), Vector3.UP, false)
					var g_hand := WuxiaDodgeBuilder.make_rhand_basis(Vector3(-0.42, 0.64, -0.64).normalized(), Vector3(0.84, 0.40, -0.36).normalized())
					up_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Upperarm"], t, clav_g, g_up, 0.90 * w_guard)
					var up_g := clav_g * Basis(up_local)
					fore_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Forearm"], t, up_g, g_fore, 0.92 * w_guard)
					var fore_g := up_g * Basis(fore_local)
					hand_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Hand"], t, fore_g, g_hand, 0.94 * w_guard)
				elif w_thrust > 0.01:
					var l_up := WuxiaDodgeBuilder.make_arm_basis(Vector3(-0.06, 0.03, -0.997).normalized(), Vector3.UP, false)
					var l_fore := WuxiaDodgeBuilder.make_arm_basis(Vector3(-0.01, 0.02, -0.999).normalized(), Vector3.UP, false)
					var l_hand := WuxiaDodgeBuilder.make_rhand_basis(Vector3(0.0, 0.015, -1.0).normalized(), Vector3(0.0, 1.0, 0.0))
					up_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Upperarm"], t, clav_g, l_up, 0.96 * w_thrust)
					var up_g := clav_g * Basis(up_local)
					fore_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Forearm"], t, up_g, l_fore, 0.96 * w_thrust)
					var fore_g := up_g * Basis(fore_local)
					hand_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Hand"], t, fore_g, l_hand, 0.98 * w_thrust)

				solved["R_Upperarm"].append(up_local)
				solved["R_Forearm"].append(fore_local)
				solved["R_Hand"].append(hand_local)

			for b in ["R_Upperarm", "R_Forearm", "R_Hand"]:
				var tr: int = track_map[b]
				for k in range(dst.track_get_key_count(tr) - 1, -1, -1):
					dst.track_remove_key(tr, k)
				var prev_r: Quaternion = solved[b][0]
				for k in kc:
					var q: Quaternion = solved[b][k]
					if k > 0 and prev_r.dot(q) < 0.0:
						q = -q
					dst.rotation_track_insert_key(tr, times[k], q)
					prev_r = q

	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var idle_clip: Animation = clips.get_animation("idle") if (clips != null and clips.has_animation("idle")) else null
	var skel: Skeleton3D = owner_combat.skeleton if "skeleton" in owner_combat else null
	var clip := _build_deflect_clip(SWORD_COMBO, THRUST_ANIM, idle_clip, skel)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.04, 0.14), STRAIGHT_SWORD_FX)

	# 挂载 AnimationNodeTimeSeek 以支持弹反成功瞬间无缝切入 0.62s「金芒·破阵直刺」段
	if one_shot_node != null:
		one_shot_node.sync = false
	var graph := tree.tree_root as AnimationNodeBlendTree
	var seek_name := ACTION + "_seek"
	seek_request_path = "parameters/%s/seek_request" % seek_name
	if graph != null and graph.has_node(ACTION) and graph.has_node(ACTION + "_clip") and not graph.has_node(seek_name):
		graph.add_node(seek_name, AnimationNodeTimeSeek.new())
		graph.disconnect_node(ACTION, 1)
		graph.connect_node(seek_name, 0, ACTION + "_clip")
		graph.connect_node(ACTION, 1, seek_name)

func try_cast(facing: Vector3) -> bool:
	# 冷却由 player_combat.deflect_cooldown_remaining 统一仲裁（0.9s，成功清零为 0.0s）
	cooldown_remaining = 0.0
	if not begin_cast(facing, 0.0, Vector2(-1.0, -1.0), direct_damage_multiplier, direct_stagger, direct_knockback, direct_hitstop, STEEL_TINT):
		return false
	phase = Phase.STANCE
	phase_elapsed = 0.0
	direct_whip_sfx_fired = false
	direct_hit_fired = false
	counter_hit_fired = false
	impact_hold_remaining = 0.0
	body.velocity.x = 0.0
	body.velocity.z = 0.0

	if not seek_request_path.is_empty():
		tree.set(seek_request_path, 0.0)
		tree.advance(0.0)

	if effects != null:
		if effects.has_method("clear_active_vfx"):
			effects.clear_active_vfx()
		if "element_type" in effects:
			effects.element_type = element_type
		if effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)

	# 迎击起手：干脆架剑声 + 全武器统一白金鎏金招架闪芒（清晰提示 0.22s 精准弹反窗口）
	CombatSFX.play(self, &"ult_moon_sheathe", 1.28, -9.5, 0.02)
	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		var glint_pos := body.global_position + Vector3.UP * 1.15 + direction * 0.56
		VFX.spawn_deflect_stance_glint(body.get_parent(), glint_pos, direction, 0.95)
	return true

func on_deflect_parry_success(attacker: Node, _clash_point: Vector3, is_projectile: bool, clash_hitstop: float = 0.11) -> void:
	if not active or phase != Phase.STANCE:
		return
	if attacker is Node3D and is_instance_valid(attacker) and not is_projectile:
		var to_atk: Vector3 = (attacker as Node3D).global_position - body.global_position
		to_atk.y = 0.0
		if to_atk.length_squared() > 0.01:
			direction = to_atk.normalized()
			body.visual.rotation.y = atan2(-direction.x, -direction.z)
	body.velocity.x = 0.0
	body.velocity.z = 0.0
	phase = Phase.PARRY_SUCCESS
	phase_elapsed = 0.0
	impact_hold_remaining = clash_hitstop
	_counter_target = null
	_counter_lunge_remaining = 0.0
	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(false)

func trigger_deflect_counter(attacker: Node, _clash_point: Vector3, is_projectile: bool, clash_hitstop: float = 0.0) -> bool:
	# 支持在弹反成功短定势中或恢复自由后的追击窗口内由玩家主动按鼠标左键触发
	var target_node: Node3D = null
	if attacker is Node3D and is_instance_valid(attacker) and not is_projectile:
		target_node = attacker as Node3D
	elif combat != null and combat.has_method("find_combat_assist_target"):
		var cur_fwd: Vector3 = -body.visual.global_basis.z if is_instance_valid(body) and is_instance_valid(body.visual) else Vector3.FORWARD
		target_node = combat.find_combat_assist_target(5.5, 110.0, cur_fwd)

	var facing: Vector3 = direction if direction.length_squared() > 0.001 else (-body.visual.global_basis.z if is_instance_valid(body) and is_instance_valid(body.visual) else Vector3.FORWARD)
	facing.y = 0.0
	if target_node != null:
		var to_atk: Vector3 = target_node.global_position - body.global_position
		to_atk.y = 0.0
		if to_atk.length_squared() > 0.01:
			facing = to_atk.normalized()
	facing = facing.normalized() if facing.length_squared() > 0.0001 else Vector3.FORWARD

	if not active:
		cooldown_remaining = 0.0
		if not begin_cast(facing, 0.0, Vector2(-1.0, -1.0), counter_damage_multiplier, counter_stagger, counter_knockback, counter_hitstop, GOLD_TINT):
			return false
	else:
		direction = facing
		body.visual.rotation.y = atan2(-direction.x, -direction.z)

	body.velocity.x = 0.0
	body.velocity.z = 0.0
	phase = Phase.COUNTER
	phase_elapsed = 0.0
	counter_hit1_fired = false
	counter_hit2_fired = false
	counter_charge_glint_fired = false
	counter_hit_fired = false
	counter_lunge_ghost_fired = false
	hit_pending = false
	hit_confirmed = false
	impact_hold_remaining = clash_hitstop
	_counter_target = target_node
	_counter_lunge_remaining = 0.0
	if target_node != null:
		var planar_dist: float = Vector2(target_node.global_position.x - body.global_position.x, target_node.global_position.z - body.global_position.z).length()
		if planar_dist > COUNTER_LUNGE_STOP_DIST and planar_dist <= 5.6:
			_counter_lunge_remaining = clampf(planar_dist - COUNTER_LUNGE_STOP_DIST, 0.0, COUNTER_LUNGE_MAX_DIST)

	if not seek_request_path.is_empty():
		tree.set(seek_request_path, COUNTER_CLIP_START)
		tree.advance(0.0)

	if combat != null and combat.has_method("record_executed_skill"):
		combat.record_executed_skill(self, body.global_position, direction)
		if "last_executed_skill_record" in combat:
			combat.last_executed_skill_record["is_deflect_counter"] = true
			combat.last_executed_skill_record["deflect_branch"] = &"counter"

	CombatSFX.play(self, &"ult_moon_sheathe", 1.24, -7.5, 0.015)
	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
			Color(0.24, 0.17, 0.05), GOLD_TINT, 0.26, 3.2)
	return true

func _begin_direct_slash() -> void:
	phase = Phase.DIRECT_SLASH
	phase_elapsed = 0.0
	direct_whip_sfx_fired = false
	direct_hit_fired = false
	body.velocity.x = 0.0
	body.velocity.z = 0.0
	CombatSFX.play(self, &"attack_light_swing", 0.96, -6.5, 0.02)

func _fire_direct_slash_hit() -> void:
	# 分支 A：原地斜撩（0.85x，顿帧 30ms，完全由实时贴剑银白刀光拖尾表现，不叠加错位静态弧光）
	var world := body.get_world_3d()
	if world == null:
		return
	var center := body.global_position + Vector3.UP * 1.04 + direction * 1.18
	direct_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var dmg := float(weapon.damage) * direct_damage_multiplier
	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(direct_query):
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

	impact_hold_remaining = direct_hitstop
	CombatSFX.play(self, &"attack_hit_heavy", 1.10, -2.6, 0.02)
	var right := direction.cross(Vector3.UP).normalized()
	var sweep := (Vector3.UP * 0.78 + right * 0.48 + direction * 0.38).normalized()
	for t_node in targets:
		t_node.receive_hit(dmg)
		if direct_stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(direct_stagger)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, direct_knockback, direct_hitstop, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.04
		if effects != null:
			effects.impact(hit_point, direction, sweep, 1.05, false)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)

	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.34, 0.13, direction * 0.07, 0.42)

func _collect_pierce_targets(reach_len: float) -> Array[Node3D]:
	var world := body.get_world_3d()
	if world == null:
		return []
	pierce_shape.size = Vector3(1.85, 2.25, reach_len)
	var center := body.global_position + Vector3.UP * 1.06 + direction * (reach_len * 0.5 + 0.15)
	pierce_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(pierce_query):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid := target.get_instance_id()
		if seen.has(tid):
			continue
		seen[tid] = true
		targets.append(target as Node3D)
	return targets

func _fire_counter_flurry_stab(stage_idx: int) -> void:
	# 前两段极速穿刺（25% + 25%）：音高递进清脆穿刺、短顿帧 30ms、白金刺芒、小幅受击抽搐不推远
	var pitch_boost: float = 1.14 if stage_idx == 1 else 1.28
	var share: float = COUNTER_HIT1_SHARE if stage_idx == 1 else COUNTER_HIT2_SHARE
	CombatSFX.play(self, &"sfx_pierce_thrust", pitch_boost, -2.4, 0.015)

	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		var right := direction.cross(Vector3.UP).normalized()
		var side_off: float = 0.12 if stage_idx == 1 else -0.12
		var start_pos := body.global_position + Vector3.UP * (1.04 + (0.06 if stage_idx == 2 else -0.02)) + right * side_off + direction * 0.35
		VFX.spawn_pierce_beam(body.get_parent(), start_pos, direction, {
			"deflect_gold": true,
			"length": 3.4 if stage_idx == 1 else 3.8,
			"width": 0.22 if stage_idx == 1 else 0.26,
			"advance": 0.40,
			"duration": 0.22,
			"core_hdr": 5.2 if stage_idx == 1 else 5.8,
			"edge_hdr": 2.2,
			"streak_density": 18.0,
			"with_cone_ring": false,
		})
		if stage_idx == 2:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.24, 0.17, 0.05), GOLD_TINT, 0.20, 3.0)

	var targets := _collect_pierce_targets(3.6)
	var hit_any := not targets.is_empty()
	if hit_any:
		impact_hold_remaining = COUNTER_FLURRY_HITSTOP
		CombatSFX.play(self, &"attack_hit_light", pitch_boost, -2.0, 0.015)
		CombatSFX.play(self, &"sfx_deflect_gold", pitch_boost + 0.06, -8.5, 0.01)
		var dmg := float(weapon.damage) * counter_damage_multiplier * share
		var kb := 0.22 if stage_idx == 1 else 0.28
		var stg := 0.36 if stage_idx == 1 else 0.42
		for t_node in targets:
			t_node.receive_hit(dmg)
			if t_node.has_method("apply_stagger"):
				t_node.apply_stagger(stg)
			if t_node.has_method("apply_hit_reaction"):
				t_node.apply_hit_reaction(direction, kb, COUNTER_FLURRY_HITSTOP, GOLD_TINT)
			var hit_point := t_node.global_position + Vector3.UP * (1.02 + (0.08 if stage_idx == 2 else -0.04))
			if effects != null:
				effects.impact(hit_point, direction, direction, 1.08 if stage_idx == 1 else 1.20, true)
			if DisplayServer.get_name() != "headless" and body.get_parent() != null:
				VFX.spawn_deflect_gold_dual_starburst(body.get_parent(), hit_point, direction, 0.68 if stage_idx == 1 else 0.80)
			report_skill_hit(t_node, dmg)
			hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)

	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.38 if hit_any else 0.18, 0.09, direction * 0.07, 0.45)

func _fire_counter_pierce_hit() -> void:
	# 第三段尾段穿心重爆（50%）：厚重深顿帧 120ms、放大版白金穿透斩光爆发、强力击退与长硬直、剑鸣 + 气爆低音
	CombatSFX.play(self, &"skill_energy_thrust", 1.06, -0.8, 0.015)
	CombatSFX.play(self, &"attack_heavy_swing", 1.04, -1.2, 0.015)

	if effects != null and effects.has_method("spawn_deflect_gold_pierce"):
		effects.spawn_deflect_gold_pierce(body.global_position, direction, COUNTER_PIERCE_LENGTH)
	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
			Color(0.30, 0.21, 0.05), GOLD_TINT, 0.28, 3.8)

	var targets := _collect_pierce_targets(COUNTER_PIERCE_LENGTH)
	var dmg := float(weapon.damage) * counter_damage_multiplier * COUNTER_HIT3_SHARE
	var hit_any := not targets.is_empty()
	if hit_any:
		impact_hold_remaining = COUNTER_FINISHER_HITSTOP
		# 音效分层：清越剑鸣 + 贯穿重击 + 气爆低音
		CombatSFX.play(self, &"attack_hit_heavy", 0.98, -0.2, 0.015)
		CombatSFX.play(self, &"sfx_heavy_slam_impact", 0.92, -2.6, 0.015)
		CombatSFX.play(self, &"sfx_deflect_gold", 1.15, -5.2, 0.012)
		for t_node in targets:
			t_node.receive_hit(dmg)
			if t_node.has_method("apply_heavy_blast_knockback"):
				t_node.apply_heavy_blast_knockback(direction, counter_knockback, counter_stagger, COUNTER_FINISHER_HITSTOP, GOLD_TINT, 18.0)
				if combat != null and combat.has_method("apply_deflect_suppression"):
					combat.apply_deflect_suppression(t_node, direction, counter_stagger, 0.0, COUNTER_FINISHER_HITSTOP, counter_posture_damage)
			elif combat != null and combat.has_method("apply_deflect_suppression"):
				combat.apply_deflect_suppression(t_node, direction, counter_stagger, counter_knockback, COUNTER_FINISHER_HITSTOP, counter_posture_damage)
			else:
				if t_node.has_method("apply_stagger"):
					t_node.apply_stagger(counter_stagger)
				if t_node.has_method("apply_hit_reaction"):
					t_node.apply_hit_reaction(direction, counter_knockback, COUNTER_FINISHER_HITSTOP, GOLD_TINT)
			var hit_point := t_node.global_position + Vector3.UP * 1.06
			if effects != null:
				effects.impact(hit_point, direction, direction, 1.56, true)
			if DisplayServer.get_name() != "headless" and body.get_parent() != null:
				VFX.spawn_deflect_gold_dual_starburst(body.get_parent(), hit_point, direction, 1.24)
			report_skill_hit(t_node, dmg)
			hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)

	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.96 if hit_any else 0.42, 0.24, direction * 0.20, 1.28 if hit_any else 0.48)
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-5.4 if hit_any else -2.0, 0.025, 0.24)

func step(delta: float) -> void:
	var held := minf(impact_hold_remaining, delta)
	impact_hold_remaining -= held
	var step_delta := delta - held
	if step_delta <= 0.0:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		return

	# 起手 0.00s~0.08s 贴身瞬步（高速贴近被弹反目标，贴近即停绝不穿模）；其余阶段严格锁零水平速度
	if phase == Phase.COUNTER and _counter_lunge_remaining > 0.0 and phase_elapsed < COUNTER_LUNGE_END:
		var move_dir: Vector3 = direction
		if is_instance_valid(_counter_target):
			var to_t: Vector3 = _counter_target.global_position - body.global_position
			to_t.y = 0.0
			var cur_dist: float = to_t.length()
			if cur_dist <= COUNTER_LUNGE_STOP_DIST:
				_counter_lunge_remaining = 0.0
			elif cur_dist > 0.01:
				move_dir = to_t / cur_dist
				direction = move_dir
				body.visual.rotation.y = atan2(-direction.x, -direction.z)
				_counter_lunge_remaining = minf(_counter_lunge_remaining, maxf(0.0, cur_dist - COUNTER_LUNGE_STOP_DIST))
		var lunge_step: float = minf(_counter_lunge_remaining, step_delta * 30.0)
		_counter_lunge_remaining = maxf(0.0, _counter_lunge_remaining - lunge_step)
		body.velocity.x = move_dir.x * (lunge_step / maxf(step_delta, 0.0001))
		body.velocity.z = move_dir.z * (lunge_step / maxf(step_delta, 0.0001))
		if not body.is_on_floor():
			body.velocity.y -= 9.8 * step_delta
		else:
			body.velocity.y = 0.0
		body.move_and_slide()
		if not counter_lunge_ghost_fired and phase_elapsed >= 0.035 and DisplayServer.get_name() != "headless" and body.get_parent() != null:
			counter_lunge_ghost_fired = true
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.24, 0.17, 0.05), GOLD_TINT, 0.22, 3.2)
	else:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		if not body.is_on_floor():
			body.velocity.y -= 9.8 * step_delta
			body.move_and_slide()
		else:
			body.velocity.y = 0.0

	if phase == Phase.STANCE:
		var remain := STANCE_DURATION - phase_elapsed
		var step_t := minf(remain, step_delta)
		if step_t > 0.0:
			advance_attack(step_t)
			phase_elapsed += step_t
		if phase_elapsed >= STANCE_DURATION - 0.0001:
			_begin_direct_slash()
			var leftover := step_delta - step_t
			if leftover > 0.0:
				_step_direct_slash(leftover)
	elif phase == Phase.DIRECT_SLASH:
		_step_direct_slash(step_delta)
	elif phase == Phase.PARRY_SUCCESS:
		_step_parry_success(step_delta)
	elif phase == Phase.COUNTER:
		_step_counter(step_delta)

func _step_parry_success(step_delta: float) -> void:
	# 弹反成功短定势：播完后直接平滑恢复自由状态，绝不自动触发弹反攻击
	phase_elapsed += step_delta
	tree.advance(0.0)
	if phase_elapsed >= PARRY_SUCCESS_DURATION:
		phase = Phase.IDLE
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		end_cast(true, 0.10)

func _step_direct_slash(step_delta: float) -> void:
	var remain := DIRECT_DURATION - phase_elapsed
	var step_t := minf(remain, step_delta)
	if step_t > 0.0:
		advance_attack(step_t)
		phase_elapsed += step_t

	if effects != null and effects.has_method("set_blade_trail"):
		var trail_on := phase_elapsed >= DIRECT_TRAIL_START and phase_elapsed <= DIRECT_TRAIL_END
		var whip_u := clampf((phase_elapsed - 0.34) / 0.22, 0.0, 1.0)
		var trail_hdr := lerpf(3.0, 4.8, whip_u)
		effects.set_blade_trail(trail_on, 0.26, trail_hdr, Color(-1, -1, -1), false)

	if not direct_whip_sfx_fired and phase_elapsed >= DIRECT_WHIP_SFX_TIME:
		direct_whip_sfx_fired = true
		CombatSFX.play(self, &"attack_heavy_swing", 1.12, -2.6, 0.02)

	if not direct_hit_fired and phase_elapsed >= DIRECT_HIT_TIME:
		direct_hit_fired = true
		_fire_direct_slash_hit()

	if phase_elapsed >= DIRECT_DURATION - 0.0001:
		if effects != null and effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
		phase = Phase.IDLE
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		end_cast(true)
		var extra := maxf(0.0, step_delta - step_t)
		if extra > 0.0:
			tree.advance(extra)

func _step_counter(step_delta: float) -> void:
	var remain := COUNTER_DURATION - phase_elapsed
	var step_t := minf(remain, step_delta)
	if step_t > 0.0:
		advance_attack(step_t)
		phase_elapsed += step_t

	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(phase_elapsed >= COUNTER_TRAIL_START and phase_elapsed <= COUNTER_TRAIL_END, 0.30, 5.8, Color(-1, -1, -1), true)

	if not counter_hit1_fired and phase_elapsed >= COUNTER_HIT1_TIME:
		counter_hit1_fired = true
		_fire_counter_flurry_stab(1)

	if not counter_hit2_fired and phase_elapsed >= COUNTER_HIT2_TIME:
		counter_hit2_fired = true
		_fire_counter_flurry_stab(2)

	if not counter_charge_glint_fired and phase_elapsed >= COUNTER_CHARGE_TIME:
		counter_charge_glint_fired = true
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			VFX.spawn_deflect_gold_dual_starburst(body.get_parent(), body.global_position + Vector3.UP * 1.08 + direction * 0.72, direction, 0.72)

	if not counter_hit_fired and phase_elapsed >= COUNTER_HIT3_TIME:
		counter_hit_fired = true
		_fire_counter_pierce_hit()

	if phase_elapsed >= COUNTER_DURATION - 0.0001:
		if effects != null and effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
		phase = Phase.IDLE
		_counter_target = null
		_counter_lunge_remaining = 0.0
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		end_cast(true)
		var extra := maxf(0.0, step_delta - step_t)
		if extra > 0.0:
			tree.advance(extra)

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	impact_hold_remaining = 0.0
	phase = Phase.IDLE
	phase_elapsed = 0.0
	counter_hit1_fired = false
	counter_hit2_fired = false
	counter_charge_glint_fired = false
	counter_hit_fired = false
	counter_lunge_ghost_fired = false
	_counter_target = null
	_counter_lunge_remaining = 0.0
	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(false)
	if body != null:
		if preserve_momentum:
			body.velocity.y = 0.0
		else:
			body.velocity.x = 0.0
			body.velocity.z = 0.0
	end_cast(true, fadeout_time)
