extends Node3D

const DRAGON_SHADER := preload("res://assets/vfx/azure_dragon/dragon_scale_energy.gdshader")
const CLOUD_SHADER := preload("res://assets/vfx/azure_dragon/cloud_billow.gdshader")
const SIGIL_SHADER := preload("res://assets/vfx/azure_dragon/dragon_sigil.gdshader")
const PILLAR_SHADER := preload("res://assets/vfx/azure_dragon/dragon_pillar.gdshader")
const SHARD_SHADER := preload("res://assets/vfx/azure_dragon/jade_scale_shard.gdshader")
const RESONATE_SHADER := preload("res://assets/vfx/common/hit_flash.gdshader")
const PLASMA_SHADER := preload("res://assets/vfx/energy_thrust/plasma.gdshader")
const SPARK_TEX := preload("res://assets/vfx/dash_slash/spark_01.png")
const HIT_SOUND := preload("res://assets/animations/sword_hit.wav")

const HEAD_GLB := preload("res://assets/vfx/azure_dragon/dragon_head.glb")
const BODY_GLB := preload("res://assets/vfx/azure_dragon/dragon_body_seg.glb")
const TAIL_GLB := preload("res://assets/vfx/azure_dragon/dragon_tail.glb")
const CLAW_GLB := preload("res://assets/vfx/azure_dragon/dragon_claw.glb")
const CLOUD_RING_GLB := preload("res://assets/vfx/azure_dragon/dragon_cloud_ring.glb")
const SHARD_GLB := preload("res://assets/vfx/azure_dragon/jade_scale_shard.glb")

# Four-Act "Rider & Dragon As One" Timeline (4.25s)
const SUMMON_END := 0.85
const ASCEND_END := 2.15
const APEX_ROAR_END := 2.33
const SLAM_TIME := 2.72
const TOTAL_DURATION := 4.25

# Jade-Emerald × Liquid Imperial Gold × Pearl Cloud Palette
const JADE_COL := Color(0.14, 0.88, 0.64)
const GOLD_COL := Color(1.0, 0.82, 0.30)
const CLOUD_WHITE := Color(0.92, 1.0, 0.96)

const BODY_SEG_COUNT := 34
const SEG_STEP := 0.0235

var weapon: Node3D
var vfx_root: Node3D
var active_cast := false
var cast_origin := Vector3.ZERO
var impact_pos := Vector3.ZERO
var cast_dir := Vector3.FORWARD
var cast_right := Vector3.RIGHT

var head_mesh: Mesh
var body_mesh: Mesh
var tail_mesh: Mesh
var claw_mesh: Mesh
var cloud_ring_mesh: Mesh
var shard_mesh: Mesh

# Spline-Driven 18m Hand-Sculpted Eastern Dragon Assembly (34 Body Segments Batched into 1 MultiMesh Draw Call!)
var dragon_root: Node3D
var dragon_mat: ShaderMaterial
var head_node: MeshInstance3D
var body_mmi: MultiMeshInstance3D
var body_mm: MultiMesh
var tail_node: MeshInstance3D
var claw_nodes: Array[MeshInstance3D] = []
var dragon_light: OmniLight3D

# Ground Bagua Dragon Sigil & Impact Thunder Pillar
var sigil_node: MeshInstance3D
var sigil_mat: ShaderMaterial
var pillar_node: MeshInstance3D
var pillar_mat: ShaderMaterial
var pillar_age := -1.0
var impact_light: OmniLight3D

# Dynamic 3D Sculpted Cloud Rings (ascent + dive breach + ground impact waves!)
var cloud_rings: Array = []
var ascent_ring_1_fired := false
var ascent_ring_2_fired := false
var dive_ring_fired := false
var slam_fired := false
var dive_cone_node: MeshInstance3D
var dive_cone_mat: ShaderMaterial

# Held sword emerald-gold aura
var held_overlay: ShaderMaterial
var held_meshes: Array[MeshInstance3D] = []
var held_vfx: Node3D
var held_light: OmniLight3D
var held_glint: MeshInstance3D
var held_glint_mat: ShaderMaterial

# 240 True-3D Tumbling Jade-Gold Dragon Scale Shards (MultiMeshInstance3D)
var shard_mmi: MultiMeshInstance3D
var shard_mm: MultiMesh
var shard_pos: PackedVector3Array = PackedVector3Array()
var shard_vel: PackedVector3Array = PackedVector3Array()
var shard_axis: PackedVector3Array = PackedVector3Array()
var shard_ang_spd: PackedFloat32Array = PackedFloat32Array()
var shard_scale: PackedVector3Array = PackedVector3Array()
var shard_basis: Array[Basis] = []
var shard_age: PackedFloat32Array = PackedFloat32Array()
var shard_max_age: PackedFloat32Array = PackedFloat32Array()
var shard_active := false

var audio_pool: Array[AudioStreamPlayer] = []
var audio_cursor := 0

# Atmosphere cache (stormy jade-celestial twilight, restored cleanly on exit)
var env_cached := false
var orig_sun: DirectionalLight3D
var orig_sun_energy := 1.22
var orig_sun_color := Color.WHITE
var orig_env: Environment
var orig_ambient_color := Color.WHITE
var orig_ambient_energy := 0.33
var orig_fog_color := Color.WHITE
var orig_fog_density := 0.0038
var orig_bg_energy := 1.0

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	head_mesh = extract_first_mesh(HEAD_GLB)
	body_mesh = extract_first_mesh(BODY_GLB)
	tail_mesh = extract_first_mesh(TAIL_GLB)
	claw_mesh = extract_first_mesh(CLAW_GLB)
	cloud_ring_mesh = extract_first_mesh(CLOUD_RING_GLB)
	shard_mesh = extract_first_mesh(SHARD_GLB)
	for i in 8:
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
	cleanup_all()

