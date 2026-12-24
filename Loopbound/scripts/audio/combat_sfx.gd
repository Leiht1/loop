extends Node
class_name CombatSFX

# 《回环》统一战斗与动作音效播放器：
# - 管理 14 组精选成品实录/专业音效（.ogg），通过挂在当前场景下的 16 通道轮询音频池播放；
# - 自动在 headless 模式下静默跳过，避免测试环境下产生音频警告或节点残留；
# - 支持轻微音高随机抖动（jitter），保证连斩、冰剑齐落、回旋斩连续触发时不机械单调。

const POOL_SIZE := 16
const POOL_NODE_NAME := "_CombatSFXPool"

const STREAM_PATHS := {
	&"attack_light_swing": "res://assets/audio/sfx/attack_light_swing.ogg",
	&"attack_heavy_swing": "res://assets/audio/sfx/attack_heavy_swing.ogg",
	&"attack_hit_light": "res://assets/audio/sfx/attack_hit_light.ogg",
	&"attack_hit_heavy": "res://assets/audio/sfx/attack_hit_heavy.ogg",
	&"dodge_qinggong": "res://assets/audio/sfx/dodge_qinggong.ogg",
	&"skill_dash_slash": "res://assets/audio/sfx/skill_dash_slash.ogg",
	&"skill_spin_slash": "res://assets/audio/sfx/skill_spin_slash.ogg",
	&"skill_energy_thrust": "res://assets/audio/sfx/skill_energy_thrust.ogg",
	&"ult_frost_sword_drop": "res://assets/audio/sfx/ult_frost_sword_drop.ogg",
	&"ult_frost_shatter": "res://assets/audio/sfx/ult_frost_shatter.ogg",
	&"ult_moon_sheathe": "res://assets/audio/sfx/ult_moon_sheathe.ogg",
	&"ult_moon_shatter": "res://assets/audio/sfx/ult_moon_shatter.ogg",
	&"ult_dragon_roar_thunder": "res://assets/audio/sfx/ult_dragon_roar_thunder.ogg",
	&"ult_phantom_slash": "res://assets/audio/sfx/ult_phantom_slash.ogg",
}

static var _cache: Dictionary = {}
static var _rng := RandomNumberGenerator.new()
static var _rng_ready := false

static func get_stream(key: StringName) -> AudioStream:
	if _cache.has(key):
		return _cache[key] as AudioStream
	var path: String = STREAM_PATHS.get(key, "")
	if path.is_empty():
		return null
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null:
		stream = AudioStreamOggVorbis.load_from_file(path)
	if stream != null:
		_cache[key] = stream
	return stream

static func warmup() -> void:
	for k in STREAM_PATHS.keys():
		get_stream(k)

static func play(context: Node, key: StringName, pitch := 1.0, volume_db := -3.0, jitter := 0.035) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if context == null or not is_instance_valid(context) or not context.is_inside_tree():
		return
	var stream := get_stream(key)
	if stream == null:
		return
	var tree := context.get_tree()
	if tree == null:
		return
	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	if host == null:
		return
	var pool := _ensure_pool(host)
	var cursor: int = int(pool.get_meta("cursor", 0))
	var players: Array = pool.get_meta("players", [])
	if players.is_empty():
		return
	var player := players[cursor % players.size()] as AudioStreamPlayer
	pool.set_meta("cursor", cursor + 1)
	if not is_instance_valid(player):
		return
	if not _rng_ready:
		_rng.randomize()
		_rng_ready = true
	var final_pitch := pitch
	if jitter > 0.0:
		final_pitch *= 1.0 + _rng.randf_range(-jitter, jitter)
	player.stream = stream
	player.pitch_scale = clampf(final_pitch, 0.35, 2.5)
	player.volume_db = volume_db
	player.play()

## 元素共鸣 3 拍专属音效钩子（供 Mixkit/Freesound 专属音效后续一键替换）：
## - beat_index = 1（0.08s 落雷劈落）：可替换为 &"resonance_lightning_strike"
## - beat_index = 2（0.24s 烈焰爆开）：可替换为 &"resonance_fire_detonate"
## - beat_index = 3（0.30s 地环震荡）：可替换为 &"resonance_ring_pulse"
static func play_resonance_beat(context: Node, resonance_type: StringName, beat_index: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if context == null or not is_instance_valid(context) or not context.is_inside_tree():
		return
	if resonance_type == &"fire_lightning":
		match beat_index:
			1:
				# 第 1 拍（0.08s）：天雷劈落脆响与雷霆轰鸣
				play(context, &"ult_dragon_roar_thunder", 1.24, -1.2, 0.025)
			2:
				# 第 2 拍（0.24s）：爆心烈焰引燃 + 沉重爆破肉感
				play(context, &"ult_moon_shatter", 0.90, -0.2, 0.02)
				play(context, &"attack_hit_heavy", 0.72, 0.2, 0.02)
			3:
				# 第 3 拍（0.30s）：贴地双色冲击环震荡外推
				play(context, &"ult_frost_shatter", 0.76, -2.2, 0.02)
			_:
				pass
	elif resonance_type == &"fire_ice":
		match beat_index:
			1:
				play(context, &"ult_frost_shatter", 1.16, -1.4, 0.02)
			2:
				play(context, &"ult_moon_shatter", 0.86, 0.0, 0.02)
				play(context, &"attack_hit_heavy", 0.78, -0.4, 0.02)
			_:
				pass
	elif resonance_type == &"lightning_ice":
		match beat_index:
			1:
				play(context, &"ult_dragon_roar_thunder", 1.38, -1.8, 0.02)
			2:
				play(context, &"ult_frost_shatter", 1.18, -0.6, 0.02)
				play(context, &"attack_hit_heavy", 0.92, -1.4, 0.02)
			_:
				pass
	elif resonance_type == &"ink_ice":
		match beat_index:
			1:
				play(context, &"ult_frost_shatter", 0.88, -2.0, 0.02)
			2:
				play(context, &"ult_frost_shatter", 1.22, -0.4, 0.02)
				play(context, &"ult_moon_shatter", 0.96, -1.2, 0.02)
			_:
				pass
	elif resonance_type == &"fire_ink":
		match beat_index:
			1:
				play(context, &"ult_moon_shatter", 0.94, -1.2, 0.02)
			2:
				play(context, &"ult_moon_shatter", 0.80, -0.2, 0.02)
				play(context, &"attack_hit_heavy", 0.76, 0.0, 0.02)
			_:
				pass
	elif resonance_type == &"lightning_ink":
		match beat_index:
			1:
				play(context, &"ult_dragon_roar_thunder", 1.30, -1.4, 0.02)
			2:
				play(context, &"attack_hit_heavy", 0.86, -0.6, 0.02)
				play(context, &"ult_frost_shatter", 0.84, -2.0, 0.02)
			3:
				play(context, &"ult_dragon_roar_thunder", 1.46, -2.4, 0.02)
			_:
				pass

static func _ensure_pool(host: Node) -> Node:
	var existing := host.get_node_or_null(POOL_NODE_NAME)
	if existing != null:
		return existing
	var pool := Node.new()
	pool.name = POOL_NODE_NAME
	var players: Array[AudioStreamPlayer] = []
	for _i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		pool.add_child(p)
		players.append(p)
	pool.set_meta("players", players)
	pool.set_meta("cursor", 0)
	host.add_child(pool)
	return pool
