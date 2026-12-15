extends "res://scripts/combat/active_sword_skill.gd"

const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")

const ACTION := "frost_sword_rain"
const DURATION := 4.40
const DOMAIN_RADIUS := 6.6
const DEFAULT_FORWARD_OFFSET := 4.8
const BACK_VAULT_DIST := 3.5
const HOVER_HEIGHT := 2.95
const ASCENT_END := 0.46
const DESCENT_START := 3.62
const LAND_TIME := 3.96
const DODGE_CANCEL_TIME := 4.04
# Accelerating crescendo rain ticks: slow deliberate start (0.24s) -> torrential blizzard frenzy!
const RAIN_TICK_TIMES := [0.80, 1.04, 1.24, 1.44, 1.62, 1.78, 1.94, 2.10]
const GREATSWORD_SLAM_TIME := 2.80
const DETONATE_TIME := 3.45
const FROST_TINT := Color(0.32, 0.86, 1.0)

@export var rain_tick_damage := 8.0
@export var slam_damage := 35.0
@export var detonate_damage := 55.0
@export var rain_stagger := 0.16
@export var slam_stagger := 0.36
@export var detonate_stagger := 0.55
@export var detonate_knockback := 5.6
@export var cooldown := 0.0

var domain_center := Vector3.ZERO
var launch_origin := Vector3.ZERO
var next_rain_tick := 0
var slam_triggered := false
var detonate_triggered := false
var landing_ring_fired := false
var vault_ghost_timer := 0.0
var impact_hold_remaining := 0.0
var aoe_shape := CylinderShape3D.new()
var aoe_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	aoe_shape.radius = DOMAIN_RADIUS
	aoe_shape.height = 6.0
	aoe_query.shape = aoe_shape
	aoe_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(3.96, 4.00, 4.02, 4.00, false, Vector2(0.0, LAND_TIME))

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = true
	ensure_input_action()
	var clip := build_clip(owner_combat.skeleton)
	install_skill(owner_combat, clips, clip, ACTION, "energy_thrust", Vector2(0.08, 0.22),
		preload("res://scripts/combat/frost_sword_rain_effects.gd"))

static func ensure_input_action() -> void:
	if not InputMap.has_action(ACTION):
		InputMap.add_action(ACTION)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_F
		InputMap.action_add_event(ACTION, key)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), 1.0, 0.0, 0.0, 0.0, FROST_TINT):
		return false
	launch_origin = body.global_position
	domain_center = choose_domain_center()
	next_rain_tick = 0
	slam_triggered = false
	detonate_triggered = false
	landing_ring_fired = false
	vault_ghost_timer = 0.04
	impact_hold_remaining = 0.0
	effects.start_domain(domain_center, launch_origin)
	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(8.2, 0.40, 3.25)
	return true

func choose_domain_center() -> Vector3:
	var fallback := body.global_position + direction * DEFAULT_FORWARD_OFFSET
	var world := body.get_world_3d()
	if world == null:
		return fallback
	var search_shape := SphereShape3D.new()
	search_shape.radius = 9.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = search_shape
	q.collision_mask = 4
	q.transform = Transform3D(Basis.IDENTITY, body.global_position + direction * 4.5 + Vector3.UP * 1.0)
	var best_pos := fallback
	var best_dist := INF
	for res in world.direct_space_state.intersect_shape(q):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var to_t: Vector3 = (target as Node3D).global_position - body.global_position
		to_t.y = 0.0
		var d := to_t.length()
		if d < 0.8 or d > 9.5:
			continue
		if to_t.normalized().dot(direction) > 0.30 and d < best_dist:
			best_dist = d
			best_pos = Vector3((target as Node3D).global_position.x, body.global_position.y, (target as Node3D).global_position.z)
	return best_pos

func back_vault_progress(t: float) -> float:
	var u := clampf(t / ASCENT_END, 0.0, 1.0)
	return 1.0 - pow(1.0 - u, 2.4)

func hover_height_at(t: float) -> float:
	if t < ASCENT_END:
		var u := clampf(t / ASCENT_END, 0.0, 1.0)
		return HOVER_HEIGHT * sin(u * PI * 0.5)
	if t < DESCENT_START:
		var bob := sin((t - ASCENT_END) * 3.6) * 0.11
		return HOVER_HEIGHT + bob
	if t < LAND_TIME:
		var u := clampf((t - DESCENT_START) / (LAND_TIME - DESCENT_START), 0.0, 1.0)
		var ease_down := 1.0 - u * u * (3.0 - 2.0 * u)
		return HOVER_HEIGHT * ease_down
	return 0.0

