extends "res://scripts/main.gd"

const GUARD := preload("res://scenes/enemies/ruins_guard.tscn")
const COMBAT := preload("res://scripts/combat/player_combat.gd")
const COMBAT_SKILL_HUD := preload("res://scripts/ui/combat_skill_hud.gd")
const ENCHANT_FORGE_UI := preload("res://scripts/ui/enchant_forge_ui.gd")
const UIStyle: GDScript = preload("res://assets/ui/theme/loopbound_ui_style.gd")
const GROUND_SANDBOX_SHADER: Shader = preload("res://assets/shaders/vfx_sandbox_grid.gdshader")
const WALL: PackedScene = preload("res://assets/environment/ruins/wall-broken.glb")
const PILLAR: PackedScene = preload("res://assets/environment/ruins/pillar-stone.glb")
const ROCK: PackedScene = preload("res://assets/environment/ruins/rock-large.glb")
const DECAL_GROUND_VISUAL_LAYER_BIT: int = 1 << 9

const TRAINING_GUARD_MAX_HEALTH: float = 3000.0
const LIGHTING_PRESET_NAMES: Array[String] = [
	"阴天中性灰棚",
	"古刹黄昏",
	"正午亮光",
]
var guard: CharacterBody3D
var guards: Array[CharacterBody3D] = []
var active_hud_guard: CharacterBody3D = null
var status: Label
var guard_title_label: Label
var guard_bar: ProgressBar
var outcome: Label
var damage_flash: ColorRect
var training_info_panel: Control = null
var skill_hud: Control
var enchant_forge_ui: CanvasLayer
var vignette: Tween
var feedback_time: float = 0.0
var round_over: bool = false
var _arena_env: Environment = null
var _arena_sky: ProceduralSkyMaterial = null
var _arena_key_light: DirectionalLight3D = null
var _arena_rim_light: DirectionalLight3D = null
var _arena_cliff_mat: StandardMaterial3D = null
var _arena_curtain_mat: StandardMaterial3D = null
var _lighting_preset_index: int = 0

func _ready() -> void:
	super._ready()
	build_hud()
	guard = spawn_training_guard($GuardSpawn.position)
	refresh_health()
	if DisplayServer.get_name() != "headless":
		VFXFactory.prewarm_combat_vfx(self)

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
		combat.elemental_resonance_triggered.connect(_on_elemental_resonance_triggered)

