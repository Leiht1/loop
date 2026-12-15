extends "res://scripts/combat/active_sword_skill.gd"

const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")

const ACTION := "azure_dragon"
const DURATION := 4.25
const SUMMON_END := 0.85
const ASCEND_END := 2.15
const APEX_ROAR_END := 2.33
const SLAM_TIME := 2.72
const AFTERSHOCK_1_TIME := 2.96
const AFTERSHOCK_2_TIME := 3.22
const DODGE_CANCEL_TIME := 3.62
const AFTERIMAGE_INTERVAL := 0.045
const DRAGON_TINT := Color(0.24, 0.94, 0.68)

@export var default_range := 8.2
@export var lock_range := 18.0
@export var slam_damage := 95.0
@export var aftershock_1_damage := 35.0
@export var aftershock_2_damage := 45.0
@export var slam_radius := 7.6
@export var aftershock_1_radius := 9.0
@export var aftershock_2_radius := 10.2
@export var cooldown := 0.0

var cast_origin := Vector3.ZERO
var impact_point := Vector3.ZERO
var dragon_strike_point := Vector3.ZERO
var saved_collision_layer := 2
var slam_fired := false
var aftershock_1_fired := false
var aftershock_2_fired := false
var impact_hold_remaining := 0.0
var afterimage_timer := 0.0
var aoe_shape := SphereShape3D.new()
var aoe_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	aoe_query.shape = aoe_shape
	aoe_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(3.30, 3.35, 3.38, 3.30, false, Vector2(SUMMON_END, AFTERSHOCK_2_TIME + 0.03))

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = true
	ensure_input_action()
	var clip := build_clip(owner_combat.skeleton)
	install_skill(owner_combat, clips, clip, ACTION, "moon_cleave", Vector2(0.08, 0.24),
		preload("res://scripts/combat/azure_dragon_effects.gd"))

static func ensure_input_action() -> void:
	if not InputMap.has_action(ACTION):
		InputMap.add_action(ACTION)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_T
		InputMap.action_add_event(ACTION, key)

func resolve_impact_point(origin: Vector3, forward: Vector3) -> Vector3:
	var flat_fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if flat_fwd.length_squared() < 0.01:
		flat_fwd = Vector3.FORWARD
	var desired := origin + flat_fwd * default_range
	var world := body.get_world_3d()
	if world == null:
		return desired

	# 1. Auto-lock onto the nearest enemy in the forward cone within 18m!
	var scan_shape := SphereShape3D.new()
	scan_shape.radius = lock_range
	var scan_q := PhysicsShapeQueryParameters3D.new()
	scan_q.shape = scan_shape
	scan_q.collision_mask = 4
	scan_q.transform = Transform3D(Basis.IDENTITY, origin + flat_fwd * (lock_range * 0.45))
	var best_score := INF
	var best_pos := desired
	for res in world.direct_space_state.intersect_shape(scan_q):
		var col: Object = res.collider
		if not (col is Node3D) or not col.has_method("receive_hit"):
			continue
		var t_pos := (col as Node3D).global_position
		var to_t := Vector3(t_pos.x - origin.x, 0.0, t_pos.z - origin.z)
		var dist := to_t.length()
		if dist < 0.5 or dist > lock_range:
			continue
		var align := to_t.normalized().dot(flat_fwd)
		if align < 0.25:
			continue
		var score := dist * (1.35 - align * 0.5)
		if score < best_score:
			best_score = score
			best_pos = t_pos
	if best_score < INF:
		# Land cleanly 1.35m in front of the locked target so Ranger's hero-landing never overlaps the enemy capsule,
		# while the 18m dragon dives straight onto the enemy itself!
		var to_best := Vector3(best_pos.x - origin.x, 0.0, best_pos.z - origin.z)
		var stand_dist := maxf(0.8, to_best.length() - 1.35)
		desired = origin + to_best.normalized() * stand_dist
	else:
		desired = best_pos

	# 2. Wall-safety raycast: stop 1.3m short of any solid arena barrier so Ranger NEVER lands out-of-bounds!
	var wall_q := PhysicsRayQueryParameters3D.create(
		origin + Vector3.UP * 1.15,
		Vector3(desired.x, origin.y + 1.15, desired.z),
		1
	)
	var wall_hit := world.direct_space_state.intersect_ray(wall_q)
	if not wall_hit.is_empty():
		var hp: Vector3 = wall_hit.position
		var seg := Vector3(hp.x - origin.x, 0.0, hp.z - origin.z)
		var safe_len := maxf(0.8, seg.length() - 1.35)
		desired = origin + seg.normalized() * safe_len

	# 3. Snap exact landing floor height via downward terrain raycast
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
	return desired

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), 1.0, 0.0, 0.0, 0.0, DRAGON_TINT):
		return false
	cast_origin = body.global_position
	impact_point = resolve_impact_point(cast_origin, direction)
	var to_imp := Vector3(impact_point.x - cast_origin.x, 0.0, impact_point.z - cast_origin.z)
	if to_imp.length_squared() > 0.16:
		direction = to_imp.normalized()
		body.visual.rotation.y = atan2(-direction.x, -direction.z)
	dragon_strike_point = impact_point + direction * 1.35
	saved_collision_layer = body.collision_layer
	slam_fired = false
	aftershock_1_fired = false
	aftershock_2_fired = false
	impact_hold_remaining = 0.0
	afterimage_timer = 0.0
	body.velocity = Vector3.ZERO
	effects.start_cast(cast_origin, dragon_strike_point, direction)
	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(4.5, 0.65, 0.55)
	return true

