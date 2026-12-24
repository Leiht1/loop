extends "res://scripts/combat/active_sword_skill.gd"

## 玄铁长刀 F 技能 —— 断岳·巨月居合
## 定位：极简霸体居合蓄势 + 一刀重拔斩 + 巨型冷钢水墨半月刀波缓慢前移压制与终点延迟引爆
## 人物动作总时长 0.75s，0.55s 起开放全向取消（支持 WASD 移动软取消保留惯性），
## 巨型半月波独立于世界运行（0.45s 释放推进至 1.45s 延迟引爆），实现脱手协同压制。

const SwordEffects := preload("res://scripts/vfx/straight_sword_skill_effects.gd")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")
const LB_ELEM_VFX := preload("res://scripts/vfx/long_blade_element_vfx.gd")

const SKILL_ACTION := "long_blade_colossal_iai"
const COOLDOWN := 0.0
const TOTAL_DURATION := 0.75

# 人物阶段时间点
const STAGE_DRAW_START := 0.35
const DRAW_END_TIME := 0.50
const WAVE_LAUNCH_TIME := 0.38
const DRAW_HIT_WINDOW := Vector2(0.35, 0.46)
const DRAW_FALLBACK_TIME := 0.465

# 物理拔刀判定参数
const DRAW_DAMAGE_MULT := 1.50
const DRAW_HITSTOP := 0.095
const DRAW_STAGGER := 0.46
const DRAW_KNOCKBACK := 2.25
const DRAW_ARC_RADIUS := 2.95

# 巨型半月刀波参数
const WAVE_WIDTH := 6.0
const WAVE_HEIGHT := 3.0
const WAVE_TRAVEL_DIST := 9.2
const WAVE_MOVE_DURATION := 1.45
const WAVE_DETONATE_TIME := 1.60
const WAVE_TICK_INTERVAL := 0.24
const WAVE_TICK_DAMAGE_MULT := 0.90
const WAVE_TICK_KNOCKBACK := 1.05
const WAVE_TICK_STAGGER := 0.22
const WAVE_TICK_HITSTOP := 0.024
const WAVE_EXPLODE_DAMAGE_MULT := 2.20
const WAVE_EXPLODE_KNOCKBACK := 4.30
const WAVE_EXPLODE_STAGGER := 0.58
const WAVE_EXPLODE_HITSTOP := 0.085
const WAVE_EXPLODE_RADIUS := 4.65

var hitstop_remaining := 0.0
var _second_glint_fired := false
var _draw_started := false
var _draw_fallback_checked := false
var _wave_launched := false
var _trail_stopped := false
var _draw_hit_targets: Dictionary = {}
var _damage_method_cache: Dictionary = {}
var _active_wave_count: int = 0

static var _cached_colossal_wave_mesh: ArrayMesh

func has_pending_world_effects() -> bool:
	return _active_wave_count > 0

func _on_colossal_wave_finished(done_src_id: int, wave_combat: Node) -> void:
	_active_wave_count = maxi(0, _active_wave_count - 1)
	var owned_by_clone: bool = combat != null and (combat.is_in_group("shadow_clones") or combat.has_method("is_clone_active"))
	if not active and done_src_id > 0 and not owned_by_clone:
		if is_instance_valid(wave_combat) and wave_combat.has_method("notify_cast_ended"):
			wave_combat.notify_cast_ended(done_src_id)
		elif combat != null and combat.has_method("notify_cast_ended"):
			combat.notify_cast_ended(done_src_id)
		elif get_tree() != null:
			get_tree().call_group("enemies", "clear_element_mark_by_source", done_src_id)

func create_default_cancel_profile() -> Resource:
	var profile := CancelProfile.new()
	# 拔刀出伤后（约 0.55s 起）开放闪避、技能与 WASD 移动软取消
	profile.dodge_cancel_at = 0.55
	profile.skill_cancel_at = 0.55
	profile.combo_cancel_at = 0.58
	profile.move_cancel_at = 0.55
	profile.allow_hit_confirm_cancel = false
	# 0.00s ~ 0.35s 沉腰居合蓄势及拔刀出刀瞬间全程霸体防打断
	profile.hyper_armor_window = Vector2(0.0, 0.48)
	return profile

func get_hitstop_remaining() -> float:
	return hitstop_remaining

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var clip := _build_skill_clip(clips)
	install_skill(owner_combat, clips, clip, SKILL_ACTION, "combat", Vector2(0.05, 0.14), SwordEffects)

func try_cast(facing: Vector3) -> bool:
	var aim := _resolve_cast_direction(facing)
	if not begin_cast(
		aim,
		COOLDOWN,
		DRAW_HIT_WINDOW,
		DRAW_DAMAGE_MULT,
		DRAW_STAGGER,
		DRAW_KNOCKBACK,
		DRAW_HITSTOP,
		Color(0.96, 0.99, 1.0)
	):
		return false

	controls_motion = true
	hitstop_remaining = 0.0
	_second_glint_fired = false
	_draw_started = false
	_draw_fallback_checked = false
	_wave_launched = false
	_trail_stopped = false
	_draw_hit_targets.clear()

	if is_instance_valid(effects):
		effects.element_type = element_type
		effects.set_blade_trail(false)

	if is_instance_valid(weapon) and body != null and body.visual != null:
		weapon.configure_arc_hitbox(body.visual, 195.0, DRAW_ARC_RADIUS, 0.95, 1.50)

	# 阶段 1（0.00s ~ 0.35s）：沉腰握刀居合蓄势——白金星芒闪光 + 向内收缩冷钢气旋 + 低沉蓄力震动
	_play_iai_charge_vfx()
	return true

func step(delta: float) -> void:
	if not active:
		return

	if hitstop_remaining > 0.0:
		var held := minf(hitstop_remaining, delta)
		hitstop_remaining -= held
		if combat != null and "input_buffer" in combat:
			for entry in combat.input_buffer:
				entry["expires_at"] = float(entry["expires_at"]) + held
		var rem := delta - held
		if rem <= 0.0:
			return
		delta = rem

	var prev_elapsed := elapsed
	advance_attack(delta)

	# 蓄势二段锐芒闪光（临近出刀提示）
	if not _second_glint_fired and elapsed >= 0.22:
		_second_glint_fired = true
		_play_charge_peak_glint()

	# 阶段 2（0.35s ~ 0.50s）：一刀横/斜拔斩
	if not _draw_started and elapsed >= STAGE_DRAW_START:
		_draw_started = true
		_play_draw_slash_vfx()

	if not _draw_fallback_checked and elapsed >= DRAW_FALLBACK_TIME:
		_draw_fallback_checked = true
		_check_draw_fallback_hits()

	# 阶段 3（约 0.43s ~ 0.45s）：斩出独立巨型冷钢水墨半月刀波（脱手推进至 1.45s 延迟引爆）
	if not _wave_launched and elapsed >= WAVE_LAUNCH_TIME:
		_wave_launched = true
		_spawn_colossal_crescent_wave()

	if not _trail_stopped and elapsed >= 0.54:
		_trail_stopped = true
		if is_instance_valid(effects):
			effects.set_blade_trail(false)

	_apply_motion(prev_elapsed, elapsed, delta)

	if elapsed >= TOTAL_DURATION:
		controls_motion = false
		if is_instance_valid(effects):
			effects.set_blade_trail(false)
		end_cast(true)

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	controls_motion = false
	hitstop_remaining = 0.0
	if is_instance_valid(effects):
		effects.set_blade_trail(false)
	if body != null:
		if preserve_momentum:
			var planar := Vector3(body.velocity.x, 0.0, body.velocity.z)
			if planar.length() > 6.5:
				planar = planar.normalized() * 6.5
			body.velocity.x = planar.x
			body.velocity.z = planar.z
		else:
			body.velocity.x = 0.0
			body.velocity.z = 0.0
	# 注意：已释放的巨型半月波独立于世界节点继续缓慢推进并按时引爆，不受本体取消打断
	end_cast(true, fadeout_time)