func _on_elemental_resonance_triggered(resonance_type: StringName, _target: Node3D, _pos: Vector3) -> void:
	match resonance_type:
		&"fire_ink":
			show_feedback("焚墨共鸣!")
		&"lightning_ink":
			show_feedback("墨雷共鸣!")
		&"fire_ice":
			show_feedback("炽霜共鸣!")
		&"lightning_ice":
			show_feedback("寒雷共鸣!")
		&"ink_ice":
			show_feedback("寒江共鸣!")
		&"fire_lightning":
			show_feedback("爆雷共鸣!")
		_:
			pass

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
	# 工业标准阴天中性灰棚测试场（默认档）：兼顾黑烟、焦裂地痕、深色主角剪影与高亮火雷可读性，支持 F8 一键切换 3 套光照
	var world: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky.sun_angle_max = 0.0
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	CombatVFX.configure_hdr_glow(env)
	# 统一保持标准 ACES 与克制 HDR 辉光阈值，避免特效爆白
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.22
	env.glow_intensity = 0.42
	env.glow_bloom = 0.06
	if world == null:
		world = WorldEnvironment.new()
		world.name = "WorldEnvironment"
		world.environment = env
		add_child(world)
	else:
		world.environment = env
	_arena_env = env
	_arena_sky = sky

	# 主方向光（随 F8 光照预设切换角度、色温与亮度）
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "VFXSandboxKeyLight"
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 52.0
	add_child(sun)
	_arena_key_light = sun

	# 柔和轮廓补光（不投射阴影），保证各光照预设下角色与守卫边缘清晰立体
	var rim_light: DirectionalLight3D = DirectionalLight3D.new()
	rim_light.name = "VFXSandboxRimLight"
	rim_light.shadow_enabled = false
	add_child(rim_light)
	_arena_rim_light = rim_light

	# 中性哑光板岩灰测试网格地面（#2E333B ~ #363C45 + 1m 虚线格 + 1/2/3/4/5/10m 距离刻度环与正向标尺）
	block("CourtyardFloor", Vector3(160.0, 1.0, 160.0), Vector3(0.0, -0.5, 0.0), Color.WHITE)
	var floor_body: StaticBody3D = get_node("CourtyardFloor") as StaticBody3D
	var floor_mesh: MeshInstance3D = floor_body.get_child(0) as MeshInstance3D
	var surface: ShaderMaterial = ShaderMaterial.new()
	surface.shader = GROUND_SANDBOX_SHADER
	surface.set_shader_parameter("base_color_dark", Color("2E333B"))
	surface.set_shader_parameter("base_color_light", Color("363C45"))
	floor_mesh.material_override = surface
	# 地面专属 Decal 接收层（保留 Layer 1 相机可见 + Layer 10 仅供地面贴花投影，绝不污染角色/气浪）
	floor_mesh.layers = 1 | DECAL_GROUND_VISUAL_LAYER_BIT
	set_meta("decal_ground_cull_mask", DECAL_GROUND_VISUAL_LAYER_BIT)

	# 完整保留原四面空气墙碰撞边界与相机透视排除逻辑，保证战斗/移动判定不变
	for side: int in [-1, 1]:
		barrier(Vector3(float(side) * 14.7, 1.0, -1.0), Vector3(0.4, 2.0, 34.0))
		barrier(Vector3(0.0, 1.0, -1.0 + float(side) * 17.0), Vector3(30.0, 2.0, 0.4))

	# 外围哑光岩壁剪影环（随 F8 光照预设同步明暗基调，不抢中央 10m 标尺视野）
	var cliff_mat: StandardMaterial3D = StandardMaterial3D.new()
	cliff_mat.albedo_color = Color("3A404A")
	cliff_mat.roughness = 0.88
	cliff_mat.metallic_specular = 0.08
	cliff_mat.metallic = 0.0
	_arena_cliff_mat = cliff_mat

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7381
	const CLIFF_SEGMENTS: int = 20
	for i: int in range(CLIFF_SEGMENTS):
		var angle: float = (float(i) / float(CLIFF_SEGMENTS)) * TAU + rng.randf_range(-0.08, 0.08)
		var ring_dist: float = rng.randf_range(19.5, 24.5)
		var cliff_pos: Vector3 = Vector3(cos(angle) * ring_dist, -0.45, -1.0 + sin(angle) * ring_dist)
		var asset: PackedScene = ROCK if (i % 3 != 0) else (WALL if (i % 2 == 0) else PILLAR)
		var cliff_scale: float = rng.randf_range(4.2, 7.6) if asset == ROCK else rng.randf_range(2.6, 3.8)
		prop(asset, cliff_pos, rad_to_deg(-angle) + 90.0, cliff_scale, false, cliff_mat)

	# 360° 远景雾幕环带：高度克制在岩壁背侧，随 F8 光照预设匹配地平线色阶，保留上方天空氛围
	var curtain: MeshInstance3D = MeshInstance3D.new()
	curtain.name = "VFXSandboxHorizonCurtain"
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 38.0
	cyl.bottom_radius = 38.0
	cyl.height = 18.0
	cyl.radial_segments = 48
	cyl.cap_top = false
	cyl.cap_bottom = false
	curtain.mesh = cyl
	var curtain_mat: StandardMaterial3D = StandardMaterial3D.new()
	curtain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	curtain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	curtain_mat.albedo_color = Color("3B434F")
	curtain.material_override = curtain_mat
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	curtain.position = Vector3(0.0, 8.0, -1.0)
	add_child(curtain)
	_arena_curtain_mat = curtain_mat

	# 默认应用第 1 档：标准阴天中性灰棚
	_apply_lighting_preset(0)

