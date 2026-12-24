extends "res://scripts/combat/active_sword_skill.gd"

## 青冥直剑 F 技能 —— 万剑归宗·穿云式
## 定位：中距离引剑蓄势列阵 + 12 段银白剑影密集齐射贯穿前方 7.5m + 本体残影瞬步强力横斩收割
## 总时长约 1.48s（0.00~0.45s 引剑蓄势，0.45~1.15s 12 道剑影齐射，1.15~1.48s 瞬步终结斩），
## 终结斩出伤后（1.36s 起）开放全向取消（含 WASD 移动软取消保留惯性）。

const SwordEffects := preload("res://scripts/vfx/straight_sword_skill_effects.gd")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")
const ELEM_VFX := preload("res://scripts/vfx/straight_sword_element_vfx.gd")

const SKILL_ACTION := "sword_sky_piercer"
const COOLDOWN := 0.0
const TOTAL_DURATION := 1.48

# 阶段节点
const STAGE_ARRAY_GLINT_TIME := 0.22
const STAGE_BARRAGE_START := 0.45
const STAGE_DASH_CUE_TIME := 1.10
const STAGE_DASH_START := 1.15
const DASH_END_TIME := 1.29
const FINISHER_HIT_TIME := 1.27
const FINISHER_WINDOW := Vector2(1.25, 1.33)
const FINISHER_FALLBACK_TIME := 1.335

# 12 道交错剑影发射时间（分布于 0.45s ~ 1.05s，由稳到疾贯穿 0.45s ~ 1.15s）
const BARRAGE_TIMES: Array[float] = [
	0.45, 0.51, 0.57, 0.63,
	0.69, 0.75, 0.80, 0.85,
	0.90, 0.95, 1.00, 1.05,
]
# 相对角色中心的 12 道剑影起手偏移（左右高低交错弧形列阵）
const BARRAGE_OFFSETS: Array[Vector3] = [
	Vector3(-1.05, 1.72, 0.05),
	Vector3(1.08, 1.66, 0.05),
	Vector3(-1.42, 1.32, 0.14),
	Vector3(1.40, 1.36, 0.12),
	Vector3(-0.78, 1.44, 0.24),
	Vector3(0.82, 1.40, 0.22),
	Vector3(-1.26, 0.96, 0.22),
	Vector3(1.24, 1.00, 0.20),
	Vector3(-0.62, 1.06, 0.34),
	Vector3(0.66, 1.02, 0.32),
	Vector3(-0.92, 0.78, 0.28),
	Vector3(0.95, 0.82, 0.26),
]
# 每道剑影落点在前方 7.5m 处的横向收敛偏移（密集交错贯穿前方区域）
const BARRAGE_TARGET_LATERAL: Array[float] = [
	0.36, -0.38, 0.26, -0.28,
	-0.18, 0.20, 0.30, -0.32,
	-0.12, 0.14, 0.22, -0.20,
]
const BARRAGE_RANGE := 7.5
const BARRAGE_HALF_WIDTH := 1.38
const BARRAGE_DAMAGE_MULT := 0.65
const BARRAGE_ENEMY_HITSTOP := 0.018
const BARRAGE_PLAYER_HITSTOP := 0.010
const BARRAGE_STAGGER := 0.16

# 本体瞬步穿刺与强打击感终结斩参数
const DASH_DISTANCE := 5.5
const FINISHER_DAMAGE_MULT := 2.00
const FINISHER_HITSTOP := 0.110
const FINISHER_STAGGER := 0.52
const FINISHER_KNOCKBACK := 3.40
const FINISHER_RADIUS := 3.45
const AFTERIMAGE_TIMES: Array[float] = [1.16, 1.19, 1.22, 1.25]

var hitstop_remaining := 0.0
var _array_glint_fired := false
var _barrage_fired_count := 0
var _dash_cue_fired := false
var _dash_started := false
var _afterimage_count := 0
var _finisher_fired := false
var _finisher_fallback_checked := false
var _trail_stopped := false
var _dash_start_pos := Vector3.ZERO
var _finisher_hit_targets: Dictionary = {}
var _damage_method_cache: Dictionary = {}

func create_default_cancel_profile() -> Resource:
	var profile := CancelProfile.new()
	# 终结斩出伤后（约 1.36s 起）开放闪避、技能与移动软取消
	profile.dodge_cancel_at = 1.36
	profile.skill_cancel_at = 1.36
	profile.combo_cancel_at = 1.38
	profile.move_cancel_at = 1.36
	profile.allow_hit_confirm_cancel = false
	profile.hyper_armor_window = Vector2.ZERO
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
		FINISHER_WINDOW,
		FINISHER_DAMAGE_MULT,
		FINISHER_STAGGER,
		FINISHER_KNOCKBACK,
		FINISHER_HITSTOP,
		Color(0.96, 0.99, 1.0)
	):
		return false

	controls_motion = true
	hitstop_remaining = 0.0
	_array_glint_fired = false
	_barrage_fired_count = 0
	_dash_cue_fired = false
	_dash_started = false
	_afterimage_count = 0
	_finisher_fired = false
	_finisher_fallback_checked = false
	_trail_stopped = false
	_dash_start_pos = body.global_position
	_finisher_hit_targets.clear()

	if is_instance_valid(effects):
		effects.element_type = element_type
		effects.set_blade_trail(false)

	if is_instance_valid(weapon) and body != null and body.visual != null:
		weapon.configure_arc_hitbox(body.visual, 200.0, FINISHER_RADIUS, 0.95, 1.50)

	# 阶段 1（0.00s ~ 0.45s）：引剑蓄势——剑尖亮白金星芒提示点 + 聚气风丝
	_play_charge_start_vfx()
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

	# 引剑中段（0.22s）：左右剑阵凝形星芒列阵预告
	if not _array_glint_fired and elapsed >= STAGE_ARRAY_GLINT_TIME:
		_array_glint_fired = true
		_play_sword_array_form_vfx()

	# 阶段 2（0.45s ~ 1.15s）：12 道银白高亮锐利剑影交错齐射
	while _barrage_fired_count < BARRAGE_TIMES.size() and elapsed >= BARRAGE_TIMES[_barrage_fired_count]:
		_fire_barrage_sword(_barrage_fired_count)
		_barrage_fired_count += 1

	# 瞬步前短暂收势闪光提示（1.10s）
	if not _dash_cue_fired and elapsed >= STAGE_DASH_CUE_TIME:
		_dash_cue_fired = true
		_play_dash_ready_cue()

	# 阶段 3（1.15s ~ 1.48s）：本体瞬步穿刺 + 强打击感宽幅银白横向终结斩
	if not _dash_started and elapsed >= STAGE_DASH_START:
		_dash_started = true
		_on_dash_start()

	while _afterimage_count < AFTERIMAGE_TIMES.size() and elapsed >= AFTERIMAGE_TIMES[_afterimage_count]:
		_spawn_dash_afterimage(_afterimage_count)
		_afterimage_count += 1

	if not _finisher_fired and elapsed >= FINISHER_HIT_TIME:
		_finisher_fired = true
		_play_finisher_slash_vfx()

	if not _finisher_fallback_checked and elapsed >= FINISHER_FALLBACK_TIME:
		_finisher_fallback_checked = true
		_check_finisher_fallback_hits()

	if not _trail_stopped and elapsed >= 1.40:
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
			if planar.length() > 8.5:
				planar = planar.normalized() * 8.5
			body.velocity.x = planar.x
			body.velocity.z = planar.z
		else:
			body.velocity.x = 0.0
			body.velocity.z = 0.0
	end_cast(true, fadeout_time)

