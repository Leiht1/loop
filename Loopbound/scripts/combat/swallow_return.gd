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
const STRAIGHT_SWORD_FX := preload("res://scripts/vfx/straight_sword_skill_effects.gd")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")
const ELEM_VFX := preload("res://scripts/vfx/straight_sword_element_vfx.gd")

const DURATION := 1.32
const SLASH_SRC_START := 0.42
const SLASH_SRC_END := 0.75
const SLASH_HIT_TIME := 0.28
const RETREAT_START := 0.40
const RETREAT_END := 1.10
const AFTERIMAGE_TIMES := [0.45, 0.66, 0.88]
const TRAIL_START := 0.08
const TRAIL_END := 0.48

## 剑印独立时间轴（从 0.28s 留下剑印开始计时）
const MARK_CHARGE_END := 0.62 ## 0.28 + 0.62 = 0.90s：开始球形环绕切割
const SPHERE_TICK_COUNT := 5
const SPHERE_TICK_INTERVAL := 0.17 ## 5 段切割跨越 0.62..1.30s（技能时间 0.90..1.58s）
const MARK_FINAL_BURST_AGE := 1.52 ## 0.28 + 1.52 = 1.80s：终结大爆炸

const STEEL_CORE := Color(0.96, 0.99, 1.0)
const STEEL_EDGE := Color(0.76, 0.89, 1.0)
const GHOST_BODY := Color(0.14, 0.24, 0.36)
const GHOST_RIM := Color(0.90, 0.97, 1.0)
const FIRE_HIT_TINT := Color(1.0, 0.52, 0.14)
const LIGHTNING_HIT_TINT := Color(0.46, 0.84, 1.0)
const FIRE_GHOST_BODY := Color(0.14, 0.05, 0.02)
const FIRE_GHOST_RIM := Color(1.0, 0.56, 0.16)
const LIGHTNING_GHOST_BODY := Color(0.04, 0.12, 0.22)
const LIGHTNING_GHOST_RIM := Color(0.62, 0.90, 1.0)
const ICE_GHOST_BODY := Color(0.08, 0.22, 0.26)
const ICE_GHOST_RIM := Color(0.71, 0.97, 0.95)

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
var retreat_start_pos := Vector3.ZERO
var retreat_elem_vfx_fired := false
## 明确区分本技能自带的“轻功后闪位移阶段”与玩家系统的闪避（controller.dodging）
var is_skill_retreat_phase: bool = false

var slash_shape := BoxShape3D.new()
var slash_query := PhysicsShapeQueryParameters3D.new()
var burst_shape := SphereShape3D.new()
var burst_query := PhysicsShapeQueryParameters3D.new()

## 独立于技能 active 状态的悬停剑印记录（提前取消技能仍完整执行球形环绕切割与终结大爆炸）
var _pending_marks: Array[Dictionary] = []

static var _cached_cross_x_mesh: ArrayMesh
static var _cached_flare_mesh: ArrayMesh
static var _cached_orbit_arc_mesh: ArrayMesh
static var _cached_shard_mesh: ArrayMesh

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	invulnerable_window = Vector2(0.38, 0.98)
	slash_shape.size = Vector3(2.7, 2.3, 2.9)
	slash_query.shape = slash_shape
	slash_query.collision_mask = 4
	burst_shape.radius = burst_radius
	burst_query.shape = burst_shape
	burst_query.collision_mask = 4

func _exit_tree() -> void:
	# 强化闪避移交分身接棒时仅短暂换父节点，严禁销毁已种下的悬停剑印与多段剑气
	if has_meta("_transferring_to_clone") and bool(get_meta("_transferring_to_clone")):
		return
	for entry in _pending_marks:
		var root_node: Node = entry.get("node", null)
		if is_instance_valid(root_node):
			root_node.queue_free()
	_pending_marks.clear()


func is_in_skill_retreat() -> bool:
	return active and is_skill_retreat_phase


func has_pending_world_effects() -> bool:
	return not _pending_marks.is_empty()

