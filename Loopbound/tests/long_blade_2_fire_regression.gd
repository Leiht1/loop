extends SceneTree

## 长刀 2 技能（挽月·双弧斩）&"fire" 纯火标杆重构 —— 几何对齐与全红线回归测试

const VFXFactoryScript: GDScript = preload("res://scripts/vfx/vfx_factory.gd")
const LONG_BLADE_RES: WeaponData = preload("res://assets/weapons/long_blade.tres")

var failures: int = 0
var arena: Node = null
var player: CharacterBody3D = null
var combat: Node = null
var weapon: Node3D = null
var guard: CharacterBody3D = null

func _initialize() -> void:
	call_deferred("run")

func frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame

func tap(action_name: String, hold_frames: int = 2) -> void:
	Input.action_press(action_name)
	await frames(hold_frames)
	Input.action_release(action_name)

func check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		failures += 1

func reset_state(p_pos: Vector3, g_pos: Vector3) -> void:
	for act: String in ["skill_slot_1", "skill_slot_2", "skill_slot_3", "skill_slot_4", "enhanced_dodge", "dodge", "attack"]:
		if InputMap.has_action(act):
			Input.action_release(act)
	var active_sk: Node = combat.get_active_skill() as Node
	if active_sk != null and active_sk.has_method("cancel"):
		active_sk.cancel()
	combat.finish()
	combat.clear_input_buffer()
	combat.enhanced_dodge_cooldown_remaining = 0.0
	for s: Node in combat.get_all_skills():
		s.cooldown_remaining = 0.0
	player.dodging = false
	player.global_position = p_pos
	player.velocity = Vector3.ZERO
	player.visual.rotation.y = 0.0
	player.reset_physics_interpolation()
	guard.max_health = 5000.0
	guard.health = 5000.0
	guard.global_position = g_pos
	guard.velocity = Vector3.ZERO
	if guard.has_method("clear_element_mark"):
		guard.clear_element_mark()
	if "_resonance_immunity_remaining" in guard:
		guard.set("_resonance_immunity_remaining", 0.0)
	guard.reset_physics_interpolation()
	await frames(6)

