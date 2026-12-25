extends "res://scripts/combat/active_sword_skill.gd"

## 玄铁长刀右键弹反击（Long Blade Deflect Counter，全程原地零位移）：
## - 0.00s ~ 0.22s（迎击架势 / 精准弹反窗口）：
##   原地沉身横刀斜架迎击，触发全武器统一的白金鎏金招架闪芒与护锋环，水平位移严格为 0。
## - 分支 A（未弹到 — 原地纳刀平横斩）：
##   倍率 0.9x，顿帧 35ms，前半段沉稳起挥、后半截加速重斩，全程由宽幅冷钢水墨实时刀光贴刃拉出（零金光），
##   收招前附带纯 idle 缓冲段，杜绝多余抬手。
## - 分支 B（弹反成功 — 「金弧·逆刃断月」）：
##   承接 110ms 金白拼刀重顿帧与 0.45s 反击无敌/霸体，原地极速拔刀反撩，挥出一道 240° 宽幅白金鎏金水墨半月刀光
##   （倍率 2.4x，顿帧 85ms，强击退与高额削韧/架势削减，水平位移 0）；出伤后立刻开放 dodge / skill / move / deflect 取消。

const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")
const LONG_BLADE_FX := preload("res://scripts/combat/long_blade_skill_effects.gd")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")
const KATANA_COMBO := preload("res://assets/animations/long_blade/long_blade_katana_combo.tres")

const ACTION := "long_blade_deflect"
const CLIP_LENGTH := 2.80
const STANCE_DURATION := 0.22

# 分支 A（未弹到：0.22s ~ 1.06s，持续 0.84s；1.06s ~ 1.42s 纯 idle 缓冲段）
const DIRECT_DURATION := 0.84
const DIRECT_WHIP_SFX_TIME := 0.36
const DIRECT_HIT_TIME := 0.48
const DIRECT_TRAIL_START := 0.18
const DIRECT_TRAIL_END := 0.62

# 分支 B（居合一闪 -> 延时二段斩爆：1.42s ~ 2.08s，总时长 0.66s；2.08s ~ 2.80s 纯 idle 缓冲段）
const COUNTER_CLIP_START := 1.42
const COUNTER_DURATION := 0.66
const COUNTER_SHEATHE_END := 0.09
const COUNTER_HIT_TIME := 0.16
const COUNTER_TRAIL_START := 0.08
const COUNTER_TRAIL_END := 0.42
const COUNTER_ARC_DEG := 240.0
const COUNTER_RADIUS := 3.8
const COUNTER_SLASH_HITSTOP := 0.100
const COUNTER_BURST_DELAY_REAL := 0.145
const COUNTER_BURST_HITSTOP := 0.070
const COUNTER_SLASH_SHARE := 0.45
const COUNTER_BURST_SHARE := 0.55
const PARRY_SUCCESS_DURATION: float = 0.26
const COUNTER_LUNGE_MAX_DIST: float = 2.95
const COUNTER_LUNGE_STOP_DIST: float = 1.30

const STEEL_TINT := Color(0.92, 0.96, 1.0)
const GOLD_TINT := VFX.DEFLECT_GOLD_CORE_COLOR

enum Phase { IDLE, STANCE, DIRECT_SLASH, PARRY_SUCCESS, COUNTER }

@export_range(0.4, 1.8, 0.05) var direct_damage_multiplier := 0.9
@export_range(0.0, 0.10, 0.005) var direct_hitstop := 0.035
@export_range(0.0, 1.0, 0.02) var direct_stagger := 0.28
@export_range(0.0, 3.5, 0.1) var direct_knockback := 1.35

@export_range(1.2, 4.5, 0.1) var counter_damage_multiplier := 2.4
@export_range(0.0, 0.20, 0.005) var counter_hitstop := 0.100
@export_range(0.3, 2.0, 0.05) var counter_stagger := 1.35
@export_range(1.0, 7.0, 0.1) var counter_knockback := 5.6
@export_range(20.0, 160.0, 5.0) var counter_posture_damage := 75.0

