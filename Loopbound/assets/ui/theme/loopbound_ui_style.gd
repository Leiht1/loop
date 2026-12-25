class_name LoopboundUIStyle
extends RefCounted

## Loopbound 东方玄幻武侠成品 UI 统一底座
## - 全部核心视觉（八角冷钢槽、火/纯蓝白雷流光框、玄玉圆环、古铜六角弹反、手绘兵器/招式/晶石、锻造圆阵、雕花按钮、敌人血条框与石刻印章）
##   均由 res://assets/ui/textures/ 下的成品美术贴图驱动，杜绝生硬几何线条拼接。

const THEME_RES_PATH: String = "res://assets/ui/theme/loopbound_theme.tres"
const CHAMFER_SHADER_PATH: String = "res://assets/shaders/ui/ui_chamfer_slot.gdshader"
const ICON_CUTOUT_SHADER_PATH: String = "res://assets/shaders/ui/ui_icon_cutout.gdshader"
const TEX_DIR: String = "res://assets/ui/textures/"
const HUD_DIR: String = "res://assets/ui/hud/"
const SKILL_ICON_DIR: String = "res://assets/ui/icons/skills/"
const ENCHANT_DIR: String = "res://assets/ui/enchant/"
const FONTS_DIR: String = "res://assets/fonts/"

const SKILL_ICON_FILES: Dictionary = {
	&"straight_sword": [
		"icon_sword_01_swift_lunge.png",
		"icon_sword_02_swallow_return.png",
		"icon_sword_03_torrent_dance.png",
		"icon_sword_04_sky_piercer.png",
	],
	&"long_blade": [
		"icon_tang_01_iai_dash.png",
		"icon_tang_02_crescent_twin.png",
		"icon_tang_03_gale_waves.png",
		"icon_tang_04_colossal_iai.png",
	],
	&"zanbato": [
		"icon_zhanma_01_charge_cleave.png",
		"icon_zhanma_02_earth_slam.png",
		"icon_zhanma_03_whirl_cleave.png",
		"icon_zhanma_04_sky_breaker.png",
	],
}

# 标准色板（严格对齐 UI_STYLE_GUIDE.md；天雷属性严格自然蓝白，零紫色）
const COL_OBSIDIAN_PANEL: Color = Color(0.0706, 0.0824, 0.1059, 0.92)     # #12151B
const COL_SLOT_RECESSED: Color = Color(0.0392, 0.0471, 0.0627, 0.94)      # #0A0C10
const COL_ANTIQUE_GOLD: Color = Color(0.7686, 0.6078, 0.3569, 1.0)        # #C49B5B
const COL_READY_GOLD: Color = Color(0.9490, 0.8471, 0.6078, 1.0)          # #F2D89B
const COL_COLD_STEEL: Color = Color(0.5490, 0.6275, 0.6902, 1.0)          # #8CA0B0
const COL_IVORY_TEXT: Color = Color(0.9255, 0.9059, 0.8627, 1.0)          # #ECE7DC
const COL_MUTED_GRAY: Color = Color(0.4941, 0.5216, 0.5569, 1.0)          # #7E858E
const COL_FLAME_EDGE: Color = Color(1.0, 0.4314, 0.0784, 1.0)             # #FF6E14
const COL_FLAME_CORE: Color = Color(1.0, 0.8235, 0.4902, 1.0)             # #FFD27D
const COL_LIGHTNING_EDGE: Color = Color(0.3412, 0.7686, 1.0, 1.0)         # #57C4FF
const COL_LIGHTNING_CORE: Color = Color(0.9294, 0.9765, 1.0, 1.0)         # #EDF9FF
const COL_ICE_EDGE: Color = Color(0.5490, 0.9333, 0.9098, 1.0)               # #8CEEE8
const COL_ICE_CORE: Color = Color(0.9490, 1.0000, 1.0000, 1.0)               # #F2FFFF
const COL_INK_EDGE: Color = Color(0.7608, 0.7922, 0.8353, 1.0)               # #C2CAD5 墨银宣灰
const COL_INK_CORE: Color = Color(0.9569, 0.9686, 0.9843, 1.0)               # #F4F7FB 锐利宣纸白
const COL_CINNABAR_DARK: Color = Color(0.6000, 0.1333, 0.1333, 1.0)       # #992222
const COL_CINNABAR_BRIGHT: Color = Color(0.7882, 0.2314, 0.2314, 1.0)     # #C93B3B

const SHAPE_OCTAGON: int = 0
const SHAPE_CIRCLE: int = 1
const SHAPE_HEXAGON: int = 2

