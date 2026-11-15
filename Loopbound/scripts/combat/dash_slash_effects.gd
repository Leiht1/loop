extends Node3D

const TRAIL_LIFETIME := 0.34
const SPARK := preload("res://assets/vfx/dash_slash/spark_01.png")

@export var wake_amount := 22
@export var impact_amount := 16
@export var wake_color := Color(0.42, 0.87, 1.0, 0.65)
@export var impact_color := Color(1.0, 0.80, 0.43, 0.95)

var wake: CPUParticles3D
var ground_wake: CPUParticles3D
var weapon: Node3D
var charged := false
var sweeping := false
var trail := ImmediateMesh.new()
var arcs := ImmediateMesh.new()
var streaks: Array[Dictionary] = []
var blade_light := OmniLight3D.new()
var arc_clock := 0.0

func _ready() -> void:
	wake = particles(wake_amount, 0.20, wake_color, Vector2(0.12, 0.30))
	wake.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	wake.emission_box_extents = Vector3(0.24, 0.30, 0.16)
	wake.spread = 18.0
	wake.initial_velocity_min = 1.2
	wake.initial_velocity_max = 3.1
	add_child(wake)
	ground_wake = particles(54, 0.65, Color(1, 1, 1, 0.84), Vector2(0.86, 0.46))
	var dust_material := ShaderMaterial.new()
	dust_material.shader = preload("res://assets/vfx/dash_slash/ground_dust.gdshader")
	ground_wake.material_override = dust_material
	ground_wake.scale_amount_min = 0.65
	ground_wake.scale_amount_max = 1.28
	var expansion := Curve.new()
	expansion.max_value = 2.0
	expansion.add_point(Vector2(0, 0.48))
	expansion.add_point(Vector2(0.34, 1.25))
	expansion.add_point(Vector2(1, 1.8))
	ground_wake.scale_amount_curve = expansion
	var density := Gradient.new()
	density.offsets = PackedFloat32Array([0.0, 0.15, 0.50, 1.0])
	density.colors = PackedColorArray([Color(1,1,1,0.25), Color(1,1,1,0.91), Color(1,1,1,0.55), Color(1,1,1,0)])
	ground_wake.color_ramp = density
	ground_wake.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ground_wake.emission_box_extents = Vector3(0.23, 0.025, 0.14)
	ground_wake.spread = 23.0
	ground_wake.gravity = Vector3.UP * 0.36
	ground_wake.damping_min = 1.7
	ground_wake.damping_max = 2.5
	ground_wake.initial_velocity_min = 0.45
	ground_wake.initial_velocity_max = 2.1
	add_child(ground_wake)
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/vfx/dash_slash/ion_ribbon.gdshader")
	world_mesh(trail, material)
	var arc_material := ShaderMaterial.new()
	arc_material.shader = preload("res://assets/vfx/dash_slash/lightning_filament.gdshader")
	world_mesh(arcs, arc_material)
	blade_light.light_color = Color(0.26, 0.62, 1.0)
	blade_light.omni_range = 2.35
	blade_light.visible = false
	add_child(blade_light)

func world_mesh(mesh: Mesh, material: Material) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	visual.top_level = true
	visual.global_transform = Transform3D.IDENTITY

func update_blade(charge: bool, sweep: bool) -> void:
	charged = charge
	sweeping = sweep

func _process(delta: float) -> void:
	if not is_instance_valid(weapon):
		return
	var blade := weapon.get_global_transform_interpolated()
	for entry in streaks:
		entry.life -= delta
	while not streaks.is_empty() and streaks[0].life <= 0.0:
		streaks.pop_front()
	trail.clear_surfaces()
	if streaks.size() > 1:
		trail.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for index in range(streaks.size() - 1):
			for subdivision in range(4):
				draw_sweep_sample(index, subdivision / 4.0)
		draw_sweep_sample(streaks.size() - 2, 1.0)
		trail.surface_end()
	draw_lightning(blade, delta)

func sample_sweep(step_time: float, forward: Vector3) -> void:
	if not sweeping or step_time <= 0.0:
		return
	var blade := weapon.global_transform
	var tip := blade * Vector3(0, 1.02, 0)
	var inner := blade * Vector3(0, 0.32, 0)
	if streaks.is_empty() or tip.distance_squared_to(streaks[-1].outer) > 0.0001:
		streaks.append({"inner": inner, "outer": tip, "life": TRAIL_LIFETIME, "forward": forward})

func draw_sweep_sample(index: int, weight: float) -> void:
	var before := streaks[maxi(0, index - 1)]
	var start := streaks[index]
	var finish := streaks[index + 1]
	var after := streaks[mini(streaks.size() - 1, index + 2)]
	var life := clampf(lerpf(start.life, finish.life, weight) / TRAIL_LIFETIME, 0.0, 1.0)
	var strength := pow(life, 1.35)
	var offset: Vector3 = start.forward * (0.32 * (1.0 - smoothstep(0.0, 1.0, life)))
	var outer: Vector3 = start.outer.cubic_interpolate(finish.outer, before.outer, after.outer, weight)
	var inner: Vector3 = start.inner.cubic_interpolate(finish.inner, before.inner, after.inner, weight)
	trail.surface_set_color(Color(1, 1, 1, strength))
	trail.surface_set_uv(Vector2(0.95, 0.0))
	trail.surface_add_vertex(inner + offset)
	trail.surface_set_uv(Vector2(0.95, 1.0))
	trail.surface_add_vertex(outer + offset)