var phase := Phase.IDLE
var phase_elapsed := 0.0
var direct_whip_sfx_fired := false
var direct_hit_fired := false
var counter_sheathe_glint_fired := false
var counter_hit_fired := false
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
var counter_shape := CylinderShape3D.new()
var counter_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"

	stance_cancel_profile = CancelProfile.create(0.06, INF, INF, INF, false, Vector2.ZERO, INF)
	direct_cancel_profile = CancelProfile.create(0.52, 0.56, 0.54, 0.60, false, Vector2.ZERO, INF)
	parry_success_cancel_profile = CancelProfile.create(0.0, 0.0, 0.0, 0.14, false, Vector2(0.0, 0.45), 0.0)
	counter_cancel_profile = CancelProfile.create(0.0, 0.34, 0.38, 0.36, false, Vector2(0.0, 0.70), 0.34)

	# 分支 A 原地纳刀平横斩宽幅判定盒
	direct_shape.size = Vector3(3.15, 2.20, 2.75)
	direct_query.shape = direct_shape
	direct_query.collision_mask = 4

	# 分支 B 金弧·逆刃断月 240° 宽幅扇面圆柱初筛
	counter_shape.radius = COUNTER_RADIUS
	counter_shape.height = 2.40
	counter_query.shape = counter_shape
	counter_query.collision_mask = 4

func get_skill_id() -> StringName:
	if phase == Phase.COUNTER:
		return &"long_blade_deflect_counter"
	return &"long_blade_deflect"

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(0.52, 0.56, 0.54, 0.60, false, Vector2.ZERO, INF)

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