const ELEM_NONE: int = 0
const ELEM_FIRE: int = 1
const ELEM_LIGHTNING: int = 2
const ELEM_GOLD: int = 3
const ELEM_ICE: int = 4
const ELEM_INK: int = 5

const WEAPON_IDS: Array[StringName] = [&"straight_sword", &"long_blade", &"zanbato"]

const WEAPON_PLAIN_NAMES: Dictionary = {
	&"straight_sword": "长剑",
	&"long_blade": "唐横刀",
	&"zanbato": "斩马刀",
}

static var _cached_theme: Theme = null
static var _cached_shader: Shader = null
static var _cached_icon_cutout_shader: Shader = null
static var _cached_wuxia_font: Font = null
static var _font_lookup_done: bool = false
static var _tex_cache: Dictionary = {}


static func _try_load_font_file(file_path: String) -> Font:
	if file_path.is_empty():
		return null
	if file_path.begins_with("res://") and ResourceLoader.exists(file_path):
		var loaded: Resource = load(file_path)
		if loaded is Font:
			return loaded as Font
	var abs_path: String = ProjectSettings.globalize_path(file_path) if file_path.begins_with("res://") else file_path
	if not FileAccess.file_exists(abs_path):
		return null
	var ff: FontFile = FontFile.new()
	var err: Error = ff.load_dynamic_font(abs_path)
	if err == OK:
		ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		ff.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		return ff
	return null


static func _make_system_wuxia_font() -> SystemFont:
	var sf: SystemFont = SystemFont.new()
	sf.font_names = PackedStringArray([
		"Source Han Serif SC",
		"Noto Serif SC",
		"思源宋体",
		"LXGW WenKai",
		"霞鹜文楷",
		"STSong",
		"华文宋体",
		"KaiTi",
		"楷体",
		"FangSong",
		"仿宋",
		"Songti SC",
		"SimSun",
		"宋体",
	])
	sf.font_weight = 550
	sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	sf.allow_system_fallback = true
	return sf


static func get_wuxia_font() -> Font:
	if _font_lookup_done:
		return _cached_wuxia_font
	_font_lookup_done = true

	var sys_fallback: SystemFont = _make_system_wuxia_font()

	# 1. 优先扫描 res://assets/fonts/ 内的项目内置字体（思源宋体 / 霞鹜文楷等 .ttf/.otf）
	var local_dir: DirAccess = DirAccess.open(FONTS_DIR)
	if local_dir != null:
		var preferred_files: Array[String] = []
		var other_files: Array[String] = []
		local_dir.list_dir_begin()
		var fname: String = local_dir.get_next()
		while not fname.is_empty():
			if not local_dir.current_is_dir():
				var low: String = fname.to_lower()
				if low.ends_with(".ttf") or low.ends_with(".otf") or low.ends_with(".ttc"):
					if low.contains("serif") or low.contains("song") or low.contains("wenkai") or low.contains("lxgw") or low.contains("kai") or low.contains("fang"):
						preferred_files.append(fname)
					else:
						other_files.append(fname)
			fname = local_dir.get_next()
		local_dir.list_dir_end()
		preferred_files.sort()
		other_files.sort()
		var all_local: Array[String] = []
		all_local.append_array(preferred_files)
		all_local.append_array(other_files)
		for candidate: String in all_local:
			var f: Font = _try_load_font_file(FONTS_DIR + candidate)
			if f != null:
				if f is FontFile:
					(f as FontFile).fallbacks = [sys_fallback]
				_cached_wuxia_font = f
				return _cached_wuxia_font

	# 2. 回退加载 Windows 系统自带中式衬线/楷书字体（思源宋体 / 华文宋体 / 楷体 / 仿宋）
	var win_font_paths: Array[String] = [
		"C:/Windows/Fonts/NotoSerifSC-VF.ttf",
		"C:/Windows/Fonts/STSONG.TTF",
		"C:/Windows/Fonts/simkai.ttf",
		"C:/Windows/Fonts/simfang.ttf",
	]
	for wp: String in win_font_paths:
		var wf: Font = _try_load_font_file(wp)
		if wf != null:
			if wf is FontFile:
				(wf as FontFile).fallbacks = [sys_fallback]
			_cached_wuxia_font = wf
			return _cached_wuxia_font

	# 3. 通用系统字体名回退
	_cached_wuxia_font = sys_fallback
	return _cached_wuxia_font


static func get_theme() -> Theme:
	if _cached_theme == null:
		var loaded: Resource = load(THEME_RES_PATH)
		if loaded is Theme:
			_cached_theme = (loaded as Theme).duplicate() as Theme
		else:
			_cached_theme = Theme.new()
		var wf: Font = get_wuxia_font()
		if wf != null:
			_cached_theme.default_font = wf
	return _cached_theme


