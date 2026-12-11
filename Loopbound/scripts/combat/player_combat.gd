extends Node
const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")
const SwordFiveComboBuilder = preload("res://scripts/animation/sword_five_combo_builder.gd")
# 100% Mocap-Based 5-Hit Combo:
# Hits 1-2 original light -> Hits 3-4 mocap variations with heavier VFX/weight -> Hit 5 double-spin heavy finisher!
const SWING_ENDS := [0.42, 0.76, 1.18, 1.72, 3.44]
const HIT_WINDOWS := [
	Vector2(0.22, 0.36),
	Vector2(0.48, 0.66),
	Vector2(0.92, 1.12),
	Vector2(1.30, 1.56),
	Vector2(2.48, 2.84),
]
const SKILL_BUFFER_TIME := 0.22
const LIGHT_DAMAGE_MULT := [1.0, 1.0, 1.0, 1.50, 2.20]
const LIGHT_STAGGER := [0.14, 0.16, 0.22, 0.32, 0.50]
const LIGHT_KNOCKBACK := [0.55, 0.72, 1.10, 1.85, 3.25]
const LIGHT_HITSTOP := [0.024, 0.028, 0.038, 0.058, 0.092]
const LIGHT_PLAYER_HITSTOP := [0.018, 0.022, 0.030, 0.046, 0.072]
const LIGHT_LUNGE_WINDOWS := [
	Vector2(0.04, 0.19),
	Vector2(0.03, 0.17),
	Vector2(0.06, 0.24),
	Vector2(0.10, 0.34),
	Vector2(0.54, 0.96),
]
const LIGHT_LUNGE_SPEEDS := [1.45, 1.75, 1.95, 2.35, 2.85]
const LIGHT_TINTS := [
	Color(0.88, 0.95, 1.0),
	Color(0.84, 0.94, 1.0),
	Color(0.76, 0.92, 1.0),
	Color(0.54, 0.88, 1.0),
	Color(1.0, 0.84, 0.48),
]

const FOREHAND_WEAPON_POS := Vector3(-0.032, 0.070, -0.015)
const FOREHAND_WEAPON_ANGLE_DEG := 78.0
const REVERSE_WEAPON_POS := Vector3(-0.028, 0.068, 0.010)
const REVERSE_WEAPON_ANGLE_DEG := -38.0

@export var dodge_cancel_time := 0.18
@export var combo_grace_time := 0.35
@export var dodge_attack_buffer_time := 0.28
var tree: AnimationTree
var dash_slash: Node
var spin_slash: Node
var energy_thrust: Node
var frost_sword_rain: Node
var moon_cleave: Node
var azure_dragon: Node
var phantom_blade_dance: Node
var buffered_attack := false
var buffered_dodge_attack := false
var buffered_skill: Node
var combo_grace_remaining := 0.0
var dodge_preserves_combo := false
var swing_started_at := 0.0
var light_hitstop_remaining := 0.0
var light_hitstop_used := false
var heavy_cue_fired := false
var finisher_spin2_fired := false
var finisher_slam_fired := false
var sprint_grip_blend := 0.0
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
	weapon.position = FOREHAND_WEAPON_POS
	# Roll around the grip axis so the cutting edge aligns with wrist flexion and cants ~12 deg along the forearm.
	weapon.basis = Basis(Vector3.RIGHT, deg_to_rad(FOREHAND_WEAPON_ANGLE_DEG)) * Basis(Vector3.UP, PI / 2.0)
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
	if DisplayServer.get_name() != "headless":
		call_deferred("_warmup_vfx_once")

func _warmup_vfx_once() -> void:
	# Wait 2 rendered frames so AnimationTree evaluates the armed idle pose (avoiding bind T-pose in cached ghost meshes).
	var st := get_tree()
	if st == null:
		return
	await st.process_frame
	await st.process_frame
	if is_instance_valid(self) and is_instance_valid(controller) and controller.get_parent() != null:
		CombatVFX.warmup_all_vfx(controller.get_parent(), controller.visual, weapon)

