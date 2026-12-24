extends CharacterBody3D

signal attack_resolved(landed: bool, dodged: bool)
signal health_changed
signal defeated

enum State { IDLE, CHASE, ATTACK, HURT, DEAD }

const IDLE := &"Idle"
const RUN := &"Running_A"
const ATTACK := &"1H_Melee_Attack_Chop"
const HURT := &"Hit_A"
const DEATH := &"Death_A"
# 1H_Melee_Attack_Chop 动作轨迹：0.00..0.64s 高举蓄力，0.70..0.77s 刀锋劈落至玩家胸腹受击点（z=+1.13..1.24m）
const WINDUP := 0.75
const ATTACK_END := 1.28
const REACH := 2.05
const RESONANCE_IMMUNITY_DURATION: float = 2.5
const HP_BAR_TEX_W: int = 512
const HP_BAR_TEX_H: int = 56
const HP_TRAIL_HOLD_SEC: float = 0.25
const HP_TRAIL_DECAY_SPEED: float = 1.65
const UIStyle: GDScript = preload("res://assets/ui/theme/loopbound_ui_style.gd")
const VFXFactoryScript: GDScript = preload("res://scripts/vfx/vfx_factory.gd")
const MAIN_FONT_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"
const CALLIGRAPHY_FONT_PATH: String = "res://assets/fonts/MaShanZheng-Regular.ttf"
const MARK_FIRE_CHAR_COLOR: Color = Color(1.0, 0.93, 0.74, 1.0)
const MARK_LIGHTNING_CHAR_COLOR: Color = Color(0.929, 0.976, 1.0, 1.0)
const MARK_ICE_CHAR_COLOR: Color = Color(0.969, 0.988, 1.0, 1.0)
const MARK_INK_CHAR_COLOR: Color = Color(0.925, 0.918, 0.894, 1.0)
const MARK_MERGE_SPLIT_OFFSET: float = 0.32
const MARK_MERGE_IMPACT_TIME: float = 0.08
const MARK_IMMUNITY_REVEAL_DELAY: float = 0.30

@export var max_health: float = 3000.0
@export var awareness := 10.0
@export var speed := 2.35
var health: float
var target: CharacterBody3D
var state := State.IDLE
var timer := 0.0
var cooldown := 0.0
var strike_pending := false
var engaged := false
var finished_round := false
var flash_timer := 0.0
var flash_duration := 0.14
var hitstop_timer := 0.0
var hit_shake_timer := 0.0
var hit_shake_phase := 0.0
var _elec_stun_shake_timer: float = 0.0
var _elec_stun_shake_phase: float = 0.0
var knockback_velocity := Vector3.ZERO
var rig_base_pos := Vector3.ZERO
var _rig_base_rot_x: float = 0.0
var _recoil_tilt_tween: Tween = null
var flash_material := ShaderMaterial.new()
var meshes: Array[Node] = []

## 元素印记与 2.5s 共鸣免疫冷却状态
var active_element_mark: StringName = &""
var mark_source_cast_id: int = 0
var resonance_immunity_timer: float = 0.0
var _mark_pulse_time: float = 0.0
## 冰系共鸣衍生状态（无飘字，全靠敌身克制状态微粒与动作/受击反馈传达）
var armor_shatter_timer: float = 0.0
var armor_shatter_damage_mult: float = 1.25
var _armor_shatter_vfx: Node3D = null
var frost_slow_timer: float = 0.0
var frost_slow_scale: float = 0.45
var _ink_frost_slow_vfx: Node3D = null
## 火+玄墨「焚烬灼烧」持续掉血状态（4.0s 期间目标周身飘起暗黑焦灰片与微小亮橙火星，无飘字）
var burn_ink_timer: float = 0.0
var burn_ink_tick_accum: float = 0.0
var burn_ink_dps: float = 30.0
var _burn_ink_vfx: Node3D = null
var _hp_trail_ratio: float = 1.0
var _hp_trail_hold_timer: float = 0.0
var _hp_last_drawn_ratio: float = -1.0
var _hp_last_drawn_trail: float = -1.0

var _hp_bar_sprite: Sprite3D = null
var _hp_bar_image: Image = null
var _hp_bar_texture: ImageTexture = null
var _hp_name_label: Label3D = null
var _hp_text_label: Label3D = null
var _mark_anchor: Node3D = null
var _mark_seal_sprite: Sprite3D = null
var _mark_char_label: Label3D = null
var _immunity_cd_label: Label3D = null
var _mark_pop_tween: Tween = null
var _resonance_merge_active: bool = false
var _resonance_merge_root: Node3D = null
var _resonance_merge_tween: Tween = null

static var _hp_frame_img_cache: Image = null
static var _seal_tex_fire: Texture2D = null
static var _seal_tex_lightning: Texture2D = null
static var _seal_tex_ice: Texture2D = null
static var _seal_tex_ink: Texture2D = null
static var _seal_tex_immune: Texture2D = null
static var _main_font_cache: Font = null
static var _calligraphy_font_cache: Font = null
static var _merge_spark_procs: Array[ParticleProcessMaterial] = []
static var _merge_spark_meshes: Array[BoxMesh] = []

@onready var rig: Node3D = $Rig
@onready var clips: AnimationPlayer = rig.find_child("AnimationPlayer", true, false)
@onready var tell: MeshInstance3D = $Windup

func _ready() -> void:
	add_to_group("enemies")
	health = max_health
	rig_base_pos = rig.position
	_rig_base_rot_x = rig.rotation.x
	flash_material.shader = preload("res://assets/vfx/common/hit_flash.gdshader")
	flash_material.set_shader_parameter("flash_color", Color(1.0, 0.85, 0.65))
	flash_material.set_shader_parameter("strength", 0.0)
	var skeleton := rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var grip := BoneAttachment3D.new()
	grip.bone_name = "handslot.r"
	skeleton.add_child(grip)
	grip.add_child(preload("res://assets/enemies/skeleton/Skeleton_Blade.gltf").instantiate())
	meshes = rig.find_children("*", "MeshInstance3D", true, false)
	for name in [IDLE, RUN]:
		var animation := clips.get_animation(name)
		animation.loop_mode = Animation.LOOP_LINEAR
	_build_overhead_status_ui()
	_refresh_overhead_hp_bar()
	_refresh_element_mark_visual()
	play(IDLE)

