extends Node3D

const SPARK := preload("res://assets/vfx/dash_slash/spark_01.png")
const FLAME_WAVE := preload("res://assets/vfx/energy_thrust/flame_wave.gdshader")
const FLAME_RIBBON := preload("res://assets/vfx/energy_thrust/flame_ribbon.gdshader")
const FLAME_CONE := preload("res://assets/vfx/energy_thrust/flame_cone.gdshader")
const FIRE_SMOKE := preload("res://assets/vfx/energy_thrust/fire_smoke.gdshader")
const DARK_RIBBON_SHADER := preload("res://assets/vfx/common/dark_ribbon.gdshader")
const GROUND_SCAR_SHADER := preload("res://assets/vfx/dash_slash/ground_scar.gdshader")

const CRIMSON := Color(0.95, 0.14, 0.04)
const FLAME_ORANGE := Color(1.0, 0.46, 0.08)
const SOLAR_YELLOW := Color(1.0, 0.88, 0.42)

const CROSS_HALF_WIDTH := 1.28
const CROSS_HALF_HEIGHT := 1.02
const TRAIL_LIFETIME := 0.30

var weapon: Node3D
var focus: Node3D
var blade_flame: MeshInstance3D
var blade_flame_mat := ShaderMaterial.new()
var aura: MeshInstance3D
var charge_ring: MeshInstance3D
var light: OmniLight3D
var gathering: GPUParticles3D
var charge_smoke: GPUParticles3D
var charge_tween: Tween
var charging := false
var charge_progress := 0.0
var charge_duration := 0.50

var trail := ImmediateMesh.new()
var dark_trail := ImmediateMesh.new()
var streaks: Array[Dictionary] = []

func _ready() -> void:
	focus = Node3D.new()
	weapon.add_child(focus)
	focus.position.y = 0.88

	# 3D roaring flame sheath engulfing the entire physical sword blade during charge!
	blade_flame = MeshInstance3D.new()
	blade_flame.mesh = build_blade_flame_mesh()
	blade_flame_mat.shader = FLAME_CONE
	blade_flame_mat.set_shader_parameter("intensity", 0.0)
	blade_flame_mat.set_shader_parameter("scroll_speed", 9.0)
	blade_flame_mat.render_priority = 1
	blade_flame.material_override = blade_flame_mat
	blade_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	weapon.add_child(blade_flame)

	# Turbulent flame crown at blade tip + organic swirling ring of fire.
	aura = flame_quad(focus, Vector2.ONE, 2, true, 3.4)
	charge_ring = flame_quad(focus, Vector2.ONE, 1, false, 2.8)
	charge_ring.rotation.x = PI * 0.5

	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.42, 0.08)
	light.omni_range = 3.4
	focus.add_child(light)

	# Swirling inward fiery embers + curling dark smoke wisps rising off the ignited blade.
	gathering = ember_particles(focus, 58, 0.28, FLAME_ORANGE, Vector3.UP, 180.0, Vector2(0.0, 0.0), 0.068)
	gathering.local_coords = true
	var process := gathering.process_material as ParticleProcessMaterial
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	process.emission_sphere_radius = 0.68
	process.radial_accel_min = -28.0
	process.radial_accel_max = -18.0
	process.gravity = Vector3.UP * 1.6

	charge_smoke = smoke_particles(focus, 22, 0.58, Vector3.UP, 34.0, Vector2(0.4, 1.3), 0.34)
	charge_smoke.local_coords = false

	# Dual-layer diagonal fire-and-smoke sword slash ribbon.
	var dark_mat := ShaderMaterial.new()
	dark_mat.shader = DARK_RIBBON_SHADER
	dark_mat.set_shader_parameter("ink_color", Color(0.06, 0.015, 0.012))
	dark_mat.set_shader_parameter("rim_tint", Color(0.70, 0.14, 0.03))
	dark_mat.set_shader_parameter("opacity", 0.82)
	dark_mat.render_priority = 0
	world_mesh(dark_trail, dark_mat)

	var ribbon_mat := ShaderMaterial.new()
	ribbon_mat.shader = FLAME_RIBBON
	ribbon_mat.render_priority = 1
	world_mesh(trail, ribbon_mat)

	charge(false)