static func _build_deflect_clip(src: Animation, idle_src: Animation, skel: Skeleton3D) -> Animation:
	# 合成长刀三段原地无位移剪辑（严格锁零 Hip 水平 XZ，节奏沉稳舒展、后半截发力）：
	# - 0.00..0.22s：沉身横刀迎击架势
	# - 0.22..1.06s：分支 A 原地纳刀平横斩（取 katana 第 1 段 0.08..0.36 平横抽斩 + ease-in 重斩曲线，落回 idle）
	# - 1.06..1.42s：纯 idle 缓冲段（杜绝淡出串帧与多余抬手）
	# - 1.42..2.50s：分支 B 金弧·逆刃断月（取 katana 第 4 段 1.82..2.56 拔刀大弧反撩 + 沉稳纳刀回正）
	# - 2.50..2.80s：纯 idle 缓冲段
	var dst := Animation.new()
	dst.length = CLIP_LENGTH
	dst.loop_mode = Animation.LOOP_NONE

	var idle_tracks := {}
	if idle_src != null:
		for i in range(idle_src.get_track_count()):
			idle_tracks["%d|%s" % [idle_src.track_get_type(i), String(idle_src.track_get_path(i))]] = i

	const STEPS := 140
	const DIRECT_END := STANCE_DURATION + DIRECT_DURATION
	const COUNTER_END := COUNTER_CLIP_START + COUNTER_DURATION
	for t_idx in range(src.get_track_count()):
		var t_type := src.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var path := src.track_get_path(t_idx)
		var path_str := String(path)
		var bone_name := path_str.get_slice(":", 1) if path_str.contains(":") else path_str
		var key := "%d|%s" % [t_type, path_str]
		var i_idx: int = int(idle_tracks.get(key, -1))

		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, path)
		dst.track_set_interpolation_type(new_idx, src.track_get_interpolation_type(t_idx))

		var lock_xz := _is_root_or_hip_bone(bone_name)
		var prev_q := Quaternion.IDENTITY
		var has_prev_q := false

		for s in range(STEPS + 1):
			var dst_t := (float(s) / float(STEPS)) * CLIP_LENGTH
			if t_type == Animation.TYPE_POSITION_3D:
				var idle_p: Vector3 = idle_src.position_track_interpolate(i_idx, 0.0) if i_idx >= 0 else src.position_track_interpolate(t_idx, 0.0)
				var out_p := idle_p
				if dst_t <= STANCE_DURATION:
					var u := smoothstep(0.0, 0.12, dst_t)
					var guard_p: Vector3 = src.position_track_interpolate(t_idx, 0.06)
					out_p = idle_p.lerp(guard_p, u * 0.72)
					if lock_xz:
						out_p.x = idle_p.x
						out_p.z = idle_p.z
						out_p.y = idle_p.y - 0.048 * u
				elif dst_t <= DIRECT_END:
					var u_a := clampf((dst_t - STANCE_DURATION) / DIRECT_DURATION, 0.0, 1.0)
					var swing_u := clampf((u_a - 0.20) / 0.48, 0.0, 1.0)
					var heavy_u := pow(swing_u, 1.55)
					var slash_t := lerpf(0.08, 0.36, heavy_u)
					var slash_p: Vector3 = src.position_track_interpolate(t_idx, slash_t)
					out_p = slash_p.lerp(idle_p, smoothstep(0.76, 0.98, u_a))
					if lock_xz:
						out_p.x = idle_p.x
						out_p.z = idle_p.z
						var dip := sin(clampf(u_a / 0.80, 0.0, 1.0) * PI)
						out_p.y = idle_p.y - 0.040 * dip
				elif dst_t < COUNTER_CLIP_START:
					out_p = idle_p
				elif dst_t <= COUNTER_END:
					var ct := dst_t - COUNTER_CLIP_START
					var u_b := clampf(ct / COUNTER_DURATION, 0.0, 1.0)
					var sample_t := 1.82
					if ct < COUNTER_HIT_TIME:
						sample_t = lerpf(1.82, 2.02, clampf(ct / maxf(COUNTER_HIT_TIME, 0.01), 0.0, 1.0))
					elif ct < 0.56:
						var sweep_u := clampf((ct - COUNTER_HIT_TIME) / 0.34, 0.0, 1.0)
						sample_t = lerpf(2.02, 2.38, 1.0 - pow(1.0 - sweep_u, 2.0))
					else:
						var rec_u := clampf((ct - 0.56) / maxf(COUNTER_DURATION - 0.56, 0.01), 0.0, 1.0)
						sample_t = lerpf(2.38, 2.58, rec_u)
					var cp: Vector3 = src.position_track_interpolate(t_idx, sample_t)
					out_p = cp.lerp(idle_p, smoothstep(0.72, 0.98, u_b))
					if lock_xz:
						out_p.x = idle_p.x
						out_p.z = idle_p.z
						var sink := 1.0 - smoothstep(0.62, 0.98, u_b)
						out_p.y = idle_p.y - 0.068 * sink
				else:
					out_p = idle_p
				dst.position_track_insert_key(new_idx, dst_t, out_p)

			elif t_type == Animation.TYPE_ROTATION_3D:
				var idle_q: Quaternion = (idle_src.rotation_track_interpolate(i_idx, 0.0) if i_idx >= 0 else src.rotation_track_interpolate(t_idx, 0.0)).normalized()
				var guard_q: Quaternion = src.rotation_track_interpolate(t_idx, 0.06).normalized()
				var out_q := idle_q
				if dst_t <= STANCE_DURATION:
					var u := smoothstep(0.0, 0.12, dst_t)
					var gq := guard_q if idle_q.dot(guard_q) >= 0.0 else -guard_q
					out_q = idle_q.slerp(gq, u * 0.78).normalized()
				elif dst_t <= DIRECT_END:
					var u_a := clampf((dst_t - STANCE_DURATION) / DIRECT_DURATION, 0.0, 1.0)
					var swing_u := clampf((u_a - 0.20) / 0.48, 0.0, 1.0)
					var heavy_u := pow(swing_u, 1.55)
					var slash_t := lerpf(0.08, 0.36, heavy_u)
					var slash_q: Quaternion = src.rotation_track_interpolate(t_idx, slash_t).normalized()
					var start_blend := smoothstep(0.0, 0.20, u_a)
					var sq := slash_q if guard_q.dot(slash_q) >= 0.0 else -slash_q
					var mid_q := guard_q.slerp(sq, start_blend).normalized()
					var iq := idle_q if mid_q.dot(idle_q) >= 0.0 else -idle_q
					out_q = mid_q.slerp(iq, smoothstep(0.76, 0.98, u_a)).normalized()
				elif dst_t < COUNTER_CLIP_START:
					out_q = idle_q
				elif dst_t <= COUNTER_END:
					var ct := dst_t - COUNTER_CLIP_START
					var u_b := clampf(ct / COUNTER_DURATION, 0.0, 1.0)
					var sample_t := 1.82
					if ct < COUNTER_HIT_TIME:
						sample_t = lerpf(1.82, 2.02, clampf(ct / maxf(COUNTER_HIT_TIME, 0.01), 0.0, 1.0))
					elif ct < 0.56:
						var sweep_u := clampf((ct - COUNTER_HIT_TIME) / 0.34, 0.0, 1.0)
						sample_t = lerpf(2.02, 2.38, 1.0 - pow(1.0 - sweep_u, 2.0))
					else:
						var rec_u := clampf((ct - 0.56) / maxf(COUNTER_DURATION - 0.56, 0.01), 0.0, 1.0)
						sample_t = lerpf(2.38, 2.58, rec_u)
					var cq: Quaternion = src.rotation_track_interpolate(t_idx, sample_t).normalized()
					var iq := idle_q if cq.dot(idle_q) >= 0.0 else -idle_q
					out_q = cq.slerp(iq, smoothstep(0.72, 0.98, u_b)).normalized()
				else:
					out_q = idle_q
				if has_prev_q and prev_q.dot(out_q) < 0.0:
					out_q = -out_q
				prev_q = out_q
				has_prev_q = true
				dst.rotation_track_insert_key(new_idx, dst_t, out_q)

			elif t_type == Animation.TYPE_SCALE_3D:
				dst.scale_track_insert_key(new_idx, dst_t, src.scale_track_interpolate(t_idx, 0.08))

	# 迎击架势段（0.00..0.22s）修正右臂横刀斜架身前，进入挥斩前柔和释放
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
				var w_guard := smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.20, 0.36, t))
				if w_guard > 0.01:
					var g_up := WuxiaDodgeBuilder.make_arm_basis(Vector3(0.26, -0.30, -0.92).normalized(), Vector3.UP, false)
					var g_fore := WuxiaDodgeBuilder.make_arm_basis(Vector3(-0.42, 0.30, -0.86).normalized(), Vector3.UP, false)
					var g_hand := WuxiaDodgeBuilder.make_rhand_basis(Vector3(-0.56, 0.54, -0.62).normalized(), Vector3(0.80, 0.44, -0.40).normalized())
					up_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Upperarm"], t, clav_g, g_up, 0.88 * w_guard)
					var up_g := clav_g * Basis(up_local)
					fore_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Forearm"], t, up_g, g_fore, 0.90 * w_guard)
					var fore_g := up_g * Basis(fore_local)
					hand_local = WuxiaDodgeBuilder.blend_local_rot(dst, track_map["R_Hand"], t, fore_g, g_hand, 0.92 * w_guard)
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
	var clip := _build_deflect_clip(KATANA_COMBO, idle_clip, skel)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.04, 0.14), LONG_BLADE_FX)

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

	# 迎击起手：纳刀横架轻鸣 + 全武器统一白金鎏金招架闪芒（清晰提示 0.22s 弹反窗口）
	CombatSFX.play(self, &"ult_moon_sheathe", 1.12, -8.5, 0.02)
	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		var glint_pos := body.global_position + Vector3.UP * 1.14 + direction * 0.62
		VFX.spawn_deflect_stance_glint(body.get_parent(), glint_pos, direction, 1.05)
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
	counter_sheathe_glint_fired = false
	counter_hit_fired = false
	hit_pending = false
	hit_confirmed = false
	impact_hold_remaining = clash_hitstop
	_counter_target = target_node
	_counter_lunge_remaining = 0.0
	if target_node != null:
		var planar_dist: float = Vector2(target_node.global_position.x - body.global_position.x, target_node.global_position.z - body.global_position.z).length()
		if planar_dist > COUNTER_LUNGE_STOP_DIST and planar_dist <= 5.4:
			_counter_lunge_remaining = clampf(planar_dist - COUNTER_LUNGE_STOP_DIST, 0.0, COUNTER_LUNGE_MAX_DIST)

	if not seek_request_path.is_empty():
		tree.set(seek_request_path, COUNTER_CLIP_START)
		tree.advance(0.0)

	if combat != null and combat.has_method("record_executed_skill"):
		combat.record_executed_skill(self, body.global_position, direction)
		if "last_executed_skill_record" in combat:
			combat.last_executed_skill_record["is_deflect_counter"] = true
			combat.last_executed_skill_record["deflect_branch"] = &"counter"

	CombatSFX.play(self, &"ult_moon_sheathe", 1.16, -7.0, 0.015)
	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
			Color(0.24, 0.17, 0.05), GOLD_TINT, 0.28, 3.4)
	return true

