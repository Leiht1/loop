class_name VFXFactory
extends RefCounted

## 通用高级战斗特效底座工厂：
## - 统一暴露三色色彩架构（core_color / edge_color / ink_edge_color），默认无属性锐利银白/冷钢色，
##   支持后续秘境附魔（fire / thunder / ice / wind）按需传参一键换色。
## - 提供程序化横向拉伸噪声纹理缓存（FastNoiseLite）、丝缕溶解刀光材质、空气冲击波环（含锥形破风环）、
##   定向命中星芒爆点（hit_spark_burst）、瞬态弧形刀光与极细穿刺光束。

const SLASH_RIBBON_SHADER := preload("res://assets/shaders/slash_ribbon.gdshader")
const SLASH_CORE_SHADER := preload("res://assets/shaders/slash_ribbon_core.gdshader")
const SHOCKWAVE_RING_SHADER := preload("res://assets/shaders/shockwave_ring.gdshader")
const HIT_STARBURST_SHADER := preload("res://assets/shaders/hit_starburst.gdshader")

# 默认无属性锐利银白 / 冷钢 / 水墨暗边（直剑基准）
const DEFAULT_CORE_COLOR := Color(0.98, 0.99, 1.0)
const DEFAULT_EDGE_COLOR := Color(0.56, 0.70, 0.84)
const DEFAULT_INK_EDGE_COLOR := Color(0.08, 0.11, 0.17)

# 长刀默认无属性：银白清辉 + 青灰水墨气浪 + 浓青墨暗边
const LONG_BLADE_CORE_COLOR := Color(0.96, 0.99, 1.0)
const LONG_BLADE_EDGE_COLOR := Color(0.50, 0.64, 0.78)
const LONG_BLADE_INK_EDGE_COLOR := Color(0.05, 0.08, 0.13)

# 斩马刀默认无属性：高亮度暖白金核心 + 深冷钢灰外层 + 玄铁墨暗边
const ZANBATO_CORE_COLOR := Color(1.0, 0.95, 0.84)
const ZANBATO_EDGE_COLOR := Color(0.56, 0.60, 0.68)
const ZANBATO_INK_EDGE_COLOR := Color(0.06, 0.07, 0.10)
const ZANBATO_GOLD_EDGE_COLOR := Color(0.78, 0.70, 0.52)

# 精准弹反专属视觉记忆点：高亮度白金色核心（HDR）+ 鎏金暖金外焰 + 深琥珀墨暗边
const DEFLECT_GOLD_CORE_COLOR := Color(1.0, 0.97, 0.84)
const DEFLECT_GOLD_EDGE_COLOR := Color(1.0, 0.72, 0.18)
const DEFLECT_GOLD_INK_EDGE_COLOR := Color(0.24, 0.13, 0.03)

const GROUND_DUST_SHADER := preload("res://assets/vfx/dash_slash/ground_dust.gdshader")

static var _streak_noise_tex: Texture2D
static var _radial_noise_tex: Texture2D
static var _cross_beam_mesh: ArrayMesh
static var _cone_ring_mesh: ArrayMesh
static var _rock_chunk_mesh: ArrayMesh
static var _pillar_mesh: ArrayMesh
static var _arc_mesh_cache: Dictionary = {}

# ==============================================================================
# 1. 色彩架构（默认无属性，预留秘境附魔换色接口）
# ==============================================================================

# 元素附魔配置表（V1 实装 &"fire" 与 &"lightning"，数据结构预留 &"ice" 与 &"wind" 暂不实现）
const ELEMENT_CONFIGS: Dictionary = {
	&"none": {
		"implemented": true,
		"core_color": DEFAULT_CORE_COLOR,
		"edge_color": DEFAULT_EDGE_COLOR,
		"ink_edge_color": DEFAULT_INK_EDGE_COLOR,
		"particle_core": DEFAULT_CORE_COLOR,
		"particle_edge": DEFAULT_EDGE_COLOR,
	},
	&"fire": {
		"implemented": true,
		"core_color": Color(1.0, 0.84, 0.36),
		"edge_color": Color(1.0, 0.30, 0.06),
		"ink_edge_color": Color(0.32, 0.03, 0.02),
		"particle_core": Color(1.0, 0.72, 0.20),
		"particle_edge": Color(1.0, 0.24, 0.04),
	},
	&"lightning": {
		"implemented": true,
		"core_color": Color(0.84, 0.98, 1.0),
		"edge_color": Color(0.56, 0.26, 1.0),
		"ink_edge_color": Color(0.14, 0.04, 0.32),
		"particle_core": Color(0.76, 0.96, 1.0),
		"particle_edge": Color(0.62, 0.28, 1.0),
	},
	&"ice": {
		"implemented": false,
		"core_color": Color(0.94, 0.99, 1.0),
		"edge_color": Color(0.42, 0.82, 1.0),
		"ink_edge_color": Color(0.06, 0.15, 0.26),
		"particle_core": Color(0.85, 0.97, 1.0),
		"particle_edge": Color(0.38, 0.82, 1.0),
	},
	&"wind": {
		"implemented": false,
		"core_color": Color(0.94, 1.0, 0.97),
		"edge_color": Color(0.40, 0.88, 0.72),
		"ink_edge_color": Color(0.06, 0.18, 0.15),
		"particle_core": Color(0.86, 1.0, 0.92),
		"particle_edge": Color(0.36, 0.90, 0.68),
	},
}

static func normalize_element_type(raw_element: Variant) -> StringName:
	var key: StringName = StringName(String(raw_element).strip_edges().to_lower())
	if key == &"thunder":
		return &"lightning"
	if key == &"deflect_gold" or key == &"gold":
		return &"deflect_gold"
	if ELEMENT_CONFIGS.has(key):
		return key
	return &"none"

static func is_element_implemented(element_type: StringName) -> bool:
	var norm: StringName = normalize_element_type(element_type)
	if not ELEMENT_CONFIGS.has(norm):
		return false
	var cfg: Dictionary = ELEMENT_CONFIGS[norm] as Dictionary
	return bool(cfg.get("implemented", false))

static func get_deflect_gold_palette() -> Dictionary:
	return {
		"core_color": DEFLECT_GOLD_CORE_COLOR,
		"edge_color": DEFLECT_GOLD_EDGE_COLOR,
		"ink_edge_color": DEFLECT_GOLD_INK_EDGE_COLOR,
	}

static func get_element_palette(element_type: StringName = &"none") -> Dictionary:
	var norm: StringName = normalize_element_type(element_type)
	if norm == &"deflect_gold":
		return get_deflect_gold_palette()
	if ELEMENT_CONFIGS.has(norm):
		var cfg: Dictionary = ELEMENT_CONFIGS[norm] as Dictionary
		if bool(cfg.get("implemented", false)):
			return {
				"core_color": cfg["core_color"] as Color,
				"edge_color": cfg["edge_color"] as Color,
				"ink_edge_color": cfg["ink_edge_color"] as Color,
			}
	return {
		"core_color": DEFAULT_CORE_COLOR,
		"edge_color": DEFAULT_EDGE_COLOR,
		"ink_edge_color": DEFAULT_INK_EDGE_COLOR,
	}

static func get_weapon_palette(weapon_style: StringName = &"straight_sword", element_type: StringName = &"none") -> Dictionary:
	var norm: StringName = normalize_element_type(element_type)
	if norm == &"deflect_gold":
		return get_deflect_gold_palette()
	if norm != &"none" and is_element_implemented(norm):
		return get_element_palette(norm)
	match weapon_style:
		&"long_blade":
			return {
				"core_color": LONG_BLADE_CORE_COLOR,
				"edge_color": LONG_BLADE_EDGE_COLOR,
				"ink_edge_color": LONG_BLADE_INK_EDGE_COLOR,
			}
		&"zanbato":
			return {
				"core_color": ZANBATO_CORE_COLOR,
				"edge_color": ZANBATO_EDGE_COLOR,
				"ink_edge_color": ZANBATO_INK_EDGE_COLOR,
			}
		_:
			return {
				"core_color": DEFAULT_CORE_COLOR,
				"edge_color": DEFAULT_EDGE_COLOR,
				"ink_edge_color": DEFAULT_INK_EDGE_COLOR,
			}

static func _resolve_palette(params: Dictionary) -> Dictionary:
	# F 键金色弹反鎏金色特效优先级永远高于属性色
	if bool(params.get("deflect_gold", false)):
		return get_deflect_gold_palette()
	var elem: StringName = normalize_element_type(params.get("element_type", &"none"))
	var style: StringName = StringName(String(params.get("weapon_style", &"straight_sword")))
	var base: Dictionary = get_weapon_palette(style, elem)
	return {
		"core_color": params.get("core_color", base["core_color"]) as Color,
		"edge_color": params.get("edge_color", base["edge_color"]) as Color,
		"ink_edge_color": params.get("ink_edge_color", base["ink_edge_color"]) as Color,
	}

