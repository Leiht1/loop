extends "res://scripts/combat/active_sword_skill.gd"

## 长刀 R 技能 — 裂风·三连波（无属性冷钢 / 破风白银）：
## 定位：中远程直线贯穿刀气 + 贴脸双判爆发。
## 节奏（总时长 0.95s）：
##   - 沉腰稳步向前微移，依次打出 左斜劈（0.20s）→ 右斜劈（0.48s）→ 垂直重劈（0.78s）（全程贴地不腾空、不扭曲骨骼）。
##   - 每挥出一刀同步发射一道射程 11m 的无属性高速贯穿半月刀气并留下地面风压划痕：
##     前两道呈交叉角度飞行（-34° / +34°，倍率各 1.1x），第三道为巨型垂直半月波（90°，倍率 1.8x，带 75ms 顿帧与强击退）。
##   - 贴身释放时刀身物理扇面判定与贯穿刀气判定独立去重，可同时生效形成贴脸双判爆发。
## 取消窗口：0.55s 起开放 dodge_cancel_at；0.85s 起开放 skill_cancel_at 与 move_cancel_at（支持移动软取消保惯性）。

const ACTION := "long_blade_gale_waves"
const KATANA_COMBO := preload("res://assets/animations/long_blade/long_blade_katana_combo.tres")
const LONG_BLADE_FX := preload("res://scripts/combat/long_blade_skill_effects.gd")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")
const LB_ELEM_VFX := preload("res://scripts/vfx/long_blade_element_vfx.gd")
const GROUND_DUST_SHADER := preload("res://assets/vfx/dash_slash/ground_dust.gdshader")

const DURATION := 1.24
const SLASH_TIMES := [0.26, 0.62, 1.02]
const WAVE_RANGE := 11.0
const GROUND_STREAK_STEP := 1.25

const STEEL_TINT := Color(0.92, 0.96, 1.0)
const FIRE_HIT_TINT := Color(1.0, 0.54, 0.16)
const LIGHTNING_HIT_TINT := Color(0.42, 0.82, 1.0)
const ICE_HIT_TINT := Color(0.55, 0.93, 0.91)
const SILVER_RIM := Color(0.84, 0.92, 1.0)
const SILVER_CORE := Color(0.98, 0.99, 1.0)
const SILVER_BODY := Color(0.06, 0.09, 0.13)

@export_range(0.5, 3.0, 0.05) var wave1_damage_multiplier := 1.1
@export_range(0.5, 3.0, 0.05) var wave2_damage_multiplier := 1.1
@export_range(0.8, 4.0, 0.05) var wave3_damage_multiplier := 1.8
@export_range(0.2, 2.0, 0.05) var melee_light_multiplier := 0.45
@export_range(0.2, 2.5, 0.05) var melee_heavy_multiplier := 0.65
@export_range(0.0, 10.0, 0.1) var cooldown := 0.0
@export_range(0.0, 0.2, 0.005) var wave3_hitstop := 0.075
@export_range(0.0, 12.0, 0.1) var wave3_knockback := 5.8
@export_range(0.0, 1.0, 0.02) var wave3_stagger := 0.55

var fired_count := 0
var impact_hold_remaining := 0.0
var wave3_hitstop_applied := false

var melee_shape := CylinderShape3D.new()
var melee_query := PhysicsShapeQueryParameters3D.new()
var wave_shape := BoxShape3D.new()
var wave_query := PhysicsShapeQueryParameters3D.new()

var _active_waves: Array[Dictionary] = []
var _cached_wave_mesh: Mesh
var _cached_streak_mesh: ArrayMesh

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	melee_shape.radius = 1.6
	melee_shape.height = 2.4
	melee_query.shape = melee_shape
	melee_query.collision_mask = 4
	wave_shape.size = Vector3(2.4, 2.0, 1.6)
	wave_query.shape = wave_shape
	wave_query.collision_mask = 4

func _exit_tree() -> void:
	for wave in _active_waves:
		var visual: Node = wave.get("visual", null)
		if is_instance_valid(visual):
			visual.queue_free()
	_active_waves.clear()