func build_blade_flame_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RINGS := 10
	const SEGMENTS := 18
	for r in range(RINGS + 1):
		var v := float(r) / RINGS
		var y := lerpf(0.14, 1.34, v)
		var radius := lerpf(0.075, 0.19, sin(v * PI * 0.78)) * (1.0 - v * 0.25)
		for s in range(SEGMENTS + 1):
			var u := float(s) / SEGMENTS
			var angle := u * TAU
			var pos := Vector3(cos(angle) * radius, y, sin(angle) * radius)
			st.set_normal(Vector3(cos(angle), 0.15, sin(angle)).normalized())
			st.set_uv(Vector2(u, v))
			st.add_vertex(pos)
	for r in range(RINGS):
		for s in range(SEGMENTS):
			var i := r * (SEGMENTS + 1) + s
			var next := i + SEGMENTS + 1
			for idx in [i, next, i + 1, i + 1, next, next + 1]:
				st.add_index(idx)
	return st.commit()

func world_mesh(mesh: Mesh, material: Material) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	visual.top_level = true
	visual.global_transform = Transform3D.IDENTITY

func charge(enabled: bool, duration := 0.0, ground_origin := Vector3.ZERO, facing := Vector3.FORWARD) -> void:
	if is_instance_valid(charge_tween):
		charge_tween.kill()
	charging = enabled
	charge_progress = 0.0
	charge_duration = maxf(duration, 0.01)
	blade_flame.visible = enabled
	aura.visible = enabled
	charge_ring.visible = enabled
	light.visible = enabled
	gathering.emitting = enabled
	charge_smoke.emitting = enabled
	if not enabled:
		blade_flame_mat.set_shader_parameter("intensity", 0.0)
		return
	blade_flame_mat.set_shader_parameter("intensity", 0.35)
	aura.scale = Vector3.ONE * 0.28
	charge_ring.scale = Vector3.ONE * 1.15
	light.light_energy = 0.4
	charge_tween = create_tween().set_parallel()
	charge_tween.tween_method(func(v: float): blade_flame_mat.set_shader_parameter("intensity", v),
		0.35, 1.35, duration).set_ease(Tween.EASE_IN)
	charge_tween.tween_property(aura, "scale", Vector3.ONE * 1.18, duration).set_ease(Tween.EASE_IN)
	charge_tween.tween_property(charge_ring, "scale", Vector3.ONE * 0.30, duration).set_ease(Tween.EASE_IN)
	charge_tween.tween_property(light, "light_energy", 4.6, duration).set_ease(Tween.EASE_IN)
	if DisplayServer.get_name() != "headless" and not ground_origin.is_zero_approx():
		var host := get_parent().get_parent()
		if is_instance_valid(host):
			spawn_flame_ring(host, ground_origin + Vector3.UP * 0.07, Vector3.UP, 2.2, 0.32)
			spawn_smoke_burst(host, ground_origin + Vector3.UP * 0.22, Vector3.UP, 10, 0.58, 0.48, 2.6)
			if not facing.is_zero_approx():
				burst_embers(host, ground_origin + Vector3.UP * 0.22, -facing + Vector3.UP * 0.7, 18, 0.45,
					SOLAR_YELLOW, Vector2(0.055, 0.14), 5.0)

func clear_trail() -> void:
	streaks.clear()
	trail.clear_surfaces()
	dark_trail.clear_surfaces()

func sample_slash_trail(sweeping: bool, step_time: float, forward: Vector3) -> void:
	if not sweeping or step_time <= 0.0 or not is_instance_valid(weapon):
		return
	var blade := weapon.global_transform
	var tip := blade * Vector3(0, 1.38, 0)
	var inner := blade * Vector3(0, 0.20, 0)
	if streaks.is_empty() or tip.distance_squared_to(streaks[-1].outer) > 0.0025:
		streaks.append({"inner": inner, "outer": tip, "life": TRAIL_LIFETIME, "forward": forward})

func _process(delta: float) -> void:
	if charging:
		charge_progress = minf(1.0, charge_progress + delta / charge_duration)
		charge_ring.rotation.y += delta * 6.5
		light.light_energy *= 0.96 + 0.04 * sin(Time.get_ticks_msec() * 0.04)
	for entry in streaks:
		entry.life -= delta
	while not streaks.is_empty() and streaks[0].life <= 0.0:
		streaks.pop_front()
	trail.clear_surfaces()
	dark_trail.clear_surfaces()
	if streaks.size() > 1:
		draw_ribbon_mesh(dark_trail, false)
		draw_ribbon_mesh(trail, true)

