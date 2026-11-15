extends Node3D

const SPARK := preload("res://assets/vfx/dash_slash/spark_01.png")
const PLASMA := preload("res://assets/vfx/energy_thrust/plasma.gdshader")
const CYAN := Color(0.07, 0.52, 1.0)
const ICE := Color(0.35, 0.83, 1.0)

const CROSS_HALF_WIDTH := 1.28
const CROSS_HALF_HEIGHT := 1.02

var weapon: Node3D
var focus: Node3D
var aura: MeshInstance3D
var charge_rings: MeshInstance3D
var light: OmniLight3D
var gathering: GPUParticles3D
var charge_tween: Tween

func _ready() -> void:
	focus = Node3D.new()
	weapon.add_child(focus)
	focus.position.y = 0.86
	aura = quad(focus, Vector2.ONE, ICE, 2, true)
	charge_rings = quad(focus, Vector2.ONE, CYAN, 1)
	charge_rings.rotation.x = PI * 0.5
	light = OmniLight3D.new()
	light.light_color = CYAN
	light.omni_range = 1.9
	focus.add_child(light)
	gathering = particles(focus, 44, 0.23, ICE, Vector3.UP, 180.0, Vector2(0.0, 0.0), 0.055)
	gathering.local_coords = true
	var process := gathering.process_material as ParticleProcessMaterial
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	process.emission_sphere_radius = 0.56
	process.radial_accel_min = -29.0
	process.radial_accel_max = -21.0
	charge(false)

func charge(enabled: bool, duration := 0.0) -> void:
	if is_instance_valid(charge_tween):
		charge_tween.kill()
	aura.visible = enabled
	charge_rings.visible = enabled
	light.visible = enabled
	gathering.emitting = enabled
	if not enabled:
		return
	aura.scale = Vector3.ONE * 0.18
	charge_rings.scale = Vector3.ONE * 0.85
	light.light_energy = 0.1
	charge_tween = create_tween().set_parallel()
	charge_tween.tween_property(aura, "scale", Vector3.ONE * 0.72, duration).set_ease(Tween.EASE_IN)
	charge_tween.tween_property(charge_rings, "scale", Vector3.ONE * 0.22, duration)
	charge_tween.tween_property(light, "light_energy", 2.3, duration)

static func flight(projectile: Node3D) -> void:
	var spine := Node3D.new()
	projectile.add_child(spine)
	spine.position.z = 0.87
	for roll in [0.0, PI / 2.0]:
		var plane := Node3D.new()
		spine.add_child(plane)
		plane.rotation.z = roll
		var blade := quad(plane, Vector2(2.2, 0.58), CYAN, 0)
		blade.rotation.y = PI / 2.0
	add_flight_arc(projectile, 0.0, CROSS_HALF_WIDTH, ICE)
	add_flight_arc(projectile, PI / 2.0, CROSS_HALF_HEIGHT, CYAN)
	var flare := quad(projectile, Vector2.ONE * 0.52, ICE, 2, true)
	flare.position.z = 0.06
	var wake := particles(projectile, 60, 0.19, CYAN, Vector3.BACK, 16.0, Vector2(1.6, 4.5), 0.10)
	wake.add_to_group("energy_thrust_wake")
	wake.emitting = true
	var stream := particles(projectile, 38, 0.14, ICE, Vector3.BACK, 8.0, Vector2(4.0, 8.0), 0.047)
	stream.add_to_group("energy_thrust_wake")
	stream.emitting = true
	var lamp := OmniLight3D.new()
	lamp.light_color = CYAN
	lamp.light_energy = 1.45
	lamp.omni_range = 2.5
	projectile.add_child(lamp)

static func add_flight_arc(projectile: Node3D, roll: float, span: float, tint: Color) -> void:
	var ribbon := SurfaceTool.new()
	var mesh := ArrayMesh.new()
	const SEGMENTS := 32
	for side in [-1.0, 1.0]:
		ribbon.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in range(SEGMENTS + 1):
			var u := float(i) / SEGMENTS
			var x := u * 2.0 - 1.0
			var bow := x * x
			var width := 0.38 * pow(maxf(0.0, 1.0 - bow), 0.85)
			# Both faces share the same bright edge and extend behind it.
			var edge := Vector3(x * span, 0.0, 0.06 + 0.78 * bow)
			ribbon.set_uv(Vector2(u, 0.0))
			ribbon.add_vertex(edge)
			ribbon.set_uv(Vector2(u, 1.0))
			ribbon.add_vertex(edge + Vector3(0.0, side * width * 0.36, width))
		ribbon.commit(mesh)
	var arc := MeshInstance3D.new()
	arc.mesh = mesh
	arc.rotation.z = roll
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = PLASMA
	material.set_shader_parameter("shape", 3)
	material.set_shader_parameter("tint", tint)
	arc.material_override = material
	projectile.add_child(arc)