func create_default_cancel_profile() -> Resource:
	# 后撤滑步落地阶段（0.95s 起）同步开放闪避、技能与 WASD 移动软取消（保留惯性不刹死）
	return CancelProfile.create(0.95, 0.95, 0.98, 0.95, false, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _build_swallow_return_clip(slash_src: Animation, skeleton: Skeleton3D) -> Animation:
	var back_dur := 0.90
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
			# 0.00..0.42s 舒展复用直剑上挑斩段；0.35..0.50s 顺滑过渡至轻功后滑步姿态并延续至落地收招
			var blend := smoothstep(0.35, 0.50, dst_t) if has_back else 0.0
			var t_slash := lerpf(SLASH_SRC_START, SLASH_SRC_END, clampf(dst_t / 0.42, 0.0, 1.0))
			var t_back := clampf((dst_t - 0.35) / (DURATION - 0.35), 0.0, 1.0) * back_len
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
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.05, 0.16), STRAIGHT_SWORD_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), slash_multiplier, slash_stagger, slash_knockback, slash_hitstop, STEEL_CORE):
		return false
	slash_fired = false
	retreat_sfx_fired = false
	afterimages_fired = 0
	impact_hold_remaining = 0.0
	retreat_start_pos = body.global_position
	retreat_elem_vfx_fired = false
	is_skill_retreat_phase = false
	body.velocity = Vector3.ZERO
	if effects != null:
		if "element_type" in effects:
			effects.element_type = element_type
		if effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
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
			var done_src_id: int = int(entry.get("source_cast_id", 0))
			_detonate_sword_mark(entry)
			_pending_marks.remove_at(i)
			var owned_by_clone: bool = combat != null and (combat.is_in_group("shadow_clones") or combat.has_method("is_clone_active"))
			if not active and done_src_id > 0 and not owned_by_clone:
				if combat != null and combat.has_method("notify_cast_ended"):
					combat.notify_cast_ended(done_src_id)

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

	# 1. 舒展位移驱动：0.05~0.33s 微步前踏挑斩；0.40~1.10s 技能自带轻功后滑步（与玩家闪避/强化闪避状态完全独立）
	is_skill_retreat_phase = (elapsed >= RETREAT_START and elapsed <= RETREAT_END)
	if elapsed >= 0.05 and elapsed <= 0.33:
		var u_fwd := clampf((elapsed - 0.05) / 0.28, 0.0, 1.0)
		var fwd_spd := 3.4 * sin(u_fwd * PI)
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

	# 2. 锐利银白上挑刀光拖尾（火/雷/冰模式下彻底关闭原白光丝带底片，交由母版弧浪驱动）
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	var is_elem_mode: bool = (norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink")
	if effects != null and effects.has_method("set_blade_trail"):
		if is_elem_mode:
			effects.set_blade_trail(false)
		else:
			effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.20, 3.65)

	# 3. 起手挑斩出伤（0.28s）+ 上挑弧光 + 原地留下悬停交叉剑印
	if not slash_fired and elapsed >= SLASH_HIT_TIME:
		slash_fired = true
		retreat_start_pos = body.global_position
		CombatSFX.play(self, &"attack_light_swing", 1.10, -3.6, 0.02)
		if norm_elem == &"fire":
			_spawn_rising_fire_slash_vfx()
		elif norm_elem == &"lightning":
			_spawn_rising_lightning_slash_vfx()
		elif norm_elem == &"ice":
			_spawn_rising_ice_slash_vfx()
		elif norm_elem == &"ink":
			_spawn_rising_ink_slash_vfx()
		elif effects != null and effects.has_method("spawn_slender_crescent"):
			effects.spawn_slender_crescent(body.global_position, direction, -68.0,
				Vector3(0.84, 0.62, 0.86), Vector3(1.58, 1.02, 1.54), 2.1, 0.26, 3.9, 1.08, true, 0)
		var mark_pos := body.global_position + direction * 1.42 + Vector3.UP * 1.24
		_plant_sword_mark(mark_pos, direction, cast_id)
		var hit_any := _apply_rising_slash_hit()
		if hit_any:
			CombatSFX.play(self, &"attack_hit_light", 1.10, -3.5, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.36 if hit_any else 0.16, 0.14, direction * 0.07 + Vector3.UP * 0.03, 0.45)

	# 4. 轻功后滑步起势风声、残影与火/雷位移差异化次级特效
	if not retreat_sfx_fired and elapsed >= RETREAT_START:
		retreat_sfx_fired = true
		CombatSFX.play(self, &"dodge_qinggong", 1.04, -3.6, 0.03)
		if not is_elem_mode and effects != null and effects.has_method("spawn_step_dust"):
			effects.spawn_step_dust(body.global_position, -direction, false)

	if is_elem_mode and not retreat_elem_vfx_fired and elapsed >= 0.72:
		retreat_elem_vfx_fired = true
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			var host := body.get_parent()
			var end_est := retreat_start_pos - direction * retreat_distance
			if norm_elem == &"fire":
				# 火：沿后撤地面留下短暂燃烧的焦热火星/余焰拖痕 + 轻量暗灰浓烟衬底
				ELEM_VFX.spawn_fire_ground_ember_trail(host, retreat_start_pos, end_est, body.global_position.y, 1.38, true)
			elif norm_elem == &"ice":
				# 冰：沿后撤/斩击直线地面短暂凝结几簇纤细斜向 3D 小冰刺与轻寒雾（非圆环），约 0.15s 后脆裂
				ELEM_VFX.spawn_ice_linear_spike_trail(host, retreat_start_pos, end_est, body.global_position.y, 5, 0.15)
			elif norm_elem == &"ink":
				# 玄墨：沿后撤直线地面泼洒几笔断续点墨（无圆环）与轻墨烟
				ELEM_VFX.spawn_ink_retreat_splat_trail(host, retreat_start_pos, end_est, body.global_position.y, 4)
			else:
				# 雷：不留火痕、去暗烟；在剑印与后撤落点之间拉出 2 道细锐瞬断折线电弧桥 + 高速金属焊花
				var bridge_a := retreat_start_pos + direction * 1.35 + Vector3.UP * 1.15
				var bridge_b := body.global_position + Vector3.UP * 1.05
				ELEM_VFX.spawn_lightning_arc_bridge(host, bridge_a, bridge_b, 2, 0.34, 1.05)

	while afterimages_fired < AFTERIMAGE_TIMES.size() and elapsed >= float(AFTERIMAGE_TIMES[afterimages_fired]):
		afterimages_fired += 1
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			var ghost_life := lerpf(0.32, 0.22, float(afterimages_fired - 1) / 2.0)
			var g_body := FIRE_GHOST_BODY if norm_elem == &"fire" else (LIGHTNING_GHOST_BODY if norm_elem == &"lightning" else (ICE_GHOST_BODY if norm_elem == &"ice" else (Color(0.02, 0.024, 0.032) if norm_elem == &"ink" else GHOST_BODY)))
			var g_rim := FIRE_GHOST_RIM if norm_elem == &"fire" else (LIGHTNING_GHOST_RIM if norm_elem == &"lightning" else (ICE_GHOST_RIM if norm_elem == &"ice" else (Color(0.93, 0.95, 0.97) if norm_elem == &"ink" else GHOST_RIM)))
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(), g_body, g_rim, ghost_life, 3.2)

	# 5. 自然收招
	if elapsed >= DURATION:
		is_skill_retreat_phase = false
		if effects != null and effects.has_method("set_blade_trail"):
			effects.set_blade_trail(false)
		body.velocity = Vector3.ZERO
		end_cast(true)
		tree.advance(maxf(0.0, delta - held - step_time))

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	is_skill_retreat_phase = false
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
# 悬停双层发光十字交叉剑气（X 型）→ 球形环绕多段剑气切割 → 终结大爆炸
# ==============================================================================