func draw_ribbon_mesh(mesh: ImmediateMesh, bright: bool) -> void:
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var count := streaks.size()
	var total_steps := float((count - 1) * 4)
	var step_idx := 0
	for index in range(count - 1):
		for subdivision in range(4):
			var u := float(step_idx) / maxf(total_steps, 1.0)
			draw_sweep_sample(mesh, index, subdivision / 4.0, u, bright)
			step_idx += 1
	draw_sweep_sample(mesh, count - 2, 1.0, 1.0, bright)
	mesh.surface_end()

func draw_sweep_sample(mesh: ImmediateMesh, index: int, weight: float, along_u: float, bright: bool) -> void:
	var start := streaks[index]
	var finish := streaks[index + 1]
	var life := clampf(lerpf(start.life, finish.life, weight) / TRAIL_LIFETIME, 0.0, 1.0)
	var strength := pow(life, 1.1)
	var expand := 0.18 * (1.0 - smoothstep(0.0, 1.0, life))
	var offset: Vector3 = start.forward * expand + (Vector3.ZERO if bright else -start.forward * 0.03)
	var outer: Vector3 = start.outer.lerp(finish.outer, weight)
	var inner: Vector3 = start.inner.lerp(finish.inner, weight)
	if not bright:
		var span_dir := (outer - inner).normalized()
		outer += span_dir * 0.11
		inner -= span_dir * 0.05
	mesh.surface_set_color(Color(1, 1, 1, strength))
	mesh.surface_set_uv(Vector2(along_u, 0.0))
	mesh.surface_add_vertex(inner + offset)
	mesh.surface_set_uv(Vector2(along_u, 1.0))
	mesh.surface_add_vertex(outer + offset)

static func flight(projectile: Node3D) -> void:
	# 1. Roaring flame lance core (crossed billowing fire jets).
	var spine := Node3D.new()
	projectile.add_child(spine)
	spine.position.z = 0.92
	for roll in [0.0, PI / 2.0]:
		var plane := Node3D.new()
		spine.add_child(plane)
		plane.rotation.z = roll
		var blade := flame_quad(plane, Vector2(2.7, 0.82), 0, false, 3.0)
		blade.rotation.y = PI / 2.0
		(blade.material_override as ShaderMaterial).render_priority = 1

	# 2. Iconic Cross-Shaped Wall of Fire: scorched soot-crimson underlay + licking FBM flame crests!
	add_dark_flight_arc(projectile, 0.0, CROSS_HALF_WIDTH * 1.05)
	add_dark_flight_arc(projectile, PI / 2.0, CROSS_HALF_HEIGHT * 1.05)
	add_flight_arc(projectile, 0.0, CROSS_HALF_WIDTH)
	add_flight_arc(projectile, PI / 2.0, CROSS_HALF_HEIGHT)

	# 3. Roaring spiraling flame-vortex head cone (NO sci-fi laser cone!).
	var cone := MeshInstance3D.new()
	cone.mesh = build_flame_cone_mesh()
	var cone_mat := ShaderMaterial.new()
	cone_mat.shader = FLAME_CONE
	cone_mat.set_shader_parameter("intensity", 1.25)
	cone_mat.set_shader_parameter("scroll_speed", 16.0)
	cone_mat.render_priority = 1
	cone.material_override = cone_mat
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	projectile.add_child(cone)

	# 4. Turbulent fireball core right at the cross intersection.
	var flare := flame_quad(projectile, Vector2.ONE * 0.95, 2, true, 3.6)
	flare.position.z = 0.04
	(flare.material_override as ShaderMaterial).render_priority = 2

	# 5. Authentic triple combustion wake: billowing dark soot smoke + flickering fire tongues + drifting embers!
	var smoke_wake := smoke_particles(projectile, 52, 0.56, Vector3.BACK, 24.0, Vector2(1.2, 3.6), 0.62)
	smoke_wake.add_to_group("energy_thrust_wake")
	smoke_wake.emitting = true

	var fire_wake := ember_particles(projectile, 72, 0.24, FLAME_ORANGE, Vector3.BACK, 26.0, Vector2(2.2, 6.2), 0.16)
	fire_wake.add_to_group("energy_thrust_wake")
	fire_wake.emitting = true

	var ember_wake := ember_particles(projectile, 68, 0.52, SOLAR_YELLOW, Vector3.BACK + Vector3.UP * 0.35, 38.0, Vector2(1.5, 6.0), 0.068)
	var ep := ember_wake.process_material as ParticleProcessMaterial
	ep.gravity = Vector3(0.0, 2.2, 0.0)
	ep.turbulence_enabled = true
	ep.turbulence_noise_strength = 2.6
	ep.turbulence_noise_scale = 2.2
	ember_wake.add_to_group("energy_thrust_wake")
	ember_wake.emitting = true

	# 6. Warm blazing firelight illuminating courtyard stones and ruins walls.
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.42, 0.08)
	lamp.light_energy = 4.6
	lamp.omni_range = 5.2
	projectile.add_child(lamp)

