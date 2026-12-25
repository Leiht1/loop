extends "res://scripts/combat/active_sword_skill.gd"

## 玄铁斩马刀右键弹反击（Zanbato Deflect Counter，全程原地零位移 + 双手自然握柄）：
## - 0.00s ~ 0.22s（迎击架势 / 精准弹反窗口）：
##   原地沉肩双手横举斩马刀重盾格挡，触发全武器统一的白金鎏金招架闪芒与护锋环，水平位移严格为 0。
## - 分支 A（未弹到 — 原地沉肩短促横拍）：
##   倍率 1.0x，顿帧 45ms，前半段沉肩蓄势、后半截重拍发力，全程由厚重冷钢实时刀光贴刃拉出（零金光），
##   收招前附带纯 idle 缓冲段，杜绝多余抬手。
## - 分支 B（弹反成功 — 「金岳·崩山反震」）：
##   承接 110ms 金白拼刀重顿帧与 0.45s 反击无敌/霸体，原地借力双手高举斩马刀猛力下砸
##   （倍率 2.8x，顿帧 95ms，水平位移 0），砸出白金鎏金厚重垂直刀罡 + 多层鎏金裂地冲击波环 + 碎石粒子，
##   直接打断敌人动作并将其砸入大硬直/浮空；出伤后立刻开放 dodge / skill / move / deflect 取消。

const ZANBATO_FX := preload("res://scripts/combat/zanbato_skill_effects.gd")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")
const ZANBATO_COMBO := preload("res://assets/animations/long_blade/long_blade_combo.tres")

const ACTION := "zanbato_deflect"
const CLIP_LENGTH := 3.16
const STANCE_DURATION := 0.22

# 分支 A（未弹到：0.22s ~ 1.14s，持续 0.92s；1.14s ~ 1.52s 纯 idle 缓冲段）
const DIRECT_DURATION := 0.92
const DIRECT_WHIP_SFX_TIME := 0.40
const DIRECT_HIT_TIME := 0.54
const DIRECT_TRAIL_START := 0.22
const DIRECT_TRAIL_END := 0.68

# 分支 B（金岳·崩山反震：1.52s ~ 2.84s，持续 1.32s；2.84s ~ 3.16s 纯 idle 缓冲段）
const COUNTER_CLIP_START := 1.52
const COUNTER_DURATION := 1.32
const COUNTER_CHARGE_GLINT_TIME := 0.18
const COUNTER_HIT_TIME := 0.44
const COUNTER_TRAIL_START := 0.16
const COUNTER_TRAIL_END := 0.56
const COUNTER_SLAM_RADIUS := 4.2
const PARRY_SUCCESS_DURATION: float = 0.24
const COUNTER_LUNGE_MAX_DIST: float = 1.85
const COUNTER_LUNGE_STOP_DIST: float = 1.55

const STEEL_TINT := Color(0.92, 0.95, 1.0)
const GOLD_TINT := VFX.DEFLECT_GOLD_CORE_COLOR

enum Phase { IDLE, STANCE, DIRECT_SLASH, PARRY_SUCCESS, COUNTER }

@export_range(0.5, 2.0, 0.05) var direct_damage_multiplier := 1.0
@export_range(0.0, 0.12, 0.005) var direct_hitstop := 0.045
@export_range(0.0, 1.2, 0.02) var direct_stagger := 0.40
@export_range(0.0, 4.5, 0.1) var direct_knockback := 2.2

@export_range(1.5, 5.0, 0.1) var counter_damage_multiplier := 2.8
@export_range(0.0, 0.22, 0.005) var counter_hitstop := 0.145
@export_range(0.4, 2.2, 0.05) var counter_stagger := 1.45
@export_range(1.0, 8.0, 0.1) var counter_knockback := 5.8
@export_range(0.0, 10.0, 0.2) var counter_launch_speed := 6.0
@export_range(30.0, 200.0, 5.0) var counter_posture_damage := 95.0