func _build_overhead_status_ui() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ensure_overhead_art_assets()

	var main_font: Font = _get_overhead_font(MAIN_FONT_PATH, false)
	var seal_font: Font = _get_overhead_font(CALLIGRAPHY_FONT_PATH, true)

	# 1. 头顶血量数字（y = 2.04，紧贴水墨血条下方）
	_hp_text_label = Label3D.new()
	_hp_text_label.name = "OverheadHPText"
	_hp_text_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_text_label.shaded = false
	_hp_text_label.pixel_size = 0.0034
	if main_font != null:
		_hp_text_label.font = main_font
	_hp_text_label.font_size = 22
	_hp_text_label.outline_size = 6
	_hp_text_label.modulate = Color(0.9255, 0.9059, 0.8627, 0.92)
	_hp_text_label.outline_modulate = Color(0.0392, 0.0471, 0.0627, 0.94)
	_hp_text_label.position = Vector3(0.0, 2.04, 0.0)
	_hp_text_label.render_priority = 10
	add_child(_hp_text_label)

	# 2. 成品古铜端饰暗朱砂水墨血条 + 0.25s 暖白延迟残影（y = 2.18）
	_hp_bar_image = Image.create(HP_BAR_TEX_W, HP_BAR_TEX_H, false, Image.FORMAT_RGBA8)
	_hp_bar_texture = ImageTexture.create_from_image(_hp_bar_image)
	_hp_bar_sprite = Sprite3D.new()
	_hp_bar_sprite.name = "OverheadHPBar"
	_hp_bar_sprite.texture = _hp_bar_texture
	_hp_bar_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_bar_sprite.shaded = false
	_hp_bar_sprite.pixel_size = 0.0025
	_hp_bar_sprite.position = Vector3(0.0, 2.18, 0.0)
	_hp_bar_sprite.render_priority = 11
	add_child(_hp_bar_sprite)

	# 3. 敌人名称（y = 2.31，象牙白字，思源宋体）
	_hp_name_label = Label3D.new()
	_hp_name_label.name = "OverheadEnemyName"
	_hp_name_label.text = "荒墟守卫"
	_hp_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_name_label.shaded = false
	_hp_name_label.pixel_size = 0.0038
	if main_font != null:
		_hp_name_label.font = main_font
	_hp_name_label.font_size = 30
	_hp_name_label.outline_size = 8
	_hp_name_label.modulate = Color(0.9255, 0.9059, 0.8627, 0.96)
	_hp_name_label.outline_modulate = Color(0.0392, 0.0471, 0.0627, 0.94)
	_hp_name_label.position = Vector3(0.0, 2.31, 0.0)
	_hp_name_label.render_priority = 12
	add_child(_hp_name_label)

	# 4. 血条正上方错层成品石刻印章风印记（y = 2.68，外环石刻底 + 马善政毛笔楷书 3D Label3D「火/雷/免」）
	_mark_anchor = Node3D.new()
	_mark_anchor.name = "OverheadElementMarkAnchor"
	_mark_anchor.position = Vector3(0.0, 2.68, 0.0)
	_mark_anchor.visible = false
	add_child(_mark_anchor)

	_mark_seal_sprite = Sprite3D.new()
	_mark_seal_sprite.name = "OverheadMarkSeal"
	_mark_seal_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark_seal_sprite.shaded = false
	_mark_seal_sprite.pixel_size = 0.0024
	_mark_seal_sprite.render_priority = 14
	_mark_anchor.add_child(_mark_seal_sprite)

	_mark_char_label = Label3D.new()
	_mark_char_label.name = "OverheadMarkChar"
	_mark_char_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark_char_label.shaded = false
	_mark_char_label.no_depth_test = true
	_mark_char_label.pixel_size = 0.0030
	if seal_font != null:
		_mark_char_label.font = seal_font
	_mark_char_label.font_size = 76
	_mark_char_label.outline_size = 16
	_mark_char_label.outline_modulate = Color(0.032, 0.038, 0.050, 0.98)
	_mark_char_label.position = Vector3(0.0, 0.01, 0.0)
	_mark_char_label.render_priority = 15
	_mark_anchor.add_child(_mark_char_label)

	_immunity_cd_label = Label3D.new()
	_immunity_cd_label.name = "OverheadImmunityCD"
	_immunity_cd_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_immunity_cd_label.shaded = false
	_immunity_cd_label.no_depth_test = true
	_immunity_cd_label.pixel_size = 0.0030
	if main_font != null:
		_immunity_cd_label.font = main_font
	_immunity_cd_label.font_size = 34
	_immunity_cd_label.outline_size = 8
	_immunity_cd_label.position = Vector3(0.0, -0.14, 0.0)
	_immunity_cd_label.modulate = Color(0.88, 0.90, 0.92, 0.96)
	_immunity_cd_label.outline_modulate = Color(0.04, 0.05, 0.06, 0.96)
	_immunity_cd_label.render_priority = 16
	_immunity_cd_label.visible = false
	_mark_anchor.add_child(_immunity_cd_label)

static func _get_overhead_font(font_path: String, is_calligraphy: bool) -> Font:
	if is_calligraphy and _calligraphy_font_cache != null:
		return _calligraphy_font_cache
	if not is_calligraphy and _main_font_cache != null:
		return _main_font_cache
	var resolved: Font = null
	if ResourceLoader.exists(font_path):
		var loaded: Resource = load(font_path)
		if loaded is Font:
			resolved = loaded as Font
	if resolved == null:
		var abs_path: String = ProjectSettings.globalize_path(font_path)
		if FileAccess.file_exists(abs_path):
			var ff: FontFile = FontFile.new()
			if ff.load_dynamic_font(abs_path) == OK:
				ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
				resolved = ff
	if resolved == null:
		resolved = UIStyle.get_wuxia_font()
	if is_calligraphy:
		_calligraphy_font_cache = resolved
	else:
		_main_font_cache = resolved
	return resolved

static func _build_seal_medallion_texture(source_tex: Texture2D, center_tint: Color, strip_purple: bool = false) -> Texture2D:
	if source_tex == null:
		return null
	var src_img: Image = source_tex.get_image()
	if src_img == null or src_img.is_empty():
		return source_tex
	var img: Image = src_img.duplicate() as Image
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5
	var inv_r: float = 1.0 / maxf(minf(cx, cy), 1.0)
	for y: int in range(h):
		for x: int in range(w):
			var px: Color = img.get_pixel(x, y)
			if px.a < 0.02:
				continue
			if strip_purple and px.r > px.g * 1.05 and px.b > px.g * 1.05:
				# 彻底清除雷印贴图中任何紫色/品红色相，映射至纯自然电蓝/纯白
				var lum: float = clampf(px.r * 0.30 + px.g * 0.40 + px.b * 0.30, 0.0, 1.0)
				var sky_blue: Color = Color(0.118, 0.533, 1.0, px.a).lerp(Color(0.929, 0.976, 1.0, px.a), smoothstep(0.45, 0.95, lum))
				px = Color(sky_blue.r, sky_blue.g, sky_blue.b, px.a)
			var dx: float = (float(x) - cx) * inv_r
			var dy: float = (float(y) - cy) * inv_r
			var dist: float = sqrt(dx * dx + dy * dy)
			# 保留外圈石刻环、火/雷光效与右上锁扣，柔和压暗中心区以承托马善政书法 3D Label3D 字符（无重影）
			var center_mask: float = 1.0 - smoothstep(0.42, 0.64, dist)
			if center_mask > 0.001:
				var darkened: Color = px.lerp(Color(center_tint.r, center_tint.g, center_tint.b, px.a), center_mask * 0.90)
				img.set_pixel(x, y, darkened)
			elif strip_purple:
				img.set_pixel(x, y, px)
	return ImageTexture.create_from_image(img)

