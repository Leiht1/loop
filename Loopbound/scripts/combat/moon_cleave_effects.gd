extends Node3D

const MOON_SHADER := preload("res://assets/vfx/moon_cleave/moon_backdrop.gdshader")
const CRESCENT_SHADER := preload("res://assets/vfx/moon_cleave/crescent_wave.gdshader")
const RIFT_SHADER := preload("res://assets/vfx/moon_cleave/space_rift.gdshader")
const SHARD_SHADER := preload("res://assets/vfx/moon_cleave/space_shard.gdshader")
const IMPACT_FRAME_SHADER := preload("res://assets/vfx/moon_cleave/impact_frame.gdshader")
const RESONATE_SHADER := preload("res://assets/vfx/common/hit_flash.gdshader")
const PLASMA_SHADER := preload("res://assets/vfx/energy_thrust/plasma.gdshader")
const RING_SHADER := preload("res://assets/vfx/dash_slash/impact_burst.gdshader")
const SPARK_TEX := preload("res://assets/vfx/dash_slash/spark_01.png")
const HIT_SOUND := preload("res://assets/animations/sword_hit.wav")

const CRESCENT_GLB := preload("res://assets/vfx/moon_cleave/moon_crescent_wave.glb")
const RIFT_GLB := preload("res://assets/vfx/moon_cleave/space_rift_mesh.glb")
const SHARD_GLB := preload("res://assets/vfx/moon_cleave/space_shard.glb")

# Unhurried Master-Samurai 4-Act Rhythm
const CHARGE_END := 0.92
const FLASH_END := 1.16
const SHEATHE_CLICK := 2.26
const SHATTER_TIME := 2.48
const TOTAL_DURATION := 3.85

# Pure Monochrome Silver & Charcoal-Grey Palette (Zero Purple!)
const SILVER_CORE := Color(0.98, 0.99, 1.0)
const STEEL_SILVER := Color(0.68, 0.72, 0.78)
const ASH_GREY := Color(0.42, 0.46, 0.52)
const MOON_LIGHT_COL := Color(0.82, 0.86, 0.92)

var weapon: Node3D
var vfx_root: Node3D
var active_cast := false
var cast_origin := Vector3.ZERO
var cast_dir := Vector3.FORWARD
var rift_start := Vector3.ZERO
var rift_end := Vector3.ZERO
var rift_mid := Vector3.ZERO
var rift_span := 5.2

var crescent_mesh: Mesh
var rift_mesh: Mesh
var shard_mesh: Mesh

var moon_quad: MeshInstance3D
var moon_mat: ShaderMaterial

# Colossal Triple-Layer 3D Crescent Sword-Qi Waves!
var wave_nodes: Array[MeshInstance3D] = []
var wave_mats: Array[ShaderMaterial] = []
var wave_configs: Array = []
var wave_launched := false
var wave_age := 0.0
var wave_origin := Vector3.ZERO

var rift_holder: Node3D
var rift_mats: Array[ShaderMaterial] = []
var pre_shard_mmi: MultiMeshInstance3D
var pre_shard_mm: MultiMesh
var pre_shard_base: Array[Transform3D] = []
var pre_shard_drift: PackedVector3Array = PackedVector3Array()
var rift_opened := false
var rift_shattered := false
var charge_glint_fired := false
var sheathe_clicked := false
var target_marks: Array[Node3D] = []
var night_light: OmniLight3D

# Held sword cold-silver moonlight aura
var held_overlay: ShaderMaterial
var held_meshes: Array[MeshInstance3D] = []
var held_vfx: Node3D
var held_light: OmniLight3D
var held_glint: MeshInstance3D
var held_glint_mat: ShaderMaterial

# Full-screen Monochrome Anime Impact Frame overlay (layer 0 = strictly below HUD!)
var impact_layer: CanvasLayer
var impact_rect: ColorRect
var impact_mat: ShaderMaterial
var impact_elapsed := -1.0
const IMPACT_FRAME_DUR := 0.20

var audio_pool: Array[AudioStreamPlayer] = []
var audio_cursor := 0

# Atmosphere cache (restored cleanly on finish/cancel/exit)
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

# 240 True 3D Tumbling Smoked-Mirror Obsidian Glass Shards (MultiMeshInstance3D physics simulation)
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

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	crescent_mesh = extract_first_mesh(CRESCENT_GLB)
	rift_mesh = extract_first_mesh(RIFT_GLB)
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