static func extract_first_mesh(scene_res: PackedScene) -> Mesh:
	if scene_res == null:
		return null
	var inst := scene_res.instantiate()
	var found: Mesh = null
	for child in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh != null:
			found = mi.mesh
			break
	inst.free()
	return found

func play_sfx(pitch: float, vol_db: float) -> void:
	if DisplayServer.get_name() == "headless" or audio_pool.is_empty():
		return
	var p := audio_pool[audio_cursor % audio_pool.size()]
	audio_cursor += 1
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.play()

func resolve_host() -> Node:
	var owner_body := get_parent()
	if owner_body != null and owner_body.get_parent() != null:
		return owner_body.get_parent()
	if get_tree() != null:
		return get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	return null

# ---------------------------------------------------------------------------
# Continuous 3D Dragon & Rider Flight Spline (Shared by Both Visual & Physics!)
# ---------------------------------------------------------------------------
func compute_head_u(elapsed: float) -> float:
	if elapsed < SUMMON_END:
		# Rising burst emerging beneath Ranger during late summon (0.55..0.85 -> u: -0.25..0.06)
		var p := clampf(inverse_lerp(0.52, SUMMON_END, elapsed), 0.0, 1.0)
		return lerpf(-0.26, 0.06, p * p)
	elif elapsed < ASCEND_END:
		# Majestic 270-degree soaring spiral ascent into the clouds (u: 0.06..1.00)
		var p := clampf(inverse_lerp(SUMMON_END, ASCEND_END, elapsed), 0.0, 1.0)
		var smooth := p * p * (3.0 - 2.0 * p)
		return lerpf(0.06, 1.00, smooth)
	elif elapsed < APEX_ROAR_END:
		# Brief dramatic apex crest hover & roar aiming straight at target (u: 1.00..1.16)
		var p := clampf(inverse_lerp(ASCEND_END, APEX_ROAR_END, elapsed), 0.0, 1.0)
		return lerpf(1.00, 1.16, p)
	elif elapsed < SLAM_TIME:
		# Cataclysmic accelerating meteoric dive straight into impact_pos! (u: 1.16..1.56)
		var p := clampf(inverse_lerp(APEX_ROAR_END, SLAM_TIME, elapsed), 0.0, 1.0)
		return lerpf(1.16, 1.56, pow(p, 1.65))
	else:
		# Post-impact dragon body coils triumphantly upward around the thunder pillar! (u: 1.56..2.22)
		var p := clampf(inverse_lerp(SLAM_TIME, TOTAL_DURATION - 0.15, elapsed), 0.0, 1.0)
		return lerpf(1.56, 2.22, 1.0 - pow(1.0 - p, 1.8))

func sample_dragon_point(u: float, elapsed: float) -> Vector3:
	var mid := cast_origin.lerp(impact_pos, 0.55)
	var apex := impact_pos + Vector3(0.0, 6.4, 0.0) - cast_dir * 2.1
	# Pronounced organic Eastern Loong S-curve undulation along the entire body!
	var undulate := sin(u * 17.5 - elapsed * 8.2) * 0.62
	var vert_wave := cos(u * 13.5 - elapsed * 6.5) * 0.36

	if u <= 0.0:
		# Rising cleanly straight up out of the jade portal under the Ranger's feet
		return cast_origin + Vector3(0.0, 0.2 + u * 4.5, 0.0)
	elif u <= 1.0:
		# Majestic 320-degree sinuous rising spiral sweeping wide across the valley sky!
		var angle := lerpf(-0.62 * PI, 1.38 * PI, u)
		var radius := lerpf(2.4, 4.9, sin(u * PI * 0.85)) * (1.0 - 0.26 * pow(u, 2.2))
		var center := cast_origin.lerp(mid, smoothstep(0.0, 0.85, u))
		var spiral_pt := center + (cast_right * cos(angle) + cast_dir * sin(angle)) * radius
		var height := lerpf(0.95, 6.35, pow(u, 0.80))
		var blended := spiral_pt.lerp(Vector3(apex.x, height, apex.z), smoothstep(0.78, 1.0, u))
		blended.y = height + vert_wave * sin(u * PI)
		blended += (cast_right * cos(angle) + cast_dir * sin(angle)) * undulate * sin(u * PI)
		return blended
	elif u <= 1.16:
		var p := (u - 1.0) / 0.16
		var arch_start := apex
		var arch_end := impact_pos + Vector3(0.0, 6.1, 0.0) - cast_dir * 0.9
		var pt := arch_start.lerp(arch_end, p)
		pt.y += sin(p * PI) * 0.55
		return pt
	elif u <= 1.56:
		var p := (u - 1.16) / 0.40
		var dive_start := impact_pos + Vector3(0.0, 6.1, 0.0) - cast_dir * 0.9
		var dive_end := impact_pos + Vector3(0.0, 0.30, 0.0)
		var pt := dive_start.lerp(dive_end, p)
		var s_amp := sin(p * PI) * 0.48
		pt += cast_right * sin(p * TAU * 1.25) * s_amp
		return pt
	else:
		# Post-impact dragon sweeps OUTSIDE a 3.4m -> 5.8m heroic perimeter ring framing the kneeling Ranger!
		var p := clampf((u - 1.56) / 0.66, 0.0, 1.0)
		var coil_ang := lerpf(0.25 * PI, 2.15 * PI, p)
		var coil_r := lerpf(3.35, 5.85, pow(p, 0.65))
		var coil_h := lerpf(0.65, 8.2, pow(p, 0.82))
		return impact_pos + (cast_right * cos(coil_ang) + cast_dir * sin(coil_ang)) * coil_r + Vector3.UP * coil_h