static func _build_recolored_seal_texture(source_tex: Texture2D, rim_tint: Color, center_tint: Color) -> Texture2D:
	if source_tex == null:
		return null
	var src_img: Image = source_tex.get_image()
	if src_img == null or src_img.is_empty():
		return source_tex
	var img: Image = src_img.duplicate() as Image
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5
	var inv_r: float = 1.0 / maxf(minf(cx, cy), 1.0)
	for y: int in range(h):
		for x: int in range(w):
			var px: Color = img.get_pixel(x, y)
			if px.a < 0.02:
				continue
			var lum: float = clampf(px.r * 0.299 + px.g * 0.587 + px.b * 0.114, 0.0, 1.0)
			var dx: float = (float(x) - cx) * inv_r
			var dy: float = (float(y) - cy) * inv_r
			var dist: float = sqrt(dx * dx + dy * dy)
			var center_mask: float = 1.0 - smoothstep(0.42, 0.64, dist)
			var tinted: Color = Color(
				clampf(rim_tint.r * (0.35 + 0.85 * lum), 0.0, 1.0),
				clampf(rim_tint.g * (0.35 + 0.85 * lum), 0.0, 1.0),
				clampf(rim_tint.b * (0.35 + 0.85 * lum), 0.0, 1.0),
				px.a
			)
			if center_mask > 0.001:
				tinted = tinted.lerp(Color(center_tint.r, center_tint.g, center_tint.b, px.a), center_mask * 0.90)
			img.set_pixel(x, y, tinted)
	return ImageTexture.create_from_image(img)

static func _ensure_overhead_art_assets() -> void:
	if _seal_tex_fire == null:
		_seal_tex_fire = _build_seal_medallion_texture(UIStyle.get_ui_texture("seal_fire.png"), Color(0.18, 0.08, 0.04, 1.0), false)
	if _seal_tex_lightning == null:
		_seal_tex_lightning = _build_seal_medallion_texture(UIStyle.get_ui_texture("seal_lightning.png"), Color(0.04, 0.10, 0.18, 1.0), true)
	if _seal_tex_ice == null:
		_seal_tex_ice = _build_recolored_seal_texture(UIStyle.get_ui_texture("seal_immune.png"), Color(0.749, 0.910, 0.961, 1.0), Color(0.14, 0.24, 0.31, 1.0))
	if _seal_tex_ink == null:
		_seal_tex_ink = _build_recolored_seal_texture(UIStyle.get_ui_texture("seal_immune.png"), Color(0.76, 0.78, 0.80, 1.0), Color(0.045, 0.052, 0.066, 1.0))
	if _seal_tex_immune == null:
		_seal_tex_immune = _build_seal_medallion_texture(UIStyle.get_ui_texture("seal_immune.png"), Color(0.11, 0.12, 0.14, 1.0), false)
	if _hp_frame_img_cache == null:
		var frame_tex: Texture2D = UIStyle.get_ui_texture("enemy_hp_frame.png")
		if frame_tex != null:
			var img: Image = frame_tex.get_image()
			if img != null and not img.is_empty():
				if img.get_width() != HP_BAR_TEX_W or img.get_height() != HP_BAR_TEX_H:
					img.resize(HP_BAR_TEX_W, HP_BAR_TEX_H, Image.INTERPOLATE_LANCZOS)
				if img.get_format() != Image.FORMAT_RGBA8:
					img.convert(Image.FORMAT_RGBA8)
				_hp_frame_img_cache = img

func _refresh_overhead_hp_bar(force_redraw: bool = false) -> void:
	if state == State.DEAD:
		if is_instance_valid(_hp_bar_sprite):
			_hp_bar_sprite.visible = false
		if is_instance_valid(_hp_name_label):
			_hp_name_label.visible = false
		if is_instance_valid(_hp_text_label):
			_hp_text_label.visible = false
		return
	var ratio: float = clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	if _hp_trail_ratio < ratio:
		_hp_trail_ratio = ratio
	if is_instance_valid(_hp_text_label):
		_hp_text_label.visible = true
		_hp_text_label.text = "%d / %d" % [int(ceil(health)), int(round(max_health))]
	if is_instance_valid(_hp_name_label):
		_hp_name_label.visible = true
	if _hp_bar_image == null or _hp_bar_texture == null or not is_instance_valid(_hp_bar_sprite):
		return
	_hp_bar_sprite.visible = true
	if not force_redraw and absf(ratio - _hp_last_drawn_ratio) < 0.001 and absf(_hp_trail_ratio - _hp_last_drawn_trail) < 0.001:
		return
	_hp_last_drawn_ratio = ratio
	_hp_last_drawn_trail = _hp_trail_ratio
	_ensure_overhead_art_assets()

	_hp_bar_image.fill(Color(0.0, 0.0, 0.0, 0.0))

	# 内槽区域与成品 enemy_hp_frame.png 挖空窗口严格对齐
	var bar_left: int = 44
	var bar_right: int = HP_BAR_TEX_W - 44
	var bar_top: int = 16
	var bar_bottom: int = 38
	var bar_w: int = bar_right - bar_left
	var filled_x: int = bar_left + int(round(float(bar_w) * ratio))
	var trail_x: int = bar_left + int(round(float(bar_w) * _hp_trail_ratio))

	var ink_bg: Color = Color(0.0392, 0.0471, 0.0627, 0.92)
	var cinnabar_dark: Color = Color(0.6000, 0.1333, 0.1333, 1.0)    # #992222
	var cinnabar_bright: Color = Color(0.7882, 0.2314, 0.2314, 1.0)  # #C93B3B
	var trail_warm: Color = Color(0.95, 0.90, 0.80, 0.94)

	# 1. 绘制暗朱砂水墨血条主体与 0.25s 暖白受击延迟残影
	for y: int in range(bar_top, bar_bottom):
		var v: float = clampf(float(y - bar_top) / maxf(float(bar_bottom - bar_top - 1), 1.0), 0.0, 1.0)
		for x: int in range(bar_left, bar_right):
			if x < filled_x:
				var u: float = clampf(float(x - bar_left) / maxf(float(bar_w), 1.0), 0.0, 1.0)
				var c: Color = cinnabar_dark.lerp(cinnabar_bright, 0.30 + 0.70 * u)
				if v < 0.26:
					c = c.lightened(0.18)
				elif v > 0.74:
					c = c.darkened(0.24)
				if filled_x - x <= 3 and ratio < 0.995:
					c = c.lerp(Color(1.0, 0.84, 0.68, 1.0), 0.58)
				_hp_bar_image.set_pixel(x, y, c)
			elif x < trail_x:
				_hp_bar_image.set_pixel(x, y, trail_warm)
			else:
				_hp_bar_image.set_pixel(x, y, ink_bg)

	# 2. 四等分暗金水墨刻度线
	for q: int in range(1, 4):
		var tx: int = bar_left + int(round(float(bar_w) * float(q) * 0.25))
		for y: int in range(bar_top + 1, bar_bottom - 1):
			var prev: Color = _hp_bar_image.get_pixel(tx, y)
			_hp_bar_image.set_pixel(tx, y, prev.darkened(0.32))

	# 3. 将成品雕纹古铜菱形端饰血条外框 Alpha 叠加至顶层
	if _hp_frame_img_cache != null:
		_hp_bar_image.blend_rect(_hp_frame_img_cache, Rect2i(0, 0, HP_BAR_TEX_W, HP_BAR_TEX_H), Vector2i.ZERO)

	_hp_bar_texture.update(_hp_bar_image)

