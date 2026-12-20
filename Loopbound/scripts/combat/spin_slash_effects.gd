extends "res://scripts/combat/dash_slash_effects.gd"

const TRAIL_LIFE := 0.17
const BLADE_TIP := Vector3(0, 1.02, 0)
const GROUND_RING_SHADER := preload("res://assets/vfx/spin_slash/ground_ring.gdshader")
const INK_SPLASH_SHADER := preload("res://assets/vfx/spin_slash/ink_splash.gdshader")
const INK_SLASH_MARK_SHADER := preload("res://assets/vfx/spin_slash/ink_slash_mark.gdshader")
const WIND_BLADE_SHADER := preload("res://assets/vfx/spin_slash/wind_blade.gdshader")
const SILVER_EDGE := Color(0.68, 0.76, 0.84)
const MOON_WHITE := Color(0.96, 0.99, 1.0)

var wind_layers: Array[ShaderMaterial] = []
var blade_material := ShaderMaterial.new()
var ground_ring_material := ShaderMaterial.new()
var ground_ring: MeshInstance3D
var strength := 0.0
var burst_level := 0.0
var phase := 0.0
var phase_velocity := 0.0
var last_angle := 0.0
var dust_material := ShaderMaterial.new()
var volume_material := ShaderMaterial.new()
var storm_volume: MeshInstance3D
var cutting_pose := Transform3D.IDENTITY
var flying_grit: GPUParticles3D
var ink_droplets: GPUParticles3D
var storm_flash := OmniLight3D.new()
var finisher := 0.0

var wind_blade_mesh: ArrayMesh
var wind_blade_timer := 0.0
var wind_blade_seq := 0
var active_blades: Array[Dictionary] = []

func _ready() -> void:
	add_child(blade_light)
	blade_light.hide()
	impact_amount = 10
	impact_color = Color(0.95, 0.97, 1.0, 0.96)
	wind_blade_mesh = build_wind_blade_mesh()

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

	# Single light, airy dry-brush crescent sword-wake (NO heavy double circular discs!).
	blade_material.shader = preload("res://assets/vfx/spin_slash/blade_ribbon.gdshader")
	blade_material.render_priority = 1
	world_mesh(trail, blade_material)

	# Sleek curved silver wind-razor threads sweeping around the ink funnel.
	var arc_material := ShaderMaterial.new()
	arc_material.shader = LIGHTNING_SHADER
	arc_material.set_shader_parameter("outer_color", Color(0.12, 0.16, 0.20, 1.0))
	arc_material.set_shader_parameter("mid_color", Color(0.78, 0.85, 0.92, 1.0))
	arc_material.set_shader_parameter("core_color", Color(0.98, 1.0, 1.0, 1.0))
	arc_material.render_priority = 2
	world_mesh(arcs, arc_material)

	flying_grit = make_flying_grit()
	add_child(flying_grit)

	ink_droplets = make_ink_droplets()
	add_child(ink_droplets)

	dust_material.shader = preload("res://assets/vfx/spin_slash/storm_cloud.gdshader")
	var dust := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(9, 9)
	dust.mesh = plane
	dust.position.y = 0.025
	dust.material_override = dust_material
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)

	# Light, broken ground wind-shear dry-brush arcs skimming the stones.
	ground_ring_material.shader = GROUND_RING_SHADER
	ground_ring_material.render_priority = 1
	ground_ring = MeshInstance3D.new()
	var ring_plane := PlaneMesh.new()
	ring_plane.size = Vector2(5.8, 5.8)
	ground_ring.mesh = ring_plane
	ground_ring.position.y = 0.048
	ground_ring.material_override = ground_ring_material
	ground_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground_ring.visible = false
	add_child(ground_ring)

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

	storm_flash.light_color = Color(0.86, 0.90, 0.95)
	storm_flash.omni_range = 4.6
	storm_flash.position.y = 1.05
	storm_flash.light_energy = 0.0
	add_child(storm_flash)

func _exit_tree() -> void:
	for entry in active_blades:
		if is_instance_valid(entry.node):
			entry.node.queue_free()
	active_blades.clear()

