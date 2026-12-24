extends Node3D

const SIGIL_SHADER := preload("res://assets/vfx/frost_sword_rain/frost_sigil.gdshader")
const SWORD_SHADER := preload("res://assets/vfx/frost_sword_rain/ice_crystal_sword.gdshader")
const PILLAR_SHADER := preload("res://assets/vfx/frost_sword_rain/frost_pillar.gdshader")
const SHOCK_SHADER := preload("res://assets/vfx/frost_sword_rain/frost_shockwave.gdshader")
const FLAKE_SHADER := preload("res://assets/vfx/frost_sword_rain/frost_flake.gdshader")
const BLAST_SHADER := preload("res://assets/vfx/frost_sword_rain/frost_ice_blast.gdshader")
const RESONATE_SHADER := preload("res://assets/vfx/common/hit_flash.gdshader")
const PLASMA_SHADER := preload("res://assets/vfx/energy_thrust/plasma.gdshader")
const PLUNGE_CONE_SHADER := preload("res://assets/vfx/dash_slash/dash_cone.gdshader")
const GIANT_SWORD_SCENE := preload("res://assets/weapons/frost_jian_giant.glb")
const RAIN_SWORD_SCENE := preload("res://assets/weapons/frost_jian_rain_lod.glb")
const HIT_SOUND := preload("res://assets/animations/sword_hit.wav")

const TOTAL_SWORDS := 68
const DOMAIN_RADIUS := 6.6
const RAIN_START := 0.68
const COLOSSAL_APPEAR := 2.18
const COLOSSAL_DROP_START := 2.66
const COLOSSAL_IMPACT := 2.80
const DETONATE_TIME := 3.45
const TOTAL_DURATION := 4.40

var weapon: Node3D
var domain_root: Node3D
var domain_center := Vector3.ZERO
var active_domain := false

var ground_sigil_mat: ShaderMaterial
var sky_sigil_mat: ShaderMaterial
var sword_mat: ShaderMaterial
var colossal_mat: ShaderMaterial
var sword_resonate_overlay: ShaderMaterial
var colossal_resonate_overlay: ShaderMaterial
var spike_mat: ShaderMaterial
var shard_mat: ShaderMaterial
var pillar_mesh: MeshInstance3D
var pillar_mat: ShaderMaterial
var blast_dome: MeshInstance3D
var blast_dome_mat: ShaderMaterial
var colossal_node: Node3D
var cached_colossal_rig: Node3D
var colossal_plunge_cone: MeshInstance3D
var colossal_plunge_mat: ShaderMaterial
var colossal_lock_beam: MeshInstance3D
var colossal_lock_mat: StandardMaterial3D
var slam_flash_pillar: MeshInstance3D
var slam_flash_mat: StandardMaterial3D
var held_sword_overlay: ShaderMaterial
var held_blade_vfx: Node3D
var held_blade_light: OmniLight3D
var held_blade_sheath_mat: StandardMaterial3D
var held_tip_flare: MeshInstance3D
var held_tip_flare_mat: ShaderMaterial
var held_blade_motes: GPUParticles3D
var held_weapon_meshes: Array[MeshInstance3D] = []
var colossal_impacted := false
var detonated := false
var sword_entries: Array = []
var perimeter_spikes: Array = []
var lotus_spikes: Array = []
var domain_light: OmniLight3D
var sky_light: OmniLight3D
var snow_particles: GPUParticles3D
var sword_blade_mesh: Mesh
var spike_prism_mesh: ArrayMesh
var ice_chunk_mesh: ArrayMesh
var trail_quad_mesh: QuadMesh
var trail_mat: StandardMaterial3D
var audio_pool: Array[AudioStreamPlayer] = []
var audio_cursor := 0
var last_sword_sound_t := -1.0

# Atmosphere dimming cache (restored cleanly on finish/cancel/exit).
var env_cached := false
var orig_sun: DirectionalLight3D
var orig_sun_energy := 1.22
var orig_sun_color := Color.WHITE
var orig_env: Environment
var orig_ambient_color := Color.WHITE
var orig_ambient_energy := 0.33
var orig_fog_color := Color.WHITE

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	sword_blade_mesh = extract_rain_lod_mesh()
	if sword_blade_mesh == null:
		sword_blade_mesh = build_crystal_sword_mesh()
	# Pre-instantiate the 10,996-tri Frost Jian Giant GLB ONCE at scene load to eliminate mid-cast hitch!
	cached_colossal_rig = GIANT_SWORD_SCENE.instantiate() as Node3D
	cached_colossal_rig.scale = Vector3(14.8, 14.0, 14.8)
	for child in cached_colossal_rig.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spike_prism_mesh = build_ice_spike_mesh()
	ice_chunk_mesh = build_ice_chunk_mesh()
	trail_quad_mesh = QuadMesh.new()
	trail_quad_mesh.size = Vector2(0.14, 2.7)
	trail_mat = StandardMaterial3D.new()
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail_mat.albedo_color = Color(0.28, 0.80, 1.0, 0.62)
	trail_mat.emission_enabled = true
	trail_mat.emission = Color(0.40, 0.88, 1.0)
	trail_mat.emission_energy_multiplier = 1.65

	for i in 6:
		var p := AudioStreamPlayer.new()
		p.stream = HIT_SOUND
		add_child(p)
		audio_pool.append(p)

func _exit_tree() -> void:
	for p in audio_pool:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	restore_atmosphere(1.0)
	cleanup_domain()
	if is_instance_valid(cached_colossal_rig):
		cached_colossal_rig.queue_free()
		cached_colossal_rig = null

func play_crystal_sfx(pitch: float, vol_db: float) -> void:
	if DisplayServer.get_name() == "headless" or audio_pool.is_empty():
		return
	var p := audio_pool[audio_cursor % audio_pool.size()]
	audio_cursor += 1
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.play()

func resolve_vfx_host() -> Node:
	var owner_body := get_parent()
	if owner_body != null and owner_body.get_parent() != null:
		return owner_body.get_parent()
	if get_tree() != null:
		return get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	return null

