extends "res://scripts/combat/active_sword_skill.gd"

## 青冥直剑 E 技能 — 燕返·回风（Swallow Return，无属性冷钢）：
## 定位：舒展上挑留剑印 + 远距轻功后撤（等同后闪避距离 5.6m）+ 球形环绕多段剑气切割 + 终结大爆炸。
## 节奏（放慢并拉长舒展度）：
##   1. 起手挑斩（0.00s ~ 0.34s）：微步前踏上挑斩击（0.22s 判定，1.1x，轻顿帧 35ms）+ 锐利银白上挑刀光拖尾；
##      在起手位置留下一柄竖直悬停的【银白色发光长剑印记】（剑身 + 剑格 + 剑柄 + 护手星芒）。
##   2. 轻功后滑步撤离（0.32s ~ 0.88s）：舒展向后滑步拉开 5.6m（对齐后向闪避距离），0.30s ~ 0.78s 赋予无敌帧与三道残影。
##   3. 剑印发光蓄势 → 球形环绕多段剑气切割 → 终结大爆炸（独立于技能取消状态运行）：
##      - 0.22s ~ 0.74s：长剑印记悬停蓄光并爆出护手星芒；
##      - 0.74s ~ 1.30s：剑印爆发 5 段球形环绕切割剑气（多角度 3D 弧形剑罡球面高速旋切，每段 0.22x，共 1.10x）；
##      - ~1.46s：短暂收束后剑印彻底碎裂大爆炸（1.40x 大范围终结伤害 + 漫天银白光刃碎片与双冲击环）。
## 动画：原速复用直剑 Sword_Combo 上挑段（0.42..0.75s）平滑衔接 WuxiaDodgeBuilder 轻功后滑步（"back"），零骨骼硬拗。
## 取消：0.76s 后撤落地即同步开放 dodge_cancel_at / skill_cancel_at / move_cancel_at（WASD 移动软取消保留惯性）。

const ACTION := "swallow_return"
const SWORD_COMBO := preload("res://assets/animations/Sword_Combo.tres")
const BACK_FALLBACK := preload("res://assets/animations/Library_Back.tres")
const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")
const ZANBATO_FX := preload("res://scripts/combat/zanbato_skill_effects.gd")

const DURATION := 1.06
const SLASH_SRC_START := 0.42
const SLASH_SRC_END := 0.75
const SLASH_HIT_TIME := 0.22
const RETREAT_START := 0.32
const RETREAT_END := 0.88
const AFTERIMAGE_TIMES := [0.36, 0.52, 0.68]
const TRAIL_START := 0.06
const TRAIL_END := 0.38

## 剑印独立时间轴（从 0.22s 留下剑印开始计时）
const MARK_CHARGE_END := 0.52 ## 0.22 + 0.52 = 0.74s：开始球形环绕切割
const SPHERE_TICK_COUNT := 5
const SPHERE_TICK_INTERVAL := 0.14 ## 5 段切割跨越 0.52..1.08s（技能时间 0.74..1.30s）
const MARK_FINAL_BURST_AGE := 1.24 ## 0.22 + 1.24 = 1.46s：终结大爆炸

const STEEL_CORE := Color(0.96, 0.99, 1.0)
const STEEL_EDGE := Color(0.76, 0.89, 1.0)
const GHOST_BODY := Color(0.14, 0.24, 0.36)
const GHOST_RIM := Color(0.90, 0.97, 1.0)

@export_range(0.5, 2.5, 0.05) var slash_multiplier := 1.1
@export_range(0.1, 0.8, 0.02) var sphere_tick_multiplier := 0.22
@export_range(0.8, 3.5, 0.05) var burst_multiplier := 1.4
@export_range(2.0, 8.0, 0.1) var retreat_distance := 5.6 ## 对齐后向闪避 dodge_backward_distance
@export_range(0.0, 8.0, 0.1) var cooldown := 0.0
@export_range(0.0, 1.0, 0.02) var slash_stagger := 0.28
@export_range(0.0, 1.2, 0.02) var burst_stagger := 0.55
@export_range(0.0, 4.0, 0.1) var slash_knockback := 1.0
@export_range(0.0, 6.0, 0.1) var burst_knockback := 3.6
@export_range(0.0, 0.1, 0.005) var slash_hitstop := 0.035
@export_range(0.0, 0.12, 0.005) var burst_hitstop := 0.058
@export_range(1.5, 5.0, 0.1) var sphere_radius := 2.85
@export_range(2.0, 6.0, 0.1) var burst_radius := 3.55

var slash_fired := false
var retreat_sfx_fired := false
var afterimages_fired := 0
var impact_hold_remaining := 0.0

var slash_shape := BoxShape3D.new()
var slash_query := PhysicsShapeQueryParameters3D.new()
var burst_shape := SphereShape3D.new()
var burst_query := PhysicsShapeQueryParameters3D.new()

## 独立于技能 active 状态的悬停剑印记录（提前取消技能仍完整执行球形环绕切割与终结大爆炸）
var _pending_marks: Array[Dictionary] = []

static var _cached_sword_blade_mesh: ArrayMesh
static var _cached_sword_guard_mesh: ArrayMesh
static var _cached_flare_mesh: ArrayMesh
static var _cached_orbit_arc_mesh: ArrayMesh
static var _cached_shard_mesh: ArrayMesh

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	invulnerable_window = Vector2(0.30, 0.78)
	slash_shape.size = Vector3(2.7, 2.3, 2.9)
	slash_query.shape = slash_shape
	slash_query.collision_mask = 4
	burst_shape.radius = burst_radius
	burst_query.shape = burst_shape
	burst_query.collision_mask = 4

func _exit_tree() -> void:
	for entry in _pending_marks:
		var root_node: Node = entry.get("node", null)
		if is_instance_valid(root_node):
			root_node.queue_free()
	_pending_marks.clear()

