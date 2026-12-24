extends "res://scripts/combat/active_sword_skill.gd"

## 长刀 E 技能 — 挽月·双弧斩（无属性冷钢 / 破风白银）：
## 定位：超大范围清场 + 聚怪控场横扫。
## 节奏（总时长 0.75s）：
##   1. 第 1 斩（0.00s ~ 0.35s）：沉腰大开大合 300° 水平圆弧横扫（半径 1.8x 物理刀长，倍率 1.2x，顿帧 45ms），命中向刀锋前方中心微聚怪牵引。
##   2. 第 2 斩（0.35s ~ 0.75s）：反手斜上大弧爆发（倍率 1.6x，顿帧 65ms，中等击退），空中交汇形成大型「X 型白银圆月残影」。
## 取消窗口：0.62s 起开放 dodge_cancel_at / skill_cancel_at / move_cancel_at，支持 WASD 移动软取消并保留水平惯性不刹死。

const ACTION := "long_blade_crescent_twin"
const KATANA_COMBO := preload("res://assets/animations/long_blade/long_blade_katana_combo.tres")
const LONG_BLADE_FX := preload("res://scripts/combat/long_blade_skill_effects.gd")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")

const DURATION := 0.98
const SLASH1_END := 0.46
const SLASH1_HIT_TIME := 0.26
const SLASH2_HIT_TIME := 0.68
const ARC_ANGLE_DEG := 300.0
const BLADE_REACH_MULTIPLIER := 1.8

const STEEL_TINT := Color(0.92, 0.96, 1.0)
const FIRE_HIT_TINT := Color(1.0, 0.54, 0.16)
const LIGHTNING_HIT_TINT := Color(0.42, 0.82, 1.0)
const ICE_HIT_TINT := Color(0.55, 0.93, 0.91)
const INK_HIT_TINT := Color(0.86, 0.90, 0.96)
const SILVER_RIM := Color(0.84, 0.92, 1.0)
const SILVER_CORE := Color(0.98, 0.99, 1.0)
const SILVER_BODY := Color(0.06, 0.09, 0.13)

@export_range(0.5, 3.0, 0.05) var slash1_damage_multiplier := 1.2
@export_range(0.5, 3.5, 0.05) var slash2_damage_multiplier := 1.6
@export_range(0.0, 10.0, 0.1) var cooldown := 0.0
@export_range(0.0, 1.0, 0.02) var slash1_stagger := 0.32
@export_range(0.0, 1.0, 0.02) var slash2_stagger := 0.44
@export_range(0.0, 0.2, 0.005) var slash1_hitstop := 0.045
@export_range(0.0, 0.2, 0.005) var slash2_hitstop := 0.065
@export_range(0.0, 10.0, 0.1) var slash2_knockback := 3.6
@export_range(0.5, 6.0, 0.1) var pull_strength := 3.4

