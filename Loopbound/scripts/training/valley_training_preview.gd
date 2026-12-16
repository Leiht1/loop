extends "res://scripts/training/ruins_training.gd"

const ENV_PATH := "res://assets/environment/valley_training/"
const KIT_PATH := "res://assets/environment/jungle_court/modular-fort/"
const STONE_TEXTURES := KIT_PATH + "textures/modular_fort_01_wall_"
const FORT := preload(KIT_PATH + "modular_fort_01_1k.gltf")
const BOULDERS := preload(ENV_PATH + "rock_moss_set_01/moss_boulders.gltf")
const TARGET := preload("res://assets/environment/jungle_court/archery.glb")
const BRAZIER := preload(ENV_PATH + "AS_15_Brazier_Tall.glb")
const BANNER := preload(ENV_PATH + "AS_18_Banner_Torn.glb")
const RUBBLE := preload(ENV_PATH + "AS_21_Rubble_Pile.glb")
const ELDER := preload(ENV_PATH + "elder-canopy-tree.glb")
const FERN := preload(ENV_PATH + "emerald-fern-cluster.glb")
const TOADSTOOL := preload(ENV_PATH + "amethyst-toadstool.glb")

var terrain_noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()

func build_arena() -> void:
	rng.seed = 1193
	terrain_noise.seed = 652
	terrain_noise.frequency = 0.046
	terrain_noise.fractal_octaves = 4
	build_daylight()
	build_ground()
	add_cascade(-30.0, -57.0, -37.0, 2.15)
	add_cascade(36.5, -58.0, -36.5, 2.7)
	build_ruins()
	dress_forest()
	plant_ground_cover()
	plant_ivy_and_flowers()
	for side in [-1, 1]:
		barrier(Vector3(side * 15.0, 1.2, -0.3), Vector3(0.36, 3.0, 34.0))
		barrier(Vector3(0.0, 1.2, side * 16.4), Vector3(30.0, 3.0, 0.36))

func build_camera() -> void:
	super.build_camera()
	camera_rig.pitch.rotation_degrees.x = -6.0
	camera_rig.distance = 4.5
	camera_rig.arm.spring_length = 4.5

func build_daylight() -> void:
	var world := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var environment: Environment = world.environment if (world != null and world.environment != null) else Environment.new()
	if environment.sky == null:
		var panorama := PanoramaSkyMaterial.new()
		panorama.panorama = preload("res://assets/environment/jungle_court/alps_field_1k.hdr")
		panorama.energy_multiplier = 0.74
		environment.sky = Sky.new()
		environment.sky.sky_material = panorama
	environment.sky_rotation = Vector3(0.0, 0.65, 0.0)
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("bdcce8")
	environment.ambient_light_energy = 0.33
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.ssao_enabled = true
	environment.ssao_radius = 1.75
	environment.ssao_intensity = 1.45
	environment.fog_enabled = true
	environment.fog_sky_affect = 0.19
	environment.fog_density = 0.0038
	environment.fog_light_color = Color("759bbf")
	CombatVFX.configure_hdr_glow(environment)
	if world == null:
		world = WorldEnvironment.new()
		world.name = "WorldEnvironment"
		world.environment = environment
		add_child(world)
	else:
		world.environment = environment
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-43.0, -63.0, 0)
	sun.light_color = Color("fff0d1")
	sun.light_energy = 1.22
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 95.0
	add_child(sun)

func build_ground() -> void:
	var terrain_material := ShaderMaterial.new()
	terrain_material.shader = preload(ENV_PATH + "valley_ground.gdshader")
	terrain_material.set_shader_parameter("rock_color", preload(STONE_TEXTURES + "diff_1k.jpg"))
	make_surface("ValleyTerrain", Vector2(-155, -170), Vector2(155, 42), Vector2i(165, 130),
		terrain_height, terrain_material, true)
	var court_material := ShaderMaterial.new()
	court_material.shader = preload(ENV_PATH + "court_stone.gdshader")
	court_material.set_shader_parameter("limestone", preload(ENV_PATH + "PavingStones131_1K-JPG_Color.jpg"))
	court_material.set_shader_parameter("limestone_normal", preload(ENV_PATH + "PavingStones131_1K-JPG_NormalDX.jpg"))
	court_material.set_shader_parameter("limestone_arm", preload(ENV_PATH + "PavingStones131_1K-JPG_AmbientOcclusion.jpg"))
	make_surface("InlaidCourt", Vector2(-10, -12), Vector2(10, 11), Vector2i(78, 82),
		court_height, court_material, true)