func create_default_cancel_profile() -> Resource:
	# 后撤滑步落地阶段（0.76s 起）同步开放闪避、技能与 WASD 移动软取消（保留惯性不刹死）
	return CancelProfile.create(0.76, 0.76, 0.78, 0.76, false, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _build_swallow_return_clip(slash_src: Animation, skeleton: Skeleton3D) -> Animation:
	var back_dur := 0.72
	var back_src: Animation = WuxiaDodgeBuilder.build_clip(back_dur, skeleton, "back") if skeleton != null else BACK_FALLBACK
	var back_tracks := {}
	for b_idx in range(back_src.get_track_count()):
		var b_type := back_src.track_get_type(b_idx)
		if b_type != Animation.TYPE_POSITION_3D and b_type != Animation.TYPE_ROTATION_3D and b_type != Animation.TYPE_SCALE_3D:
			continue
		var b_path_str := String(back_src.track_get_path(b_idx))
		var b_bone := b_path_str.get_slice(":", 1) if b_path_str.contains(":") else b_path_str
		var key := "%s|%d" % [b_bone, b_type]
		back_tracks[key] = b_idx

	var dst := Animation.new()
	dst.length = DURATION
	dst.loop_mode = Animation.LOOP_NONE
	var steps := 64
	var back_len := maxf(back_src.length, 0.05)

	for t_idx in range(slash_src.get_track_count()):
		var t_type := slash_src.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var path := slash_src.track_get_path(t_idx)
		var path_str := String(path)
		var bone_name := path_str.get_slice(":", 1) if path_str.contains(":") else path_str
		var b_key := "%s|%d" % [bone_name, t_type]
		var has_back := back_tracks.has(b_key)
		var b_idx: int = int(back_tracks[b_key]) if has_back else -1

		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, path)
		dst.track_set_interpolation_type(new_idx, slash_src.track_get_interpolation_type(t_idx))

		var prev_q := Quaternion.IDENTITY
		var has_prev_q := false
		for s in range(steps + 1):
			var dst_t := (float(s) / float(steps)) * DURATION
			# 0.00..0.34s 近原速复用直剑上挑斩段；0.28..0.40s 顺滑过渡至轻功后滑步姿态并延续至落地收招
			var blend := smoothstep(0.28, 0.40, dst_t) if has_back else 0.0
			var t_slash := lerpf(SLASH_SRC_START, SLASH_SRC_END, clampf(dst_t / 0.34, 0.0, 1.0))
			var t_back := clampf((dst_t - 0.28) / (DURATION - 0.28), 0.0, 1.0) * back_len
			if t_type == Animation.TYPE_POSITION_3D:
				var va: Vector3 = slash_src.position_track_interpolate(t_idx, t_slash)
				var out_v := va
				if has_back:
					var vb: Vector3 = back_src.position_track_interpolate(b_idx, t_back)
					out_v = va.lerp(vb, blend)
				dst.position_track_insert_key(new_idx, dst_t, out_v)
			elif t_type == Animation.TYPE_ROTATION_3D:
				var qa: Quaternion = slash_src.rotation_track_interpolate(t_idx, t_slash).normalized()
				var out_q := qa
				if has_back:
					var qb: Quaternion = back_src.rotation_track_interpolate(b_idx, t_back).normalized()
					if qa.dot(qb) < 0.0:
						qb = -qb
					out_q = qa.slerp(qb, blend).normalized()
				if has_prev_q and prev_q.dot(out_q) < 0.0:
					out_q = -out_q
				prev_q = out_q
				has_prev_q = true
				dst.rotation_track_insert_key(new_idx, dst_t, out_q)
			elif t_type == Animation.TYPE_SCALE_3D:
				var sa: Vector3 = slash_src.scale_track_interpolate(t_idx, t_slash)
				var out_s := sa
				if has_back:
					var sb: Vector3 = back_src.scale_track_interpolate(b_idx, t_back)
					out_s = sa.lerp(sb, blend)
				dst.scale_track_insert_key(new_idx, dst_t, out_s)
	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var skel: Skeleton3D = owner_combat.skeleton if "skeleton" in owner_combat else null
	var clip := _build_swallow_return_clip(SWORD_COMBO, skel)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.05, 0.16), ZANBATO_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), slash_multiplier, slash_stagger, slash_knockback, slash_hitstop, STEEL_CORE):
		return false
	slash_fired = false
	retreat_sfx_fired = false
	afterimages_fired = 0
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(false)
	CombatSFX.play(self, &"attack_light_swing", 1.10, -2.8, 0.02)
	if effects != null and effects.has_method("spawn_step_dust"):
		effects.spawn_step_dust(body.global_position, direction, false)
	return true

func _physics_process(delta: float) -> void:
	if _pending_marks.is_empty():
		return
	var tick_dt := delta
	if active and impact_hold_remaining > 0.0:
		tick_dt = maxf(0.0, delta - minf(impact_hold_remaining, delta))
	if tick_dt <= 0.0:
		return
	for i in range(_pending_marks.size() - 1, -1, -1):
		var entry: Dictionary = _pending_marks[i]
		entry["age"] = float(entry["age"]) + tick_dt
		var age: float = float(entry["age"])
		_update_sword_mark_visual(entry, age, tick_dt)

		# 球形环绕多段剑气切割触发（5 段连切）
		var fired_ticks: int = int(entry["ticks_fired"])
		while fired_ticks < SPHERE_TICK_COUNT:
			var next_tick_age := MARK_CHARGE_END + float(fired_ticks) * SPHERE_TICK_INTERVAL
			if age < next_tick_age:
				break
			_fire_sphere_slash_tick(entry, fired_ticks)
			fired_ticks += 1
			entry["ticks_fired"] = fired_ticks

		# 终结大爆炸
		if age >= MARK_FINAL_BURST_AGE:
			_detonate_sword_mark(entry)
			_pending_marks.remove_at(i)

