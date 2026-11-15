extends SceneTree
## Run from Loopbound with Godot --headless --script <path to this file>.
## Uses the shipped Ranger71 rig and the retargeted Sword_Dash lunge.

const FRAME_RATE := 60
const WINDUP_FRAME := 23
const RELEASE_FRAME := 30
const LAST_FRAME := 55
const BONES := ["Hip", "Waist", "Spine01", "Spine02", "NeckTwist01", "Head",
	"R_Clavicle", "L_Clavicle", "R_Upperarm", "R_Forearm", "R_Hand",
	"L_Upperarm", "L_Forearm", "L_Hand",
	"R_Thigh", "R_Calf", "R_Foot", "R_ToeBase", "L_Thigh", "L_Calf", "L_Foot", "L_ToeBase"]

# Preserve the approved local wrist rotation independently of the arm pose.
const WRIST_KEYS := [
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
	Quaternion(0.0975999609, 0.4337513745, -0.0310573447, 0.8951925635),
	Quaternion(0.1246344298, 0.4318057597, -0.0442653559, 0.8922166824),
	Quaternion(0.1567495167, 0.4289648831, -0.0599755421, 0.8875932693),
	Quaternion(0.1835006773, 0.4261526167, -0.0730786026, 0.8828256130),
	Quaternion(0.1946702003, 0.4248567522, -0.0785541609, 0.8805847764),
	Quaternion(0.1796622723, 0.4191531539, -0.0731420815, 0.8869511485),
	Quaternion(0.1383721828, 0.4386138320, -0.0489092916, 0.8866109848),
	Quaternion(0.0815140530, 0.4475823045, -0.0199310128, 0.8902968168),
	Quaternion(0.0184560083, 0.4458363354, 0.0095929941, 0.8948726654),
	Quaternion(-0.0446602665, 0.4389315248, 0.0385325961, 0.8965823054),
	Quaternion(-0.0985259563, 0.4359334409, 0.0643121749, 0.8922549486),
	Quaternion(-0.1047307029, 0.3722929358, 0.0551518388, 0.9205368161),
	Quaternion(-0.1182614267, 0.2004179955, 0.0303765871, 0.9720721841),
	Quaternion(-0.1303801984, -0.0441327095, -0.0049537942, 0.9904690385),
	Quaternion(-0.1344383955, -0.3069805503, -0.0430270471, 0.9411897063),
	Quaternion(-0.1295222640, -0.5289452076, -0.0752709657, 0.8353294134),
	Quaternion(-0.1208441630, -0.6713743806, -0.0960223451, 0.7248676419),
	Quaternion(-0.1163862720, -0.7208775878, -0.1032507792, 0.6753732562),
	Quaternion(-0.1149552017, -0.7132024169, -0.1031977162, 0.6837235093),
	Quaternion(-0.1108005866, -0.6908510923, -0.1029729024, 0.7069969177),
	Quaternion(-0.1040536240, -0.6543513536, -0.1024012491, 0.7419643402),
	Quaternion(-0.0948059782, -0.6039635539, -0.1012494043, 0.7848492265),
	Quaternion(-0.0831799880, -0.5401036143, -0.0992760882, 0.8315728903),
	Quaternion(-0.0693826973, -0.4636746347, -0.0962768048, 0.8780220747),
	Quaternion(-0.0537381172, -0.3762748837, -0.0921206474, 0.9203495979),
	Quaternion(-0.0366950035, -0.2802645564, -0.0867768601, 0.9552879930),
	Quaternion(-0.0188102946, -0.1786916256, -0.0803283602, 0.9804401994),
	Quaternion(-0.0007128306, -0.0750975311, -0.0729712471, 0.9945024252),
	Quaternion(0.0169453621, 0.0267557204, -0.0650008842, 0.9973825812),
	Quaternion(0.0335399844, 0.1231807172, -0.0567875355, 0.9901903272),
	Quaternion(0.0485179275, 0.2108254880, -0.0487463623, 0.9751012921),
	Quaternion(0.0614238158, 0.2868440151, -0.0413073115, 0.9551132321),
	Quaternion(0.0719044954, 0.3489452600, -0.0348898210, 0.9337289333),
	Quaternion(0.0796893612, 0.3953046799, -0.0298859030, 0.9145987034),
	Quaternion(0.0845485330, 0.4243490994, -0.0266523156, 0.9011487961),
	Quaternion(0.0862348303, 0.4344488382, -0.0255093165, 0.8961959481),
]

func _initialize() -> void:
	call_deferred("bake")