func draw_lightning(blade: Transform3D, delta: float) -> void:
	arcs.clear_surfaces()
	blade_light.visible = charged or sweeping
	var camera := get_viewport().get_camera_3d()
	if not blade_light.visible or camera == null:
		return
	arc_clock += delta
	var tick := floorf(arc_clock * 39.0)
	var flicker := 0.64 + 0.36 * absf(sin(tick * 1.91))
	blade_light.global_position = blade * Vector3(0, 0.61, 0)
	blade_light.light_energy = flicker * (2.4 if sweeping else 1.25)
	arcs.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in 2:
		var previous := blade * Vector3(0, 0.15, 0)
		for segment in range(1, 14):
			var phase := segment / 13.0
			var seed := segment * 11.73 + strand * 29.2 + tick * 5.51
			var envelope := sin(phase * PI) * (0.14 if sweeping else 0.095)
			var point := blade * Vector3(sin(seed) * envelope, lerpf(0.15, 1.02, phase),
				cos(seed * 1.69) * envelope)
			arc_segment(previous, point, camera.global_position, 0.036 if strand == 0 else 0.020, flicker)
			if segment in [4, 8, 10]:
				var fork := blade.basis * Vector3(sin(seed * 0.7) * 0.19, 0.11, cos(seed) * 0.12)
				var elbow := point + fork * 0.53 + blade.basis.x * 0.04
				arc_segment(point, elbow, camera.global_position, 0.017, flicker * 0.73)
				arc_segment(elbow, point + fork, camera.global_position, 0.011, flicker * 0.40)
			previous = point
	arcs.surface_end()

func arc_segment(from: Vector3, to: Vector3, eye: Vector3, width: float, strength: float) -> void:
	var side := (to - from).cross(eye - (from + to) * 0.5).normalized() * width
	arcs.surface_set_color(Color(1, 1, 1, strength))
	for corner in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(1, 0)]:
		arcs.surface_set_uv(corner)
		arcs.surface_add_vertex(from.lerp(to, corner.x) + side * (corner.y * 2.0 - 1.0))

func set_wake(forward: Vector3, emitting: bool) -> void:
	wake.global_position = global_position - forward * 0.25 + Vector3.UP * 0.65
	wake.direction = -forward
	wake.emitting = emitting
	ground_wake.global_position = global_position - forward * 0.32 + Vector3.UP * 0.20
	ground_wake.direction = (-forward + Vector3.UP * 0.17).normalized()
	ground_wake.emitting = emitting

func impact(point: Vector3, forward: Vector3, sweep_direction: Vector3) -> void:
	impact_flash(point, forward)
	burst(point, sweep_direction + Vector3.UP * 0.32, impact_amount * 2, 0.32, impact_color, Vector2(0.09, 0.34), 9.0)
	burst(point, -forward + Vector3.UP * 0.25, impact_amount, 0.22, Color(0.56, 0.94, 1.0), Vector2(0.13, 0.28), 6.2)
	burst(point, sweep_direction * 0.45 + Vector3.UP, impact_amount / 2, 0.42, Color(1.0, 0.47, 0.16), Vector2(0.07, 0.14), 3.6)
	var light := OmniLight3D.new()
	light.light_color = Color(0.45, 0.83, 1.0)
	light.light_energy = 3.8
	light.omni_range = 3.0
	add_child(light)
	light.top_level = true
	light.global_position = point
	var fade := light.create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade.tween_callback(light.queue_free)

func impact_flash(point: Vector3, forward: Vector3) -> void:
	var flash := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.95, 1.45)
	flash.mesh = quad
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/vfx/dash_slash/impact_burst.gdshader")
	flash.material_override = material
	add_child(flash)
	flash.top_level = true
	flash.look_at_from_position(point - forward * 0.08, point - forward)
	var fade := flash.create_tween()
	fade.tween_method(func(value: float): material.set_shader_parameter("progress", value), 0.0, 1.0, 0.23)
	fade.tween_callback(flash.queue_free)

func burst(point: Vector3, axis: Vector3, count: int, lifetime: float, tint: Color, size: Vector2, speed: float) -> void:
	var sparks := particles(count, lifetime, tint, size)
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.direction = axis.normalized()
	sparks.spread = 39.0
	sparks.gravity = Vector3.DOWN * 6.0
	sparks.initial_velocity_min = speed * 0.36
	sparks.particle_flag_align_y = true
	sparks.initial_velocity_max = speed
	add_child(sparks)
	sparks.top_level = true
	sparks.global_position = point
	sparks.finished.connect(sparks.queue_free)
	sparks.emitting = true

func particles(count: int, lifetime: float, tint: Color, size: Vector2) -> CPUParticles3D:
	var effect := CPUParticles3D.new()
	effect.emitting = false
	effect.amount = count
	effect.lifetime = lifetime
	effect.gravity = Vector3.ZERO
	var quad := QuadMesh.new()
	quad.size = size
	effect.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_texture = SPARK
	material.vertex_color_use_as_albedo = true
	effect.material_override = material
	var fade := Gradient.new()
	fade.set_color(0, tint)
	fade.set_color(1, Color(tint, 0.0))
	effect.color_ramp = fade
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(0.28, 0.80))
	taper.add_point(Vector2(1.0, 0.08))
	effect.scale_amount_curve = taper
	return effect