func on_hit(target: Node3D, position: Vector3) -> void:
	if not active:
		return
	var tid := target.get_instance_id()
	if _draw_hit_targets.has(tid):
		return
	_draw_hit_targets[tid] = true
	hitstop_remaining = maxf(hitstop_remaining, DRAW_HITSTOP)
	super.on_hit(target, position)
	_on_draw_physical_impact(position)

func _resolve_cast_direction(facing: Vector3) -> Vector3:
	if body != null and body.camera_rig != null and not Input.is_key_pressed(KEY_ALT):
		var move_in := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		if move_in.length_squared() > 0.04:
			var aim := Vector3(move_in.x, 0.0, move_in.y).rotated(Vector3.UP, body.camera_rig.rotation.y)
			if aim.length_squared() > 0.001:
				return aim.normalized()
	var flat := Vector3(facing.x, 0.0, facing.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD

func _apply_motion(prev_t: float, cur_t: float, delta: float) -> void:
	if body == null:
		return
	var horiz_vel := Vector3.ZERO
	if cur_t >= STAGE_DRAW_START and cur_t <= DRAW_END_TIME:
		# 沉稳重拔半步踏前（约 0.85m），与高速飞掠的 Q 惊鸿居合形成厚重反差
		var dur := maxf(DRAW_END_TIME - STAGE_DRAW_START, 0.01)
		var u0 := clampf((prev_t - STAGE_DRAW_START) / dur, 0.0, 1.0)
		var u1 := clampf((cur_t - STAGE_DRAW_START) / dur, 0.0, 1.0)
		var p0 := 0.5 * (1.0 - cos(u0 * PI))
		var p1 := 0.5 * (1.0 - cos(u1 * PI))
		horiz_vel = direction * (0.85 * maxf(0.0, p1 - p0) / maxf(delta, 0.001))
	elif cur_t > DRAW_END_TIME:
		var tail_u := clampf((cur_t - DRAW_END_TIME) / maxf(TOTAL_DURATION - DRAW_END_TIME, 0.01), 0.0, 1.0)
		horiz_vel = direction * lerpf(2.2, 0.0, tail_u)

	body.velocity.x = horiz_vel.x
	body.velocity.z = horiz_vel.z
	if body.is_on_floor():
		body.velocity.y = 0.0
	else:
		body.velocity.y = maxf(body.velocity.y - 22.0 * delta, -18.0)
	body.move_and_slide()

func _get_world_host() -> Node:
	if body != null and body.get_parent() != null:
		return body.get_parent()
	return get_tree().current_scene if get_tree() != null else null

func _get_base_damage() -> float:
	if combat != null and combat.current_weapon != null:
		return float(combat.current_weapon.base_damage)
	return 25.0

func _get_hilt_position() -> Vector3:
	if is_instance_valid(weapon):
		return weapon.to_global(Vector3(0.0, 0.14, 0.0))
	var right := direction.cross(Vector3.UP).normalized()
	return body.global_position + Vector3.UP * 0.92 - right * 0.24 + direction * 0.16

func _play_iai_charge_vfx() -> void:
	CombatSFX.play(self, &"ult_moon_sheathe", 0.72, -3.5, 0.02)
	if DisplayServer.get_name() == "headless" or body == null:
		return
	var host := _get_world_host()
	if host == null:
		return
	var hilt := _get_hilt_position()
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		LB_ELEM_VFX.spawn_colossal_charge_cue(host, hilt, body.global_position, direction, norm_elem, false)
	else:
		var glint_params := {
			"weapon_style": &"long_blade",
			"element_type": element_type,
			"core_color": Color(1.0, 0.98, 0.90),
			"edge_color": Color(0.76, 0.86, 0.96),
			"ink_edge_color": Color(0.05, 0.08, 0.13),
			"core_hdr": 6.2,
			"ray_count": 3,
			"light_energy": 3.2,
		}
		if element_type != &"none":
			glint_params.erase("core_color")
			glint_params.erase("edge_color")
			glint_params.erase("ink_edge_color")
		# 刀镡高亮度白金星芒闪光
		VFX.spawn_star_glint(host, hilt, 1.22, 0.30, glint_params)
		# 向内收缩的冷钢气旋
		VFX.spawn_inward_airflow(host, body.global_position + Vector3.UP * 0.95, 2.85, 0.33, {
			"weapon_style": &"long_blade",
			"element_type": element_type,
			"strand_count": 8,
			"core_hdr": 3.4,
			"ink_edge_strength": 0.76,
		})
		# 低沉蓄力贴地气浪与震动
		VFX.spawn_ground_dust_burst(host, body.global_position + Vector3.UP * 0.08, direction, 12, 1.15, 2.2, 0.95, true)
	if is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.15, 0.30, Vector3(0.0, -0.025, 0.0), 0.18)
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-2.4, 0.28, 0.18)

func _play_charge_peak_glint() -> void:
	if DisplayServer.get_name() == "headless" or body == null:
		return
	var host := _get_world_host()
	if host == null:
		return
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		LB_ELEM_VFX.spawn_colossal_charge_cue(host, _get_hilt_position(), body.global_position, direction, norm_elem, true)
		return
	VFX.spawn_star_glint(host, _get_hilt_position(), 1.48, 0.15, {
		"weapon_style": &"long_blade",
		"element_type": element_type,
		"core_hdr": 6.8,
		"ray_count": 2,
		"tilt_deg": 18.0,
		"light_energy": 3.6,
	})

func _play_draw_slash_vfx() -> void:
	CombatSFX.play(self, &"attack_heavy_swing", 0.70, -0.5, 0.02)
	var host := _get_world_host()
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		if is_instance_valid(effects):
			effects.set_blade_trail(false)
		if DisplayServer.get_name() != "headless" and host != null and body != null:
			var fallback_p := body.global_position
			var anchor_cb := func() -> Vector3:
				return body.global_position if is_instance_valid(body) else fallback_p
			LB_ELEM_VFX.spawn_colossal_draw_slash(host, body.global_position, direction, norm_elem, anchor_cb)
			CombatVFX.spawn_afterimage(
				body.visual,
				host,
				Color(0.05, 0.08, 0.12),
				Color(1.0, 0.56, 0.18) if norm_elem == &"fire" else (Color(0.56, 0.92, 1.0) if norm_elem == &"ice" else (Color(0.86, 0.90, 0.96) if norm_elem == &"ink" else Color(0.45, 0.84, 1.0))),
				0.24,
				2.6
			)
	else:
		if is_instance_valid(effects):
			effects.set_blade_trail(true, 0.24, 4.6)
			effects.spawn_step_dust(body.global_position, direction, true)

		if DisplayServer.get_name() != "headless" and host != null and body != null:
			CombatVFX.spawn_afterimage(
				body.visual,
				host,
				Color(0.05, 0.08, 0.12),
				Color(0.86, 0.94, 1.0),
				0.24,
				2.8
			)
			VFX.spawn_shockwave_ring(host, body.global_position + Vector3.UP * 0.12 + direction * 0.85, Vector3.UP, 4.6, 0.28, {
				"weapon_style": &"long_blade",
				"element_type": element_type,
				"ring_thickness": 0.10,
				"core_hdr": 3.8,
				"ink_edge_strength": 0.72,
			})
	if DisplayServer.get_name() != "headless" and body != null and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.44, 0.18, direction * 0.12, 0.65)
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-3.6, 0.03, 0.22)