func step(delta: float) -> void:
	var held := minf(impact_hold_remaining, delta)
	impact_hold_remaining -= held
	var step_delta := delta - held
	if step_delta <= 0.0:
		effects.step_effects(elapsed, delta, body.global_position)
		return

	advance_attack(step_delta)

	# Four-Act Rider & Dragon Motion Synchronization!
	var rider: Dictionary = effects.get_rider_transform(elapsed)
	if bool(rider["airborne"]):
		# Temporarily disable player collision_layer while airborne so ground enemies can NEVER ride up on top of Ranger!
		if body.collision_layer != 0:
			body.collision_layer = 0
		var target_pos: Vector3 = rider["pos"]
		if elapsed > SLAM_TIME - 0.14:
			var arr := smoothstep(SLAM_TIME - 0.14, SLAM_TIME, elapsed)
			target_pos = target_pos.lerp(impact_point, arr)
		var target_fwd: Vector3 = rider["forward"]
		body.velocity = Vector3.ZERO
		body.global_position = target_pos
		var target_yaw := atan2(-target_fwd.x, -target_fwd.z)
		body.visual.rotation.y = lerp_angle(body.visual.rotation.y, target_yaw, minf(1.0, step_delta * 16.0))
		if DisplayServer.get_name() != "headless":
			afterimage_timer -= step_delta
			if afterimage_timer <= 0.0:
				afterimage_timer = 0.024 if elapsed >= APEX_ROAR_END else AFTERIMAGE_INTERVAL
				CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
					Color(0.05, 0.28, 0.22), Color(1.0, 0.86, 0.36), 0.36, 3.8)
	else:
		if body.collision_layer != saved_collision_layer:
			body.collision_layer = saved_collision_layer
		if elapsed >= SLAM_TIME and not slam_fired:
			body.global_position = impact_point
			body.visual.rotation.y = atan2(-direction.x, -direction.z)
			body.reset_physics_interpolation()
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		body.velocity.y = -9.8 * step_delta if body.is_on_floor() else body.velocity.y - 18.0 * step_delta
		body.move_and_slide()

	# Act 4 Climax: Dragon & Ranger Cataclysmic Ground Impact Slam at 2.72s!
	if not slam_fired and elapsed >= SLAM_TIME:
		slam_fired = true
		effects.trigger_impact_slam()
		var hit_any := apply_dragon_aoe(slam_radius, slam_damage, 0.85, 5.2, 0.11)
		impact_hold_remaining = 0.115 if hit_any else 0.065
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.75, 0.48, Vector3(0.0, -0.26, 0.0), 3.2)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-7.5, 0.03, 0.45)

	# Wave 2: Expanding Cloud-Thunder Tremor at 2.96s
	if not aftershock_1_fired and elapsed >= AFTERSHOCK_1_TIME:
		aftershock_1_fired = true
		effects.trigger_aftershock_pulse(1)
		apply_dragon_aoe(aftershock_1_radius, aftershock_1_damage, 0.55, 3.6, 0.04)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.85, 0.24, Vector3(0.0, -0.10, 0.0), 1.4)

	# Wave 3: Final Dragon Roar Aftershock at 3.22s
	if not aftershock_2_fired and elapsed >= AFTERSHOCK_2_TIME:
		aftershock_2_fired = true
		effects.trigger_aftershock_pulse(2)
		apply_dragon_aoe(aftershock_2_radius, aftershock_2_damage, 0.72, 7.2, 0.065)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.15, 0.30, Vector3(0.0, -0.14, 0.0), 2.0)

	effects.step_effects(elapsed, step_delta, body.global_position)

	# Epic Wide-Angle Dragon-Flight Cinematic Camera Framing!
	# Pulls back +4.2m and glides smoothly sideways so the ENTIRE 18m Jade-Gold Dragon + Ranger
	# soaring through clouds AND crashing down into the stone courtyard stays gloriously in frame!
	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("set_cinematic_framing"):
			var cam_blend := smoothstep(0.35, 1.05, elapsed) * (1.0 - smoothstep(3.45, DURATION - 0.08, elapsed))
			var air_w := smoothstep(SUMMON_END, ASCEND_END - 0.3, elapsed) * (1.0 - smoothstep(SLAM_TIME - 0.25, SLAM_TIME + 0.15, elapsed))
			var anchor_shift := Vector3(0.0, 0.65 * air_w, 0.0) - direction * (0.9 * (1.0 - air_w))
			body.camera_rig.set_cinematic_framing(deg_to_rad(-30.0), 4.2, anchor_shift, cam_blend)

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
		body.global_position = Vector3(body.global_position.x, impact_point.y, body.global_position.z)
	if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("clear_cinematic_framing"):
		body.camera_rig.clear_cinematic_framing()
	effects.end_cast_effects()
	end_cast(true, fadeout_time)

