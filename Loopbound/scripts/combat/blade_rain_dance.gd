extends "res://scripts/combat/active_sword_skill.gd"

## 青冥直剑 R 技能 — 骤雨剑舞（Blade Rain Dance，无属性冷钢）：
## 定位：近身高频凌乱剑气暴雨压制技 + 蓄势重刺贯空大剑气终结。
## 节奏（总时长 1.54s，挥砍动作与音效 1:1 严密同步，终结重刺打击感饱满）：
##   1. 八连挥剑剑气暴雨（0.00s ~ 0.92s）：加速拼接 4 轮左右双斩 = 8 段清晰挥剑动作（每段 ~0.115s），
##      挥剑风声严格绑定在 8 个挥剑波峰点（音画完全一致）；同步在身前 180° 激射 12 波凌乱错落的前刺剑气
##      （共 30+ 道高低/左右/交叉随机银白剑芒，每段 0.25x，轻顿帧 10ms，几乎不击退避免断连）。
##   2. 蓄势停顿（0.92s ~ 1.08s）：短暂回拉收势（0.16s）+ 剑尖聚气回音与收缩光环，与前段疾风骤雨形成鲜明反差。
##   3. 终结贯空大前刺（1.08s ~ 1.54s）：大踏步突进向前刺出滞留 0.58s 的巨大银白贯空剑气长芒
##      （主刺 1.45x + 95ms 重顿帧 + 强震屏与 FOV 冲击），并在 1.20s 触发二段贯通爆震（0.55x + 40 片光针炸裂）。
## 取消：中段（0.56s）开放 dodge_cancel_at；终结二段爆震后（1.28s）开放 skill_cancel_at 与 move_cancel_at（保留惯性）。

const ACTION := "blade_rain_dance"
const SWORD_COMBO := preload("res://assets/animations/Sword_Combo.tres")
const THRUST_FINISHER := preload("res://assets/animations/EnergyThrust.tres")
const ZANBATO_FX := preload("res://scripts/combat/zanbato_skill_effects.gd")

const DURATION := 1.54
const FLURRY_END := 0.92
const CYCLE_COUNT := 4
const CYCLE_DUR := 0.23 ## 4 轮 × 2 挥 = 8 段清晰挥剑动作（0.00..0.92s）
const COIL_CUE_TIME := 0.91
const FINISHER_HIT_TIME := 1.08
const FINISHER_RUPTURE_TIME := 1.20
const TRAIL_START := 0.03
const TRAIL_END := 1.36

## 8 个挥剑音效波峰点，与 4 轮双斩（每轮 0.29 / 0.74 相位）动作严密 1:1 对齐
const SWING_AUDIO_TIMES := [0.07, 0.17, 0.30, 0.40, 0.53, 0.63, 0.76, 0.86]
## 12 段凌乱前刺剑气判定时间点
const FLURRY_HIT_TIMES := [0.07, 0.14, 0.21, 0.29, 0.36, 0.43, 0.51, 0.58, 0.65, 0.73, 0.80, 0.87]

const STEEL_CORE := Color(0.96, 0.99, 1.0)
const STEEL_EDGE := Color(0.76, 0.90, 1.0)
const GHOST_BODY := Color(0.10, 0.18, 0.28)
const GHOST_RIM := Color(0.90, 0.97, 1.0)

@export_range(0.10, 0.8, 0.02) var flurry_multiplier := 0.25
@export_range(0.8, 3.0, 0.05) var finisher_multiplier := 1.45
@export_range(0.2, 1.5, 0.05) var rupture_multiplier := 0.55
@export_range(0.5, 3.0, 0.1) var flurry_advance_distance := 1.5
@export_range(0.0, 10.0, 0.1) var cooldown := 0.0
@export_range(0.0, 0.5, 0.02) var flurry_stagger := 0.14
@export_range(0.0, 1.2, 0.02) var finisher_stagger := 0.56
@export_range(0.0, 1.0, 0.02) var flurry_knockback := 0.10
@export_range(0.5, 6.0, 0.1) var finisher_knockback := 3.8
@export_range(0.0, 0.05, 0.002) var flurry_hitstop := 0.010
@export_range(0.0, 0.16, 0.005) var finisher_hitstop := 0.095
@export_range(1.8, 4.8, 0.1) var flurry_range := 3.25
@export_range(3.0, 8.0, 0.1) var finisher_length := 6.40
@export_range(1.0, 10.0, 0.2) var steer_turn_rate := 4.8

var swing_audio_fired := 0
var flurry_hits_fired := 0
var coil_cue_fired := false
var finisher_fired := false
var rupture_fired := false
var hit_sfx_cooldown := 0.0
var impact_hold_remaining := 0.0
var finisher_origin := Vector3.ZERO
var finisher_dir := Vector3.FORWARD

var fan_shape := SphereShape3D.new()
var fan_query := PhysicsShapeQueryParameters3D.new()
var pierce_shape := BoxShape3D.new()
var pierce_query := PhysicsShapeQueryParameters3D.new()