static func get_chamfer_shader() -> Shader:
	if _cached_shader == null:
		var loaded: Resource = load(CHAMFER_SHADER_PATH)
		if loaded is Shader:
			_cached_shader = loaded as Shader
	return _cached_shader


static func get_icon_cutout_shader() -> Shader:
	if _cached_icon_cutout_shader == null:
		var loaded: Resource = load(ICON_CUTOUT_SHADER_PATH)
		if loaded is Shader:
			_cached_icon_cutout_shader = loaded as Shader
	return _cached_icon_cutout_shader


static func create_icon_cutout_material(
	shape_mode: int = SHAPE_OCTAGON,
	luma_to_alpha: bool = false,
	chamfer_ratio: float = 0.24,
	radius_scale: float = 0.96,
	edge_softness: float = 0.022,
	aspect_ratio: float = 1.0
) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	var sh: Shader = get_icon_cutout_shader()
	if sh != null:
		mat.shader = sh
	mat.set_shader_parameter("shape_mode", shape_mode)
	mat.set_shader_parameter("chamfer_ratio", chamfer_ratio)
	mat.set_shader_parameter("radius_scale", radius_scale)
	mat.set_shader_parameter("edge_softness", edge_softness)
	mat.set_shader_parameter("aspect_ratio", aspect_ratio)
	mat.set_shader_parameter("luma_to_alpha", luma_to_alpha)
	mat.set_shader_parameter("luma_threshold", 0.08)
	mat.set_shader_parameter("luma_feather", 0.14)
	mat.set_shader_parameter("alpha_boost", 1.15)
	return mat