func _begin_direct_slash() -> void:
	phase = Phase.DIRECT_SLASH
	phase_elapsed = 0.0
	direct_whip_sfx_fired = false
	direct_hit_fired = false
	body.velocity.x = 0.0
	body.velocity.z = 0.0
	CombatSFX.play(self, &"attack_light_swing", 0.90, -6.0, 0.02)

func _fire_direct_slash_hit() -> void:
	# 分支 A：原地纳刀平横斩（0.9x，顿帧 35ms，纯冷钢水墨实时刀光，零金光）
	var world := body.get_world_3d()
	if world == null:
		return
	var center := body.global_position + Vector3.UP * 1.04 + direction * 1.32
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
	CombatSFX.play(self, &"attack_hit_heavy", 1.04, -2.6, 0.02)
	var right := direction.cross(Vector3.UP).normalized()
	for t_node in targets:
		t_node.receive_hit(dmg)
		if direct_stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(direct_stagger)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, direct_knockback, direct_hitstop, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.04
		if effects != null:
			effects.impact(hit_point, direction, right, 1.15, false)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)

	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.36, 0.14, direction * 0.08, 0.45)

func _fire_counter_crescent_hit() -> void:
	# 第一段：高速居合一闪（45% 伤害，重顿帧 100ms，横向镜头鞭甩微震，先定住敌人暂不击飞，埋下延时二段刀气裂爆）
	CombatSFX.play(self, &"attack_heavy_swing", 1.06, -0.8, 0.015)
	CombatSFX.play(self, &"ult_moon_sheathe", 1.32, -4.2, 0.015)

	if effects != null and effects.has_method("spawn_deflect_gold_crescent"):
		effects.spawn_deflect_gold_crescent(body.global_position, direction)
	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
			Color(0.28, 0.19, 0.04), GOLD_TINT, 0.28, 3.8)

	var world := body.get_world_3d()
	if world == null:
		return
	var center := body.global_position + Vector3.UP * 1.05
	counter_query.transform = Transform3D(Basis.IDENTITY, center)
	var min_dot := cos(deg_to_rad(COUNTER_ARC_DEG * 0.5))
	var slash_dmg := float(weapon.damage) * counter_damage_multiplier * COUNTER_SLASH_SHARE
	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(counter_query):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid := target.get_instance_id()
		if seen.has(tid):
			continue
		var t_node := target as Node3D
		var to_t := t_node.global_position - body.global_position
		to_t.y = 0.0
		if to_t.length_squared() > 0.30 and direction.dot(to_t.normalized()) < min_dot:
			continue
		seen[tid] = true
		targets.append(t_node)

	var hit_any := not targets.is_empty()
	var right := direction.cross(Vector3.UP).normalized()
	if hit_any:
		impact_hold_remaining = COUNTER_SLASH_HITSTOP
		CombatSFX.play(self, &"attack_hit_heavy", 1.04, -0.4, 0.015)
		CombatSFX.play(self, &"sfx_deflect_gold", 1.14, -6.0, 0.012)
		for t_node in targets:
			var push := t_node.global_position - body.global_position
			push.y = 0.0
			var push_dir := push.normalized() if push.length_squared() > 0.04 else direction
			t_node.receive_hit(slash_dmg)
			# 第一段先将敌人定住暂不击飞，等待 0.145s 后二段裂爆狠狠震退
			if t_node.has_method("apply_stagger"):
				t_node.apply_stagger(0.90)
			if t_node.has_method("apply_hit_reaction"):
				t_node.apply_hit_reaction(push_dir, 0.0, COUNTER_SLASH_HITSTOP, GOLD_TINT)
			var hit_point := t_node.global_position + Vector3.UP * 1.06
			if effects != null:
				effects.impact(hit_point, push_dir, (right + Vector3.UP * 0.20).normalized(), 1.38, true)
			if DisplayServer.get_name() != "headless" and body.get_parent() != null:
				VFX.spawn_deflect_gold_dual_starburst(body.get_parent(), hit_point, push_dir, 0.96)
			report_skill_hit(t_node, slash_dmg)
			hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)

		# 启动真实时间延时二段刀气裂爆（独立于主角动作，若主角随后闪走不锁主角）
		_schedule_delayed_iai_burst(targets, direction, cast_id)

	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.88 if hit_any else 0.36, 0.20, right * 0.22, 1.38 if hit_any else 0.44)
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-4.2 if hit_any else -1.8, 0.024, 0.18)

