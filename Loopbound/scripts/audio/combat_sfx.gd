extends Node
class_name CombatSFX

# 《回环》模块化战斗音效管理器：
# - 25 个标准化 44100Hz 16-bit WAV（weapons / combat / elements / resonances），开头静音 < 5ms；
# - 路由至 Master -> SFX / Resonance（均挂载温和 AudioEffectLimiter 防削波）；
# - 高频挥砍与命中原生使用 AudioStreamRandomizer（random_pitch=1.07, random_volume_offset_db=1.2）防机关枪重复；
# - 属性技能与附魔命中原生使用 AudioStreamSynchronized 同步叠放「兵器骨架 + 四属性皮肤」；
# - 内置 48ms 同类最小冷却、并发上限（<=3）与 ShadowCloneActor 分身自动衰减（-7.0dB）。

const POOL_SIZE := 20
const POOL_NODE_NAME := "_CombatSFXPool"
const BUS_SFX := &"SFX"
const BUS_RESONANCE := &"Resonance"

const MIN_COOLDOWN_MSEC := 48
const MAX_CONCURRENT_PER_KEY := 3
const CLONE_ATTENUATION_DB := -7.0

const STREAM_PATHS := {
	# 兵器物理骨架 (weapons/)
	&"sfx_swing_sword_light": "res://assets/audio/sfx/weapons/sfx_swing_sword_light.wav",
	&"sfx_swing_blade_med": "res://assets/audio/sfx/weapons/sfx_swing_blade_med.wav",
	&"sfx_swing_zanbato_heavy": "res://assets/audio/sfx/weapons/sfx_swing_zanbato_heavy.wav",
	&"sfx_pierce_thrust": "res://assets/audio/sfx/weapons/sfx_pierce_thrust.wav",
	&"sfx_heavy_slam_impact": "res://assets/audio/sfx/weapons/sfx_heavy_slam_impact.wav",

	# 核心动作反馈 (combat/)
	&"sfx_hit_light": "res://assets/audio/sfx/combat/sfx_hit_light.wav",
	&"sfx_hit_heavy": "res://assets/audio/sfx/combat/sfx_hit_heavy.wav",
	&"sfx_deflect_gold": "res://assets/audio/sfx/combat/sfx_deflect_gold.wav",
	&"sfx_dodge_clone": "res://assets/audio/sfx/combat/sfx_dodge_clone.wav",
	&"sfx_enchant_open": "res://assets/audio/sfx/combat/sfx_enchant_open.wav",
	&"sfx_enchant_hover": "res://assets/audio/sfx/combat/sfx_enchant_hover.wav",
	&"sfx_enchant_select": "res://assets/audio/sfx/combat/sfx_enchant_select.wav",
	&"sfx_enchant_apply": "res://assets/audio/sfx/combat/sfx_enchant_apply.wav",

	# 四属性叠加皮肤 (elements/)
	&"sfx_elem_fire_cast": "res://assets/audio/sfx/elements/sfx_elem_fire_cast.wav",
	&"sfx_elem_fire_hit": "res://assets/audio/sfx/elements/sfx_elem_fire_hit.wav",
	&"sfx_elem_lightning_cast": "res://assets/audio/sfx/elements/sfx_elem_lightning_cast.wav",
	&"sfx_elem_lightning_hit": "res://assets/audio/sfx/elements/sfx_elem_lightning_hit.wav",
	&"sfx_elem_ice_cast": "res://assets/audio/sfx/elements/sfx_elem_ice_cast.wav",
	&"sfx_elem_ice_hit": "res://assets/audio/sfx/elements/sfx_elem_ice_hit.wav",
	&"sfx_elem_ink_cast": "res://assets/audio/sfx/elements/sfx_elem_ink_cast.wav",
	&"sfx_elem_ink_hit": "res://assets/audio/sfx/elements/sfx_elem_ink_hit.wav",

	# 6 组元素共鸣专属大爆发 (resonances/)
	&"sfx_res_fire_lightning": "res://assets/audio/sfx/resonances/sfx_res_fire_lightning.wav",
	&"sfx_res_ice_fire": "res://assets/audio/sfx/resonances/sfx_res_ice_fire.wav",
	&"sfx_res_ice_lightning": "res://assets/audio/sfx/resonances/sfx_res_ice_lightning.wav",
	&"sfx_res_ice_ink_freeze": "res://assets/audio/sfx/resonances/sfx_res_ice_ink_freeze.wav",
	&"sfx_res_ice_ink_shatter": "res://assets/audio/sfx/resonances/sfx_res_ice_ink_shatter.wav",
	&"sfx_res_fire_ink": "res://assets/audio/sfx/resonances/sfx_res_fire_ink.wav",
	&"sfx_res_lightning_ink": "res://assets/audio/sfx/resonances/sfx_res_lightning_ink.wav",

	# 兼容旧 OGG 键位（旧大招/收刀音回退）
	&"attack_light_swing": "res://assets/audio/sfx/weapons/sfx_swing_sword_light.wav",
	&"attack_heavy_swing": "res://assets/audio/sfx/weapons/sfx_swing_blade_med.wav",
	&"attack_hit_light": "res://assets/audio/sfx/combat/sfx_hit_light.wav",
	&"attack_hit_heavy": "res://assets/audio/sfx/combat/sfx_hit_heavy.wav",
	&"dodge_qinggong": "res://assets/audio/sfx/dodge_qinggong.ogg",
	&"skill_dash_slash": "res://assets/audio/sfx/weapons/sfx_swing_blade_med.wav",
	&"skill_spin_slash": "res://assets/audio/sfx/weapons/sfx_swing_blade_med.wav",
	&"skill_energy_thrust": "res://assets/audio/sfx/weapons/sfx_pierce_thrust.wav",
	&"ult_frost_sword_drop": "res://assets/audio/sfx/ult_frost_sword_drop.ogg",
	&"ult_frost_shatter": "res://assets/audio/sfx/ult_frost_shatter.ogg",
	&"ult_moon_sheathe": "res://assets/audio/sfx/ult_moon_sheathe.ogg",
	&"ult_moon_shatter": "res://assets/audio/sfx/ult_moon_shatter.ogg",
	&"ult_dragon_roar_thunder": "res://assets/audio/sfx/ult_dragon_roar_thunder.ogg",
	&"ult_phantom_slash": "res://assets/audio/sfx/ult_phantom_slash.ogg",
}

