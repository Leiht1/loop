extends "res://scripts/main.gd"

const GUARD := preload("res://scenes/enemies/ruins_guard.tscn")
const COMBAT := preload("res://scripts/combat/player_combat.gd")
const GROUND := preload("res://assets/environment/ruins/courtyard.gdshader")
const ARCH := preload("res://assets/environment/ruins/wall-doorway-round.glb")
const WALL := preload("res://assets/environment/ruins/wall-broken.glb")
const PILLAR := preload("res://assets/environment/ruins/pillar-stone.glb")
const ROCK := preload("res://assets/environment/ruins/rock-large.glb")
const SLAB := preload("res://assets/environment/ruins/rock-wide.glb")
const TREE := preload("res://assets/environment/ruins/tree-high.glb")
const CROOKED := preload("res://assets/environment/ruins/tree-high-crooked.glb")
const LANTERN := preload("res://assets/environment/ruins/lantern.glb")

const MAX_PLAYER_HEALTH := 100
var player_health := MAX_PLAYER_HEALTH
var guard: CharacterBody3D
var status: Label
var guard_bar: ProgressBar
var player_bar: ProgressBar
var outcome: Label
var damage_flash: ColorRect
var vignette: Tween
var feedback_time := 0.0
var round_over := false

func _ready() -> void:
	super._ready()
	guard = GUARD.instantiate()
	guard.position = $GuardSpawn.position
	guard.target = player
	guard.attack_resolved.connect(on_guard_strike)
	guard.health_changed.connect(refresh_health)
	guard.defeated.connect(on_guard_defeated)
	add_child(guard)
	build_hud()
	refresh_health()

func build_player() -> void:
	super.build_player()
	player.position = $PlayerSpawn.position
	var combat := COMBAT.new()
	combat.name = "Combat"
	player.add_child(combat)

func build_camera() -> void:
	super.build_camera()
	camera_rig.pitch.position.x = 0.57
	camera_rig.distance = 5.4
	camera_rig.arm.spring_length = camera_rig.distance
	for wall in camera_barriers:
		camera_rig.arm.add_excluded_object(wall.get_rid())

func build_arena() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("467d9b")
	sky.sky_horizon_color = Color("cedbd1")
	sky.ground_horizon_color = Color("b4c6b0")
	sky.ground_bottom_color = Color("768367")
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfdfd4")
	env.ambient_light_energy = 0.66
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("a7bdb5")
	env.fog_density = 0.007
	env.fog_light_energy = 0.83
	CombatVFX.configure_hdr_glow(env)
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -38, 0)
	sun.light_color = Color("fff1d9")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 52.0
	add_child(sun)
	block("CourtyardFloor", Vector3(160, 1, 160), Vector3(0, -0.5, 0), Color.WHITE)
	var surface := ShaderMaterial.new()
	surface.shader = GROUND
	get_node("CourtyardFloor").get_child(0).material_override = surface

	# Stone structures and low rubble frame the open center and leave room for rolls.
	prop(ARCH, Vector3(0, 0, -13.3), 0, 4.8, true)
	for side in [-1, 1]:
		prop(PILLAR, Vector3(side * 4.35, 0, -14.9), 8 * side, 2.25, true)
		prop(WALL, Vector3(side * 7.1, 0, -15.1), -8 * side, 2.8, true)
		prop(WALL, Vector3(side * 11.2, 0, -11.1), 80 * side, 2.6, true)
		prop(WALL, Vector3(side * 11.8, 0, 2.3), 101 * side, 2.2, true)
		prop(PILLAR, Vector3(side * 8.4, 0, 7.7), 20 * side, 1.3, true)
		prop(LANTERN, Vector3(side * 4.35, 0, -13.95), 0, 1.05)
		prop(ROCK, Vector3(side * 12.1, 0, 10.6), 48 * side, 3.6, true)
		prop(SLAB, Vector3(side * 8.1, 0, -6.6), 32 * side, 1.6, true)
		prop(CROOKED, Vector3(side * 11.5, 0, -17.5), 28 * side, 3.3)
		prop(TREE, Vector3(side * 16.4, 0, 1.2), 46 * side, 3.4)
		prop(CROOKED, Vector3(side * 15.8, 0, -8.6), 111 * side, 2.9)
		# Reserve extra ground behind barriers for camera clearance.
		barrier(Vector3(side * 14.7, 1, -1.0), Vector3(0.4, 2, 34))
		barrier(Vector3(0, 1, -1.0 + side * 17), Vector3(30, 2, 0.4))

	var rng := RandomNumberGenerator.new()
	rng.seed = 7381
	for i in 42:
		var x := rng.randf_range(-53, 53)
		var z := rng.randf_range(-58, 28)
		if absf(x) < 16 and z > -19:
			continue
		prop(TREE if i % 3 else CROOKED, Vector3(x, 0, z), rng.randf_range(0, 360), rng.randf_range(2.4, 4.3))
	for i in 24:
		var side := -1 if i % 2 == 0 else 1
		var x := rng.randf_range(9.6, 15.3) * side
		var z := rng.randf_range(-16, 14)
		prop(SLAB if i % 3 else ROCK, Vector3(x, -0.08, z), rng.randf_range(0, 360), rng.randf_range(0.6, 1.6))
	for i in 14:
		var x := (i - 6.5) * 8.0 + rng.randf_range(-2.4, 2.4)
		var ridge_scale := lerpf(8.0, 15.5, clampf(absf(x) / 42.0, 0.0, 1.0))
		prop(ROCK, Vector3(x, -1.3, -50 + rng.randf_range(-8, 5)), rng.randf_range(0, 360), ridge_scale + rng.randf_range(-3.0, 2.0))

