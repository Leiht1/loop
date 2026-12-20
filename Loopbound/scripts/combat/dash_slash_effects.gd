extends Node3D

const TRAIL_LIFETIME := 0.36
const SPARK := preload("res://assets/vfx/dash_slash/spark_01.png")
const DARK_RIBBON_SHADER := preload("res://assets/vfx/common/dark_ribbon.gdshader")
const DASH_CONE_SHADER := preload("res://assets/vfx/dash_slash/dash_cone.gdshader")
const GROUND_SCAR_SHADER := preload("res://assets/vfx/dash_slash/ground_scar.gdshader")
const LIGHTNING_SHADER := preload("res://assets/vfx/dash_slash/lightning_filament.gdshader")

@export var wake_amount := 36
@export var impact_amount := 22
@export var wake_color := Color(0.32, 0.90, 1.0, 0.85)
@export var impact_color := Color(1.0, 0.78, 0.36, 0.98)

var wake: CPUParticles3D
var ground_wake: CPUParticles3D
var dash_cone: MeshInstance3D
var dash_cone_mat := ShaderMaterial.new()
var cone_energy := 0.0
var dashing := false
var dash_dir := Vector3.FORWARD
var weapon: Node3D
var charged := false
var sweeping := false
var trail := ImmediateMesh.new()
var dark_trail := ImmediateMesh.new()
var arcs := ImmediateMesh.new()
var streaks: Array[Dictionary] = []
var blade_light := OmniLight3D.new()
var arc_clock := 0.0