func start_domain(center: Vector3, launch_pos: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	cleanup_domain()
	var host := resolve_vfx_host()
	if host == null:
		return
	domain_center = center
	active_domain = true
	colossal_impacted = false
	detonated = false
	last_sword_sound_t = -1.0
	sword_entries.clear()
	perimeter_spikes.clear()
	lotus_spikes.clear()
	cache_atmosphere(host)

	domain_root = Node3D.new()
	domain_root.name = "FrostSwordDomainVFX"
	host.add_child(domain_root)
	domain_root.global_position = center

	# Faceted sapphire-diamond crystal shaders (sharp specular facets + fracture cracks on detonation!)
	sword_mat = ShaderMaterial.new()
	sword_mat.shader = SWORD_SHADER
	sword_mat.set_shader_parameter("emission_strength", 1.48)
	sword_mat.set_shader_parameter("alpha_scale", 0.93)
	sword_mat.set_shader_parameter("resonate_flash", 0.0)

	colossal_mat = ShaderMaterial.new()
	colossal_mat.shader = SWORD_SHADER
	colossal_mat.set_shader_parameter("body_color", Color(0.16, 0.64, 0.98))
	colossal_mat.set_shader_parameter("core_color", Color(0.92, 0.99, 1.0))
	colossal_mat.set_shader_parameter("deep_color", Color(0.02, 0.14, 0.46))
	colossal_mat.set_shader_parameter("emission_strength", 1.68)
	colossal_mat.set_shader_parameter("alpha_scale", 0.96)
	colossal_mat.set_shader_parameter("resonate_flash", 0.0)

	# Pre-detonation Fresnel resonance overlays for sculpted PBR Frost Jian GLBs
	sword_resonate_overlay = ShaderMaterial.new()
	sword_resonate_overlay.shader = RESONATE_SHADER
	sword_resonate_overlay.set_shader_parameter("flash_color", Color(0.45, 0.92, 1.0))
	sword_resonate_overlay.set_shader_parameter("strength", 0.0)

	colossal_resonate_overlay = ShaderMaterial.new()
	colossal_resonate_overlay.shader = RESONATE_SHADER
	colossal_resonate_overlay.set_shader_parameter("flash_color", Color(0.68, 0.96, 1.0))
	colossal_resonate_overlay.set_shader_parameter("strength", 0.0)

	spike_mat = ShaderMaterial.new()
	spike_mat.shader = SWORD_SHADER
	spike_mat.set_shader_parameter("body_color", Color(0.14, 0.56, 0.94))
	spike_mat.set_shader_parameter("core_color", Color(0.86, 0.97, 1.0))
	spike_mat.set_shader_parameter("deep_color", Color(0.02, 0.12, 0.40))
	spike_mat.set_shader_parameter("emission_strength", 1.38)
	spike_mat.set_shader_parameter("alpha_scale", 0.90)

	shard_mat = ShaderMaterial.new()
	shard_mat.shader = SWORD_SHADER
	shard_mat.set_shader_parameter("body_color", Color(0.24, 0.74, 1.0))
	shard_mat.set_shader_parameter("core_color", Color(0.95, 0.99, 1.0))
	shard_mat.set_shader_parameter("deep_color", Color(0.04, 0.22, 0.58))
	shard_mat.set_shader_parameter("emission_strength", 1.85)
	shard_mat.set_shader_parameter("alpha_scale", 0.94)

	# 1. Ground 13.8m Arcane Frost Sword Sigil
	ground_sigil_mat = ShaderMaterial.new()
	ground_sigil_mat.shader = SIGIL_SHADER
	ground_sigil_mat.set_shader_parameter("intensity", 1.75)
	ground_sigil_mat.set_shader_parameter("spin_speed", 0.42)
	var ground_sigil := make_horizontal_quad(13.8, ground_sigil_mat)
	ground_sigil.position = Vector3(0.0, 0.06, 0.0)
	domain_root.add_child(ground_sigil)

	# 2. Sky Portal 13.8m Arcane Sigil hovering overhead at y = 11.2m (crowns right above the embedded colossal pommel!)
	sky_sigil_mat = ShaderMaterial.new()
	sky_sigil_mat.shader = SIGIL_SHADER
	sky_sigil_mat.set_shader_parameter("intensity", 2.10)
	sky_sigil_mat.set_shader_parameter("spin_speed", -0.68)
	var sky_sigil := make_horizontal_quad(13.8, sky_sigil_mat)
	sky_sigil.position = Vector3(0.0, 11.2, 0.0)
	domain_root.add_child(sky_sigil)

	# 3. 12 Perimeter Faceted Ice Crystal Spires around the rim
	var rng := RandomNumberGenerator.new()
	rng.seed = 94217
	for i in 12:
		var ang := float(i) * TAU / 12.0 + rng.randf_range(-0.1, 0.1)
		var rad := rng.randf_range(5.7, 6.5)
		var spike := MeshInstance3D.new()
		spike.mesh = spike_prism_mesh
		spike.material_override = spike_mat
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var base_scale := Vector3(rng.randf_range(0.45, 0.72), rng.randf_range(1.5, 2.7), rng.randf_range(0.45, 0.72))
		spike.position = Vector3(cos(ang) * rad, -0.15, sin(ang) * rad)
		spike.rotation = Vector3(rng.randf_range(-0.22, 0.22), -ang + PI * 0.5, rng.randf_range(-0.22, 0.22))
		spike.scale = Vector3(base_scale.x, 0.01, base_scale.z)
		domain_root.add_child(spike)
		perimeter_spikes.append({
			"node": spike,
			"target_scale": base_scale,
			"rise_at": 0.18 + float(i % 4) * 0.08,
		})

	# 5. 68 Crescendo Crystal Swords:
	#    - Swords 0..3   (4 swords):  slow deliberate opening drops (0.68s -> 1.02s)
	#    - Swords 4..19  (16 swords): accelerating frost rain (1.06s -> 1.48s)
	#    - Swords 20..67 (48 swords): torrential blizzard barrage (1.50s -> 2.08s)
	for i in TOTAL_SWORDS:
		var tier := i % 3
		var golden_ang := float(i) * 2.3999632
		var radius_frac := sqrt((float(i) + 0.5) / float(TOTAL_SWORDS))
		var target_r := lerpf(0.85, DOMAIN_RADIUS - 0.5, radius_frac)
		var target_pos := Vector3(cos(golden_ang) * target_r, -0.10, sin(golden_ang) * target_r)
		var start_y := 5.9 + float(tier) * 1.15 + rng.randf_range(-0.28, 0.36)
		var slant_dir := Vector3(cos(golden_ang + 0.35), 0.0, sin(golden_ang + 0.35))
		var hover_pos := target_pos + Vector3(0.0, start_y, 0.0) + slant_dir * (start_y * 0.14)

		var sword_holder := Node3D.new()
		var blade_inst := MeshInstance3D.new()
		blade_inst.mesh = sword_blade_mesh
		blade_inst.material_overlay = sword_resonate_overlay
		blade_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var s_scale := rng.randf_range(2.35, 3.05)
		blade_inst.scale = Vector3.ONE * s_scale
		sword_holder.add_child(blade_inst)

		var streak := MeshInstance3D.new()
		streak.mesh = trail_quad_mesh
		streak.material_override = trail_mat
		streak.position = Vector3(0.0, s_scale * 0.95, 0.0)
		streak.visible = false
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sword_holder.add_child(streak)

		var drop_dir := (target_pos - hover_pos).normalized()
		var up_axis := -drop_dir
		var right_axis := up_axis.cross(Vector3.FORWARD)
		if right_axis.length_squared() < 0.001:
			right_axis = up_axis.cross(Vector3.RIGHT)
		right_axis = right_axis.normalized()
		var fwd_axis := right_axis.cross(up_axis).normalized()
		sword_holder.basis = Basis(right_axis, up_axis, fwd_axis) * Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		sword_holder.position = hover_pos
		sword_holder.scale = Vector3.ONE * 0.01
		sword_holder.visible = false
		domain_root.add_child(sword_holder)

		var appear_t := 0.16
		var drop_t := RAIN_START
		var drop_dur := 0.16
		if i < 4:
			# Slow dramatic opening: 1... 2... 3... 4!
			appear_t = 0.16 + float(i) * 0.06
			drop_t = 0.68 + float(i) * 0.11
			drop_dur = 0.17
		elif i < 20:
			# Accelerating mid-wave (16 swords)
			var u := float(i - 4) / 15.0
			appear_t = 0.36 + u * 0.32
			drop_t = lerpf(1.08, 1.48, pow(u, 0.85))
			drop_dur = 0.14
		else:
			# Relentless torrential crescendo (48 swords!)
			var u := float(i - 20) / 47.0
			appear_t = 0.55 + u * 0.75
			drop_t = lerpf(1.50, 2.06, pow(u, 0.78))
			drop_dur = 0.12

		sword_entries.append({
			"node": sword_holder,
			"streak": streak,
			"hover_pos": hover_pos,
			"target_pos": target_pos,
			"appear_t": appear_t,
			"drop_t": drop_t,
			"drop_dur": drop_dur,
			"landed": false,
			"phase": rng.randf_range(0.0, TAU),
			"index": i,
		})

	# 6. Colossal 14.5m Sculpted Frost Celestial Greatsword (Reused Pre-Instantiated GLB = Zero Mid-Cast Spike!)
	colossal_node = Node3D.new()
	if not is_instance_valid(cached_colossal_rig):
		cached_colossal_rig = GIANT_SWORD_SCENE.instantiate() as Node3D
		cached_colossal_rig.scale = Vector3(14.8, 14.0, 14.8)
	if cached_colossal_rig.get_parent() != null:
		cached_colossal_rig.get_parent().remove_child(cached_colossal_rig)
	for child in cached_colossal_rig.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_overlay = colossal_resonate_overlay
	colossal_node.add_child(cached_colossal_rig)

	# Hypersonic plunging cryo-sonic wind cone wrapping the giant sword during its drop!
	colossal_plunge_mat = ShaderMaterial.new()
	colossal_plunge_mat.shader = PLUNGE_CONE_SHADER
	colossal_plunge_mat.set_shader_parameter("outer_color", Color(0.14, 0.62, 1.0))
	colossal_plunge_mat.set_shader_parameter("core_color", Color(0.86, 0.98, 1.0))
	colossal_plunge_mat.set_shader_parameter("intensity", 0.0)
	colossal_plunge_cone = MeshInstance3D.new()
	colossal_plunge_cone.mesh = build_plunge_cone_mesh()
	colossal_plunge_cone.material_override = colossal_plunge_mat
	colossal_plunge_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	colossal_plunge_cone.visible = false
	colossal_node.add_child(colossal_plunge_cone)

	colossal_node.position = Vector3(0.0, 14.5, 0.0)
	colossal_node.visible = false
	domain_root.add_child(colossal_node)

	# Subtle Vertical Sky-Lock Beam telegraphing where the 14.5m Giant Sword will cleave down
	colossal_lock_mat = StandardMaterial3D.new()
	colossal_lock_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	colossal_lock_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	colossal_lock_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	colossal_lock_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	colossal_lock_mat.albedo_color = Color(0.28, 0.84, 1.0, 0.0)
	colossal_lock_mat.emission_enabled = true
	colossal_lock_mat.emission = Color(0.38, 0.88, 1.0)
	colossal_lock_mat.emission_energy_multiplier = 2.0
	var lock_cyl := CylinderMesh.new()
	lock_cyl.top_radius = 0.85
	lock_cyl.bottom_radius = 0.30
	lock_cyl.height = 12.0
	lock_cyl.radial_segments = 20
	lock_cyl.cap_top = false
	lock_cyl.cap_bottom = false
	colossal_lock_beam = MeshInstance3D.new()
	colossal_lock_beam.mesh = lock_cyl
	colossal_lock_beam.material_override = colossal_lock_mat
	colossal_lock_beam.position = Vector3(0.0, 6.0, 0.0)
	colossal_lock_beam.visible = false
	colossal_lock_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	domain_root.add_child(colossal_lock_beam)

	# Brief Translucent Slam-Impact Airburst Column (enhances slam punch without hiding the sword hilt!)
	slam_flash_mat = StandardMaterial3D.new()
	slam_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	slam_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	slam_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	slam_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	slam_flash_mat.albedo_color = Color(0.45, 0.90, 1.0, 0.0)
	slam_flash_mat.emission_enabled = true
	slam_flash_mat.emission = Color(0.36, 0.86, 1.0)
	slam_flash_mat.emission_energy_multiplier = 2.0
	var sf_cyl := CylinderMesh.new()
	sf_cyl.top_radius = 1.6
	sf_cyl.bottom_radius = 0.85
	sf_cyl.height = 12.0
	sf_cyl.radial_segments = 24
	sf_cyl.cap_top = false
	sf_cyl.cap_bottom = false
	slam_flash_pillar = MeshInstance3D.new()
	slam_flash_pillar.mesh = sf_cyl
	slam_flash_pillar.material_override = slam_flash_mat
	slam_flash_pillar.position = Vector3(0.0, 6.0, 0.0)
	slam_flash_pillar.visible = false
	slam_flash_pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	domain_root.add_child(slam_flash_pillar)

	# 7. Hollow 18m Glacial Aurora Pillar (erupts on final collective explosion!)
	pillar_mat = ShaderMaterial.new()
	pillar_mat.shader = PILLAR_SHADER
	pillar_mat.set_shader_parameter("progress", 0.0)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 3.5
	cyl.bottom_radius = 2.6
	cyl.height = 18.0
	cyl.radial_segments = 28
	cyl.rings = 8
	cyl.cap_top = false
	cyl.cap_bottom = false
	pillar_mesh = MeshInstance3D.new()
	pillar_mesh.mesh = cyl
	pillar_mesh.material_override = pillar_mat
	pillar_mesh.position = Vector3(0.0, 9.0, 0.0)
	pillar_mesh.visible = false
	pillar_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	domain_root.add_child(pillar_mesh)

	# 8. Expanding Faceted Cryo Blast Dome (detonates at 2.70s!)
	blast_dome_mat = ShaderMaterial.new()
	blast_dome_mat.shader = BLAST_SHADER
	blast_dome_mat.set_shader_parameter("progress", 0.0)
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 1.0
	dome_mesh.height = 2.0
	dome_mesh.radial_segments = 28
	dome_mesh.rings = 14
	blast_dome = MeshInstance3D.new()
	blast_dome.mesh = dome_mesh
	blast_dome.material_override = blast_dome_mat
	blast_dome.position = Vector3(0.0, 0.1, 0.0)
	blast_dome.visible = false
	blast_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	domain_root.add_child(blast_dome)

	# 9. 12 Giant Radiating Ice Lotus Spikes erupting violently when the 14.5m Greatsword slams down!
	for i in 12:
		var ang := float(i) * TAU / 12.0 + 0.18
		var lotus := MeshInstance3D.new()
		lotus.mesh = spike_prism_mesh
		lotus.material_override = spike_mat
		lotus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tall := rng.randf_range(4.4, 6.4) if i % 2 == 0 else rng.randf_range(3.2, 4.6)
		var target_sc := Vector3(1.32, tall, 1.32)
		lotus.position = Vector3(cos(ang) * 1.75, -0.20, sin(ang) * 1.75)
		var out_dir := Vector3(cos(ang), 0.0, sin(ang))
		var tilt_axis := Vector3.UP.cross(out_dir).normalized()
		var tilt_deg := 42.0 if i % 2 == 0 else 54.0
		lotus.basis = Basis(tilt_axis, deg_to_rad(tilt_deg)) * Basis(Vector3.UP, -ang)
		lotus.scale = Vector3(target_sc.x, 0.01, target_sc.z)
		lotus.visible = false
		domain_root.add_child(lotus)
		lotus_spikes.append({"node": lotus, "target_scale": target_sc})

	# 10. Glacial OmniLights
	domain_light = OmniLight3D.new()
	domain_light.light_color = Color(0.28, 0.78, 1.0)
	domain_light.light_energy = 0.0
	domain_light.omni_range = 19.0
	domain_light.position = Vector3(0.0, 2.8, 0.0)
	domain_root.add_child(domain_light)

	sky_light = OmniLight3D.new()
	sky_light.light_color = Color(0.42, 0.86, 1.0)
	sky_light.light_energy = 0.0
	sky_light.omni_range = 22.0
	sky_light.position = Vector3(0.0, 11.4, 0.0)
	domain_root.add_child(sky_light)

	# 11. Cascading 6-Point Snowflake Curtain
	snow_particles = build_snow_curtain()
	snow_particles.position = Vector3(0.0, 10.6, 0.0)
	domain_root.add_child(snow_particles)
	snow_particles.emitting = true

	# 12. Radiant Frost Aura on the Ranger's Held Sword!
	setup_held_sword_glow()

	# Launch takeoff frost ring under player's feet + domain opening shockwave
	spawn_frost_ring(launch_pos + Vector3(0.0, 0.10, 0.0), 3.6, 0.42, 2.2)
	spawn_frost_ring(center + Vector3(0.0, 0.10, 0.0), 11.5, 0.58, 2.0)
	CombatSFX.play(self, &"dodge_qinggong", 0.96, -4.5, 0.03)
	CombatSFX.play(self, &"ult_frost_sword_drop", 0.92, -5.0, 0.03)

func step_domain(elapsed: float, _delta: float, caster_pos: Vector3) -> void:
	if not active_domain or not is_instance_valid(domain_root):
		return
	var p := clampf(elapsed / TOTAL_DURATION, 0.0, 1.0)

	# 1. Atmospheric darkening & cold glacial grading
	var mood := smoothstep(0.0, 0.42, elapsed) * (1.0 - smoothstep(3.85, TOTAL_DURATION, elapsed))
	apply_atmosphere_mood(mood)

	# 2. Ground and Sky Arcane Sigils
	var sigil_fade := 1.0 - smoothstep(3.75, TOTAL_DURATION, elapsed)
	ground_sigil_mat.set_shader_parameter("progress", p)
	ground_sigil_mat.set_shader_parameter("fade", sigil_fade)
	var sky_fade := smoothstep(0.08, 0.34, elapsed) * (1.0 - smoothstep(3.15, 3.65, elapsed))
	sky_sigil_mat.set_shader_parameter("progress", p)
	sky_sigil_mat.set_shader_parameter("fade", sky_fade)

	# 3. Perimeter Ice Crystal Spires
	var rim_recede := 1.0 - smoothstep(3.70, 4.28, elapsed)
	for sp in perimeter_spikes:
		var node: MeshInstance3D = sp["node"]
		var ts: Vector3 = sp["target_scale"]
		var rise := smoothstep(sp["rise_at"], sp["rise_at"] + 0.24, elapsed) * rim_recede
		node.scale = Vector3(ts.x * maxf(rise, 0.01), ts.y * maxf(rise, 0.01), ts.z * maxf(rise, 0.01))

	# 4. Pre-Detonation Resonance Tension (2.80s -> 3.45s: epic hold, then escalating fracture glow & crystal shiver!)
	var resonate := 0.0
	if elapsed >= COLOSSAL_IMPACT and elapsed < DETONATE_TIME:
		resonate = smoothstep(COLOSSAL_IMPACT + 0.14, DETONATE_TIME - 0.04, elapsed)
	sword_mat.set_shader_parameter("resonate_flash", resonate)
	sword_resonate_overlay.set_shader_parameter("strength", resonate * 1.55)
	spike_mat.set_shader_parameter("resonate_flash", resonate * 0.90)

	# Update glowing frost aura on the Ranger's held sword!
	update_held_sword_glow(elapsed, resonate)

	# 5. Simultaneous Collective Ice Explosion at 2.70s (ALL 68 swords + 9.5m Greatsword detonate!)
	if not detonated and elapsed >= DETONATE_TIME:
		detonated = true
		trigger_collective_ice_explosion()

	# 6. 68 Crescendo Crystal Swords (hover -> accelerate plummet -> embed -> resonate shiver -> detonate!)
	for entry in sword_entries:
		var holder: Node3D = entry["node"]
		var streak: MeshInstance3D = entry["streak"]
		if detonated:
			holder.visible = false
			continue
		if elapsed < entry["appear_t"]:
			continue
		holder.visible = true
		var drop_t: float = entry["drop_t"]
		var drop_dur: float = entry["drop_dur"]
		if elapsed < drop_t:
			var mat_w := smoothstep(entry["appear_t"], entry["appear_t"] + 0.16, elapsed)
			holder.scale = Vector3.ONE * lerpf(0.05, 1.0, mat_w)
			var bob := sin(elapsed * 8.5 + float(entry["phase"])) * 0.12
			holder.position = entry["hover_pos"] + Vector3(0.0, bob, 0.0)
			streak.visible = false
		elif elapsed < drop_t + drop_dur:
			var u := clampf((elapsed - drop_t) / drop_dur, 0.0, 1.0)
			var slam_u := u * u * (2.0 - u * 0.4)
			holder.scale = Vector3.ONE
			holder.position = (entry["hover_pos"] as Vector3).lerp(entry["target_pos"], clampf(slam_u, 0.0, 1.0))
			streak.visible = true
		else:
			holder.scale = Vector3.ONE
			var jitter := Vector3.ZERO
			if resonate > 0.01:
				var amp := resonate * 0.065
				jitter = Vector3(sin(elapsed * 75.0 + float(entry["phase"])), 0.0, cos(elapsed * 68.0 + float(entry["phase"]))) * amp
			holder.position = entry["target_pos"] + jitter
			streak.visible = false
			if not entry["landed"]:
				entry["landed"] = true
				var idx: int = entry["index"]
				# Crisp ring on every early sword & every 3rd barrage sword to keep frame clean & punchy
				if idx < 12 or idx % 3 == 0:
					spawn_frost_ring(domain_center + entry["target_pos"] + Vector3(0.0, 0.12, 0.0),
						2.4 if idx < 4 else 1.85, 0.28, 1.65)
				if elapsed - last_sword_sound_t >= (0.08 if idx < 4 else 0.055):
					last_sword_sound_t = elapsed
					var pitch := lerpf(0.92, 1.32, float(idx) / float(TOTAL_SWORDS))
					CombatSFX.play(self, &"ult_frost_sword_drop", pitch, -8.5 if idx >= 20 else -6.0, 0.05)

	# 7. Colossal 14.5m Frost Celestial Greatsword:
	#    Buries 6.2m deep into bedrock on slam so the 4.6m winged guard (y~4.0m), 3D wrapped hilt (y~5.3m),
	#    and glowing lotus pommel (y~7.5m) tower unmistakably inside the main camera frame!
	const EMBED_Y := -6.20
	if elapsed >= COLOSSAL_APPEAR and not detonated:
		colossal_node.visible = true
		if elapsed < COLOSSAL_DROP_START:
			var charge_u := smoothstep(COLOSSAL_APPEAR, COLOSSAL_DROP_START, elapsed)
			colossal_node.position = Vector3(0.0, lerpf(13.5, 7.6, pow(charge_u, 0.72)), 0.0)
			colossal_node.scale = Vector3.ONE * lerpf(0.35, 1.0, smoothstep(0.0, 0.55, charge_u))
			colossal_node.rotation = Vector3(0.0, lerpf(0.70, 0.20, charge_u), 0.0)
			colossal_plunge_cone.visible = false
			colossal_lock_beam.visible = true
			colossal_lock_mat.albedo_color.a = 0.14 * sin(charge_u * PI * 0.85)
			colossal_lock_beam.scale = Vector3(lerpf(1.3, 0.55, charge_u), 1.0, lerpf(1.3, 0.55, charge_u))
			colossal_mat.set_shader_parameter("resonate_flash", charge_u * 0.40)
			colossal_resonate_overlay.set_shader_parameter("strength", charge_u * 0.35)
		elif elapsed < COLOSSAL_IMPACT:
			var drop_u := clampf((elapsed - COLOSSAL_DROP_START) / (COLOSSAL_IMPACT - COLOSSAL_DROP_START), 0.0, 1.0)
			# Blistering 100 m/s cubic plunge driving 6.2m deep into solid stone!
			colossal_node.position = Vector3(0.0, lerpf(7.6, EMBED_Y, drop_u * drop_u * drop_u), 0.0)
			colossal_node.scale = Vector3.ONE
			colossal_node.rotation = Vector3(0.0, 0.20, 0.0)
			colossal_plunge_cone.visible = true
			colossal_plunge_mat.set_shader_parameter("intensity", lerpf(0.35, 1.35, drop_u))
			colossal_lock_beam.visible = false
			colossal_mat.set_shader_parameter("resonate_flash", 0.55)
			colossal_resonate_overlay.set_shader_parameter("strength", 0.45)
		else:
			colossal_plunge_cone.visible = false
			colossal_lock_beam.visible = false
			# 100-ton bedrock embed overshoot recoil + pre-detonation resonance shiver!
			var since_slam := elapsed - COLOSSAL_IMPACT
			var recoil_y := -0.58 * exp(-since_slam * 26.0) * cos(since_slam * 46.0)
			var c_jit := Vector3(sin(elapsed * 94.0), 0.0, cos(elapsed * 86.0)) * (resonate * 0.11 + exp(-since_slam * 18.0) * 0.08)
			colossal_node.position = Vector3(0.0, EMBED_Y + recoil_y, 0.0) + c_jit
			colossal_node.rotation = Vector3(0.0, 0.20, 0.0)
			var impact_glow := exp(-since_slam * 9.0) * 0.85
			colossal_mat.set_shader_parameter("resonate_flash", maxf(resonate, impact_glow))
			colossal_resonate_overlay.set_shader_parameter("strength", maxf(resonate * 1.45, impact_glow * 0.95))
			if not colossal_impacted:
				colossal_impacted = true
				trigger_greatsword_slam()
	else:
		colossal_node.visible = false
		colossal_plunge_cone.visible = false
		colossal_lock_beam.visible = false

	# Slam-Impact Vertical Airburst (subtle translucent burst so the guard/hilt/pommel stay razor-clear!)
	if colossal_impacted and not detonated:
		var sf_u := clampf((elapsed - COLOSSAL_IMPACT) / 0.18, 0.0, 1.0)
		slam_flash_pillar.visible = sf_u < 1.0
		if slam_flash_pillar.visible:
			slam_flash_mat.albedo_color.a = pow(1.0 - sf_u, 2.4) * 0.15
			var rad_sc := lerpf(0.8, 2.1, pow(sf_u, 0.45))
			slam_flash_pillar.scale = Vector3(rad_sc, 1.0, rad_sc)
	else:
		slam_flash_pillar.visible = false

	# 8. Radiating 12-Petal Giant Ice Lotus Spikes (erupt violently on slam, shatter after detonation)
	if colossal_impacted:
		var lotus_rise := smoothstep(COLOSSAL_IMPACT, COLOSSAL_IMPACT + 0.12, elapsed)
		var lotus_fade := 1.0 - smoothstep(DETONATE_TIME + 0.02, DETONATE_TIME + 0.24, elapsed)
		var lotus_w := lotus_rise * lotus_fade
		for lt in lotus_spikes:
			var lnode: MeshInstance3D = lt["node"]
			var lts: Vector3 = lt["target_scale"]
			lnode.visible = lotus_w > 0.01
			lnode.scale = Vector3(lts.x * maxf(lotus_w, 0.01), lts.y * maxf(lotus_w, 0.01), lts.z * maxf(lotus_w, 0.01))

	# 9. Collective Ice Explosion Dome & Hollow Aurora Pillar (3.45s -> 4.40s)
	if detonated:
		var det_t := elapsed - DETONATE_TIME
		var dome_p := clampf(det_t / 0.62, 0.0, 1.0)
		blast_dome.visible = dome_p < 1.0
		var dome_r := lerpf(1.4, 10.6, pow(dome_p, 0.50))
		blast_dome.scale = Vector3(dome_r, dome_r * 0.80, dome_r)
		blast_dome_mat.set_shader_parameter("progress", dome_p)

		var pillar_p := clampf(det_t / 0.90, 0.0, 1.0)
		pillar_mesh.visible = pillar_p < 1.0
		pillar_mat.set_shader_parameter("progress", pillar_p)
		pillar_mesh.scale = Vector3(lerpf(0.90, 1.62, pillar_p), 1.0, lerpf(0.90, 1.62, pillar_p))

	# 10. Dynamic Glacial Lighting (massive spike on greatsword slam + final ice explosion)
	var slam_flash := exp(-pow((elapsed - COLOSSAL_IMPACT) / 0.16, 2.0)) * 5.2
	var det_flash := exp(-pow((elapsed - DETONATE_TIME) / 0.20, 2.0)) * 5.5
	var base_glow := smoothstep(0.0, 0.35, elapsed) * (1.0 - smoothstep(3.75, TOTAL_DURATION, elapsed))
	domain_light.light_energy = base_glow * 2.0 + slam_flash + det_flash
	sky_light.light_energy = sky_fade * 2.5

func trigger_greatsword_slam() -> void:
	# Triple concentric earth-shattering frost shockwaves!
	spawn_frost_ring(domain_center + Vector3(0.0, 0.16, 0.0), 9.5, 0.28, 3.2)
	spawn_frost_ring(domain_center + Vector3(0.0, 0.14, 0.0), 16.8, 0.48, 2.8)
	spawn_frost_ring(domain_center + Vector3(0.0, 0.12, 0.0), 22.5, 0.68, 2.1)
	# Heavy 3D crystal & fractured stone debris erupting skyward around the buried colossal blade!
	spawn_3d_ice_debris(domain_center + Vector3(0.0, 0.9, 0.0), 155, 3.2, 12.8)
	spawn_glitter_shatter(domain_center + Vector3(0.0, 1.2, 0.0), 95, 4.5)
	# Layered heavy greatsword bedrock slam + initial frost fracture!
	CombatSFX.play(self, &"attack_hit_heavy", 0.72, -1.0, 0.02)
	CombatSFX.play(self, &"ult_frost_shatter", 0.88, -4.0, 0.03)

func trigger_collective_ice_explosion() -> void:
	if is_instance_valid(snow_particles):
		snow_particles.emitting = false
	# Twin colossal ground shockwaves + mid-air radial freeze wave
	spawn_frost_ring(domain_center + Vector3(0.0, 0.16, 0.0), 18.5, 0.62, 2.8)
	spawn_frost_ring(domain_center + Vector3(0.0, 0.65, 0.0), 13.0, 0.46, 2.2)
	# Massive 3D tumbling crystal ice chunks erupting across the ENTIRE 68-sword forest + center!
	spawn_3d_ice_debris(domain_center + Vector3(0.0, 1.1, 0.0), 165, 6.2, 13.5)
	spawn_3d_ice_debris(domain_center + Vector3(0.0, 2.2, 0.0), 115, 2.2, 15.5)
	# Glittering fine snow-glint mist burst
	spawn_glitter_shatter(domain_center + Vector3(0.0, 1.4, 0.0), 140, 6.4)
	# Layered massive crystalline ice shatter explosion!
	CombatSFX.play(self, &"ult_frost_shatter", 1.00, 0.0, 0.02)
	CombatSFX.play(self, &"ult_frost_shatter", 0.76, -4.5, 0.02)

func end_domain() -> void:
	active_domain = false
	restore_atmosphere(1.0)
	cleanup_domain()

func cleanup_domain() -> void:
	cleanup_held_sword_glow()
	if is_instance_valid(cached_colossal_rig) and cached_colossal_rig.get_parent() != null:
		cached_colossal_rig.get_parent().remove_child(cached_colossal_rig)
	if is_instance_valid(domain_root):
		domain_root.queue_free()
	domain_root = null
	sword_entries.clear()
	perimeter_spikes.clear()
	lotus_spikes.clear()
	active_domain = false

# ---------------------------------------------------------------------------
# Radiant Frost Aura on the Ranger's Held Sword during Frost Sword Rain!
# ---------------------------------------------------------------------------
func setup_held_sword_glow() -> void:
	cleanup_held_sword_glow()
	if not is_instance_valid(weapon):
		return
	held_sword_overlay = ShaderMaterial.new()
	held_sword_overlay.shader = RESONATE_SHADER
	held_sword_overlay.set_shader_parameter("flash_color", Color(0.28, 0.90, 1.0))
	held_sword_overlay.set_shader_parameter("strength", 0.0)
	held_weapon_meshes.clear()
	for child in weapon.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh != null:
			mi.material_overlay = held_sword_overlay
			held_weapon_meshes.append(mi)

	held_blade_vfx = Node3D.new()
	held_blade_vfx.name = "FrostHeldBladeAura"
	weapon.add_child(held_blade_vfx)

	# 1. Translucent glowing glacial sword-qi sheath hugging the Ranger's blade (y = 0.16..1.04)
	held_blade_sheath_mat = StandardMaterial3D.new()
	held_blade_sheath_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	held_blade_sheath_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	held_blade_sheath_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	held_blade_sheath_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	held_blade_sheath_mat.albedo_color = Color(0.32, 0.88, 1.0, 0.0)
	held_blade_sheath_mat.emission_enabled = true
	held_blade_sheath_mat.emission = Color(0.42, 0.94, 1.0)
	held_blade_sheath_mat.emission_energy_multiplier = 3.2
	var sheath_mesh := CylinderMesh.new()
	sheath_mesh.top_radius = 0.012
	sheath_mesh.bottom_radius = 0.048
	sheath_mesh.height = 0.88
	sheath_mesh.radial_segments = 12
	sheath_mesh.cap_top = false
	sheath_mesh.cap_bottom = false
	var sheath := MeshInstance3D.new()
	sheath.mesh = sheath_mesh
	sheath.position = Vector3(0.0, 0.60, 0.0)
	sheath.material_override = held_blade_sheath_mat
	sheath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	held_blade_vfx.add_child(sheath)

	# 2. Radiant HDR Frost Star Flare at the sword tip (y = 1.02)
	held_tip_flare_mat = ShaderMaterial.new()
	held_tip_flare_mat.shader = PLASMA_SHADER
	held_tip_flare_mat.set_shader_parameter("shape", 2)
	held_tip_flare_mat.set_shader_parameter("tint", Color(0.38, 0.92, 1.0))
	held_tip_flare_mat.set_shader_parameter("billboard", true)
	held_tip_flare_mat.set_shader_parameter("strength", 0.0)
	held_tip_flare = MeshInstance3D.new()
	var flare_q := QuadMesh.new()
	flare_q.size = Vector2(0.72, 0.72)
	held_tip_flare.mesh = flare_q
	held_tip_flare.position = Vector3(0.0, 1.02, 0.0)
	held_tip_flare.material_override = held_tip_flare_mat
	held_tip_flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	held_blade_vfx.add_child(held_tip_flare)

	# 3. Spiraling frost energy motes drifting upward along the blade toward the sky sigil
	held_blade_motes = GPUParticles3D.new()
	held_blade_motes.amount = 44
	held_blade_motes.lifetime = 0.55
	held_blade_motes.local_coords = false
	held_blade_motes.position = Vector3(0.0, 0.58, 0.0)
	held_blade_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.055, 0.42, 0.055)
	pm.direction = Vector3.UP
	pm.spread = 28.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3.UP * 1.4
	pm.scale_min = 0.35
	pm.scale_max = 1.1
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	grad.colors = PackedColorArray([Color(0.85, 0.98, 1.0, 0.0), Color(0.45, 0.92, 1.0, 0.95), Color(0.20, 0.75, 1.0, 0.0)])
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	pm.color_ramp = gtex
	held_blade_motes.process_material = pm
	var mote_q := QuadMesh.new()
	mote_q.size = Vector2(0.065, 0.065)
	var mote_mat := ShaderMaterial.new()
	mote_mat.shader = FLAKE_SHADER
	mote_q.material = mote_mat
	held_blade_motes.draw_pass_1 = mote_q
	held_blade_motes.emitting = true
	held_blade_vfx.add_child(held_blade_motes)

	# 4. Dynamic glacial OmniLight illuminating the Ranger's raised arm, cloak & face!
	held_blade_light = OmniLight3D.new()
	held_blade_light.light_color = Color(0.32, 0.88, 1.0)
	held_blade_light.light_energy = 0.0
	held_blade_light.omni_range = 3.6
	held_blade_light.position = Vector3(0.0, 0.68, 0.0)
	held_blade_vfx.add_child(held_blade_light)