func _schedule_delayed_iai_burst(hit_targets: Array[Node3D], burst_dir: Vector3, source_cast_id: int) -> void:
	var st := get_tree()
	if st == null or hit_targets.is_empty():
		return
	var burst_dmg: float = float(weapon.damage) * counter_damage_multiplier * COUNTER_BURST_SHARE
	var timer := st.create_timer(COUNTER_BURST_DELAY_REAL, false, false, true)
	timer.timeout.connect(_execute_delayed_iai_burst.bind(hit_targets, burst_dir, burst_dmg, source_cast_id), CONNECT_ONE_SHOT)

func _execute_delayed_iai_burst(hit_targets: Array[Node3D], burst_dir: Vector3, burst_dmg: float, source_cast_id: int) -> void:
	if not is_instance_valid(self) or not is_instance_valid(body):
		return
	var valid_targets: Array[Node3D] = []
	for t_node in hit_targets:
		if is_instance_valid(t_node) and t_node.is_inside_tree() and t_node.has_method("receive_hit"):
			valid_targets.append(t_node)
	if valid_targets.is_empty():
		return

	# 清脆合鞘气爆重音
	CombatSFX.play(self, &"ult_moon_shatter", 1.12, -1.6, 0.015)
	CombatSFX.play(self, &"sfx_heavy_slam_impact", 1.00, -2.8, 0.015)
	CombatSFX.play(self, &"sfx_deflect_gold", 1.06, -4.8, 0.012)

	var host: Node = body.get_parent()
	var yaw := atan2(-burst_dir.x, -burst_dir.z)
	for t_node in valid_targets:
		var push := t_node.global_position - body.global_position
		push.y = 0.0
		var push_dir := push.normalized() if push.length_squared() > 0.04 else burst_dir
		t_node.receive_hit(burst_dmg)
		if t_node.has_method("apply_heavy_blast_knockback"):
			t_node.apply_heavy_blast_knockback(push_dir, counter_knockback, counter_stagger, COUNTER_BURST_HITSTOP, GOLD_TINT, 21.0)
			if combat != null and combat.has_method("apply_deflect_suppression"):
				combat.apply_deflect_suppression(t_node, push_dir, counter_stagger, 0.0, COUNTER_BURST_HITSTOP, counter_posture_damage)
		elif combat != null and combat.has_method("apply_deflect_suppression"):
			combat.apply_deflect_suppression(t_node, push_dir, counter_stagger, counter_knockback, COUNTER_BURST_HITSTOP, counter_posture_damage)
		else:
			if t_node.has_method("apply_stagger"):
				t_node.apply_stagger(counter_stagger)
			if t_node.has_method("apply_hit_reaction"):
				t_node.apply_hit_reaction(push_dir, counter_knockback, COUNTER_BURST_HITSTOP, GOLD_TINT)

		var burst_pt := t_node.global_position + Vector3.UP * 1.08
		if DisplayServer.get_name() != "headless" and is_instance_valid(host):
			# 白金十字/满弧刀气裂爆（复用既有白金特效）
			VFX.spawn_deflect_gold_dual_starburst(host, burst_pt, push_dir, 1.34)
			VFX.spawn_shockwave_ring(host, burst_pt, Vector3.UP, 4.2, 0.30, {
				"deflect_gold": true,
				"ring_thickness": 0.095,
				"radial_streaks": 20.0,
				"core_hdr": 5.6,
				"edge_hdr": 2.4,
				"ink_edge_strength": 0.56,
			})
			var cross_a := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(36.0))
			var cross_b := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(-36.0))
			for cb in [cross_a, cross_b]:
				VFX.spawn_arc_slash(host, burst_pt, cb, {
					"weapon_style": &"long_blade",
					"deflect_gold": true,
					"arc_deg": 200.0,
					"inner_radius": 0.35,
					"outer_radius": 2.15,
					"start_scale": Vector3(0.75, 1.0, 0.75),
					"end_scale": Vector3(1.35, 1.0, 1.35),
					"travel_dist": 0.25,
					"travel_dir": push_dir,
					"spin_deg": 22.0,
					"duration": 0.30,
					"dissolve_delay": 0.14,
					"core_hdr": 6.0,
					"edge_hdr": 2.5,
					"ink_edge_strength": 0.65,
					"dual_layer": true,
				})
		if effects != null:
			effects.impact(burst_pt, push_dir, Vector3.UP, 1.65, true)
		report_skill_hit(t_node, burst_dmg)
		hit.emit(source_cast_id, Engine.get_physics_frames(), elapsed, t_node, burst_pt)

	# 仅当主角仍处于收刀反击状态（未被右键闪避中断）时，才叠加第二拍短重顿帧与镜头二次微震
	if active and phase == Phase.COUNTER:
		impact_hold_remaining = maxf(impact_hold_remaining, COUNTER_BURST_HITSTOP)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.92, 0.22, burst_dir * 0.16, 1.18)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-3.6, 0.025, 0.20)