func on_hit(target: Node3D, position: Vector3) -> void:
	if not active:
		return
	var target_id := target.get_instance_id()
	if _finisher_hit_targets.has(target_id):
		return
	_finisher_hit_targets[target_id] = true
	hitstop_remaining = maxf(hitstop_remaining, FINISHER_HITSTOP)
	super.on_hit(target, position)
	_spawn_finisher_target_impact(position)
	_play_finisher_hit_feedback()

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
	if cur_t >= STAGE_DASH_START and cur_t <= DASH_END_TIME:
		# 半周期正弦积分精确突进 5.5m
		var dur := maxf(DASH_END_TIME - STAGE_DASH_START, 0.01)
		var u0 := clampf((prev_t - STAGE_DASH_START) / dur, 0.0, 1.0)
		var u1 := clampf((cur_t - STAGE_DASH_START) / dur, 0.0, 1.0)
		var prog0 := 0.5 * (1.0 - cos(u0 * PI))
		var prog1 := 0.5 * (1.0 - cos(u1 * PI))
		var step_dist := DASH_DISTANCE * maxf(0.0, prog1 - prog0)
		horiz_vel = direction * (step_dist / maxf(delta, 0.001))
	elif cur_t > DASH_END_TIME:
		var tail_u := clampf((cur_t - DASH_END_TIME) / maxf(TOTAL_DURATION - DASH_END_TIME, 0.01), 0.0, 1.0)
		var coast_speed := lerpf(5.4, 0.9, tail_u)
		horiz_vel = direction * coast_speed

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

func _get_sword_tip_position() -> Vector3:
	if is_instance_valid(weapon):
		var blade_len := float(weapon.blade_length) if "blade_length" in weapon else 0.8
		return weapon.to_global(Vector3(0.0, maxf(0.75, blade_len), 0.0))
	return body.global_position + direction * 1.05 + Vector3.UP * 1.18

func _play_charge_start_vfx() -> void:
	CombatSFX.play(self, &"ult_moon_sheathe", 1.18, -5.5, 0.02)
	CombatSFX.play(self, &"attack_light_swing", 1.22, -5.0, 0.02)
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null or body == null:
		return
	var tip_pos := _get_sword_tip_position()
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		ELEM_VFX.spawn_element_charge_cue(host, tip_pos, norm_elem, 1.10)
		if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-2.6, 0.32, 0.24)
		return
	var glint_params := {
		"element_type": element_type,
		"core_color": Color(1.0, 0.98, 0.90),
		"edge_color": Color(0.96, 0.88, 0.66),
		"ink_edge_color": Color(0.10, 0.13, 0.19),
		"core_hdr": 6.2,
		"ray_count": 3,
		"light_energy": 3.2,
	}
	if element_type != &"none":
		glint_params.erase("core_color")
		glint_params.erase("edge_color")
		glint_params.erase("ink_edge_color")
	VFX.spawn_star_glint(host, tip_pos, 1.25, 0.42, glint_params)
	VFX.spawn_inward_airflow(host, body.global_position + Vector3.UP * 1.12, 2.25, 0.40, {
		"element_type": element_type,
		"strand_count": 7,
		"core_hdr": 3.4,
		"ink_edge_strength": 0.54,
	})
	if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_fov"):
		body.camera_rig.impulse_fov(-2.6, 0.32, 0.24)

func _play_sword_array_form_vfx() -> void:
	# 引剑中段：左右弧形剑阵凝形星芒 + 剑吟蓄势
	CombatSFX.play(self, &"attack_light_swing", 1.38, -5.8, 0.02)
	if DisplayServer.get_name() == "headless" or body == null:
		return
	var host := _get_world_host()
	if host == null:
		return
	var right := direction.cross(Vector3.UP).normalized()
	if right.is_zero_approx():
		right = Vector3.RIGHT
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		for idx in [0, 1, 2, 3, 6, 7]:
			var off_e: Vector3 = BARRAGE_OFFSETS[idx]
			var pt_e := body.global_position + right * off_e.x + Vector3.UP * off_e.y + direction * off_e.z
			ELEM_VFX.spawn_element_charge_cue(host, pt_e, norm_elem, 0.55)
		return
	for idx in [0, 1, 2, 3, 6, 7]:
		var off: Vector3 = BARRAGE_OFFSETS[idx]
		var pt := body.global_position + right * off.x + Vector3.UP * off.y + direction * off.z
		VFX.spawn_star_glint(host, pt, 0.58, 0.24, {
			"element_type": element_type,
			"core_hdr": 5.2,
			"ray_count": 2,
			"tilt_deg": 24.0 if off.x < 0.0 else -24.0,
			"light_energy": 1.1,
		})
	VFX.spawn_star_glint(host, _get_sword_tip_position(), 1.15, 0.22, {
		"element_type": element_type,
		"core_hdr": 6.4,
		"ray_count": 3,
		"light_energy": 2.8,
	})

