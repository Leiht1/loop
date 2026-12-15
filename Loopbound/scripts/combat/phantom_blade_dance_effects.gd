extends Node3D

const CLONE_SHADER := preload("res://assets/vfx/phantom_blade_dance/phantom_clone.gdshader")
const SLASH_ARC_SHADER := preload("res://assets/vfx/phantom_blade_dance/crimson_slash_arc.gdshader")
const HEXAGRAM_SHADER := preload("res://assets/vfx/phantom_blade_dance/crimson_hexagram.gdshader")
const HEX_RIBBON_SHADER := preload("res://assets/vfx/phantom_blade_dance/hexagram_ribbon.gdshader")
const PETAL_SHADER := preload("res://assets/vfx/phantom_blade_dance/crimson_petal.gdshader")
const IMPACT_FRAME_SHADER := preload("res://assets/vfx/phantom_blade_dance/crimson_impact_frame.gdshader")
const RESONATE_SHADER := preload("res://assets/vfx/common/hit_flash.gdshader")
const PLASMA_SHADER := preload("res://assets/vfx/energy_thrust/plasma.gdshader")
const SPARK_TEX := preload("res://assets/vfx/dash_slash/spark_01.png")
const HIT_SOUND := preload("res://assets/animations/sword_hit.wav")

const SLASH_ARC_GLB := preload("res://assets/vfx/phantom_blade_dance/crimson_slash_arc.glb")
const PETAL_GLB := preload("res://assets/vfx/phantom_blade_dance/crimson_petal.glb")
const PILLAR_GLB := preload("res://assets/vfx/phantom_blade_dance/hexagram_blade_pillar.glb")

# Four-Act "Eight-Direction Phantom Blade Dance" Timeline (4.25s)
const SPLIT_TIME := 0.34
const DANCE_START := 0.72
const CONVERGE_START := 2.40
const FINALE_TIME := 2.88
const TOTAL_DURATION := 4.25

# Saturated Vermilion-Crimson × Sumi-e Ink Black × Gilded Gold Palette
const CRIMSON_COL := Color(0.96, 0.10, 0.14)
const GOLD_COL := Color(1.0, 0.78, 0.24)
const HOT_WHITE := Color(1.0, 0.94, 0.88)

const HEX_RADIUS := 5.2

var weapon: Node3D
var actor_visual: Node3D
var vfx_root: Node3D
var active_cast := false
var cast_origin := Vector3.ZERO
var arena_center := Vector3.ZERO
var cast_dir := Vector3.FORWARD
var cast_right := Vector3.RIGHT

var slash_arc_mesh: Mesh
var petal_mesh: Mesh
var pillar_mesh: Mesh

# 14m Rotating Crimson-Gold Six-Pointed Star Ground Array
var hex_node: MeshInstance3D
var hex_mat: ShaderMaterial
var crimson_light: OmniLight3D

# 6 REAL Armed 3D Ink-Crimson Phantom Clones + 6 Vertex Seal Spires
var clone_nodes: Array[Node3D] = []
var clone_body_mat: ShaderMaterial
var clone_sword_mat: ShaderMaterial
var clone_vertex_pos: Array[Vector3] = []
var clone_cur_pos: Array[Vector3] = []
var clone_dashes: Array = [] # active clone dash interpolations
var vertex_pillars: Array[MeshInstance3D] = []
var pillar_mat: ShaderMaterial
var clones_spawned := false
var clones_converged := false

# Active Sculpted 3D Crimson Slash Arcs + Suspended 3D Silky Crimson-Gold Hexagram Ribbons!
var active_arcs: Array = []
var cage_chords: Array = []
var vertex_flares: Array[Node3D] = []
var chord_outer_mat: ShaderMaterial
var chord_core_mat: ShaderMaterial
var flare_mat: ShaderMaterial

# Held sword crimson-gold aura
var held_overlay: ShaderMaterial
var held_meshes: Array[MeshInstance3D] = []
var held_vfx: Node3D
var held_light: OmniLight3D
var held_glint: MeshInstance3D
var held_glint_mat: ShaderMaterial

# Full-Screen Crimson & Ink-Black Anime Finish Impact Frame (layer 0 = strictly below HUD!)
var impact_layer: CanvasLayer
var impact_rect: ColorRect
var impact_mat: ShaderMaterial
var impact_elapsed := -1.0
const IMPACT_FRAME_DUR := 0.18

# 260 True-3D Fluttering & Spiralling Crimson Maple/Blossom Petals (MultiMeshInstance3D)
var petal_mmi: MultiMeshInstance3D
var petal_mm: MultiMesh
var petal_pos: PackedVector3Array = PackedVector3Array()
var petal_vel: PackedVector3Array = PackedVector3Array()
var petal_axis: PackedVector3Array = PackedVector3Array()
var petal_ang_spd: PackedFloat32Array = PackedFloat32Array()
var petal_scale: PackedFloat32Array = PackedFloat32Array()
var petal_basis: Array[Basis] = []
var petal_age: PackedFloat32Array = PackedFloat32Array()
var petal_max_age: PackedFloat32Array = PackedFloat32Array()
var petal_phase: PackedFloat32Array = PackedFloat32Array()
var petal_active := false

var audio_pool: Array[AudioStreamPlayer] = []
var audio_cursor := 0