func step(delta: float) -> void:
	var held := minf(impact_hold_remaining, delta)
	impact_hold_remaining -= held
	var step_delta := delta - held
	if step_delta <= 0.0:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		return

	# 0.09s~0.16s 高速居合一闪突进（贴近即停，绝不穿模）
	if phase == Phase.COUNTER and _counter_lunge_remaining > 0.0 and phase_elapsed >= COUNTER_SHEATHE_END and phase_elapsed < COUNTER_HIT_TIME:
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
		var lunge_step: float = minf(_counter_lunge_remaining, step_delta * 32.0)
		_counter_lunge_remaining = maxf(0.0, _counter_lunge_remaining - lunge_step)
		body.velocity.x = move_dir.x * (lunge_step / maxf(step_delta, 0.0001))
		body.velocity.z = move_dir.z * (lunge_step / maxf(step_delta, 0.0001))
		if not body.is_on_floor():
			body.velocity.y -= 9.8 * step_delta
		else:
			body.velocity.y = 0.0
		body.move_and_slide()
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
		var whip_u := clampf((phase_elapsed - 0.34) / 0.24, 0.0, 1.0)
		var trail_hdr := lerpf(3.2, 4.8, whip_u)
		effects.set_blade_trail(trail_on, 0.28, trail_hdr, Color(-1, -1, -1), false)

	if not direct_whip_sfx_fired and phase_elapsed >= DIRECT_WHIP_SFX_TIME:
		direct_whip_sfx_fired = true
		CombatSFX.play(self, &"attack_heavy_swing", 1.04, -2.4, 0.02)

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
	# 0.00~0.09s 极短收刀压缩 -> 0.09~0.16s 高倍率居合一闪突进 -> 收刀站稳引爆延时裂爆
	var rate: float = 1.0
	if phase_elapsed < COUNTER_SHEATHE_END:
		rate = 0.75
	elif phase_elapsed < COUNTER_HIT_TIME + 0.10:
		rate = 1.85
	var scaled_delta: float = step_delta * rate
	var remain := COUNTER_DURATION - phase_elapsed
	var step_t := minf(remain, scaled_delta)
	if step_t > 0.0:
		advance_attack(step_t)
		phase_elapsed += step_t

	if not counter_sheathe_glint_fired and phase_elapsed >= 0.02:
		counter_sheathe_glint_fired = true
		CombatSFX.play(self, &"ult_moon_sheathe", 1.28, -5.8, 0.015)
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			var right := direction.cross(Vector3.UP).normalized()
			var hilt_pos := body.global_position + Vector3.UP * 0.96 - right * 0.28 + direction * 0.22
			VFX.spawn_deflect_gold_dual_starburst(body.get_parent(), hilt_pos, direction, 0.72)

	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(phase_elapsed >= COUNTER_TRAIL_START and phase_elapsed <= COUNTER_TRAIL_END, 0.32, 6.2, Color(-1, -1, -1), true)

	if not counter_hit_fired and phase_elapsed >= COUNTER_HIT_TIME:
		counter_hit_fired = true
		_fire_counter_crescent_hit()

	if phase_elapsed >= COUNTER_DURATION - 0.0001:
		if effects != null and effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
		phase = Phase.IDLE
		_counter_target = null
		_counter_lunge_remaining = 0.0
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		end_cast(true)
		var extra := maxf(0.0, step_delta - (step_t / maxf(rate, 0.1)))
		if extra > 0.0:
			tree.advance(extra)

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	impact_hold_remaining = 0.0
	phase = Phase.IDLE
	phase_elapsed = 0.0
	counter_sheathe_glint_fired = false
	counter_hit_fired = false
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
