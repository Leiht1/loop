extends "res://scripts/combat/active_sword_skill.gd"

const ACTION := "dash_slash"
const DURATION := 0.78
const TRAVEL_START := 0.10
const TRAVEL_END := 0.32
const HIT_WINDOW := Vector2(0.35, 0.49)
const BLADE_TRAIL_END := 0.58
const IMPACT_HOLD := 0.055

var impact_hold_remaining := 0.0
var impact_hold_used := false

@export_range(2.5, 4.5, 0.1) var distance := 4.5
@export_range(1.5, 2.0, 0.05) var damage_multiplier := 1.8
@export_range(0.0, 6.0, 0.1) var cooldown := 0.0

func install(owner_combat: Node, clips: AnimationPlayer) -> void:
	var source := preload("res://assets/animations/DashSlashBake.glb").instantiate()
	var source_player := source.get_node("AnimationPlayer") as AnimationPlayer
	var source_clip := source_player.get_animation(source_player.get_animation_list()[0])
	var clip := build_clip(source_clip)
	source.free()
	install_skill(owner_combat, clips, clip, ACTION, "combat", Vector2(0.08, 0.20),
		preload("res://scripts/combat/dash_slash_effects.gd"))

# Sample the loaded sword pose, the sweep, and its follow-through from the source.
# Skipping the source's opening arm swing keeps the blade drawn back through travel.
func build_clip(source: Animation, apply_guard := true) -> Animation:
	var clip := Animation.new()
	clip.length = DURATION
	var marks := [Vector2(0.0, 0.65), Vector2(TRAVEL_START, 0.69),
		Vector2(TRAVEL_END, 0.70), Vector2(0.47, 0.86), Vector2(DURATION, 1.0)]
	for source_track in source.get_track_count():
		var type := source.track_get_type(source_track)
		var track := clip.add_track(type)
		clip.track_set_path(track, source.track_get_path(source_track))
		for frame in range(48):
			var time := minf(frame / 60.0, DURATION)
			var phase := 1.0
			for i in range(1, marks.size()):
				if time <= marks[i].x:
					phase = remap(time, marks[i - 1].x, marks[i].x, marks[i - 1].y, marks[i].y)
					break
			var bone := String(source.track_get_path(track)).get_slice(":", 1)
			# Keep the planted lunge through contact; give the upper body room to swing.
			if bone in ["Root", "Hip", "Pelvis"] or bone.contains("Thigh") or bone.contains("Calf") or bone.ends_with("Foot") or bone.ends_with("ToeBase"):
				if time >= TRAVEL_END:
					phase = lerpf(0.70, 1.0, smoothstep(0.52, DURATION, time))
			var sample := phase * source.length
			match type:
				Animation.TYPE_POSITION_3D:
					clip.position_track_insert_key(track, time, source.position_track_interpolate(source_track, sample))
				Animation.TYPE_ROTATION_3D:
					clip.rotation_track_insert_key(track, time, source.rotation_track_interpolate(source_track, sample))
				Animation.TYPE_SCALE_3D:
					clip.scale_track_insert_key(track, time, source.scale_track_interpolate(source_track, sample))
	if not apply_guard:
		return clip
	var guard := preload("res://assets/animations/DashSlashCrossGuard.tres")
	for i in guard.get_track_count():
		var track := clip.find_track(guard.track_get_path(i), Animation.TYPE_ROTATION_3D)
		for key in guard.track_get_key_count(i):
			clip.rotation_track_insert_key(track, guard.track_get_key_time(i, key), guard.track_get_key_value(i, key))
	# Retime all tracks together so the shoulder, elbow and blade keep their spacing.
	for track in clip.get_track_count():
		var keys: Array[Vector2] = []
		var values: Array = []
		for key in clip.track_get_key_count(track):
			keys.append(Vector2(strike_time(clip.track_get_key_time(track, key)),
				clip.track_get_key_transition(track, key)))
			values.append(clip.track_get_key_value(track, key))
		for key in range(keys.size() - 1, -1, -1):
			clip.track_remove_key(track, key)
		for key in keys.size():
			clip.track_insert_key(track, keys[key].x, values[key], keys[key].y)
	return clip

func strike_time(pose_time: float) -> float:
	var timing: Array[Vector2] = [Vector2(0.32, 0.32), Vector2(0.37, 0.36),
		Vector2(0.46, 0.41), Vector2(0.52, 0.46), Vector2(0.66, 0.66)]
	for i in range(1, timing.size()):
		var a := timing[i - 1]
		var b := timing[i]
		if pose_time >= a.x and pose_time <= b.x:
			return remap(pose_time, a.x, b.x, a.y, b.y)
	return pose_time

# Direction can be supplied by a recorded cast. Normal input uses the actor's facing.
func try_cast(facing: Vector3) -> bool:
	if not begin_cast(facing, cooldown, HIT_WINDOW, damage_multiplier):
		return false
	impact_hold_remaining = 0.0
	impact_hold_used = false
	return true

func travel_at(time: float) -> float:
	var phase := clampf(inverse_lerp(TRAVEL_START, TRAVEL_END, time), 0.0, 1.0)
	# Velocity peaks late in the step and returns to zero at the plant.
	var gradual := phase * phase * (3.0 - 2.0 * phase)
	var burst := pow(phase, 5.0) * (6.0 - 5.0 * phase)
	return distance * lerpf(burst, gradual, 2.0 / 7.0)

func step(delta: float) -> void:
	var held := minf(impact_hold_remaining, delta)
	impact_hold_remaining -= held
	var next := minf(elapsed + delta - held, DURATION)
	var travel := travel_at(next) - travel_at(elapsed)
	var before := body.global_position
	var mask := body.collision_mask
	body.collision_mask = mask | 4
	if travel > 0.0:
		body.move_and_collide(direction * travel)
	body.collision_mask = mask
	body.velocity.x = 0.0
	body.velocity.z = 0.0
	body.velocity.y = -9.8 * delta if body.is_on_floor() else body.velocity.y - 9.8 * delta
	body.move_and_slide()
	effects.set_wake(direction, before.distance_squared_to(body.global_position) > 0.0001 and travel > 0.0)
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

func on_hit(target: Node3D, position: Vector3) -> void:
	if active and not impact_hold_used:
		impact_hold_used = true
		impact_hold_remaining = IMPACT_HOLD
	if active and is_instance_valid(body.camera_rig) and body.camera_rig.has_method("dash_impact"):
		body.camera_rig.dash_impact()
	super.on_hit(target, position)
