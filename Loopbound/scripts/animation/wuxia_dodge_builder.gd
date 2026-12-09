extends RefCounted

# Builds 4 airy, flowing Wuxia Qinggong (轻功) glide-dodge animations on the 71-bone Ranger rig:
# - Uses direction-matched locomotion clips (Run / Back / Left / Right) blended smoothly with Idle
#   for light, buoyant footwork instead of a heavy crouched lunge.
# - Keeps spine poised and head calm/level (no excessive lean or crooked neck).
# - Choreographs continuous multi-beat flowing sword arcs + compact, natural tucked left hand.
static func build_clip(duration: float, skeleton: Skeleton3D, style := "forward") -> Animation:
	var idle_src := preload("res://assets/animations/Library_Idle.tres") as Animation
	var move_src: Animation
	# Hold a single clean open-stride glide stance (tiny 0.04 phase drift, zero running foot-churn!)
	# so the character skims smoothly over the ground like Wuxia Qinggong rather than jogging.
	var glide_phase_start := 0.83
	var glide_phase_end := 0.87
	var hip_glide_offset := -0.075
	match style:
		"back":
			move_src = preload("res://assets/animations/Library_Back.tres") as Animation
			glide_phase_start = 0.48
			glide_phase_end = 0.52
			hip_glide_offset = 0.015
		"left":
			move_src = preload("res://assets/animations/Library_Left.tres") as Animation
			glide_phase_start = 0.98
			glide_phase_end = 1.02
			hip_glide_offset = 0.010
		"right":
			move_src = preload("res://assets/animations/Library_Right.tres") as Animation
			glide_phase_start = 0.48
			glide_phase_end = 0.52
			hip_glide_offset = 0.010
		_:
			move_src = preload("res://assets/animations/Library_Run.tres") as Animation
			glide_phase_start = 0.83
			glide_phase_end = 0.87
			hip_glide_offset = -0.075

	var clip := Animation.new()
	clip.length = duration
	clip.loop_mode = Animation.LOOP_NONE

	var frame_count := maxi(24, int(ceil(duration * 60.0)) + 1)
	for src_track in move_src.get_track_count():
		var type := move_src.track_get_type(src_track)
		var path := move_src.track_get_path(src_track)
		var track := clip.add_track(type)
		clip.track_set_path(track, path)
		var bone := String(path).get_slice(":", 1)
		var idle_track := idle_src.find_track(path, type)

		for frame in range(frame_count):
			var time := minf(float(frame) / 60.0, duration)
			var p := time / duration
			# Subtle 4% drift across the single poised glide stance: opens cleanly, glides effortlessly, closes softly.
			var drift_u := smoothstep(0.08, 0.72, p)
			var move_t := fposmod(lerpf(glide_phase_start, glide_phase_end, drift_u), 1.0) * move_src.length
			var glide_weight := smoothstep(0.0, 0.14, p) * (1.0 - smoothstep(0.64, 0.96, p))

			match type:
				Animation.TYPE_POSITION_3D:
					var m_pos := move_src.position_track_interpolate(src_track, move_t)
					var pos := m_pos
					if idle_track >= 0:
						var i_pos := idle_src.position_track_interpolate(idle_track, 0.0)
						pos = i_pos.lerp(m_pos, glide_weight)
					if bone == "Hip":
						# Smooth buoyant skate-skim height envelope (zero bouncing/stomping).
						var skim_env := smoothstep(0.0, 0.14, p) * (1.0 - smoothstep(0.66, 0.96, p))
						var float_arc := sin(clampf(p / 0.78, 0.0, 1.0) * PI) * 0.022
						pos.y += hip_glide_offset * skim_env + float_arc
					clip.position_track_insert_key(track, time, pos)
				Animation.TYPE_ROTATION_3D:
					var m_rot := move_src.rotation_track_interpolate(src_track, move_t).normalized()
					var rot := m_rot
					if idle_track >= 0:
						var i_rot := idle_src.rotation_track_interpolate(idle_track, 0.0).normalized()
						if i_rot.dot(m_rot) < 0.0:
							m_rot = -m_rot
						rot = i_rot.slerp(m_rot, glide_weight).normalized()
					clip.rotation_track_insert_key(track, time, rot)
				Animation.TYPE_SCALE_3D:
					clip.scale_track_insert_key(track, time, move_src.scale_track_interpolate(src_track, move_t))

	if skeleton != null:
		apply_wuxia_torso(clip, skeleton, duration, style)
		apply_wuxia_arms(clip, skeleton, duration, style)
	return clip