static func get_texture_by_res_path(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		var loaded: Resource = load(res_path)
		if loaded is Texture2D:
			tex = loaded as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img: Image = Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_tex_cache[res_path] = tex
	return tex


static func get_ui_texture(filename: String) -> Texture2D:
	return get_texture_by_res_path(TEX_DIR + filename)


static func get_hp_bar_bg_texture() -> Texture2D:
	return get_texture_by_res_path(HUD_DIR + "hp_bar_bg.png")


static func get_hp_bar_fill_texture() -> Texture2D:
	return get_texture_by_res_path(HUD_DIR + "hp_bar_fill.png")


static func normalize_weapon_id(raw_value: Variant) -> StringName:
	var txt: String = String(raw_value).strip_edges().to_lower()
	if txt.contains("zanbato") or txt.contains("斩马"):
		return &"zanbato"
	if txt.contains("long_blade") or txt.contains("tang") or txt.contains("长刀") or txt.contains("横刀"):
		return &"long_blade"
	if txt.contains("straight") or txt.contains("sword") or txt.contains("直剑") or txt.contains("长剑") or txt.contains("青冥"):
		return &"straight_sword"
	return &"straight_sword"


static func get_plain_weapon_name(raw_value: Variant) -> String:
	var wid: StringName = normalize_weapon_id(raw_value)
	return String(WEAPON_PLAIN_NAMES.get(wid, "长剑"))


static func element_name_to_shader_id(element_type: StringName) -> int:
	if element_type == &"fire":
		return ELEM_FIRE
	if element_type == &"lightning" or element_type == &"thunder":
		return ELEM_LIGHTNING
	if element_type == &"ice":
		return ELEM_ICE
	if element_type == &"ink":
		return ELEM_INK
	return ELEM_NONE


static func get_element_edge_color(element_type: StringName) -> Color:
	if element_type == &"fire":
		return COL_FLAME_EDGE
	if element_type == &"lightning" or element_type == &"thunder":
		return COL_LIGHTNING_EDGE
	if element_type == &"ice":
		return COL_ICE_EDGE
	if element_type == &"ink":
		return COL_INK_EDGE
	return COL_COLD_STEEL


static func get_element_core_color(element_type: StringName) -> Color:
	if element_type == &"fire":
		return COL_FLAME_CORE
	if element_type == &"lightning" or element_type == &"thunder":
		return COL_LIGHTNING_CORE
	if element_type == &"ice":
		return COL_ICE_CORE
	if element_type == &"ink":
		return COL_INK_CORE
	return COL_IVORY_TEXT


# ==============================================================================
# 成品美术贴图快捷访问接口
# ==============================================================================

static func get_slot_base_texture() -> Texture2D:
	return get_ui_texture("slot_octagon_steel.png")


static func get_slot_element_fx_texture(element_type: StringName) -> Texture2D:
	if element_type == &"fire":
		return get_ui_texture("slot_octagon_fire_fx.png")
	if element_type == &"lightning" or element_type == &"thunder":
		return get_ui_texture("slot_octagon_lightning_fx.png")
	if element_type == &"ice":
		return get_ui_texture("slot_octagon_ice_fx.png")
	if element_type == &"ink":
		return get_ui_texture("slot_octagon_ink_fx.png")
	return null


static func get_slot_ready_flash_texture() -> Texture2D:
	return get_ui_texture("slot_octagon_ready_flash.png")


static func get_dodge_ring_texture() -> Texture2D:
	return get_ui_texture("dodge_ring_xuanyu.png")


static func get_dodge_icon_texture() -> Texture2D:
	return get_ui_texture("dodge_icon_dash.png")


static func get_dodge_mouse_texture() -> Texture2D:
	return get_ui_texture("dodge_icon_mouse.png")


static func get_deflect_badge_texture() -> Texture2D:
	return get_ui_texture("deflect_hex_badge.png")


static func get_skill_icon_texture(slot_index: int, weapon_id: StringName = &"straight_sword") -> Texture2D:
	var idx: int = clampi(slot_index, 1, 4) - 1
	var wid: StringName = normalize_weapon_id(weapon_id)
	var files: Array = SKILL_ICON_FILES.get(wid, SKILL_ICON_FILES[&"straight_sword"]) as Array
	if idx >= 0 and idx < files.size():
		return get_texture_by_res_path(SKILL_ICON_DIR + String(files[idx]))
	return null


static func _normalize_enchant_elem_key(element_type: StringName) -> String:
	if element_type == &"lightning" or element_type == &"thunder":
		return "lightning"
	if element_type == &"fire":
		return "fire"
	if element_type == &"ice":
		return "ice"
	if element_type == &"ink":
		return "ink"
	return "none"


static func get_enchant_stone_texture(element_type: StringName) -> Texture2D:
	var key: String = _normalize_enchant_elem_key(element_type)
	if key == "none":
		return null
	return get_texture_by_res_path(ENCHANT_DIR + "stones/stone_%s.png" % key)


static func get_enchant_badge_texture(element_type: StringName) -> Texture2D:
	var key: String = _normalize_enchant_elem_key(element_type)
	if key == "none":
		return null
	return get_texture_by_res_path(ENCHANT_DIR + "badges/badge_%s.png" % key)


static func get_enchant_stone_card_texture(element_type: StringName) -> Texture2D:
	var key: String = _normalize_enchant_elem_key(element_type)
	if key == "none":
		return null
	return get_texture_by_res_path(ENCHANT_DIR + "cards/card_stone_%s.png" % key)


static func get_enchant_skill_card_base_texture() -> Texture2D:
	return get_texture_by_res_path(ENCHANT_DIR + "cards/card_skill_base.png")


static func get_enchant_skill_frame_texture(element_type: StringName) -> Texture2D:
	var key: String = _normalize_enchant_elem_key(element_type)
	if key == "none":
		return get_enchant_skill_card_base_texture()
	return get_texture_by_res_path(ENCHANT_DIR + "cards/frame_skill_%s.png" % key)


static func get_enchant_banner_scroll_texture() -> Texture2D:
	return get_texture_by_res_path(ENCHANT_DIR + "overlay/banner_scroll.png")


static func get_enchant_ink_vignette_texture() -> Texture2D:
	return get_texture_by_res_path(ENCHANT_DIR + "overlay/bg_ink_vignette.png")


static func get_weapon_silhouette_texture(weapon_id: StringName) -> Texture2D:
	var wid: StringName = normalize_weapon_id(weapon_id)
	if wid == &"long_blade":
		return get_ui_texture("weapon_long_blade.png")
	if wid == &"zanbato":
		return get_ui_texture("weapon_zanbato.png")
	return get_ui_texture("weapon_straight_sword.png")


static func get_crystal_icon_texture(element_type: StringName) -> Texture2D:
	if element_type == &"lightning" or element_type == &"thunder":
		return get_ui_texture("crystal_lightning.png")
	if element_type == &"ice":
		return get_ui_texture("crystal_ice.png")
	if element_type == &"ink":
		return get_ui_texture("crystal_ink.png")
	return get_ui_texture("crystal_fire.png")


static func get_hud_bar_frame_texture() -> Texture2D:
	return get_ui_texture("hud_skill_bar_frame.png")


static func get_hud_weapon_plate_texture() -> Texture2D:
	return get_ui_texture("hud_weapon_plate.png")


static func get_forge_window_frame_texture() -> Texture2D:
	return get_ui_texture("forge_window_frame.png")


static func get_forge_big_slot_frame_texture() -> Texture2D:
	return get_ui_texture("forge_big_slot_frame.png")


static func get_forge_stone_card_texture(selected: bool) -> Texture2D:
	return get_ui_texture("forge_stone_card_selected.png" if selected else "forge_stone_card_normal.png")


static func get_forge_skill_card_texture(selected: bool) -> Texture2D:
	return get_ui_texture("forge_skill_card_selected.png" if selected else "forge_skill_card_normal.png")


static func get_forge_rune_circle_texture() -> Texture2D:
	return get_ui_texture("forge_rune_wheel.png")


static func get_conduit_beam_texture(element_type: StringName) -> Texture2D:
	if element_type == &"lightning" or element_type == &"thunder":
		return get_ui_texture("conduit_beam_lightning.png")
	if element_type == &"ice":
		return get_ui_texture("conduit_beam_ice.png")
	if element_type == &"ink":
		return get_ui_texture("conduit_beam_ink.png")
	return get_ui_texture("conduit_beam_fire.png")


static func get_radial_mask_texture(shape_mode: int, tex_size: int = 96) -> ImageTexture:
	var key: String = "radial_mask_%d_%d" % [shape_mode, tex_size]
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img: Image = Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	var half: float = float(tex_size) * 0.5
	var pad: float = float(tex_size) * 0.11
	var ext: float = half - pad
	var chamf: float = ext * 0.42
	for y: int in range(tex_size):
		for x: int in range(tex_size):
			var px: float = float(x) + 0.5 - half
			var py: float = float(y) + 0.5 - half
			var d: float = 0.0
			if shape_mode == SHAPE_CIRCLE:
				d = sqrt(px * px + py * py) - ext
			else:
				var qx: float = absf(px) - ext
				var qy: float = absf(py) - ext
				var box_d: float = maxf(qx, qy)
				var diag_d: float = (absf(px) + absf(py) - (ext * 2.0 - chamf)) * 0.70710678
				d = maxf(box_d, diag_d)
			var alpha: float = clampf(0.5 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


# ==============================================================================
# 统一文字、切角卡片材质与成品贴图三态按钮
# ==============================================================================

static func create_chamfer_material(
	rect_size: Vector2,
	shape_mode: int = SHAPE_OCTAGON,
	chamfer_px: float = 8.0,
	border_px: float = 1.6,
	outer_pad_px: float = 3.0
) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	var sh: Shader = get_chamfer_shader()
	if sh != null:
		mat.shader = sh
	mat.set_shader_parameter("shape_mode", shape_mode)
	mat.set_shader_parameter("rect_size", rect_size)
	mat.set_shader_parameter("outer_pad_px", outer_pad_px)
	mat.set_shader_parameter("chamfer_px", chamfer_px)
	mat.set_shader_parameter("border_px", border_px)
	mat.set_shader_parameter("inner_inset_px", 4.2)
	mat.set_shader_parameter("inner_line_px", 1.0)
	mat.set_shader_parameter("bg_color", COL_OBSIDIAN_PANEL)
	mat.set_shader_parameter("inner_tint_color", COL_SLOT_RECESSED)
	mat.set_shader_parameter("border_color", COL_ANTIQUE_GOLD)
	mat.set_shader_parameter("inner_border_color", Color(COL_ANTIQUE_GOLD.r, COL_ANTIQUE_GOLD.g, COL_ANTIQUE_GOLD.b, 0.42))
	mat.set_shader_parameter("element_type", ELEM_NONE)
	mat.set_shader_parameter("glow_strength", 0.0)
	mat.set_shader_parameter("flash_amount", 0.0)
	mat.set_shader_parameter("hover_amount", 0.0)
	mat.set_shader_parameter("disabled_amount", 0.0)
	return mat


static func get_feathered_ink_shadow_texture(tex_w: int = 256, tex_h: int = 96, peak_alpha: float = 0.50) -> ImageTexture:
	var key: String = "feathered_ink_shadow_%d_%d_%.2f" % [tex_w, tex_h, peak_alpha]
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img: Image = Image.create(tex_w, tex_h, false, Image.FORMAT_RGBA8)
	var inv_w: float = 1.0 / maxf(float(tex_w - 1), 1.0)
	var inv_h: float = 1.0 / maxf(float(tex_h - 1), 1.0)
	for y: int in range(tex_h):
		var ny: float = (float(y) * inv_h - 0.54) * 2.0
		var ry: float = absf(ny)
		for x: int in range(tex_w):
			var nx: float = (float(x) * inv_w - 0.5) * 2.0
			# 椭圆形平滑羽化，四边外缘强制归零，绝不产生可见矩形直边
			var radial: float = sqrt(nx * nx * 0.92 + ry * ry * 1.08)
			var falloff: float = clampf(1.0 - smoothstep(0.18, 0.98, radial), 0.0, 1.0)
			var edge_guard_x: float = clampf(1.0 - smoothstep(0.76, 0.99, absf(nx)), 0.0, 1.0)
			var edge_guard_y: float = clampf(1.0 - smoothstep(0.72, 0.99, absf(ny)), 0.0, 1.0)
			var alpha: float = peak_alpha * falloff * falloff * edge_guard_x * edge_guard_y
			img.set_pixel(x, y, Color(0.032, 0.038, 0.050, alpha))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


static func get_horizontal_ink_wash_texture(tex_w: int = 256, tex_h: int = 64, peak_alpha: float = 0.72) -> ImageTexture:
	var key: String = "horiz_ink_wash_%d_%d_%.2f" % [tex_w, tex_h, peak_alpha]
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img: Image = Image.create(tex_w, tex_h, false, Image.FORMAT_RGBA8)
	var inv_w: float = 1.0 / maxf(float(tex_w - 1), 1.0)
	var inv_h: float = 1.0 / maxf(float(tex_h - 1), 1.0)
	for y: int in range(tex_h):
		var v: float = float(y) * inv_h
		var top_fade: float = smoothstep(0.0, 0.16, v)
		var bot_fade: float = 1.0 - smoothstep(0.84, 1.0, v)
		var v_mask: float = top_fade * bot_fade
		var brush_var: float = 0.92 + 0.08 * sin(v * PI * 3.0 + 0.6)
		for x: int in range(tex_w):
			var u: float = float(x) * inv_w
			var left_soft: float = smoothstep(0.0, 0.03, u)
			var right_fade: float = 1.0 - smoothstep(0.18, 0.98, u)
			right_fade = pow(right_fade, 1.25)
			var alpha: float = clampf(peak_alpha * left_soft * right_fade * v_mask * brush_var, 0.0, 0.92)
			img.set_pixel(x, y, Color(0.042, 0.049, 0.064, alpha))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


static func get_vertical_bronze_line_texture(tex_h: int = 64) -> ImageTexture:
	var key: String = "vert_bronze_line_%d" % tex_h
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img: Image = Image.create(2, tex_h, false, Image.FORMAT_RGBA8)
	var inv_h: float = 1.0 / maxf(float(tex_h - 1), 1.0)
	for y: int in range(tex_h):
		var v: float = float(y) * inv_h
		var tip_fade: float = smoothstep(0.0, 0.14, v) * (1.0 - smoothstep(0.86, 1.0, v))
		var alpha: float = 0.82 * tip_fade
		img.set_pixel(0, y, Color(COL_ANTIQUE_GOLD.r, COL_ANTIQUE_GOLD.g, COL_ANTIQUE_GOLD.b, alpha))
		img.set_pixel(1, y, Color(COL_READY_GOLD.r, COL_READY_GOLD.g, COL_READY_GOLD.b, alpha * 0.55))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


static func get_horizontal_bronze_rail_texture(tex_w: int = 160, tex_h: int = 18) -> ImageTexture:
	var key: String = "horiz_bronze_rail_%d_%d" % [tex_w, tex_h]
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img: Image = Image.create(tex_w, tex_h, false, Image.FORMAT_RGBA8)
	var inv_w: float = 1.0 / maxf(float(tex_w - 1), 1.0)
	var top_rail_y: float = 2.5
	var bot_rail_y: float = float(tex_h) - 3.5
	var mid_y: float = float(tex_h - 1) * 0.5
	for y: int in range(tex_h):
		var fy: float = float(y)
		var d_top: float = absf(fy - top_rail_y)
		var d_bot: float = absf(fy - bot_rail_y)
		var rail_strength: float = maxf(clampf(1.0 - d_top * 0.85, 0.0, 1.0), clampf(1.0 - d_bot * 0.85, 0.0, 1.0))
		var center_hair: float = clampf(1.0 - absf(fy - mid_y) * 1.1, 0.0, 1.0) * 0.16
		for x: int in range(tex_w):
			var u: float = float(x) * inv_w
			var end_fade: float = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.88, 1.0, u))
			# 仅保留细古铜双轨与极微弱中轴虚线，中间完全透明镂空透出背后圆阵
			var dash: float = 1.0 if (int(x / 5) % 2 == 0) else 0.0
			var alpha: float = clampf((rail_strength * 0.78 + center_hair * dash) * end_fade, 0.0, 1.0)
			var col: Color = COL_ANTIQUE_GOLD.lerp(COL_READY_GOLD, rail_strength * 0.25)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, alpha))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