static var _cached_lance_mesh: ArrayMesh
static var _cached_giant_blade_mesh: ArrayMesh
static var _cached_giant_guard_mesh: ArrayMesh
static var _cached_helix_mesh: ArrayMesh
static var _cached_shard_mesh: ArrayMesh

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	fan_shape.radius = flurry_range
	fan_query.shape = fan_shape
	fan_query.collision_mask = 4
	pierce_shape.size = Vector3(2.9, 2.3, finisher_length)
	pierce_query.shape = pierce_shape
	pierce_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	# 乱斩中段（0.56s）开放闪避保命；终结重刺与二段爆震打实后（1.28s）开放技能与 WASD 移动软取消（保留惯性）
	return CancelProfile.create(0.56, 1.28, 1.32, 1.28, false, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _sample_flurry_cycle_time(t: float) -> Dictionary:
	# 4 轮连续双斩（0.00..0.92s），每轮采样 Sword_Combo [0.10..0.72s]，轮间做 0.04s 平滑衔接
	var clamped_t := clampf(t, 0.0, FLURRY_END)
	var cycle_idx := mini(int(floor(clamped_t / CYCLE_DUR)), CYCLE_COUNT - 1)
	var local_t := clamped_t - float(cycle_idx) * CYCLE_DUR
	var src_a := lerpf(0.10, 0.72, clampf(local_t / CYCLE_DUR, 0.0, 1.0))
	var blend := 0.0
	var src_b := src_a
	var seam_half := 0.022
	if cycle_idx < CYCLE_COUNT - 1 and local_t > CYCLE_DUR - seam_half:
		blend = smoothstep(CYCLE_DUR - seam_half, CYCLE_DUR + seam_half, local_t)
		src_b = 0.10
	elif cycle_idx > 0 and local_t < seam_half:
		blend = 1.0 - smoothstep(-seam_half, seam_half, local_t)
		src_b = 0.72
	return {"a": src_a, "b": src_b, "w": blend}

static func _sample_thrust_time(dst_t: float, thrust_len: float) -> float:
	# 蓄势回拉（0.90..1.07s）→ 爆发突刺（1.07..1.15s）→ 稳健定格延展（1.15..1.40s）→ 自然收势（1.40..1.54s）
	if dst_t <= 1.07:
		var u := clampf((dst_t - 0.90) / 0.17, 0.0, 1.0)
		return lerpf(0.08, 0.34, u) * thrust_len
	elif dst_t <= 1.15:
		var u := clampf((dst_t - 1.07) / 0.08, 0.0, 1.0)
		return lerpf(0.34, 0.58, smoothstep(0.0, 1.0, u)) * thrust_len
	elif dst_t <= 1.40:
		var u := clampf((dst_t - 1.15) / 0.25, 0.0, 1.0)
		return lerpf(0.58, 0.74, u) * thrust_len
	else:
		var u := clampf((dst_t - 1.40) / (DURATION - 1.40), 0.0, 1.0)
		return lerpf(0.74, 0.94, u) * thrust_len

static func _build_blade_rain_clip(combo_src: Animation, thrust_src: Animation) -> Animation:
	var thrust_tracks := {}
	for s_idx in range(thrust_src.get_track_count()):
		var s_type := thrust_src.track_get_type(s_idx)
		if s_type != Animation.TYPE_POSITION_3D and s_type != Animation.TYPE_ROTATION_3D and s_type != Animation.TYPE_SCALE_3D:
			continue
		var s_path := String(thrust_src.track_get_path(s_idx))
		var s_bone := s_path.get_slice(":", 1) if s_path.contains(":") else s_path
		thrust_tracks["%s|%d" % [s_bone, s_type]] = s_idx

	var dst := Animation.new()
	dst.length = DURATION
	dst.loop_mode = Animation.LOOP_NONE
	var steps := 92
	var thrust_len := maxf(thrust_src.length, 0.1)

	for t_idx in range(combo_src.get_track_count()):
		var t_type := combo_src.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var path := combo_src.track_get_path(t_idx)
		var path_str := String(path)
		var bone_name := path_str.get_slice(":", 1) if path_str.contains(":") else path_str
		var th_key := "%s|%d" % [bone_name, t_type]
		var has_thrust := thrust_tracks.has(th_key)
		var th_idx: int = int(thrust_tracks[th_key]) if has_thrust else -1

		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, path)
		dst.track_set_interpolation_type(new_idx, combo_src.track_get_interpolation_type(t_idx))

		var prev_q := Quaternion.IDENTITY
		var has_prev_q := false
		for s in range(steps + 1):
			var dst_t := (float(s) / float(steps)) * DURATION
			var cyc := _sample_flurry_cycle_time(dst_t)
			var ta: float = float(cyc["a"])
			var tb: float = float(cyc["b"])
			var cw: float = float(cyc["w"])
			var fin_blend := smoothstep(0.87, 0.96, dst_t) if has_thrust else 0.0
			var t_th := _sample_thrust_time(dst_t, thrust_len)

			if t_type == Animation.TYPE_POSITION_3D:
				var va: Vector3 = combo_src.position_track_interpolate(t_idx, ta)
				var vf := va
				if cw > 0.0:
					var vb: Vector3 = combo_src.position_track_interpolate(t_idx, tb)
					vf = va.lerp(vb, cw)
				if has_thrust and fin_blend > 0.0:
					var vs: Vector3 = thrust_src.position_track_interpolate(th_idx, t_th)
					vf = vf.lerp(vs, fin_blend)
				dst.position_track_insert_key(new_idx, dst_t, vf)
			elif t_type == Animation.TYPE_ROTATION_3D:
				var qa: Quaternion = combo_src.rotation_track_interpolate(t_idx, ta).normalized()
				var qf := qa
				if cw > 0.0:
					var qb: Quaternion = combo_src.rotation_track_interpolate(t_idx, tb).normalized()
					if qa.dot(qb) < 0.0:
						qb = -qb
					qf = qa.slerp(qb, cw).normalized()
				if has_thrust and fin_blend > 0.0:
					var qs: Quaternion = thrust_src.rotation_track_interpolate(th_idx, t_th).normalized()
					if qf.dot(qs) < 0.0:
						qs = -qs
					qf = qf.slerp(qs, fin_blend).normalized()
				if has_prev_q and prev_q.dot(qf) < 0.0:
					qf = -qf
				prev_q = qf
				has_prev_q = true
				dst.rotation_track_insert_key(new_idx, dst_t, qf)
			elif t_type == Animation.TYPE_SCALE_3D:
				var sa: Vector3 = combo_src.scale_track_interpolate(t_idx, ta)
				var sf := sa
				if cw > 0.0:
					var sb: Vector3 = combo_src.scale_track_interpolate(t_idx, tb)
					sf = sa.lerp(sb, cw)
				if has_thrust and fin_blend > 0.0:
					var ss: Vector3 = thrust_src.scale_track_interpolate(th_idx, t_th)
					sf = sf.lerp(ss, fin_blend)
				dst.scale_track_insert_key(new_idx, dst_t, sf)
	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var clip := _build_blade_rain_clip(SWORD_COMBO, THRUST_FINISHER)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.05, 0.16), ZANBATO_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), flurry_multiplier, flurry_stagger, flurry_knockback, flurry_hitstop, STEEL_CORE):
		return false
	swing_audio_fired = 0
	flurry_hits_fired = 0
	coil_cue_fired = false
	finisher_fired = false
	rupture_fired = false
	hit_sfx_cooldown = 0.0
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(false)
	if effects != null and effects.has_method("spawn_step_dust"):
		effects.spawn_step_dust(body.global_position, direction, false)
	return true