func apply_dragon_aoe(radius: float, dmg: float, stag: float, kb: float, hit_freeze: float) -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	aoe_shape.radius = radius
	aoe_query.transform = Transform3D(Basis.IDENTITY, dragon_strike_point + Vector3.UP * 1.1)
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
			var out_v := Vector3(t_node.global_position.x - impact_point.x, 0.0, t_node.global_position.z - impact_point.z)
			var push := out_v.normalized() if out_v.length_squared() > 0.04 else direction
			t_node.apply_hit_reaction(push, kb, hit_freeze, DRAGON_TINT)
		report_skill_hit(t_node, dmg)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, t_node.global_position + Vector3.UP * 1.2)
		hit_any = true
	return hit_any

# ---------------------------------------------------------------------------
# Four-Act "Rider & Dragon As One" Heroic Choreography (Built on Ranger71)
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
						# Act 1: Low martial bow-stance (-0.11m)
						# Act 4: Deep iconic one-knee Hero Landing (-0.25m) holding sword plunged into stone!
						var summon_drop := smoothstep(0.06, 0.34, t) * (1.0 - smoothstep(SUMMON_END - 0.08, SUMMON_END + 0.08, t))
						var hero_kneel := smoothstep(SLAM_TIME - 0.04, SLAM_TIME + 0.06, t) * (1.0 - smoothstep(3.48, 3.92, t))
						pos.y -= (0.11 * summon_drop + 0.245 * hero_kneel)
					clip.position_track_insert_key(track, t, pos)
				Animation.TYPE_ROTATION_3D:
					clip.rotation_track_insert_key(track, t, idle_src.rotation_track_interpolate(src_track, sample_t))
				Animation.TYPE_SCALE_3D:
					clip.scale_track_insert_key(track, t, idle_src.scale_track_interpolate(src_track, sample_t))
	if skeleton != null:
		apply_dragon_body_and_legs(clip, skeleton)
		apply_dragon_arms(clip, skeleton)
	return clip