var slash1_fired := false
var slash2_fired := false
var fire_wave1_spawned: bool = false
var fire_wave2_spawned: bool = false
var lightning_wave1_spawned: bool = false
var lightning_wave2_spawned: bool = false
var ice_wave1_spawned: bool = false
var ice_wave2_spawned: bool = false
var ink_wave1_spawned: bool = false
var ink_wave2_spawned: bool = false
var impact_hold_remaining := 0.0
var arc_shape := CylinderShape3D.new()
var arc_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	arc_shape.radius = 2.4
	arc_shape.height = 2.5
	arc_query.shape = arc_shape
	arc_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	# 第 2 斩出伤后（0.80s 起）开放闪避、技能与移动软取消
	return CancelProfile.create(0.80, 0.80, 0.83, 0.80, false, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _sample_segment_t(dst_t: float) -> Vector3:
	# 返回 Vector3(src_t_a, src_t_b, blend_w)
	# 第 1 斩（0.00..0.46s）：复用长刀第 3 段旋身大横扫（1.08..1.62s），自然舒展不扭曲骨骼
	# 第 2 斩（0.46..0.98s）：复用长刀第 2 段反手斜上大横扫（0.54..1.05s），0.40..0.51s 做平滑过渡
	var seg1_t: float
	if dst_t <= 0.13:
		seg1_t = lerpf(1.08, 1.24, clampf(dst_t / 0.13, 0.0, 1.0))
	elif dst_t <= 0.37:
		seg1_t = lerpf(1.24, 1.56, clampf((dst_t - 0.13) / 0.24, 0.0, 1.0))
	else:
		seg1_t = lerpf(1.56, 1.64, clampf((dst_t - 0.37) / 0.14, 0.0, 1.0))

	var seg2_t: float
	if dst_t <= 0.58:
		seg2_t = lerpf(0.54, 0.67, clampf((dst_t - 0.40) / 0.18, 0.0, 1.0))
	elif dst_t <= 0.78:
		seg2_t = lerpf(0.67, 0.94, clampf((dst_t - 0.58) / 0.20, 0.0, 1.0))
	else:
		seg2_t = lerpf(0.94, 1.05, clampf((dst_t - 0.78) / maxf(DURATION - 0.78, 0.001), 0.0, 1.0))

	var blend_w := 0.0
	if dst_t >= 0.51:
		blend_w = 1.0
	elif dst_t > 0.40:
		blend_w = smoothstep(0.0, 1.0, (dst_t - 0.40) / 0.11)
	return Vector3(seg1_t, seg2_t, blend_w)

static func _build_twin_clip(src: Animation) -> Animation:
	var dst := Animation.new()
	dst.length = DURATION
	dst.loop_mode = Animation.LOOP_NONE
	const STEPS := 40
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
			var seg := _sample_segment_t(dst_t)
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
	var clip := _build_twin_clip(KATANA_COMBO)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.05, 0.14), LONG_BLADE_FX)

func _get_arc_radius() -> float:
	var base_len := 1.32
	if combat != null and combat.current_weapon != null and float(combat.current_weapon.blade_length) > 0.1:
		base_len = float(combat.current_weapon.blade_length)
	elif is_instance_valid(weapon) and float(weapon.blade_length) > 0.1:
		base_len = float(weapon.blade_length)
	return base_len * BLADE_REACH_MULTIPLIER

func try_cast(facing: Vector3) -> bool:
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	var is_pure_fire: bool = (norm_elem == &"fire")
	var is_pure_lightning: bool = (norm_elem == &"lightning")
	var is_pure_ice: bool = (norm_elem == &"ice")
	var is_pure_ink: bool = (norm_elem == &"ink")
	var cast_tint: Color = FIRE_HIT_TINT if is_pure_fire else (LIGHTNING_HIT_TINT if is_pure_lightning else (ICE_HIT_TINT if is_pure_ice else (INK_HIT_TINT if is_pure_ink else STEEL_TINT)))
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), slash1_damage_multiplier,
			slash1_stagger, 0.0, slash1_hitstop, cast_tint):
		return false
	slash1_fired = false
	slash2_fired = false
	fire_wave1_spawned = false
	fire_wave2_spawned = false
	lightning_wave1_spawned = false
	lightning_wave2_spawned = false
	ice_wave1_spawned = false
	ice_wave2_spawned = false
	ink_wave1_spawned = false
	ink_wave2_spawned = false
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null:
		if "element_type" in effects:
			effects.element_type = element_type
		if effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
	CombatSFX.play(self, &"attack_light_swing", 0.94, -2.8, 0.02)
	return true

func _query_arc_targets(radius: float, arc_deg: float) -> Array[Node3D]:
	var targets: Array[Node3D] = []
	var world := body.get_world_3d()
	if world == null:
		return targets
	arc_shape.radius = radius
	arc_shape.height = 2.5
	arc_query.transform = Transform3D(Basis.IDENTITY, body.global_position + Vector3.UP * 1.0)
	var min_dot := cos(deg_to_rad(arc_deg * 0.5))
	var seen := {}
	for res in world.direct_space_state.intersect_shape(arc_query):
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
		if dist_sq > 0.30:
			var dir_xz := to_target / sqrt(dist_sq)
			if direction.dot(dir_xz) < min_dot:
				continue
		seen[tid] = true
		targets.append(t_node)
	return targets