func step(delta: float) -> void:
	# Brief crisp impact hitstop freeze on colossal slam & final explosion (amplifies impact weight!)
	var held := minf(impact_hold_remaining, delta)
	impact_hold_remaining -= held
	var step_delta := delta - held
	if step_delta <= 0.0:
		return

	var prev_t := elapsed
	advance_attack(step_delta)

	# 1. Airborne Backward Vault -> Mid-Air Hover -> Featherlight Landing
	var d_back := (back_vault_progress(elapsed) - back_vault_progress(prev_t)) * BACK_VAULT_DIST
	var target_y := launch_origin.y + hover_height_at(elapsed)
	if elapsed < LAND_TIME:
		body.velocity.x = (-direction.x * d_back) / maxf(step_delta, 0.0001)
		body.velocity.z = (-direction.z * d_back) / maxf(step_delta, 0.0001)
		body.velocity.y = (target_y - body.global_position.y) / maxf(step_delta, 0.0001)
		body.move_and_slide()
		# Spawn trailing glacial Qinggong afterimages during the dramatic backward vault ascent!
		if DisplayServer.get_name() != "headless" and elapsed < ASCENT_END:
			vault_ghost_timer -= step_delta
			if vault_ghost_timer <= 0.0:
				vault_ghost_timer = 0.075
				CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
					Color(0.20, 0.62, 0.96), Color(0.86, 0.98, 1.0), 0.36, 3.8)
	else:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		body.velocity.y = -6.0
		body.move_and_slide()
		if not landing_ring_fired:
			landing_ring_fired = true
			if DisplayServer.get_name() != "headless":
				effects.spawn_frost_ring(body.global_position + Vector3(0.0, 0.09, 0.0), 3.2, 0.35, 1.9)

	effects.step_domain(elapsed, step_delta, body.global_position)

	# 2. 8 Accelerating Crescendo Frost Sword Rain Hits (escalating camera pulse!)
	while next_rain_tick < RAIN_TICK_TIMES.size() and elapsed >= RAIN_TICK_TIMES[next_rain_tick]:
		var wave_idx := next_rain_tick
		next_rain_tick += 1
		var shake_amp := lerpf(0.10, 0.26, float(wave_idx) / float(RAIN_TICK_TIMES.size() - 1))
		apply_domain_damage(rain_tick_damage, rain_stagger, 0.35, 0.018, shake_amp, 0.0)

	# 3. Climax Beat 1 (2.80s): 14.5m Colossal Celestial Frost Greatsword Slams into Bedrock!
	if not slam_triggered and elapsed >= GREATSWORD_SLAM_TIME:
		slam_triggered = true
		var hit_any := apply_domain_damage(slam_damage, slam_stagger, 2.4, 0.090, 0.0, 0.0)
		impact_hold_remaining = 0.075 if hit_any else 0.045
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.45, 0.36, Vector3(0.0, -0.34, 0.0), 2.6)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-5.8, 0.035, 0.34)

	# 4. Climax Beat 2 (3.45s): ALL 68 Embedded Swords + 14.5m Greatsword DETONATE in a Massive Ice Explosion!
	if not detonate_triggered and elapsed >= DETONATE_TIME:
		detonate_triggered = true
		var hit_any := apply_domain_damage(detonate_damage, detonate_stagger, detonate_knockback, 0.11, 0.0, 0.0)
		if hit_any:
			impact_hold_remaining = 0.095
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.32, 0.36, direction * 0.20 + Vector3(0.0, -0.14, 0.0), 1.8)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-4.8, 0.035, 0.36)

	if elapsed >= DURATION:
		body.velocity = Vector3.ZERO
		effects.end_domain()
		end_cast(true)

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	impact_hold_remaining = 0.0
	if preserve_momentum:
		body.velocity.y = 0.0
	else:
		body.velocity = Vector3.ZERO
	effects.end_domain()
	end_cast(true, fadeout_time)

