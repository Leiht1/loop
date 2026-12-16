extends RefCounted
## 长刀（太刀风格）4 段大弧度游走横扫普攻动画编排与取消窗口配置。
## 源动作均取自 Mixamo 成品动捕并已重定向至 xianxia_hero.glb 骨架（纯关键帧重定时采样，绝不硬拗骨骼）：
##   - Stage 0 顺步平撩 (150°): 原 clip 0.50..1.00s (Stable_Sword_Inward_Slash)  -> 0.00..0.52s
##   - Stage 1 反手大横扫 (220°): 原 clip 0.00..0.50s (Stable_Sword_Outward_Slash) -> 0.52..1.06s
##   - Stage 2 旋身回环斩 (360°): 原 clip 1.00..1.70s (Great_Sword_High_Spin_Attack) -> 1.06..1.78s
##   - Stage 3 纳刀弧月斩 (1.5x): 原 clip 1.70..2.70s (Sword_And_Shield_Attack)   -> 1.78..2.78s

const CancelProfile = preload("res://scripts/combat/action_cancel_profile.gd")

const SWING_ENDS := [0.52, 1.06, 1.78, 2.78]
const HIT_WINDOWS := [
	Vector2(0.12, 0.36),
	Vector2(0.64, 0.90),
	Vector2(1.26, 1.60),
	Vector2(1.98, 2.34),
]
const DAMAGE_MULTIPLIERS := [1.0, 1.15, 1.35, 1.7]
const HITSTOPS := [0.040, 0.045, 0.055, 0.070]
const ARC_ANGLES_DEG := [150.0, 220.0, 360.0, 165.0]
const BLADE_LENGTH_SCALES := [1.06, 1.14, 1.20, 1.50]

const COMBO_TAIL_BLEND := 0.24
const SAMPLE_FPS := 30.0

## 各段输出时间窗与原始 long_blade_katana_combo.tres 的采样映射
const STAGE_SEGMENTS := [
	{"dst_start": 0.00, "dst_end": 0.52, "src_start": 0.50, "src_end": 1.00},
	{"dst_start": 0.52, "dst_end": 1.06, "src_start": 0.00, "src_end": 0.50},
	{"dst_start": 1.06, "dst_end": 1.78, "src_start": 1.00, "src_end": 1.70},
	{"dst_start": 1.78, "dst_end": 2.78, "src_start": 1.70, "src_end": 2.70},
]

const STAGE_TRANSITION_BLEND := 0.045

static func build_cancel_profiles() -> Array[Resource]:
	# 灵动游走太刀取消窗口：无需依赖 allow_hit_confirm_cancel，任意段挥砍后均可较早取消接闪避或 Q 居合；
	# 收招后摇开放 move_cancel_at，支持 WASD 软取消并保留滑步惯性不刹死
	return [
		CancelProfile.create(0.18, 0.20, 0.34, 0.38, false, Vector2.ZERO), # 第 1 段：顺步平撩 (0.52s)
		CancelProfile.create(0.20, 0.22, 0.36, 0.40, false, Vector2.ZERO), # 第 2 段：反手大横扫 (0.54s)
		CancelProfile.create(0.32, 0.34, 0.52, 0.56, false, Vector2.ZERO), # 第 3 段：旋身回环斩 (0.72s)
		CancelProfile.create(0.38, 0.40, INF,  0.58, false, Vector2.ZERO), # 第 4 段：纳刀弧月斩 (1.00s)
	]

