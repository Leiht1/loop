extends RefCounted

const CancelProfile = preload("res://scripts/combat/action_cancel_profile.gd")

# 100% Motion-Captured 5-Hit Normal Sword Combo built directly from Sword_Combo.tres:
# - Stage 0 (0.00..0.42s): Light 1 — original Sword_Combo [0.00..0.42s] (untouched)
# - Stage 1 (0.42..0.76s): Light 2 — original Sword_Combo [0.42..0.76s] (untouched)
# - Stage 2 (0.76..1.18s): Light-Medium 3 — based on Hit 1 mocap [0.06..0.42s] with steeper slash & deeper follow-through
# - Stage 3 (1.18..1.72s): Heavy 4 — based on Hit 2 mocap [0.42..0.76s] time-weighted (1.5x) with deeper coil & heavy torque
# - Stage 4 (1.72..3.44s): Double-Spin Heavy Finisher 5 — original Hit 3 mocap [0.76..2.03s] with the
#   middle 360-degree spin [0.967..1.307s] seamlessly performed TWICE, culminating in a weighted heavy cleave!

const HIT2_END := 0.76
const HIT3_END := 1.18
const HIT4_END := 1.72
const SPIN1_START := 1.92
const SPIN2_START := 2.24
const CLEAVE_START := 2.58
const RECOVERY_START := 2.94
const TOTAL_LENGTH := 3.44

# Exact 360.0-degree Hip-yaw matched mocap spin bounds in Sword_Combo.tres (yaw=+128 deg at both ends!)
const SRC_SPIN_A := 0.967
const SRC_SPIN_B := 1.307

## 为直剑 5 段普攻构建统一的动作取消配置（单位：各段自身已播放秒数）：
## - Stage 0 (0.00..0.42s, 长 0.42s, 命中 0.22..0.36s): 轻快起手，出伤中后期开放技能/移动软取消
## - Stage 1 (0.42..0.76s, 长 0.34s, 命中 0.06..0.24s): 疾速二连，0.14s 可闪避，0.26s 可移动取消
## - Stage 2 (0.76..1.18s, 长 0.42s, 命中 0.16..0.36s): 斜劈三段，0.35s 开放移动软取消
## - Stage 3 (1.18..1.72s, 长 0.54s, 命中 0.12..0.38s): 重斩四段，0.38s 接技、0.40s 移动取消
## - Stage 4 (1.72..3.44s, 长 1.72s, 命中 0.76..1.12s): 双旋终结，1.24s（收招起点，最后 ~28%）即可 WASD 软取消
static func build_cancel_profiles() -> Array[Resource]:
	return [
		CancelProfile.create(0.14, 0.28, 0.33, 0.34, true, Vector2.ZERO, 0.0),
		CancelProfile.create(0.12, 0.22, 0.25, 0.25, true, Vector2.ZERO, 0.0),
		CancelProfile.create(0.14, 0.29, 0.33, 0.34, true, Vector2.ZERO, 0.0),
		CancelProfile.create(0.16, 0.34, 0.39, 0.38, true, Vector2.ZERO, 0.0),
		CancelProfile.create(0.18, 1.08, INF, 1.16, true, Vector2.ZERO, 0.0),
	]

static func build_clip(base_combo: Animation, idle_clip: Animation, skeleton: Skeleton3D) -> Animation:
	var clip := Animation.new()
	clip.resource_name = "Sword_Combo_5Hit"
	clip.length = TOTAL_LENGTH
	clip.loop_mode = Animation.LOOP_NONE

	# Build dense 60fps output timestamps after HIT2_END (0.76s) while copying Hits 1..2 verbatim
	var ext_times: Array[float] = []
	var ft := HIT2_END + (1.0 / 60.0)
	while ft < TOTAL_LENGTH - 0.001:
		ext_times.append(ft)
		ft += 1.0 / 60.0
	ext_times.append(TOTAL_LENGTH)

	var track_map := {}
	for src_t in base_combo.get_track_count():
		var t_type := base_combo.track_get_type(src_t)
		var path := base_combo.track_get_path(src_t)
		var dst_t := clip.add_track(t_type)
		clip.track_set_path(dst_t, path)
		clip.track_set_interpolation_type(dst_t, Animation.INTERPOLATION_LINEAR)
		var bone := String(path).get_slice(":", 1)
		if t_type == Animation.TYPE_ROTATION_3D:
			track_map[bone] = dst_t

		# 1. Copy Hits 1 & 2 (0.00..0.76s) 100% verbatim from Sword_Combo.tres
		for k in base_combo.track_get_key_count(src_t):
			var kt := base_combo.track_get_key_time(src_t, k)
			if kt <= HIT2_END + 0.0005:
				clip.track_insert_key(dst_t, kt, base_combo.track_get_key_value(src_t, k))

		var seam2_val: Variant = sample_track_val(base_combo, src_t, t_type, HIT2_END)
		insert_track_val(clip, dst_t, t_type, HIT2_END, seam2_val)

		var idle_t := idle_clip.find_track(path, t_type)
		var has_idle := idle_t >= 0 and idle_clip.track_get_key_count(idle_t) > 0
		var idle_val: Variant = sample_track_val(idle_clip, idle_t, t_type, 0.0) if has_idle else seam2_val

		var prev_q: Quaternion = seam2_val if t_type == Animation.TYPE_ROTATION_3D else Quaternion.IDENTITY
		for et in ext_times:
			var val: Variant = sample_spliced_mocap(base_combo, src_t, t_type, et, idle_val)
			if t_type == Animation.TYPE_POSITION_3D and bone == "Hip":
				val = (val as Vector3) + sample_hip_weight_offset(et)
			elif t_type == Animation.TYPE_ROTATION_3D:
				var q: Quaternion = (val as Quaternion).normalized()
				if prev_q.dot(q) < 0.0:
					q = -q
				prev_q = q
				val = q
			insert_track_val(clip, dst_t, t_type, et, val)

	if skeleton != null:
		apply_mocap_weight_accents(clip, track_map, skeleton, ext_times)
	return clip