var phase := Phase.IDLE
var phase_elapsed := 0.0
var direct_whip_sfx_fired := false
var direct_hit_fired := false
var counter_glint_fired := false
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
var slam_shape := CylinderShape3D.new()
var slam_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"

	stance_cancel_profile = CancelProfile.create(0.06, INF, INF, INF, false, Vector2.ZERO, INF)
	direct_cancel_profile = CancelProfile.create(0.58, 0.62, 0.60, 0.66, false, Vector2.ZERO, INF)
	parry_success_cancel_profile = CancelProfile.create(0.0, 0.0, 0.0, 0.15, false, Vector2(0.0, 0.45), 0.0)
	counter_cancel_profile = CancelProfile.create(0.45, 0.45, 0.50, 0.48, false, Vector2(0.0, 0.45), 0.45)

	# 分支 A 原地沉肩横拍判定盒
	direct_shape.size = Vector3(3.30, 2.30, 2.95)
	direct_query.shape = direct_shape
	direct_query.collision_mask = 4

	# 分支 B 金岳·崩山反震裂地冲击范围
	slam_shape.radius = COUNTER_SLAM_RADIUS
	slam_shape.height = 2.80
	slam_query.shape = slam_shape
	slam_query.collision_mask = 4

func get_skill_id() -> StringName:
	if phase == Phase.COUNTER:
		return &"zanbato_deflect_counter"
	return &"zanbato_deflect"

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(0.58, 0.62, 0.60, 0.66, false, Vector2.ZERO, INF)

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

static func _remap_counter_slam_t(ct: float) -> float:
	# 精准锚定 long_blade_combo 第 3 段过头重砸（1.56..3.22s）：
	# 0.00..0.32s：双手借力高举过头蓄势（1.56..1.90s）
	# 0.32..0.44s：泰山压顶竖直猛力下砸（1.90..2.04s，带重力加速度感）
	# 0.44..0.80s：重刃砸地嵌入式停顿（2.04..2.54s）
	# 0.80..1.32s：沉稳拔刀收势回 idle（2.54..3.22s）
	if ct <= 0.32:
		return lerpf(1.56, 1.90, clampf(ct / 0.32, 0.0, 1.0))
	if ct <= 0.44:
		var u := clampf((ct - 0.32) / 0.12, 0.0, 1.0)
		return lerpf(1.90, 2.04, u * u * 0.50 + u * 0.50)
	if ct <= 0.80:
		return lerpf(2.04, 2.54, clampf((ct - 0.44) / 0.36, 0.0, 1.0))
	return lerpf(2.54, 3.22, clampf((ct - 0.80) / maxf(COUNTER_DURATION - 0.80, 0.01), 0.0, 1.0))

