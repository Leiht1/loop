extends "res://scripts/combat/active_sword_skill.gd"

const ACTION := "dash_slash"
const DURATION := 0.74
const TRAVEL_START := 0.08
const TRAVEL_END := 0.28
const HIT_WINDOW := Vector2(0.29, 0.45)
const BLADE_TRAIL_END := 0.55
const IMPACT_HOLD := 0.075
const AFTERIMAGE_INTERVAL := 0.036
const THUNDER_TINT := Color(0.22, 0.88, 1.0)

var impact_hold_remaining := 0.0
var impact_hold_used := false
var afterimage_timer := 0.0
var dash_fov_fired := false
var dash_start_pos := Vector3.ZERO
var scar_spawned := false

@export_range(2.5, 4.5, 0.1) var distance := 4.5
@export_range(1.5, 2.0, 0.05) var damage_multiplier := 1.8
@export_range(0.0, 6.0, 0.1) var cooldown := 0.0
@export_range(0.0, 6.0, 0.1) var knockback := 3.4
@export_range(0.0, 0.6, 0.02) var stagger := 0.32

func create_default_cancel_profile() -> Resource:
	return CancelProfile.create(0.46, 0.50, 0.52, 0.54, false, Vector2.ZERO)

func get_hitstop_remaining() -> float:
	return impact_hold_remaining

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	var source := preload("res://assets/animations/DashSlashBake.glb").instantiate()
	var source_player := source.get_node("AnimationPlayer") as AnimationPlayer
	var source_clip := source_player.get_animation(source_player.get_animation_list()[0])
	var clip := build_clip(source_clip, true, owner_combat.skeleton)
	source.free()
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.06, 0.18),
		preload("res://scripts/combat/dash_slash_effects.gd"))

# Sample base lower-body lunge from the source, then layer athletic crouch-coil,
# explosive waist-to-shoulder whip, and a grand full-extension sweeping arm slash.
func build_clip(source: Animation, apply_guard := true, skeleton: Skeleton3D = null) -> Animation:
	var clip := Animation.new()
	clip.length = DURATION
	var marks := [
		Vector2(0.0, 0.64),
		Vector2(TRAVEL_START, 0.68),
		Vector2(TRAVEL_END, 0.71),
		Vector2(0.43, 0.88),
		Vector2(0.56, 0.92),
		Vector2(DURATION, 1.0)
	]
	const FRAME_COUNT := 46
	for source_track in source.get_track_count():
		var type := source.track_get_type(source_track)
		var track := clip.add_track(type)
		clip.track_set_path(track, source.track_get_path(source_track))
		for frame in range(FRAME_COUNT):
			var time := minf(frame / 60.0, DURATION)
			var phase := 1.0
			for i in range(1, marks.size()):
				if time <= marks[i].x:
					phase = remap(time, marks[i - 1].x, marks[i].x, marks[i - 1].y, marks[i].y)
					break
			var bone := String(source.track_get_path(track)).get_slice(":", 1)
			if bone in ["Root", "Hip", "Pelvis"] or bone.contains("Thigh") or bone.contains("Calf") or bone.ends_with("Foot") or bone.ends_with("ToeBase"):
				if time >= TRAVEL_END:
					phase = lerpf(0.71, 1.0, smoothstep(0.48, DURATION, time))
			var sample := phase * source.length
			match type:
				Animation.TYPE_POSITION_3D:
					var pos := source.position_track_interpolate(source_track, sample)
					if bone == "Hip":
						var crouch := sin(clampf(inverse_lerp(0.0, 0.56, time), 0.0, 1.0) * PI)
						pos.y -= 0.072 * crouch
					clip.position_track_insert_key(track, time, pos)
				Animation.TYPE_ROTATION_3D:
					clip.rotation_track_insert_key(track, time, source.rotation_track_interpolate(source_track, sample))
				Animation.TYPE_SCALE_3D:
					clip.scale_track_insert_key(track, time, source.scale_track_interpolate(source_track, sample))
	if not apply_guard or skeleton == null:
		return clip
	apply_kinetic_torso(clip, skeleton)
	apply_grand_arm_sweep(clip, skeleton)
	return clip