func create_default_cancel_profile() -> Resource:
	# 第 2 道刀气出手后（0.72s）开放闪避取消；第 3 道刀气出手后（1.11s）开放技能与移动软取消
	return CancelProfile.create(0.72, 1.11, 1.15, 1.11, false, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _sample_three_slash_times(dst_t: float) -> Vector3:
	# 返回 Vector3(src_t_a, src_t_b, blend_w)
	# 第 1 刀左斜劈（0.00..0.42s）：复用长刀第 1 段斜向挥砍（0.02..0.44s），0.26s 处出刀
	# 第 2 刀右斜劈（0.42..0.81s）：复用长刀第 2 段反手斜劈（0.54..0.98s），0.62s 处出刀
	# 第 3 刀垂直重劈（0.81..1.24s）：复用长刀第 4 段大开大合重斩（1.80..2.52s），1.02s 处重劈释放
	var s1: float
	if dst_t <= 0.26:
		s1 = lerpf(0.02, 0.26, clampf(dst_t / 0.26, 0.0, 1.0))
	else:
		s1 = lerpf(0.26, 0.44, clampf((dst_t - 0.26) / 0.20, 0.0, 1.0))

	var s2: float
	if dst_t <= 0.62:
		s2 = lerpf(0.54, 0.78, clampf((dst_t - 0.38) / 0.24, 0.0, 1.0))
	else:
		s2 = lerpf(0.78, 0.98, clampf((dst_t - 0.62) / 0.22, 0.0, 1.0))

	var s3: float
	if dst_t <= 1.02:
		s3 = lerpf(1.80, 2.18, clampf((dst_t - 0.77) / 0.25, 0.0, 1.0))
	else:
		s3 = lerpf(2.18, 2.52, clampf((dst_t - 1.02) / maxf(DURATION - 1.02, 0.001), 0.0, 1.0))

	if dst_t <= 0.38:
		return Vector3(s1, s1, 0.0)
	if dst_t < 0.46:
		return Vector3(s1, s2, smoothstep(0.0, 1.0, (dst_t - 0.38) / 0.08))
	if dst_t <= 0.77:
		return Vector3(s2, s2, 0.0)
	if dst_t < 0.85:
		return Vector3(s2, s3, smoothstep(0.0, 1.0, (dst_t - 0.77) / 0.08))
	return Vector3(s3, s3, 0.0)

static func _build_gale_clip(src: Animation) -> Animation:
	var dst := Animation.new()
	dst.length = DURATION
	dst.loop_mode = Animation.LOOP_NONE
	const STEPS := 48
	for t_idx in range(src.get_track_count()):
		var t_type := src.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, src.track_get_path(t_idx))
		dst.track_set_interpolation_type(new_idx, src.track_get_interpolation_type(t_idx))
		var prev_q := Quaternion.IDENTITY
		for s in range(STEPS + 1):
			var dst_t := (float(s) / float(STEPS)) * DURATION
			var seg := _sample_three_slash_times(dst_t)
			var ta := seg.x
			var tb := seg.y
			var w := seg.z
			if t_type == Animation.TYPE_POSITION_3D:
				var va := src.position_track_interpolate(t_idx, ta)
				var vb := src.position_track_interpolate(t_idx, tb)
				dst.position_track_insert_key(new_idx, dst_t, va.lerp(vb, w))
			elif t_type == Animation.TYPE_ROTATION_3D:
				var qa := src.rotation_track_interpolate(t_idx, ta).normalized()
				var qb := src.rotation_track_interpolate(t_idx, tb).normalized()
				if qa.dot(qb) < 0.0:
					qb = -qb
				var q := qa.slerp(qb, w).normalized()
				if s > 0 and prev_q.dot(q) < 0.0:
					q = -q
				dst.rotation_track_insert_key(new_idx, dst_t, q)
				prev_q = q
			elif t_type == Animation.TYPE_SCALE_3D:
				var sa := src.scale_track_interpolate(t_idx, ta)
				var sb := src.scale_track_interpolate(t_idx, tb)
				dst.scale_track_insert_key(new_idx, dst_t, sa.lerp(sb, w))
	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	element_type = &"none"
	var clip := _build_gale_clip(KATANA_COMBO)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.05, 0.14), LONG_BLADE_FX)

func _get_melee_radius() -> float:
	var base_len := 1.32
	if combat != null and combat.current_weapon != null and float(combat.current_weapon.blade_length) > 0.1:
		base_len = float(combat.current_weapon.blade_length)
	elif is_instance_valid(weapon) and float(weapon.blade_length) > 0.1:
		base_len = float(weapon.blade_length)
	return base_len * 1.18

func try_cast(facing: Vector3) -> bool:
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	var cast_tint: Color = FIRE_HIT_TINT if norm_elem == &"fire" else (LIGHTNING_HIT_TINT if norm_elem == &"lightning" else (ICE_HIT_TINT if norm_elem == &"ice" else (Color(0.86, 0.90, 0.96) if norm_elem == &"ink" else STEEL_TINT)))
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), wave1_damage_multiplier,
			0.24, 1.4, 0.0, cast_tint):
		return false
	fired_count = 0
	impact_hold_remaining = 0.0
	wave3_hitstop_applied = false
	body.velocity = Vector3.ZERO
	if effects != null:
		if "element_type" in effects:
			effects.element_type = element_type
		if effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
	CombatSFX.play(self, &"attack_light_swing", 1.02, -3.0, 0.02)
	return true