func _execute_slash1() -> void:
	var radius := _get_arc_radius()
	var targets := _query_arc_targets(radius, ARC_ANGLE_DEG)
	var base_dmg := float(weapon.damage) if is_instance_valid(weapon) else 25.0
	var dmg := base_dmg * slash1_damage_multiplier
	var gather_center := body.global_position + direction * (radius * 0.52)
	var right := direction.cross(Vector3.UP).normalized()
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	var is_pure_fire: bool = (norm_elem == &"fire")
	var is_pure_lightning: bool = (norm_elem == &"lightning")
	var is_pure_ice: bool = (norm_elem == &"ice")
	var is_pure_ink: bool = (norm_elem == &"ink")
	var react_tint: Color = FIRE_HIT_TINT if is_pure_fire else (LIGHTNING_HIT_TINT if is_pure_lightning else (ICE_HIT_TINT if is_pure_ice else (INK_HIT_TINT if is_pure_ink else STEEL_TINT)))

	CombatSFX.play(self, &"attack_heavy_swing", 1.06, -1.6, 0.02)
	if is_pure_fire:
		if not fire_wave1_spawned:
			fire_wave1_spawned = true
			_spawn_pure_fire_slash_wave(1, radius)
	elif is_pure_lightning:
		if not lightning_wave1_spawned:
			lightning_wave1_spawned = true
			_spawn_pure_lightning_slash_wave(1, radius)
	elif is_pure_ice:
		if not ice_wave1_spawned:
			ice_wave1_spawned = true
			_spawn_pure_ice_slash_wave(1, radius)
	elif is_pure_ink:
		if not ink_wave1_spawned:
			ink_wave1_spawned = true
			_spawn_pure_ink_slash_wave(1, radius)
	else:
		_spawn_slash1_vfx(radius)

	if not targets.is_empty():
		impact_hold_remaining = slash1_hitstop
		CombatSFX.play(self, &"attack_hit_heavy", 1.04, -3.5, 0.02)
		for t_node in targets:
			t_node.receive_hit(dmg)
			if slash1_stagger > 0.0 and t_node.has_method("apply_stagger"):
				t_node.apply_stagger(slash1_stagger)
			# 内引圆弧微聚怪：将中距离分散目标向刀锋前方中心拉扯
			var to_center := gather_center - t_node.global_position
			to_center.y = 0.0
			var dist := to_center.length()
			var pull_dir := to_center.normalized() if dist > 0.28 else direction
			var pull_force := clampf(dist * 1.45, 1.35, pull_strength) if dist > 0.28 else 0.35
			if t_node.has_method("apply_hit_reaction"):
				t_node.apply_hit_reaction(pull_dir, pull_force, slash1_hitstop, react_tint)
			var hit_pt := t_node.global_position + Vector3.UP * 1.02
			if effects != null and effects.has_method("impact"):
				effects.impact(hit_pt, pull_dir, right)
			report_skill_hit(t_node, dmg)
			hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_pt)

	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.46 if not targets.is_empty() else 0.24, 0.16, direction * 0.08, 0.65)