# Atmosphere cache (crimson-charcoal samurai dusk, restored cleanly on exit)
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
	slash_arc_mesh = extract_first_mesh(SLASH_ARC_GLB)
	petal_mesh = extract_first_mesh(PETAL_GLB)
	pillar_mesh = extract_first_mesh(PILLAR_GLB)
	for i in 12:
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

func start_cast(origin: Vector3, center: Vector3, forward: Vector3, visual_node: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		cast_origin = origin
		arena_center = center
		cast_dir = forward.normalized()
		active_cast = true
		return
	cleanup_all()
	var host := resolve_host()
	if host == null:
		return
	active_cast = true
	cast_origin = origin
	arena_center = center
	actor_visual = visual_node
	cast_dir = Vector3(forward.x, 0.0, forward.z).normalized()
	if cast_dir.length_squared() < 0.01:
		cast_dir = Vector3.FORWARD
	cast_right = cast_dir.cross(Vector3.UP).normalized()
	clones_spawned = false
	clones_converged = false
	impact_elapsed = -1.0
	clone_nodes.clear()
	clone_vertex_pos.clear()
	clone_cur_pos.clear()
	clone_dashes.clear()
	vertex_pillars.clear()
	active_arcs.clear()
	cage_chords.clear()
	vertex_flares.clear()
	chord_outer_mat = null
	chord_core_mat = null
	flare_mat = null
	cache_atmosphere(host)

	vfx_root = Node3D.new()
	vfx_root.name = "PhantomBladeDanceVFX"
	host.add_child(vfx_root)
	vfx_root.global_transform = Transform3D.IDENTITY

	# Compute the 6 Hexagram vertices cleanly around arena_center!
	for i in 6:
		var ang := float(i) * TAU / 6.0 + deg_to_rad(30.0)
		var vpos := arena_center + (cast_right * cos(ang) + cast_dir * sin(ang)) * HEX_RADIUS
		vpos.y = arena_center.y
		clone_vertex_pos.append(vpos)
		clone_cur_pos.append(origin)

	# 1. Rotating 14m Vermilion-Gold Six-Pointed Star Ground Seal!
	hex_mat = ShaderMaterial.new()
	hex_mat.shader = HEXAGRAM_SHADER
	hex_mat.set_shader_parameter("fade", 0.0)
	hex_mat.set_shader_parameter("pulse", 0.0)
	hex_node = MeshInstance3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(14.2, 14.2)
	hex_node.mesh = sq
	hex_node.material_override = hex_mat
	hex_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(hex_node)
	hex_node.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), arena_center + Vector3.UP * 0.07)

	# 2. Atmospheric Crimson-Gold OmniLight softly lighting the duel field
	crimson_light = OmniLight3D.new()
	crimson_light.light_color = Color(0.95, 0.22, 0.22)
	crimson_light.light_energy = 0.0
	crimson_light.omni_range = 16.0
	vfx_root.add_child(crimson_light)
	crimson_light.global_position = arena_center + Vector3.UP * 4.2

	# 3. Initial crimson-gold ground stamp ring & floating crimson petals
	spawn_ring(origin + Vector3.UP * 0.08, Vector3.UP, CRIMSON_COL, GOLD_COL, 5.4, 0.45)
	spawn_crimson_petals(arena_center + Vector3.UP * 2.2, 85, false)

	setup_held_sword_aura()
	CombatSFX.play(self, &"dodge_qinggong", 1.06, -4.5, 0.03)

