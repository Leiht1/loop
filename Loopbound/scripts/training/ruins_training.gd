extends "res://scripts/main.gd"

const GUARD := preload("res://scenes/enemies/ruins_guard.tscn")
const COMBAT := preload("res://scripts/combat/player_combat.gd")
const COMBAT_SKILL_HUD := preload("res://scripts/ui/combat_skill_hud.gd")
const ENCHANT_FORGE_UI := preload("res://scripts/ui/enchant_forge_ui.gd")
const GROUND := preload("res://assets/environment/ruins/courtyard.gdshader")
const ARCH := preload("res://assets/environment/ruins/wall-doorway-round.glb")
const WALL := preload("res://assets/environment/ruins/wall-broken.glb")
const PILLAR := preload("res://assets/environment/ruins/pillar-stone.glb")
const ROCK := preload("res://assets/environment/ruins/rock-large.glb")
const SLAB := preload("res://assets/environment/ruins/rock-wide.glb")
const TREE := preload("res://assets/environment/ruins/tree-high.glb")
const CROOKED := preload("res://assets/environment/ruins/tree-high-crooked.glb")
const LANTERN := preload("res://assets/environment/ruins/lantern.glb")

const TRAINING_GUARD_MAX_HEALTH: float = 3000.0
var guard: CharacterBody3D
var guards: Array[CharacterBody3D] = []
var active_hud_guard: CharacterBody3D = null
var status: Label
var guard_title_label: Label
var guard_bar: ProgressBar
var outcome: Label
var damage_flash: ColorRect
var skill_hud: Control
var enchant_forge_ui: CanvasLayer
var vignette: Tween
var feedback_time := 0.0
var round_over := false

func _ready() -> void:
	super._ready()
	build_hud()
	guard = spawn_training_guard($GuardSpawn.position)
	refresh_health()

func build_player() -> void:
	super.build_player()
	player.position = $PlayerSpawn.position
	var combat := COMBAT.new()
	combat.name = "Combat"
	player.add_child(combat)
	if combat.has_signal("deflect_succeeded"):
		combat.deflect_succeeded.connect(func(_attacker: Node, _pt: Vector3, _is_proj: bool) -> void:
			show_feedback("精准弹反！"))
	if combat.has_signal("elemental_resonance_triggered"):
		combat.elemental_resonance_triggered.connect(func(_res_type: StringName, _tgt: Node3D, _pos: Vector3) -> void:
			show_feedback("爆雷共鸣！"))

func _get_alive_guard_count() -> int:
	var count: int = 0
	for g: CharacterBody3D in guards:
		if is_instance_valid(g) and float(g.get("health")) > 0.0:
			count += 1
	return count

func _compute_f5_guard_spawn_position() -> Vector3:
	var base_pos: Vector3 = Vector3(0.0, 0.0, -2.0)
	if is_instance_valid(player):
		var fwd: Vector3 = Vector3.FORWARD
		if player.visual != null:
			fwd = -player.visual.global_basis.z
			fwd.y = 0.0
			fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
		var right: Vector3 = fwd.cross(Vector3.UP).normalized()
		var dist: float = randf_range(4.2, 5.8)
		var lateral: float = randf_range(-1.35, 1.35)
		base_pos = player.global_position + fwd * dist + right * lateral
		base_pos.x = clampf(base_pos.x, -8.8, 8.8)
		base_pos.z = clampf(base_pos.z, -10.2, 9.2)
		var to_player: Vector3 = Vector3(base_pos.x - player.global_position.x, 0.0, base_pos.z - player.global_position.z)
		if to_player.length() < 2.6:
			base_pos = Vector3(randf_range(-2.6, 2.6), 0.0, -2.0 + randf_range(-2.6, 2.6))
	# 向下射线检测自动贴地
	var world_3d: World3D = get_world_3d()
	if world_3d != null:
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(base_pos.x, 8.0, base_pos.z),
			Vector3(base_pos.x, -4.0, base_pos.z),
			1
		)
		var hit: Dictionary = world_3d.direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"] as Vector3
			base_pos.y = hit_pos.y + 0.02
			return base_pos
	base_pos.y = 0.06
	return base_pos

