class_name ShadowCloneActor
extends CharacterBody3D

## 强化闪避（右键）生成的半透明残影分身：
## - 不接管相机、不读取输入、不自动索敌、不阻挡玩家/敌人碰撞（collision_layer = 0）
## - 攻击/技能中触发：无缝接管本体被中断的技能或普攻剩余阶段（完整延续骨骼动作、残余判定框与特效）
## - 非攻击状态触发：在原地生成保持当前朝向与待机持武姿态的静态半透明分身（无伤害），停留 0.8s 后渐隐消散
## - 收招最后一帧定格保留 0.8s 残影余韵（保持活跃 source_cast_id 生命周期，余韵结束瞬间清除敌人头顶印记），随后渐隐销毁

const HERO_MODEL_SCENE: PackedScene = preload("res://assets/characters/hero/xianxia_hero.glb")
const WEAPON_SCRIPT: Script = preload("res://scripts/combat/weapon.gd")
const GHOST_SHADER: Shader = preload("res://assets/vfx/common/ink_afterimage.gdshader")
const VFXFactoryScript: GDScript = preload("res://scripts/vfx/vfx_factory.gd")

const LINGER_DURATION: float = 0.8
const FADE_DURATION: float = 0.28
const MAX_EXECUTION_TIME: float = 6.0

signal clone_hit_landed(clone: Node, target: Node, damage: float, element_type: StringName, skill_id: StringName)
signal clone_linger_started(clone: Node)
signal clone_expired(clone: Node)

## 供绑定敌人头顶元素印记与共鸣检测读取的核心属性
var clone_id: int = 0
var source_cast_id: int = 0
var source_element: StringName = &"none"
var source_skill_id: StringName = &""
var source_weapon_id: StringName = &""
var _cast_expiry_notified: bool = false
## 生命周期阶段：&"executing" -> &"lingering" -> &"fading" -> &"expired"
var lifecycle_state: StringName = &"executing"

## 兼容技能脚本读取的 body / combat 接口属性（不接管相机与玩家输入）
var visual: Node3D = null
var camera_rig: Node3D = null
var animation_driver: Node = null
var dodging: bool = false
var last_move_direction: Vector3 = Vector3.ZERO
var current_weapon: WeaponData = null
var input_buffer: Array[Dictionary] = []

var _owner_combat: Node = null
var _model_root: Node3D = null
var _skeleton: Skeleton3D = null
var _weapon_socket: BoneAttachment3D = null
var _clone_weapon: Node3D = null
var _clone_anim_player: AnimationPlayer = null
var _clone_tree: AnimationTree = null
var _ghost_materials: Array[ShaderMaterial] = []
var _vapor_ink_particles: CPUParticles3D = null
var _vapor_silver_particles: GPUParticles3D = null

var _taken_skill: Node = null
var _anim_action_name: String = ""
var _anim_clip_length: float = 0.0
var _exec_elapsed: float = 0.0
var _linger_remaining: float = 0.0
var _fade_elapsed: float = 0.0

## 普攻残余接管模式 / 静态待机分身模式
var _light_attack_mode: bool = false
var _static_idle_mode: bool = false
var _light_attack_end: float = 0.0
var _light_lunge_dir: Vector3 = Vector3.ZERO
var _light_lunge_speed: float = 0.0


func _ready() -> void:
	add_to_group("shadow_clones")
	collision_layer = 0
	collision_mask = 1
	var col_shape: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	col_shape.shape = cap
	col_shape.position.y = 0.9
	add_child(col_shape)


func _exit_tree() -> void:
	_notify_cast_lifecycle_ended()


func _notify_cast_lifecycle_ended() -> void:
	if _cast_expiry_notified or source_cast_id <= 0:
		return
	_cast_expiry_notified = true
	if is_instance_valid(_owner_combat) and _owner_combat.has_method("notify_cast_ended"):
		_owner_combat.notify_cast_ended(source_cast_id)
	elif get_tree() != null:
		get_tree().call_group("enemies", "clear_element_mark_by_source", source_cast_id)


func is_clone_active() -> bool:
	return lifecycle_state == &"executing" or lifecycle_state == &"lingering"


func get_remaining_linger_time() -> float:
	if lifecycle_state == &"lingering":
		return maxf(0.0, _linger_remaining)
	return 0.0