func spawn_six_phantom_clones() -> void:
	if DisplayServer.get_name() == "headless" or clones_spawned or not is_instance_valid(vfx_root) or not is_instance_valid(actor_visual):
		return
	clones_spawned = true

	clone_body_mat = ShaderMaterial.new()
	clone_body_mat.shader = CLONE_SHADER
	clone_body_mat.set_shader_parameter("alpha_mul", 0.96)
	clone_body_mat.set_shader_parameter("energy", 1.85)
	clone_body_mat.set_shader_parameter("is_sword", 0.0)

	clone_sword_mat = ShaderMaterial.new()
	clone_sword_mat.shader = CLONE_SHADER
	clone_sword_mat.set_shader_parameter("alpha_mul", 1.0)
	clone_sword_mat.set_shader_parameter("energy", 2.25)
	clone_sword_mat.set_shader_parameter("is_sword", 1.0)

	# Use PRE-BAKED single-draw-call merged Ranger body & sword ArrayMeshes cached at scene startup!
	# ZERO 40ms mid-combat CPU software skinning bake + cuts 6-clone draw calls from 144 -> 12!
	var cached_body: ArrayMesh = CombatVFX.get_or_bake_ghost_body(actor_visual)
	var cached_sword: ArrayMesh = null
	if actor_visual.has_meta("_cached_ghost_sword_mesh"):
		cached_sword = actor_visual.get_meta("_cached_ghost_sword_mesh") as ArrayMesh
	if cached_sword == null:
		var baked := CombatVFX.prebake_actor_ghost_meshes(actor_visual, weapon)
		cached_body = baked.get("body", cached_body) as ArrayMesh
		cached_sword = baked.get("sword", null) as ArrayMesh

	pillar_mat = ShaderMaterial.new()
	pillar_mat.shader = CLONE_SHADER
	pillar_mat.set_shader_parameter("alpha_mul", 0.62)
	pillar_mat.set_shader_parameter("energy", 1.15)
	pillar_mat.set_shader_parameter("is_sword", 0.22)

	# Instantiate all 6 Armed 3D Ink-Crimson Phantom Clones (just 2 draw calls per clone!)
	for i in 6:
		var clone := Node3D.new()
		clone.name = "CrimsonPhantomClone_%d" % i
		vfx_root.add_child(clone)
		if cached_body != null:
			var mi := MeshInstance3D.new()
			mi.mesh = cached_body
			mi.material_override = clone_body_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			clone.add_child(mi)
		if cached_sword != null:
			var smi := MeshInstance3D.new()
			smi.mesh = cached_sword
			smi.material_override = clone_sword_mat
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			clone.add_child(smi)
		clone.global_position = cast_origin
		clone_nodes.append(clone)

		# Burst-dash clone out from Ranger to its Hexagram vertex!
		var dst: Vector3 = clone_vertex_pos[i]
		var to_center := (arena_center - dst)
		to_center.y = 0.0
		var face_yaw := atan2(-to_center.x, -to_center.z) if to_center.length_squared() > 0.01 else 0.0
		clone_dashes.append({
			"idx": i,
			"from": cast_origin,
			"to": dst,
			"yaw": face_yaw,
			"age": 0.0,
			"dur": 0.24 + float(i) * 0.025,
			"leave_trail": false,
		})

		# Sleek 3D Crimson-Gold Hexagram Seal Spire framing each clone cleanly 0.85m behind the vertex!
		if pillar_mesh != null:
			var pil := MeshInstance3D.new()
			pil.mesh = pillar_mesh
			pil.material_override = pillar_mat
			pil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vfx_root.add_child(pil)
			var out_rad := (dst - arena_center)
			out_rad.y = 0.0
			var pil_pos := dst + (out_rad.normalized() * 0.85 if out_rad.length_squared() > 0.01 else Vector3.ZERO)
			pil.global_position = pil_pos
			pil.scale = Vector3(0.55, 0.82, 0.55)
			vertex_pillars.append(pil)

	CombatSFX.play(self, &"ult_phantom_slash", 1.04, -3.5, 0.03)

func trigger_phantom_strike(strike_idx: int) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(vfx_root) or clone_nodes.size() < 6:
		return
	# 3D Floating Hexagram (六芒星剑阵) Weaving Sequence across the 6 clone vertices!
	# Strikes 0..2: Carve Triangle A (0->2->4->0) at y=1.14m (bold primary star edges)
	# Strikes 3..5: Carve Triangle B (1->3->5->1) at y=1.38m (interlocking 3D 六芒星 complete!)
	# Strikes 6..7: Carve sleek Outer Hexagon Seal (0->1, 2->3, 4->5 then 1->2, 3->4, 5->0) framing the star!
	# Spec format: [clone_idx, src_vertex, dst_vertex, tilt_deg, chord_y, is_primary_star]
	var steps := [
		[[0, 0, 2, 20.0, 1.14, true]],
		[[2, 2, 4, -26.0, 1.14, true]],
		[[4, 4, 0, 32.0, 1.14, true]],
		[[1, 1, 3, -22.0, 1.38, true]],
		[[3, 3, 5, 28.0, 1.38, true]],
		[[5, 5, 1, -34.0, 1.38, true]],
		[[0, 0, 1, 16.0, 1.26, false], [2, 2, 3, -24.0, 1.26, false], [4, 4, 5, 26.0, 1.26, false]],
		[[1, 1, 2, -18.0, 1.26, false], [3, 3, 4, 30.0, 1.26, false], [5, 5, 0, -28.0, 1.26, false]],
	]
	var step_strikes: Array = steps[strike_idx % steps.size()]
	var spawned_arc := false
	for spec in step_strikes:
		var c_idx: int = spec[0]
		var src_v: int = spec[1]
		var dst_v: int = spec[2]
		var tilt_deg: float = spec[3]
		var h_y: float = spec[4]
		var is_star: bool = spec[5]

		var from_p: Vector3 = clone_vertex_pos[src_v]
		var to_p: Vector3 = clone_vertex_pos[dst_v]
		var travel := to_p - from_p
		var flat_t := Vector3(travel.x, 0.0, travel.z)
		var dir_n := flat_t.normalized() if flat_t.length_squared() > 0.01 else cast_dir
		var yaw := atan2(-dir_n.x, -dir_n.z)

		clone_dashes.append({
			"idx": c_idx,
			"from": from_p,
			"to": to_p,
			"yaw": yaw,
			"age": 0.0,
			"dur": 0.145,
			"leave_trail": true,
		})

		# 1. Persistent 3D Floating Crimson-Gold Hexagram Blade-Thread (animates smoothly from from_p -> to_p!)
		var p0 := Vector3(from_p.x, arena_center.y + h_y, from_p.z)
		var p1 := Vector3(to_p.x, arena_center.y + h_y, to_p.z)
		spawn_cage_chord(p0, p1, is_star)

		# Blazing 4-point golden-crimson star flare anchoring each Hexagram vertex!
		if is_star:
			spawn_vertex_flare(p1)
			if strike_idx == 0 or strike_idx == 3:
				spawn_vertex_flare(p0)

		# 2. GIANT, OPULENT DUAL-LAYER 3D CRIMSON-GOLD SLASH WAVES tearing across the arena!
		if not spawned_arc:
			spawned_arc = true
			spawn_crimson_arc(
				arena_center + Vector3.UP * h_y,
				yaw,
				deg_to_rad(tilt_deg),
				Vector3(2.45, 1.85, 2.45),
				Vector3(4.20, 2.65, 4.20),
				0.44,
				2.65
			)
			spawn_crimson_arc(
				arena_center + Vector3.UP * (h_y + 0.16),
				yaw + deg_to_rad(24.0),
				deg_to_rad(-tilt_deg * 0.72),
				Vector3(1.85, 1.45, 1.85),
				Vector3(3.30, 2.15, 3.30),
				0.38,
				2.15
			)
			# Bold Crimson-Gold Target Impact Slash Flare right on the Guard at arena_center!
			var right_n := dir_n.cross(Vector3.UP).normalized()
			CombatVFX.spawn_slash_mark(vfx_root, arena_center + Vector3.UP * h_y,
				dir_n, (right_n * cos(deg_to_rad(tilt_deg)) + Vector3.UP * sin(deg_to_rad(tilt_deg))).normalized(),
				HOT_WHITE, CRIMSON_COL, 2.45, 0.30)
			CombatVFX.spawn_slash_mark(vfx_root, arena_center + Vector3.UP * (h_y + 0.1),
				dir_n, (right_n * cos(deg_to_rad(-tilt_deg)) + Vector3.UP * sin(deg_to_rad(-tilt_deg))).normalized(),
				GOLD_COL, CRIMSON_COL, 1.85, 0.26)

	CombatSFX.play(self, &"ult_phantom_slash", 0.96 + float(strike_idx) * 0.04, -2.2, 0.04)