static func make_keycap_badge(text: String, min_width: float = 24.0) -> PanelContainer:
	var badge: PanelContainer = PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2(min_width, 20.0)
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(COL_OBSIDIAN_PANEL.r, COL_OBSIDIAN_PANEL.g, COL_OBSIDIAN_PANEL.b, 0.92)
	st.border_color = Color(COL_ANTIQUE_GOLD.r, COL_ANTIQUE_GOLD.g, COL_ANTIQUE_GOLD.b, 0.88)
	st.set_border_width_all(1)
	st.set_corner_radius_all(2)
	st.content_margin_left = 6.0
	st.content_margin_right = 6.0
	st.content_margin_top = 1.0
	st.content_margin_bottom = 1.0
	badge.add_theme_stylebox_override("panel", st)

	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var wf: Font = get_wuxia_font()
	if wf != null:
		lbl.add_theme_font_override("font", wf)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", COL_IVORY_TEXT)
	lbl.add_theme_color_override("font_outline_color", Color(0.025, 0.030, 0.040, 0.92))
	lbl.add_theme_constant_override("outline_size", 1)
	lbl.add_theme_color_override("font_shadow_color", Color(0.015, 0.020, 0.030, 0.82))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	badge.add_child(lbl)
	return badge


static func create_soft_card_material(
	rect_size: Vector2,
	is_selected: bool = false,
	element_type: int = ELEM_NONE,
	chamfer_px: float = 10.0
) -> ShaderMaterial:
	var mat: ShaderMaterial = create_chamfer_material(rect_size, SHAPE_OCTAGON, chamfer_px, 1.35, 3.0)
	mat.set_shader_parameter("bg_color", Color(0.068, 0.078, 0.102, 0.68 if not is_selected else 0.80))
	mat.set_shader_parameter("inner_tint_color", Color(0.038, 0.046, 0.062, 0.76 if not is_selected else 0.86))
	var b_col: Color = COL_READY_GOLD if is_selected else Color(COL_ANTIQUE_GOLD.r, COL_ANTIQUE_GOLD.g, COL_ANTIQUE_GOLD.b, 0.62)
	mat.set_shader_parameter("border_color", b_col)
	mat.set_shader_parameter("inner_border_color", Color(COL_ANTIQUE_GOLD.r, COL_ANTIQUE_GOLD.g, COL_ANTIQUE_GOLD.b, 0.44 if is_selected else 0.22))
	mat.set_shader_parameter("element_type", element_type if element_type != ELEM_NONE else (ELEM_GOLD if is_selected else ELEM_NONE))
	mat.set_shader_parameter("glow_strength", 0.72 if is_selected else 0.12)
	return mat