func court_height(x: float, z: float) -> float:
	var base := 0.047 + 0.011 * sin(x * 1.6) * cos(z * 1.2)
	# Gently bevel the outer 0.75m stone rim down into the surrounding ground so there is never a collision step-up snag.
	var edge_dist := minf(10.0 - absf(x), minf(z + 12.0, 11.0 - z))
	var rim := smoothstep(0.0, 0.75, edge_dist)
	return lerpf(-0.025, base, rim)

func add_cascade(x: float, top: float, bottom: float, width: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 33:
		var progress := float(row) / 32.0
		var z := lerpf(top, bottom, progress)
		for column in 5:
			var across := float(column) / 4.0
			var x_local := x + (across - 0.5) * width * lerpf(0.8, 1.3, progress)
			x_local += 0.7 * sin(progress * 3.0)
			surface.set_uv(Vector2(across, progress))
			surface.add_vertex(Vector3(x_local, terrain_height(x_local, z) + 0.39, z + 0.24))
	for row in 32:
		for column in 4:
			var i := row * 5 + column
			for index in [i, i + 1, i + 5, i + 1, i + 6, i + 5]:
				surface.add_index(index)
	surface.generate_normals()
	var water := MeshInstance3D.new()
	water.name = "Cascade"
	water.mesh = surface.commit()
	var material := ShaderMaterial.new()
	material.shader = preload(ENV_PATH + "valley_falls.gdshader")
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

func terrain_height(x: float, z: float) -> float:
	var outside_court := maxf(absf(x) - 10.5, maxf(-z - 12.5, z - 11.5))
	var foothill := smoothstep(0.0, 14.0, outside_court)
	# Raise a gentle soil apron flush with the beveled stone court rim so walking off and back on is seamless.
	var court_apron := 1.0 - smoothstep(0.0, 4.5, maxf(outside_court, 0.0))
	var ground := -0.16 + 0.142 * court_apron + foothill * (terrain_noise.get_noise_2d(x, z) * 5.2 + 0.42)
	ground += 4.8 * exp(-pow((absf(x + 3.0) - 26.0) / 10.0, 2)) * smoothstep(-2.0, 22.0, -z)
	var distance := -z
	var left := exp(-pow((x + 35.0 + sin(z * 0.035) * 9.0) / 21.0, 4))
	var right := exp(-pow((x - 43.0 + sin(z * 0.047) * 8.0) / 24.0, 4))
	var front := smoothstep(35.0, 56.0, distance + terrain_noise.get_noise_2d(x * 1.5, 14.0) * 18.0)
	var spine := 22.0 + 10.0 * terrain_noise.get_noise_2d(x * 1.2, z * 0.7)
	var far_ridge := 37.0 * smoothstep(87.0, 132.0, distance)
	far_ridge *= 0.53 + 0.36 * sin(x * 0.037 + 0.4) + 0.15 * cos(x * 0.19)
	return ground + front * (left + right * 1.12) * spine + far_ridge

func make_surface(label: String, low: Vector2, high: Vector2, count: Vector2i,
		height: Callable, material: Material, collidable: bool) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(count.y + 1):
		for column in range(count.x + 1):
			var uv := Vector2(float(column) / count.x, float(row) / count.y)
			var p := low + (high - low) * uv
			surface.set_uv(p)
			surface.add_vertex(Vector3(p.x, height.call(p.x, p.y), p.y))
	for row in range(count.y):
		for column in range(count.x):
			var i := row * (count.x + 1) + column
			var next := i + count.x + 1
			for index in [i, i + 1, next, i + 1, next + 1, next]:
				surface.add_index(index)
	surface.generate_normals()
	surface.generate_tangents()
	var surface_instance := MeshInstance3D.new()
	surface_instance.name = label
	surface_instance.mesh = surface.commit()
	surface_instance.material_override = material
	add_child(surface_instance)
	if collidable:
		surface_instance.create_trimesh_collision()

func place_module(kit: Node3D, suffix: String, at: Vector3, yaw: float,
		size: Vector3, solid := false) -> void:
	var source := kit.find_child("*" + suffix, true, false) as Node3D
	if source == null:
		push_error("Missing valley environment module: " + suffix)
		return
	var item := source.duplicate() as Node3D
	item.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)).scaled_local(size), at)
	add_child(item)
	if solid and item is MeshInstance3D:
		item.create_trimesh_collision()