func spawn_crimson_arc(pos: Vector3, yaw: float, roll_rad: float, s0: Vector3, s1: Vector3, dur: float, energy: float) -> void:
	if slash_arc_mesh == null or not is_instance_valid(vfx_root):
		return
	var mat := ShaderMaterial.new()
	mat.shader = SLASH_ARC_SHADER
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("intensity", energy)
	var mi := MeshInstance3D.new()
	mi.mesh = slash_arc_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(mi)
	var base_b := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, roll_rad)
	mi.global_transform = Transform3D(base_b, pos)
	mi.scale = s0
	active_arcs.append({
		"node": mi,
		"mat": mat,
		"base_b": base_b,
		"pos": pos,
		"s0": s0,
		"s1": s1,
		"age": 0.0,
		"dur": dur,
		"spin": 4.2 if roll_rad >= 0.0 else -4.2,
	})

func ensure_chord_materials() -> void:
	if chord_outer_mat != null and chord_core_mat != null and flare_mat != null:
		return
	# Primary silky sword-qi ribbon material (soft Gaussian feather + gentle flowing qi motion)
	chord_outer_mat = ShaderMaterial.new()
	chord_outer_mat.shader = HEX_RIBBON_SHADER
	chord_outer_mat.set_shader_parameter("is_primary", 1.0)
	chord_outer_mat.set_shader_parameter("fade_alpha", 0.92)

	# Sleeker outer framing sword-qi mist material
	chord_core_mat = ShaderMaterial.new()
	chord_core_mat.shader = HEX_RIBBON_SHADER
	chord_core_mat.set_shader_parameter("is_primary", 0.0)
	chord_core_mat.set_shader_parameter("fade_alpha", 0.78)

	# Soft radial ethereal rose-gold glow orb for the 6 Hexagram vertices (zero hard polygons!)
	flare_mat = ShaderMaterial.new()
	flare_mat.shader = PLASMA_SHADER
	flare_mat.set_shader_parameter("shape", 2)
	flare_mat.set_shader_parameter("tint", Color(1.0, 0.72, 0.56))
	flare_mat.set_shader_parameter("billboard", true)
	flare_mat.set_shader_parameter("strength", 0.92)

func spawn_cage_chord(p0: Vector3, p1: Vector3, is_primary_star := true) -> void:
	if not is_instance_valid(vfx_root):
		return
	var diff := p1 - p0
	var length := diff.length()
	if length < 0.5:
		return
	ensure_chord_materials()
	var dir := diff / length
	var ribbon_w := 0.58 if is_primary_star else 0.34

	# Soft Gaussian-feathered axis-billboarded sword-qi ribbon (1.0m unit width scaled smoothly along local X!)
	var q := QuadMesh.new()
	q.size = Vector2(1.0, ribbon_w)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = chord_outer_mat if is_primary_star else chord_core_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(mi)

	var ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var z_ax := dir.cross(ref).normalized()
	var y_ax := z_ax.cross(dir).normalized()
	var base_basis := Basis(dir, y_ax, z_ax)
	mi.global_transform = Transform3D(base_basis.scaled_local(Vector3(0.05, 1.0, 1.0)), p0)
	cage_chords.append({
		"node": mi,
		"dir": dir,
		"p0": p0,
		"p1": p1,
		"len": length,
		"age": 0.0,
		"dur": 0.14,
	})