static func retire_wake(projectile: Node3D) -> void:
	for child in projectile.get_children():
		if not child.is_in_group("energy_thrust_wake"):
			continue
		var emitter := child as GPUParticles3D
		emitter.emitting = false
		emitter.reparent(projectile.get_parent(), true)
		emitter.reset_physics_interpolation()
		emitter.get_tree().create_timer(emitter.lifetime).timeout.connect(emitter.queue_free)

func release(origin: Vector3, facing: Vector3) -> void:
	var parent := get_parent().get_parent()
	burst(parent, origin, facing, 1.02, 30, 0.25)
	# Leave a narrow afterimage at the point of release as the cross flies away.
	var echo := quad(parent, Vector2(0.64, 0.64), ICE, 2, true)
	echo.global_position = origin
	echo.reset_physics_interpolation()
	var fade := echo.create_tween().set_parallel()
	fade_strength(fade, echo, 0.21)
	fade.tween_property(echo, "scale", Vector3.ONE * 0.35, 0.21)
	fade.chain().tween_callback(echo.queue_free)

static func impact(parent: Node, origin: Vector3, facing: Vector3) -> void:
	burst(parent, origin, facing, 1.34, 56, 0.39, true)

static func dissipate(parent: Node, origin: Vector3, facing: Vector3) -> void:
	burst(parent, origin, facing, 0.52, 19, 0.27)

static func burst(parent: Node, origin: Vector3, facing: Vector3, size: float, count: int, duration: float, focused := false) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(Basis.looking_at(facing), origin)
	root.reset_physics_interpolation()
	var flash := quad(root, Vector2.ONE, ICE, 2, true)
	flash.scale = Vector3.ONE * size * (0.72 if focused else 1.0)
	var ring := quad(root, Vector2.ONE, CYAN, 1)
	ring.scale = Vector3.ONE * size * 0.25
	var fragments := particles(root, count, duration, ICE, Vector3.BACK, 46.0 if focused else 70.0,
		Vector2(2.5, 8.5) * size, 0.075)
	fragments.one_shot = true
	fragments.explosiveness = 0.93
	fragments.emitting = true
	var light_node := OmniLight3D.new()
	light_node.light_color = ICE
	light_node.omni_range = size * 2.8
	light_node.light_energy = size * 3.0
	root.add_child(light_node)
	var fade := root.create_tween().set_parallel()
	if focused:
		var shock := quad(root, Vector2.ONE * size, ICE, 1)
		shock.scale = Vector3.ONE * 0.28
		fade.tween_property(shock, "scale", Vector3.ONE * 0.95, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		fade_strength(fade, shock, 0.13)
	fade_strength(fade, flash, 0.085 if focused else duration * 0.40)
	fade.tween_property(ring, "scale", Vector3.ONE * size * 1.85, duration).set_ease(Tween.EASE_OUT)
	fade_strength(fade, ring, duration)
	fade.tween_property(light_node, "light_energy", 0.0, duration * 0.67)
	fade.chain().tween_interval(duration * 0.25)
	fade.chain().tween_callback(root.queue_free)

static func fade_strength(tween: Tween, mesh: MeshInstance3D, duration: float) -> void:
	var material := mesh.material_override as ShaderMaterial
	tween.tween_method(func(value: float): material.set_shader_parameter("strength", value),
		1.0, 0.0, duration)

static func quad(parent: Node3D, size: Vector2, tint: Color, shape: int, billboard := false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	instance.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = PLASMA
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("shape", shape)
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material.set_shader_parameter("billboard", billboard)
	parent.add_child(instance)
	return instance

static func particles(parent: Node3D, count: int, duration: float, tint: Color,
		direction: Vector3, spread: float, speed: Vector2, size: float) -> GPUParticles3D:
	var emitter := GPUParticles3D.new()
	emitter.emitting = false
	emitter.amount = count
	emitter.lifetime = duration
	emitter.randomness = 0.38
	emitter.visibility_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.direction = direction
	process.spread = spread
	process.initial_velocity_min = speed.x
	process.initial_velocity_max = speed.y
	process.gravity = Vector3(0, -1.4, 0)
	process.scale_min = 0.28
	process.scale_max = 1.15
	var gradient := Gradient.new()
	gradient.set_color(0, Color(tint.lerp(Color.WHITE, 0.6), 1.0))
	gradient.add_point(0.4, Color(tint, 0.72))
	gradient.set_color(2, Color(tint, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	process.color_ramp = ramp
	emitter.process_material = process
	var sprite := QuadMesh.new()
	sprite.size = Vector2.ONE * size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = SPARK
	sprite.material = material
	emitter.draw_pass_1 = sprite
	parent.add_child(emitter)
	return emitter