func _refresh_element_mark_visual(pop_in: bool = false) -> void:
	if not is_instance_valid(_mark_anchor) or not is_instance_valid(_mark_seal_sprite):
		return
	if state == State.DEAD:
		_cancel_dual_mark_merge()
		_mark_anchor.visible = false
		return
	if _resonance_merge_active:
		# 双印合体演出期间由合体动画接管头顶显示，0.28s 后再平滑浮现灰色「免」印
		_mark_anchor.visible = false
		return
	_ensure_overhead_art_assets()

	if resonance_immunity_timer > 0.0:
		_mark_anchor.visible = true
		if not is_instance_valid(_mark_pop_tween) or not _mark_pop_tween.is_running():
			_mark_anchor.scale = Vector3.ONE * 0.94
		_mark_seal_sprite.texture = _seal_tex_immune
		_mark_seal_sprite.modulate = Color(0.86, 0.88, 0.91, 0.92)
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = true
			_mark_char_label.text = "免"
			_mark_char_label.font_size = 64
			_mark_char_label.position = Vector3(0.0, 0.045, 0.0)
			_mark_char_label.modulate = Color(0.82, 0.85, 0.88, 0.94)
		if is_instance_valid(_immunity_cd_label):
			_immunity_cd_label.visible = true
			_immunity_cd_label.text = "%.1fs" % maxf(0.1, resonance_immunity_timer)
		return

	if is_instance_valid(_immunity_cd_label):
		_immunity_cd_label.visible = false
	_mark_seal_sprite.modulate = Color.WHITE

	if active_element_mark == &"fire":
		_mark_anchor.visible = true
		_mark_seal_sprite.texture = _seal_tex_fire
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = true
			_mark_char_label.text = "火"
			_mark_char_label.font_size = 76
			_mark_char_label.position = Vector3(0.0, 0.01, 0.0)
			_mark_char_label.modulate = MARK_FIRE_CHAR_COLOR
		if pop_in:
			_play_mark_pop()
	elif active_element_mark == &"lightning":
		_mark_anchor.visible = true
		_mark_seal_sprite.texture = _seal_tex_lightning
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = true
			_mark_char_label.text = "雷"
			_mark_char_label.font_size = 76
			_mark_char_label.position = Vector3(0.0, 0.01, 0.0)
			_mark_char_label.modulate = MARK_LIGHTNING_CHAR_COLOR
		if pop_in:
			_play_mark_pop()
	elif active_element_mark == &"ice":
		_mark_anchor.visible = true
		_mark_seal_sprite.texture = _seal_tex_ice
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = true
			_mark_char_label.text = "冰"
			_mark_char_label.font_size = 76
			_mark_char_label.position = Vector3(0.0, 0.01, 0.0)
			_mark_char_label.modulate = MARK_ICE_CHAR_COLOR
		if pop_in:
			_play_mark_pop()
	elif active_element_mark == &"ink":
		_mark_anchor.visible = true
		_mark_seal_sprite.texture = _seal_tex_ink
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = true
			_mark_char_label.text = "墨"
			_mark_char_label.font_size = 76
			_mark_char_label.position = Vector3(0.0, 0.01, 0.0)
			_mark_char_label.modulate = MARK_INK_CHAR_COLOR
		if pop_in:
			_play_mark_pop()
	else:
		_mark_anchor.visible = false
		_mark_anchor.scale = Vector3.ONE
		if is_instance_valid(_mark_char_label):
			_mark_char_label.visible = false