func spawn_vertex_flare(pos: Vector3) -> void:
	if not is_instance_valid(vfx_root):
		return
	ensure_chord_materials()
	# Soft glowing rose-gold mist orb softly anchoring each Hexagram vertex (zero sharp diamond edges!)
	var q := QuadMesh.new()
	q.size = Vector2(0.56, 0.56)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = flare_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(mi)
	mi.global_position = pos
	vertex_flares.append(mi)

func trigger_clones_converge(target_center: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or clones_converged or clone_nodes.size() < 6:
		return
	clones_converged = true
	clone_dashes.clear()
	for i in 6:
		var from_p: Vector3 = clone_cur_pos[i]
		var to_p := target_center
		var d := to_p - from_p
		var yaw := atan2(-d.x, -d.z) if Vector2(d.x, d.z).length_squared() > 0.01 else 0.0
		clone_dashes.append({
			"idx": i,
			"from": from_p,
			"to": to_p,
			"yaw": yaw,
			"age": 0.0,
			"dur": 0.36,
			"leave_trail": true,
		})
	if is_instance_valid(vfx_root):
		# Blazing crimson-gold aerial convergence cross-star right as all 6 shadows fuse into the leaping Ranger!
		CombatVFX.spawn_slash_mark(vfx_root, target_center, cast_dir, cast_right,
			GOLD_COL, CRIMSON_COL, 2.4, 0.36)
		CombatVFX.spawn_slash_mark(vfx_root, target_center, cast_dir, Vector3.UP,
			HOT_WHITE, CRIMSON_COL, 1.9, 0.34)
	CombatSFX.play(self, &"ult_moon_sheathe", 1.08, -3.5, 0.02)

func trigger_crimson_finale() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Hide converged clones & pillars + detonate the entire 8-chord crimson blade cage!
	for cn in clone_nodes:
		if is_instance_valid(cn):
			cn.visible = false
	for pil in vertex_pillars:
		if is_instance_valid(pil):
			pil.visible = false
	for ch in cage_chords:
		var ch_node: Node3D = ch["node"]
		if is_instance_valid(ch_node):
			ch_node.visible = false
	for fl in vertex_flares:
		if is_instance_valid(fl):
			fl.visible = false

	# 1. FULL-SCREEN CRIMSON & INK-BLACK ANIME IMPACT FRAME (layer 0 = strictly below HUD!)
	trigger_impact_frame()

	if is_instance_valid(vfx_root):
		# 2. COLOSSAL TRIPLE-LAYER 360-DEGREE + DIAGONAL X-CROSS CRIMSON FULL-MOON FINISHER WAVES!
		var base_yaw := atan2(-cast_dir.x, -cast_dir.z)
		spawn_crimson_arc(arena_center + Vector3.UP * 1.15, base_yaw, deg_to_rad(12.0),
			Vector3(2.8, 2.15, 2.8), Vector3(5.35, 2.95, 5.35), 0.64, 3.0)
		spawn_crimson_arc(arena_center + Vector3.UP * 1.25, base_yaw + PI, deg_to_rad(-14.0),
			Vector3(2.8, 2.15, 2.8), Vector3(5.35, 2.95, 5.35), 0.64, 2.8)
		spawn_crimson_arc(arena_center + Vector3.UP * 1.65, base_yaw + PI * 0.45, deg_to_rad(38.0),
			Vector3(2.3, 1.8, 2.3), Vector3(4.65, 2.45, 4.65), 0.56, 2.5)
		spawn_crimson_arc(arena_center + Vector3.UP * 1.55, base_yaw - PI * 0.45, deg_to_rad(-36.0),
			Vector3(2.2, 1.75, 2.2), Vector3(4.45, 2.35, 4.45), 0.54, 2.3)

		# 3. 8 Radiant Crimson-Gold Finale Slash Marks detonating across the duel field!
		for i in 8:
			var ang := float(i) * TAU / 8.0
			var axis := Vector3(cos(ang), sin(float(i) * 1.7) * 0.55, sin(ang)).normalized()
			CombatVFX.spawn_slash_mark(vfx_root, arena_center + Vector3.UP * 1.2 + axis * 1.9,
				Vector3.UP, axis, HOT_WHITE, CRIMSON_COL, 2.6, 0.40)

		# 4. Twin Expanding Crimson-Gold Ground Shockwave Rings!
		spawn_ring(arena_center + Vector3.UP * 0.14, Vector3.UP, CRIMSON_COL, GOLD_COL, 20.5, 0.54)
		spawn_ring(arena_center + Vector3.UP * 0.12, Vector3.UP, GOLD_COL, CRIMSON_COL, 27.5, 0.80)

		# 5. 190 True-3D Fluttering & Spiralling Crimson Maple/Blossom Petals (zero dead-petal updates!)
		spawn_crimson_petals(arena_center + Vector3.UP * 1.4, 190, true)

	# Heavy resonant crimson sword-saint finisher cleave + impact boom!
	CombatSFX.play(self, &"attack_heavy_swing", 0.78, -1.0, 0.02)
	CombatSFX.play(self, &"ult_moon_shatter", 1.06, 0.0, 0.02)

func step_effects(elapsed: float, delta: float, caster_pos: Vector3) -> void:
	if not active_cast or DisplayServer.get_name() == "headless":
		return

	# 1. Crimson-Charcoal Samurai Dusk Atmosphere
	var mood := smoothstep(0.0, 0.42, elapsed) * (1.0 - smoothstep(3.30, TOTAL_DURATION, elapsed))
	apply_atmosphere_mood(mood)

	# 2. Rotating 14m Six-Pointed Star Hexagram Ground Seal
	if is_instance_valid(hex_node) and hex_mat != null:
		var h_fade := smoothstep(0.06, 0.45, elapsed) * (1.0 - smoothstep(3.25, TOTAL_DURATION, elapsed))
		var h_pulse := exp(-pow((elapsed - FINALE_TIME) / 0.18, 2.0)) * 1.6 \
			+ exp(-pow((elapsed - SPLIT_TIME) / 0.14, 2.0)) * 0.8
		hex_mat.set_shader_parameter("fade", h_fade)
		hex_mat.set_shader_parameter("pulse", h_pulse)

	# 3. Step all 6 Armed 3D Ink-Crimson Phantom Clone Dashes!
	for i in range(clone_dashes.size() - 1, -1, -1):
		var d: Dictionary = clone_dashes[i]
		d["age"] = float(d["age"]) + delta
		var p := clampf(float(d["age"]) / float(d["dur"]), 0.0, 1.0)
		var c_idx: int = d["idx"]
		if c_idx >= 0 and c_idx < clone_nodes.size() and is_instance_valid(clone_nodes[c_idx]):
			var ease_p := 1.0 - pow(1.0 - p, 2.8)
			var cur_p: Vector3 = (d["from"] as Vector3).lerp(d["to"] as Vector3, ease_p)
			clone_cur_pos[c_idx] = cur_p
			var cn := clone_nodes[c_idx]
			cn.global_position = cur_p
			cn.rotation.y = float(d["yaw"])
			# Subtle lean forward during hyper-speed dash!
			cn.rotation.x = deg_to_rad(-16.0 * sin(p * PI))
			# Stretch slightly along dash motion for anime speed feel
			var stretch := 1.0 + 0.16 * sin(p * PI)
			cn.scale = Vector3(1.0 / sqrt(stretch), 1.0, stretch)
		if p >= 1.0:
			if c_idx >= 0 and c_idx < clone_nodes.size() and is_instance_valid(clone_nodes[c_idx]):
				clone_nodes[c_idx].rotation.x = 0.0
				clone_nodes[c_idx].scale = Vector3.ONE
			clone_dashes.remove_at(i)

	# Keep idle poised clones subtly breathing & facing the center enemy!
	if clones_spawned and not clones_converged:
		for i in clone_nodes.size():
			var cn := clone_nodes[i]
			if is_instance_valid(cn) and cn.visible:
				var hovering := false
				for d in clone_dashes:
					if int(d["idx"]) == i:
						hovering = true
						break
				if not hovering:
					var to_c := arena_center - cn.global_position
					to_c.y = 0.0
					if to_c.length_squared() > 0.04:
						cn.rotation.y = atan2(-to_c.x, -to_c.z)

	# Animate Vertex Seal Spires rising crisply + 3D Hexagram Blade Chords weaving smoothly!
	for pil in vertex_pillars:
		if is_instance_valid(pil) and pil.visible:
			pil.rotate_y(delta * 1.8)
	var lift_y := smoothstep(CONVERGE_START, FINALE_TIME, elapsed) * 0.42
	var cam := get_viewport().get_camera_3d()
	for ch in cage_chords:
		var ch_node: MeshInstance3D = ch["node"]
		if not is_instance_valid(ch_node) or not ch_node.visible:
			continue
		ch["age"] = float(ch["age"]) + delta
		var cp := clampf(float(ch["age"]) / float(ch["dur"]), 0.0, 1.0)
		var ease_c := 1.0 - pow(1.0 - cp, 2.6)
		var cur_len := maxf(float(ch["len"]) * ease_c, 0.05)
		var p0_c: Vector3 = ch["p0"]
		var p1_c: Vector3 = ch["p1"]
		var cur_end := p0_c.lerp(p1_c, ease_c)
		var cur_mid := (p0_c + cur_end) * 0.5 + Vector3.UP * lift_y
		var x_ax: Vector3 = ch["dir"]
		var z_ax := Vector3.UP
		if cam != null:
			var to_c := cam.global_position - cur_mid
			var proj := to_c - x_ax * to_c.dot(x_ax)
			if proj.length_squared() > 0.001:
				z_ax = proj.normalized()
		var y_ax := z_ax.cross(x_ax).normalized()
		z_ax = x_ax.cross(y_ax).normalized()
		var b := Basis(x_ax, y_ax, z_ax).scaled_local(Vector3(cur_len, 1.0, 1.0))
		ch_node.global_transform = Transform3D(b, cur_mid)

	# 4. Step Sculpted 3D Crimson Slash Arcs!
	for i in range(active_arcs.size() - 1, -1, -1):
		var a: Dictionary = active_arcs[i]
		a["age"] = float(a["age"]) + delta
		var p := clampf(float(a["age"]) / float(a["dur"]), 0.0, 1.0)
		var mi: MeshInstance3D = a["node"]
		var mat: ShaderMaterial = a["mat"]
		if not is_instance_valid(mi) or p >= 1.0:
			if is_instance_valid(mi):
				mi.queue_free()
			active_arcs.remove_at(i)
			continue
		var s0: Vector3 = a["s0"]
		var s1: Vector3 = a["s1"]
		var rot_b: Basis = (a["base_b"] as Basis) * Basis(Vector3.UP, float(a["age"]) * float(a["spin"]))
		mi.global_transform = Transform3D(rot_b, a["pos"])
		mi.scale = s0.lerp(s1, pow(p, 0.52))
		mat.set_shader_parameter("progress", p)

	# 5. Atmospheric Crimson Dusk OmniLight
	if is_instance_valid(crimson_light):
		var fin_flash := exp(-pow((elapsed - FINALE_TIME) / 0.16, 2.0)) * 3.8
		crimson_light.light_energy = mood * 1.25 + fin_flash
		crimson_light.global_position = arena_center + Vector3.UP * 4.2

	# 6. Held sword crimson-gold aura
	update_held_sword_aura(elapsed)

	# 7. Step Full-Screen Crimson Impact Frame
	if impact_elapsed >= 0.0 and is_instance_valid(impact_rect) and impact_mat != null:
		impact_elapsed += delta
		var ip := clampf(impact_elapsed / IMPACT_FRAME_DUR, 0.0, 1.0)
		if ip >= 1.0:
			cleanup_impact_frame()
		else:
			impact_mat.set_shader_parameter("phase", ip)
			impact_mat.set_shader_parameter("strength", pow(1.0 - ip, 1.3))

	# 8. Step 260 True-3D Fluttering Crimson Petals!
	if petal_active and is_instance_valid(petal_mmi) and petal_mm != null:
		step_crimson_petals(delta)

func trigger_impact_frame() -> void:
	cleanup_impact_frame()
	var host := resolve_host()
	if host == null:
		return
	impact_layer = CanvasLayer.new()
	impact_layer.layer = 0
	host.add_child(impact_layer)
	impact_mat = ShaderMaterial.new()
	impact_mat.shader = IMPACT_FRAME_SHADER
	impact_mat.set_shader_parameter("strength", 1.0)
	impact_mat.set_shader_parameter("phase", 0.0)
	impact_rect = ColorRect.new()
	impact_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	impact_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	impact_rect.material = impact_mat
	impact_layer.add_child(impact_rect)
	impact_elapsed = 0.0

func cleanup_impact_frame() -> void:
	impact_elapsed = -1.0
	if is_instance_valid(impact_layer):
		impact_layer.queue_free()
	impact_layer = null
	impact_rect = null
	impact_mat = null

func spawn_crimson_petals(center: Vector3, count: int, burst: bool) -> void:
	if petal_mesh == null or not is_instance_valid(vfx_root):
		return
	if is_instance_valid(petal_mmi):
		petal_mmi.queue_free()
	petal_pos.resize(count)
	petal_vel.resize(count)
	petal_axis.resize(count)
	petal_ang_spd.resize(count)
	petal_scale.resize(count)
	petal_basis.resize(count)
	petal_age.resize(count)
	petal_max_age.resize(count)
	petal_phase.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.randomize()

	petal_mm = MultiMesh.new()
	petal_mm.transform_format = MultiMesh.TRANSFORM_3D
	petal_mm.mesh = petal_mesh
	petal_mm.instance_count = count

	var mat := ShaderMaterial.new()
	mat.shader = PETAL_SHADER
	petal_mmi = MultiMeshInstance3D.new()
	petal_mmi.multimesh = petal_mm
	petal_mmi.material_override = mat
	petal_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(petal_mmi)

	for i in count:
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(0.4, 3.2 if burst else 6.8)
		var p := center + Vector3(cos(ang) * rad, rng.randf_range(-0.6, 2.4 if burst else 3.8), sin(ang) * rad)
		petal_pos[i] = p

		if burst:
			# Explosive swirling petal storm radiating outward & gently fluttering down!
			var tangent := Vector3(-sin(ang), 0.0, cos(ang))
			var out := (Vector3(cos(ang), rng.randf_range(0.28, 1.05), sin(ang)) + tangent * 0.45).normalized()
			petal_vel[i] = out * rng.randf_range(4.2, 13.8)
		else:
			var tangent := Vector3(-sin(ang), 0.15, cos(ang)).normalized()
			petal_vel[i] = tangent * rng.randf_range(1.2, 3.4)

		var ax := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		petal_axis[i] = ax.normalized() if ax.length_squared() > 0.01 else Vector3.UP
		petal_ang_spd[i] = rng.randf_range(3.5, 11.5) * (1.0 if rng.randf() > 0.5 else -1.0)
		var init_b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) \
			* Basis(Vector3.RIGHT, rng.randf_range(0.0, TAU)) \
			* Basis(Vector3.FORWARD, rng.randf_range(0.0, TAU))
		petal_basis[i] = init_b
		petal_scale[i] = rng.randf_range(0.52, 1.28)
		petal_age[i] = 0.0
		petal_max_age[i] = rng.randf_range(1.25, 2.2) if burst else rng.randf_range(1.8, 2.8)
		petal_phase[i] = rng.randf_range(0.0, TAU)
		petal_mm.set_instance_transform(i, Transform3D(init_b.scaled(Vector3.ONE * petal_scale[i]), p))
	petal_active = true