func on_weapon_hit_confirmed(_pos: Vector3) -> void:
	if weapon.attack_owner != null:
		return
	var stage := clampi(weapon.combo_index, 0, SWING_ENDS.size() - 1)
	if not light_hitstop_used:
		light_hitstop_used = true
		light_hitstop_remaining = LIGHT_PLAYER_HITSTOP[stage]
	if DisplayServer.get_name() != "headless" and is_instance_valid(controller.camera_rig):
		var forward: Vector3 = -controller.visual.global_basis.z
		if controller.camera_rig.has_method("impulse_shake"):
			var shake_amp: float = [0.13, 0.17, 0.23, 0.38, 0.62][stage]
			var shake_dur: float = [0.08, 0.10, 0.12, 0.17, 0.25][stage]
			var push_mag: float = [0.020, 0.028, 0.038, 0.068, 0.115][stage]
			var roll_mag: float = [0.14, 0.22, 0.30, 0.56, 0.95][stage]
			controller.camera_rig.impulse_shake(shake_amp, shake_dur, forward * push_mag, roll_mag)
		if stage >= 3 and controller.camera_rig.has_method("impulse_fov"):
			if stage == 3:
				controller.camera_rig.impulse_fov(-2.2, 0.04, 0.18)
			else:
				controller.camera_rig.impulse_fov(-4.4, 0.04, 0.28)