func bake() -> void:
	var arena: Node = load("res://scenes/test/combat_test_arena.tscn").instantiate()
	root.add_child(arena)
	var combat: Node = arena.player.get_node("Combat")
	var skeleton: Skeleton3D = combat.skeleton
	var player: AnimationPlayer = combat.tree.get_node(combat.tree.anim_player)
	combat.tree.active = false
	player.play("dash_slash")
	player.seek(0.33, true)
	var lunge: Array[Quaternion] = []
	for name in BONES:
		lunge.append(skeleton.get_bone_pose_rotation(skeleton.find_bone(name)))
	var lunge_hip := skeleton.get_bone_pose_position(skeleton.find_bone("Hip"))
	player.play("idle")
	player.seek(0.0, true)
	var neutral: Array[Quaternion] = []
	for name in BONES:
		neutral.append(skeleton.get_bone_pose_rotation(skeleton.find_bone(name)))
	var hip := skeleton.find_bone("Hip")
	var idle_hip := skeleton.get_bone_pose_position(hip)
	var upper := skeleton.find_bone("R_Upperarm")
	var fore := skeleton.find_bone("R_Forearm")
	var hand := skeleton.find_bone("R_Hand")
	var idle_hand := skeleton.get_bone_global_pose(hand)
	var grip: Transform3D = combat.weapon.transform
	var forearm_axis := skeleton.get_bone_pose_position(hand).normalized()
	var idle_elbow := skeleton.get_bone_global_pose(fore).origin
	var clip := Animation.new()
	clip.resource_name = "Energy Thrust"
	clip.length = float(LAST_FRAME) / FRAME_RATE
	var track_path := "Armature/Skeleton3D:"
	for name in BONES:
		clip.track_set_path(clip.add_track(Animation.TYPE_ROTATION_3D), track_path + name)
	var hip_track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(hip_track, track_path + "Hip")
	for finger in ["Thumb", "Index", "Middle", "Ring", "Little"]:
		for segment in range(1, 4):
			var name := "R_%s%02d" % [finger, segment]
			var track := clip.add_track(Animation.TYPE_ROTATION_3D)
			clip.track_set_path(track, track_path + name)
			clip.rotation_track_insert_key(track, 0, skeleton.get_bone_pose_rotation(skeleton.find_bone(name)))
	var roll_basis := skeleton.get_bone_global_pose(fore).basis.orthonormalized()
	var prior_axis := roll_basis * forearm_axis
	for frame in range(LAST_FRAME + 1):
		var gather := smoothstep(0, WINDUP_FRAME, frame)
		var strike := smoothstep(WINDUP_FRAME, RELEASE_FRAME, frame)
		var recover := smoothstep(RELEASE_FRAME + 4, LAST_FRAME, frame)
		var weight := (0.16 * gather + 0.62 * strike) * (1.0 - recover)
		for index in BONES.size():
			var name: String = BONES[index]
			var blend := weight
			if name in ["R_Upperarm", "R_Forearm", "R_Hand"]:
				blend = 0.0
			skeleton.set_bone_pose_rotation(skeleton.find_bone(name), neutral[index].slerp(lunge[index], blend))
		skeleton.set_bone_pose_position(hip, idle_hip.lerp(lunge_hip, weight))
		var shoulder := skeleton.get_bone_global_pose(upper).origin
		var follow := smoothstep(RELEASE_FRAME, RELEASE_FRAME + 9, frame)
		var settle := smoothstep(RELEASE_FRAME + 10, LAST_FRAME, frame)
		# Open the shoulder before accelerating through the diagonal. The
		# late pose brings the fist back toward the body by flexing the elbow.
		var raised := shoulder + Vector3(0.39, 0.35, -0.27)
		var contact := shoulder + Vector3(0.12, -0.30, -0.43)
		var finish := shoulder + Vector3(-0.27, -0.34, -0.15)
		var target := idle_hand.origin.lerp(raised, gather)
		target = target.lerp(contact, strike).lerp(finish, follow).lerp(idle_hand.origin, settle)
		var forward_reach := smoothstep(RELEASE_FRAME, 37, frame) * (1.0 - smoothstep(43, 53, frame))
		target.z -= 0.24 * forward_reach
		if frame > 0 and frame < LAST_FRAME:
			var elbow_guide := shoulder + Vector3(0.46, 0.06, -0.02)
			elbow_guide = elbow_guide.lerp(shoulder + Vector3(0.45, -0.07, -0.07), strike)
			elbow_guide = elbow_guide.lerp(shoulder + Vector3(0.28, -0.44, -0.16), follow)
			var pole := idle_elbow.lerp(elbow_guide, gather).lerp(idle_elbow, settle)
			pole.y += 0.16 * forward_reach
			aim_arm(skeleton, upper, fore, hand, target, pole)

		var forearm_pose := skeleton.get_bone_global_pose(fore)
		var axis := (skeleton.get_bone_global_pose(hand).origin - forearm_pose.origin).normalized()
		# Carry the forearm's roll continuously as the elbow changes direction.
		roll_basis = Basis(Quaternion(prior_axis, axis)) * roll_basis
		prior_axis = axis
		var return_blend := smoothstep(RELEASE_FRAME + 10, LAST_FRAME, frame)
		var stable_basis := roll_basis.slerp(forearm_pose.basis.orthonormalized(), return_blend)
		set_world_rotation(skeleton, fore, stable_basis)
		var hand_pose: Quaternion = WRIST_KEYS[frame]
		if frame > RELEASE_FRAME:
			var release_grip: Quaternion = WRIST_KEYS[RELEASE_FRAME]
			var finish_grip := Quaternion(-0.114287, -0.694448, -0.092456, 0.704367).normalized()
			hand_pose = release_grip.slerp(finish_grip, smoothstep(RELEASE_FRAME, 38, frame))
			hand_pose = hand_pose.slerp(WRIST_KEYS[LAST_FRAME], smoothstep(38, 53, frame))
		skeleton.set_bone_pose_rotation(hand, hand_pose)
		var elbow_clearance := smoothstep(35, 43, frame) * (1.0 - smoothstep(46, 54, frame))
		if elbow_clearance > 0.0:
			var hand_world := skeleton.get_bone_global_pose(hand)
			var elbow_world := skeleton.get_bone_global_pose(fore).origin
			var swing_axis := (hand_world.origin - shoulder).normalized()
			var offset := elbow_world - shoulder
			var bend_plane := offset.slide(swing_axis)
			var outward := Vector3.RIGHT.slide(swing_axis)
			var turn := bend_plane.signed_angle_to(outward, swing_axis)
			var open_angle := clampf(turn, -0.55, 0.55) * elbow_clearance
			var open := Basis(swing_axis, open_angle)
			var upper_world := skeleton.get_bone_global_pose(upper).basis
			var fore_world := skeleton.get_bone_global_pose(fore).basis
			set_world_rotation(skeleton, upper, open * upper_world)
			set_world_rotation(skeleton, fore, open * fore_world)
			set_world_rotation(skeleton, hand, hand_world.basis)
		var time := float(frame) / FRAME_RATE
		for index in BONES.size():
			clip.rotation_track_insert_key(index, time, skeleton.get_bone_pose_rotation(skeleton.find_bone(BONES[index])))
		clip.position_track_insert_key(hip_track, time, skeleton.get_bone_pose_position(hip))
		if frame == RELEASE_FRAME:
			var sword := skeleton.get_bone_global_pose(hand) * grip
			print("Release sword tip ", sword * (Vector3.UP * 1.02), " axis ", sword.basis.y)
	var result := ResourceSaver.save(clip, "res://assets/animations/EnergyThrust.tres")
	quit(int(result != OK))