## 火 / 雷附魔元素粒子扩展（V1 实装 &"fire" 火星余烬与火焰爆点、&"lightning" 高频电弧火花与电光爆点）
static func spawn_element_accent_particles(parent: Node, point: Vector3, direction: Vector3,
		element_type: StringName = &"none", scale: float = 1.0, is_impact: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var norm: StringName = normalize_element_type(element_type)
	if norm != &"fire" and norm != &"lightning":
		return
	var st: SceneTree = parent.get_tree()
	if st == null:
		return
	var cfg: Dictionary = ELEMENT_CONFIGS[norm] as Dictionary
	var p_core: Color = cfg["particle_core"] as Color
	var p_edge: Color = cfg["particle_edge"] as Color
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.UP
	var clamped_scale: float = clampf(scale, 0.55, 2.5)

	if norm == &"fire":
		# 炽火余烬（Ember）GPUParticles3D：暖橙红热核余烬向上飘浮与向外飞溅
		var embers: GPUParticles3D = GPUParticles3D.new()
		embers.emitting = false
		embers.amount = maxi(12, int(round((26.0 if is_impact else 16.0) * clamped_scale)))
		embers.lifetime = clampf(0.42 + clamped_scale * 0.14, 0.38, 0.78)
		embers.one_shot = true
		embers.explosiveness = 0.88 if is_impact else 0.72
		embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var proc: ParticleProcessMaterial = ParticleProcessMaterial.new()
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		proc.emission_sphere_radius = (0.42 if is_impact else 0.58) * clamped_scale
		proc.direction = (dir * 0.45 + Vector3.UP * 0.85).normalized()
		proc.spread = 88.0 if is_impact else 68.0
		proc.initial_velocity_min = 2.4 * clamped_scale
		proc.initial_velocity_max = (8.8 if is_impact else 5.8) * clamped_scale
		proc.gravity = Vector3(0.0, 2.6, 0.0)
		proc.damping_min = 2.8
		proc.damping_max = 5.4
		proc.scale_min = 0.65 * clamped_scale
		proc.scale_max = 1.45 * clamped_scale
		proc.color = p_core
		embers.process_material = proc

		var ember_mesh: BoxMesh = BoxMesh.new()
		ember_mesh.size = Vector3(0.036, 0.056, 0.036)
		var em_mat: StandardMaterial3D = StandardMaterial3D.new()
		em_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		em_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		em_mat.albedo_color = Color(p_core.r, p_core.g, p_core.b, 0.96)
		em_mat.emission_enabled = true
		em_mat.emission = p_core.lerp(p_edge, 0.35)
		em_mat.emission_energy_multiplier = 4.8
		ember_mesh.material = em_mat
		embers.draw_pass_1 = ember_mesh
		embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		parent.add_child(embers)
		embers.global_position = point
		embers.reset_physics_interpolation()
		embers.restart()
		embers.emitting = true
		st.create_timer(embers.lifetime + 0.14).timeout.connect(func() -> void:
			if is_instance_valid(embers):
				embers.queue_free())

		if is_impact:
			var fire_light: OmniLight3D = OmniLight3D.new()
			fire_light.light_color = p_edge.lerp(p_core, 0.45)
			fire_light.light_energy = 2.8 * clamped_scale
			fire_light.omni_range = 3.4 * clamped_scale
			parent.add_child(fire_light)
			fire_light.global_position = point
			var ftw: Tween = fire_light.create_tween()
			ftw.tween_property(fire_light, "light_energy", 0.0, 0.18).set_ease(Tween.EASE_OUT)
			ftw.tween_callback(fire_light.queue_free)
	elif norm == &"lightning":
		# 天雷高频电弧火花 GPUParticles3D：青白核心 + 电光紫高速折线针芒
		var arcs: GPUParticles3D = GPUParticles3D.new()
		arcs.emitting = false
		arcs.amount = maxi(14, int(round((28.0 if is_impact else 16.0) * clamped_scale)))
		arcs.lifetime = clampf(0.14 + clamped_scale * 0.04, 0.13, 0.24)
		arcs.one_shot = true
		arcs.explosiveness = 0.96
		arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var lproc: ParticleProcessMaterial = ParticleProcessMaterial.new()
		lproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		lproc.emission_sphere_radius = (0.35 if is_impact else 0.55) * clamped_scale
		lproc.direction = dir
		lproc.spread = 115.0 if is_impact else 78.0
		lproc.initial_velocity_min = 7.5 * clamped_scale
		lproc.initial_velocity_max = (18.5 if is_impact else 13.5) * clamped_scale
		lproc.gravity = Vector3.ZERO
		lproc.damping_min = 9.0
		lproc.damping_max = 15.0
		lproc.scale_min = 0.70 * clamped_scale
		lproc.scale_max = 1.45 * clamped_scale
		lproc.color = p_core
		arcs.process_material = lproc

		var arc_mesh: BoxMesh = BoxMesh.new()
		arc_mesh.size = Vector3(0.011, 0.24 * clampf(clamped_scale, 0.7, 1.5), 0.011)
		var arc_mat: StandardMaterial3D = StandardMaterial3D.new()
		arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		arc_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		arc_mat.albedo_color = Color(p_core.r, p_core.g, p_core.b, 0.98)
		arc_mat.emission_enabled = true
		arc_mat.emission = p_core.lerp(p_edge, 0.42)
		arc_mat.emission_energy_multiplier = 5.6
		arc_mesh.material = arc_mat
		arcs.draw_pass_1 = arc_mesh
		arcs.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		parent.add_child(arcs)
		arcs.global_position = point
		arcs.reset_physics_interpolation()
		arcs.restart()
		arcs.emitting = true
		st.create_timer(arcs.lifetime + 0.10).timeout.connect(func() -> void:
			if is_instance_valid(arcs):
				arcs.queue_free())

		_spawn_lightning_arc_bolts(parent, point, clamped_scale, 3 if is_impact else 2)
		if is_impact:
			var elec_light: OmniLight3D = OmniLight3D.new()
			elec_light.light_color = p_core.lerp(p_edge, 0.50)
			elec_light.light_energy = 3.2 * clamped_scale
			elec_light.omni_range = 3.8 * clamped_scale
			parent.add_child(elec_light)
			elec_light.global_position = point
			var ltw: Tween = elec_light.create_tween()
			ltw.tween_property(elec_light, "light_energy", 0.0, 0.12).set_ease(Tween.EASE_OUT)
			ltw.tween_callback(elec_light.queue_free)

static func _spawn_lightning_arc_bolts(parent: Node, center: Vector3, scale: float, bolt_count: int) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var im: ImmediateMesh = ImmediateMesh.new()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.84, 0.98, 1.0, 0.96)
	mat.emission_enabled = true
	mat.emission = Color(0.68, 0.42, 1.0)
	mat.emission_energy_multiplier = 6.4
	mi.material_override = mat
	parent.add_child(mi)
	mi.global_position = center
	mi.reset_physics_interpolation()

	var radius: float = 0.85 * clampf(scale, 0.65, 2.2)
	var half_w: float = 0.022 * clampf(scale, 0.7, 1.8)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for _b: int in range(bolt_count):
		var main_dir: Vector3 = Vector3(randf_range(-1.0, 1.0), randf_range(-0.65, 0.85), randf_range(-1.0, 1.0))
		if main_dir.length_squared() < 0.01:
			main_dir = Vector3.RIGHT
		main_dir = main_dir.normalized()
		var side_a: Vector3 = main_dir.cross(Vector3.UP)
		if side_a.length_squared() < 0.01:
			side_a = main_dir.cross(Vector3.RIGHT)
		side_a = side_a.normalized()
		var side_b: Vector3 = main_dir.cross(side_a).normalized()
		var pts: Array[Vector3] = [Vector3.ZERO]
		var segs: int = 5
		for s: int in range(1, segs + 1):
			var frac: float = float(s) / float(segs)
			var jitter: float = (1.0 - absf(frac - 0.5) * 1.4) * radius * 0.28
			var pt: Vector3 = main_dir * (radius * frac) + side_a * randf_range(-jitter, jitter) + side_b * randf_range(-jitter, jitter)
			pts.append(pt)
		for s: int in range(pts.size() - 1):
			var p0: Vector3 = pts[s]
			var p1: Vector3 = pts[s + 1]
			var w0: float = half_w * (1.0 - float(s) / float(pts.size()))
			var w1: float = half_w * (1.0 - float(s + 1) / float(pts.size()))
			for perp: Vector3 in [side_a, side_b]:
				im.surface_add_vertex(p0 - perp * w0)
				im.surface_add_vertex(p0 + perp * w0)
				im.surface_add_vertex(p1 + perp * w1)
				im.surface_add_vertex(p0 - perp * w0)
				im.surface_add_vertex(p1 + perp * w1)
				im.surface_add_vertex(p1 - perp * w1)
	im.surface_end()

	var tw: Tween = mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.13).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)

# ==============================================================================
# 2. 程序化 FastNoiseLite 丝缕噪声纹理（同步生成无缝纹理，首帧立即可用）
# ==============================================================================

static func get_streak_noise_texture() -> Texture2D:
	if _streak_noise_tex != null:
		return _streak_noise_tex
	var noise := FastNoiseLite.new()
	noise.seed = 20261
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.042
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.fractal_lacunarity = 2.15
	noise.fractal_gain = 0.54
	# 生成横向拉伸无缝纹理（宽 256 x 高 128），配合 Shader 的 UV 缩放形成极细密破风气丝
	var img: Image = noise.get_seamless_image(256, 128, false, false, 0.22)
	if img != null:
		img.generate_mipmaps()
		_streak_noise_tex = ImageTexture.create_from_image(img)
		return _streak_noise_tex
	# 回退至 NoiseTexture2D
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 128
	nt.seamless = true
	nt.noise = noise
	_streak_noise_tex = nt
	return _streak_noise_tex

static func get_radial_noise_texture() -> Texture2D:
	if _radial_noise_tex != null:
		return _radial_noise_tex
	var noise := FastNoiseLite.new()
	noise.seed = 90731
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.055
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 3
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.50
	var img: Image = noise.get_seamless_image(128, 128, false, false, 0.25)
	if img != null:
		img.generate_mipmaps()
		_radial_noise_tex = ImageTexture.create_from_image(img)
		return _radial_noise_tex
	var nt := NoiseTexture2D.new()
	nt.width = 128
	nt.height = 128
	nt.seamless = true
	nt.noise = noise
	_radial_noise_tex = nt
	return _radial_noise_tex

# ==============================================================================
# 3. 材质工厂
# ==============================================================================

static func create_slash_ribbon_material(params: Dictionary = {}) -> ShaderMaterial:
	var pal := _resolve_palette(params)
	var mat := ShaderMaterial.new()
	mat.shader = SLASH_RIBBON_SHADER
	mat.set_shader_parameter("core_color", pal["core_color"])
	mat.set_shader_parameter("edge_color", pal["edge_color"])
	mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
	mat.set_shader_parameter("noise_tex", get_streak_noise_texture())
	mat.set_shader_parameter("dissolve_progress", float(params.get("dissolve_progress", 0.0)))
	mat.set_shader_parameter("streak_density", float(params.get("streak_density", 13.0)))
	mat.set_shader_parameter("streak_stretch", float(params.get("streak_stretch", 1.45)))
	mat.set_shader_parameter("flow_speed", float(params.get("flow_speed", 2.8)))
	mat.set_shader_parameter("tail_fray", float(params.get("tail_fray", 1.15)))
	mat.set_shader_parameter("razor_position", float(params.get("razor_position", 0.87)))
	mat.set_shader_parameter("razor_width", float(params.get("razor_width", 0.052)))
	mat.set_shader_parameter("core_hdr", float(params.get("core_hdr", 3.3)))
	mat.set_shader_parameter("edge_hdr", float(params.get("edge_hdr", 1.35)))
	mat.set_shader_parameter("ink_edge_strength", float(params.get("ink_edge_strength", 0.58)))
	mat.set_shader_parameter("opacity_scale", float(params.get("opacity_scale", 0.94)))
	mat.set_shader_parameter("stage_boost", float(params.get("stage_boost", 0.0)))
	mat.set_shader_parameter("head_clip", float(params.get("head_clip", 1.0)))
	mat.render_priority = int(params.get("render_priority", 2))
	return mat

static func create_slash_core_material(params: Dictionary = {}) -> ShaderMaterial:
	var pal := _resolve_palette(params)
	var mat := ShaderMaterial.new()
	mat.shader = SLASH_CORE_SHADER
	mat.set_shader_parameter("core_color", pal["core_color"])
	mat.set_shader_parameter("edge_color", pal["edge_color"])
	mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
	mat.set_shader_parameter("noise_tex", get_streak_noise_texture())
	mat.set_shader_parameter("dissolve_progress", float(params.get("dissolve_progress", 0.0)))
	mat.set_shader_parameter("streak_density", float(params.get("streak_density", 14.0)))
	mat.set_shader_parameter("streak_stretch", float(params.get("streak_stretch", 1.6)))
	mat.set_shader_parameter("flow_speed", float(params.get("flow_speed", 4.5)))
	mat.set_shader_parameter("core_hdr", float(params.get("core_hdr", 4.5)))
	mat.set_shader_parameter("edge_hdr", float(params.get("edge_hdr", 1.6)))
	mat.set_shader_parameter("core_sharpness", float(params.get("core_sharpness", 11.0)))
	mat.set_shader_parameter("opacity_scale", float(params.get("opacity_scale", 0.96)))
	mat.render_priority = int(params.get("render_priority", 3))
	return mat