func _fire_barrage_sword(index: int) -> void:
	if body == null:
		return
	var host := _get_world_host()
	var right := direction.cross(Vector3.UP).normalized()
	if right.is_zero_approx():
		right = Vector3.RIGHT

	var off: Vector3 = BARRAGE_OFFSETS[clampi(index, 0, BARRAGE_OFFSETS.size() - 1)]
	var lat_end: float = BARRAGE_TARGET_LATERAL[clampi(index, 0, BARRAGE_TARGET_LATERAL.size() - 1)]
	var start_pos := body.global_position + right * off.x + Vector3.UP * off.y + direction * off.z
	var end_pos := body.global_position + direction * BARRAGE_RANGE + right * lat_end + Vector3.UP * clampf(off.y * 0.80, 0.72, 1.38)
	var ray_vec := end_pos - start_pos
	var ray_len := maxf(ray_vec.length(), 1.0)
	var ray_dir := ray_vec / ray_len

	# 音效：逐道上扬的清脆破空剑鸣，越射越急促凌厉
	CombatSFX.play(self, &"attack_light_swing", 1.18 + float(index) * 0.032, -5.6, 0.025)

	# 视觉：窄幅银白高亮锐利剑影（火/雷模式切换为对应穿刺母版 + 差异化落点余韵）
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if DisplayServer.get_name() != "headless" and host != null:
		if norm_elem == &"fire":
			VFX.spawn_cinematic_fire_pierce(host, start_pos, ray_dir, {
				"is_finisher": false,
				"length": ray_len * 0.94,
				"width": 1.08,
				"advance": ray_len * 0.14,
				"duration": 0.50,
				"core_hdr": 1.94,
				"with_fire_ring": (index % 3 == 0),
				"cone_ring_size": 0.95,
				"cone_depth": 0.44,
				"with_burst": true,
				"burst_width": 1.12,
				"burst_length": 1.48,
				"smoke_amount": 5,
				"ember_amount": 12,
				"radial_amount": 10,
				"light_energy": 1.9,
				"light_range": 4.0,
				"ground_y": body.global_position.y,
			})
			if index % 3 == 2:
				ELEM_VFX.spawn_fire_ground_ember_trail(host, end_pos - ray_dir * 1.4, end_pos, body.global_position.y, 1.25, false)
		elif norm_elem == &"lightning":
			VFX.spawn_cinematic_lightning_pierce(host, start_pos, ray_dir, {
				"is_finisher": false,
				"length": ray_len * 0.94,
				"width": 0.78,
				"advance": ray_len * 0.14,
				"duration": 0.30,
				"core_hdr": 1.56,
				"with_fire_ring": (index % 3 == 0),
				"cone_ring_size": 0.90,
				"cone_depth": 0.42,
				"with_burst": true,
				"burst_width": 1.05,
				"burst_length": 1.40,
				"with_smoke": false,
				"ember_amount": 14,
				"radial_amount": 12,
				"light_energy": 2.4,
				"light_range": 4.2,
				"light_flash_duration": 0.064,
				"ground_y": body.global_position.y,
			})
		elif norm_elem == &"ice":
			# 齐射剑影全部换为 tex_sword_pierce_ice_spear_gray.png 固态棱面冰矛
			VFX.spawn_cinematic_ice_pierce(host, start_pos, ray_dir, {
				"is_finisher": false,
				"length": ray_len * 0.94,
				"width": 1.06,
				"advance": ray_len * 0.14,
				"duration": 0.56,
				"freeze_hold": 0.14,
				"core_hdr": 1.14,
				"with_ring": (index % 3 == 0),
				"cone_ring_size": 0.92,
				"cone_depth": 0.42,
				"with_burst": true,
				"burst_width": 1.08,
				"burst_length": 1.42,
				"shard_amount": 2,
				"flake_amount": 0,
				"shatter_shard_amount": 0,
				"mist_amount": 2,
				"light_energy": 1.8,
				"light_range": 4.0,
				"container_life": 2.2,
			})
		elif norm_elem == &"ink":
			# 齐射剑影全换为 tex_sword_pierce_ink_gray.png 狼毫墨枪（逐道沿 ray_dir 指向汇合点，矛尖 +U 绝不滚动）
			VFX.spawn_cinematic_ink_pierce(host, start_pos, ray_dir, {
				"is_finisher": false,
				"length": ray_len * 0.94,
				"width": 1.04,
				"advance": ray_len * 0.14,
				"duration": 0.54,
				"brush_hold": 0.09,
				"with_ring": (index % 3 == 0),
				"cone_ring_size": 0.88,
				"cone_depth": 0.38,
				"with_burst": true,
				"burst_width": 1.02,
				"burst_length": 1.34,
				"droplet_amount": 0,
				"mist_amount": 0,
				"light_energy": 0.56,
				"light_range": 2.2,
				"container_life": 2.20,
			})
		else:
			VFX.spawn_star_glint(host, start_pos, 0.44, 0.11, {
				"element_type": element_type,
				"core_hdr": 5.5,
				"ray_count": 2,
				"light_energy": 1.0,
			})
			VFX.spawn_pierce_beam(host, start_pos, ray_dir, {
				"element_type": element_type,
				"length": ray_len * 0.88,
				"width": 0.22,
				"advance": ray_len * 0.26,
				"duration": 0.23,
				"core_hdr": 4.6,
				"streak_density": 18.0,
				"streak_stretch": 2.1,
				"flow_speed": 9.2,
				"ink_edge_strength": 0.56,
				"with_cone_ring": (index % 2 == 0),
				"cone_ring_size": 0.88,
				"cone_depth": 0.46,
			})

	# 伤害结算：每道剑影贯穿前方 7.5m 区域造成 0.65x 伤害，轻顿帧 18ms，不击飞
	var targets := _collect_corridor_targets(body.global_position + Vector3.UP * 1.0, direction, BARRAGE_RANGE + 0.45, BARRAGE_HALF_WIDTH)
	var dmg := _get_base_damage() * BARRAGE_DAMAGE_MULT
	var any_hit := false
	for tgt: Node3D in targets:
		var hit_pt := tgt.global_position + Vector3.UP * randf_range(0.82, 1.38) + right * randf_range(-0.22, 0.22)
		if _apply_damage_to_target(tgt, dmg, hit_pt, ray_dir, BARRAGE_STAGGER, 0.0, BARRAGE_ENEMY_HITSTOP):
			any_hit = true
			report_skill_hit(tgt, dmg)
			hit.emit(cast_id, Engine.get_physics_frames(), elapsed, tgt, hit_pt)
			if DisplayServer.get_name() != "headless" and host != null:
				VFX.spawn_hit_spark_burst(host, hit_pt, -ray_dir, ray_dir, 0.74, {
					"element_type": element_type,
					"slash_count": 2,
					"core_hdr": 4.9,
					"spark_amount": 8,
					"light_energy": 1.1,
				})
	if any_hit:
		hitstop_remaining = maxf(hitstop_remaining, BARRAGE_PLAYER_HITSTOP)
		CombatSFX.play(self, &"attack_hit_heavy", 1.28 + float(index) * 0.02, -9.0, 0.04)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.11, 0.06, ray_dir * 0.024, 0.14)

