extends "res://scripts/combat/active_sword_skill.gd"

## 青冥直剑 E 技能 — 游龙三叠（无属性冷钢）：
## 定位：贴身高频三连快剑（快速连续压制 + 轻盈收尾击退）。
## 动画：截取原生 Sword_Combo.tres 前三段（0.00..1.38s）紧凑重定时至 0.92s。
## 数值：0.6x (15.0) + 0.6x (15.0) + 1.1x (27.5) = 总倍率 2.3x (57.5)，对齐三武器小技能强度。
## 特效：三道不同倾角的修长单刃银白剑弧 + 细剑实时拖尾 + 末段地面风环（零元素色偏）。
## 手感：开启 allow_hit_confirm_cancel = true，末段命中后可即刻闪避或衔接其他技能，收尾支持 move_cancel_at。

const ACTION := "sword_triple_flurry"
const SWORD_COMBO := preload("res://assets/animations/Sword_Combo.tres")
const ZANBATO_FX := preload("res://scripts/combat/zanbato_skill_effects.gd")
const VFX := preload("res://scripts/vfx/vfx_factory.gd")

const DURATION := 0.92
const SRC_END := 1.38
const HIT1_TIME := 0.20
const HIT2_TIME := 0.40
const HIT3_TIME := 0.62
const TRAIL_START := 0.10
const TRAIL_END := 0.74
const STEEL_TINT := Color(0.94, 0.98, 1.0)

@export_range(0.3, 1.5, 0.05) var hit1_multiplier := 0.6
@export_range(0.3, 1.5, 0.05) var hit2_multiplier := 0.6
@export_range(0.5, 2.5, 0.05) var hit3_multiplier := 1.1
@export_range(0.0, 8.0, 0.1) var cooldown := 0.0
@export_range(0.0, 8.0, 0.1) var hit3_knockback := 3.4
@export_range(0.0, 1.0, 0.02) var stagger := 0.42
@export_range(0.0, 0.2, 0.005) var hit3_hitstop := 0.055

var hit1_fired := false
var hit2_fired := false
var hit3_fired := false
var impact_hold_remaining := 0.0
var slash_shape := BoxShape3D.new()
var slash_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	slash_shape.size = Vector3(2.8, 2.2, 3.0)
	slash_query.shape = slash_shape
	slash_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(0.68, 0.70, 0.72, 0.74, true, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _build_flurry_clip(src: Animation) -> Animation:
	var dst := Animation.new()
	dst.length = DURATION
	dst.loop_mode = Animation.LOOP_NONE
	var steps := 32
	for t_idx in range(src.get_track_count()):
		var t_type := src.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var new_idx := dst.add_track(t_type)
		dst.track_set_path(new_idx, src.track_get_path(t_idx))
		dst.track_set_interpolation_type(new_idx, src.track_get_interpolation_type(t_idx))
		for s in range(steps + 1):
			var u := float(s) / float(steps)
			var dst_t := u * DURATION
			var src_t := u * SRC_END
			if t_type == Animation.TYPE_POSITION_3D:
				dst.position_track_insert_key(new_idx, dst_t, src.position_track_interpolate(t_idx, src_t))
			elif t_type == Animation.TYPE_ROTATION_3D:
				dst.rotation_track_insert_key(new_idx, dst_t, src.rotation_track_interpolate(t_idx, src_t).normalized())
			elif t_type == Animation.TYPE_SCALE_3D:
				dst.scale_track_insert_key(new_idx, dst_t, src.scale_track_interpolate(t_idx, src_t))
	return dst

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var clip := _build_flurry_clip(SWORD_COMBO)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.05, 0.14), ZANBATO_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), hit1_multiplier, stagger, hit3_knockback, hit3_hitstop, STEEL_TINT):
		return false
	hit1_fired = false
	hit2_fired = false
	hit3_fired = false
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(false)
	CombatSFX.play(self, &"attack_light_swing", 1.12, -3.5, 0.02)
	return true