## 供被接管的 ActiveSwordSkill 通过 combat.notify_hit_landed 回调
func notify_hit_landed(target: Node, damage: float, element_type: StringName = &"none",
		is_skill: bool = false, skill_id: StringName = &"", hit_source_cast_id: int = 0) -> void:
	var resolved_elem: StringName = element_type if element_type != &"" else source_element
	var resolved_skill: StringName = skill_id if skill_id != &"" else source_skill_id
	var resolved_cast_id: int = hit_source_cast_id if hit_source_cast_id > 0 else source_cast_id
	clone_hit_landed.emit(self, target, damage, resolved_elem, resolved_skill)
	if is_instance_valid(_owner_combat) and _owner_combat.has_method("notify_hit_landed"):
		_owner_combat.notify_hit_landed(target, damage, resolved_elem, is_skill, resolved_skill, resolved_cast_id)


func finish(_fadeout_time: float = -1.0) -> void:
	pass


func record_executed_skill(_skill: Node, _cast_position: Vector3, _cast_direction: Vector3) -> void:
	pass


static func get_element_ghost_palette(element_type: StringName) -> Dictionary:
	# 彻底去紫：强化闪避分身主体统一为深玄墨内芯 + 冷白/玄玉菲涅尔边缘光，保留纯色相查询兼容
	match element_type:
		&"fire":
			return {
				"body": Color(0.018, 0.022, 0.032),
				"rim": Color(0.92, 0.97, 1.0),
				"intensity": 1.95,
			}
		&"lightning":
			return {
				"body": Color(0.016, 0.024, 0.038),
				"rim": Color(0.88, 0.96, 1.0),
				"intensity": 1.95,
			}
		&"ice":
			return {
				"body": Color(0.016, 0.024, 0.036),
				"rim": Color(0.88, 0.96, 1.0),
				"intensity": 1.95,
			}
		&"ink":
			return {
				"body": Color(0.016, 0.020, 0.028),
				"rim": Color(0.93, 0.95, 0.97),
				"intensity": 1.95,
			}
		&"wind":
			return {
				"body": Color(0.016, 0.024, 0.032),
				"rim": Color(0.90, 0.97, 1.0),
				"intensity": 1.95,
			}
		_:
			return {
				"body": Color(0.016, 0.020, 0.030),
				"rim": Color(0.90, 0.97, 1.0),
				"intensity": 1.95,
			}


func _build_clone_rig(spawn_position: Vector3, visual_yaw: float, weapon_data: WeaponData,
		source_weapon: Node3D, idle_clip: Animation, action_name: String, action_clip: Animation,
		start_elapsed: float) -> void:
	current_weapon = weapon_data
	source_weapon_id = weapon_data.weapon_id if weapon_data != null else &""
	global_position = spawn_position
	velocity = Vector3.ZERO

	visual = Node3D.new()
	visual.name = "Visual"
	visual.rotation.y = visual_yaw
	add_child(visual)

	var socket: Node3D = Node3D.new()
	socket.name = "ModelSocket"
	visual.add_child(socket)

	var model_inst: Node = HERO_MODEL_SCENE.instantiate()
	if model_inst is Node3D:
		_model_root = model_inst as Node3D
		socket.add_child(_model_root)
	else:
		if model_inst != null:
			model_inst.queue_free()
		return

	var skels: Array[Node] = _model_root.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty() and skels[0] is Skeleton3D:
		_skeleton = skels[0] as Skeleton3D

	if _skeleton != null and _skeleton.find_bone("R_Hand") >= 0:
		_weapon_socket = BoneAttachment3D.new()
		_weapon_socket.name = "RightHandWeaponSocket"
		_weapon_socket.bone_name = "R_Hand"
		_skeleton.add_child(_weapon_socket)

		_clone_weapon = Node3D.new()
		_clone_weapon.name = "CloneWeapon"
		_clone_weapon.set_script(WEAPON_SCRIPT)
		_weapon_socket.add_child(_clone_weapon)
		if weapon_data != null and _clone_weapon.has_method("apply_weapon_data"):
			_clone_weapon.apply_weapon_data(weapon_data)
			_clone_weapon.position = weapon_data.hand_offset_position
			_clone_weapon.basis = weapon_data.get_hand_basis()
		if is_instance_valid(source_weapon):
			_clone_weapon.position = source_weapon.position
			_clone_weapon.basis = source_weapon.basis
			_clone_weapon.hit_radius = float(source_weapon.hit_radius)
			_clone_weapon.blade_length = float(source_weapon.blade_length)
			_clone_weapon.hit_center_y = float(source_weapon.hit_center_y)
			_clone_weapon.damage = float(source_weapon.damage)

	_apply_ghost_materials(visual)
	_attach_clone_vapor_particles(visual)
	_build_clone_animation_tree(idle_clip, action_name, action_clip, start_elapsed)
	reset_physics_interpolation()