func _play_mark_pop() -> void:
	if not is_instance_valid(_mark_anchor):
		return
	if is_instance_valid(_mark_pop_tween):
		_mark_pop_tween.kill()
	_mark_anchor.scale = Vector3.ONE * 0.52
	_mark_pop_tween = create_tween()
	_mark_pop_tween.tween_property(_mark_anchor, "scale", Vector3.ONE * 1.16, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_mark_pop_tween.tween_property(_mark_anchor, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _cancel_dual_mark_merge() -> void:
	_resonance_merge_active = false
	if is_instance_valid(_resonance_merge_tween):
		_resonance_merge_tween.kill()
	_resonance_merge_tween = null
	if is_instance_valid(_resonance_merge_root):
		_resonance_merge_root.queue_free()
	_resonance_merge_root = null

func _create_temp_seal_unit(element_type: StringName) -> Dictionary:
	_ensure_overhead_art_assets()
	var seal_font: Font = _get_overhead_font(CALLIGRAPHY_FONT_PATH, true)
	var holder: Node3D = Node3D.new()
	var sprite: Sprite3D = Sprite3D.new()
	var seal_tex: Texture2D = _seal_tex_lightning
	var seal_char: String = "雷"
	var char_col: Color = MARK_LIGHTNING_CHAR_COLOR
	match element_type:
		&"fire":
			seal_tex = _seal_tex_fire
			seal_char = "火"
			char_col = MARK_FIRE_CHAR_COLOR
		&"lightning":
			seal_tex = _seal_tex_lightning
			seal_char = "雷"
			char_col = MARK_LIGHTNING_CHAR_COLOR
		&"ice":
			seal_tex = _seal_tex_ice
			seal_char = "冰"
			char_col = MARK_ICE_CHAR_COLOR
		&"ink":
			seal_tex = _seal_tex_ink
			seal_char = "墨"
			char_col = MARK_INK_CHAR_COLOR
	sprite.texture = seal_tex
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.pixel_size = 0.0024
	sprite.render_priority = 17
	holder.add_child(sprite)

	var lbl: Label3D = Label3D.new()
	lbl.text = seal_char
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.shaded = false
	lbl.no_depth_test = true
	lbl.pixel_size = 0.0030
	if seal_font != null:
		lbl.font = seal_font
	lbl.font_size = 76
	lbl.outline_size = 16
	lbl.outline_modulate = Color(0.032, 0.038, 0.050, 0.98)
	lbl.modulate = char_col
	lbl.position = Vector3(0.0, 0.01, 0.0)
	lbl.render_priority = 18
	holder.add_child(lbl)
	return {"node": holder, "sprite": sprite, "label": lbl}

func _get_camera_horizontal_right() -> Vector3:
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null:
		var r: Vector3 = cam.global_basis.x
		r.y = 0.0
		if r.length_squared() > 0.0001:
			return r.normalized()
	return Vector3.RIGHT

func _spawn_overhead_merge_burst_fx(world_pos: Vector3) -> void:
	var host: Node = get_parent()
	if not is_instance_valid(host) and get_tree() != null:
		host = get_tree().current_scene
	if not is_instance_valid(host):
		return
	# 白光替换制：彻底移除头顶无属性白金圆环与白光十字星芒，仅保留克制的橙红炽火 + 自然蓝白细碎火星
	if _merge_spark_procs.is_empty():
		var spark_colors: Array[Color] = [
			Color(1.0, 0.384, 0.063, 0.95),
			Color(0.341, 0.769, 1.0, 0.95),
		]
		for c_idx: int in range(2):
			var proc: ParticleProcessMaterial = ParticleProcessMaterial.new()
			proc.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
			proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			proc.emission_sphere_radius = 0.08
			proc.direction = Vector3.UP
			proc.spread = 180.0
			proc.initial_velocity_min = 1.5
			proc.initial_velocity_max = 3.2
			proc.gravity = Vector3.ZERO
			proc.damping_min = 8.5
			proc.damping_max = 12.5
			proc.color = spark_colors[c_idx]
			_merge_spark_procs.append(proc)

			var smesh: BoxMesh = BoxMesh.new()
			smesh.size = Vector3(0.010, 0.056, 0.010)
			var smat: StandardMaterial3D = StandardMaterial3D.new()
			smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			smat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			smat.albedo_color = spark_colors[c_idx]
			smat.emission_enabled = true
			smat.emission = spark_colors[c_idx]
			smat.emission_energy_multiplier = 1.45
			smesh.material = smat
			_merge_spark_meshes.append(smesh)
	for s_idx: int in range(2):
		var sparks: GPUParticles3D = GPUParticles3D.new()
		sparks.emitting = false
		sparks.amount = 6
		sparks.lifetime = 0.18
		sparks.one_shot = true
		sparks.explosiveness = 0.98
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sparks.process_material = _merge_spark_procs[s_idx]
		sparks.draw_pass_1 = _merge_spark_meshes[s_idx]
		sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		host.add_child(sparks)
		sparks.global_position = world_pos
		sparks.reset_physics_interpolation()
		sparks.restart()
		sparks.emitting = true
		var clean_tw: Tween = sparks.create_tween()
		clean_tw.set_ignore_time_scale(true)
		clean_tw.tween_interval(0.24)
		clean_tw.tween_callback(sparks.queue_free)

## 头顶「双印合体炸裂」三拍同步演出（ignore_time_scale，不受 90ms 顿帧卡死）：
## - 第 1 拍（0.00s~0.08s）：旧印 A 与新触发印 B 对称错开 ±0.32m 后强加速弧线猛撞重合，瞬间放大至 1.28 并泛白金核心
## - 第 2 拍（0.08s）：与 3D 爆雷共鸣同一帧炸开白金扩散环 + 橙红/蓝白碎星火花后消散
## - 第 3 拍（0.28s 后）：平滑浮现低调灰色 2.5s 共鸣免疫石印（「免」）
func _play_dual_mark_merge_sequence(mark_a: StringName, mark_b: StringName) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(_mark_anchor):
		_refresh_element_mark_visual(false)
		return
	_cancel_dual_mark_merge()
	_resonance_merge_active = true
	_mark_anchor.visible = false

	var merge_root: Node3D = Node3D.new()
	merge_root.name = "DualMarkMergeFx"
	merge_root.position = _mark_anchor.position
	add_child(merge_root)
	_resonance_merge_root = merge_root

	var unit_a: Dictionary = _create_temp_seal_unit(mark_a)
	var unit_b: Dictionary = _create_temp_seal_unit(mark_b)
	var node_a: Node3D = unit_a["node"] as Node3D
	var node_b: Node3D = unit_b["node"] as Node3D
	var spr_a: Sprite3D = unit_a["sprite"] as Sprite3D
	var spr_b: Sprite3D = unit_b["sprite"] as Sprite3D
	var lbl_a: Label3D = unit_a["label"] as Label3D
	var lbl_b: Label3D = unit_b["label"] as Label3D
	merge_root.add_child(node_a)
	merge_root.add_child(node_b)

	var base_lbl_a: Color = lbl_a.modulate
	var base_lbl_b: Color = lbl_b.modulate
	var white_gold: Color = Color(1.0, 0.97, 0.84, 1.0)

	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	_resonance_merge_tween = tw

	# 第 1 拍（0.00s ~ 0.08s）：先左右错开至 ±0.32m，再强加速弧线猛撞正中心重合
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(merge_root):
			return
		var cam_right: Vector3 = _get_camera_horizontal_right()
		var local_right: Vector3 = global_basis.inverse() * cam_right
		local_right.y = 0.0
		local_right = local_right.normalized() if local_right.length_squared() > 0.0001 else Vector3.RIGHT
		var sep: float
		var arc_y: float
		var scl: float
		var flash_w: float = 0.0
		if t < 0.026:
			# 0.000s ~ 0.026s 迅速左右对称错开至 ±0.32m
			var u_split: float = clampf(t / 0.026, 0.0, 1.0)
			var ease_split: float = 1.0 - pow(1.0 - u_split, 2.2)
			sep = lerpf(0.06, MARK_MERGE_SPLIT_OFFSET, ease_split)
			arc_y = sin(u_split * PI * 0.5) * 0.065
			scl = lerpf(0.92, 1.04, ease_split)
		else:
			# 0.026s ~ 0.080s 强加速弧线猛撞正中心重合，撞击瞬间放大至 1.28 并泛白金核心
			var u_slam: float = clampf((t - 0.026) / maxf(MARK_MERGE_IMPACT_TIME - 0.026, 0.01), 0.0, 1.0)
			var accel: float = pow(u_slam, 2.55)
			sep = lerpf(MARK_MERGE_SPLIT_OFFSET, 0.0, accel)
			arc_y = sin((1.0 - u_slam) * PI) * 0.075
			scl = lerpf(1.02, 1.28, pow(u_slam, 2.2))
			flash_w = smoothstep(0.68, 1.0, u_slam)
		node_a.position = -local_right * sep + Vector3.UP * arc_y
		node_b.position = local_right * sep + Vector3.UP * arc_y
		node_a.scale = Vector3.ONE * scl
		node_b.scale = Vector3.ONE * scl
		spr_a.modulate = Color.WHITE.lerp(white_gold * 1.55, flash_w)
		spr_b.modulate = Color.WHITE.lerp(white_gold * 1.55, flash_w)
		lbl_a.modulate = base_lbl_a.lerp(white_gold, flash_w)
		lbl_b.modulate = base_lbl_b.lerp(white_gold, flash_w)
	, 0.0, MARK_MERGE_IMPACT_TIME, MARK_MERGE_IMPACT_TIME)

	# 第 2 拍（0.08s 同一帧同步爆裂）：炸开白金扩散环 + 橙红蓝白碎星火花，合体双印立刻消散
	tw.tween_callback(func() -> void:
		if not is_instance_valid(self) or state == State.DEAD:
			return
		var burst_world: Vector3 = global_position + _mark_anchor.position
		_spawn_overhead_merge_burst_fx(burst_world)
		if is_instance_valid(merge_root):
			merge_root.visible = false
	)

	# 第 3 拍（0.28s 后）：平滑浮现低调灰色 2.5s 共鸣免疫石印（「免」）
	tw.tween_interval(maxf(0.05, MARK_IMMUNITY_REVEAL_DELAY - MARK_MERGE_IMPACT_TIME))
	tw.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		if is_instance_valid(_resonance_merge_root):
			_resonance_merge_root.queue_free()
		_resonance_merge_root = null
		_resonance_merge_active = false
		_resonance_merge_tween = null
		if state == State.DEAD:
			return
		_refresh_element_mark_visual(false)
		if is_instance_valid(_mark_anchor) and _mark_anchor.visible:
			if is_instance_valid(_mark_pop_tween):
				_mark_pop_tween.kill()
			_mark_anchor.scale = Vector3.ONE * 0.68
			if is_instance_valid(_mark_seal_sprite):
				_mark_seal_sprite.modulate.a = 0.0
			if is_instance_valid(_mark_char_label):
				_mark_char_label.modulate.a = 0.0
			_mark_pop_tween = create_tween().set_parallel()
			_mark_pop_tween.set_ignore_time_scale(true)
			_mark_pop_tween.tween_property(_mark_anchor, "scale", Vector3.ONE * 0.94, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			if is_instance_valid(_mark_seal_sprite):
				_mark_pop_tween.tween_property(_mark_seal_sprite, "modulate:a", 0.92, 0.14).set_ease(Tween.EASE_OUT)
			if is_instance_valid(_mark_char_label):
				_mark_pop_tween.tween_property(_mark_char_label, "modulate:a", 0.94, 0.14).set_ease(Tween.EASE_OUT)
	)

static func _is_resonance_element(element_type: StringName) -> bool:
	return element_type == &"fire" or element_type == &"lightning" or element_type == &"ice" or element_type == &"ink"

static func _resolve_resonance_combo(mark_a: StringName, mark_b: StringName) -> StringName:
	if (mark_a == &"fire" and mark_b == &"lightning") or (mark_a == &"lightning" and mark_b == &"fire"):
		return &"fire_lightning"
	if (mark_a == &"fire" and mark_b == &"ice") or (mark_a == &"ice" and mark_b == &"fire"):
		return &"fire_ice"
	if (mark_a == &"lightning" and mark_b == &"ice") or (mark_a == &"ice" and mark_b == &"lightning"):
		return &"lightning_ice"
	if (mark_a == &"ink" and mark_b == &"ice") or (mark_a == &"ice" and mark_b == &"ink"):
		return &"ink_ice"
	if (mark_a == &"fire" and mark_b == &"ink") or (mark_a == &"ink" and mark_b == &"fire"):
		return &"fire_ink"
	if (mark_a == &"lightning" and mark_b == &"ink") or (mark_a == &"ink" and mark_b == &"lightning"):
		return &"lightning_ink"
	return &""

## 元素命中结算：
## - 共鸣免疫期内（2.5s）无法挂新标记也无法触发共鸣
## - 无标记时挂载新属性并绑定 source_cast_id
## - 同属性再次命中仅维持原印记、不触发共鸣
## - 已注册双向组合（火+雷、冰+火、冰+雷、冰+玄墨）命中启动头顶双印合体演出、挂上 2.5s 共鸣免疫 CD，并返回 triggered_resonance = true
func apply_element_hit(element_type: StringName, source_cast_id: int) -> Dictionary:
	if state == State.DEAD or finished_round:
		return {"triggered_resonance": false, "combo_key": &""}
	if not _is_resonance_element(element_type):
		return {"triggered_resonance": false, "combo_key": &""}
	if resonance_immunity_timer > 0.0:
		return {"triggered_resonance": false, "combo_key": &""}
	if active_element_mark == &"":
		active_element_mark = element_type
		mark_source_cast_id = source_cast_id
		_mark_pulse_time = 0.0
		_refresh_element_mark_visual(true)
		return {"triggered_resonance": false, "combo_key": &""}
	if active_element_mark == element_type:
		return {"triggered_resonance": false, "combo_key": &""}
	var combo_key: StringName = _resolve_resonance_combo(active_element_mark, element_type)
	if combo_key != &"":
		var prev_mark: StringName = active_element_mark
		active_element_mark = &""
		mark_source_cast_id = 0
		resonance_immunity_timer = RESONANCE_IMMUNITY_DURATION
		_play_dual_mark_merge_sequence(prev_mark, element_type)
		return {"triggered_resonance": true, "combo_key": combo_key}
	return {"triggered_resonance": false, "combo_key": &""}

## 寒雷碎甲状态：施加持续碎甲易伤，敌身挂极克制冷白/电蓝细碎冰电微粒环绕（无飘字）
func apply_armor_shatter(duration: float = 5.5, mult: float = 1.25) -> void:
	if state == State.DEAD or finished_round:
		return
	armor_shatter_timer = maxf(armor_shatter_timer, duration)
	armor_shatter_damage_mult = maxf(1.0, mult)
	if DisplayServer.get_name() != "headless" and not is_instance_valid(_armor_shatter_vfx):
		_armor_shatter_vfx = VFXFactoryScript.create_armor_shatter_status_vfx()
		add_child(_armor_shatter_vfx)

## 寒江雪状态：立刻施加短促凝墨冻滞 + 持续强力迟缓，敌身挂极克制淡墨冷霜微粒（无飘字）
func apply_ink_frost_bind(freeze_sec: float = 0.35, slow_duration: float = 3.2, slow_scale: float = 0.45) -> void:
	if state == State.DEAD or finished_round:
		return
	tell.hide()
	strike_pending = false
	hitstop_timer = maxf(hitstop_timer, freeze_sec)
	frost_slow_timer = maxf(frost_slow_timer, slow_duration)
	frost_slow_scale = clampf(slow_scale, 0.25, 0.85)
	flash_duration = maxf(0.18, freeze_sec * 0.55)
	flash_timer = maxf(flash_timer, flash_duration)
	flash_material.set_shader_parameter("flash_color", Color(0.82, 0.91, 0.96))
	flash_material.set_shader_parameter("strength", 0.95)
	for mesh: Node in meshes:
		if mesh is GeometryInstance3D:
			(mesh as GeometryInstance3D).material_overlay = flash_material
	if DisplayServer.get_name() != "headless" and not is_instance_valid(_ink_frost_slow_vfx):
		_ink_frost_slow_vfx = VFXFactoryScript.create_ink_frost_slow_status_vfx()
		add_child(_ink_frost_slow_vfx)

## 焚墨爆「焚烬灼烧」状态：4.0s 持续掉血，周身飘起极克制的暗黑焦灰片 + 微小亮橙火星（无飘字）
func apply_burn_ink_dot(duration: float = 4.0, dps: float = 30.0) -> void:
	if state == State.DEAD or finished_round:
		return
	burn_ink_timer = maxf(burn_ink_timer, duration)
	burn_ink_dps = maxf(burn_ink_dps, dps)
	if DisplayServer.get_name() != "headless" and not is_instance_valid(_burn_ink_vfx):
		_burn_ink_vfx = VFXFactoryScript.create_burn_ink_status_vfx()
		add_child(_burn_ink_vfx)

func _apply_burn_dot_tick(tick_damage: float) -> void:
	if state == State.DEAD or finished_round or tick_damage <= 0.0:
		return
	var final_damage: float = tick_damage * (armor_shatter_damage_mult if armor_shatter_timer > 0.0 else 1.0)
	health = maxf(0.0, health - final_damage)
	_hp_trail_hold_timer = maxf(_hp_trail_hold_timer, 0.16)
	if flash_timer <= 0.0:
		flash_duration = 0.08
		flash_timer = flash_duration
		flash_material.set_shader_parameter("flash_color", Color(1.0, 0.42, 0.10))
		flash_material.set_shader_parameter("strength", 0.42)
		for mesh: Node in meshes:
			if mesh is GeometryInstance3D:
				(mesh as GeometryInstance3D).material_overlay = flash_material
	if health == 0.0:
		state = State.DEAD
		collision_layer = 0
		velocity = Vector3.ZERO
		_elec_stun_shake_timer = 0.0
		if is_instance_valid(_recoil_tilt_tween):
			_recoil_tilt_tween.kill()
			_recoil_tilt_tween = null
		rig.rotation.x = _rig_base_rot_x
		active_element_mark = &""
		mark_source_cast_id = 0
		resonance_immunity_timer = 0.0
		_clear_resonance_status_effects()
		_refresh_element_mark_visual(false)
		play(DEATH)
		defeated.emit()
	_refresh_overhead_hp_bar()
	health_changed.emit()

func _clear_resonance_status_effects() -> void:
	armor_shatter_timer = 0.0
	frost_slow_timer = 0.0
	burn_ink_timer = 0.0
	burn_ink_tick_accum = 0.0
	if is_instance_valid(_armor_shatter_vfx):
		_armor_shatter_vfx.queue_free()
	_armor_shatter_vfx = null
	if is_instance_valid(_ink_frost_slow_vfx):
		_ink_frost_slow_vfx.queue_free()
	_ink_frost_slow_vfx = null
	if is_instance_valid(_burn_ink_vfx):
		_burn_ink_vfx.queue_free()
	_burn_ink_vfx = null
	if is_instance_valid(clips) and hitstop_timer <= 0.0:
		clips.speed_scale = 1.0

func clear_element_mark_by_source(source_cast_id: int) -> void:
	if source_cast_id <= 0 or active_element_mark == &"":
		return
	if mark_source_cast_id == source_cast_id:
		active_element_mark = &""
		mark_source_cast_id = 0
		_refresh_element_mark_visual(false)

func play(clip: StringName, rate := 1.0) -> void:
	if clips.current_animation == clip:
		clips.stop(true)
	clips.play(clip, 0.10, rate)

func _physics_process(delta: float) -> void:
	# 0.25s 受击暖白延迟血条残影更新
	if state != State.DEAD:
		var cur_ratio: float = clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
		if _hp_trail_ratio > cur_ratio:
			if _hp_trail_hold_timer > 0.0:
				_hp_trail_hold_timer = maxf(0.0, _hp_trail_hold_timer - delta)
			else:
				_hp_trail_ratio = move_toward(_hp_trail_ratio, cur_ratio, delta * HP_TRAIL_DECAY_SPEED)
				_refresh_overhead_hp_bar()

	if resonance_immunity_timer > 0.0:
		resonance_immunity_timer = maxf(0.0, resonance_immunity_timer - delta)
		_refresh_element_mark_visual(false)
	elif active_element_mark != &"" and state != State.DEAD and is_instance_valid(_mark_anchor):
		_mark_pulse_time += delta
		if not is_instance_valid(_mark_pop_tween) or not _mark_pop_tween.is_running():
			var pulse_s: float = 1.0 + 0.05 * sin(_mark_pulse_time * 7.5)
			_mark_anchor.scale = Vector3.ONE * pulse_s
	if armor_shatter_timer > 0.0:
		armor_shatter_timer = maxf(0.0, armor_shatter_timer - delta)
		if armor_shatter_timer <= 0.0 and is_instance_valid(_armor_shatter_vfx):
			_armor_shatter_vfx.queue_free()
			_armor_shatter_vfx = null
	if frost_slow_timer > 0.0:
		frost_slow_timer = maxf(0.0, frost_slow_timer - delta)
		if frost_slow_timer <= 0.0:
			if is_instance_valid(_ink_frost_slow_vfx):
				_ink_frost_slow_vfx.queue_free()
				_ink_frost_slow_vfx = null
			if hitstop_timer <= 0.0 and is_instance_valid(clips):
				clips.speed_scale = 1.0
	if burn_ink_timer > 0.0:
		if state == State.DEAD or finished_round:
			burn_ink_timer = 0.0
			burn_ink_tick_accum = 0.0
			if is_instance_valid(_burn_ink_vfx):
				_burn_ink_vfx.queue_free()
				_burn_ink_vfx = null
		else:
			burn_ink_timer = maxf(0.0, burn_ink_timer - delta)
			burn_ink_tick_accum += delta
			while burn_ink_tick_accum >= 0.5 and state != State.DEAD:
				burn_ink_tick_accum -= 0.5
				_apply_burn_dot_tick(burn_ink_dps * 0.5)
			if burn_ink_timer <= 0.0:
				burn_ink_tick_accum = 0.0
				if is_instance_valid(_burn_ink_vfx):
					_burn_ink_vfx.queue_free()
					_burn_ink_vfx = null
	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)
		flash_material.set_shader_parameter("strength", clampf(flash_timer / maxf(flash_duration, 0.01), 0.0, 1.0))
		if flash_timer <= 0.0:
			for mesh in meshes:
				mesh.material_overlay = null
	if _elec_stun_shake_timer > 0.0:
		_elec_stun_shake_timer = maxf(0.0, _elec_stun_shake_timer - delta)
		_elec_stun_shake_phase += delta * 295.0
		var elec_amp: float = 0.044 * clampf(_elec_stun_shake_timer / 0.16, 0.25, 1.0)
		rig.position = rig_base_pos + Vector3(
			sin(_elec_stun_shake_phase) * elec_amp,
			cos(_elec_stun_shake_phase * 1.43) * (elec_amp * 0.32),
			cos(_elec_stun_shake_phase * 1.21) * elec_amp
		)
	elif hit_shake_timer > 0.0:
		hit_shake_timer = maxf(0.0, hit_shake_timer - delta)
		hit_shake_phase += delta * 185.0
		var amp := 0.068 * clampf(hit_shake_timer / 0.14, 0.0, 1.0)
		rig.position = rig_base_pos + Vector3(sin(hit_shake_phase) * amp, 0.0, cos(hit_shake_phase * 1.27) * amp)
	else:
		rig.position = rig_base_pos
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(0.0, hitstop_timer - delta)
		clips.speed_scale = 0.0
		if hitstop_timer <= 0.0:
			clips.speed_scale = frost_slow_scale if frost_slow_timer > 0.0 else 1.0
		return
	elif frost_slow_timer > 0.0 and is_instance_valid(clips):
		clips.speed_scale = frost_slow_scale
	if state == State.DEAD:
		return
	velocity.x = knockback_velocity.x
	velocity.z = knockback_velocity.z
	knockback_velocity = knockback_velocity.move_toward(Vector3.ZERO, delta * 14.0)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
	cooldown = maxf(0.0, cooldown - delta)
	timer = maxf(0.0, timer - delta)
	if state == State.ATTACK:
		if strike_pending and timer <= ATTACK_END - WINDUP:
			strike_pending = false
			tell.hide()
			resolve_attack()
		if timer <= 0.0:
			state = State.IDLE
			play(IDLE)
	elif state == State.HURT and timer <= 0.0:
		state = State.IDLE
		play(IDLE)
	elif (state == State.IDLE or state == State.CHASE) and is_instance_valid(target) and not finished_round:
		track_target(delta)
	move_and_slide()