func get_rider_transform(elapsed: float) -> Dictionary:
	# Returns exact world position & facing vector for the Ranger riding the Dragon as ONE!
	if elapsed <= SUMMON_END:
		return {"pos": cast_origin, "forward": cast_dir, "airborne": false}
	elif elapsed < SLAM_TIME:
		var head_u := compute_head_u(elapsed)
		var rider_u := maxf(0.01, head_u - 0.042)
		var p0 := sample_dragon_point(rider_u, elapsed)
		var p1 := sample_dragon_point(rider_u + 0.025, elapsed)
		var fwd := (p1 - p0)
		var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
		var look_dir := flat_fwd.normalized() if flat_fwd.length_squared() > 0.001 else cast_dir
		# Ride gracefully right above the dragon's golden nape crest during ascent,
		# then pull slightly in front of the roaring jaw during the meteor dive!
		var dive_blend := smoothstep(APEX_ROAR_END - 0.04, APEX_ROAR_END + 0.08, elapsed)
		var ride_offset := Vector3(0.0, lerpf(0.88, 0.35, dive_blend), 0.0)
		var world_p := p0 + ride_offset
		# Clamp neatly to ground on final arrival
		if elapsed > SLAM_TIME - 0.08:
			var arr := smoothstep(SLAM_TIME - 0.08, SLAM_TIME, elapsed)
			world_p = world_p.lerp(impact_pos, arr)
		return {"pos": world_p, "forward": look_dir, "airborne": true}
	else:
		return {"pos": impact_pos, "forward": cast_dir, "airborne": false}

static func safe_look_basis(fwd: Vector3, fallback_up: Vector3 = Vector3.UP) -> Basis:
	var f := fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
	var ref_up := fallback_up
	if absf(f.dot(ref_up)) > 0.94:
		ref_up = Vector3.RIGHT
	var right := f.cross(ref_up).normalized()
	var up := right.cross(f).normalized()
	# Godot Basis: +X right, +Y up, -Z forward (matches Blender +Y forward -> glTF -Z!)
	return Basis(right, up, -f)

# ---------------------------------------------------------------------------
# Lifecycle & VFX Triggers
# ---------------------------------------------------------------------------
func start_cast(origin: Vector3, target_point: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		cast_origin = origin
		impact_pos = target_point
		cast_dir = forward.normalized()
		cast_right = cast_dir.cross(Vector3.UP).normalized()
		active_cast = true
		return
	cleanup_all()
	var host := resolve_host()
	if host == null:
		return
	active_cast = true
	cast_origin = origin
	impact_pos = target_point
	cast_dir = Vector3(forward.x, 0.0, forward.z).normalized()
	if cast_dir.length_squared() < 0.01:
		cast_dir = Vector3.FORWARD
	cast_right = cast_dir.cross(Vector3.UP).normalized()
	ascent_ring_1_fired = false
	ascent_ring_2_fired = false
	dive_ring_fired = false
	slam_fired = false
	pillar_age = -1.0
	cloud_rings.clear()
	cache_atmosphere(host)

	vfx_root = Node3D.new()
	vfx_root.name = "AzureDragonVFX"
	host.add_child(vfx_root)
	vfx_root.global_transform = Transform3D.IDENTITY

	# 1. Rotating 15m Jade-Gold Bagua Dragon Ground Array beneath the impact point!
	sigil_mat = ShaderMaterial.new()
	sigil_mat.shader = SIGIL_SHADER
	sigil_mat.set_shader_parameter("fade", 0.0)
	sigil_mat.set_shader_parameter("pulse", 0.0)
	sigil_node = MeshInstance3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(15.6, 15.6)
	sigil_node.mesh = sq
	sigil_node.material_override = sigil_mat
	sigil_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(sigil_node)
	sigil_node.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), impact_pos + Vector3.UP * 0.07)

	# 2. Build the 18m Hand-Sculpted Emerald-Gold Eastern Dragon Assembly!
	build_dragon_assembly()

	# 3. Initial jade-gold invocation ring + rising spirit motes around Ranger
	spawn_ring(origin + Vector3.UP * 0.08, Vector3.UP, JADE_COL, GOLD_COL, 5.2, 0.65)
	var motes := make_jade_motes(70, 2.4, 1.05)
	vfx_root.add_child(motes)
	motes.global_position = origin + Vector3.UP * 0.9

	setup_held_sword_aura()
	CombatSFX.play(self, &"ult_moon_sheathe", 0.94, -6.0, 0.02)