func _apply_ghost_materials(root_node: Node) -> void:
	_ghost_materials.clear()
	if DisplayServer.get_name() == "headless" or not is_instance_valid(root_node):
		return
	var palette: Dictionary = get_element_ghost_palette(source_element)
	var body_col: Color = palette.get("body", Color(0.016, 0.020, 0.030)) as Color
	var rim_col: Color = palette.get("rim", Color(0.90, 0.97, 1.0)) as Color
	var energy: float = float(palette.get("intensity", 1.95))

	# 升级分身外观材质：半透明深玄墨内芯 + 高亮冷白/玄玉菲涅尔边缘光 + 自下而上水墨噪波溶解
	var shared_mat: ShaderMaterial = ShaderMaterial.new()
	shared_mat.shader = GHOST_SHADER
	shared_mat.set_shader_parameter("ink_core_color", body_col)
	shared_mat.set_shader_parameter("ink_mid_color", Color(0.050, 0.062, 0.084))
	shared_mat.set_shader_parameter("dry_brush_color", Color(0.84, 0.92, 0.98))
	shared_mat.set_shader_parameter("rim_color", rim_col)
	shared_mat.set_shader_parameter("rim_strength", energy)
	shared_mat.set_shader_parameter("rim_power", 2.55)
	shared_mat.set_shader_parameter("rim_hdr", 1.95)
	shared_mat.set_shader_parameter("core_opacity", 0.56)
	shared_mat.set_shader_parameter("dissolve_bottom_up", 1.0)
	shared_mat.set_shader_parameter("drift_dir", Vector3(0.0, 0.35, 0.0))
	shared_mat.set_shader_parameter("seed_offset", randf_range(0.0, 48.0))
	shared_mat.set_shader_parameter("opacity_scale", 0.94)
	shared_mat.set_shader_parameter("progress", 0.02)
	_ghost_materials.append(shared_mat)

	var meshes: Array[Node] = root_node.find_children("*", "MeshInstance3D", true, false)
	for n: Node in meshes:
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null:
			continue
		mi.material_override = shared_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _attach_clone_vapor_particles(root_node: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(root_node):
		return
	# 持续微微蒸腾的极细暗墨微粒（blend_mix）
	var ink_vapor: CPUParticles3D = CPUParticles3D.new()
	ink_vapor.name = "CloneInkVapor"
	ink_vapor.amount = 10
	ink_vapor.lifetime = 0.56
	ink_vapor.one_shot = false
	ink_vapor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var iq: QuadMesh = QuadMesh.new()
	iq.size = Vector2(0.11, 0.11)
	var imat: StandardMaterial3D = StandardMaterial3D.new()
	imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	imat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	imat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	imat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	imat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	imat.vertex_color_use_as_albedo = true
	imat.albedo_texture = VFXFactoryScript.get_soft_smoke_texture()
	imat.albedo_color = Color(0.04, 0.05, 0.07, 0.48)
	iq.material = imat
	ink_vapor.mesh = iq
	ink_vapor.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ink_vapor.emission_box_extents = Vector3(0.24, 0.62, 0.24)
	ink_vapor.direction = Vector3.UP
	ink_vapor.spread = 22.0
	ink_vapor.gravity = Vector3(0.0, 0.45, 0.0)
	ink_vapor.initial_velocity_min = 0.35
	ink_vapor.initial_velocity_max = 0.85
	ink_vapor.scale_amount_min = 0.65
	ink_vapor.scale_amount_max = 1.15
	var iramp: Gradient = Gradient.new()
	iramp.offsets = PackedFloat32Array([0.0, 0.28, 1.0])
	iramp.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, 0.78), Color(1.0, 1.0, 1.0, 0.0)])
	ink_vapor.color_ramp = iramp
	ink_vapor.position = Vector3(0.0, 0.86, 0.0)
	root_node.add_child(ink_vapor)
	ink_vapor.emitting = true
	_vapor_ink_particles = ink_vapor

	# 极细冷银玉光微粒（轻微上升，增强玄玉分身灵动感）
	var silver_vapor: GPUParticles3D = GPUParticles3D.new()
	silver_vapor.name = "CloneSilverVapor"
	silver_vapor.amount = 8
	silver_vapor.lifetime = 0.50
	silver_vapor.one_shot = false
	silver_vapor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sproc: ParticleProcessMaterial = ParticleProcessMaterial.new()
	sproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sproc.emission_box_extents = Vector3(0.26, 0.65, 0.26)
	sproc.direction = Vector3.UP
	sproc.spread = 18.0
	sproc.initial_velocity_min = 0.45
	sproc.initial_velocity_max = 1.05
	sproc.gravity = Vector3(0.0, 0.35, 0.0)
	sproc.color = Color(0.92, 0.97, 1.0, 0.72)
	silver_vapor.process_material = sproc
	var smesh: BoxMesh = BoxMesh.new()
	smesh.size = Vector3(0.008, 0.042, 0.008)
	var smat: StandardMaterial3D = StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.albedo_color = Color(0.94, 0.98, 1.0, 0.72)
	smat.emission_enabled = true
	smat.emission = Color(0.84, 0.94, 1.0)
	smat.emission_energy_multiplier = 1.85
	smesh.material = smat
	silver_vapor.draw_pass_1 = smesh
	silver_vapor.position = Vector3(0.0, 0.88, 0.0)
	root_node.add_child(silver_vapor)
	silver_vapor.emitting = true
	_vapor_silver_particles = silver_vapor