func start_cast(origin: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	cleanup_all()
	var host := resolve_host()
	if host == null:
		return
	active_cast = true
	cast_origin = origin
	cast_dir = forward.normalized()
	rift_start = origin
	rift_end = origin + cast_dir * 7.6
	wave_launched = false
	wave_age = 0.0
	rift_opened = false
	rift_shattered = false
	charge_glint_fired = false
	sheathe_clicked = false
	impact_elapsed = -1.0
	target_marks.clear()
	rift_mats.clear()
	wave_nodes.clear()
	wave_mats.clear()
	wave_configs.clear()
	cache_atmosphere(host)

	vfx_root = Node3D.new()
	vfx_root.name = "MoonCleaveVFX"
	host.add_child(vfx_root)
	vfx_root.global_transform = Transform3D.IDENTITY

	# 1. Monumental Cold-Silver Sickle Crescent Moon rising cleanly in the ash-grey midnight sky
	moon_mat = ShaderMaterial.new()
	moon_mat.shader = MOON_SHADER
	moon_mat.set_shader_parameter("fade", 0.0)
	moon_mat.set_shader_parameter("pulse", 0.0)
	moon_mat.set_shader_parameter("spin", 0.0)
	moon_quad = MeshInstance3D.new()
	var mq := QuadMesh.new()
	mq.size = Vector2(12.8, 12.8)
	moon_quad.mesh = mq
	moon_quad.material_override = moon_mat
	moon_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(moon_quad)
	moon_quad.global_position = origin + cast_dir * 14.5 + Vector3.UP * 7.6

	# 2. Cool silver-moonlight OmniLight softly bathing the darkened stone courtyard from above
	night_light = OmniLight3D.new()
	night_light.light_color = MOON_LIGHT_COL
	night_light.light_energy = 0.0
	night_light.omni_range = 16.0
	vfx_root.add_child(night_light)
	night_light.global_position = origin + cast_dir * 3.5 + Vector3.UP * 4.4

	# 3. Drifting cold-silver dust & ash motes gathering around the poised Iai stance
	var charge_motes := make_star_motes(65, 2.2, 0.95)
	vfx_root.add_child(charge_motes)
	charge_motes.global_position = origin + Vector3.UP * 0.9

	# 4. Crisp steel-silver ground focus ring contracting under the crouched swordmaster
	spawn_ring(origin + Vector3.UP * 0.08, Vector3.UP, ASH_GREY, SILVER_CORE, 4.4, 0.72)
	setup_held_sword_aura()
	CombatSFX.play(self, &"dodge_qinggong", 0.82, -7.0, 0.02)

func launch_flash_cut(start_pos: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(vfx_root):
		return
	rift_start = start_pos
	wave_launched = true
	wave_age = 0.0
	wave_origin = start_pos + Vector3.UP * 1.15 + forward * 1.0

	# COLOSSAL TRIPLE-LAYER 3D SILVER-GREY CRESCENT SWORD-QI WAVE!
	# Sweeps massively across the whole courtyard (~22m+ wide) for truly breathtaking scale!
	if crescent_mesh != null:
		var yaw := atan2(-forward.x, -forward.z)
		# [y_off, roll_deg, start_scale, end_scale, travel_dist, duration, intensity]
		wave_configs = [
			[0.10, 17.0, Vector3(2.35, 1.85, 2.25), Vector3(4.45, 2.80, 3.90), 17.0, 0.72, 3.4],
			[0.24, -12.0, Vector3(1.85, 1.45, 1.75), Vector3(3.60, 2.25, 3.20), 19.5, 0.62, 2.6],
			[-0.82, 2.0, Vector3(2.20, 0.85, 2.00), Vector3(4.85, 1.20, 3.60), 15.5, 0.68, 2.0],
		]
		for cfg in wave_configs:
			var wmat := ShaderMaterial.new()
			wmat.shader = CRESCENT_SHADER
			wmat.set_shader_parameter("progress", 0.0)
			wmat.set_shader_parameter("intensity", cfg[6])
			var wnode := MeshInstance3D.new()
			wnode.mesh = crescent_mesh
			wnode.material_override = wmat
			wnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vfx_root.add_child(wnode)
			var w_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(cfg[1]))
			wnode.global_transform = Transform3D(w_basis, wave_origin + Vector3.UP * cfg[0])
			wnode.scale = cfg[2]
			wave_nodes.append(wnode)
			wave_mats.append(wmat)

	# Overwhelming twin crossed silver launch slash flashes + wide ground pressure wave!
	var right := forward.cross(Vector3.UP).normalized()
	CombatVFX.spawn_slash_mark(vfx_root, start_pos + Vector3.UP * 1.15 + forward * 1.1, forward,
		(right + Vector3.UP * 0.28).normalized(), SILVER_CORE, ASH_GREY, 3.2, 0.34)
	CombatVFX.spawn_slash_mark(vfx_root, start_pos + Vector3.UP * 1.15 + forward * 2.4, forward,
		(right - Vector3.UP * 0.22).normalized(), SILVER_CORE, STEEL_SILVER, 2.6, 0.30)
	spawn_ring(start_pos + Vector3.UP * 0.10, Vector3.UP, ASH_GREY, SILVER_CORE, 7.6, 0.42)
	CombatSFX.play(self, &"skill_dash_slash", 0.92, -1.0, 0.02)
	CombatSFX.play(self, &"attack_heavy_swing", 0.85, -3.5, 0.02)

func open_space_rift(start_pos: Vector3, end_pos: Vector3, forward: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(vfx_root) or rift_opened:
		return
	rift_opened = true
	rift_start = start_pos
	rift_end = end_pos
	var flat_dir := Vector3(forward.x, 0.0, forward.z).normalized()
	var right_dir := flat_dir.cross(Vector3.UP).normalized()
	# Grand sweeping space rift (~9.2m) that extends boldly behind the launch point while
	# stopping strictly 1.35m BEHIND the standing Ranger so it is monumental AND never pokes the player!
	var b_pos := end_pos - flat_dir * 1.35
	var a_pos := start_pos - flat_dir * 2.45
	rift_span = clampf(a_pos.distance_to(b_pos), 7.8, 10.6)
	rift_mid = b_pos - flat_dir * (rift_span * 0.5) + Vector3.UP * 1.32

	rift_holder = Node3D.new()
	rift_holder.name = "SuspendedSpaceRift"
	vfx_root.add_child(rift_holder)
	var rift_basis := Basis(flat_dir, Vector3.UP, -right_dir)
	rift_holder.global_transform = Transform3D(rift_basis, rift_mid)

	# Monumental Single Axis-Billboarded Dimensional Space Rift:
	# Locked along the exact 3D slash axis while rotating smoothly around it to face the camera,
	# giving full majestic volume from EVERY angle with ZERO crossed-plane seam lines!
	var q := QuadMesh.new()
	q.size = Vector2(rift_span, 2.65)
	var mat := ShaderMaterial.new()
	mat.shader = RIFT_SHADER
	mat.set_shader_parameter("open_amount", 1.0)
	mat.set_shader_parameter("collapse", 0.0)
	mat.set_shader_parameter("crack_glow", 0.25)
	mat.set_shader_parameter("rim_scale", 1.0)
	rift_mats.append(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rift_holder.add_child(mi)

	pre_shard_base.clear()
	pre_shard_drift.clear()

func mark_cut_target(target: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(vfx_root) or not is_instance_valid(target):
		return
	var pos := target.global_position + Vector3.UP * 1.18
	CombatVFX.spawn_slash_mark(vfx_root, pos, cast_dir,
		(cast_dir.cross(Vector3.UP).normalized() + Vector3.UP * 0.35).normalized(),
		SILVER_CORE, ASH_GREY, 1.85, 0.28)
	var mark := Node3D.new()
	vfx_root.add_child(mark)
	mark.global_position = pos
	for rot_z in [deg_to_rad(28.0), deg_to_rad(-52.0)]:
		var qm := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2.6, 0.24)
		qm.mesh = q
		var sm := ShaderMaterial.new()
		sm.shader = RIFT_SHADER
		sm.set_shader_parameter("open_amount", 1.0)
		sm.set_shader_parameter("crack_glow", 1.2)
		qm.material_override = sm
		qm.rotation.z = rot_z
		qm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.add_child(qm)
	target_marks.append(mark)

func trigger_sheathe_click() -> void:
	if DisplayServer.get_name() == "headless" or sheathe_clicked:
		return
	sheathe_clicked = true
	CombatSFX.play(self, &"ult_moon_sheathe", 1.00, -1.0, 0.015)
	if is_instance_valid(vfx_root) and is_instance_valid(weapon):
		var guard_pos := weapon.to_global(Vector3(0.0, 0.16, 0.0))
		# Iconic razor-sharp pure silver-white 4-point anime sword-sheathe star glint!
		CombatVFX.spawn_slash_mark(vfx_root, guard_pos, cast_dir, Vector3.RIGHT,
			SILVER_CORE, STEEL_SILVER, 1.05, 0.28)
		CombatVFX.spawn_slash_mark(vfx_root, guard_pos, cast_dir, Vector3.UP,
			SILVER_CORE, STEEL_SILVER, 0.62, 0.24)

func trigger_dimensional_shatter() -> void:
	if DisplayServer.get_name() == "headless" or rift_shattered:
		return
	rift_shattered = true
	if is_instance_valid(rift_holder):
		rift_holder.visible = false
	for mk in target_marks:
		if is_instance_valid(mk):
			mk.visible = false

	# 1. FULL-SCREEN MONOCHROME ANIME IMPACT FRAME!
	trigger_impact_frame()

	if is_instance_valid(vfx_root):
		var mid := rift_mid
		var span := rift_span

		# 2. 180 True 3D Tumbling Smoked-Mirror Obsidian Shards erupting along the entire rift!
		spawn_obsidian_shards(mid, span, 180)
		# 3. 150 Lingering shimmering silver-grey starlight dust motes
		var dust := make_star_motes(150, span * 0.65, 1.35)
		dust.one_shot = true
		dust.explosiveness = 0.86
		vfx_root.add_child(dust)
		dust.global_position = mid

		# 4. 8 Massive Criss-Crossing Silver-White Spatial Slash Cuts + 1 Colossal Master Bisector!
		var right := cast_dir.cross(Vector3.UP).normalized()
		var slash_angles := [
			deg_to_rad(24.0), deg_to_rad(-32.0), deg_to_rad(50.0), deg_to_rad(-18.0),
			deg_to_rad(-56.0), deg_to_rad(14.0), deg_to_rad(68.0), deg_to_rad(-42.0),
		]
		for i in slash_angles.size():
			var frac := (float(i) / float(slash_angles.size() - 1)) - 0.5
			var pt := mid + cast_dir * (frac * span * 0.96) + Vector3(0.0, sin(float(i) * 2.1) * 0.62, 0.0)
			var ang: float = slash_angles[i]
			var slash_axis := (cast_dir * cos(ang) + Vector3.UP * sin(ang) + right * sin(float(i) * 1.7) * 0.36).normalized()
			CombatVFX.spawn_slash_mark(vfx_root, pt, right, slash_axis,
				SILVER_CORE, Color(0.32, 0.35, 0.40), 1.95, 0.42)
		CombatVFX.spawn_slash_mark(vfx_root, mid, right, cast_dir,
			SILVER_CORE, ASH_GREY, 3.1, 0.46)

		# 5. Twin massive expanding chrome-silver & ash-grey dimensional shockwave rings
		spawn_ring(Vector3(mid.x, rift_start.y + 0.14, mid.z), Vector3.UP,
			STEEL_SILVER, SILVER_CORE, 18.0, 0.48)
		spawn_ring(Vector3(mid.x, rift_start.y + 0.12, mid.z), Vector3.UP,
			ASH_GREY, STEEL_SILVER, 26.0, 0.72)

	# Eastern resonant bronze gong + obsidian glass shatter + dimensional boom!
	CombatSFX.play(self, &"ult_moon_shatter", 1.00, 0.5, 0.015)

func step_effects(elapsed: float, delta: float, caster_pos: Vector3) -> void:
	if not active_cast or DisplayServer.get_name() == "headless":
		return

	# 1. Silver moonlight nightfall curve (unhurried twilight descent -> serene dawn return)
	var mood := smoothstep(0.0, 0.48, elapsed) * (1.0 - smoothstep(3.15, TOTAL_DURATION, elapsed))
	apply_atmosphere_mood(mood)

	# Pre-launch cold silver hilt-flash warning right before bursting out of Iai crouch (0.84s)!
	if not charge_glint_fired and elapsed >= CHARGE_END - 0.08:
		charge_glint_fired = true
		if is_instance_valid(vfx_root) and is_instance_valid(weapon):
			var gp := weapon.to_global(Vector3(0.0, 0.16, 0.0))
			CombatVFX.spawn_slash_mark(vfx_root, gp, cast_dir, Vector3.RIGHT,
				SILVER_CORE, STEEL_SILVER, 0.88, 0.18)
			CombatSFX.play(self, &"ult_moon_sheathe", 1.12, -4.0, 0.015)

	# 2. Giant Silver Sickle Crescent Moon crowning the midnight sky
	if is_instance_valid(moon_quad) and moon_mat != null:
		var moon_fade := smoothstep(0.06, 0.56, elapsed) * (1.0 - smoothstep(3.05, TOTAL_DURATION, elapsed))
		var moon_pulse := exp(-pow((elapsed - SHATTER_TIME) / 0.16, 2.0)) * 1.45 \
			+ exp(-pow((elapsed - CHARGE_END) / 0.12, 2.0)) * 0.80
		moon_mat.set_shader_parameter("fade", moon_fade)
		moon_mat.set_shader_parameter("pulse", moon_pulse)
		moon_mat.set_shader_parameter("spin", elapsed)
		var cam := get_viewport().get_camera_3d()
		var moon_anchor := (rift_start + rift_end) * 0.5 + cast_dir * 14.5 + Vector3.UP * 7.6
		moon_quad.global_position = moon_anchor
		if cam != null:
			moon_quad.look_at(cam.global_position, Vector3.UP)

	# 3. Colossal Triple-Layer 3D Crescent Sword-Qi Waves sweeping across the battlefield!
	if wave_launched and not wave_nodes.is_empty():
		wave_age += delta
		for i in wave_nodes.size():
			var wn := wave_nodes[i]
			var wm := wave_mats[i]
			if not is_instance_valid(wn) or wm == null:
				continue
			var cfg: Array = wave_configs[i]
			var dur: float = cfg[5]
			var wp := clampf(wave_age / dur, 0.0, 1.0)
			wn.visible = wp < 1.0
			if wn.visible:
				var travel_dist: float = cfg[4]
				wn.global_position = wave_origin + Vector3.UP * cfg[0] + cast_dir * (travel_dist * pow(wp, 0.64))
				var s0: Vector3 = cfg[2]
				var s1: Vector3 = cfg[3]
				wn.scale = s0.lerp(s1, pow(wp, 0.52))
				wm.set_shader_parameter("progress", wp)

	# 4. Suspended Grand Axis-Billboarded Space Rift trembling & collapsing right after sheathe click!
	if rift_opened and not rift_shattered and is_instance_valid(rift_holder):
		var collapse_u := smoothstep(SHEATHE_CLICK - 0.04, SHATTER_TIME - 0.01, elapsed)
		var crack_u := smoothstep(1.45, SHATTER_TIME, elapsed)
		var jit := Vector3(sin(elapsed * 95.0), cos(elapsed * 82.0), sin(elapsed * 73.0)) * (0.008 + collapse_u * 0.055)
		var cam := get_viewport().get_camera_3d()
		var pinch_y := lerpf(1.0, 0.58, collapse_u * collapse_u)
		if cam != null:
			var x_ax := Vector3(cast_dir.x, 0.0, cast_dir.z).normalized()
			var to_cam := cam.global_position - rift_mid
			var z_ax := to_cam - x_ax * to_cam.dot(x_ax)
			if z_ax.length_squared() > 0.001:
				z_ax = z_ax.normalized()
				var y_ax := z_ax.cross(x_ax).normalized()
				var b := Basis(x_ax, y_ax, z_ax).scaled_local(Vector3(1.0, pinch_y, 1.0))
				rift_holder.global_transform = Transform3D(b, rift_mid + jit)
			else:
				rift_holder.global_position = rift_mid + jit
		else:
			rift_holder.global_position = rift_mid + jit
			rift_holder.scale = Vector3(1.0, pinch_y, 1.0)
		for rm in rift_mats:
			rm.set_shader_parameter("collapse", collapse_u)
			rm.set_shader_parameter("crack_glow", 0.30 + crack_u * 2.15)
		if cam != null:
			for mk in target_marks:
				if is_instance_valid(mk):
					mk.look_at(cam.global_position, Vector3.UP)
					mk.scale = Vector3.ONE * lerpf(1.0, 1.42, collapse_u)

	# 5. Held sword cold-silver moonlight aura
	update_held_sword_aura(elapsed)

	# 6. Soft elevated cool silver-white OmniLight (avoids hot white glare puddle at feet!)
	if is_instance_valid(night_light):
		var cut_flash := exp(-pow((elapsed - CHARGE_END) / 0.14, 2.0)) * 2.4
		var shat_flash := exp(-pow((elapsed - SHATTER_TIME) / 0.18, 2.0)) * 3.8
		night_light.light_energy = mood * 0.88 + cut_flash + shat_flash
		night_light.global_position = caster_pos + Vector3.UP * 4.4

	# 7. Step Full-Screen Monochrome Impact Frame shader
	if impact_elapsed >= 0.0 and is_instance_valid(impact_rect) and impact_mat != null:
		impact_elapsed += delta
		var ip := clampf(impact_elapsed / IMPACT_FRAME_DUR, 0.0, 1.0)
		if ip >= 1.0:
			cleanup_impact_frame()
		else:
			impact_mat.set_shader_parameter("phase", ip)
			impact_mat.set_shader_parameter("strength", pow(1.0 - ip, 1.28))

	# 8. Step 240 True 3D Tumbling Mirror-Obsidian Shards!
	if shard_active and is_instance_valid(shard_mmi) and shard_mm != null:
		step_obsidian_shards(delta)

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

func setup_held_sword_aura() -> void:
	cleanup_held_sword_aura()
	if not is_instance_valid(weapon):
		return
	held_overlay = ShaderMaterial.new()
	held_overlay.shader = RESONATE_SHADER
	held_overlay.set_shader_parameter("flash_color", Color(0.88, 0.92, 0.98))
	held_overlay.set_shader_parameter("strength", 0.0)
	held_meshes.clear()
	for child in weapon.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh != null:
			mi.material_overlay = held_overlay
			held_meshes.append(mi)
	held_vfx = Node3D.new()
	held_vfx.name = "MoonHeldAura"
	weapon.add_child(held_vfx)

	held_glint_mat = ShaderMaterial.new()
	held_glint_mat.shader = PLASMA_SHADER
	held_glint_mat.set_shader_parameter("shape", 2)
	held_glint_mat.set_shader_parameter("tint", Color(0.94, 0.96, 1.0))
	held_glint_mat.set_shader_parameter("billboard", true)
	held_glint_mat.set_shader_parameter("strength", 0.0)
	held_glint = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.76, 0.76)
	held_glint.mesh = q
	held_glint.position = Vector3(0.0, 0.22, 0.0)
	held_glint.material_override = held_glint_mat
	held_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	held_vfx.add_child(held_glint)

	held_light = OmniLight3D.new()
	held_light.light_color = Color(0.86, 0.90, 0.96)
	held_light.light_energy = 0.0
	held_light.omni_range = 3.6
	held_light.position = Vector3(0.0, 0.55, 0.0)
	held_vfx.add_child(held_light)

func update_held_sword_aura(elapsed: float) -> void:
	if not is_instance_valid(held_vfx):
		return
	var env := smoothstep(0.06, 0.50, elapsed) * (1.0 - smoothstep(2.95, 3.55, elapsed))
	var click_spike := exp(-pow((elapsed - SHEATHE_CLICK) / 0.075, 2.0)) * 2.1
	var energy := env * 1.15 + click_spike
	if held_overlay != null:
		held_overlay.set_shader_parameter("strength", clampf(energy * 1.15, 0.0, 2.0))
	if held_glint_mat != null:
		var charge_glint := smoothstep(0.25, CHARGE_END, elapsed) * (1.0 - smoothstep(CHARGE_END, CHARGE_END + 0.16, elapsed))
		held_glint_mat.set_shader_parameter("strength", clampf(charge_glint * 1.45 + click_spike * 1.8, 0.0, 2.4))
		held_glint.scale = Vector3.ONE * lerpf(1.35, 0.45, charge_glint)
	if is_instance_valid(held_light):
		held_light.light_energy = energy * 1.05

func cleanup_held_sword_aura() -> void:
	for mi in held_meshes:
		if is_instance_valid(mi) and mi.material_overlay == held_overlay:
			mi.material_overlay = null
	held_meshes.clear()
	if is_instance_valid(held_vfx):
		held_vfx.queue_free()
	held_vfx = null
	held_overlay = null

func spawn_obsidian_shards(center: Vector3, span: float, count: int) -> void:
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

	var right := cast_dir.cross(Vector3.UP).normalized()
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
		var along := rng.randf_range(-span * 0.48, span * 0.48)
		var side := rng.randf_range(-0.72, 0.72)
		var vert := rng.randf_range(-0.52, 0.72)
		var p := center + cast_dir * along + right * side + Vector3.UP * vert
		shard_pos[i] = p

		var out := (right * rng.randf_range(-1.0, 1.0)
			+ Vector3.UP * rng.randf_range(0.14, 1.08)
			+ cast_dir * rng.randf_range(-0.58, 0.58)).normalized()
		shard_vel[i] = out * rng.randf_range(3.6, 13.5)

		var ax := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		shard_axis[i] = ax.normalized() if ax.length_squared() > 0.01 else Vector3.UP
		shard_ang_spd[i] = rng.randf_range(4.8, 15.5) * (1.0 if rng.randf() > 0.5 else -1.0)
		var init_b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) \
			* Basis(Vector3.RIGHT, rng.randf_range(0.0, TAU)) \
			* Basis(Vector3.FORWARD, rng.randf_range(0.0, TAU))
		shard_basis[i] = init_b

		var s := rng.randf_range(0.36, 1.05)
		shard_scale[i] = Vector3(s * rng.randf_range(0.75, 1.28), s * rng.randf_range(0.85, 1.48), s * rng.randf_range(0.26, 0.48))
		shard_age[i] = 0.0
		shard_max_age[i] = rng.randf_range(0.85, 1.38)
		shard_mm.set_instance_transform(i, Transform3D(init_b.scaled(shard_scale[i]), p))
	shard_active = true

func step_obsidian_shards(delta: float) -> void:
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
		v.y -= 10.6 * delta
		v *= maxf(0.0, 1.0 - 1.35 * delta)
		var p := shard_pos[i] + v * delta
		if p.y < 0.05:
			p.y = 0.05
			v.y = absf(v.y) * 0.25
			v.x *= 0.65
			v.z *= 0.65
		shard_vel[i] = v
		shard_pos[i] = p
		var b: Basis = shard_basis[i].rotated(shard_axis[i], shard_ang_spd[i] * delta).orthonormalized()
		shard_basis[i] = b
		var life_u := age / max_a
		var shrink := 1.0 - smoothstep(0.64, 1.0, life_u)
		shard_mm.set_instance_transform(i, Transform3D(b.scaled(shard_scale[i] * shrink), p))
	if not any_alive:
		shard_active = false

func make_star_motes(count: int, radius: float, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = life
	p.randomness = 0.45
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-14, -4, -14), Vector3(28, 16, 28))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3.UP
	pm.spread = 80.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3.UP * 0.55
	pm.scale_min = 0.35
	pm.scale_max = 1.25
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	grad.colors = PackedColorArray([Color(0.98, 0.99, 1.0, 0.0), Color(0.86, 0.90, 0.96, 0.95), Color(0.42, 0.46, 0.52, 0.0)])
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	pm.color_ramp = gtex
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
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
		orig_sun.light_energy = lerpf(orig_sun_energy, orig_sun_energy * 0.24, a)
		orig_sun.light_color = orig_sun_color.lerp(Color(0.76, 0.80, 0.88), a)
	if orig_env != null:
		orig_env.ambient_light_color = orig_ambient_color.lerp(Color(0.20, 0.22, 0.26), a)
		orig_env.ambient_light_energy = lerpf(orig_ambient_energy, 0.26, a)
		orig_env.fog_light_color = orig_fog_color.lerp(Color(0.08, 0.09, 0.11), a)
		orig_env.fog_density = lerpf(orig_fog_density, maxf(orig_fog_density, 0.0068), a)
		orig_env.background_energy_multiplier = lerpf(orig_bg_energy, 0.14, a)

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
	shard_mmi = null
	shard_mm = null
	shard_active = false
	pre_shard_mmi = null
	pre_shard_mm = null
	pre_shard_base.clear()
	pre_shard_drift.clear()
	wave_nodes.clear()
	wave_mats.clear()
	wave_configs.clear()
	target_marks.clear()
	rift_mats.clear()
	active_cast = false