func _steer_facing_towards_input(dt: float) -> void:
	if Input.is_key_pressed(KEY_ALT) or not is_instance_valid(body) or body.camera_rig == null:
		return
	var move_in := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	if move_in.length_squared() < 0.04:
		return
	var desired := Vector3(move_in.x, 0.0, move_in.y).rotated(Vector3.UP, body.camera_rig.rotation.y)
	desired.y = 0.0
	if desired.is_zero_approx():
		return
	desired = desired.normalized()
	var cur_yaw := atan2(-direction.x, -direction.z)
	var tgt_yaw := atan2(-desired.x, -desired.z)
	var diff := angle_difference(cur_yaw, tgt_yaw)
	var max_step := steer_turn_rate * dt
	var next_yaw := cur_yaw + clampf(diff, -max_step, max_step)
	direction = Vector3(-sin(next_yaw), 0.0, -cos(next_yaw)).normalized()
	body.visual.rotation.y = next_yaw

func _apply_flurry_fan_hit(sweep_vec: Vector3) -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	var origin := body.global_position + Vector3.UP * 1.02
	fan_shape.radius = flurry_range
	fan_query.transform = Transform3D(Basis.IDENTITY, origin)
	var dmg := float(weapon.damage) * flurry_multiplier
	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(fan_query):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid := target.get_instance_id()
		if seen.has(tid):
			continue
		var to_t := (target as Node3D).global_position - body.global_position
		to_t.y = 0.0
		var dist := to_t.length()
		if dist > 0.72:
			var flat_dir := to_t / dist
			if flat_dir.dot(direction) < -0.05:
				continue
		seen[tid] = true
		targets.append(target as Node3D)
	if targets.is_empty():
		return false
	impact_hold_remaining = flurry_hitstop
	var right := direction.cross(Vector3.UP).normalized()
	for t_node in targets:
		t_node.receive_hit(dmg)
		if flurry_stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(flurry_stagger)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, flurry_knockback, flurry_hitstop, STEEL_CORE)
		var y_jitter := randf_range(0.55, 1.55)
		var hit_point := t_node.global_position + Vector3.UP * y_jitter + right * randf_range(-0.35, 0.35)
		if effects != null:
			effects.impact(hit_point, direction, sweep_vec)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)
	return true

func _apply_corridor_hit(origin_pos: Vector3, dir_vec: Vector3, mult: float, stg: float,
		kb: float, freeze: float, widen := 1.0) -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	pierce_shape.size = Vector3(2.9 * widen, 2.3 * widen, finisher_length)
	var center := origin_pos + Vector3.UP * 1.04 + dir_vec * (finisher_length * 0.5 + 0.25)
	pierce_query.transform = Transform3D(Basis(Vector3.UP, atan2(-dir_vec.x, -dir_vec.z)), center)
	var dmg := float(weapon.damage) * mult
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
	if targets.is_empty():
		return false
	if freeze > 0.0:
		impact_hold_remaining = freeze
	for t_node in targets:
		t_node.receive_hit(dmg)
		if stg > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stg)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(dir_vec, kb, maxf(freeze, 0.03), STEEL_CORE)
		var hit_point := t_node.global_position + Vector3.UP * 1.06
		if effects != null:
			effects.impact(hit_point, dir_vec, dir_vec)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)
	return true

func step(delta: float) -> void:
	hit_sfx_cooldown = maxf(0.0, hit_sfx_cooldown - delta)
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

	# 1. 位移驱动：前踏 1.5m 乱斩（支持微调朝向）→ 蓄势稳足 → 终结爆发大踏步贯刺（~1.1m）
	if elapsed < FLURRY_END:
		_steer_facing_towards_input(step_time)
	if elapsed >= 0.03 and elapsed <= 0.89:
		var flurry_dur := 0.86
		var u := clampf((elapsed - 0.03) / flurry_dur, 0.0, 1.0)
		var env := 6.0 * u * (1.0 - u)
		var spd := (flurry_advance_distance / flurry_dur) * env
		body.velocity.x = direction.x * spd
		body.velocity.z = direction.z * spd
	elif elapsed >= 1.04 and elapsed <= 1.24:
		var u_fin := clampf((elapsed - 1.04) / 0.20, 0.0, 1.0)
		var fin_spd := 8.4 * sin(u_fin * PI) + 1.4 * (1.0 - u_fin)
		body.velocity.x = direction.x * fin_spd
		body.velocity.z = direction.z * fin_spd
	else:
		var decay := exp(-11.0 * step_time)
		body.velocity.x *= decay
		body.velocity.z *= decay
	body.velocity.y = -6.0
	body.move_and_slide()

	# 2. 克制的冷钢微光刀锋拖尾（刻意压低剑身白光亮度与残留，避免抢走前方剑气视线）
	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.11, 1.05, Color(0.50, 0.64, 0.78))

	# 3. 挥剑音效严格绑定在 8 个实际挥剑动作波峰（音画 1:1 同步，绝不乱响）
	while swing_audio_fired < SWING_AUDIO_TIMES.size() and elapsed >= float(SWING_AUDIO_TIMES[swing_audio_fired]):
		var s_idx := swing_audio_fired
		swing_audio_fired += 1
		var swing_pitch := 1.04 + float(s_idx) * 0.038 + (0.04 if s_idx % 2 == 1 else -0.02)
		CombatSFX.play(self, &"attack_light_swing", swing_pitch, -3.4, 0.02)

	# 4. 12 波凌乱前刺剑气激射与多段判定（命中声带冷却防破音）
	while flurry_hits_fired < FLURRY_HIT_TIMES.size() and elapsed >= float(FLURRY_HIT_TIMES[flurry_hits_fired]):
		var idx := flurry_hits_fired
		flurry_hits_fired += 1

		var volley_count := 3 if (idx % 3 == 1 or idx >= 9) else 2
		for v_i in range(volley_count):
			_spawn_chaotic_pierce_qi_vfx(idx, v_i == 0)

		if idx == 2 or idx == 6 or idx == 10:
			if DisplayServer.get_name() != "headless" and body.get_parent() != null:
				CombatVFX.spawn_afterimage(body.visual, body.get_parent(), GHOST_BODY, GHOST_RIM, 0.18, 2.2)

		var rand_sweep := (direction + Vector3(randf_range(-0.5, 0.5), randf_range(-0.4, 0.4), randf_range(-0.5, 0.5))).normalized()
		var hit_any := _apply_flurry_fan_hit(rand_sweep)
		if hit_any and hit_sfx_cooldown <= 0.0:
			hit_sfx_cooldown = 0.095
			var hit_pitch := 1.12 + float(idx) * 0.025 + randf_range(-0.03, 0.03)
			CombatSFX.play(self, &"attack_hit_light", hit_pitch, -4.6, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.12 if hit_any else 0.04, 0.055, direction * 0.020, randf_range(-0.18, 0.18))

	# 5. 终结前蓄势回拉（0.91s）：与前段高频骤雨形成收束反差，蓄满一击分量
	if not coil_cue_fired and elapsed >= COIL_CUE_TIME:
		coil_cue_fired = true
		CombatSFX.play(self, &"ult_moon_sheathe", 1.18, -3.2, 0.02)
		if effects != null and effects.has_method("spawn_charge_gather"):
			effects.spawn_charge_gather(body.global_position, 2.8, 0.17)
		_spawn_finisher_coil_flash()
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(2.2, 0.12, 0.08)

	# 6. 终结贯空大剑气前刺（1.08s）：95ms 重顿帧 + 滞留 0.58s 巨大剑气 + 强震屏与双层重音效
	if not finisher_fired and elapsed >= FINISHER_HIT_TIME:
		finisher_fired = true
		finisher_origin = body.global_position
		finisher_dir = direction
		CombatSFX.play(self, &"attack_heavy_swing", 0.88, -0.6, 0.02)
		_spawn_finisher_giant_pierce_vfx(finisher_origin, finisher_dir)
		if effects != null and effects.has_method("spawn_step_dust"):
			effects.spawn_step_dust(body.global_position, direction, true)
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(), GHOST_BODY, GHOST_RIM, 0.34, 3.6)
		var hit_fin := _apply_corridor_hit(
			finisher_origin, finisher_dir, finisher_multiplier, finisher_stagger,
			finisher_knockback, finisher_hitstop, 1.0
		)
		CombatSFX.play(self, &"attack_hit_heavy", 0.96 if hit_fin else 0.84, -0.8 if hit_fin else -4.0, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.08 if hit_fin else 0.56, 0.30, direction * 0.24, 1.75)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-4.8 if hit_fin else -2.2, 0.032, 0.28)

	# 7. 终结贯通二段爆震（1.20s）：大剑气沿弹道轰然炸碎为 40 片银白光针 + 二段余震伤害
	if not rupture_fired and elapsed >= FINISHER_RUPTURE_TIME:
		rupture_fired = true
		_spawn_finisher_rupture_vfx(finisher_origin, finisher_dir)
		var hit_rup := _apply_corridor_hit(
			finisher_origin, finisher_dir, rupture_multiplier, 0.36,
			1.9, 0.032, 1.18
		)
		if hit_rup:
			CombatSFX.play(self, &"attack_hit_heavy", 1.18, -2.0, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.54 if hit_rup else 0.26, 0.18, finisher_dir * 0.12, 0.85)

	# 8. 自然收招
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