func _physics_process(delta: float) -> void:
	if _active_waves.is_empty():
		return
	if not is_instance_valid(body):
		_active_waves.clear()
		return
	var world := body.get_world_3d()
	for i in range(_active_waves.size() - 1, -1, -1):
		var wave: Dictionary = _active_waves[i]
		var step_dist: float = float(wave["speed"]) * delta
		var prev_dist: float = float(wave["traveled"])
		var next_dist: float = minf(prev_dist + step_dist, float(wave["max_range"]))
		var dir: Vector3 = wave["dir"]
		var origin: Vector3 = wave["origin"]
		var prev_pos: Vector3 = origin + dir * prev_dist
		var next_pos: Vector3 = origin + dir * next_dist
		wave["traveled"] = next_dist

		# 穿透路径碰撞检测（按帧扫掠盒，避免高速刀气穿模漏判）
		if world != null:
			_sample_wave_hits(world, wave, prev_pos, next_pos)

		# 地面风压划痕 / 元素轨迹余韵生成
		var next_streak_at: float = float(wave["next_streak_at"])
		var ground_y: float = float(wave["ground_y"])
		var is_heavy: bool = bool(wave["is_heavy"])
		var is_elem_wave: bool = bool(wave.get("element_vfx", false))
		var wave_elem: StringName = wave.get("element_type", &"none")
		if is_elem_wave:
			var host_w: Node = body.get_parent()
			if DisplayServer.get_name() != "headless" and host_w != null:
				while next_streak_at <= next_dist and next_streak_at < float(wave["max_range"]) - 0.30:
					var trail_pos := origin + dir * next_streak_at
					LB_ELEM_VFX.spawn_gale_wave_trail_step(host_w, trail_pos, dir, ground_y, is_heavy, wave_elem)
					next_streak_at += 1.85
			wave["next_streak_at"] = next_streak_at
		else:
			while next_streak_at <= next_dist and next_streak_at < float(wave["max_range"]) - 0.25:
				var streak_pos := Vector3(origin.x + dir.x * next_streak_at, ground_y, origin.z + dir.z * next_streak_at)
				_spawn_ground_wind_streak(streak_pos, dir, is_heavy)
				next_streak_at += GROUND_STREAK_STEP
			wave["next_streak_at"] = next_streak_at

		# 同步刀气网格位移与渐隐进度
		var vis: Node3D = wave.get("visual", null)
		if is_instance_valid(vis):
			var progress := clampf(next_dist / maxf(float(wave["max_range"]), 0.1), 0.0, 1.0)
			var rot: Basis = wave["rot"]
			var start_scl: Vector3 = wave["start_scl"]
			var end_scl: Vector3 = wave["end_scl"]
			var scl := start_scl.lerp(end_scl, pow(progress, 0.72))
			var cur_pos := next_pos
			var cur_rot := rot
			var w_age: float = float(wave.get("age", 0.0)) + delta
			wave["age"] = w_age
			if is_elem_wave and wave_elem == &"lightning":
				# 雷刀波飞行中高频轻微锯齿抖动与明暗微闪
				var right_w := dir.cross(Vector3.UP).normalized()
				var jit := sin(w_age * 115.0) * 0.055 + cos(w_age * 173.0) * 0.032
				cur_pos += right_w * jit + Vector3.UP * (sin(w_age * 141.0) * 0.035)
				cur_rot = rot * Basis(Vector3.FORWARD, sin(w_age * 128.0) * 0.05)
			vis.global_transform = Transform3D(cur_rot.scaled_local(scl), cur_pos)
			var wmat: ShaderMaterial = wave.get("shader_mat", null)
			var cmat: ShaderMaterial = wave.get("core_mat", null)
			var glow_l: OmniLight3D = wave.get("light", null)
			var diss_start := 0.68 if is_elem_wave else 0.74
			var diss := 0.0 if progress < diss_start else clampf((progress - diss_start) / (1.0 - diss_start), 0.0, 1.0)
			if wmat != null:
				wmat.set_shader_parameter("dissolve_progress", diss)
				if is_elem_wave and wave_elem == &"lightning":
					var base_hdr: float = float(wave.get("base_hdr", 1.40))
					var flicker := 0.82 + 0.32 * absf(sin(w_age * 92.0 + float(wave.get("roll_deg", 0.0))))
					wmat.set_shader_parameter("core_hdr", clampf(base_hdr * flicker, 1.05, 1.72))
				elif is_elem_wave and wave_elem == &"ice":
					# 冰刃飞行中保持平稳锋锐 + 晶格折射微闪，末段按晶格逐块脆裂消散
					var glint := 0.18 + 0.36 * pow(0.5 + 0.5 * sin(w_age * 24.0 + float(wave.get("roll_deg", 0.0))), 2.0)
					wmat.set_shader_parameter("freeze_glint", glint)
				elif is_elem_wave and wave_elem == &"ink":
					# 玄墨刀波飞行中保持高对比宣白飞白，末端干笔拉丝散尽
					pass
			if cmat != null:
				cmat.set_shader_parameter("dissolve_progress", diss)
			if is_instance_valid(glow_l):
				glow_l.light_energy = maxf(0.0, (3.4 if is_heavy else 2.2) * (1.0 - diss))

		if next_dist >= float(wave["max_range"]):
			if is_instance_valid(vis):
				vis.queue_free()
			_active_waves.remove_at(i)