static func build_flame_cone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RINGS := 10
	const SEGMENTS := 20
	const LENGTH := 2.05
	for r in range(RINGS + 1):
		var v := float(r) / RINGS
		var radius := lerpf(0.06, 0.54, pow(v, 0.68))
		var z := lerpf(-0.16, LENGTH - 0.16, v)
		for s in range(SEGMENTS + 1):
			var u := float(s) / SEGMENTS
			var angle := u * TAU
			var pos := Vector3(cos(angle) * radius, sin(angle) * radius, z)
			st.set_normal(Vector3(cos(angle), sin(angle), 0.25).normalized())
			st.set_uv(Vector2(u, v))
			st.add_vertex(pos)
	for r in range(RINGS):
		for s in range(SEGMENTS):
			var i := r * (SEGMENTS + 1) + s
			var next := i + SEGMENTS + 1
			for idx in [i, next, i + 1, i + 1, next, next + 1]:
				st.add_index(idx)
	return st.commit()

static func add_dark_flight_arc(projectile: Node3D, roll: float, span: float) -> void:
	var ribbon := SurfaceTool.new()
	var mesh := ArrayMesh.new()
	const SEGMENTS := 28
	for side in [-1.0, 1.0]:
		ribbon.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in range(SEGMENTS + 1):
			var u := float(i) / SEGMENTS
			var x := u * 2.0 - 1.0
			var bow := x * x
			var width := 0.54 * pow(maxf(0.0, 1.0 - bow), 0.78)
			var edge := Vector3(x * span, 0.0, 0.12 + 0.80 * bow)
			ribbon.set_color(Color(1, 1, 1, 0.90))
			ribbon.set_uv(Vector2(u, 0.12))
			ribbon.add_vertex(edge)
			ribbon.set_uv(Vector2(u, 0.95))
			ribbon.add_vertex(edge + Vector3(0.0, side * width * 0.42, width))
		ribbon.commit(mesh)
	var arc := MeshInstance3D.new()
	arc.mesh = mesh
	arc.rotation.z = roll
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = DARK_RIBBON_SHADER
	mat.set_shader_parameter("ink_color", Color(0.06, 0.012, 0.010))
	mat.set_shader_parameter("rim_tint", Color(0.72, 0.12, 0.02))
	mat.set_shader_parameter("opacity", 0.84)
	mat.render_priority = 0
	arc.material_override = mat
	projectile.add_child(arc)

static func add_flight_arc(projectile: Node3D, roll: float, span: float) -> void:
	var ribbon := SurfaceTool.new()
	var mesh := ArrayMesh.new()
	const SEGMENTS := 32
	for side in [-1.0, 1.0]:
		ribbon.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in range(SEGMENTS + 1):
			var u := float(i) / SEGMENTS
			var x := u * 2.0 - 1.0
			var bow := x * x
			var width := 0.64 * pow(maxf(0.0, 1.0 - bow), 0.76)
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
	material.shader = FLAME_WAVE
	material.set_shader_parameter("shape", 3)
	material.set_shader_parameter("energy", 3.2)
	material.render_priority = 1
	arc.material_override = material
	projectile.add_child(arc)