func build_ruins() -> void:
	var masonry := FORT.instantiate() as Node3D
	place_module(masonry, "wall_thin_gate_01", Vector3(-3.71, 0.01, -12.3), 90, Vector3.ONE, true)
	place_module(masonry, "wall_thick_end_01", Vector3(-8.7, -0.16, -12.55), 74, Vector3(0.68, 0.48, 0.73), true)
	place_module(masonry, "wall_thick_end_02", Vector3(5.7, -0.13, -12.72), 92, Vector3(0.68, 0.44, 0.62), true)
	place_module(masonry, "wall_thin_straight_02", Vector3(10.05, -0.12, -10.35), 18, Vector3(0.92, 0.48, 0.62), true)
	place_module(masonry, "wall_thin_corner_03", Vector3(-12.0, -0.15, -7.6), -55, Vector3(0.65, 0.32, 0.82), true)
	place_module(masonry, "wall_thin_gate_01", Vector3(18.0, terrain_height(18.0, -69.0), -69.0),
		87, Vector3.ONE * 0.84)
	place_module(masonry, "wall_thin_straight_03", Vector3(26.0, terrain_height(26.0, -69.0), -69.0),
		66, Vector3(0.8, 0.66, 0.76))
	place_module(masonry, "wall_thin_corner_01", Vector3(-28.5, terrain_height(-28.5, -62.0), -62.0),
		96, Vector3(0.78, 0.72, 0.76))
	masonry.free()
	decorate(BANNER, Vector3(-4.85, 0.05, -11.4), -14, 1.45)
	decorate(BANNER, Vector3(4.05, 0.05, -11.72), 12, 1.27)
	decorate(BRAZIER, Vector3(-4.85, 0.06, -10.78), 12, 1.0)
	decorate(BRAZIER, Vector3(4.06, 0.06, -10.91), 28, 1.0)
	decorate(TARGET, Vector3(8.1, 0.06, -1.45), -20, 1.12)
	decorate(RUBBLE, Vector3(-9.75, 0.04, -7.2), 90, 1.15)
	decorate(RUBBLE, Vector3(9.0, 0.02, -8.75), 232, 1.37)

func decorate(asset: PackedScene, at: Vector3, yaw: float, size: float) -> void:
	var decor := asset.instantiate() as Node3D
	decor.position = at
	decor.rotation_degrees.y = yaw
	decor.scale = Vector3.ONE * size
	add_child(decor)
	var finishes: Dictionary[String, StandardMaterial3D] = {}
	for node in decor.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		for surface in part.mesh.get_surface_count():
			var original := part.get_active_material(surface) as StandardMaterial3D
			if not original:
				continue
			var key := original.resource_name
			if asset == TARGET:
				key = "vertex-painted wood and straw"
			if not finishes.has(key):
				finishes[key] = decor_finish(original, key)
			part.set_surface_override_material(surface, finishes[key])
		if asset == TARGET:
			part.create_trimesh_collision()

func decor_finish(original: StandardMaterial3D, key: String) -> StandardMaterial3D:
	var material := original.duplicate() as StandardMaterial3D
	if key == "vertex-painted wood and straw":
		material.vertex_color_use_as_albedo = true
		material.roughness = 0.89
	elif "basalt" in key or "ash" in key:
		material.albedo_color = Color("8a8275")
		material.albedo_texture = preload(STONE_TEXTURES + "diff_1k.jpg")
		material.roughness = 0.9
	elif "bronze" in key:
		material.albedo_color = Color("93713e")
		material.metallic = 0.73
		material.roughness = 0.51
	elif "cloth" in key:
		material.albedo_color = Color("274462")
		material.roughness = 0.88
	elif "ember" in key or "hot core" in key:
		material.emission_energy_multiplier = 1.35
	return material