const RANDOMIZED_KEYS := {
	&"sfx_swing_sword_light": true,
	&"sfx_swing_blade_med": true,
	&"sfx_swing_zanbato_heavy": true,
	&"sfx_pierce_thrust": true,
	&"sfx_hit_light": true,
	&"sfx_hit_heavy": true,
	&"sfx_elem_fire_hit": true,
	&"sfx_elem_lightning_hit": true,
	&"sfx_elem_ice_hit": true,
	&"sfx_elem_ink_hit": true,
}

const HIGH_FREQ_THROTTLED_KEYS := {
	&"sfx_swing_sword_light": true,
	&"sfx_swing_blade_med": true,
	&"sfx_swing_zanbato_heavy": true,
	&"sfx_pierce_thrust": true,
	&"sfx_hit_light": true,
	&"sfx_hit_heavy": true,
	&"sfx_elem_fire_cast": true,
	&"sfx_elem_lightning_cast": true,
	&"sfx_elem_ice_cast": true,
	&"sfx_elem_ink_cast": true,
	&"sfx_elem_fire_hit": true,
	&"sfx_elem_lightning_hit": true,
	&"sfx_elem_ice_hit": true,
	&"sfx_elem_ink_hit": true,
}

const ELEMENT_CAST_COOLDOWN_MSEC := 110

static var _raw_cache: Dictionary = {}
static var _wrapped_cache: Dictionary = {}
static var _sync_cache: Dictionary = {}
static var _last_play_msec: Dictionary = {}
static var _rng := RandomNumberGenerator.new()
static var _rng_ready := false
static var _parry_lpf_bus_idx: int = -1
static var _parry_lpf_effect_idx: int = -1
static var _parry_lpf_tween: Tween = null
const PARRY_LPF_NAME := "_ParryVacuumLowPass"
const PARRY_LPF_OPEN_HZ: float = 20500.0
const PARRY_LPF_VACUUM_HZ: float = 780.0