func _check_draw_fallback_hits() -> void:
	# 在 weapon 原生弧面窗口结束后补判尚未命中的身前敌人（严格去重，防止双判也防止漏判）
	var dmg := _get_base_damage() * DRAW_DAMAGE_MULT
	var targets := _collect_sphere_targets(body.global_position + direction * 1.15 + Vector3.UP * 1.0, DRAW_ARC_RADIUS)
	var any_hit := false
	for tgt: Node3D in targets:
		var tid := tgt.get_instance_id()
		if _draw_hit_targets.has(tid):
			continue
		var to_tgt := tgt.global_position - body.global_position
		to_tgt.y = 0.0
		if to_tgt.length_squared() > 0.36 and to_tgt.normalized().dot(direction) < -0.20:
			continue
		_draw_hit_targets[tid] = true
		var push := to_tgt.normalized() if to_tgt.length_squared() > 0.01 else direction
		var hit_pt := tgt.global_position + Vector3.UP * 1.05
		if _apply_damage_to_target(tgt, dmg, hit_pt, push, DRAW_STAGGER, DRAW_KNOCKBACK, DRAW_HITSTOP):
			any_hit = true
			report_skill_hit(tgt, dmg)
			hit.emit(cast_id, Engine.get_physics_frames(), elapsed, tgt, hit_pt)
			_on_draw_physical_impact(hit_pt)
	if any_hit:
		hitstop_remaining = maxf(hitstop_remaining, DRAW_HITSTOP)

func _on_draw_physical_impact(pos: Vector3) -> void:
	CombatSFX.play(self, &"attack_hit_heavy", 0.78, -1.0, 0.02)
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host != null:
		if VFX.normalize_element_type(element_type) == &"ice":
			VFX.spawn_ice_crystal_hit_impact(host, pos, -direction, 1.35)
		elif VFX.normalize_element_type(element_type) == &"ink":
			VFX.spawn_ink_hit_impact(host, pos, -direction, 1.25)
		else:
			var sw := direction.cross(Vector3.UP).normalized()
			VFX.spawn_hit_spark_burst(host, pos, -direction, sw, 1.55, {
				"weapon_style": &"long_blade",
				"element_type": element_type,
				"slash_count": 3,
				"core_hdr": 6.0,
				"spark_amount": 22,
				"light_energy": 2.8,
			})
	if body != null and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.68, 0.24, direction * 0.18, 1.05)
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-5.0, 0.03, 0.25)

func _spawn_colossal_crescent_wave() -> void:
	var host := _get_world_host()
	if host == null or body == null:
		return
	_active_wave_count += 1
	var wave := ColossalCrescentWave.new()
	wave.setup(
		self,
		body,
		host,
		body.global_position + direction * 0.45,
		direction,
		_get_base_damage(),
		element_type,
		_get_colossal_wave_mesh(),
		active_source_cast_id,
		combat
	)
	host.add_child(wave)

# ==============================================================================
# 程序化超宽纯水平薄刃弧光（跨度约 15m、大半径舒展弯弧、极薄单面剃刀锋）
# ==============================================================================

static func _get_colossal_wave_mesh() -> ArrayMesh:
	if _cached_colossal_wave_mesh != null:
		return _cached_colossal_wave_mesh
	# 面向 -Z 纯水平飞出的超宽薄刃弧光（对标几乎横跨全场的巨型弯弧）：
	# - 半径 8.6m、张角 120° -> 横向展宽约 14.9m（推进微扩后约 16m）
	# - 纯水平零倾斜单薄锐片，中段弦宽约 1.38m、两翼急收尖锐月角
	# - UV.x 沿月弧 0..1，UV.y 从内刃背 0 到极锐外刀锋 1（对齐 slash_ribbon.gdshader）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 72
	var span_rad := deg_to_rad(120.0)
	const OUTER_RADIUS := 8.60
	const MID_CHORD := 1.38
	var z_shift := OUTER_RADIUS * 0.84

	for i in range(SEGS):
		var u0 := float(i) / float(SEGS)
		var u1 := float(i + 1) / float(SEGS)
		var a0 := lerpf(-span_rad * 0.5, span_rad * 0.5, u0)
		var a1 := lerpf(-span_rad * 0.5, span_rad * 0.5, u1)
		var taper0 := pow(sin(u0 * PI), 0.72)
		var taper1 := pow(sin(u1 * PI), 0.72)

		var r_out0 := OUTER_RADIUS + 0.14 * taper0
		var r_out1 := OUTER_RADIUS + 0.14 * taper1
		var r_in0 := r_out0 - maxf(0.03, MID_CHORD * taper0)
		var r_in1 := r_out1 - maxf(0.03, MID_CHORD * taper1)

		var d0 := Vector3(sin(a0), 0.0, -cos(a0))
		var d1 := Vector3(sin(a1), 0.0, -cos(a1))

		# 完全水平平面，极薄无厚重叠层
		var p0_out := Vector3(d0.x * r_out0, 0.0, d0.z * r_out0 + z_shift)
		var p1_out := Vector3(d1.x * r_out1, 0.0, d1.z * r_out1 + z_shift)
		var p0_in := Vector3(d0.x * r_in0, 0.0, d0.z * r_in0 + z_shift)
		var p1_in := Vector3(d1.x * r_in1, 0.0, d1.z * r_in1 + z_shift)

		var c0 := Color(1.0, 1.0, 1.0, clampf(pow(sin(u0 * PI), 0.28), 0.05, 1.0))
		var c1 := Color(1.0, 1.0, 1.0, clampf(pow(sin(u1 * PI), 0.28), 0.05, 1.0))

		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_in)
		st.set_color(c0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0_out)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_out)

		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_in)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_out)
		st.set_color(c1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1_in)

	_cached_colossal_wave_mesh = st.commit()
	return _cached_colossal_wave_mesh

# ==============================================================================
# 动捕切片动画构建（100% 采样长刀成品动捕，零骨骼硬拗）
# ==============================================================================

func _build_skill_clip(clips: AnimationPlayer) -> Animation:
	var src: Animation = null
	if clips != null and clips.has_animation("combo_long_blade"):
		src = clips.get_animation("combo_long_blade")
	if src == null:
		src = load("res://assets/animations/long_blade/long_blade_katana_combo.tres") as Animation
	var idle: Animation = clips.get_animation("idle") if (clips != null and clips.has_animation("idle")) else null
	if src == null:
		var fallback := Animation.new()
		fallback.length = TOTAL_DURATION
		return fallback

	# 采样长刀第 4 段（1.78~2.78 纳刀弧月重斩）：
	# 0.00~0.35: 沉腰握刀居合蓄势 (1.78 -> 1.96 慢速沉稳蓄压)
	# 0.35~0.50: 极快大开大合拔刀横/斜重斩 (1.96 -> 2.36 极速爆发)
	# 0.50~0.75: 自然收势残心 (2.36 -> 2.70 并平滑回 idle)
	var segs := [
		[0.00, 0.35, 1.78, 1.96],
		[0.35, 0.50, 1.96, 2.36],
		[0.50, TOTAL_DURATION, 2.36, 2.70],
	]
	return _sample_segmented_clip(src, idle, segs, TOTAL_DURATION)