static func create_shockwave_ring_material(params: Dictionary = {}) -> ShaderMaterial:
	var pal := _resolve_palette(params)
	var mat := ShaderMaterial.new()
	mat.shader = SHOCKWAVE_RING_SHADER
	mat.set_shader_parameter("core_color", pal["core_color"])
	mat.set_shader_parameter("edge_color", pal["edge_color"])
	mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
	mat.set_shader_parameter("noise_tex", get_radial_noise_texture())
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("ring_thickness", float(params.get("ring_thickness", 0.095)))
	mat.set_shader_parameter("radial_streaks", float(params.get("radial_streaks", 14.0)))
	mat.set_shader_parameter("core_hdr", float(params.get("core_hdr", 3.6)))
	mat.set_shader_parameter("edge_hdr", float(params.get("edge_hdr", 1.4)))
	mat.set_shader_parameter("ink_edge_strength", float(params.get("ink_edge_strength", 0.52)))
	mat.set_shader_parameter("opacity_scale", float(params.get("opacity_scale", 0.92)))
	mat.render_priority = int(params.get("render_priority", 2))
	return mat

static func create_starburst_material(params: Dictionary = {}) -> ShaderMaterial:
	var pal := _resolve_palette(params)
	var mat := ShaderMaterial.new()
	mat.shader = HIT_STARBURST_SHADER
	mat.set_shader_parameter("core_color", pal["core_color"])
	mat.set_shader_parameter("edge_color", pal["edge_color"])
	mat.set_shader_parameter("ink_edge_color", pal["ink_edge_color"])
	mat.set_shader_parameter("noise_tex", get_streak_noise_texture())
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("core_hdr", float(params.get("core_hdr", 5.2)))
	mat.set_shader_parameter("edge_hdr", float(params.get("edge_hdr", 1.8)))
	mat.set_shader_parameter("ink_edge_strength", float(params.get("ink_edge_strength", 0.55)))
	mat.set_shader_parameter("opacity_scale", float(params.get("opacity_scale", 0.98)))
	mat.render_priority = int(params.get("render_priority", 4))
	return mat

# ==============================================================================
# 4. 通用空气冲击波环（支持平面冲击环与穿刺锥形破风气环）
# ==============================================================================