# Add world-space torso coil, aerodynamic dash lean, and explosive waist-to-shoulder whip.
func apply_kinetic_torso(clip: Animation, skeleton: Skeleton3D) -> void:
	var spine_weights := {
		"Waist": Vector2(0.32, 0.34),
		"Spine01": Vector2(0.38, 0.36),
		"Spine02": Vector2(0.30, 0.30),
	}
	for bone_name: String in spine_weights:
		var bone_idx := skeleton.find_bone(bone_name)
		if bone_idx < 0:
			continue
		var track := find_rot_track(clip, bone_name)
		if track < 0:
			continue
		var rest_inv := skeleton.get_bone_global_rest(bone_idx).basis.inverse()
		var yaw_axis := (rest_inv * Vector3.UP).normalized()
		var pitch_axis := (rest_inv * Vector3.RIGHT).normalized()
		var weights: Vector2 = spine_weights[bone_name]
		for k in clip.track_get_key_count(track):
			var t := clip.track_get_key_time(track, k)
			var q: Quaternion = clip.track_get_key_value(track, k)
			# Coil left (+yaw) during windup/dash, then whip explosively right (-yaw) through the sweep.
			var coil := smoothstep(0.0, TRAVEL_START, t) * (1.0 - smoothstep(TRAVEL_END - 0.02, 0.33, t))
			var whip := smoothstep(TRAVEL_END - 0.01, 0.39, t) * (1.0 - smoothstep(0.56, DURATION, t))
			var yaw_rad := deg_to_rad(22.0 * coil - 32.0 * whip) * weights.x
			# Low aerodynamic forward lean during dash; lift open cleanly into the wide horizontal cut.
			var lean := smoothstep(0.01, TRAVEL_START + 0.03, t) * (1.0 - smoothstep(TRAVEL_END - 0.02, 0.36, t))
			var pitch_rad := deg_to_rad(-13.0 * lean) * weights.y
			var delta_q := Quaternion(yaw_axis, yaw_rad) * Quaternion(pitch_axis, pitch_rad)
			clip.track_set_key_value(track, k, (q * delta_q).normalized())