func _plant_sword_mark(pos: Vector3, dir: Vector3, mark_cast_id: int) -> void:
	var entry := {
		"pos": pos,
		"dir": dir,
		"cast_id": mark_cast_id,
		"source_cast_id": active_source_cast_id,
		"age": 0.0,
		"ticks_fired": 0,
		"node": null,
		"x_pivot": null,
		"guard_flares": [],
		"outer_mat": null,
		"core_mat": null,
		"flare_mat": null,
		"light": null,
	}
	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if (norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink") and DisplayServer.get_name() != "headless" and is_instance_valid(body) and body.get_parent() != null:
		var elem_mark := ELEM_VFX.create_element_cross_mark(body.get_parent(), pos, dir, norm_elem)
		entry["node"] = elem_mark["node"]
		entry["x_pivot"] = elem_mark["x_pivot"]
		entry["outer_mat"] = elem_mark["outer_mat"]
		entry["light"] = elem_mark["light"]
		entry["is_element_mark"] = true
		entry["element_type"] = norm_elem
		_pending_marks.append(entry)
		return
	if DisplayServer.get_name() != "headless" and is_instance_valid(body) and body.get_parent() != null:
		var host := body.get_parent()
		var root := Node3D.new()
		root.name = "SwallowReturnCrossQiMark"
		host.add_child(root)
		var yaw := atan2(-dir.x, -dir.z)
		root.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
		root.reset_physics_interpolation()

		# 双层溶解材质：
		# 1) 外层：丝缕气浪溶解层（slash_ribbon.gdshader，冷钢丝缕 + 水墨暗边）
		var outer_mat := VFX.create_slash_ribbon_material({
			"element_type": element_type,
			"streak_density": 16.0,
			"streak_stretch": 1.85,
			"flow_speed": 4.2,
			"tail_fray": 1.35,
			"razor_position": 0.50,
			"razor_width": 0.11,
			"core_hdr": 3.4,
			"edge_hdr": 1.55,
			"ink_edge_strength": 0.65,
			"opacity_scale": 0.96,
			"render_priority": 2,
		})
		# 2) 内层：高亮度白金核心溶解层（slash_ribbon_core.gdshader，高 HDR 锐利白金内芯）
		var core_mat := VFX.create_slash_core_material({
			"element_type": element_type,
			"streak_density": 18.0,
			"streak_stretch": 2.1,
			"flow_speed": 6.0,
			"core_hdr": 4.8,
			"edge_hdr": 1.8,
			"core_sharpness": 14.0,
			"opacity_scale": 0.98,
			"render_priority": 3,
		})

		# 1. 双层 X 型十字交叉剑气本体（两条 ±44° 斜交剑气，正反/侧面皆呈立体锋利 X 剪影）
		var x_pivot := Node3D.new()
		root.add_child(x_pivot)
		var x_mesh := _get_cross_slash_blade_mesh()
		for blade_cfg in [
			{"rot": Vector3(0.0, 0.0, deg_to_rad(44.0)), "scale": Vector3(1.18, 1.0, 1.0)},
			{"rot": Vector3(0.0, 0.0, deg_to_rad(-44.0)), "scale": Vector3(1.18, 1.0, 1.0)},
			{"rot": Vector3(0.0, PI * 0.5, deg_to_rad(44.0)), "scale": Vector3(0.92, 0.85, 0.85)},
			{"rot": Vector3(0.0, PI * 0.5, deg_to_rad(-44.0)), "scale": Vector3(0.92, 0.85, 0.85)},
		]:
			var arm := Node3D.new()
			arm.rotation = blade_cfg["rot"] as Vector3
			arm.scale = blade_cfg["scale"] as Vector3
			x_pivot.add_child(arm)

			var outer_mi := MeshInstance3D.new()
			outer_mi.mesh = x_mesh
			outer_mi.material_override = outer_mat
			outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			outer_mi.scale = Vector3(1.06, 1.48, 1.0)
			arm.add_child(outer_mi)

			var core_mi := MeshInstance3D.new()
			core_mi.mesh = x_mesh
			core_mi.material_override = core_mat
			core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			core_mi.scale = Vector3(1.0, 0.72, 1.0)
			arm.add_child(core_mi)

		# 2. 交点中心的锐利十字星芒光针（增强中心聚能焦点）
		var pal := VFX.get_element_palette(element_type)
		var is_none_elem: bool = (element_type == &"none")
		var flare_mat := StandardMaterial3D.new()
		flare_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flare_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flare_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if is_none_elem else BaseMaterial3D.BLEND_MODE_ADD
		flare_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if is_none_elem:
			flare_mat.albedo_color = Color(0.863, 0.902, 0.941, 0.36)
			flare_mat.emission_enabled = false
		else:
			flare_mat.albedo_color = Color(pal["core_color"].r, pal["core_color"].g, pal["core_color"].b, 0.95)
			flare_mat.emission_enabled = true
			flare_mat.emission = pal["core_color"]
			flare_mat.emission_energy_multiplier = 4.6

		var flares: Array[MeshInstance3D] = []
		var flare_mesh := _get_flare_mesh()
		for f_cfg in [
			{"rot": Vector3(0.0, 0.0, deg_to_rad(44.0)), "scale": Vector3(0.95, 0.34, 0.34)},
			{"rot": Vector3(0.0, 0.0, deg_to_rad(-44.0)), "scale": Vector3(0.95, 0.34, 0.34)},
		]:
			var fm := MeshInstance3D.new()
			fm.mesh = flare_mesh
			fm.material_override = flare_mat
			fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fm.rotation = f_cfg["rot"] as Vector3
			fm.scale = f_cfg["scale"] as Vector3
			root.add_child(fm)
			flares.append(fm)

		# 3. 剑气周围悬浮散落的银白细刃屑
		var aura := CPUParticles3D.new()
		aura.amount = 22
		aura.lifetime = 0.55
		aura.one_shot = true
		aura.explosiveness = 0.38
		aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		aura.mesh = _get_shard_mesh()
		aura.material_override = flare_mat
		aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		aura.emission_box_extents = Vector3(0.55, 0.65, 0.35)
		aura.direction = Vector3.UP
		aura.spread = 180.0
		aura.gravity = Vector3(0.0, 0.35, 0.0)
		aura.initial_velocity_min = 0.4
		aura.initial_velocity_max = 1.8
		aura.damping_min = 2.6
		aura.damping_max = 4.4
		aura.angular_velocity_min = -360.0
		aura.angular_velocity_max = 360.0
		aura.scale_amount_min = 0.25
		aura.scale_amount_max = 0.60
		root.add_child(aura)
		aura.emitting = true

		var glow := OmniLight3D.new()
		glow.light_color = pal["core_color"]
		glow.light_energy = 0.0 if is_none_elem else 2.6
		glow.omni_range = 4.4
		root.add_child(glow)

		root.scale = Vector3.ONE * 0.38
		entry["node"] = root
		entry["x_pivot"] = x_pivot
		entry["guard_flares"] = flares
		entry["outer_mat"] = outer_mat
		entry["core_mat"] = core_mat
		entry["flare_mat"] = flare_mat
		entry["light"] = glow
	_pending_marks.append(entry)

func _update_sword_mark_visual(entry: Dictionary, age: float, dt: float) -> void:
	var root := entry.get("node", null) as Node3D
	if not is_instance_valid(root):
		return
	var x_pivot := entry.get("x_pivot", null) as Node3D
	var outer_mat := entry.get("outer_mat", null) as ShaderMaterial
	var core_mat := entry.get("core_mat", null) as ShaderMaterial
	var flare_mat := entry.get("flare_mat", null) as StandardMaterial3D
	var glow := entry.get("light", null) as OmniLight3D
	var flares: Array = entry.get("guard_flares", [])

	if bool(entry.get("is_element_mark", false)):
		var elem_m: StringName = entry.get("element_type", &"none")
		var is_fire_mark: bool = (elem_m == &"fire")
		var is_ice_mark: bool = (elem_m == &"ice")
		var is_ink_mark: bool = (elem_m == &"ink")
		if age < MARK_CHARGE_END:
			var p := clampf(age / MARK_CHARGE_END, 0.0, 1.0)
			var s := lerpf(0.42, 1.15, smoothstep(0.0, 0.24, p))
			root.scale = Vector3.ONE * s
			if is_instance_valid(x_pivot):
				x_pivot.rotation.y += dt * (lerpf(0.28, 0.85, p) if (is_ice_mark or is_ink_mark) else (lerpf(0.55, 1.65, p) if is_fire_mark else lerpf(1.2, 3.6, p)))
			if outer_mat != null:
				if is_ice_mark:
					outer_mat.set_shader_parameter("core_hdr", lerpf(1.10, 1.18, p))
					outer_mat.set_shader_parameter("freeze_glint", 0.25 + 0.55 * sin(p * PI))
				elif is_ink_mark:
					pass
				elif is_fire_mark:
					outer_mat.set_shader_parameter("core_hdr", lerpf(1.65, 2.05, p))
				else:
					var st_fl := 0.78 + 0.34 * sin(age * 88.0)
					outer_mat.set_shader_parameter("core_hdr", clampf(1.38 * st_fl, 1.05, 1.95))
				outer_mat.set_shader_parameter("dissolve_progress", 0.0)
			if is_instance_valid(glow):
				glow.light_energy = lerpf(0.45, 0.75, p) if is_ink_mark else (lerpf(2.2, 3.4, p) if is_ice_mark else (lerpf(2.4, 4.4, p) if is_fire_mark else (3.4 * (0.72 + 0.28 * sin(age * 92.0)))))
		else:
			var p2 := clampf((age - MARK_CHARGE_END) / maxf(MARK_FINAL_BURST_AGE - MARK_CHARGE_END, 0.01), 0.0, 1.0)
			var pinch := 1.0 - 0.28 * smoothstep(0.74, 1.0, p2)
			root.scale = Vector3.ONE * (1.16 * pinch + (0.012 * sin(age * 36.0) if (is_ice_mark or is_ink_mark) else (0.025 * sin(age * 52.0) if is_fire_mark else 0.055 * sin(age * 96.0))))
			if is_instance_valid(x_pivot):
				x_pivot.rotation.y += dt * (lerpf(1.1, 3.0, p2) if (is_ice_mark or is_ink_mark) else (lerpf(2.4, 6.2, p2) if is_fire_mark else lerpf(4.2, 10.5, p2)))
			if outer_mat != null:
				outer_mat.set_shader_parameter("dissolve_progress", smoothstep(0.66, 1.0, p2) * 0.58)
			if is_instance_valid(glow):
				glow.light_energy = lerpf(0.70, 0.20, p2) if is_ink_mark else (lerpf(2.8, 3.8, p2) if is_ice_mark else (lerpf(3.8, 5.4, p2) if is_fire_mark else (4.4 * (0.65 + 0.35 * sin(age * 110.0)))))
		return

	if age < MARK_CHARGE_END:
		# 阶段 A：双层 X 型交叉剑气瞬间展开凝形 → 高频丝缕聚能蓄光
		var p := clampf(age / MARK_CHARGE_END, 0.0, 1.0)
		var s := lerpf(0.38, 1.12, smoothstep(0.0, 0.22, p))
		if p > 0.68:
			var charge_u := (p - 0.68) / 0.32
			s *= lerpf(1.0, 1.18, charge_u * charge_u)
		root.scale = Vector3.ONE * s
		if is_instance_valid(x_pivot):
			x_pivot.rotation.y += dt * lerpf(0.35, 1.45, p)
		if outer_mat != null:
			outer_mat.set_shader_parameter("core_hdr", lerpf(3.2, 5.0, p))
			outer_mat.set_shader_parameter("dissolve_progress", 0.0)
		if core_mat != null:
			core_mat.set_shader_parameter("core_hdr", lerpf(4.4, 7.6, p * p))
			core_mat.set_shader_parameter("dissolve_progress", 0.0)
		for fm in flares:
			if is_instance_valid(fm):
				var flare_boost := lerpf(0.85, 1.95, smoothstep(0.45, 1.0, p))
				(fm as MeshInstance3D).scale = Vector3(0.95 * flare_boost, 0.34 * flare_boost, 0.34)
		if flare_mat != null:
			flare_mat.emission_energy_multiplier = lerpf(4.0, 7.6, p * p)
		if is_instance_valid(glow):
			glow.light_energy = lerpf(2.4, 5.8, p)
	else:
		# 阶段 B & C：球形环切共鸣自旋 → 爆裂前急剧坍缩并推动丝缕撕裂溶解
		var p2 := clampf((age - MARK_CHARGE_END) / maxf(MARK_FINAL_BURST_AGE - MARK_CHARGE_END, 0.01), 0.0, 1.0)
		var pinch := 1.0 - 0.30 * smoothstep(0.74, 1.0, p2)
		var tremor := 0.04 * sin(age * 68.0)
		root.scale = Vector3.ONE * (1.14 * pinch + tremor)
		if is_instance_valid(x_pivot):
			x_pivot.rotation.y += dt * lerpf(2.8, 8.2, p2)
		var pre_dissolve := smoothstep(0.68, 1.0, p2) * 0.62
		if outer_mat != null:
			outer_mat.set_shader_parameter("core_hdr", lerpf(4.6, 6.2, p2))
			outer_mat.set_shader_parameter("dissolve_progress", pre_dissolve)
		if core_mat != null:
			core_mat.set_shader_parameter("core_hdr", lerpf(6.2, 9.2, p2))
			core_mat.set_shader_parameter("dissolve_progress", pre_dissolve * 0.55)
		for fm in flares:
			if is_instance_valid(fm):
				var f_s := lerpf(1.4, 2.4, p2)
				(fm as MeshInstance3D).scale = Vector3(0.95 * f_s, 0.32 * f_s, 0.32)
		if flare_mat != null:
			flare_mat.emission_energy_multiplier = lerpf(6.0, 9.6, p2)
		if is_instance_valid(glow):
			glow.light_energy = lerpf(4.6, 7.8, p2)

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
				report_skill_hit(t_node, dmg, int(entry.get("source_cast_id", active_source_cast_id)))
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

	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"fire" or norm_elem == &"lightning" or norm_elem == &"ice" or norm_elem == &"ink":
		var is_fire := (norm_elem == &"fire")
		var is_ice := (norm_elem == &"ice")
		var is_ink := (norm_elem == &"ink")
		var tilt_pairs_e := [
			[Vector3(16.0, 0.0, 28.0), Vector3(-22.0, 110.0, -34.0)],
			[Vector3(48.0, 55.0, -18.0), Vector3(-52.0, 185.0, 24.0)],
			[Vector3(8.0, 140.0, 62.0), Vector3(-14.0, 260.0, -64.0)],
			[Vector3(64.0, 220.0, 15.0), Vector3(-38.0, 35.0, -48.0)],
			[Vector3(26.0, 300.0, -52.0), Vector3(-58.0, 145.0, 44.0)],
		]
		var pair_e: Array = tilt_pairs_e[tick_idx % tilt_pairs_e.size()]
		var base_r_e := lerpf(2.20, sphere_radius, float(tick_idx) / float(maxi(SPHERE_TICK_COUNT - 1, 1)))
		for idx_e in range(2):
			var deg_rot_e: Vector3 = pair_e[idx_e]
			var tilt_basis_e := Basis.from_euler(Vector3(
				deg_to_rad(deg_rot_e.x),
				deg_to_rad(deg_rot_e.y),
				deg_to_rad(deg_rot_e.z)
			))
			var sweep_sign_e := 1.0 if ((tick_idx + idx_e) % 2 == 0) else -1.0
			if is_ink:
				VFX.spawn_cinematic_ink_slash_wave(host, pos, tilt_basis_e, {
					"arc_deg": 215.0,
					"hit_radius": base_r_e + (0.14 if idx_e == 1 else 0.0),
					"inner_radius": base_r_e * 0.44,
					"sweep_dir_sign": sweep_sign_e,
					"stereo_thickness": 0.24,
					"duration": 0.54,
					"sweep_duration": 0.11,
					"brush_hold": 0.08,
					"ground_y": body.global_position.y,
					"flow_tile_u": 1.24,
					"white_edge_boost": 0.28,
					"droplet_amount": 3 if idx_e == 0 else 0,
					"mist_amount": 0,
					"light_energy": 0.65,
					"container_life": 2.20,
				})
			elif is_ice:
				VFX.spawn_cinematic_ice_slash_wave(host, pos, tilt_basis_e, {
					"arc_deg": 225.0,
					"hit_radius": base_r_e + (0.14 if idx_e == 1 else 0.0),
					"inner_radius": base_r_e * 0.50,
					"sweep_dir_sign": sweep_sign_e,
					"stereo_thickness": 0.28,
					"duration": 0.56,
					"sweep_duration": 0.13,
					"freeze_hold": 0.13,
					"spawn_arc_spikes": false,
					"ground_y": pos.y - 1.24,
					"core_hdr": 1.13,
					"lead_edge_boost": 0.20,
					"mist_amount": 8 if idx_e == 0 else 4,
					"shard_amount": 3 if idx_e == 0 else 0,
					"flake_amount": 0,
					"bounce_shard_amount": 0,
					"shatter_shard_amount": 0,
					"light_energy": 2.2 if idx_e == 0 else 1.6,
					"container_life": 2.2,
				})
			elif is_fire:
				# 火：略加宽卷焰弧带 + 较长余焰滞留，叠加成翻滚火幕与上浮暗烟
				VFX.spawn_cinematic_fire_slash_wave(host, pos, tilt_basis_e, {
					"arc_deg": 235.0,
					"hit_radius": base_r_e + (0.16 if idx_e == 1 else 0.0),
					"inner_radius": base_r_e * 0.42,
					"sweep_dir_sign": sweep_sign_e,
					"stereo_thickness": 0.34,
					"duration": 0.54,
					"sweep_duration": 0.16,
					"erode_start_time": 0.24,
					"ground_y": pos.y - 1.24,
					"core_hdr": 1.78,
					"lead_edge_boost": 0.40,
					"smoke_amount": 14 if idx_e == 0 else 10,
					"smoke_lifetime": 0.85,
					"ember_amount": 22 if idx_e == 0 else 16,
					"ember_lifetime": 0.56,
					"light_energy": 2.4 if idx_e == 0 else 1.6,
				})
			else:
				# 雷：大幅压薄弧带实心底 + 强化锯齿电丝与高频频闪（去暗烟、清爽凌厉）
				VFX.spawn_cinematic_lightning_slash_wave(host, pos, tilt_basis_e, {
					"arc_deg": 225.0,
					"hit_radius": base_r_e + (0.14 if idx_e == 1 else 0.0),
					"inner_radius": base_r_e * 0.56,
					"sweep_dir_sign": sweep_sign_e,
					"stereo_thickness": 0.24,
					"duration": 0.30,
					"sweep_duration": 0.10,
					"erode_start_time": 0.14,
					"ground_y": pos.y - 1.24,
					"core_hdr": 1.48,
					"lead_edge_boost": 0.22,
					"ion_opacity": 0.05,
					"weld_spark_amount": 24 if idx_e == 0 else 18,
					"weld_spark_lifetime": 0.32,
					"light_energy": 3.4 if idx_e == 0 else 2.2,
					"light_flash_duration": 0.068,
				})
		return

	# 首次爆发瞬间释放空气冲击波环（新底座 shockwave_ring）
	if tick_idx == 0:
		VFX.spawn_shockwave_ring(host, pos, Vector3.UP, 3.6, 0.26, {
			"element_type": element_type,
			"ring_thickness": 0.085,
			"core_hdr": 4.0,
			"ink_edge_strength": 0.54,
		})
		VFX.spawn_shockwave_ring(host, pos, dir, 3.0, 0.24, {
			"element_type": element_type,
			"ring_thickness": 0.085,
			"core_hdr": 3.8,
			"ink_edge_strength": 0.50,
		})

	# 预设 5 组不同球面倾角的双交错环绕切割轨（采用 slash_ribbon.gdshader 丝缕溶解刀光）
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

		var arc_mat := VFX.create_slash_ribbon_material({
			"element_type": element_type,
			"streak_density": 17.0,
			"streak_stretch": 1.85,
			"flow_speed": 4.8,
			"tail_fray": 1.35,
			"razor_position": 0.50,
			"razor_width": 0.085,
			"core_hdr": 4.2,
			"edge_hdr": 1.45,
			"ink_edge_strength": 0.62,
			"opacity_scale": 0.95,
			"render_priority": 2,
		})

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

		var life := 0.36
		var tw := pivot.create_tween()
		tw.tween_method(func(u: float) -> void:
			if not is_instance_valid(ribbon):
				return
			var ease_u := 1.0 - pow(1.0 - u, 2.2)
			ribbon.rotation.y = start_yaw + spin_span * ease_u
			var cur_r := lerpf(base_r * 0.82, base_r * 1.18, ease_u)
			ribbon.scale = Vector3(cur_r * (-1.0 if spin_sign > 0.0 else 1.0), cur_r * lerpf(1.12, 0.60, u), cur_r)
			arc_mat.set_shader_parameter("head_clip", clampf(u * 4.2, 0.25, 1.0))
			arc_mat.set_shader_parameter("dissolve_progress", smoothstep(0.18, 1.0, u))
		, 0.0, 1.0, life)
		tw.tween_callback(pivot.queue_free)

	# 每次环切飞溅细碎银白光片
	var flicks := CPUParticles3D.new()
	flicks.emitting = false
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
	if host is Node3D:
		flicks.position = (host as Node3D).to_local(pos)
	host.add_child(flicks)
	flicks.global_position = pos
	flicks.reset_physics_interpolation()
	flicks.restart()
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
				report_skill_hit(t_node, dmg, int(entry.get("source_cast_id", active_source_cast_id)))
				hit.emit(mark_cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)

	# 3. 终结大爆炸声效与镜头重击反馈
	CombatSFX.play(self, &"attack_heavy_swing", 0.96, -1.0, 0.02)
	CombatSFX.play(self, &"attack_hit_heavy", 1.08 if hit_any else 0.92, -1.4 if hit_any else -4.2, 0.02)
	if DisplayServer.get_name() != "headless" and is_instance_valid(body) and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.88 if hit_any else 0.46, 0.26, dir * 0.16, 1.35)
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-3.2 if hit_any else -1.6, 0.032, 0.24)