# ==============================================================================
# 视觉特效：凌乱前刺剑气暴雨 + 蓄势聚光 + 滞留贯空大剑气 + 二段爆震碎裂
# ==============================================================================

func _spawn_chaotic_pierce_qi_vfx(idx: int, is_primary: bool) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(body):
		return
	var host := body.get_parent()
	if not is_instance_valid(host):
		return

	var base_yaw := atan2(-direction.x, -direction.z)
	var right := direction.cross(Vector3.UP).normalized()

	# 三维随机打散起手点（略微前推离身，避免白光糊在角色剑身上遮挡视线）
	var lateral_offset := randf_range(-1.05, 1.05)
	var height_offset := randf_range(0.46, 1.84)
	var fwd_offset := randf_range(0.55, 1.35)
	var start_pos := body.global_position + Vector3.UP * height_offset + right * lateral_offset + direction * fwd_offset

	# 交错穿刺方向：斜向汇聚交叉 + 大角度散射 + 高低俯仰错落
	var converge_bias := -lateral_offset * randf_range(12.0, 26.0)
	var yaw_off_deg := clampf(converge_bias + randf_range(-24.0, 24.0), -38.0, 38.0)
	var height_bias := (1.05 - height_offset) * randf_range(10.0, 20.0)
	var pitch_off_deg := clampf(height_bias + randf_range(-16.0, 16.0), -26.0, 26.0)
	var roll_rad := randf_range(0.0, TAU)

	var qi_basis := Basis(Vector3.UP, base_yaw + deg_to_rad(yaw_off_deg)) * Basis(Vector3.RIGHT, deg_to_rad(pitch_off_deg)) * Basis(Vector3.FORWARD, roll_rad)
	var qi_dir := (-qi_basis.z).normalized()

	var lance_root := Node3D.new()
	host.add_child(lance_root)
	lance_root.global_transform = Transform3D(qi_basis, start_pos)
	lance_root.reset_physics_interpolation()

	# 双层质感：内层半透明冷钢剑体（立住剑刃实体轮廓）+ 外层锐利细银剑气辉光，彻底告别锥形糊光
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	core_mat.vertex_color_use_as_albedo = true
	core_mat.albedo_color = Color(0.42, 0.62, 0.82, 0.82)
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.56, 0.78, 0.96)
	core_mat.emission_energy_multiplier = randf_range(1.4, 2.0)

	var core_mi := MeshInstance3D.new()
	core_mi.mesh = _get_lance_mesh()
	core_mi.material_override = core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lance_root.add_child(core_mi)

	var edge_mat := StandardMaterial3D.new()
	edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	edge_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	edge_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	edge_mat.vertex_color_use_as_albedo = true
	edge_mat.albedo_color = Color(0.88, 0.96, 1.0, 0.78)
	edge_mat.emission_enabled = true
	edge_mat.emission = STEEL_CORE if is_primary else STEEL_EDGE
	edge_mat.emission_energy_multiplier = randf_range(2.2, 3.1)

	var edge_mi := MeshInstance3D.new()
	edge_mi.mesh = _get_lance_mesh()
	edge_mi.material_override = edge_mat
	edge_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	edge_mi.scale = Vector3(1.22, 1.22, 1.06)
	lance_root.add_child(edge_mi)

	var base_w := randf_range(0.52, 0.96) if is_primary else randf_range(0.32, 0.66)
	var lance_len := randf_range(2.2, 3.9)
	var travel_dist := randf_range(1.7, 3.2)
	var life := randf_range(0.15, 0.24)
	var init_core_emit := core_mat.emission_energy_multiplier
	var init_edge_emit := edge_mat.emission_energy_multiplier
	lance_root.scale = Vector3(base_w, base_w, lance_len * 0.34)
	var end_pos := start_pos + qi_dir * travel_dist
	var tw := lance_root.create_tween()
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(lance_root):
			return
		var ease_u := 1.0 - pow(1.0 - u, 2.5)
		lance_root.global_position = start_pos.lerp(end_pos, ease_u)
		var width_s := lerpf(base_w * 1.08, base_w * 0.16, u)
		var len_s := lerpf(lance_len * 0.48, lance_len * 1.18, ease_u)
		lance_root.scale = Vector3(width_s, width_s, len_s)
		var alpha := clampf((1.0 - u) * (1.0 - 0.22 * u), 0.0, 1.0)
		core_mat.albedo_color.a = 0.82 * alpha
		core_mat.emission_energy_multiplier = init_core_emit * alpha
		edge_mat.albedo_color.a = 0.78 * alpha
		edge_mat.emission_energy_multiplier = init_edge_emit * alpha
	, 0.0, 1.0, life)
	tw.tween_callback(lance_root.queue_free)

	if is_primary:
		CombatVFX.spawn_shock_ring(host, start_pos + qi_dir * randf_range(0.35, 0.85), qi_dir,
			Color(0.52, 0.72, 0.92), STEEL_EDGE, randf_range(0.85, 1.35), 0.15)
		if idx % 2 == 0:
			var sparks := GPUParticles3D.new()
			sparks.amount = 6
			sparks.lifetime = 0.18
			sparks.one_shot = true
			sparks.explosiveness = 0.96
			sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var proc := ParticleProcessMaterial.new()
			proc.direction = qi_dir
			proc.spread = 30.0
			proc.initial_velocity_min = 6.5
			proc.initial_velocity_max = 14.0
			proc.gravity = Vector3.ZERO
			proc.damping_min = 6.0
			proc.damping_max = 9.0
			proc.scale_min = 0.55
			proc.scale_max = 1.05
			proc.color = STEEL_EDGE
			sparks.process_material = proc
			var sp_mesh := BoxMesh.new()
			sp_mesh.size = Vector3(0.010, 0.22, 0.010)
			var sp_mat := StandardMaterial3D.new()
			sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			sp_mat.albedo_color = Color(0.86, 0.94, 1.0, 0.85)
			sp_mat.emission_enabled = true
			sp_mat.emission = STEEL_EDGE
			sp_mat.emission_energy_multiplier = 3.0
			sp_mesh.material = sp_mat
			sparks.draw_pass_1 = sp_mesh
			sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
			host.add_child(sparks)
			sparks.global_position = start_pos + qi_dir * 0.40
			sparks.emitting = true
			var st := host.get_tree().create_timer(sparks.lifetime + 0.10)
			st.timeout.connect(func() -> void:
				if is_instance_valid(sparks):
					sparks.queue_free())