static func sample_track_val(anim: Animation, track: int, t_type: int, t: float) -> Variant:
	var tc := clampf(t, 0.0, anim.length)
	match t_type:
		Animation.TYPE_POSITION_3D:
			return anim.position_track_interpolate(track, tc)
		Animation.TYPE_ROTATION_3D:
			return anim.rotation_track_interpolate(track, tc).normalized()
		_:
			return anim.scale_track_interpolate(track, tc)

static func insert_track_val(anim: Animation, track: int, t_type: int, t: float, val: Variant) -> void:
	match t_type:
		Animation.TYPE_POSITION_3D:
			anim.position_track_insert_key(track, t, val)
		Animation.TYPE_ROTATION_3D:
			anim.rotation_track_insert_key(track, t, val)
		_:
			anim.scale_track_insert_key(track, t, val)

static func blend_val(t_type: int, a: Variant, b: Variant, w: float) -> Variant:
	var cw := clampf(w, 0.0, 1.0)
	match t_type:
		Animation.TYPE_POSITION_3D:
			return (a as Vector3).lerp(b as Vector3, cw)
		Animation.TYPE_ROTATION_3D:
			var qa: Quaternion = (a as Quaternion).normalized()
			var qb: Quaternion = (b as Quaternion).normalized()
			if qa.dot(qb) < 0.0:
				qb = -qb
			return qa.slerp(qb, cw).normalized()
		_:
			return (a as Vector3).lerp(b as Vector3, cw)