static func _load_wav_pcm16_fallback(res_path: String) -> AudioStreamWAV:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return null
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return null
	var bytes: PackedByteArray = f.get_buffer(f.get_length())
	f.close()
	if bytes.size() < 44:
		return null
	# 定位 RIFF WAV 的 "data" chunk（兼容标准 44 字节或带扩展头的 WAV）
	var channels: int = bytes.decode_u16(22)
	var sample_rate: int = bytes.decode_u32(24)
	var bits_per_sample: int = bytes.decode_u16(34)
	var offset: int = 12
	var data_start: int = -1
	var data_size: int = 0
	while offset + 8 <= bytes.size():
		var cid: String = bytes.slice(offset, offset + 4).get_string_from_ascii()
		var csize: int = bytes.decode_u32(offset + 4)
		if cid == "data":
			data_start = offset + 8
			data_size = mini(csize, bytes.size() - data_start)
			break
		offset += 8 + csize + (csize & 1)
	if data_start < 0 or data_size <= 0:
		return null
	var wav := AudioStreamWAV.new()
	wav.data = bytes.slice(data_start, data_start + data_size)
	wav.mix_rate = sample_rate if sample_rate > 0 else 44100
	wav.stereo = (channels == 2)
	wav.format = AudioStreamWAV.FORMAT_16_BITS if bits_per_sample == 16 else AudioStreamWAV.FORMAT_8_BITS
	return wav


static func _get_raw_stream(key: StringName) -> AudioStream:
	if _raw_cache.has(key):
		return _raw_cache[key] as AudioStream
	var path: String = STREAM_PATHS.get(key, "")
	if path.is_empty():
		return null
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null:
		if path.ends_with(".wav"):
			stream = _load_wav_pcm16_fallback(path)
		elif path.ends_with(".ogg"):
			stream = AudioStreamOggVorbis.load_from_file(path)
	if stream != null:
		_raw_cache[key] = stream
	return stream


static func get_stream(key: StringName) -> AudioStream:
	if _wrapped_cache.has(key):
		return _wrapped_cache[key] as AudioStream
	var raw: AudioStream = _get_raw_stream(key)
	if raw == null:
		return null
	if RANDOMIZED_KEYS.has(key):
		var rand_stream := AudioStreamRandomizer.new()
		rand_stream.add_stream(0, raw, 1.0)
		rand_stream.random_pitch = 1.07
		rand_stream.random_volume_offset_db = 1.2
		_wrapped_cache[key] = rand_stream
		return rand_stream
	_wrapped_cache[key] = raw
	return raw


static func _get_synchronized_stream(base_key: StringName, overlay_key: StringName,
		base_vol_db: float = 0.0, overlay_vol_db: float = -1.2) -> AudioStream:
	var cache_key := StringName("%s__%s__%.1f__%.1f" % [String(base_key), String(overlay_key), base_vol_db, overlay_vol_db])
	if _sync_cache.has(cache_key):
		return _sync_cache[cache_key] as AudioStream
	var s_base: AudioStream = get_stream(base_key)
	var s_over: AudioStream = _get_raw_stream(overlay_key)
	if s_base == null:
		return s_over
	if s_over == null:
		return s_base
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = 2
	sync.set_sync_stream(0, s_base)
	sync.set_sync_stream_volume(0, base_vol_db)
	sync.set_sync_stream(1, s_over)
	sync.set_sync_stream_volume(1, overlay_vol_db)
	_sync_cache[cache_key] = sync
	return sync


static func warmup() -> void:
	for k in STREAM_PATHS.keys():
		get_stream(k)


static func _is_shadow_clone_context(context: Node) -> bool:
	if context == null or not is_instance_valid(context):
		return false
	var cur: Node = context
	var depth: int = 0
	while cur != null and depth < 8:
		if cur.is_in_group("shadow_clones"):
			return true
		var b_val: Variant = cur.get("body")
		if b_val is Node and (b_val as Node).is_in_group("shadow_clones"):
			return true
		cur = cur.get_parent()
		depth += 1
	return false


