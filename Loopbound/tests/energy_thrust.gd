extends SceneTree

var failures := 0
var releases := 0
var hit_count := 0
var arena: Node
var combat: Node
var player: CharacterBody3D
var skill: Node

func _initialize() -> void:
	call_deferred("run")

func frames(count: int) -> void:
	for frame in count:
		await physics_frame

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)

func check(value: bool, message: String) -> void:
	print(("PASS " if value else "FAIL ") + message)
	failures += int(not value)

func dummy(at: Vector3) -> StaticBody3D:
	var target := StaticBody3D.new()
	target.set_script(preload("res://scripts/combat/dummy.gd"))
	target.position = at
	arena.add_child(target)
	return target

func wrist_bend() -> float:
	var rig: Skeleton3D = combat.skeleton
	var elbow := rig.get_bone_global_pose(rig.find_bone("R_Forearm")).origin
	var wrist := rig.get_bone_global_pose(rig.find_bone("R_Hand")).origin
	var knuckle := rig.get_bone_global_pose(rig.find_bone("R_Middle01")).origin
	return rad_to_deg((wrist - elbow).angle_to(knuckle - wrist))

func run() -> void:
	arena = preload("res://scenes/test/combat_test_arena.tscn").instantiate()
	root.add_child(arena)
	player = arena.player
	combat = player.get_node("Combat")
	skill = combat.energy_thrust
	var near := dummy(Vector3(0.26, 0, -4))
	var wing := dummy(Vector3(1.4, 0, -6))
	var off_axis := dummy(Vector3(2.3, 0, -6))
	var distant: StaticBody3D = arena.get_node("EnergyThrustTarget")
	var beyond := dummy(Vector3(0.26, 0, -17))
	skill.hit.connect(func(_id: int, _frame: int, _time: float, _target: Node3D, _point: Vector3): hit_count += 1)
	skill.released.connect(func(_id: int, origin: Vector3, facing: Vector3):
		releases += 1
		var hand: Vector3 = combat.skeleton.get_bone_global_pose(combat.skeleton.find_bone("R_Hand")).origin
		check(is_equal_approx(skill.elapsed, skill.RELEASE_TIME), "release samples the exact animation timestamp")
		check(hand.z < -0.55 and facing.dot(Vector3.FORWARD) > 0.995, "arm reaches into the cut and projectile follows cast facing")
		check(origin.distance_to(combat.weapon.to_global(skill.BLADE_TIP)) < 0.001, "projectile starts at the physical sword tip")
	)
	await frames(10)
	await tap("energy_thrust")
	check(skill.active and skill.cast_id == 1 and releases == 0, "R starts charge without releasing early")
	await tap("dash_slash")
	await tap("spin_slash")
	await tap("attack")
	await tap("energy_thrust")
	check(combat.dash_slash.cast_id == 0 and combat.spin_slash.cast_id == 0 and skill.cast_id == 1, "active charge owns the combat state")
	var clip: Animation = combat.tree.get_node(combat.tree.anim_player).get_animation("energy_thrust")
	var wrist_track := clip.find_track(NodePath("Armature/Skeleton3D:R_Hand"), Animation.TYPE_ROTATION_3D)
	var grip: Quaternion = clip.track_get_key_value(wrist_track, 0)
	var max_wrist_offset := 0.0
	for key in clip.track_get_key_count(wrist_track):
		var pose: Quaternion = clip.track_get_key_value(wrist_track, key)
		max_wrist_offset = maxf(max_wrist_offset, rad_to_deg(grip.angle_to(pose)))

	check(max_wrist_offset > 10.0,
		"wrist rotates during the cut")
	var peak_wrist_bend := 0.0
	while skill.active:
		peak_wrist_bend = maxf(peak_wrist_bend, wrist_bend())
		await frames(1)

	check(peak_wrist_bend < 32.0, "forearm and palm stay aligned through charge, slash and recovery")
	var late_tip_axis := Vector3.ZERO
	var late_time := 37.0 / 60.0
	var animation_player: AnimationPlayer = combat.tree.get_node(combat.tree.anim_player)
	combat.tree.active = false
	animation_player.play("energy_thrust")
	animation_player.seek(late_time, true)
	var rig: Skeleton3D = combat.skeleton
	late_tip_axis = rig.get_bone_global_pose(rig.find_bone("R_Hand")).basis * combat.weapon.basis.y
	check(late_tip_axis.y < -0.4 and late_tip_axis.x < -0.15, "late blade points down and left with restored arms")
	animation_player.stop()
	combat.tree.active = true
	await frames(35)
	check(releases == 1 and hit_count == 3, "one sword beam pierces aligned targets and clips a target with a cross arm")
	check(near.health == 50.0 and distant.health == 50.0 and wing.health == 50.0, "each target takes damage once")
	check(off_axis.health == 100.0 and beyond.health == 100.0, "off-axis and out-of-range targets are missed")
	check(not skill.active and not combat.weapon.attacking, "recovery releases the shared weapon lock")
	arena.block("BeamWall", Vector3(2, 3, 0.2), Vector3(0, 1.5, -6.0), Color.WHITE)
	await tap("energy_thrust")
	check(skill.cast_id == 2 and skill.cooldown_remaining == 0.0, "no cooldown after recovery")
	await frames(58)
	check(hit_count == 4 and distant.health == 50.0, "a thin wall stops the beam before the far target")

	await tap("energy_thrust")
	await frames(12)
	await tap("dodge")
	await frames(39)
	check(releases == 2 and not skill.active, "dodging out of charge prevents the release")
	await frames(20)
	await tap("attack")
	check(combat.weapon.attacking, "light combo remains available after a cancel")
	quit(int(failures > 0))
