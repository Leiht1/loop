#!/usr/bin/env python3
"""
Loopbound 模块化战斗音效混合加工管线（CC0 实录底料 + 物理建模/电子合成）
- 输出格式：44100Hz 16-bit PCM WAV
- 工业标准：
  1) 严格切除开头静音至 < 5ms（保留 1.5ms anti-click 渐入，尾部平滑淡出）
  2) 统一峰值响度归一化（普攻 -4.0dB、技能/元素 -1.8dB、弹反与共鸣 -1.2dB）
  3) 生成 25 个模块化 WAV，按 weapons/ combat/ elements/ resonances/ 分类
"""

import os
import subprocess
import wave
import numpy as np
from scipy import signal

SR = 44100
ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW_DIR = os.path.join(ROOT_DIR, "assets", "audio", "raw_cc0")
OUT_DIR = os.path.join(ROOT_DIR, "assets", "audio", "sfx")

RNG = np.random.default_rng(20261224)


def db_to_lin(db: float) -> float:
    return 10.0 ** (db / 20.0)


def load_raw_audio(rel_path: str) -> np.ndarray:
    """用 ffmpeg 将任意 .ogg/.wav/.mp3 解码为 44100Hz 单声道 float32 [-1, 1]。"""
    full = os.path.join(RAW_DIR, rel_path)
    if not os.path.exists(full):
        return np.zeros(int(SR * 0.2), dtype=np.float32)
    cmd = [
        "ffmpeg", "-v", "error", "-i", full,
        "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"
    ]
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if res.returncode != 0 or not res.stdout:
        return np.zeros(int(SR * 0.2), dtype=np.float32)
    data = np.frombuffer(res.stdout, dtype=np.float32).copy()
    pk = float(np.max(np.abs(data))) if data.size > 0 else 0.0
    if pk > 1e-6:
        data /= pk
    return data


def resample_pitch(x: np.ndarray, rate: float) -> np.ndarray:
    """简单变调变速（rate > 1 更高更快，rate < 1 更低更厚重）。"""
    if x.size < 4 or abs(rate - 1.0) < 1e-4:
        return x.copy()
    new_len = max(4, int(round(x.size / rate)))
    idx = np.linspace(0.0, x.size - 1.0, new_len)
    return np.interp(idx, np.arange(x.size), x).astype(np.float32)


def trim_leading_silence(x: np.ndarray, threshold_ratio: float = 0.025, pre_roll_ms: float = 1.5) -> np.ndarray:
    """切除开头静音，确保有效起音位于 < 5ms（默认 1.5ms pre-roll + 极短淡入）。"""
    if x.size == 0:
        return x
    pk = float(np.max(np.abs(x)))
    if pk < 1e-6:
        return x
    thr = pk * threshold_ratio
    above = np.flatnonzero(np.abs(x) >= thr)
    if above.size == 0:
        return x
    pre = int(SR * (pre_roll_ms / 1000.0))
    start = max(0, int(above[0]) - pre)
    y = x[start:].copy()
    # 1.5ms 极短 anti-click 渐入
    fade_in = min(int(SR * 0.0015), y.size)
    if fade_in > 1:
        y[:fade_in] *= np.linspace(0.0, 1.0, fade_in, dtype=np.float32)
    return y


def trim_trailing_silence(x: np.ndarray, threshold_ratio: float = 0.004, tail_ms: float = 25.0) -> np.ndarray:
    if x.size == 0:
        return x
    pk = float(np.max(np.abs(x)))
    if pk < 1e-6:
        return x
    above = np.flatnonzero(np.abs(x) >= pk * threshold_ratio)
    if above.size == 0:
        return x
    end = min(x.size, int(above[-1]) + int(SR * (tail_ms / 1000.0)))
    return x[:end].copy()


def fade_out(x: np.ndarray, ms: float = 35.0) -> np.ndarray:
    y = x.copy()
    n = min(int(SR * (ms / 1000.0)), y.size)
    if n > 1:
        t = np.linspace(0.0, 1.0, n, dtype=np.float32)
        y[-n:] *= (0.5 * (1.0 + np.cos(np.pi * t)))
    return y


def bp_filter(x: np.ndarray, low_hz: float, high_hz: float, order: int = 3) -> np.ndarray:
    nyq = SR * 0.5
    lo = max(20.0, min(low_hz, nyq - 100.0)) / nyq
    hi = max(lo + 0.005, min(high_hz, nyq - 50.0) / nyq)
    b, a = signal.butter(order, [lo, hi], btype="band")
    return signal.lfilter(b, a, x).astype(np.float32)


def lp_filter(x: np.ndarray, cutoff_hz: float, order: int = 3) -> np.ndarray:
    nyq = SR * 0.5
    b, a = signal.butter(order, min(cutoff_hz, nyq - 50.0) / nyq, btype="low")
    return signal.lfilter(b, a, x).astype(np.float32)


def hp_filter(x: np.ndarray, cutoff_hz: float, order: int = 3) -> np.ndarray:
    nyq = SR * 0.5
    b, a = signal.butter(order, max(20.0, cutoff_hz) / nyq, btype="high")
    return signal.lfilter(b, a, x).astype(np.float32)


