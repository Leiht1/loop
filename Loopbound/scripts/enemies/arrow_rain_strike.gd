extends Node3D
class_name ArrowRainStrike

## 远程弓兵「朝天射箭 → 地面红圈预警 → 天降箭雨（严格不可弹反）」演出与判定控制器
## - 地面预警圈严格绑定成品贴图 assets/vfx/combat/vfx_arrow_warning_ring.png + arrow_warning_ring.gdshader
## - 箭矢伤害结算严格标记 unparryable = true（按 F 无法弹反，只能走位或闪避无敌帧躲避）

const RING_TEX_PATH: String = "res://assets/vfx/combat/vfx_arrow_warning_ring.png"
const RING_SHADER: Shader = preload("res://assets/vfx/combat/arrow_warning_ring.gdshader")
const CombatSFXScript: GDScript = preload("res://scripts/audio/combat_sfx.gd")

static var _ring_tex_cache: Texture2D = null
static var _arrow_shaft_mesh: CylinderMesh = null
static var _arrow_tip_mesh: CylinderMesh = null
static var _arrow_fletch_mesh: BoxMesh = null
static var _arrow_shaft_mat: StandardMaterial3D = null
static var _arrow_tip_mat: StandardMaterial3D = null
static var _arrow_fletch_mat: StandardMaterial3D = null
static var _spark_proc: ParticleProcessMaterial = null
static var _spark_mesh: BoxMesh = null

var source_archer: Node3D = null
var target_player: CharacterBody3D = null
var launch_origin: Vector3 = Vector3.ZERO
var impact_point: Vector3 = Vector3.ZERO
var warning_duration: float = 1.20
var impact_lead_time: float = 0.25
var ring_radius: float = 0.75
var damage: float = 16.0
var volley_count: int = 3

var _elapsed: float = 0.0
var _volley_spawned: bool = false
var _impact_resolved: bool = false
var _ring_mesh: MeshInstance3D = null
var _ring_mat: ShaderMaterial = null
var _sky_arrow: Node3D = null
var _falling_arrows: Array[Node3D] = []
var _falling_starts: Array[Vector3] = []
var _falling_ends: Array[Vector3] = []


static func _ensure_shared_assets() -> void:
	if _ring_tex_cache == null:
		if ResourceLoader.exists(RING_TEX_PATH):
			_ring_tex_cache = load(RING_TEX_PATH) as Texture2D
		if _ring_tex_cache == null:
			var abs_p: String = ProjectSettings.globalize_path(RING_TEX_PATH)
			if FileAccess.file_exists(abs_p):
				var img: Image = Image.load_from_file(abs_p)
				if img != null and not img.is_empty():
					_ring_tex_cache = ImageTexture.create_from_image(img)
	if _arrow_shaft_mesh == null:
		_arrow_shaft_mat = StandardMaterial3D.new()
		_arrow_shaft_mat.albedo_color = Color(0.24, 0.19, 0.14, 1.0)
		_arrow_shaft_mat.roughness = 0.72
		_arrow_shaft_mesh = CylinderMesh.new()
		_arrow_shaft_mesh.top_radius = 0.018
		_arrow_shaft_mesh.bottom_radius = 0.022
		_arrow_shaft_mesh.height = 0.92
		_arrow_shaft_mesh.radial_segments = 6
		_arrow_shaft_mesh.material = _arrow_shaft_mat

		_arrow_tip_mat = StandardMaterial3D.new()
		_arrow_tip_mat.albedo_color = Color(0.86, 0.28, 0.22, 1.0)
		_arrow_tip_mat.emission_enabled = true
		_arrow_tip_mat.emission = Color(0.95, 0.24, 0.16, 1.0)
		_arrow_tip_mat.emission_energy_multiplier = 1.65
		_arrow_tip_mat.metallic = 0.7
		_arrow_tip_mat.roughness = 0.3
		_arrow_tip_mesh = CylinderMesh.new()
		_arrow_tip_mesh.top_radius = 0.002
		_arrow_tip_mesh.bottom_radius = 0.044
		_arrow_tip_mesh.height = 0.18
		_arrow_tip_mesh.radial_segments = 6
		_arrow_tip_mesh.material = _arrow_tip_mat

		_arrow_fletch_mat = StandardMaterial3D.new()
		_arrow_fletch_mat.albedo_color = Color(0.90, 0.87, 0.80, 0.95)
		_arrow_fletch_mat.emission_enabled = true
		_arrow_fletch_mat.emission = Color(0.85, 0.82, 0.76, 1.0)
		_arrow_fletch_mat.emission_energy_multiplier = 0.45
		_arrow_fletch_mesh = BoxMesh.new()
		_arrow_fletch_mesh.size = Vector3(0.11, 0.18, 0.012)
		_arrow_fletch_mesh.material = _arrow_fletch_mat

	if _spark_proc == null:
		_spark_proc = ParticleProcessMaterial.new()
		_spark_proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
		_spark_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		_spark_proc.emission_ring_radius = 0.42
		_spark_proc.emission_ring_inner_radius = 0.08
		_spark_proc.emission_ring_height = 0.10
		_spark_proc.emission_ring_axis = Vector3.UP
		_spark_proc.direction = Vector3.UP
		_spark_proc.spread = 58.0
		_spark_proc.initial_velocity_min = 2.6
		_spark_proc.initial_velocity_max = 5.8
		_spark_proc.gravity = Vector3(0.0, -14.0, 0.0)
		_spark_proc.color = Color(0.92, 0.28, 0.18, 0.95)

		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.025, 0.12, 0.025)
		var smat: StandardMaterial3D = StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.albedo_color = Color(0.96, 0.34, 0.22, 0.95)
		smat.emission_enabled = true
		smat.emission = Color(1.0, 0.32, 0.18, 1.0)
		smat.emission_energy_multiplier = 1.65
		_spark_mesh.material = smat