func apply_domain_damage(amount: float, stag: float, kb: float, hitstop: float,
		rain_shake: float, _unused: float) -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	aoe_shape.radius = DOMAIN_RADIUS
	aoe_query.transform = Transform3D(Basis.IDENTITY, domain_center + Vector3.UP * 2.5)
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
		var flat_delta := Vector3(t_node.global_position.x - domain_center.x, 0.0, t_node.global_position.z - domain_center.z)
		if flat_delta.length() > DOMAIN_RADIUS + 0.55:
			continue
		t_node.receive_hit(amount)
		if stag > 0.0 and t_node.has_method("apply_stagger"):
			t_node.apply_stagger(stag)
		if t_node.has_method("apply_hit_reaction"):
			var push_dir := flat_delta.normalized() if flat_delta.length_squared() > 0.01 else direction
			t_node.apply_hit_reaction(push_dir, kb, hitstop, FROST_TINT)
		var hit_point := t_node.global_position + Vector3.UP * 1.15
		effects.impact(hit_point, direction, Vector3.DOWN)
		report_skill_hit(t_node, amount)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, hit_point)
		hit_any = true
	if hit_any and rain_shake > 0.0 and DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(rain_shake, 0.09, Vector3(0.0, -0.04, 0.0), rain_shake * 0.75)
	return hit_any

# Serene Xianxia "Immortal Standing in Mid-Air" (仙人凌空而立) cast animation:
# Graceful upright levitation, right hand calmly raising the sword skyward throughout the entire cast,
# left hand held steadily in a chest sword-finger seal, then softly descending back to standing idle.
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
		for frame in range(frame_count):
			var t := minf(float(frame) / 60.0, DURATION)
			var sample_t := fposmod(t, maxf(idle_src.length, 0.001))
			match type:
				Animation.TYPE_POSITION_3D:
					clip.position_track_insert_key(track, t, idle_src.position_track_interpolate(src_track, sample_t))
				Animation.TYPE_ROTATION_3D:
					clip.rotation_track_insert_key(track, t, idle_src.rotation_track_interpolate(src_track, sample_t))
				Animation.TYPE_SCALE_3D:
					clip.scale_track_insert_key(track, t, idle_src.scale_track_interpolate(src_track, sample_t))

	if skeleton != null:
		apply_airborne_legs_and_torso(clip, skeleton)
		apply_cast_arms(clip, skeleton)
		apply_left_sword_mudra(clip, skeleton)
	return clip

static func make_leg_basis(aim_y: Vector3, fwd_hint: Vector3) -> Basis:
	var y := aim_y.normalized()
	var z := fwd_hint.slide(y)
	if z.length_squared() < 0.001:
		z = Vector3.FORWARD.slide(y)
	z = z.normalized()
	var x := y.cross(z).normalized()
	z = x.cross(y).normalized()
	return Basis(x, y, z)

static func make_foot_basis(toe_y: Vector3, right_hint: Vector3) -> Basis:
	var y := toe_y.normalized()
	var x := right_hint.slide(y)
	if x.length_squared() < 0.001:
		x = Vector3.RIGHT.slide(y)
	x = x.normalized()
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	return Basis(x, y, z)

static func make_lhand_basis(finger_y: Vector3, thumb_z: Vector3) -> Basis:
	var y := finger_y.normalized()
	var z := thumb_z.slide(y)
	if z.length_squared() < 0.001:
		z = Vector3.BACK.slide(y)
	z = z.normalized()
	var x := y.cross(z).normalized()
	z = x.cross(y).normalized()
	return Basis(x, y, z)