func _apply_rising_slash_hit() -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	var center := body.global_position + Vector3.UP * 1.08 + direction * 1.30
	slash_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var dmg := float(weapon.damage) * slash_multiplier
	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(slash_query):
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
	impact_hold_remaining = slash_hitstop
	var right := direction.cross(Vector3.UP).normalized()
	var sweep_vec := (Vector3.UP * 0.84 + right * 0.38 + direction * 0.38).normalized()
	for t_node in targets:
		t_node.receive_hit(dmg)
		if slash_stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(slash_stagger)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, slash_knockback, slash_hitstop, STEEL_CORE)
		var hit_point := t_node.global_position + Vector3.UP * 1.06
		if effects != null:
			effects.impact(hit_point, direction, sweep_vec)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)
	return true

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

	# 1. 舒展位移驱动：0.04~0.26s 微步前踏挑斩；0.32~0.88s 轻功后滑步拉开 5.6m（对齐后向闪避距离）
	if elapsed >= 0.04 and elapsed <= 0.26:
		var u_fwd := clampf((elapsed - 0.04) / 0.22, 0.0, 1.0)
		var fwd_spd := 4.2 * sin(u_fwd * PI)
		body.velocity.x = direction.x * fwd_spd
		body.velocity.z = direction.z * fwd_spd
	elif elapsed >= RETREAT_START and elapsed <= RETREAT_END:
		var retreat_dur := RETREAT_END - RETREAT_START
		var u := clampf((elapsed - RETREAT_START) / retreat_dur, 0.0, 1.0)
		# 解析单位积分曲线：0.60 * 12*u*(1-u)^2 + 0.40 * 6*u*(1-u)，在 [0,1] 上积分严格为 1.0
		var env := 0.60 * (12.0 * u * (1.0 - u) * (1.0 - u)) + 0.40 * (6.0 * u * (1.0 - u))
		var back_spd := (retreat_distance / retreat_dur) * env
		body.velocity.x = -direction.x * back_spd
		body.velocity.z = -direction.z * back_spd
	else:
		var decay := exp(-10.5 * step_time)
		body.velocity.x *= decay
		body.velocity.z *= decay
	body.velocity.y = -6.0
	body.move_and_slide()

	# 2. 锐利银白上挑刀光拖尾
	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.24, 3.35, STEEL_EDGE)

	# 3. 起手挑斩出伤（0.22s）+ 原地留下竖直悬停的【发光长剑印记】
	if not slash_fired and elapsed >= SLASH_HIT_TIME:
		slash_fired = true
		if effects != null and effects.has_method("spawn_slender_crescent"):
			effects.spawn_slender_crescent(body.global_position, direction, -68.0,
				Vector3(0.80, 0.58, 0.82), Vector3(1.52, 0.96, 1.48), 2.3, 0.30, 3.25, 1.06, false, 0)
		var mark_pos := body.global_position + direction * 1.42 + Vector3.UP * 1.24
		_plant_sword_mark(mark_pos, direction, cast_id)
		var hit_any := _apply_rising_slash_hit()
		if hit_any:
			CombatSFX.play(self, &"attack_hit_light", 1.10, -3.5, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.36 if hit_any else 0.16, 0.14, direction * 0.07 + Vector3.UP * 0.03, 0.45)

	# 4. 轻功后滑步起势风声与三道冷银残影
	if not retreat_sfx_fired and elapsed >= RETREAT_START:
		retreat_sfx_fired = true
		CombatSFX.play(self, &"dodge_qinggong", 1.04, -3.6, 0.03)
		if effects != null and effects.has_method("spawn_step_dust"):
			effects.spawn_step_dust(body.global_position, -direction, false)

	while afterimages_fired < AFTERIMAGE_TIMES.size() and elapsed >= float(AFTERIMAGE_TIMES[afterimages_fired]):
		afterimages_fired += 1
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			var ghost_life := lerpf(0.32, 0.22, float(afterimages_fired - 1) / 2.0)
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(), GHOST_BODY, GHOST_RIM, ghost_life, 3.2)

	# 5. 自然收招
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
# 悬停发光长剑印记 → 球形环绕多段剑气切割 → 终结大爆炸
# ==============================================================================

func _plant_sword_mark(pos: Vector3, dir: Vector3, mark_cast_id: int) -> void:
	var entry := {
		"pos": pos,
		"dir": dir,
		"cast_id": mark_cast_id,
		"age": 0.0,
		"ticks_fired": 0,
		"node": null,
		"sword_body": null,
		"guard_flares": [],
		"star_core": null,
		"mat": null,
		"light": null,
	}
	if DisplayServer.get_name() != "headless" and is_instance_valid(body) and body.get_parent() != null:
		var host := body.get_parent()
		var root := Node3D.new()
		root.name = "SwallowReturnSwordMark"
		host.add_child(root)
		var yaw := atan2(-dir.x, -dir.z)
		root.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
		root.reset_physics_interpolation()

		var sword_mat := StandardMaterial3D.new()
		sword_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sword_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sword_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sword_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		sword_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.96)
		sword_mat.emission_enabled = true
		sword_mat.emission = Color(0.86, 0.96, 1.0)
		sword_mat.emission_energy_multiplier = 4.8

		# 1. 悬停发光长剑本体（剑身笔直向下指 + 菱形剑格 + 剑柄剑首，还原视频 00:02）
		var sword_body := Node3D.new()
		root.add_child(sword_body)

		var blade_mi := MeshInstance3D.new()
		blade_mi.mesh = _get_sword_blade_mesh()
		blade_mi.material_override = sword_mat
		blade_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sword_body.add_child(blade_mi)

		var guard_mi := MeshInstance3D.new()
		guard_mi.mesh = _get_sword_guard_mesh()
		guard_mi.material_override = sword_mat
		guard_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		guard_mi.position = Vector3(0.0, 0.42, 0.0)
		sword_body.add_child(guard_mi)

		# 剑柄（从护手向上延伸）与剑首菱晶
		var hilt_mi := MeshInstance3D.new()
		var hilt_cyl := CylinderMesh.new()
		hilt_cyl.top_radius = 0.024
		hilt_cyl.bottom_radius = 0.028
		hilt_cyl.height = 0.34
		hilt_cyl.radial_segments = 8
		hilt_mi.mesh = hilt_cyl
		hilt_mi.material_override = sword_mat
		hilt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hilt_mi.position = Vector3(0.0, 0.61, 0.0)
		sword_body.add_child(hilt_mi)

		var pommel_mi := MeshInstance3D.new()
		var pommel_mesh := SphereMesh.new()
		pommel_mesh.radius = 0.052
		pommel_mesh.height = 0.11
		pommel_mesh.radial_segments = 8
		pommel_mesh.rings = 4
		pommel_mi.mesh = pommel_mesh
		pommel_mi.material_override = sword_mat
		pommel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pommel_mi.position = Vector3(0.0, 0.80, 0.0)
		sword_body.add_child(pommel_mi)

		# 2. 剑格交汇处的十字星芒光针（还原视频 00:02~00:03 剑格处耀眼光芒）
		var flares: Array[MeshInstance3D] = []
		var flare_mesh := _get_flare_mesh()
		var flare_center := Vector3(0.0, 0.42, 0.0)
		for f_cfg in [
			{"rot": Vector3(0.0, 0.0, 0.0), "scale": Vector3(1.15, 0.55, 0.55)},
			{"rot": Vector3(0.0, 0.0, PI * 0.5), "scale": Vector3(0.95, 0.50, 0.50)},
			{"rot": Vector3(0.0, PI * 0.5, 0.0), "scale": Vector3(1.15, 0.55, 0.55)},
		]:
			var fm := MeshInstance3D.new()
			fm.mesh = flare_mesh
			fm.material_override = sword_mat
			fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fm.position = flare_center
			fm.rotation = f_cfg["rot"] as Vector3
			fm.scale = f_cfg["scale"] as Vector3
			root.add_child(fm)
			flares.append(fm)

		# 3. 剑印中心爆发星核（蓄光与爆裂前急剧扩张发光）
		var core := MeshInstance3D.new()
		var core_sphere := SphereMesh.new()
		core_sphere.radius = 0.12
		core_sphere.height = 0.24
		core_sphere.radial_segments = 14
		core_sphere.rings = 8
		core.mesh = core_sphere
		core.material_override = sword_mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core.position = Vector3(0.0, 0.12, 0.0)
		root.add_child(core)

		# 4. 剑印周围悬浮散落的银白光屑
		var aura := CPUParticles3D.new()
		aura.amount = 24
		aura.lifetime = 0.55
		aura.one_shot = true
		aura.explosiveness = 0.35
		aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		aura.mesh = _get_shard_mesh()
		aura.material_override = sword_mat
		aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		aura.emission_box_extents = Vector3(0.28, 0.85, 0.28)
		aura.direction = Vector3.UP
		aura.spread = 180.0
		aura.gravity = Vector3(0.0, 0.35, 0.0)
		aura.initial_velocity_min = 0.35
		aura.initial_velocity_max = 1.65
		aura.damping_min = 2.4
		aura.damping_max = 4.2
		aura.angular_velocity_min = -320.0
		aura.angular_velocity_max = 320.0
		aura.scale_amount_min = 0.28
		aura.scale_amount_max = 0.65
		root.add_child(aura)
		aura.emitting = true

		var glow := OmniLight3D.new()
		glow.light_color = Color(0.88, 0.96, 1.0)
		glow.light_energy = 3.0
		glow.omni_range = 4.6
		glow.position = Vector3(0.0, 0.20, 0.0)
		root.add_child(glow)

		root.scale = Vector3.ONE * 0.32
		entry["node"] = root
		entry["sword_body"] = sword_body
		entry["guard_flares"] = flares
		entry["star_core"] = core
		entry["mat"] = sword_mat
		entry["light"] = glow
	_pending_marks.append(entry)