func _spawn_rising_fire_slash_vfx() -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(body) or body.get_parent() == null:
		return
	var host := body.get_parent()
	var yaw := atan2(-direction.x, -direction.z)
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(-68.0))
	VFX.spawn_cinematic_fire_slash_wave(host, body.global_position + Vector3.UP * 1.08 + direction * 0.35, arc_basis, {
		"arc_deg": 175.0,
		"hit_radius": 2.35,
		"inner_radius": 0.78,
		"sweep_dir_sign": 1.0,
		"stereo_thickness": 0.36,
		"duration": 0.58,
		"sweep_duration": 0.16,
		"erode_start_time": 0.26,
		"ground_y": body.global_position.y,
		"core_hdr": 1.82,
		"lead_edge_boost": 0.42,
		"smoke_amount": 20,
		"smoke_lifetime": 0.85,
		"ember_amount": 32,
		"ember_lifetime": 0.55,
		"light_energy": 3.4,
	})

func _spawn_rising_lightning_slash_vfx() -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(body) or body.get_parent() == null:
		return
	var host := body.get_parent()
	var yaw := atan2(-direction.x, -direction.z)
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(-68.0))
	VFX.spawn_cinematic_lightning_slash_wave(host, body.global_position + Vector3.UP * 1.08 + direction * 0.35, arc_basis, {
		"arc_deg": 172.0,
		"hit_radius": 2.35,
		"inner_radius": 1.02,
		"sweep_dir_sign": 1.0,
		"stereo_thickness": 0.26,
		"duration": 0.34,
		"sweep_duration": 0.11,
		"erode_start_time": 0.16,
		"ground_y": body.global_position.y,
		"core_hdr": 1.50,
		"lead_edge_boost": 0.22,
		"ion_opacity": 0.07,
		"weld_spark_amount": 36,
		"weld_spark_lifetime": 0.32,
		"light_energy": 4.8,
		"light_flash_duration": 0.070,
	})