func prop(asset: PackedScene, at: Vector3, yaw: float, size: float, solid := false) -> void:
	var item := asset.instantiate() as Node3D
	item.position = at
	item.rotation_degrees.y = yaw + (90.0 if asset == WALL or asset == ARCH else 0.0)
	item.scale = Vector3.ONE * size
	add_child(item)
	if solid:
		for node in item.find_children("*", "MeshInstance3D", true, false):
			node.create_trimesh_collision()
		if item is MeshInstance3D:
			item.create_trimesh_collision()

func barrier(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	# Same collision as stone for characters/projectiles; the camera can see past it.
	body.collision_layer = 1
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	camera_barriers.append(body)

var camera_barriers: Array[StaticBody3D] = []

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_F5 and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		get_tree().reload_current_scene()

func make_label(text: String, size: int, shade: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", shade)
	label.add_theme_color_override("font_outline_color", Color("101b19c0"))
	label.add_theme_constant_override("outline_size", 3)
	return label

func bar(tint: Color) -> ProgressBar:
	var progress := ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(188, 7)
	var under := StyleBoxFlat.new()
	under.bg_color = Color("162522c9")
	var fill := StyleBoxFlat.new()
	fill.bg_color = tint
	progress.add_theme_stylebox_override("background", under)
	progress.add_theme_stylebox_override("fill", fill)
	return progress

func build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	damage_flash = ColorRect.new()
	damage_flash.color = Color("9f372b00")
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(damage_flash)
	damage_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 18)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color("15221ec0")
	backing.corner_radius_top_left = 4
	backing.corner_radius_top_right = 4
	backing.corner_radius_bottom_left = 4
	backing.corner_radius_bottom_right = 4
	backing.content_margin_left = 14
	backing.content_margin_right = 14
	backing.content_margin_top = 10
	backing.content_margin_bottom = 9
	panel.add_theme_stylebox_override("panel", backing)
	hud.add_child(panel)
	panel.add_child(stack)
	stack.add_theme_constant_override("separation", 6)
	stack.add_child(make_label("回环   /   遗迹试炼", 25, Color("f6e9cb")))
	stack.add_child(make_label("游侠", 13, Color("e1e9d9")))
	player_bar = bar(Color("75b2a3"))
	stack.add_child(player_bar)
	stack.add_child(make_label("遗迹守卫", 13, Color("e1e9d9")))
	guard_bar = bar(Color("d39061"))
	guard_bar.max_value = guard.max_health
	stack.add_child(guard_bar)
	status = make_label(" ", 15, Color("f7d7a2"))
	stack.add_child(status)
	var controls := make_label("WASD 移动   Shift 奔跑   空格 闪避   左键 / J 连击   Q 突进斩   E 回旋斩   R 剑气贯刺   F 万剑归宗   G 斩月   T 苍龙破云   V 八方剑影   F5 重开", 14, Color("f6e9cb"))
	hud.add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 21)
	outcome = make_label("", 32, Color("ffefcb"))
	hud.add_child(outcome)
	outcome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outcome.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	outcome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outcome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func refresh_health() -> void:
	player_bar.value = player_health
	guard_bar.value = guard.health

func on_guard_strike(landed: bool, dodged: bool) -> void:
	if round_over:
		return
	if not landed:
		show_feedback("闪避成功" if dodged else "守卫攻击落空")
		return
	player_health = maxi(0, player_health - 20)
	refresh_health()
	show_feedback("受到守卫攻击")
	if vignette and vignette.is_running():
		vignette.kill()
	damage_flash.color.a = 0.24
	vignette = create_tween()
	vignette.tween_property(damage_flash, "color:a", 0.0, 0.28)
	camera_rig.dash_impact()
	if player_health == 0:
		round_over = true
		guard.end_round()
		player.set_physics_process(false)
		player.get_node("Combat").process_mode = Node.PROCESS_MODE_DISABLED
		outcome.text = "试炼失败\nF5 再试一次"

func on_guard_defeated() -> void:
	round_over = true
	outcome.text = "守卫已倒下\nF5 开始下一轮"

func show_feedback(message: String) -> void:
	status.text = message
	feedback_time = 1.1

func _process(delta: float) -> void:
	feedback_time = maxf(0, feedback_time - delta)
	if feedback_time == 0.0:
		status.text = " "