static func spawn_shockwave_ring(parent: Node, point: Vector3, normal: Vector3,
		size := 2.6, duration := 0.28, params: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var nrm := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var cone_depth := float(params.get("cone_depth", 0.0))
	var advance_dist := float(params.get("advance_dist", 0.0))

	var mi := MeshInstance3D.new()
	if cone_depth > 0.001:
		mi.mesh = _get_cone_ring_mesh()
	else:
		var quad := QuadMesh.new()
		quad.size = Vector2(1.0, 1.0)
		mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := create_shockwave_ring_material(params)
	mi.material_override = mat
	parent.add_child(mi)

	var up := Vector3.UP if absf(nrm.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var base_basis := Basis.looking_at(nrm, up)
	if cone_depth <= 0.001:
		# QuadMesh 法线为 +Z，因此令 +Z 对齐 nrm
		base_basis = Basis.looking_at(-nrm, up)
	var start_scale := Vector3(size * 0.72, size * 0.72, cone_depth if cone_depth > 0.001 else 1.0)
	var end_scale := Vector3(size * 1.18, size * 1.18, (cone_depth * 1.35) if cone_depth > 0.001 else 1.0)
	mi.global_transform = Transform3D(base_basis.scaled_local(start_scale), point)
	mi.reset_physics_interpolation()

	var end_pos := point + nrm * advance_dist
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void:
		if not is_instance_valid(mi):
			return
		var ease_v := 1.0 - pow(1.0 - v, 2.4)
		mat.set_shader_parameter("progress", v)
		var cur_s := start_scale.lerp(end_scale, ease_v)
		mi.global_transform = Transform3D(base_basis.scaled_local(cur_s), point.lerp(end_pos, ease_v))
	, 0.0, 1.0, duration)
	tw.tween_callback(mi.queue_free)

# ==============================================================================
# 5. 定向命中星芒爆点（hit_spark_burst）：2~3 道交叉锐利十字星芒 + 高速拉丝火星
# ==============================================================================

static func spawn_hit_spark_burst(parent: Node, point: Vector3, hit_normal: Vector3,
		sweep_dir: Vector3, scale := 1.0, params: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var pal := _resolve_palette(params)
	var core_col: Color = pal["core_color"]
	var edge_col: Color = pal["edge_color"]

	var nrm := hit_normal.normalized() if hit_normal.length_squared() > 0.0001 else Vector3.BACK
	var vp := parent.get_viewport()
	var camera := vp.get_camera_3d() if vp != null else null
	var view_dir := (camera.global_position - point).normalized() if camera != null else nrm
	if view_dir.is_zero_approx():
		view_dir = Vector3.BACK

	# 主切向：优先贴合挥砍/穿刺方向并投影到面向镜头的清晰展示面
	var primary_axis := sweep_dir.slide(view_dir)
	if primary_axis.length_squared() < 0.001:
		primary_axis = Vector3.RIGHT.slide(view_dir)
	if primary_axis.length_squared() < 0.001:
		primary_axis = Vector3.RIGHT
	primary_axis = primary_axis.normalized()
	var cross_axis := view_dir.cross(primary_axis).normalized()

	var slash_count := clampi(int(params.get("slash_count", 3)), 2, 3)
	var duration := float(params.get("duration", 0.17))
	var burst_root := Node3D.new()
	parent.add_child(burst_root)
	burst_root.global_position = point + view_dir * 0.22
	burst_root.reset_physics_interpolation()

	# 2~3 道交叉细长锐利十字星芒切割线
	var angle_offsets: Array[float] = [
		randf_range(-0.14, 0.14),
		PI * 0.5 + randf_range(-0.24, 0.24),
		randf_range(0.58, 0.92) * (1.0 if randf() > 0.5 else -1.0),
	]
	var length_mults: Array[float] = [2.25, 1.55, 1.15]
	var width_mults: Array[float] = [0.23, 0.17, 0.13]

	for i in range(slash_count):
		var ang := angle_offsets[i]
		var axis_x := (primary_axis * cos(ang) + cross_axis * sin(ang)).normalized()
		var axis_y := view_dir.cross(axis_x).normalized()
		var blade_basis := Basis(axis_x, axis_y, view_dir)

		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		var len_m := length_mults[i] * scale
		var wid_m := width_mults[i] * scale
		q.size = Vector2(len_m, wid_m)
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var s_params := params.duplicate()
		s_params["core_hdr"] = float(params.get("core_hdr", 5.2)) * (1.0 if i == 0 else (0.86 if i == 1 else 0.72))
		var smat := create_starburst_material(s_params)
		mi.material_override = smat
		burst_root.add_child(mi)
		mi.global_transform = Transform3D(blade_basis, burst_root.global_position + view_dir * (0.015 * float(i)))
		mi.reset_physics_interpolation()

		var line_dur := duration * (1.0 if i == 0 else (0.88 if i == 1 else 0.74))
		var tw := mi.create_tween().set_parallel()
		tw.tween_method(func(v: float) -> void:
			smat.set_shader_parameter("progress", v)
		, 0.0, 1.0, line_dur)
		tw.tween_property(mi, "scale", Vector3(1.28, 0.55, 1.0), line_dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)

	# 清理星芒根节点
	var root_timer := parent.get_tree().create_timer(duration + 0.06)
	root_timer.timeout.connect(func() -> void:
		if is_instance_valid(burst_root):
			burst_root.queue_free())

	# 高速飞溅细碎火花粒子（沿受击法线与挥斩切向高速喷射）
	var spark_amount := int(params.get("spark_amount", maxi(10, int(round(14.0 * scale)))))
	if spark_amount > 0:
		var spark_life := float(params.get("spark_lifetime", clampf(0.18 + scale * 0.07, 0.16, 0.34)))
		var sparks := GPUParticles3D.new()
		sparks.amount = spark_amount
		sparks.lifetime = spark_life
		sparks.one_shot = true
		sparks.explosiveness = 0.96
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var emit_dir := (sweep_dir.normalized() * 0.58 + nrm * 0.30 + Vector3.UP * 0.24).normalized()
		var proc := ParticleProcessMaterial.new()
		proc.direction = emit_dir
		proc.spread = float(params.get("spark_spread", 58.0))
		proc.initial_velocity_min = float(params.get("spark_vel_min", 4.8 * clampf(scale, 0.75, 1.6)))
		proc.initial_velocity_max = float(params.get("spark_vel_max", 12.2 * clampf(scale, 0.75, 1.75)))
		proc.gravity = Vector3(0.0, -9.2, 0.0)
		proc.damping_min = 4.5
		proc.damping_max = 8.5
		proc.scale_min = 0.65
		proc.scale_max = 1.25
		proc.color = core_col
		sparks.process_material = proc

		var spark_mesh := BoxMesh.new()
		var streak_len := clampf(0.13 + scale * 0.055, 0.11, 0.26)
		spark_mesh.size = Vector3(0.009, streak_len, 0.009)
		var sp_mat := StandardMaterial3D.new()
		sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sp_mat.albedo_color = Color(core_col.r, core_col.g, core_col.b, 0.95)
		sp_mat.emission_enabled = true
		sp_mat.emission = core_col.lerp(edge_col, 0.25)
		sp_mat.emission_energy_multiplier = 3.8
		spark_mesh.material = sp_mat
		sparks.draw_pass_1 = spark_mesh
		sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		parent.add_child(sparks)
		sparks.global_position = point
		sparks.emitting = true

		var st := parent.get_tree().create_timer(spark_life + 0.10)
		st.timeout.connect(func() -> void:
			if is_instance_valid(sparks):
				sparks.queue_free())

	# 克制的命中瞬闪点光源
	var light_energy := float(params.get("light_energy", 1.8 * clampf(scale, 0.7, 1.8)))
	if light_energy > 0.05:
		var light := OmniLight3D.new()
		light.light_color = core_col.lerp(edge_col, 0.30)
		light.light_energy = light_energy
		light.omni_range = 2.4 + scale * 1.1
		parent.add_child(light)
		light.global_position = point
		var ltw := light.create_tween()
		ltw.tween_property(light, "light_energy", 0.0, 0.09 + scale * 0.025).set_ease(Tween.EASE_OUT)
		ltw.tween_callback(light.queue_free)

	if not bool(params.get("deflect_gold", false)) and not bool(params.get("skip_element_particles", false)):
		var elem: StringName = normalize_element_type(params.get("element_type", &"none"))
		if elem == &"fire" or elem == &"lightning":
			spawn_element_accent_particles(parent, point, sweep_dir, elem, scale, true)

# ==============================================================================
# 6. 瞬态弧形丝缕刀光（用于技能挥斩弧光、R 乱斩窄幅剑影与终结宽幅半月剑气波）
# ==============================================================================

static func spawn_arc_slash(parent: Node, origin: Vector3, basis: Basis, config: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var arc_deg := float(config.get("arc_deg", 140.0))
	var inner_r := float(config.get("inner_radius", 0.92))
	var outer_r := float(config.get("outer_radius", 1.48))
	var duration := float(config.get("duration", 0.22))
	var travel_dist := float(config.get("travel_dist", 0.0))
	var travel_dir: Vector3 = config.get("travel_dir", -basis.z)
	if travel_dir.length_squared() > 0.0001:
		travel_dir = travel_dir.normalized()
	var spin_rad := deg_to_rad(float(config.get("spin_deg", 0.0)))
	var start_scale: Vector3 = config.get("start_scale", Vector3.ONE * 0.86)
	var end_scale: Vector3 = config.get("end_scale", Vector3.ONE * 1.16)
	var dual_layer := bool(config.get("dual_layer", false))

	var arc_mesh := _get_arc_mesh(arc_deg, inner_r, outer_r)
	var root := Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(basis.scaled_local(start_scale), origin)
	root.reset_physics_interpolation()

	var mat := create_slash_ribbon_material(config)
	var mi := MeshInstance3D.new()
	mi.mesh = arc_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

	var core_mat: ShaderMaterial = null
	if dual_layer:
		var core_cfg := config.duplicate()
		core_cfg["core_hdr"] = float(config.get("core_hdr", 3.8)) * 1.25
		core_cfg["render_priority"] = int(config.get("render_priority", 2)) + 1
		core_mat = create_slash_core_material(core_cfg)
		var core_mi := MeshInstance3D.new()
		core_mi.mesh = arc_mesh
		core_mi.material_override = core_mat
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core_mi.scale = Vector3(1.01, 1.0, 1.01)
		root.add_child(core_mi)

	var end_pos := origin + travel_dir * travel_dist
	var dissolve_delay := clampf(float(config.get("dissolve_delay", 0.16)), 0.02, 0.85)
	var head_sweep_speed := float(config.get("head_sweep_speed", 4.5))
	var tw := root.create_tween()
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(root):
			return
		var ease_u := 1.0 - pow(1.0 - u, 2.3)
		var rot_b := basis * Basis(Vector3.UP, spin_rad * ease_u)
		var cur_s := start_scale.lerp(end_scale, ease_u)
		root.global_transform = Transform3D(rot_b.scaled_local(cur_s), origin.lerp(end_pos, ease_u))
		var head_c := clampf(u * head_sweep_speed, 0.22, 1.0)
		var diss := smoothstep(dissolve_delay, 1.0, u)
		mat.set_shader_parameter("head_clip", head_c)
		mat.set_shader_parameter("dissolve_progress", diss)
		if core_mat != null:
			core_mat.set_shader_parameter("dissolve_progress", diss)
	, 0.0, 1.0, duration)
	tw.tween_callback(root.queue_free)

	if not bool(config.get("deflect_gold", false)) and not bool(config.get("skip_element_particles", false)):
		var slash_elem: StringName = normalize_element_type(config.get("element_type", &"none"))
		if slash_elem == &"fire" or slash_elem == &"lightning":
			var emit_pos: Vector3 = origin + (-basis.z) * (outer_r * 0.55)
			spawn_element_accent_particles(parent, emit_pos, travel_dir, slash_elem, clampf(outer_r * 0.65, 0.7, 1.6), false)

# ==============================================================================
# 6B. 通用蓄势十字星芒提示点 / 向内聚拢气流丝线 / 定向碎石 / 地面风压尘屑 / 高空下劈光柱
# ==============================================================================

static func spawn_star_glint(parent: Node, point: Vector3, scale := 1.0, duration := 0.24,
		params: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var pal := _resolve_palette(params)
	var core_col: Color = pal["core_color"]
	var vp := parent.get_viewport()
	var camera := vp.get_camera_3d() if vp != null else null
	var view_dir := (camera.global_position - point).normalized() if camera != null else Vector3.BACK
	if view_dir.is_zero_approx():
		view_dir = Vector3.BACK
	var axis_x := Vector3.RIGHT.slide(view_dir)
	if axis_x.length_squared() < 0.001:
		axis_x = Vector3.FORWARD.slide(view_dir)
	axis_x = axis_x.normalized()
	var axis_y := view_dir.cross(axis_x).normalized()

	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = point + view_dir * 0.18
	root.reset_physics_interpolation()

	var tilt_deg := float(params.get("tilt_deg", 0.0))
	var angles := [deg_to_rad(tilt_deg), deg_to_rad(tilt_deg + 90.0), deg_to_rad(tilt_deg + 45.0)]
	var lengths := [2.35 * scale, 1.75 * scale, 1.15 * scale]
	var widths := [0.24 * scale, 0.20 * scale, 0.14 * scale]
	var ray_count := clampi(int(params.get("ray_count", 2)), 2, 3)

	for i in range(ray_count):
		var a: float = angles[i]
		var rx := (axis_x * cos(a) + axis_y * sin(a)).normalized()
		var ry := view_dir.cross(rx).normalized()
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(lengths[i], widths[i])
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var smat := create_starburst_material(params)
		smat.set_shader_parameter("core_hdr", float(params.get("core_hdr", 5.8)) * (1.0 if i == 0 else 0.85))
		mi.material_override = smat
		root.add_child(mi)
		mi.global_transform = Transform3D(Basis(rx, ry, view_dir), root.global_position + view_dir * (0.01 * float(i)))
		mi.reset_physics_interpolation()
		mi.scale = Vector3(0.35, 0.35, 1.0)
		var tw := mi.create_tween().set_parallel()
		tw.tween_method(func(v: float) -> void:
			smat.set_shader_parameter("progress", v)
		, 0.0, 1.0, duration)
		tw.tween_property(mi, "scale", Vector3(1.22, 0.72, 1.0), duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)

	var light := OmniLight3D.new()
	light.light_color = core_col
	light.light_energy = float(params.get("light_energy", 2.8))
	light.omni_range = 3.2 * scale
	root.add_child(light)
	var ltw := light.create_tween()
	ltw.tween_property(light, "light_energy", 0.0, duration).set_ease(Tween.EASE_OUT)

	var timer := parent.get_tree().create_timer(duration + 0.05)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(root):
			root.queue_free())

static func spawn_inward_airflow(parent: Node, center: Vector3, radius := 2.6, duration := 0.28,
		params: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var strand_count := clampi(int(params.get("strand_count", 6)), 3, 10)
	var arc_mesh := _get_arc_mesh(82.0, 0.88, 1.02)
	for i in range(strand_count):
		var start_yaw := (float(i) / float(strand_count)) * TAU + randf_range(-0.22, 0.22)
		var tilt_x := deg_to_rad(randf_range(-20.0, 20.0))
		var tilt_z := deg_to_rad(randf_range(-24.0, 24.0))
		var h_off := randf_range(-0.28, 0.38)
		var root := Node3D.new()
		parent.add_child(root)
		var base_b := Basis(Vector3.UP, start_yaw) * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
		var start_r := radius * randf_range(0.92, 1.15)
		var end_r := radius * 0.22
		root.global_transform = Transform3D(base_b.scaled_local(Vector3(start_r, 1.0, start_r)), center + Vector3.UP * h_off)
		root.reset_physics_interpolation()

		var cfg := params.duplicate()
		cfg["streak_density"] = 14.0
		cfg["tail_fray"] = 1.55
		cfg["razor_width"] = 0.055
		cfg["core_hdr"] = float(params.get("core_hdr", 2.9))
		cfg["ink_edge_strength"] = float(params.get("ink_edge_strength", 0.68))
		var mat := create_slash_ribbon_material(cfg)
		var mi := MeshInstance3D.new()
		mi.mesh = arc_mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

		var spin_rad := deg_to_rad(randf_range(95.0, 145.0))
		var tw := root.create_tween()
		tw.tween_method(func(u: float) -> void:
			if not is_instance_valid(root):
				return
			var ease_u := u * u * (3.0 - 2.0 * u)
			var cur_r := lerpf(start_r, end_r, ease_u)
			var cur_b := Basis(Vector3.UP, start_yaw + spin_rad * ease_u) * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
			root.global_transform = Transform3D(cur_b.scaled_local(Vector3(cur_r, 1.0, cur_r)), center + Vector3.UP * (h_off * (1.0 - ease_u * 0.6)))
			mat.set_shader_parameter("dissolve_progress", smoothstep(0.32, 1.0, u))
		, 0.0, 1.0, duration)
		tw.tween_callback(root.queue_free)

static func spawn_rock_debris(parent: Node, point: Vector3, impulse_dir: Vector3,
		count := 14, scale := 1.0, spread := 58.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var rocks := CPUParticles3D.new()
	rocks.amount = count
	rocks.lifetime = clampf(0.52 + scale * 0.14, 0.45, 0.92)
	rocks.one_shot = true
	rocks.explosiveness = 0.96
	rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rocks.mesh = _get_rock_chunk_mesh()

	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.34, 0.33, 0.31)
	rmat.roughness = 0.92
	rmat.metallic = 0.08
	rocks.material_override = rmat

	rocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	rocks.emission_sphere_radius = 0.28 * scale
	var dir := impulse_dir.normalized() if impulse_dir.length_squared() > 0.001 else Vector3.UP
	rocks.direction = (dir * 0.65 + Vector3.UP * 0.55).normalized()
	rocks.spread = spread
	rocks.gravity = Vector3(0.0, -16.5, 0.0)
	rocks.initial_velocity_min = 3.8 * scale
	rocks.initial_velocity_max = 9.4 * scale
	rocks.angular_velocity_min = -420.0
	rocks.angular_velocity_max = 420.0
	rocks.scale_amount_min = 0.45 * scale
	rocks.scale_amount_max = 1.25 * scale
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 1.0))
	sc.add_point(Vector2(0.68, 0.95))
	sc.add_point(Vector2(1.0, 0.0))
	rocks.scale_amount_curve = sc
	parent.add_child(rocks)
	rocks.global_position = point
	rocks.emitting = true
	var timer := parent.get_tree().create_timer(rocks.lifetime + 0.14)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(rocks):
			rocks.queue_free())

static func spawn_ground_dust_burst(parent: Node, point: Vector3, forward: Vector3,
		amount := 14, radius := 0.85, vel_max := 3.2, scale_max := 1.2, radial := true) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var dust := CPUParticles3D.new()
	dust.amount = amount
	dust.lifetime = clampf(0.42 + scale_max * 0.14, 0.34, 0.72)
	dust.one_shot = true
	dust.explosiveness = 0.94
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(1.05, 0.76)
	dust.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_DUST_SHADER
	dust.material_override = mat
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_axis = Vector3.UP
	dust.emission_ring_height = 0.06
	dust.emission_ring_radius = radius
	dust.emission_ring_inner_radius = radius * 0.30
	if radial:
		dust.direction = Vector3(1.0, 0.16, 0.0)
		dust.spread = 180.0
		dust.flatness = 0.86
	else:
		var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
		if fwd.is_zero_approx():
			fwd = Vector3.FORWARD
		dust.direction = (fwd * 0.72 + Vector3.UP * 0.32).normalized()
		dust.spread = 68.0
	dust.gravity = Vector3(0.0, 0.42, 0.0)
	dust.initial_velocity_min = vel_max * 0.42
	dust.initial_velocity_max = vel_max
	dust.damping_min = 3.2
	dust.damping_max = 5.2
	dust.scale_amount_min = scale_max * 0.50
	dust.scale_amount_max = scale_max
	var curve := Curve.new()
	curve.max_value = 2.0
	curve.add_point(Vector2(0.0, 0.55))
	curve.add_point(Vector2(0.35, 1.35))
	curve.add_point(Vector2(1.0, 1.85))
	dust.scale_amount_curve = curve
	parent.add_child(dust)
	dust.global_position = point
	dust.emitting = true
	var timer := parent.get_tree().create_timer(dust.lifetime + 0.14)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(dust):
			dust.queue_free())