func _sample_segmented_clip(src: Animation, idle: Animation, segs: Array, total_len: float) -> Animation:
	var out := Animation.new()
	out.length = total_len
	out.loop_mode = Animation.LOOP_NONE
	var step_dt := 1.0 / 30.0
	var sample_times: Array[float] = []
	var t := 0.0
	while t < total_len - 0.001:
		sample_times.append(t)
		t += step_dt
	sample_times.append(total_len)

	var src_len := maxf(src.length, 0.05)
	for tr in range(src.get_track_count()):
		var ttype := src.track_get_type(tr)
		if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
			continue
		var path := src.track_get_path(tr)
		var bone_name := String(path).get_slice(":", 1)
		var idle_tr := idle.find_track(path, ttype) if idle != null else -1
		var new_tr := out.add_track(ttype)
		out.track_set_path(new_tr, path)
		out.track_set_interpolation_type(new_tr, Animation.INTERPOLATION_LINEAR)

		if ttype == Animation.TYPE_ROTATION_3D:
			var prev_q := Quaternion.IDENTITY
			var idle_q := idle.rotation_track_interpolate(idle_tr, 0.0).normalized() if idle_tr >= 0 else Quaternion.IDENTITY
			for k in range(sample_times.size()):
				var st := sample_times[k]
				var src_t := _map_segment_time(st, segs, src_len)
				var q := src.rotation_track_interpolate(tr, src_t).normalized()
				if idle_tr >= 0 and st > total_len - 0.10:
					var ew := smoothstep(total_len - 0.10, total_len, st)
					q = q.slerp(idle_q, ew * 0.65).normalized()
				if k > 0 and prev_q.dot(q) < 0.0:
					q = -q
				out.rotation_track_insert_key(new_tr, st, q)
				prev_q = q
		else:
			var base_p := idle.position_track_interpolate(idle_tr, 0.0) if idle_tr >= 0 else src.position_track_interpolate(tr, 0.0)
			for st in sample_times:
				var src_t := _map_segment_time(st, segs, src_len)
				var p := src.position_track_interpolate(tr, src_t)
				p.x = base_p.x
				p.z = base_p.z
				# 蓄势阶段极轻微沉腰下压，增强居合重心感而不破坏任何骨骼比例
				if bone_name == "Hips" and st < STAGE_DRAW_START:
					var crouch_w := sin(clampf(st / STAGE_DRAW_START, 0.0, 1.0) * PI)
					p.y -= 0.038 * crouch_w
				out.position_track_insert_key(new_tr, st, p)
	return out

static func _map_segment_time(t: float, segs: Array, src_len: float) -> float:
	for seg_var in segs:
		var seg: Array = seg_var
		var o0: float = float(seg[0])
		var o1: float = float(seg[1])
		if t >= o0 and t <= o1 + 0.0001:
			var u := clampf((t - o0) / maxf(o1 - o0, 0.0001), 0.0, 1.0)
			return clampf(lerpf(float(seg[2]), float(seg[3]), u), 0.0, src_len)
	return clampf(float((segs[segs.size() - 1] as Array)[3]), 0.0, src_len)

# ==============================================================================
# 目标采集与多签名安全伤害分发（同步供独立巨型半月波复用）
# ==============================================================================

