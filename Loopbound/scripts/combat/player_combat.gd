extends Node
const SWING_ENDS := [0.42, 0.76, 2.16]
const HIT_WINDOWS := [Vector2(0.22, 0.36), Vector2(0.48, 0.66), Vector2(1.23, 1.46)]
const SKILL_BUFFER_TIME := 0.22

@export var dodge_cancel_time := 0.18
@export var combo_grace_time := 0.35
@export var dodge_attack_buffer_time := 0.38
var tree: AnimationTree
var dash_slash: Node
var spin_slash: Node
var energy_thrust: Node
var buffered_attack := false
var buffered_dodge_attack := false
var buffered_skill: Node
var combo_grace_remaining := 0.0
var dodge_preserves_combo := false
var swing_started_at := 0.0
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
	# +Z points toward the thumb. Keep the blade on that side of the grip.
	weapon.position = Vector3(-0.035, 0.067, -0.023)
	# Roll around the grip axis so the blade's broad face stands vertically.
	weapon.basis = Basis(Vector3.RIGHT, PI / 2.0) * Basis(Vector3.UP, PI / 2.0)
	weapon.add_child(preload("res://scenes/test/straight_sword_model.tscn").instantiate())
	install_attack()
	weapon.add_child(preload("res://scripts/combat/sword_feedback.gd").new())
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_J
		InputMap.action_add_event("attack", key)
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", mouse)
func install_attack() -> void:
	tree = controller.animation_driver.animation_tree
	var clips := tree.get_node(tree.anim_player) as AnimationPlayer
	clips.get_animation_library("").add_animation("sword_light_cut", preload("res://assets/animations/sword_light_cut_legacy.tres"))
	var playback := preload("res://assets/animations/Sword_Combo.tres").duplicate(true) as Animation
	# Open the armed shoulder and bend the elbow before reusing the idle pose.
	for idle_name in ["idle", "look_around"]:
		var idle_clip := clips.get_animation(idle_name)
		for track in range(idle_clip.get_track_count()):
			if idle_clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var bone := String(idle_clip.track_get_path(track)).get_slice(":", 1)
			var offset := Vector3.ZERO
			if bone == "R_Upperarm": offset = Vector3(0.12, 0.0, -0.48)
			elif bone == "R_Forearm": offset = Vector3(0.40, 0.0, 0.0)
			elif bone == "R_Hand": offset = Vector3(-0.32, 0.89, 0.0)
			else: continue
			for key in range(idle_clip.track_get_key_count(track)):
				var rotation: Quaternion = idle_clip.track_get_key_value(track, key)
				idle_clip.track_set_key_value(track, key, rotation * Quaternion.from_euler(offset))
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
	# Keep the armed right arm outside the leg swing envelope. Preserve a
	# small amount of the source swing; do not alter legs, root or attack.
	var neutral := clips.get_animation("idle")
	for clip_name in ["walk", "run", "walk_left", "walk_right", "walk_back"]:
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
			var offset := Vector3.ZERO
			for k in range(clip.track_get_key_count(t)):
				var source: Quaternion = clip.track_get_key_value(t, k)
				clip.track_set_key_value(t, k, base.slerp(source, 0.15) * Quaternion.from_euler(offset))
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
	apply_grip(clips)
	# Advance the combat pose and blade query on the same physics clock.
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func update_skill_input() -> void:
	for skill: Node in [dash_slash, spin_slash, energy_thrust]:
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
	elif weapon.attacking and not dash_slash.active and not spin_slash.active and not energy_thrust.active:
		if HIT_WINDOWS[weapon.combo_index].y - weapon.elapsed <= SKILL_BUFFER_TIME:
			buffered_skill = skill
			buffered_attack = false

func can_chain_skill() -> bool:
	if dash_slash.active or spin_slash.active or energy_thrust.active:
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

func begin() -> void:
	if dash_slash.active or spin_slash.active or energy_thrust.active:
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
	weapon.begin(stage, HIT_WINDOWS[stage], swing_started_at)

func finish() -> void:
	buffered_attack = false
	buffered_dodge_attack = false
	buffered_skill = null
	combo_grace_remaining = 0.0
	dodge_preserves_combo = false
	tree.set("parameters/combat_speed/scale", 0.0)
	tree.set("parameters/combat/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	weapon.finish()

func cancel_for_dodge() -> void:
	buffered_skill = null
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
	var stage: int = weapon.combo_index
	var remaining: float = SWING_ENDS[stage] - weapon.elapsed
	var attack_delta := minf(remaining, delta)
	tree.advance(attack_delta)
	weapon.sample(attack_delta)
	if remaining <= delta:
		if buffered_attack:
			buffered_attack = false
			swing_started_at = SWING_ENDS[stage]
			weapon.begin(stage + 1, HIT_WINDOWS[stage + 1])
		else:
			finish()
			if stage < SWING_ENDS.size() - 1:
				combo_grace_remaining = combo_grace_time - (delta - attack_delta)
		var leftover := delta - attack_delta
		if leftover > 0.0:
			tree.advance(leftover)
			if weapon.attacking:
				weapon.sample(leftover)