static func _detect_weapon_id(context: Node) -> StringName:
	if context == null or not is_instance_valid(context):
		return &"straight_sword"
	var cur: Node = context
	var depth: int = 0
	while cur != null and depth < 8:
		var cw: Variant = cur.get("current_weapon")
		if cw is Object and cw != null and "weapon_id" in cw:
			return StringName(cw.get("weapon_id"))
		var wd: Variant = cur.get("weapon_data")
		if wd is Object and wd != null and "weapon_id" in wd:
			return StringName(wd.get("weapon_id"))
		var w_node: Variant = cur.get("weapon")
		if w_node is Object and w_node != null and "weapon_data" in w_node:
			var w_data: Variant = w_node.get("weapon_data")
			if w_data is Object and w_data != null and "weapon_id" in w_data:
				return StringName(w_data.get("weapon_id"))
		cur = cur.get_parent()
		depth += 1
	return &"straight_sword"


static func _detect_skill_element(context: Node) -> StringName:
	if context == null or not is_instance_valid(context):
		return &"none"
	if "element_type" in context:
		var et := StringName(context.get("element_type"))
		if et != &"" and et != &"none":
			return et
	return &"none"


static func _resolve_legacy_key(context: Node, key: StringName) -> StringName:
	if key == &"attack_light_swing" or key == &"attack_heavy_swing":
		var wid := _detect_weapon_id(context)
		if wid == &"zanbato":
			return &"sfx_swing_zanbato_heavy"
		if wid == &"long_blade":
			return &"sfx_swing_blade_med"
		return &"sfx_swing_sword_light"
	if key == &"attack_hit_light":
		return &"sfx_hit_light"
	if key == &"attack_hit_heavy":
		return &"sfx_hit_heavy"
	return key


static func _resolve_bus_name(requested: StringName) -> StringName:
	if AudioServer.get_bus_index(requested) >= 0:
		return requested
	if AudioServer.get_bus_index(BUS_SFX) >= 0:
		return BUS_SFX
	return &"Master"