func apply_dragon_body_and_legs(clip: Animation, skeleton: Skeleton3D) -> void:
	# 1. Spine Heroic Arc:
	#    Act 1 (Summon): Regal swirl twist (+28 -> -26)
	#    Act 2 (Dragon Ride): Sleek wind-riding forward lean (-16 deg)
	#    Act 3 (Meteor Dive): Steep meteor plunge pitch (-36 deg)
	#    Act 4 (Hero Knee-Land): Grounded heroic forward lean (-24 deg) then rises tall!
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
			var sum_w := smoothstep(0.05, 0.30, t) * (1.0 - smoothstep(SUMMON_END - 0.06, SUMMON_END + 0.06, t))
			var ride_w := smoothstep(SUMMON_END, SUMMON_END + 0.22, t) * (1.0 - smoothstep(APEX_ROAR_END - 0.12, APEX_ROAR_END + 0.06, t))
			var dive_w := smoothstep(APEX_ROAR_END - 0.06, APEX_ROAR_END + 0.10, t) * (1.0 - smoothstep(SLAM_TIME - 0.02, SLAM_TIME + 0.08, t))
			var kneel_w := smoothstep(SLAM_TIME - 0.02, SLAM_TIME + 0.08, t) * (1.0 - smoothstep(3.48, 3.96, t))
			var yaw_rad := deg_to_rad(sin(t * 5.2) * 26.0 * sum_w - 22.0 * ride_w + 18.0 * kneel_w) * w.x
			var pitch_rad := deg_to_rad(-12.0 * sum_w - 16.0 * ride_w - 36.0 * dive_w - 22.0 * kneel_w) * w.y
			clip.track_set_key_value(track, k, (q * Quaternion(yaw_ax, yaw_rad) * Quaternion(pitch_ax, pitch_rad)).normalized())

	# 2. Legs (Right-hand rule around +X on downward leg: +deg = forward, -deg = knee bends back!)
	#    Act 1 (Summon): Grounded martial bow-stance (+32/-34, -22/-8)
	#    Act 2 (Dragon Ride): Classic Xianxia flying stance — front knee tucked (+48/-74), back leg swept trailing (-24/-22)!
	#    Act 3 (Meteor Dive): Streamlined comet-dive legs (-12/-32, -26/-44)
	#    Act 4 (Hero Landing): Iconic one-knee hero land — left shin vertical planted (+60/-64), right knee low (-14/-74)!
	for leg_spec in [
		# [bone, summon, ride, dive, kneel]
		["L_Thigh", 32.0, 48.0, -10.0, 60.0],
		["L_Calf", -34.0, -74.0, -34.0, -64.0],
		["R_Thigh", -22.0, -24.0, -24.0, -14.0],
		["R_Calf", -8.0, -22.0, -44.0, -74.0],
	]:
		var bname: String = leg_spec[0]
		var bidx := skeleton.find_bone(bname)
		var track := WuxiaDodgeBuilder.find_rot_track(clip, bname)
		if bidx < 0 or track < 0:
			continue
		var pitch_ax := (skeleton.get_bone_global_rest(bidx).basis.inverse() * Vector3.RIGHT).normalized()
		for k in clip.track_get_key_count(track):
			var t := clip.track_get_key_time(track, k)
			var sum_w := smoothstep(0.05, 0.30, t) * (1.0 - smoothstep(SUMMON_END - 0.06, SUMMON_END + 0.06, t))
			var ride_w := smoothstep(SUMMON_END, SUMMON_END + 0.22, t) * (1.0 - smoothstep(APEX_ROAR_END - 0.12, APEX_ROAR_END + 0.06, t))
			var dive_w := smoothstep(APEX_ROAR_END - 0.06, APEX_ROAR_END + 0.10, t) * (1.0 - smoothstep(SLAM_TIME - 0.02, SLAM_TIME + 0.08, t))
			var kneel_w := smoothstep(SLAM_TIME - 0.02, SLAM_TIME + 0.08, t) * (1.0 - smoothstep(3.48, 3.96, t))
			var deg: float = leg_spec[1] * sum_w + leg_spec[2] * ride_w + leg_spec[3] * dive_w + leg_spec[4] * kneel_w
			var q: Quaternion = clip.track_get_key_value(track, k)
			clip.track_set_key_value(track, k, (q * Quaternion(pitch_ax, deg_to_rad(deg))).normalized())