func _execute_slash2() -> void:
	var radius := _get_arc_radius()
	var targets := _query_arc_targets(radius, ARC_ANGLE_DEG)
	var base_dmg := float(weapon.damage) if is_instance_valid(weapon) else 25.0
	var dmg := base_dmg * slash2_damage_multiplier
	var right := direction.cross(Vector3.UP).normalized()
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	var is_pure_fire: bool = (norm_elem == &"fire")
	var is_pure_lightning: bool = (norm_elem == &"lightning")
	var is_pure_ice: bool = (norm_elem == &"ice")
	var is_pure_ink: bool = (norm_elem == &"ink")
	var react_tint: Color = FIRE_HIT_TINT if is_pure_fire else (LIGHTNING_HIT_TINT if is_pure_lightning else (ICE_HIT_TINT if is_pure_ice else (INK_HIT_TINT if is_pure_ink else STEEL_TINT)))

	CombatSFX.play(self, &"attack_heavy_swing", 0.88, -0.8, 0.02)
	if is_pure_fire:
		if not fire_wave2_spawned:
			fire_wave2_spawned = true
			_spawn_pure_fire_slash_wave(2, radius)
	elif is_pure_lightning:
		if not lightning_wave2_spawned:
			lightning_wave2_spawned = true
			_spawn_pure_lightning_slash_wave(2, radius)
	elif is_pure_ice:
		if not ice_wave2_spawned:
			ice_wave2_spawned = true
			_spawn_pure_ice_slash_wave(2, radius)
	elif is_pure_ink:
		if not ink_wave2_spawned:
			ink_wave2_spawned = true
			_spawn_pure_ink_slash_wave(2, radius)
	else:
		_spawn_slash2_x_vfx(radius)

	if not targets.is_empty():
		impact_hold_remaining = slash2_hitstop
		CombatSFX.play(self, &"attack_hit_heavy", 0.90, -2.2, 0.02)
		for t_node in targets:
			t_node.receive_hit(dmg)
			if slash2_stagger > 0.0 and t_node.has_method("apply_stagger"):
				t_node.apply_stagger(slash2_stagger)
			var away := t_node.global_position - body.global_position
			away.y = 0.0
			var push_dir := (direction * 0.65 + away.normalized() * 0.35).normalized() if away.length_squared() > 0.04 else direction
			if t_node.has_method("apply_hit_reaction"):
				t_node.apply_hit_reaction(push_dir, slash2_knockback, slash2_hitstop, react_tint)
			var hit_pt := t_node.global_position + Vector3.UP * 1.08
			if effects != null and effects.has_method("impact"):
				effects.impact(hit_pt, push_dir, (right * -0.75 + Vector3.UP * 0.66).normalized())
			report_skill_hit(t_node, dmg)
			hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_pt)

	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.76 if not targets.is_empty() else 0.38, 0.22, direction * 0.13, 1.05)
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-2.8 if not targets.is_empty() else -1.4, 0.03, 0.20)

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

	# 沉腰稳步大开大合滑步：两段挥砍各带沉稳前压，0.80s 开放移动软取消时仍保有顺滑余速
	if elapsed >= 0.08 and elapsed <= 0.39:
		var u1 := clampf((elapsed - 0.08) / 0.31, 0.0, 1.0)
		var spd1 := 2.4 * sin(u1 * PI)
		body.velocity.x = direction.x * spd1
		body.velocity.z = direction.z * spd1
	elif elapsed >= 0.52 and elapsed <= 0.80:
		var u2 := clampf((elapsed - 0.52) / 0.28, 0.0, 1.0)
		var spd2 := 2.75 * sin(pow(u2, 0.78) * PI)
		body.velocity.x = direction.x * spd2
		body.velocity.z = direction.z * spd2
	else:
		var decay := clampf(1.0 - step_time * 7.5, 0.0, 1.0)
		body.velocity.x *= decay
		body.velocity.z *= decay
	body.velocity.y = -6.0
	body.move_and_slide()

	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	var is_pure_fire: bool = (norm_elem == &"fire")
	var is_pure_lightning: bool = (norm_elem == &"lightning")
	var is_pure_ice: bool = (norm_elem == &"ice")
	var is_pure_ink: bool = (norm_elem == &"ink")
	if effects != null and effects.has_method("set_blade_trail"):
		if is_pure_fire or is_pure_lightning or is_pure_ice or is_pure_ink:
			# 纯火/纯雷/纯冰/纯玄墨标杆模式：彻底关闭原白光/旧双层丝带底片，杜绝两张皮
			effects.set_blade_trail(false)
		else:
			var trail_on := (elapsed >= 0.10 and elapsed <= 0.42) or (elapsed >= 0.52 and elapsed <= 0.86)
			effects.set_blade_trail(trail_on, 0.25, 3.7)

	if is_pure_fire:
		if not fire_wave1_spawned and elapsed >= 0.10:
			fire_wave1_spawned = true
			_spawn_pure_fire_slash_wave(1, _get_arc_radius())
		if not fire_wave2_spawned and elapsed >= 0.52:
			fire_wave2_spawned = true
			_spawn_pure_fire_slash_wave(2, _get_arc_radius())
	elif is_pure_lightning:
		if not lightning_wave1_spawned and elapsed >= 0.10:
			lightning_wave1_spawned = true
			_spawn_pure_lightning_slash_wave(1, _get_arc_radius())
		if not lightning_wave2_spawned and elapsed >= 0.52:
			lightning_wave2_spawned = true
			_spawn_pure_lightning_slash_wave(2, _get_arc_radius())
	elif is_pure_ice:
		if not ice_wave1_spawned and elapsed >= 0.10:
			ice_wave1_spawned = true
			_spawn_pure_ice_slash_wave(1, _get_arc_radius())
		if not ice_wave2_spawned and elapsed >= 0.52:
			ice_wave2_spawned = true
			_spawn_pure_ice_slash_wave(2, _get_arc_radius())
	elif is_pure_ink:
		if not ink_wave1_spawned and elapsed >= 0.10:
			ink_wave1_spawned = true
			_spawn_pure_ink_slash_wave(1, _get_arc_radius())
		if not ink_wave2_spawned and elapsed >= 0.52:
			ink_wave2_spawned = true
			_spawn_pure_ink_slash_wave(2, _get_arc_radius())

	if not slash1_fired and elapsed >= SLASH1_HIT_TIME:
		slash1_fired = true
		_execute_slash1()

	if not slash2_fired and elapsed >= SLASH2_HIT_TIME:
		slash2_fired = true
		_execute_slash2()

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
			# 移动软取消保留水平惯性不刹死，仅清除垂直贴地速度
			body.velocity.y = 0.0
		else:
			body.velocity = Vector3.ZERO
	end_cast(true, fadeout_time)

