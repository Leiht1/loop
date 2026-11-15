extends "res://scripts/combat/dash_slash_effects.gd"

const TRAIL_LIFE := 0.32
const BLADE_TIP := Vector3(0, 1.02, 0)
var wind_layers: Array[ShaderMaterial] = []
var blade_material := ShaderMaterial.new()
var strength := 0.0
var phase := 0.0
var phase_velocity := 0.0
var last_angle := 0.0
var dust_material := ShaderMaterial.new()
var volume_material := ShaderMaterial.new()
var storm_volume: MeshInstance3D
var cutting_pose := Transform3D.IDENTITY
var flying_grit: GPUParticles3D
var storm_flash := OmniLight3D.new()
var finisher := 0.0

func _ready() -> void:
	add_child(blade_light)
	blade_light.hide()
	impact_amount = 8
	for layer in 3:
		var material := ShaderMaterial.new()
		material.shader = preload("res://assets/vfx/spin_slash/vortex.gdshader")
		material.set_shader_parameter("layer", float(layer))
		wind_layers.append(material)
		var wind := MeshInstance3D.new()
		wind.mesh = make_wind_band(layer)
		wind.material_override = material
		wind.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wind)
	blade_material.shader = preload("res://assets/vfx/spin_slash/blade_ribbon.gdshader")
	world_mesh(trail, blade_material)
	flying_grit = make_flying_grit()
	add_child(flying_grit)
	dust_material.shader = preload("res://assets/vfx/spin_slash/storm_cloud.gdshader")
	var dust := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(9, 9)
	dust.mesh = plane
	dust.position.y = 0.025
	dust.material_override = dust_material
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)
	storm_volume = MeshInstance3D.new()
	var bounds := BoxMesh.new()
	bounds.size = Vector3(6.2, 3.8, 6.2)
	storm_volume.mesh = bounds
	storm_volume.position.y = 1.9
	storm_volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	volume_material.shader = preload("res://assets/vfx/spin_slash/storm_volume.gdshader")
	volume_material.render_priority = -2
	storm_volume.material_override = volume_material
	storm_volume.hide()
	add_child(storm_volume)
	storm_flash.light_color = Color(0.35, 0.72, 1.0)
	storm_flash.omni_range = 4.0
	storm_flash.position.y = 0.85
	storm_flash.light_energy = 0.0
	add_child(storm_flash)

func make_wind_band(layer: int) -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for step in 80:
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1),
				Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			var h: float = (step + corner.x) / 80.0
			var side: float = corner.y - 0.5
			var angle := h * (TAU * 1.43 + layer * 0.40) + layer * TAU / 3.0
			var radius := 0.78 + 2.36 * pow(h, 0.92) + side * 0.55 + 0.17 * sin(angle * 1.7)
			var height := 0.24 + 4.02 * h + side * (0.24 + 0.64 * sin(h * PI))
			surface.set_uv(Vector2(h, corner.y))
			surface.add_vertex(Vector3(cos(angle) * radius, height, sin(angle) * radius))
	return surface.commit()

func update_storm(time: float, angle: float, delta: float, strike: Transform3D) -> void:
	cutting_pose = strike
	var turn := angle_difference(last_angle, angle)
	phase_velocity = turn / maxf(delta, 0.001)
	phase += turn
	last_angle = angle
	strength = smoothstep(0.08, 1.0, time) * (1.0 - smoothstep(4.0, 5.0, time))
	sweeping = strength > 0.015
	dust_material.set_shader_parameter("cast_time", time)
	volume_material.set_shader_parameter("clock", time)
	volume_material.set_shader_parameter("blade_phase", phase)
	flying_grit.emitting = strength > 0.19

func accent_finisher() -> void:
	finisher = 1.0

func stop_storm() -> void:
	finisher = 0.0
	sweeping = false
	flying_grit.emitting = false