func _ready() -> void:
	wake = particles(wake_amount, 0.24, wake_color, Vector2(0.08, 0.42))
	wake.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	wake.emission_box_extents = Vector3(0.32, 0.44, 0.20)
	wake.spread = 16.0
	wake.particle_flag_align_y = true
	wake.initial_velocity_min = 3.2
	wake.initial_velocity_max = 7.5
	add_child(wake)

	ground_wake = particles(64, 0.62, Color(1, 1, 1, 0.88), Vector2(0.92, 0.48))
	var dust_material := ShaderMaterial.new()
	dust_material.shader = preload("res://assets/vfx/dash_slash/ground_dust.gdshader")
	ground_wake.material_override = dust_material
	ground_wake.scale_amount_min = 0.65
	ground_wake.scale_amount_max = 1.35
	var expansion := Curve.new()
	expansion.max_value = 2.1
	expansion.add_point(Vector2(0, 0.48))
	expansion.add_point(Vector2(0.34, 1.32))
	expansion.add_point(Vector2(1, 1.9))
	ground_wake.scale_amount_curve = expansion
	var density := Gradient.new()
	density.offsets = PackedFloat32Array([0.0, 0.15, 0.50, 1.0])
	density.colors = PackedColorArray([Color(1, 1, 1, 0.28), Color(1, 1, 1, 0.92), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	ground_wake.color_ramp = density
	ground_wake.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ground_wake.emission_box_extents = Vector3(0.28, 0.025, 0.18)
	ground_wake.spread = 26.0
	ground_wake.gravity = Vector3.UP * 0.42
	ground_wake.damping_min = 1.7
	ground_wake.damping_max = 2.6
	ground_wake.initial_velocity_min = 0.7
	ground_wake.initial_velocity_max = 2.8
	add_child(ground_wake)

	# High-speed sonic dash cone enveloping the player during travel.
	dash_cone = MeshInstance3D.new()
	dash_cone.mesh = build_dash_cone_mesh()
	dash_cone_mat.shader = DASH_CONE_SHADER
	dash_cone_mat.set_shader_parameter("intensity", 0.0)
	dash_cone.material_override = dash_cone_mat
	dash_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dash_cone.visible = false
	add_child(dash_cone)
	dash_cone.top_level = true

	# Dual-layer slash ribbon: dark ink-indigo silhouette underlay + HDR thunder-cyan plasma top.
	var dark_mat := ShaderMaterial.new()
	dark_mat.shader = DARK_RIBBON_SHADER
	dark_mat.set_shader_parameter("ink_color", Color(0.01, 0.025, 0.10))
	dark_mat.set_shader_parameter("rim_tint", Color(0.08, 0.34, 0.88))
	dark_mat.set_shader_parameter("opacity", 0.88)
	dark_mat.render_priority = 0
	world_mesh(dark_trail, dark_mat)

	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/vfx/dash_slash/ion_ribbon.gdshader")
	material.render_priority = 1
	world_mesh(trail, material)

	var arc_material := ShaderMaterial.new()
	arc_material.shader = LIGHTNING_SHADER
	arc_material.render_priority = 2
	world_mesh(arcs, arc_material)

	blade_light.light_color = Color(0.22, 0.72, 1.0)
	blade_light.omni_range = 3.2
	blade_light.visible = false
	add_child(blade_light)

func build_dash_cone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RINGS := 10
	const SEGMENTS := 24
	const LENGTH := 2.15
	for r in range(RINGS + 1):
		var v := float(r) / RINGS
		var radius := lerpf(0.08, 0.62, pow(v, 0.68))
		var z := lerpf(-0.62, LENGTH - 0.62, v)
		for s in range(SEGMENTS + 1):
			var u := float(s) / SEGMENTS
			var angle := u * TAU
			var pos := Vector3(cos(angle) * radius, sin(angle) * radius * 0.92, z)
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

func world_mesh(mesh: Mesh, material: Material) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	visual.top_level = true
	visual.global_transform = Transform3D.IDENTITY

func on_cast_start(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := get_parent().get_parent()
	if not is_instance_valid(host):
		return
	# Crisp thunder-cyan ground launch ring at the ranger's feet.
	CombatVFX.spawn_shock_ring(host, origin + Vector3.UP * 0.06, Vector3.UP,
		Color(0.18, 0.86, 1.0), Color(0.88, 0.98, 1.0), 2.15, 0.22)
	burst(origin + Vector3.UP * 0.15, -forward + Vector3.UP * 0.45, 16, 0.24,
		Color(0.32, 0.92, 1.0), Vector2(0.06, 0.30), 6.5)

func spawn_ground_scar(start_pos: Vector3, end_pos: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := get_parent().get_parent()
	if not is_instance_valid(host):
		return
	var span := start_pos.distance_to(end_pos)
	if span < 0.4:
		return
	var scar := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.95, span + 0.8)
	scar.mesh = plane
	scar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SCAR_SHADER
	mat.set_shader_parameter("glow_color", Color(0.20, 0.88, 1.0))
	mat.set_shader_parameter("progress", 0.0)
	scar.material_override = mat
	host.add_child(scar)
	var mid := (start_pos + end_pos) * 0.5
	mid.y = maxf(start_pos.y, end_pos.y) + 0.035
	var flat_dir := Vector3(forward.x, 0.0, forward.z).normalized()
	scar.global_transform = Transform3D(Basis(Vector3.UP, atan2(-flat_dir.x, -flat_dir.z)), mid)
	scar.reset_physics_interpolation()
	var tween := scar.create_tween()
	tween.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.95)
	tween.tween_callback(scar.queue_free)

func update_blade(charge: bool, sweep: bool) -> void:
	charged = charge
	sweeping = sweep

func _process(delta: float) -> void:
	if not is_instance_valid(weapon):
		return
	var blade := weapon.get_global_transform_interpolated()
	cone_energy = move_toward(cone_energy, 1.35 if dashing else 0.0, delta * (18.0 if dashing else 9.5))
	dash_cone.visible = cone_energy > 0.02
	if dash_cone.visible:
		dash_cone_mat.set_shader_parameter("intensity", cone_energy)
		var origin := global_position + Vector3.UP * 0.95
		dash_cone.look_at_from_position(origin, origin + dash_dir, Vector3.UP)
		dash_cone.scale = Vector3(1.0, 1.0, lerpf(0.7, 1.15, clampf(cone_energy, 0.0, 1.0)))
	for entry in streaks:
		entry.life -= delta
	while not streaks.is_empty() and streaks[0].life <= 0.0:
		streaks.pop_front()
	trail.clear_surfaces()
	dark_trail.clear_surfaces()
	if streaks.size() > 1:
		draw_ribbon_mesh(dark_trail, false)
		draw_ribbon_mesh(trail, true)
	draw_lightning(blade, delta)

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

func sample_sweep(step_time: float, forward: Vector3) -> void:
	if not sweeping or step_time <= 0.0:
		return
	var blade := weapon.global_transform
	# Extend outer edge beyond physical steel tip for wide sword-qi arc presence.
	var tip := blade * Vector3(0, 1.42, 0)
	var inner := blade * Vector3(0, 0.16, 0)
	if streaks.is_empty() or tip.distance_squared_to(streaks[-1].outer) > 0.0001:
		streaks.append({"inner": inner, "outer": tip, "life": TRAIL_LIFETIME, "forward": forward})

func draw_sweep_sample(mesh: ImmediateMesh, index: int, weight: float, along_u: float, bright: bool) -> void:
	var before := streaks[maxi(0, index - 1)]
	var start := streaks[index]
	var finish := streaks[index + 1]
	var after := streaks[mini(streaks.size() - 1, index + 2)]
	var life := clampf(lerpf(start.life, finish.life, weight) / TRAIL_LIFETIME, 0.0, 1.0)
	var strength := pow(life, 1.2)
	var expand := 0.36 * (1.0 - smoothstep(0.0, 1.0, life))
	var offset: Vector3 = start.forward * expand + (Vector3.ZERO if bright else Vector3.DOWN * 0.03)
	var outer: Vector3 = start.outer.cubic_interpolate(finish.outer, before.outer, after.outer, weight)
	var inner: Vector3 = start.inner.cubic_interpolate(finish.inner, before.inner, after.inner, weight)
	if not bright:
		# Slightly broader dark silhouette frame behind the HDR plasma blade.
		var span_dir := (outer - inner).normalized()
		outer += span_dir * 0.10
		inner -= span_dir * 0.04
	mesh.surface_set_color(Color(1, 1, 1, strength))
	mesh.surface_set_uv(Vector2(along_u, 0.0))
	mesh.surface_add_vertex(inner + offset)
	mesh.surface_set_uv(Vector2(along_u, 1.0))
	mesh.surface_add_vertex(outer + offset)

func draw_lightning(blade: Transform3D, delta: float) -> void:
	arcs.clear_surfaces()
	blade_light.visible = charged or sweeping
	var camera := get_viewport().get_camera_3d()
	if not blade_light.visible or camera == null:
		return
	arc_clock += delta
	var tick := floorf(arc_clock * 46.0)
	var flicker := 0.68 + 0.32 * absf(sin(tick * 2.13))
	blade_light.global_position = blade * Vector3(0, 0.65, 0)
	blade_light.light_energy = flicker * (3.6 if sweeping else 1.8)
	arcs.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var strands := 3 if sweeping else 2
	for strand in strands:
		var previous := blade * Vector3(0, 0.16, 0)
		for segment in range(1, 13):
			var phase := segment / 12.0
			var seed := segment * 13.37 + strand * 31.7 + tick * 6.19
			var envelope := sin(phase * PI) * (0.125 if sweeping else 0.085)
			var point := blade * Vector3(sin(seed) * envelope, lerpf(0.16, 1.14, phase),
				cos(seed * 1.73) * envelope)
			var w := (0.036 if strand == 0 else (0.022 if strand == 1 else 0.015))
			arc_segment(arcs, previous, point, camera.global_position, w, flicker)
			if strand == 0 and segment in [4, 8, 10]:
				var fork := blade.basis * Vector3(sin(seed * 0.77) * 0.24, 0.13, cos(seed * 1.1) * 0.16)
				var elbow := point + fork * 0.52 + blade.basis.x * 0.04
				arc_segment(arcs, point, elbow, camera.global_position, 0.017, flicker * 0.80)
				arc_segment(arcs, elbow, point + fork, camera.global_position, 0.010, flicker * 0.45)
			previous = point
	arcs.surface_end()

static func arc_segment(mesh: ImmediateMesh, from: Vector3, to: Vector3, eye: Vector3, width: float, strength: float) -> void:
	var side := (to - from).cross(eye - (from + to) * 0.5)
	if side.length_squared() < 0.000001:
		return
	side = side.normalized() * width
	mesh.surface_set_color(Color(1, 1, 1, strength))
	for corner in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(1, 0)]:
		mesh.surface_set_uv(corner)
		mesh.surface_add_vertex(from.lerp(to, corner.x) + side * (corner.y * 2.0 - 1.0))

func set_wake(forward: Vector3, emitting: bool) -> void:
	dashing = emitting
	if not forward.is_zero_approx():
		dash_dir = forward.normalized()
	wake.global_position = global_position - forward * 0.22 + Vector3.UP * 0.78
	wake.direction = -forward
	wake.emitting = emitting
	ground_wake.global_position = global_position - forward * 0.34 + Vector3.UP * 0.18
	ground_wake.direction = (-forward + Vector3.UP * 0.19).normalized()
	ground_wake.emitting = emitting and VFXFactory.ground_dust_enabled

func impact(point: Vector3, forward: Vector3, sweep_direction: Vector3) -> void:
	var host := get_parent().get_parent()
	if not is_instance_valid(host):
		host = self
	# 1. Razor-sharp HDR horizontal-diagonal slash-cut flare matching the cross-body sweep!
	var right_axis := forward.cross(Vector3.UP).normalized()
	var cut_dir := (right_axis + Vector3.UP * 0.24 + sweep_direction * 0.35).normalized()
	CombatVFX.spawn_slash_mark(host, point, forward, cut_dir,
		Color(1.0, 0.98, 0.92), Color(0.16, 0.88, 1.0), 1.38, 0.24)
	# 2. Dual thunder shock rings (impact plane + horizontal ground wave).
	CombatVFX.spawn_shock_ring(host, point - forward * 0.08, -forward,
		Color(0.18, 0.86, 1.0), Color(1.0, 0.92, 0.74), 2.35, 0.26)
	CombatVFX.spawn_shock_ring(host, Vector3(point.x, global_position.y + 0.08, point.z), Vector3.UP,
		Color(0.14, 0.72, 1.0), Color(0.75, 0.96, 1.0), 2.85, 0.32)
	# 3. Radial crackling lightning bolts exploding out from the hit point.
	spawn_impact_lightning(host, point, sweep_direction)
	# 4. Warm gold metal sparks + electric cyan plasma shards (cold/warm contrast).
	burst(point, sweep_direction + Vector3.UP * 0.30, impact_amount * 2, 0.34, impact_color, Vector2(0.08, 0.42), 11.0)
	burst(point, -forward + Vector3.UP * 0.28, impact_amount + 8, 0.25, Color(0.42, 0.94, 1.0), Vector2(0.10, 0.34), 7.8)
	burst(point, sweep_direction * 0.45 + Vector3.UP, impact_amount / 2, 0.44, Color(1.0, 0.50, 0.18), Vector2(0.06, 0.16), 4.4)
	var light := OmniLight3D.new()
	light.light_color = Color(0.42, 0.88, 1.0)
	light.light_energy = 6.2
	light.omni_range = 4.2
	host.add_child(light)
	light.global_position = point
	var fade := light.create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade.tween_callback(light.queue_free)

func spawn_impact_lightning(host: Node, point: Vector3, sweep_dir: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var mesh := ImmediateMesh.new()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = LIGHTNING_SHADER
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(node)
	node.global_transform = Transform3D.IDENTITY
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var basis := Basis.looking_at(sweep_dir.normalized() if not sweep_dir.is_zero_approx() else Vector3.RIGHT, Vector3.UP)
	for bolt in 6:
		var angle := float(bolt) * TAU / 6.0 + randf_range(-0.25, 0.25)
		var dir := (basis.x * cos(angle) + basis.y * sin(angle) + basis.z * randf_range(-0.4, 0.6)).normalized()
		var length := randf_range(0.85, 1.45)
		var prev := point
		for seg in range(1, 6):
			var frac := float(seg) / 5.0
			var jitter := Vector3(randf_range(-0.18, 0.18), randf_range(-0.18, 0.18), randf_range(-0.18, 0.18)) * sin(frac * PI)
			var next_p := point + dir * (length * frac) + jitter
			arc_segment(mesh, prev, next_p, camera.global_position, lerpf(0.036, 0.010, frac), 1.0)
			prev = next_p
	mesh.surface_end()
	var fade := node.create_tween()
	fade.tween_interval(0.11)
	fade.tween_property(node, "scale", Vector3.ONE * 1.12, 0.06)
	fade.tween_callback(node.queue_free)

func impact_flash(point: Vector3, forward: Vector3) -> void:
	var host := get_parent().get_parent()
	if not is_instance_valid(host):
		host = self
	CombatVFX.spawn_shock_ring(host, point - forward * 0.08, -forward,
		Color(0.24, 0.86, 1.0), Color(1.0, 0.92, 0.72), 1.95, 0.23)

func burst(point: Vector3, axis: Vector3, count: int, lifetime: float, tint: Color, size: Vector2, speed: float) -> void:
	var sparks := particles(count, lifetime, tint, size)
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.direction = axis.normalized()
	sparks.spread = 42.0
	sparks.gravity = Vector3.DOWN * 7.5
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
