extends "res://scripts/combat/active_sword_skill.gd"

const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")

const ACTION := "phantom_blade_dance"
const DURATION := 4.25
const SPLIT_TIME := 0.34
const STRIKE_TIMES := [0.76, 0.96, 1.15, 1.34, 1.53, 1.72, 1.94, 2.16]
const CONVERGE_TIME := 2.40
const FINALE_TIME := 2.88
const FINALE_SLIDE_END := 3.06
const DODGE_CANCEL_TIME := 3.65
const PHANTOM_TINT := Color(0.98, 0.16, 0.20)

@export var default_range := 5.8
@export var lock_range := 16.0
@export var strike_damage := 12.0
@export var finale_damage := 95.0
@export var hex_radius := 6.4
@export var finale_radius := 8.8
@export var cooldown := 0.0

var cast_origin := Vector3.ZERO
var arena_center := Vector3.ZERO
var finale_land_point := Vector3.ZERO
var finale_slide_point := Vector3.ZERO
var saved_collision_layer := 2
var clones_fired := false
var next_strike_idx := 0
var converge_fired := false
var finale_fired := false
var afterimage_timer := 0.0
var impact_hold_remaining := 0.0
var aoe_shape := SphereShape3D.new()
var aoe_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	aoe_query.shape = aoe_shape
	aoe_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(3.18, 3.24, 3.28, 3.18, false, Vector2(CONVERGE_TIME, FINALE_SLIDE_END + 0.04))

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = true
	ensure_input_action()
	var clip := build_clip(owner_combat.skeleton)
	install_skill(owner_combat, clips, clip, ACTION, "azure_dragon", Vector2(0.08, 0.24),
		preload("res://scripts/combat/phantom_blade_dance_effects.gd"))

static func ensure_input_action() -> void:
	if not InputMap.has_action(ACTION):
		InputMap.add_action(ACTION)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_V
		InputMap.action_add_event(ACTION, key)