func run() -> void:
	# 1. 专属贴图、黑体 LUT 与高分段立体 3D Arc Mesh 1:1 几何边界审计
	var flow_tex: Texture2D = VFXFactoryScript.get_fire_slash_flow_texture()
	var ero_tex: Texture2D = VFXFactoryScript.get_fire_slash_erosion_texture()
	var smk_tex: Texture2D = VFXFactoryScript.get_fire_slash_smoke_texture()
	var bb_lut: GradientTexture1D = VFXFactoryScript.get_fire_slash_blackbody_lut()
	check(flow_tex != null and ero_tex != null and smk_tex != null and bb_lut != null,
		"dedicated fire_slash textures (flow/erosion/smoke) and GradientTexture1D blackbody LUT load cleanly")

	var hit_r: float = float(LONG_BLADE_RES.blade_length) * 1.8
	var vis_outer_r: float = hit_r * 1.022
	var arc_m1: ArrayMesh = VFXFactoryScript._get_fire_slash_3d_arc_mesh(300.0, hit_r * 0.36, vis_outer_r, -1.0, 0.34)
	var aabb1: AABB = arc_m1.get_aabb()
	var max_x: float = aabb1.position.x + aabb1.size.x
	var min_x: float = aabb1.position.x
	var center_x: float = (max_x + min_x) * 0.5
	var front_reach: float = -aabb1.position.z
	var expand_pct: float = (front_reach / hit_r - 1.0) * 100.0
	check(
		absf(center_x) < 0.005
		and expand_pct >= -0.1 and expand_pct <= 5.0
		and aabb1.size.y > 0.32,
		"3D Fire Arc Mesh is 1:1 centered (center_x=%.4f, front_expand=+%.2f%% <= +5%%, stereo_height=%.3fm)" % [center_x, expand_pct, aabb1.size.y]
	)

	# 2. 启动训练场进行实战链路回归
	var scene_packed: PackedScene = load("res://scenes/training/ruins_training_field.tscn") as PackedScene
	arena = scene_packed.instantiate()
	root.add_child(arena)
	await frames(12)

	player = arena.get("player") as CharacterBody3D
	combat = player.get_node("Combat")
	weapon = combat.get("weapon") as Node3D
	guard = arena.get("guard") as CharacterBody3D
	# 暂停守卫主动出招移动干扰，专注精确距离与印记时序验证
	guard.set_physics_process(false)

	var hit_log: Array[Dictionary] = []
	combat.hit_landed.connect(func(tgt: Node, dmg: float, elem: StringName, is_sk: bool, sk_id: StringName) -> void:
		hit_log.append({"target": tgt, "damage": dmg, "element": elem, "is_skill": is_sk, "skill_id": sk_id}))

	var resonance_count: Array[int] = [0]
	combat.elemental_resonance_triggered.connect(func(res_type: StringName, _tgt: Node3D, _pos: Vector3) -> void:
		if res_type == &"fire_lightning":
			resonance_count[0] += 1)

	# 切换至长刀武器（槽位 2 武器）
	await tap("weapon_slot_2")
	await frames(4)
	var lb_skill2: Node = combat.get_skill_for_slot("2") as Node
	check(lb_skill2 != null and lb_skill2.get_skill_id() == &"long_blade_crescent_twin",
		"Long Blade slot 2 binds long_blade_crescent_twin")

	# 3. 回归 A：&"none" 无属性冷钢原版行为与刀光开关保持不变
	combat.set_skill_slot_element("2", &"none")
	await reset_state(Vector3(0.0, 0.05, 1.80), Vector3(0.0, 0.05, 0.0))
	hit_log.clear()
	var none_saw_blade_trail: bool = false
	await tap("skill_slot_2")
	for _f: int in range(68):
		await frames(1)
		var fx_n: Node = lb_skill2.get("effects") as Node
		if fx_n != null and bool(fx_n.get("trail_active")):
			none_saw_blade_trail = true
	check(
		hit_log.size() == 2
		and hit_log[0]["element"] == &"none"
		and hit_log[1]["element"] == &"none"
		and none_saw_blade_trail,
		"&'none' cold steel slot 2 deals 2 hits and keeps original blade trail active"
	)

	# 4. 回归 B：&"fire" 纯火模式彻底关闭原白光丝带底片，双段精准命中且不自触发共鸣
	combat.set_skill_slot_element("2", &"fire")
	await reset_state(Vector3(0.0, 0.05, 1.80), Vector3(0.0, 0.05, 0.0))
	hit_log.clear()
	resonance_count[0] = 0
	var fire_any_old_trail: bool = false
	await tap("skill_slot_2")
	for _f: int in range(68):
		await frames(1)
		var cur_sk: Node = combat.get_active_skill() as Node
		if cur_sk != null:
			var fx_f: Node = cur_sk.get("effects") as Node
			if fx_f != null and bool(fx_f.get("trail_active")):
				fire_any_old_trail = true
	check(
		hit_log.size() == 2
		and hit_log[0]["element"] == &"fire"
		and hit_log[1]["element"] == &"fire"
		and not fire_any_old_trail
		and bool(lb_skill2.get("fire_wave1_spawned"))
		and bool(lb_skill2.get("fire_wave2_spawned"))
		and resonance_count[0] == 0,
		"&'fire' slot 2 disables old white blade trail (old_trail=%s), fires both pure fire waves, lands 2 fire hits without self-resonance" % str(fire_any_old_trail)
	)

	# 5. 回归 C：F 键 deflect_gold 最高色相优先级（即使附魔 &"fire" 亦优先输出鎏金白金）
	var gold_pal: Dictionary = VFXFactoryScript.get_deflect_gold_palette()
	check(
		int(gold_pal.get("effect_mode", -1)) == 0
		and (gold_pal["core_color"] as Color).is_equal_approx(VFXFactoryScript.DEFLECT_GOLD_CORE_COLOR),
		"F deflect_gold palette keeps highest priority effect_mode=0 gold core"
	)

	# 6. 回归 D：ShadowCloneActor 右键强化闪避接管长刀 2 技能 &"fire" + 0.8s 头顶印记 + 火雷共鸣 + 2.5s 免疫
	combat.set_skill_slot_element("2", &"fire")
	combat.set_skill_slot_element("1", &"lightning")
	await reset_state(Vector3(0.0, 0.05, 1.80), Vector3(0.0, 0.05, 0.0))
	hit_log.clear()
	resonance_count[0] = 0

	await tap("skill_slot_2")
	for _f: int in range(10):
		await frames(1)
		if combat.get_current_action_elapsed() >= 0.16:
			break
	# 挥砍途中触发右键强化闪避生成残影分身接管长刀 2 技能
	await tap("enhanced_dodge")
	await frames(3)
	var clones: Array[Node] = get_nodes_in_group("shadow_clones")
	check(clones.size() == 1, "RMB enhanced dodge spawns ShadowCloneActor mid-cast of Long Blade slot 2 &'fire'")

	# 等待分身打完剩余第 1/2 斩进入 0.8s lingering，此时守卫头顶必须挂有 &"fire" 印记
	var clone_entered_linger: bool = false
	for _f: int in range(70):
		await frames(1)
		if not clones.is_empty() and is_instance_valid(clones[0]):
			if clones[0].get("lifecycle_state") == &"lingering":
				clone_entered_linger = true
				break
	var mark_elem_during_linger: StringName = guard.get("active_element_mark") as StringName
	var mark_src_id: int = int(guard.get("mark_source_cast_id"))
	var clone_src_id: int = int(clones[0].get("source_cast_id")) if (not clones.is_empty() and is_instance_valid(clones[0])) else -1
	check(clone_entered_linger and mark_elem_during_linger == &"fire" and mark_src_id > 0 and mark_src_id == clone_src_id,
		"ShadowCloneActor enters 0.8s linger and keeps &'fire' mark bound to source_cast_id=%d" % mark_src_id)

	# 本体用槽位 1 (&"lightning") 攻击处于火印记下的守卫 -> 立即触发火雷共鸣！
	player.dodging = false
	player.global_position = Vector3(0.0, 0.05, 3.2)
	player.visual.rotation.y = 0.0
	player.reset_physics_interpolation()
	await frames(2)
	await tap("skill_slot_1")
	for _f: int in range(36):
		await frames(1)
		if resonance_count[0] >= 1:
			break
	check(resonance_count[0] == 1, "Player &'lightning' hit during clone's 0.8s &'fire' mark triggers fire_lightning resonance")

	# 验证 2.5s 共鸣免疫期内不会重复触发第二次共鸣
	if guard.has_method("apply_element_hit"):
		var imm_res1: Dictionary = guard.apply_element_hit(&"fire", 999901) as Dictionary
		var imm_res2: Dictionary = guard.apply_element_hit(&"lightning", 999902) as Dictionary
		check(not bool(imm_res1.get("triggered_resonance", false)) and not bool(imm_res2.get("triggered_resonance", false)),
			"2.5s resonance immunity blocks re-trigger during cooldown")

	# 等待分身 0.8s 余韵 + 0.28s 渐隐彻底销毁无残留
	for _f: int in range(95):
		await frames(1)
		if get_nodes_in_group("shadow_clones").is_empty():
			break
	check(get_nodes_in_group("shadow_clones").is_empty(),
		"ShadowCloneActor cleans up completely with zero residual clone nodes")

	print("LONG_BLADE_2_FIRE_REGRESSION_FAILURES=%d" % failures)
	quit(int(failures > 0))