func _update_sword_mark_visual(entry: Dictionary, age: float, dt: float) -> void:
	var root := entry.get("node", null) as Node3D
	if not is_instance_valid(root):
		return
	var sword_body := entry.get("sword_body", null) as Node3D
	var mat := entry.get("mat", null) as StandardMaterial3D
	var core := entry.get("star_core", null) as MeshInstance3D
	var glow := entry.get("light", null) as OmniLight3D
	var flares: Array = entry.get("guard_flares", [])

	if age < MARK_CHARGE_END:
		# 阶段 A：长剑印记凝形悬停 → 护手星芒剧烈蓄光
		var p := clampf(age / MARK_CHARGE_END, 0.0, 1.0)
		var s := lerpf(0.32, 1.06, smoothstep(0.0, 0.24, p))
		if p > 0.68:
			var charge_u := (p - 0.68) / 0.32
			s *= lerpf(1.0, 1.16, charge_u * charge_u)
		root.scale = Vector3.ONE * s
		if is_instance_valid(sword_body):
			sword_body.rotation.y += dt * lerpf(0.6, 2.2, p)
		if is_instance_valid(core):
			core.scale = Vector3.ONE * lerpf(0.45, 2.4, smoothstep(0.55, 1.0, p))
		for fm in flares:
			if is_instance_valid(fm):
				var flare_boost := lerpf(0.85, 2.35, smoothstep(0.45, 1.0, p))
				(fm as MeshInstance3D).scale = Vector3(1.15 * flare_boost, 0.55 * flare_boost, 0.55)
		if mat != null:
			mat.emission_energy_multiplier = lerpf(4.4, 9.2, p * p)
		if is_instance_valid(glow):
			glow.light_energy = lerpf(2.8, 7.2, p)
	else:
		# 阶段 B & C：球形环绕切割期间长剑印记高速共鸣自旋，终结爆裂前急剧向内坍缩聚能
		var p2 := clampf((age - MARK_CHARGE_END) / maxf(MARK_FINAL_BURST_AGE - MARK_CHARGE_END, 0.01), 0.0, 1.0)
		var pinch := 1.0 - 0.28 * smoothstep(0.75, 1.0, p2)
		var tremor := 0.035 * sin(age * 62.0)
		root.scale = Vector3.ONE * (1.08 * pinch + tremor)
		if is_instance_valid(sword_body):
			sword_body.rotation.y += dt * lerpf(3.4, 9.5, p2)
		if is_instance_valid(core):
			var core_s := lerpf(1.6, 3.2, p2 * p2) + 0.22 * sin(age * 46.0)
			core.scale = Vector3.ONE * core_s
		for fm in flares:
			if is_instance_valid(fm):
				var f_s := lerpf(1.6, 3.1, p2)
				(fm as MeshInstance3D).scale = Vector3(1.15 * f_s, 0.48 * f_s, 0.48)
		if mat != null:
			mat.emission_energy_multiplier = lerpf(7.2, 12.0, p2)
		if is_instance_valid(glow):
			glow.light_energy = lerpf(5.4, 9.5, p2)