# Build a sleek 3D curved crescent wind-sickle mesh (needle tips at both ends, wide curved cutting belly).
func build_wind_blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	const SEGMENTS := 22
	const ARC_SPAN := 1.75
	for i in range(SEGMENTS + 1):
		var u := float(i) / SEGMENTS
		var a := lerpf(-ARC_SPAN * 0.5, ARC_SPAN * 0.5, u)
		var arch := sin(u * PI)
		var outer_r := 1.05 + 0.14 * arch
		var inner_r := outer_r - (0.04 + 0.42 * pow(arch, 0.85))
		var lift := 0.10 * arch
		var dir := Vector3(cos(a), 0.0, sin(a))
		# Outer razor cutting edge (UV.y = 0) and inner ink-feibai trailing edge (UV.y = 1).
		st.set_uv(Vector2(u, 0.0))
		st.add_vertex(dir * outer_r + Vector3.UP * lift)
		st.set_uv(Vector2(u, 1.0))
		st.add_vertex(dir * inner_r - Vector3.UP * (0.04 * arch))
	return st.commit()

func spawn_wind_blade(origin: Vector3, start_angle: float, height: float, start_radius: float,
		blade_scale: float, duration: float, speed_out: float, spin_rate: float,
		rise_speed: float, tilt_deg: float, energy := 3.6) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := get_parent().get_parent()
	if not is_instance_valid(host):
		return
	var node := MeshInstance3D.new()
	node.mesh = wind_blade_mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = WIND_BLADE_SHADER
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("energy", energy)
	mat.render_priority = 2
	node.material_override = mat
	host.add_child(node)
	var entry := {
		"node": node,
		"mat": mat,
		"origin": origin,
		"angle": start_angle,
		"height": height,
		"radius": start_radius,
		"scale": blade_scale,
		"age": 0.0,
		"duration": duration,
		"speed_out": speed_out,
		"spin_rate": spin_rate,
		"rise": rise_speed,
		"tilt": deg_to_rad(tilt_deg),
		"roll": deg_to_rad(randf_range(-14.0, 14.0)),
	}
	update_blade_transform(entry, 0.0)
	node.reset_physics_interpolation()
	active_blades.append(entry)

func update_blade_transform(entry: Dictionary, progress: float) -> void:
	var node: MeshInstance3D = entry.node
	var a: float = entry.angle
	var radial := Vector3(cos(a), 0.0, sin(a))
	var pos: Vector3 = entry.origin + radial * entry.radius + Vector3.UP * entry.height
	var stretch := lerpf(0.85, 1.48, smoothstep(0.0, 0.75, progress))
	var basis := Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, entry.tilt) * Basis(Vector3.FORWARD, entry.roll)
	node.global_transform = Transform3D(basis.scaled_local(Vector3(entry.scale * stretch, entry.scale, entry.scale * stretch)), pos)

func update_active_blades(delta: float) -> void:
	for i in range(active_blades.size() - 1, -1, -1):
		var entry := active_blades[i]
		entry.age += delta
		var progress: float = entry.age / entry.duration
		if progress >= 1.0 or not is_instance_valid(entry.node):
			if is_instance_valid(entry.node):
				entry.node.queue_free()
			active_blades.remove_at(i)
			continue
		entry.angle += entry.spin_rate * delta
		entry.radius += entry.speed_out * delta * (1.0 - 0.35 * progress)
		entry.height += entry.rise * delta
		entry.mat.set_shader_parameter("progress", progress)
		update_blade_transform(entry, progress)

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