func _sample_wave_hits(world: World3D, wave: Dictionary, prev_pos: Vector3, next_pos: Vector3) -> void:
	var dir: Vector3 = wave["dir"]
	var seg_len := maxf(prev_pos.distance_to(next_pos), 0.35)
	var mid := (prev_pos + next_pos) * 0.5
	var box_w: float = float(wave["width"])
	var box_h: float = float(wave["height"])
	wave_shape.size = Vector3(box_w, box_h, seg_len + 1.15)
	wave_query.transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), mid)
	var hit_ids: Dictionary = wave["hit_ids"]
	var dmg: float = float(wave["damage"])
	var stag: float = float(wave["stagger"])
	var kb: float = float(wave["knockback"])
	var hs: float = float(wave["hitstop"])
	var is_heavy: bool = bool(wave["is_heavy"])
	var wave_cast_id: int = int(wave["cast_id"])
	var right := dir.cross(Vector3.UP).normalized()
	var sweep := Vector3.DOWN if is_heavy else (right + Vector3.UP * (0.55 if float(wave["roll_deg"]) > 0.0 else -0.55)).normalized()

	var hit_any := false
	for res in world.direct_space_state.intersect_shape(wave_query):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid := target.get_instance_id()
		if hit_ids.has(tid):
			continue
		hit_ids[tid] = true
		hit_any = true
		var t_node := target as Node3D
		t_node.receive_hit(dmg)
		if stag > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stag)
		var norm_elem: StringName = VFX.normalize_element_type(element_type)
		var react_tint: Color = FIRE_HIT_TINT if norm_elem == &"fire" else (LIGHTNING_HIT_TINT if norm_elem == &"lightning" else (ICE_HIT_TINT if norm_elem == &"ice" else (Color(0.86, 0.90, 0.96) if norm_elem == &"ink" else STEEL_TINT)))
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(dir, kb, hs, react_tint)
		var hit_pt := t_node.global_position + Vector3.UP * 1.05
		if effects != null and effects.has_method("impact"):
			effects.impact(hit_pt, dir, sweep)
		report_skill_hit(t_node, dmg)
		hit.emit(wave_cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_pt)

	if hit_any:
		CombatSFX.play(self, &"attack_hit_heavy", 0.84 if is_heavy else 1.08, -2.0 if is_heavy else -4.2, 0.02)
		if is_heavy and active and not wave3_hitstop_applied:
			wave3_hitstop_applied = true
			impact_hold_remaining = maxf(impact_hold_remaining, wave3_hitstop)
		if is_heavy and DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.72, 0.22, dir * 0.14, 1.05)

func _execute_melee_slash(slash_idx: int) -> void:
	# 贴身刀身物理挥砍判定（独立于刀气去重表，贴身释放可与半月刀气形成双判爆发）
	var world := body.get_world_3d()
	if world == null:
		return
	var is_heavy := slash_idx == 2
	var radius := _get_melee_radius()
	melee_shape.radius = radius
	melee_shape.height = 2.4
	melee_query.transform = Transform3D(Basis.IDENTITY, body.global_position + Vector3.UP * 1.0)
	var min_dot := cos(deg_to_rad(75.0))
	var base_dmg := float(weapon.damage) if is_instance_valid(weapon) else 25.0
	var mult := melee_heavy_multiplier if is_heavy else melee_light_multiplier
	var dmg := base_dmg * mult
	var stag := 0.34 if is_heavy else 0.16
	var kb := 2.4 if is_heavy else 0.9
	var hs := wave3_hitstop if is_heavy else 0.025
	var right := direction.cross(Vector3.UP).normalized()
	var sweep := Vector3.DOWN if is_heavy else (right * (1.0 if slash_idx == 1 else -1.0))

	var seen := {}
	var hit_any := false
	for res in world.direct_space_state.intersect_shape(melee_query):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid := target.get_instance_id()
		if seen.has(tid):
			continue
		var t_node := target as Node3D
		var to_target := t_node.global_position - body.global_position
		to_target.y = 0.0
		var dist_sq := to_target.length_squared()
		if dist_sq > 0.25:
			var dir_xz := to_target / sqrt(dist_sq)
			if direction.dot(dir_xz) < min_dot:
				continue
		seen[tid] = true
		hit_any = true
		t_node.receive_hit(dmg)
		if t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stag)
		var norm_elem: StringName = VFX.normalize_element_type(element_type)
		var react_tint: Color = FIRE_HIT_TINT if norm_elem == &"fire" else (LIGHTNING_HIT_TINT if norm_elem == &"lightning" else (ICE_HIT_TINT if norm_elem == &"ice" else (Color(0.86, 0.90, 0.96) if norm_elem == &"ink" else STEEL_TINT)))
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, kb, hs, react_tint)
		var hit_pt := t_node.global_position + Vector3.UP * 1.02
		if effects != null and effects.has_method("impact"):
			effects.impact(hit_pt, direction, sweep)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_pt)

	if hit_any and is_heavy and not wave3_hitstop_applied:
		wave3_hitstop_applied = true
		impact_hold_remaining = maxf(impact_hold_remaining, wave3_hitstop)