def mix_layers(layers: list, total_sec: float) -> np.ndarray:
    """将 [(signal, gain, offset_sec), ...] 混合到指定长度。"""
    n = int(SR * total_sec)
    out = np.zeros(n, dtype=np.float32)
    for sig, gain, off_sec in layers:
        if sig is None or sig.size == 0:
            continue
        start = int(round(off_sec * SR))
        if start >= n:
            continue
        if start < 0:
            sig = sig[-start:]
            start = 0
        end = min(n, start + sig.size)
        out[start:end] += sig[: end - start] * float(gain)
    return out


def soft_clip(x: np.ndarray, drive: float = 1.15) -> np.ndarray:
    return np.tanh(x * drive).astype(np.float32)


def synth_sub_drop(dur: float, f0: float, f1: float, decay: float = 6.5) -> np.ndarray:
    t = np.linspace(0.0, dur, int(SR * dur), dtype=np.float32)
    freqs = f1 + (f0 - f1) * np.exp(-t * decay * 1.4)
    phase = 2.0 * np.pi * np.cumsum(freqs) / SR
    env = np.exp(-t * decay) * (1.0 - np.exp(-t * 320.0))
    return (np.sin(phase) * env).astype(np.float32)


def synth_noise_whoosh(dur: float, f_lo: float, f_hi: float, peak_pos: float = 0.22) -> np.ndarray:
    n = int(SR * dur)
    t = np.linspace(0.0, 1.0, n, dtype=np.float32)
    raw = RNG.standard_normal(n).astype(np.float32)
    y = bp_filter(raw, f_lo, f_hi, order=2)
    attack = np.clip(t / max(peak_pos, 0.02), 0.0, 1.0)
    release = np.exp(-np.maximum(0.0, t - peak_pos) * 5.2)
    env = (attack ** 0.7) * release
    return (y * env).astype(np.float32)


def synth_metallic_ring(dur: float, base_hz: float, partials: list, decay_base: float = 4.5, fm_depth: float = 1.8) -> np.ndarray:
    t = np.linspace(0.0, dur, int(SR * dur), dtype=np.float32)
    out = np.zeros_like(t)
    mod = np.sin(2.0 * np.pi * base_hz * 1.414 * t) * np.exp(-t * decay_base * 2.4) * fm_depth
    for ratio, amp, d_mult in partials:
        f = base_hz * ratio
        env = np.exp(-t * decay_base * d_mult) * (1.0 - np.exp(-t * 600.0))
        out += amp * np.sin(2.0 * np.pi * f * t + mod * (ratio * 0.35)) * env
    return out.astype(np.float32)


def synth_crackle_burst(dur: float, count: int, f_lo: float, f_hi: float, spread_exp: float = 2.2) -> np.ndarray:
    n = int(SR * dur)
    out = np.zeros(n, dtype=np.float32)
    for _ in range(count):
        pos = int((RNG.random() ** spread_exp) * max(1, n - 400))
        plen = int(SR * RNG.uniform(0.004, 0.022))
        if pos + plen >= n:
            continue
        grain = RNG.standard_normal(plen).astype(np.float32)
        grain *= np.exp(-np.linspace(0.0, 5.5, plen, dtype=np.float32))
        out[pos: pos + plen] += grain * RNG.uniform(0.4, 1.2)
    return bp_filter(out, f_lo, f_hi, order=2)


def synth_ice_shatter(dur: float, shard_count: int = 26, bright: float = 1.0) -> np.ndarray:
    """固态高 Q 冰晶脆裂声（绝不偏水泡，无低频咕嘟）。"""
    n = int(SR * dur)
    out = np.zeros(n, dtype=np.float32)
    for i in range(shard_count):
        off = int((RNG.random() ** 2.4) * max(1, int(n * 0.72)))
        slen = int(SR * RNG.uniform(0.025, 0.14))
        if off + slen >= n:
            slen = n - off - 1
        if slen < 64:
            continue
        t = np.linspace(0.0, slen / SR, slen, dtype=np.float32)
        f1 = RNG.uniform(2200.0, 6800.0) * bright
        f2 = f1 * RNG.uniform(1.42, 2.31)
        f3 = f1 * RNG.uniform(2.75, 3.65)
        env = np.exp(-t * RNG.uniform(24.0, 65.0)) * (1.0 - np.exp(-t * 1400.0))
        grain = (np.sin(2 * np.pi * f1 * t) + 0.65 * np.sin(2 * np.pi * f2 * t) + 0.35 * np.sin(2 * np.pi * f3 * t)) * env
        # 加上极短脆裂冲击噪点
        imp_n = min(int(SR * 0.006), slen)
        grain[:imp_n] += hp_filter(RNG.standard_normal(imp_n).astype(np.float32), 3200.0, 2) * 0.55
        out[off: off + slen] += grain * RNG.uniform(0.3, 1.0)
    return hp_filter(out, 1400.0, order=2)