static func _play_stream_internal(context: Node, throttle_key: StringName, stream: AudioStream,
		pitch: float = 1.0, volume_db: float = -3.0, jitter: float = 0.0,
		bus_name: StringName = BUS_SFX, bypass_throttle: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if context == null or not is_instance_valid(context) or not context.is_inside_tree():
		return
	if stream == null:
		return
	var tree := context.get_tree()
	if tree == null:
		return
	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	if host == null:
		return

	# 同类最小冷却（高频 48ms，元素施放 110ms）防止多段连斩/分身堆叠
	if not bypass_throttle and HIGH_FREQ_THROTTLED_KEYS.has(throttle_key):
		var now_ms: int = Time.get_ticks_msec()
		var last_ms: int = int(_last_play_msec.get(throttle_key, -9999))
		var min_cd: int = ELEMENT_CAST_COOLDOWN_MSEC if String(throttle_key).ends_with("_cast") else MIN_COOLDOWN_MSEC
		if now_ms - last_ms < min_cd:
			return
		_last_play_msec[throttle_key] = now_ms

	var pool := _ensure_pool(host)
	var players: Array = pool.get_meta("players", [])
	if players.is_empty():
		return

	# 同类并发上限（<= 3）
	if not bypass_throttle and HIGH_FREQ_THROTTLED_KEYS.has(throttle_key):
		var active_same := 0
		for p_var in players:
			var p_chk := p_var as AudioStreamPlayer
			if is_instance_valid(p_chk) and p_chk.playing and p_chk.get_meta("sfx_key", &"") == throttle_key:
				active_same += 1
		if active_same >= MAX_CONCURRENT_PER_KEY:
			return

	# 优先挑空闲播放器，否则轮询复用最旧通道
	var chosen: AudioStreamPlayer = null
	var cursor: int = int(pool.get_meta("cursor", 0))
	for offset in range(players.size()):
		var cand := players[(cursor + offset) % players.size()] as AudioStreamPlayer
		if is_instance_valid(cand) and not cand.playing:
			chosen = cand
			pool.set_meta("cursor", cursor + offset + 1)
			break
	if chosen == null:
		chosen = players[cursor % players.size()] as AudioStreamPlayer
		pool.set_meta("cursor", cursor + 1)
	if not is_instance_valid(chosen):
		return

	if not _rng_ready:
		_rng.randomize()
		_rng_ready = true
	var final_pitch := pitch
	if jitter > 0.0 and not (stream is AudioStreamRandomizer):
		final_pitch *= 1.0 + _rng.randf_range(-jitter, jitter)

	var final_vol := volume_db
	if _is_shadow_clone_context(context):
		final_vol += CLONE_ATTENUATION_DB

	chosen.bus = _resolve_bus_name(bus_name)
	chosen.stream = stream
	chosen.pitch_scale = clampf(final_pitch, 0.45, 2.2)
	chosen.volume_db = clampf(final_vol, -32.0, -2.0)
	chosen.set_meta("sfx_key", throttle_key)
	chosen.play()


static func _is_main_attack_motion_key(resolved_key: StringName) -> bool:
	return (
		resolved_key == &"sfx_swing_sword_light"
		or resolved_key == &"sfx_swing_blade_med"
		or resolved_key == &"sfx_swing_zanbato_heavy"
		or resolved_key == &"sfx_pierce_thrust"
		or resolved_key == &"sfx_heavy_slam_impact"
		or resolved_key == &"skill_dash_slash"
		or resolved_key == &"skill_spin_slash"
		or resolved_key == &"skill_energy_thrust"
	)


static func play(context: Node, key: StringName, pitch := 1.0, volume_db := -4.0, jitter := 0.035) -> void:
	var resolved_key: StringName = _resolve_legacy_key(context, key)
	var normalized_vol: float = clampf(volume_db, -14.0, -3.2)
	var stream := get_stream(resolved_key)
	if stream == null:
		return
	var bus := BUS_RESONANCE if (resolved_key == &"sfx_deflect_gold" or String(resolved_key).begins_with("sfx_res_")) else BUS_SFX
	# 仅在有明显出招动作（挥砍/突刺/砸地）且技能带四属性时，才同步叠加对应属性皮肤；跳起/闪避/收刀永远保持统一
	if _is_main_attack_motion_key(resolved_key) and volume_db > -6.0:
		var skill_elem := _detect_skill_element(context)
		var elem_cast_key := _get_element_key(skill_elem, false)
		if elem_cast_key != &"":
			var now_ms: int = Time.get_ticks_msec()
			var last_elem_ms: int = int(_last_play_msec.get(elem_cast_key, -9999))
			if now_ms - last_elem_ms >= ELEMENT_CAST_COOLDOWN_MSEC:
				_last_play_msec[elem_cast_key] = now_ms
				var sync_stream := _get_synchronized_stream(resolved_key, elem_cast_key, 0.0, -1.2)
				_play_stream_internal(context, resolved_key, sync_stream, pitch, normalized_vol, jitter, bus, false)
				return
	_play_stream_internal(context, resolved_key, stream, pitch, normalized_vol, jitter, bus, false)


## 兵器物理骨架 + 四属性皮肤同步叠放（普攻与 &"none" 仅播纯兵器骨架，绝不带魔法感）
static func play_skill_cast(context: Node, weapon_id: StringName, element_type: StringName = &"none",
		style_hint: StringName = &"swing", volume_db: float = -3.8) -> void:
	var base_key: StringName
	match style_hint:
		&"pierce":
			base_key = &"sfx_pierce_thrust"
		&"slam":
			base_key = &"sfx_heavy_slam_impact"
		_:
			if weapon_id == &"zanbato":
				base_key = &"sfx_swing_zanbato_heavy"
			elif weapon_id == &"long_blade":
				base_key = &"sfx_swing_blade_med"
			else:
				base_key = &"sfx_swing_sword_light"

	var clamped_vol: float = clampf(volume_db, -12.0, -3.2)
	var elem_key := _get_element_key(element_type, false)
	if elem_key == &"":
		var base_stream := get_stream(base_key)
		_play_stream_internal(context, base_key, base_stream, 1.0, clamped_vol, 0.0, BUS_SFX, false)
		return
	var sync_stream := _get_synchronized_stream(base_key, elem_key, 0.0, -1.2)
	_play_stream_internal(context, elem_key, sync_stream, 1.0, clamped_vol, 0.0, BUS_SFX, false)


## 单独叠加四属性施放皮肤（用于技能内部已播兵器挥砍时补充元素听感）
static func play_element_cast_skin(context: Node, element_type: StringName, volume_db: float = -4.0) -> void:
	var elem_key := _get_element_key(element_type, false)
	if elem_key == &"":
		return
	var stream := get_stream(elem_key)
	_play_stream_internal(context, elem_key, stream, 1.0, clampf(volume_db, -12.0, -3.5), 0.03, BUS_SFX, false)


## 命中反馈：普攻/无属性播纯物理打击，四属性同步叠放对应元素命中皮肤
static func play_hit_feedback(context: Node, is_heavy: bool, element_type: StringName = &"none",
		volume_db: float = -4.0) -> void:
	var base_key: StringName = &"sfx_hit_heavy" if is_heavy else &"sfx_hit_light"
	var clamped_vol: float = clampf(volume_db, -12.0, -3.5)
	var elem_key := _get_element_key(element_type, true)
	if elem_key == &"":
		var stream := get_stream(base_key)
		_play_stream_internal(context, base_key, stream, 1.0, clamped_vol, 0.0, BUS_SFX, false)
		return
	var sync_stream := _get_synchronized_stream(base_key, elem_key, 0.0, -1.0)
	_play_stream_internal(context, elem_key, sync_stream, 1.0, clamped_vol, 0.0, BUS_SFX, false)


## 精准弹反（F 键）：清越武侠金铁交鸣 + 亚低音冲击双层叠音（走 Resonance 总线，穿透 SFX 低通抽空）
static func play_deflect_gold(context: Node, volume_db: float = -3.2) -> void:
	var stream := _get_raw_stream(&"sfx_deflect_gold")
	_play_stream_internal(context, &"sfx_deflect_gold", stream, 1.02, clampf(volume_db, -10.0, -2.8), 0.015, BUS_RESONANCE, true)
	var sub_stream := _get_raw_stream(&"sfx_heavy_slam_impact")
	if sub_stream != null:
		_play_stream_internal(context, &"sfx_heavy_slam_impact", sub_stream, 0.66, clampf(volume_db - 2.2, -12.0, -4.5), 0.01, BUS_RESONANCE, true)


## 弹反瞬间“世界一静”音频抽空：对 SFX 总线施加低通滤波（真实时间驱动），与新慢放时长同步停留后平滑恢复
static func trigger_parry_audio_vacuum(context: Node, hold_real_sec: float = 0.50, recover_real_sec: float = 0.24) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if context == null or not is_instance_valid(context) or not context.is_inside_tree():
		return
	var bus_idx: int = AudioServer.get_bus_index(BUS_SFX)
	if bus_idx < 0:
		return
	var eff_idx: int = -1
	var eff_count: int = AudioServer.get_bus_effect_count(bus_idx)
	for i in range(eff_count):
		var eff: AudioEffect = AudioServer.get_bus_effect(bus_idx, i)
		if eff is AudioEffectLowPassFilter and eff.resource_name == PARRY_LPF_NAME:
			eff_idx = i
			break
	if eff_idx < 0:
		var lpf := AudioEffectLowPassFilter.new()
		lpf.resource_name = PARRY_LPF_NAME
		lpf.cutoff_hz = PARRY_LPF_OPEN_HZ
		lpf.resonance = 0.55
		lpf.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(bus_idx, lpf)
		eff_idx = AudioServer.get_bus_effect_count(bus_idx) - 1
	_parry_lpf_bus_idx = bus_idx
	_parry_lpf_effect_idx = eff_idx
	var lpf_eff := AudioServer.get_bus_effect(bus_idx, eff_idx) as AudioEffectLowPassFilter
	if lpf_eff == null:
		return
	if is_instance_valid(_parry_lpf_tween):
		_parry_lpf_tween.kill()
		_parry_lpf_tween = null
	AudioServer.set_bus_effect_enabled(bus_idx, eff_idx, true)
	lpf_eff.cutoff_hz = PARRY_LPF_VACUUM_HZ
	var hold_t: float = maxf(hold_real_sec, 0.05)
	var recover_t: float = maxf(recover_real_sec, 0.06)
	var tw: Tween = context.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(hold_t)
	tw.tween_property(lpf_eff, "cutoff_hz", PARRY_LPF_OPEN_HZ, recover_t).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		if _parry_lpf_bus_idx >= 0 and _parry_lpf_effect_idx >= 0 and _parry_lpf_effect_idx < AudioServer.get_bus_effect_count(_parry_lpf_bus_idx):
			AudioServer.set_bus_effect_enabled(_parry_lpf_bus_idx, _parry_lpf_effect_idx, false)
	)
	_parry_lpf_tween = tw


