#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Loopbound 序列帧真火 + 暗烟 + 地面龟裂焦痕 VFX 贴图程序化生成器。
优先使用 numpy + PIL 高速矢量化生成；若缺少 numpy 则自动回退至纯 Python + PIL。

生成产物（输出至 Loopbound/assets/vfx/fire/）：
1. fire_flipbook_6x6.png      (1536x1536, 6x6 共 36 帧, 每帧 256x256, RGBA)
2. fire_smoke_puff.png        (256x256, RGBA)
3. scorch_decal_albedo.png    (512x512, RGBA)
4. scorch_decal_emission.png  (512x512, RGBA, 与 albedo 逐像素对齐)

所有产物及序列帧每个独立格子的最外圈 4 像素严格 alpha == 0，彻底杜绝图集边缘黑线/方块穿帮。
"""

import math
import os
import sys
from pathlib import Path

try:
    import numpy as np
    HAS_NUMPY = True
except ImportError:
    np = None
    HAS_NUMPY = False

try:
    from PIL import Image
except ImportError as exc:
    raise RuntimeError("需要安装 Pillow (PIL) 才能写出 PNG 贴图: %s" % exc)


SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent
OUT_DIR = PROJECT_ROOT / "assets" / "vfx" / "fire"


# ==============================================================================
# NumPy 高质量噪声与场函数（周期性/梯度值噪声、域扭曲 fBM、Voronoi 龟裂场）
# ==============================================================================

def _fade_np(t):
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


def _hash2d_np(ix, iy, seed):
    # 确定性无伪影 2D 整数哈希 -> [0, 1)
    with np.errstate(over="ignore"):
        h = (ix.astype(np.uint32) * np.uint32(374761393)
             + iy.astype(np.uint32) * np.uint32(668265263)
             + np.uint32(seed & 0xFFFFFFFF) * np.uint32(1442695041))
        h = (h ^ (h >> np.uint32(13))) * np.uint32(1274126177)
        h = h ^ (h >> np.uint32(16))
    return (h.astype(np.float32) / 4294967296.0)


def _hash3d_np(ix, iy, iz, seed):
    with np.errstate(over="ignore"):
        h = (ix.astype(np.uint32) * np.uint32(374761393)
             + iy.astype(np.uint32) * np.uint32(668265263)
             + iz.astype(np.uint32) * np.uint32(2147483647)
             + np.uint32(seed & 0xFFFFFFFF) * np.uint32(1442695041))
        h = (h ^ (h >> np.uint32(13))) * np.uint32(1274126177)
        h = h ^ (h >> np.uint32(16))
    return (h.astype(np.float32) / 4294967296.0)


def value_noise_2d_np(x, y, seed=101):
    ix = np.floor(x).astype(np.int32)
    iy = np.floor(y).astype(np.int32)
    fx = x - ix
    fy = y - iy
    ux = _fade_np(fx)
    uy = _fade_np(fy)

    n00 = _hash2d_np(ix, iy, seed)
    n10 = _hash2d_np(ix + 1, iy, seed)
    n01 = _hash2d_np(ix, iy + 1, seed)
    n11 = _hash2d_np(ix + 1, iy + 1, seed)

    nx0 = n00 + (n10 - n00) * ux
    nx1 = n01 + (n11 - n01) * ux
    return nx0 + (nx1 - nx0) * uy


def value_noise_3d_np(x, y, z, seed=307):
    ix = np.floor(x).astype(np.int32)
    iy = np.floor(y).astype(np.int32)
    iz = np.floor(z).astype(np.int32)
    fx = x - ix
    fy = y - iy
    fz = z - iz
    ux = _fade_np(fx)
    uy = _fade_np(fy)
    uz = _fade_np(fz)

    c000 = _hash3d_np(ix, iy, iz, seed)
    c100 = _hash3d_np(ix + 1, iy, iz, seed)
    c010 = _hash3d_np(ix, iy + 1, iz, seed)
    c110 = _hash3d_np(ix + 1, iy + 1, iz, seed)
    c001 = _hash3d_np(ix, iy, iz + 1, seed)
    c101 = _hash3d_np(ix + 1, iy, iz + 1, seed)
    c011 = _hash3d_np(ix, iy + 1, iz + 1, seed)
    c111 = _hash3d_np(ix + 1, iy + 1, iz + 1, seed)

    x00 = c000 + (c100 - c000) * ux
    x10 = c010 + (c110 - c010) * ux
    x01 = c001 + (c101 - c001) * ux
    x11 = c011 + (c111 - c011) * ux

    y0 = x00 + (x10 - x00) * uy
    y1 = x01 + (x11 - x01) * uy
    return y0 + (y1 - y0) * uz


def fbm_2d_np(x, y, octaves=4, lacunarity=2.05, gain=0.52, seed=101):
    val = np.zeros_like(x, dtype=np.float32)
    amp = 0.5
    freq = 1.0
    norm = 0.0
    for i in range(octaves):
        val += amp * value_noise_2d_np(x * freq, y * freq, seed + i * 97)
        norm += amp
        freq *= lacunarity
        amp *= gain
    return val / max(norm, 1e-6)


def fbm_3d_np(x, y, z, octaves=4, lacunarity=2.05, gain=0.52, seed=307):
    val = np.zeros_like(x, dtype=np.float32)
    amp = 0.5
    freq = 1.0
    norm = 0.0
    for i in range(octaves):
        val += amp * value_noise_3d_np(x * freq, y * freq, z * freq, seed + i * 131)
        norm += amp
        freq *= lacunarity
        amp *= gain
    return val / max(norm, 1e-6)


def smoothstep_np(edge0, edge1, x):
    t = np.clip((x - edge0) / np.maximum(edge1 - edge0, 1e-6), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def edge_border_mask_np(h, w, zero_margin=4, feather=10):
    """
    构造严格的边距衰减遮罩：
    - 距四边 < zero_margin 像素严格为 0.0（保证最外圈 4px alpha == 0）
    - zero_margin .. zero_margin+feather 之间平滑过渡至 1.0
    """
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dist_edge = np.minimum(np.minimum(xx, (w - 1) - xx), np.minimum(yy, (h - 1) - yy))
    mask = smoothstep_np(float(zero_margin), float(zero_margin + feather), dist_edge)
    mask[dist_edge < float(zero_margin)] = 0.0
    return mask


# ==============================================================================
# 1. 生成 fire_flipbook_6x6.png（1536x1536，6x6 共 36 帧，每帧 256x256）
# ==============================================================================

def generate_fire_flipbook_np(out_path: Path):
    grid = 6
    cell = 256
    atlas_size = grid * cell
    atlas = np.zeros((atlas_size, atlas_size, 4), dtype=np.uint8)

    # 局部网格坐标：x in [-1, 1], y_up in [0, 1]（0 = 底部, 1 = 顶部）
    ys, xs = np.mgrid[0:cell, 0:cell].astype(np.float32)
    nx = (xs + 0.5) / float(cell) * 2.0 - 1.0
    y_up = 1.0 - (ys + 0.5) / float(cell)
    border_mask = edge_border_mask_np(cell, cell, zero_margin=4, feather=14)

    # 黑体辐射色阶（白天亮石板地高对比优化）：
    # 暗焦赤红 #4D0802 -> 外缘浓烈暗赤红 #7A1104 -> 主体饱满炽橙 #FF6A10 -> 亮金黄 #FFB838 -> 中心极亮白金/明黄 #FFF5C8
    c_char = np.array([0x4D, 0x08, 0x02], dtype=np.float32) / 255.0
    c_deep = np.array([0x7A, 0x11, 0x04], dtype=np.float32) / 255.0
    c_orange = np.array([0xFF, 0x6A, 0x10], dtype=np.float32) / 255.0
    c_gold = np.array([0xFF, 0xC4, 0x42], dtype=np.float32) / 255.0
    c_core = np.array([0xFF, 0xF5, 0xC8], dtype=np.float32) / 255.0

    total_frames = grid * grid
    for frame_idx in range(total_frames):
        t = float(frame_idx) / float(total_frames - 1)  # 0.0 -> 1.0

        # 生命周期三阶段包络：
        # 前段 (0~8帧, t: 0.00~0.23): 底部急速燃起饱满火芯
        # 中段 (9~24帧, t: 0.25~0.69): 向上翻涌舔舐的不规则火舌 + 顶部撕裂游离火苗
        # 尾段 (25~35帧, t: 0.71~1.00): 火焰收细、断裂成向上飘散暗红余焰并平滑消散
        rise_in = float(np.clip(t / 0.20, 0.0, 1.0))
        rise_in = rise_in * rise_in * (3.0 - 2.0 * rise_in)
        tail_out = float(np.clip((t - 0.66) / 0.34, 0.0, 1.0))
        tail_out_s = tail_out * tail_out * (3.0 - 2.0 * tail_out)

        # 火焰主体高度与底端抬升（尾段脱离底部向上飘散）
        flame_top = 0.42 + 0.50 * rise_in + 0.06 * math.sin(t * math.pi)
        flame_base = 0.06 + 0.34 * (tail_out_s ** 1.35)
        flame_span = max(flame_top - flame_base, 0.16)
        v_norm = np.clip((y_up - flame_base) / flame_span, -0.35, 1.35)

        # 水平宽度随高度收窄，并在尾段收细
        width_scale = (0.48 + 0.16 * math.sin(min(t / 0.68, 1.0) * math.pi)) * (1.0 - 0.46 * tail_out_s)
        # 底部饱满圆润、中上部向上抽尖的泪滴/火舌剖面
        taper = np.power(np.clip(1.0 - np.clip(v_norm, 0.0, 1.0) * 0.88, 0.06, 1.0), 0.78)
        base_belly = 0.75 + 0.38 * smoothstep_np(0.0, 0.22, np.clip(v_norm, 0.0, 1.0))
        half_w = np.maximum(width_scale * taper * base_belly, 0.05)

        # 涡流摆动 + 向上浮力平流坐标（连续时间演化 z_t）
        adv_y = y_up * 3.1 - t * 4.9
        z_t = t * 2.65
        sway = (0.14 * math.sin(t * 7.8 + 0.4) + 0.07 * math.cos(t * 13.0)) * np.power(np.clip(y_up, 0.0, 1.0), 1.25)

        # 第一层大尺度域扭曲（驱动主火舌翻涌与左右舔舐）
        wx1 = fbm_3d_np(nx * 2.2 + 1.3, adv_y * 1.05, np.full_like(nx, z_t), octaves=3, seed=41) - 0.5
        wy1 = fbm_3d_np(nx * 2.2 + 5.7, adv_y * 1.05 + 2.9, np.full_like(nx, z_t + 1.7), octaves=3, seed=73) - 0.5

        warp_amp_x = (0.26 + 0.38 * np.clip(y_up, 0.0, 1.0)) * (0.82 + 0.45 * tail_out_s)
        warp_amp_y = 0.24 + 0.28 * np.clip(y_up, 0.0, 1.0)
        px = (nx - sway) + wx1 * warp_amp_x
        py = adv_y + wy1 * warp_amp_y

        # 第二层细尺度域扭曲（驱动边缘撕裂细节、尖锐火须与顶部游离火苗）
        wx2 = fbm_3d_np(px * 4.4 + 3.1, py * 1.9, np.full_like(nx, z_t * 1.55 + 0.8), octaves=4, seed=113) - 0.5
        turb_main = fbm_3d_np(px * 3.1 + wx2 * 0.65, py * 1.55 - wx2 * 0.35, np.full_like(nx, z_t * 1.35), octaves=4, seed=197)
        turb_fine = fbm_3d_np(px * 6.8 + wx2 * 0.9, py * 3.0, np.full_like(nx, z_t * 2.1 + 4.3), octaves=3, seed=281)

        # 火焰基础形状场（1.0 中心最厚 -> 0.0 外部）
        x_dist = np.abs(px + wx2 * (0.24 + 0.28 * np.clip(y_up, 0.0, 1.0))) / half_w
        radial_env = np.clip(1.0 - x_dist * x_dist, 0.0, 1.0)
        vert_bot = smoothstep_np(flame_base - 0.04, flame_base + 0.14, y_up)
        vert_top = 1.0 - smoothstep_np(flame_top - 0.36, flame_top + 0.05, y_up)
        base_shape = radial_env * vert_bot * vert_top

        # 用多层扭曲噪声侵蚀、拉扯火焰边缘，并在火焰内部刻出向上舔舐的火舌纹理
        tongue_boost = (turb_main * 0.62 + turb_fine * 0.38)
        erode_bias = 0.31 + 0.25 * np.clip(v_norm, 0.0, 1.0) + 0.36 * tail_out_s
        flame_density = base_shape * 1.32 + (tongue_boost - erode_bias) * (0.68 + 0.34 * base_shape)

        # 中段至尾段在顶部及两侧撕裂出零星游离向上飘散的独立小火苗（wisps）
        wisp_zone = smoothstep_np(0.36, 0.68, y_up) * (1.0 - smoothstep_np(0.86, 0.96, y_up)) * smoothstep_np(0.14, 0.30, t)
        wisp_x = np.exp(-((nx - sway * 1.25) / 0.46) ** 2)
        wisp_noise = fbm_3d_np(nx * 5.4 + wx1 * 1.6, (y_up * 4.8 - t * 8.6), np.full_like(nx, z_t * 1.9 + 9.2), octaves=3, seed=409)
        wisps = smoothstep_np(0.58, 0.76, wisp_noise) * wisp_zone * wisp_x * (1.0 - 0.48 * tail_out_s)
        flame_density = np.maximum(flame_density, wisps * 0.78)

        # 尾段（25~35帧）断裂并平滑消散至全透明
        end_fade = 1.0 - smoothstep_np(0.75, 1.0, t)
        if frame_idx == total_frames - 1:
            end_fade = 0.05  # 末帧极淡暗红余焰，平滑归零无跳变
        # 尾段用高频噪声做断裂效果
        breakup = smoothstep_np(0.16 + 0.62 * tail_out_s, 0.46 + 0.52 * tail_out_s, tongue_boost + base_shape * 0.38)
        flame_density = flame_density * (1.0 - tail_out_s * 0.72 + tail_out_s * 0.72 * breakup)

        # 最终柔边 Alpha 与温度场 heat
        raw_alpha = smoothstep_np(0.15, 0.56, flame_density) * end_fade
        alpha = np.clip(raw_alpha * border_mask, 0.0, 1.0)

        # 温度场：底部中心聚焦极亮白金芯，中上部由涡流纹理切出饱满炽橙与暗赤火舌，尾段冷却为暗红余焰
        core_bias = np.exp(-((px / (half_w * 0.42)) ** 2 + ((y_up - (flame_base + 0.14)) / 0.22) ** 2))
        internal_veins = np.power(np.clip(turb_fine * 0.65 + turb_main * 0.35, 0.0, 1.0), 1.35)
        heat = (
            np.clip(flame_density * 0.78, 0.0, 1.0) * (0.42 + 0.48 * internal_veins)
            + core_bias * (0.64 * (0.45 + 0.55 * rise_in) * (1.0 - 0.88 * tail_out_s))
            + (turb_fine - 0.45) * 0.34 * alpha
        )
        # 尾段强制降温，确保尾焰呈暗赤红余烬而非发白
        heat = np.clip(heat * (1.0 - 0.66 * tail_out_s), 0.0, 1.0)

        # 黑体辐射四段映射：深焦赤红 -> 浓烈暗赤红 -> 饱满炽橙 -> 明黄金 -> 极亮白金/明黄
        rgb = np.zeros((cell, cell, 3), dtype=np.float32)
        w1 = smoothstep_np(0.06, 0.28, heat)[..., None]
        w2 = smoothstep_np(0.26, 0.56, heat)[..., None]
        w3 = smoothstep_np(0.56, 0.80, heat)[..., None]
        w4 = smoothstep_np(0.80, 0.97, heat)[..., None]

        rgb = c_char * (1.0 - w1) + c_deep * w1
        rgb = rgb * (1.0 - w2) + c_orange * w2
        rgb = rgb * (1.0 - w3) + c_gold * w3
        rgb = rgb * (1.0 - w4) + c_core * w4

        # 边缘高对比压深（治好浅色石板地发糊发白）
        rim_band = smoothstep_np(0.02, 0.28, alpha) * (1.0 - smoothstep_np(0.30, 0.72, alpha))
        rgb = rgb * (1.0 - rim_band[..., None] * 0.46) + c_deep * (rim_band[..., None] * 0.46)

        # 严格清零最外圈 4 像素 Alpha，保证防溢边
        alpha[:4, :] = 0.0
        alpha[-4:, :] = 0.0
        alpha[:, :4] = 0.0
        alpha[:, -4:] = 0.0

        rgba = np.zeros((cell, cell, 4), dtype=np.uint8)
        rgba[..., :3] = np.clip(np.round(rgb * 255.0), 0, 255).astype(np.uint8)
        rgba[..., 3] = np.clip(np.round(alpha * 255.0), 0, 255).astype(np.uint8)

        row = frame_idx // grid
        col = frame_idx % grid
        atlas[row * cell:(row + 1) * cell, col * cell:(col + 1) * cell] = rgba

    Image.fromarray(atlas, mode="RGBA").save(out_path, optimize=True)


# ==============================================================================
# 2. 生成 fire_smoke_puff.png（256x256）
# ==============================================================================

def generate_fire_smoke_puff_np(out_path: Path):
    size = 256
    ys, xs = np.mgrid[0:size, 0:size].astype(np.float32)
    nx = (xs + 0.5) / float(size) * 2.0 - 1.0
    ny = (ys + 0.5) / float(size) * 2.0 - 1.0
    r = np.sqrt(nx * nx + ny * ny)
    border_mask = edge_border_mask_np(size, size, zero_margin=4, feather=16)

    # 域扭曲翻滚暗炭灰烟团
    wx = fbm_2d_np(nx * 2.3 + 4.1, ny * 2.3 + 1.7, octaves=4, seed=503) - 0.5
    wy = fbm_2d_np(nx * 2.3 + 9.2, ny * 2.3 + 6.4, octaves=4, seed=617) - 0.5
    puff_fbm = fbm_2d_np((nx + wx * 0.55) * 3.1, (ny + wy * 0.55) * 3.1, octaves=5, seed=733)
    billow = fbm_2d_np((nx - wx * 0.35) * 5.6 + 2.0, (ny + wy * 0.35) * 5.6 - 1.5, octaves=3, seed=821)

    radial = 1.0 - smoothstep_np(0.18, 0.90, r + (0.5 - puff_fbm) * 0.38)
    density = radial * (0.55 + 0.55 * puff_fbm) * (0.78 + 0.28 * billow)
    alpha = np.clip(smoothstep_np(0.06, 0.72, density) * border_mask, 0.0, 1.0)

    # 中心偏深灰 #262220，顶部/迎光侧微亮炭灰 #3B3532，底部/暗折偏深炭 #1A1716
    base_col = np.array([0x26, 0x22, 0x20], dtype=np.float32) / 255.0
    hi_col = np.array([0x3E, 0x38, 0x35], dtype=np.float32) / 255.0
    lo_col = np.array([0x18, 0x15, 0x14], dtype=np.float32) / 255.0

    shade = np.clip(0.50 + (-ny * 0.22) + (billow - 0.5) * 0.45 + (puff_fbm - 0.5) * 0.30, 0.0, 1.0)
    rgb = lo_col * (1.0 - smoothstep_np(0.0, 0.55, shade)[..., None]) + base_col * smoothstep_np(0.0, 0.55, shade)[..., None]
    hi_w = smoothstep_np(0.55, 1.0, shade)[..., None]
    rgb = rgb * (1.0 - hi_w) + hi_col * hi_w

    alpha[:4, :] = 0.0
    alpha[-4:, :] = 0.0
    alpha[:, :4] = 0.0
    alpha[:, -4:] = 0.0

    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    rgba[..., :3] = np.clip(np.round(rgb * 255.0), 0, 255).astype(np.uint8)
    rgba[..., 3] = np.clip(np.round(alpha * 255.0), 0, 255).astype(np.uint8)
    Image.fromarray(rgba, mode="RGBA").save(out_path, optimize=True)


# ==============================================================================
# 3 & 4. 联合生成逐像素对齐的 scorch_decal_albedo.png & scorch_decal_emission.png (512x512)
# ==============================================================================

def _voronoi_edge_distance_np(px, py, seed=911):
    """
    计算 2D Voronoi 网格中每个像素到最近特征点距离 F1 与次近距离 F2 的差值 (F2 - F1)，
    差值接近 0 处即为锋利自然的岩石龟裂深缝。
    """
    ix = np.floor(px).astype(np.int32)
    iy = np.floor(py).astype(np.int32)
    f1 = np.full_like(px, 1e6, dtype=np.float32)
    f2 = np.full_like(px, 1e6, dtype=np.float32)

    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cx = ix + dx
            cy = iy + dy
            jx = 0.14 + 0.72 * _hash2d_np(cx, cy, seed)
            jy = 0.14 + 0.72 * _hash2d_np(cx, cy, seed + 173)
            rx = (cx.astype(np.float32) + jx) - px
            ry = (cy.astype(np.float32) + jy) - py
            d = np.sqrt(rx * rx + ry * ry)
            less1 = d < f1
            f2 = np.where(less1, f1, np.minimum(f2, d))
            f1 = np.where(less1, d, f1)
    return f2 - f1, f1


def generate_scorch_decals_np(albedo_path: Path, emission_path: Path):
    size = 512
    ys, xs = np.mgrid[0:size, 0:size].astype(np.float32)
    nx = (xs + 0.5) / float(size) * 2.0 - 1.0
    ny = (ys + 0.5) / float(size) * 2.0 - 1.0
    r = np.sqrt(nx * nx + ny * ny)
    theta = np.arctan2(ny, nx)
    border_mask = edge_border_mask_np(size, size, zero_margin=4, feather=18)

    # 极坐标辐射状噪波（让爆心焦痕呈不规则喷溅放射感，彻底避免机械圆形）
    dir_x = np.cos(theta)
    dir_y = np.sin(theta)
    ray_noise = fbm_2d_np(dir_x * 2.6 + 3.1, dir_y * 2.6 + 1.4, octaves=4, seed=1013)
    ray_fine = fbm_2d_np(dir_x * 6.5 + 7.2, dir_y * 6.5 - 2.3, octaves=3, seed=1109)
    soot_fbm = fbm_2d_np(nx * 4.2 + 1.5, ny * 4.2 + 5.8, octaves=5, seed=1217)
    fine_grain = fbm_2d_np(nx * 14.0 - 3.2, ny * 14.0 + 2.7, octaves=3, seed=1301)

    # 不规则爆心半径（不同角度延展长度显著起伏，绝非正圆）
    irreg_r = r / (0.66 + 0.28 * ray_noise + 0.14 * (ray_fine - 0.5) + 0.16 * (soot_fbm - 0.5))

    # 域扭曲 Voronoi 龟裂场（粗主裂纹 + 细分支裂纹）
    warp_x = (fbm_2d_np(nx * 4.6 + 2.2, ny * 4.6 + 8.4, octaves=4, seed=1423) - 0.5) * 0.62
    warp_y = (fbm_2d_np(nx * 4.6 + 7.5, ny * 4.6 + 1.9, octaves=4, seed=1559) - 0.5) * 0.62

    # 主大裂纹网（靠近中心裂纹宽、向外渐收细）
    edge_major, _ = _voronoi_edge_distance_np(nx * 3.8 + warp_x + 4.0, ny * 3.8 + warp_y + 4.0, seed=1607)
    # 次级细碎裂纹网
    edge_minor, _ = _voronoi_edge_distance_np(nx * 7.6 + warp_x * 1.45 - 3.0, ny * 7.6 + warp_y * 1.45 + 2.5, seed=1741)

    # 辐射状主裂缝（由爆心向外劈裂的 7~9 道不规则锯齿裂隙）
    radial_crack_sig = np.abs(np.sin(theta * 4.5 + (soot_fbm - 0.5) * 2.4 + (ray_fine - 0.5) * 1.1))
    radial_crack_w = 0.055 * (1.0 - smoothstep_np(0.15, 0.92, irreg_r)) + 0.012
    radial_crack = (1.0 - smoothstep_np(0.0, radial_crack_w, radial_crack_sig)) * smoothstep_np(0.06, 0.18, r) * (1.0 - smoothstep_np(0.55, 0.98, irreg_r))

    # 裂纹宽度随距爆心距离衰减（中心深裂、边缘细裂）
    crack_zone_major = 1.0 - smoothstep_np(0.48, 0.96, irreg_r)
    crack_zone_minor = 1.0 - smoothstep_np(0.28, 0.78, irreg_r)

    major_w = 0.082 * (1.0 - 0.55 * np.clip(irreg_r, 0.0, 1.0))
    minor_w = 0.052 * (1.0 - 0.50 * np.clip(irreg_r, 0.0, 1.0))

    crack_major = (1.0 - smoothstep_np(0.008, major_w, edge_major)) * crack_zone_major
    crack_minor = (1.0 - smoothstep_np(0.006, minor_w, edge_minor)) * crack_zone_minor * 0.78
    crack_mask = np.clip(np.maximum(np.maximum(crack_major, crack_minor), radial_crack * 0.92), 0.0, 1.0)

    # 更细的熔岩裂芯（给 emission 打造极亮锐利深缝）
    crack_core = np.clip(
        np.maximum(
            (1.0 - smoothstep_np(0.004, major_w * 0.44, edge_major)) * crack_zone_major,
            np.maximum(
                (1.0 - smoothstep_np(0.004, minor_w * 0.40, edge_minor)) * crack_zone_minor * 0.80,
                (1.0 - smoothstep_np(0.0, radial_crack_w * 0.45, radial_crack_sig)) * smoothstep_np(0.06, 0.18, r) * (1.0 - smoothstep_np(0.52, 0.92, irreg_r))
            )
        ),
        0.0,
        1.0
    )

    # 爆心焦黑炭印与辐射烟熏 Alpha
    core_scorch = 1.0 - smoothstep_np(0.18, 0.62, irreg_r)
    outer_soot = (1.0 - smoothstep_np(0.45, 1.08, irreg_r)) * (0.48 + 0.52 * soot_fbm) * (0.72 + 0.28 * ray_fine)
    albedo_alpha = np.clip(np.maximum(core_scorch * 0.96, np.maximum(outer_soot * 0.86, crack_mask * 0.94)) * border_mask, 0.0, 1.0)

    # Albedo 颜色：深焦炭黑 #0F0C0B -> 焦褐灰 #27211E -> 裂纹焦深底 #070505（余温由 emission 叠加）
    c_pit = np.array([0x07, 0x05, 0x05], dtype=np.float32) / 255.0
    c_char = np.array([0x14, 0x10, 0x0F], dtype=np.float32) / 255.0
    c_ash = np.array([0x2B, 0x25, 0x22], dtype=np.float32) / 255.0

    ash_mix = smoothstep_np(0.24, 0.88, irreg_r)[..., None] * (0.65 + 0.35 * fine_grain[..., None])
    albedo_rgb = c_char * (1.0 - ash_mix) + c_ash * ash_mix
    # 裂缝处略微更焦黑，并给裂纹边缘极微弱暗赤焦色，使冷却后仍非常有质感
    albedo_rgb = albedo_rgb * (1.0 - crack_mask[..., None] * 0.68) + c_pit * (crack_mask[..., None] * 0.68)

    # Emission 遮罩：与 Albedo 逐像素对齐！
    # 仅中心爆点熔岩残痕 + 龟裂深缝发光，外围与炭灰区严格全黑 (#000000)
    center_ember = (1.0 - smoothstep_np(0.05, 0.34, irreg_r)) * (0.52 + 0.48 * soot_fbm) * (0.45 + 0.55 * crack_mask + 0.35 * (1.0 - smoothstep_np(0.0, 0.22, r)))
    # 远离中心处裂缝余温衰减
    crack_heat = crack_mask * (0.52 + 0.48 * (1.0 - smoothstep_np(0.10, 0.88, irreg_r))) * (0.65 + 0.35 * fine_grain)
    em_intensity = np.clip(np.maximum(crack_heat, center_ember * 0.82) * border_mask, 0.0, 1.0)
    # 清理极暗背景噪点，确保外围和炭灰区绝对纯黑
    em_intensity = np.where(em_intensity < 0.06, 0.0, smoothstep_np(0.06, 0.92, em_intensity))

    e_dark = np.array([0x9C, 0x18, 0x04], dtype=np.float32) / 255.0
    e_mid = np.array([0xFF, 0x5E, 0x0C], dtype=np.float32) / 255.0
    e_hot = np.array([0xFF, 0xE2, 0x7A], dtype=np.float32) / 255.0

    em_heat = np.clip(em_intensity * 0.72 + crack_core * 0.58 * (1.0 - 0.35 * np.clip(irreg_r, 0.0, 1.0)), 0.0, 1.0)
    ew1 = smoothstep_np(0.15, 0.58, em_heat)[..., None]
    ew2 = smoothstep_np(0.56, 0.94, em_heat)[..., None]
    em_rgb = e_dark * (1.0 - ew1) + e_mid * ew1
    em_rgb = em_rgb * (1.0 - ew2) + e_hot * ew2
    em_rgb = em_rgb * em_intensity[..., None]

    # 严格清零最外圈 4 像素
    albedo_alpha[:4, :] = 0.0
    albedo_alpha[-4:, :] = 0.0
    albedo_alpha[:, :4] = 0.0
    albedo_alpha[:, -4:] = 0.0

    em_alpha = np.clip(smoothstep_np(0.02, 0.45, em_intensity) * border_mask, 0.0, 1.0)
    em_alpha[:4, :] = 0.0
    em_alpha[-4:, :] = 0.0
    em_alpha[:, :4] = 0.0
    em_alpha[:, -4:] = 0.0
    em_rgb[:4, :, :] = 0.0
    em_rgb[-4:, :, :] = 0.0
    em_rgb[:, :4, :] = 0.0
    em_rgb[:, -4:, :] = 0.0

    albedo_rgba = np.zeros((size, size, 4), dtype=np.uint8)
    albedo_rgba[..., :3] = np.clip(np.round(albedo_rgb * 255.0), 0, 255).astype(np.uint8)
    albedo_rgba[..., 3] = np.clip(np.round(albedo_alpha * 255.0), 0, 255).astype(np.uint8)
    Image.fromarray(albedo_rgba, mode="RGBA").save(albedo_path, optimize=True)

    em_rgba = np.zeros((size, size, 4), dtype=np.uint8)
    em_rgba[..., :3] = np.clip(np.round(em_rgb * 255.0), 0, 255).astype(np.uint8)
    em_rgba[..., 3] = np.clip(np.round(em_alpha * 255.0), 0, 255).astype(np.uint8)
    Image.fromarray(em_rgba, mode="RGBA").save(emission_path, optimize=True)


# ==============================================================================
# 纯 Python + PIL 自动回退（缺少 numpy 时无缝降级）
# ==============================================================================

def _hash2_py(ix: int, iy: int, seed: int) -> float:
    h = ((ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF)
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h = (h ^ (h >> 16)) & 0xFFFFFFFF
    return float(h) / 4294967296.0


def _vnoise2_py(x: float, y: float, seed: int) -> float:
    ix = math.floor(x)
    iy = math.floor(y)
    fx = x - ix
    fy = y - iy
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    n00 = _hash2_py(ix, iy, seed)
    n10 = _hash2_py(ix + 1, iy, seed)
    n01 = _hash2_py(ix, iy + 1, seed)
    n11 = _hash2_py(ix + 1, iy + 1, seed)
    nx0 = n00 + (n10 - n00) * ux
    nx1 = n01 + (n11 - n01) * ux
    return nx0 + (nx1 - nx0) * uy


def _fbm2_py(x: float, y: float, seed: int) -> float:
    return (0.55 * _vnoise2_py(x, y, seed)
            + 0.30 * _vnoise2_py(x * 2.1, y * 2.1, seed + 53)
            + 0.15 * _vnoise2_py(x * 4.2, y * 4.2, seed + 109))


def _clamp01(v: float) -> float:
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def _ss_py(e0: float, e1: float, x: float) -> float:
    t = _clamp01((x - e0) / max(e1 - e0, 1e-6))
    return t * t * (3.0 - 2.0 * t)


def generate_all_fallback_py(out_dir: Path):
    # 轻量纯 Python 兜底，保证无 numpy 环境依然输出 4 张合规尺寸且外圈 4px 全透明的贴图
    # 1. fire_flipbook_6x6.png
    atlas = Image.new("RGBA", (1536, 1536), (0, 0, 0, 0))
    px_a = atlas.load()
    for fi in range(36):
        t = fi / 35.0
        row, col = fi // 6, fi % 6
        ox, oy = col * 256, row * 256
        end_fade = 1.0 - _ss_py(0.75, 1.0, t)
        for y in range(4, 252):
            y_up = 1.0 - (y + 0.5) / 256.0
            for x in range(4, 252):
                nx = (x + 0.5) / 256.0 * 2.0 - 1.0
                n = _fbm2_py(nx * 2.6, y_up * 3.0 - t * 4.5, 41)
                hw = max(0.08, 0.52 * (1.0 - y_up * 0.85))
                d = (1.0 - (nx / hw) ** 2) * _ss_py(0.05, 0.22, y_up) * (1.0 - _ss_py(0.55, 0.94, y_up)) + (n - 0.45) * 0.55
                bm = _ss_py(4.0, 14.0, float(min(x, 255 - x, y, 255 - y)))
                a = _clamp01(_ss_py(0.16, 0.60, d) * end_fade * bm)
                if a <= 0.002:
                    continue
                h = _clamp01(d * (1.0 - 0.5 * t))
                r = int(_clamp01(0.48 + 0.52 * _ss_py(0.1, 0.6, h)) * 255)
                g = int(_clamp01(0.07 + 0.89 * _ss_py(0.25, 0.92, h)) * 255)
                b = int(_clamp01(0.02 + 0.76 * _ss_py(0.68, 0.98, h)) * 255)
                px_a[ox + x, oy + y] = (r, g, b, int(a * 255))
    atlas.save(out_dir / "fire_flipbook_6x6.png", optimize=True)

    # 2. fire_smoke_puff.png
    smoke = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    px_s = smoke.load()
    for y in range(4, 252):
        ny = (y + 0.5) / 256.0 * 2.0 - 1.0
        for x in range(4, 252):
            nx = (x + 0.5) / 256.0 * 2.0 - 1.0
            r = math.hypot(nx, ny)
            n = _fbm2_py(nx * 3.0 + 2.0, ny * 3.0 + 3.0, 503)
            bm = _ss_py(4.0, 16.0, float(min(x, 255 - x, y, 255 - y)))
            a = _clamp01((1.0 - _ss_py(0.18, 0.90, r + (0.5 - n) * 0.35)) * bm)
            if a > 0.002:
                px_s[x, y] = (0x26, 0x22, 0x20, int(a * 255))
    smoke.save(out_dir / "fire_smoke_puff.png", optimize=True)

    # 3 & 4. scorch decals
    alb = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    emi = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    px_al, px_em = alb.load(), emi.load()
    for y in range(4, 508):
        ny = (y + 0.5) / 512.0 * 2.0 - 1.0
        for x in range(4, 508):
            nx = (x + 0.5) / 512.0 * 2.0 - 1.0
            r = math.hypot(nx, ny)
            n = _fbm2_py(nx * 4.5, ny * 4.5, 1217)
            bm = _ss_py(4.0, 18.0, float(min(x, 511 - x, y, 511 - y)))
            a = _clamp01((1.0 - _ss_py(0.25, 0.92, r + (0.5 - n) * 0.35)) * bm)
            crack = _ss_py(0.70, 0.85, abs(math.sin((nx * 5.0 + n * 2.0) * 3.14))) * (1.0 - _ss_py(0.2, 0.85, r))
            if a > 0.002:
                px_al[x, y] = (20, 16, 15, int(a * 255))
            ea = _clamp01(crack * bm)
            if ea > 0.05:
                px_em[x, y] = (255, int(110 + 110 * ea), int(16 + 70 * ea), int(ea * 255))
    alb.save(out_dir / "scorch_decal_albedo.png", optimize=True)
    emi.save(out_dir / "scorch_decal_emission.png", optimize=True)


# ==============================================================================
# 严格验收校验：尺寸 + 每格/整图最外圈 4 像素 alpha == 0 + Albedo/Emission 对齐
# ==============================================================================

def verify_border_zero(img: Image.Image, margin: int = 4, grid: int = 1) -> tuple:
    w, h = img.size
    cw, ch = w // grid, h // grid
    if HAS_NUMPY:
        arr = np.asarray(img, dtype=np.uint8)
        alpha = arr[..., 3]
        max_border_alpha = 0
        non_empty_cells = 0
        for gy in range(grid):
            for gx in range(grid):
                cell_a = alpha[gy * ch:(gy + 1) * ch, gx * cw:(gx + 1) * cw]
                if int(cell_a.max()) > 0:
                    non_empty_cells += 1
                top = int(cell_a[:margin, :].max())
                bot = int(cell_a[-margin:, :].max())
                lef = int(cell_a[:, :margin].max())
                rig = int(cell_a[:, -margin:].max())
                max_border_alpha = max(max_border_alpha, top, bot, lef, rig)
        return max_border_alpha == 0, max_border_alpha, non_empty_cells
    else:
        px = img.load()
        max_border_alpha = 0
        non_empty_cells = 0
        for gy in range(grid):
            for gx in range(grid):
                ox, oy = gx * cw, gy * ch
                has_px = False
                for y in range(ch):
                    for x in range(cw):
                        a = px[ox + x, oy + y][3]
                        if a > 0:
                            has_px = True
                        if x < margin or x >= cw - margin or y < margin or y >= ch - margin:
                            if a > max_border_alpha:
                                max_border_alpha = a
                if has_px:
                    non_empty_cells += 1
        return max_border_alpha == 0, max_border_alpha, non_empty_cells


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    print(f"[gen_fire_vfx_textures] Backend: {'numpy+PIL' if HAS_NUMPY else 'pure-Python+PIL'}")
    print(f"[gen_fire_vfx_textures] Output dir: {OUT_DIR}")

    flipbook_path = OUT_DIR / "fire_flipbook_6x6.png"
    smoke_path = OUT_DIR / "fire_smoke_puff.png"
    albedo_path = OUT_DIR / "scorch_decal_albedo.png"
    emission_path = OUT_DIR / "scorch_decal_emission.png"

    if HAS_NUMPY:
        generate_fire_flipbook_np(flipbook_path)
        generate_fire_smoke_puff_np(smoke_path)
        generate_scorch_decals_np(albedo_path, emission_path)
    else:
        generate_all_fallback_py(OUT_DIR)

    # 校验所有产物
    specs = [
        (flipbook_path, (1536, 1536), 6),
        (smoke_path, (256, 256), 1),
        (albedo_path, (512, 512), 1),
        (emission_path, (512, 512), 1),
    ]
    all_ok = True
    for path, exp_size, grid in specs:
        img = Image.open(path).convert("RGBA")
        size_ok = img.size == exp_size
        border_ok, max_ba, active_cells = verify_border_zero(img, margin=4, grid=grid)
        kb = path.stat().st_size / 1024.0
        status = "PASS" if (size_ok and border_ok and active_cells == grid * grid) else "FAIL"
        print(
            f"  [{status}] {path.name}: size={img.size} (expected {exp_size}), "
            f"border4px_max_alpha={max_ba}, active_cells={active_cells}/{grid * grid}, file={kb:.1f} KB"
        )
        if status != "PASS":
            all_ok = False

    # 额外校验 albedo 与 emission 逐像素尺寸和发光区域包含性
    if HAS_NUMPY:
        a_arr = np.asarray(Image.open(albedo_path).convert("RGBA"))
        e_arr = np.asarray(Image.open(emission_path).convert("RGBA"))
        em_lum = e_arr[..., :3].max(axis=2)
        em_active = em_lum > 16
        overlap_ratio = float((a_arr[..., 3][em_active] > 0).mean()) if em_active.any() else 0.0
        em_coverage = float(em_active.mean()) * 100.0
        print(f"  [ALIGN] scorch_decal albedo<->emission overlap={overlap_ratio * 100.0:.2f}%, emission_area={em_coverage:.2f}%")
        if overlap_ratio < 0.99 or em_coverage < 1.0 or em_coverage > 45.0:
            print("  [WARN] emission alignment or coverage out of expected range!")

    return 0 if all_ok else 1


if __name__ == "__main__":
    sys.exit(main())