func _apply_lighting_preset(preset_idx: int) -> void:
	_lighting_preset_index = posmod(preset_idx, LIGHTING_PRESET_NAMES.size())
	if _arena_env == null or _arena_sky == null or _arena_key_light == null or _arena_rim_light == null:
		return
	# 三档统一锁定 ACES 与克制 HDR Glow 基准
	_arena_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_arena_env.tonemap_exposure = 1.0
	_arena_env.glow_enabled = true
	_arena_env.glow_hdr_threshold = 1.22
	_arena_env.glow_intensity = 0.42
	_arena_env.glow_bloom = 0.06

	if _lighting_preset_index == 0:
		# 1. 阴天中性灰棚（默认调特效基准环境）
		_arena_key_light.rotation_degrees = Vector3(-56.0, -35.0, 0.0)
		_arena_key_light.light_color = Color("DCE5F2")
		_arena_key_light.light_energy = 0.68
		_arena_key_light.shadow_opacity = 0.58
		_arena_key_light.shadow_blur = 2.0

		_arena_rim_light.rotation_degrees = Vector3(-28.0, 145.0, 0.0)
		_arena_rim_light.light_color = Color("B8C7DC")
		_arena_rim_light.light_energy = 0.22

		_arena_env.ambient_light_color = Color("4A5568")
		_arena_env.ambient_light_energy = 0.42
		_arena_env.fog_light_color = Color("3E4652")
		_arena_env.fog_density = 0.012
		_arena_env.fog_light_energy = 0.46
		_arena_env.fog_sky_affect = 0.65

		_arena_sky.sky_top_color = Color("4A5464")
		_arena_sky.sky_horizon_color = Color("6C7685")
		_arena_sky.ground_horizon_color = Color("3E4550")
		_arena_sky.ground_bottom_color = Color("2A3038")
		_arena_sky.sky_energy_multiplier = 0.46
		_arena_sky.ground_energy_multiplier = 0.38

		if _arena_cliff_mat != null:
			_arena_cliff_mat.albedo_color = Color("3A404A")
		if _arena_curtain_mat != null:
			_arena_curtain_mat.albedo_color = Color("3B434F")
	elif _lighting_preset_index == 1:
		# 2. 古刹黄昏（暖暮斜阳 + 紫灰环境光，接近真实武侠关卡氛围）
		_arena_key_light.rotation_degrees = Vector3(-24.0, -52.0, 0.0)
		_arena_key_light.light_color = Color("FFA96A")
		_arena_key_light.light_energy = 0.95
		_arena_key_light.shadow_opacity = 0.68
		_arena_key_light.shadow_blur = 1.6

		_arena_rim_light.rotation_degrees = Vector3(-22.0, 128.0, 0.0)
		_arena_rim_light.light_color = Color("7C6F94")
		_arena_rim_light.light_energy = 0.24

		_arena_env.ambient_light_color = Color("5B4E68")
		_arena_env.ambient_light_energy = 0.44
		_arena_env.fog_light_color = Color("5C4652")
		_arena_env.fog_density = 0.013
		_arena_env.fog_light_energy = 0.54
		_arena_env.fog_sky_affect = 0.60

		_arena_sky.sky_top_color = Color("2E2A45")
		_arena_sky.sky_horizon_color = Color("C87B56")
		_arena_sky.ground_horizon_color = Color("4B3A44")
		_arena_sky.ground_bottom_color = Color("2A232D")
		_arena_sky.sky_energy_multiplier = 0.56
		_arena_sky.ground_energy_multiplier = 0.36

		if _arena_cliff_mat != null:
			_arena_cliff_mat.albedo_color = Color("3D353C")
		if _arena_curtain_mat != null:
			_arena_curtain_mat.albedo_color = Color("4E3D49")
	else:
		# 3. 正午亮光（亮场景压测：检验特效在高环境光下是否发白或丢失层次）
		_arena_key_light.rotation_degrees = Vector3(-72.0, -28.0, 0.0)
		_arena_key_light.light_color = Color("FFF7EA")
		_arena_key_light.light_energy = 1.35
		_arena_key_light.shadow_opacity = 0.62
		_arena_key_light.shadow_blur = 1.4

		_arena_rim_light.rotation_degrees = Vector3(-30.0, 152.0, 0.0)
		_arena_rim_light.light_color = Color("C8DCF4")
		_arena_rim_light.light_energy = 0.28

		_arena_env.ambient_light_color = Color("7D8FA8")
		_arena_env.ambient_light_energy = 0.56
		_arena_env.fog_light_color = Color("9DB1C7")
		_arena_env.fog_density = 0.008
		_arena_env.fog_light_energy = 0.72
		_arena_env.fog_sky_affect = 0.50

		_arena_sky.sky_top_color = Color("5383B8")
		_arena_sky.sky_horizon_color = Color("B8CCE0")
		_arena_sky.ground_horizon_color = Color("6B7682")
		_arena_sky.ground_bottom_color = Color("4A525C")
		_arena_sky.sky_energy_multiplier = 0.80
		_arena_sky.ground_energy_multiplier = 0.52

		if _arena_cliff_mat != null:
			_arena_cliff_mat.albedo_color = Color("4C535E")
		if _arena_curtain_mat != null:
			_arena_curtain_mat.albedo_color = Color("91A6BC")