func _play_dash_ready_cue() -> void:
	if DisplayServer.get_name() == "headless" or body == null:
		return
	var host := _get_world_host()
	if host == null:
		return
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		ELEM_VFX.spawn_element_charge_cue(host, _get_sword_tip_position(), norm_elem, 1.18)
		return
	VFX.spawn_star_glint(host, _get_sword_tip_position(), 1.40, 0.14, {
		"element_type": element_type,
		"core_hdr": 6.8,
		"ray_count": 2,
		"light_energy": 3.4,
	})

func _on_dash_start() -> void:
	CombatSFX.play(self, &"attack_heavy_swing", 1.16, -2.0, 0.02)
	_dash_start_pos = body.global_position
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	var is_elem_mode: bool = (norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink")
	if is_instance_valid(effects):
		if is_elem_mode:
			effects.set_blade_trail(false)
		else:
			effects.set_blade_trail(true, 0.24, 4.8)
			effects.spawn_step_dust(body.global_position, direction, true)
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null or body == null:
		return
	if norm_elem == &"fire":
		# 火瞬步：沿 5.5m 突进地面留下一条短暂燃烧的焦热火星/余焰拖痕 + 轻量暗灰浓烟衬底
		ELEM_VFX.spawn_fire_ground_ember_trail(host, _dash_start_pos, _dash_start_pos + direction * DASH_DISTANCE, _dash_start_pos.y, 1.38, true)
	elif norm_elem == &"lightning":
		# 雷瞬步：不留火痕、去暗烟；在突进起止点之间拉出 2 道细锐瞬断折线电弧桥 + 高速金属焊花
		ELEM_VFX.spawn_lightning_arc_bridge(host, _dash_start_pos + Vector3.UP * 1.05, _dash_start_pos + direction * DASH_DISTANCE + Vector3.UP * 1.05, 2, 0.34, 1.05)
	elif norm_elem == &"ice":
		# 冰瞬步：沿突进路径地面短暂凝结几簇纤细斜向 3D 小冰刺与轻寒雾（非圆环）
		ELEM_VFX.spawn_ice_linear_spike_trail(host, _dash_start_pos, _dash_start_pos + direction * DASH_DISTANCE, _dash_start_pos.y, 4, 0.14)
	elif norm_elem == &"ink":
		# 玄墨瞬步：纯空中穿刺齐射为主，无地面大潭与圆墙
		pass
	else:
		VFX.spawn_shockwave_ring(host, body.global_position + Vector3.UP * 1.0 + direction * 0.4, direction, 2.5, 0.24, {
			"element_type": element_type,
			"cone_depth": 1.05,
			"advance_dist": 2.0,
			"ring_thickness": 0.09,
			"core_hdr": 4.5,
			"ink_edge_strength": 0.56,
		})
	if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_fov"):
		body.camera_rig.impulse_fov(5.2, 0.05, 0.18)

func _spawn_dash_afterimage(idx: int) -> void:
	if DisplayServer.get_name() == "headless" or body == null:
		return
	var host := _get_world_host()
	if host == null:
		return
	var life := 0.24 - float(idx) * 0.022
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	var g_body := Color(0.14, 0.05, 0.02) if norm_elem == &"fire" else (Color(0.04, 0.12, 0.22) if norm_elem == &"lightning" else (Color(0.08, 0.22, 0.26) if norm_elem == &"ice" else (Color(0.02, 0.024, 0.032) if norm_elem == &"ink" else Color(0.06, 0.10, 0.16))))
	var g_rim := Color(1.0, 0.56, 0.16) if norm_elem == &"fire" else (Color(0.62, 0.90, 1.0) if norm_elem == &"lightning" else (Color(0.71, 0.97, 0.95) if norm_elem == &"ice" else (Color(0.93, 0.95, 0.97) if norm_elem == &"ink" else Color(0.90, 0.97, 1.0))))
	CombatVFX.spawn_afterimage(
		body.visual,
		host,
		g_body,
		g_rim,
		life,
		3.0
	)

func _play_finisher_slash_vfx() -> void:
	# 终结斩双层重音 + 极强视觉爆裂，拉满收割一击的打击感
	CombatSFX.play(self, &"attack_heavy_swing", 0.80, -0.4, 0.02)
	CombatSFX.play(self, &"attack_hit_heavy", 0.92, -3.5, 0.02)
	var host := _get_world_host()
	var center := body.global_position + direction * 1.25 + Vector3.UP * 1.04

	if DisplayServer.get_name() != "headless" and host != null:
		var yaw := atan2(-direction.x, -direction.z)
		var slash_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(-6.0))
		var sub_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(14.0))
		var norm_elem: StringName = VFX.normalize_element_type(element_type)
		if norm_elem == &"fire":
			# 火终结横斩：主/副两道宽幅火弧（0.66s 侵蚀烧尽）+ 落点无方框小型熔岩裂纹 + 短促卷焰 + 暗烟火星
			VFX.spawn_cinematic_fire_slash_wave(host, body.global_position + Vector3.UP * 1.04 + direction * 0.25, slash_basis, {
				"arc_deg": 192.0,
				"hit_radius": FINISHER_RADIUS,
				"inner_radius": FINISHER_RADIUS * 0.34,
				"sweep_dir_sign": -1.0,
				"stereo_thickness": 0.42,
				"duration": 0.66,
				"sweep_duration": 0.16,
				"erode_start_time": 0.28,
				"ground_y": body.global_position.y,
				"core_hdr": 1.92,
				"lead_edge_boost": 0.44,
				"smoke_amount": 24,
				"smoke_lifetime": 0.88,
				"ember_amount": 38,
				"ember_lifetime": 0.56,
				"light_energy": 4.0,
			})
			VFX.spawn_cinematic_fire_slash_wave(host, body.global_position + Vector3.UP * 1.10 + direction * 0.35, sub_basis, {
				"arc_deg": 152.0,
				"hit_radius": FINISHER_RADIUS * 0.84,
				"inner_radius": FINISHER_RADIUS * 0.38,
				"sweep_dir_sign": 1.0,
				"stereo_thickness": 0.34,
				"duration": 0.54,
				"sweep_duration": 0.14,
				"erode_start_time": 0.24,
				"ground_y": body.global_position.y,
				"core_hdr": 1.78,
				"smoke_amount": 16,
				"ember_amount": 24,
				"light_energy": 2.4,
			})
			ELEM_VFX.spawn_pierce_air_starburst(host, center, direction, &"fire", 1.32)
			if is_instance_valid(body.camera_rig):
				if body.camera_rig.has_method("impulse_shake"):
					body.camera_rig.impulse_shake(0.76, 0.26, direction * 0.19, 1.08)
				if body.camera_rig.has_method("impulse_fov"):
					body.camera_rig.impulse_fov(-5.4, 0.03, 0.28)
			return

		if norm_elem == &"lightning":
			# 雷终结横斩：主/副两道收窄雾膜的锐利雷弧（0.36s 脆裂）+ 非对称贴地窜行电弧 + 命中区补劈 2 道细小垂直落雷
			VFX.spawn_cinematic_lightning_slash_wave(host, body.global_position + Vector3.UP * 1.04 + direction * 0.25, slash_basis, {
				"arc_deg": 190.0,
				"hit_radius": FINISHER_RADIUS,
				"inner_radius": FINISHER_RADIUS * 0.54,
				"sweep_dir_sign": -1.0,
				"stereo_thickness": 0.26,
				"duration": 0.36,
				"sweep_duration": 0.10,
				"erode_start_time": 0.16,
				"ground_y": body.global_position.y,
				"core_hdr": 1.58,
				"lead_edge_boost": 0.24,
				"ion_opacity": 0.06,
				"weld_spark_amount": 44,
				"weld_spark_lifetime": 0.34,
				"light_energy": 5.4,
				"light_flash_duration": 0.074,
			})
			VFX.spawn_cinematic_lightning_slash_wave(host, body.global_position + Vector3.UP * 1.10 + direction * 0.35, sub_basis, {
				"arc_deg": 150.0,
				"hit_radius": FINISHER_RADIUS * 0.84,
				"inner_radius": FINISHER_RADIUS * 0.52,
				"sweep_dir_sign": 1.0,
				"stereo_thickness": 0.22,
				"duration": 0.30,
				"sweep_duration": 0.09,
				"erode_start_time": 0.13,
				"ground_y": body.global_position.y,
				"core_hdr": 1.46,
				"ion_opacity": 0.05,
				"weld_spark_amount": 30,
				"light_energy": 3.4,
				"light_flash_duration": 0.066,
			})
			ELEM_VFX.spawn_pierce_air_starburst(host, center, direction, &"lightning", 1.32)
			if is_instance_valid(body.camera_rig):
				if body.camera_rig.has_method("impulse_shake"):
					body.camera_rig.impulse_shake(0.76, 0.26, direction * 0.19, 1.08)
				if body.camera_rig.has_method("impulse_fov"):
					body.camera_rig.impulse_fov(-5.4, 0.03, 0.28)
			return

		if norm_elem == &"ink":
			# 玄墨终结横斩 + 空中交汇处黑白 burst 爆闪 + 凌空放射飞溅的 12~16 滴拉长黑墨针与淡墨烟（纯空中爆点，无地面大潭）
			VFX.spawn_cinematic_ink_slash_wave(host, body.global_position + Vector3.UP * 1.04 + direction * 0.25, slash_basis, {
				"arc_deg": 192.0,
				"hit_radius": FINISHER_RADIUS,
				"inner_radius": FINISHER_RADIUS * 0.42,
				"sweep_dir_sign": -1.0,
				"stereo_thickness": 0.34,
				"duration": 0.66,
				"sweep_duration": 0.14,
				"brush_hold": 0.09,
				"ground_y": body.global_position.y,
				"flow_tile_u": 1.32,
				"white_edge_boost": 0.30,
				"droplet_amount": 0,
				"mist_amount": 0,
				"light_energy": 0.85,
				"container_life": 2.25,
			})
			VFX.spawn_cinematic_ink_slash_wave(host, body.global_position + Vector3.UP * 1.10 + direction * 0.35, sub_basis, {
				"arc_deg": 152.0,
				"hit_radius": FINISHER_RADIUS * 0.84,
				"inner_radius": FINISHER_RADIUS * 0.44,
				"sweep_dir_sign": 1.0,
				"stereo_thickness": 0.28,
				"duration": 0.58,
				"sweep_duration": 0.13,
				"brush_hold": 0.08,
				"ground_y": body.global_position.y,
				"flow_tile_u": 1.26,
				"white_edge_boost": 0.28,
				"droplet_amount": 0,
				"mist_amount": 0,
				"light_energy": 0.60,
				"container_life": 2.25,
			})
			ELEM_VFX.spawn_pierce_air_starburst(host, center, direction, &"ink", 1.32)
			if is_instance_valid(body.camera_rig):
				if body.camera_rig.has_method("impulse_shake"):
					body.camera_rig.impulse_shake(0.76, 0.26, direction * 0.19, 1.08)
				if body.camera_rig.has_method("impulse_fov"):
					body.camera_rig.impulse_fov(-5.4, 0.03, 0.28)
			return

		if norm_elem == &"ice":
			# 冰终结横斩 + 穿刺交汇命中点纯空中冷白 burst 星芒与向四周短促炸开的凌空 3D 尖锐冰针/碎冰块（严禁圆环墙与大裂地）
			VFX.spawn_cinematic_ice_slash_wave(host, body.global_position + Vector3.UP * 1.04 + direction * 0.25, slash_basis, {
				"arc_deg": 192.0,
				"hit_radius": FINISHER_RADIUS,
				"inner_radius": FINISHER_RADIUS * 0.42,
				"sweep_dir_sign": -1.0,
				"stereo_thickness": 0.36,
				"duration": 0.72,
				"sweep_duration": 0.15,
				"freeze_hold": 0.16,
				"spawn_arc_spikes": false,
				"ground_y": body.global_position.y,
				"core_hdr": 1.15,
				"lead_edge_boost": 0.24,
				"mist_amount": 14,
				"shard_amount": 8,
				"flake_amount": 3,
				"bounce_shard_amount": 4,
				"shatter_shard_amount": 4,
				"light_energy": 3.0,
				"container_life": 2.2,
			})
			VFX.spawn_cinematic_ice_slash_wave(host, body.global_position + Vector3.UP * 1.10 + direction * 0.35, sub_basis, {
				"arc_deg": 152.0,
				"hit_radius": FINISHER_RADIUS * 0.84,
				"inner_radius": FINISHER_RADIUS * 0.44,
				"sweep_dir_sign": 1.0,
				"stereo_thickness": 0.30,
				"duration": 0.62,
				"sweep_duration": 0.14,
				"freeze_hold": 0.14,
				"spawn_arc_spikes": false,
				"ground_y": body.global_position.y,
				"core_hdr": 1.13,
				"mist_amount": 8,
				"shard_amount": 0,
				"flake_amount": 0,
				"bounce_shard_amount": 0,
				"shatter_shard_amount": 0,
				"light_energy": 2.0,
				"container_life": 2.2,
			})
			ELEM_VFX.spawn_pierce_air_starburst(host, center, direction, &"ice", 1.32)
			if is_instance_valid(body.camera_rig):
				if body.camera_rig.has_method("impulse_shake"):
					body.camera_rig.impulse_shake(0.76, 0.26, direction * 0.19, 1.08)
				if body.camera_rig.has_method("impulse_fov"):
					body.camera_rig.impulse_fov(-5.4, 0.03, 0.28)
			return

		# 主宽幅银白横向终结斩（双层 slash_ribbon，跨度加大增强霸气）
		VFX.spawn_arc_slash(host, body.global_position + Vector3.UP * 1.04 + direction * 0.22, slash_basis, {
			"element_type": element_type,
			"arc_deg": 188.0,
			"inner_radius": 0.92,
			"outer_radius": 3.05,
			"start_scale": Vector3(0.86, 1.0, 0.86),
			"end_scale": Vector3(1.30, 1.0, 1.30),
			"travel_dist": 1.35,
			"travel_dir": direction,
			"duration": 0.32,
			"core_hdr": 5.4,
			"streak_density": 15.0,
			"tail_fray": 1.35,
			"razor_width": 0.056,
			"ink_edge_strength": 0.72,
			"dual_layer": true,
		})
		# 叠加一道反向细锐斜切副弧，强化十字交错斩裂冲击
		VFX.spawn_arc_slash(host, body.global_position + Vector3.UP * 1.08 + direction * 0.30, sub_basis, {
			"element_type": element_type,
			"arc_deg": 146.0,
			"inner_radius": 1.10,
			"outer_radius": 2.45,
			"start_scale": Vector3(0.92, 1.0, 0.92),
			"end_scale": Vector3(1.22, 1.0, 1.22),
			"travel_dist": 0.95,
			"travel_dir": direction,
			"duration": 0.24,
			"core_hdr": 4.4,
			"razor_width": 0.040,
			"ink_edge_strength": 0.62,
			"dual_layer": false,
		})
		# 双层扩散 shockwave_ring（主贴地扩散波 + 迎面切风气环）
		VFX.spawn_shockwave_ring(host, body.global_position + Vector3.UP * 0.14 + direction * 0.95, Vector3.UP, 6.6, 0.38, {
			"element_type": element_type,
			"ring_thickness": 0.105,
			"core_hdr": 4.8,
			"ink_edge_strength": 0.68,
		})
		VFX.spawn_shockwave_ring(host, center, direction, 4.6, 0.28, {
			"element_type": element_type,
			"ring_thickness": 0.09,
			"advance_dist": 1.4,
			"core_hdr": 4.6,
			"ink_edge_strength": 0.58,
		})
		var st := host.get_tree()
		if st != null:
			var host_ref := host
			var elem_ref := element_type
			var ring_pt := body.global_position + Vector3.UP * 0.18 + direction * 1.05
			st.create_timer(0.055).timeout.connect(func() -> void:
				if is_instance_valid(host_ref):
					VFX.spawn_shockwave_ring(host_ref, ring_pt, Vector3.UP, 8.2, 0.42, {
						"element_type": elem_ref,
						"ring_thickness": 0.08,
						"core_hdr": 3.6,
						"ink_edge_strength": 0.58,
					}))
		# 超大型十字星芒爆点 + 地面破风尘屑碎石
		var right := direction.cross(Vector3.UP).normalized()
		VFX.spawn_hit_spark_burst(host, center, -direction, right, 2.05, {
			"element_type": element_type,
			"slash_count": 3,
			"duration": 0.23,
			"core_hdr": 6.6,
			"spark_amount": 32,
			"spark_vel_max": 16.0,
			"light_energy": 4.0,
		})
		VFX.spawn_star_glint(host, center, 1.90, 0.24, {
			"element_type": element_type,
			"core_hdr": 6.8,
			"ray_count": 3,
			"light_energy": 3.6,
		})
		VFX.spawn_ground_dust_burst(host, body.global_position + direction * 1.1 + Vector3.UP * 0.12, direction, 16, 1.45, 4.4, 1.35, true)
		VFX.spawn_rock_debris(host, body.global_position + direction * 1.1 + Vector3.UP * 0.12, direction + Vector3.UP * 0.5, 14, 1.05, 62.0)

		if is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.76, 0.26, direction * 0.19, 1.08)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-5.4, 0.03, 0.28)

