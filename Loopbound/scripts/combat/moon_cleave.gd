extends "res://scripts/combat/active_sword_skill.gd"

const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")

const ACTION := "moon_cleave"
# Unhurried, Effortless Master-Samurai 4-Act Rhythm (游刃有余)
const DURATION := 3.85
const CHARGE_END := 0.92
const FLASH_START := 0.92
const FLASH_END := 1.16
const ZANSHIN_END := 1.68
const SHEATHE_CLICK_TIME := 2.26
const SHATTER_TIME := 2.48
const DODGE_CANCEL_TIME := 3.30
const AFTERIMAGE_INTERVAL := 0.025
const MOON_TINT := Color(0.86, 0.90, 0.96)

@export_range(4.0, 10.0, 0.2) var flash_distance := 7.6
@export var cut_damage := 45.0
@export var shatter_damage := 120.0
@export var cut_stagger := 1.75
@export var shatter_stagger := 0.72
@export var shatter_knockback := 6.6
@export var cooldown := 0.0

var flash_start_pos := Vector3.ZERO
var flash_end_pos := Vector3.ZERO
var flash_launched := false
var rift_spawned := false
var sheathe_fired := false
var shatter_fired := false
var afterimage_timer := 0.0
var impact_hold_remaining := 0.0
var cut_targets := {}
var cut_target_nodes: Array[Node3D] = []
var corridor_shape := BoxShape3D.new()
var corridor_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	corridor_query.shape = corridor_shape
	corridor_query.collision_mask = 4

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(2.85, 2.95, 3.00, 2.85, false, Vector2(FLASH_START, SHATTER_TIME + 0.07))

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	is_ultimate = true
	ensure_input_action()
	var clip := build_clip(owner_combat.skeleton)
	install_skill(owner_combat, clips, clip, ACTION, "frost_sword_rain", Vector2(0.08, 0.24),
		preload("res://scripts/combat/moon_cleave_effects.gd"))

static func ensure_input_action() -> void:
	if not InputMap.has_action(ACTION):
		InputMap.add_action(ACTION)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_G
		InputMap.action_add_event(ACTION, key)

func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, Vector2(-1.0, -1.0), 1.0, 0.0, 0.0, 0.0, MOON_TINT):
		return false
	flash_start_pos = body.global_position
	flash_end_pos = flash_start_pos + direction * flash_distance
	flash_launched = false
	rift_spawned = false
	sheathe_fired = false
	shatter_fired = false
	afterimage_timer = 0.0
	impact_hold_remaining = 0.0
	cut_targets.clear()
	cut_target_nodes.clear()
	body.velocity.x = 0.0
	body.velocity.z = 0.0
	effects.start_cast(flash_start_pos, direction)
	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_fov"):
			body.camera_rig.impulse_fov(-6.8, 0.55, 0.45)
	return true

func flash_travel_at(t: float) -> float:
	var phase := clampf(inverse_lerp(FLASH_START, FLASH_END, t), 0.0, 1.0)
	var ease_out := 1.0 - pow(1.0 - phase, 3.2)
	return flash_distance * ease_out