static func spawn_vertical_cleave_pillar(parent: Node, base_point: Vector3, forward: Vector3,
		height := 7.4, width := 1.75, duration := 0.44, params: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)

	var root := Node3D.new()
	parent.add_child(root)
	var base_b := Basis(Vector3.UP, yaw)
	var start_scl := Vector3(width * 0.65, height * 0.82, width * 0.65)
	var end_scl := Vector3(width * 1.42, height * 1.08, width * 1.42)
	root.global_transform = Transform3D(base_b.scaled_local(start_scl), base_point)
	root.reset_physics_interpolation()

	var outer_cfg := params.duplicate()
	outer_cfg["razor_position"] = 0.50
	outer_cfg["razor_width"] = 0.14
	outer_cfg["streak_density"] = 10.0
	outer_cfg["streak_stretch"] = 2.2
	outer_cfg["flow_speed"] = 6.5
	outer_cfg["core_hdr"] = float(params.get("core_hdr", 4.6))
	outer_cfg["ink_edge_strength"] = float(params.get("ink_edge_strength", 0.72))
	var outer_mat := create_slash_ribbon_material(outer_cfg)

	var core_cfg := params.duplicate()
	core_cfg["core_hdr"] = float(params.get("core_hdr", 4.6)) * 1.45
	core_cfg["core_sharpness"] = 10.0
	core_cfg["flow_speed"] = 8.5
	core_cfg["render_priority"] = 3
	var core_mat := create_slash_core_material(core_cfg)

	var p_mesh := _get_pillar_mesh()
	var outer_mi := MeshInstance3D.new()
	outer_mi.mesh = p_mesh
	outer_mi.material_override = outer_mat
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer_mi)

	var core_mi := MeshInstance3D.new()
	core_mi.mesh = p_mesh
	core_mi.material_override = core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mi.scale = Vector3(0.58, 1.02, 0.58)
	root.add_child(core_mi)

	var tw := root.create_tween()
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(root):
			return
		var ease_u := 1.0 - pow(1.0 - u, 2.4)
		var cur_s := start_scl.lerp(end_scl, ease_u)
		root.global_transform = Transform3D(base_b.scaled_local(cur_s), base_point)
		var diss := smoothstep(0.18, 1.0, u)
		outer_mat.set_shader_parameter("dissolve_progress", diss)
		core_mat.set_shader_parameter("dissolve_progress", diss)
	, 0.0, 1.0, duration)
	tw.tween_callback(root.queue_free)

# ==============================================================================
# 7. 极细银白穿刺光束 + 锥形破风气环（用于直剑 Q 疾影连刺 & R 贯空穿刺）
# ==============================================================================

static func spawn_pierce_beam(parent: Node, start_pos: Vector3, direction: Vector3,
		config: Dictionary = {}) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var length_m := float(config.get("length", 3.8))
	var width_m := float(config.get("width", 0.22))
	var advance_m := float(config.get("advance", 1.15))
	var duration := float(config.get("duration", 0.22))
	var with_cone_ring := bool(config.get("with_cone_ring", true))

	var root := Node3D.new()
	parent.add_child(root)
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var beam_basis := Basis.looking_at(dir, up)
	root.global_transform = Transform3D(beam_basis.scaled_local(Vector3(width_m, width_m, length_m * 0.48)), start_pos)
	root.reset_physics_interpolation()

	# 外层丝缕暗边破风层（在浅色山谷背景立住极锐轮廓）
	var outer_cfg := config.duplicate()
	outer_cfg["razor_position"] = 0.50
	outer_cfg["razor_width"] = 0.095
	outer_cfg["streak_density"] = float(config.get("streak_density", 16.0))
	outer_cfg["streak_stretch"] = float(config.get("streak_stretch", 2.0))
	outer_cfg["flow_speed"] = float(config.get("flow_speed", 7.5))
	outer_cfg["core_hdr"] = float(config.get("core_hdr", 3.6))
	outer_cfg["ink_edge_strength"] = float(config.get("ink_edge_strength", 0.52))
	var outer_mat := create_slash_ribbon_material(outer_cfg)

	var outer_mi := MeshInstance3D.new()
	outer_mi.mesh = _get_cross_beam_mesh()
	outer_mi.material_override = outer_mat
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer_mi)

	# 内层高 HDR 白金穿刺针芯
	var core_cfg := config.duplicate()
	core_cfg["core_hdr"] = float(config.get("core_hdr", 3.6)) * 1.45
	core_cfg["core_sharpness"] = float(config.get("core_sharpness", 15.0))
	core_cfg["flow_speed"] = 9.0
	core_cfg["render_priority"] = 3
	var core_mat := create_slash_core_material(core_cfg)

	var core_mi := MeshInstance3D.new()
	core_mi.mesh = _get_cross_beam_mesh()
	core_mi.material_override = core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mi.scale = Vector3(0.72, 0.72, 1.02)
	root.add_child(core_mi)

	var tw := root.create_tween()
	tw.tween_method(func(u: float) -> void:
		if not is_instance_valid(root):
			return
		var ease_u := 1.0 - pow(1.0 - u, 2.5)
		var pos := start_pos + dir * (advance_m * ease_u)
		var cur_len := lerpf(length_m * 0.48, length_m * 1.12, minf(u * 3.6, 1.0))
		var cur_wid := width_m * lerpf(1.18, 0.28, u)
		root.global_transform = Transform3D(beam_basis.scaled_local(Vector3(cur_wid, cur_wid, cur_len)), pos)
		var diss := smoothstep(0.18, 1.0, u)
		outer_mat.set_shader_parameter("dissolve_progress", diss)
		core_mat.set_shader_parameter("dissolve_progress", diss)
	, 0.0, 1.0, duration)
	tw.tween_callback(root.queue_free)

	# 锥形破风气环（穿刺音爆感）
	if with_cone_ring:
		var ring_size := float(config.get("cone_ring_size", clampf(width_m * 4.4, 0.72, 2.2)))
		var ring_depth := float(config.get("cone_depth", clampf(length_m * 0.14, 0.36, 0.85)))
		var ring_params := {
			"element_type": config.get("element_type", &"none"),
			"deflect_gold": bool(config.get("deflect_gold", false)),
			"cone_depth": ring_depth,
			"advance_dist": advance_m * 0.65,
			"ring_thickness": 0.10,
			"core_hdr": float(config.get("core_hdr", 3.6)) * 0.95,
			"edge_hdr": float(config.get("edge_hdr", 1.45)),
			"ink_edge_strength": float(config.get("ink_edge_strength", 0.45)),
		}
		if config.has("core_color"):
			ring_params["core_color"] = config["core_color"]
		if config.has("edge_color"):
			ring_params["edge_color"] = config["edge_color"]
		if config.has("ink_edge_color"):
			ring_params["ink_edge_color"] = config["ink_edge_color"]
		spawn_shockwave_ring(parent, start_pos + dir * (length_m * 0.24), dir, ring_size, duration * 0.85, ring_params)

	if not bool(config.get("deflect_gold", false)) and not bool(config.get("skip_element_particles", false)):
		var beam_elem: StringName = normalize_element_type(config.get("element_type", &"none"))
		if beam_elem == &"fire" or beam_elem == &"lightning":
			spawn_element_accent_particles(parent, start_pos + dir * (length_m * 0.42), dir, beam_elem, clampf(width_m * 3.2, 0.65, 1.4), false)

# ==============================================================================
# 7B. 精准弹反专属：统一招架起手金芒 / 金白拼刀大爆发 / 双层白金十字星芒
# ==============================================================================