## 左键出反击或闪避中断时，平滑提前将音频低通滤波器拉回常态（真实时间驱动）
static func recover_parry_audio_vacuum(context: Node, recover_real_sec: float = 0.12) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _parry_lpf_bus_idx < 0 or _parry_lpf_effect_idx < 0:
		return
	if _parry_lpf_bus_idx >= AudioServer.bus_count or _parry_lpf_effect_idx >= AudioServer.get_bus_effect_count(_parry_lpf_bus_idx):
		return
	if not AudioServer.is_bus_effect_enabled(_parry_lpf_bus_idx, _parry_lpf_effect_idx):
		if is_instance_valid(_parry_lpf_tween):
			_parry_lpf_tween.kill()
			_parry_lpf_tween = null
		return
	if context == null or not is_instance_valid(context) or not context.is_inside_tree() or recover_real_sec <= 0.005:
		reset_parry_audio_vacuum()
		return
	var lpf_eff := AudioServer.get_bus_effect(_parry_lpf_bus_idx, _parry_lpf_effect_idx) as AudioEffectLowPassFilter
	if lpf_eff == null:
		reset_parry_audio_vacuum()
		return
	if is_instance_valid(_parry_lpf_tween):
		_parry_lpf_tween.kill()
		_parry_lpf_tween = null
	var tw: Tween = context.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(lpf_eff, "cutoff_hz", PARRY_LPF_OPEN_HZ, maxf(recover_real_sec, 0.02)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if _parry_lpf_bus_idx >= 0 and _parry_lpf_effect_idx >= 0 and _parry_lpf_effect_idx < AudioServer.get_bus_effect_count(_parry_lpf_bus_idx):
			AudioServer.set_bus_effect_enabled(_parry_lpf_bus_idx, _parry_lpf_effect_idx, false)
	)
	_parry_lpf_tween = tw