func target_offset() -> Vector3:
	var offset := target.global_position - global_position
	offset.y = 0
	return offset

func can_see_target() -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.9, target.global_position + Vector3.UP * 0.9, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func track_target(delta: float) -> void:
	var offset := target_offset()
	var distance := offset.length()
	var visible := distance <= (awareness + 4.0 if engaged else awareness) and can_see_target()
	engaged = visible
	if not visible:
		if state != State.IDLE:
			state = State.IDLE
			play(IDLE)
		return
	if distance > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(offset.x, offset.z), minf(delta * 15.0, 1.0))
	var in_front := offset.normalized().dot(global_basis.z) > 0.8
	if distance < 1.56 and in_front and cooldown <= 0.0:
		state = State.ATTACK
		timer = ATTACK_END
		cooldown = 1.55
		strike_pending = true
		tell.show()
		play(ATTACK, clips.get_animation(ATTACK).length / ATTACK_END)
	elif distance > 1.24:
		if state != State.CHASE:
			state = State.CHASE
			play(RUN)
		var eff_speed: float = speed * (frost_slow_scale if frost_slow_timer > 0.0 else 1.0)
		velocity = offset.normalized() * eff_speed + Vector3.UP * velocity.y
	elif state == State.CHASE:
		state = State.IDLE
		play(IDLE)