static func make_label(text: String, font_size: int, color: Color = COL_IVORY_TEXT, outline_size: int = 2) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wf: Font = get_wuxia_font()
	if wf != null:
		lbl.add_theme_font_override("font", wf)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.030, 0.036, 0.048, 0.94))
	lbl.add_theme_constant_override("outline_size", outline_size)
	lbl.add_theme_color_override("font_shadow_color", Color(0.012, 0.016, 0.024, 0.86))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	return lbl


static func make_flat_button_style(
	bg_col: Color,
	border_col: Color,
	border_w: int = 1,
	shadow_col: Color = Color(0.0, 0.0, 0.0, 0.0),
	shadow_sz: int = 0
) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = bg_col
	st.border_color = border_col
	st.set_border_width_all(border_w)
	st.set_corner_radius_all(3)
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 7
	st.content_margin_bottom = 7
	if shadow_sz > 0:
		st.shadow_color = shadow_col
		st.shadow_size = shadow_sz
	return st


static func _make_tex_button_style(tex: Texture2D) -> StyleBoxTexture:
	var st: StyleBoxTexture = StyleBoxTexture.new()
	st.texture = tex
	# 三态 320x84 主按钮贴图已像素级对齐居中，整体等比贴合可保持左右切角雕花与柔光晕零畸变
	st.texture_margin_left = 0.0
	st.texture_margin_right = 0.0
	st.texture_margin_top = 0.0
	st.texture_margin_bottom = 0.0
	st.content_margin_left = 18.0
	st.content_margin_right = 18.0
	# 补偿中文字体底部 descent 留白，使书法字视觉重心严格落在按钮几何正中央
	st.content_margin_top = 4.0
	st.content_margin_bottom = 2.0
	return st