func _build_clone_animation_tree(idle_clip: Animation, action_name: String, action_clip: Animation,
		start_elapsed: float) -> void:
	_anim_action_name = action_name
	_clone_anim_player = _model_root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if _clone_anim_player == null:
		_clone_anim_player = AnimationPlayer.new()
		_clone_anim_player.name = "AnimationPlayer"
		_model_root.add_child(_clone_anim_player)
		_clone_anim_player.root_node = NodePath("..")

	for lib_name: StringName in _clone_anim_player.get_animation_library_list():
		_clone_anim_player.remove_animation_library(lib_name)

	var lib: AnimationLibrary = AnimationLibrary.new()
	if idle_clip != null:
		var idle_dup: Animation = idle_clip.duplicate(true) as Animation
		idle_dup.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation("idle", idle_dup)
	else:
		var fallback_idle: Animation = Animation.new()
		fallback_idle.length = 0.5
		lib.add_animation("idle", fallback_idle)

	var clip_to_use: Animation = null
	if action_clip != null:
		clip_to_use = action_clip.duplicate(true) as Animation
		clip_to_use.loop_mode = Animation.LOOP_NONE
		_anim_clip_length = maxf(clip_to_use.length, 0.05)
	else:
		clip_to_use = Animation.new()
		clip_to_use.length = 0.5
		_anim_clip_length = 0.5
	lib.add_animation(action_name, clip_to_use)
	_clone_anim_player.add_animation_library("", lib)

	var graph: AnimationNodeBlendTree = AnimationNodeBlendTree.new()
	var idle_node: AnimationNodeAnimation = AnimationNodeAnimation.new()
	idle_node.animation = "idle"
	var idle_var_anim: AnimationNodeAnimation = AnimationNodeAnimation.new()
	idle_var_anim.animation = "idle"
	var idle_var_shot: AnimationNodeOneShot = AnimationNodeOneShot.new()
	var act_anim: AnimationNodeAnimation = AnimationNodeAnimation.new()
	act_anim.animation = action_name
	var act_seek: AnimationNodeTimeSeek = AnimationNodeTimeSeek.new()
	var act_shot: AnimationNodeOneShot = AnimationNodeOneShot.new()
	act_shot.sync = false
	act_shot.fadein_time = 0.0
	act_shot.fadeout_time = 0.04

	graph.add_node("idle", idle_node)
	graph.add_node("idle_var_clip", idle_var_anim)
	graph.add_node("idle_variation", idle_var_shot)
	graph.add_node(action_name + "_clip", act_anim)
	graph.add_node(action_name + "_seek", act_seek)
	graph.add_node(action_name, act_shot)

	graph.connect_node("idle_variation", 0, "idle")
	graph.connect_node("idle_variation", 1, "idle_var_clip")
	graph.connect_node(action_name + "_seek", 0, action_name + "_clip")
	graph.connect_node(action_name, 0, "idle_variation")
	graph.connect_node(action_name, 1, action_name + "_seek")
	graph.connect_node("output", 0, action_name)

	_clone_tree = AnimationTree.new()
	_clone_tree.name = "CloneAnimTree"
	_clone_tree.tree_root = graph
	_clone_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_model_root.add_child(_clone_tree)
	_clone_tree.anim_player = _clone_tree.get_path_to(_clone_anim_player)
	_clone_tree.root_node = _clone_tree.get_path_to(_clone_anim_player.get_node(_clone_anim_player.root_node))
	_clone_tree.active = true

	var clamped_t: float = clampf(start_elapsed, 0.0, _anim_clip_length)
	_clone_tree.set("parameters/%s/request" % action_name, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_clone_tree.set("parameters/%s_seek/seek_request" % action_name, clamped_t)
	_clone_tree.advance(0.0)


func _copy_weapon_attack_state(source_weapon: Node3D) -> void:
	if not is_instance_valid(_clone_weapon) or not is_instance_valid(source_weapon):
		return
	if not bool(source_weapon.attacking):
		return
	_clone_weapon.damage_scale = float(source_weapon.damage_scale)
	_clone_weapon.hit_stagger = float(source_weapon.hit_stagger)
	_clone_weapon.hit_knockback = float(source_weapon.hit_knockback)
	_clone_weapon.hit_hitstop = float(source_weapon.hit_hitstop)
	_clone_weapon.hit_tint = source_weapon.hit_tint
	_clone_weapon.target_hit_interval = float(source_weapon.target_hit_interval)
	_clone_weapon.attack_owner = self
	_clone_weapon.combo_index = int(source_weapon.combo_index)
	_clone_weapon.hit_window = source_weapon.hit_window
	_clone_weapon.elapsed = float(source_weapon.elapsed)
	_clone_weapon.hit_clock = float(source_weapon.hit_clock)
	_clone_weapon.attacking = true
	_clone_weapon.active = bool(source_weapon.active)
	_clone_weapon.attack_id = int(source_weapon.attack_id)
	_clone_weapon.hit_targets = (source_weapon.hit_targets as Dictionary).duplicate(true)
	_clone_weapon.previous_transform = _clone_weapon.global_transform
	if bool(source_weapon.arc_enabled) and is_instance_valid(visual):
		_clone_weapon.configure_arc_hitbox(
			visual,
			float(source_weapon.arc_angle_deg),
			float(source_weapon.arc_radius),
			float(source_weapon.arc_height_offset),
			float(source_weapon.arc_half_height)
		)


## 模式 A：无缝接管一个正在执行中的主动技能节点（包含其完整内部阶段状态、判定框与特效）
func takeover_active_skill(owner_combat: Node, p_clone_id: int, skill_node: Node,
		spawn_position: Vector3, visual_yaw: float, weapon_data: WeaponData,
		source_weapon: Node3D, idle_clip: Animation, skill_clip: Animation) -> void:
	_owner_combat = owner_combat
	clone_id = p_clone_id
	_light_attack_mode = false
	_static_idle_mode = false
	_cast_expiry_notified = false
	_taken_skill = skill_node
	source_cast_id = int(skill_node.get("active_source_cast_id")) if "active_source_cast_id" in skill_node else 0
	source_element = skill_node.element_type if "element_type" in skill_node else &"none"
	source_skill_id = skill_node.get_skill_id() if skill_node.has_method("get_skill_id") else StringName(skill_node.name)

	var act_name: String = String(skill_node.action) if "action" in skill_node else String(source_skill_id)
	if act_name.is_empty():
		act_name = "clone_skill"
	var start_t: float = float(skill_node.elapsed) if "elapsed" in skill_node else 0.0

	_build_clone_rig(spawn_position, visual_yaw, weapon_data, source_weapon, idle_clip, act_name, skill_clip, start_t)
	_copy_weapon_attack_state(source_weapon)

	skill_node.set_meta("_transferring_to_clone", true)
	if skill_node.get_parent() != null:
		skill_node.get_parent().remove_child(skill_node)
	add_child(skill_node)
	skill_node.remove_meta("_transferring_to_clone")

	if skill_node.has_method("rebind_host_for_clone"):
		skill_node.rebind_host_for_clone(self, _clone_weapon, _clone_tree)
	else:
		skill_node.combat = self
		skill_node.body = self
		skill_node.tree = _clone_tree
		if skill_node.has_method("rebind_weapon"):
			skill_node.rebind_weapon(_clone_weapon)

	lifecycle_state = &"executing"
	_exec_elapsed = 0.0


## 模式 B：无缝接管玩家正在执行中的普攻连段剩余挥砍阶段
func takeover_light_attack(owner_combat: Node, p_clone_id: int, spawn_position: Vector3,
		visual_yaw: float, weapon_data: WeaponData, source_weapon: Node3D,
		idle_clip: Animation, combo_clip: Animation, current_elapsed: float,
		swing_end: float, lunge_dir: Vector3, lunge_speed: float) -> void:
	_owner_combat = owner_combat
	clone_id = p_clone_id
	_light_attack_mode = true
	_static_idle_mode = false
	_cast_expiry_notified = false
	_taken_skill = null
	source_cast_id = 0
	source_element = &"none"
	source_skill_id = &"light_attack"
	_light_attack_end = maxf(swing_end, current_elapsed + 0.05)
	_light_lunge_dir = lunge_dir
	_light_lunge_speed = lunge_speed

	_build_clone_rig(spawn_position, visual_yaw, weapon_data, source_weapon, idle_clip, "clone_light_attack", combo_clip, current_elapsed)
	_copy_weapon_attack_state(source_weapon)
	if is_instance_valid(_clone_weapon) and _clone_weapon.has_signal("hit_dealt"):
		_clone_weapon.hit_dealt.connect(_on_light_attack_hit_dealt)

	lifecycle_state = &"executing"
	_exec_elapsed = 0.0


## 模式 C：非攻击状态（站立/跑动）触发右键强化闪避 —— 原地生成静态半透明持武待机分身（无伤害），停留 0.8s 后渐隐
func spawn_static_idle_clone(owner_combat: Node, p_clone_id: int, spawn_position: Vector3,
		visual_yaw: float, weapon_data: WeaponData, source_weapon: Node3D,
		idle_clip: Animation) -> void:
	_owner_combat = owner_combat
	clone_id = p_clone_id
	_light_attack_mode = false
	_static_idle_mode = true
	_cast_expiry_notified = false
	_taken_skill = null
	source_cast_id = 0
	source_element = &"none"
	source_skill_id = &"static_idle"

	_build_clone_rig(spawn_position, visual_yaw, weapon_data, source_weapon, idle_clip, "static_idle", idle_clip, 0.0)
	if is_instance_valid(_clone_weapon) and bool(_clone_weapon.attacking):
		_clone_weapon.finish()
	if is_instance_valid(_clone_tree):
		_clone_tree.active = false
	if is_instance_valid(_clone_anim_player) and _clone_anim_player.has_animation("idle"):
		_clone_anim_player.play("idle")
		_clone_anim_player.seek(0.0, true)
		_clone_anim_player.pause()

	lifecycle_state = &"lingering"
	_linger_remaining = LINGER_DURATION
	velocity = Vector3.ZERO
	clone_linger_started.emit(self)


func _on_light_attack_hit_dealt(target: Node3D, _pos: Vector3, dealt_damage: float) -> void:
	notify_hit_landed(target, dealt_damage, source_element, false, source_skill_id)


func _physics_process(delta: float) -> void:
	match lifecycle_state:
		&"executing":
			_step_executing(delta)
		&"lingering":
			_step_lingering(delta)
		&"fading":
			_step_fading(delta)
		&"awaiting_world_fx":
			_step_awaiting_world_fx()


func _has_pending_skill_world_effects() -> bool:
	return is_instance_valid(_taken_skill) and _taken_skill.has_method("has_pending_world_effects") and bool(_taken_skill.has_pending_world_effects())


func _step_awaiting_world_fx() -> void:
	if not _has_pending_skill_world_effects():
		queue_free()


func _step_executing(delta: float) -> void:
	_exec_elapsed += delta
	if _light_attack_mode:
		if not is_instance_valid(_clone_weapon) or not bool(_clone_weapon.attacking):
			_enter_lingering()
			return
		var rem: float = _light_attack_end - float(_clone_weapon.elapsed)
		var step_dt: float = minf(maxf(rem, 0.0), delta)
		if step_dt > 0.0:
			if is_instance_valid(_clone_tree):
				_clone_tree.advance(step_dt)
			_clone_weapon.sample(step_dt)
			if _light_lunge_speed > 0.01:
				velocity.x = _light_lunge_dir.x * _light_lunge_speed
				velocity.z = _light_lunge_dir.z * _light_lunge_speed
				_light_lunge_speed = move_toward(_light_lunge_speed, 0.0, 12.0 * step_dt)
			else:
				velocity.x = 0.0
				velocity.z = 0.0
			velocity.y = -6.0 if is_on_floor() else velocity.y - 9.8 * step_dt
			move_and_slide()
		if float(_clone_weapon.elapsed) >= _light_attack_end or _exec_elapsed >= MAX_EXECUTION_TIME:
			_clone_weapon.finish()
			_enter_lingering()
		return

	if not is_instance_valid(_taken_skill) or not bool(_taken_skill.active):
		_enter_lingering()
		return

	if _taken_skill.has_method("step"):
		_taken_skill.step(delta)

	if not is_instance_valid(_taken_skill) or not bool(_taken_skill.active) or _exec_elapsed >= MAX_EXECUTION_TIME:
		if is_instance_valid(_taken_skill) and bool(_taken_skill.active) and _taken_skill.has_method("cancel"):
			_taken_skill.cancel(false, 0.0)
		_enter_lingering()


func _enter_lingering() -> void:
	if lifecycle_state != &"executing":
		return
	lifecycle_state = &"lingering"
	_linger_remaining = LINGER_DURATION
	velocity = Vector3.ZERO
	if is_instance_valid(_clone_weapon) and bool(_clone_weapon.attacking):
		_clone_weapon.finish()

	# 定格在收招最后一帧：停用 AnimationTree，使用 AnimationPlayer 锁定在招式尾帧姿态
	if is_instance_valid(_clone_tree):
		_clone_tree.active = false
	if is_instance_valid(_clone_anim_player) and not _anim_action_name.is_empty() and _clone_anim_player.has_animation(_anim_action_name):
		var freeze_time: float = _anim_clip_length
		if _light_attack_mode:
			freeze_time = clampf(_light_attack_end, 0.0, _anim_clip_length)
		_clone_anim_player.play(_anim_action_name)
		_clone_anim_player.seek(freeze_time, true)
		_clone_anim_player.pause()

	clone_linger_started.emit(self)


func _step_lingering(delta: float) -> void:
	_linger_remaining = maxf(0.0, _linger_remaining - delta)
	# 余韵停顿期间保持冷白玄玉菲涅尔边缘光呼吸感（不提前溶解）
	var rim_pulse: float = 1.82 + 0.28 * sin(_linger_remaining * 12.0)
	for mat: ShaderMaterial in _ghost_materials:
		if is_instance_valid(mat):
			mat.set_shader_parameter("progress", 0.02)
			mat.set_shader_parameter("rim_strength", rim_pulse)
	if _linger_remaining <= 0.0:
		# 分身打完招式并度过 0.8s 残影余韵后，立即通知清除该次释放挂在敌人头顶的元素印记
		_notify_cast_lifecycle_ended()
		if is_instance_valid(_vapor_ink_particles):
			_vapor_ink_particles.emitting = false
		if is_instance_valid(_vapor_silver_particles):
			_vapor_silver_particles.emitting = false
		lifecycle_state = &"fading"
		_fade_elapsed = 0.0


func _step_fading(delta: float) -> void:
	_fade_elapsed += delta
	var u: float = clampf(_fade_elapsed / maxf(FADE_DURATION, 0.01), 0.0, 1.0)
	# 水墨自下而上噪波溶解
	var prog: float = lerpf(0.02, 1.0, u)
	for mat: ShaderMaterial in _ghost_materials:
		if is_instance_valid(mat):
			mat.set_shader_parameter("progress", prog)
	if u >= 1.0:
		if is_instance_valid(visual):
			visual.visible = false
		if _has_pending_skill_world_effects():
			# 分身视觉与活跃周期已结束，但保留隐藏宿主直到脱手剑印/延时爆炸全部结算完毕
			lifecycle_state = &"awaiting_world_fx"
			clone_expired.emit(self)
		else:
			lifecycle_state = &"expired"
			clone_expired.emit(self)
			queue_free()