func on_cast_start(origin: Vector3, _forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := get_parent().get_parent()
	if not is_instance_valid(host):
		return
	ink_burst(host, origin + Vector3.UP * 0.28, Vector3.UP, 20, 0.44, Vector2(0.06, 0.22), 5.8)
	CombatVFX.spawn_shock_ring(host, origin + Vector3.UP * 0.06, Vector3.UP,
		SILVER_EDGE, MOON_WHITE, 2.2, 0.26)

func on_burst_start(origin: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := get_parent().get_parent()
	if not is_instance_valid(host):
		return
	ink_burst(host, origin + Vector3.UP * 1.0, Vector3.UP, 28, 0.48, Vector2(0.065, 0.24), 8.2)
	for i in 4:
		var a := phase + float(i) * TAU / 4.0
		spawn_wind_blade(origin, a, 0.65 + float(i) * 0.32, 0.95, 1.15, 0.38,
			5.4, -7.2, 0.9, -20.0 + float(i) * 13.0, 4.2)

func update_storm(time: float, angle: float, delta: float, strike: Transform3D, burst_weight := 0.0) -> void:
	cutting_pose = strike
	var turn := angle_difference(last_angle, angle)
	phase_velocity = turn / maxf(delta, 0.001)
	phase += turn
	last_angle = angle
	strength = smoothstep(0.08, 1.0, time) * (1.0 - smoothstep(4.0, 5.0, time))
	burst_level = burst_weight * strength
	sweeping = strength > 0.015
	dust_material.set_shader_parameter("cast_time", time)
	volume_material.set_shader_parameter("clock", time)
	volume_material.set_shader_parameter("blade_phase", phase)
	flying_grit.emitting = strength > 0.19
	ink_droplets.emitting = strength > 0.14
	if sweeping and is_instance_valid(weapon):
		var blade := weapon.global_transform
		var tip := blade * Vector3(0, 1.24, 0)
		var cut_out := cutting_pose * Vector3(0, 1.16, 0)
		var rel := (cut_out - global_position) * Vector3(1, 0, 1)
		var cur_angle := atan2(rel.z, rel.x)
		if streaks.is_empty() or absf(angle_difference(streaks[-1].angle, cur_angle)) > 0.015 or tip.distance_squared_to(streaks[-1].outer) > 0.0004:
			streaks.append({"inner": blade * Vector3(0, 0.20, 0), "outer": tip,
				"cut_in": cutting_pose.origin, "cut_out": cut_out,
				"center": global_position, "angle": cur_angle,
				"radius_in": ((cutting_pose.origin - global_position) * Vector3(1, 0, 1)).length(),
				"radius_out": rel.length(), "y_in": cutting_pose.origin.y - global_position.y,
				"y_out": cut_out.y - global_position.y, "life": TRAIL_LIFE})
	# Tornado continuously whips tilted razor crescent wind-blades outward!
	if strength > 0.22:
		wind_blade_timer -= delta
		if wind_blade_timer <= 0.0:
			wind_blade_timer = lerpf(0.115, 0.048, burst_level)
			wind_blade_seq += 1
			var spawn_angle := phase + float(wind_blade_seq) * 2.39996 + randf_range(-0.25, 0.25)
			var h := lerpf(0.36, 2.05, fmod(float(wind_blade_seq) * 0.37, 1.0)) + randf_range(-0.12, 0.12)
			var r0 := 0.72 + h * 0.26
			var s := randf_range(0.78, 1.28) * (1.0 + 0.18 * burst_level)
			var tilt := randf_range(-26.0, 26.0)
			var speed_out := randf_range(3.6, 6.2) * (1.0 + 0.35 * burst_level)
			var spin_rate := -randf_range(5.2, 8.8) * (1.0 + 0.35 * burst_level)
			spawn_wind_blade(global_position, spawn_angle, h, r0, s,
				randf_range(0.28, 0.42), speed_out, spin_rate, randf_range(0.4, 1.3), tilt, 3.6 + 1.2 * burst_level)

func accent_finisher() -> void:
	finisher = 1.0
	if DisplayServer.get_name() == "headless":
		return
	var host := get_parent().get_parent()
	if not is_instance_valid(host):
		return
	var origin := global_position
	# Grand 360-degree burst of 8 razor ink-and-silver crescent wind-blades!
	for i in 8:
		var a := phase + float(i) * TAU / 8.0
		var h := 0.55 + float(i % 3) * 0.48
		var tilt := -22.0 + float(i % 4) * 14.0
		spawn_wind_blade(origin, a, h, 1.05, 1.38, 0.44, 6.8, -6.4, 0.85, tilt, 5.2)
	ink_burst(host, origin + Vector3.UP * 1.05, Vector3.UP, 52, 0.60, Vector2(0.075, 0.30), 11.5)
	CombatVFX.spawn_shock_ring(host, origin + Vector3.UP * 0.08, Vector3.UP,
		SILVER_EDGE, MOON_WHITE, 4.4, 0.32)
	burst(origin + Vector3.UP * 1.05, Vector3.UP, 24, 0.34,
		MOON_WHITE, Vector2(0.055, 0.36), 10.5)
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.92, 0.96, 1.0)
	flash.light_energy = 4.6
	flash.omni_range = 5.4
	host.add_child(flash)
	flash.global_position = origin + Vector3.UP * 1.1
	var fade := flash.create_tween()
	fade.tween_property(flash, "light_energy", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade.tween_callback(flash.queue_free)

func stop_storm() -> void:
	finisher = 0.0
	burst_level = 0.0
	sweeping = false
	flying_grit.emitting = false
	ink_droplets.emitting = false
	arcs.clear_surfaces()

func _process(delta: float) -> void:
	update_active_blades(delta)
	finisher = move_toward(finisher, 0.0, delta / 0.64)
	if not sweeping:
		strength = move_toward(strength, 0.0, delta * 4.0)
		burst_level = move_toward(burst_level, 0.0, delta * 6.0)
		phase += phase_velocity * delta
	for i in wind_layers.size():
		wind_layers[i].set_shader_parameter("phase", phase + i * 0.87)
		wind_layers[i].set_shader_parameter("intensity", strength)
		wind_layers[i].set_shader_parameter("burst", burst_level)
		wind_layers[i].set_shader_parameter("finisher", finisher)
	dust_material.set_shader_parameter("intensity", strength if VFXFactory.ground_dust_enabled else 0.0)
	ground_ring.visible = strength > 0.01
	if ground_ring.visible:
		ground_ring_material.set_shader_parameter("intensity", strength)
		ground_ring_material.set_shader_parameter("phase", phase)
		ground_ring_material.set_shader_parameter("burst", burst_level)
		ground_ring_material.set_shader_parameter("finisher", finisher)
	volume_material.set_shader_parameter("intensity", strength)
	volume_material.set_shader_parameter("burst", burst_level)
	volume_material.set_shader_parameter("finisher", finisher)
	storm_volume.visible = strength > 0.004
	blade_material.set_shader_parameter("intensity", strength)
	blade_material.set_shader_parameter("burst", burst_level)
	blade_material.set_shader_parameter("finisher", finisher)
	storm_flash.light_energy = strength * (0.45 + 0.40 * burst_level + 1.8 * finisher)
	for entry in streaks:
		entry.life -= delta
	while not streaks.is_empty() and streaks[0].life <= 0.0:
		streaks.pop_front()
	trail.clear_surfaces()
	draw_wind_threads(delta)
	if streaks.size() < 2:
		return
	var count := streaks.size()
	const SUBSTEPS := 4
	# Keep only band 0 (light sword tip wake) and band 1 (single slender waist crescent wake).
	for band in 2:
		trail.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for index in range(count - 1):
			for sub in range(SUBSTEPS):
				emit_spin_sample(band, index, float(sub) / SUBSTEPS)
		emit_spin_sample(band, count - 2, 1.0)
		trail.surface_end()

func emit_spin_sample(band: int, index: int, weight: float) -> void:
	var before := streaks[maxi(0, index - 1)]
	var start := streaks[index]
	var finish := streaks[index + 1]
	var after := streaks[mini(streaks.size() - 1, index + 2)]
	var age := clampf(lerpf(start.life, finish.life, weight) / TRAIL_LIFE, 0.0, 1.0)
	var inner_pos: Vector3
	var outer_pos: Vector3
	if band == 0:
		inner_pos = start.inner.cubic_interpolate(finish.inner, before.inner, after.inner, weight)
		outer_pos = start.outer.cubic_interpolate(finish.outer, before.outer, after.outer, weight)
	else:
		var theta: float = start.angle + angle_difference(start.angle, finish.angle) * weight
		var center: Vector3 = start.center.lerp(finish.center, weight)
		var radial_dir := Vector3(cos(theta), 0.0, sin(theta))
		var r_in := lerpf(start.radius_in, finish.radius_in, weight) + 0.22
		var r_out := lerpf(start.radius_out, finish.radius_out, weight)
		var y_in := lerpf(start.y_in, finish.y_in, weight)
		var y_out := lerpf(start.y_out, finish.y_out, weight)
		var burst_expand := 1.0 + 0.14 * burst_level + 0.22 * finisher
		var curl := (0.28 + 0.64 * (1.0 - age)) * burst_expand
		var wave_y := sin(theta * 2.0 + phase * 0.5) * 0.12
		inner_pos = center + radial_dir * r_in + Vector3.UP * (y_in + wave_y)
		outer_pos = center + radial_dir * (r_out + curl) + Vector3.UP * (y_out + wave_y)
	trail.surface_set_color(Color(1, 1, 1, 0.34 if band == 0 else 0.82))
	trail.surface_set_uv(Vector2(age, 0.0))
	trail.surface_add_vertex(inner_pos)
	trail.surface_set_uv(Vector2(age, 1.0))
	trail.surface_add_vertex(outer_pos)

# Smooth calligraphic silver wind-threads spiraling upward along the tornado wall.
func draw_wind_threads(delta: float) -> void:
	arcs.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	if strength < 0.22 or camera == null:
		return
	arc_clock += delta
	var strands := 3 if burst_level > 0.35 or finisher > 0.1 else 2
	arcs.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in strands:
		var base_angle := phase * 1.1 + float(strand) * TAU / float(strands)
		var base_y := 0.50 + float(strand % 3) * 0.56
		var base_r := 1.32 + 0.36 * burst_level + 0.24 * float(strand % 2)
		var prev := Vector3.ZERO
		for seg in range(13):
			var frac := float(seg) / 12.0
			var theta := base_angle + frac * (1.65 + 0.75 * burst_level)
			var r := base_r + frac * 0.32 + sin(frac * PI) * 0.14
			var y := base_y + frac * 0.72 + sin(frac * TAU) * 0.08
			var point := global_position + Vector3(cos(theta) * r, y, sin(theta) * r)
			if seg > 0:
				var w := sin(frac * PI) * (0.020 + 0.009 * burst_level + 0.012 * finisher)
				arc_segment(arcs, prev, point, camera.global_position, w, strength * 0.84)
			prev = point
	arcs.surface_end()

func spawn_ink_slash_mark(parent: Node, point: Vector3, view_forward: Vector3, sweep_dir: Vector3, scale := 1.15) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var camera := parent.get_viewport().get_camera_3d()
	var face := (camera.global_position - point).normalized() if camera != null else -view_forward.normalized()
	if face.is_zero_approx():
		face = Vector3.BACK
	var tangent := sweep_dir.slide(face)
	if tangent.length_squared() < 0.001:
		tangent = Vector3.RIGHT.slide(face)
	tangent = tangent.normalized()
	var bitangent := face.cross(tangent).normalized()
	var mesh_node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.85 * scale, 1.35 * scale)
	mesh_node.mesh = quad
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = INK_SLASH_MARK_SHADER
	mat.set_shader_parameter("progress", 0.0)
	mat.render_priority = 3
	mesh_node.material_override = mat
	parent.add_child(mesh_node)
	mesh_node.global_transform = Transform3D(Basis(tangent, bitangent, face), point + face * 0.30)
	mesh_node.reset_physics_interpolation()
	var tween := mesh_node.create_tween().set_parallel()
	tween.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.24)
	tween.tween_property(mesh_node, "scale", Vector3(1.18, 0.85, 1.0), 0.24).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(mesh_node.queue_free)