static func apply_three_state_button(btn: Button, is_primary: bool = false) -> void:
	if btn == null:
		return
	if is_primary:
		var t_norm: Texture2D = get_ui_texture("btn_primary_normal.png")
		var t_hov: Texture2D = get_ui_texture("btn_primary_hover.png")
		var t_dis: Texture2D = get_ui_texture("btn_primary_disabled.png")
		if t_norm != null and t_hov != null and t_dis != null:
			btn.add_theme_stylebox_override("normal", _make_tex_button_style(t_norm))
			btn.add_theme_stylebox_override("hover", _make_tex_button_style(t_hov))
			btn.add_theme_stylebox_override("pressed", _make_tex_button_style(t_hov))
			btn.add_theme_stylebox_override("disabled", _make_tex_button_style(t_dis))
			btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			btn.add_theme_color_override("font_color", COL_READY_GOLD)
			btn.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.85, 1.0))
			btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.99, 0.92, 1.0))
			btn.add_theme_color_override("font_disabled_color", Color(COL_MUTED_GRAY.r, COL_MUTED_GRAY.g, COL_MUTED_GRAY.b, 0.82))
			btn.add_theme_color_override("font_outline_color", Color(0.03, 0.035, 0.045, 0.96))
			btn.add_theme_constant_override("outline_size", 3)
			return

	var s_norm: Texture2D = get_ui_texture("btn_secondary_normal.png")
	var s_hov: Texture2D = get_ui_texture("btn_secondary_hover.png")
	var s_dis: Texture2D = get_ui_texture("btn_secondary_disabled.png")
	if s_norm != null and s_hov != null and s_dis != null:
		var sn: StyleBoxTexture = StyleBoxTexture.new()
		sn.texture = s_norm
		sn.texture_margin_left = 18.0; sn.texture_margin_right = 18.0; sn.texture_margin_top = 8.0; sn.texture_margin_bottom = 8.0
		sn.content_margin_left = 14.0; sn.content_margin_right = 14.0; sn.content_margin_top = 6.0; sn.content_margin_bottom = 6.0
		var sh: StyleBoxTexture = sn.duplicate() as StyleBoxTexture
		sh.texture = s_hov
		var sd: StyleBoxTexture = sn.duplicate() as StyleBoxTexture
		sd.texture = s_dis
		btn.add_theme_stylebox_override("normal", sn)
		btn.add_theme_stylebox_override("hover", sh)
		btn.add_theme_stylebox_override("pressed", sh)
		btn.add_theme_stylebox_override("disabled", sd)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.add_theme_color_override("font_color", COL_IVORY_TEXT)
		btn.add_theme_color_override("font_hover_color", COL_READY_GOLD)
		btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.98, 0.90, 1.0))
		btn.add_theme_color_override("font_disabled_color", Color(COL_MUTED_GRAY.r, COL_MUTED_GRAY.g, COL_MUTED_GRAY.b, 0.78))
		btn.add_theme_color_override("font_outline_color", Color(0.03, 0.035, 0.045, 0.95))
		btn.add_theme_constant_override("outline_size", 2)
		return

	var normal_bg: Color = Color(0.082, 0.094, 0.120, 0.92)
	var normal_border: Color = Color(COL_ANTIQUE_GOLD.r, COL_ANTIQUE_GOLD.g, COL_ANTIQUE_GOLD.b, 0.72)
	var hover_bg: Color = Color(0.155, 0.136, 0.102, 0.96)
	var press_bg: Color = Color(0.195, 0.165, 0.115, 0.98)
	var dis_bg: Color = Color(0.055, 0.064, 0.080, 0.76)
	var dis_border: Color = Color(COL_MUTED_GRAY.r, COL_MUTED_GRAY.g, COL_MUTED_GRAY.b, 0.48)

	btn.add_theme_stylebox_override("normal", make_flat_button_style(normal_bg, normal_border, 1))
	btn.add_theme_stylebox_override("hover", make_flat_button_style(hover_bg, COL_READY_GOLD, 2, Color(COL_READY_GOLD.r, COL_READY_GOLD.g, COL_READY_GOLD.b, 0.36), 8))
	btn.add_theme_stylebox_override("pressed", make_flat_button_style(press_bg, COL_READY_GOLD, 2, Color(COL_READY_GOLD.r, COL_READY_GOLD.g, COL_READY_GOLD.b, 0.22), 4))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("disabled", make_flat_button_style(dis_bg, dis_border, 1))

	btn.add_theme_color_override("font_color", COL_IVORY_TEXT)
	btn.add_theme_color_override("font_hover_color", COL_READY_GOLD)
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.98, 0.90, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(COL_MUTED_GRAY.r, COL_MUTED_GRAY.g, COL_MUTED_GRAY.b, 0.80))
	btn.add_theme_color_override("font_outline_color", Color(0.035, 0.042, 0.055, 0.94))
	btn.add_theme_constant_override("outline_size", 2)