static func _build_deflect_clip(src: Animation, idle_src: Animation) -> Animation:
	# 合成斩马刀三段原地无位移剪辑（严格锁零 Hip 水平 XZ，随后由 apply_two_hand_grip_to_clip 贴合双手握柄）：
	# - 0.00..0.22s：沉肩重盾架刀姿态
	# - 0.22..1.14s：分支 A 原地沉肩横拍（取第 1 段 0.14..0.50 厚重横拍 + ease-in 重拍发力）
	# - 1.14..1.52s：纯 idle 缓冲段
	# - 1.52..2.84s：分支 B 金岳·崩山反震（高举过头 -> 竖直重砸 -> 拔刀收势）
	# - 2.84..3.16s：纯 idle 缓冲段
	var dst := Animation.new()
	dst.length = CLIP_LENGTH
	dst.loop_mode = Animation.LOOP_NONE

	var idle_tracks := {}
	if idle_src != null:
		for i in range(idle_src.get_track_count()):
			idle_tracks["%d|%s" % [idle_src.track_get_type(i), String(idle_src.track_get_path(i))]] = i

	const STEPS := 158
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
					var guard_p: Vector3 = src.position_track_interpolate(t_idx, 0.12)
					out_p = idle_p.lerp(guard_p, u * 0.78)
					if lock_xz:
						out_p.x = idle_p.x
						out_p.z = idle_p.z
						out_p.y = idle_p.y - 0.056 * u
				elif dst_t <= DIRECT_END:
					var u_a := clampf((dst_t - STANCE_DURATION) / DIRECT_DURATION, 0.0, 1.0)
					var swing_u := clampf((u_a - 0.22) / 0.46, 0.0, 1.0)
					var heavy_u := pow(swing_u, 1.60)
					var slash_t := lerpf(0.14, 0.50, heavy_u)
					var slash_p: Vector3 = src.position_track_interpolate(t_idx, slash_t)
					out_p = slash_p.lerp(idle_p, smoothstep(0.76, 0.98, u_a))
					if lock_xz:
						out_p.x = idle_p.x
						out_p.z = idle_p.z
						var dip := sin(clampf(u_a / 0.80, 0.0, 1.0) * PI)
						out_p.y = idle_p.y - 0.048 * dip
				elif dst_t < COUNTER_CLIP_START:
					out_p = idle_p
				elif dst_t <= COUNTER_END:
					var ct := dst_t - COUNTER_CLIP_START
					var u_b := clampf(ct / COUNTER_DURATION, 0.0, 1.0)
					var sample_t := _remap_counter_slam_t(ct)
					var cp: Vector3 = src.position_track_interpolate(t_idx, sample_t)
					out_p = cp.lerp(idle_p, smoothstep(0.82, 0.99, u_b))
					if lock_xz:
						out_p.x = idle_p.x
						out_p.z = idle_p.z
						# 下砸时明显沉膝发力，绝不产生任何水平偏移
						var slam_sink := smoothstep(0.24, 0.34, u_b) * (1.0 - smoothstep(0.68, 0.98, u_b))
						out_p.y = idle_p.y - 0.085 * slam_sink
				else:
					out_p = idle_p
				dst.position_track_insert_key(new_idx, dst_t, out_p)

			elif t_type == Animation.TYPE_ROTATION_3D:
				var idle_q: Quaternion = (idle_src.rotation_track_interpolate(i_idx, 0.0) if i_idx >= 0 else src.rotation_track_interpolate(t_idx, 0.0)).normalized()
				var guard_q: Quaternion = src.rotation_track_interpolate(t_idx, 0.12).normalized()
				var out_q := idle_q
				if dst_t <= STANCE_DURATION:
					var u := smoothstep(0.0, 0.12, dst_t)
					var gq := guard_q if idle_q.dot(guard_q) >= 0.0 else -guard_q
					out_q = idle_q.slerp(gq, u * 0.84).normalized()
				elif dst_t <= DIRECT_END:
					var u_a := clampf((dst_t - STANCE_DURATION) / DIRECT_DURATION, 0.0, 1.0)
					var swing_u := clampf((u_a - 0.22) / 0.46, 0.0, 1.0)
					var heavy_u := pow(swing_u, 1.60)
					var slash_t := lerpf(0.14, 0.50, heavy_u)
					var slash_q: Quaternion = src.rotation_track_interpolate(t_idx, slash_t).normalized()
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
					var sample_t := _remap_counter_slam_t(ct)
					var cq: Quaternion = src.rotation_track_interpolate(t_idx, sample_t).normalized()
					var iq := idle_q if cq.dot(idle_q) >= 0.0 else -idle_q
					out_q = cq.slerp(iq, smoothstep(0.82, 0.99, u_b)).normalized()
				else:
					out_q = idle_q
				if has_prev_q and prev_q.dot(out_q) < 0.0:
					out_q = -out_q
				prev_q = out_q
				has_prev_q = true
				dst.rotation_track_insert_key(new_idx, dst_t, out_q)

			elif t_type == Animation.TYPE_SCALE_3D:
				dst.scale_track_insert_key(new_idx, dst_t, src.scale_track_interpolate(t_idx, 0.12))

	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var idle_clip: Animation = clips.get_animation("idle") if (clips != null and clips.has_animation("idle")) else null
	var clip := _build_deflect_clip(ZANBATO_COMBO, idle_clip)
	if owner_combat != null and owner_combat.has_method("apply_two_hand_grip_to_clip"):
		owner_combat.apply_two_hand_grip_to_clip(clip)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.05, 0.16), ZANBATO_FX)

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
	counter_glint_fired = false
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

	# 迎击起手：玄铁重刃沉稳横架 + 全武器统一白金鎏金招架闪芒（清晰提示 0.22s 弹反窗口）
	CombatSFX.play(self, &"attack_heavy_swing", 0.86, -6.5, 0.02)
	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		var glint_pos := body.global_position + Vector3.UP * 1.18 + direction * 0.68
		VFX.spawn_deflect_stance_glint(body.get_parent(), glint_pos, direction, 1.15)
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
	counter_glint_fired = false
	counter_hit_fired = false
	hit_pending = false
	hit_confirmed = false
	impact_hold_remaining = clash_hitstop
	_counter_target = target_node
	_counter_lunge_remaining = 0.0
	if target_node != null:
		var planar_dist: float = Vector2(target_node.global_position.x - body.global_position.x, target_node.global_position.z - body.global_position.z).length()
		if planar_dist > COUNTER_LUNGE_STOP_DIST and planar_dist <= 4.8:
			_counter_lunge_remaining = clampf(planar_dist - COUNTER_LUNGE_STOP_DIST, 0.0, COUNTER_LUNGE_MAX_DIST)

	if not seek_request_path.is_empty():
		tree.set(seek_request_path, COUNTER_CLIP_START)
		tree.advance(0.0)

	if combat != null and combat.has_method("record_executed_skill"):
		combat.record_executed_skill(self, body.global_position, direction)
		if "last_executed_skill_record" in combat:
			combat.last_executed_skill_record["is_deflect_counter"] = true
			combat.last_executed_skill_record["deflect_branch"] = &"counter"

	CombatSFX.play(self, &"sfx_swing_zanbato_heavy", 0.96, -5.0, 0.015)
	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
			Color(0.28, 0.19, 0.05), GOLD_TINT, 0.30, 3.6)
	return true