# ==============================================================================
# 视觉特效：
# - &"fire"：电影级纯火四层挥砍母版（1:1 锁死 300° 居中外径、零白光底、暗烟托底、切线/擦地火星、扫掠暖橙动态光）
# - &"none" / 其他属性：保持原版 300° 水墨圆月刀罡与 X 型虚影不变
# ==============================================================================

func _spawn_pure_fire_slash_wave(segment_index: int, radius: float) -> void:
	if DisplayServer.get_name() == "headless" or body == null or body.get_parent() == null:
		return
	var host: Node = body.get_parent()
	var yaw: float = atan2(-direction.x, -direction.z)
	var is_second: bool = (segment_index >= 2)
	var y_off: float = 1.05 if is_second else 0.98
	var roll_deg: float = 24.0 if is_second else -14.0
	var sweep_sign: float = 1.0 if is_second else -1.0
	var arc_basis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(roll_deg))
	var fallback_pos: Vector3 = body.global_position
	var anchor_cb: Callable = func() -> Vector3:
		return body.global_position if is_instance_valid(body) else fallback_pos

	# XZ 圆心严格锚定在 body.global_position（零前移、零偏左/偏右旋转漂移），确保 300° 外锋与 _query_arc_targets 1:1 重合
	var origin: Vector3 = Vector3(fallback_pos.x, fallback_pos.y + y_off, fallback_pos.z)
	VFX.spawn_cinematic_fire_slash_wave(host, origin, arc_basis, {
		"arc_deg": ARC_ANGLE_DEG,
		"hit_radius": radius,
		"outer_expand_ratio": 1.024 if is_second else 1.020,
		"inner_radius": radius * (0.33 if is_second else 0.36),
		"sweep_dir_sign": sweep_sign,
		"stereo_thickness": 0.38 if is_second else 0.34,
		"duration": 0.52 if is_second else 0.48,
		"sweep_duration": 0.17,
		"erode_start_time": 0.23 if is_second else 0.21,
		"height_offset": y_off,
		"ground_y": fallback_pos.y,
		"anchor_getter": anchor_cb,
		"core_hdr": 1.78 if is_second else 1.68,
		"lead_edge_boost": 0.38 if is_second else 0.35,
		"smoke_amount": 26 if is_second else 22,
		"ember_amount": 38 if is_second else 32,
		"light_energy": 3.75 if is_second else 3.35,
	})