func _process(delta: float) -> void:
	finisher = move_toward(finisher, 0.0, delta / 0.64)
	if not sweeping:
		strength = move_toward(strength, 0.0, delta * 4.0)
		phase += phase_velocity * delta
	for i in wind_layers.size():
		wind_layers[i].set_shader_parameter("phase", phase + i * 0.87)
		wind_layers[i].set_shader_parameter("intensity", strength)
	dust_material.set_shader_parameter("intensity", strength)
	volume_material.set_shader_parameter("intensity", strength)
	storm_volume.visible = strength > 0.004
	blade_material.set_shader_parameter("intensity", strength)
	blade_material.set_shader_parameter("finisher", finisher)
	storm_flash.light_energy = strength * (1.1 + 0.5 * sin(phase * 2.0) + 2.8 * finisher)
	for entry in streaks:
		entry.life -= delta
	while not streaks.is_empty() and streaks[0].life <= 0.0:
		streaks.pop_front()
	if sweeping:
		var blade := weapon.get_global_transform_interpolated()
		var tip := blade * BLADE_TIP
		if streaks.is_empty() or tip.distance_squared_to(streaks[-1].outer) > 0.00005:
			streaks.append({"inner": blade * Vector3(0, 0.24, 0), "outer": tip,
				"cut_in": cutting_pose.origin, "cut_out": cutting_pose * Vector3(0, 0.98, 0),
				"life": TRAIL_LIFE})
	trail.clear_surfaces()
	if streaks.size() < 2:
		return
	for band in 3:
		trail.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for entry in streaks:
			var age := clampf(entry.life / TRAIL_LIFE, 0.0, 1.0)
			var radial: Vector3 = (entry.cut_out - global_position) * Vector3(1, 0, 1)
			var curl := radial.normalized() * (0.31 * band + (0.80 + 0.24 * band) * (1.0 - age))
			var drop := Vector3.DOWN * (0.38 * (band - 1) + 0.22 * (1.0 - age))
			trail.surface_set_uv(Vector2(age, 0.0))
			trail.surface_add_vertex(entry.inner if band == 0 else entry.cut_in + drop)
			trail.surface_set_uv(Vector2(age, 1.0))
			trail.surface_add_vertex(entry.outer if band == 0 else entry.cut_out + curl + drop)
		trail.surface_end()

func impact(point: Vector3, forward: Vector3, sweep_direction: Vector3) -> void:
	impact_flash(point, forward)
	burst(point, sweep_direction + Vector3.UP * 0.35, impact_amount * 2,
		0.26, impact_color, Vector2(0.075, 0.25), 6.5)
	burst(point, sweep_direction + Vector3.UP * 0.52, impact_amount,
		0.17, Color(0.43, 0.93, 1.0), Vector2(0.06, 0.21), 4.0)


func make_flying_grit() -> GPUParticles3D:
	var grit := GPUParticles3D.new()
	grit.emitting = false
	grit.amount = 450
	grit.lifetime = 0.82
	grit.local_coords = true
	grit.position.y = 0.18
	grit.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 6, 10))
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	motion.emission_ring_axis = Vector3.UP
	motion.emission_ring_radius = 2.05
	motion.emission_ring_inner_radius = 0.72
	motion.emission_ring_height = 0.35
	motion.direction = Vector3.UP
	motion.spread = 33.0
	motion.initial_velocity_min = 1.5
	motion.initial_velocity_max = 4.2
	motion.gravity = Vector3.UP * 1.0
	motion.tangential_accel_min = 14.0
	motion.tangential_accel_max = 21.0
	motion.radial_accel_min = -6.0
	motion.radial_accel_max = -3.0
	motion.scale_min = 0.32
	motion.scale_max = 1.25
	motion.particle_flag_align_y = true
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.56, 1.0])
	ramp.colors = PackedColorArray([Color(0.65, 0.81, 0.94, 0), Color(0.78, 0.93, 1, 0.74),
		Color(0.48, 0.71, 0.90, 0.37), Color(0.48, 0.71, 0.90, 0)])
	var tint := GradientTexture1D.new()
	tint.gradient = ramp
	motion.color_ramp = tint
	grit.process_material = motion
	var quad := QuadMesh.new()
	quad.size = Vector2(0.055, 0.42)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.albedo_texture = SPARK
	material.vertex_color_use_as_albedo = true
	quad.material = material
	grit.draw_pass_1 = quad
	return grit