func _begin_direct_slash() -> void:
	phase = Phase.DIRECT_SLASH
	phase_elapsed = 0.0
	direct_whip_sfx_fired = false
	direct_hit_fired = false
	body.velocity.x = 0.0
	body.velocity.z = 0.0
	CombatSFX.play(self, &"attack_heavy_swing", 0.92, -6.5, 0.02)

func _fire_direct_slash_hit() -> void:
	# 分支 A：原地沉肩短促横拍（1.0x，顿帧 45ms，厚重冷钢实时刀光，零金光）
	var world := body.get_world_3d()
	if world == null:
		return
	var center := body.global_position + Vector3.UP * 1.06 + direction * 1.45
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
	CombatSFX.play(self, &"attack_hit_heavy", 0.88, -1.8, 0.02)
	var right := direction.cross(Vector3.UP).normalized()
	for t_node in targets:
		t_node.receive_hit(dmg)
		if direct_stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(direct_stagger)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, direct_knockback, direct_hitstop, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.06
		if effects != null:
			effects.impact(hit_point, direction, right, 1.32, false)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)

	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.46, 0.16, direction * 0.10, 0.56)

func _fire_counter_slam_hit() -> void:
	# 分支 B：金岳·崩山反震（全程原地，2.8x，顿帧 95ms，垂直白金鎏金刀罡 + 多层裂地冲击波 + 碎石 + 大硬直/浮空）
	CombatSFX.play(self, &"attack_heavy_swing", 0.68, -0.5, 0.02)
	CombatSFX.play(self, &"attack_hit_heavy", 0.72, -0.8, 0.02)

	if effects != null and effects.has_method("spawn_deflect_gold_earth_slam"):
		effects.spawn_deflect_gold_earth_slam(body.global_position, direction)
	if DisplayServer.get_name() != "headless" and body.get_parent() != null:
		CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
			Color(0.30, 0.20, 0.04), GOLD_TINT, 0.34, 4.0)

	var world := body.get_world_3d()
	if world == null:
		return
	var slam_center := body.global_position + direction * 1.65 + Vector3.UP * 1.10
	slam_query.transform = Transform3D(Basis.IDENTITY, slam_center)
	var dmg := float(weapon.damage) * counter_damage_multiplier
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

	var hit_any := not targets.is_empty()
	if hit_any:
		impact_hold_remaining = counter_hitstop
		# 音效分层：重劈钝击 + 裂地气爆 + 亚低音厚重震爆 + 低沉白金金属回响
		CombatSFX.play(self, &"attack_hit_heavy", 0.78, 0.0, 0.015)
		CombatSFX.play(self, &"sfx_heavy_slam_impact", 0.90, -1.8, 0.015)
		CombatSFX.play(self, &"sfx_heavy_slam_impact", 0.72, -2.4, 0.012)
		CombatSFX.play(self, &"sfx_deflect_gold", 0.88, -6.2, 0.015)
		for t_node in targets:
			var push := t_node.global_position - body.global_position
			push.y = 0.0
			var push_dir := push.normalized() if push.length_squared() > 0.04 else direction
			t_node.receive_hit(dmg)
			if t_node.has_method("apply_heavy_blast_knockback"):
				t_node.apply_heavy_blast_knockback(push_dir, counter_knockback, counter_stagger, counter_hitstop, GOLD_TINT, 24.0)
				if combat != null and combat.has_method("apply_deflect_suppression"):
					combat.apply_deflect_suppression(t_node, push_dir, counter_stagger, 0.0, counter_hitstop, counter_posture_damage, counter_launch_speed)
			elif combat != null and combat.has_method("apply_deflect_suppression"):
				combat.apply_deflect_suppression(t_node, push_dir, counter_stagger, counter_knockback, counter_hitstop, counter_posture_damage, counter_launch_speed)
			else:
				if t_node.has_method("apply_stagger"):
					t_node.apply_stagger(counter_stagger)
				if t_node.has_method("apply_hit_reaction"):
					t_node.apply_hit_reaction(push_dir, counter_knockback, counter_hitstop, GOLD_TINT)
				if t_node.has_method("apply_launch"):
					t_node.apply_launch(counter_launch_speed)
			var hit_point := t_node.global_position + Vector3.UP * 1.05
			if effects != null:
				effects.impact(hit_point, push_dir, Vector3.DOWN, 1.78, true)
			if DisplayServer.get_name() != "headless" and body.get_parent() != null:
				VFX.spawn_deflect_gold_dual_starburst(body.get_parent(), hit_point, push_dir, 1.25)
			report_skill_hit(t_node, dmg)
			hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)

	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(1.22 if hit_any else 0.64, 0.30, direction * 0.16 + Vector3(0.0, -0.22, 0.0), 1.48 if hit_any else 0.74)
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-6.2 if hit_any else -2.8, 0.030, 0.28)