static func apply_wuxia_torso(clip: Animation, skeleton: Skeleton3D, duration: float, style: String) -> void:
	# Poised, airy Wuxia spine with gentle, natural angles and calm level head.
	# (spine_yaw_deg, spine_pitch_deg, spine_roll_deg, neck_yaw_deg)
	var cfg := Vector4(-10.0, -10.0, 3.0, 8.0)
	var neck_pitch := 7.0
	match style:
		"back":
			# Faces forward the entire time: airy slight chest-lift & open shoulder, eyes calm straight ahead.
			cfg = Vector4(14.0, 7.0, -2.5, -11.0)
			neck_pitch = -4.0
		"left":
			# Gentle upright side-skim: soft counter-turn keeping eyes calmly toward the front battle.
			cfg = Vector4(-16.0, -6.0, 4.0, -10.0)
			neck_pitch = 4.0
		"right":
			# Gentle upright right-skim: soft counter-turn keeping eyes calmly toward the front battle.
			cfg = Vector4(16.0, -6.0, -4.0, 10.0)
			neck_pitch = 4.0
		_:
			# "forward": sleek poised forward glide.
			cfg = Vector4(-10.0, -10.0, 3.0, 8.0)
			neck_pitch = 7.0

	var spine_weights := {
		"Waist": Vector3(0.32, 0.34, 0.32),
		"Spine01": Vector3(0.38, 0.36, 0.38),
		"Spine02": Vector3(0.30, 0.30, 0.30),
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
		var roll_axis := (rest_inv * Vector3.BACK).normalized()
		var w: Vector3 = spine_weights[bone_name]
		for k in clip.track_get_key_count(track):
			var p := clip.track_get_key_time(track, k) / duration
			# Flowing breath wave: quick graceful entry -> subtle floating release -> calm settle.
			var glide := sin(clampf(p / 0.90, 0.0, 1.0) * PI)
			var flow := 0.85 + 0.15 * sin(p * PI * 2.0)
			var env := glide * flow
			var q: Quaternion = clip.track_get_key_value(track, k)
			var delta_q := (
				Quaternion(yaw_axis, deg_to_rad(cfg.x * env) * w.x)
				* Quaternion(pitch_axis, deg_to_rad(cfg.y * env) * w.y)
				* Quaternion(roll_axis, deg_to_rad(cfg.z * env) * w.z)
			)
			clip.track_set_key_value(track, k, (q * delta_q).normalized())

	var neck_idx := skeleton.find_bone("NeckTwist01")
	var neck_track := find_rot_track(clip, "NeckTwist01")
	if neck_idx >= 0 and neck_track >= 0:
		var rest_inv := skeleton.get_bone_global_rest(neck_idx).basis.inverse()
		var yaw_axis := (rest_inv * Vector3.UP).normalized()
		var pitch_axis := (rest_inv * Vector3.RIGHT).normalized()
		for k in clip.track_get_key_count(neck_track):
			var p := clip.track_get_key_time(neck_track, k) / duration
			var glide := sin(clampf(p / 0.90, 0.0, 1.0) * PI)
			var q: Quaternion = clip.track_get_key_value(neck_track, k)
			var delta_q := Quaternion(yaw_axis, deg_to_rad(cfg.w * glide)) * Quaternion(pitch_axis, deg_to_rad(neck_pitch * glide))
			clip.track_set_key_value(neck_track, k, (q * delta_q).normalized())

static func apply_wuxia_arms(clip: Animation, skeleton: Skeleton3D, duration: float, style: String) -> void:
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

	# Multi-beat continuous flowing choreography (push-off -> peak glide -> wind-sweep -> poised recovery).
	# Left arm always stays bent and naturally tucked near waist/ribs (never stiffly outstretched).
	var r_clav_a := Vector3(0.95, 0.14, 0.24)
	var r_clav_b := Vector3(0.92, 0.16, 0.34)
	var r_up_a := Vector3(0.36, -0.58, 0.73)
	var r_up_b := Vector3(0.42, -0.44, 0.79)
	var r_fore_a := Vector3(0.28, -0.36, 0.89)
	var r_fore_b := Vector3(0.32, -0.20, 0.92)
	var r_blade_a := Vector3(0.20, -0.22, 0.95)
	var r_blade_b := Vector3(0.24, 0.04, 0.97)
	var r_hand_up := Vector3(0.42, 0.90, 0.0)

	var l_clav_a := Vector3(-0.96, 0.10, 0.14)
	var l_clav_b := Vector3(-0.96, 0.08, 0.18)
	var l_up_a := Vector3(-0.32, -0.82, 0.47)
	var l_up_b := Vector3(-0.36, -0.86, 0.36)
	var l_fore_a := Vector3(0.56, 0.08, -0.82)
	var l_fore_b := Vector3(0.44, -0.24, -0.86)

	match style:
		"back":
			# Facing forward while skimming back: sword sweeps lightly across front-right in an airy guard arc,
			# then parts outward to the right side before settling down; left arm softly poised by waist.
			r_clav_a = Vector3(0.95, 0.16, -0.18)
			r_clav_b = Vector3(0.96, 0.14, 0.06)
			r_up_a = Vector3(0.46, -0.68, -0.57)
			r_up_b = Vector3(0.62, -0.72, -0.31)
			r_fore_a = Vector3(-0.14, -0.28, -0.95)
			r_fore_b = Vector3(0.42, -0.44, -0.79)
			r_blade_a = Vector3(-0.62, 0.32, -0.71)
			r_blade_b = Vector3(0.46, -0.14, -0.88)
			r_hand_up = Vector3(0.45, 0.88, -0.12)

			l_clav_a = Vector3(-0.96, 0.08, 0.10)
			l_clav_b = Vector3(-0.96, 0.08, 0.16)
			l_up_a = Vector3(-0.30, -0.88, 0.36)
			l_up_b = Vector3(-0.34, -0.90, 0.26)
			l_fore_a = Vector3(0.48, -0.16, -0.86)
			l_fore_b = Vector3(0.32, -0.46, -0.82)
		"left":
			# Airy left-glide: sword floats smoothly out to the trailing right wing in a light sweeping arc;
			# left arm folds softly near left ribs/waist.
			r_clav_a = Vector3(0.95, 0.12, 0.22)
			r_clav_b = Vector3(0.92, 0.16, 0.34)
			r_up_a = Vector3(0.56, -0.66, 0.50)
			r_up_b = Vector3(0.66, -0.46, 0.59)
			r_fore_a = Vector3(0.48, -0.44, 0.76)
			r_fore_b = Vector3(0.56, -0.18, 0.81)
			r_blade_a = Vector3(0.42, -0.32, 0.85)
			r_blade_b = Vector3(0.52, -0.02, 0.85)
			r_hand_up = Vector3(0.35, 0.93, 0.06)

			l_clav_a = Vector3(-0.95, 0.08, 0.16)
			l_clav_b = Vector3(-0.96, 0.08, 0.12)
			l_up_a = Vector3(-0.32, -0.84, 0.44)
			l_up_b = Vector3(-0.34, -0.88, 0.33)
			l_fore_a = Vector3(0.54, -0.04, -0.84)
			l_fore_b = Vector3(0.36, -0.34, -0.87)
		"right":
			# Airy right-glide: graceful cloud-hand sword sweep across the front-waist/chest to a poised mid-guard;
			# left arm rests compactly by left hip.
			r_clav_a = Vector3(0.94, 0.14, -0.24)
			r_clav_b = Vector3(0.96, 0.16, -0.08)
			r_up_a = Vector3(0.34, -0.74, -0.58)
			r_up_b = Vector3(0.54, -0.72, -0.43)
			r_fore_a = Vector3(-0.44, -0.16, -0.88)
			r_fore_b = Vector3(0.08, -0.28, -0.96)
			r_blade_a = Vector3(-0.76, 0.22, -0.61)
			r_blade_b = Vector3(-0.38, 0.36, -0.85)
			r_hand_up = Vector3(0.28, 0.94, 0.16)

			l_clav_a = Vector3(-0.95, 0.08, 0.18)
			l_clav_b = Vector3(-0.96, 0.08, 0.14)
			l_up_a = Vector3(-0.36, -0.82, 0.44)
			l_up_b = Vector3(-0.34, -0.88, 0.32)
			l_fore_a = Vector3(0.44, -0.22, -0.87)
			l_fore_b = Vector3(0.26, -0.48, -0.84)
		_:
			# "forward": swallow-wing trailing sword sweep lifting softly mid-glide, left arm folded calmly at ribs.
			r_clav_a = Vector3(0.95, 0.14, 0.24)
			r_clav_b = Vector3(0.92, 0.16, 0.34)
			r_up_a = Vector3(0.36, -0.58, 0.73)
			r_up_b = Vector3(0.42, -0.44, 0.79)
			r_fore_a = Vector3(0.28, -0.36, 0.89)
			r_fore_b = Vector3(0.32, -0.20, 0.92)
			r_blade_a = Vector3(0.20, -0.22, 0.95)
			r_blade_b = Vector3(0.24, 0.04, 0.97)
			r_hand_up = Vector3(0.42, 0.90, 0.0)

			l_clav_a = Vector3(-0.96, 0.10, 0.14)
			l_clav_b = Vector3(-0.96, 0.08, 0.18)
			l_up_a = Vector3(-0.32, -0.82, 0.47)
			l_up_b = Vector3(-0.36, -0.86, 0.36)
			l_fore_a = Vector3(0.56, 0.08, -0.82)
			l_fore_b = Vector3(0.44, -0.24, -0.86)

	var r_clav_keys := [
		[0.0, Vector3(0.96, 0.14, 0.04)],
		[duration * 0.20, r_clav_a],
		[duration * 0.54, r_clav_b],
		[duration * 0.84, Vector3(0.96, 0.14, 0.08)],
		[duration, Vector3(0.97, 0.15, 0.04)],
	]
	var r_upper_keys := [
		[0.0, Vector3(0.28, -0.94, 0.18)],
		[duration * 0.20, r_up_a],
		[duration * 0.54, r_up_b],
		[duration * 0.84, Vector3(0.32, -0.90, 0.26)],
		[duration, Vector3(0.28, -0.94, 0.18)],
	]
	var r_fore_keys := [
		[0.0, Vector3(0.22, -0.86, 0.46)],
		[duration * 0.20, r_fore_a],
		[duration * 0.54, r_fore_b],
		[duration * 0.84, Vector3(0.26, -0.84, 0.46)],
		[duration, Vector3(0.22, -0.86, 0.46)],
	]
	var r_blade_keys := [
		[0.0, Vector3(0.24, -0.46, -0.85)],
		[duration * 0.20, r_blade_a],
		[duration * 0.54, r_blade_b],
		[duration * 0.84, Vector3(0.26, -0.44, -0.86)],
		[duration, Vector3(0.24, -0.46, -0.85)],
	]
	var l_clav_keys := [
		[0.0, Vector3(-0.96, 0.10, 0.04)],
		[duration * 0.20, l_clav_a],
		[duration * 0.56, l_clav_b],
		[duration, Vector3(-0.96, 0.12, 0.0)],
	]
	var l_upper_keys := [
		[0.0, Vector3(-0.26, -0.94, 0.16)],
		[duration * 0.20, l_up_a],
		[duration * 0.56, l_up_b],
		[duration, Vector3(-0.26, -0.94, 0.16)],
	]
	var l_fore_keys := [
		[0.0, Vector3(-0.14, -0.86, -0.48)],
		[duration * 0.20, l_fore_a],
		[duration * 0.56, l_fore_b],
		[duration, Vector3(-0.14, -0.86, -0.48)],
	]

	var solved := {}
	for b in arm_bones:
		solved[b] = []
	for k in key_count:
		var t := times[k]
		var p := t / duration
		var blend := smoothstep(0.0, 0.10, p) * (1.0 - smoothstep(0.74, 0.98, p))
		var spine_global := eval_bone_global_basis(clip, track_map, skeleton, "Spine02", t)

		var r_clav_t := make_arm_basis(sample_dir_keys(r_clav_keys, t), Vector3.UP, false)
		var r_clav_local := blend_local_rot(clip, track_map["R_Clavicle"], t, spine_global, r_clav_t, blend)
		var r_clav_g := spine_global * Basis(r_clav_local)

		var r_up_t := make_arm_basis(sample_dir_keys(r_upper_keys, t), Vector3.UP, false)
		var r_up_local := blend_local_rot(clip, track_map["R_Upperarm"], t, r_clav_g, r_up_t, blend)
		var r_up_g := r_clav_g * Basis(r_up_local)

		var r_fore_t := make_arm_basis(sample_dir_keys(r_fore_keys, t), Vector3.UP, false)
		var r_fore_local := blend_local_rot(clip, track_map["R_Forearm"], t, r_up_g, r_fore_t, blend)
		var r_fore_g := r_up_g * Basis(r_fore_local)

		var r_hand_t := make_rhand_basis(sample_dir_keys(r_blade_keys, t), r_hand_up)
		var r_hand_local := blend_local_rot(clip, track_map["R_Hand"], t, r_fore_g, r_hand_t, blend)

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

static func find_rot_track(clip: Animation, bone_name: String) -> int:
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D and String(clip.track_get_path(t)).get_slice(":", 1) == bone_name:
			return t
	return -1

static func eval_bone_global_basis(clip: Animation, track_map: Dictionary, skeleton: Skeleton3D, bone_name: String, time: float) -> Basis:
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

static func blend_local_rot(clip: Animation, track: int, time: float, parent_global: Basis, target_global: Basis, weight: float) -> Quaternion:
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
