extends RefCounted
## 长刀（太刀风格）4 段灵动普攻与闪避派生（疾风斩）动画编排与取消窗口配置。
## 源动作均取自 Mixamo 并重定向至 xianxia_hero.glb 骨架：
##   - Stage 0 拔刀横斩: Stable_Sword_Outward_Slash -> long_blade_slash_1.glb (0.00..0.50s)
##   - Stage 1 反手斜撩: Stable_Sword_Inward_Slash  -> long_blade_slash_2.glb (0.50..1.00s)
##   - Stage 2 旋身大横扫: Great_Sword_High_Spin_Attack -> long_blade_slash_3.glb (1.00..1.70s)
##   - Stage 3 居合收尾斩: Sword_And_Shield_Attack  -> long_blade_slash_4.glb (1.70..2.70s)
##   - 闪避派生 疾风斩: Stable_Sword_Outward_Slash (提速紧缩) -> long_blade_gale_slash.glb (0.00..0.50s)

const CancelProfile = preload("res://scripts/combat/action_cancel_profile.gd")

const SWING_ENDS := [0.50, 1.00, 1.70, 2.70]
const HIT_WINDOWS := [
	Vector2(0.14, 0.36),
	Vector2(0.64, 0.90),
	Vector2(1.26, 1.58),
	Vector2(1.92, 2.26),
]
const DAMAGE_MULTIPLIERS := [1.0, 1.1, 1.4, 1.8]
const HITSTOPS := [0.045, 0.050, 0.060, 0.075]

const COMBO_TAIL_BLEND := 0.24
const DODGE_ATTACK_TAIL_BLEND := 0.12

static func build_cancel_profiles() -> Array[Resource]:
	# 灵动太刀取消窗口：无需依赖 allow_hit_confirm_cancel，挥空/命中均可较早闪避与技能取消，收招支持丝滑移动软取消
	return [
		CancelProfile.create(0.22, 0.24, 0.34, 0.38, false, Vector2.ZERO), # 第 1 段：拔刀横斩 (0.50s)
		CancelProfile.create(0.24, 0.26, 0.36, 0.40, false, Vector2.ZERO), # 第 2 段：反手斜撩 (0.50s)
		CancelProfile.create(0.38, 0.40, 0.54, 0.58, false, Vector2.ZERO), # 第 3 段：旋身大横扫 (0.70s)
		CancelProfile.create(0.44, 0.46, INF,  0.60, false, Vector2.ZERO), # 第 4 段：居合收尾斩 (1.00s)
	]

static func build_dodge_attack_cancel_profile() -> Resource:
	# 疾风斩 (0.50s)：快速向前突进横扫，早期即可衔接闪避/Q居合/普攻起手或移动软取消
	return CancelProfile.create(0.24, 0.26, 0.30, 0.34, false, Vector2.ZERO)

static func build_combo_clip(base_combo: Animation, idle: Animation) -> Animation:
	if base_combo == null:
		return null
	var clip := base_combo.duplicate() as Animation
	clip.loop_mode = Animation.LOOP_NONE
	if idle != null:
		_blend_tail_to_idle(clip, idle, COMBO_TAIL_BLEND)
	return clip

static func build_dodge_attack_clip(base_clip: Animation, idle: Animation) -> Animation:
	if base_clip == null:
		return null
	var clip := base_clip.duplicate() as Animation
	clip.loop_mode = Animation.LOOP_NONE
	if idle != null:
		_blend_tail_to_idle(clip, idle, DODGE_ATTACK_TAIL_BLEND)
	return clip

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