func resolve_hexagram_center(origin: Vector3, forward: Vector3) -> Dictionary:
	var flat_fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if flat_fwd.length_squared() < 0.01:
		flat_fwd = Vector3.FORWARD
	var desired := origin + flat_fwd * default_range
	var has_target := false
	var world := body.get_world_3d()
	if world != null:
		var scan_shape := SphereShape3D.new()
		scan_shape.radius = lock_range
		var scan_q := PhysicsShapeQueryParameters3D.new()
		scan_q.shape = scan_shape
		scan_q.collision_mask = 4
		scan_q.transform = Transform3D(Basis.IDENTITY, origin + flat_fwd * (lock_range * 0.45))
		var best_score := INF
		for res in world.direct_space_state.intersect_shape(scan_q):
			var col: Object = res.collider
			if not (col is Node3D) or not col.has_method("receive_hit"):
				continue
			var tp := (col as Node3D).global_position
			var to_t := Vector3(tp.x - origin.x, 0.0, tp.z - origin.z)
			var dist := to_t.length()
			if dist < 0.4 or dist > lock_range:
				continue
			var align := to_t.normalized().dot(flat_fwd)
			if align < 0.22:
				continue
			var score := dist * (1.35 - align * 0.5)
			if score < best_score:
				best_score = score
				desired = tp
				has_target = true

		# Wall-safety clamp so the Ranger's finale landing NEVER crosses a solid wall
		var wall_q := PhysicsRayQueryParameters3D.create(
			origin + Vector3.UP * 1.15,
			Vector3(desired.x, origin.y + 1.15, desired.z),
			1
		)
		var wall_hit := world.direct_space_state.intersect_ray(wall_q)
		if not wall_hit.is_empty():
			var hp: Vector3 = wall_hit.position
			var seg := Vector3(hp.x - origin.x, 0.0, hp.z - origin.z)
			var safe_len := maxf(0.8, seg.length() - 1.45)
			desired = origin + seg.normalized() * safe_len

		var floor_q := PhysicsRayQueryParameters3D.create(
			Vector3(desired.x, origin.y + 4.0, desired.z),
			Vector3(desired.x, origin.y - 4.0, desired.z),
			1
		)
		var floor_hit := world.direct_space_state.intersect_ray(floor_q)
		if not floor_hit.is_empty():
			desired.y = floor_hit.position.y + 0.03
		else:
			desired.y = origin.y

	# Compute diagonal pass-through landing point: lands 1.1m before center then slices diagonally PAST
	# the enemy's right flank (+2.3m past & +1.0m right) — strictly wall-clamped so Ranger NEVER clips walls!
	var to_d := Vector3(desired.x - origin.x, 0.0, desired.z - origin.z)
	var fwd_n := to_d.normalized() if to_d.length_squared() > 0.04 else flat_fwd
	var right_n := fwd_n.cross(Vector3.UP).normalized()
	var land := desired
	if has_target and to_d.length() > 1.6:
		land = origin + fwd_n * (to_d.length() - 1.1)
		land.y = desired.y
	var slide := desired + fwd_n * 2.35 + right_n * 0.95
	if world != null:
		var slide_wall := world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(land.x, origin.y + 1.15, land.z),
			Vector3(slide.x, origin.y + 1.15, slide.z),
			1
		))
		if not slide_wall.is_empty():
			var hp: Vector3 = slide_wall.position
			var seg := Vector3(hp.x - land.x, 0.0, hp.z - land.z)
			slide = land + seg.normalized() * maxf(0.4, seg.length() - 1.1)
		var s_floor := world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(slide.x, origin.y + 4.0, slide.z),
			Vector3(slide.x, origin.y - 4.0, slide.z),
			1
		))
		slide.y = s_floor.position.y + 0.03 if not s_floor.is_empty() else desired.y
	else:
		slide.y = desired.y
	return {"center": desired, "land": land, "slide": slide}

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), 1.0, 0.0, 0.0, 0.0, PHANTOM_TINT):
		return false
	cast_origin = body.global_position
	var resolved := resolve_hexagram_center(cast_origin, direction)
	arena_center = resolved["center"]
	finale_land_point = resolved["land"]
	finale_slide_point = resolved["slide"]
	var to_c := Vector3(arena_center.x - cast_origin.x, 0.0, arena_center.z - cast_origin.z)
	if to_c.length_squared() > 0.16:
		direction = to_c.normalized()
		body.visual.rotation.y = atan2(-direction.x, -direction.z)
	saved_collision_layer = body.collision_layer
	clones_fired = false
	next_strike_idx = 0
	converge_fired = false
	finale_fired = false
	afterimage_timer = 0.0
	impact_hold_remaining = 0.0
	body.velocity = Vector3.ZERO
	effects.start_cast(cast_origin, arena_center, direction, body.visual)
	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-4.2, 0.30, 0.35)
	return true