func _fire_sphere_slash_tick(entry: Dictionary, tick_idx: int) -> void:
	var pos: Vector3 = entry["pos"]
	var dir: Vector3 = entry["dir"]
	var mark_cast_id: int = int(entry["cast_id"])

	# 1. 球形环绕双道 3D 弧形切割剑气（每次出伤在不同倾角球面上生成 2 道高速旋切剑气环）
	_spawn_sphere_orbit_pair_vfx(pos, dir, tick_idx)

	# 2. 多段球形范围伤害（每段 0.22x，共 5 段）
	var hit_any := false
	if is_instance_valid(body) and is_instance_valid(weapon):
		var world := body.get_world_3d()
		if world != null:
			burst_shape.radius = sphere_radius
			burst_query.transform = Transform3D(Basis.IDENTITY, pos)
			var dmg := float(weapon.damage) * sphere_tick_multiplier
			var seen := {}
			var targets: Array[Node3D] = []
			for res in world.direct_space_state.intersect_shape(burst_query):
				var target: Object = res.collider
				if not (target is Node3D) or not target.has_method("receive_hit"):
					continue
				var tid := target.get_instance_id()
				if seen.has(tid):
					continue
				seen[tid] = true
				targets.append(target as Node3D)
			hit_any = not targets.is_empty()
			var angle := float(tick_idx) * 1.256
			var sweep := Vector3(cos(angle), 0.35 * sin(angle * 2.0), sin(angle)).normalized()
			for t_node in targets:
				# 轻微向球心拉扯定身感，确保多段切割吃满不提前打飞
				var to_center := pos - t_node.global_position
				to_center.y = 0.0
				var pull_dir := to_center.normalized() if to_center.length_squared() > 0.25 else dir
				t_node.receive_hit(dmg)
				if t_node.has_method("apply_stagger"):
					t_node.apply_stagger(0.18)
				if t_node.has_method("apply_hit_reaction"):
					t_node.apply_hit_reaction(pull_dir, 0.22, 0.012, STEEL_CORE)
				var hit_point := t_node.global_position + Vector3.UP * (0.85 + 0.35 * sin(float(tick_idx) * 1.7))
				if is_instance_valid(effects):
					effects.impact(hit_point, sweep, sweep.cross(Vector3.UP).normalized())
				report_skill_hit(t_node, dmg)
				hit.emit(mark_cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)

	# 3. 递增音高的清脆连切声效与微震动
	var pitch := 1.10 + float(tick_idx) * 0.065
	CombatSFX.play(self, &"attack_light_swing", pitch, -3.2, 0.02)
	if hit_any:
		CombatSFX.play(self, &"attack_hit_light", pitch + 0.06, -4.6, 0.02)
	if DisplayServer.get_name() != "headless" and is_instance_valid(body) and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.18 if hit_any else 0.09, 0.08, dir * 0.03, 0.22)

func _spawn_sphere_orbit_pair_vfx(pos: Vector3, dir: Vector3, tick_idx: int) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(body):
		return
	var host := body.get_parent()
	if not is_instance_valid(host):
		return

	# 首次爆发瞬间给一个冷银内爆光环（剑印发光炸开进入球形切割）
	if tick_idx == 0:
		CombatVFX.spawn_shock_ring(host, pos, Vector3.UP, STEEL_EDGE, STEEL_CORE, 3.6, 0.26)
		CombatVFX.spawn_shock_ring(host, pos, dir, STEEL_EDGE, STEEL_CORE, 3.0, 0.24)

	# 预设 5 组不同球面倾角的双交错环绕切割轨（形成饱满立体的球形剑气斩阵）
	var tilt_pairs := [
		[Vector3(16.0, 0.0, 28.0), Vector3(-22.0, 110.0, -34.0)],
		[Vector3(48.0, 55.0, -18.0), Vector3(-52.0, 185.0, 24.0)],
		[Vector3(8.0, 140.0, 62.0), Vector3(-14.0, 260.0, -64.0)],
		[Vector3(64.0, 220.0, 15.0), Vector3(-38.0, 35.0, -48.0)],
		[Vector3(26.0, 300.0, -52.0), Vector3(-58.0, 145.0, 44.0)],
	]
	var pair: Array = tilt_pairs[tick_idx % tilt_pairs.size()]
	var orbit_mesh := _get_orbit_arc_mesh()

	for idx in range(2):
		var deg_rot: Vector3 = pair[idx]
		var pivot := Node3D.new()
		host.add_child(pivot)
		var tilt_basis := Basis.from_euler(Vector3(
			deg_to_rad(deg_rot.x),
			deg_to_rad(deg_rot.y),
			deg_to_rad(deg_rot.z)
		))
		pivot.global_transform = Transform3D(tilt_basis, pos)
		pivot.reset_physics_interpolation()

		var arc_mat := StandardMaterial3D.new()
		arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		arc_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		arc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		arc_mat.vertex_color_use_as_albedo = true
		arc_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.96)
		arc_mat.emission_enabled = true
		arc_mat.emission = Color(0.84, 0.94, 1.0)
		arc_mat.emission_energy_multiplier = 4.8

		var ribbon := MeshInstance3D.new()
		ribbon.mesh = orbit_mesh
		ribbon.material_override = arc_mat
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var base_r := lerpf(2.05, 2.55, float(tick_idx) / float(SPHERE_TICK_COUNT)) + (0.18 if idx == 1 else 0.0)
		ribbon.scale = Vector3.ONE * (base_r * 0.84)
		pivot.add_child(ribbon)

		var spin_sign := 1.0 if ((tick_idx + idx) % 2 == 0) else -1.0
		var start_yaw := float(tick_idx) * 1.1 + float(idx) * PI
		var spin_span := spin_sign * deg_to_rad(250.0)
		ribbon.rotation.y = start_yaw

		var life := 0.34
		var tw := pivot.create_tween()
		tw.tween_method(func(u: float) -> void:
			if not is_instance_valid(ribbon):
				return
			var ease_u := 1.0 - pow(1.0 - u, 2.2)
			ribbon.rotation.y = start_yaw + spin_span * ease_u
			var cur_r := lerpf(base_r * 0.82, base_r * 1.18, ease_u)
			ribbon.scale = Vector3(cur_r * (-1.0 if spin_sign > 0.0 else 1.0), cur_r * lerpf(1.15, 0.65, u), cur_r)
			var alpha := sin(clampf(u, 0.0, 1.0) * PI)
			alpha = clampf(pow(alpha, 0.55) * (1.0 - 0.35 * u), 0.0, 1.0)
			arc_mat.albedo_color.a = alpha
			arc_mat.emission_energy_multiplier = 5.2 * alpha
		, 0.0, 1.0, life)
		tw.tween_callback(pivot.queue_free)

	# 每次环切飞溅细碎银白光片
	var flicks := CPUParticles3D.new()
	flicks.amount = 10
	flicks.lifetime = 0.32
	flicks.one_shot = true
	flicks.explosiveness = 0.92
	flicks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var f_mat := StandardMaterial3D.new()
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	f_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	f_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.92)
	f_mat.emission_enabled = true
	f_mat.emission = STEEL_CORE
	f_mat.emission_energy_multiplier = 4.2
	flicks.mesh = _get_shard_mesh()
	flicks.material_override = f_mat
	flicks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	flicks.emission_sphere_radius = 1.85
	flicks.direction = Vector3.UP
	flicks.spread = 180.0
	flicks.gravity = Vector3(0.0, -1.6, 0.0)
	flicks.initial_velocity_min = 1.6
	flicks.initial_velocity_max = 4.8
	flicks.damping_min = 4.0
	flicks.damping_max = 6.5
	flicks.angular_velocity_min = -480.0
	flicks.angular_velocity_max = 480.0
	flicks.scale_amount_min = 0.35
	flicks.scale_amount_max = 0.85
	host.add_child(flicks)
	flicks.global_position = pos
	flicks.emitting = true
	var ft := host.get_tree().create_timer(flicks.lifetime + 0.12)
	ft.timeout.connect(func() -> void:
		if is_instance_valid(flicks):
			flicks.queue_free())

