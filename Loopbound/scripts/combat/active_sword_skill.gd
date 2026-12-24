extends Node

const CancelProfile = preload("res://scripts/combat/action_cancel_profile.gd")

signal started(cast_id: int, physics_frame: int, origin: Vector3, direction: Vector3)
signal hit(cast_id: int, physics_frame: int, elapsed: float, target: Node3D, position: Vector3)
signal ended(cast_id: int, physics_frame: int, elapsed: float)

@export var cancel_profile: Resource
## 预留秘境技能附魔的元素属性（默认 &"none"，不影响现有特效）
@export var element_type: StringName = &"none"
## 技能期间短暂闪避无敌帧窗口（秒，x < y 时生效）
@export var invulnerable_window: Vector2 = Vector2.ZERO

var active := false
var is_ultimate := false
## 设为 true 时由技能自身驱动角色位移/空中悬停，player_controller 不叠加常规重力与走路位移
var controls_motion := false
var freeze_locomotion_anim := false
var cooldown_remaining := 0.0
var elapsed := 0.0
var cast_id := 0
static var _global_source_cast_seq: int = 0
var active_source_cast_id: int = 0
var direction := Vector3.ZERO
var hit_pending := false
var hit_confirmed := false
var default_fadeout_time := 0.16
var one_shot_node: AnimationNodeOneShot
var body: CharacterBody3D
var combat: Node
var weapon: Node3D
var tree: AnimationTree
var effects: Node3D
var action: String
var request_path: String

func set_element_type(new_element: StringName) -> void:
	element_type = new_element if new_element != &"" else &"none"
	if is_instance_valid(effects) and "element_type" in effects:
		effects.set("element_type", element_type)

func get_skill_id() -> StringName:
	return StringName(action) if not action.is_empty() else StringName(name)

func report_skill_hit(target: Node, damage: float, override_source_cast_id: int = 0) -> void:
	if element_type != &"none":
		CombatSFX.play_hit_feedback(self, true, element_type, -4.0)
	if combat != null and combat.has_method("notify_hit_landed"):
		var src_id: int = override_source_cast_id if override_source_cast_id > 0 else active_source_cast_id
		combat.notify_hit_landed(target, damage, element_type, true, get_skill_id(), src_id)

func create_default_cancel_profile() -> Resource:
	return CancelProfile.new()

func get_cancel_profile() -> Resource:
	if cancel_profile == null:
		cancel_profile = create_default_cancel_profile()
	return cancel_profile

func can_cancel_into(intent_type: Variant, action_elapsed := -1.0, confirmed := false) -> bool:
	var profile := get_cancel_profile()
	var t := elapsed if action_elapsed < 0.0 else action_elapsed
	return profile.can_cancel_into(intent_type, t, confirmed or hit_confirmed)

func get_hitstop_remaining() -> float:
	return 0.0

func refresh_hit_confirm() -> void:
	if hit_pending and get_hitstop_remaining() <= 0.0:
		hit_confirmed = true

func is_in_hyper_armor() -> bool:
	return active and get_cancel_profile().has_hyper_armor(elapsed)

func is_invulnerable() -> bool:
	return active and invulnerable_window.y > invulnerable_window.x and elapsed >= invulnerable_window.x and elapsed <= invulnerable_window.y

func _on_skill_hit_signal(_id: int, _frame: int, _elapsed: float, _target: Node3D, _position: Vector3) -> void:
	if active:
		hit_pending = true
		refresh_hit_confirm()

func rebind_weapon(new_weapon: Node3D) -> void:
	if weapon == new_weapon:
		return
	if is_instance_valid(weapon) and weapon.target_hit.is_connected(on_hit):
		weapon.target_hit.disconnect(on_hit)
	weapon = new_weapon
	if is_instance_valid(weapon) and not weapon.target_hit.is_connected(on_hit):
		weapon.target_hit.connect(on_hit)
	if is_instance_valid(effects):
		effects.weapon = weapon


func rebind_host_for_clone(clone_actor: CharacterBody3D, clone_weapon: Node3D, clone_tree: AnimationTree) -> void:
	combat = clone_actor
	body = clone_actor
	tree = clone_tree
	rebind_weapon(clone_weapon)
	if is_instance_valid(effects):
		if effects.get_parent() != clone_actor:
			effects.set_meta("_transferring_to_clone", true)
			if effects.get_parent() != null:
				effects.get_parent().remove_child(effects)
			clone_actor.add_child(effects)
			effects.remove_meta("_transferring_to_clone")
		effects.weapon = clone_weapon
		if "element_type" in effects:
			effects.element_type = element_type