func ink_burst(parent: Node, point: Vector3, axis: Vector3, count: int, lifetime: float, size: Vector2, speed: float) -> void:
	var drops := CPUParticles3D.new()
	drops.emitting = false
	drops.one_shot = true
	drops.explosiveness = 0.94
	drops.amount = count
	drops.lifetime = lifetime
	drops.direction = axis.normalized() if not axis.is_zero_approx() else Vector3.UP
	drops.spread = 68.0
	drops.gravity = Vector3.DOWN * 9.0
	drops.initial_velocity_min = speed * 0.35
	drops.initial_velocity_max = speed
	drops.particle_flag_align_y = true
	drops.scale_amount_min = 0.38
	drops.scale_amount_max = 1.25
	var quad := QuadMesh.new()
	quad.size = size
	drops.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = INK_SPLASH_SHADER
	mat.render_priority = 2
	drops.material_override = mat
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.65, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.96), Color(1, 1, 1, 0.88), Color(1, 1, 1, 0.0)])
	drops.color_ramp = ramp
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 0.85))
	taper.add_point(Vector2(0.25, 1.15))
	taper.add_point(Vector2(1.0, 0.15))
	drops.scale_amount_curve = taper
	parent.add_child(drops)
	drops.global_position = point
	drops.reset_physics_interpolation()
	drops.finished.connect(drops.queue_free)
	drops.emitting = true