func _fire_slash_and_wave(slash_idx: int) -> void:
	var is_heavy := slash_idx == 2
	var base_dmg := float(weapon.damage) if is_instance_valid(weapon) else 25.0
	var mult := wave3_damage_multiplier if is_heavy else (wave2_damage_multiplier if slash_idx == 1 else wave1_damage_multiplier)
	var roll_deg := 90.0 if is_heavy else (34.0 if slash_idx == 1 else -34.0)
	var speed := 21.0 if is_heavy else (19.5 if slash_idx == 1 else 19.0)
	var width := 1.75 if is_heavy else 2.55
	var height := 3.15 if is_heavy else 2.05
	var stag := wave3_stagger if is_heavy else (0.24 if slash_idx == 1 else 0.22)
	var kb := wave3_knockback if is_heavy else (1.6 if slash_idx == 1 else 1.4)
	var hs := wave3_hitstop if is_heavy else 0.032

	# 1. 贴身刀身物理判定
	_execute_melee_slash(slash_idx)

	# 2. 发射高速贯穿半月风压刀气
	var origin := body.global_position + Vector3.UP * (1.28 if is_heavy else 1.04) + direction * 0.72
	var yaw := atan2(-direction.x, -direction.z)
	var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(roll_deg))
	var start_scl := Vector3(1.42, 1.0, 1.38) if is_heavy else Vector3(0.95, 1.0, 0.95)
	var end_scl := Vector3(1.88, 1.0, 1.72) if is_heavy else Vector3(1.26, 1.0, 1.22)

	var wave_entry := {
		"origin": origin,
		"dir": direction,
		"ground_y": body.global_position.y + 0.036,
		"traveled": 0.0,
		"max_range": WAVE_RANGE,
		"speed": speed,
		"width": width,
		"height": height,
		"damage": base_dmg * mult,
		"stagger": stag,
		"knockback": kb,
		"hitstop": hs,
		"is_heavy": is_heavy,
		"roll_deg": roll_deg,
		"cast_id": cast_id,
		"hit_ids": {},
		"next_streak_at": 0.65,
		"next_fire_at": 0.45,
		"rot": rot,
		"start_scl": start_scl,
		"end_scl": end_scl,
		"visual": null,
		"shader_mat": null,
		"core_mat": null,
	}
	_attach_wave_visual(wave_entry)
	_active_waves.append(wave_entry)

	# 3. 本体宽幅水墨刀弧、音效、残影与冲击波
	if is_heavy:
		CombatSFX.play(self, &"attack_heavy_swing", 0.80, -0.6, 0.02)
	else:
		CombatSFX.play(self, &"attack_heavy_swing", 1.12 if slash_idx == 0 else 1.02, -2.0, 0.02)

	if DisplayServer.get_name() != "headless":
		var host := body.get_parent()
		var norm_elem: StringName = VFX.normalize_element_type(element_type)
		if host != null:
			if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
				var fallback_p := body.global_position
				var anchor_cb := func() -> Vector3:
					return body.global_position if is_instance_valid(body) else fallback_p
				LB_ELEM_VFX.spawn_gale_caster_slash(
					host,
					body.global_position + Vector3.UP * (1.16 if is_heavy else 1.02) + direction * 0.24,
					direction,
					roll_deg,
					is_heavy,
					norm_elem,
					body.global_position.y,
					anchor_cb
				)
				CombatVFX.spawn_afterimage(body.visual, host, SILVER_BODY,
					FIRE_HIT_TINT if norm_elem == &"fire" else (ICE_HIT_TINT if norm_elem == &"ice" else (Color(0.86, 0.90, 0.96) if norm_elem == &"ink" else LIGHTNING_HIT_TINT)),
					0.24 if is_heavy else 0.16, 2.5 if is_heavy else 1.9)
			else:
				# 挥砍本体宽幅水墨刀弧（贴身爆发层次）
				VFX.spawn_arc_slash(host, body.global_position + Vector3.UP * (1.16 if is_heavy else 1.02) + direction * 0.24, rot, {
					"weapon_style": &"long_blade",
					"element_type": element_type,
					"arc_deg": 168.0 if is_heavy else 148.0,
					"inner_radius": 0.76,
					"outer_radius": 2.35 if is_heavy else 1.95,
					"start_scale": Vector3(0.84, 1.0, 0.84),
					"end_scale": Vector3(1.36, 1.0, 1.28) if is_heavy else Vector3(1.22, 1.0, 1.18),
					"travel_dist": 0.75 if is_heavy else 0.45,
					"travel_dir": direction,
					"duration": 0.34 if is_heavy else 0.27,
					"streak_density": 14.0,
					"tail_fray": 1.66,
					"razor_width": 0.072 if is_heavy else 0.062,
					"core_hdr": 4.5 if is_heavy else 3.7,
					"ink_edge_strength": 0.80,
					"dual_layer": is_heavy,
				})
				CombatVFX.spawn_afterimage(body.visual, host, SILVER_BODY,
					SILVER_CORE if is_heavy else SILVER_RIM, 0.24 if is_heavy else 0.16, 2.7 if is_heavy else 2.0)
				VFX.spawn_shockwave_ring(host, origin, direction, 3.6 if is_heavy else 2.4, 0.24 if is_heavy else 0.18, {
					"weapon_style": &"long_blade",
					"element_type": element_type,
					"ring_thickness": 0.085,
					"core_hdr": 4.4 if is_heavy else 3.6,
					"ink_edge_strength": 0.66,
					"cone_depth": 0.55 if is_heavy else 0.35,
					"advance_dist": 0.9 if is_heavy else 0.5,
				})
				if is_heavy:
					VFX.spawn_shockwave_ring(host, body.global_position + Vector3.UP * 0.12 + direction * 0.95, Vector3.UP, 4.8, 0.32, {
						"weapon_style": &"long_blade",
						"element_type": element_type,
						"ring_thickness": 0.09,
						"radial_streaks": 18.0,
						"core_hdr": 4.4,
						"ink_edge_strength": 0.72,
					})
					VFX.spawn_ground_dust_burst(host, body.global_position + Vector3.UP * 0.12 + direction * 0.95, direction, 18, 1.05, 4.2, 1.35, false)
				if element_type != &"fire":
					VFX.spawn_element_accent_particles(host, origin, direction, element_type, 1.4 if is_heavy else 1.0)
		if is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.58 if is_heavy else 0.24, 0.20 if is_heavy else 0.11,
					direction * (0.12 if is_heavy else 0.05), 0.88 if is_heavy else 0.36)
			if is_heavy and body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-2.6, 0.03, 0.20)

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

	# 沉腰稳步向前微移（每刀配合稳健步法微推进，全程贴地绝不腾空）
	var forward_spd := 0.0
	if elapsed >= 0.08 and elapsed <= 0.34:
		forward_spd = 1.55 * sin(clampf((elapsed - 0.08) / 0.26, 0.0, 1.0) * PI)
	elif elapsed >= 0.44 and elapsed <= 0.70:
		forward_spd = 1.70 * sin(clampf((elapsed - 0.44) / 0.26, 0.0, 1.0) * PI)
	elif elapsed >= 0.84 and elapsed <= 1.12:
		forward_spd = 2.00 * sin(clampf((elapsed - 0.84) / 0.28, 0.0, 1.0) * PI)

	if forward_spd > 0.01:
		body.velocity.x = direction.x * forward_spd
		body.velocity.z = direction.z * forward_spd
	else:
		var decay := clampf(1.0 - step_time * 9.0, 0.0, 1.0)
		body.velocity.x *= decay
		body.velocity.z *= decay
	body.velocity.y = -6.0
	body.move_and_slide()

	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if effects != null and effects.has_method("set_blade_trail"):
		if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
			effects.set_blade_trail(false)
		else:
			var trail_on := (
				(elapsed >= 0.13 and elapsed <= 0.36)
				or (elapsed >= 0.49 and elapsed <= 0.73)
				or (elapsed >= 0.86 and elapsed <= 1.15)
			)
			effects.set_blade_trail(trail_on, 0.26 if elapsed >= 0.86 else 0.20, 4.1 if elapsed >= 0.86 else 3.4)

	while fired_count < SLASH_TIMES.size() and elapsed >= float(SLASH_TIMES[fired_count]):
		var idx := fired_count
		fired_count += 1
		_fire_slash_and_wave(idx)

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
# 视觉特效：双层 slash_ribbon 立体半月风压刀气 + 地面风压划痕
# ==============================================================================