static func spawn_mach_ring(parent: Node, point: Vector3, facing: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	spawn_flame_ring(parent, point, -facing, 1.95, 0.26)
	spawn_smoke_burst(parent, point, -facing + Vector3.UP * 0.4, 6, 0.48, 0.45, 2.2)

static func retire_wake(projectile: Node3D) -> void:
	for child in projectile.get_children():
		if not child.is_in_group("energy_thrust_wake"):
			continue
		var emitter := child as GPUParticles3D
		emitter.emitting = false
		emitter.reparent(projectile.get_parent(), true)
		emitter.reset_physics_interpolation()
		emitter.get_tree().create_timer(emitter.lifetime).timeout.connect(emitter.queue_free)

func release(origin: Vector3, facing: Vector3, ground_origin := Vector3.ZERO) -> void:
	var parent := get_parent().get_parent()
	if not is_instance_valid(parent):
		return
	spawn_fire_explosion(parent, origin, facing, 1.25, 30, 0.34, false)
	if DisplayServer.get_name() != "headless":
		var right_axis := facing.cross(Vector3.UP).normalized()
		var diag := (right_axis - Vector3.UP * 0.85).normalized()
		CombatVFX.spawn_slash_mark(parent, origin, facing, diag,
			SOLAR_YELLOW, CRIMSON, 1.18, 0.20)
		if not ground_origin.is_zero_approx():
			spawn_flame_ring(parent, ground_origin + Vector3.UP * 0.07, Vector3.UP, 2.6, 0.30)
			spawn_smoke_burst(parent, ground_origin + Vector3.UP * 0.18, facing + Vector3.UP * 0.5, 14, 0.65, 0.56, 3.8)
			spawn_release_scar(parent, ground_origin, facing)

static func spawn_release_scar(host: Node, origin: Vector3, facing: Vector3) -> void:
	var scar := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.15, 3.8)
	scar.mesh = plane
	scar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SCAR_SHADER
	mat.set_shader_parameter("glow_color", Color(1.0, 0.36, 0.04))
	mat.set_shader_parameter("progress", 0.0)
	scar.material_override = mat
	host.add_child(scar)
	var flat_dir := Vector3(facing.x, 0.0, facing.z).normalized()
	var center := origin + flat_dir * 1.55 + Vector3.UP * 0.038
	scar.global_transform = Transform3D(Basis(Vector3.UP, atan2(-flat_dir.x, -flat_dir.z)), center)
	scar.reset_physics_interpolation()
	var tween := scar.create_tween()
	tween.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, 1.05)
	tween.tween_callback(scar.queue_free)

static func impact(parent: Node, origin: Vector3, facing: Vector3) -> void:
	spawn_fire_explosion(parent, origin, facing, 1.72, 54, 0.46, true)
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var right_axis := facing.cross(Vector3.UP).normalized()
	if right_axis.is_zero_approx():
		right_axis = Vector3.RIGHT
	# Blazing molten-gold & flame-orange Cross-Cut Slash Marks on the seared target.
	CombatVFX.spawn_slash_mark(parent, origin, facing, right_axis,
		Color(1.0, 0.96, 0.76), Color(1.0, 0.28, 0.04), 1.42, 0.24)
	CombatVFX.spawn_slash_mark(parent, origin, facing, Vector3.UP,
		Color(1.0, 0.96, 0.76), CRIMSON, 1.24, 0.22)
	spawn_flame_ring(parent, Vector3(origin.x, 0.08, origin.z), Vector3.UP, 3.25, 0.38)
	# Heavy billowing combustion smoke cloud + rising embers!
	spawn_smoke_burst(parent, origin + Vector3.UP * 0.15, Vector3.UP + facing * 0.35, 22, 0.85, 0.78, 4.4)
	burst_embers(parent, origin, facing + Vector3.UP * 0.45, 42, 0.65, SOLAR_YELLOW, Vector2(0.075, 0.22), 10.5)
	burst_embers(parent, origin, -facing + Vector3.UP * 0.55, 32, 0.55, FLAME_ORANGE, Vector2(0.085, 0.26), 8.0)

static func wall_impact(parent: Node, origin: Vector3, normal: Vector3) -> void:
	spawn_fire_explosion(parent, origin, normal, 1.60, 48, 0.44, true)
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	spawn_flame_ring(parent, origin + normal * 0.06, normal, 2.95, 0.34)
	spawn_smoke_burst(parent, origin + normal * 0.15, normal + Vector3.UP * 0.6, 20, 0.80, 0.72, 4.2)
	burst_embers(parent, origin, normal + Vector3.UP * 0.45, 34, 0.60, FLAME_ORANGE, Vector2(0.075, 0.22), 9.2)

static func dissipate(parent: Node, origin: Vector3, facing: Vector3) -> void:
	spawn_fire_explosion(parent, origin, facing, 0.85, 22, 0.34, false)
	if DisplayServer.get_name() != "headless" and is_instance_valid(parent):
		spawn_smoke_burst(parent, origin, facing * 0.3 + Vector3.UP * 0.7, 12, 0.65, 0.55, 2.5)