func step(delta: float) -> void:
	var held := minf(impact_hold_remaining, delta)
	impact_hold_remaining -= held
	var step_delta := delta - held
	if step_delta <= 0.0:
		effects.step_effects(elapsed, delta, body.global_position)
		return

	advance_attack(step_delta)

	# Act 1-2 (0.00..2.40s): Ranger stands poised & grounded commanding the 6 Phantom Clones!
	# Act 3   (2.40..2.88s): High +3.3m graceful aerial vault gathering all 6 shadows into his raised blade!
	# Act 4a  (2.88..3.06s): Explosive diagonal pass-through slash-slide past the Guard leaving crimson afterimages!
	# Act 4b  (3.06..4.25s): Grounded ultra-low side-profile Sword-Saint Finish Pose glancing coldly over shoulder!
	if elapsed >= CONVERGE_TIME and elapsed < FINALE_TIME:
		if body.collision_layer != 0:
			body.collision_layer = 0
		var u := clampf(inverse_lerp(CONVERGE_TIME, FINALE_TIME, elapsed), 0.0, 1.0)
		var pos := cast_origin.lerp(finale_land_point, u * u * (3.0 - 2.0 * u))
		pos.y = lerpf(cast_origin.y, finale_land_point.y, u) + sin(u * PI) * 3.35
		body.velocity = Vector3.ZERO
		body.global_position = pos
		body.visual.rotation.y = atan2(-direction.x, -direction.z)
		if DisplayServer.get_name() != "headless":
			afterimage_timer -= step_delta
			if afterimage_timer <= 0.0:
				afterimage_timer = 0.048
				CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
					Color(0.05, 0.01, 0.015), Color(1.0, 0.18, 0.20), 0.30, 3.6)
	elif elapsed >= FINALE_TIME and elapsed < FINALE_SLIDE_END:
		if body.collision_layer != 0:
			body.collision_layer = 0
		var su := clampf(inverse_lerp(FINALE_TIME, FINALE_SLIDE_END, elapsed), 0.0, 1.0)
		var ease_s := 1.0 - pow(1.0 - su, 2.8)
		var sp := finale_land_point.lerp(finale_slide_point, ease_s)
		body.velocity = Vector3.ZERO
		body.global_position = sp
		var slash_vec := Vector3(finale_slide_point.x - finale_land_point.x, 0.0, finale_slide_point.z - finale_land_point.z)
		var face_v := slash_vec.normalized() if slash_vec.length_squared() > 0.04 else direction
		body.visual.rotation.y = atan2(-face_v.x, -face_v.z)
		if DisplayServer.get_name() != "headless":
			afterimage_timer -= step_delta
			if afterimage_timer <= 0.0:
				afterimage_timer = 0.026
				CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
					Color(0.05, 0.01, 0.015), Color(1.0, 0.78, 0.28), 0.36, 4.2)
	else:
		if body.collision_layer != saved_collision_layer:
			body.collision_layer = saved_collision_layer
			body.global_position = finale_slide_point
			body.reset_physics_interpolation()
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		body.velocity.y = -9.8 * step_delta if body.is_on_floor() else body.velocity.y - 18.0 * step_delta
		body.move_and_slide()

	# Act 1 Climax (0.34s): Spawn all 6 Armed 3D Ink-Crimson Phantom Clones bursting to the Hexagram vertices!
	if not clones_fired and elapsed >= SPLIT_TIME:
		clones_fired = true
		effects.spawn_six_phantom_clones()
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.45, 0.16, Vector3.ZERO, 1.0)

	# Act 2 (0.76..2.16s): 8 Blistering Omnidirectional Phantom Cross-Slashes!
	while next_strike_idx < STRIKE_TIMES.size() and elapsed >= STRIKE_TIMES[next_strike_idx]:
		var idx := next_strike_idx
		next_strike_idx += 1
		effects.trigger_phantom_strike(idx)
		apply_hexagram_aoe(hex_radius, strike_damage, 0.65, 0.0, 0.022)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.32, 0.10, Vector3.ZERO, 0.75)

	# Act 3 (2.40s): All 6 Clones streak upward into the high-leaping Ranger!
	if not converge_fired and elapsed >= CONVERGE_TIME:
		converge_fired = true
		effects.trigger_clones_converge(arena_center + Vector3.UP * 3.1)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(8.2, 0.20, 0.28)

	# Act 4 Grand Finale (2.86s): 360-deg Crimson Full-Moon Finisher Cleave + Impact Frame!
	if not finale_fired and elapsed >= FINALE_TIME:
		finale_fired = true
		effects.trigger_crimson_finale()
		var hit_any := apply_hexagram_aoe(finale_radius, finale_damage, 0.85, 7.4, 0.115)
		impact_hold_remaining = 0.115 if hit_any else 0.065
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.75, 0.45, -direction * 0.22 + Vector3(0.0, -0.18, 0.0), 3.0)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-7.2, 0.03, 0.44)

	effects.step_effects(elapsed, step_delta, body.global_position)

	# Dynamic Cinematic Camera Framing:
	# Acts 1-3: Elevated wide -34 deg angle framing the full 6-clone crimson lotus duel!
	# Act 4: Sweeps smoothly to a dramatic +34 deg heroic samurai two-shot showing BOTH our
	#        low-lunge glancing-back Ranger (foreground) AND the shattered arena behind him!
	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("set_cinematic_framing"):
			var cam_blend := smoothstep(0.22, 0.82, elapsed) * (1.0 - smoothstep(3.62, DURATION - 0.06, elapsed))
			var fin_swing := smoothstep(FINALE_TIME - 0.04, FINALE_SLIDE_END + 0.24, elapsed)
			var cam_yaw := lerpf(deg_to_rad(-34.0), deg_to_rad(36.0), fin_swing)
			var cam_dist := lerpf(3.25, 2.55, fin_swing)
			var to_arena := arena_center - body.global_position
			var anchor_shift := Vector3(to_arena.x * 0.55, lerpf(0.35, 0.15, fin_swing), to_arena.z * 0.55)
			body.camera_rig.set_cinematic_framing(cam_yaw, cam_dist, anchor_shift, cam_blend)

	if elapsed >= DURATION:
		body.velocity = Vector3.ZERO
		body.collision_layer = saved_collision_layer
		if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("clear_cinematic_framing"):
			body.camera_rig.clear_cinematic_framing()
		effects.end_cast_effects()
		end_cast(true)

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	impact_hold_remaining = 0.0
	if preserve_momentum:
		body.velocity.y = 0.0
	else:
		body.velocity = Vector3.ZERO
	body.collision_layer = saved_collision_layer
	if not body.is_on_floor():
		body.global_position = Vector3(body.global_position.x, finale_land_point.y, body.global_position.z)
	if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("clear_cinematic_framing"):
		body.camera_rig.clear_cinematic_framing()
	effects.end_cast_effects()
	end_cast(true, fadeout_time)