func step(delta: float) -> void:
	var held := minf(impact_hold_remaining, delta)
	impact_hold_remaining -= held
	var step_delta := delta - held
	if step_delta <= 0.0:
		effects.step_effects(elapsed, delta, body.global_position)
		return

	var prev_t := elapsed
	var next_t := minf(elapsed + step_delta, DURATION)
	var travel := flash_travel_at(next_t) - flash_travel_at(prev_t)

	# Act 2 Flash-Cut Pass-Through: collides ONLY with terrain/walls (mask=1), phasing cleanly THROUGH enemies!
	var prev_const_speed := body.floor_constant_speed
	var prev_snap := body.floor_snap_length
	body.floor_constant_speed = true
	body.floor_snap_length = 0.32
	if travel > 0.0:
		var spd := travel / step_delta
		body.velocity.x = direction.x * spd
		body.velocity.z = direction.z * spd
		body.velocity.y = -4.0 if body.is_on_floor() else body.velocity.y - 9.8 * step_delta
	else:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		body.velocity.y = -9.8 * step_delta if body.is_on_floor() else body.velocity.y - 9.8 * step_delta
	body.move_and_slide()
	body.floor_constant_speed = prev_const_speed
	body.floor_snap_length = prev_snap
	body.velocity.x = 0.0
	body.velocity.z = 0.0

	advance_attack(step_delta)

	# Launch Colossal Triple-Layer Silver Crescent Wave right at 0.92s!
	if not flash_launched and elapsed >= FLASH_START:
		flash_launched = true
		flash_start_pos = body.global_position
		effects.launch_flash_cut(flash_start_pos, direction)
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(11.5, 0.06, 0.42)
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(0.62, 0.18, direction * 0.18, 1.35)

	# Trail crisp ink-charcoal & silver 3D afterimages & scan cut targets along the corridor!
	if elapsed >= FLASH_START and elapsed <= FLASH_END + 0.03:
		flash_end_pos = body.global_position
		if travel > 0.001 and DisplayServer.get_name() != "headless":
			afterimage_timer -= step_delta
			if afterimage_timer <= 0.0:
				afterimage_timer = AFTERIMAGE_INTERVAL
				CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
					Color(0.05, 0.055, 0.065), Color(0.92, 0.95, 1.0), 0.52, 4.4)
		scan_flash_cut_hits()

	# Tear open the suspended pitch-black starry 3D Space Rift right across the completed flash-cut path!
	if not rift_spawned and elapsed >= FLASH_END:
		rift_spawned = true
		flash_end_pos = body.global_position
		effects.open_space_rift(flash_start_pos, flash_end_pos, direction)

	# Act 3 Climax Beat: Unhurried reverse sheathe click ("呛!") at 2.26s -> 0.22s deadly suspense!
	if not sheathe_fired and elapsed >= SHEATHE_CLICK_TIME:
		sheathe_fired = true
		effects.trigger_sheathe_click()

	# Act 4 Grand Finale: Dimensional Space Rift Shatters with Monochrome Impact Frame & Massive Detonation!
	if not shatter_fired and elapsed >= SHATTER_TIME:
		shatter_fired = true
		effects.trigger_dimensional_shatter()
		var hit_any := apply_dimensional_shatter_damage()
		impact_hold_remaining = 0.11 if hit_any else 0.065
		if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
			if body.camera_rig.has_method("impulse_shake"):
				body.camera_rig.impulse_shake(1.65, 0.42, -direction * 0.26 + Vector3(0.0, -0.20, 0.0), 3.0)
			if body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(-7.2, 0.03, 0.44)

	effects.step_effects(elapsed, step_delta, body.global_position)

	# Cinematic Samurai Two-Shot Camera Framing during Acts 3-4!
	# Gently sweeps ~46 deg to 3/4 side & pulls back +2.7m so the player savors BOTH the Ranger's
	# effortless Zanshin + blade-flourish sheathe AND the suspended 3D Space Rift shattering cleanly!
	if DisplayServer.get_name() != "headless" and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("set_cinematic_framing"):
			var cam_blend := smoothstep(FLASH_START + 0.06, FLASH_END + 0.26, elapsed) \
				* (1.0 - smoothstep(3.12, DURATION - 0.08, elapsed))
			var anchor_shift := -direction * 2.25 + direction.cross(Vector3.UP).normalized() * 0.45
			body.camera_rig.set_cinematic_framing(deg_to_rad(46.0), 2.75, anchor_shift, cam_blend)

	if elapsed >= DURATION:
		body.velocity = Vector3.ZERO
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
	if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("clear_cinematic_framing"):
		body.camera_rig.clear_cinematic_framing()
	effects.end_cast_effects()
	end_cast(true, fadeout_time)

