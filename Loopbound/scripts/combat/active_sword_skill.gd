extends Node

signal started(cast_id: int, physics_frame: int, origin: Vector3, direction: Vector3)
signal hit(cast_id: int, physics_frame: int, elapsed: float, target: Node3D, position: Vector3)
signal ended(cast_id: int, physics_frame: int, elapsed: float)

var active := false
var cooldown_remaining := 0.0
var elapsed := 0.0
var cast_id := 0
var direction := Vector3.ZERO
var body: CharacterBody3D
var combat: Node
var weapon: Node3D
var tree: AnimationTree
var effects: Node3D
var action: String
var request_path: String

func install_skill(owner_combat: Node, clips: AnimationPlayer, clip: Animation, skill_action: String,
		base_node: String, blend: Vector2, effect_script: Script) -> void:
	combat = owner_combat
	body = combat.controller
	weapon = combat.weapon
	tree = combat.tree
	action = skill_action
	request_path = "parameters/%s/request" % action
	clips.get_animation_library("").add_animation(action, clip)
	var graph := tree.tree_root as AnimationNodeBlendTree
	var animation := AnimationNodeAnimation.new()
	animation.animation = action
	var shot := AnimationNodeOneShot.new()
	shot.sync = true
	shot.fadein_time = blend.x
	shot.fadeout_time = blend.y
	graph.add_node(action + "_clip", animation)
	graph.add_node(action, shot)
	graph.disconnect_node("output", 0)
	graph.connect_node(action, 0, base_node)
	graph.connect_node(action, 1, action + "_clip")
	graph.connect_node("output", 0, action)
	weapon.target_hit.connect(on_hit)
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
	cast_id += 1
	active = true
	cooldown_remaining = cooldown
	tree.set("parameters/idle_variation/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	tree.set(request_path, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	tree.advance(0.0)
	weapon.begin(0, window, 0.0, multiplier, body, stagger, knockback, hitstop, tint)
	started.emit(cast_id, Engine.get_physics_frames(), body.global_position, direction)
	return true

func tick_cooldown(delta: float) -> void:
	cooldown_remaining = maxf(0.0, cooldown_remaining - delta)

func advance_attack(delta: float) -> void:
	elapsed += delta
	tree.advance(delta)
	weapon.sample(delta)

func end_cast(fade := false) -> void:
	weapon.finish()
	active = false
	tree.set(request_path, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT if fade
		else AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	ended.emit(cast_id, Engine.get_physics_frames(), elapsed)

func on_hit(target: Node3D, position: Vector3) -> void:
	if active:
		var previous_tip: Vector3 = weapon.previous_transform * Vector3.UP
		var sweep := (weapon.to_global(Vector3.UP) - previous_tip).normalized()
		effects.impact(position, direction, sweep)
		hit.emit(cast_id, Engine.get_physics_frames(), elapsed, target, position)