func _play_finisher_hit_feedback() -> void:
	CombatSFX.play(self, &"attack_hit_heavy", 0.74, 0.4, 0.02)
	if DisplayServer.get_name() != "headless" and body != null and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.92, 0.28, direction * 0.24 + Vector3(0.0, -0.06, 0.0), 1.30)
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-6.2, 0.028, 0.30)

func _check_finisher_fallback_hits() -> void:
	# 在 weapon 原生弧面窗口结束后补判尚未命中的范围内敌人（严格去重，防止双判也防止高速瞬步漏判）
	var dmg := _get_base_damage() * FINISHER_DAMAGE_MULT
	var right_dir := direction.cross(Vector3.UP).normalized()
	var targets := _collect_sphere_targets(body.global_position + direction * 1.15 + Vector3.UP * 1.0, FINISHER_RADIUS)
	var any_hit := false
	for tgt: Node3D in targets:
		var tid := tgt.get_instance_id()
		if _finisher_hit_targets.has(tid):
			continue
		var to_tgt := tgt.global_position - body.global_position
		to_tgt.y = 0.0
		if to_tgt.length_squared() > 0.36 and to_tgt.normalized().dot(direction) < -0.25:
			continue
		_finisher_hit_targets[tid] = true
		var push := to_tgt.normalized() if to_tgt.length_squared() > 0.01 else direction
		var hit_pt := tgt.global_position + Vector3.UP * 1.05
		if _apply_damage_to_target(tgt, dmg, hit_pt, push, FINISHER_STAGGER, FINISHER_KNOCKBACK, FINISHER_HITSTOP):
			any_hit = true
			report_skill_hit(tgt, dmg)
			hit.emit(cast_id, Engine.get_physics_frames(), elapsed, tgt, hit_pt)
			_spawn_finisher_target_impact(hit_pt, right_dir)
	if any_hit:
		hitstop_remaining = maxf(hitstop_remaining, FINISHER_HITSTOP)
		_play_finisher_hit_feedback()

