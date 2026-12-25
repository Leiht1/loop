extends Node3D
class_name EnemySpawnPortal

## 分波刷怪水墨朱砂传送门演出（严格使用成品贴图 assets/vfx/combat/vfx_enemy_portal.png）
## 节奏：0.35s 旋转展开 → 0.55s 预警维持 → 触发刷怪回调（敌人步出/淡入）→ 0.35s 旋转收拢消散

signal spawn_ready(portal: EnemySpawnPortal)
signal portal_finished(portal: EnemySpawnPortal)

const PORTAL_TEX_PATH: String = "res://assets/vfx/combat/vfx_enemy_portal.png"
const PORTAL_SHADER: Shader = preload("res://assets/vfx/combat/enemy_portal_vortex.gdshader")
const CombatSFXScript: GDScript = preload("res://scripts/audio/combat_sfx.gd")

const OPEN_DURATION: float = 0.35
const HOLD_DURATION: float = 0.55
const SPAWN_AT_ELAPSED: float = 0.65
const CLOSE_DURATION: float = 0.45
const PORTAL_ROTATION_SPEED: float = 2.45

static var _portal_tex_cache: Texture2D = null
static var _ink_proc: ParticleProcessMaterial = null
static var _ink_mesh: BoxMesh = null

var portal_size: float = 2.65
var _elapsed: float = 0.0
var _spawn_fired: bool = false
var _mesh_instance: MeshInstance3D = null
var _portal_mat: ShaderMaterial = null
var _ink_particles: GPUParticles3D = null
var _portal_light: OmniLight3D = null


static func _ensure_assets() -> void:
	if _portal_tex_cache == null:
		if ResourceLoader.exists(PORTAL_TEX_PATH):
			_portal_tex_cache = load(PORTAL_TEX_PATH) as Texture2D
		if _portal_tex_cache == null:
			var abs_p: String = ProjectSettings.globalize_path(PORTAL_TEX_PATH)
			if FileAccess.file_exists(abs_p):
				var img: Image = Image.load_from_file(abs_p)
				if img != null and not img.is_empty():
					_portal_tex_cache = ImageTexture.create_from_image(img)
	if _ink_proc == null:
		_ink_proc = ParticleProcessMaterial.new()
		_ink_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		_ink_proc.emission_ring_radius = 1.05
		_ink_proc.emission_ring_inner_radius = 0.35
		_ink_proc.emission_ring_height = 0.25
		_ink_proc.emission_ring_axis = Vector3.FORWARD
		_ink_proc.direction = Vector3(0.0, 0.35, 1.0)
		_ink_proc.spread = 42.0
		_ink_proc.initial_velocity_min = 0.55
		_ink_proc.initial_velocity_max = 1.55
		_ink_proc.gravity = Vector3(0.0, 0.35, 0.0)
		_ink_proc.color = Color(0.08, 0.06, 0.08, 0.85)

		_ink_mesh = BoxMesh.new()
		_ink_mesh.size = Vector3(0.065, 0.065, 0.065)
		var imat: StandardMaterial3D = StandardMaterial3D.new()
		imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		imat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		imat.albedo_color = Color(0.10, 0.05, 0.06, 0.82)
		_ink_mesh.material = imat


func _ready() -> void:
	_ensure_assets()
	if DisplayServer.get_name() != "headless":
		_build_visuals()
		CombatSFXScript.play(self, &"sfx_elem_ink_cast", 0.72, -6.5, 0.04)


func _build_visuals() -> void:
	_portal_mat = ShaderMaterial.new()
	_portal_mat.shader = PORTAL_SHADER
	if _portal_tex_cache != null:
		_portal_mat.set_shader_parameter("portal_tex", _portal_tex_cache)
	_portal_mat.set_shader_parameter("open_progress", 0.0)
	_portal_mat.set_shader_parameter("spin_speed", 2.65)
	_portal_mat.set_shader_parameter("hdr_boost", 1.35)

	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(portal_size, portal_size)

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "PortalVortexQuad"
	_mesh_instance.mesh = quad
	_mesh_instance.material_override = _portal_mat
	_mesh_instance.position = Vector3(0.0, portal_size * 0.50, 0.0)
	_mesh_instance.rotation_degrees.x = -6.0
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_instance)

	_ink_particles = GPUParticles3D.new()
	_ink_particles.name = "PortalInkParticles"
	_ink_particles.amount = 22
	_ink_particles.lifetime = 0.75
	_ink_particles.emitting = true
	_ink_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ink_particles.process_material = _ink_proc
	_ink_particles.draw_pass_1 = _ink_mesh
	_ink_particles.position = Vector3(0.0, portal_size * 0.48, 0.0)
	add_child(_ink_particles)

	_portal_light = OmniLight3D.new()
	_portal_light.name = "PortalCinnabarLight"
	_portal_light.light_color = Color(0.92, 0.24, 0.16, 1.0)
	_portal_light.light_energy = 0.0
	_portal_light.omni_range = 4.6
	_portal_light.position = Vector3(0.0, portal_size * 0.48, 0.35)
	add_child(_portal_light)


func _process(delta: float) -> void:
	_elapsed += delta
	var total_before_close: float = OPEN_DURATION + HOLD_DURATION
	var total_duration: float = total_before_close + CLOSE_DURATION

	var open_p: float = 1.0
	if _elapsed < OPEN_DURATION:
		var u: float = clampf(_elapsed / OPEN_DURATION, 0.0, 1.0)
		open_p = 1.0 - pow(1.0 - u, 2.2)
	elif _elapsed < total_before_close:
		open_p = 1.0
	else:
		var cu: float = clampf((_elapsed - total_before_close) / CLOSE_DURATION, 0.0, 1.0)
		open_p = 1.0 - cu * cu
		if is_instance_valid(_ink_particles):
			_ink_particles.emitting = false

	if _portal_mat != null:
		_portal_mat.set_shader_parameter("open_progress", open_p)
	if is_instance_valid(_mesh_instance):
		var scl: float = lerpf(0.22, 1.0, open_p)
		_mesh_instance.scale = Vector3(scl, scl, 1.0)
		_mesh_instance.rotation.z -= delta * PORTAL_ROTATION_SPEED
	if is_instance_valid(_portal_light):
		_portal_light.light_energy = 2.1 * open_p

	if not _spawn_fired and _elapsed >= SPAWN_AT_ELAPSED:
		_spawn_fired = true
		spawn_ready.emit(self)

	if _elapsed >= total_duration:
		portal_finished.emit(self)
		queue_free()