func _spawn_pure_lightning_slash_wave(segment_index: int, radius: float) -> void:
	if DisplayServer.get_name() == "headless" or body == null or body.get_parent() == null:
		return
	var host: Node = body.get_parent()
	var yaw: float = atan2(-direction.x, -direction.z)
	var is_second: bool = (segment_index >= 2)
	var y_off: float = 1.05 if is_second else 0.98
	var roll_deg: float = 24.0 if is_second else -14.0
	var sweep_sign: float = 1.0 if is_second else -1.0
	var arc_basis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(roll_deg))
	var fallback_pos: Vector3 = body.global_position
	var anchor_cb: Callable = func() -> Vector3:
		return body.global_position if is_instance_valid(body) else fallback_pos

	# 1:1 复刻火弧母版 XZ 圆心锚定与内外径/起止角/多段对齐，绝不缩水或偏左
	var origin: Vector3 = Vector3(fallback_pos.x, fallback_pos.y + y_off, fallback_pos.z)
	VFX.spawn_cinematic_lightning_slash_wave(host, origin, arc_basis, {
		"arc_deg": ARC_ANGLE_DEG,
		"hit_radius": radius,
		"outer_expand_ratio": 1.024 if is_second else 1.020,
		"inner_radius": radius * (0.33 if is_second else 0.36),
		"sweep_dir_sign": sweep_sign,
		"stereo_thickness": 0.38 if is_second else 0.34,
		"duration": 0.52 if is_second else 0.48,
		"sweep_duration": 0.17,
		"erode_start_time": 0.23 if is_second else 0.21,
		"height_offset": y_off,
		"ground_y": fallback_pos.y,
		"anchor_getter": anchor_cb,
		"core_hdr": 1.44 if is_second else 1.36,
		"lead_edge_boost": 0.20 if is_second else 0.16,
		"ion_opacity": 0.15 if is_second else 0.12,
		"weld_spark_amount": 44 if is_second else 36,
		"light_energy": 5.40 if is_second else 4.80,
		"light_flash_duration": 0.076 if is_second else 0.068,
	})

func _spawn_pure_ice_slash_wave(segment_index: int, radius: float) -> void:
	if DisplayServer.get_name() == "headless" or body == null or body.get_parent() == null:
		return
	var host: Node = body.get_parent()
	var yaw: float = atan2(-direction.x, -direction.z)
	var is_second: bool = (segment_index >= 2)
	var y_off: float = 1.05 if is_second else 0.98
	var roll_deg: float = 24.0 if is_second else -14.0
	var sweep_sign: float = 1.0 if is_second else -1.0
	var arc_basis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(roll_deg))
	var fallback_pos: Vector3 = body.global_position
	var anchor_cb: Callable = func() -> Vector3:
		return body.global_position if is_instance_valid(body) else fallback_pos

	# 1:1 对齐火弧母版范围、XZ 圆心锚定与双弧节奏：固态青白冰晶弧 + 外缘 3D 青白冰棘 + 冻结定格 + 下沉寒雾与弹跳 3D 碎冰碴
	var origin: Vector3 = Vector3(fallback_pos.x, fallback_pos.y + y_off, fallback_pos.z)
	VFX.spawn_cinematic_ice_slash_wave(host, origin, arc_basis, {
		"arc_deg": ARC_ANGLE_DEG,
		"hit_radius": radius,
		"outer_expand_ratio": 1.024 if is_second else 1.020,
		"inner_radius": radius * (0.33 if is_second else 0.36),
		"sweep_dir_sign": sweep_sign,
		"stereo_thickness": 0.44 if is_second else 0.38,
		"duration": 0.84 if is_second else 0.78,
		"sweep_duration": 0.15,
		"freeze_hold": 0.16 if is_second else 0.14,
		"height_offset": y_off,
		"ground_y": fallback_pos.y,
		"anchor_getter": anchor_cb,
		"core_hdr": 1.16 if is_second else 1.12,
		"lead_edge_boost": 0.20 if is_second else 0.18,
		"flow_speed_a": 0.08,
		"flow_speed_b": 0.14,
		"crystal_tile_u": 1.65,
		"crystal_tile_v": 0.92,
		"spawn_arc_spikes": true,
		"spike_count": 7 if is_second else 6,
		"spike_scale": 0.86 if is_second else 0.72,
		"mist_amount": 26 if is_second else 20,
		"mist_lifetime": 1.42 if is_second else 1.34,
		"shard_amount": 36 if is_second else 28,
		"shard_lifetime": 1.40 if is_second else 1.32,
		"flake_amount": 24 if is_second else 18,
		"bounce_shard_amount": 20 if is_second else 16,
		"shatter_shard_amount": 18 if is_second else 14,
		"light_energy": 3.20 if is_second else 2.60,
		"container_life": 2.0,
	})