func _detonate_sword_mark(entry: Dictionary) -> void:
	var root := entry.get("node", null) as Node3D
	if is_instance_valid(root):
		root.queue_free()

	var pos: Vector3 = entry["pos"]
	var dir: Vector3 = entry["dir"]
	var mark_cast_id: int = int(entry["cast_id"])

	# 1. 终结大爆炸视觉特效：大范围交叉弧光 + 球形双冲击波 + 漫天银白光刃碎片（对齐视频 00:04 ~ 00:05）
	_spawn_final_shatter_vfx(pos, dir)

	# 2. 终结大爆炸范围伤害（倍率 1.4x，大范围强击退）
	var hit_any := false
	if is_instance_valid(body) and is_instance_valid(weapon):
		var world := body.get_world_3d()
		if world != null:
			burst_shape.radius = burst_radius
			burst_query.transform = Transform3D(Basis.IDENTITY, pos)
			var dmg := float(weapon.damage) * burst_multiplier
			var seen := {}
			var targets: Array[Node3D] = []
			for res in world.direct_space_state.intersect_shape(burst_query):
				var target: Object = res.collider
				if not (target is Node3D) or not target.has_method("receive_hit"):
					continue
				var tid := target.get_instance_id()
				if seen.has(tid):
					continue
				seen[tid] = true
				targets.append(target as Node3D)
			hit_any = not targets.is_empty()
			var right := dir.cross(Vector3.UP).normalized()
			for t_node in targets:
				var radial := t_node.global_position - pos
				radial.y = 0.0
				var push_dir := radial.normalized() if radial.length_squared() > 0.04 else dir
				t_node.receive_hit(dmg)
				if burst_stagger > 0.0 and t_node.has_method("apply_stagger"):
					t_node.apply_stagger(burst_stagger)
				if t_node.has_method("apply_hit_reaction"):
					t_node.apply_hit_reaction(push_dir, burst_knockback, burst_hitstop, STEEL_CORE)
				var hit_point := t_node.global_position + Vector3.UP * 1.06
				if is_instance_valid(effects):
					effects.impact(hit_point, push_dir, (right + Vector3.UP * 0.50).normalized())
				report_skill_hit(t_node, dmg)
				hit.emit(mark_cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)

	# 3. 终结大爆炸声效与镜头重击反馈
	CombatSFX.play(self, &"attack_heavy_swing", 0.96, -1.0, 0.02)
	CombatSFX.play(self, &"attack_hit_heavy", 1.08 if hit_any else 0.92, -1.4 if hit_any else -4.2, 0.02)
	if DisplayServer.get_name() != "headless" and is_instance_valid(body) and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.88 if hit_any else 0.46, 0.26, dir * 0.16, 1.35)
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-3.2 if hit_any else -1.6, 0.032, 0.24)

