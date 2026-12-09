extends Node
const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")
const SWING_ENDS := [0.42, 0.76, 2.16]
const HIT_WINDOWS := [Vector2(0.22, 0.36), Vector2(0.48, 0.66), Vector2(1.23, 1.46)]
const SKILL_BUFFER_TIME := 0.22
const LIGHT_STAGGER := [0.14, 0.16, 0.26]
const LIGHT_KNOCKBACK := [0.65, 0.85, 1.65]
const LIGHT_HITSTOP := [0.028, 0.032, 0.052]
const LIGHT_PLAYER_HITSTOP := [0.020, 0.024, 0.040]
const LIGHT_LUNGE_WINDOWS := [Vector2(0.04, 0.19), Vector2(0.03, 0.17), Vector2(0.14, 0.38)]
const LIGHT_LUNGE_SPEEDS := [1.45, 1.75, 2.35]
const LIGHT_TINTS := [Color(0.86, 0.94, 1.0), Color(0.82, 0.93, 1.0), Color(0.74, 0.92, 1.0)]

@export var dodge_cancel_time := 0.18
@export var combo_grace_time := 0.35
@export var dodge_attack_buffer_time := 0.28
var tree: AnimationTree
var dash_slash: Node
var spin_slash: Node
var energy_thrust: Node
var frost_sword_rain: Node
var buffered_attack := false
var buffered_dodge_attack := false
var buffered_skill: Node
var combo_grace_remaining := 0.0
var dodge_preserves_combo := false
var swing_started_at := 0.0
var light_hitstop_remaining := 0.0
var light_hitstop_used := false
var weapon: Node3D
var skeleton: Skeleton3D
var controller: CharacterBody3D

func _ready() -> void:
	controller = get_parent()
	skeleton = controller.visual.find_children("*", "Skeleton3D", true, false)[0]
	var attachment := BoneAttachment3D.new()
	attachment.name = "RightHandWeaponSocket"
	attachment.bone_name = "R_Hand"
	assert(skeleton.find_bone(attachment.bone_name) >= 0)
	skeleton.add_child(attachment)
	weapon = Node3D.new()
	weapon.name = "StraightSword"
	weapon.set_script(preload("res://scripts/combat/weapon.gd"))
	attachment.add_child(weapon)
	# +Z points toward the thumb. Keep the blade centered in the palm pocket with a natural handshake cant.
	weapon.position = Vector3(-0.032, 0.070, -0.015)
	# Roll around the grip axis so the cutting edge aligns with wrist flexion and cants ~12 deg along the forearm.
	weapon.basis = Basis(Vector3.RIGHT, deg_to_rad(78.0)) * Basis(Vector3.UP, PI / 2.0)
	weapon.add_child(preload("res://scenes/test/straight_sword_model.tscn").instantiate())
	install_attack()
	weapon.add_child(preload("res://scripts/combat/sword_feedback.gd").new())
	weapon.hit_confirmed.connect(on_weapon_hit_confirmed)
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_J
		InputMap.action_add_event("attack", key)
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", mouse)

func on_weapon_hit_confirmed(_pos: Vector3) -> void:
	if weapon.attack_owner != null:
		return
	var stage := clampi(weapon.combo_index, 0, 2)
	if not light_hitstop_used:
		light_hitstop_used = true
		light_hitstop_remaining = LIGHT_PLAYER_HITSTOP[stage]
	if DisplayServer.get_name() != "headless" and is_instance_valid(controller.camera_rig):
		if controller.camera_rig.has_method("impulse_shake"):
			var forward: Vector3 = -controller.visual.global_basis.z
			controller.camera_rig.impulse_shake(
				0.15 + stage * 0.06,
				0.09 + stage * 0.02,
				forward * (0.024 + stage * 0.012),
				0.18 + stage * 0.10
			)

func get_light_lunge_velocity() -> Vector3:
	if not weapon.attacking or weapon.attack_owner != null:
		return Vector3.ZERO
	if dash_slash.active or spin_slash.active or energy_thrust.active or frost_sword_rain.active:
		return Vector3.ZERO
	var stage := clampi(weapon.combo_index, 0, 2)
	var stage_elapsed: float = float(weapon.elapsed) - swing_started_at
	var window: Vector2 = LIGHT_LUNGE_WINDOWS[stage]
	if stage_elapsed < window.x or stage_elapsed > window.y:
		return Vector3.ZERO
	var t := inverse_lerp(window.x, window.y, stage_elapsed)
	var envelope := sin(clampf(t, 0.0, 1.0) * PI)
	var forward: Vector3 = -controller.visual.global_basis.z
	forward.y = 0.0
	return forward.normalized() * (LIGHT_LUNGE_SPEEDS[stage] * envelope)

