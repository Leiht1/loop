extends "res://scripts/main.gd"
const SLOW_PREVIEW_SCALE := 0.25
var preview_time_scale := 1.0
var slow_preview := false
var preview_hint: Label

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_F6 and event.pressed and not event.echo:
		slow_preview = not slow_preview
		if slow_preview:
			preview_time_scale = Engine.time_scale
		Engine.time_scale = preview_time_scale * SLOW_PREVIEW_SCALE if slow_preview else preview_time_scale
		update_preview_hint()
		get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	if slow_preview:
		Engine.time_scale = preview_time_scale

func update_preview_hint() -> void:
	preview_hint.text = "F6 慢速预览  ·  " + ("0.25×" if slow_preview else "正常速度")

func build_arena() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("448bd0")
	sky_material.sky_horizon_color = Color("c6dff0")
	sky_material.ground_horizon_color = Color("c6dff0")
	world.environment.sky.sky_material = sky_material
	world.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	CombatVFX.configure_hdr_glow(world.environment)
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	block("Ground", Vector3(50, 1, 50), Vector3(0,-0.5,0), Color("84947b"))
	var dummy := StaticBody3D.new()
	dummy.set_script(preload("res://scripts/combat/dummy.gd"))
	dummy.name = "TrainingDummy"
	dummy.position = Vector3(-5,0,-3)
	add_child(dummy)
	var ranged_target := StaticBody3D.new()
	ranged_target.set_script(dummy.get_script())
	ranged_target.name = "EnergyThrustTarget"
	ranged_target.position = Vector3(0.26, 0, -9.0)
	add_child(ranged_target)
	var future := Marker3D.new()
	future.name = "FutureEnemySpawn"
	future.position = Vector3(10,0,0)
	add_child(future)
	for entry in [["训练木桩", Vector3(-5,0.05,-5)], ["回旋斩训练区", Vector3(5,0.05,-6)], ["敌人生成预留区", Vector3(10,0.05,-5)]]:
		var sign := Label3D.new()
		sign.text = entry[0]
		sign.position = entry[1]
		sign.rotation_degrees.x = -90
		sign.font_size = 64
		add_child(sign)
	var hud := CanvasLayer.new()
	var hint := Label.new()
	hint.text = "WASD 移动  ·  鼠标 转向  ·  按住 Alt 自由视角  ·  Shift 加速  ·  空格 闪避  ·  左键 / J 连按攻击  ·  Esc 释放鼠标\nQ 突进斩  ·  E 回旋斩  ·  R 剑气贯刺  ·  F 万剑归宗  ·  G 斩月  ·  T 苍龙破云  ·  V 八方剑影"
	hint.position = Vector2(24,24)
	hud.add_child(hint)
	preview_hint = Label.new()
	preview_hint.position = Vector2(24, 76)
	hud.add_child(preview_hint)
	update_preview_hint()
	add_child(hud)
func add_spin_targets(center: Vector3) -> Array[StaticBody3D]:
	var targets: Array[StaticBody3D] = []
	for offset in [Vector3(0, 0, -1.55), Vector3(1.55, 0, 0), Vector3(0, 0, 1.55),
			Vector3(-1.55, 0, 0), Vector3(2.5, 0, 0)]:
		var target := StaticBody3D.new()
		target.set_script(preload("res://scripts/combat/dummy.gd"))
		target.position = center + offset
		add_child(target)
		targets.append(target)
	return targets

func build_player() -> void:
	super.build_player()
	player.position = Vector3.ZERO
	var combat := Node.new()
	combat.name = "Combat"
	combat.set_script(preload("res://scripts/combat/player_combat.gd"))
	player.add_child(combat)
	add_spin_targets(Vector3(5, 0, -3))