func _spawn_finisher_coil_flash() -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(body):
		return
	var host := body.get_parent()
	if not is_instance_valid(host):
		return
	# 克制的冷钢聚气小星芒（不再放刺眼大白球遮挡角色与剑身）
	var pos := body.global_position + Vector3.UP * 1.06 + direction * 0.52
	CombatVFX.spawn_shock_ring(host, pos, direction, Color(0.56, 0.76, 0.96), STEEL_EDGE, 1.45, 0.16)

func _spawn_finisher_giant_pierce_vfx(origin_pos: Vector3, dir_vec: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(body):
		return
	var host := body.get_parent()
	if not is_instance_valid(host):
		return

	var yaw := atan2(-dir_vec.x, -dir_vec.z)
	var qi_basis := Basis(Vector3.UP, yaw)
	var start_pos := origin_pos + Vector3.UP * 1.04 + dir_vec * 0.85

	# A. 凝实精雕「巨型直剑剑气」本体（彻底移除锥形圆筒，呈现完整四棱剑脊 + 斜面剑锋 + 飞翼剑格 + 剑柄剑首）
	var giant_root := Node3D.new()
	host.add_child(giant_root)
	giant_root.global_transform = Transform3D(qi_basis, start_pos)
	giant_root.reset_physics_interpolation()

	# 1. 内层冷钢半透明凝实剑体（BLEND_MODE_MIX 保留暗青冷钢斜刃明暗对比，立住“剑”的实物质感）
	var steel_mat := StandardMaterial3D.new()
	steel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	steel_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steel_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	steel_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	steel_mat.vertex_color_use_as_albedo = true
	steel_mat.albedo_color = Color(0.56, 0.76, 0.94, 0.88)
	steel_mat.emission_enabled = true
	steel_mat.emission = Color(0.52, 0.74, 0.94)
	steel_mat.emission_energy_multiplier = 1.85

	var blade_solid := MeshInstance3D.new()
	blade_solid.mesh = _get_giant_sword_blade_mesh()
	blade_solid.material_override = steel_mat
	blade_solid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	giant_root.add_child(blade_solid)

	var guard_solid := MeshInstance3D.new()
	guard_solid.mesh = _get_giant_sword_guard_mesh()
	guard_solid.material_override = steel_mat
	guard_solid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	giant_root.add_child(guard_solid)

	# 剑柄与剑首（沿 +Z 位于剑格后方，强化修长直剑剪影）
	var hilt_mi := MeshInstance3D.new()
	var hilt_cyl := CylinderMesh.new()
	hilt_cyl.top_radius = 0.042
	hilt_cyl.bottom_radius = 0.050
	hilt_cyl.height = 0.72
	hilt_cyl.radial_segments = 8
	hilt_mi.mesh = hilt_cyl
	hilt_mi.material_override = steel_mat
	hilt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hilt_mi.rotation.x = PI * 0.5
	hilt_mi.position = Vector3(0.0, 0.0, 0.42)
	giant_root.add_child(hilt_mi)

	var pommel_mi := MeshInstance3D.new()
	var pommel_mesh := SphereMesh.new()
	pommel_mesh.radius = 0.088
	pommel_mesh.height = 0.19
	pommel_mesh.radial_segments = 8
	pommel_mesh.rings = 4
	pommel_mi.mesh = pommel_mesh
	pommel_mi.material_override = steel_mat
	pommel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pommel_mi.rotation.x = PI * 0.5
	pommel_mi.position = Vector3(0.0, 0.0, 0.82)
	giant_root.add_child(pommel_mi)

	# 2. 外层锐利银白剑锋辉光壳（极克制的薄刃包边，勾勒剑脊与双刃寒光而不白屏过曝）
	var aura_mat := StandardMaterial3D.new()
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	aura_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	aura_mat.vertex_color_use_as_albedo = true
	aura_mat.albedo_color = Color(0.88, 0.96, 1.0, 0.74)
	aura_mat.emission_enabled = true
	aura_mat.emission = STEEL_EDGE
	aura_mat.emission_energy_multiplier = 2.85

	var blade_aura := MeshInstance3D.new()
	blade_aura.mesh = _get_giant_sword_blade_mesh()
	blade_aura.material_override = aura_mat
	blade_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blade_aura.scale = Vector3(1.16, 1.24, 1.03)
	giant_root.add_child(blade_aura)

	var guard_aura := MeshInstance3D.new()
	guard_aura.mesh = _get_giant_sword_guard_mesh()
	guard_aura.material_override = aura_mat
	guard_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	guard_aura.scale = Vector3(1.14, 1.18, 1.12)
	giant_root.add_child(guard_aura)

	# 3. 紧贴巨剑两侧剑锋流泻的细丝螺旋破风剑气（细锐流光而非厚重圆锥）
	var helix_mat := StandardMaterial3D.new()
	helix_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	helix_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	helix_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	helix_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	helix_mat.vertex_color_use_as_albedo = true
	helix_mat.albedo_color = Color(0.84, 0.94, 1.0, 0.72)
	helix_mat.emission_enabled = true
	helix_mat.emission = STEEL_EDGE
	helix_mat.emission_energy_multiplier = 2.8

	var helix_pivot := Node3D.new()
	giant_root.add_child(helix_pivot)
	helix_pivot.scale = Vector3(1.85, 1.85, 5.2)
	for h_i in range(2):
		var hm := MeshInstance3D.new()
		hm.mesh = _get_helix_mesh()
		hm.material_override = helix_mat
		hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hm.rotation.z = float(h_i) * PI
		helix_pivot.add_child(hm)

	var end_pos := start_pos + dir_vec * 3.15
	giant_root.scale = Vector3(0.72, 0.72, 0.48)
	var tw := giant_root.create_tween()
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(giant_root):
			return
		# 前 28% 干脆凝剑贯出，28%..62% 实体剑影高能定格微颤，后 38% 锐利拉长消散
		var travel_u := 1.0 - pow(1.0 - clampf(u / 0.40, 0.0, 1.0), 3.0)
		giant_root.global_position = start_pos.lerp(end_pos, travel_u)
		var w_s: float
		var alpha: float
		if u < 0.36:
			w_s = lerpf(0.78, 1.14, smoothstep(0.0, 0.36, u)) + 0.025 * sin(u * 85.0)
			alpha = 1.0
		else:
			var fade_u := (u - 0.36) / 0.64
			w_s = lerpf(1.14, 0.34, fade_u * fade_u)
			alpha = clampf(1.0 - fade_u * fade_u, 0.0, 1.0)
		var l_s := lerpf(0.56, 1.18, travel_u) + u * 0.12
		giant_root.scale = Vector3(w_s, w_s, l_s)
		if is_instance_valid(helix_pivot):
			helix_pivot.rotation.z = u * TAU * 2.2
		steel_mat.albedo_color.a = 0.88 * alpha
		steel_mat.emission_energy_multiplier = 1.85 * alpha
		aura_mat.albedo_color.a = 0.74 * alpha
		aura_mat.emission_energy_multiplier = 2.85 * alpha
		helix_mat.albedo_color.a = 0.72 * alpha
		helix_mat.emission_energy_multiplier = 2.8 * alpha
	, 0.0, 1.0, 0.60)
	tw.tween_callback(giant_root.queue_free)

	# B. 三道同轴递进冷钢破风冲击环（层次清晰不过曝）
	CombatVFX.spawn_shock_ring(host, start_pos + dir_vec * 0.85, dir_vec, Color(0.52, 0.74, 0.94), STEEL_EDGE, 2.5, 0.28)
	CombatVFX.spawn_shock_ring(host, start_pos + dir_vec * 2.45, dir_vec, Color(0.52, 0.74, 0.94), STEEL_EDGE, 3.6, 0.34)
	CombatVFX.spawn_shock_ring(host, start_pos + dir_vec * 4.15, dir_vec, Color(0.52, 0.74, 0.94), STEEL_EDGE, 4.6, 0.38)

	# C. 36 道高速沿剑道爆射的细锐银白穿刺针芒
	var needles := GPUParticles3D.new()
	needles.amount = 36
	needles.lifetime = 0.40
	needles.one_shot = true
	needles.explosiveness = 0.96
	needles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.direction = dir_vec
	proc.spread = 20.0
	proc.initial_velocity_min = 12.0
	proc.initial_velocity_max = 24.0
	proc.gravity = Vector3.ZERO
	proc.damping_min = 5.0
	proc.damping_max = 8.5
	proc.scale_min = 0.85
	proc.scale_max = 1.65
	proc.color = STEEL_EDGE
	needles.process_material = proc
	var n_mesh := BoxMesh.new()
	n_mesh.size = Vector3(0.015, 0.38, 0.015)
	var n_mat := StandardMaterial3D.new()
	n_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	n_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	n_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	n_mat.albedo_color = Color(0.90, 0.97, 1.0, 0.92)
	n_mat.emission_enabled = true
	n_mat.emission = STEEL_CORE
	n_mat.emission_energy_multiplier = 4.2
	n_mesh.material = n_mat
	needles.draw_pass_1 = n_mesh
	needles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	host.add_child(needles)
	needles.global_position = start_pos + dir_vec * 0.80
	needles.emitting = true
	var n_timer := host.get_tree().create_timer(needles.lifetime + 0.14)
	n_timer.timeout.connect(func() -> void:
		if is_instance_valid(needles):
			needles.queue_free())

	# D. 克制的冷银环境反光（不刺眼过曝）
	var flash := OmniLight3D.new()
	flash.light_color = STEEL_EDGE
	flash.light_energy = 4.2
	flash.omni_range = 7.4
	host.add_child(flash)
	flash.global_position = start_pos + dir_vec * 2.4
	var f_tw := flash.create_tween()
	f_tw.tween_property(flash, "light_energy", 0.0, 0.28).set_ease(Tween.EASE_OUT)
	f_tw.tween_callback(flash.queue_free)