func update_held_sword_glow(elapsed: float, resonate: float) -> void:
	if not is_instance_valid(held_blade_vfx):
		return
	var env := smoothstep(0.04, 0.36, elapsed) * (1.0 - smoothstep(3.65, 4.18, elapsed))
	var summon_surge := smoothstep(COLOSSAL_APPEAR, COLOSSAL_DROP_START, elapsed) * (1.0 - smoothstep(COLOSSAL_IMPACT + 0.15, COLOSSAL_IMPACT + 0.45, elapsed))
	var pulse := 0.88 + 0.12 * sin(elapsed * 14.0)
	var energy := env * (0.95 + 0.75 * summon_surge + 0.90 * resonate) * pulse
	if held_sword_overlay != null:
		held_sword_overlay.set_shader_parameter("strength", clampf(energy * 1.15, 0.0, 1.95))
	if held_blade_sheath_mat != null:
		held_blade_sheath_mat.albedo_color.a = clampf(energy * 0.42, 0.0, 0.72)
		held_blade_sheath_mat.emission_energy_multiplier = 2.6 + energy * 2.2
	if held_tip_flare_mat != null:
		held_tip_flare_mat.set_shader_parameter("strength", clampf(energy * 1.25, 0.0, 2.0))
		held_tip_flare.scale = Vector3.ONE * lerpf(0.65, 1.45, clampf(energy * 0.65, 0.0, 1.0))
	if is_instance_valid(held_blade_light):
		held_blade_light.light_energy = energy * 2.6
	if is_instance_valid(held_blade_motes):
		held_blade_motes.emitting = env > 0.15