static func build_combo_clip(base_combo: Animation, idle: Animation) -> Animation:
	if base_combo == null:
		return null
	var total_length := float(SWING_ENDS[SWING_ENDS.size() - 1])
	var clip := Animation.new()
	clip.resource_name = "LongBlade_4Hit_Sweep"
	clip.length = total_length
	clip.loop_mode = Animation.LOOP_NONE

	var sample_times := _build_sample_times(total_length)
	for t_idx in range(base_combo.get_track_count()):
		var t_type := base_combo.track_get_type(t_idx)
		if t_type != Animation.TYPE_POSITION_3D and t_type != Animation.TYPE_ROTATION_3D and t_type != Animation.TYPE_SCALE_3D:
			continue
		var new_idx := clip.add_track(t_type)
		clip.track_set_path(new_idx, base_combo.track_get_path(t_idx))
		clip.track_set_interpolation_type(new_idx, base_combo.track_get_interpolation_type(t_idx))

		var prev_q := Quaternion.IDENTITY
		var has_prev_q := false
		for dst_t: float in sample_times:
			var seg_idx := _find_segment_index(dst_t)
			var seg: Dictionary = STAGE_SEGMENTS[seg_idx]
			var seg_u := clampf(
				(dst_t - float(seg["dst_start"])) / maxf(float(seg["dst_end"]) - float(seg["dst_start"]), 0.001),
				0.0,
				1.0
			)
			var src_t := lerpf(float(seg["src_start"]), float(seg["src_end"]), seg_u)

			# 段间起手极短时间窗与上一段尾姿平滑插值，避免段切瞬跳同时不扭曲核心挥刀帧
			var seg_elapsed := dst_t - float(seg["dst_start"])
			var blend_prev := 0.0
			var prev_src_t := 0.0
			if seg_idx > 0 and seg_elapsed < STAGE_TRANSITION_BLEND:
				var prev_seg: Dictionary = STAGE_SEGMENTS[seg_idx - 1]
				prev_src_t = float(prev_seg["src_end"])
				var u_b := clampf(seg_elapsed / STAGE_TRANSITION_BLEND, 0.0, 1.0)
				blend_prev = 1.0 - (u_b * u_b * (3.0 - 2.0 * u_b))

			if t_type == Animation.TYPE_POSITION_3D:
				var p: Vector3 = base_combo.position_track_interpolate(t_idx, src_t)
				if blend_prev > 0.001:
					var prev_p: Vector3 = base_combo.position_track_interpolate(t_idx, prev_src_t)
					p = p.lerp(prev_p, blend_prev)
				clip.position_track_insert_key(new_idx, dst_t, p)
			elif t_type == Animation.TYPE_ROTATION_3D:
				var q: Quaternion = base_combo.rotation_track_interpolate(t_idx, src_t).normalized()
				if blend_prev > 0.001:
					var prev_seg_q: Quaternion = base_combo.rotation_track_interpolate(t_idx, prev_src_t).normalized()
					if q.dot(prev_seg_q) < 0.0:
						prev_seg_q = -prev_seg_q
					q = q.slerp(prev_seg_q, blend_prev).normalized()
				if has_prev_q and prev_q.dot(q) < 0.0:
					q = -q
				clip.rotation_track_insert_key(new_idx, dst_t, q)
				prev_q = q
				has_prev_q = true
			elif t_type == Animation.TYPE_SCALE_3D:
				var s: Vector3 = base_combo.scale_track_interpolate(t_idx, src_t)
				if blend_prev > 0.001:
					var prev_s: Vector3 = base_combo.scale_track_interpolate(t_idx, prev_src_t)
					s = s.lerp(prev_s, blend_prev)
				clip.scale_track_insert_key(new_idx, dst_t, s)

	if idle != null:
		_blend_tail_to_idle(clip, idle, COMBO_TAIL_BLEND)
	return clip

static func _build_sample_times(total_length: float) -> Array[float]:
	var times: Array[float] = []
	var steps := int(round(total_length * SAMPLE_FPS))
	for i in range(steps + 1):
		times.append(minf(float(i) / SAMPLE_FPS, total_length))
	# 确保每个段边界点精确落在采样序列中，方便 seek 零偏移对齐
	for boundary: float in SWING_ENDS:
		var exists := false
		for t in times:
			if absf(t - boundary) < 0.002:
				exists = true
				break
		if not exists:
			times.append(boundary)
	times.sort()
	return times

static func _find_segment_index(dst_t: float) -> int:
	for i in range(STAGE_SEGMENTS.size()):
		var seg: Dictionary = STAGE_SEGMENTS[i]
		if dst_t < float(seg["dst_end"]) - 0.0005 or i == STAGE_SEGMENTS.size() - 1:
			return i
	return STAGE_SEGMENTS.size() - 1

static func _blend_tail_to_idle(clip: Animation, idle: Animation, tail_duration: float) -> void:
	var length := clip.length
	if length <= tail_duration + 0.05:
		return
	var blend_start := length - tail_duration
	for t in clip.get_track_count():
		var ttype := clip.track_get_type(t)
		if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
			continue
		var track_path := clip.track_get_path(t)
		var idle_track := idle.find_track(track_path, ttype)
		if idle_track < 0 or idle.track_get_key_count(idle_track) <= 0:
			continue
		var key_count := clip.track_get_key_count(t)
		if key_count < 2:
			continue
		if ttype == Animation.TYPE_ROTATION_3D:
			var idle_q: Quaternion = idle.track_get_key_value(idle_track, 0).normalized()
			var prev_q: Quaternion = clip.track_get_key_value(t, 0).normalized()
			for k in key_count:
				var kt := clip.track_get_key_time(t, k)
				var q: Quaternion = clip.track_get_key_value(t, k).normalized()
				if kt >= blend_start:
					var u := clampf((kt - blend_start) / tail_duration, 0.0, 1.0)
					var w := u * u * (3.0 - 2.0 * u)
					var target_q := idle_q if q.dot(idle_q) >= 0.0 else -idle_q
					q = q.slerp(target_q, w).normalized()
				if k > 0 and prev_q.dot(q) < 0.0:
					q = -q
				clip.track_set_key_value(t, k, q)
				prev_q = q
		else:
			var idle_p: Vector3 = idle.track_get_key_value(idle_track, 0)
			for k in key_count:
				var kt := clip.track_get_key_time(t, k)
				if kt >= blend_start:
					var u := clampf((kt - blend_start) / tail_duration, 0.0, 1.0)
					var w := u * u * (3.0 - 2.0 * u)
					var p: Vector3 = clip.track_get_key_value(t, k)
					clip.track_set_key_value(t, k, p.lerp(idle_p, w))