# Solve grand, wide-open full-arm swordmaster choreography in model space (character faces -Z).
func apply_grand_arm_sweep(clip: Animation, skeleton: Skeleton3D) -> void:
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

	# Target model-space directions across the 4 phases:
	# coil -> launch/dash -> explosive front cut -> full-extension wide follow-through -> zanshin hold -> recover
	var r_clav_keys := [
		[0.00, Vector3(0.95, 0.16, -0.26)],
		[0.08, Vector3(0.84, 0.08, -0.53)],
		[0.27, Vector3(0.82, 0.06, -0.57)],
		[0.34, Vector3(0.96, 0.14, -0.22)],
		[0.41, Vector3(0.93, 0.18, 0.30)],
		[0.56, Vector3(0.93, 0.16, 0.32)],
		[DURATION, Vector3(0.98, 0.16, 0.02)],
	]
	var r_upper_keys := [
		[0.00, Vector3(0.28, -0.42, -0.86)],
		[0.08, Vector3(-0.28, -0.46, -0.84)],
		[0.27, Vector3(-0.34, -0.44, -0.83)],
		[0.33, Vector3(0.32, -0.10, -0.94)],
		[0.39, Vector3(0.92, -0.02, -0.38)],
		[0.45, Vector3(0.86, 0.05, 0.50)],
		[0.56, Vector3(0.84, 0.03, 0.54)],
		[DURATION, Vector3(0.55, -0.58, -0.60)],
	]
	var r_fore_keys := [
		[0.00, Vector3(-0.18, -0.22, -0.96)],
		[0.08, Vector3(-0.88, -0.26, -0.40)],
		[0.27, Vector3(-0.90, -0.24, -0.36)],
		[0.33, Vector3(-0.04, -0.04, -0.99)],
		[0.39, Vector3(0.88, 0.02, -0.48)],
		[0.45, Vector3(0.76, 0.06, 0.65)],
		[0.56, Vector3(0.74, 0.04, 0.67)],
		[DURATION, Vector3(0.24, -0.26, -0.93)],
	]
	# Blade (+Z of R_Hand) starts drawn sweeping back-left, whips >210 deg across front to wide right-back!
	var blade_keys := [
		[0.00, Vector3(-0.55, 0.08, -0.83)],
		[0.08, Vector3(-0.62, 0.12, 0.77)],
		[0.27, Vector3(-0.66, 0.10, 0.74)],
		[0.31, Vector3(-0.86, 0.00, -0.50)],
		[0.35, Vector3(0.05, 0.02, -1.00)],
		[0.40, Vector3(0.94, 0.05, -0.34)],
		[0.45, Vector3(0.68, 0.08, 0.73)],
		[0.56, Vector3(0.64, 0.06, 0.76)],
		[DURATION, Vector3(0.18, 0.04, -0.98)],
	]
	# Left arm sweeps aerodynamically back-left during the dash, then opens wide as counterweight on the slash!
	var l_clav_keys := [
		[0.00, Vector3(-0.96, 0.16, 0.08)],
		[0.08, Vector3(-0.92, 0.12, 0.36)],
		[0.27, Vector3(-0.91, 0.12, 0.38)],
		[0.39, Vector3(-0.92, 0.18, 0.34)],
		[0.56, Vector3(-0.92, 0.16, 0.34)],
		[DURATION, Vector3(-0.98, 0.16, 0.02)],
	]
	var l_upper_keys := [
		[0.00, Vector3(-0.46, -0.62, 0.25)],
		[0.08, Vector3(-0.62, -0.38, 0.68)],
		[0.27, Vector3(-0.65, -0.34, 0.68)],
		[0.38, Vector3(-0.84, -0.24, 0.48)],
		[0.56, Vector3(-0.82, -0.28, 0.50)],
		[DURATION, Vector3(-0.42, -0.82, -0.38)],
	]
	var l_fore_keys := [
		[0.00, Vector3(-0.34, -0.45, 0.55)],
		[0.08, Vector3(-0.46, -0.22, 0.86)],
		[0.27, Vector3(-0.48, -0.20, 0.85)],
		[0.38, Vector3(-0.78, -0.18, 0.60)],
		[0.56, Vector3(-0.76, -0.22, 0.61)],
		[DURATION, Vector3(-0.24, -0.68, -0.69)],
	]

	var solved := {}
	for b in arm_bones:
		solved[b] = []

	for k in key_count:
		var t := times[k]
		var blend := smoothstep(0.0, 0.065, t) * (1.0 - smoothstep(0.58, DURATION, t))
		var spine_global := eval_bone_global_basis(clip, track_map, skeleton, "Spine02", t)

		# Right arm FK chain: R_Clavicle -> R_Upperarm -> R_Forearm -> R_Hand
		var r_clav_t := make_arm_basis(sample_dir_keys(r_clav_keys, t), Vector3.UP, false)
		var r_clav_local := blend_local_rot(clip, track_map["R_Clavicle"], t, spine_global, r_clav_t, blend)
		var r_clav_g := spine_global * Basis(r_clav_local)

		var r_up_t := make_arm_basis(sample_dir_keys(r_upper_keys, t), Vector3.UP, false)
		var r_up_local := blend_local_rot(clip, track_map["R_Upperarm"], t, r_clav_g, r_up_t, blend)
		var r_up_g := r_clav_g * Basis(r_up_local)

		var r_fore_t := make_arm_basis(sample_dir_keys(r_fore_keys, t), Vector3.UP, false)
		var r_fore_local := blend_local_rot(clip, track_map["R_Forearm"], t, r_up_g, r_fore_t, blend)
		var r_fore_g := r_up_g * Basis(r_fore_local)

		var r_hand_t := make_rhand_basis(sample_dir_keys(blade_keys, t), Vector3.UP)
		var r_hand_local := blend_local_rot(clip, track_map["R_Hand"], t, r_fore_g, r_hand_t, blend)

		# Left arm FK chain: L_Clavicle -> L_Upperarm -> L_Forearm
		var l_clav_t := make_arm_basis(sample_dir_keys(l_clav_keys, t), Vector3.UP, true)
		var l_clav_local := blend_local_rot(clip, track_map["L_Clavicle"], t, spine_global, l_clav_t, blend)
		var l_clav_g := spine_global * Basis(l_clav_local)

		var l_up_t := make_arm_basis(sample_dir_keys(l_upper_keys, t), Vector3.UP, true)
		var l_up_local := blend_local_rot(clip, track_map["L_Upperarm"], t, l_clav_g, l_up_t, blend)
		var l_up_g := l_clav_g * Basis(l_up_local)

		var l_fore_t := make_arm_basis(sample_dir_keys(l_fore_keys, t), Vector3.UP, true)
		var l_fore_local := blend_local_rot(clip, track_map["L_Forearm"], t, l_up_g, l_fore_t, blend)

		solved["R_Clavicle"].append(r_clav_local)
		solved["R_Upperarm"].append(r_up_local)
		solved["R_Forearm"].append(r_fore_local)
		solved["R_Hand"].append(r_hand_local)
		solved["L_Clavicle"].append(l_clav_local)
		solved["L_Upperarm"].append(l_up_local)
		solved["L_Forearm"].append(l_fore_local)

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