func install_attack() -> void:
	tree = controller.animation_driver.animation_tree
	var clips := tree.get_node(tree.anim_player) as AnimationPlayer
	clips.get_animation_library("").add_animation("sword_light_cut", preload("res://assets/animations/sword_light_cut_legacy.tres"))
	var playback := preload("res://assets/animations/Sword_Combo.tres").duplicate(true) as Animation
	# Solve exact model-space right-arm pose for idle/look_around:
	# relaxed shoulder at right hip, straight anatomical wrist (forearm ~86 deg to blade), blade angled ~28 deg downward-forward.
	for idle_name in ["idle", "look_around"]:
		apply_armed_right_pose(clips.get_animation(idle_name),
			Vector3(0.28, -0.94, 0.18),
			Vector3(0.22, -0.86, 0.46),
			Vector3(0.24, -0.46, -0.85),
			Vector3(0.94, 0.30, 0.11),
			0.88)
	var idle := clips.get_animation("idle")
	playback.length = 2.16
	for t in range(playback.get_track_count()):
		var idle_track := idle.find_track(playback.track_get_path(t), playback.track_get_type(t))
		if idle_track >= 0 and idle.track_get_key_count(idle_track) > 0:
			playback.track_insert_key(t, 2.16, idle.track_get_key_value(idle_track, 0))
	clips.get_animation_library("").add_animation("Sword_Combo_Playback", playback)
	dash_slash = preload("res://scripts/combat/dash_slash.gd").new()
	dash_slash.name = "DashSlash"
	add_child(dash_slash)
	# Keep the armed right arm natural and clear of the legs during locomotion:
	# walking/strafing holds the poised low carry with gentle stride rhythm;
	# sprinting sweeps the sword sleekly back behind the right hip in Wuxia style.
	var neutral := clips.get_animation("idle")
	for clip_name in ["walk", "walk_left", "walk_right", "walk_back"]:
		var clip := clips.get_animation(clip_name)
		for t in range(clip.get_track_count()):
			if clip.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var bone := String(clip.track_get_path(t)).get_slice(":", 1)
			if bone not in ["R_Upperarm", "R_Forearm", "R_Hand"]:
				continue
			var base_track := neutral.find_track(clip.track_get_path(t), Animation.TYPE_ROTATION_3D)
			if base_track < 0:
				continue
			var base: Quaternion = neutral.track_get_key_value(base_track, 0)
			for k in range(clip.track_get_key_count(t)):
				var source: Quaternion = clip.track_get_key_value(t, k)
				clip.track_set_key_value(t, k, base.slerp(source, 0.22).normalized())
	apply_armed_right_pose(clips.get_animation("run"),
		Vector3(0.36, -0.58, 0.73),
		Vector3(0.26, -0.36, 0.90),
		Vector3(0.18, -0.20, 0.96),
		Vector3(0.45, 0.89, 0.0),
		0.80)
	var graph := tree.tree_root as AnimationNodeBlendTree
	var attack := AnimationNodeAnimation.new()
	attack.animation = "Sword_Combo_Playback"
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.04
	shot.fadeout_time = 0.16
	graph.add_node("light_attack", attack)
	graph.add_node("combat_seek", AnimationNodeTimeSeek.new())
	graph.add_node("combat_speed", AnimationNodeTimeScale.new())
	graph.add_node("combat", shot)
	graph.disconnect_node("output", 0)
	graph.connect_node("combat", 0, "evasion")
	graph.connect_node("combat_seek", 0, "light_attack")
	graph.connect_node("combat_speed", 0, "combat_seek")
	graph.connect_node("combat", 1, "combat_speed")
	graph.connect_node("output", 0, "combat")
	dash_slash.install(self, clips)
	spin_slash = preload("res://scripts/combat/spin_slash.gd").new()
	spin_slash.name = "SpinSlash"
	add_child(spin_slash)
	spin_slash.install(self, clips)
	energy_thrust = preload("res://scripts/combat/energy_thrust.gd").new()
	energy_thrust.name = "EnergyThrust"
	add_child(energy_thrust)
	energy_thrust.install(self, clips)
	frost_sword_rain = preload("res://scripts/combat/frost_sword_rain.gd").new()
	frost_sword_rain.name = "FrostSwordRain"
	add_child(frost_sword_rain)
	frost_sword_rain.install(self, clips)
	apply_grip(clips)
	# Advance the combat pose and blade query on the same physics clock.
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func apply_armed_right_pose(clip: Animation, upper_dir: Vector3, fore_dir: Vector3,
		blade_dir: Vector3, hand_up_x: Vector3, blend: float) -> void:
	if clip == null or skeleton == null:
		return
	var track_map := {}
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			track_map[String(clip.track_get_path(t)).get_slice(":", 1)] = t
	for b in ["R_Upperarm", "R_Forearm", "R_Hand"]:
		if not track_map.has(b) or skeleton.find_bone(b) < 0:
			return
	var ref_track: int = track_map["R_Upperarm"]
	var key_count := clip.track_get_key_count(ref_track)
	var times: Array[float] = []
	for k in key_count:
		times.append(clip.track_get_key_time(ref_track, k))
	var solved := {"R_Upperarm": [], "R_Forearm": [], "R_Hand": []}
	var up_t := WuxiaDodgeBuilder.make_arm_basis(upper_dir, Vector3.UP, false)
	var fore_t := WuxiaDodgeBuilder.make_arm_basis(fore_dir, Vector3.UP, false)
	var hand_t := WuxiaDodgeBuilder.make_rhand_basis(blade_dir, hand_up_x)
	for k in key_count:
		var t := times[k]
		var clav_g := WuxiaDodgeBuilder.eval_bone_global_basis(clip, track_map, skeleton, "R_Clavicle", t)
		var up_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Upperarm"], t, clav_g, up_t, blend)
		var up_g := clav_g * Basis(up_local)
		var fore_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Forearm"], t, up_g, fore_t, blend)
		var fore_g := up_g * Basis(fore_local)
		var hand_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Hand"], t, fore_g, hand_t, blend)
		solved["R_Upperarm"].append(up_local)
		solved["R_Forearm"].append(fore_local)
		solved["R_Hand"].append(hand_local)
	for b in ["R_Upperarm", "R_Forearm", "R_Hand"]:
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