func cleanup_held_sword_glow() -> void:
	for mi in held_weapon_meshes:
		if is_instance_valid(mi) and mi.material_overlay == held_sword_overlay:
			mi.material_overlay = null
	held_weapon_meshes.clear()
	if is_instance_valid(held_blade_vfx):
		held_blade_vfx.queue_free()
	held_blade_vfx = null
	held_sword_overlay = null

static func build_plunge_cone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RINGS := 10
	const SEGS := 24
	# Tip of the giant sword is at y=0, blade extends upward to y~14.5; wind cone streams upward from tip!
	for r in range(RINGS + 1):
		var v := float(r) / RINGS
		var radius := lerpf(0.35, 3.6, pow(v, 0.65))
		var y := lerpf(-0.2, 13.8, v)
		for s in range(SEGS + 1):
			var u := float(s) / SEGS
			var ang := u * TAU
			var pos := Vector3(cos(ang) * radius, y, sin(ang) * radius)
			st.set_normal(Vector3(cos(ang), 0.25, sin(ang)).normalized())
			st.set_uv(Vector2(u, v))
			st.add_vertex(pos)
	for r in range(RINGS):
		for s in range(SEGS):
			var i := r * (SEGS + 1) + s
			var next := i + SEGS + 1
			for idx in [i, i + 1, next, i + 1, next + 1, next]:
				st.add_index(idx)
	return st.commit()