## 全出口强制归位音频低通滤波（闪避/阵亡/切场景/暂停时调用）
static func reset_parry_audio_vacuum() -> void:
	if is_instance_valid(_parry_lpf_tween):
		_parry_lpf_tween.kill()
		_parry_lpf_tween = null
	if _parry_lpf_bus_idx >= 0 and _parry_lpf_effect_idx >= 0:
		if _parry_lpf_bus_idx < AudioServer.bus_count and _parry_lpf_effect_idx < AudioServer.get_bus_effect_count(_parry_lpf_bus_idx):
			var eff := AudioServer.get_bus_effect(_parry_lpf_bus_idx, _parry_lpf_effect_idx) as AudioEffectLowPassFilter
			if eff != null:
				eff.cutoff_hz = PARRY_LPF_OPEN_HZ
			AudioServer.set_bus_effect_enabled(_parry_lpf_bus_idx, _parry_lpf_effect_idx, false)


## 右键定向分身闪避（保留接口，默认走原版轻功闪避）
static func play_dodge_clone(context: Node, volume_db: float = -3.5) -> void:
	var stream := _get_raw_stream(&"dodge_qinggong")
	_play_stream_internal(context, &"dodge_qinggong", stream, 1.18, clampf(volume_db, -10.0, -3.2), 0.03, BUS_SFX, true)