def synth_lightning_arc(dur: float, snap_count: int = 18) -> np.ndarray:
    """高压电弧劈啪 + 瞬态电流撕裂。"""
    n = int(SR * dur)
    t = np.linspace(0.0, dur, n, dtype=np.float32)
    # 主干瞬态锯齿电流
    raw = RNG.standard_normal(n).astype(np.float32)
    zaps = hp_filter(raw, 1800.0, 2) * np.exp(-t * 7.5)
    # 50/120Hz 轻微高压电弧调制
    buzz = (np.sign(np.sin(2 * np.pi * 110.0 * t + RNG.uniform(0, 6))) * 0.25 + raw * 0.75)
    buzz = bp_filter(buzz.astype(np.float32), 900.0, 7500.0, 2) * np.exp(-t * 5.0)
    snaps = synth_crackle_burst(dur, snap_count, 2400.0, 11000.0, spread_exp=1.8)
    # 首瞬态高压脆裂
    crack = bp_filter(RNG.standard_normal(int(SR * 0.04)).astype(np.float32), 1600.0, 9500.0, 2)
    crack *= np.exp(-np.linspace(0.0, 8.0, crack.size, dtype=np.float32))
    return mix_layers([(zaps, 0.65, 0.0), (buzz, 0.45, 0.0), (snaps, 1.1, 0.0), (crack, 1.4, 0.0)], dur)