func get_light_lunge_velocity() -> Vector3:
	if not weapon.attacking or weapon.attack_owner != null:
		return Vector3.ZERO
	if dash_slash.active or spin_slash.active or energy_thrust.active or frost_sword_rain.active or moon_cleave.active or azure_dragon.active or phantom_blade_dance.active:
		return Vector3.ZERO
	var stage := clampi(weapon.combo_index, 0, SWING_ENDS.size() - 1)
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
	var base_combo := preload("res://assets/animations/Sword_Combo.tres") as Animation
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
	var playback := SwordFiveComboBuilder.build_clip(base_combo, idle, skeleton)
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
	apply_natural_sword_run_pose(clips.get_animation("run"))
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
	moon_cleave = preload("res://scripts/combat/moon_cleave.gd").new()
	moon_cleave.name = "MoonCleave"
	add_child(moon_cleave)
	moon_cleave.install(self, clips)
	azure_dragon = preload("res://scripts/combat/azure_dragon.gd").new()
	azure_dragon.name = "AzureDragon"
	add_child(azure_dragon)
	azure_dragon.install(self, clips)
	phantom_blade_dance = preload("res://scripts/combat/phantom_blade_dance.gd").new()
	phantom_blade_dance.name = "PhantomBladeDance"
	add_child(phantom_blade_dance)
	phantom_blade_dance.install(self, clips)
	apply_grip(clips)
	# Advance the combat pose and blade query on the same physics clock.
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func apply_natural_sword_run_pose(clip: Animation) -> void:
	# 参考经典反手斜后拖剑奔跑姿态（手背与护腕自然朝外上，零扭腕，肩-肘-腕-剑尖构成流畅斜后弧线）：
	# 1. 奔跑时剑柄平滑转为反手持握（剑锋顺小指侧自然斜后下指约 20°~24°，剑首朝前上避开腰身），
	#    彻底解决正手强行后指导致的 130°+ 手腕反拧问题（TwistFH < 5°、TwistUF < 15°）；
	# 2. 大臂自然斜后展开约 44°~52° 并随步态柔和起伏 ~7°（不向前摆臂）；
	# 3. 肘关节保持自然舒展的微屈弧度（约 15°~24°）并带相位延迟与落地缓冲，告别“直棍子”僵硬感。
	if clip == null or skeleton == null:
		return
	var track_map := {}
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			track_map[String(clip.track_get_path(t)).get_slice(":", 1)] = t
	var arm_bones := ["R_Clavicle", "R_Upperarm", "R_Forearm", "R_Hand"]
	for b in arm_bones:
		if not track_map.has(b) or skeleton.find_bone(b) < 0:
			return
	var ref_track: int = track_map["R_Upperarm"]
	var key_count := clip.track_get_key_count(ref_track)
	var times: Array[float] = []
	for k in key_count:
		times.append(clip.track_get_key_time(ref_track, k))
	var duration: float = maxf(clip.length, 0.1)
	var rev_rad := deg_to_rad(REVERSE_WEAPON_ANGLE_DEG)

	var solved := {"R_Clavicle": [], "R_Upperarm": [], "R_Forearm": [], "R_Hand": []}
	for k in key_count:
		var t: float = times[k]
		var phase: float = (t / duration) * TAU
		var stride_w: float = 0.5 + 0.5 * cos(phase)
		var bounce: float = cos(phase * 2.0)
		# 肘关节与手腕采用带相位延迟的柔和惯性随动（follow-through）
		var elbow_wave: float = 0.72 * cos(phase - 0.55) + 0.28 * cos(phase * 2.0 - 0.60)
		var wrist_w: float = clampf(0.5 + 0.38 * cos(phase - 0.95) + 0.12 * cos(phase * 2.0 - 0.90), 0.0, 1.0)

		var spine_g := WuxiaDodgeBuilder.eval_bone_global_basis(clip, track_map, skeleton, "Spine02", t)

		# 1. 右锁骨：保留原步态肩部呼吸，配合手臂后举略向后展
		var clav_dir := Vector3(0.91, -0.06 + 0.025 * bounce, lerpf(0.36, 0.26, stride_w)).normalized()
		var clav_t := WuxiaDodgeBuilder.make_arm_basis(clav_dir, Vector3.UP, false)
		var clav_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Clavicle"], t, spine_g, clav_t, 0.42)
		var clav_g := spine_g * Basis(clav_local)

		# 2. 右大臂：严格对齐参考雕塑——后举抬至肩背侧后（水平向下约 23°~28°），
		# 随步态做 ~5° 柔和起伏，全程保持流畅斜后线、不垂到大腿边
		var up_back := Vector3(0.28, -0.39, 0.88).normalized()
		var up_fwd := Vector3(0.28, -0.47, 0.84).normalized()
		var up_dir := up_back.slerp(up_fwd, stride_w).normalized()

		# 3. 右小臂：绕自然肘铰链轴柔和微屈 10°~17°（水平向下约 37°~43°，手腕稳在后腰高度），
		# 全步态周期内小臂与剑身夹角稳定保持在约 19°~26° 的顺滑斜线，既不僵直成棍也不折成拐角
		var elbow_bend_deg: float = 13.5 + 3.5 * elbow_wave
		var elbow_axis := Vector3(0.95, 0.16, -0.25).normalized()
		var fore_dir := up_dir.rotated(elbow_axis, deg_to_rad(elbow_bend_deg)).normalized()

		# 4. 右手反手拖剑：由 fore_dir × (-blade_dir) 精确求解零扭腕的手背外上朝向 (+X, +Y)，
		# 长剑顺小臂后拖约 18°~22°（与小臂形成连续流畅斜线），剑首留出自然间隙不贴护腕
		var blade_back := Vector3(0.18, -0.31, 0.93).normalized()
		var blade_fwd := Vector3(0.20, -0.37, 0.91).normalized()
		var blade_dir := blade_back.slerp(blade_fwd, wrist_w).normalized()
		var hand_up_hint := Vector3(0.92, 0.34, 0.10).normalized()
		var hand_up_x := fore_dir.cross(-blade_dir).normalized()
		if hand_up_x.dot(hand_up_hint) < 0.0:
			hand_up_x = -hand_up_x
		var up_hint := Vector3(0.84, 0.44, 0.31).normalized().lerp(hand_up_x, 0.55).normalized()

		var up_t := WuxiaDodgeBuilder.make_arm_basis(up_dir, up_hint, false)
		var up_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Upperarm"], t, clav_g, up_t, 0.94)
		var up_g := clav_g * Basis(up_local)

		var fore_t := WuxiaDodgeBuilder.make_arm_basis(fore_dir, hand_up_x, false)
		var fore_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Forearm"], t, up_g, fore_t, 0.95)
		var fore_g := up_g * Basis(fore_local)

		var hand_y := blade_dir.rotated(hand_up_x, -rev_rad).normalized()
		var hand_z := hand_up_x.cross(hand_y).normalized()
		var hand_x := hand_y.cross(hand_z).normalized()
		var hand_t := Basis(hand_x, hand_y, hand_z)
		var hand_local := WuxiaDodgeBuilder.blend_local_rot(clip, track_map["R_Hand"], t, fore_g, hand_t, 0.96)

		solved["R_Clavicle"].append(clav_local)
		solved["R_Upperarm"].append(up_local)
		solved["R_Forearm"].append(fore_local)
		solved["R_Hand"].append(hand_local)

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
	for skill: Node in [dash_slash, spin_slash, energy_thrust, frost_sword_rain, moon_cleave, azure_dragon, phantom_blade_dance]:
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
	elif weapon.attacking and not dash_slash.active and not spin_slash.active and not energy_thrust.active and not frost_sword_rain.active and not moon_cleave.active and not azure_dragon.active and not phantom_blade_dance.active:
		if HIT_WINDOWS[weapon.combo_index].y - weapon.elapsed <= SKILL_BUFFER_TIME:
			buffered_skill = skill
			buffered_attack = false