func install_skill(owner_combat: Node, clips: AnimationPlayer, clip: Animation, skill_action: String,
		base_node: String, blend: Vector2, effect_script: Script) -> void:
	combat = owner_combat
	body = combat.controller
	weapon = combat.weapon
	tree = combat.tree
	action = skill_action
	request_path = "parameters/%s/request" % action
	default_fadeout_time = blend.y
	if cancel_profile == null:
		cancel_profile = create_default_cancel_profile()
	var lib := clips.get_animation_library("")
	if not lib.has_animation(action):
		lib.add_animation(action, clip)
	var graph := tree.tree_root as AnimationNodeBlendTree
	var upstream := base_node
	if combat.has_method("get_blend_tree_tail"):
		var tail: String = combat.get_blend_tree_tail()
		if not tail.is_empty() and graph.has_node(tail):
			upstream = tail
	if not graph.has_node(action):
		var animation := AnimationNodeAnimation.new()
		animation.animation = action
		var shot := AnimationNodeOneShot.new()
		shot.sync = true
		shot.fadein_time = blend.x
		shot.fadeout_time = blend.y
		one_shot_node = shot
		graph.add_node(action + "_clip", animation)
		graph.add_node(action, shot)
		graph.disconnect_node("output", 0)
		graph.connect_node(action, 0, upstream)
		graph.connect_node(action, 1, action + "_clip")
		graph.connect_node("output", 0, action)
		if combat.has_method("set_blend_tree_tail"):
			combat.set_blend_tree_tail(action)
	else:
		one_shot_node = graph.get_node(action) as AnimationNodeOneShot
	if is_instance_valid(weapon) and not weapon.target_hit.is_connected(on_hit):
		weapon.target_hit.connect(on_hit)
	if not hit.is_connected(_on_skill_hit_signal):
		hit.connect(_on_skill_hit_signal)
	if effects == null:
		effects = effect_script.new()
		effects.weapon = weapon
		body.add_child(effects)

func begin_cast(facing: Vector3, cooldown: float, window: Vector2, multiplier: float,
		stagger := 0.0, knockback := 0.0, hitstop := 0.0, tint := Color(1.0, 0.92, 0.72)) -> bool:
	if active or cooldown_remaining > 0.0 or body.dodging or weapon.attacking or not body.is_on_floor():
		return false
	var flat := Vector3(facing.x, 0.0, facing.z)
	if flat.is_zero_approx():
		return false
	combat.finish()
	direction = flat.normalized()
	body.visual.rotation.y = atan2(-direction.x, -direction.z)
	elapsed = 0.0
	hit_pending = false
	hit_confirmed = false
	cast_id += 1
	_global_source_cast_seq += 1
	active_source_cast_id = _global_source_cast_seq
	active = true
	cooldown_remaining = cooldown
	if is_instance_valid(effects) and "element_type" in effects:
		effects.set("element_type", element_type)
	if one_shot_node != null:
		one_shot_node.fadeout_time = default_fadeout_time
	tree.set("parameters/idle_variation/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	tree.set(request_path, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	tree.advance(0.0)
	weapon.begin(0, window, 0.0, multiplier, body, stagger, knockback, hitstop, tint)
	if combat != null and combat.has_method("record_executed_skill"):
		combat.record_executed_skill(self, body.global_position, direction)
	started.emit(cast_id, Engine.get_physics_frames(), body.global_position, direction)
	return true

func tick_cooldown(delta: float) -> void:
	cooldown_remaining = maxf(0.0, cooldown_remaining - delta)

func advance_attack(delta: float) -> void:
	elapsed += delta
	tree.advance(delta)
	weapon.sample(delta)

func end_cast(fade := false, custom_fadeout := -1.0) -> void:
	weapon.finish()
	active = false
	hit_pending = false
	hit_confirmed = false
	if fade and custom_fadeout > 0.0 and body != null and body.animation_driver != null and body.animation_driver.has_method("apply_cancel_fadeout"):
		body.animation_driver.apply_cancel_fadeout(action, custom_fadeout)
	else:
		if one_shot_node != null:
			one_shot_node.fadeout_time = default_fadeout_time
		tree.set(request_path, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT if fade
			else AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	ended.emit(cast_id, Engine.get_physics_frames(), elapsed)
	# 本体技能自然收招或被取消时立刻通知清除该次释放绑定的敌人头顶印记；
	# 若该技能已移交右键分身（combat 为 ShadowCloneActor），则由分身延展至 0.8s 残影余韵结束后统一清除。
	var is_owned_by_clone: bool = combat != null and (combat.is_in_group("shadow_clones") or combat.has_method("is_clone_active"))
	var has_world_fx: bool = has_method("has_pending_world_effects") and bool(call("has_pending_world_effects"))
	if not is_owned_by_clone and not has_world_fx and not (has_meta("_transferring_to_clone") and bool(get_meta("_transferring_to_clone"))):
		if active_source_cast_id > 0 and combat != null and combat.has_method("notify_cast_ended"):
			combat.notify_cast_ended(active_source_cast_id)

func cancel(preserve_momentum := false, fadeout_time := 0.10) -> void:
	if not active:
		return
	if not preserve_momentum and body != null:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
	end_cast(true, fadeout_time)

func on_hit(target: Node3D, position: Vector3) -> void:
	if active:
		var previous_tip: Vector3 = weapon.previous_transform * Vector3.UP
		var sweep := (weapon.to_global(Vector3.UP) - previous_tip).normalized()
		effects.impact(position, direction, sweep)
		var dealt := float(weapon.last_hit_damage) if is_instance_valid(weapon) else 0.0
		report_skill_hit(target, dealt)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, target, position)