func dress_forest() -> void:
	var boulders := BOULDERS.instantiate() as Node3D
	for i in 18:
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Vector2(side * rng.randf_range(10.15, 16.5), rng.randf_range(-16.5, 13.0))
		plant(boulders, "rock0" + str(i % 6 + 1), at, rng.randf_range(0.36, 1.2), true)
	boulders.free()
	var canopy_positions := [
		Vector3(-10.7, 1.42, 2.4), Vector3(12.2, 1.08, 5.4), Vector3(-13.3, 0.9, -3.5),
		Vector3(13.5, 1.1, -5.2), Vector3(-15.3, 1.06, -10.8), Vector3(14.7, 0.83, -14.3),
		Vector3(-8.1, 0.82, -17.5), Vector3(8.65, 0.85, -18.2), Vector3(-3.6, 0.68, -23.2),
		Vector3(17.8, 1.14, -22.9), Vector3(-21.3, 1.02, -18.3), Vector3(23.6, 0.84, -14.3),
		Vector3(-19.9, 0.86, 0.2), Vector3(21.3, 0.98, 1.8), Vector3(2.5, 0.72, -27.3),
	]
	for tree in canopy_positions:
		var at := Vector2(tree.x, tree.z)
		place_forest_prop(ELDER, at, tree.y, true)
	for i in 31:
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Vector2(side * rng.randf_range(10.6, 42.0), rng.randf_range(-42.0, -16.2))
		place_forest_prop(ELDER, at, rng.randf_range(0.52, 1.05))
	for i in 64:
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Vector2(side * rng.randf_range(10.05, 16.1), rng.randf_range(-17.8, 13.3))
		place_forest_prop(FERN, at, rng.randf_range(0.52, 1.15))
	for at in [Vector2(-10.2, 5.5), Vector2(10.6, 6.9), Vector2(-11.3, -6.1), Vector2(10.5, -8.9)]:
		place_forest_prop(TOADSTOOL, at, rng.randf_range(0.65, 1.1))

func plant(kit: Node3D, suffix: String, at: Vector2, size: float, solid := false) -> void:
	place_module(kit, suffix, Vector3(at.x, terrain_height(at.x, at.y) - 0.04, at.y),
		rng.randf_range(0, 360), Vector3.ONE * size, solid)

func place_forest_prop(asset: PackedScene, at: Vector2, size: float, solid := false) -> void:
	prop(asset, Vector3(at.x, terrain_height(at.x, at.y) - 0.025, at.y),
		rng.randf_range(0, 360), size, solid)

func plant_ground_cover() -> void:
	var blades := SurfaceTool.new()
	blades.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 7:
		var angle := float(blade) * 2.4
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var across := out.cross(Vector3.UP)
		var height := rng.randf_range(0.24, 0.48)
		var origin := out * rng.randf_range(0.02, 0.12)
		var first := blade * 8
		for step in 4:
			var t := float(step) / 3.0
			var center := origin + Vector3.UP * height * t + out * t * t * height * 0.48
			var width := 0.044 * (1.0 - t * 0.96)
			for edge in [-1.0, 1.0]:
				blades.set_uv(Vector2((edge + 1.0) * 0.5, t))
				blades.add_vertex(center + across * width * edge)
		for step in 3:
			var i := first + step * 2
			for vertex in [i, i + 1, i + 2, i + 1, i + 3, i + 2]:
				blades.add_index(vertex)
	blades.generate_normals()
	var grass_material := ShaderMaterial.new()
	grass_material.shader = preload(ENV_PATH + "valley_grass.gdshader")
	var grass := MultiMesh.new()
	grass.transform_format = MultiMesh.TRANSFORM_3D
	grass.use_colors = true
	grass.mesh = blades.commit()
	grass.instance_count = 3200
	for i in grass.instance_count:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := rng.randf_range(-25.5, 17.0)
		var x := side * (10.04 + pow(rng.randf(), 2.25) * 19.6)
		if i % 8 == 0:
			x = rng.randf_range(-21.0, 21.0)
			z = -12.15 - pow(rng.randf(), 1.8) * 12.0
		var scale := rng.randf_range(0.57, 1.55)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(Vector3.ONE * scale)
		grass.set_instance_transform(i, Transform3D(basis, Vector3(x, terrain_height(x, z) - 0.04, z)))
		grass.set_instance_color(i, Color(rng.randf_range(0.74, 1.06), rng.randf_range(0.78, 1.10), 0.73))
	var meadow := MultiMeshInstance3D.new()
	meadow.name = "Meadow"
	meadow.multimesh = grass
	meadow.material_override = grass_material
	meadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(meadow)