func _spawn_rising_ink_slash_vfx() -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(body) or body.get_parent() == null:
		return
	var host := body.get_parent()
	var yaw := atan2(-direction.x, -direction.z)
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(-68.0))
	VFX.spawn_cinematic_ink_slash_wave(host, body.global_position + Vector3.UP * 1.08 + direction * 0.35, arc_basis, {
		"arc_deg": 175.0,
		"hit_radius": 2.35,
		"inner_radius": 0.96,
		"sweep_dir_sign": 1.0,
		"stereo_thickness": 0.26,
		"duration": 0.60,
		"sweep_duration": 0.12,
		"brush_hold": 0.08,
		"ground_y": body.global_position.y,
		"flow_tile_u": 1.24,
		"white_edge_boost": 0.28,
		"droplet_amount": 9,
		"droplet_lifetime": 1.24,
		"mist_amount": 3,
		"mist_lifetime": 1.38,
		"light_energy": 0.75,
		"container_life": 2.20,
	})

func _spawn_rising_ice_slash_vfx() -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(body) or body.get_parent() == null:
		return
	var host := body.get_parent()
	var yaw := atan2(-direction.x, -direction.z)
	var arc_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(-68.0))
	VFX.spawn_cinematic_ice_slash_wave(host, body.global_position + Vector3.UP * 1.08 + direction * 0.35, arc_basis, {
		"arc_deg": 175.0,
		"hit_radius": 2.35,
		"inner_radius": 0.96,
		"sweep_dir_sign": 1.0,
		"stereo_thickness": 0.32,
		"duration": 0.62,
		"sweep_duration": 0.14,
		"freeze_hold": 0.15,
		"spawn_arc_spikes": false,
		"ground_y": body.global_position.y,
		"core_hdr": 1.14,
		"lead_edge_boost": 0.22,
		"mist_amount": 10,
		"shard_amount": 6,
		"flake_amount": 2,
		"bounce_shard_amount": 3,
		"shatter_shard_amount": 3,
		"light_energy": 2.6,
		"container_life": 2.2,
	})