func resolve_attack() -> void:
	if not is_instance_valid(target) or finished_round:
		return
	var offset := target_offset()
	var threatened := offset.length() <= REACH and offset.normalized().dot(global_basis.z) >= 0.48
	threatened = threatened and can_see_target()
	if threatened:
		# 受击判定结算最前端拦截：在伤害真正结算的这一帧交由玩家 Hurtbox / Combat 判定弹反与无敌帧
		var hit_dir := offset.normalized() if offset.length_squared() > 0.0001 else global_basis.z
		var clash_pt := target.global_position + Vector3.UP * 1.12 - hit_dir * minf(0.82, offset.length() * 0.5)
		var combat := target.get_node_or_null("Combat")
		var was_deflect_window: bool = combat != null and combat.has_method("is_deflect_window_active") and bool(combat.is_deflect_window_active())
		if target.has_method("receive_incoming_hit"):
			if bool(target.receive_incoming_hit(self, clash_pt, hit_dir, 20.0, false)):
				if not was_deflect_window:
					attack_resolved.emit(false, true)
				return
		elif combat != null and combat.has_method("try_intercept_incoming_hit"):
			if bool(combat.try_intercept_incoming_hit(self, clash_pt, hit_dir, 20.0, false)):
				if not was_deflect_window:
					attack_resolved.emit(false, true)
				return
	var dodged: bool = target.dodging
	attack_resolved.emit(threatened and not dodged, dodged)