func _cycle_lighting_preset() -> void:
	var next_idx: int = (_lighting_preset_index + 1) % LIGHTING_PRESET_NAMES.size()
	_apply_lighting_preset(next_idx)
	var preset_name: String = LIGHTING_PRESET_NAMES[_lighting_preset_index]
	show_feedback("光照预设 [F8]：%s（%d/%d）" % [preset_name, _lighting_preset_index + 1, LIGHTING_PRESET_NAMES.size()])

func prop(asset: PackedScene, at: Vector3, yaw: float, size: float, solid: bool = false, override_mat: Material = null) -> void:
	var inst: Node = asset.instantiate()
	var item: Node3D = inst as Node3D
	item.position = at
	item.rotation_degrees.y = yaw + (90.0 if asset == WALL else 0.0)
	item.scale = Vector3.ONE * size
	add_child(item)
	if override_mat != null:
		if item is MeshInstance3D:
			var root_mi: MeshInstance3D = item as MeshInstance3D
			root_mi.material_override = override_mat
		for node: Node in item.find_children("*", "MeshInstance3D", true, false):
			var child_mi: MeshInstance3D = node as MeshInstance3D
			if child_mi != null:
				child_mi.material_override = override_mat
	if solid:
		for node: Node in item.find_children("*", "MeshInstance3D", true, false):
			var solid_mi: MeshInstance3D = node as MeshInstance3D
			if solid_mi != null:
				solid_mi.create_trimesh_collision()
		if item is MeshInstance3D:
			(item as MeshInstance3D).create_trimesh_collision()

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
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.physical_keycode == KEY_F5:
				get_viewport().set_input_as_handled()
				spawn_training_guard()
				show_feedback("已生成新守卫（场上 %d 名）" % _get_alive_guard_count())
			elif key_event.physical_keycode == KEY_F8:
				get_viewport().set_input_as_handled()
				_cycle_lighting_preset()

func make_label(text: String, size: int, shade: Color) -> Label:
	return UIStyle.make_label(text, size, shade, 2)

