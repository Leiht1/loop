extends "res://scripts/combat/active_sword_skill.gd"

## 青冥直剑 R 技能 — 回风剑弧（无属性冷钢）：
## 定位：中近距 220° 宽幅清场剑气弧斩 + 击退收尾。
## 动画：基于原生 DashSlashCrossGuard.tres 重定时至 0.94s（短蓄势 -> 干脆横斩挥出剑气 -> 优雅收势）。
## 数值：单段 2.3x (57.5)，强横向击退 + 65ms 清脆顿帧，对齐三武器小技能强度。
## 特效：蓄力微环 -> 细剑实时拖尾 -> 修长液银新月剑气前推 + 飞白弯刃 + 贴地风环（零元素色偏）。
## 手感：开启 allow_hit_confirm_cancel = true，命中顿帧结束后可秒接 Q/E 或闪避；收尾支持 move_cancel_at。

const ACTION := "sword_crescent_sweep"
const ANIMATION := preload("res://assets/animations/DashSlashCrossGuard.tres")
const ZANBATO_FX := preload("res://scripts/combat/zanbato_skill_effects.gd")

const DURATION := 0.94
const CHARGE_END := 0.18
const TRAIL_START := 0.16
const RELEASE_TIME := 0.30
const TRAIL_END := 0.62
const STEEL_TINT := Color(0.95, 0.98, 1.0)

@export_range(1.2, 4.0, 0.05) var damage_multiplier := 2.3
@export_range(0.0, 10.0, 0.1) var cooldown := 0.0
@export_range(0.0, 10.0, 0.1) var knockback := 4.2
@export_range(0.0, 1.0, 0.02) var stagger := 0.46
@export_range(0.0, 0.2, 0.005) var hitstop := 0.065

var wave_fired := false
var impact_hold_remaining := 0.0
var wave_shape := BoxShape3D.new()
var wave_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	is_ultimate = false
	controls_motion = true
	freeze_locomotion_anim = true
	element_type = &"none"
	wave_shape.size = Vector3(4.4, 2.0, 4.8)
	wave_query.shape = wave_shape
	wave_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(0.60, 0.62, 0.66, 0.68, true, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

static func _retime_clip(src: Animation, target_length: float) -> Animation:
	var clip := src.duplicate() as Animation
	clip.loop_mode = Animation.LOOP_NONE
	var scale := target_length / maxf(clip.length, 0.001)
	for t_idx in range(clip.get_track_count()):
		var kc := clip.track_get_key_count(t_idx)
		if scale <= 1.0:
			for k in range(kc):
				clip.track_set_key_time(t_idx, k, clip.track_get_key_time(t_idx, k) * scale)
		else:
			for k in range(kc - 1, -1, -1):
				clip.track_set_key_time(t_idx, k, clip.track_get_key_time(t_idx, k) * scale)
	clip.length = target_length
	return clip

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = false
	var clip := _retime_clip(ANIMATION, DURATION)
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.05, 0.15), ZANBATO_FX)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), damage_multiplier, stagger, knockback, hitstop, STEEL_TINT):
		return false
	wave_fired = false
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(false)
	CombatSFX.play(self, &"ult_moon_sheathe", 1.06, -5.0, 0.02)
	effects.spawn_charge_gather(body.global_position, 3.0, 0.18)
	return true

func _apply_wave_damage() -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	var center := body.global_position + Vector3.UP * 1.02 + direction * 1.85
	wave_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), center)
	var dmg := float(weapon.damage) * damage_multiplier
	var right := direction.cross(Vector3.UP).normalized()
	var seen := {}
	var targets: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(wave_query):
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
	impact_hold_remaining = hitstop
	for t_node in targets:
		var push_dir := (direction * 0.80 + right * 0.60).normalized()
		t_node.receive_hit(dmg)
		if stagger > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stagger)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(push_dir, knockback, hitstop, STEEL_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.02
		effects.impact(hit_point, push_dir, right)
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

	if elapsed >= CHARGE_END and elapsed <= 0.42:
		var u := (elapsed - CHARGE_END) / 0.24
		var spd := 3.6 * sin(clampf(u, 0.0, 1.0) * PI)
		body.velocity.x = direction.x * spd
		body.velocity.z = direction.z * spd
	else:
		var decay := clampf(1.0 - step_time * 13.0, 0.0, 1.0)
		body.velocity.x *= decay
		body.velocity.z *= decay
	body.velocity.y = -6.0
	body.move_and_slide()

	if effects != null and effects.has_method("set_blade_trail"):
		effects.set_blade_trail(elapsed >= TRAIL_START and elapsed <= TRAIL_END, 0.20, 2.80)

	if not wave_fired and elapsed >= RELEASE_TIME:
		wave_fired = true
		CombatSFX.play(self, &"attack_heavy_swing", 1.04, -1.6, 0.02)
		effects.spawn_slender_crescent(body.global_position, direction, 4.0,
			Vector3(1.08, 0.68, 1.05), Vector3(2.25, 1.02, 2.00), 5.4, 0.40, 3.3, 1.02, true, 2)
		if DisplayServer.get_name() != "headless" and body.get_parent() != null:
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.06, 0.09, 0.14), STEEL_TINT, 0.22, 2.4)
		var hit_any := _apply_wave_damage()
		if hit_any:
			CombatSFX.play(self, &"attack_hit_heavy", 1.02, -2.4, 0.02)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.68 if hit_any else 0.34, 0.20, direction * 0.13, 1.05)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-2.6 if hit_any else -1.2, 0.03, 0.18)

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