func _spawn_finisher_target_impact(pos: Vector3, sweep := Vector3.ZERO) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := _get_world_host()
	if host == null:
		return
	var sw := sweep if sweep.length_squared() > 0.001 else direction.cross(Vector3.UP).normalized()
	VFX.spawn_hit_spark_burst(host, pos, -direction, sw, 1.75, {
		"element_type": element_type,
		"slash_count": 3,
		"duration": 0.22,
		"core_hdr": 6.4,
		"spark_amount": 26,
		"light_energy": 3.4,
	})

# ==============================================================================
# 动捕切片动画构建（100% 采样成品直剑动捕，零骨骼硬拗）
# ==============================================================================

func _build_skill_clip(clips: AnimationPlayer) -> Animation:
	var src: Animation = null
	if clips != null and clips.has_animation("Sword_Combo_Playback"):
		src = clips.get_animation("Sword_Combo_Playback")
	if src == null:
		src = load("res://assets/animations/Sword_Combo.tres") as Animation
	var idle: Animation = clips.get_animation("idle") if (clips != null and clips.has_animation("idle")) else null
	if src == null:
		var fallback := Animation.new()
		fallback.length = TOTAL_DURATION
		return fallback

	# 分段映射：[out_t0, out_t1, src_t0, src_t1]
	# 0.00~0.45: 从容引剑蓄势前指（慢放 Stage 0 起手）
	# 0.45~1.04: 稳健御剑前指齐射架势（12 道剑影连发）
	# 1.04~1.15: 顺滑转入横斩拔势（跨段 slerp 过渡）
	# 1.15~1.40: Stage 3 大开大合横向终结斩 (1.24~1.64)
	# 1.40~1.48: 收势并平滑回归 idle
	var segs := [
		[0.00, 0.45, 0.04, 0.18],
		[0.45, 1.04, 0.18, 0.26],
		[1.15, 1.41, 1.24, 1.64],
		[1.41, TOTAL_DURATION, 1.64, 1.70],
	]
	return _sample_segmented_clip(src, idle, segs, TOTAL_DURATION, 1.04, 1.15, 0.26, 1.24)