func update_skill_input() -> void:
	for skill: Node in [dash_slash, spin_slash, energy_thrust, frost_sword_rain]:
		if Input.is_action_just_pressed(skill.action):
			request_skill(skill)
			break
	if buffered_skill != null and not controller.dodging and can_chain_skill():
		var skill := buffered_skill
		buffered_skill = null
		if controller.is_on_floor() and skill.cooldown_remaining <= 0.0:
			if weapon.attacking:
				finish()
			skill.try_cast(-controller.visual.global_basis.z)

func request_skill(skill: Node) -> void:
	if skill.cooldown_remaining > 0.0 or not controller.is_on_floor():
		return
	if controller.dodging:
		if controller.dodge_elapsed >= controller.DODGE_DURATION - dodge_attack_buffer_time:
			buffered_dodge_attack = false
			buffered_skill = skill
	elif can_chain_skill():
		buffered_skill = skill
	elif weapon.attacking and not dash_slash.active and not spin_slash.active and not energy_thrust.active and not frost_sword_rain.active:
		if HIT_WINDOWS[weapon.combo_index].y - weapon.elapsed <= SKILL_BUFFER_TIME:
			buffered_skill = skill
			buffered_attack = false

func can_chain_skill() -> bool:
	if dash_slash.active or spin_slash.active or energy_thrust.active or frost_sword_rain.active:
		return false
	return not weapon.attacking or weapon.elapsed >= HIT_WINDOWS[weapon.combo_index].y

func apply_grip(clips: AnimationPlayer) -> void:
	var hand_rest := skeleton.get_bone_global_rest(skeleton.find_bone("R_Hand")).basis
	var rotations := {}
	for finger in ["Index", "Middle", "Ring", "Little", "Thumb"]:
		for segment in range(3):
			var digit := "R_%s%02d" % [finger, segment + 1]
			var bone := skeleton.find_bone(digit)
			var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
			var hand_to_digit := skeleton.get_bone_global_rest(bone).basis.inverse() * hand_rest
			var curl := [56.0, 78.0, 45.0]
			var axis := Vector3.BACK
			if finger == "Thumb":
				curl = [42.0, 30.0, 26.0]
				axis = Vector3(-0.65, 0.0, 0.75).normalized()
			rotations[digit] = rest * Quaternion((hand_to_digit * axis).normalized(), deg_to_rad(curl[segment]))
	for clip_name in clips.get_animation_list():
		var clip := clips.get_animation(clip_name)
		for track in range(clip.get_track_count()):
			var digit := String(clip.track_get_path(track)).get_slice(":", 1)
			if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and rotations.has(digit):
				for key in range(clip.track_get_key_count(track)):
					clip.track_set_key_value(track, key, rotations[digit])