def save_wav_16bit(rel_out: str, data: np.ndarray, target_rms_db: float, max_peak_db: float = -3.0, fade_ms: float = 35.0) -> tuple:
    full_path = os.path.join(OUT_DIR, rel_out)
    os.makedirs(os.path.dirname(full_path), exist_ok=True)
    y = trim_leading_silence(data, threshold_ratio=0.025, pre_roll_ms=1.5)
    y = trim_trailing_silence(y, threshold_ratio=0.004, tail_ms=28.0)
    y = fade_out(y, ms=fade_ms)
    # 先按有效段（前 0.45s 或全长）计算 RMS 响度，保证长鸣与瞬态的主观响度一致
    active_n = min(y.size, int(SR * 0.45))
    active_seg = y[:active_n] if active_n > 0 else y
    rms = float(np.sqrt(np.mean(active_seg * active_seg))) if active_seg.size > 0 else 0.0
    if rms > 1e-6:
        y = y * (db_to_lin(target_rms_db) / rms)
    # 峰值安全封顶，防止削波
    pk = float(np.max(np.abs(y))) if y.size > 0 else 0.0
    max_pk_lin = db_to_lin(max_peak_db)
    if pk > max_pk_lin and pk > 1e-6:
        y = y * (max_pk_lin / pk)
    y = np.clip(y, -0.999, 0.999)
    above = np.flatnonzero(np.abs(y) >= np.max(np.abs(y)) * 0.025)
    lead_ms = (float(above[0]) / SR * 1000.0) if above.size > 0 else 0.0
    pcm = (y * 32767.0).astype(np.int16)
    with wave.open(full_path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    dur_ms = len(pcm) / SR * 1000.0
    actual_pk_db = 20.0 * np.log10(max(float(np.max(np.abs(y))), 1e-6))
    actual_rms_db = 20.0 * np.log10(max(float(np.sqrt(np.mean(y[:active_n] ** 2))), 1e-6))
    return rel_out, dur_ms, lead_ms, actual_rms_db, actual_pk_db


def build_all():
    # 加载 CC0 实录底料
    swish_1 = trim_leading_silence(load_raw_audio(r"oga_swish\swishes\swish-1.wav"))
    swish_3 = trim_leading_silence(load_raw_audio(r"oga_swish\swishes\swish-3.wav"))
    swish_6 = trim_leading_silence(load_raw_audio(r"oga_swish\swishes\swish-6.wav"))
    swish_9 = trim_leading_silence(load_raw_audio(r"oga_swish\swishes\swish-9.wav"))
    swish_11 = trim_leading_silence(load_raw_audio(r"oga_swish\swishes\swish-11.wav"))

    draw_knife1 = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\drawKnife1.ogg"))
    draw_knife2 = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\drawKnife2.ogg"))
    knife_slice1 = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\knifeSlice.ogg"))
    knife_slice2 = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\knifeSlice2.ogg"))
    metal_pot1 = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\metalPot1.ogg"))
    metal_pot2 = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\metalPot2.ogg"))
    metal_click = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\metalClick.ogg"))
    metal_latch = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\metalLatch.ogg"))
    chop = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\chop.ogg"))
    door_close = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\doorClose_1.ogg"))
    drop_leather = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\dropLeather.ogg"))
    cloth1 = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\cloth1.ogg"))
    cloth2 = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\cloth2.ogg"))
    book_flip1 = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\bookFlip1.ogg"))
    book_flip2 = trim_leading_silence(load_raw_audio(r"oga_fire_thunder\OGG\bookFlip2.ogg"))

    # CC0 魔法/法术实录底料 (oga_magic/)
    magic_1 = trim_leading_silence(load_raw_audio(r"oga_magic\magical_1_0.ogg"))
    magic_2 = trim_leading_silence(load_raw_audio(r"oga_magic\magical_2.ogg"))
    magic_3 = trim_leading_silence(load_raw_audio(r"oga_magic\magical_3.ogg"))
    magic_btn = trim_leading_silence(load_raw_audio(r"oga_magic\fantasy_magic_button_1.mp3"))
    magic_cure1 = trim_leading_silence(load_raw_audio(r"oga_magic\Cure1.wav"))
    magic_cure2 = trim_leading_silence(load_raw_audio(r"oga_magic\Cure2.wav"))
    magic_cure4 = trim_leading_silence(load_raw_audio(r"oga_magic\Cure4.wav"))
    magic_teleport = trim_leading_silence(load_raw_audio(r"oga_magic\teleport.wav"))

    results = []

    # =========================================================================
    # 1. 兵器物理骨架 (weapons/)
    # =========================================================================
    # 青冥直剑：极轻脆高切风 + 微弱剑锋清吟
    sword_light = mix_layers([
        (hp_filter(resample_pitch(swish_1, 1.38), 750.0, 2), 0.95, 0.0),
        (hp_filter(resample_pitch(draw_knife1, 1.55), 1800.0, 2), 0.28, 0.0),
        (synth_noise_whoosh(0.19, 1400.0, 6800.0, 0.16), 0.42, 0.0),
        (synth_metallic_ring(0.20, 2240.0, [(1.0, 0.45, 1.8), (1.72, 0.25, 2.4)], decay_base=11.0, fm_depth=0.4), 0.14, 0.0),
    ], 0.24)
    results.append(save_wav_16bit("weapons/sfx_swing_sword_light.wav", sword_light, -18.5, -4.0, 24.0))

    # 唐横刀：利落中频破风 + 干净刀刃破空
    blade_med = mix_layers([
        (bp_filter(resample_pitch(swish_6, 1.08), 380.0, 5600.0, 2), 1.0, 0.0),
        (bp_filter(resample_pitch(knife_slice1, 1.15), 950.0, 7200.0, 2), 0.45, 0.0),
        (synth_noise_whoosh(0.25, 700.0, 4600.0, 0.18), 0.48, 0.0),
        (synth_metallic_ring(0.24, 1580.0, [(1.0, 0.42, 1.6), (1.64, 0.22, 2.2)], decay_base=10.5, fm_depth=0.5), 0.14, 0.0),
    ], 0.30)
    results.append(save_wav_16bit("weapons/sfx_swing_blade_med.wav", blade_med, -18.0, -4.0, 28.0))

    # 玄铁斩马刀：厚重破风 + 沉铁呼啸（去掉沉闷 sub_drop，保持干脆重风质感）
    zanbato_heavy = mix_layers([
        (bp_filter(resample_pitch(swish_11, 0.72), 180.0, 2600.0, 2), 1.05, 0.0),
        (bp_filter(resample_pitch(swish_9, 0.64), 160.0, 1800.0, 2), 0.68, 0.01),
        (synth_noise_whoosh(0.36, 180.0, 1800.0, 0.20), 0.65, 0.0),
        (synth_metallic_ring(0.28, 560.0, [(1.0, 0.38, 1.5), (2.12, 0.20, 2.1)], decay_base=9.0, fm_depth=0.7), 0.16, 0.0),
    ], 0.38)
    results.append(save_wav_16bit("weapons/sfx_swing_zanbato_heavy.wav", zanbato_heavy, -17.5, -3.5, 35.0))

    # 直剑突刺/万剑：锐利高频穿刺破空
    pierce_thrust = mix_layers([
        (hp_filter(resample_pitch(swish_3, 1.65), 1100.0, 2), 0.90, 0.0),
        (hp_filter(resample_pitch(knife_slice2, 1.42), 1600.0, 2), 0.68, 0.0),
        (synth_noise_whoosh(0.22, 2000.0, 9200.0, 0.12), 0.62, 0.0),
        (synth_metallic_ring(0.22, 2850.0, [(1.0, 0.50, 1.5), (1.51, 0.28, 2.2), (2.28, 0.16, 2.8)], decay_base=11.5, fm_depth=0.7), 0.22, 0.0),
    ], 0.26)
    results.append(save_wav_16bit("weapons/sfx_pierce_thrust.wav", pierce_thrust, -17.5, -3.5, 25.0))

    # 斩马刀砸地/重劈触地：厚实砸地低频 + 碎岩质感
    heavy_slam = mix_layers([
        (lp_filter(resample_pitch(door_close, 0.68), 1800.0, 2), 1.0, 0.0),
        (resample_pitch(chop, 0.72), 0.85, 0.0),
        (synth_sub_drop(0.56, 145.0, 38.0, decay=6.0), 0.95, 0.0),
        (synth_crackle_burst(0.42, 22, 550.0, 4800.0, spread_exp=2.0), 0.72, 0.01),
        (lp_filter(resample_pitch(drop_leather, 0.62), 900.0, 2), 0.50, 0.02),
    ], 0.62)
    results.append(save_wav_16bit("weapons/sfx_heavy_slam_impact.wav", soft_clip(heavy_slam, 1.20), -16.5, -3.0, 45.0))

    # =========================================================================
    # 2. 核心动作反馈 (combat/)
    # =========================================================================
    # 轻命中：短促脆硬切入瞬态
    hit_light = mix_layers([
        (bp_filter(resample_pitch(knife_slice1, 1.28), 650.0, 6800.0, 2), 0.92, 0.0),
        (bp_filter(resample_pitch(chop, 1.32), 280.0, 3600.0, 2), 0.78, 0.0),
        (synth_sub_drop(0.10, 210.0, 82.0, decay=24.0), 0.42, 0.0),
        (hp_filter(metal_click, 2400.0, 2), 0.28, 0.0),
    ], 0.18)
    results.append(save_wav_16bit("combat/sfx_hit_light.wav", soft_clip(hit_light, 1.15), -18.0, -4.0, 22.0))

    # 重命中：沉重扎实打击 + 脆硬甲壳切割
    hit_heavy = mix_layers([
        (resample_pitch(chop, 0.86), 1.05, 0.0),
        (bp_filter(resample_pitch(knife_slice2, 0.92), 480.0, 6200.0, 2), 0.75, 0.0),
        (synth_sub_drop(0.20, 180.0, 56.0, decay=13.0), 0.75, 0.0),
        (hp_filter(resample_pitch(metal_latch, 1.15), 1400.0, 2), 0.45, 0.0),
    ], 0.28)
    results.append(save_wav_16bit("combat/sfx_hit_heavy.wav", soft_clip(hit_heavy, 1.20), -17.0, -3.2, 28.0))

    # F 弹反（方案 A·剑锋映星）：去刺耳兵刃交锋起音(90ms) + 白金星辉晶碎和弦与清亮余韵
    deflect_ring = synth_metallic_ring(
        0.92, 1180.0,
        [(1.0, 0.80, 0.95), (1.502, 0.58, 1.15), (2.318, 0.46, 1.35), (3.19, 0.34, 1.65), (4.62, 0.20, 2.1)],
        decay_base=3.8, fm_depth=2.0
    )
    deflect_shimmer = synth_metallic_ring(
        0.78, 2460.0,
        [(1.0, 0.40, 1.1), (1.618, 0.28, 1.45), (2.74, 0.16, 2.0)],
        decay_base=4.2, fm_depth=1.0
    )
    deflect_metal_raw = mix_layers([
        (hp_filter(resample_pitch(metal_pot1, 1.48), 950.0, 2), 0.82, 0.0),
        (hp_filter(resample_pitch(metal_pot2, 1.82), 1450.0, 2), 0.60, 0.002),
        (hp_filter(resample_pitch(draw_knife2, 1.35), 1800.0, 2), 0.52, 0.0),
        (deflect_ring, 0.72, 0.0),
        (deflect_shimmer, 0.38, 0.004),
        (synth_sub_drop(0.12, 175.0, 68.0, decay=20.0), 0.48, 0.0),
    ], 0.96)
    b_n1, a_n1 = signal.iirnotch(2550.0 / (SR * 0.5), 1.8)
    b_n2, a_n2 = signal.iirnotch(3850.0 / (SR * 0.5), 1.8)
    metal_clean = lp_filter(signal.lfilter(b_n2, a_n2, signal.lfilter(b_n1, a_n1, deflect_metal_raw)).astype(np.float32), 4800.0, 2)
    t_metal = np.arange(metal_clean.size, dtype=np.float32) / SR
    metal_snap = metal_clean * np.exp(-t_metal * 16.0)

    t_crys = np.linspace(0.0, 0.72, int(SR * 0.72), dtype=np.float32)
    astral_chord = np.zeros_like(t_crys)
    for freq_hz, amp_v, dec_v in [(659.25, 0.45, 5.5), (987.77, 0.38, 6.2), (1318.51, 0.28, 7.0), (1975.53, 0.15, 9.5)]:
        astral_chord += np.sin(2.0 * np.pi * freq_hz * t_crys) * amp_v * (1.0 - np.exp(-t_crys * 340.0)) * np.exp(-t_crys * dec_v)
    astral_air = bp_filter(RNG.standard_normal(int(SR * 0.18)).astype(np.float32), 700.0, 3200.0, 2)
    t_air = np.linspace(0.0, 0.18, astral_air.size, dtype=np.float32)
    astral_air *= (1.0 - np.exp(-t_air * 260.0)) * np.exp(-t_air * 18.0)
    astral_crystal = mix_layers([
        (synth_sub_drop(0.15, 190.0, 72.0, decay=18.0), 0.65, 0.0),
        (astral_chord.astype(np.float32), 0.72, 0.0),
        (lp_filter(bp_filter(resample_pitch(magic_cure1, 1.18), 650.0, 4200.0, 2), 4300.0, 2), 0.62, 0.0),
        (lp_filter(bp_filter(resample_pitch(magic_cure4, 1.05), 800.0, 4400.0, 2), 4400.0, 2), 0.42, 0.025),
        (astral_air.astype(np.float32), 0.28, 0.0),
    ], 0.78)
    deflect_gold = mix_layers([
        (metal_snap, 0.72, 0.0),
        (astral_crystal, 0.88, 0.008),
        (synth_sub_drop(0.16, 178.0, 66.0, decay=16.0), 0.42, 0.0),
    ], 0.80)
    results.append(save_wav_16bit("combat/sfx_deflect_gold.wav", soft_clip(deflect_gold, 1.06), -17.2, -3.0, 75.0))

    # 右键定向分身闪避（保留资产，响度对齐）
    dodge_clone = mix_layers([
        (bp_filter(resample_pitch(cloth1, 1.25), 550.0, 6000.0, 2), 0.88, 0.0),
        (bp_filter(resample_pitch(cloth2, 1.12), 450.0, 5200.0, 2), 0.55, 0.02),
        (bp_filter(resample_pitch(swish_3, 1.28), 650.0, 5800.0, 2), 0.72, 0.0),
        (synth_noise_whoosh(0.24, 950.0, 5400.0, 0.18), 0.42, 0.0),
    ], 0.30)
    results.append(save_wav_16bit("combat/sfx_dodge_clone.wav", dodge_clone, -18.5, -4.0, 32.0))

    # 附魔全流程魔法音效组（纯空灵法阵/灵气星辉，彻底去除打铁与金属碰撞声）
    # 1) 阶段 1 沉幕开启：深沉玄秘的灵气汇聚与轻柔星辉掀幕
    enchant_open = mix_layers([
        (bp_filter(resample_pitch(magic_teleport, 0.86), 220.0, 4200.0, 2), 0.82, 0.0),
        (bp_filter(magic_3, 1100.0, 8200.0, 2), 0.52, 0.04),
        (synth_noise_whoosh(0.55, 220.0, 1500.0, 0.28), 0.35, 0.0),
    ], 0.86)
    results.append(save_wav_16bit("combat/sfx_enchant_open.wav", soft_clip(enchant_open, 1.05), -19.5, -4.5, 90.0))

    # 2) 阶段 2/3 卡片悬停轻触：干净温润寒玉单点微振 + 极轻拂袖声（无颤音、无长泛音拖尾）
    t_hover = np.linspace(0.0, 0.16, int(SR * 0.16), dtype=np.float32)
    jade_body = np.sin(2.0 * np.pi * 587.33 * t_hover) * (1.0 - np.exp(-t_hover * 160.0)) * np.exp(-t_hover * 16.0)
    pluck_n = min(int(SR * 0.010), t_hover.size)
    pn = bp_filter(RNG.standard_normal(pluck_n).astype(np.float32), 646.0, 1762.0, 2)
    pn *= np.exp(-np.linspace(0.0, 6.0, pluck_n, dtype=np.float32))
    jade_body[:pluck_n] += pn * 0.12
    silk_brush = bp_filter(resample_pitch(cloth1, 1.15), 420.0, 2400.0, 2)[:int(SR * 0.10)]
    enchant_hover = mix_layers([
        (jade_body.astype(np.float32), 0.78, 0.0),
        (silk_brush, 0.28, 0.0),
    ], 0.18)
    results.append(save_wav_16bit("combat/sfx_enchant_hover.wav", enchant_hover, -21.0, -5.5, 40.0))

    # 3) 阶段 3 选中灵石飞升：清澈上扬的聚灵魔法能量升腾
    enchant_select = mix_layers([
        (bp_filter(resample_pitch(magic_2, 1.10), 300.0, 8800.0, 2), 0.88, 0.0),
        (bp_filter(resample_pitch(magic_cure4, 1.06), 650.0, 9200.0, 2), 0.62, 0.03),
        (synth_noise_whoosh(0.42, 460.0, 4200.0, 0.24), 0.30, 0.0),
    ], 0.64)
    results.append(save_wav_16bit("combat/sfx_enchant_select.wav", soft_clip(enchant_select, 1.06), -18.5, -4.0, 75.0))

    # 4) 阶段 4 附魔灌注嵌合成型：华丽玄幻法阵共鸣 + 晶莹星辉和弦尾韵（零金属打铁声）
    enchant_apply = mix_layers([
        (bp_filter(magic_1, 220.0, 9600.0, 2), 0.92, 0.0),
        (bp_filter(magic_cure1, 420.0, 9800.0, 2), 0.68, 0.02),
        (hp_filter(magic_btn, 1050.0, 2)[:int(SR * 1.02)], 0.44, 0.05),
        (synth_sub_drop(0.32, 130.0, 52.0, decay=8.5), 0.36, 0.0),
    ], 1.15)
    results.append(save_wav_16bit("combat/sfx_enchant_apply.wav", soft_clip(enchant_apply, 1.08), -17.5, -3.5, 110.0))

    # =========================================================================
    # 3. 四属性叠加皮肤 (elements/) — 去除沉闷低频，突出清脆/干爽元素质感
    # =========================================================================
    # 火：施放火焰呼啸 + 火星脆响
    fire_cast = mix_layers([
        (synth_noise_whoosh(0.42, 320.0, 3200.0, 0.16), 0.95, 0.0),
        (bp_filter(resample_pitch(swish_9, 0.95), 260.0, 2800.0, 2), 0.58, 0.0),
        (synth_crackle_burst(0.40, 26, 2200.0, 8800.0, spread_exp=1.6), 0.85, 0.008),
    ], 0.44)
    results.append(save_wav_16bit("elements/sfx_elem_fire_cast.wav", soft_clip(fire_cast, 1.15), -17.5, -3.5, 40.0))

    # 火：命中爆燃瞬态 + 火星噼啪
    fire_hit = mix_layers([
        (synth_noise_whoosh(0.30, 320.0, 3600.0, 0.10), 0.90, 0.0),
        (synth_crackle_burst(0.32, 30, 2500.0, 9600.0, spread_exp=1.8), 0.95, 0.0),
        (synth_sub_drop(0.16, 160.0, 62.0, decay=14.0), 0.45, 0.0),
    ], 0.34)
    results.append(save_wav_16bit("elements/sfx_elem_fire_hit.wav", soft_clip(fire_hit, 1.18), -17.0, -3.2, 32.0))

    # 雷：施放高压电弧劈啪
    lightning_cast = mix_layers([
        (synth_lightning_arc(0.38, snap_count=20), 1.0, 0.0),
    ], 0.40)
    results.append(save_wav_16bit("elements/sfx_elem_lightning_cast.wav", soft_clip(lightning_cast, 1.18), -17.5, -3.5, 32.0))

    # 雷：命中瞬态电击
    lightning_hit = mix_layers([
        (synth_lightning_arc(0.26, snap_count=16), 1.05, 0.0),
        (hp_filter(metal_click, 2800.0, 2), 0.45, 0.0),
    ], 0.28)
    results.append(save_wav_16bit("elements/sfx_elem_lightning_hit.wav", soft_clip(lightning_hit, 1.20), -17.0, -3.2, 28.0))

    # 冰：施放冷冽冰晶凝结脆响（固态高频，绝不偏水泡）
    ice_cast = mix_layers([
        (synth_ice_shatter(0.38, shard_count=22, bright=1.12), 0.95, 0.0),
        (hp_filter(resample_pitch(metal_click, 1.75), 3000.0, 2), 0.42, 0.0),
        (synth_noise_whoosh(0.30, 3200.0, 10500.0, 0.14), 0.45, 0.0),
    ], 0.40)
    results.append(save_wav_16bit("elements/sfx_elem_ice_cast.wav", ice_cast, -17.5, -3.5, 35.0))

    # 冰：命中固态碎冰碴声
    ice_hit = mix_layers([
        (synth_ice_shatter(0.32, shard_count=28, bright=1.02), 1.05, 0.0),
        (hp_filter(resample_pitch(chop, 1.55), 1400.0, 2), 0.36, 0.0),
    ], 0.34)
    results.append(save_wav_16bit("elements/sfx_elem_ice_hit.wav", soft_clip(ice_hit, 1.12), -17.0, -3.2, 30.0))

    # 玄墨：施放湿润宣纸狂草泼墨扫刷（干爽不沉闷）
    ink_cast = mix_layers([
        (bp_filter(resample_pitch(book_flip1, 0.94), 480.0, 5600.0, 2), 1.0, 0.0),
        (bp_filter(resample_pitch(cloth1, 0.90), 380.0, 4200.0, 2), 0.80, 0.01),
        (synth_noise_whoosh(0.38, 420.0, 3600.0, 0.20), 0.65, 0.0),
    ], 0.42)
    results.append(save_wav_16bit("elements/sfx_elem_ink_cast.wav", ink_cast, -17.5, -3.5, 36.0))

    # 玄墨：命中湿润扫刷泼墨 + 克制墨韵回响
    ink_hit = mix_layers([
        (bp_filter(resample_pitch(book_flip2, 0.98), 460.0, 5800.0, 2), 0.95, 0.0),
        (bp_filter(resample_pitch(drop_leather, 0.86), 240.0, 1800.0, 2), 0.72, 0.0),
        (synth_crackle_burst(0.22, 16, 1000.0, 4600.0, spread_exp=1.8), 0.48, 0.005),
    ], 0.30)
    results.append(save_wav_16bit("elements/sfx_elem_ink_hit.wav", soft_clip(ink_hit, 1.15), -17.0, -3.2, 30.0))

    # =========================================================================
    # 4. 6 组元素共鸣专属大爆发 (resonances/) — 统一 RMS -16.0dB，扎实不炸耳
    # =========================================================================
    # 1) 爆雷共鸣 (fire_lightning)
    res_fl = mix_layers([
        (synth_lightning_arc(0.55, snap_count=28), 1.05, 0.0),
        (synth_sub_drop(0.88, 165.0, 34.0, decay=4.0), 1.15, 0.0),
        (synth_noise_whoosh(0.84, 160.0, 2600.0, 0.14), 0.92, 0.02),
        (lp_filter(resample_pitch(door_close, 0.58), 1200.0, 2), 0.80, 0.0),
        (synth_crackle_burst(0.80, 36, 1800.0, 9200.0, spread_exp=1.7), 0.75, 0.04),
    ], 0.98)
    results.append(save_wav_16bit("resonances/sfx_res_fire_lightning.wav", soft_clip(res_fl, 1.25), -16.0, -2.5, 75.0))

    # 2) 炽霜共鸣 (ice_fire)
    steam_hiss = synth_noise_whoosh(0.88, 2200.0, 11500.0, 0.10)
    res_if = mix_layers([
        (synth_sub_drop(0.62, 175.0, 38.0, decay=5.4), 1.15, 0.0),
        (lp_filter(resample_pitch(door_close, 0.62), 1100.0, 2), 0.78, 0.0),
        (synth_ice_shatter(0.36, shard_count=20, bright=1.08), 0.62, 0.0),
        (steam_hiss, 1.02, 0.03),
        (synth_noise_whoosh(0.64, 380.0, 2800.0, 0.15), 0.62, 0.02),
    ], 0.96)
    results.append(save_wav_16bit("resonances/sfx_res_ice_fire.wav", soft_clip(res_if, 1.22), -16.0, -2.5, 70.0))

    # 3) 寒雷共鸣 (ice_lightning)
    res_il = mix_layers([
        (synth_lightning_arc(0.46, snap_count=24), 0.95, 0.0),
        (synth_sub_drop(0.68, 155.0, 36.0, decay=4.8), 1.08, 0.0),
        (synth_ice_shatter(0.78, shard_count=46, bright=1.04), 1.15, 0.015),
        (hp_filter(resample_pitch(metal_pot1, 1.95), 2200.0, 2), 0.35, 0.0),
    ], 0.90)
    results.append(save_wav_16bit("resonances/sfx_res_ice_lightning.wav", soft_clip(res_il, 1.20), -16.0, -2.5, 65.0))

    # 4a) 寒江雪一段 (ice_ink_freeze)
    res_ii_freeze = mix_layers([
        (synth_sub_drop(0.42, 95.0, 42.0, decay=5.2), 0.92, 0.0),
        (synth_ice_shatter(0.34, shard_count=18, bright=1.18), 0.82, 0.0),
        (bp_filter(resample_pitch(book_flip1, 0.78), 340.0, 4000.0, 2), 0.68, 0.0),
        (synth_metallic_ring(0.40, 420.0, [(1.0, 0.48, 1.0), (1.498, 0.28, 1.4)], decay_base=5.2, fm_depth=0.8), 0.34, 0.0),
    ], 0.45)
    results.append(save_wav_16bit("resonances/sfx_res_ice_ink_freeze.wav", soft_clip(res_ii_freeze, 1.15), -16.8, -3.0, 45.0))

    # 4b) 寒江雪二段 (ice_ink_shatter)
    res_ii_shatter = mix_layers([
        (synth_sub_drop(0.64, 168.0, 34.0, decay=5.0), 1.12, 0.0),
        (synth_ice_shatter(0.72, shard_count=42, bright=1.06), 1.12, 0.0),
        (bp_filter(resample_pitch(book_flip2, 0.82), 340.0, 4800.0, 2), 0.85, 0.0),
        (bp_filter(resample_pitch(cloth2, 0.80), 280.0, 3800.0, 2), 0.70, 0.02),
        (resample_pitch(chop, 0.78), 0.62, 0.0),
    ], 0.82)
    results.append(save_wav_16bit("resonances/sfx_res_ice_ink_shatter.wav", soft_clip(res_ii_shatter, 1.22), -16.0, -2.5, 60.0))

    # 5) 焚墨共鸣 (fire_ink)
    res_fi = mix_layers([
        (synth_sub_drop(0.82, 152.0, 34.0, decay=4.2), 1.15, 0.0),
        (lp_filter(resample_pitch(door_close, 0.60), 1200.0, 2), 0.85, 0.0),
        (bp_filter(resample_pitch(book_flip1, 0.84), 440.0, 5600.0, 2), 0.85, 0.01),
        (synth_noise_whoosh(0.80, 260.0, 3600.0, 0.16), 0.90, 0.02),
        (synth_crackle_burst(0.76, 42, 2000.0, 9500.0, spread_exp=1.5), 0.92, 0.02),
    ], 0.90)
    results.append(save_wav_16bit("resonances/sfx_res_fire_ink.wav", soft_clip(res_fi, 1.25), -16.0, -2.5, 70.0))

    # 6) 墨雷共鸣 (lightning_ink)
    res_li = mix_layers([
        (synth_sub_drop(0.80, 160.0, 34.0, decay=4.4), 1.15, 0.0),
        (synth_lightning_arc(0.45, snap_count=22), 1.0, 0.0),
        (bp_filter(resample_pitch(swish_6, 1.18), 550.0, 6800.0, 2), 0.90, 0.04),
        (bp_filter(resample_pitch(book_flip2, 0.88), 400.0, 5400.0, 2), 0.78, 0.04),
        (synth_lightning_arc(0.40, snap_count=16), 0.70, 0.22),
    ], 0.90)
    results.append(save_wav_16bit("resonances/sfx_res_lightning_ink.wav", soft_clip(res_li, 1.22), -16.0, -2.5, 70.0))

    print(f"Generated {len(results)} modular combat WAV files in {OUT_DIR}:")
    max_lead = 0.0
    for rel, dur_ms, lead_ms, rms_db, pk_db in results:
        max_lead = max(max_lead, lead_ms)
        print(f"  {rel:42s} | {dur_ms:6.1f} ms | lead={lead_ms:4.2f} ms | rms={rms_db:6.2f} dB | peak={pk_db:5.2f} dB")
    print(f"Max leading silence: {max_lead:.2f} ms (requirement: < 5.0 ms)")
    assert max_lead < 5.0, f"Leading silence exceeded 5ms: {max_lead:.2f}ms"


if __name__ == "__main__":
    build_all()