func build_dragon_assembly() -> void:
	dragon_root = Node3D.new()
	dragon_root.name = "SculptedAzureDragon"
	vfx_root.add_child(dragon_root)

	dragon_mat = ShaderMaterial.new()
	dragon_mat.shader = DRAGON_SHADER
	dragon_mat.set_shader_parameter("alpha_mul", 0.0)
	dragon_mat.set_shader_parameter("power_boost", 1.15)
	dragon_mat.set_shader_parameter("flow_speed", 3.0)

	if head_mesh != null:
		head_node = MeshInstance3D.new()
		head_node.mesh = head_mesh
		head_node.material_override = dragon_mat
		head_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dragon_root.add_child(head_node)

	if body_mesh != null:
		body_mm = MultiMesh.new()
		body_mm.transform_format = MultiMesh.TRANSFORM_3D
		body_mm.mesh = body_mesh
		body_mm.instance_count = BODY_SEG_COUNT
		for i in BODY_SEG_COUNT:
			body_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		body_mmi = MultiMeshInstance3D.new()
		body_mmi.multimesh = body_mm
		body_mmi.material_override = dragon_mat
		body_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dragon_root.add_child(body_mmi)

	if tail_mesh != null:
		tail_node = MeshInstance3D.new()
		tail_node.mesh = tail_mesh
		tail_node.material_override = dragon_mat
		tail_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dragon_root.add_child(tail_node)

	claw_nodes.clear()
	if claw_mesh != null:
		for c in 4:
			var cl := MeshInstance3D.new()
			cl.mesh = claw_mesh
			cl.material_override = dragon_mat
			cl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dragon_root.add_child(cl)
			claw_nodes.append(cl)

	dragon_light = OmniLight3D.new()
	dragon_light.light_color = Color(0.32, 0.95, 0.72)
	dragon_light.light_energy = 0.0
	dragon_light.omni_range = 18.0
	dragon_root.add_child(dragon_light)

	# Meteor Dive Energy Vortex Cone wrapping the dragon head during the Act 3 plunge!
	dive_cone_mat = ShaderMaterial.new()
	dive_cone_mat.shader = PILLAR_SHADER
	dive_cone_mat.set_shader_parameter("progress", 0.0)
	dive_cone_mat.set_shader_parameter("intensity", 2.2)
	dive_cone_node = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 2.6
	cone.bottom_radius = 0.25
	cone.height = 5.4
	cone.radial_segments = 24
	cone.cap_top = false
	cone.cap_bottom = false
	dive_cone_node.mesh = cone
	dive_cone_node.material_override = dive_cone_mat
	dive_cone_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dive_cone_node.visible = false
	dragon_root.add_child(dive_cone_node)