func plant_ivy_and_flowers() -> void:
	var foliage := SurfaceTool.new()
	foliage.begin(Mesh.PRIMITIVE_TRIANGLES)
	for patch in [Vector3(-2.40, 6.75, -12.15), Vector3(2.27, 6.53, -12.15),
			Vector3(-6.84, 2.18, -11.94), Vector3(7.20, 2.42, -12.02)]:
		for stem in 11:
			var reach := rng.randf_range(0.62, 2.20)
			var start: Vector3 = patch + Vector3(rng.randf_range(-0.40, 0.40), rng.randf_range(-0.20, 0.20), 0.0)
			for step in 10:
				var fraction := float(step) / 10.0
				var center := start + Vector3(sin(fraction * 5.0 + stem) * 0.17, -reach * fraction, 0.06)
				var shade := Color("254217").lerp(Color("8ea83c"), rng.randf_range(0.12, 0.86))
				var up := Vector3(rng.randf_range(-0.62, 0.62), 1.0, rng.randf_range(-0.3, 0.3)).normalized()
				botanical_leaf(foliage, center, up, Vector3.BACK, rng.randf_range(0.08, 0.19), shade)
	for cluster in [Vector2(-10.35, 7.3), Vector2(-10.0, 2.0), Vector2(10.25, 7.6),
			Vector2(10.2, -3.65), Vector2(-9.82, -8.7), Vector2(8.42, -11.65)]:
		for sprig in 34:
			var at: Vector2 = cluster + Vector2(rng.randf_range(-0.7, 0.7), rng.randf_range(-1.2, 1.2))
			var base := Vector3(at.x, maxf(0.02, terrain_height(at.x, at.y)), at.y)
			var blossom := base + Vector3.UP * rng.randf_range(0.15, 0.43)
			var tint := Color("d6b6fa") if sprig % 4 == 0 else Color("fff4cf")
			botanical_leaf(foliage, (base + blossom) * 0.5, Vector3.UP, Vector3.FORWARD,
				(blossom.y - base.y) * 0.6, Color("537b27"), 0.10)
			for petal in 5:
				var angle := float(petal) * TAU / 5.0
				var ray := Vector3(cos(angle), 0.31, sin(angle)).normalized()
				botanical_leaf(foliage, blossom + ray * 0.036, ray, Vector3.UP, 0.047, tint)
			botanical_leaf(foliage, blossom + Vector3.UP * 0.016, Vector3.RIGHT, Vector3.UP,
				0.027, Color("dca038"), 0.78)
	foliage.generate_normals()
	var plants := MeshInstance3D.new()
	plants.name = "IvyAndWildflowers"
	plants.mesh = foliage.commit()
	var greens := StandardMaterial3D.new()
	greens.vertex_color_use_as_albedo = true
	greens.cull_mode = BaseMaterial3D.CULL_DISABLED
	greens.roughness = 0.87
	plants.material_override = greens
	add_child(plants)

func botanical_leaf(surface: SurfaceTool, center: Vector3, direction: Vector3, normal: Vector3,
		size: float, tint: Color, spread := 0.52) -> void:
	var across := direction.cross(normal).normalized()
	var tip := center + direction * size
	var foot := center - direction * size * 0.75
	var ridge := center + normal * size * 0.23
	var left := center - across * size * spread
	var right := center + across * size * spread
	for point in [foot, left, ridge, left, tip, ridge, tip, right, ridge, right, foot, ridge]:
		surface.set_color(tint if point != ridge else tint.lightened(0.12))
		surface.add_vertex(point)