func can_chain_skill() -> bool:
	if dash_slash.active or spin_slash.active or energy_thrust.active or frost_sword_rain.active or moon_cleave.active or azure_dragon.active or phantom_blade_dance.active:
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
	heavy_cue_fired = false
	finisher_spin2_fired = false
	finisher_slam_fired = false
	orient_for_light_swing()
	weapon.begin(
		stage,
		HIT_WINDOWS[stage],
		start_time,
		LIGHT_DAMAGE_MULT[stage],
		null,
		LIGHT_STAGGER[stage],
		LIGHT_KNOCKBACK[stage],
		LIGHT_HITSTOP[stage],
		LIGHT_TINTS[stage]
	)

func begin() -> void:
	if dash_slash.active or spin_slash.active or energy_thrust.active or frost_sword_rain.active or moon_cleave.active or azure_dragon.active or phantom_blade_dance.active:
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
	if phantom_blade_dance.active:
		phantom_blade_dance.cancel()
		return
	if azure_dragon.active:
		azure_dragon.cancel()
		return
	if moon_cleave.active:
		moon_cleave.cancel()
		return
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

func _update_sprint_weapon_grip(delta: float, force_forehand := false) -> void:
	if weapon == null or controller == null:
		return
	if force_forehand:
		if sprint_grip_blend > 0.0:
			sprint_grip_blend = 0.0
			weapon.position = FOREHAND_WEAPON_POS
			weapon.basis = Basis(Vector3.RIGHT, deg_to_rad(FOREHAND_WEAPON_ANGLE_DEG)) * Basis(Vector3.UP, PI / 2.0)
		return
	var planar_speed := Vector2(controller.velocity.x, controller.velocity.z).length()
	var want_reverse: bool = (
		not weapon.attacking
		and not controller.dodging
		and planar_speed > controller.walk_speed + 0.9
	)
	var target := 1.0 if want_reverse else 0.0
	var rate := 8.5 if want_reverse else 12.0
	sprint_grip_blend = move_toward(sprint_grip_blend, target, rate * delta)
	var w := smoothstep(0.0, 1.0, sprint_grip_blend)
	weapon.position = FOREHAND_WEAPON_POS.lerp(REVERSE_WEAPON_POS, w)
	var angle_deg := lerpf(FOREHAND_WEAPON_ANGLE_DEG, REVERSE_WEAPON_ANGLE_DEG, w)
	weapon.basis = Basis(Vector3.RIGHT, deg_to_rad(angle_deg)) * Basis(Vector3.UP, PI / 2.0)