func _spawn_pure_ink_slash_wave(segment_index: int, radius: float) -> void:
	if DisplayServer.get_name() == "headless" or body == null or body.get_parent() == null:
		return
	var host: Node = body.get_parent()
	var yaw: float = atan2(-direction.x, -direction.z)
	var is_second: bool = (segment_index >= 2)
	var y_off: float = 1.05 if is_second else 0.98
	var roll_deg: float = 24.0 if is_second else -14.0
	var sweep_sign: float = 1.0 if is_second else -1.0
	var arc_basis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(roll_deg))
	var fallback_pos: Vector3 = body.global_position
	var anchor_cb: Callable = func() -> Vector3:
		return body.global_position if is_instance_valid(body) else fallback_pos

	# 双层大开大合的漆黑+宣白飞白狂草墨弧，沿切线甩出 8~12 滴黑墨点与极轻淡墨烟
	var origin: Vector3 = Vector3(fallback_pos.x, fallback_pos.y + y_off, fallback_pos.z)
	VFX.spawn_cinematic_ink_slash_wave(host, origin, arc_basis, {
		"arc_deg": ARC_ANGLE_DEG,
		"hit_radius": radius,
		"outer_expand_ratio": 1.024 if is_second else 1.020,
		"inner_radius": radius * (0.33 if is_second else 0.36),
		"sweep_dir_sign": sweep_sign,
		"stereo_thickness": 0.46 if is_second else 0.40,
		"duration": 0.72 if is_second else 0.64,
		"sweep_duration": 0.14,
		"brush_hold": 0.09 if is_second else 0.08,
		"height_offset": y_off,
		"ground_y": fallback_pos.y,
		"anchor_getter": anchor_cb,
		"flow_tile_u": 1.38 if is_second else 1.30,
		"white_edge_boost": 0.30 if is_second else 0.26,
		"droplet_amount": 11 if is_second else 9,
		"droplet_lifetime": 1.32 if is_second else 1.24,
		"mist_amount": 4 if is_second else 3,
		"mist_lifetime": 1.44 if is_second else 1.36,
		"light_energy": 0.92 if is_second else 0.76,
		"container_life": 2.25,
	})

func _spawn_slash1_vfx(radius: float) -> void:
	if DisplayServer.get_name() == "headless" or body == null or body.get_parent() == null:
		return
	var host := body.get_parent()
	var yaw := atan2(-direction.x, -direction.z)
	var center := body.global_position + Vector3.UP * 0.98 + direction * 0.16

	# 1. 第 1 斩：300° 超大半径宽幅水墨圆月刀罡（双层 slash_ribbon，轻微斜倾 -14°）
	var rot1 := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(-14.0))
	VFX.spawn_arc_slash(host, center, rot1, {
		"weapon_style": &"long_blade",
		"element_type": element_type,
		"arc_deg": ARC_ANGLE_DEG,
		"inner_radius": radius * 0.48,
		"outer_radius": radius * 1.06,
		"start_scale": Vector3(0.78, 1.0, 0.78),
		"end_scale": Vector3(1.16, 1.0, 1.16),
		"travel_dist": 0.26,
		"travel_dir": direction,
		"spin_deg": -44.0,
		"duration": 0.42,
		"streak_density": 13.0,
		"streak_stretch": 1.45,
		"tail_fray": 1.65,
		"razor_width": 0.068,
		"core_hdr": 4.2,
		"edge_hdr": 1.50,
		"ink_edge_strength": 0.80,
		"dual_layer": true,
	})

	# 2. 向内聚拢的气流丝线（契合第 1 斩内引微聚怪）+ 角色水墨残影
	var gather_pt := body.global_position + direction * (radius * 0.50) + Vector3.UP * 0.96
	VFX.spawn_inward_airflow(host, gather_pt, radius * 1.05, 0.28, {
		"weapon_style": &"long_blade",
		"element_type": element_type,
		"strand_count": 7,
		"core_hdr": 3.0,
		"ink_edge_strength": 0.72,
	})
	CombatVFX.spawn_afterimage(body.visual, host, SILVER_BODY, SILVER_RIM, 0.22, 2.4)
	if element_type != &"fire":
		VFX.spawn_element_accent_particles(host, gather_pt, direction, element_type, 1.1)