func find_rot_track(clip: Animation, bone_name: String) -> int:
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D and String(clip.track_get_path(t)).get_slice(":", 1) == bone_name:
			return t
	return -1

func eval_bone_global_basis(clip: Animation, track_map: Dictionary, skeleton: Skeleton3D, bone_name: String, time: float) -> Basis:
	var chain: Array[int] = []
	var idx := skeleton.find_bone(bone_name)
	while idx >= 0:
		chain.append(idx)
		idx = skeleton.get_bone_parent(idx)
	chain.reverse()
	var basis := Basis.IDENTITY
	for b in chain:
		var name := skeleton.get_bone_name(b)
		var q: Quaternion
		if track_map.has(name):
			q = clip.rotation_track_interpolate(track_map[name], time)
		else:
			q = skeleton.get_bone_rest(b).basis.get_rotation_quaternion()
		basis = basis * Basis(q)
	return basis.orthonormalized()

func blend_local_rot(clip: Animation, track: int, time: float, parent_global: Basis, target_global: Basis, weight: float) -> Quaternion:
	var src_q := clip.rotation_track_interpolate(track, time).normalized()
	var target_q := (parent_global.inverse() * target_global).orthonormalized().get_rotation_quaternion()
	if src_q.dot(target_q) < 0.0:
		target_q = -target_q
	return src_q.slerp(target_q, weight).normalized()

static func sample_dir_keys(keys: Array, time: float) -> Vector3:
	if time <= keys[0][0]:
		return (keys[0][1] as Vector3).normalized()
	for i in range(1, keys.size()):
		var t0: float = keys[i - 1][0]
		var t1: float = keys[i][0]
		if time <= t1:
			var w := smoothstep(t0, t1, time)
			var a := (keys[i - 1][1] as Vector3).normalized()
			var b := (keys[i][1] as Vector3).normalized()
			# Spherical interpolation around the sweeping arc so the blade never shrinks through origin.
			var dot := clampf(a.dot(b), -1.0, 1.0)
			if dot < -0.98:
				return a.lerp(Vector3.FORWARD, w).normalized()
			var theta := acos(dot)
			if theta < 0.001:
				return a
			var sin_t := sin(theta)
			return (a * (sin((1.0 - w) * theta) / sin_t) + b * (sin(w * theta) / sin_t)).normalized()
	return (keys[-1][1] as Vector3).normalized()

static func make_arm_basis(aim_y: Vector3, up_hint: Vector3, flip_x: bool) -> Basis:
	var y := aim_y.normalized()
	var ref := (-up_hint if flip_x else up_hint).slide(y)
	if ref.length_squared() < 0.001:
		ref = Vector3.BACK.slide(y)
	var x := ref.normalized()
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	return Basis(x, y, z)

static func make_rhand_basis(blade_z: Vector3, up_x: Vector3) -> Basis:
	var z := blade_z.normalized()
	var x := up_x.slide(z)
	if x.length_squared() < 0.001:
		x = Vector3.RIGHT.slide(z)
	x = x.normalized()
	var y := z.cross(x).normalized()
	x = y.cross(z).normalized()
	return Basis(x, y, z)