func _spawn_final_shatter_vfx(pos: Vector3, dir: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(body):
		return
	var host := body.get_parent()
	if not is_instance_valid(host):
		return

	# A. 三道大尺度交错高速银白弧月剑气
	if is_instance_valid(effects) and effects.has_method("spawn_slender_crescent"):
		var base_origin := Vector3(pos.x, pos.y - 1.0, pos.z) - dir * 0.65
		effects.spawn_slender_crescent(base_origin, dir, 26.0,
			Vector3(1.02, 0.72, 1.02), Vector3(2.65, 1.25, 2.55), 1.6, 0.36, 4.0, 1.0, false, 0)
		effects.spawn_slender_crescent(base_origin, dir, -28.0,
			Vector3(1.02, 0.72, 1.02), Vector3(2.65, 1.25, 2.55), 1.6, 0.36, 4.0, 1.0, false, 0)
		effects.spawn_slender_crescent(base_origin, dir, 82.0,
			Vector3(0.92, 0.66, 0.92), Vector3(2.30, 1.15, 2.25), 1.2, 0.32, 3.8, 1.0, false, 0)

	# B. 球形三向大冲击光环
	CombatVFX.spawn_shock_ring(host, pos, Vector3.UP, STEEL_EDGE, STEEL_CORE, 6.4, 0.36)
	CombatVFX.spawn_shock_ring(host, pos, (dir * 0.6 + Vector3.UP * 0.8).normalized(), STEEL_EDGE, STEEL_CORE, 5.2, 0.30)
	CombatVFX.spawn_shock_ring(host, pos, (-dir * 0.6 + Vector3.UP * 0.8).normalized(), STEEL_EDGE, STEEL_CORE, 4.6, 0.28)

	# C. 瞬间膨胀消散的银白球形爆裂光壳
	var shell := MeshInstance3D.new()
	var shell_mesh := SphereMesh.new()
	shell_mesh.radius = 0.85
	shell_mesh.height = 1.70
	shell_mesh.radial_segments = 24
	shell_mesh.rings = 12
	shell.mesh = shell_mesh
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shell_mat := StandardMaterial3D.new()
	shell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.72)
	shell_mat.emission_enabled = true
	shell_mat.emission = STEEL_CORE
	shell_mat.emission_energy_multiplier = 5.5
	shell.material_override = shell_mat
	host.add_child(shell)
	shell.global_position = pos
	var sh_tw := shell.create_tween().set_parallel(true)
	sh_tw.tween_property(shell, "scale", Vector3.ONE * 3.85, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	sh_tw.tween_method(func(a: float) -> void:
		shell_mat.albedo_color.a = a
		shell_mat.emission_energy_multiplier = 5.5 * (a / 0.72)
	, 0.72, 0.0, 0.24)
	sh_tw.chain().tween_callback(shell.queue_free)

	# D. 64 片锐利银白光刃碎片漫天炸裂并飘落（还原视频 00:04 ~ 00:05）
	var shards := CPUParticles3D.new()
	shards.amount = 64
	shards.lifetime = 0.92
	shards.one_shot = true
	shards.explosiveness = 0.96
	shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shard_mat := StandardMaterial3D.new()
	shard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shard_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shard_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shard_mat.vertex_color_use_as_albedo = true
	shard_mat.albedo_color = Color(0.95, 0.99, 1.0, 1.0)
	shard_mat.emission_enabled = true
	shard_mat.emission = Color(0.88, 0.96, 1.0)
	shard_mat.emission_energy_multiplier = 4.8
	shards.mesh = _get_shard_mesh()
	shards.material_override = shard_mat
	shards.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	shards.emission_sphere_radius = 0.65
	shards.direction = Vector3.UP
	shards.spread = 180.0
	shards.gravity = Vector3(0.0, -2.0, 0.0)
	shards.initial_velocity_min = 4.8
	shards.initial_velocity_max = 13.2
	shards.damping_min = 4.8
	shards.damping_max = 8.0
	shards.angular_velocity_min = -580.0
	shards.angular_velocity_max = 580.0
	shards.scale_amount_min = 0.60
	shards.scale_amount_max = 1.65
	var shard_curve := Curve.new()
	shard_curve.add_point(Vector2(0.0, 1.20))
	shard_curve.add_point(Vector2(0.50, 0.92))
	shard_curve.add_point(Vector2(1.0, 0.0))
	shards.scale_amount_curve = shard_curve
	var shard_grad := Gradient.new()
	shard_grad.offsets = PackedFloat32Array([0.0, 0.26, 0.72, 1.0])
	shard_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.92, 0.97, 1.0, 0.96),
		Color(0.76, 0.90, 1.0, 0.56),
		Color(0.70, 0.86, 1.0, 0.0),
	])
	shards.color_ramp = shard_grad
	host.add_child(shards)
	shards.global_position = pos
	shards.emitting = true
	var s_timer := host.get_tree().create_timer(shards.lifetime + 0.16)
	s_timer.timeout.connect(func() -> void:
		if is_instance_valid(shards):
			shards.queue_free())

	# E. 36 道高速径向银白针芒裂光
	var needles := GPUParticles3D.new()
	needles.amount = 36
	needles.lifetime = 0.34
	needles.one_shot = true
	needles.explosiveness = 0.98
	needles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3.UP
	proc.spread = 180.0
	proc.initial_velocity_min = 8.5
	proc.initial_velocity_max = 17.0
	proc.gravity = Vector3(0.0, -3.2, 0.0)
	proc.damping_min = 5.5
	proc.damping_max = 9.0
	proc.scale_min = 0.85
	proc.scale_max = 1.65
	proc.color = STEEL_CORE
	needles.process_material = proc
	var needle_mesh := BoxMesh.new()
	needle_mesh.size = Vector3(0.016, 0.32, 0.016)
	var n_mat := StandardMaterial3D.new()
	n_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	n_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	n_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	n_mat.albedo_color = Color(0.96, 0.99, 1.0, 0.96)
	n_mat.emission_enabled = true
	n_mat.emission = STEEL_CORE
	n_mat.emission_energy_multiplier = 5.8
	needle_mesh.material = n_mat
	needles.draw_pass_1 = needle_mesh
	needles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	host.add_child(needles)
	needles.global_position = pos
	needles.emitting = true
	var n_timer := host.get_tree().create_timer(needles.lifetime + 0.14)
	n_timer.timeout.connect(func() -> void:
		if is_instance_valid(needles):
			needles.queue_free())

	# F. 大爆炸冷银高能闪光
	var flash := OmniLight3D.new()
	flash.light_color = STEEL_CORE
	flash.light_energy = 7.6
	flash.omni_range = 8.4
	host.add_child(flash)
	flash.global_position = pos
	var f_tw := flash.create_tween()
	f_tw.tween_property(flash, "light_energy", 0.0, 0.24).set_ease(Tween.EASE_OUT)
	f_tw.tween_callback(flash.queue_free)

# ==============================================================================
# 程序化几何体缓存（长剑印记 / 护手星芒 / 球面环绕剑气弧带 / 光刃碎片）
# ==============================================================================

static func _get_sword_blade_mesh() -> ArrayMesh:
	if _cached_sword_blade_mesh != null:
		return _cached_sword_blade_mesh
	# 竖直长剑剑身（护手 y=+0.42 向下延展至锋锐剑尖 y=-1.06，四棱菱形截面，任意角度均锐利立体）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y_top := 0.42
	var y_mid := -0.78
	var y_tip := -1.08
	var w_top := 0.072
	var w_mid := 0.052
	var d_top := 0.032
	var d_mid := 0.022

	var ring_top := [
		Vector3(w_top, y_top, 0.0),
		Vector3(0.0, y_top, d_top),
		Vector3(-w_top, y_top, 0.0),
		Vector3(0.0, y_top, -d_top),
	]
	var ring_mid := [
		Vector3(w_mid, y_mid, 0.0),
		Vector3(0.0, y_mid, d_mid),
		Vector3(-w_mid, y_mid, 0.0),
		Vector3(0.0, y_mid, -d_mid),
	]
	var tip := Vector3(0.0, y_tip, 0.0)
	var cap_top := Vector3(0.0, y_top, 0.0)

	for i in range(4):
		var nxt := (i + 1) % 4
		# 剑身主段
		st.add_vertex(ring_top[i])
		st.add_vertex(ring_mid[i])
		st.add_vertex(ring_mid[nxt])
		st.add_vertex(ring_top[i])
		st.add_vertex(ring_mid[nxt])
		st.add_vertex(ring_top[nxt])
		# 剑尖收敛锥面
		st.add_vertex(ring_mid[i])
		st.add_vertex(tip)
		st.add_vertex(ring_mid[nxt])
		# 顶部封口
		st.add_vertex(cap_top)
		st.add_vertex(ring_top[i])
		st.add_vertex(ring_top[nxt])
	st.generate_normals()
	_cached_sword_blade_mesh = st.commit()
	return _cached_sword_blade_mesh