static func spawn_flame_ring(parent: Node, point: Vector3, normal: Vector3, size: float, duration: float) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var ring := flame_quad(parent, Vector2.ONE * size, 1, false, 3.0)
	var n := normal.normalized() if not normal.is_zero_approx() else Vector3.UP
	var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	ring.look_at_from_position(point, point + n, up)
	ring.scale = Vector3.ONE * 0.24
	ring.reset_physics_interpolation()
	var mat := ring.material_override as ShaderMaterial
	mat.render_priority = 2
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3.ONE * 1.18, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(v: float): mat.set_shader_parameter("strength", v), 1.0, 0.0, duration)
	tween.chain().tween_callback(ring.queue_free)

static func spawn_fire_explosion(parent: Node, origin: Vector3, facing: Vector3, size: float,
		count: int, duration: float, focused: bool) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	var fwd := facing.normalized() if not facing.is_zero_approx() else Vector3.FORWARD
	var up := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	root.global_transform = Transform3D(Basis.looking_at(fwd, up), origin)
	root.reset_physics_interpolation()

	# Billowing turbulent FBM fireball core expanding upward like real fire!
	var fireball := flame_quad(root, Vector2.ONE * size * 1.35, 2, true, 3.8)
	fireball.scale = Vector3.ONE * 0.36
	(fireball.material_override as ShaderMaterial).render_priority = 2

	var ring := flame_quad(root, Vector2.ONE * size * 1.45, 1, false, 3.2)
	ring.scale = Vector3.ONE * 0.26

	var fragments := ember_particles(root, count, duration, FLAME_ORANGE, Vector3.BACK, 54.0 if focused else 75.0,
		Vector2(2.4, 8.8) * size, 0.095)
	fragments.one_shot = true
	fragments.explosiveness = 0.92
	fragments.emitting = true

	var light_node := OmniLight3D.new()
	light_node.light_color = Color(1.0, 0.44, 0.08)
	light_node.omni_range = size * 3.8
	light_node.light_energy = size * 4.4
	root.add_child(light_node)

	var fade := root.create_tween().set_parallel()
	fade.tween_property(fireball, "scale", Vector3.ONE * (1.55 if focused else 1.15), duration * 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade.tween_property(fireball, "position:y", 0.35 * size, duration * 0.72)
	fade_strength(fade, fireball, duration * 0.78)
	fade.tween_property(ring, "scale", Vector3.ONE * 1.65, duration).set_ease(Tween.EASE_OUT)
	fade_strength(fade, ring, duration)
	fade.tween_property(light_node, "light_energy", 0.0, duration * 0.72)
	fade.chain().tween_interval(duration * 0.35)
	fade.chain().tween_callback(root.queue_free)

static func spawn_smoke_burst(parent: Node, point: Vector3, axis: Vector3, count: int,
		lifetime: float, puff_size: float, speed: float) -> void:
	var smoke := CPUParticles3D.new()
	smoke.emitting = false
	smoke.one_shot = true
	smoke.explosiveness = 0.88
	smoke.amount = count
	smoke.lifetime = lifetime
	smoke.direction = axis.normalized() if not axis.is_zero_approx() else Vector3.UP
	smoke.spread = 65.0
	smoke.gravity = Vector3.UP * 2.4
	smoke.damping_min = 2.8
	smoke.damping_max = 4.5
	smoke.initial_velocity_min = speed * 0.35
	smoke.initial_velocity_max = speed
	smoke.scale_amount_min = 0.55
	smoke.scale_amount_max = 1.35
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * puff_size
	smoke.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = FIRE_SMOKE
	mat.render_priority = 0
	smoke.material_override = mat
	# R channel encodes glowing ember underlight fading out into dark charcoal smoke!
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.65, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.4, 0.1, 0.75), Color(0.55, 0.2, 0.08, 0.85),
		Color(0.08, 0.05, 0.05, 0.62), Color(0.02, 0.02, 0.02, 0.0)])
	smoke.color_ramp = ramp
	var growth := Curve.new()
	growth.add_point(Vector2(0.0, 0.52))
	growth.add_point(Vector2(0.35, 1.15))
	growth.add_point(Vector2(1.0, 1.85))
	smoke.scale_amount_curve = growth
	parent.add_child(smoke)
	smoke.global_position = point
	smoke.reset_physics_interpolation()
	smoke.finished.connect(smoke.queue_free)
	smoke.emitting = true