func bar(tint: Color) -> ProgressBar:
	var progress: ProgressBar = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(204.0, 6.0)
	var under: StyleBoxFlat = StyleBoxFlat.new()
	under.bg_color = Color(0.039, 0.047, 0.063, 0.76)
	under.border_color = Color(UIStyle.COL_ANTIQUE_GOLD.r, UIStyle.COL_ANTIQUE_GOLD.g, UIStyle.COL_ANTIQUE_GOLD.b, 0.42)
	under.set_border_width_all(1)
	under.set_corner_radius_all(1)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = tint
	fill.set_corner_radius_all(1)
	progress.add_theme_stylebox_override("background", under)
	progress.add_theme_stylebox_override("fill", fill)
	return progress

func build_hud() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.name = "CombatHUDLayer"
	add_child(hud)
	damage_flash = ColorRect.new()
	damage_flash.color = Color("9f372b00")
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(damage_flash)
	damage_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 左上角试炼信息：移除实心黑矩形，改为左深右透明横向水墨渐隐底纹 + 极细古铜左竖线
	training_info_panel = Control.new()
	training_info_panel.name = "TrainingInfoPanel"
	training_info_panel.position = Vector2(18.0, 16.0)
	training_info_panel.size = Vector2(386.0, 124.0)
	training_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	training_info_panel.theme = UIStyle.get_theme()
	hud.add_child(training_info_panel)

	var wash_bg: TextureRect = TextureRect.new()
	wash_bg.name = "InkWashBackdrop"
	wash_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash_bg.texture = UIStyle.get_horizontal_ink_wash_texture(384, 128, 0.74)
	wash_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash_bg.stretch_mode = TextureRect.STRETCH_SCALE
	wash_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	training_info_panel.add_child(wash_bg)

	var left_bronze_line: TextureRect = TextureRect.new()
	left_bronze_line.name = "LeftBronzeLine"
	left_bronze_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_bronze_line.texture = UIStyle.get_vertical_bronze_line_texture(100)
	left_bronze_line.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left_bronze_line.stretch_mode = TextureRect.STRETCH_SCALE
	left_bronze_line.position = Vector2(2.0, 12.0)
	left_bronze_line.size = Vector2(2.0, 100.0)
	training_info_panel.add_child(left_bronze_line)

	var stack: VBoxContainer = VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.position = Vector2(15.0, 10.0)
	stack.size = Vector2(356.0, 104.0)
	stack.add_theme_constant_override("separation", 5)
	training_info_panel.add_child(stack)
	stack.add_child(make_label("回环   /   遗迹试炼", 24, Color("f6e9cb")))
	guard_title_label = make_label("遗迹守卫（场上 1 名）", 13, Color("e1e9d9"))
	stack.add_child(guard_title_label)
	guard_bar = bar(UIStyle.COL_CINNABAR_BRIGHT)
	guard_bar.max_value = TRAINING_GUARD_MAX_HEALTH
	guard_bar.value = TRAINING_GUARD_MAX_HEALTH
	stack.add_child(guard_bar)
	status = make_label(" ", 15, Color("f7d7a2"))
	stack.add_child(status)

	var combat_node: Node = player.get_node_or_null("Combat") if is_instance_valid(player) else null
	skill_hud = COMBAT_SKILL_HUD.new() as Control
	hud.add_child(skill_hud)
	if skill_hud.has_method("bind_combat"):
		skill_hud.bind_combat(combat_node)

	outcome = make_label("", 32, Color("ffefcb"))
	hud.add_child(outcome)
	outcome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outcome.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	outcome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outcome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	enchant_forge_ui = ENCHANT_FORGE_UI.new() as CanvasLayer
	add_child(enchant_forge_ui)
	if enchant_forge_ui.has_method("bind_combat"):
		enchant_forge_ui.bind_combat(combat_node)
	if enchant_forge_ui.has_method("bind_hud_nodes"):
		var hud_nodes: Array[CanvasItem] = [skill_hud, training_info_panel, outcome]
		enchant_forge_ui.bind_hud_nodes(hud_nodes)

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