func apply_airborne_legs_and_torso(clip: Animation, skeleton: Skeleton3D) -> void:
	# Serene, upright spine with subtle noble chest lift — calm eye of the storm.
	var spine_weights := {
		"Waist": Vector2(0.32, 0.34),
		"Spine01": Vector2(0.38, 0.36),
		"Spine02": Vector2(0.30, 0.30),
	}
	for bone_name: String in spine_weights:
		var bone_idx := skeleton.find_bone(bone_name)
		if bone_idx < 0:
			continue
		var track := WuxiaDodgeBuilder.find_rot_track(clip, bone_name)
		if track < 0:
			continue
		var rest_inv := skeleton.get_bone_global_rest(bone_idx).basis.inverse()
		var yaw_axis := (rest_inv * Vector3.UP).normalized()
		var pitch_axis := (rest_inv * Vector3.RIGHT).normalized()
		var w: Vector2 = spine_weights[bone_name]
		for k in clip.track_get_key_count(track):
			var t := clip.track_get_key_time(track, k)
			var q: Quaternion = clip.track_get_key_value(track, k)
			var poise := smoothstep(0.08, 0.40, t) * (1.0 - smoothstep(DESCENT_START, LAND_TIME, t))
			var breathe := 1.0 + 0.12 * sin(t * 2.6)
			var pitch_deg := 5.5 * poise * breathe
			var yaw_deg := -8.0 * poise
			var delta_q := Quaternion(yaw_axis, deg_to_rad(yaw_deg) * w.x) * Quaternion(pitch_axis, deg_to_rad(pitch_deg) * w.y)
			clip.track_set_key_value(track, k, (q * delta_q).normalized())

	# Model-space FK for reference-matched Xianxia airborne legs:
	# - Both thighs drawn gracefully close together (合拢).
	# - Left leg long and nearly straight, toes gracefully pointed downward.
	# - Right knee subtly bent higher right alongside left leg, toes pointed downward.
	var track_map := {}
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			track_map[String(clip.track_get_path(t)).get_slice(":", 1)] = t
	var leg_bones := ["L_Thigh", "L_Calf", "L_Foot", "R_Thigh", "R_Calf", "R_Foot"]
	for b in leg_bones:
		if not track_map.has(b) or skeleton.find_bone(b) < 0:
			return
	var ref_track: int = track_map["R_Thigh"]
	var key_count := clip.track_get_key_count(ref_track)
	var times: Array[float] = []
	for k in key_count:
		times.append(clip.track_get_key_time(ref_track, k))

	var l_thigh_t := make_leg_basis(Vector3(0.06, -0.996, -0.05), Vector3.FORWARD)
	var l_calf_t := make_leg_basis(Vector3(0.02, -0.985, 0.17), Vector3.FORWARD)
	var l_foot_t := make_foot_basis(Vector3(0.02, -0.82, -0.57), Vector3.RIGHT)

	var r_thigh_t := make_leg_basis(Vector3(-0.04, -0.89, -0.45), Vector3.FORWARD)
	var r_calf_t := make_leg_basis(Vector3(-0.02, -0.91, 0.41), Vector3.FORWARD)
	var r_foot_t := make_foot_basis(Vector3(-0.02, -0.86, -0.51), Vector3.RIGHT)

	var solved := {}
	for b in leg_bones:
		solved[b] = []
	for k in key_count:
		var t := times[k]
		var air := smoothstep(0.05, 0.36, t) * (1.0 - smoothstep(DESCENT_START, LAND_TIME, t))
		var pelvis_g := WuxiaDodgeBuilder.eval_bone_global_basis(clip, track_map, skeleton, "Pelvis", t)

		var lt_loc := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["L_Thigh"], t, pelvis_g, l_thigh_t, air)
		var lt_g := pelvis_g * Basis(lt_loc)
		var lc_loc := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["L_Calf"], t, lt_g, l_calf_t, air)
		var lc_g := lt_g * Basis(lc_loc)
		var lf_loc := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["L_Foot"], t, lc_g, l_foot_t, air)

		var rt_loc := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Thigh"], t, pelvis_g, r_thigh_t, air)
		var rt_g := pelvis_g * Basis(rt_loc)
		var rc_loc := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Calf"], t, rt_g, r_calf_t, air)
		var rc_g := rt_g * Basis(rc_loc)
		var rf_loc := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Foot"], t, rc_g, r_foot_t, air)

		solved["L_Thigh"].append(lt_loc)
		solved["L_Calf"].append(lc_loc)
		solved["L_Foot"].append(lf_loc)
		solved["R_Thigh"].append(rt_loc)
		solved["R_Calf"].append(rc_loc)
		solved["R_Foot"].append(rf_loc)

	for b in leg_bones:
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