# Direction can be supplied by a recorded cast. Normal input uses the actor's facing.
func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, HIT_WINDOW, damage_multiplier, stagger, knockback, IMPACT_HOLD, THUNDER_TINT):
		return false
	impact_hold_remaining = 0.0
	impact_hold_used = false
	afterimage_timer = 0.0
	dash_fov_fired = false
	dash_start_pos = body.global_position
	scar_spawned = false
	effects.on_cast_start(body.global_position, direction)
	CombatSFX.play(self, &"dodge_qinggong", 1.16, -6.0, 0.03)
	return true

func travel_at(time: float) -> float:
	var phase := clampf(inverse_lerp(TRAVEL_START, TRAVEL_END, time), 0.0, 1.0)
	var gradual := phase * phase * (3.0 - 2.0 * phase)
	var burst := pow(phase, 4.0) * (5.0 - 4.0 * phase)
	return distance * lerpf(burst, gradual, 0.28)

func step(delta: float) -> void:
	var held := minf(impact_hold_remaining, delta)
	impact_hold_remaining -= held
	var next := minf(elapsed + delta - held, DURATION)
	var travel := travel_at(next) - travel_at(elapsed)
	var before := body.global_position
	# Use move_and_slide with constant floor speed so uneven stone tiles never truncate dash distance,
	# while still stopping cleanly against real walls and enemy hitboxes.
	var prev_mask := body.collision_mask
	var prev_const_speed := body.floor_constant_speed
	var prev_snap := body.floor_snap_length
	body.collision_mask = prev_mask | 4
	body.floor_constant_speed = true
	body.floor_snap_length = 0.30
	if travel > 0.0 and delta > 0.0:
		var speed := travel / delta
		body.velocity.x = direction.x * speed
		body.velocity.z = direction.z * speed
		body.velocity.y = -4.0 if body.is_on_floor() else body.velocity.y - 9.8 * delta
	else:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		body.velocity.y = -9.8 * delta if body.is_on_floor() else body.velocity.y - 9.8 * delta
	body.move_and_slide()
	body.collision_mask = prev_mask
	body.floor_constant_speed = prev_const_speed
	body.floor_snap_length = prev_snap
	body.velocity.x = 0.0
	body.velocity.z = 0.0

	var moved := before.distance_squared_to(body.global_position) > 0.0001 and travel > 0.0
	effects.set_wake(direction, moved)
	if moved:
		if not dash_fov_fired:
			dash_fov_fired = true
			if is_instance_valid(body.camera_rig) and body.camera_rig.has_method("impulse_fov"):
				body.camera_rig.impulse_fov(3.2, 0.09, 0.26)
		afterimage_timer -= delta
		if afterimage_timer <= 0.0:
			afterimage_timer = AFTERIMAGE_INTERVAL
			CombatVFX.spawn_afterimage(body.visual, body.get_parent(),
				Color(0.02, 0.10, 0.34), Color(0.28, 0.94, 1.0), 0.36, 3.6)
	if not scar_spawned and elapsed >= TRAVEL_END:
		scar_spawned = true
		effects.spawn_ground_scar(dash_start_pos, body.global_position, direction)
		CombatSFX.play(self, &"skill_dash_slash", 1.0, -1.5, 0.03)
	var step_time := next - elapsed
	if step_time > 0.0:
		advance_attack(step_time)
	effects.update_blade(elapsed < HIT_WINDOW.x, elapsed >= TRAVEL_END and elapsed < BLADE_TRAIL_END)
	effects.sample_sweep(step_time, direction)
	if elapsed >= DURATION:
		effects.set_wake(direction, false)
		effects.update_blade(false, false)
		end_cast()
		tree.advance(maxf(0.0, delta - held - step_time))

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	impact_hold_remaining = 0.0
	effects.set_wake(direction, false)
	effects.update_blade(false, false)
	if not preserve_momentum:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
	end_cast(true, fadeout_time)

func on_hit(target: Node3D, position: Vector3) -> void:
	if active and not impact_hold_used:
		impact_hold_used = true
		impact_hold_remaining = IMPACT_HOLD
	if active and is_instance_valid(body.camera_rig):
		if body.camera_rig.has_method("impulse_shake"):
			body.camera_rig.impulse_shake(0.58, 0.18, direction * 0.09, 0.65)
			body.camera_rig.impulse_fov(-1.8, 0.04, 0.18)
		elif body.camera_rig.has_method("dash_impact"):
			body.camera_rig.dash_impact()
	super.on_hit(target, position)