func apply_hexagram_aoe(radius: float, dmg: float, stag: float, kb: float, hit_freeze: float) -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	aoe_shape.radius = radius
	aoe_query.transform = Transform3D(Basis.IDENTITY, arena_center + Vector3.UP * 1.1)
	var seen := {}
	var hit_any := false
	for res in world.direct_space_state.intersect_shape(aoe_query):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid := target.get_instance_id()
		if seen.has(tid):
			continue
		seen[tid] = true
		var t_node := target as Node3D
		t_node.receive_hit(dmg)
		if t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stag)
		if t_node.has_method("apply_hit_reaction"):
			var out_v := Vector3(t_node.global_position.x - arena_center.x, 0.0, t_node.global_position.z - arena_center.z)
			var push := out_v.normalized() if out_v.length_squared() > 0.04 else direction
			t_node.apply_hit_reaction(push, kb, hit_freeze, PHANTOM_TINT)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, t_node.global_position + Vector3.UP * 1.15)
		hit_any = true
	return hit_any

# ---------------------------------------------------------------------------
# Four-Act Sword-Saint Phantom-Command & 360-Deg Crimson Finale Choreography
# ---------------------------------------------------------------------------
func build_clip(skeleton: Skeleton3D) -> Animation:
	var idle_src := preload("res://assets/animations/Library_Idle.tres") as Animation
	var clip := Animation.new()
	clip.length = DURATION
	clip.loop_mode = Animation.LOOP_NONE
	var frame_count := int(ceil(DURATION * 60.0)) + 1
	for src_track in idle_src.get_track_count():
		var type := idle_src.track_get_type(src_track)
		var path := idle_src.track_get_path(src_track)
		var track := clip.add_track(type)
		clip.track_set_path(track, path)
		var bone := String(path).get_slice(":", 1)
		for frame in range(frame_count):
			var t := minf(float(frame) / 60.0, DURATION)
			var sample_t := fposmod(t, maxf(idle_src.length, 0.001))
			match type:
				Animation.TYPE_POSITION_3D:
					var pos := idle_src.position_track_interpolate(src_track, sample_t)
					if bone == "Hip":
						# Act 1: Low crimson split lunge (-0.13m)
						# Act 4: ULTRA-DEEP heroic side-profile Sword-Saint Finale Lunge (-0.175m) -> effortless rise!
						var split_drop := smoothstep(0.04, 0.24, t) * (1.0 - smoothstep(0.65, 0.95, t))
						var fin_drop := smoothstep(FINALE_TIME - 0.04, FINALE_TIME + 0.08, t) * (1.0 - smoothstep(3.62, 4.02, t))
						pos.y -= (0.13 * split_drop + 0.175 * fin_drop)
					clip.position_track_insert_key(track, t, pos)
				Animation.TYPE_ROTATION_3D:
					clip.rotation_track_insert_key(track, t, idle_src.rotation_track_interpolate(src_track, sample_t))
				Animation.TYPE_SCALE_3D:
					clip.scale_track_insert_key(track, t, idle_src.scale_track_interpolate(src_track, sample_t))
	if skeleton != null:
		apply_phantom_body_and_legs(clip, skeleton)
		apply_phantom_arms(clip, skeleton)
	return clip