func _spawn_slash2_x_vfx(radius: float) -> void:
	if DisplayServer.get_name() == "headless" or body == null or body.get_parent() == null:
		return
	var host := body.get_parent()
	var yaw := atan2(-direction.x, -direction.z)
	var center := body.global_position + Vector3.UP * 1.06 + direction * 0.22

	# 1. 第 2 斩：反手斜上 300° 爆发宽幅水墨圆月刀罡
	var rot_sweep := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(24.0))
	VFX.spawn_arc_slash(host, center, rot_sweep, {
		"weapon_style": &"long_blade",
		"element_type": element_type,
		"arc_deg": ARC_ANGLE_DEG,
		"inner_radius": radius * 0.46,
		"outer_radius": radius * 1.12,
		"start_scale": Vector3(0.84, 1.0, 0.84),
		"end_scale": Vector3(1.24, 1.0, 1.24),
		"travel_dist": 0.42,
		"travel_dir": direction,
		"spin_deg": 48.0,
		"duration": 0.45,
		"streak_density": 14.0,
		"tail_fray": 1.72,
		"razor_width": 0.072,
		"core_hdr": 4.6,
		"edge_hdr": 1.62,
		"ink_edge_strength": 0.82,
		"dual_layer": true,
	})

	# 2. 空中短暂残留 0.25s 的半透明「X 型水墨圆月虚影」（前 0.25s 稳态留影，随后 0.21s 丝缕撕裂溶解）
	var x_origin := body.global_position + Vector3.UP * 1.12 + direction * 0.45
	for roll_sign: float in [-1.0, 1.0]:
		var rot_x := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(32.0 * roll_sign))
		VFX.spawn_arc_slash(host, x_origin, rot_x, {
			"weapon_style": &"long_blade",
			"element_type": element_type,
			"arc_deg": 182.0,
			"inner_radius": radius * 0.45,
			"outer_radius": radius * 1.14,
			"start_scale": Vector3(0.94, 1.0, 0.94),
			"end_scale": Vector3(1.18, 1.0, 1.18),
			"travel_dist": 0.48,
			"travel_dir": direction,
			"duration": 0.54,
			"dissolve_delay": 0.54, # 0.54 * 0.54 ≈ 0.29s 清晰半透明水墨圆月虚影残留
			"head_sweep_speed": 7.0,
			"streak_density": 12.0,
			"tail_fray": 1.62,
			"razor_width": 0.062,
			"core_hdr": 3.4,
			"edge_hdr": 1.38,
			"ink_edge_strength": 0.84,
			"opacity_scale": 0.78,
			"dual_layer": true,
			"skip_fire_preset": true,
		})

	# 3. 交汇点扩散空气冲击波环（新底座 shockwave_ring）+ 残影 + 冷白闪光
	var burst_pt := body.global_position + direction * (radius * 0.56) + Vector3.UP * 1.02
	VFX.spawn_shockwave_ring(host, burst_pt, Vector3.UP, radius * 1.85, 0.32, {
		"weapon_style": &"long_blade",
		"element_type": element_type,
		"ring_thickness": 0.088,
		"radial_streaks": 18.0,
		"core_hdr": 4.4,
		"ink_edge_strength": 0.70,
	})
	VFX.spawn_ground_dust_burst(host, body.global_position + Vector3.UP * 0.14 + direction * 0.65, direction, 16, 1.1, 3.8, 1.30, true)
	CombatVFX.spawn_afterimage(body.visual, host, SILVER_BODY, SILVER_CORE, 0.24, 2.7)
	if element_type != &"fire":
		VFX.spawn_element_accent_particles(host, burst_pt, direction, element_type, 1.35)

	if element_type != &"none":
		var flash := OmniLight3D.new()
		flash.light_color = SILVER_CORE
		flash.light_energy = 2.4
		flash.omni_range = 4.6
		host.add_child(flash)
		flash.global_position = burst_pt + Vector3.UP * 0.15
		var l_tw := flash.create_tween()
		l_tw.tween_property(flash, "light_energy", 0.0, 0.16).set_ease(Tween.EASE_OUT)
		l_tw.tween_callback(flash.queue_free)