func spawn_cloud_ring(pos: Vector3, normal: Vector3, start_scale: Vector3, end_scale: Vector3, dur: float, spin_spd: float) -> void:
	if cloud_ring_mesh == null or not is_instance_valid(vfx_root):
		return
	var mat := ShaderMaterial.new()
	mat.shader = CLOUD_SHADER
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("alpha_mul", 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = cloud_ring_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(mi)

	var up_n := normal.normalized()
	var ref := Vector3.FORWARD if absf(up_n.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var right := up_n.cross(ref).normalized()
	var fwd := right.cross(up_n).normalized()
	var base_b := Basis(right, up_n, fwd)
	mi.global_transform = Transform3D(base_b, pos)
	mi.scale = start_scale

	cloud_rings.append({
		"node": mi,
		"mat": mat,
		"base_basis": base_b,
		"pos": pos,
		"s0": start_scale,
		"s1": end_scale,
		"age": 0.0,
		"dur": dur,
		"spin": spin_spd,
	})

func trigger_impact_slam() -> void:
	if DisplayServer.get_name() == "headless" or slam_fired:
		return
	slam_fired = true
	if not is_instance_valid(vfx_root):
		return

	# 1. Twin Colossal 3D Sculpted Eastern Billowing Cloud Shockwave Rings rolling across the courtyard!
	spawn_cloud_ring(impact_pos + Vector3.UP * 0.55, Vector3.UP,
		Vector3(0.9, 0.75, 0.9), Vector3(5.6, 1.45, 5.6), 1.15, 1.2)
	spawn_cloud_ring(impact_pos + Vector3.UP * 1.45, Vector3.UP,
		Vector3(0.6, 0.65, 0.6), Vector3(4.1, 1.85, 4.1), 0.92, -1.6)

	# 2. Towering 18m Hollow Translucent Jade-Gold Cloud-Thunder Vortex Column!
	pillar_mat = ShaderMaterial.new()
	pillar_mat.shader = PILLAR_SHADER
	pillar_mat.set_shader_parameter("progress", 0.0)
	pillar_mat.set_shader_parameter("intensity", 1.25)
	pillar_node = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 5.4
	cyl.bottom_radius = 3.8
	cyl.height = 17.5
	cyl.radial_segments = 32
	cyl.rings = 10
	cyl.cap_top = false
	cyl.cap_bottom = false
	pillar_node.mesh = cyl
	pillar_node.material_override = pillar_mat
	pillar_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(pillar_node)
	pillar_node.global_position = impact_pos + Vector3.UP * 8.6
	pillar_age = 0.0

	# 3. 180 True-3D Tumbling Emerald-Jade & Liquid-Gold Dragon Scale Shards (zero dead-shard re-upload!)
	spawn_jade_shards(impact_pos + Vector3.UP * 0.9, 180)

	# 4. Crisp Ground Shock Rings + Bursting Jade-Gold Slash Flares + Rising Cloud Motes
	spawn_ring(impact_pos + Vector3.UP * 0.14, Vector3.UP, JADE_COL, GOLD_COL, 18.5, 0.52)
	spawn_ring(impact_pos + Vector3.UP * 0.12, Vector3.UP, GOLD_COL, JADE_COL, 24.5, 0.78)
	for i in 6:
		var ang := float(i) * TAU / 6.0
		var dir_v := Vector3(cos(ang), 0.32, sin(ang)).normalized()
		CombatVFX.spawn_slash_mark(vfx_root, impact_pos + Vector3.UP * 1.2 + dir_v * 2.2,
			Vector3.UP, dir_v, GOLD_COL, JADE_COL, 2.2, 0.36)

	var burst_motes := make_jade_motes(140, 5.2, 1.35)
	burst_motes.one_shot = true
	burst_motes.explosiveness = 0.88
	vfx_root.add_child(burst_motes)
	burst_motes.global_position = impact_pos + Vector3.UP * 1.2

	impact_light = OmniLight3D.new()
	impact_light.light_color = Color(0.24, 0.88, 0.62)
	impact_light.light_energy = 2.6
	impact_light.omni_range = 16.0
	vfx_root.add_child(impact_light)
	impact_light.global_position = impact_pos + Vector3.UP * 4.2

	# Layered thunderous dragon roar + heavy earth-shattering slam!
	CombatSFX.play(self, &"ult_dragon_roar_thunder", 0.88, 0.5, 0.02)
	CombatSFX.play(self, &"attack_hit_heavy", 0.78, -2.0, 0.02)

func trigger_aftershock_pulse(wave_idx: int) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(vfx_root):
		return
	var r_size := 21.0 if wave_idx == 1 else 26.5
	var c_ring := GOLD_COL if wave_idx == 1 else JADE_COL
	spawn_ring(impact_pos + Vector3.UP * 0.14, Vector3.UP, c_ring, CLOUD_WHITE, r_size, 0.48)
	CombatSFX.play(self, &"attack_hit_heavy", 0.68 + float(wave_idx) * 0.08, -5.0, 0.02)

func step_effects(elapsed: float, delta: float, caster_pos: Vector3) -> void:
	if not active_cast or DisplayServer.get_name() == "headless":
		return

	# 1. Stormy Jade-Celestial Twilight Atmosphere
	var mood := smoothstep(0.0, 0.55, elapsed) * (1.0 - smoothstep(3.45, TOTAL_DURATION, elapsed))
	apply_atmosphere_mood(mood)

	# 2. Rotating 15m Jade-Gold Bagua Ground Array
	if is_instance_valid(sigil_node) and sigil_mat != null:
		var sig_fade := smoothstep(0.08, 0.58, elapsed) * (1.0 - smoothstep(3.40, TOTAL_DURATION, elapsed))
		var sig_pulse := exp(-pow((elapsed - SLAM_TIME) / 0.18, 2.0)) * 1.6 \
			+ exp(-pow((elapsed - (SLAM_TIME + 0.24)) / 0.14, 2.0)) * 0.9 \
			+ exp(-pow((elapsed - (SLAM_TIME + 0.50)) / 0.16, 2.0)) * 1.1
		sigil_mat.set_shader_parameter("fade", sig_fade)
		sigil_mat.set_shader_parameter("pulse", sig_pulse)

	# 3. Animate the 18m Hand-Sculpted Spline-Driven Eastern Dragon!
	var head_u := compute_head_u(elapsed)
	var dragon_alpha := smoothstep(0.52, 0.88, elapsed) * (1.0 - smoothstep(3.38, TOTAL_DURATION - 0.10, elapsed))
	var power_boost := 1.0 + smoothstep(APEX_ROAR_END - 0.15, SLAM_TIME, elapsed) * 1.25 \
		* (1.0 - smoothstep(SLAM_TIME + 0.2, SLAM_TIME + 0.85, elapsed))

	if dragon_mat != null:
		dragon_mat.set_shader_parameter("alpha_mul", dragon_alpha)
		dragon_mat.set_shader_parameter("power_boost", power_boost)

	if is_instance_valid(dragon_root):
		dragon_root.visible = dragon_alpha > 0.01
		if dragon_root.visible:
			var h_pos := sample_dragon_point(head_u, elapsed)
			var h_next := sample_dragon_point(head_u + 0.025, elapsed)
			var h_fwd := (h_next - h_pos).normalized()
			var h_basis := safe_look_basis(h_fwd)

			if is_instance_valid(head_node):
				head_node.visible = head_u > -0.04
				head_node.global_transform = Transform3D(h_basis, h_pos)
				head_node.scale = Vector3.ONE * 1.18

			if is_instance_valid(dragon_light):
				dragon_light.global_position = h_pos
				dragon_light.light_energy = dragon_alpha * (1.5 + power_boost * 0.8)

			# Trigger 3D Sculpted Cloud Rings pierced along ascent & dive!
			if not ascent_ring_1_fired and elapsed >= SUMMON_END + 0.04:
				ascent_ring_1_fired = true
				spawn_cloud_ring(cast_origin + Vector3.UP * 1.2, Vector3.UP,
					Vector3(0.75, 0.65, 0.75), Vector3(2.85, 1.10, 2.85), 0.95, 1.4)
				CombatSFX.play(self, &"ult_dragon_roar_thunder", 1.04, -1.0, 0.02)
			if not ascent_ring_2_fired and elapsed >= 1.52:
				ascent_ring_2_fired = true
				spawn_cloud_ring(h_pos, h_fwd, Vector3(0.55, 0.55, 0.55), Vector3(2.35, 1.0, 2.35), 0.85, -1.8)
				CombatSFX.play(self, &"dodge_qinggong", 0.86, -3.5, 0.03)
			if not dive_ring_fired and elapsed >= APEX_ROAR_END + 0.05:
				dive_ring_fired = true
				spawn_cloud_ring(h_pos, h_fwd, Vector3(0.70, 0.60, 0.70), Vector3(3.1, 1.15, 3.1), 0.78, 2.2)
				CombatSFX.play(self, &"dodge_qinggong", 1.08, -2.5, 0.03)

			# Meteor dive energy vortex cone wrapping head during Act 3 plunge!
			if is_instance_valid(dive_cone_node) and dive_cone_mat != null:
				var diving := elapsed >= APEX_ROAR_END and elapsed < SLAM_TIME + 0.05
				dive_cone_node.visible = diving
				if diving:
					# Cylinder +Y aligns with -h_fwd (trailing behind head like a comet!)
					var cone_up := -h_fwd
					var ref_v := Vector3.RIGHT if absf(cone_up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
					var c_x := cone_up.cross(ref_v).normalized()
					var c_z := c_x.cross(cone_up).normalized()
					dive_cone_node.global_transform = Transform3D(Basis(c_x, cone_up, c_z), h_pos - h_fwd * 2.1)
					dive_cone_mat.set_shader_parameter("progress", clampf((elapsed - APEX_ROAR_END) / 0.45, 0.0, 0.45))

			# Position all 34 overlapping sculpted armored body segments in 1 SINGLE MultiMesh draw call!
			if body_mm != null:
				for i in BODY_SEG_COUNT:
					var frac := float(i) / float(max(BODY_SEG_COUNT - 1, 1))
					var su := head_u - float(i + 1) * SEG_STEP
					if su <= -0.02:
						body_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
						if i == 6 and claw_nodes.size() >= 2:
							claw_nodes[0].visible = false
							claw_nodes[1].visible = false
						elif i == 20 and claw_nodes.size() >= 4:
							claw_nodes[2].visible = false
							claw_nodes[3].visible = false
						continue
					var p_cur := sample_dragon_point(su, elapsed)
					var p_fwd := sample_dragon_point(su + 0.022, elapsed)
					var seg_dir := (p_fwd - p_cur).normalized()
					var seg_b := safe_look_basis(seg_dir)
					var girth := lerpf(0.94, 1.12, sin(minf(frac * 3.0, 1.0) * PI * 0.5)) * lerpf(1.0, 0.36, pow(frac, 1.25))
					body_mm.set_instance_transform(i, Transform3D(seg_b.scaled(Vector3(girth, girth, 1.08)), p_cur))

					if i == 6 and claw_nodes.size() >= 2:
						claw_nodes[0].visible = true
						claw_nodes[1].visible = true
						claw_nodes[0].global_transform = Transform3D(seg_b, p_cur + seg_b.x * 0.35 - seg_b.y * 0.15)
						claw_nodes[0].scale = Vector3(1.15, 1.15, 1.15)
						claw_nodes[1].global_transform = Transform3D(seg_b, p_cur - seg_b.x * 0.35 - seg_b.y * 0.15)
						claw_nodes[1].scale = Vector3(-1.15, 1.15, 1.15)
					elif i == 20 and claw_nodes.size() >= 4:
						claw_nodes[2].visible = true
						claw_nodes[3].visible = true
						claw_nodes[2].global_transform = Transform3D(seg_b, p_cur + seg_b.x * 0.28 - seg_b.y * 0.12)
						claw_nodes[2].scale = Vector3(0.95, 0.95, 0.95)
						claw_nodes[3].global_transform = Transform3D(seg_b, p_cur - seg_b.x * 0.28 - seg_b.y * 0.12)
						claw_nodes[3].scale = Vector3(-0.95, 0.95, 0.95)

			if is_instance_valid(tail_node):
				var tu := head_u - float(BODY_SEG_COUNT + 1) * SEG_STEP
				tail_node.visible = tu > -0.02
				if tail_node.visible:
					var tp := sample_dragon_point(tu, elapsed)
					var tp_next := sample_dragon_point(tu + 0.024, elapsed)
					var tb := safe_look_basis((tp_next - tp).normalized())
					tail_node.global_transform = Transform3D(tb, tp)
					tail_node.scale = Vector3.ONE * 0.95

	# 4. Step 3D Sculpted Billowing Cloud Rings
	for i in range(cloud_rings.size() - 1, -1, -1):
		var cr: Dictionary = cloud_rings[i]
		cr["age"] = float(cr["age"]) + delta
		var p := clampf(float(cr["age"]) / float(cr["dur"]), 0.0, 1.0)
		var mi: MeshInstance3D = cr["node"]
		var mat: ShaderMaterial = cr["mat"]
		if not is_instance_valid(mi) or p >= 1.0:
			if is_instance_valid(mi):
				mi.queue_free()
			cloud_rings.remove_at(i)
			continue
		var s0: Vector3 = cr["s0"]
		var s1: Vector3 = cr["s1"]
		var base_b: Basis = cr["base_basis"]
		var rot_b := base_b * Basis(Vector3.UP, float(cr["age"]) * float(cr["spin"]))
		mi.global_transform = Transform3D(rot_b, cr["pos"])
		mi.scale = s0.lerp(s1, pow(p, 0.56))
		mat.set_shader_parameter("progress", p)

	# 5. Step Towering Impact Dragon Thunder Pillar
	if pillar_age >= 0.0 and is_instance_valid(pillar_node) and pillar_mat != null:
		pillar_age += delta
		var pp := clampf(pillar_age / 1.25, 0.0, 1.0)
		pillar_node.visible = pp < 1.0
		if pillar_node.visible:
			pillar_mat.set_shader_parameter("progress", pp)
			var xz := lerpf(0.85, 1.65, pow(pp, 0.45))
			pillar_node.scale = Vector3(xz, lerpf(0.65, 1.15, pow(pp, 0.35)), xz)
			pillar_node.rotate_y(delta * 2.4)
		if is_instance_valid(impact_light):
			impact_light.light_energy = 2.6 * pow(1.0 - pp, 1.6)

	# 6. Held sword emerald-gold resonance aura
	update_held_sword_aura(elapsed)

	# 7. Step 240 True-3D Tumbling Jade-Gold Dragon Scale Shards!
	if shard_active and is_instance_valid(shard_mmi) and shard_mm != null:
		step_jade_shards(delta)

func setup_held_sword_aura() -> void:
	cleanup_held_sword_aura()
	if not is_instance_valid(weapon):
		return
	held_overlay = ShaderMaterial.new()
	held_overlay.shader = RESONATE_SHADER
	held_overlay.set_shader_parameter("flash_color", Color(0.24, 0.96, 0.70))
	held_overlay.set_shader_parameter("strength", 0.0)
	held_meshes.clear()
	for child in weapon.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh != null:
			mi.material_overlay = held_overlay
			held_meshes.append(mi)
	held_vfx = Node3D.new()
	held_vfx.name = "DragonHeldAura"
	weapon.add_child(held_vfx)

	held_glint_mat = ShaderMaterial.new()
	held_glint_mat.shader = PLASMA_SHADER
	held_glint_mat.set_shader_parameter("shape", 2)
	held_glint_mat.set_shader_parameter("tint", GOLD_COL)
	held_glint_mat.set_shader_parameter("billboard", true)
	held_glint_mat.set_shader_parameter("strength", 0.0)
	held_glint = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.72, 0.72)
	held_glint.mesh = q
	held_glint.position = Vector3(0.0, 0.52, 0.0)
	held_glint.material_override = held_glint_mat
	held_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	held_vfx.add_child(held_glint)

	held_light = OmniLight3D.new()
	held_light.light_color = JADE_COL
	held_light.light_energy = 0.0
	held_light.omni_range = 3.6
	held_light.position = Vector3(0.0, 0.55, 0.0)
	held_vfx.add_child(held_light)

func update_held_sword_aura(elapsed: float) -> void:
	if not is_instance_valid(held_vfx):
		return
	var env := smoothstep(0.06, 0.45, elapsed) * (1.0 - smoothstep(3.30, 3.95, elapsed))
	var dive_boost := smoothstep(APEX_ROAR_END - 0.1, SLAM_TIME, elapsed) * (1.0 - smoothstep(SLAM_TIME, SLAM_TIME + 0.35, elapsed))
	var energy := env * 1.15 + dive_boost * 1.4
	if held_overlay != null:
		held_overlay.set_shader_parameter("strength", clampf(energy * 1.1, 0.0, 2.0))
	if held_glint_mat != null:
		held_glint_mat.set_shader_parameter("strength", clampf(env * 0.8 + dive_boost * 1.5, 0.0, 2.2))
	if is_instance_valid(held_light):
		held_light.light_energy = energy * 1.25

func cleanup_held_sword_aura() -> void:
	for mi in held_meshes:
		if is_instance_valid(mi) and mi.material_overlay == held_overlay:
			mi.material_overlay = null
	held_meshes.clear()
	if is_instance_valid(held_vfx):
		held_vfx.queue_free()
	held_vfx = null
	held_overlay = null

func spawn_jade_shards(center: Vector3, count: int) -> void:
	if shard_mesh == null or not is_instance_valid(vfx_root):
		return
	shard_pos.resize(count)
	shard_vel.resize(count)
	shard_axis.resize(count)
	shard_ang_spd.resize(count)
	shard_scale.resize(count)
	shard_basis.resize(count)
	shard_age.resize(count)
	shard_max_age.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.randomize()

	shard_mm = MultiMesh.new()
	shard_mm.transform_format = MultiMesh.TRANSFORM_3D
	shard_mm.mesh = shard_mesh
	shard_mm.instance_count = count

	var mat := ShaderMaterial.new()
	mat.shader = SHARD_SHADER
	shard_mmi = MultiMeshInstance3D.new()
	shard_mmi.multimesh = shard_mm
	shard_mmi.material_override = mat
	shard_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(shard_mmi)

	for i in count:
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(0.4, 3.6)
		var p := center + Vector3(cos(ang) * rad, rng.randf_range(-0.4, 1.4), sin(ang) * rad)
		shard_pos[i] = p

		var out := Vector3(cos(ang), rng.randf_range(0.45, 1.45), sin(ang)).normalized()
		shard_vel[i] = out * rng.randf_range(5.2, 16.5)

		var ax := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		shard_axis[i] = ax.normalized() if ax.length_squared() > 0.01 else Vector3.UP
		shard_ang_spd[i] = rng.randf_range(5.5, 16.0) * (1.0 if rng.randf() > 0.5 else -1.0)
		var init_b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) \
			* Basis(Vector3.RIGHT, rng.randf_range(0.0, TAU)) \
			* Basis(Vector3.FORWARD, rng.randf_range(0.0, TAU))
		shard_basis[i] = init_b

		var s := rng.randf_range(0.28, 0.72)
		shard_scale[i] = Vector3(s, s, s)
		shard_age[i] = 0.0
		shard_max_age[i] = rng.randf_range(0.95, 1.45)
		shard_mm.set_instance_transform(i, Transform3D(init_b.scaled(shard_scale[i]), p))
	shard_active = true

func step_jade_shards(delta: float) -> void:
	var count := shard_pos.size()
	var any_alive := false
	for i in count:
		var prev_age := shard_age[i]
		var max_a := shard_max_age[i]
		if prev_age >= max_a:
			continue
		var age := prev_age + delta
		shard_age[i] = age
		if age >= max_a:
			shard_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), shard_pos[i]))
			continue
		any_alive = true
		var v := shard_vel[i]
		v.y -= 11.4 * delta
		v *= maxf(0.0, 1.0 - 1.25 * delta)
		var p := shard_pos[i] + v * delta
		if p.y < 0.06:
			p.y = 0.06
			v.y = absf(v.y) * 0.28
			v.x *= 0.68
			v.z *= 0.68
		shard_vel[i] = v
		shard_pos[i] = p
		var b: Basis = shard_basis[i].rotated(shard_axis[i], shard_ang_spd[i] * delta).orthonormalized()
		shard_basis[i] = b
		var shrink := 1.0 - smoothstep(0.65, 1.0, age / max_a)
		shard_mm.set_instance_transform(i, Transform3D(b.scaled(shard_scale[i] * shrink), p))
	if not any_alive:
		shard_active = false