func step_crimson_petals(delta: float) -> void:
	var count := petal_pos.size()
	var any_alive := false
	for i in count:
		var prev_age := petal_age[i]
		var max_a := petal_max_age[i]
		if prev_age >= max_a:
			continue
		var age := prev_age + delta
		petal_age[i] = age
		if age >= max_a:
			petal_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), petal_pos[i]))
			continue
		any_alive = true
		var v := petal_vel[i]
		# Graceful wind-flutter drag + soft leaf buoyancy so crimson petals dance through the air!
		v.y -= 3.2 * delta
		v *= maxf(0.0, 1.0 - 2.1 * delta)
		var flutter := Vector3(sin(age * 6.5 + petal_phase[i]), cos(age * 4.2 + petal_phase[i]) * 0.4, cos(age * 5.8 + petal_phase[i])) * 1.15
		var p := petal_pos[i] + (v + flutter) * delta
		if p.y < 0.05:
			p.y = 0.05
			v.y = 0.0
			v.x *= 0.7
			v.z *= 0.7
		petal_vel[i] = v
		petal_pos[i] = p
		var b: Basis = petal_basis[i].rotated(petal_axis[i], petal_ang_spd[i] * delta).orthonormalized()
		petal_basis[i] = b
		var shrink := 1.0 - smoothstep(0.68, 1.0, age / max_a)
		petal_mm.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * petal_scale[i] * shrink), p))
	if not any_alive:
		petal_active = false