func apply_phantom_body_and_legs(clip: Animation, skeleton: Skeleton3D) -> void:
	var spine_weights := {
		"Waist": Vector2(0.32, 0.34),
		"Spine01": Vector2(0.38, 0.36),
		"Spine02": Vector2(0.30, 0.30),
	}
	for bone_name: String in spine_weights:
		var bidx := skeleton.find_bone(bone_name)
		var track := WuxiaDodgeBuilder.find_rot_track(clip, bone_name)
		if bidx < 0 or track < 0:
			continue
		var rest_inv := skeleton.get_bone_global_rest(bidx).basis.inverse()
		var yaw_ax := (rest_inv * Vector3.UP).normalized()
		var pitch_ax := (rest_inv * Vector3.RIGHT).normalized()
		var w: Vector2 = spine_weights[bone_name]
		for k in clip.track_get_key_count(track):
			var t := clip.track_get_key_time(track, k)
			var q: Quaternion = clip.track_get_key_value(track, k)
			var split_w := smoothstep(0.04, 0.26, t) * (1.0 - smoothstep(0.65, 0.95, t))
			var cmd_w := smoothstep(0.70, 1.00, t) * (1.0 - smoothstep(CONVERGE_TIME - 0.12, CONVERGE_TIME + 0.06, t))
			var leap_w := smoothstep(CONVERGE_TIME, CONVERGE_TIME + 0.16, t) * (1.0 - smoothstep(FINALE_TIME - 0.04, FINALE_TIME + 0.04, t))
			var fin_w := smoothstep(FINALE_TIME - 0.04, FINALE_TIME + 0.08, t) * (1.0 - smoothstep(3.62, DURATION, t))
			# Act 3: Dramatic arched sky-cleaver windup (+54 deg yaw, +10 deg heroic chest arch!)
			# Act 4: Razor-sharp wide side-profile finish (-54 deg yaw, sleek -22 deg low lunge lean!)
			var yaw_rad := deg_to_rad(32.0 * split_w + sin(t * 7.5) * 18.0 * cmd_w + 54.0 * leap_w - 54.0 * fin_w) * w.x
			var pitch_rad := deg_to_rad(-22.0 * split_w - 6.0 * cmd_w + 10.0 * leap_w - 22.0 * fin_w) * w.y
			clip.track_set_key_value(track, k, (q * Quaternion(yaw_ax, yaw_rad) * Quaternion(pitch_ax, pitch_rad)).normalized())

	# Cold Sword-Saint Head & Neck Glance Back Over Shoulder during Act 4 Finale!
	for head_spec in [["Neck", 0.42], ["Head", 0.58]]:
		var bname: String = head_spec[0]
		var weight: float = head_spec[1]
		var bidx := skeleton.find_bone(bname)
		var track := WuxiaDodgeBuilder.find_rot_track(clip, bname)
		if bidx < 0 or track < 0:
			continue
		var rest_inv := skeleton.get_bone_global_rest(bidx).basis.inverse()
		var yaw_ax := (rest_inv * Vector3.UP).normalized()
		var pitch_ax := (rest_inv * Vector3.RIGHT).normalized()
		for k in clip.track_get_key_count(track):
			var t := clip.track_get_key_time(track, k)
			var q: Quaternion = clip.track_get_key_value(track, k)
			var fin_w := smoothstep(FINALE_TIME, FINALE_TIME + 0.18, t) * (1.0 - smoothstep(3.62, DURATION, t))
			# Turns head coldly +52 deg back over shoulder looking at the vanquished Guard behind him!
			var h_yaw := deg_to_rad(52.0 * fin_w) * weight
			var h_pitch := deg_to_rad(14.0 * fin_w) * weight
			clip.track_set_key_value(track, k, (q * Quaternion(yaw_ax, h_yaw) * Quaternion(pitch_ax, h_pitch)).normalized())

	# Grounded Martial-Arts Legs (+deg = thigh forward -Z, -deg = knee bends back +Z!)
	# Act 4 (Finale): Deep wide heroic bow-lunge (R front +44/-46 vertical shin planted flat, L back -30/-6 braced taut!)
	for leg_spec in [
		# [bone, split, leap, finale]
		["L_Thigh", 40.0, 52.0, -30.0],
		["L_Calf", -42.0, -82.0, -6.0],
		["R_Thigh", -26.0, -28.0, 44.0],
		["R_Calf", -8.0, -34.0, -46.0],
	]:
		var bname: String = leg_spec[0]
		var bidx := skeleton.find_bone(bname)
		var track := WuxiaDodgeBuilder.find_rot_track(clip, bname)
		if bidx < 0 or track < 0:
			continue
		var pitch_ax := (skeleton.get_bone_global_rest(bidx).basis.inverse() * Vector3.RIGHT).normalized()
		for k in clip.track_get_key_count(track):
			var t := clip.track_get_key_time(track, k)
			var split_w := smoothstep(0.04, 0.26, t) * (1.0 - smoothstep(0.65, 0.95, t))
			var leap_w := smoothstep(CONVERGE_TIME, CONVERGE_TIME + 0.16, t) * (1.0 - smoothstep(FINALE_TIME - 0.04, FINALE_TIME + 0.04, t))
			var fin_w := smoothstep(FINALE_TIME - 0.04, FINALE_TIME + 0.08, t) * (1.0 - smoothstep(3.62, DURATION, t))
			var deg: float = leg_spec[1] * split_w + leg_spec[2] * leap_w + leg_spec[3] * fin_w
			var q: Quaternion = clip.track_get_key_value(track, k)
			clip.track_set_key_value(track, k, (q * Quaternion(pitch_ax, deg_to_rad(deg))).normalized())