func apply_cast_arms(clip: Animation, skeleton: Skeleton3D) -> void:
	var track_map := {}
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			track_map[String(clip.track_get_path(t)).get_slice(":", 1)] = t
	var arm_bones := ["R_Clavicle", "R_Upperarm", "R_Forearm", "R_Hand", "L_Clavicle", "L_Upperarm", "L_Forearm", "L_Hand"]
	for b in arm_bones:
		if not track_map.has(b) or skeleton.find_bone(b) < 0:
			return
	var ref_track: int = track_map["R_Upperarm"]
	var key_count := clip.track_get_key_count(ref_track)
	var times: Array[float] = []
	for k in key_count:
		times.append(clip.track_get_key_time(ref_track, k))

	# Throughout the entire airborne cast (0.38s -> 3.64s):
	# - Right arm holds the glowing straight sword raised regally skyward, with a crisp downward command dip at 2.66s when slamming the giant sword!
	# - Left arm & upright L_Hand hold a crisp Daoist sword-finger mudra (剑诀结印) right in front of the chest!
	var r_clav_keys := [
		[0.00, Vector3(0.96, 0.14, 0.04)],
		[0.38, Vector3(0.84, 0.48, -0.24)],
		[2.48, Vector3(0.82, 0.54, -0.22)],
		[2.80, Vector3(0.86, 0.44, -0.28)],
		[3.64, Vector3(0.84, 0.48, -0.24)],
		[4.04, Vector3(0.95, 0.16, 0.06)],
		[DURATION, Vector3(0.96, 0.14, 0.04)],
	]
	var r_upper_keys := [
		[0.00, Vector3(0.28, -0.94, 0.18)],
		[0.38, Vector3(0.28, 0.92, -0.27)],
		[2.48, Vector3(0.24, 0.95, -0.22)],
		[2.80, Vector3(0.32, 0.84, -0.44)],
		[3.64, Vector3(0.28, 0.92, -0.27)],
		[4.04, Vector3(0.32, -0.82, 0.28)],
		[DURATION, Vector3(0.28, -0.94, 0.18)],
	]
	var r_fore_keys := [
		[0.00, Vector3(0.22, -0.86, 0.46)],
		[0.38, Vector3(0.08, 0.99, -0.10)],
		[2.48, Vector3(0.05, 0.99, -0.06)],
		[2.80, Vector3(0.10, 0.92, -0.36)],
		[3.64, Vector3(0.08, 0.99, -0.10)],
		[4.04, Vector3(0.24, -0.80, 0.48)],
		[DURATION, Vector3(0.22, -0.86, 0.46)],
	]
	var r_blade_keys := [
		[0.00, Vector3(0.24, -0.46, -0.85)],
		[0.38, Vector3(0.03, 0.99, -0.08)],
		[2.48, Vector3(0.02, 0.99, -0.04)],
		[2.80, Vector3(0.04, 0.94, -0.34)],
		[3.64, Vector3(0.03, 0.99, -0.08)],
		[4.04, Vector3(0.24, -0.46, -0.85)],
		[DURATION, Vector3(0.24, -0.46, -0.85)],
	]
	var l_clav_keys := [
		[0.00, Vector3(-0.96, 0.12, 0.0)],
		[0.38, Vector3(-0.92, 0.14, -0.36)],
		[3.64, Vector3(-0.92, 0.14, -0.34)],
		[DURATION, Vector3(-0.96, 0.12, 0.0)],
	]
	var l_upper_keys := [
		[0.00, Vector3(-0.26, -0.94, 0.16)],
		[0.38, Vector3(-0.26, -0.78, -0.57)],
		[2.10, Vector3(-0.25, -0.77, -0.58)],
		[3.64, Vector3(-0.26, -0.78, -0.57)],
		[DURATION, Vector3(-0.26, -0.94, 0.16)],
	]
	var l_fore_keys := [
		[0.00, Vector3(-0.14, -0.86, -0.48)],
		[0.38, Vector3(0.80, 0.44, -0.40)],   # Brings left hand cleanly in front of sternum center
		[2.10, Vector3(0.79, 0.46, -0.40)],
		[3.64, Vector3(0.80, 0.44, -0.40)],
		[DURATION, Vector3(-0.14, -0.86, -0.48)],
	]
	var l_hand_finger_keys := [
		[0.00, Vector3(-0.14, -0.86, -0.48)],
		[0.38, Vector3(0.14, 0.96, -0.22)],   # Upright sword-fingers pointing skyward right at chest!
		[2.10, Vector3(0.12, 0.97, -0.20)],
		[3.64, Vector3(0.14, 0.96, -0.22)],
		[DURATION, Vector3(-0.14, -0.86, -0.48)],
	]

	var solved := {}
	for b in arm_bones:
		solved[b] = []
	for k in key_count:
		var t := times[k]
		var blend := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(DURATION - 0.30, DURATION, t))
		var spine_global := WuxiaDodgeBuilder.eval_bone_global_basis(clip, track_map, skeleton, "Spine02", t)

		var r_clav_t := WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(r_clav_keys, t), Vector3.UP, false)
		var r_clav_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Clavicle"], t, spine_global, r_clav_t, blend)
		var r_clav_g := spine_global * Basis(r_clav_local)

		var r_up_t := WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(r_upper_keys, t), Vector3.UP, false)
		var r_up_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Upperarm"], t, r_clav_g, r_up_t, blend)
		var r_up_g := r_clav_g * Basis(r_up_local)

		var r_fore_t := WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(r_fore_keys, t), Vector3.UP, false)
		var r_fore_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Forearm"], t, r_up_g, r_fore_t, blend)
		var r_fore_g := r_up_g * Basis(r_fore_local)

		var r_hand_t := WuxiaDodgeBuilder.make_rhand_basis(WuxiaDodgeBuilder.sample_dir_keys(r_blade_keys, t), Vector3.RIGHT)
		var r_hand_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Hand"], t, r_fore_g, r_hand_t, blend)

		var l_clav_t := WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(l_clav_keys, t), Vector3.UP, true)
		var l_clav_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["L_Clavicle"], t, spine_global, l_clav_t, blend)
		var l_clav_g := spine_global * Basis(l_clav_local)

		var l_up_t := WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(l_upper_keys, t), Vector3.UP, true)
		var l_up_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["L_Upperarm"], t, l_clav_g, l_up_t, blend)
		var l_up_g := l_clav_g * Basis(l_up_local)

		var l_fore_t := WuxiaDodgeBuilder.make_arm_basis(WuxiaDodgeBuilder.sample_dir_keys(l_fore_keys, t), Vector3.UP, true)
		var l_fore_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["L_Forearm"], t, l_up_g, l_fore_t, blend)
		var l_fore_g := l_up_g * Basis(l_fore_local)

		var l_hand_t := make_lhand_basis(WuxiaDodgeBuilder.sample_dir_keys(l_hand_finger_keys, t), Vector3(0.35, 0.15, 0.92))
		var l_hand_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["L_Hand"], t, l_fore_g, l_hand_t, blend)

		solved["R_Clavicle"].append(r_clav_local)
		solved["R_Upperarm"].append(r_up_local)
		solved["R_Forearm"].append(r_fore_local)
		solved["R_Hand"].append(r_hand_local)
		solved["L_Clavicle"].append(l_clav_local)
		solved["L_Upperarm"].append(l_up_local)
		solved["L_Forearm"].append(l_fore_local)
		solved["L_Hand"].append(l_hand_local)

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

