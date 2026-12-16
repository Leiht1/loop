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
# 1H_Melee_Attack_Chop 动作轨迹：0.00..0.64s 高举蓄力，0.70..0.77s 刀锋劈落至玩家胸腹受击点（z=+1.13..1.24m）
const WINDUP := 0.75
const ATTACK_END := 1.28
const REACH := 2.05
const RESONANCE_IMMUNITY_DURATION: float = 2.5
const HP_BAR_TEX_W: int = 128
const HP_BAR_TEX_H: int = 14

@export var max_health: float = 3000.0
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

## 元素印记与 2.5s 共鸣免疫冷却状态
var active_element_mark: StringName = &""
var mark_source_cast_id: int = 0
var resonance_immunity_timer: float = 0.0
var _mark_pulse_time: float = 0.0
var _hp_bar_sprite: Sprite3D = null
var _hp_bar_image: Image = null
var _hp_bar_texture: ImageTexture = null
var _hp_text_label: Label3D = null
var _element_mark_label: Label3D = null
var _mark_pop_tween: Tween = null

@onready var rig: Node3D = $Rig
@onready var clips: AnimationPlayer = rig.find_child("AnimationPlayer", true, false)
@onready var tell: MeshInstance3D = $Windup

func _ready() -> void:
	add_to_group("enemies")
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
	_build_overhead_status_ui()
	_refresh_overhead_hp_bar()
	_refresh_element_mark_visual()
	play(IDLE)

func _build_overhead_status_ui() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# 1. 头顶血量数字（y = 2.02，紧贴血条下方）
	_hp_text_label = Label3D.new()
	_hp_text_label.name = "OverheadHPText"
	_hp_text_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_text_label.shaded = false
	_hp_text_label.pixel_size = 0.0042
	_hp_text_label.font_size = 26
	_hp_text_label.outline_size = 7
	_hp_text_label.modulate = Color(0.96, 0.94, 0.86, 0.96)
	_hp_text_label.outline_modulate = Color(0.06, 0.08, 0.10, 0.92)
	_hp_text_label.position = Vector3(0.0, 2.02, 0.0)
	_hp_text_label.render_priority = 10
	add_child(_hp_text_label)

	# 2. 头顶 3D 血条（y = 2.18，高对比暖橙红血条，与上方元素印记错开高度）
	_hp_bar_image = Image.create(HP_BAR_TEX_W, HP_BAR_TEX_H, false, Image.FORMAT_RGBA8)
	_hp_bar_texture = ImageTexture.create_from_image(_hp_bar_image)
	_hp_bar_sprite = Sprite3D.new()
	_hp_bar_sprite.name = "OverheadHPBar"
	_hp_bar_sprite.texture = _hp_bar_texture
	_hp_bar_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_bar_sprite.shaded = false
	_hp_bar_sprite.pixel_size = 0.0085
	_hp_bar_sprite.position = Vector3(0.0, 2.18, 0.0)
	_hp_bar_sprite.render_priority = 11
	add_child(_hp_bar_sprite)

	# 3. 血条正上方 3D 头顶元素印记 / 共鸣免疫提示（y = 2.58，与血条保持充足垂直间距不遮挡）
	_element_mark_label = Label3D.new()
	_element_mark_label.name = "OverheadElementMark"
	_element_mark_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_element_mark_label.shaded = false
	_element_mark_label.pixel_size = 0.0054
	_element_mark_label.font_size = 74
	_element_mark_label.outline_size = 14
	_element_mark_label.position = Vector3(0.0, 2.58, 0.0)
	_element_mark_label.render_priority = 14
	_element_mark_label.visible = false
	add_child(_element_mark_label)