func scan_flash_cut_hits() -> void:
	var world := body.get_world_3d()
	if world == null:
		return
	var seg_len := maxf(1.8, flash_start_pos.distance_to(body.global_position) + 2.0)
	var mid := (flash_start_pos + body.global_position) * 0.5 + Vector3.UP * 1.1
	corridor_shape.size = Vector3(4.4, 2.8, seg_len)
	corridor_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), mid)
	for res in world.direct_space_state.intersect_shape(corridor_query):
		var target: Object = res.collider
		if not (target is Node3D) or not target.has_method("receive_hit"):
			continue
		var tid := target.get_instance_id()
		if cut_targets.has(tid):
			continue
		cut_targets[tid] = true
		var t_node := target as Node3D
		cut_target_nodes.append(t_node)
		t_node.receive_hit(cut_damage)
		if t_node.has_method("apply_stagger"):
			t_node.apply_stagger(cut_stagger)
		if t_node.has_method("apply_hit_reaction"):
			t_node.apply_hit_reaction(direction, 0.0, 0.035, MOON_TINT)
		effects.mark_cut_target(t_node)
		report_skill_hit(t_node, cut_damage)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, t_node, t_node.global_position + Vector3.UP * 1.15)
		if impact_hold_remaining <= 0.0:
			impact_hold_remaining = 0.034

func apply_dimensional_shatter_damage() -> bool:
	var world := body.get_world_3d()
	if world == null:
		return false
	var seg_len := maxf(6.0, flash_start_pos.distance_to(flash_end_pos) + 3.8)
	var mid := (flash_start_pos + flash_end_pos) * 0.5 + Vector3.UP * 1.2
	corridor_shape.size = Vector3(7.4, 3.8, seg_len)
	corridor_query.transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), mid)
	var seen := {}
	var victims: Array[Node3D] = []
	for res in world.direct_space_state.intersect_shape(corridor_query):
		var target: Object = res.collider
		if target is Node3D and target.has_method("receive_hit") and not seen.has(target.get_instance_id()):
			seen[target.get_instance_id()] = true
			victims.append(target as Node3D)
	for t_node in cut_target_nodes:
		if is_instance_valid(t_node) and t_node.has_method("receive_hit") and not seen.has(t_node.get_instance_id()):
			seen[t_node.get_instance_id()] = true
			victims.append(t_node)
	for v in victims:
		v.receive_hit(shatter_damage)
		if v.has_method("apply_stagger"):
			v.apply_stagger(shatter_stagger)
		if v.has_method("apply_hit_reaction"):
			var out_dir := Vector3(v.global_position.x - mid.x, 0.0, v.global_position.z - mid.z)
			var push := out_dir.normalized() if out_dir.length_squared() > 0.04 else direction
			v.apply_hit_reaction(push, shatter_knockback, 0.11, MOON_TINT)
		report_skill_hit(v, shatter_damage)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, v, v.global_position + Vector3.UP * 1.2)
	return not victims.is_empty()

# ---------------------------------------------------------------------------
# Heroic Unhurried Master-Samurai Choreography (Built on Ranger71 Skeleton)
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
						# Grounded low samurai lunge drop (-0.135m crouch / -0.12m Zanshin) so BOTH feet plant firmly!
						var crouch := smoothstep(0.05, 0.38, t) * (1.0 - smoothstep(FLASH_START - 0.02, FLASH_START + 0.08, t))
						var zanshin := smoothstep(FLASH_START, FLASH_START + 0.14, t) * (1.0 - smoothstep(1.64, 2.08, t))
						pos.y -= (0.135 * crouch + 0.125 * zanshin)
					clip.position_track_insert_key(track, t, pos)
				Animation.TYPE_ROTATION_3D:
					clip.rotation_track_insert_key(track, t, idle_src.rotation_track_interpolate(src_track, sample_t))
				Animation.TYPE_SCALE_3D:
					clip.scale_track_insert_key(track, t, idle_src.scale_track_interpolate(src_track, sample_t))
	if skeleton != null:
		apply_master_body_and_legs(clip, skeleton)
		apply_master_arms(clip, skeleton)
	return clip