static func spawn_deflect_stance_glint(parent: Node, point: Vector3, forward: Vector3,
		scale := 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	# 1. 弹反招架窗口起手白金十字星芒（全武器统一金色弹反辨识点）
	spawn_star_glint(parent, point, 0.78 * scale, 0.22, {
		"deflect_gold": true,
		"tilt_deg": 18.0,
		"ray_count": 2,
		"core_hdr": 6.4,
		"edge_hdr": 2.35,
		"ink_edge_strength": 0.48,
		"light_energy": 2.1 * scale,
	})
	# 2. 身前紧凑鎏金招架护锋环（仅持续 0.22s 弹反窗口，清晰提示精准格挡时机）
	spawn_shockwave_ring(parent, point + fwd * 0.08, fwd, 1.55 * scale, 0.22, {
		"deflect_gold": true,
		"ring_thickness": 0.085,
		"radial_streaks": 14.0,
		"core_hdr": 4.8,
		"edge_hdr": 2.1,
		"ink_edge_strength": 0.46,
		"opacity_scale": 0.84,
	})

static func spawn_deflect_clash_burst(parent: Node, clash_point: Vector3, forward: Vector3,
		scale := 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.is_zero_approx():
		fwd = Vector3.FORWARD
	var right := fwd.cross(Vector3.UP).normalized()
	var sweep := (right * 0.72 + Vector3.UP * 0.68).normalized()

	# 1. 放大白金色十字星芒爆点（hit_spark_burst 金色变体 + 高速鎏金拉丝火星）
	spawn_hit_spark_burst(parent, clash_point, fwd, sweep, 1.55 * scale, {
		"deflect_gold": true,
		"slash_count": 3,
		"duration": 0.28,
		"core_hdr": 7.6,
		"edge_hdr": 2.6,
		"ink_edge_strength": 0.56,
		"spark_amount": int(round(36.0 * scale)),
		"spark_spread": 96.0,
		"spark_vel_min": 6.5,
		"spark_vel_max": 16.5,
		"spark_lifetime": 0.34,
		"light_energy": 4.4 * scale,
	})

	# 2. 双层叠加锋锐白金十字星芒（交错 45°，强视觉记忆点）
	spawn_star_glint(parent, clash_point, 1.42 * scale, 0.24, {
		"deflect_gold": true,
		"tilt_deg": 12.0,
		"ray_count": 3,
		"core_hdr": 8.4,
		"edge_hdr": 2.8,
		"ink_edge_strength": 0.54,
		"light_energy": 3.2 * scale,
	})
	spawn_star_glint(parent, clash_point, 1.05 * scale, 0.20, {
		"deflect_gold": true,
		"tilt_deg": 57.0,
		"ray_count": 2,
		"core_hdr": 7.2,
		"edge_hdr": 2.5,
		"ink_edge_strength": 0.48,
		"light_energy": 0.0,
	})

	# 3. 鎏金扩散空气冲击波环（shockwave_ring 金色变体：正向迎击主环 + 地面水平回响环）
	spawn_shockwave_ring(parent, clash_point, fwd, 3.6 * scale, 0.30, {
		"deflect_gold": true,
		"ring_thickness": 0.115,
		"radial_streaks": 18.0,
		"core_hdr": 6.2,
		"edge_hdr": 2.45,
		"ink_edge_strength": 0.54,
		"advance_dist": 0.35,
	})
	spawn_shockwave_ring(parent, clash_point - Vector3.UP * 0.22, Vector3.UP, 2.9 * scale, 0.27, {
		"deflect_gold": true,
		"ring_thickness": 0.085,
		"radial_streaks": 16.0,
		"core_hdr": 4.8,
		"edge_hdr": 2.1,
		"ink_edge_strength": 0.48,
	})

static func spawn_deflect_gold_dual_starburst(parent: Node, point: Vector3, forward: Vector3,
		scale := 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var fwd := forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	# 外层白金大十字星芒
	spawn_star_glint(parent, point, 1.38 * scale, 0.26, {
		"deflect_gold": true,
		"tilt_deg": 0.0,
		"ray_count": 2,
		"core_hdr": 8.0,
		"edge_hdr": 2.7,
		"ink_edge_strength": 0.52,
		"light_energy": 3.4 * scale,
	})
	# 内层 45° 鎏金锐芒 + 定向火花
	spawn_star_glint(parent, point + fwd * 0.08, 0.96 * scale, 0.21, {
		"deflect_gold": true,
		"tilt_deg": 45.0,
		"ray_count": 2,
		"core_hdr": 7.0,
		"edge_hdr": 2.5,
		"ink_edge_strength": 0.46,
		"light_energy": 0.0,
	})

# ==============================================================================
# 7C. 右键强化闪避专属：纯白 / 冷白 HDR 拖尾光带（Trail Ribbon）
# ==============================================================================

static func spawn_enhanced_dodge_trail(parent: Node, actor: Node3D, start_pos: Vector3,
		dodge_dir: Vector3, dash_duration: float = 0.16) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var dir: Vector3 = Vector3(dodge_dir.x, 0.0, dodge_dir.z)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD

	# 起手纯白冷光冲击环（与普通闪避的黑墨环彻底区分）
	spawn_shockwave_ring(parent, start_pos + Vector3.UP * 0.92, dir, 1.95, 0.22, {
		"core_color": Color(1.0, 1.0, 1.0),
		"edge_color": Color(0.84, 0.94, 1.0),
		"ink_edge_color": Color(0.46, 0.60, 0.78),
		"ring_thickness": 0.095,
		"radial_streaks": 18.0,
		"core_hdr": 5.8,
		"edge_hdr": 2.4,
		"ink_edge_strength": 0.24,
		"cone_depth": 0.46,
		"advance_dist": 0.45,
		"opacity_scale": 0.92,
	})

	var trail_root: Node3D = Node3D.new()
	trail_root.name = "EnhancedDodgeWhiteTrail"
	parent.add_child(trail_root)
	trail_root.global_position = Vector3.ZERO
	trail_root.reset_physics_interpolation()

	var ribbon_mesh: ImmediateMesh = ImmediateMesh.new()
	var ribbon_mat: ShaderMaterial = create_slash_ribbon_material({
		"core_color": Color(1.0, 1.0, 1.0),
		"edge_color": Color(0.84, 0.95, 1.0),
		"ink_edge_color": Color(0.48, 0.62, 0.80),
		"streak_density": 16.0,
		"streak_stretch": 2.0,
		"flow_speed": 8.5,
		"tail_fray": 1.35,
		"razor_position": 0.50,
		"razor_width": 0.18,
		"core_hdr": 6.4,
		"edge_hdr": 2.6,
		"ink_edge_strength": 0.22,
		"opacity_scale": 0.96,
		"render_priority": 4,
	})
	var ribbon_mi: MeshInstance3D = MeshInstance3D.new()
	ribbon_mi.mesh = ribbon_mesh
	ribbon_mi.material_override = ribbon_mat
	ribbon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail_root.add_child(ribbon_mi)

	var core_mesh: ImmediateMesh = ImmediateMesh.new()
	var core_mat: ShaderMaterial = create_slash_core_material({
		"core_color": Color(1.0, 1.0, 1.0),
		"edge_color": Color(0.88, 0.96, 1.0),
		"ink_edge_color": Color(0.55, 0.68, 0.84),
		"streak_density": 18.0,
		"streak_stretch": 2.2,
		"flow_speed": 10.0,
		"core_hdr": 7.6,
		"edge_hdr": 2.8,
		"core_sharpness": 12.0,
		"opacity_scale": 0.98,
		"render_priority": 5,
	})
	var core_mi: MeshInstance3D = MeshInstance3D.new()
	core_mi.mesh = core_mesh
	core_mi.material_override = core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail_root.add_child(core_mi)

	var anchor_start: Vector3 = start_pos + Vector3.UP * 0.95
	var points: Array[Vector3] = [anchor_start]
	var fade_dur: float = 0.22
	var total_dur: float = maxf(dash_duration, 0.08) + fade_dur

	var rebuild_white_trail: Callable = func(pts: Array[Vector3], fade_alpha: float) -> void:
		ribbon_mesh.clear_surfaces()
		core_mesh.clear_surfaces()
		if pts.size() < 2:
			return
		var n: int = pts.size()
		ribbon_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		core_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i: int in range(n - 1):
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[i + 1]
			var seg: Vector3 = p1 - p0
			if seg.length_squared() < 0.0001:
				continue
			var seg_dir: Vector3 = seg.normalized()
			var right_v: Vector3 = seg_dir.cross(Vector3.UP)
			if right_v.length_squared() < 0.001:
				right_v = Vector3.RIGHT
			right_v = right_v.normalized()
			var up_v: Vector3 = right_v.cross(seg_dir).normalized()
			var u0: float = float(i) / float(n - 1)
			var u1: float = float(i + 1) / float(n - 1)
			var w0: float = lerpf(0.10, 0.56, sin(clampf(u0, 0.0, 1.0) * PI * 0.85))
			var w1: float = lerpf(0.10, 0.56, sin(clampf(u1, 0.0, 1.0) * PI * 0.85))
			var c0: Color = Color(1.0, 1.0, 1.0, clampf((0.25 + 0.75 * u0) * fade_alpha, 0.0, 1.0))
			var c1: Color = Color(1.0, 1.0, 1.0, clampf((0.25 + 0.75 * u1) * fade_alpha, 0.0, 1.0))
			# 正交双丝带（竖直+水平），保证俯视与平视视角均锐利醒目
			for axis: Vector3 in [up_v, right_v]:
				var a_lo: Vector3 = p0 - axis * w0
				var a_hi: Vector3 = p0 + axis * w0
				var b_lo: Vector3 = p1 - axis * w1
				var b_hi: Vector3 = p1 + axis * w1
				ribbon_mesh.surface_set_color(c0); ribbon_mesh.surface_set_uv(Vector2(u0, 0.0)); ribbon_mesh.surface_add_vertex(a_lo)
				ribbon_mesh.surface_set_color(c0); ribbon_mesh.surface_set_uv(Vector2(u0, 1.0)); ribbon_mesh.surface_add_vertex(a_hi)
				ribbon_mesh.surface_set_color(c1); ribbon_mesh.surface_set_uv(Vector2(u1, 1.0)); ribbon_mesh.surface_add_vertex(b_hi)
				ribbon_mesh.surface_set_color(c0); ribbon_mesh.surface_set_uv(Vector2(u0, 0.0)); ribbon_mesh.surface_add_vertex(a_lo)
				ribbon_mesh.surface_set_color(c1); ribbon_mesh.surface_set_uv(Vector2(u1, 1.0)); ribbon_mesh.surface_add_vertex(b_hi)
				ribbon_mesh.surface_set_color(c1); ribbon_mesh.surface_set_uv(Vector2(u1, 0.0)); ribbon_mesh.surface_add_vertex(b_lo)

				var cw0: float = w0 * 0.36
				var cw1: float = w1 * 0.36
				var ca_lo: Vector3 = p0 - axis * cw0
				var ca_hi: Vector3 = p0 + axis * cw0
				var cb_lo: Vector3 = p1 - axis * cw1
				var cb_hi: Vector3 = p1 + axis * cw1
				core_mesh.surface_set_color(c0); core_mesh.surface_set_uv(Vector2(u0, 0.0)); core_mesh.surface_add_vertex(ca_lo)
				core_mesh.surface_set_color(c0); core_mesh.surface_set_uv(Vector2(u0, 1.0)); core_mesh.surface_add_vertex(ca_hi)
				core_mesh.surface_set_color(c1); core_mesh.surface_set_uv(Vector2(u1, 1.0)); core_mesh.surface_add_vertex(cb_hi)
				core_mesh.surface_set_color(c0); core_mesh.surface_set_uv(Vector2(u0, 0.0)); core_mesh.surface_add_vertex(ca_lo)
				core_mesh.surface_set_color(c1); core_mesh.surface_set_uv(Vector2(u1, 1.0)); core_mesh.surface_add_vertex(cb_hi)
				core_mesh.surface_set_color(c1); core_mesh.surface_set_uv(Vector2(u1, 0.0)); core_mesh.surface_add_vertex(cb_lo)
		ribbon_mesh.surface_end()
		core_mesh.surface_end()

	var tw: Tween = trail_root.create_tween()
	tw.tween_method(func(elapsed_t: float) -> void:
		if not is_instance_valid(trail_root):
			return
		if elapsed_t <= dash_duration and is_instance_valid(actor):
			var cur_pt: Vector3 = actor.global_position + Vector3.UP * 0.95
			var last_pt: Vector3 = points[points.size() - 1]
			if cur_pt.distance_squared_to(last_pt) > 0.006:
				points.append(cur_pt)
			elif points.size() == 1:
				points.append(cur_pt + dir * 0.08)
		var fade_u: float = clampf((elapsed_t - dash_duration) / maxf(fade_dur, 0.01), 0.0, 1.0)
		var diss: float = smoothstep(0.0, 1.0, fade_u)
		ribbon_mat.set_shader_parameter("dissolve_progress", diss)
		core_mat.set_shader_parameter("dissolve_progress", diss)
		rebuild_white_trail.call(points, 1.0 - fade_u)
	, 0.0, total_dur, total_dur)
	tw.tween_callback(trail_root.queue_free)

	# 伴随高速纯白流光丝粒
	var streaks: GPUParticles3D = GPUParticles3D.new()
	streaks.emitting = false
	streaks.amount = 18
	streaks.lifetime = 0.22
	streaks.one_shot = true
	streaks.explosiveness = 0.92
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sproc: ParticleProcessMaterial = ParticleProcessMaterial.new()
	sproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sproc.emission_sphere_radius = 0.45
	sproc.direction = dir
	sproc.spread = 22.0
	sproc.initial_velocity_min = 9.0
	sproc.initial_velocity_max = 18.0
	sproc.gravity = Vector3.ZERO
	sproc.damping_min = 10.0
	sproc.damping_max = 16.0
	sproc.color = Color(0.95, 0.99, 1.0, 1.0)
	streaks.process_material = sproc
	var smesh: BoxMesh = BoxMesh.new()
	smesh.size = Vector3(0.012, 0.34, 0.012)
	var smat: StandardMaterial3D = StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.albedo_color = Color(1.0, 1.0, 1.0, 0.95)
	smat.emission_enabled = true
	smat.emission = Color(0.90, 0.97, 1.0)
	smat.emission_energy_multiplier = 5.5
	smesh.material = smat
	streaks.draw_pass_1 = smesh
	streaks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	parent.add_child(streaks)
	streaks.global_position = anchor_start
	streaks.reset_physics_interpolation()
	streaks.restart()
	streaks.emitting = true
	var st_tree: SceneTree = parent.get_tree()
	if st_tree != null:
		st_tree.create_timer(streaks.lifetime + 0.12).timeout.connect(func() -> void:
			if is_instance_valid(streaks):
				streaks.queue_free())

# ==============================================================================
# 7D. 元素共鸣大爆发：火 + 雷「爆雷轰鸣（Overload Resonance）」
# ==============================================================================

static func spawn_resonance_burst(resonance_type: StringName, pos: Vector3, parent: Node = null) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host: Node = parent
	if not is_instance_valid(host):
		var loop: MainLoop = Engine.get_main_loop()
		if loop is SceneTree:
			var tree: SceneTree = loop as SceneTree
			host = tree.current_scene if tree.current_scene != null else tree.root
	if not is_instance_valid(host):
		return

	if resonance_type == &"fire_lightning":
		# 1. 橙红 + 电紫双层扩散 shockwave_ring 冲击波环（水平火浪 + 倾角电紫雷环 + 地面冲击环）
		spawn_shockwave_ring(host, pos, Vector3.UP, 7.8, 0.44, {
			"element_type": &"fire",
			"ring_thickness": 0.13,
			"radial_streaks": 22.0,
			"core_hdr": 6.4,
			"edge_hdr": 2.6,
			"ink_edge_strength": 0.62,
		})
		spawn_shockwave_ring(host, pos + Vector3.UP * 0.18, Vector3(0.22, 0.94, -0.22).normalized(), 7.0, 0.38, {
			"element_type": &"lightning",
			"ring_thickness": 0.115,
			"radial_streaks": 26.0,
			"core_hdr": 7.0,
			"edge_hdr": 2.8,
			"ink_edge_strength": 0.58,
		})
		spawn_shockwave_ring(host, Vector3(pos.x, maxf(0.10, pos.y - 0.85), pos.z), Vector3.UP, 6.2, 0.34, {
			"element_type": &"fire",
			"ring_thickness": 0.10,
			"radial_streaks": 18.0,
			"core_hdr": 5.4,
			"edge_hdr": 2.2,
			"ink_edge_strength": 0.56,
		})

		# 2. 巨型交叉十字星芒（炽火巨芒 + 45° 错位天雷巨芒）
		spawn_star_glint(host, pos, 2.35, 0.32, {
			"element_type": &"fire",
			"tilt_deg": 0.0,
			"ray_count": 3,
			"core_hdr": 8.4,
			"edge_hdr": 2.9,
			"ink_edge_strength": 0.52,
			"light_energy": 5.2,
		})
		spawn_star_glint(host, pos, 2.05, 0.28, {
			"element_type": &"lightning",
			"tilt_deg": 45.0,
			"ray_count": 3,
			"core_hdr": 8.8,
			"edge_hdr": 3.0,
			"ink_edge_strength": 0.50,
			"light_energy": 4.4,
		})

		# 3. 混合火星余烬与高频电弧粒子爆发
		spawn_element_accent_particles(host, pos, Vector3.UP, &"fire", 2.15, true)
		spawn_element_accent_particles(host, pos, Vector3.UP, &"lightning", 2.15, true)
		spawn_hit_spark_burst(host, pos, Vector3.UP, Vector3.RIGHT, 1.95, {
			"element_type": &"fire",
			"skip_element_particles": true,
			"slash_count": 3,
			"duration": 0.28,
			"spark_amount": 32,
			"core_hdr": 7.4,
			"light_energy": 3.6,
		})

		# 4. 目标上方醒目飘字「爆雷共鸣！」
		_spawn_floating_banner_3d(
			host,
			pos + Vector3.UP * 1.85,
			"爆雷共鸣！",
			Color(1.45, 0.84, 0.32, 1.0),
			Color(0.32, 0.07, 0.54, 0.98)
		)

static func _spawn_floating_banner_3d(parent: Node, start_pos: Vector3, text: String,
		text_color: Color, outline_color: Color) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return
	var lbl: Label3D = Label3D.new()
	lbl.text = text
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.shaded = false
	lbl.no_depth_test = true
	lbl.fixed_size = false
	lbl.pixel_size = 0.0056
	lbl.font_size = 86
	lbl.outline_size = 18
	lbl.modulate = text_color
	lbl.outline_modulate = outline_color
	lbl.render_priority = 20
	parent.add_child(lbl)
	lbl.global_position = start_pos
	lbl.scale = Vector3.ONE * 0.42
	lbl.reset_physics_interpolation()

	var tw: Tween = lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "scale", Vector3.ONE * 1.24, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "global_position", start_pos + Vector3.UP * 0.95, 0.95).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "scale", Vector3.ONE * 0.96, 0.18).set_delay(0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.30).set_delay(0.65).set_ease(Tween.EASE_IN)
	tw.tween_property(lbl, "outline_modulate:a", 0.0, 0.30).set_delay(0.65).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)