func _refresh_overhead_hp_bar() -> void:
	if state == State.DEAD:
		if is_instance_valid(_hp_bar_sprite):
			_hp_bar_sprite.visible = false
		if is_instance_valid(_hp_text_label):
			_hp_text_label.visible = false
		return
	var ratio: float = clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	if is_instance_valid(_hp_text_label):
		_hp_text_label.visible = true
		_hp_text_label.text = "%d / %d" % [int(ceil(health)), int(round(max_health))]
	if _hp_bar_image == null or _hp_bar_texture == null or not is_instance_valid(_hp_bar_sprite):
		return
	_hp_bar_sprite.visible = true
	var border_col: Color = Color(0.10, 0.12, 0.14, 0.94)
	var bg_col: Color = Color(0.12, 0.15, 0.18, 0.86)
	var fill_col: Color = Color(0.92, 0.34, 0.22, 1.0) if ratio > 0.3 else Color(1.0, 0.22, 0.18, 1.0)
	var fill_hi: Color = fill_col.lightened(0.24)
	var inner_w: int = HP_BAR_TEX_W - 4
	var filled_px: int = int(round(float(inner_w) * ratio))
	_hp_bar_image.fill(border_col)
	for y: int in range(2, HP_BAR_TEX_H - 2):
		for x: int in range(2, HP_BAR_TEX_W - 2):
			if (x - 2) < filled_px:
				_hp_bar_image.set_pixel(x, y, fill_hi if y <= 4 else fill_col)
			else:
				_hp_bar_image.set_pixel(x, y, bg_col)
	_hp_bar_texture.update(_hp_bar_image)

func _refresh_element_mark_visual(pop_in: bool = false) -> void:
	if not is_instance_valid(_element_mark_label):
		return
	if state == State.DEAD:
		_element_mark_label.visible = false
		return
	if resonance_immunity_timer > 0.0:
		_element_mark_label.visible = true
		_element_mark_label.font_size = 36
		_element_mark_label.outline_size = 8
		_element_mark_label.text = "共鸣免疫 %.1fs" % maxf(0.1, resonance_immunity_timer)
		_element_mark_label.modulate = Color(0.72, 0.76, 0.80, 0.84)
		_element_mark_label.outline_modulate = Color(0.10, 0.12, 0.15, 0.88)
		_element_mark_label.scale = Vector3.ONE
		return
	if active_element_mark == &"fire":
		_element_mark_label.visible = true
		_element_mark_label.font_size = 76
		_element_mark_label.outline_size = 14
		_element_mark_label.text = "火"
		_element_mark_label.modulate = Color(1.60, 0.56, 0.16, 1.0)
		_element_mark_label.outline_modulate = Color(0.32, 0.04, 0.02, 0.96)
		if pop_in:
			_play_mark_pop()
	elif active_element_mark == &"lightning":
		_element_mark_label.visible = true
		_element_mark_label.font_size = 76
		_element_mark_label.outline_size = 14
		_element_mark_label.text = "雷"
		_element_mark_label.modulate = Color(0.84, 0.64, 1.65, 1.0)
		_element_mark_label.outline_modulate = Color(0.15, 0.04, 0.34, 0.96)
		if pop_in:
			_play_mark_pop()
	else:
		_element_mark_label.visible = false
		_element_mark_label.scale = Vector3.ONE