func apply_master_body_and_legs(clip: Animation, skeleton: Skeleton3D) -> void:
	# 1. Spine / Waist Heroic Twist & Forward Crouch Lean
	var spine_weights := {
		"Waist": Vector2(0.32, 0.34),
		"Spine01": Vector2(0.38, 0.36),
		"Spine02": Vector2(0.30, 0.30),
	}
	for bone_name: String in spine_weights:
		var bone_idx := skeleton.find_bone(bone_name)
		var track := WuxiaDodgeBuilder.find_rot_track(clip, bone_name)
		if bone_idx < 0 or track < 0:
			continue
		var rest_inv := skeleton.get_bone_global_rest(bone_idx).basis.inverse()
		var yaw_axis := (rest_inv * Vector3.UP).normalized()
		var pitch_axis := (rest_inv * Vector3.RIGHT).normalized()
		var w: Vector2 = spine_weights[bone_name]
		for k in clip.track_get_key_count(track):
			var t := clip.track_get_key_time(track, k)
			var q: Quaternion = clip.track_get_key_value(track, k)
			# Act 1: Deep coiled left-shoulder-forward twist (+44 deg) + sleek crouch lean (-24 deg)
			# Act 2-3a: Dramatic wide right open follow-through (-46 deg) + low athletic lean (-18 deg)
			# Act 3b-4: Effortless dignified tall 3/4 side-profile poise (+26 deg, slight noble chest lift +5 deg)
			var coil := smoothstep(0.04, 0.38, t) * (1.0 - smoothstep(FLASH_START - 0.02, FLASH_START + 0.06, t))
			var zanshin := smoothstep(FLASH_START, FLASH_START + 0.14, t) * (1.0 - smoothstep(1.66, 2.08, t))
			var poise := smoothstep(1.82, 2.24, t) * (1.0 - smoothstep(3.26, DURATION, t))
			var yaw_rad := deg_to_rad(44.0 * coil - 46.0 * zanshin + 26.0 * poise) * w.x
			var pitch_rad := deg_to_rad(-24.0 * coil - 18.0 * zanshin + 5.0 * poise) * w.y
			var dq := Quaternion(yaw_axis, yaw_rad) * Quaternion(pitch_axis, pitch_rad)
			clip.track_set_key_value(track, k, (q * dq).normalized())

	# 2. Head & Neck Counter-Turn: keeps cold sharp eyes locked forward during Iai coil,
	#    glances back over the shoulder during Zanshin, and turns with icy calm during Sheathe/Shatter!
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
			var coil := smoothstep(0.06, 0.40, t) * (1.0 - smoothstep(FLASH_START - 0.02, FLASH_START + 0.08, t))
			var zanshin := smoothstep(FLASH_START + 0.02, FLASH_START + 0.16, t) * (1.0 - smoothstep(1.66, 2.08, t))
			var poise := smoothstep(1.86, 2.26, t) * (1.0 - smoothstep(3.26, DURATION, t))
			# Counter-rotate yaw so gaze locks straight onto enemy during Iai crouch & stays dignified in side profile!
			var h_yaw := deg_to_rad(-38.0 * coil + 36.0 * zanshin - 20.0 * poise) * weight
			var h_pitch := deg_to_rad(18.0 * coil + 12.0 * zanshin - 4.0 * poise) * weight
			clip.track_set_key_value(track, k, (q * Quaternion(yaw_ax, h_yaw) * Quaternion(pitch_ax, h_pitch)).normalized())

	# 3. Grounded Martial-Arts Bow-Lunge Legs (弓步居合 -> 反弓残心 -> 挺拔从容立姿)
	#    Right-hand rule around +X on downward leg (0,-1,0): +deg swings FORWARD (-Z), -deg bends BACKWARD (+Z)!
	#    Front leg: Thigh +42 deg forward, Calf -44 deg back (vertical shin planted flat!)
	#    Back leg:  Thigh -28 deg back,    Calf -8 deg back  (braced taut behind!)
	for leg_spec in [
		# [bone, coil_pitch, zanshin_pitch, poise_pitch, spread_roll]
		["L_Thigh", 42.0, -28.0, 5.0, -7.0],
		["L_Calf", -44.0, -8.0, -6.0, 0.0],
		["R_Thigh", -28.0, 42.0, -5.0, 7.0],
		["R_Calf", -8.0, -44.0, -4.0, 0.0],
	]:
		var bname: String = leg_spec[0]
		var deg_coil: float = leg_spec[1]
		var deg_zanshin: float = leg_spec[2]
		var deg_poise: float = leg_spec[3]
		var deg_spread: float = leg_spec[4]
		var bidx := skeleton.find_bone(bname)
		var track := WuxiaDodgeBuilder.find_rot_track(clip, bname)
		if bidx < 0 or track < 0:
			continue
		var rest_inv := skeleton.get_bone_global_rest(bidx).basis.inverse()
		var pitch_ax := (rest_inv * Vector3.RIGHT).normalized()
		var roll_ax := (rest_inv * Vector3.FORWARD).normalized()
		for k in clip.track_get_key_count(track):
			var t := clip.track_get_key_time(track, k)
			var coil := smoothstep(0.05, 0.38, t) * (1.0 - smoothstep(FLASH_START - 0.02, FLASH_START + 0.10, t))
			var zanshin := smoothstep(FLASH_START, FLASH_START + 0.16, t) * (1.0 - smoothstep(1.64, 2.08, t))
			var poise := smoothstep(1.76, 2.20, t) * (1.0 - smoothstep(3.26, DURATION, t))
			var deg := deg_coil * coil + deg_zanshin * zanshin + deg_poise * poise
			var spread := deg_spread * clampf(coil + zanshin + poise * 0.45, 0.0, 1.0)
			var q: Quaternion = clip.track_get_key_value(track, k)
			var dq := Quaternion(pitch_ax, deg_to_rad(deg)) * Quaternion(roll_ax, deg_to_rad(spread))
			clip.track_set_key_value(track, k, (q * dq).normalized())