func make_jade_motes(count: int, radius: float, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = life
	p.randomness = 0.45
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-16, -4, -16), Vector3(32, 20, 32))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3.UP
	pm.spread = 85.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3.UP * 0.85
	pm.scale_min = 0.35
	pm.scale_max = 1.35
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.72, 0.0),
		Color(1.0, 0.86, 0.38, 0.95),
		Color(0.18, 0.90, 0.66, 0.85),
		Color(0.08, 0.55, 0.44, 0.0),
	])
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	pm.color_ramp = gtex
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.11)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = SPARK_TEX
	mat.vertex_color_use_as_albedo = true
	q.material = mat
	p.draw_pass_1 = q
	p.emitting = true
	return p

func spawn_ring(at: Vector3, normal: Vector3, ring_col: Color, core_col: Color, size: float, dur: float) -> void:
	if is_instance_valid(vfx_root):
		CombatVFX.spawn_shock_ring(vfx_root, at, normal, ring_col, core_col, size, dur)

func cache_atmosphere(host: Node) -> void:
	if env_cached:
		return
	for node in host.find_children("*", "DirectionalLight3D", true, false):
		orig_sun = node as DirectionalLight3D
		orig_sun_energy = orig_sun.light_energy
		orig_sun_color = orig_sun.light_color
		break
	for node in host.find_children("*", "WorldEnvironment", true, false):
		var we := node as WorldEnvironment
		if we.environment != null:
			orig_env = we.environment
			orig_ambient_color = orig_env.ambient_light_color
			orig_ambient_energy = orig_env.ambient_light_energy
			orig_fog_color = orig_env.fog_light_color
			orig_fog_density = orig_env.fog_density
			orig_bg_energy = orig_env.background_energy_multiplier
			break
	env_cached = true