# ==============================================================================
# 8. 柔和弧形实时刀光丝带重建（Catmull-Rom 样条细分 + 曲率柔化 + 急折自动分段）
# ==============================================================================

static func _catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)

static func rebuild_smooth_arc_ribbon(ribbon: ImmediateMesh, raw_samples: Array,
		substeps := 8, smooth_passes := 3, break_dot_threshold := 0.08) -> void:
	ribbon.clear_surfaces()
	if raw_samples.size() < 2:
		return

	# 1. 去重过滤（剔除顿帧/停顿导致的重合点，避免样条回弹与尖刺）
	var filtered: Array[Dictionary] = []
	for s in raw_samples:
		var p_in: Vector3 = s[0]
		var p_out: Vector3 = s[1]
		var life: float = float(s[2])
		var max_life: float = maxf(float(s[3]), 0.001)
		var a := clampf(life / max_life, 0.0, 1.0)
		if not filtered.is_empty():
			var prev: Dictionary = filtered[filtered.size() - 1]
			var prev_out: Vector3 = prev["out"]
			if p_out.distance_squared_to(prev_out) < 0.0009:
				# 仅更新最新生命值，不堆积重合点
				prev["alpha"] = maxf(float(prev["alpha"]), a)
				continue
		filtered.append({"in": p_in, "out": p_out, "alpha": a})

	if filtered.size() < 2:
		return

	# 2. 急折返检测与拆分：当剑身突然反向急折（夹角 > ~85°）时，彻底断开为独立柔和弧段，绝不共用尖角顶点
	var segments: Array = []
	var cur_seg: Array[Dictionary] = [filtered[0]]
	for i in range(1, filtered.size()):
		var pt: Dictionary = filtered[i]
		if cur_seg.size() >= 2:
			var p_prev2: Vector3 = cur_seg[cur_seg.size() - 2]["out"]
			var p_prev1: Vector3 = cur_seg[cur_seg.size() - 1]["out"]
			var p_curr: Vector3 = pt["out"]
			var d1 := p_prev1 - p_prev2
			var d2 := p_curr - p_prev1
			if d1.length_squared() > 0.0001 and d2.length_squared() > 0.0001:
				var dot_v := d1.normalized().dot(d2.normalized())
				if dot_v < break_dot_threshold:
					# 仅保留已成型弧段，新弧段直接从转折后的新位置起笔，不共用尖角拐点
					if cur_seg.size() >= 3:
						segments.append(cur_seg)
					cur_seg = [pt]
					continue
		cur_seg.append(pt)
	if cur_seg.size() >= 2:
		segments.append(cur_seg)

	if segments.is_empty():
		return

	# 3. 对每段连续弧线进行多轮 Chaikin/Laplacian 曲率柔化 + 高密度 Catmull-Rom 样条弧面细分 + 按真实弧长映射 UV
	var started_surface := false
	for seg_var in segments:
		var seg: Array = seg_var
		if seg.size() < 2:
			continue

		# 3a. 多轮保端曲率柔化（把所有生硬折角磨圆为自然柔和的大弧线）
		var smoothed: Array[Dictionary] = []
		for item in seg:
			smoothed.append({"in": item["in"], "out": item["out"], "alpha": item["alpha"]})
		if smoothed.size() >= 3:
			for _pass in range(smooth_passes):
				var next_pts: Array[Dictionary] = [smoothed[0]]
				for k in range(1, smoothed.size() - 1):
					var p_prev: Dictionary = smoothed[k - 1]
					var p_cur: Dictionary = smoothed[k]
					var p_next: Dictionary = smoothed[k + 1]
					var avg_in: Vector3 = ((p_prev["in"] as Vector3) + (p_next["in"] as Vector3)) * 0.5
					var avg_out: Vector3 = ((p_prev["out"] as Vector3) + (p_next["out"] as Vector3)) * 0.5
					var s_in: Vector3 = (p_cur["in"] as Vector3).lerp(avg_in, 0.55)
					var s_out: Vector3 = (p_cur["out"] as Vector3).lerp(avg_out, 0.55)
					# 保持与原剑身相近的刀幅宽度，防止柔化后刀带变窄或扭曲
					var orig_len := (p_cur["out"] as Vector3).distance_to(p_cur["in"] as Vector3)
					var new_dir := s_out - s_in
					if new_dir.length_squared() > 0.0001 and orig_len > 0.01:
						var n_dir := new_dir.normalized()
						s_in = s_out - n_dir * orig_len
					next_pts.append({"in": s_in, "out": s_out, "alpha": p_cur["alpha"]})
				next_pts.append(smoothed[smoothed.size() - 1])
				smoothed = next_pts

		# 3b. Catmull-Rom 样条高密度弧形细分
		var dense: Array[Dictionary] = []
		var n := smoothed.size()
		for i in range(n - 1):
			var p0: Dictionary = smoothed[maxi(i - 1, 0)]
			var p1: Dictionary = smoothed[i]
			var p2: Dictionary = smoothed[i + 1]
			var p3: Dictionary = smoothed[mini(i + 2, n - 1)]

			var in0: Vector3 = p0["in"]; var in1: Vector3 = p1["in"]; var in2: Vector3 = p2["in"]; var in3: Vector3 = p3["in"]
			var out0: Vector3 = p0["out"]; var out1: Vector3 = p1["out"]; var out2: Vector3 = p2["out"]; var out3: Vector3 = p3["out"]
			var w1 := out1.distance_to(in1)
			var w2 := out2.distance_to(in2)
			var a1: float = float(p1["alpha"])
			var a2: float = float(p2["alpha"])

			# 弯曲较大处进一步加密细分，保证肉眼绝对顺滑无折线
			var local_steps := substeps
			var v_prev := out1 - out0
			var v_cur := out2 - out1
			if v_prev.length_squared() > 0.0001 and v_cur.length_squared() > 0.0001:
				if v_prev.normalized().dot(v_cur.normalized()) < 0.88:
					local_steps = maxi(substeps + 4, 12)

			for st_i in range(local_steps):
				var t := float(st_i) / float(local_steps)
				var b_pt := _catmull_rom(in0, in1, in2, in3, t)
				var t_pt := _catmull_rom(out0, out1, out2, out3, t)
				var target_w := lerpf(w1, w2, t)
				var span_v := t_pt - b_pt
				if span_v.length_squared() > 0.0001 and target_w > 0.01:
					b_pt = t_pt - span_v.normalized() * target_w
				dense.append({"in": b_pt, "out": t_pt, "alpha": lerpf(a1, a2, t)})

		var last_p: Dictionary = smoothed[n - 1]
		dense.append({"in": last_p["in"], "out": last_p["out"], "alpha": last_p["alpha"]})
		if dense.size() < 2:
			continue

		# 3c. 按真实外刃弧长计算均匀 UV.x，并在头尾做柔和弯月收尖
		var cum_lens: PackedFloat32Array = PackedFloat32Array()
		cum_lens.resize(dense.size())
		cum_lens[0] = 0.0
		var total_len := 0.0
		for k in range(1, dense.size()):
			total_len += (dense[k]["out"] as Vector3).distance_to(dense[k - 1]["out"] as Vector3)
			cum_lens[k] = total_len
		if total_len < 0.03:
			continue

		if not started_surface:
			ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			started_surface = true

		for k in range(1, dense.size()):
			var da: Dictionary = dense[k - 1]
			var db: Dictionary = dense[k]
			var u0 := cum_lens[k - 1] / total_len
			var u1 := cum_lens[k] / total_len

			# 尾部与极前沿微幅向剑尖弧形收束，避免方头切口
			var taper0 := lerpf(0.24, 1.0, smoothstep(0.0, 0.28, u0)) * lerpf(0.55, 1.0, smoothstep(1.0, 0.92, u0))
			var taper1 := lerpf(0.24, 1.0, smoothstep(0.0, 0.28, u1)) * lerpf(0.55, 1.0, smoothstep(1.0, 0.92, u1))
			var a_out: Vector3 = da["out"]
			var a_in: Vector3 = a_out.lerp(da["in"] as Vector3, taper0)
			var b_out: Vector3 = db["out"]
			var b_in: Vector3 = b_out.lerp(db["in"] as Vector3, taper1)

			var c0 := Color(1.0, 1.0, 1.0, float(da["alpha"]))
			var c1 := Color(1.0, 1.0, 1.0, float(db["alpha"]))

			ribbon.surface_set_color(c0); ribbon.surface_set_uv(Vector2(u0, 0.0)); ribbon.surface_add_vertex(a_in)
			ribbon.surface_set_color(c0); ribbon.surface_set_uv(Vector2(u0, 1.0)); ribbon.surface_add_vertex(a_out)
			ribbon.surface_set_color(c1); ribbon.surface_set_uv(Vector2(u1, 1.0)); ribbon.surface_add_vertex(b_out)

			ribbon.surface_set_color(c0); ribbon.surface_set_uv(Vector2(u0, 0.0)); ribbon.surface_add_vertex(a_in)
			ribbon.surface_set_color(c1); ribbon.surface_set_uv(Vector2(u1, 1.0)); ribbon.surface_add_vertex(b_out)
			ribbon.surface_set_color(c1); ribbon.surface_set_uv(Vector2(u1, 0.0)); ribbon.surface_add_vertex(b_in)

	if started_surface:
		ribbon.surface_end()