## 附魔切换/触发轻提示
static func play_enchant_apply(context: Node, volume_db: float = -5.0) -> void:
	var stream := _get_raw_stream(&"sfx_enchant_apply")
	_play_stream_internal(context, &"sfx_enchant_apply", stream, 1.0, clampf(volume_db, -12.0, -4.0), 0.02, BUS_SFX, true)


## 6 组元素共鸣专属大爆发（含寒江雪两段式 0.35s 延迟碎裂，响度与全游戏一致）
static func play_resonance_beat(context: Node, resonance_type: StringName, beat_index: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if context == null or not is_instance_valid(context) or not context.is_inside_tree():
		return
	match resonance_type:
		&"fire_lightning":
			if beat_index == 1:
				_play_stream_internal(context, &"sfx_res_fire_lightning", _get_raw_stream(&"sfx_res_fire_lightning"), 1.0, -3.0, 0.015, BUS_RESONANCE, true)
			elif beat_index == 2:
				_play_stream_internal(context, &"sfx_heavy_slam_impact", _get_raw_stream(&"sfx_heavy_slam_impact"), 0.88, -5.0, 0.02, BUS_RESONANCE, true)
		&"fire_ice":
			if beat_index == 1:
				_play_stream_internal(context, &"sfx_res_ice_fire", _get_raw_stream(&"sfx_res_ice_fire"), 1.0, -3.0, 0.015, BUS_RESONANCE, true)
		&"lightning_ice":
			if beat_index == 1:
				_play_stream_internal(context, &"sfx_res_ice_lightning", _get_raw_stream(&"sfx_res_ice_lightning"), 1.0, -3.0, 0.015, BUS_RESONANCE, true)
		&"ink_ice":
			if beat_index == 1:
				_play_stream_internal(context, &"sfx_res_ice_ink_freeze", _get_raw_stream(&"sfx_res_ice_ink_freeze"), 1.0, -3.8, 0.015, BUS_RESONANCE, true)
			elif beat_index == 2:
				_play_stream_internal(context, &"sfx_res_ice_ink_shatter", _get_raw_stream(&"sfx_res_ice_ink_shatter"), 1.0, -2.8, 0.015, BUS_RESONANCE, true)
		&"fire_ink":
			if beat_index == 1:
				_play_stream_internal(context, &"sfx_res_fire_ink", _get_raw_stream(&"sfx_res_fire_ink"), 1.0, -3.0, 0.015, BUS_RESONANCE, true)
		&"lightning_ink":
			if beat_index == 1:
				_play_stream_internal(context, &"sfx_res_lightning_ink", _get_raw_stream(&"sfx_res_lightning_ink"), 1.0, -3.0, 0.015, BUS_RESONANCE, true)
			elif beat_index == 3:
				_play_stream_internal(context, &"sfx_elem_lightning_hit", _get_raw_stream(&"sfx_elem_lightning_hit"), 1.15, -4.5, 0.03, BUS_RESONANCE, true)


static func _get_element_key(element_type: StringName, is_hit: bool) -> StringName:
	match element_type:
		&"fire":
			return &"sfx_elem_fire_hit" if is_hit else &"sfx_elem_fire_cast"
		&"lightning":
			return &"sfx_elem_lightning_hit" if is_hit else &"sfx_elem_lightning_cast"
		&"ice":
			return &"sfx_elem_ice_hit" if is_hit else &"sfx_elem_ice_cast"
		&"ink":
			return &"sfx_elem_ink_hit" if is_hit else &"sfx_elem_ink_cast"
		_:
			return &""


static func _ensure_pool(host: Node) -> Node:
	var existing := host.get_node_or_null(POOL_NODE_NAME)
	if existing != null:
		return existing
	var pool := Node.new()
	pool.name = POOL_NODE_NAME
	var players: Array[AudioStreamPlayer] = []
	for _i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = _resolve_bus_name(BUS_SFX)
		pool.add_child(p)
		players.append(p)
	pool.set_meta("players", players)
	pool.set_meta("cursor", 0)
	host.add_child(pool)
	return pool