func apply_atmosphere_mood(amount: float) -> void:
	if not env_cached:
		return
	var a := clampf(amount, 0.0, 1.0)
	if is_instance_valid(orig_sun):
		orig_sun.light_energy = lerpf(orig_sun_energy, orig_sun_energy * 0.34, a)
		orig_sun.light_color = orig_sun_color.lerp(Color(0.70, 0.94, 0.86), a)
	if orig_env != null:
		orig_env.ambient_light_color = orig_ambient_color.lerp(Color(0.14, 0.32, 0.28), a)
		orig_env.ambient_light_energy = lerpf(orig_ambient_energy, 0.34, a)
		orig_env.fog_light_color = orig_fog_color.lerp(Color(0.08, 0.20, 0.18), a)
		orig_env.fog_density = lerpf(orig_fog_density, maxf(orig_fog_density, 0.0062), a)
		orig_env.background_energy_multiplier = lerpf(orig_bg_energy, 0.24, a)

func restore_atmosphere(amount: float) -> void:
	apply_atmosphere_mood(1.0 - clampf(amount, 0.0, 1.0))

func end_cast_effects() -> void:
	active_cast = false
	restore_atmosphere(1.0)
	cleanup_all()

func cleanup_all() -> void:
	cleanup_held_sword_aura()
	if is_instance_valid(vfx_root):
		vfx_root.queue_free()
	vfx_root = null
	dragon_root = null
	head_node = null
	body_mmi = null
	body_mm = null
	tail_node = null
	claw_nodes.clear()
	cloud_rings.clear()
	sigil_node = null
	pillar_node = null
	pillar_age = -1.0
	shard_mmi = null
	shard_mm = null
	shard_active = false
	active_cast = false