func impact(hit_pos: Vector3, _forward: Vector3, _sweep: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host := resolve_vfx_host()
	if host == null:
		return
	CombatVFX.spawn_slash_mark(host, hit_pos, Vector3.FORWARD, Vector3(0.3, -1.0, 0.2).normalized(),
		Color(0.92, 0.99, 1.0), Color(0.20, 0.72, 1.0), 0.58, 0.18)

func spawn_frost_ring(at: Vector3, size: float, duration: float, energy := 2.4) -> void:
	if not is_instance_valid(domain_root):
		return
	var mat := ShaderMaterial.new()
	mat.shader = SHOCK_SHADER
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("intensity", energy)
	var mesh_node := make_horizontal_quad(size, mat)
	domain_root.add_child(mesh_node)
	mesh_node.global_position = at
	var tw := mesh_node.create_tween()
	tw.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, duration)
	tw.tween_callback(mesh_node.queue_free)

# True 3D tumbling faceted crystal ice debris chunks (uses our diamond-glint ice crystal shader!)
func spawn_3d_ice_debris(at: Vector3, amount: int, spread_radius: float, max_speed: float) -> void:
	var host := resolve_vfx_host()
	if host == null:
		return
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.amount = amount
	particles.lifetime = 1.05
	particles.one_shot = true
	particles.explosiveness = 0.96
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	proc.emission_ring_radius = spread_radius
	proc.emission_ring_inner_radius = 0.15
	proc.emission_ring_height = 2.0
	proc.emission_ring_axis = Vector3.UP
	proc.direction = Vector3(0.0, 0.85, 0.0)
	proc.spread = 82.0
	proc.radial_velocity_min = 2.5
	proc.radial_velocity_max = max_speed * 0.72
	proc.initial_velocity_min = 3.2
	proc.initial_velocity_max = max_speed
	proc.gravity = Vector3(0.0, -14.5, 0.0)
	proc.damping_min = 1.2
	proc.damping_max = 2.8
	proc.angular_velocity_min = -420.0
	proc.angular_velocity_max = 420.0
	proc.scale_min = 0.16
	proc.scale_max = 0.56
	particles.process_material = proc

	var chunk := ice_chunk_mesh.duplicate() as ArrayMesh
	chunk.surface_set_material(0, shard_mat)
	particles.draw_pass_1 = chunk
	if host is Node3D:
		particles.position = (host as Node3D).to_local(at)
	host.add_child(particles)
	particles.global_position = at
	particles.reset_physics_interpolation()
	particles.restart()
	particles.emitting = true
	var timer := host.get_tree().create_timer(1.35)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free())