func _physics_process(delta: float) -> void:
	dash_slash.tick_cooldown(delta)
	spin_slash.tick_cooldown(delta)
	energy_thrust.tick_cooldown(delta)
	frost_sword_rain.tick_cooldown(delta)
	moon_cleave.tick_cooldown(delta)
	azure_dragon.tick_cooldown(delta)
	phantom_blade_dance.tick_cooldown(delta)
	if phantom_blade_dance.active:
		_update_sprint_weapon_grip(delta, true)
		phantom_blade_dance.step(delta)
		return
	if azure_dragon.active:
		_update_sprint_weapon_grip(delta, true)
		azure_dragon.step(delta)
		return
	if moon_cleave.active:
		_update_sprint_weapon_grip(delta, true)
		moon_cleave.step(delta)
		return
	if frost_sword_rain.active:
		_update_sprint_weapon_grip(delta, true)
		frost_sword_rain.step(delta)
		return
	if energy_thrust.active:
		_update_sprint_weapon_grip(delta, true)
		energy_thrust.step(delta)
		return
	if spin_slash.active:
		_update_sprint_weapon_grip(delta, true)
		spin_slash.step(delta)
		return
	if dash_slash.active:
		_update_sprint_weapon_grip(delta, true)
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
	_update_sprint_weapon_grip(delta, weapon.attacking)
	if not weapon.attacking:
		tree.advance(delta)
		return
	var held := minf(light_hitstop_remaining, delta)
	light_hitstop_remaining -= held
	var step_delta := delta - held
	if step_delta <= 0.0:
		return
	var stage: int = weapon.combo_index
	var stage_elapsed: float = float(weapon.elapsed) - swing_started_at
	# Escalating kinesthetic VFX cues: Hit 3-4 heavier trails/afterimages + Hit 5 double-spin wind rings & slam!
	if DisplayServer.get_name() != "headless" and controller.get_parent() != null:
		if stage == 2 and not heavy_cue_fired and stage_elapsed >= 0.16:
			heavy_cue_fired = true
			CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
				Color(0.05, 0.12, 0.20), Color(0.62, 0.90, 1.0), 0.18, 1.9)
		elif stage == 3 and not heavy_cue_fired and stage_elapsed >= 0.14:
			heavy_cue_fired = true
			CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
				Color(0.06, 0.16, 0.26), Color(0.42, 0.88, 1.0), 0.24, 2.6)
		elif stage == 4:
			if not heavy_cue_fired and stage_elapsed >= 0.26:
				# Spin #1 (t ~ 1.98s): First 360-degree whirl ghost + waist wind-qi ring!
				heavy_cue_fired = true
				CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
					Color(0.06, 0.14, 0.26), Color(0.52, 0.88, 1.0), 0.28, 2.8)
				CombatVFX.spawn_shock_ring(controller.get_parent(), controller.global_position + Vector3.UP * 0.95,
					Vector3.UP, Color(0.42, 0.84, 1.0), Color(0.92, 0.98, 1.0), 2.5, 0.24)
			if not finisher_spin2_fired and stage_elapsed >= 0.58:
				# Spin #2 (t ~ 2.30s): Second 360-degree whirl golden ghost + accelerated spin ring!
				finisher_spin2_fired = true
				CombatVFX.spawn_afterimage(controller.visual, controller.get_parent(),
					Color(0.14, 0.12, 0.08), Color(1.0, 0.84, 0.42), 0.30, 3.3)
				CombatVFX.spawn_shock_ring(controller.get_parent(), controller.global_position + Vector3.UP * 0.95,
					Vector3.UP, Color(0.50, 0.86, 1.0), Color(1.0, 0.86, 0.44), 3.1, 0.26)
			if not finisher_slam_fired and stage_elapsed >= 0.88:
				# Heavy Cleave Finish (t ~ 2.60s): Earth-shaking ground shockwave ring!
				finisher_slam_fired = true
				var fwd: Vector3 = -controller.visual.global_basis.z
				fwd.y = 0.0
				fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
				var slam_pt: Vector3 = controller.global_position + fwd * 1.15 + Vector3.UP * 0.08
				CombatVFX.spawn_shock_ring(controller.get_parent(), slam_pt, Vector3.UP,
					Color(0.48, 0.86, 1.0), Color(1.0, 0.86, 0.44), 3.9, 0.36)
				if is_instance_valid(controller.camera_rig) and controller.camera_rig.has_method("impulse_shake"):
					controller.camera_rig.impulse_shake(0.26, 0.15, Vector3(0.0, -0.05, 0.0), 0.38)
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