func _apply_flurry_hit(mult: float, kb: float, freeze: float, sweep_vec: Vector3, unlock_confirm: bool) -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	var center := body.global_position + Vector3.UP * 1.02 + direction * 1.25
	slash_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var dmg := float(weapon.damage) * mult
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
	impact_hold_remaining = freeze
	for t_node in targets:
		t_node.receive_hit(dmg)
		if stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stagger * (0.45 if not unlock_confirm else 1.0))
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, kb, freeze, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.02
		effects.impact(hit_point, direction, sweep_vec)
		report_skill_hit(t_node, dmg)
		if unlock_confirm:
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

	# 轻快贴身三小步前压
	var step_spd := 0.0
	if elapsed >= 0.06 and elapsed <= 0.64:
		step_spd = 2.6 * (0.5 + 0.5 * sin(elapsed * 16.0))
	if step_spd > 0.01:
		body.velocity.x = direction.x * step_spd
		body.velocity.z = direction.z * step_spd
	else:
		var decay := clampf(1.0 - step_time * 14.0, 0.0, 1.0)
		body.velocity.x *= decay
		body.velocity.z *= decay
	body.velocity.y = -6.0
	body.move_and_slide()

	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.17, 2.65)

	var right := direction.cross(Vector3.UP).normalized()
	if not hit1_fired and elapsed >= HIT1_TIME:
		hit1_fired = true
		effects.spawn_slender_crescent(body.global_position, direction, -28.0,
			Vector3(0.66, 0.48, 0.68), Vector3(1.20, 0.72, 1.18), 2.0, 0.24, 2.5, 1.00, false, 0)
		if element_type == &"fire" and body.get_parent() != null:
			VFX.spawn_fire_pierce(body.get_parent(), body.global_position + Vector3.UP * 1.00 + direction * 0.55, direction, {
				"is_finisher": false,
				"length": 2.4,
				"scale": 0.78,
			})
		var h1 := _apply_flurry_hit(hit1_multiplier, 0.65, 0.024, (-right + Vector3.UP * 0.45).normalized(), false)
		if h1:
			CombatSFX.play(self, &"attack_hit_light", 1.12, -4.5, 0.02)

	if not hit2_fired and elapsed >= HIT2_TIME:
		hit2_fired = true
		CombatSFX.play(self, &"attack_light_swing", 1.06, -3.2, 0.02)
		effects.spawn_slender_crescent(body.global_position, direction, 30.0,
			Vector3(0.70, 0.50, 0.72), Vector3(1.28, 0.75, 1.24), 2.2, 0.24, 2.65, 1.04, false, 0)
		if element_type == &"fire" and body.get_parent() != null:
			VFX.spawn_fire_pierce(body.get_parent(), body.global_position + Vector3.UP * 1.04 + direction * 0.55, direction, {
				"is_finisher": false,
				"length": 2.6,
				"scale": 0.82,
			})
		var h2 := _apply_flurry_hit(hit2_multiplier, 0.75, 0.026, (right - Vector3.UP * 0.45).normalized(), false)
		if h2:
			CombatSFX.play(self, &"attack_hit_light", 1.06, -4.0, 0.02)

	if not hit3_fired and elapsed >= HIT3_TIME:
		hit3_fired = true
		CombatSFX.play(self, &"attack_heavy_swing", 1.08, -2.0, 0.02)
		effects.spawn_slender_crescent(body.global_position, direction, -10.0,
			Vector3(0.88, 0.62, 0.88), Vector3(1.68, 0.94, 1.62), 3.4, 0.32, 3.1, 1.02, true, 1)
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.06, 0.09, 0.13), STEEL_TINT, 0.20, 2.3)
		var h3 := _apply_flurry_hit(hit3_multiplier, hit3_knockback, hit3_hitstop, right, true)
		if h3:
			CombatSFX.play(self, &"attack_hit_heavy", 1.06, -2.6, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.58 if h3 else 0.28, 0.18, direction * 0.12, 0.85)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-2.2 if h3 else -1.0, 0.025, 0.16)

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