func on_deflected(_defender: Node3D, _clash_point: Vector3) -> void:
	if state == State.DEAD or finished_round:
		return
	tell.hide()
	strike_pending = false
	state = State.HURT
	timer = maxf(timer, 0.78)
	play(HURT)

func apply_launch(upward_speed: float) -> void:
	if state == State.DEAD or finished_round or upward_speed <= 0.0:
		return
	velocity.y = maxf(velocity.y, upward_speed)
	if is_on_floor():
		global_position.y += 0.06

func receive_hit(amount: float) -> void:
	if state == State.DEAD or finished_round:
		return
	var final_damage: float = amount * (armor_shatter_damage_mult if armor_shatter_timer > 0.0 else 1.0)
	health = maxf(0.0, health - final_damage)
	_hp_trail_hold_timer = HP_TRAIL_HOLD_SEC
	flash_duration = 0.12
	flash_timer = flash_duration
	flash_material.set_shader_parameter("flash_color", Color(1.0, 0.82, 0.56))
	flash_material.set_shader_parameter("strength", 1.0)
	for mesh in meshes:
		mesh.material_overlay = flash_material
	tell.hide()
	strike_pending = false
	if health == 0.0:
		state = State.DEAD
		collision_layer = 0
		velocity = Vector3.ZERO
		_elec_stun_shake_timer = 0.0
		if is_instance_valid(_recoil_tilt_tween):
			_recoil_tilt_tween.kill()
			_recoil_tilt_tween = null
		rig.rotation.x = _rig_base_rot_x
		active_element_mark = &""
		mark_source_cast_id = 0
		resonance_immunity_timer = 0.0
		_clear_resonance_status_effects()
		_refresh_element_mark_visual(false)
		play(DEATH)
		defeated.emit()
	else:
		state = State.HURT
		timer = 0.31
		play(HURT)
	_refresh_overhead_hp_bar()
	health_changed.emit()

func apply_stagger(duration: float) -> void:
	if state == State.HURT:
		timer = maxf(timer, duration)

func apply_hit_reaction(impulse_dir: Vector3, knockback: float, hitstop_sec: float, tint: Color) -> void:
	if state == State.DEAD or finished_round:
		return
	hitstop_timer = maxf(hitstop_timer, hitstop_sec)
	hit_shake_timer = maxf(hit_shake_timer, hitstop_sec + 0.09)
	var flat := Vector3(impulse_dir.x, 0.0, impulse_dir.z)
	if not flat.is_zero_approx() and knockback > 0.0:
		knockback_velocity = flat.normalized() * knockback
	flash_duration = maxf(hitstop_sec + 0.09, 0.14)
	flash_timer = maxf(flash_timer, flash_duration)
	flash_material.set_shader_parameter("flash_color", tint.lerp(Color.WHITE, 0.35))
	flash_material.set_shader_parameter("strength", 1.15)
	for mesh in meshes:
		mesh.material_overlay = flash_material

## 第 1 拍先导引雷锁定触身受击反馈（0.10s ~ 0.30s）：电麻定身 + 高频微抖 + 冷白瞬闪，无缝衔接 0.30s 主雷砸地引爆
func apply_lightning_stun_pulse(stun_duration: float = 0.28, hitstop_sec: float = 0.18,
		shake_duration: float = 0.24, flash_tint: Color = Color(0.76, 0.93, 1.0)) -> void:
	if state == State.DEAD or finished_round:
		return
	tell.hide()
	strike_pending = false
	state = State.HURT
	timer = maxf(timer, maxf(stun_duration, 0.26))
	hitstop_timer = maxf(hitstop_timer, maxf(hitstop_sec, 0.18))
	_elec_stun_shake_timer = maxf(_elec_stun_shake_timer, maxf(shake_duration, 0.22))
	flash_duration = maxf(0.20, hitstop_sec)
	flash_timer = maxf(flash_timer, flash_duration)
	flash_material.set_shader_parameter("flash_color", flash_tint.lerp(Color.WHITE, 0.58))
	flash_material.set_shader_parameter("strength", 1.32)
	for mesh: Node in meshes:
		if mesh is GeometryInstance3D:
			(mesh as GeometryInstance3D).material_overlay = flash_material

## 第 2 拍火爆引燃重受击反馈（0.26s）：大幅后仰硬直 + 清晰击退位移 + 明显血条延迟白段
func apply_heavy_blast_knockback(impulse_dir: Vector3, knockback: float, stagger_sec: float,
		hitstop_sec: float, tint: Color, tilt_deg: float = 22.0) -> void:
	if state == State.DEAD or finished_round:
		return
	_elec_stun_shake_timer = 0.0
	_hp_trail_hold_timer = maxf(_hp_trail_hold_timer, 0.34)
	tell.hide()
	strike_pending = false
	state = State.HURT
	timer = maxf(timer, stagger_sec)
	play(HURT, 0.80)
	apply_hit_reaction(impulse_dir, knockback, hitstop_sec, tint)
	if is_instance_valid(_recoil_tilt_tween):
		_recoil_tilt_tween.kill()
	var back_pitch: float = _rig_base_rot_x - deg_to_rad(clampf(tilt_deg, 10.0, 32.0))
	var tilt_tw: Tween = create_tween()
	_recoil_tilt_tween = tilt_tw
	tilt_tw.tween_property(rig, "rotation:x", back_pitch, 0.09).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tilt_tw.tween_interval(0.16)
	tilt_tw.tween_property(rig, "rotation:x", _rig_base_rot_x, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tilt_tw.tween_callback(func() -> void:
		_recoil_tilt_tween = null
	)

func end_round() -> void:
	finished_round = true
	if state == State.DEAD:
		return
	tell.hide()
	strike_pending = false
	state = State.IDLE
	play(IDLE)