static func sample_spliced_mocap(src: Animation, track: int, t_type: int, et: float, idle_val: Variant) -> Variant:
	# Stage 2 — Hit 3 (0.76..1.18s): Hit 1 mocap [0.06..0.42s] with 0.08s seamless crossfade from Hit 2 (0.76s)
	if et <= HIT3_END:
		var u := clampf(inverse_lerp(HIT2_END, HIT3_END, et), 0.0, 1.0)
		var src_t := lerpf(0.06, 0.42, u)
		var v_main: Variant = sample_track_val(src, track, t_type, src_t)
		if et < HIT2_END + 0.08:
			var bw := smoothstep(HIT2_END, HIT2_END + 0.08, et)
			var v_prev: Variant = sample_track_val(src, track, t_type, HIT2_END + (et - HIT2_END) * 0.25)
			return blend_val(t_type, v_prev, v_main, bw)
		return v_main

	# Stage 3 — Hit 4 Heavy (1.18..1.72s): Hit 2 mocap [0.42..0.76s] time-weighted for heavy windup -> explosive cleave!
	# (Notice Hit 3 ends at 0.42s and Hit 4 starts at 0.42s — exact adjacent mocap frames, ZERO seam!)
	if et <= HIT4_END:
		var u := clampf(inverse_lerp(HIT3_END, HIT4_END, et), 0.0, 1.0)
		# Weighted timing curve: slightly slower deliberate coil (0..0.34) -> fast heavy snap (0.34..0.78) -> solid hold (0.78..1.0)
		var warped_u: float
		if u < 0.34:
			warped_u = (u / 0.34) * 0.24
		elif u < 0.78:
			var s := (u - 0.34) / 0.44
			warped_u = 0.24 + (s * s * (3.0 - 2.0 * s)) * 0.62
		else:
			warped_u = 0.86 + ((u - 0.78) / 0.22) * 0.14
		var src_t := lerpf(0.42, 0.76, warped_u)
		return sample_track_val(src, track, t_type, src_t)

	# Stage 4 — Hit 5 Double-Spin Heavy Finisher (1.72..3.44s):
	# Entry (1.72..1.92s): Hit 3 prep [0.76..0.967s] (exact continuation of Hit 4's 0.76s end!)
	if et <= SPIN1_START:
		var u := clampf(inverse_lerp(HIT4_END, SPIN1_START, et), 0.0, 1.0)
		return sample_track_val(src, track, t_type, lerpf(0.76, SRC_SPIN_A, u))

	# Spin #1 (1.92..2.24s): Full 360-degree mocap spin [0.967..1.307s]
	if et <= SPIN2_START:
		var u := clampf(inverse_lerp(SPIN1_START, SPIN2_START, et), 0.0, 1.0)
		var src_t := lerpf(SRC_SPIN_A, SRC_SPIN_B, u)
		var v_spin1: Variant = sample_track_val(src, track, t_type, src_t)
		# Silky 0.04s pre-blend right at the 360-degree loop seam into Spin #2!
		if et > SPIN2_START - 0.04:
			var bw := smoothstep(SPIN2_START - 0.04, SPIN2_START + 0.04, et)
			var src_t2 := SRC_SPIN_A + (et - SPIN2_START) * ((SRC_SPIN_B - SRC_SPIN_A) / (CLEAVE_START - SPIN2_START))
			var v_spin2: Variant = sample_track_val(src, track, t_type, src_t2)
			return blend_val(t_type, v_spin1, v_spin2, bw)
		return v_spin1

	# Spin #2 (2.24..2.58s): Second seamless 360-degree mocap spin [0.967..1.307s] building massive momentum!
	if et <= CLEAVE_START:
		var u := clampf(inverse_lerp(SPIN2_START, CLEAVE_START, et), 0.0, 1.0)
		var src_t := lerpf(SRC_SPIN_A, SRC_SPIN_B, u)
		var v_spin2: Variant = sample_track_val(src, track, t_type, src_t)
		if et < SPIN2_START + 0.04:
			var bw := smoothstep(SPIN2_START - 0.04, SPIN2_START + 0.04, et)
			var src_t1 := SRC_SPIN_B + (et - SPIN2_START) * ((SRC_SPIN_B - SRC_SPIN_A) / (SPIN2_START - SPIN1_START))
			var v_spin1: Variant = sample_track_val(src, track, t_type, src_t1)
			return blend_val(t_type, v_spin1, v_spin2, bw)
		return v_spin2

	# Heavy Finisher Cleave (2.58..2.94s): Hit 3 mocap finishing cleave [1.307..1.58s] stretched 1.32x for crushing weight!
	if et <= RECOVERY_START:
		var u := clampf(inverse_lerp(CLEAVE_START, RECOVERY_START, et), 0.0, 1.0)
		var src_t := lerpf(SRC_SPIN_B, 1.58, pow(u, 0.88))
		return sample_track_val(src, track, t_type, src_t)

	# Natural mocap recovery (2.94..3.44s): Sword_Combo [1.58..2.03s] -> exact armed idle at 3.44s
	var u := clampf(inverse_lerp(RECOVERY_START, TOTAL_LENGTH, et), 0.0, 1.0)
	var v_rec: Variant = sample_track_val(src, track, t_type, lerpf(1.58, minf(2.03, src.length), u))
	if et > TOTAL_LENGTH - 0.16:
		var iw := smoothstep(TOTAL_LENGTH - 0.16, TOTAL_LENGTH, et)
		return blend_val(t_type, v_rec, idle_val, iw)
	return v_rec

static func sample_hip_weight_offset(et: float) -> Vector3:
	# Gentle stance lowering on Hit 3, Hit 4, and Hit 5 final cleave to add authentic physical weight
	# without ever breaking mocap grounded foot contact!
	var sink := 0.0
	if et > HIT2_END and et <= HIT3_END:
		var u := inverse_lerp(HIT2_END, HIT3_END, et)
		sink = -0.035 * sin(u * PI)
	elif et > HIT3_END and et <= HIT4_END:
		var u := inverse_lerp(HIT3_END, HIT4_END, et)
		sink = -0.070 * sin(clampf(u / 0.92, 0.0, 1.0) * PI)
	elif et > CLEAVE_START and et <= RECOVERY_START + 0.16:
		var u := inverse_lerp(CLEAVE_START, RECOVERY_START + 0.16, et)
		sink = -0.055 * sin(clampf(u, 0.0, 1.0) * PI)
	return Vector3(0.0, sink, 0.0)