# ==============================================================================
# 9. 程序化几何体缓存
# ==============================================================================

static func _get_arc_mesh(arc_deg: float, inner_r: float, outer_r: float) -> ArrayMesh:
	var key := "%d_%d_%d" % [int(round(arc_deg)), int(round(inner_r * 100.0)), int(round(outer_r * 100.0))]
	if _arc_mesh_cache.has(key):
		return _arc_mesh_cache[key] as ArrayMesh
	# 弧形丝带网格（沿 -Z 展开）：
	# UV.x: 0 = 尾端 -> 1 = 刀头前沿
	# UV.y: 0 = 内缘 -> 1 = 外刃刀锋（严格对齐 slash_ribbon.gdshader）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := clampi(int(round(arc_deg / 5.5)), 18, 48)
	var span_rad := deg_to_rad(arc_deg)
	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := lerpf(-span_rad * 0.5, span_rad * 0.5, u0)
		var a1 := lerpf(-span_rad * 0.5, span_rad * 0.5, u1)
		var taper0 := pow(sin(u0 * PI), 0.48)
		var taper1 := pow(sin(u1 * PI), 0.48)

		var r_out0 := outer_r + (outer_r - inner_r) * 0.10 * taper0
		var r_in0 := lerpf(r_out0 - 0.04, inner_r, taper0)
		var r_out1 := outer_r + (outer_r - inner_r) * 0.10 * taper1
		var r_in1 := lerpf(r_out1 - 0.04, inner_r, taper1)

		var d0 := Vector3(sin(a0), 0.0, -cos(a0))
		var d1 := Vector3(sin(a1), 0.0, -cos(a1))

		var p0_in := d0 * r_in0
		var p0_out := d0 * r_out0
		var p1_in := d1 * r_in1
		var p1_out := d1 * r_out1

		var c0 := Color(1.0, 1.0, 1.0, clampf(pow(u0, 0.35), 0.08, 1.0))
		var c1 := Color(1.0, 1.0, 1.0, clampf(pow(u1, 0.35), 0.08, 1.0))

		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_in)
		st.set_color(c0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0_out)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_out)

		st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_in)
		st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_out)
		st.set_color(c1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1_in)
	var mesh := st.commit()
	_arc_mesh_cache[key] = mesh
	return mesh

static func _get_cross_beam_mesh() -> ArrayMesh:
	if _cross_beam_mesh != null:
		return _cross_beam_mesh
	# 沿 -Z 方向延伸 1.0m 的正交双薄片穿刺光束，任意视角皆呈现极细锐利剑芒
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 14
	for plane_i in 2:
		for i in range(SEGS):
			var u0 := float(i) / float(SEGS)
			var u1 := float(i + 1) / float(SEGS)
			var z0 := -u0
			var z1 := -u1
			var hw := 0.5
			var off := Vector3(hw, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, hw, 0.0)
			var p00 := Vector3(0.0, 0.0, z0) - off
			var p01 := Vector3(0.0, 0.0, z0) + off
			var p10 := Vector3(0.0, 0.0, z1) - off
			var p11 := Vector3(0.0, 0.0, z1) + off
			var c0 := Color(1.0, 1.0, 1.0, 1.0)
			var c1 := Color(1.0, 1.0, 1.0, 1.0)
			st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_color(c0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p01)
			st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_color(c0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_color(c1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_color(c1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p10)
	_cross_beam_mesh = st.commit()
	return _cross_beam_mesh

static func _get_cone_ring_mesh() -> ArrayMesh:
	if _cone_ring_mesh != null:
		return _cone_ring_mesh
	# 面向 -Z 突进的锥形破风气环网格：中心向 -Z 凸起，外缘向 +Z 后掠，UV 映射与 shockwave_ring.gdshader 完全一致
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RAD_SEGS := 28
	const RING_SEGS := 4
	for r_i in range(RING_SEGS):
		var r0 := float(r_i) / float(RING_SEGS)
		var r1 := float(r_i + 1) / float(RING_SEGS)
		# 中心在 z = -0.35（锥尖朝前 -Z），外缘后掠至 z = +0.65
		var z0 := lerpf(-0.35, 0.65, pow(r0, 1.15))
		var z1 := lerpf(-0.35, 0.65, pow(r1, 1.15))
		for s in range(RAD_SEGS):
			var a0 := (float(s) / float(RAD_SEGS)) * TAU
			var a1 := (float(s + 1) / float(RAD_SEGS)) * TAU
			var c0 := cos(a0)
			var s0 := sin(a0)
			var c1 := cos(a1)
			var s1 := sin(a1)

			var p00 := Vector3(c0 * r0 * 0.5, s0 * r0 * 0.5, z0)
			var p01 := Vector3(c1 * r0 * 0.5, s1 * r0 * 0.5, z0)
			var p10 := Vector3(c0 * r1 * 0.5, s0 * r1 * 0.5, z1)
			var p11 := Vector3(c1 * r1 * 0.5, s1 * r1 * 0.5, z1)

			var uv00 := Vector2(0.5 + c0 * r0 * 0.5, 0.5 + s0 * r0 * 0.5)
			var uv01 := Vector2(0.5 + c1 * r0 * 0.5, 0.5 + s1 * r0 * 0.5)
			var uv10 := Vector2(0.5 + c0 * r1 * 0.5, 0.5 + s0 * r1 * 0.5)
			var uv11 := Vector2(0.5 + c1 * r1 * 0.5, 0.5 + s1 * r1 * 0.5)

			st.set_color(Color.WHITE); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(uv10); st.add_vertex(p10)
			st.set_color(Color.WHITE); st.set_uv(uv11); st.add_vertex(p11)

			st.set_color(Color.WHITE); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(uv01); st.add_vertex(p01)
	_cone_ring_mesh = st.commit()
	return _cone_ring_mesh

static func _get_rock_chunk_mesh() -> ArrayMesh:
	if _rock_chunk_mesh != null:
		return _rock_chunk_mesh
	# 棱角不规则碎岩块
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [
		Vector3(0.0, 0.095, 0.0),
		Vector3(0.082, 0.015, 0.042),
		Vector3(-0.074, 0.025, 0.068),
		Vector3(-0.062, 0.010, -0.076),
		Vector3(0.070, -0.010, -0.058),
		Vector3(0.0, -0.088, 0.0),
	]
	for tri in [
		[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 1],
		[5, 2, 1], [5, 3, 2], [5, 4, 3], [5, 1, 4],
	]:
		st.add_vertex(pts[tri[0]])
		st.add_vertex(pts[tri[1]])
		st.add_vertex(pts[tri[2]])
	st.generate_normals()
	_rock_chunk_mesh = st.commit()
	return _rock_chunk_mesh

static func _get_pillar_mesh() -> ArrayMesh:
	if _pillar_mesh != null:
		return _pillar_mesh
	# 沿 +Y 延展 0..1 的正交双面高空下劈光柱片（UV.x 沿垂直方向 0=顶端 -> 1=落地核心，UV.y 沿宽度 0..1）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 12
	for plane_i in 2:
		for i in range(SEGS):
			var u0 := float(i) / float(SEGS)
			var u1 := float(i + 1) / float(SEGS)
			# y0 从顶部 1.0 劈向底部 0.0，使 UV.x = 1 落在劈地最亮核心处
			var y0 := 1.0 - u0
			var y1 := 1.0 - u1
			var hw0 := lerpf(0.28, 0.54, u0)
			var hw1 := lerpf(0.28, 0.54, u1)
			var off0 := Vector3(hw0, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, hw0)
			var off1 := Vector3(hw1, 0.0, 0.0) if plane_i == 0 else Vector3(0.0, 0.0, hw1)
			var p00 := Vector3(0.0, y0, 0.0) - off0
			var p01 := Vector3(0.0, y0, 0.0) + off0
			var p10 := Vector3(0.0, y1, 0.0) - off1
			var p11 := Vector3(0.0, y1, 0.0) + off1
			st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p01)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p10)
	_pillar_mesh = st.commit()
	return _pillar_mesh