func impact(point: Vector3, forward: Vector3, sweep_direction: Vector3) -> void:
	var host := get_parent().get_parent()
	if not is_instance_valid(host):
		host = self
	var cut_dir := (sweep_direction + Vector3.UP * 0.16).normalized()
	spawn_ink_slash_mark(host, point, forward, cut_dir, 1.10 + 0.25 * finisher)
	ink_burst(host, point, sweep_direction + Vector3.UP * 0.35, 18, 0.38, Vector2(0.06, 0.22), 8.6)
	CombatVFX.spawn_shock_ring(host, point - forward * 0.08, -forward,
		SILVER_EDGE, MOON_WHITE, 1.55 + 0.40 * finisher, 0.18)
	burst(point, sweep_direction + Vector3.UP * 0.32, impact_amount + 4,
		0.22, Color(0.98, 0.99, 1.0, 0.95), Vector2(0.05, 0.26), 8.5)
	var light := OmniLight3D.new()
	light.light_color = Color(0.92, 0.96, 1.0)
	light.light_energy = 2.8 + 1.5 * finisher
	light.omni_range = 3.2
	host.add_child(light)
	light.global_position = point
	var fade := light.create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade.tween_callback(light.queue_free)

func make_ink_droplets() -> GPUParticles3D:
	var drops := GPUParticles3D.new()
	drops.emitting = false
	drops.amount = 170
	drops.lifetime = 0.72
	drops.local_coords = true
	drops.position.y = 0.25
	drops.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 6, 10))
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	motion.emission_ring_axis = Vector3.UP
	motion.emission_ring_radius = 2.15
	motion.emission_ring_inner_radius = 0.85
	motion.emission_ring_height = 0.85
	motion.direction = Vector3.UP
	motion.spread = 36.0
	motion.initial_velocity_min = 1.5
	motion.initial_velocity_max = 4.2
	motion.gravity = Vector3.DOWN * 1.4
	motion.tangential_accel_min = 18.0
	motion.tangential_accel_max = 26.0
	motion.radial_accel_min = -3.0
	motion.radial_accel_max = 2.8
	motion.scale_min = 0.28
	motion.scale_max = 1.15
	motion.particle_flag_align_y = true
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.68, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.94),
		Color(1, 1, 1, 0.84), Color(1, 1, 1, 0.0)])
	var tint := GradientTexture1D.new()
	tint.gradient = ramp
	motion.color_ramp = tint
	drops.process_material = motion
	var quad := QuadMesh.new()
	quad.size = Vector2(0.055, 0.22)
	var mat := ShaderMaterial.new()
	mat.shader = INK_SPLASH_SHADER
	mat.render_priority = 2
	quad.material = mat
	drops.draw_pass_1 = quad
	return drops