func setup_held_sword_aura() -> void:
	cleanup_held_sword_aura()
	if not is_instance_valid(weapon):
		return
	held_overlay = ShaderMaterial.new()
	held_overlay.shader = RESONATE_SHADER
	held_overlay.set_shader_parameter("flash_color", CRIMSON_COL)
	held_overlay.set_shader_parameter("strength", 0.0)
	held_meshes.clear()
	for child in weapon.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh != null:
			mi.material_overlay = held_overlay
			held_meshes.append(mi)
	held_vfx = Node3D.new()
	held_vfx.name = "CrimsonHeldAura"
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
	held_glint.position = Vector3(0.0, 0.45, 0.0)
	held_glint.material_override = held_glint_mat
	held_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	held_vfx.add_child(held_glint)

	held_light = OmniLight3D.new()
	held_light.light_color = CRIMSON_COL
	held_light.light_energy = 0.0
	held_light.omni_range = 3.4
	held_light.position = Vector3(0.0, 0.55, 0.0)
	held_vfx.add_child(held_light)

func update_held_sword_aura(elapsed: float) -> void:
	if not is_instance_valid(held_vfx):
		return
	var env := smoothstep(0.06, 0.40, elapsed) * (1.0 - smoothstep(3.30, 3.85, elapsed))
	var fin_boost := exp(-pow((elapsed - FINALE_TIME) / 0.16, 2.0)) * 1.8
	var energy := env * 1.15 + fin_boost
	if held_overlay != null:
		held_overlay.set_shader_parameter("strength", clampf(energy * 1.15, 0.0, 2.0))
	if held_glint_mat != null:
		held_glint_mat.set_shader_parameter("strength", clampf(env * 0.75 + fin_boost * 1.4, 0.0, 2.2))
	if is_instance_valid(held_light):
		held_light.light_energy = energy * 1.15