func aim_arm(skeleton: Skeleton3D, upper: int, fore: int, hand: int, target: Vector3, pole: Vector3) -> void:
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var elbow := skeleton.get_bone_global_pose(fore).origin
	var wrist := skeleton.get_bone_global_pose(hand).origin
	var bicep := shoulder.distance_to(elbow)
	var forearm := elbow.distance_to(wrist)
	var axis := (target - shoulder).normalized()
	var reach := clampf(shoulder.distance_to(target), absf(bicep - forearm) + 0.01, bicep + forearm - 0.004)
	var along := (bicep * bicep - forearm * forearm + reach * reach) / (2.0 * reach)
	var bend := (pole - shoulder).slide(axis).normalized()
	var joint := shoulder + axis * along + bend * sqrt(maxf(0.0, bicep * bicep - along * along))
	aim_bone(skeleton, upper, elbow - shoulder, joint - shoulder)
	elbow = skeleton.get_bone_global_pose(fore).origin
	wrist = skeleton.get_bone_global_pose(hand).origin
	aim_bone(skeleton, fore, wrist - elbow, shoulder + axis * reach - elbow)

func aim_bone(skeleton: Skeleton3D, bone: int, current: Vector3, desired: Vector3) -> void:
	var correction := Basis(Quaternion(current.normalized(), desired.normalized()))
	set_world_rotation(skeleton, bone, correction * skeleton.get_bone_global_pose(bone).basis)

func set_world_rotation(skeleton: Skeleton3D, bone: int, basis: Basis) -> void:
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone))
	skeleton.set_bone_pose_rotation(bone, (parent.basis.inverse() * basis).orthonormalized().get_rotation_quaternion())