static func _get_sword_guard_mesh() -> ArrayMesh:
	if _cached_sword_guard_mesh != null:
		return _cached_sword_guard_mesh
	# 锐利飞翼菱形剑格（横宽 0.56m，中央厚实、两端尖锐）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p_l := Vector3(-0.28, 0.0, 0.0)
	var p_r := Vector3(0.28, 0.0, 0.0)
	var p_u := Vector3(0.0, 0.068, 0.0)
	var p_d := Vector3(0.0, -0.056, 0.0)
	var p_f := Vector3(0.0, 0.0, 0.048)
	var p_b := Vector3(0.0, 0.0, -0.048)
	for tri in [
		[p_l, p_u, p_f], [p_u, p_r, p_f],
		[p_r, p_d, p_f], [p_d, p_l, p_f],
		[p_u, p_l, p_b], [p_r, p_u, p_b],
		[p_d, p_r, p_b], [p_l, p_d, p_b],
	]:
		st.add_vertex(tri[0])
		st.add_vertex(tri[1])
		st.add_vertex(tri[2])
	st.generate_normals()
	_cached_sword_guard_mesh = st.commit()
	return _cached_sword_guard_mesh

static func _get_flare_mesh() -> ArrayMesh:
	if _cached_flare_mesh != null:
		return _cached_flare_mesh
	# 细锐星芒光针（用于剑格闪光）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hl := 0.88
	var hw := 0.055
	var hd := 0.022
	var pl := Vector3(-hl, 0.0, 0.0)
	var pr := Vector3(hl, 0.0, 0.0)
	var pu := Vector3(0.0, hw, 0.0)
	var pd := Vector3(0.0, -hw, 0.0)
	var pf := Vector3(0.0, 0.0, hd)
	var pb := Vector3(0.0, 0.0, -hd)
	for tri in [
		[pl, pu, pf], [pu, pr, pf],
		[pr, pd, pf], [pd, pl, pf],
		[pu, pl, pb], [pr, pu, pb],
		[pd, pr, pb], [pl, pd, pb],
	]:
		st.add_vertex(tri[0])
		st.add_vertex(tri[1])
		st.add_vertex(tri[2])
	st.generate_normals()
	_cached_flare_mesh = st.commit()
	return _cached_flare_mesh

static func _get_orbit_arc_mesh() -> ArrayMesh:
	if _cached_orbit_arc_mesh != null:
		return _cached_orbit_arc_mesh
	# 球面环绕剑气弧带（单位半径 1.0，横跨 225°，两端尖锐收锋、带外扩刀锋渐变，贴合球面旋切）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var arc_rad := deg_to_rad(225.0)
	var max_half_h := 0.16
	var outer_bias := 0.09

	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := (u0 - 0.5) * arc_rad
		var a1 := (u1 - 0.5) * arc_rad

		var env0 := pow(sin(u0 * PI), 0.72)
		var env1 := pow(sin(u1 * PI), 0.72)
		var h0 := max_half_h * env0
		var h1 := max_half_h * env1

		# 弧带由 3 条纬线组成：上刃边缘、高能中脊（略向外突出呈球面曲面）、下刃边缘
		var dir0 := Vector3(cos(a0), 0.0, sin(a0))
		var dir1 := Vector3(cos(a1), 0.0, sin(a1))

		var r_mid0 := 1.0 + outer_bias * env0
		var r_mid1 := 1.0 + outer_bias * env1
		var r_edge0 := 0.90
		var r_edge1 := 0.90

		var top0 := dir0 * r_edge0 + Vector3(0.0, h0, 0.0)
		var mid0 := dir0 * r_mid0
		var bot0 := dir0 * r_edge0 + Vector3(0.0, -h0, 0.0)

		var top1 := dir1 * r_edge1 + Vector3(0.0, h1, 0.0)
		var mid1 := dir1 * r_mid1
		var bot1 := dir1 * r_edge1 + Vector3(0.0, -h1, 0.0)

		# 头部更亮、尾部渐隐（配合旋转方向呈锋利刀光拖尾感）
		var head0 := clampf(pow(u0, 0.55) * env0, 0.0, 1.0)
		var head1 := clampf(pow(u1, 0.55) * env1, 0.0, 1.0)
		var col_mid0 := Color(1.0, 1.0, 1.0, head0)
		var col_mid1 := Color(1.0, 1.0, 1.0, head1)
		var col_edge0 := Color(0.74, 0.90, 1.0, head0 * 0.22)
		var col_edge1 := Color(0.74, 0.90, 1.0, head1 * 0.22)

		# 上半曲面
		st.set_color(col_edge0); st.add_vertex(top0)
		st.set_color(col_mid0); st.add_vertex(mid0)
		st.set_color(col_mid1); st.add_vertex(mid1)
		st.set_color(col_edge0); st.add_vertex(top0)
		st.set_color(col_mid1); st.add_vertex(mid1)
		st.set_color(col_edge1); st.add_vertex(top1)
		# 下半曲面
		st.set_color(col_mid0); st.add_vertex(mid0)
		st.set_color(col_edge0); st.add_vertex(bot0)
		st.set_color(col_edge1); st.add_vertex(bot1)
		st.set_color(col_mid0); st.add_vertex(mid0)
		st.set_color(col_edge1); st.add_vertex(bot1)
		st.set_color(col_mid1); st.add_vertex(mid1)
	st.generate_normals()
	_cached_orbit_arc_mesh = st.commit()
	return _cached_orbit_arc_mesh

static func _get_shard_mesh() -> ArrayMesh:
	if _cached_shard_mesh != null:
		return _cached_shard_mesh
	# 细长尖锐银白光刃碎片（类似碎裂的冰晶/剑气刃片）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0.0, 0.15, 0.0)
	var tail := Vector3(0.0, -0.11, 0.0)
	var left := Vector3(-0.044, 0.01, 0.0)
	var right := Vector3(0.038, -0.015, 0.0)
	var front := Vector3(0.0, 0.01, 0.017)
	var back := Vector3(0.0, 0.01, -0.017)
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