func _get_wave_mesh() -> Mesh:
	if _cached_wave_mesh != null:
		return _cached_wave_mesh
	# 立体拱背半月刀气网格：UV.x 沿弧长 0..1，UV.y = 0 内侧尾流 -> 1 外刃刀锋（严格对齐 slash_ribbon）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 36
	var span_rad := deg_to_rad(162.0)
	var inner_r := 0.66
	var outer_r := 1.72
	for i in range(SEGMENTS):
		var u0 := float(i) / float(SEGMENTS)
		var u1 := float(i + 1) / float(SEGMENTS)
		var a0 := lerpf(-span_rad * 0.5, span_rad * 0.5, u0)
		var a1 := lerpf(-span_rad * 0.5, span_rad * 0.5, u1)
		var t0 := pow(sin(u0 * PI), 0.48)
		var t1 := pow(sin(u1 * PI), 0.48)
		var r_out0 := outer_r + 0.20 * t0
		var r_in0 := lerpf(r_out0 - 0.06, inner_r, t0)
		var r_out1 := outer_r + 0.20 * t1
		var r_in1 := lerpf(r_out1 - 0.06, inner_r, t1)
		var d0 := Vector3(sin(a0), 0.0, -cos(a0))
		var d1 := Vector3(sin(a1), 0.0, -cos(a1))

		var p0_in := d0 * r_in0 - Vector3.UP * (0.04 * t0)
		var p0_out := d0 * r_out0 + Vector3.UP * (0.06 * t0)
		var p1_in := d1 * r_in1 - Vector3.UP * (0.04 * t1)
		var p1_out := d1 * r_out1 + Vector3.UP * (0.06 * t1)

		var c0 := Color(1.0, 1.0, 1.0, clampf(t0 * 1.15, 0.12, 1.0))
		var c1 := Color(1.0, 1.0, 1.0, clampf(t1 * 1.15, 0.12, 1.0))
		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_in)
		st.set_color(c0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0_out)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_out)

		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_in)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_out)
		st.set_color(c1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1_in)
	_cached_wave_mesh = st.commit()
	return _cached_wave_mesh

