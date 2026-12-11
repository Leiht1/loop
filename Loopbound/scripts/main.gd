extends Node3D

const PlayerController = preload("res://scripts/player/player_controller.gd")
const CameraController = preload("res://scripts/camera/camera_controller.gd")
const AnimationDriver = preload("res://scripts/animation/animation_driver.gd")
const WuxiaDodgeBuilder = preload("res://scripts/animation/wuxia_dodge_builder.gd")
const HeroClothPhysics = preload("res://scripts/character/hero_cloth_physics.gd")
const RangerModel = preload("res://assets/characters/hero/xianxia_hero.glb")
var player: CharacterBody3D
var camera_rig: Node3D

func _ready() -> void:
	setup_input()
	build_arena()
	build_player()
	build_camera()

func setup_input() -> void:
	# Mouse motion uses InputEventMouseMotion because InputMap has no motion axis event.
	pass

func block(label: String, size: Vector3, location: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = location
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material_override = material
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(mesh)
	body.add_child(collision)
	add_child(body)

func build_arena() -> void:
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("263746")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("b9d4ed")
	settings.ambient_light_energy = 0.65
	environment.environment = settings
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	add_child(sun)
	block("Ground", Vector3(36, 1, 36), Vector3(0, -0.5, 0), Color("73858b"))
	for side in [-1, 1]:
		block("BoundaryX", Vector3(1, 2, 36), Vector3(side * 18, 1, 0), Color("485969"))
		block("BoundaryZ", Vector3(36, 2, 1), Vector3(0, 1, side * 18), Color("485969"))
		block("GatePillar", Vector3(1.3, 4, 1.3), Vector3(side * 3, 2, -8), Color("a5b5bb"))
		block("Ruins", Vector3(2, 2.5, 4), Vector3(side * 11, 1.25, -3), Color("8799a4"))
	block("GateLintel", Vector3(7.5, 0.7, 1.5), Vector3(0, 4.2, -8), Color("a5b5bb"))
	block("OrientationMarker", Vector3(3, 0.02, 1), Vector3(0, 0.02, -5), Color("d6b86c"))

func build_player() -> void:
	player = CharacterBody3D.new()
	player.set_script(PlayerController)
	player.name = "Player"
	player.position = Vector3(0, 0.1, 3)
	player.collision_layer = 2
	player.collision_mask = 1
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.8
	collision.shape = shape
	collision.position.y = 0.9
	player.add_child(collision)
	var visual := Node3D.new()
	visual.name = "Visual"
	player.add_child(visual)
	var socket := Node3D.new()
	socket.name = "ModelSocket"
	visual.add_child(socket)
	var model := RangerModel.instantiate() as Node3D
	socket.add_child(model)
	var driver := Node.new()
	driver.set_script(AnimationDriver)
	driver.name = "AnimationDriver"
	player.add_child(driver)
	player.visual = visual
	player.animation_driver = driver
	add_child(player)
	driver.animation_tree = build_ranger_animation_tree(model)

func build_ranger_animation_tree(model: Node) -> AnimationTree:
	var clips := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if clips == null:
		clips = AnimationPlayer.new()
		clips.name = "AnimationPlayer"
		model.add_child(clips)
		clips.root_node = NodePath("..")
		clips.add_animation_library("", AnimationLibrary.new())
	# Each gameplay instance owns its edited clips; the preview keeps baked root travel.
	for library_name in clips.get_animation_library_list():
		var library := clips.get_animation_library(library_name).duplicate(true) as AnimationLibrary
		clips.remove_animation_library(library_name)
		clips.add_animation_library(library_name, library)
	var replacements := {"idle":"Idle", "walk":"Walk", "run":"Run", "walk_left":"Left", "walk_right":"Right", "walk_back":"Back"}
	if not clips.has_animation_library(""):
		clips.add_animation_library("", AnimationLibrary.new())
	var library := clips.get_animation_library("")
	for clip_name in replacements:
		var animation := load("res://assets/animations/Library_" + replacements[clip_name] + ".tres").duplicate(true) as Animation
		_strip_non_root_position_tracks(animation)
		animation.loop_mode = Animation.LOOP_LINEAR
		if library.has_animation(clip_name):
			library.remove_animation(clip_name)
		library.add_animation(clip_name, animation)
	if library.has_animation("look_around"):
		library.remove_animation("look_around")
	library.add_animation("look_around", clips.get_animation("idle").duplicate(true))
	var blend := AnimationNodeBlendSpace2D.new()
	blend.min_space = Vector2(-4, -4)
	blend.max_space = Vector2(4, 4)
	blend.sync = true
	var positions := {"idle":Vector2.ZERO, "walk":Vector2(0,2), "run":Vector2(0,4), "walk_left":Vector2(-2,0), "walk_right":Vector2(2,0), "walk_back":Vector2(0,-2)}
	for clip_name in positions:
		var node := AnimationNodeAnimation.new()
		node.animation = clip_name
		blend.add_blend_point(node, positions[clip_name], -1, clip_name)
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	var skeleton: Skeleton3D = skeletons[0] if not skeletons.is_empty() else null
	HeroClothPhysics.attach(skeleton)
	var dodge_dir := AnimationNodeTransition.new()
	dodge_dir.xfade_time = 0.0
	var dodge_styles := ["forward", "back", "left", "right"]
	dodge_dir.input_count = dodge_styles.size()
	var graph := AnimationNodeBlendTree.new()
	graph.add_node("locomotion", blend, Vector2(0, 100))
	graph.add_node("motion_rate", AnimationNodeTimeScale.new())
	graph.connect_node("motion_rate", 0, "locomotion")
	graph.add_node("dodge_dir", dodge_dir, Vector2(80, 320))
	for i in dodge_styles.size():
		var style: String = dodge_styles[i]
		var clip_name := "dodge_" + style
		var glide_clip := WuxiaDodgeBuilder.build_clip(PlayerController.DODGE_DURATION, skeleton, style)
		library.add_animation(clip_name, glide_clip)
		dodge_dir.set_input_name(i, style)
		var dodge_anim := AnimationNodeAnimation.new()
		dodge_anim.animation = clip_name
		graph.add_node(clip_name, dodge_anim, Vector2(-180, 260 + i * 70))
		graph.connect_node("dodge_dir", i, clip_name)
	var one_shot := AnimationNodeOneShot.new()
	one_shot.sync = true
	one_shot.fadein_time = 0.045
	one_shot.fadeout_time = 0.14
	graph.add_node("evasion", one_shot, Vector2(260, 100))
	clips.get_animation("look_around").loop_mode = Animation.LOOP_NONE
	var look := AnimationNodeAnimation.new()
	look.animation = "look_around"
	var idle_variation := AnimationNodeOneShot.new()
	idle_variation.sync = true
	idle_variation.fadein_time = 0.4
	idle_variation.fadeout_time = 0.2
	graph.add_node("look", look, Vector2(0, -200))
	graph.add_node("idle_variation", idle_variation, Vector2(150, 0))
	graph.connect_node("idle_variation", 0, "motion_rate")
	graph.connect_node("idle_variation", 1, "look")
	graph.connect_node("evasion", 0, "idle_variation")
	graph.connect_node("evasion", 1, "dodge_dir")
	graph.connect_node("output", 0, "evasion")
	var tree := AnimationTree.new()
	tree.name = "Locomotion"
	tree.tree_root = graph
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	model.add_child(tree)
	tree.anim_player = tree.get_path_to(clips)
	tree.root_node = tree.get_path_to(clips.get_node(clips.root_node))
	tree.active = true
	return tree

func _strip_non_root_position_tracks(animation: Animation) -> void:
	# 移除原旧骨架导出残留的 1 帧静态四肢位移动画（如 L_Calf / L_Foot / R_Calf / R_Foot），
	# 防止新主角的膝盖与脚踝被旧骨架骨长拉扯或横向错位。
	for i in range(animation.get_track_count() - 1, -1, -1):
		if animation.track_get_type(i) != Animation.TYPE_POSITION_3D:
			continue
		var path := String(animation.track_get_path(i))
		var sep := path.find(":")
		if sep < 0:
			continue
		var bone_name := path.substr(sep + 1)
		if bone_name != "Root" and bone_name != "Hip" and bone_name != "Pelvis":
			animation.remove_track(i)

func build_camera() -> void:
	camera_rig = Node3D.new()
	camera_rig.set_script(CameraController)
	camera_rig.name = "CameraRig"
	camera_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera_rig.target = player
	var pitch := Node3D.new()
	pitch.rotation.x = deg_to_rad(-15)
	camera_rig.add_child(pitch)
	var arm := SpringArm3D.new()
	arm.margin = 0.2
	arm.collision_mask = 1
	var shape := SphereShape3D.new()
	shape.radius = 0.25
	arm.shape = shape
	pitch.add_child(arm)
	var camera := Camera3D.new()
	camera.current = true
	camera.fov = 65
	camera.near = 0.1
	arm.add_child(camera)
	camera_rig.pitch = pitch
	camera_rig.arm = arm
	player.camera_rig = camera_rig
	add_child(camera_rig)