func _sample_segmented_clip(src: Animation, idle: Animation, segs: Array, total_len: float,
		bridge_t0: float, bridge_t1: float, bridge_src_a: float, bridge_src_b: float) -> Animation:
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
		var idle_tr := idle.find_track(path, ttype) if idle != null else -1
		var new_tr := out.add_track(ttype)
		out.track_set_path(new_tr, path)
		out.track_set_interpolation_type(new_tr, Animation.INTERPOLATION_LINEAR)

		if ttype == Animation.TYPE_ROTATION_3D:
			var prev_q := Quaternion.IDENTITY
			var idle_q := idle.rotation_track_interpolate(idle_tr, 0.0).normalized() if idle_tr >= 0 else Quaternion.IDENTITY
			for k in range(sample_times.size()):
				var st := sample_times[k]
				var q: Quaternion
				if st > bridge_t0 and st < bridge_t1:
					var bw := smoothstep(bridge_t0, bridge_t1, st)
					var qa := src.rotation_track_interpolate(tr, clampf(bridge_src_a, 0.0, src_len)).normalized()
					var qb := src.rotation_track_interpolate(tr, clampf(bridge_src_b, 0.0, src_len)).normalized()
					q = qa.slerp(qb, bw).normalized()
				else:
					var src_t := _map_segment_time(st, segs, src_len)
					q = src.rotation_track_interpolate(tr, src_t).normalized()
				if idle_tr >= 0 and st > total_len - 0.09:
					var ew := smoothstep(total_len - 0.09, total_len, st)
					q = q.slerp(idle_q, ew * 0.55).normalized()
				if k > 0 and prev_q.dot(q) < 0.0:
					q = -q
				out.rotation_track_insert_key(new_tr, st, q)
				prev_q = q
		else:
			var base_p := idle.position_track_interpolate(idle_tr, 0.0) if idle_tr >= 0 else src.position_track_interpolate(tr, 0.0)
			for st in sample_times:
				var p: Vector3
				if st > bridge_t0 and st < bridge_t1:
					var bw := smoothstep(bridge_t0, bridge_t1, st)
					var pa := src.position_track_interpolate(tr, clampf(bridge_src_a, 0.0, src_len))
					var pb := src.position_track_interpolate(tr, clampf(bridge_src_b, 0.0, src_len))
					p = pa.lerp(pb, bw)
				else:
					var src_t := _map_segment_time(st, segs, src_len)
					p = src.position_track_interpolate(tr, src_t)
				p.x = base_p.x
				p.z = base_p.z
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
# 目标检测与多签名安全伤害分发
# ==============================================================================