func _attach_wave_visual(wave: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or body == null or body.get_parent() == null:
		return
	var host := body.get_parent()
	var is_heavy: bool = bool(wave["is_heavy"])
	var rot: Basis = wave["rot"]
	var start_scl: Vector3 = wave["start_scl"]
	var origin: Vector3 = wave["origin"]
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		var info := LB_ELEM_VFX.create_gale_wave_visual(host, origin, rot, start_scl, is_heavy, norm_elem)
		wave["visual"] = info["visual"]
		wave["shader_mat"] = info["shader_mat"]
		wave["core_mat"] = info["core_mat"]
		wave["light"] = info["light"]
		wave["element_vfx"] = true
		wave["element_type"] = norm_elem
		wave["base_hdr"] = info["base_hdr"]
		wave["age"] = 0.0
		return
	var wmesh := _get_wave_mesh()

	var root := Node3D.new()
	host.add_child(root)
	root.global_transform = Transform3D(rot.scaled_local(start_scl), origin)
	root.reset_physics_interpolation()

	# 1. 外层：宽幅水墨气浪溶解层 / 火属性宽幅流体外焰层（slash_ribbon.gdshader）
	var is_fire_wave: bool = (element_type == &"fire")
	var wmat: ShaderMaterial = VFX.create_slash_ribbon_material({
		"weapon_style": &"long_blade",
		"element_type": element_type,
		"fire_layer": 2 if is_fire_wave else 0,
		"streak_density": 14.0 if is_heavy else 12.0,
		"streak_stretch": 1.65,
		"flow_speed": 6.4,
		"tail_fray": 1.72,
		"razor_position": 0.64 if is_fire_wave else 0.89,
		"razor_width": 0.072 if is_heavy else 0.062,
		"core_hdr": 4.8 if is_heavy else 3.9,
		"edge_hdr": 1.65 if is_heavy else 1.45,
		"ink_edge_strength": 0.88 if is_fire_wave else 0.82,
		"opacity_scale": 0.96,
		"render_priority": 2,
	})
	var main_mesh: MeshInstance3D = MeshInstance3D.new()
	main_mesh.mesh = wmesh
	main_mesh.material_override = wmat
	main_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_fire_wave:
		main_mesh.scale = Vector3(1.22, 1.0, 1.22)
	root.add_child(main_mesh)

	# 2. 内层：高 HDR 银白核心立体叠加层（slash_ribbon_core.gdshader，双层微错位形成饱满立体半月波）
	var cmat := VFX.create_slash_core_material({
		"weapon_style": &"long_blade",
		"element_type": element_type,
		"streak_density": 15.0,
		"flow_speed": 7.8,
		"core_hdr": 5.4 if is_heavy else 4.2,
		"edge_hdr": 1.6,
		"core_sharpness": 11.0,
		"render_priority": 3,
	})
	for offset_y: float in [-0.045, 0.045]:
		var core_mesh := MeshInstance3D.new()
		core_mesh.mesh = wmesh
		core_mesh.material_override = cmat
		core_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core_mesh.position = Vector3(0.0, offset_y, 0.0)
		core_mesh.scale = Vector3(1.02, 1.0, 1.03)
		root.add_child(core_mesh)

	if is_heavy and element_type != &"none":
		var glow := OmniLight3D.new()
		glow.light_color = SILVER_CORE
		glow.light_energy = 2.4
		glow.omni_range = 4.6
		root.add_child(glow)

	wave["visual"] = root
	wave["shader_mat"] = wmat
	wave["core_mat"] = cmat

func _get_ground_streak_mesh() -> ArrayMesh:
	if _cached_streak_mesh != null:
		return _cached_streak_mesh
	# 修长柳叶形贴地风压划痕（沿 -Z 展开，两端尖锐收锋、绝无矩形硬边，UV 严格对齐 slash_ribbon）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 14
	var half_len := 0.95
	var max_half_w := 0.28
	for i in range(SEGS):
		var u0 := float(i) / float(SEGS)
		var u1 := float(i + 1) / float(SEGS)
		# u=0 为尾端 (+Z)，u=1 为刀气前端 (-Z)
		var z0 := lerpf(half_len, -half_len, u0)
		var z1 := lerpf(half_len, -half_len, u1)
		var env0 := pow(sin(u0 * PI), 0.72)
		var env1 := pow(sin(u1 * PI), 0.72)
		var w0 := max_half_w * env0
		var w1 := max_half_w * env1

		var p0_l := Vector3(-w0, 0.0, z0)
		var p0_r := Vector3(w0, 0.0, z0)
		var p1_l := Vector3(-w1, 0.0, z1)
		var p1_r := Vector3(w1, 0.0, z1)

		var c0 := Color(1.0, 1.0, 1.0, clampf(env0 * 1.15, 0.08, 1.0))
		var c1 := Color(1.0, 1.0, 1.0, clampf(env1 * 1.15, 0.08, 1.0))

		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_l)
		st.set_color(c0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0_r)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_r)

		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_l)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_r)
		st.set_color(c1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1_l)
	_cached_streak_mesh = st.commit()
	return _cached_streak_mesh