func _spawn_final_shatter_vfx(pos: Vector3, dir: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(body):
		return
	var host := body.get_parent()
	if not is_instance_valid(host):
		return

	var norm_elem: StringName = VFX.normalize_element_type(element_type)
	if norm_elem == &"ink":
		var yaw_k := atan2(-dir.x, -dir.z)
		var g_y_k := body.global_position.y
		for roll_k in [-24.0, 32.0]:
			var k_basis := Basis(Vector3.UP, yaw_k) * Basis(Vector3.FORWARD, deg_to_rad(roll_k))
			VFX.spawn_cinematic_ink_slash_wave(host, pos, k_basis, {
				"arc_deg": 195.0,
				"hit_radius": burst_radius * 0.90,
				"inner_radius": burst_radius * 0.42,
				"sweep_dir_sign": 1.0 if roll_k > 0.0 else -1.0,
				"stereo_thickness": 0.28,
				"duration": 0.60,
				"sweep_duration": 0.12,
				"brush_hold": 0.08,
				"ground_y": g_y_k,
				"flow_tile_u": 1.28,
				"white_edge_boost": 0.28,
				"droplet_amount": 6 if roll_k > 0.0 else 4,
				"mist_amount": 3 if roll_k > 0.0 else 0,
				"light_energy": 0.78,
				"container_life": 2.20,
			})
		return
	if norm_elem == &"ice":
		var yaw_i := atan2(-dir.x, -dir.z)
		var g_y_i := body.global_position.y
		for roll_i: float in [36.0, -38.0, 88.0]:
			var i_basis := Basis(Vector3.UP, yaw_i) * Basis(Vector3.FORWARD, deg_to_rad(roll_i))
			VFX.spawn_cinematic_ice_slash_wave(host, pos, i_basis, {
				"arc_deg": 200.0,
				"hit_radius": burst_radius * 0.92,
				"inner_radius": burst_radius * 0.44,
				"sweep_dir_sign": 1.0 if roll_i >= 0.0 else -1.0,
				"stereo_thickness": 0.34,
				"duration": 0.68,
				"sweep_duration": 0.14,
				"freeze_hold": 0.15,
				"spawn_arc_spikes": false,
				"ground_y": g_y_i,
				"core_hdr": 1.15,
				"lead_edge_boost": 0.22,
				"mist_amount": 10,
				"shard_amount": 5,
				"flake_amount": 2,
				"bounce_shard_amount": 0,
				"shatter_shard_amount": 0,
				"light_energy": 2.8,
				"container_life": 2.2,
			})
		ELEM_VFX.spawn_ice_air_finish_burst(host, pos, dir, 1.30)
		return

	if norm_elem == &"fire":
		var yaw_f := atan2(-dir.x, -dir.z)
		var g_y := body.global_position.y
		for roll_f: float in [36.0, -38.0, 88.0]:
			var f_basis := Basis(Vector3.UP, yaw_f) * Basis(Vector3.FORWARD, deg_to_rad(roll_f))
			VFX.spawn_cinematic_fire_slash_wave(host, pos, f_basis, {
				"arc_deg": 205.0,
				"hit_radius": burst_radius * 0.92,
				"inner_radius": burst_radius * 0.36,
				"sweep_dir_sign": 1.0 if roll_f >= 0.0 else -1.0,
				"stereo_thickness": 0.42,
				"duration": 0.66,
				"sweep_duration": 0.16,
				"erode_start_time": 0.28,
				"ground_y": g_y,
				"core_hdr": 2.08,
				"lead_edge_boost": 0.52,
				"smoke_amount": 16,
				"smoke_lifetime": 0.88,
				"ember_amount": 42,
				"ember_lifetime": 0.56,
				"light_energy": 3.8,
			})
		# 凌空收尾：高亮主火弧锋刃 + 高速前向/径向飞溅亮橙火星与极轻暗炭烟雾（零火壁、零裂地）
		ELEM_VFX.spawn_fire_air_finish_burst(host, pos, dir, 1.35)
		return

	if norm_elem == &"lightning":
		var yaw_l := atan2(-dir.x, -dir.z)
		var g_y_l := body.global_position.y
		for roll_l: float in [36.0, -38.0, 88.0]:
			var l_basis := Basis(Vector3.UP, yaw_l) * Basis(Vector3.FORWARD, deg_to_rad(roll_l))
			VFX.spawn_cinematic_lightning_slash_wave(host, pos, l_basis, {
				"arc_deg": 195.0,
				"hit_radius": burst_radius * 0.92,
				"inner_radius": burst_radius * 0.52,
				"sweep_dir_sign": 1.0 if roll_l >= 0.0 else -1.0,
				"stereo_thickness": 0.26,
				"duration": 0.36,
				"sweep_duration": 0.10,
				"erode_start_time": 0.16,
				"ground_y": g_y_l,
				"core_hdr": 1.62,
				"lead_edge_boost": 0.26,
				"ion_opacity": 0.05,
				"weld_spark_amount": 44,
				"weld_spark_lifetime": 0.34,
				"light_energy": 5.0,
				"light_flash_duration": 0.072,
			})
		# 凌空电切收尾：空中高频频闪交叉电丝 + 密集飞溅金属焊花（零天雷、零铺地雷网）
		ELEM_VFX.spawn_lightning_air_cross_cut(host, pos, dir, burst_radius * 1.12, 1.28)
		return

	# A. 三道大尺度交错高速银白丝缕弧月剑气
	if is_instance_valid(effects) and effects.has_method("spawn_slender_crescent"):
		var base_origin := Vector3(pos.x, pos.y - 1.0, pos.z) - dir * 0.65
		effects.spawn_slender_crescent(base_origin, dir, 36.0,
			Vector3(1.02, 0.72, 1.02), Vector3(2.65, 1.25, 2.55), 1.6, 0.34, 4.4, 1.0, true, 0)
		effects.spawn_slender_crescent(base_origin, dir, -38.0,
			Vector3(1.02, 0.72, 1.02), Vector3(2.65, 1.25, 2.55), 1.6, 0.34, 4.4, 1.0, true, 0)
		effects.spawn_slender_crescent(base_origin, dir, 88.0,
			Vector3(0.92, 0.66, 0.92), Vector3(2.30, 1.15, 2.25), 1.2, 0.30, 4.0, 1.0, true, 0)

	# B. 三向空气冲击波环（新底座 shockwave_ring）
	VFX.spawn_shockwave_ring(host, pos, Vector3.UP, 6.4, 0.34, {
		"element_type": element_type,
		"ring_thickness": 0.095,
		"radial_streaks": 18.0,
		"core_hdr": 4.6,
		"ink_edge_strength": 0.58,
	})
	VFX.spawn_shockwave_ring(host, pos, (dir * 0.6 + Vector3.UP * 0.8).normalized(), 5.2, 0.30, {
		"element_type": element_type,
		"ring_thickness": 0.085,
		"core_hdr": 4.2,
		"ink_edge_strength": 0.54,
	})
	VFX.spawn_shockwave_ring(host, pos, (-dir * 0.6 + Vector3.UP * 0.8).normalized(), 4.6, 0.28, {
		"element_type": element_type,
		"ring_thickness": 0.085,
		"core_hdr": 4.0,
		"ink_edge_strength": 0.52,
	})

	# C. 爆裂中心大尺度锐利星芒爆点（取代粗糙光球，保留高锐度切割星芒与飞溅火星）
	var right_v := dir.cross(Vector3.UP).normalized()
	VFX.spawn_hit_spark_burst(host, pos, dir, (right_v + Vector3.UP * 0.85).normalized(), 1.85, {
		"element_type": element_type,
		"slash_count": 3,
		"duration": 0.26,
		"spark_amount": 32,
		"core_hdr": 6.4,
		"light_energy": 4.8,
	})

	# D. 64 片锐利银白光刃碎片漫天炸裂并飘落（还原视频 00:04 ~ 00:05）
	var shards := CPUParticles3D.new()
	shards.emitting = false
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
	if host is Node3D:
		shards.position = (host as Node3D).to_local(pos)
	host.add_child(shards)
	shards.global_position = pos
	shards.reset_physics_interpolation()
	shards.restart()
	shards.emitting = true
	var s_timer := host.get_tree().create_timer(shards.lifetime + 0.16)
	s_timer.timeout.connect(func() -> void:
		if is_instance_valid(shards):
			shards.queue_free())

	# E. 36 道高速径向银白针芒裂光
	var needles := GPUParticles3D.new()
	needles.emitting = false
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
	if host is Node3D:
		needles.position = (host as Node3D).to_local(pos)
	host.add_child(needles)
	needles.global_position = pos
	needles.reset_physics_interpolation()
	needles.restart()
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

static func _get_cross_slash_blade_mesh() -> ArrayMesh:
	if _cached_cross_x_mesh != null:
		return _cached_cross_x_mesh
	# 细长微弧的 X 型交叉剑气单臂（沿 X 轴延展 -1.05..+1.05，带微曲刃弧与两端针尖收束，UV 严格对齐 slash_ribbon / slash_ribbon_core）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 24
	var half_len := 1.05
	var max_half_w := 0.145
	for i in range(SEGS):
		var u0 := float(i) / float(SEGS)
		var u1 := float(i + 1) / float(SEGS)
		var x0 := lerpf(-half_len, half_len, u0)
		var x1 := lerpf(-half_len, half_len, u1)
		var env0 := pow(sin(u0 * PI), 0.62)
		var env1 := pow(sin(u1 * PI), 0.62)
		# 微曲优雅剑弧，避免机械直条
		var arc0 := 0.075 * env0
		var arc1 := 0.075 * env1
		var w0 := max_half_w * env0
		var w1 := max_half_w * env1

		var p0_b := Vector3(x0, arc0 - w0, 0.0)
		var p0_t := Vector3(x0, arc0 + w0, 0.0)
		var p1_b := Vector3(x1, arc1 - w1, 0.0)
		var p1_t := Vector3(x1, arc1 + w1, 0.0)

		var c0 := Color(1.0, 1.0, 1.0, clampf(env0 * 1.15, 0.05, 1.0))
		var c1 := Color(1.0, 1.0, 1.0, clampf(env1 * 1.15, 0.05, 1.0))

		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_b)
		st.set_color(c0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0_t)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_t)

		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_b)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_t)
		st.set_color(c1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1_b)
	_cached_cross_x_mesh = st.commit()
	return _cached_cross_x_mesh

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

		# 上半曲面（UV.x 沿弧长 0..1，UV.y 从上刃 0.0 到高能中脊 0.5，对齐 slash_ribbon）
		st.set_color(col_mid0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(top0)
		st.set_color(col_mid0); st.set_uv(Vector2(u0, 0.5)); st.add_vertex(mid0)
		st.set_color(col_mid1); st.set_uv(Vector2(u1, 0.5)); st.add_vertex(mid1)
		st.set_color(col_mid0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(top0)
		st.set_color(col_mid1); st.set_uv(Vector2(u1, 0.5)); st.add_vertex(mid1)
		st.set_color(col_mid1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(top1)
		# 下半曲面（UV.y 从中脊 0.5 到下刃 1.0）
		st.set_color(col_mid0); st.set_uv(Vector2(u0, 0.5)); st.add_vertex(mid0)
		st.set_color(col_mid0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(bot0)
		st.set_color(col_mid1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(bot1)
		st.set_color(col_mid0); st.set_uv(Vector2(u0, 0.5)); st.add_vertex(mid0)
		st.set_color(col_mid1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(bot1)
		st.set_color(col_mid1); st.set_uv(Vector2(u1, 0.5)); st.add_vertex(mid1)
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