func make_flying_grit() -> GPUParticles3D:
	var grit := GPUParticles3D.new()
	grit.emitting = false
	grit.amount = 220
	grit.lifetime = 0.72
	grit.local_coords = true
	grit.position.y = 0.18
	grit.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 6, 10))
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	motion.emission_ring_axis = Vector3.UP
	motion.emission_ring_radius = 2.05
	motion.emission_ring_inner_radius = 0.80
	motion.emission_ring_height = 0.35
	motion.direction = Vector3.UP
	motion.spread = 30.0
	motion.initial_velocity_min = 1.8
	motion.initial_velocity_max = 4.6
	motion.gravity = Vector3.UP * 1.1
	motion.tangential_accel_min = 16.0
	motion.tangential_accel_max = 23.0
	motion.radial_accel_min = -6.0
	motion.radial_accel_max = -3.0
	motion.scale_min = 0.30
	motion.scale_max = 1.05
	motion.particle_flag_align_y = true
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.56, 1.0])
	ramp.colors = PackedColorArray([Color(0.84, 0.89, 0.94, 0), Color(0.95, 0.98, 1.0, 0.74),
		Color(0.64, 0.70, 0.76, 0.36), Color(0.64, 0.70, 0.76, 0)])
	var tint := GradientTexture1D.new()
	tint.gradient = ramp
	motion.color_ramp = tint
	grit.process_material = motion
	var quad := QuadMesh.new()
	quad.size = Vector2(0.036, 0.42)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.albedo_texture = SPARK
	material.vertex_color_use_as_albedo = true
	quad.material = material
	grit.draw_pass_1 = quad
	return grit