func _spawn_ground_wind_streak(pos: Vector3, dir: Vector3, is_heavy: bool) -> void:
	if DisplayServer.get_name() == "headless" or body == null or body.get_parent() == null:
		return
	var host := body.get_parent()
	var streak_mesh := _get_ground_streak_mesh()
	var yaw := atan2(-dir.x, -dir.z)
	var right := dir.cross(Vector3.UP).normalized()

	# 主贴地水墨风压划痕（两端尖锐柳叶形 + slash_ribbon 丝缕溶解 + 水墨暗边，彻底告别矩形白条）
	var streak := MeshInstance3D.new()
	streak.mesh = streak_mesh
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := VFX.create_slash_ribbon_material({
		"weapon_style": &"long_blade",
		"element_type": element_type,
		"streak_density": 14.0 if is_heavy else 12.0,
		"streak_stretch": 1.85,
		"flow_speed": 5.2,
		"tail_fray": 1.75,
		"razor_position": 0.50,
		"razor_width": 0.14 if is_heavy else 0.11,
		"core_hdr": 3.4 if is_heavy else 2.6,
		"edge_hdr": 1.45 if is_heavy else 1.20,
		"ink_edge_strength": 0.80,
		"opacity_scale": 0.86 if is_heavy else 0.72,
		"render_priority": 1,
	})
	streak.material_override = mat
	host.add_child(streak)

	var scl := Vector3(1.42, 1.0, 1.55) if is_heavy else Vector3(0.92, 1.0, 1.18)
	var base_b := Basis(Vector3.UP, yaw)
	streak.global_transform = Transform3D(base_b.scaled_local(scl), pos)
	streak.reset_physics_interpolation()

	var life := 0.48 if is_heavy else 0.34
	var tw := streak.create_tween()
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(streak):
			return
		var ease_u := 1.0 - pow(1.0 - u, 2.0)
		var cur_scl := scl.lerp(Vector3(scl.x * 1.18, 1.0, scl.z * 1.28), ease_u)
		streak.global_transform = Transform3D(base_b.scaled_local(cur_scl), pos + dir * (0.28 * ease_u))
		mat.set_shader_parameter("dissolve_progress", smoothstep(0.12, 1.0, u))
	, 0.0, 1.0, life)
	tw.tween_callback(streak.queue_free)

	# 巨型第 3 道刀气两侧额外撇出两道微斜细长破风刮痕 + 贴地扬尘
	if is_heavy:
		for side_sign: float in [-1.0, 1.0]:
			var sub := MeshInstance3D.new()
			sub.mesh = streak_mesh
			sub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sub_mat := VFX.create_slash_ribbon_material({
				"weapon_style": &"long_blade",
				"element_type": element_type,
				"streak_density": 15.0,
				"streak_stretch": 2.0,
				"flow_speed": 6.0,
				"tail_fray": 1.80,
				"razor_position": 0.50,
				"razor_width": 0.10,
				"core_hdr": 2.8,
				"ink_edge_strength": 0.78,
				"opacity_scale": 0.68,
				"render_priority": 1,
			})
			sub.material_override = sub_mat
			host.add_child(sub)
			var sub_b := Basis(Vector3.UP, yaw + deg_to_rad(side_sign * 14.0))
			var sub_pos := pos + right * (side_sign * 0.42) - dir * 0.18
			var sub_scl := Vector3(0.68, 1.0, 1.08)
			sub.global_transform = Transform3D(sub_b.scaled_local(sub_scl), sub_pos)
			sub.reset_physics_interpolation()
			var stw := sub.create_tween()
			stw.tween_method(func(u: float) -> void:
				if not is_instance_valid(sub):
					return
				sub_mat.set_shader_parameter("dissolve_progress", smoothstep(0.10, 1.0, u))
			, 0.0, 1.0, 0.36)
			stw.tween_callback(sub.queue_free)

		VFX.spawn_ground_dust_burst(host, pos + Vector3.UP * 0.12, dir, 7, 0.45, 2.8, 1.08, false)