func orient_for_light_swing() -> void:
	if Input.is_key_pressed(KEY_ALT) or controller.camera_rig == null:
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	if input.length_squared() > 0.04:
		var aim_dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, controller.camera_rig.rotation.y)
		controller.visual.rotation.y = atan2(-aim_dir.x, -aim_dir.z)

func begin_light_stage(stage: int, start_time := 0.0) -> void:
	light_hitstop_used = false
	light_hitstop_remaining = 0.0
	orient_for_light_swing()
	weapon.begin(
		stage,
		HIT_WINDOWS[stage],
		start_time,
		1.0,
		null,
		LIGHT_STAGGER[stage],
		LIGHT_KNOCKBACK[stage],
		LIGHT_HITSTOP[stage],
		LIGHT_TINTS[stage]
	)

func begin() -> void:
	if dash_slash.active or spin_slash.active or energy_thrust.active or frost_sword_rain.active:
		return
	if controller.dodging:
		if controller.dodge_elapsed >= controller.DODGE_DURATION - dodge_attack_buffer_time:
			buffered_dodge_attack = true
			buffered_skill = null
		return
	if not controller.is_on_floor():
		return
	if weapon.attacking:
		if weapon.combo_index < SWING_ENDS.size() - 1:
			buffered_attack = true
			buffered_skill = null
		return
	var stage: int = weapon.combo_index + 1 if combo_grace_remaining > 0.0 else 0
	buffered_dodge_attack = false
	buffered_skill = null
	combo_grace_remaining = 0.0
	swing_started_at = SWING_ENDS[stage - 1] if stage > 0 else 0.0
	tree.set("parameters/idle_variation/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	tree.set("parameters/combat_speed/scale", 1.0)
	tree.set("parameters/combat/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	tree.set("parameters/combat_seek/seek_request", swing_started_at)
	tree.advance(0.0)
	begin_light_stage(stage, swing_started_at)

func finish() -> void:
	buffered_attack = false
	buffered_dodge_attack = false
	buffered_skill = null
	combo_grace_remaining = 0.0
	dodge_preserves_combo = false
	light_hitstop_remaining = 0.0
	light_hitstop_used = false
	tree.set("parameters/combat_speed/scale", 0.0)
	tree.set("parameters/combat/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	weapon.finish()

func cancel_for_dodge() -> void:
	buffered_skill = null
	if frost_sword_rain.active:
		frost_sword_rain.cancel()
		return
	if energy_thrust.active:
		energy_thrust.cancel()
		return
	if spin_slash.active:
		spin_slash.cancel()
		return
	var can_continue: bool = weapon.combo_index < SWING_ENDS.size() - 1 and (
		weapon.attacking or combo_grace_remaining > 0.0)
	finish()
	dodge_preserves_combo = can_continue

func _physics_process(delta: float) -> void:
	dash_slash.tick_cooldown(delta)
	spin_slash.tick_cooldown(delta)
	energy_thrust.tick_cooldown(delta)
	frost_sword_rain.tick_cooldown(delta)
	if frost_sword_rain.active:
		frost_sword_rain.step(delta)
		return
	if energy_thrust.active:
		energy_thrust.step(delta)
		return
	if spin_slash.active:
		spin_slash.step(delta)
		return
	if dash_slash.active:
		dash_slash.step(delta)
		return
	combo_grace_remaining = maxf(0.0, combo_grace_remaining - delta)
	if dodge_preserves_combo and not controller.dodging:
		dodge_preserves_combo = false
		combo_grace_remaining = combo_grace_time
	if buffered_dodge_attack and not controller.dodging:
		buffered_dodge_attack = false
		begin()
	elif Input.is_action_just_pressed("attack"):
		begin()
	if not weapon.attacking:
		tree.advance(delta)
		return
	var held := minf(light_hitstop_remaining, delta)
	light_hitstop_remaining -= held
	var step_delta := delta - held
	if step_delta <= 0.0:
		return
	var stage: int = weapon.combo_index
	var remaining: float = SWING_ENDS[stage] - weapon.elapsed
	var attack_delta := minf(remaining, step_delta)
	tree.advance(attack_delta)
	weapon.sample(attack_delta)
	if remaining <= step_delta:
		if buffered_attack:
			buffered_attack = false
			swing_started_at = SWING_ENDS[stage]
			begin_light_stage(stage + 1)
		else:
			finish()
			if stage < SWING_ENDS.size() - 1:
				combo_grace_remaining = combo_grace_time - (step_delta - attack_delta)
		var leftover := step_delta - attack_delta
		if leftover > 0.0:
			tree.advance(leftover)
			if weapon.attacking:
				weapon.sample(leftover)