# Glittering fine 6-point ice mist & micro-crystal flakes lingering in the air after explosion
func spawn_glitter_shatter(at: Vector3, amount: int, spread_radius: float) -> void:
	var host := resolve_vfx_host()
	if host == null:
		return
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.amount = amount
	particles.lifetime = 1.25
	particles.one_shot = true
	particles.explosiveness = 0.90
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	proc.emission_ring_radius = spread_radius
	proc.emission_ring_inner_radius = 0.3
	proc.emission_ring_height = 3.2
	proc.emission_ring_axis = Vector3.UP
	proc.direction = Vector3(0.0, 1.0, 0.0)
	proc.spread = 85.0
	proc.initial_velocity_min = 1.8
	proc.initial_velocity_max = 7.5
	proc.gravity = Vector3(0.0, -2.2, 0.0)
	proc.damping_min = 3.5
	proc.damping_max = 6.0
	proc.scale_min = 0.16
	proc.scale_max = 0.42
	particles.process_material = proc

	var flake := QuadMesh.new()
	flake.size = Vector2(0.32, 0.32)
	var mat := ShaderMaterial.new()
	mat.shader = FLAKE_SHADER
	mat.set_shader_parameter("emission_strength", 2.15)
	flake.material = mat
	particles.draw_pass_1 = flake
	if host is Node3D:
		particles.position = (host as Node3D).to_local(at)
	host.add_child(particles)
	particles.global_position = at
	particles.reset_physics_interpolation()
	particles.restart()
	particles.emitting = true
	var timer := host.get_tree().create_timer(1.5)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free())