# Daoist Sword-Finger Mudra (剑诀结印) on the left hand:
# Index & Middle extended straight upward together; Ring & Little curled tightly into palm; Thumb folded over ring/little!
func apply_left_sword_mudra(clip: Animation, skeleton: Skeleton3D) -> void:
	var hand_idx := skeleton.find_bone("L_Hand")
	if hand_idx < 0:
		return
	var hand_rest := skeleton.get_bone_global_rest(hand_idx).basis
	var mudra_rots := {}
	for finger in ["Index", "Middle", "Ring", "Little", "Thumb"]:
		for segment in range(3):
			var digit := "L_%s%02d" % [finger, segment + 1]
			var bone := skeleton.find_bone(digit)
			if bone < 0:
				continue
			var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
			var hand_to_digit := skeleton.get_bone_global_rest(bone).basis.inverse() * hand_rest
			var curl := [0.0, 0.0, 0.0]
			var axis := Vector3.FORWARD
			if finger == "Index" or finger == "Middle":
				# Twin sword fingers held straight & crisp skyward
				curl = [-4.0, -2.0, 0.0]
			elif finger == "Ring" or finger == "Little":
				# Curled tightly inward into the palm
				curl = [78.0, 96.0, 72.0]
			elif finger == "Thumb":
				# Folded across palm pressing onto curled ring/little fingers
				curl = [52.0, 42.0, 34.0]
				axis = Vector3(0.65, 0.0, 0.75).normalized()
			mudra_rots[digit] = (rest * Quaternion((hand_to_digit * axis).normalized(), deg_to_rad(curl[segment]))).normalized()

	for track in range(clip.get_track_count()):
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var digit := String(clip.track_get_path(track)).get_slice(":", 1)
		if not mudra_rots.has(digit):
			continue
		var target_q: Quaternion = mudra_rots[digit]
		for k in range(clip.track_get_key_count(track)):
			var t := clip.track_get_key_time(track, k)
			var w := smoothstep(0.08, 0.34, t) * (1.0 - smoothstep(DESCENT_START, LAND_TIME, t))
			var src_q: Quaternion = clip.track_get_key_value(track, k)
			var dst := target_q if src_q.dot(target_q) >= 0.0 else -target_q
			clip.track_set_key_value(track, k, src_q.slerp(dst, w).normalized())