func step(delta: float) -> void:
	var held := minf(impact_hold_remaining, delta)
	impact_hold_remaining -= held
	var step_delta := delta - held
	if step_delta <= 0.0:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		return

	if phase == Phase.COUNTER and _counter_lunge_remaining > 0.0 and phase_elapsed >= 0.08 and phase_elapsed < COUNTER_HIT_TIME:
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
		var lunge_step: float = minf(_counter_lunge_remaining, step_delta * 8.5)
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
		var whip_u := clampf((phase_elapsed - 0.38) / 0.26, 0.0, 1.0)
		var trail_hdr := lerpf(3.4, 5.0, whip_u)
		effects.set_blade_trail(trail_on, 0.30, trail_hdr, Color(-1, -1, -1), false)

	if not direct_whip_sfx_fired and phase_elapsed >= DIRECT_WHIP_SFX_TIME:
		direct_whip_sfx_fired = true
		CombatSFX.play(self, &"attack_heavy_swing", 0.84, -2.0, 0.02)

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
	var rate: float = 1.0
	if phase_elapsed < COUNTER_HIT_TIME * 0.68:
		rate = 0.84
	elif phase_elapsed < COUNTER_HIT_TIME + 0.14:
		rate = 1.38
	var scaled_delta: float = step_delta * rate
	var remain := COUNTER_DURATION - phase_elapsed
	var step_t := minf(remain, scaled_delta)
	if step_t > 0.0:
		advance_attack(step_t)
		phase_elapsed += step_t

	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(phase_elapsed >= COUNTER_TRAIL_START and phase_elapsed <= COUNTER_TRAIL_END, 0.36, 6.2, Color(-1, -1, -1), true)

	if not counter_glint_fired and phase_elapsed >= COUNTER_CHARGE_GLINT_TIME:
		counter_glint_fired = true
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			VFX.spawn_deflect_gold_dual_starburst(body.get_parent(), body.global_position + Vector3.UP * 2.20 + direction * 0.25, direction, 1.15)

	if not counter_hit_fired and phase_elapsed >= COUNTER_HIT_TIME:
		counter_hit_fired = true
		_fire_counter_slam_hit()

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