func configure(
	p_archer: Node3D,
	p_player: CharacterBody3D,
	p_launch_origin: Vector3,
	p_impact_point: Vector3,
	p_warning_duration: float,
	p_impact_lead_time: float,
	p_ring_radius: float,
	p_damage: float,
	p_volley_count: int = 3
) -> void:
	source_archer = p_archer
	target_player = p_player
	launch_origin = p_launch_origin
	impact_point = p_impact_point
	warning_duration = maxf(0.45, p_warning_duration)
	impact_lead_time = clampf(p_impact_lead_time, 0.12, warning_duration * 0.45)
	ring_radius = maxf(0.35, p_ring_radius)
	damage = maxf(1.0, p_damage)
	volley_count = clampi(p_volley_count, 1, 5)


func _ready() -> void:
	global_position = impact_point
	_ensure_shared_assets()
	if DisplayServer.get_name() != "headless":
		_build_warning_ring()
		_build_skyward_arrow()


func _build_warning_ring() -> void:
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = RING_SHADER
	if _ring_tex_cache != null:
		_ring_mat.set_shader_parameter("ring_tex", _ring_tex_cache)
	_ring_mat.set_shader_parameter("progress", 0.0)
	_ring_mat.set_shader_parameter("fade_alpha", 1.0)
	_ring_mat.set_shader_parameter("tint_color", Color(1.0, 0.25, 0.18, 1.0))
	_ring_mat.set_shader_parameter("hdr_boost", 1.50)

	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(ring_radius * 2.0, ring_radius * 2.0)
	quad.orientation = PlaneMesh.FACE_Y

	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.name = "ArrowWarningRing"
	_ring_mesh.mesh = quad
	_ring_mesh.material_override = _ring_mat
	_ring_mesh.position = Vector3(0.0, 0.045, 0.0)
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_mesh)


func _create_arrow_visual() -> Node3D:
	var root: Node3D = Node3D.new()
	var shaft: MeshInstance3D = MeshInstance3D.new()
	shaft.mesh = _arrow_shaft_mesh
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shaft)

	var tip: MeshInstance3D = MeshInstance3D.new()
	tip.mesh = _arrow_tip_mesh
	tip.position = Vector3(0.0, 0.52, 0.0)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tip)

	var fletch_a: MeshInstance3D = MeshInstance3D.new()
	fletch_a.mesh = _arrow_fletch_mesh
	fletch_a.position = Vector3(0.0, -0.36, 0.0)
	fletch_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fletch_a)

	var fletch_b: MeshInstance3D = MeshInstance3D.new()
	fletch_b.mesh = _arrow_fletch_mesh
	fletch_b.position = Vector3(0.0, -0.36, 0.0)
	fletch_b.rotation.y = PI * 0.5
	fletch_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fletch_b)

	# 极细淡白风痕拖尾条
	var trail_mesh: CylinderMesh = CylinderMesh.new()
	trail_mesh.top_radius = 0.025
	trail_mesh.bottom_radius = 0.002
	trail_mesh.height = 1.65
	trail_mesh.radial_segments = 5
	var trail_mat: StandardMaterial3D = StandardMaterial3D.new()
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.albedo_color = Color(0.92, 0.88, 0.82, 0.42)
	trail_mesh.material = trail_mat
	var trail: MeshInstance3D = MeshInstance3D.new()
	trail.mesh = trail_mesh
	trail.position = Vector3(0.0, -1.10, 0.0)
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(trail)

	return root


func _build_skyward_arrow() -> void:
	_sky_arrow = _create_arrow_visual()
	_sky_arrow.name = "SkywardArrow"
	add_child(_sky_arrow)
	_sky_arrow.global_position = launch_origin