func _collect_corridor_targets(origin: Vector3, fwd: Vector3, length_m: float, half_width: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var seen: Dictionary = {}
	var center := origin + fwd * (length_m * 0.5)
	var world_3d := body.get_world_3d() if body != null else null
	if world_3d != null:
		var box := BoxShape3D.new()
		box.size = Vector3(half_width * 2.0, 2.6, length_m)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		var yaw := atan2(-fwd.x, -fwd.z)
		q.transform = Transform3D(Basis(Vector3.UP, yaw), center)
		q.collide_with_bodies = true
		q.collide_with_areas = true
		q.collision_mask = 0xFFFFFFFF
		q.exclude = _get_self_rids()
		var hits := world_3d.direct_space_state.intersect_shape(q, 32)
		for h in hits:
			var col: Object = h.get("collider", null)
			var tgt := _resolve_damageable_target(col)
			if tgt != null and not seen.has(tgt.get_instance_id()):
				seen[tgt.get_instance_id()] = true
				result.append(tgt)
	for grp in ["enemies", "enemy", "training_dummy", "damageable"]:
		for n in get_tree().get_nodes_in_group(grp):
			var tgt := _resolve_damageable_target(n)
			if tgt == null or seen.has(tgt.get_instance_id()):
				continue
			var rel := tgt.global_position - origin
			rel.y = 0.0
			var along := rel.dot(fwd)
			if along < -0.5 or along > length_m + 0.5:
				continue
			var lateral := (rel - fwd * along).length()
			if lateral <= half_width + 0.45:
				seen[tgt.get_instance_id()] = true
				result.append(tgt)
	return result

func _collect_sphere_targets(center: Vector3, radius: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var seen: Dictionary = {}
	var world_3d := body.get_world_3d() if body != null else null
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
		var hits := world_3d.direct_space_state.intersect_shape(q, 32)
		for h in hits:
			var col: Object = h.get("collider", null)
			var tgt := _resolve_damageable_target(col)
			if tgt != null and not seen.has(tgt.get_instance_id()):
				seen[tgt.get_instance_id()] = true
				result.append(tgt)
	for grp in ["enemies", "enemy", "training_dummy", "damageable"]:
		for n in get_tree().get_nodes_in_group(grp):
			var tgt := _resolve_damageable_target(n)
			if tgt == null or seen.has(tgt.get_instance_id()):
				continue
			var d := tgt.global_position - center
			d.y = 0.0
			if d.length() <= radius + 0.45:
				seen[tgt.get_instance_id()] = true
				result.append(tgt)
	return result

func _get_self_rids() -> Array[RID]:
	var rids: Array[RID] = []
	if body != null:
		rids.append(body.get_rid())
	return rids

func _resolve_damageable_target(obj: Object) -> Node3D:
	if obj == null or not (obj is Node):
		return null
	var cur := obj as Node
	for _depth in range(5):
		if cur == null or cur == body or (body != null and body.is_ancestor_of(cur)):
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
	var src_pos := body.global_position if body != null else hit_pos - push_dir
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