func _spawn_finisher_rupture_vfx(origin_pos: Vector3, dir_vec: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(body):
		return
	var host := body.get_parent()
	if not is_instance_valid(host):
		return

	var burst_center := origin_pos + Vector3.UP * 1.06 + dir_vec * 3.35
	# 二段贯通爆震：大冲击波环 + 40 片银白光刃碎片沿贯通通道炸散
	CombatVFX.spawn_shock_ring(host, burst_center, dir_vec, STEEL_EDGE, STEEL_CORE, 6.0, 0.34)
	CombatVFX.spawn_shock_ring(host, Vector3(burst_center.x, origin_pos.y + 0.10, burst_center.z),
		Vector3.UP, STEEL_EDGE, STEEL_CORE, 5.4, 0.32)

	var shards := CPUParticles3D.new()
	shards.amount = 40
	shards.lifetime = 0.68
	shards.one_shot = true
	shards.explosiveness = 0.96
	shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh_mat := StandardMaterial3D.new()
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sh_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sh_mat.vertex_color_use_as_albedo = true
	sh_mat.albedo_color = Color(0.96, 0.99, 1.0, 1.0)
	sh_mat.emission_enabled = true
	sh_mat.emission = STEEL_CORE
	sh_mat.emission_energy_multiplier = 5.0
	shards.mesh = _get_shard_mesh()
	shards.material_override = sh_mat
	shards.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	shards.emission_box_extents = Vector3(0.55, 0.45, 2.1)
	shards.direction = Vector3(0.0, 0.0, -1.0)
	shards.spread = 85.0
	shards.gravity = Vector3(0.0, -2.0, 0.0)
	shards.initial_velocity_min = 4.5
	shards.initial_velocity_max = 12.5
	shards.damping_min = 5.2
	shards.damping_max = 8.4
	shards.angular_velocity_min = -520.0
	shards.angular_velocity_max = 520.0
	shards.scale_amount_min = 0.55
	shards.scale_amount_max = 1.45
	var s_curve := Curve.new()
	s_curve.add_point(Vector2(0.0, 1.15))
	s_curve.add_point(Vector2(0.45, 0.88))
	s_curve.add_point(Vector2(1.0, 0.0))
	shards.scale_amount_curve = s_curve
	var s_grad := Gradient.new()
	s_grad.offsets = PackedFloat32Array([0.0, 0.30, 0.75, 1.0])
	s_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.92, 0.97, 1.0, 0.95),
		Color(0.76, 0.90, 1.0, 0.52),
		Color(0.70, 0.86, 1.0, 0.0),
	])
	shards.color_ramp = s_grad
	host.add_child(shards)
	shards.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir_vec.x, -dir_vec.z)), burst_center)
	shards.emitting = true
	var st := host.get_tree().create_timer(shards.lifetime + 0.14)
	st.timeout.connect(func() -> void:
		if is_instance_valid(shards):
			shards.queue_free())

