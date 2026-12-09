extends CharacterBody3D

signal attack_resolved(landed: bool, dodged: bool)
signal health_changed
signal defeated

enum State { IDLE, CHASE, ATTACK, HURT, DEAD }

const IDLE := &"Idle"
const RUN := &"Running_A"
const ATTACK := &"1H_Melee_Attack_Chop"
const HURT := &"Hit_A"
const DEATH := &"Death_A"
const WINDUP := 0.56
const ATTACK_END := 1.28
const REACH := 2.05

@export var max_health := 220.0
@export var awareness := 10.0
@export var speed := 2.35
var health: float
var target: CharacterBody3D
var state := State.IDLE
var timer := 0.0
var cooldown := 0.0
var strike_pending := false
var engaged := false
var finished_round := false
var flash_timer := 0.0
var flash_duration := 0.14
var hitstop_timer := 0.0
var hit_shake_timer := 0.0
var hit_shake_phase := 0.0
var knockback_velocity := Vector3.ZERO
var rig_base_pos := Vector3.ZERO
var flash_material := ShaderMaterial.new()
var meshes: Array[Node] = []

@onready var rig: Node3D = $Rig
@onready var clips: AnimationPlayer = rig.find_child("AnimationPlayer", true, false)
@onready var tell: MeshInstance3D = $Windup

func _ready() -> void:
	health = max_health
	rig_base_pos = rig.position
	flash_material.shader = preload("res://assets/vfx/common/hit_flash.gdshader")
	flash_material.set_shader_parameter("flash_color", Color(1.0, 0.85, 0.65))
	flash_material.set_shader_parameter("strength", 0.0)
	var skeleton := rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var grip := BoneAttachment3D.new()
	grip.bone_name = "handslot.r"
	skeleton.add_child(grip)
	grip.add_child(preload("res://assets/enemies/skeleton/Skeleton_Blade.gltf").instantiate())
	meshes = rig.find_children("*", "MeshInstance3D", true, false)
	for name in [IDLE, RUN]:
		var animation := clips.get_animation(name)
		animation.loop_mode = Animation.LOOP_LINEAR
	play(IDLE)

func play(clip: StringName, rate := 1.0) -> void:
	if clips.current_animation == clip:
		clips.stop(true)
	clips.play(clip, 0.10, rate)

func _physics_process(delta: float) -> void:
	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)
		flash_material.set_shader_parameter("strength", clampf(flash_timer / maxf(flash_duration, 0.01), 0.0, 1.0))
		if flash_timer <= 0.0:
			for mesh in meshes:
				mesh.material_overlay = null
	if hit_shake_timer > 0.0:
		hit_shake_timer = maxf(0.0, hit_shake_timer - delta)
		hit_shake_phase += delta * 185.0
		var amp := 0.068 * clampf(hit_shake_timer / 0.14, 0.0, 1.0)
		rig.position = rig_base_pos + Vector3(sin(hit_shake_phase) * amp, 0.0, cos(hit_shake_phase * 1.27) * amp)
	else:
		rig.position = rig_base_pos
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(0.0, hitstop_timer - delta)
		clips.speed_scale = 0.0
		if hitstop_timer <= 0.0:
			clips.speed_scale = 1.0
		return
	if state == State.DEAD:
		return
	velocity.x = knockback_velocity.x
	velocity.z = knockback_velocity.z
	knockback_velocity = knockback_velocity.move_toward(Vector3.ZERO, delta * 14.0)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
	cooldown = maxf(0.0, cooldown - delta)
	timer = maxf(0.0, timer - delta)
	if state == State.ATTACK:
		if strike_pending and timer <= ATTACK_END - WINDUP:
			strike_pending = false
			tell.hide()
			resolve_attack()
		if timer <= 0.0:
			state = State.IDLE
			play(IDLE)
	elif state == State.HURT and timer <= 0.0:
		state = State.IDLE
		play(IDLE)
	elif (state == State.IDLE or state == State.CHASE) and is_instance_valid(target) and not finished_round:
		track_target(delta)
	move_and_slide()

func target_offset() -> Vector3:
	var offset := target.global_position - global_position
	offset.y = 0
	return offset

func can_see_target() -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.9, target.global_position + Vector3.UP * 0.9, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func track_target(delta: float) -> void:
	var offset := target_offset()
	var distance := offset.length()
	var visible := distance <= (awareness + 4.0 if engaged else awareness) and can_see_target()
	engaged = visible
	if not visible:
		if state != State.IDLE:
			state = State.IDLE
			play(IDLE)
		return
	if distance > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(offset.x, offset.z), minf(delta * 15.0, 1.0))
	var in_front := offset.normalized().dot(global_basis.z) > 0.8
	if distance < 1.56 and in_front and cooldown <= 0.0:
		state = State.ATTACK
		timer = ATTACK_END
		cooldown = 1.55
		strike_pending = true
		tell.show()
		play(ATTACK, clips.get_animation(ATTACK).length / ATTACK_END)
	elif distance > 1.24:
		if state != State.CHASE:
			state = State.CHASE
			play(RUN)
		velocity = offset.normalized() * speed + Vector3.UP * velocity.y
	elif state == State.CHASE:
		state = State.IDLE
		play(IDLE)

func resolve_attack() -> void:
	if not is_instance_valid(target) or finished_round:
		return
	var offset := target_offset()
	var threatened := offset.length() <= REACH and offset.normalized().dot(global_basis.z) >= 0.48
	threatened = threatened and can_see_target()
	var dodged: bool = target.dodging
	attack_resolved.emit(threatened and not dodged, dodged)

func receive_hit(amount: float) -> void:
	if state == State.DEAD or finished_round:
		return
	health = maxf(0.0, health - amount)
	flash_duration = 0.12
	flash_timer = flash_duration
	flash_material.set_shader_parameter("flash_color", Color(1.0, 0.82, 0.56))
	flash_material.set_shader_parameter("strength", 1.0)
	for mesh in meshes:
		mesh.material_overlay = flash_material
	tell.hide()
	strike_pending = false
	if health == 0.0:
		state = State.DEAD
		collision_layer = 0
		velocity = Vector3.ZERO
		play(DEATH)
		defeated.emit()
	else:
		state = State.HURT
		timer = 0.31
		play(HURT)
	health_changed.emit()

func apply_stagger(duration: float) -> void:
	if state == State.HURT:
		timer = maxf(timer, duration)

func apply_hit_reaction(impulse_dir: Vector3, knockback: float, hitstop_sec: float, tint: Color) -> void:
	if state == State.DEAD or finished_round:
		return
	hitstop_timer = maxf(hitstop_timer, hitstop_sec)
	hit_shake_timer = maxf(hit_shake_timer, hitstop_sec + 0.09)
	var flat := Vector3(impulse_dir.x, 0.0, impulse_dir.z)
	if not flat.is_zero_approx() and knockback > 0.0:
		knockback_velocity = flat.normalized() * knockback
	flash_duration = maxf(hitstop_sec + 0.09, 0.14)
	flash_timer = maxf(flash_timer, flash_duration)
	flash_material.set_shader_parameter("flash_color", tint.lerp(Color.WHITE, 0.35))
	flash_material.set_shader_parameter("strength", 1.15)
	for mesh in meshes:
		mesh.material_overlay = flash_material

func end_round() -> void:
	finished_round = true
	if state == State.DEAD:
		return
	tell.hide()
	strike_pending = false
	state = State.IDLE
	play(IDLE)




