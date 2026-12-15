extends Node

const CANCEL_CROSSFADE_MIN := 0.08
const CANCEL_CROSSFADE_MAX := 0.12
const CANCEL_TO_LOCOMOTION_XFADE := 0.10
const CANCEL_TO_DODGE_XFADE := 0.08

@export var animation_tree: AnimationTree
@export var blend_parameter := "parameters/locomotion/blend_position"
@export var idle_look_delay := 5.0
var idle_elapsed := 0.0
var state := "idle"
var motion_direction := Vector2.ZERO
var fast_strafe := false
var blended_direction := Vector2.ZERO
var motion_rate := 1.0
var last_cancel_fadeout := 0.0

func apply_cancel_fadeout(node_name: String, fadeout_time := CANCEL_TO_LOCOMOTION_XFADE) -> void:
	if not is_instance_valid(animation_tree):
		return
	var clamped := clampf(fadeout_time, CANCEL_CROSSFADE_MIN, CANCEL_CROSSFADE_MAX)
	last_cancel_fadeout = clamped
	var graph := animation_tree.tree_root as AnimationNodeBlendTree
	if graph != null and graph.has_node(node_name):
		var shot := graph.get_node(node_name) as AnimationNodeOneShot
		if shot != null:
			shot.fadeout_time = clamped
	animation_tree.set("parameters/%s/request" % node_name, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)

func prime_locomotion_blend(target_motion: Vector2, speed: float) -> void:
	motion_direction = target_motion
	state = "idle" if speed < 0.1 else ("run" if motion_direction.y > 2.3 and not fast_strafe else "walk")
	if not is_instance_valid(animation_tree):
		return
	var target := motion_direction if speed >= 0.1 else Vector2.ZERO
	if fast_strafe:
		target = target.limit_length(2.0)
	# 预混底层走跑混合空间，使 0.08s~0.12s 短 Cross-fade 直接过渡到对应步态而非回弹 Idle
	blended_direction = blended_direction.lerp(target, 0.45)
	animation_tree.set(blend_parameter, blended_direction)
	idle_elapsed = 0.0
	animation_tree.set("parameters/idle_variation/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)

func update_motion(speed: float, delta: float) -> void:
	state = "idle" if speed < 0.1 else ("run" if motion_direction.y > 2.3 and not fast_strafe else "walk")
	if is_instance_valid(animation_tree):
		var target := motion_direction if speed >= 0.1 else Vector2.ZERO
		if fast_strafe:
			target = target.limit_length(2.0)
		blended_direction = blended_direction.lerp(target, 1.0 - exp(-14.0 * delta))
		animation_tree.set(blend_parameter, blended_direction)
		var target_rate := 1.0
		if speed >= 0.1:
			var run_ratio := clampf((target.y - 2.0) * 0.5, 0.0, 1.0)
			var strafe_ratio := clampf(absf(target.x) * 0.5, 0.0, 1.0)
			target_rate = lerpf(1.06, 1.12, run_ratio)
			if run_ratio < 0.1:
				target_rate = lerpf(target_rate, 1.04, strafe_ratio)
		motion_rate = lerpf(motion_rate, target_rate, 1.0 - exp(-14.0 * delta))
		animation_tree.set("parameters/motion_rate/scale", motion_rate)
		if speed >= 0.1:
			idle_elapsed = 0.0
			animation_tree.set("parameters/idle_variation/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
		elif animation_tree.get("parameters/idle_variation/active") or animation_tree.get("parameters/evasion/active"):
			idle_elapsed = 0.0
		else:
			idle_elapsed += delta
			if idle_elapsed >= idle_look_delay:
				idle_elapsed = 0.0
				animation_tree.set("parameters/idle_variation/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_dodge(direction_name := "forward") -> void:
	idle_elapsed = 0.0
	animation_tree.set("parameters/idle_variation/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	animation_tree.set("parameters/dodge_dir/transition_request", direction_name)
	animation_tree.set("parameters/evasion/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