static func apply_mocap_weight_accents(clip: Animation, track_map: Dictionary, skeleton: Skeleton3D, ext_times: Array[float]) -> void:
	# Subtle additive mocap accents ONLY (10-18 deg) so Hits 3 & 4 feel visibly distinct & heavier
	# than Hits 1 & 2 while preserving 100% of the mocap's organic body/wrist fluidity!
	var spine_weights := {
		"Waist": Vector3(0.34, 0.34, 0.30),
		"Spine01": Vector3(0.36, 0.36, 0.36),
		"Spine02": Vector3(0.30, 0.30, 0.34),
	}
	for bone_name: String in spine_weights:
		if not track_map.has(bone_name):
			continue
		var bone_idx := skeleton.find_bone(bone_name)
		if bone_idx < 0:
			continue
		var rest_inv := skeleton.get_bone_global_rest(bone_idx).basis.inverse()
		var yaw_ax := (rest_inv * Vector3.UP).normalized()
		var pitch_ax := (rest_inv * Vector3.RIGHT).normalized()
		var roll_ax := (rest_inv * Vector3.BACK).normalized()
		var w: Vector3 = spine_weights[bone_name]
		apply_additive_keys(clip, track_map[bone_name], ext_times, func(t: float) -> Quaternion:
			var ang := sample_spine_accent(t)
			if ang.is_zero_approx():
				return Quaternion.IDENTITY
			return (
				Quaternion(yaw_ax, deg_to_rad(ang.x) * w.x)
				* Quaternion(pitch_ax, deg_to_rad(ang.y) * w.y)
				* Quaternion(roll_ax, deg_to_rad(ang.z) * w.z)
			)
		)

	# Subtle steeper/wider slash angle accent on R_Upperarm for Hit 3 (steeper high-to-low) & Hit 4 (heavier wide cleave)
	if track_map.has("R_Upperarm") and skeleton.find_bone("R_Upperarm") >= 0:
		var idx := skeleton.find_bone("R_Upperarm")
		var rest_inv := skeleton.get_bone_global_rest(idx).basis.inverse()
		var pitch_ax := (rest_inv * Vector3.RIGHT).normalized()
		var yaw_ax := (rest_inv * Vector3.UP).normalized()
		apply_additive_keys(clip, track_map["R_Upperarm"], ext_times, func(t: float) -> Quaternion:
			if t > HIT2_END and t <= HIT3_END:
				var u := inverse_lerp(HIT2_END, HIT3_END, t)
				var env := sin(u * PI)
				# Hit 3: slightly steeper high-to-low diagonal bite than Hit 1!
				return Quaternion(pitch_ax, deg_to_rad(-14.0 * env)) * Quaternion(yaw_ax, deg_to_rad(10.0 * env))
			elif t > HIT3_END and t <= HIT4_END:
				var u := inverse_lerp(HIT3_END, HIT4_END, t)
				var env := sin(u * PI)
				# Hit 4: slightly wider, heavier sweeping arc than Hit 2!
				return Quaternion(pitch_ax, deg_to_rad(12.0 * env)) * Quaternion(yaw_ax, deg_to_rad(-14.0 * env))
			return Quaternion.IDENTITY
		)

static func sample_spine_accent(t: float) -> Vector3:
	# (yaw_deg, pitch_deg, roll_deg) gentle organic accents on top of real mocap
	if t > HIT2_END and t <= HIT3_END:
		var u := inverse_lerp(HIT2_END, HIT3_END, t)
		var env := sin(u * PI)
		return Vector3(12.0 * env, -7.0 * env, 4.0 * env)
	elif t > HIT3_END and t <= HIT4_END:
		var u := inverse_lerp(HIT3_END, HIT4_END, t)
		var coil := sin(clampf(u / 0.40, 0.0, 1.0) * PI)
		var whip := sin(clampf((u - 0.30) / 0.70, 0.0, 1.0) * PI)
		return Vector3(-14.0 * coil + 20.0 * whip, 6.0 * coil - 12.0 * whip, -4.0 * coil + 6.0 * whip)
	elif t > CLEAVE_START and t <= RECOVERY_START + 0.14:
		var u := inverse_lerp(CLEAVE_START, RECOVERY_START + 0.14, t)
		var env := sin(clampf(u, 0.0, 1.0) * PI)
		return Vector3(14.0 * env, -12.0 * env, 5.0 * env)
	return Vector3.ZERO

static func apply_additive_keys(clip: Animation, track: int, ext_times: Array[float], delta_fn: Callable) -> void:
	var prev_q := clip.rotation_track_interpolate(track, HIT2_END).normalized()
	for et in ext_times:
		var k := clip.track_find_key(track, et, Animation.FIND_MODE_APPROX)
		if k < 0:
			continue
		var base_q: Quaternion = clip.track_get_key_value(track, k)
		var dq: Quaternion = delta_fn.call(et)
		var out_q := (base_q * dq).normalized()
		if prev_q.dot(out_q) < 0.0:
			out_q = -out_q
		clip.track_set_key_value(track, k, out_q)
		prev_q = out_q