func apply_master_arms(clip: Animation, skeleton: Skeleton3D) -> void:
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

	# Full 4-Act Swordmaster Choreography (Ranger faces -Z, Right=+X, Left=-X):
	# 0.00..0.92 : Deep coiled Samurai Iai draw stance (right hand gripping hilt low at left waist, blade tucked back-left)
	# 0.92..1.16 : Explosive wide full-arm draw slash!
	# 1.16..1.68 : RAZOR-SHARP ZANSHIN HOLD — right arm extended ALL THE WAY wide back-right, blade gleaming out wide;
	#              left arm swept cleanly out back-left as a sleek wuxia counterweight!
	# 1.68..2.02 : Effortless Chiburi / Sword-Flourish (振剑挽花) sweeping down-outward in a crisp silver arc as he stands!
	# 2.02..2.26 : Calm, unhurried reverse sheathe across to left waist ("呛!" at 2.26s)
	# 2.26..3.32 : Ice-cold dignified unbothered master hold as space shatters -> 3.32..3.85: Graceful relax
	var r_clav_keys := [
		[0.00, Vector3(0.96, 0.14, 0.0)],
		[0.36, Vector3(0.88, -0.06, -0.46)],
		[0.92, Vector3(0.86, -0.08, -0.49)],
		[1.10, Vector3(0.90, 0.14, 0.42)],
		[1.68, Vector3(0.90, 0.12, 0.42)],
		[1.94, Vector3(0.96, 0.04, 0.24)],
		[2.26, Vector3(0.90, -0.04, -0.42)],
		[3.32, Vector3(0.90, -0.04, -0.42)],
		[DURATION, Vector3(0.98, 0.16, 0.02)],
	]
	var r_upper_keys := [
		[0.00, Vector3(0.28, -0.70, -0.65)],
		[0.36, Vector3(-0.24, -0.84, -0.48)],
		[0.92, Vector3(-0.28, -0.84, -0.46)],
		[0.99, Vector3(0.42, -0.04, -0.90)],
		[1.12, Vector3(0.86, -0.06, 0.50)],
		[1.68, Vector3(0.84, -0.08, 0.53)],
		[1.88, Vector3(0.76, -0.58, 0.28)],
		[2.06, Vector3(0.18, -0.66, -0.72)],
		[2.26, Vector3(-0.22, -0.86, -0.46)],
		[3.32, Vector3(-0.22, -0.86, -0.46)],
		[DURATION, Vector3(0.45, -0.76, -0.46)],
	]
	var r_fore_keys := [
		[0.00, Vector3(-0.12, -0.40, -0.90)],
		[0.36, Vector3(-0.88, -0.34, -0.32)],
		[0.92, Vector3(-0.90, -0.32, -0.30)],
		[0.99, Vector3(0.08, 0.0, -0.99)],
		[1.12, Vector3(0.78, -0.08, 0.62)],
		[1.68, Vector3(0.76, -0.10, 0.64)],
		[1.88, Vector3(0.56, -0.74, 0.36)],
		[2.06, Vector3(-0.54, -0.30, -0.78)],
		[2.26, Vector3(-0.88, -0.32, -0.34)],
		[3.32, Vector3(-0.88, -0.32, -0.34)],
		[DURATION, Vector3(0.18, -0.42, -0.88)],
	]
	var blade_keys := [
		[0.00, Vector3(-0.45, 0.06, -0.88)],
		[0.36, Vector3(-0.34, -0.12, 0.93)],
		[0.92, Vector3(-0.36, -0.14, 0.92)],
		[0.97, Vector3(-0.86, 0.0, -0.50)],
		[1.03, Vector3(0.12, 0.04, -0.99)],
		[1.14, Vector3(0.66, -0.10, 0.74)],
		[1.68, Vector3(0.64, -0.14, 0.75)],
		[1.88, Vector3(0.78, -0.56, -0.26)],
		[2.06, Vector3(-0.24, -0.22, 0.94)],
		[2.26, Vector3(-0.34, -0.14, 0.93)],
		[3.32, Vector3(-0.34, -0.14, 0.93)],
		[DURATION, Vector3(0.18, 0.02, -0.98)],
	]
	# Left arm: poised on scabbard in Act 1 -> dramatic wuxia sword-wing extension in Zanshin ->
	#           calmly rests behind back / at left waist during flourish & sheathe!
	var l_clav_keys := [
		[0.00, Vector3(-0.96, 0.14, 0.0)],
		[0.36, Vector3(-0.94, 0.04, 0.30)],
		[0.92, Vector3(-0.94, 0.04, 0.30)],
		[1.12, Vector3(-0.90, 0.22, 0.38)],
		[1.68, Vector3(-0.90, 0.20, 0.38)],
		[2.26, Vector3(-0.94, 0.04, 0.30)],
		[3.32, Vector3(-0.94, 0.04, 0.30)],
		[DURATION, Vector3(-0.98, 0.16, 0.02)],
	]
	var l_upper_keys := [
		[0.00, Vector3(-0.32, -0.82, -0.46)],
		[0.36, Vector3(-0.20, -0.90, 0.38)],
		[0.92, Vector3(-0.20, -0.90, 0.38)],
		[1.12, Vector3(-0.88, -0.12, 0.46)],
		[1.68, Vector3(-0.86, -0.16, 0.48)],
		[1.96, Vector3(-0.38, -0.82, 0.42)],
		[2.26, Vector3(-0.20, -0.90, 0.38)],
		[3.32, Vector3(-0.20, -0.90, 0.38)],
		[DURATION, Vector3(-0.36, -0.86, -0.35)],
	]
	var l_fore_keys := [
		[0.00, Vector3(-0.18, -0.72, -0.66)],
		[0.36, Vector3(0.32, -0.28, -0.90)],
		[0.92, Vector3(0.32, -0.28, -0.90)],
		[1.12, Vector3(-0.82, -0.06, 0.56)],
		[1.68, Vector3(-0.80, -0.08, 0.58)],
		[1.96, Vector3(0.24, -0.46, -0.84)],
		[2.26, Vector3(0.32, -0.28, -0.90)],
		[3.32, Vector3(0.32, -0.28, -0.90)],
		[DURATION, Vector3(-0.22, -0.70, -0.68)],
	]

	var solved := {}
	for b in arm_bones:
		solved[b] = []
	for k in key_count:
		var t := times[k]
		var blend := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(3.34, DURATION, t))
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