func _collect_sphere_targets(center: Vector3, radius: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var seen: Dictionary = {}
	var world_3d := body.get_world_3d() if is_instance_valid(body) else null
	if world_3d != null:
		var sphere := SphereShape3D.new()
		sphere.radius = radius
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sphere
		q.transform = Transform3D(Basis.IDENTITY, center)
		q.collide_with_bodies = true
		q.collide_with_areas = true
		q.collision_mask = 0xFFFFFFFF
		q.exclude = _get_self_rids()
		var hits := world_3d.direct_space_state.intersect_shape(q, 40)
		for h in hits:
			var col: Object = h.get("collider", null)
			var tgt := _resolve_damageable_target(col)
			if tgt != null and not seen.has(tgt.get_instance_id()):
				seen[tgt.get_instance_id()] = true
				result.append(tgt)
	var st := get_tree()
	if st != null:
		for grp in ["enemies", "enemy", "training_dummy", "damageable"]:
			for n in st.get_nodes_in_group(grp):
				var tgt := _resolve_damageable_target(n)
				if tgt == null or seen.has(tgt.get_instance_id()):
					continue
				var d := tgt.global_position - center
				d.y = 0.0
				if d.length() <= radius + 0.45:
					seen[tgt.get_instance_id()] = true
					result.append(tgt)
	return result

func _collect_wave_box_targets(center: Vector3, fwd: Vector3, width_m: float, height_m: float, depth_m: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var seen: Dictionary = {}
	var world_3d := body.get_world_3d() if is_instance_valid(body) else null
	var yaw := atan2(-fwd.x, -fwd.z)
	if world_3d != null:
		var box := BoxShape3D.new()
		box.size = Vector3(width_m, height_m, depth_m)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.transform = Transform3D(Basis(Vector3.UP, yaw), center + Vector3.UP * (height_m * 0.5))
		q.collide_with_bodies = true
		q.collide_with_areas = true
		q.collision_mask = 0xFFFFFFFF
		q.exclude = _get_self_rids()
		var hits := world_3d.direct_space_state.intersect_shape(q, 40)
		for h in hits:
			var col: Object = h.get("collider", null)
			var tgt := _resolve_damageable_target(col)
			if tgt != null and not seen.has(tgt.get_instance_id()):
				seen[tgt.get_instance_id()] = true
				result.append(tgt)
	var st := get_tree()
	if st != null:
		var right := fwd.cross(Vector3.UP).normalized()
		for grp in ["enemies", "enemy", "training_dummy", "damageable"]:
			for n in st.get_nodes_in_group(grp):
				var tgt := _resolve_damageable_target(n)
				if tgt == null or seen.has(tgt.get_instance_id()):
					continue
				var rel := tgt.global_position - center
				var along := rel.dot(fwd)
				var lat := absf(rel.dot(right))
				if absf(along) <= depth_m * 0.5 + 0.45 and lat <= width_m * 0.5 + 0.45 and rel.y >= -0.6 and rel.y <= height_m + 0.6:
					seen[tgt.get_instance_id()] = true
					result.append(tgt)
	return result

func _get_self_rids() -> Array[RID]:
	var rids: Array[RID] = []
	if is_instance_valid(body):
		rids.append(body.get_rid())
	return rids

func _resolve_damageable_target(obj: Object) -> Node3D:
	if obj == null or not (obj is Node):
		return null
	var cur := obj as Node
	for _depth in range(5):
		if cur == null or cur == body or (is_instance_valid(body) and body.is_ancestor_of(cur)):
			return null
		if cur is Node3D and not _find_damage_method_info(cur).is_empty():
			return cur as Node3D
		cur = cur.get_parent()
	return null

func _find_damage_method_info(target: Node) -> Dictionary:
	var scr: Script = target.get_script() as Script
	var cache_key := scr.resource_path if (scr != null and not scr.resource_path.is_empty()) else target.get_class()
	if _damage_method_cache.has(cache_key):
		return _damage_method_cache[cache_key] as Dictionary
	var candidates := ["take_hit", "receive_hit", "apply_hit", "take_damage", "apply_damage", "hurt", "damage", "on_hit", "hit"]
	var methods := target.get_method_list()
	var found: Dictionary = {}
	for cand in candidates:
		for m in methods:
			if String(m.get("name", "")) == cand:
				found = m
				break
		if not found.is_empty():
			break
	_damage_method_cache[cache_key] = found
	return found

func _apply_damage_to_target(target: Node3D, dmg: float, hit_pos: Vector3, push_dir: Vector3,
		stagger: float, knockback: float, hitstop: float) -> bool:
	var info := _find_damage_method_info(target)
	if info.is_empty():
		return false
	var mname := String(info.get("name", ""))
	var arg_defs: Array = info.get("args", [])
	var call_args: Array = []
	var src_pos := body.global_position if is_instance_valid(body) else hit_pos - push_dir
	var flat_push := Vector3(push_dir.x, 0.0, push_dir.z)
	if flat_push.length_squared() < 0.0001:
		flat_push = direction
	else:
		flat_push = flat_push.normalized()

	var float_idx := 0
	for a_var in arg_defs:
		var a: Dictionary = a_var
		var aname := String(a.get("name", "")).to_lower()
		var atype := int(a.get("type", TYPE_NIL))
		if atype == TYPE_DICTIONARY or aname.contains("info") or aname.contains("data") or aname.contains("payload"):
			call_args.append({
				"damage": dmg,
				"position": hit_pos,
				"direction": flat_push,
				"stagger": stagger,
				"knockback": knockback,
				"hitstop": hitstop,
				"attacker": body,
				"element_type": element_type,
				"is_skill": true,
				"skill_id": get_skill_id(),
			})
		elif atype == TYPE_VECTOR3:
			if aname.contains("pos") or aname.contains("point") or aname.contains("loc"):
				call_args.append(hit_pos)
			elif aname.contains("from") or aname.contains("origin") or aname.contains("source"):
				call_args.append(src_pos)
			elif aname.contains("impulse") or aname.contains("vel") or aname.contains("knock") or aname.contains("push") or aname.contains("force"):
				call_args.append(flat_push * knockback)
			else:
				call_args.append(flat_push)
		elif atype == TYPE_OBJECT:
			call_args.append(body)
		elif atype == TYPE_STRING_NAME:
			call_args.append(element_type)
		elif atype == TYPE_STRING:
			call_args.append(String(element_type))
		elif atype == TYPE_COLOR:
			call_args.append(Color(0.96, 0.99, 1.0))
		elif atype == TYPE_BOOL:
			call_args.append(true)
		elif atype == TYPE_FLOAT or atype == TYPE_INT or atype == TYPE_NIL:
			if aname.contains("dam") or aname.contains("dmg") or aname.contains("amount") or aname.contains("val"):
				call_args.append(dmg)
			elif aname.contains("stag") or aname.contains("stun") or aname.contains("poise"):
				call_args.append(stagger)
			elif aname.contains("knock") or aname.contains("push") or aname.contains("force") or aname.contains("imp"):
				call_args.append(knockback)
			elif aname.contains("stop") or aname.contains("freeze") or aname.contains("pause"):
				call_args.append(hitstop)
			else:
				var defaults := [dmg, stagger, knockback, hitstop]
				call_args.append(defaults[mini(float_idx, defaults.size() - 1)])
			float_idx += 1
		else:
			call_args.append(null)

	target.callv(mname, call_args)
	return true

# ==============================================================================
# 独立超宽纯水平巨月刀刃实体（水平推进 + 沿弧刮擦切割 + 刀刃弧光本体过载变亮爆炸）
# ==============================================================================

class ColossalCrescentWave extends Node3D:
	const VFX_LOCAL := preload("res://scripts/vfx/vfx_factory.gd")
	const LB_ELEM_VFX_LOCAL := preload("res://scripts/vfx/long_blade_element_vfx.gd")
	const W_ARC_RADIUS := 8.60
	const W_ARC_SPAN_DEG := 120.0
	const W_ARC_Z_SHIFT := 8.60 * 0.84
	const W_WIDTH := 15.2
	const W_HEIGHT := 2.4
	const W_TRAVEL_DIST := 9.2
	const W_MOVE_DURATION := 1.45
	const W_DETONATE_TIME := 1.60
	const W_TICK_INTERVAL := 0.24
	const W_TICK_DAMAGE_MULT := 0.90
	const W_TICK_KNOCKBACK := 1.05
	const W_TICK_STAGGER := 0.22
	const W_TICK_HITSTOP := 0.024
	const W_EXPLODE_DAMAGE_MULT := 2.20
	const W_EXPLODE_KNOCKBACK := 4.40
	const W_EXPLODE_STAGGER := 0.58
	const W_EXPLODE_HITSTOP := 0.085

	var _skill: Node
	var _body: CharacterBody3D
	var _world_host: Node
	var _owner_combat: Node
	var _source_cast_id: int = 0
	var _finish_notified: bool = false
	var _start_pos := Vector3.ZERO
	var _dir := Vector3.FORWARD
	var _base_damage := 25.0
	var _element_type: StringName = &"none"
	var _wave_mesh: ArrayMesh

	var _base_basis := Basis.IDENTITY
	var _outer_mat: ShaderMaterial
	var _core_mat: ShaderMaterial
	var _light: OmniLight3D

	var _age := 0.0
	var _scrape_timer := 0.0
	var _fire_trail_timer: float = 0.0
	var _tick_timer := 0.0
	var _swell_cue_fired := false
	var _detonated := false
	var _fade_age := 0.0
	var _detonate_pos := Vector3.ZERO
	var _detonate_scale := 1.12
	var _is_element_master := false
	var _target_hit_counts: Dictionary = {}

	func setup(owner_skill: Node, owner_body: CharacterBody3D, host: Node, start_origin: Vector3,
			forward: Vector3, base_dmg: float, elem: StringName, mesh_res: ArrayMesh,
			src_cast_id: int = 0, owner_combat: Node = null) -> void:
		_skill = owner_skill
		_body = owner_body
		_world_host = host
		_source_cast_id = src_cast_id
		_owner_combat = owner_combat
		_finish_notified = false
		_start_pos = start_origin + Vector3.UP * 1.10
		_dir = Vector3(forward.x, 0.0, forward.z).normalized()
		if _dir.is_zero_approx():
			_dir = Vector3.FORWARD
		_base_damage = base_dmg
		_element_type = elem
		_wave_mesh = mesh_res

	func _exit_tree() -> void:
		_notify_wave_finished()

	func _notify_wave_finished() -> void:
		if _finish_notified:
			return
		_finish_notified = true
		if is_instance_valid(_skill) and _skill.has_method("_on_colossal_wave_finished"):
			_skill._on_colossal_wave_finished(_source_cast_id, _owner_combat)
		elif _source_cast_id > 0:
			if is_instance_valid(_owner_combat) and _owner_combat.has_method("notify_cast_ended"):
				_owner_combat.notify_cast_ended(_source_cast_id)
			elif get_tree() != null:
				get_tree().call_group("enemies", "clear_element_mark_by_source", _source_cast_id)

	func _ready() -> void:
		var yaw := atan2(-_dir.x, -_dir.z)
		# 纯水平飞出（零倾斜）
		_base_basis = Basis(Vector3.UP, yaw)
		global_transform = Transform3D(_base_basis.scaled_local(Vector3(0.92, 1.0, 0.92)), _start_pos)
		reset_physics_interpolation()
		_build_visuals()

	func _build_visuals() -> void:
		if DisplayServer.get_name() == "headless" or _wave_mesh == null:
			return
		var norm_elem: StringName = VFX_LOCAL.normalize_element_type(_element_type)
		if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
			_is_element_master = true
			var info := LB_ELEM_VFX_LOCAL.create_colossal_wave_visual(self, norm_elem)
			_outer_mat = info["outer_mat"]
			_core_mat = info["core_mat"]
			_light = info["light"]
			return
		# 超宽极薄纯水平主刀刃：黑墨重压刀背 + 一线极细冷白剃刀锋
		var outer_params := {
			"weapon_style": &"long_blade",
			"element_type": _element_type,
			"streak_density": 22.0,
			"streak_stretch": 2.4,
			"flow_speed": 4.4,
			"tail_fray": 1.30,
			"razor_position": 0.93,
			"razor_width": 0.032,
			"core_hdr": 5.4,
			"edge_hdr": 0.92,
			"ink_edge_strength": 0.96,
			"opacity_scale": 0.98,
			"render_priority": 2,
		}
		if _element_type == &"none":
			outer_params["edge_color"] = Color(0.28, 0.38, 0.50)
			outer_params["ink_edge_color"] = Color(0.02, 0.04, 0.07)
		_outer_mat = VFX_LOCAL.create_slash_ribbon_material(outer_params)
		var outer_mi := MeshInstance3D.new()
		outer_mi.mesh = _wave_mesh
		outer_mi.material_override = _outer_mat
		outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(outer_mi)

		# 严格贴合同一薄片的极锐冷白锋芒线
		_core_mat = VFX_LOCAL.create_slash_core_material({
			"weapon_style": &"long_blade",
			"element_type": _element_type,
			"streak_density": 24.0,
			"streak_stretch": 2.6,
			"flow_speed": 6.4,
			"core_hdr": 6.6,
			"edge_hdr": 0.88,
			"core_sharpness": 24.0,
			"opacity_scale": 0.96,
			"render_priority": 3,
		})
		var core_mi := MeshInstance3D.new()
		core_mi.mesh = _wave_mesh
		core_mi.material_override = _core_mat
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core_mi.scale = Vector3(1.001, 1.0, 1.002)
		add_child(core_mi)

		var pal := VFX_LOCAL.get_weapon_palette(&"long_blade", _element_type)
		_light = OmniLight3D.new()
		_light.shadow_enabled = false
		_light.light_color = (pal["core_color"] as Color).lerp(pal["edge_color"] as Color, 0.25)
		_light.light_energy = 0.0 if _element_type == &"none" else 2.8
		_light.omni_range = 10.5
		_light.position = Vector3(0.0, 0.15, -1.35)
		add_child(_light)

	func _sample_arc_world_point(origin: Vector3, scl: float, norm_u: float, radius_offset := 0.0) -> Vector3:
		var span := deg_to_rad(W_ARC_SPAN_DEG)
		var ang := lerpf(-span * 0.5, span * 0.5, norm_u)
		var r := W_ARC_RADIUS + radius_offset
		var local_pt := Vector3(sin(ang) * r, 0.0, -cos(ang) * r + W_ARC_Z_SHIFT) * scl
		return origin + _base_basis * local_pt

	func _sample_arc_world_tangent(norm_u: float) -> Vector3:
		var span := deg_to_rad(W_ARC_SPAN_DEG)
		var ang := lerpf(-span * 0.5, span * 0.5, norm_u)
		var local_tan := Vector3(cos(ang), 0.0, sin(ang)).normalized()
		return (_base_basis * local_tan).normalized()

	func _sample_arc_world_outward(norm_u: float) -> Vector3:
		var span := deg_to_rad(W_ARC_SPAN_DEG)
		var ang := lerpf(-span * 0.5, span * 0.5, norm_u)
		var local_out := Vector3(sin(ang), 0.0, -cos(ang)).normalized()
		return (_base_basis * local_out).normalized()

	func _physics_process(delta: float) -> void:
		_age += delta

		if not _detonated:
			# 1. 沉重缓慢水平前移（0.00s ~ 0.85s 推进 6.8m，0.85s ~ 0.95s 终点停顿整条弧刃过载变亮蓄爆）
			var move_u := clampf(_age / W_MOVE_DURATION, 0.0, 1.0)
			var eased_dist := 1.0 - pow(1.0 - move_u, 1.85)
			var cur_pos := _start_pos + _dir * (W_TRAVEL_DIST * eased_dist)

			var width_scl := lerpf(0.92, 1.08, minf(move_u * 2.0, 1.0))
			var jitter := Vector3.ZERO
			if _age >= W_MOVE_DURATION:
				var swell_u := clampf((_age - W_MOVE_DURATION) / maxf(W_DETONATE_TIME - W_MOVE_DURATION, 0.01), 0.0, 1.0)
				width_scl = lerpf(1.08, 1.14, swell_u * swell_u)
				# 蓄爆临界：整条刀刃高频微颤 + 沿整条弧线极速增亮白炽化
				var vib := sin(_age * 165.0) * 0.045 * swell_u
				jitter = _dir * vib
				if _is_element_master:
					var norm_elem: StringName = VFX_LOCAL.normalize_element_type(_element_type)
					if norm_elem == &"fire":
						if _outer_mat != null:
							_outer_mat.set_shader_parameter("core_hdr", lerpf(1.92, 2.34, swell_u))
							_outer_mat.set_shader_parameter("lead_edge_boost", lerpf(0.46, 0.70, swell_u))
						if _light != null:
							_light.light_energy = lerpf(3.6, 6.2, swell_u)
					elif norm_elem == &"ice":
						# 终点冻结定格：低过曝克制冷霜高光 + 沿 15m 弧刃凝结一排大型 3D 青白冰棘
						jitter = Vector3.ZERO
						if _outer_mat != null:
							_outer_mat.set_shader_parameter("core_hdr", lerpf(1.14, 1.24, swell_u))
							_outer_mat.set_shader_parameter("freeze_glint", lerpf(0.20, 0.85, swell_u))
							_outer_mat.set_shader_parameter("lead_edge_boost", lerpf(0.18, 0.28, swell_u))
						if _light != null:
							_light.light_energy = lerpf(2.8, 4.2, swell_u)
					elif norm_elem == &"ink":
						# 峰值略微粘滞，随后按气泡孔洞腐蚀解体
						jitter = Vector3.ZERO
						if _outer_mat != null:
							_outer_mat.set_shader_parameter("core_hdr", lerpf(1.10, 1.16, swell_u))
							_outer_mat.set_shader_parameter("wet_glint", lerpf(0.22, 0.78, swell_u))
							_outer_mat.set_shader_parameter("lead_edge_boost", lerpf(0.18, 0.26, swell_u))
						if _light != null:
							_light.light_energy = lerpf(2.2, 3.0, swell_u)
					else:
						var strobe := 0.85 + 0.35 * absf(sin(_age * 115.0))
						if _outer_mat != null:
							_outer_mat.set_shader_parameter("core_hdr", clampf(lerpf(1.48, 1.92, swell_u) * strobe, 1.15, 2.02))
						if _light != null:
							_light.light_energy = lerpf(4.2, 6.8, swell_u) * strobe
				else:
					if _core_mat != null:
						_core_mat.set_shader_parameter("core_hdr", lerpf(6.6, 12.5, swell_u))
						_core_mat.set_shader_parameter("edge_hdr", lerpf(0.88, 2.8, swell_u))
						_core_mat.set_shader_parameter("core_sharpness", lerpf(24.0, 10.0, swell_u))
					if _outer_mat != null:
						_outer_mat.set_shader_parameter("core_hdr", lerpf(5.4, 10.8, swell_u))
						_outer_mat.set_shader_parameter("edge_hdr", lerpf(0.92, 2.8, swell_u))
						_outer_mat.set_shader_parameter("razor_width", lerpf(0.032, 0.11, swell_u))
					if _light != null:
						_light.light_energy = lerpf(2.8, 7.2, swell_u)
				if not _swell_cue_fired:
					_swell_cue_fired = true
					_spawn_pre_detonate_arc_glint(cur_pos, width_scl)

			global_transform = Transform3D(_base_basis.scaled_local(Vector3(width_scl, 1.0, width_scl)), cur_pos + jitter)

			# 2. 沿整条 15m 弧刃下方贴地刮擦 / 火雷弧刃伴随粒子
			if _age < W_MOVE_DURATION:
				if _is_element_master:
					_fire_trail_timer += delta
					if _fire_trail_timer >= 0.20:
						_fire_trail_timer -= 0.20
						if DisplayServer.get_name() != "headless" and is_instance_valid(_world_host):
							var arc_pts: Array[Vector3] = []
							for fi: int in range(3):
								var fu: float = lerpf(0.20, 0.80, float(fi) / 2.0)
								arc_pts.append(_sample_arc_world_point(cur_pos, width_scl, fu, -0.20))
							LB_ELEM_VFX_LOCAL.spawn_colossal_wave_scrape(_world_host, arc_pts, _dir, _start_pos.y - 1.10, VFX_LOCAL.normalize_element_type(_element_type))
					if VFX_LOCAL.normalize_element_type(_element_type) == &"lightning" and _outer_mat != null:
						var flk := 0.88 + 0.20 * sin(_age * 88.0)
						_outer_mat.set_shader_parameter("core_hdr", clampf(1.48 * flk, 1.18, 1.72))
				else:
					_scrape_timer += delta
					if _scrape_timer >= 0.10:
						_scrape_timer -= 0.10
						_spawn_ground_scrape_vfx(cur_pos, width_scl)

			# 3. 持续切割压制伤害（0.9x + 小幅推挤）
			_tick_timer += delta
			if _tick_timer >= W_TICK_INTERVAL and _age < W_DETONATE_TIME - 0.05:
				_tick_timer -= W_TICK_INTERVAL
				_deal_pressure_cut_tick(cur_pos, width_scl)

			# 4. 出刀后约 0.95s：整条刀刃弧光过载变亮爆炸
			if _age >= W_DETONATE_TIME:
				_detonated = true
				_detonate_pos = cur_pos
				_detonate_scale = width_scl
				_detonate_arc_blade(cur_pos, width_scl)
		else:
			# 刀刃弧光本体爆亮扩裂后沿丝缕高速崩解退场
			_fade_age += delta
			var fade_dur := 0.28
			if _is_element_master:
				var norm_e_fade: StringName = VFX_LOCAL.normalize_element_type(_element_type)
				fade_dur = 0.50 if norm_e_fade == &"fire" else (0.56 if norm_e_fade == &"ice" else (0.56 if norm_e_fade == &"ink" else 0.34))
			var fade_u := clampf(_fade_age / fade_dur, 0.0, 1.0)
			var ease_u := 1.0 - pow(1.0 - fade_u, 2.6)
			if _is_element_master:
				var norm_e_m: StringName = VFX_LOCAL.normalize_element_type(_element_type)
				var is_fire_m := (norm_e_m == &"fire")
				var is_ice_m := (norm_e_m == &"ice")
				var is_ink_m := (norm_e_m == &"ink")
				var diss_m := smoothstep(0.10 if is_fire_m else (0.08 if (is_ice_m or is_ink_m) else 0.06), 1.0, fade_u)
				if _outer_mat != null:
					_outer_mat.set_shader_parameter("dissolve_progress", diss_m)
					if is_fire_m:
						_outer_mat.set_shader_parameter("core_hdr", lerpf(2.35, 1.45, fade_u))
					elif is_ice_m:
						_outer_mat.set_shader_parameter("core_hdr", lerpf(1.24, 1.08, fade_u))
						_outer_mat.set_shader_parameter("freeze_glint", lerpf(0.75, 0.0, fade_u))
					elif is_ink_m:
						pass
					else:
						var st_v := LB_ELEM_VFX_LOCAL._eval_lightning_strobe(fade_u)
						_outer_mat.set_shader_parameter("core_hdr", clampf(1.15 + 0.65 * st_v, 1.02, 1.98))
				if _core_mat != null:
					_core_mat.set_shader_parameter("dissolve_progress", diss_m)
				if _light != null:
					_light.light_energy = lerpf(1.0 if is_ink_m else 6.5, 0.0, pow(fade_u, 1.4 if is_fire_m else (1.7 if (is_ice_m or is_ink_m) else 2.2)))
			else:
				# 前 0.08s 维持极刺目过载白爆，随后丝缕裂解消散
				var flash_hdr := lerpf(18.0, 6.0, fade_u)
				var diss := smoothstep(0.18, 1.0, fade_u)
				if _outer_mat != null:
					_outer_mat.set_shader_parameter("core_hdr", flash_hdr)
					_outer_mat.set_shader_parameter("edge_hdr", lerpf(4.8, 1.2, fade_u))
					_outer_mat.set_shader_parameter("razor_width", lerpf(0.26, 0.08, fade_u))
					_outer_mat.set_shader_parameter("ink_edge_strength", lerpf(0.25, 0.70, fade_u))
					_outer_mat.set_shader_parameter("dissolve_progress", diss)
				if _core_mat != null:
					_core_mat.set_shader_parameter("core_hdr", flash_hdr * 1.2)
					_core_mat.set_shader_parameter("core_sharpness", lerpf(5.0, 14.0, fade_u))
					_core_mat.set_shader_parameter("dissolve_progress", diss)
				if _light != null:
					_light.light_energy = lerpf(9.5, 0.0, fade_u)
			# 沿水平弧面剧烈外扩炸裂（保持水平零倾斜）
			var scl_x := lerpf(_detonate_scale, _detonate_scale * 1.18, ease_u)
			var scl_z := lerpf(_detonate_scale, _detonate_scale * 1.32, ease_u)
			var surge_pos := _detonate_pos + _dir * (0.85 * ease_u)
			global_transform = Transform3D(_base_basis.scaled_local(Vector3(scl_x, 1.0, scl_z)), surge_pos)
			if fade_u >= 1.0:
				queue_free()

	func _spawn_ground_scrape_vfx(pos: Vector3, scl: float) -> void:
		if DisplayServer.get_name() == "headless" or not is_instance_valid(_world_host):
			return
		var ground_y := _start_pos.y - 1.10
		# 沿 15m 弧刃左右两侧与中段随机贴地犁出碎石与低矮风压尘屑
		for _i in 2:
			var u := randf_range(0.14, 0.86)
			var arc_pt := _sample_arc_world_point(pos, scl, u, -0.15)
			var g_pt := Vector3(arc_pt.x, ground_y + 0.09, arc_pt.z)
			VFX_LOCAL.spawn_rock_debris(_world_host, g_pt, -_dir * 0.45 + Vector3.UP * 0.65, 5, 0.72, 60.0)
			VFX_LOCAL.spawn_ground_dust_burst(_world_host, g_pt, -_dir, 6, 1.15, 2.6, 0.90, false)

	func _spawn_pre_detonate_arc_glint(pos: Vector3, scl: float) -> void:
		if _is_element_master or DisplayServer.get_name() == "headless" or not is_instance_valid(_world_host):
			return
		# 沿整条 15m 弧刃同时点亮 5 道冷白蓄爆闪芒（预告整条刀刃即将过载爆裂，而非中心球爆）
		for u in [0.16, 0.33, 0.50, 0.67, 0.84]:
			var pt := _sample_arc_world_point(pos, scl, u, -0.05)
			VFX_LOCAL.spawn_star_glint(_world_host, pt, 0.92, 0.13, {
				"weapon_style": &"long_blade",
				"element_type": _element_type,
				"core_hdr": 7.4,
				"ray_count": 2,
				"tilt_deg": 0.0,
				"light_energy": 1.6,
			})

	func _collect_arc_blade_targets(pos: Vector3, scl: float, band_half_thickness: float) -> Array[Node3D]:
		if not is_instance_valid(_skill):
			return []
		# 先以覆盖整条弧刃的宽盒初筛，再精确筛选落在弧形刀刃带内的目标，保证 15m 全弧段视觉与伤害严丝合缝
		var front_pt := _sample_arc_world_point(pos, scl, 0.5, 0.0)
		var back_pt := _sample_arc_world_point(pos, scl, 0.0, 0.0)
		var box_center := Vector3((front_pt.x + back_pt.x) * 0.5, _start_pos.y - 1.10, (front_pt.z + back_pt.z) * 0.5)
		var arc_depth := absf((front_pt - back_pt).dot(_dir)) + band_half_thickness * 2.0 + 1.5
		var candidates: Array[Node3D] = _skill._collect_wave_box_targets(box_center, _dir, W_WIDTH * scl + 1.2, W_HEIGHT, arc_depth)
		var matched: Array[Node3D] = []
		var center_world := pos + _base_basis * Vector3(0.0, 0.0, W_ARC_Z_SHIFT * scl)
		var half_span := deg_to_rad(W_ARC_SPAN_DEG * 0.5) + 0.08
		var r_mid := (W_ARC_RADIUS - 0.55) * scl
		for tgt: Node3D in candidates:
			var rel := tgt.global_position - center_world
			rel.y = 0.0
			var dist := rel.length()
			if absf(dist - r_mid) > band_half_thickness + 0.95:
				continue
			if dist > 0.1:
				var ang := acos(clampf(rel.normalized().dot(_dir), -1.0, 1.0))
				if ang > half_span:
					continue
			matched.append(tgt)
		return matched

	func _deal_pressure_cut_tick(pos: Vector3, scl: float) -> void:
		if not is_instance_valid(_skill):
			return
		var targets := _collect_arc_blade_targets(pos, scl, 1.35)
		var dmg := _base_damage * W_TICK_DAMAGE_MULT
		var right := _dir.cross(Vector3.UP).normalized()
		var any_hit := false
		for tgt: Node3D in targets:
			var tid := tgt.get_instance_id()
			var count := int(_target_hit_counts.get(tid, 0))
			if count >= 3:
				continue
			_target_hit_counts[tid] = count + 1
			var hit_pt := tgt.global_position + Vector3.UP * 1.10
			if _skill._apply_damage_to_target(tgt, dmg, hit_pt, _dir, W_TICK_STAGGER, W_TICK_KNOCKBACK, W_TICK_HITSTOP):
				any_hit = true
				_skill.report_skill_hit(tgt, dmg, _source_cast_id)
				if DisplayServer.get_name() != "headless" and is_instance_valid(_world_host):
					if VFX_LOCAL.normalize_element_type(_element_type) == &"ice":
						VFX_LOCAL.spawn_ice_crystal_hit_impact(_world_host, hit_pt, -_dir, 0.90)
					elif VFX_LOCAL.normalize_element_type(_element_type) == &"ink":
						VFX_LOCAL.spawn_ink_hit_impact(_world_host, hit_pt, -_dir, 0.88)
					else:
						VFX_LOCAL.spawn_hit_spark_burst(_world_host, hit_pt, -_dir, right, 0.95, {
							"weapon_style": &"long_blade",
							"element_type": _element_type,
							"slash_count": 2,
							"core_hdr": 5.0,
							"spark_amount": 10,
							"light_energy": 1.4,
						})
		if any_hit:
			CombatSFX.play(self, &"attack_hit_heavy", 1.06, -6.5, 0.04)

	func _detonate_arc_blade(pos: Vector3, scl: float) -> void:
		# 纯粹的“整条刀刃弧光过载变亮爆炸”：无中心球形爆炸/圆形扩散环，沿整条 15m 水平弧刃同步炸裂！
		CombatSFX.play(self, &"attack_hit_heavy", 0.64, 0.6, 0.02)
		CombatSFX.play(self, &"attack_heavy_swing", 0.56, -0.8, 0.02)
		var right := _dir.cross(Vector3.UP).normalized()

		# 1. 沿整条 15m 弧刃全长结算爆裂伤害（2.2x + 沿弧刃法线方向强击退）
		if is_instance_valid(_skill):
			var targets := _collect_arc_blade_targets(pos, scl, 2.35)
			var dmg := _base_damage * W_EXPLODE_DAMAGE_MULT
			var center_world := pos + _base_basis * Vector3(0.0, 0.0, W_ARC_Z_SHIFT * scl)
			for tgt: Node3D in targets:
				var outward := tgt.global_position - center_world
				outward.y = 0.0
				var push := outward.normalized() if outward.length_squared() > 0.04 else _dir
				var hit_pt := tgt.global_position + Vector3.UP * 1.10
				if _skill._apply_damage_to_target(tgt, dmg, hit_pt, push, W_EXPLODE_STAGGER, W_EXPLODE_KNOCKBACK, W_EXPLODE_HITSTOP):
					_skill.report_skill_hit(tgt, dmg, _source_cast_id)
					if DisplayServer.get_name() != "headless" and is_instance_valid(_world_host):
						if VFX_LOCAL.normalize_element_type(_element_type) == &"ice":
							VFX_LOCAL.spawn_ice_crystal_hit_impact(_world_host, hit_pt, -push, 1.35)
						elif VFX_LOCAL.normalize_element_type(_element_type) == &"ink":
							VFX_LOCAL.spawn_ink_hit_impact(_world_host, hit_pt, -push, 1.25)
						else:
							VFX_LOCAL.spawn_hit_spark_burst(_world_host, hit_pt, -push, right, 1.50, {
								"weapon_style": &"long_blade",
								"element_type": _element_type,
								"slash_count": 3,
								"core_hdr": 6.4,
								"spark_amount": 20,
								"light_energy": 2.4,
							})

		if DisplayServer.get_name() == "headless" or not is_instance_valid(_world_host):
			return

		# 2. 沿整条 15m 弧刃本体同步炸裂（仅保留这一条长弧本体过载变亮扩裂，不额外生成第二条弧光）
		var ground_y := _start_pos.y - 1.10
		if _is_element_master:
			var arc_pts: Array[Vector3] = []
			for i in range(7):
				var u := lerpf(0.08, 0.92, float(i) / 6.0)
				arc_pts.append(_sample_arc_world_point(pos, scl, u, -0.08))
			LB_ELEM_VFX_LOCAL.spawn_colossal_wave_detonate(_world_host, arc_pts, _dir, ground_y, VFX_LOCAL.normalize_element_type(_element_type))
		else:
			const BURST_COUNT := 9
			for i in range(BURST_COUNT):
				var u := lerpf(0.08, 0.92, float(i) / float(BURST_COUNT - 1))
				var arc_pt := _sample_arc_world_point(pos, scl, u, -0.08)
				var arc_tan := _sample_arc_world_tangent(u)
				var arc_out := _sample_arc_world_outward(u)
				var edge_weight := pow(sin(u * PI), 0.45)
				var burst_scl := lerpf(0.95, 1.58, edge_weight)

				VFX_LOCAL.spawn_hit_spark_burst(_world_host, arc_pt, -arc_out, arc_tan, burst_scl, {
					"weapon_style": &"long_blade",
					"element_type": _element_type,
					"slash_count": 2,
					"duration": 0.22,
					"core_hdr": 7.2,
					"spark_amount": 10,
					"spark_vel_max": 14.5,
					"light_energy": 1.3 if (i % 2 == 0) else 0.0,
				})
				if i % 2 == 0:
					VFX_LOCAL.spawn_star_glint(_world_host, arc_pt, burst_scl * 0.92, 0.20, {
						"weapon_style": &"long_blade",
						"element_type": _element_type,
						"core_hdr": 7.8,
						"ray_count": 2,
						"light_energy": 1.8,
					})
					var g_pt := Vector3(arc_pt.x, ground_y + 0.12, arc_pt.z)
					VFX_LOCAL.spawn_rock_debris(_world_host, g_pt, arc_out * 0.6 + Vector3.UP * 0.75, 6, 1.15, 58.0)
					VFX_LOCAL.spawn_ground_dust_burst(_world_host, g_pt, arc_out, 6, 0.95, 4.2, 1.25, false)

		# 4. 终点引爆结算完成后立即通知清除该次脱手巨月波绑定的敌人属性印记
		_notify_wave_finished()

		# 3. 强震屏与镜头顿挫
		if is_instance_valid(_body) and is_instance_valid(_body.camera_rig):
			if _body.camera_rig.has_method("impulse_shake"):
				_body.camera_rig.impulse_shake(0.96, 0.34, _dir * 0.22 + Vector3(0.0, -0.08, 0.0), 1.32)
			if _body.camera_rig.has_method("impulse_fov"):
				_body.camera_rig.impulse_fov(-5.8, 0.03, 0.32)