func apply_dragon_arms(clip: Animation, skeleton: Skeleton3D) -> void:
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

	# 0.00..0.85 : Overhead circular sword summon flourish -> thrust sword skyward calling the dragon!
	# 0.85..2.15 : Xianxia Dragon-Rider Stance — right arm swept back-right trailing sword qi, left hand forward in sword seal!
	# 2.15..2.72 : Meteoric Plunge — right arm drives glowing blade STRAIGHT DOWN-FORWARD into the earth!
	# 2.72..3.52 : Heroic One-Knee Landing — right hand holds blade planted vertically into cracked courtyard!
	# 3.52..4.25 : Effortless rise back to poised idle!
	var r_clav_keys := [
		[0.00, Vector3(0.96, 0.14, 0.0)],
		[0.35, Vector3(0.84, 0.42, -0.32)],
		[0.72, Vector3(0.76, 0.62, -0.18)],
		[1.05, Vector3(0.92, 0.12, 0.36)],
		[2.10, Vector3(0.92, 0.10, 0.38)],
		[2.36, Vector3(0.86, 0.24, -0.45)],
		[2.72, Vector3(0.90, -0.12, -0.42)],
		[3.50, Vector3(0.90, -0.12, -0.42)],
		[DURATION, Vector3(0.98, 0.16, 0.02)],
	]
	var r_upper_keys := [
		[0.00, Vector3(0.28, -0.70, -0.65)],
		[0.32, Vector3(0.72, 0.54, -0.42)],
		[0.72, Vector3(0.24, 0.94, -0.22)],
		[1.05, Vector3(0.84, -0.22, 0.49)],
		[2.10, Vector3(0.82, -0.24, 0.52)],
		[2.36, Vector3(0.28, 0.24, -0.92)],
		[2.72, Vector3(0.32, -0.68, -0.66)],
		[3.50, Vector3(0.32, -0.68, -0.66)],
		[DURATION, Vector3(0.45, -0.76, -0.46)],
	]
	var r_fore_keys := [
		[0.00, Vector3(-0.12, -0.40, -0.90)],
		[0.32, Vector3(0.34, 0.86, -0.38)],
		[0.72, Vector3(0.10, 0.98, -0.14)],
		[1.05, Vector3(0.72, -0.32, 0.61)],
		[2.10, Vector3(0.70, -0.34, 0.62)],
		[2.36, Vector3(0.12, -0.46, -0.88)],
		[2.72, Vector3(0.18, -0.86, -0.46)],
		[3.50, Vector3(0.18, -0.86, -0.46)],
		[DURATION, Vector3(0.18, -0.42, -0.88)],
	]
	var blade_keys := [
		[0.00, Vector3(-0.45, 0.06, -0.88)],
		[0.32, Vector3(-0.55, 0.78, -0.28)],
		[0.72, Vector3(0.05, 0.99, -0.10)],
		[1.05, Vector3(0.60, -0.26, 0.75)],
		[2.10, Vector3(0.58, -0.28, 0.76)],
		[2.36, Vector3(0.06, -0.78, -0.62)],
		[2.72, Vector3(0.04, -0.98, -0.18)],
		[3.50, Vector3(0.04, -0.98, -0.18)],
		[DURATION, Vector3(0.18, 0.02, -0.98)],
	]
	# Left arm: Daoist sword-seal forward during summon & dragon ride -> swept back-left for heroic balance on slam!
	var l_clav_keys := [
		[0.00, Vector3(-0.96, 0.14, 0.0)],
		[0.45, Vector3(-0.90, 0.16, -0.40)],
		[1.05, Vector3(-0.88, 0.18, -0.44)],
		[2.10, Vector3(-0.88, 0.18, -0.44)],
		[2.38, Vector3(-0.92, 0.12, 0.36)],
		[2.72, Vector3(-0.92, 0.10, 0.36)],
		[3.50, Vector3(-0.92, 0.10, 0.36)],
		[DURATION, Vector3(-0.98, 0.16, 0.02)],
	]
	var l_upper_keys := [
		[0.00, Vector3(-0.32, -0.82, -0.46)],
		[0.45, Vector3(-0.48, -0.36, -0.80)],
		[1.05, Vector3(-0.34, 0.08, -0.93)],
		[2.10, Vector3(-0.32, 0.10, -0.94)],
		[2.38, Vector3(-0.78, 0.16, 0.60)],
		[2.72, Vector3(-0.76, -0.26, 0.58)],
		[3.50, Vector3(-0.76, -0.26, 0.58)],
		[DURATION, Vector3(-0.36, -0.86, -0.35)],
	]
	var l_fore_keys := [
		[0.00, Vector3(-0.18, -0.72, -0.66)],
		[0.45, Vector3(0.42, 0.24, -0.87)],
		[1.05, Vector3(-0.12, 0.14, -0.98)],
		[2.10, Vector3(-0.10, 0.16, -0.98)],
		[2.38, Vector3(-0.70, 0.20, 0.68)],
		[2.72, Vector3(-0.68, -0.22, 0.70)],
		[3.50, Vector3(-0.68, -0.22, 0.70)],
		[DURATION, Vector3(-0.22, -0.70, -0.68)],
	]

	var solved := {}
	for b in arm_bones:
		solved[b] = []
	for k in key_count:
		var t := times[k]
		var blend := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(3.56, DURATION, t))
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