func build_snow_curtain() -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = 190
	particles.lifetime = 1.35
	particles.preprocess = 0.25
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	proc.emission_ring_radius = 6.4
	proc.emission_ring_inner_radius = 0.4
	proc.emission_ring_height = 1.8
	proc.emission_ring_axis = Vector3.UP
	proc.direction = Vector3(0.0, -1.0, 0.0)
	proc.spread = 18.0
	proc.initial_velocity_min = 4.4
	proc.initial_velocity_max = 8.8
	proc.gravity = Vector3(0.0, -2.5, 0.0)
	proc.scale_min = 0.10
	proc.scale_max = 0.26
	particles.process_material = proc

	var flake := QuadMesh.new()
	flake.size = Vector2(0.30, 0.30)
	var mat := ShaderMaterial.new()
	mat.shader = FLAKE_SHADER
	mat.set_shader_parameter("emission_strength", 1.85)
	flake.material = mat
	particles.draw_pass_1 = flake
	return particles

func make_horizontal_quad(size: float, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.orientation = PlaneMesh.FACE_Y
	inst.mesh = q
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst

func cache_atmosphere(host: Node) -> void:
	env_cached = false
	orig_sun = null
	orig_env = null
	for n in host.find_children("*", "DirectionalLight3D", true, false):
		orig_sun = n as DirectionalLight3D
		orig_sun_energy = orig_sun.light_energy
		orig_sun_color = orig_sun.light_color
		break
	for n in host.find_children("*", "WorldEnvironment", true, false):
		var we := n as WorldEnvironment
		if we.environment != null:
			orig_env = we.environment
			orig_ambient_color = orig_env.ambient_light_color
			orig_ambient_energy = orig_env.ambient_light_energy
			orig_fog_color = orig_env.fog_light_color
			break
	env_cached = orig_sun != null or orig_env != null

func apply_atmosphere_mood(amount: float) -> void:
	if not env_cached:
		return
	var a := clampf(amount, 0.0, 1.0)
	if is_instance_valid(orig_sun):
		orig_sun.light_energy = lerpf(orig_sun_energy, orig_sun_energy * 0.42, a)
		orig_sun.light_color = orig_sun_color.lerp(Color(0.68, 0.88, 1.0), a * 0.78)
	if orig_env != null:
		orig_env.ambient_light_color = orig_ambient_color.lerp(Color(0.28, 0.56, 0.88), a * 0.68)
		orig_env.ambient_light_energy = lerpf(orig_ambient_energy, maxf(orig_ambient_energy * 0.76, 0.25), a)
		orig_env.fog_light_color = orig_fog_color.lerp(Color(0.32, 0.64, 0.92), a * 0.58)

func restore_atmosphere(amount: float) -> void:
	apply_atmosphere_mood(1.0 - clampf(amount, 0.0, 1.0))

static func extract_rain_lod_mesh() -> Mesh:
	var inst := RAIN_SWORD_SCENE.instantiate()
	var found: Mesh = null
	for child in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh != null:
			found = mi.mesh
			break
	inst.free()
	return found

# Sculpted 3D faceted crystal Jian sword (tip at y=0.0, guard at y=0.78, pommel at y=1.04)
static func build_crystal_sword_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tip := Vector3(0.0, 0.0, 0.0)
	var r1 := [
		Vector3(0.068, 0.16, 0.0),
		Vector3(0.0, 0.16, 0.032),
		Vector3(-0.068, 0.16, 0.0),
		Vector3(0.0, 0.16, -0.032),
	]
	var r2 := [
		Vector3(0.090, 0.78, 0.0),
		Vector3(0.0, 0.78, 0.042),
		Vector3(-0.090, 0.78, 0.0),
		Vector3(0.0, 0.78, -0.042),
	]
	for i in 4:
		var j := (i + 1) % 4
		add_tri(st, tip, r1[j], r1[i])
		add_quad(st, r1[i], r1[j], r2[j], r2[i])

	# Winged Wuxia crystalline crossguard
	var g_left := Vector3(-0.28, 0.73, 0.0)
	var g_right := Vector3(0.28, 0.73, 0.0)
	var g_top := Vector3(0.0, 0.86, 0.0)
	var g_bot := Vector3(0.0, 0.74, 0.0)
	var g_f := Vector3(0.0, 0.80, 0.060)
	var g_b := Vector3(0.0, 0.80, -0.060)
	for wing in [g_left, g_right]:
		add_tri(st, wing, g_top, g_f)
		add_tri(st, wing, g_f, g_bot)
		add_tri(st, wing, g_bot, g_b)
		add_tri(st, wing, g_b, g_top)

	var h1 := [
		Vector3(0.034, 0.83, 0.0),
		Vector3(0.0, 0.83, 0.034),
		Vector3(-0.034, 0.83, 0.0),
		Vector3(0.0, 0.83, -0.034),
	]
	var h2 := [
		Vector3(0.046, 0.96, 0.0),
		Vector3(0.0, 0.96, 0.046),
		Vector3(-0.046, 0.96, 0.0),
		Vector3(0.0, 0.96, -0.046),
	]
	var pommel := Vector3(0.0, 1.05, 0.0)
	for i in 4:
		var j := (i + 1) % 4
		add_quad(st, h1[i], h1[j], h2[j], h2[i])
		add_tri(st, h2[i], h2[j], pommel)

	st.generate_normals()
	return st.commit()

# Sculpted 6-sided faceted crystal ice spire (base at y=0.0, apex at y=1.0)
static func build_ice_spike_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var apex := Vector3(0.0, 1.0, 0.0)
	var base: Array[Vector3] = []
	var mid: Array[Vector3] = []
	for i in 6:
		var ang := float(i) * TAU / 6.0
		var r_base := 0.36 if i % 2 == 0 else 0.28
		var r_mid := 0.24 if i % 2 == 0 else 0.19
		base.append(Vector3(cos(ang) * r_base, 0.0, sin(ang) * r_base))
		mid.append(Vector3(cos(ang) * r_mid, 0.52, sin(ang) * r_mid))
	for i in 6:
		var j := (i + 1) % 6
		add_quad(st, base[i], base[j], mid[j], mid[i])
		add_tri(st, mid[i], mid[j], apex)
	st.generate_normals()
	return st.commit()

# Jagged angular diamond ice debris chunk for the collective explosion shatter!
static func build_ice_chunk_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.05, 0.55, 0.02)
	var bot := Vector3(-0.04, -0.45, -0.03)
	var ring := [
		Vector3(0.26, 0.08, 0.04),
		Vector3(0.04, -0.04, 0.22),
		Vector3(-0.24, 0.05, -0.02),
		Vector3(-0.02, 0.02, -0.20),
	]
	for i in 4:
		var j := (i + 1) % 4
		add_tri(st, top, ring[i], ring[j])
		add_tri(st, bot, ring[j], ring[i])
	st.generate_normals()
	return st.commit()

static func add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	add_tri(st, a, b, c)
	add_tri(st, a, c, d)