# ==============================================================================
# 程序化几何体缓存（前刺剑气枪芒 / 螺旋破风剑气带 / 爆震光刃碎片）
# ==============================================================================

static func _get_lance_mesh() -> ArrayMesh:
	if _cached_lance_mesh != null:
		return _cached_lance_mesh
	# 修长四棱细剑气剑体（沿 -Z 向前穿刺：明锐剑脊 + 冷钢双斜刃 + 针锐剑尖 + 渐隐尾气，非锥形）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_tip := -1.0
	var z_sh := -0.78
	var z_base := -0.02
	var z_tail := 0.24
	var w_sh := 0.068
	var w_base := 0.088
	var d_sh := 0.024
	var d_base := 0.032

	var col_ridge := Color(0.98, 1.0, 1.0, 1.0)
	var col_edge := Color(0.76, 0.92, 1.0, 0.86)
	var col_tail := Color(0.45, 0.68, 0.90, 0.0)

	var r_sh := [
		Vector3(w_sh, 0.0, z_sh),
		Vector3(0.0, d_sh, z_sh),
		Vector3(-w_sh, 0.0, z_sh),
		Vector3(0.0, -d_sh, z_sh),
	]
	var r_bs := [
		Vector3(w_base, 0.0, z_base),
		Vector3(0.0, d_base, z_base),
		Vector3(-w_base, 0.0, z_base),
		Vector3(0.0, -d_base, z_base),
	]
	var c_sh := [col_edge, col_ridge, col_edge, col_ridge]
	var c_bs := [col_edge, col_ridge, col_edge, col_ridge]
	var tip := Vector3(0.0, 0.0, z_tip)
	var tail := Vector3(0.0, 0.0, z_tail)

	for i in range(4):
		var nxt := (i + 1) % 4
		# 锋锐剑尖四棱面
		st.set_color(col_ridge); st.add_vertex(tip)
		st.set_color(c_sh[i]); st.add_vertex(r_sh[i])
		st.set_color(c_sh[nxt]); st.add_vertex(r_sh[nxt])
		# 笔直细剑身主段
		st.set_color(c_sh[i]); st.add_vertex(r_sh[i])
		st.set_color(c_bs[i]); st.add_vertex(r_bs[i])
		st.set_color(c_bs[nxt]); st.add_vertex(r_bs[nxt])
		st.set_color(c_sh[i]); st.add_vertex(r_sh[i])
		st.set_color(c_bs[nxt]); st.add_vertex(r_bs[nxt])
		st.set_color(c_sh[nxt]); st.add_vertex(r_sh[nxt])
		# 尾流收锋
		st.set_color(c_bs[i]); st.add_vertex(r_bs[i])
		st.set_color(col_tail); st.add_vertex(tail)
		st.set_color(c_bs[nxt]); st.add_vertex(r_bs[nxt])
	st.generate_normals()
	_cached_lance_mesh = st.commit()
	return _cached_lance_mesh