static func burst_embers(parent: Node, point: Vector3, axis: Vector3, count: int,
		lifetime: float, tint: Color, size: Vector2, speed: float) -> void:
	var sparks := CPUParticles3D.new()
	sparks.emitting = false
	sparks.one_shot = true
	sparks.explosiveness = 0.94
	sparks.amount = count
	sparks.lifetime = lifetime
	sparks.direction = axis.normalized() if not axis.is_zero_approx() else Vector3.UP
	sparks.spread = 58.0
	sparks.gravity = Vector3.DOWN * 3.2
	sparks.damping_min = 2.0
	sparks.damping_max = 4.2
	sparks.initial_velocity_min = speed * 0.30
	sparks.initial_velocity_max = speed
	sparks.particle_flag_align_y = true
	var mesh := QuadMesh.new()
	mesh.size = size
	sparks.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = SPARK
	mat.vertex_color_use_as_albedo = true
	sparks.material_override = mat
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 0.78, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.96, 0.74, 1.0), Color(tint, 0.95),
		Color(0.88, 0.14, 0.03, 0.68), Color(0.45, 0.04, 0.02, 0.0)])
	sparks.color_ramp = ramp
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(0.4, 0.85))
	taper.add_point(Vector2(1.0, 0.12))
	sparks.scale_amount_curve = taper
	parent.add_child(sparks)
	sparks.global_position = point
	sparks.reset_physics_interpolation()
	sparks.finished.connect(sparks.queue_free)
	sparks.emitting = true

static func fade_strength(tween: Tween, mesh: MeshInstance3D, duration: float) -> void:
	var material := mesh.material_override as ShaderMaterial
	tween.tween_method(func(value: float): material.set_shader_parameter("strength", value),
		1.0, 0.0, duration)

static func flame_quad(parent: Node3D, size: Vector2, shape: int, billboard := false, energy := 3.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	instance.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = FLAME_WAVE
	material.set_shader_parameter("shape", shape)
	material.set_shader_parameter("energy", energy)
	material.set_shader_parameter("billboard", billboard)
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance

static func smoke_particles(parent: Node3D, count: int, duration: float,
		direction: Vector3, spread: float, speed: Vector2, size: float) -> GPUParticles3D:
	var emitter := GPUParticles3D.new()
	emitter.emitting = false
	emitter.amount = count
	emitter.lifetime = duration
	emitter.randomness = 0.42
	emitter.visibility_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.direction = direction
	process.spread = spread
	process.initial_velocity_min = speed.x
	process.initial_velocity_max = speed.y
	process.gravity = Vector3(0.0, 2.0, 0.0)
	process.damping_min = 2.2
	process.damping_max = 3.8
	process.scale_min = 0.65
	process.scale_max = 1.65
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.65, 1.0])
	gradient.colors = PackedColorArray([Color(1.0, 0.35, 0.08, 0.68), Color(0.45, 0.16, 0.06, 0.80),
		Color(0.08, 0.05, 0.05, 0.56), Color(0.02, 0.02, 0.02, 0.0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	process.color_ramp = ramp
	emitter.process_material = process
	var sprite := QuadMesh.new()
	sprite.size = Vector2.ONE * size
	var material := ShaderMaterial.new()
	material.shader = FIRE_SMOKE
	material.render_priority = 0
	sprite.material = material
	emitter.draw_pass_1 = sprite
	parent.add_child(emitter)
	return emitter

static func ember_particles(parent: Node3D, count: int, duration: float, tint: Color,
		direction: Vector3, spread: float, speed: Vector2, size: float) -> GPUParticles3D:
	var emitter := GPUParticles3D.new()
	emitter.emitting = false
	emitter.amount = count
	emitter.lifetime = duration
	emitter.randomness = 0.42
	emitter.visibility_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.direction = direction
	process.spread = spread
	process.initial_velocity_min = speed.x
	process.initial_velocity_max = speed.y
	process.gravity = Vector3(0.0, 0.6, 0.0)
	process.scale_min = 0.32
	process.scale_max = 1.32
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.75, 1.0])
	gradient.colors = PackedColorArray([Color(1.0, 0.96, 0.74, 1.0), Color(tint, 0.92),
		Color(0.86, 0.12, 0.03, 0.65), Color(0.45, 0.03, 0.01, 0.0)])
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