func _spawn_falling_volley() -> void:
	_volley_spawned = true
	if DisplayServer.get_name() == "headless":
		return
	var offsets: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(0.15, 0.0, 0.10),
		Vector3(-0.14, 0.0, -0.10),
		Vector3(0.10, 0.0, -0.15),
		Vector3(-0.12, 0.0, 0.14),
	]
	for i: int in range(volley_count):
		var off: Vector3 = offsets[i % offsets.size()]
		var end_pos: Vector3 = impact_point + off + Vector3(0.0, 0.22, 0.0)
		var start_pos: Vector3 = end_pos + Vector3(off.x * 1.4, 17.5 + float(i) * 1.2, off.z * 1.4)
		var arrow: Node3D = _create_arrow_visual()
		arrow.name = "FallingArrow_%d" % i
		add_child(arrow)
		arrow.global_position = start_pos
		# 箭头朝下俯冲
		var dir: Vector3 = (end_pos - start_pos).normalized()
		arrow.global_basis = _basis_align_y(dir)
		_falling_arrows.append(arrow)
		_falling_starts.append(start_pos)
		_falling_ends.append(end_pos)


static func _basis_align_y(dir: Vector3) -> Basis:
	var y_axis: Vector3 = dir.normalized()
	var ref: Vector3 = Vector3.RIGHT if absf(y_axis.dot(Vector3.RIGHT)) < 0.92 else Vector3.FORWARD
	var x_axis: Vector3 = y_axis.cross(ref).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	var progress: float = clampf(_elapsed / warning_duration, 0.0, 1.0)
	if _ring_mat != null:
		_ring_mat.set_shader_parameter("progress", progress)

	# 1. 朝天射箭升空段（前 0.34s 疾射入高空）
	if is_instance_valid(_sky_arrow):
		var sky_u: float = clampf(_elapsed / 0.34, 0.0, 1.0)
		var to_target_xz: Vector3 = impact_point - launch_origin
		to_target_xz.y = 0.0
		var sky_target: Vector3 = launch_origin + to_target_xz * 0.14 + Vector3(0.0, 21.0, 0.0)
		var cur_pos: Vector3 = launch_origin.lerp(sky_target, sky_u * sky_u * 0.35 + sky_u * 0.65)
		var sky_dir: Vector3 = (sky_target - launch_origin).normalized()
		_sky_arrow.global_position = cur_pos
		_sky_arrow.global_basis = _basis_align_y(sky_dir)
		if sky_u >= 1.0:
			_sky_arrow.queue_free()
			_sky_arrow = null

	# 2. 落地前 impact_lead_time（0.25s）生成从天而降箭雨
	var fall_start_t: float = maxf(0.05, warning_duration - impact_lead_time)
	if not _volley_spawned and _elapsed >= fall_start_t:
		_spawn_falling_volley()

	if _volley_spawned and not _impact_resolved:
		var fall_u: float = clampf((_elapsed - fall_start_t) / maxf(impact_lead_time, 0.05), 0.0, 1.0)
		var ease_u: float = fall_u * fall_u
		for i: int in range(_falling_arrows.size()):
			var arr: Node3D = _falling_arrows[i]
			if is_instance_valid(arr):
				arr.global_position = _falling_starts[i].lerp(_falling_ends[i], ease_u)

	# 3. 箭矢触地结算（严格不可弹反 unparryable = true）
	if not _impact_resolved and _elapsed >= warning_duration:
		_resolve_impact()

	# 4. 落地后短暂停留并淡出消散
	if _impact_resolved:
		var post_t: float = _elapsed - warning_duration
		if _ring_mat != null:
			_ring_mat.set_shader_parameter("fade_alpha", clampf(1.0 - post_t / 0.24, 0.0, 1.0))
		if post_t >= 0.55:
			queue_free()


func _resolve_impact() -> void:
	_impact_resolved = true
	for i: int in range(_falling_arrows.size()):
		var arr: Node3D = _falling_arrows[i]
		if is_instance_valid(arr):
			arr.global_position = _falling_ends[i]

	if DisplayServer.get_name() != "headless":
		CombatSFXScript.play(self, &"sfx_hit_light", 0.88, -6.5, 0.05)
		var sparks: GPUParticles3D = GPUParticles3D.new()
		sparks.emitting = false
		sparks.amount = 14
		sparks.lifetime = 0.28
		sparks.one_shot = true
		sparks.explosiveness = 0.96
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sparks.process_material = _spark_proc
		sparks.draw_pass_1 = _spark_mesh
		sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		add_child(sparks)
		sparks.position = Vector3(0.0, 0.12, 0.0)
		sparks.restart()
		sparks.emitting = true

	if is_instance_valid(target_player):
		var p_xz: Vector2 = Vector2(target_player.global_position.x, target_player.global_position.z)
		var c_xz: Vector2 = Vector2(impact_point.x, impact_point.z)
		if p_xz.distance_to(c_xz) <= ring_radius:
			if target_player.has_method("receive_incoming_hit"):
				target_player.receive_incoming_hit(source_archer, impact_point + Vector3.UP * 0.9, Vector3.DOWN, damage, true, true)