static func _get_giant_sword_blade_mesh() -> ArrayMesh:
	if _cached_giant_blade_mesh != null:
		return _cached_giant_blade_mesh
	# 精雕巨型直剑剑身（沿 -Z 水平向前 5.1m：暗青剑身斜刃 + 亮白中脊 + 亮银双刃锋 + 修长收尖，呈现清晰立体的剑体质感）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_guard := 0.06
	var z_mid := -2.80
	var z_sh := -4.35
	var z_tip := -5.20

	# 剑脊微亮、双刃极亮、斜刃面微深，制造清晰可见的金属折面层次感
	var col_ridge := Color(0.95, 0.99, 1.0, 1.0)
	var col_edge := Color(1.0, 1.0, 1.0, 0.96)
	var col_flat := Color(0.38, 0.58, 0.78, 0.92)

	var make_ring := func(z: float, half_w: float, half_d: float) -> Array:
		return [
			Vector3(half_w, 0.0, z),
			Vector3(half_w * 0.45, half_d * 0.72, z),
			Vector3(0.0, half_d, z),
			Vector3(-half_w * 0.45, half_d * 0.72, z),
			Vector3(-half_w, 0.0, z),
			Vector3(-half_w * 0.45, -half_d * 0.72, z),
			Vector3(0.0, -half_d, z),
			Vector3(half_w * 0.45, -half_d * 0.72, z),
		]
	var ring_cols := [col_edge, col_flat, col_ridge, col_flat, col_edge, col_flat, col_ridge, col_flat]
	var rings := [
		make_ring.call(z_guard, 0.25, 0.095),
		make_ring.call(z_mid, 0.21, 0.078),
		make_ring.call(z_sh, 0.16, 0.058),
	]
	var tip := Vector3(0.0, 0.0, z_tip)
	var base_c := Vector3(0.0, 0.0, z_guard)

	# 剑身两段修长六面/八面折刃
	for seg in range(rings.size() - 1):
		var ra: Array = rings[seg]
		var rb: Array = rings[seg + 1]
		for i in range(8):
			var nxt := (i + 1) % 8
			st.set_color(ring_cols[i]); st.add_vertex(ra[i])
			st.set_color(ring_cols[i]); st.add_vertex(rb[i])
			st.set_color(ring_cols[nxt]); st.add_vertex(rb[nxt])
			st.set_color(ring_cols[i]); st.add_vertex(ra[i])
			st.set_color(ring_cols[nxt]); st.add_vertex(rb[nxt])
			st.set_color(ring_cols[nxt]); st.add_vertex(ra[nxt])

	# 修长锋锐剑尖收敛
	var r_last: Array = rings[rings.size() - 1]
	for i in range(8):
		var nxt := (i + 1) % 8
		st.set_color(ring_cols[i]); st.add_vertex(r_last[i])
		st.set_color(col_edge); st.add_vertex(tip)
		st.set_color(ring_cols[nxt]); st.add_vertex(r_last[nxt])

	# 剑格衔接处封口
	var r_first: Array = rings[0]
	for i in range(8):
		var nxt := (i + 1) % 8
		st.set_color(col_flat); st.add_vertex(base_c)
		st.set_color(ring_cols[nxt]); st.add_vertex(r_first[nxt])
		st.set_color(ring_cols[i]); st.add_vertex(r_first[i])
	st.generate_normals()
	_cached_giant_blade_mesh = st.commit()
	return _cached_giant_blade_mesh

static func _get_giant_sword_guard_mesh() -> ArrayMesh:
	if _cached_giant_guard_mesh != null:
		return _cached_giant_guard_mesh
	# 飞翼式青冥直剑剑格（横宽 1.18m，两端略向剑尖微掠，极具古风直剑辨识度）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_core := Color(0.54, 0.74, 0.92, 0.96)
	var col_tip := Color(0.96, 0.99, 1.0, 1.0)
	var p_l := Vector3(-0.62, 0.0, -0.14)
	var p_r := Vector3(0.62, 0.0, -0.14)
	var p_u := Vector3(0.0, 0.14, 0.04)
	var p_d := Vector3(0.0, -0.14, 0.04)
	var p_f := Vector3(0.0, 0.0, -0.18)
	var p_b := Vector3(0.0, 0.0, 0.18)
	for tri in [
		[p_l, p_u, p_f, col_tip, col_core, col_tip],
		[p_u, p_r, p_f, col_core, col_tip, col_tip],
		[p_r, p_d, p_f, col_tip, col_core, col_tip],
		[p_d, p_l, p_f, col_core, col_tip, col_tip],
		[p_u, p_l, p_b, col_core, col_tip, col_core],
		[p_r, p_u, p_b, col_tip, col_core, col_core],
		[p_d, p_r, p_b, col_core, col_tip, col_core],
		[p_l, p_d, p_b, col_tip, col_core, col_core],
	]:
		st.set_color(tri[3]); st.add_vertex(tri[0])
		st.set_color(tri[4]); st.add_vertex(tri[1])
		st.set_color(tri[5]); st.add_vertex(tri[2])
	st.generate_normals()
	_cached_giant_guard_mesh = st.commit()
	return _cached_giant_guard_mesh

static func _get_helix_mesh() -> ArrayMesh:
	if _cached_helix_mesh != null:
		return _cached_helix_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var turns := 1.45
	var ribbon_w := 0.022

	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var z0 := lerpf(0.08, -0.98, u0)
		var z1 := lerpf(0.08, -0.98, u1)
		var r0 := lerpf(0.16, 0.015, pow(u0, 0.85))
		var r1 := lerpf(0.16, 0.015, pow(u1, 0.85))
		var a0 := u0 * turns * TAU
		var a1 := u1 * turns * TAU

		var env0 := pow(sin(u0 * PI), 0.65)
		var env1 := pow(sin(u1 * PI), 0.65)
		var c0 := Vector3(cos(a0) * r0, sin(a0) * r0, z0)
		var c1 := Vector3(cos(a1) * r1, sin(a1) * r1, z1)
		var n0 := Vector3(cos(a0), sin(a0), 0.0)
		var n1 := Vector3(cos(a1), sin(a1), 0.0)

		var p0a := c0 + n0 * (ribbon_w * env0)
		var p0b := c0 - n0 * (ribbon_w * env0)
		var p1a := c1 + n1 * (ribbon_w * env1)
		var p1b := c1 - n1 * (ribbon_w * env1)

		var col0 := Color(0.92, 0.98, 1.0, env0 * 0.95)
		var col1 := Color(0.92, 0.98, 1.0, env1 * 0.95)

		st.set_color(col0); st.add_vertex(p0a)
		st.set_color(col0); st.add_vertex(p0b)
		st.set_color(col1); st.add_vertex(p1b)

		st.set_color(col0); st.add_vertex(p0a)
		st.set_color(col1); st.add_vertex(p1b)
		st.set_color(col1); st.add_vertex(p1a)
	st.generate_normals()
	_cached_helix_mesh = st.commit()
	return _cached_helix_mesh

static func _get_shard_mesh() -> ArrayMesh:
	if _cached_shard_mesh != null:
		return _cached_shard_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0.0, 0.15, 0.0)
	var tail := Vector3(0.0, -0.11, 0.0)
	var left := Vector3(-0.042, 0.01, 0.0)
	var right := Vector3(0.036, -0.015, 0.0)
	var front := Vector3(0.0, 0.01, 0.016)
	var back := Vector3(0.0, 0.01, -0.016)
	for tri in [
		[tip, left, front], [tip, front, right],
		[tail, front, left], [tail, right, front],
		[tip, back, left], [tip, right, back],
		[tail, left, back], [tail, back, right],
	]:
		st.add_vertex(tri[0])
		st.add_vertex(tri[1])
		st.add_vertex(tri[2])
	st.generate_normals()
	_cached_shard_mesh = st.commit()
	return _cached_shard_mesh