func spawn_training_guard(custom_pos: Vector3 = Vector3(INF, INF, INF)) -> CharacterBody3D:
	var spawn_pos: Vector3 = custom_pos if is_finite(custom_pos.x) else _compute_f5_guard_spawn_position()
	var inst: Node = GUARD.instantiate()
	var new_guard: CharacterBody3D = inst as CharacterBody3D
	new_guard.max_health = TRAINING_GUARD_MAX_HEALTH
	new_guard.position = spawn_pos
	new_guard.target = player
	if is_instance_valid(player):
		var to_p: Vector3 = player.global_position - spawn_pos
		to_p.y = 0.0
		if to_p.length_squared() > 0.01:
			new_guard.rotation.y = atan2(to_p.x, to_p.z)
	new_guard.attack_resolved.connect(on_guard_strike)
	new_guard.health_changed.connect(func() -> void:
		active_hud_guard = new_guard
		refresh_health())
	new_guard.defeated.connect(func() -> void:
		on_guard_defeated(new_guard))
	add_child(new_guard)
	guards.append(new_guard)
	active_hud_guard = new_guard
	guard = new_guard
	if DisplayServer.get_name() != "headless":
		VFXFactory.spawn_shockwave_ring(self, spawn_pos + Vector3.UP * 0.12, Vector3.UP, 2.4, 0.30, {
			"core_color": Color(1.0, 0.92, 0.72),
			"edge_color": Color(0.84, 0.54, 0.28),
			"ink_edge_color": Color(0.14, 0.08, 0.05),
			"ring_thickness": 0.09,
			"core_hdr": 3.4,
		})
	refresh_health()
	return new_guard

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
		spawn_training_guard()
		show_feedback("已生成新守卫（场上 %d 名）" % _get_alive_guard_count())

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
	guard_title_label = make_label("遗迹守卫（场上 1 名）", 13, Color("e1e9d9"))
	stack.add_child(guard_title_label)
	guard_bar = bar(Color("d39061"))
	guard_bar.max_value = TRAINING_GUARD_MAX_HEALTH
	guard_bar.value = TRAINING_GUARD_MAX_HEALTH
	stack.add_child(guard_bar)
	status = make_label(" ", 15, Color("f7d7a2"))
	stack.add_child(status)
	var controls := make_label("WASD 移动   Shift 奔跑   空格 闪避   左键/J 普攻   F 弹反   1/2/3/4 武器技能   右键 强化闪避(分身)   E 附魔台   Tab 切武器   F5 生成敌人", 14, Color("f6e9cb"))
	hud.add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 14)

	var combat_node: Node = player.get_node_or_null("Combat") if is_instance_valid(player) else null
	skill_hud = COMBAT_SKILL_HUD.new() as Control
	hud.add_child(skill_hud)
	if skill_hud.has_method("bind_combat"):
		skill_hud.bind_combat(combat_node)

	enchant_forge_ui = ENCHANT_FORGE_UI.new() as CanvasLayer
	add_child(enchant_forge_ui)
	if enchant_forge_ui.has_method("bind_combat"):
		enchant_forge_ui.bind_combat(combat_node)
	outcome = make_label("", 32, Color("ffefcb"))
	hud.add_child(outcome)
	outcome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outcome.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	outcome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outcome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func refresh_health() -> void:
	var alive_count: int = _get_alive_guard_count()
	if not is_instance_valid(active_hud_guard) or float(active_hud_guard.get("health")) <= 0.0:
		active_hud_guard = null
		for g: CharacterBody3D in guards:
			if is_instance_valid(g) and float(g.get("health")) > 0.0:
				active_hud_guard = g
				break
	if is_instance_valid(guard_title_label):
		if is_instance_valid(active_hud_guard):
			var cur_hp: int = int(ceil(float(active_hud_guard.get("health"))))
			var max_hp: int = int(round(float(active_hud_guard.get("max_health"))))
			guard_title_label.text = "遗迹守卫  %d / %d（场上 %d 名）" % [cur_hp, max_hp, alive_count]
		else:
			guard_title_label.text = "遗迹守卫（场上 0 名 · 按 F5 生成）"
	if is_instance_valid(guard_bar):
		if is_instance_valid(active_hud_guard):
			guard_bar.max_value = float(active_hud_guard.get("max_health"))
			guard_bar.value = float(active_hud_guard.get("health"))
		else:
			guard_bar.max_value = TRAINING_GUARD_MAX_HEALTH
			guard_bar.value = 0.0

func on_guard_strike(landed: bool, dodged: bool) -> void:
	if not landed:
		show_feedback("闪避成功" if dodged else "守卫攻击落空")
		return
	# 训练场玩家不死模式：完整保留受击盒、弹反判定与受击反馈，永不死亡也不触发重开
	show_feedback("受到守卫攻击")
	if vignette and vignette.is_running():
		vignette.kill()
	damage_flash.color.a = 0.24
	vignette = create_tween()
	vignette.tween_property(damage_flash, "color:a", 0.0, 0.28)
	camera_rig.dash_impact()

func on_guard_defeated(dead_guard: CharacterBody3D = null) -> void:
	if is_instance_valid(dead_guard):
		guards.erase(dead_guard)
		var st: SceneTree = get_tree()
		if st != null:
			st.create_timer(4.0).timeout.connect(func() -> void:
				if is_instance_valid(dead_guard):
					dead_guard.queue_free())
	refresh_health()
	show_feedback("守卫已击败（按 F5 生成新敌人）")

func show_feedback(message: String) -> void:
	status.text = message
	feedback_time = 1.1

func _process(delta: float) -> void:
	feedback_time = maxf(0, feedback_time - delta)
	if feedback_time == 0.0:
		status.text = " "