func apply_phantom_arms(clip: Animation, skeleton: Skeleton3D) -> void:
	var track_map := {}
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			track_map[String(clip.track_get_path(t)).get_slice(":", 1)] = t
	var arm_bones := ["R_Clavicle", "R_Upperarm", "R_Forearm", "R_Hand", "L_Clavicle", "L_Upperarm", "L_Forearm"]
	for b in arm_bones:
		if not track_map.has(b) or skeleton.find_bone(b) < 0:
			return
	var ref_track: int = track_map["R_Upperarm"]
	var key_count := clip.track_get_key_count(ref_track)
	var times: Array[float] = []
	for k in key_count:
		times.append(clip.track_get_key_time(ref_track, k))

	# 0.00..0.60 : Dynamic forward-lunging crimson blade-draw stance (also baked into all 6 3D Clones at t=0.34s!)
	# 0.60..2.42 : Rhythmic sword-saint conducting arcs guiding the 6 phantoms!
	# 2.40..2.84 : High airborne overhead sky-cleaver windup gathering all 6 shadows!
	# 2.84..3.66 : ULTRA-LOW WIDE SIDE-PROFILE DIAGONAL SWEEP HOLD — right sword swept ALL THE WAY back-low-right,
	#              left arm swept high-back-left in a sharp wuxia sword-seal while glancing coldly back over shoulder!
	# 3.66..3.94 : Effortless crimson blade-flick (振刃收剑) -> 4.25: Idle!
	var r_clav_keys := [
		[0.00, Vector3(0.96, 0.14, 0.0)],
		[0.34, Vector3(0.92, 0.08, 0.36)],
		[1.10, Vector3(0.88, 0.14, -0.44)],
		[1.75, Vector3(0.92, 0.12, 0.38)],
		[2.64, Vector3(0.74, 0.56, -0.36)],
		[2.94, Vector3(0.90, -0.06, 0.42)],
		[3.64, Vector3(0.90, -0.06, 0.42)],
		[3.88, Vector3(0.96, 0.06, 0.24)],
		[DURATION, Vector3(0.98, 0.16, 0.02)],
	]
	var r_upper_keys := [
		[0.00, Vector3(0.28, -0.70, -0.65)],
		[0.34, Vector3(0.84, -0.18, 0.50)],
		[1.10, Vector3(-0.18, -0.10, -0.97)],
		[1.75, Vector3(0.84, -0.12, 0.52)],
		[2.64, Vector3(0.32, 0.88, 0.34)],
		[2.88, Vector3(0.45, 0.0, -0.89)],
		[2.98, Vector3(0.86, -0.26, 0.44)],
		[3.64, Vector3(0.84, -0.28, 0.46)],
		[3.88, Vector3(0.68, -0.66, 0.30)],
		[DURATION, Vector3(0.45, -0.76, -0.46)],
	]
	var r_fore_keys := [
		[0.00, Vector3(-0.12, -0.40, -0.90)],
		[0.34, Vector3(0.76, -0.22, 0.61)],
		[1.10, Vector3(-0.52, -0.06, -0.85)],
		[1.75, Vector3(0.76, -0.14, 0.63)],
		[2.64, Vector3(-0.22, 0.86, 0.46)],
		[2.88, Vector3(0.10, 0.0, -0.99)],
		[2.98, Vector3(0.74, -0.24, 0.62)],
		[3.64, Vector3(0.72, -0.26, 0.64)],
		[3.88, Vector3(0.52, -0.76, 0.38)],
		[DURATION, Vector3(0.18, -0.42, -0.88)],
	]
	var blade_keys := [
		[0.00, Vector3(-0.45, 0.06, -0.88)],
		[0.34, Vector3(0.62, -0.18, 0.76)],
		[1.10, Vector3(-0.35, 0.04, -0.93)],
		[1.75, Vector3(0.66, -0.14, 0.74)],
		[2.64, Vector3(-0.32, 0.46, 0.82)],
		[2.88, Vector3(0.12, 0.02, -0.99)],
		[2.98, Vector3(0.64, -0.22, 0.74)],
		[3.64, Vector3(0.62, -0.24, 0.75)],
		[3.88, Vector3(0.74, -0.58, -0.32)],
		[DURATION, Vector3(0.18, 0.02, -0.98)],
	]
	var l_clav_keys := [
		[0.00, Vector3(-0.96, 0.14, 0.0)],
		[0.34, Vector3(-0.88, 0.16, -0.44)],
		[1.40, Vector3(-0.90, 0.16, -0.40)],
		[2.64, Vector3(-0.86, 0.24, -0.44)],
		[2.98, Vector3(-0.88, 0.30, 0.36)],
		[3.64, Vector3(-0.88, 0.28, 0.38)],
		[DURATION, Vector3(-0.98, 0.16, 0.02)],
	]
	var l_upper_keys := [
		[0.00, Vector3(-0.32, -0.82, -0.46)],
		[0.34, Vector3(-0.38, 0.04, -0.92)],
		[1.40, Vector3(-0.34, 0.08, -0.93)],
		[2.64, Vector3(-0.42, 0.22, -0.88)],
		[2.98, Vector3(-0.82, 0.26, 0.50)],
		[3.64, Vector3(-0.80, 0.24, 0.54)],
		[DURATION, Vector3(-0.36, -0.86, -0.35)],
	]
	var l_fore_keys := [
		[0.00, Vector3(-0.18, -0.72, -0.66)],
		[0.34, Vector3(0.18, 0.12, -0.97)],
		[1.40, Vector3(0.14, 0.14, -0.98)],
		[2.64, Vector3(0.12, 0.28, -0.95)],
		[2.98, Vector3(-0.76, 0.32, 0.56)],
		[3.64, Vector3(-0.74, 0.30, 0.58)],
		[DURATION, Vector3(-0.22, -0.70, -0.68)],
	]

	var solved := {}
	for b in arm_bones:
		solved[b] = []
	for k in key_count:
		var t := times[k]
		var blend := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(3.48, DURATION, t))
		var spine_g := WuxiaDodgeBuilder.eval_bone_global_basis(clip, track_map, skeleton, "Spine02", t)

		var r_clav_l := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Clavicle"], t, spine_g,
			WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(r_clav_keys, t), Vector3.UP, false), blend)
		var r_clav_g := spine_g * Basis(r_clav_l)
		var r_up_l := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Upperarm"], t, r_clav_g,
			WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(r_upper_keys, t), Vector3.UP, false), blend)
		var r_up_g := r_clav_g * Basis(r_up_l)
		var r_fore_l := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Forearm"], t, r_up_g,
			WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(r_fore_keys, t), Vector3.UP, false), blend)
		var r_fore_g := r_up_g * Basis(r_fore_l)
		var r_hand_l := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Hand"], t, r_fore_g,
			WuxiaDodgeBuilder.make_rhand_basis(WuxiaDodgeBuilder.sample_dir_keys(blade_keys, t), Vector3.UP), blend)

		var l_clav_l := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["L_Clavicle"], t, spine_g,
			WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(l_clav_keys, t), Vector3.UP, true), blend)
		var l_clav_g := spine_g * Basis(l_clav_l)
		var l_up_l := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["L_Upperarm"], t, l_clav_g,
			WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(l_upper_keys, t), Vector3.UP, true), blend)
		var l_up_g := l_clav_g * Basis(l_up_l)
		var l_fore_l := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["L_Forearm"], t, l_up_g,
			WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(l_fore_keys, t), Vector3.UP, true), blend)

		solved["R_Clavicle"].append(r_clav_l)
		solved["R_Upperarm"].append(r_up_l)
		solved["R_Forearm"].append(r_fore_l)
		solved["R_Hand"].append(r_hand_l)
		solved["L_Clavicle"].append(l_clav_l)
		solved["L_Upperarm"].append(l_up_l)
		solved["L_Forearm"].append(l_fore_l)

	for b in arm_bones:
		var track: int = track_map[b]
		for k in range(clip.track_get_key_count(track) - 1, -1, -1):
			clip.track_remove_key(track, k)
		var prev_q: Quaternion = solved[b][0]
		for k in key_count:
			var q: Quaternion = solved[b][k]
			if k > 0 and prev_q.dot(q) < 0.0:
				q = -q
			clip.rotation_track_insert_key(track, times[k], q)
			prev_q = q