func _play_mark_pop() -> void:
	if not is_instance_valid(_element_mark_label):
		return
	if is_instance_valid(_mark_pop_tween):
		_mark_pop_tween.kill()
	_element_mark_label.scale = Vector3.ONE * 0.52
	_mark_pop_tween = create_tween()
	_mark_pop_tween.tween_property(_element_mark_label, "scale", Vector3.ONE * 1.18, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_mark_pop_tween.tween_property(_element_mark_label, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## 元素命中结算：
## - 共鸣免疫期内（2.5s）无法挂新标记也无法触发共鸣
## - 无标记时挂载新属性并绑定 source_cast_id
## - 同属性再次命中仅维持原印记、不触发共鸣
## - 火 + 雷双向组合命中立即清除印记、挂上 2.5s 共鸣免疫 CD，并返回 triggered_resonance = true
func apply_element_hit(element_type: StringName, source_cast_id: int) -> Dictionary:
	if state == State.DEAD or finished_round:
		return {"triggered_resonance": false, "combo_key": &""}
	if element_type != &"fire" and element_type != &"lightning":
		return {"triggered_resonance": false, "combo_key": &""}
	if resonance_immunity_timer > 0.0:
		return {"triggered_resonance": false, "combo_key": &""}
	if active_element_mark == &"":
		active_element_mark = element_type
		mark_source_cast_id = source_cast_id
		_mark_pulse_time = 0.0
		_refresh_element_mark_visual(true)
		return {"triggered_resonance": false, "combo_key": &""}
	if active_element_mark == element_type:
		return {"triggered_resonance": false, "combo_key": &""}
	if (active_element_mark == &"fire" and element_type == &"lightning") or (active_element_mark == &"lightning" and element_type == &"fire"):
		active_element_mark = &""
		mark_source_cast_id = 0
		resonance_immunity_timer = RESONANCE_IMMUNITY_DURATION
		_refresh_element_mark_visual(false)
		return {"triggered_resonance": true, "combo_key": &"fire_lightning"}
	return {"triggered_resonance": false, "combo_key": &""}

func clear_element_mark_by_source(source_cast_id: int) -> void:
	if source_cast_id <= 0 or active_element_mark == &"":
		return
	if mark_source_cast_id == source_cast_id:
		active_element_mark = &""
		mark_source_cast_id = 0
		_refresh_element_mark_visual(false)

func play(clip: StringName, rate := 1.0) -> void:
	if clips.current_animation == clip:
		clips.stop(true)
	clips.play(clip, 0.10, rate)

func _physics_process(delta: float) -> void:
	if resonance_immunity_timer > 0.0:
		resonance_immunity_timer = maxf(0.0, resonance_immunity_timer - delta)
		_refresh_element_mark_visual(false)
	elif active_element_mark != &"" and state != State.DEAD and is_instance_valid(_element_mark_label):
		_mark_pulse_time += delta
		if not is_instance_valid(_mark_pop_tween) or not _mark_pop_tween.is_running():
			var pulse_s: float = 1.0 + 0.06 * sin(_mark_pulse_time * 8.5)
			_element_mark_label.scale = Vector3.ONE * pulse_s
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
	if threatened:
		# 受击判定结算最前端拦截：在伤害真正结算的这一帧交由玩家 Hurtbox / Combat 判定弹反与无敌帧
		var hit_dir := offset.normalized() if offset.length_squared() > 0.0001 else global_basis.z
		var clash_pt := target.global_position + Vector3.UP * 1.12 - hit_dir * minf(0.82, offset.length() * 0.5)
		var combat := target.get_node_or_null("Combat")
		var was_deflect_window: bool = combat != null and combat.has_method("is_deflect_window_active") and bool(combat.is_deflect_window_active())
		if target.has_method("receive_incoming_hit"):
			if bool(target.receive_incoming_hit(self, clash_pt, hit_dir, 20.0, false)):
				if not was_deflect_window:
					attack_resolved.emit(false, true)
				return
		elif combat != null and combat.has_method("try_intercept_incoming_hit"):
			if bool(combat.try_intercept_incoming_hit(self, clash_pt, hit_dir, 20.0, false)):
				if not was_deflect_window:
					attack_resolved.emit(false, true)
				return
	var dodged: bool = target.dodging
	attack_resolved.emit(threatened and not dodged, dodged)

func on_deflected(_defender: Node3D, _clash_point: Vector3) -> void:
	if state == State.DEAD or finished_round:
		return
	tell.hide()
	strike_pending = false
	state = State.HURT
	timer = maxf(timer, 0.78)
	play(HURT)

func apply_launch(upward_speed: float) -> void:
	if state == State.DEAD or finished_round or upward_speed <= 0.0:
		return
	velocity.y = maxf(velocity.y, upward_speed)
	if is_on_floor():
		global_position.y += 0.06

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
		active_element_mark = &""
		mark_source_cast_id = 0
		resonance_immunity_timer = 0.0
		_refresh_element_mark_visual(false)
		play(DEATH)
		defeated.emit()
	else:
		state = State.HURT
		timer = 0.31
		play(HURT)
	_refresh_overhead_hp_bar()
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