func cleanup_held_sword_aura() -> void:
	for mi in held_meshes:
		if is_instance_valid(mi) and mi.material_overlay == held_overlay:
			mi.material_overlay = null
	held_meshes.clear()
	if is_instance_valid(held_vfx):
		held_vfx.queue_free()
	held_vfx = null
	held_overlay = null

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
		orig_sun.light_energy = lerpf(orig_sun_energy, orig_sun_energy * 0.28, a)
		orig_sun.light_color = orig_sun_color.lerp(Color(0.92, 0.56, 0.52), a)
	if orig_env != null:
		orig_env.ambient_light_color = orig_ambient_color.lerp(Color(0.24, 0.11, 0.12), a)
		orig_env.ambient_light_energy = lerpf(orig_ambient_energy, 0.28, a)
		orig_env.fog_light_color = orig_fog_color.lerp(Color(0.14, 0.05, 0.06), a)
		orig_env.fog_density = lerpf(orig_fog_density, maxf(orig_fog_density, 0.0066), a)
		orig_env.background_energy_multiplier = lerpf(orig_bg_energy, 0.18, a)

func restore_atmosphere(amount: float) -> void:
	apply_atmosphere_mood(1.0 - clampf(amount, 0.0, 1.0))

func end_cast_effects() -> void:
	active_cast = false
	restore_atmosphere(1.0)
	cleanup_all()

func cleanup_all() -> void:
	cleanup_held_sword_aura()
	cleanup_impact_frame()
	if is_instance_valid(vfx_root):
		vfx_root.queue_free()
	vfx_root = null
	hex_node = null
	clone_nodes.clear()
	clone_dashes.clear()
	vertex_pillars.clear()
	active_arcs.clear()
	cage_chords.clear()
	vertex_flares.clear()
	chord_outer_mat = null
	chord_core_mat = null
	flare_mat = null
	petal_mmi = null
	petal_mm = null
	petal_active = false
	active_cast = false
