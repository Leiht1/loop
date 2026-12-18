#!/usr/bin/env python3
"""
Loopbound Nano Banana VFX 纹理轻量后处理脚本
职责边界：仅对 Nano Banana 生成的真实贴图做底噪钳制、边缘纯黑羽化、灰度转 Alpha 与尺寸缩放，
严禁从零绘制程序化图形。

用法示例：
  python Loopbound/tools/postprocess_nb_vfx.py \
    --fire-ribbon path/to/fire_ribbon_strip_raw.jpg \
    --fire-plume path/to/fire_burst_plume_raw.jpg \
    --lightning-02 path/to/lightning_bolt_02_raw.jpg \
    [--lightning-01 path/to/lightning_bolt_01_raw.jpg] \
    [--dark-smoke path/to/dark_smoke_wisp_raw.jpg]
"""

from __future__ import annotations

import argparse
from pathlib import Path
import math
from typing import Optional

from PIL import Image, ImageFilter, ImageOps


LUMA_NOISE_FLOOR: float = 14.0 / 255.0
LUMA_SOFT_KNEE: float = 24.0 / 255.0
CHARCOAL_RGB: tuple[int, int, int] = (0x1A, 0x17, 0x15)
DUST_LIGHT_RGB: tuple[int, int, int] = (0xD8, 0xDD, 0xE6)


def _smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge1 <= edge0:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def _edge_weight_1d(idx: int, length: int, margin_ratio: float) -> float:
    if margin_ratio <= 0.0 or length <= 1:
        return 1.0
    u = float(idx) / float(length - 1)
    left = _smoothstep(0.0, margin_ratio, u)
    right = _smoothstep(0.0, margin_ratio, 1.0 - u)
    return left * right


def _make_seamless_horizontal(img: Image.Image, blend_ratio: float = 0.08) -> Image.Image:
    """对横向流火贴图左右边界做轻微交叉融合，确保 -UV.x 滚动无接缝跳变。"""
    rgb = img.convert("RGB")
    w, h = rgb.size
    band = max(4, int(round(w * blend_ratio)))
    shifted = Image.new("RGB", (w, h))
    half = w // 2
    shifted.paste(rgb.crop((half, 0, w, h)), (0, 0))
    shifted.paste(rgb.crop((0, 0, half, h)), (w - half, 0))

    src_px = rgb.load()
    sh_px = shifted.load()
    out = Image.new("RGB", (w, h))
    out_px = out.load()
    # 将原图接缝平移到中心后，在中心 +/- band 范围内与原图平滑交叉过渡，再平移回原始布局
    center = w - half
    for y in range(h):
        for x in range(w):
            dist = abs(x - center)
            if dist < band:
                # dist=0 时完全取 src（避开 shifted 中心接缝），dist=band 时完全取 shifted
                t = _smoothstep(0.0, float(band), float(dist))
                r0, g0, b0 = src_px[x, y]
                r1, g1, b1 = sh_px[x, y]
                out_px[x, y] = (
                    int(round(r0 * (1.0 - t) + r1 * t)),
                    int(round(g0 * (1.0 - t) + g1 * t)),
                    int(round(b0 * (1.0 - t) + b1 * t)),
                )
            else:
                out_px[x, y] = sh_px[x, y]
    return out


def _make_seamless_vertical(img: Image.Image, blend_ratio: float = 0.10) -> Image.Image:
    """对纵向高压电浆雷柱贴图上下边界做平滑交叉融合，确保 UV.y 高速向下滚动零接缝。"""
    rgb = img.convert("RGB")
    w, h = rgb.size
    band = max(8, int(round(h * blend_ratio)))
    half = h // 2
    shifted = Image.new("RGB", (w, h))
    shifted.paste(rgb.crop((0, half, w, h)), (0, 0))
    shifted.paste(rgb.crop((0, 0, w, half)), (0, h - half))

    src_px = rgb.load()
    sh_px = shifted.load()
    out = Image.new("RGB", (w, h))
    out_px = out.load()
    center = h - half
    for y in range(h):
        dist = abs(y - center)
        if dist < band:
            t = _smoothstep(0.0, float(band), float(dist))
            for x in range(w):
                r0, g0, b0 = src_px[x, y]
                r1, g1, b1 = sh_px[x, y]
                out_px[x, y] = (
                    int(round(r0 * (1.0 - t) + r1 * t)),
                    int(round(g0 * (1.0 - t) + g1 * t)),
                    int(round(b0 * (1.0 - t) + b1 * t)),
                )
        else:
            for x in range(w):
                out_px[x, y] = sh_px[x, y]
    return out


def _process_thor_column_seamless(
    img: Image.Image,
    target_size: tuple[int, int] = (1024, 1024),
    feather_x: float = 0.12,
    noise_floor: float = LUMA_NOISE_FLOOR,
    soft_knee: float = 26.0 / 255.0,
) -> Image.Image:
    """
    针对雷神单道贯顶 3D 垂直雷柱贴图（thor_lightning_column_seamless.png）的轻量后处理：
    - 纵向无缝交叉融合，保证 UV.y 高速自上而下滚动绝无横切接缝
    - 清除 <14/255 灰底噪，左右边缘纯黑羽化归零
    - 严格零紫（非纯白高光芯区强制 R <= G，仅保留深钴蓝 #0A46D6 -> 电天蓝 #57C4FF -> 纯白芯）
    """
    resized = img.convert("RGB").resize(target_size, Image.Resampling.LANCZOS)
    seamless = _make_seamless_vertical(resized, blend_ratio=0.10)
    w, h = seamless.size
    px = seamless.load()
    wx = [_edge_weight_1d(x, w, feather_x) for x in range(w)]

    for y in range(h):
        for x in range(w):
            if x == 0 or x == w - 1:
                px[x, y] = (0, 0, 0)
                continue
            r, g, b = px[x, y]
            # 严格零紫防线
            if r > g and b > g:
                if g >= 225 and b >= 235:
                    r = min(r, g + 1)
                else:
                    r = g
            peak = max(r, g, b) / 255.0
            luma = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            energy = max(luma, peak * 0.80)
            if energy < noise_floor:
                px[x, y] = (0, 0, 0)
                continue
            denoise_gain = _smoothstep(noise_floor, soft_knee, energy)
            gain = denoise_gain * wx[x]
            if gain <= 0.002:
                px[x, y] = (0, 0, 0)
                continue
            nr = max(0, min(255, int(round(r * gain))))
            ng = max(0, min(255, int(round(g * gain))))
            nb = max(0, min(255, int(round(b * gain))))
            if nr > ng + 1 and nb > ng + 1:
                nr = ng
            px[x, y] = (nr, ng, nb)
    return seamless


def _process_thor_bolt_9x16(
    img: Image.Image,
    target_size: tuple[int, int] = (576, 1024),
    feather_x: float = 0.10,
    noise_floor: float = LUMA_NOISE_FLOOR,
    soft_knee: float = 26.0 / 255.0,
) -> Image.Image:
    """
    针对 9:16 竖向大折角主雷纹理（thor_bolt_01/02/03.png）的轻量后处理：
    - 严格保留 Nano Banana 原图的大折角粗细变化主雷与 1/8 极细发丝电弧
    - 清除 <14/255 灰底噪并平滑钳制至 #000000
    - 仅羽化左右边缘（feather_x=0.10，最左/最右列强制纯黑），保持天顶与触地点上下贯通
    - 严格零紫（非纯白高光芯区强制 R <= G，仅保留深钴蓝 -> 电天蓝 -> 纯白芯）
    """
    resized = img.convert("RGB").resize(target_size, Image.Resampling.LANCZOS)
    w, h = resized.size
    px = resized.load()
    wx = [_edge_weight_1d(x, w, feather_x) for x in range(w)]

    for y in range(h):
        for x in range(w):
            if x == 0 or x == w - 1:
                px[x, y] = (0, 0, 0)
                continue
            r, g, b = px[x, y]
            if r > g and b > g:
                if g >= 225 and b >= 235:
                    r = min(r, g + 1)
                else:
                    r = g
            peak = max(r, g, b) / 255.0
            luma = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            energy = max(luma, peak * 0.80)
            if energy < noise_floor:
                px[x, y] = (0, 0, 0)
                continue
            denoise_gain = _smoothstep(noise_floor, soft_knee, energy)
            gain = denoise_gain * wx[x]
            if gain <= 0.002:
                px[x, y] = (0, 0, 0)
                continue
            nr = max(0, min(255, int(round(r * gain))))
            ng = max(0, min(255, int(round(g * gain))))
            nb = max(0, min(255, int(round(b * gain))))
            if nr > ng + 1 and nb > ng + 1:
                nr = ng
            px[x, y] = (nr, ng, nb)
    return resized


def _sample_bilinear_rgb(px, w: int, h: int, sx: float, sy: float) -> tuple[int, int, int]:
    if sx < 0.0 or sx > float(w - 1) or sy < 0.0 or sy > float(h - 1):
        return (0, 0, 0)
    x0 = int(math.floor(sx))
    y0 = int(math.floor(sy))
    x1 = min(w - 1, x0 + 1)
    y1 = min(h - 1, y0 + 1)
    fx = sx - float(x0)
    fy = sy - float(y0)
    c00 = px[x0, y0]
    c10 = px[x1, y0]
    c01 = px[x0, y1]
    c11 = px[x1, y1]
    w00 = (1.0 - fx) * (1.0 - fy)
    w10 = fx * (1.0 - fy)
    w01 = (1.0 - fx) * fy
    w11 = fx * fy
    return (
        int(round(c00[0] * w00 + c10[0] * w10 + c01[0] * w01 + c11[0] * w11)),
        int(round(c00[1] * w00 + c10[1] * w10 + c01[1] * w01 + c11[1] * w11)),
        int(round(c00[2] * w00 + c10[2] * w10 + c01[2] * w01 + c11[2] * w11)),
    )


def _eval_piecewise_linear(knots: list[tuple[float, float]], t: float) -> float:
    if t <= knots[0][0]:
        return knots[0][1]
    for i in range(len(knots) - 1):
        t0, v0 = knots[i]
        t1, v1 = knots[i + 1]
        if t <= t1:
            u = (t - t0) / max(1e-6, t1 - t0)
            return v0 + (v1 - v0) * u
    return knots[-1][1]


def _derive_thor_bolt_variant_from_nb(base_img: Image.Image, variant_idx: int) -> Image.Image:
    """
    当 Nano Banana 因 HTTP 429 配额受限暂缺 thor_bolt_02 / 03 独立原图时，
    基于真实 Nano Banana 原图 thor_bolt_01 做纯图像级翻转 + 纵向非均匀重排 + 分段折角横移变形
    （保持顶部与底部中心锚点、绝不用代码手画任何折线，完整保留 NB 原图粗细变化与 1/8 细电丝质感）。
    """
    rgb = base_img.convert("RGB").resize((576, 1024), Image.Resampling.LANCZOS)
    if variant_idx == 2:
        # 形态 2：上下翻转 + 水平镜像，再施加上右大折 -> 中左深折 -> 下右回拐
        src = ImageOps.mirror(ImageOps.flip(rgb))
        y_knots = [(0.0, 0.0), (0.32, 0.24), (0.68, 0.74), (1.0, 1.0)]
        x_shift_knots = [
            (0.00, 0.00),
            (0.18, -0.09),
            (0.42, 0.12),
            (0.66, -0.10),
            (0.86, 0.06),
            (1.00, 0.00),
        ]
    else:
        # 形态 3：上下翻转（不镜像）+ 高频急折 S 形扭转（顶部左挑 -> 中上右冲 -> 中下左急拐 -> 底部直刺中心）
        src = ImageOps.flip(rgb)
        y_knots = [(0.0, 0.0), (0.28, 0.38), (0.62, 0.56), (1.0, 1.0)]
        x_shift_knots = [
            (0.00, 0.00),
            (0.15, 0.08),
            (0.36, -0.13),
            (0.58, 0.13),
            (0.80, -0.08),
            (1.00, 0.00),
        ]

    w, h = src.size
    src_px = src.load()
    out = Image.new("RGB", (w, h), (0, 0, 0))
    out_px = out.load()
    for y in range(h):
        v = float(y) / float(h - 1)
        sy = _eval_piecewise_linear(y_knots, v) * float(h - 1)
        dx = _eval_piecewise_linear(x_shift_knots, v) * float(w)
        for x in range(w):
            sx = float(x) + dx
            out_px[x, y] = _sample_bilinear_rgb(src_px, w, h, sx, sy)
    return out


def _verify_thor_bolt_texture(img: Image.Image, label: str) -> None:
    """校验 9:16 竖向主雷纹理：尺寸、左右边纯黑度、零紫像素数、亮区占比与炽白芯占比。"""
    w, h = img.size
    px = img.load()
    lr_border_max = 0
    purple_px = 0
    lit_px = 0
    core_px = 0
    total = w * h
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            peak = max(r, g, b)
            if x == 0 or x == w - 1:
                if peak > lr_border_max:
                    lr_border_max = peak
            if peak > 0:
                lit_px += 1
            if (0.299 * r + 0.587 * g + 0.114 * b) >= 209.0:
                core_px += 1
            if r > g + 2 and b > g + 2:
                purple_px += 1
    lit_pct = (lit_px / float(total)) * 100.0
    core_pct = (core_px / float(total)) * 100.0
    print(
        f"[VERIFY] {label}: size={w}x{h} mode={img.mode} lr_border_max={lr_border_max} "
        f"purple_px={purple_px} lit_area={lit_pct:.2f}% core_area={core_pct:.2f}%"
    )


def _process_radial_black_bg(
    img: Image.Image,
    target_size: tuple[int, int] = (512, 512),
    radial_margin: float = 0.08,
    strip_purple: bool = False,
) -> Image.Image:
    """黑底 1:1 VFX 贴图标准化：底噪 <14/255 归零，四周 8% 径向平滑羽化归零至 #000000。"""
    resized = img.convert("RGB").resize(target_size, Image.Resampling.LANCZOS)
    w, h = resized.size
    px = resized.load()
    cx = (w - 1) * 0.5
    cy = (h - 1) * 0.5
    inv_r = 1.0 / max(cx, cy, 1.0)
    fade_start = max(0.0, 1.0 - radial_margin * 2.0)

    wx = [_edge_weight_1d(x, w, radial_margin) for x in range(w)]
    wy = [_edge_weight_1d(y, h, radial_margin) for y in range(h)]

    for y in range(h):
        dy = (y - cy) * inv_r
        ey = wy[y]
        for x in range(w):
            if x == 0 or x == w - 1 or y == 0 or y == h - 1:
                px[x, y] = (0, 0, 0)
                continue
            dx = (x - cx) * inv_r
            rad = math.sqrt(dx * dx + dy * dy)
            if rad >= 0.99:
                px[x, y] = (0, 0, 0)
                continue
            r, g, b = px[x, y]
            if strip_purple and r > g and b > g:
                if g >= 225 and b >= 235:
                    r = min(r, g + 1)
                else:
                    r = g
            peak = max(r, g, b) / 255.0
            luma = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            energy = max(luma, peak * 0.80)
            if energy < LUMA_NOISE_FLOOR:
                px[x, y] = (0, 0, 0)
                continue
            denoise_gain = _smoothstep(LUMA_NOISE_FLOOR, 26.0 / 255.0, energy)
            rad_fade = 1.0 - _smoothstep(fade_start, 0.99, rad)
            gain = denoise_gain * rad_fade * wx[x] * ey
            if gain <= 0.002:
                px[x, y] = (0, 0, 0)
                continue
            nr = max(0, min(255, int(round(r * gain))))
            ng = max(0, min(255, int(round(g * gain))))
            nb = max(0, min(255, int(round(b * gain))))
            if strip_purple and nr > ng + 1 and nb > ng + 1:
                nr = ng
            px[x, y] = (nr, ng, nb)
    return resized


def _build_luma_alpha_rgba(
    img: Image.Image,
    fill_rgb: tuple[int, int, int],
    target_size: tuple[int, int] = (512, 512),
    radial_start: float = 0.72,
    gamma: float = 0.82,
    noise_floor: float = LUMA_NOISE_FLOOR,
) -> Image.Image:
    """将黑底灰度图的亮度直接转换为平滑 Alpha 通道，RGB 统一填充指定颜色并做径向羽化。"""
    gray = img.convert("L").resize(target_size, Image.Resampling.LANCZOS)
    w, h = gray.size
    g_px = gray.load()
    max_val = 1
    for y in range(h):
        for x in range(w):
            v = g_px[x, y]
            if v > max_val:
                max_val = v

    cx = (w - 1) * 0.5
    cy = (h - 1) * 0.5
    inv_r = 1.0 / max(cx, cy, 1.0)
    wx = [_edge_weight_1d(x, w, 0.08) for x in range(w)]
    wy = [_edge_weight_1d(y, h, 0.08) for y in range(h)]

    out = Image.new("RGBA", (w, h), (fill_rgb[0], fill_rgb[1], fill_rgb[2], 0))
    out_px = out.load()
    for y in range(h):
        dy = (y - cy) * inv_r
        ey = wy[y]
        for x in range(w):
            if x == 0 or x == w - 1 or y == 0 or y == h - 1:
                continue
            dx = (x - cx) * inv_r
            rad = math.sqrt(dx * dx + dy * dy)
            if rad >= 0.99:
                continue
            raw_abs = float(g_px[x, y]) / 255.0
            if raw_abs < noise_floor:
                continue
            norm_v = float(g_px[x, y]) / float(max_val)
            denoise = _smoothstep(noise_floor, noise_floor + 0.06, raw_abs)
            rad_fade = 1.0 - _smoothstep(radial_start, 0.99, rad)
            alpha_f = pow(max(0.0, min(1.0, norm_v)), gamma) * denoise * rad_fade * wx[x] * ey
            alpha_i = max(0, min(255, int(round(alpha_f * 255.0))))
            if alpha_i > 0:
                out_px[x, y] = (fill_rgb[0], fill_rgb[1], fill_rgb[2], alpha_i)
    return out


def _split_molten_fissure_decal(
    img: Image.Image,
    target_size: tuple[int, int] = (512, 512),
) -> tuple[Image.Image, Image.Image]:
    """
    将俯视熔岩龟裂焦痕原图 ground_fissure_molten.png 自动拆分为 2 张精确对齐的 512x512 Decal 贴图：
    1. scorch_fissure_albedo.png (RGBA)：外圈径向自然消隐至透明，中心保留焦黑石缝与炭痕质感
    2. scorch_fissure_emission.png (RGB)：仅提取高饱和暖橙/亮金熔岩裂纹像素，非裂纹区严格全黑 #000000
    """
    resized = img.convert("RGB").resize(target_size, Image.Resampling.LANCZOS)
    w, h = resized.size
    src_px = resized.load()
    cx = (w - 1) * 0.5
    cy = (h - 1) * 0.5
    inv_r = 1.0 / max(cx, cy, 1.0)

    albedo = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    emission = Image.new("RGB", (w, h), (0, 0, 0))
    alb_px = albedo.load()
    emi_px = emission.load()

    for y in range(h):
        dy = (y - cy) * inv_r
        for x in range(w):
            if x == 0 or x == w - 1 or y == 0 or y == h - 1:
                continue
            dx = (x - cx) * inv_r
            rad = math.sqrt(dx * dx + dy * dy)
            if rad >= 0.985:
                continue

            r, g, b = src_px[x, y]
            rf = float(r) / 255.0
            gf = float(g) / 255.0
            bf = float(b) / 255.0
            luma = 0.299 * rf + 0.587 * gf + 0.114 * bf

            # 1. 精准提取高饱和暖橙 / 亮金熔岩裂纹像素（非裂纹焦石区暖度低且亮度低，严格归零）
            warmth = rf - bf
            orange_score = max(0.0, warmth * 1.15 + (gf - bf) * 0.45)
            # 熔岩中心可能偏白金高光（rf>0.82 && gf>0.68），外延细缝为高饱和红橙（warmth>0.18 && rf>0.28）
            hot_core = _smoothstep(0.62, 0.88, luma) * _smoothstep(0.08, 0.28, warmth + (rf - bf) * 0.5)
            lava_fissure = _smoothstep(0.18, 0.42, warmth) * _smoothstep(0.24, 0.52, rf)
            lava_mask = max(hot_core, lava_fissure)
            outer_emi_fade = 1.0 - _smoothstep(0.84, 0.98, rad)
            emi_w = lava_mask * outer_emi_fade

            if emi_w > 0.02:
                # 强化纯暖橙/亮金自发光遮罩，非裂纹区绝不残留灰底
                emi_gain = _smoothstep(0.02, 0.22, emi_w) * outer_emi_fade
                er = max(0, min(255, int(round(r * emi_gain))))
                eg = max(0, min(255, int(round(g * emi_gain))))
                eb = max(0, min(255, int(round(b * emi_gain * 0.72))))
                if er >= 18:
                    emi_px[x, y] = (er, eg, eb)

            # 2. Albedo（RGBA）：中心焦黑石缝与炭痕质感，外圈随半径自然消隐至透明，裂纹沿线延伸保留深焦边
            radial_core = 1.0 - _smoothstep(0.38, 0.86, rad)
            stone_detail = _smoothstep(0.03, 0.16, max(rf, gf, bf))
            crack_ext = _smoothstep(0.06, 0.30, orange_score) * (1.0 - _smoothstep(0.80, 0.98, rad))
            alb_alpha_f = max(radial_core * (0.68 + 0.32 * stone_detail), crack_ext * 0.92)
            alb_alpha_f *= (1.0 - _smoothstep(0.82, 0.98, rad))
            alb_alpha_i = max(0, min(255, int(round(alb_alpha_f * 255.0))))
            if alb_alpha_i <= 2:
                continue

            # Albedo 颜色保持深炭焦石底（抑制熔岩高光在冷却后泛白，由 emission 单独承担冷却发光）
            char_luma = min(0.22, luma * 0.55)
            ar = int(round((0.10 + char_luma * 0.95) * 255.0))
            ag = int(round((0.08 + char_luma * 0.78) * 255.0))
            ab = int(round((0.07 + char_luma * 0.66) * 255.0))
            # 熔岩裂缝基底保留极暗焦红底色，冷却至 0 时呈深黑熔岩沟壑
            if lava_mask > 0.15:
                t_c = min(1.0, lava_mask)
                ar = int(round(ar * (1.0 - t_c) + 38.0 * t_c))
                ag = int(round(ag * (1.0 - t_c) + 14.0 * t_c))
                ab = int(round(ab * (1.0 - t_c) + 8.0 * t_c))
            alb_px[x, y] = (max(0, min(255, ar)), max(0, min(255, ag)), max(0, min(255, ab)), alb_alpha_i)

    return albedo, emission


def _verify_rgba_texture(img: Image.Image, label: str) -> None:
    w, h = img.size
    px = img.load()
    border_max_a = 0
    opaque_px = 0
    max_a = 0
    total = w * h
    for y in range(h):
        for x in range(w):
            a = px[x, y][3]
            if x == 0 or x == w - 1 or y == 0 or y == h - 1:
                if a > border_max_a:
                    border_max_a = a
            if a > 0:
                opaque_px += 1
            if a > max_a:
                max_a = a
    print(
        f"[VERIFY] {label}: size={w}x{h} mode={img.mode} border_max_a={border_max_a} "
        f"max_a={max_a} alpha_area={(opaque_px / float(total)) * 100.0:.2f}%"
    )


def _process_shockwave_torn_radial(
    img: Image.Image,
    target_size: tuple[int, int] = (1024, 1024),
    noise_floor: float = LUMA_NOISE_FLOOR,
    soft_knee: float = 26.0 / 255.0,
) -> Image.Image:
    """
    针对俯视撕裂放射气浪纹理（shockwave_torn_radial.png）的轻量后处理：
    - 清除 <14/255 灰底噪
    - 径向圆周安全羽化（r > 0.88 平滑归零至 #000000），杜绝方形边缘
    """
    resized = img.convert("RGB").resize(target_size, Image.Resampling.LANCZOS)
    w, h = resized.size
    px = resized.load()
    cx = (w - 1) * 0.5
    cy = (h - 1) * 0.5
    inv_r = 1.0 / max(cx, cy, 1.0)

    for y in range(h):
        dy = (y - cy) * inv_r
        for x in range(w):
            if x == 0 or x == w - 1 or y == 0 or y == h - 1:
                px[x, y] = (0, 0, 0)
                continue
            dx = (x - cx) * inv_r
            rad = math.sqrt(dx * dx + dy * dy)
            if rad >= 0.98:
                px[x, y] = (0, 0, 0)
                continue
            r, g, b = px[x, y]
            peak = max(r, g, b) / 255.0
            luma = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            energy = max(luma, peak * 0.85)
            if energy < noise_floor:
                px[x, y] = (0, 0, 0)
                continue
            denoise_gain = _smoothstep(noise_floor, soft_knee, energy)
            rad_fade = 1.0 - _smoothstep(0.86, 0.98, rad)
            gain = denoise_gain * rad_fade
            if gain <= 0.002:
                px[x, y] = (0, 0, 0)
                continue
            px[x, y] = (
                max(0, min(255, int(round(r * gain)))),
                max(0, min(255, int(round(g * gain)))),
                max(0, min(255, int(round(b * gain)))),
            )
    return resized


def _verify_radial_texture(img: Image.Image, label: str) -> None:
    """输出放射气浪纹理校验指标：尺寸、模式、边缘纯黑度、有效像素占比。"""
    w, h = img.size
    px = img.load()
    max_border = 0
    lit_px = 0
    total = w * h
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            peak = max(r, g, b)
            if x == 0 or x == w - 1 or y == 0 or y == h - 1:
                if peak > max_border:
                    max_border = peak
            if peak > 0:
                lit_px += 1
    lit_pct = (lit_px / float(total)) * 100.0
    print(f"[VERIFY] {label}: size={w}x{h} mode={img.mode} border_max={max_border} lit_area={lit_pct:.2f}%")


def _denoise_and_feather_black_bg(
    img: Image.Image,
    target_size: tuple[int, int],
    feather_x: float,
    feather_y: float,
    strip_purple: bool = False,
) -> Image.Image:
    """黑底 VFX 通用后处理：缩放到目标尺寸、严格钳制 <14/255 底噪、边缘平滑归零至 #000000。"""
    resized = img.convert("RGB").resize(target_size, Image.Resampling.LANCZOS)
    w, h = resized.size
    px = resized.load()

    wx = [_edge_weight_1d(x, w, feather_x) for x in range(w)]
    wy = [_edge_weight_1d(y, h, feather_y) for y in range(h)]

    for y in range(h):
        ey = wy[y]
        for x in range(w):
            r, g, b = px[x, y]
            if strip_purple and b > g and r > g:
                # 严格剔除任何偏紫/品红色偏，锁死纯白芯 + 自然晴空电蓝
                r = g
            luma = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            if luma < LUMA_NOISE_FLOOR:
                px[x, y] = (0, 0, 0)
                continue
            denoise_gain = _smoothstep(LUMA_NOISE_FLOOR, LUMA_SOFT_KNEE, luma)
            gain = denoise_gain * wx[x] * ey
            if gain <= 0.001:
                px[x, y] = (0, 0, 0)
            else:
                px[x, y] = (
                    int(round(r * gain)),
                    int(round(g * gain)),
                    int(round(b * gain)),
                )
    return resized


def _process_bold_lightning_texture(
    img: Image.Image,
    target_size: tuple[int, int],
    feather_x: float,
    feather_y: float,
    noise_floor: float = LUMA_NOISE_FLOOR,
    soft_knee: float = 28.0 / 255.0,
) -> Image.Image:
    """
    针对粗壮硬朗自然蓝白闪电贴图的轻量后处理（仅对真实 Nano Banana 贴图做底噪清除、去紫与边缘羽化）：
    - 严格保留 Nano Banana 原图中粗壮的白芯与深钴蓝/天蓝实体轮廓，绝不削薄成 1px 毛线
    - 清除 <14/255 灰底噪并平滑过渡，杜绝白天半透灰块
    - 严格零紫（非纯白芯区强制 R <= G，且确保 r <= g + 1）
    - 四周羽化归零至 #000000，杜绝进引擎出现方框黑边或切边
    """
    resized = img.convert("RGB").resize(target_size, Image.Resampling.LANCZOS)
    w, h = resized.size
    px = resized.load()

    wx = [_edge_weight_1d(x, w, feather_x) for x in range(w)]
    wy = [_edge_weight_1d(y, h, feather_y) for y in range(h)]

    for y in range(h):
        ey = wy[y]
        is_border_y = (y == 0 or y == h - 1)
        for x in range(w):
            if is_border_y or x == 0 or x == w - 1:
                px[x, y] = (0, 0, 0)
                continue
            r, g, b = px[x, y]
            # 严格剔除任何偏紫/品红色偏：非纯白芯区强制 R <= G，同时保证不会出现 r > g+2 && b > g+2
            if r > g and b > g:
                if g >= 225 and b >= 235:
                    # 高亮白芯允许保持纯白，避免拉偏成青色
                    r = min(r, g + 1)
                else:
                    r = g
            peak = max(r, g, b) / 255.0
            luma = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            energy = max(luma, peak * 0.78)
            if energy < noise_floor:
                px[x, y] = (0, 0, 0)
                continue

            denoise_gain = _smoothstep(noise_floor, soft_knee, energy)
            gain = denoise_gain * wx[x] * ey
            if gain <= 0.002:
                px[x, y] = (0, 0, 0)
                continue

            nr = max(0, min(255, int(round(r * gain))))
            ng = max(0, min(255, int(round(g * gain))))
            nb = max(0, min(255, int(round(b * gain))))
            if nr > ng + 1 and nb > ng + 1:
                nr = ng
            px[x, y] = (nr, ng, nb)
    return resized


def _tighten_lightning_filament(
    img: Image.Image,
    target_size: tuple[int, int],
    feather_x: float,
    feather_y: float,
    halo_floor: float = 0.24,
    core_start: float = 0.78,
) -> Image.Image:
    """
    针对极细自然蓝白闪电贴图的高对比光晕收束后处理（仅对真实 Nano Banana 贴图像素做去噪、收紧外晕与边缘归零）：
    - 彻底压黑宽蓬松雾晕，仅保留针尖极细白芯 + 极紧深钴电蓝外缘 (#0E5AE6 -> #57C4FF)
    - 严格零紫（确保非纯白芯区 R <= G）
    - 四周羽化归零至 #000000，防止进引擎出现黑边或切边
    """
    resized = img.convert("RGB").resize(target_size, Image.Resampling.LANCZOS)
    w, h = resized.size
    px = resized.load()

    wx = [_edge_weight_1d(x, w, feather_x) for x in range(w)]
    wy = [_edge_weight_1d(y, h, feather_y) for y in range(h)]

    cobalt = (14.0, 90.0, 230.0)   # #0E5AE6
    sky = (87.0, 196.0, 255.0)     # #57C4FF
    white = (255.0, 255.0, 255.0)

    for y in range(h):
        ey = wy[y]
        for x in range(w):
            r, g, b = px[x, y]
            if b > g and r > g:
                r = g
            peak = max(r, g, b) / 255.0
            luma = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            energy = max(luma, peak * 0.90)
            if energy <= halo_floor:
                px[x, y] = (0, 0, 0)
                continue

            # 收束外晕：用幂次曲线削薄蓬松雾边，留出清晰针状主干与 2~3 道发丝分叉
            norm_e = (energy - halo_floor) / max(1.0 - halo_floor, 0.01)
            tight_e = pow(max(0.0, min(1.0, norm_e)), 1.55) * wx[x] * ey
            if tight_e <= 0.012:
                px[x, y] = (0, 0, 0)
                continue

            halo_t = _smoothstep(0.05, 0.52, tight_e)
            core_t = _smoothstep(core_start, 0.96, energy) * _smoothstep(0.30, 0.65, tight_e)
            cr = cobalt[0] * (1.0 - halo_t) + sky[0] * halo_t
            cg = cobalt[1] * (1.0 - halo_t) + sky[1] * halo_t
            cb = cobalt[2] * (1.0 - halo_t) + sky[2] * halo_t

            fr = cr * (1.0 - core_t) + white[0] * core_t
            fg = cg * (1.0 - core_t) + white[1] * core_t
            fb = cb * (1.0 - core_t) + white[2] * core_t
            if core_t < 0.95:
                fr = min(fr, fg)

            intensity = _smoothstep(0.0, 0.35, tight_e)
            px[x, y] = (
                max(0, min(255, int(round(fr * intensity)))),
                max(0, min(255, int(round(fg * intensity)))),
                max(0, min(255, int(round(fb * intensity)))),
            )
    return resized


def _bolster_nb_lightning_silhouette(
    img: Image.Image,
    trunk_core_radius: float = 4.2,
    trunk_shell_radius: float = 9.5,
    branch_shell_radius: float = 3.2,
) -> Image.Image:
    """
    仅对已入库的真实 Nano Banana 闪电贴图执行「主干厚实、分支尖锐」的高压电弧重映射（绝不手画任何路径）：
    - 仅提取真实 NB 贴图中的高能主干（亮度 >= 135）做圆形高斯厚实化，避免方形 MaxFilter 导致的钝头肿胀
    - 保留真实 NB 贴图的原始锯齿分支与尖锐末梢，使成品呈现“主干雄浑有力、分叉凌厉收尖”的硬朗高电压轮廓
    - 严格零紫（#0A46D6 深钴蓝 -> #45B6FF 电天蓝 -> #FFFFFF 炽白芯）
    """
    rgb = img.convert("RGB")
    w, h = rgb.size
    gray = rgb.convert("L")

    # 1. 仅抽取真实 NB 贴图高能主干，用各向同性高斯扩散构建平滑无方块的粗壮雷轴与紧凑电壳
    trunk_only = gray.point(lambda v: int(min(255, max(0, (v - 115) * 255 // 140))))
    trunk_core = trunk_only.filter(ImageFilter.GaussianBlur(radius=trunk_core_radius))
    trunk_shell = trunk_only.filter(ImageFilter.GaussianBlur(radius=trunk_shell_radius))

    # 2. 保留真实 NB 贴图原始细分支的锐利锯齿与紧凑蓝边
    branch_core = gray.filter(ImageFilter.GaussianBlur(radius=0.8))
    branch_shell = gray.filter(ImageFilter.GaussianBlur(radius=branch_shell_radius))

    g_px = gray.load()
    tc_px = trunk_core.load()
    ts_px = trunk_shell.load()
    bc_px = branch_core.load()
    bs_px = branch_shell.load()

    cobalt = (10.0, 70.0, 214.0)    # #0A46D6
    electric = (69.0, 182.0, 255.0) # #45B6FF
    white = (255.0, 255.0, 255.0)

    out = Image.new("RGB", (w, h), (0, 0, 0))
    out_px = out.load()
    for y in range(h):
        for x in range(w):
            raw_v = float(g_px[x, y]) / 255.0
            tc_v = float(tc_px[x, y]) / 255.0
            ts_v = float(ts_px[x, y]) / 255.0
            bc_v = float(bc_px[x, y]) / 255.0
            bs_v = float(bs_px[x, y]) / 255.0

            # 合并主干粗轮廓与 branches 尖锐轮廓（高反差截断，杜绝蓬松灰雾）
            shell_signal = max(ts_v * 1.42, bs_v * 1.25, raw_v * 1.20)
            shell_e = _smoothstep(0.14, 0.44, shell_signal)
            if shell_e <= 0.01:
                continue

            # 粗壮主干炽白芯 + 原始分支清晰亮白线
            core_signal = max(tc_v * 1.55, bc_v * 1.15, raw_v * 1.18)
            core_e = _smoothstep(0.54, 0.84, core_signal)
            sky_t = _smoothstep(0.22, 0.68, max(tc_v * 1.30, bs_v * 1.10, raw_v))

            cr = cobalt[0] * (1.0 - sky_t) + electric[0] * sky_t
            cg = cobalt[1] * (1.0 - sky_t) + electric[1] * sky_t
            cb = cobalt[2] * (1.0 - sky_t) + electric[2] * sky_t

            fr = cr * (1.0 - core_e) + white[0] * core_e
            fg = cg * (1.0 - core_e) + white[1] * core_e
            fb = cb * (1.0 - core_e) + white[2] * core_e

            if core_e < 0.92:
                fr = min(fr, fg)

            intensity = _smoothstep(0.0, 0.36, shell_e)
            nr = max(0, min(255, int(round(fr * intensity))))
            ng = max(0, min(255, int(round(fg * intensity))))
            nb = max(0, min(255, int(round(fb * intensity))))
            if nr > ng + 1 and nb > ng + 1:
                nr = ng
            out_px[x, y] = (nr, ng, nb)
    return out


def _derive_sky_strike_from_nb_bolt(bolt_img: Image.Image) -> Image.Image:
    """
    当 Nano Banana 因 HTTP 429 配额受限暂缺 lightning_sky_strike 独立原图时，
    直接基于已入库的真实 Nano Banana 闪电贴图做扶正居中、主干厚实化与 9:16 构图重排（绝不手画）。
    """
    rgb = bolt_img.convert("RGB")
    # 将斜向（左上->右下）真实 NB 闪电顺时针扶正为自顶中直劈底中的垂直主雷柱
    straightened = rgb.rotate(-26.0, resample=Image.Resampling.BICUBIC, expand=True, fillcolor=(0, 0, 0))
    gray = straightened.convert("L")
    bbox = gray.point(lambda v: 255 if v >= 36 else 0).getbbox()
    if bbox is not None:
        cropped = straightened.crop(bbox)
    else:
        cropped = straightened

    canvas_w, canvas_h = 576, 1024
    canvas = Image.new("RGB", (canvas_w, canvas_h), (0, 0, 0))
    target_h = int(canvas_h * 0.92)
    target_w = min(int(canvas_w * 0.66), max(240, int(round(cropped.width * (target_h / max(1.0, float(cropped.height))) * 0.92))))
    fitted = cropped.resize((target_w, target_h), Image.Resampling.LANCZOS)
    canvas.paste(fitted, ((canvas_w - target_w) // 2, (canvas_h - target_h) // 2))
    return _bolster_nb_lightning_silhouette(canvas, trunk_core_radius=5.2, trunk_shell_radius=12.0, branch_shell_radius=3.2)


def _derive_blade_arc_from_nb_bolt(bolt_img: Image.Image) -> Image.Image:
    """
    当 Nano Banana 因 HTTP 429 配额受限暂缺 lightning_blade_arc 独立原图时，
    直接基于已入库的真实 Nano Banana 横向弧雷贴图做 16:9 饱满构图重排与主干厚实化（绝不手画）。
    """
    rgb = bolt_img.convert("RGB")
    gray = rgb.convert("L")
    bbox = gray.point(lambda v: 255 if v >= 36 else 0).getbbox()
    if bbox is not None:
        cropped = rgb.crop(bbox)
    else:
        cropped = rgb

    canvas_w, canvas_h = 1024, 576
    canvas = Image.new("RGB", (canvas_w, canvas_h), (0, 0, 0))
    target_w = int(canvas_w * 0.90)
    target_h = min(int(canvas_h * 0.56), max(220, int(round(cropped.height * (target_w / max(1.0, float(cropped.width))) * 0.68))))
    fitted = cropped.resize((target_w, target_h), Image.Resampling.LANCZOS)
    canvas.paste(fitted, ((canvas_w - target_w) // 2, (canvas_h - target_h) // 2))
    return _bolster_nb_lightning_silhouette(canvas, trunk_core_radius=4.6, trunk_shell_radius=10.5, branch_shell_radius=3.0)


def _verify_lightning_texture(img: Image.Image, label: str) -> None:
    """输出严格校验指标：尺寸、模式、边缘纯黑度、零紫像素数与极细占空比。"""
    w, h = img.size
    px = img.load()
    max_border = 0
    purple_px = 0
    lit_px = 0
    core_px = 0
    total = w * h
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            peak = max(r, g, b)
            if x == 0 or x == w - 1 or y == 0 or y == h - 1:
                if peak > max_border:
                    max_border = peak
            if peak > 0:
                lit_px += 1
            if (0.299 * r + 0.587 * g + 0.114 * b) >= 209.0:
                core_px += 1
            if r > g + 2 and b > g + 2:
                purple_px += 1
    lit_pct = (lit_px / float(total)) * 100.0
    core_pct = (core_px / float(total)) * 100.0
    print(
        f"[VERIFY] {label}: size={w}x{h} mode={img.mode} border_max={max_border} "
        f"purple_px={purple_px} lit_area={lit_pct:.2f}% needle_core={core_pct:.2f}%"
    )


def _derive_lightning_01_from_nb_arc(arc_img: Image.Image) -> Image.Image:
    """
    当 Nano Banana 因 HTTP 429 配额受限暂缺 lightning_bolt_01 独立原图时，
    从已生成的真实 Nano Banana 闪电图整体镜像 + 旋转重排为左上->右下对角形态 A（零硬切边、绝不手画）。
    """
    rgb = arc_img.convert("RGB")
    w, h = rgb.size
    # 提取左半完整长斜劈段，先对切口右端做 28% 平滑渐隐收尖（彻底消除裁切直线），再镜像旋转为左上->右下对角打击形态
    crop_box = (int(w * 0.02), int(h * 0.16), int(w * 0.62), int(h * 0.88))
    branch = rgb.crop(crop_box)
    bw, bh = branch.size
    bpx = branch.load()
    fade_start = int(bw * 0.66)
    fade_span = max(1, bw - fade_start)
    for y in range(bh):
        for x in range(fade_start, bw):
            t = 1.0 - _smoothstep(0.0, 1.0, float(x - fade_start) / float(fade_span))
            r, g, b = bpx[x, y]
            bpx[x, y] = (int(round(r * t)), int(round(g * t)), int(round(b * t)))

    # 旋转使主闪电从左上斜劈向右下，居中留足四周纯黑安全边距
    rotated = branch.rotate(18.0, resample=Image.Resampling.BICUBIC, expand=True, fillcolor=(0, 0, 0))
    rotated = ImageOps.mirror(rotated)
    canvas_sz = 1024
    canvas = Image.new("RGB", (canvas_sz, canvas_sz), (0, 0, 0))
    max_inner = int(canvas_sz * 0.80)
    scale = min(max_inner / float(rotated.width), max_inner / float(rotated.height))
    fit_w = max(1, int(round(rotated.width * scale)))
    fit_h = max(1, int(round(rotated.height * scale)))
    fitted = rotated.resize((fit_w, fit_h), Image.Resampling.LANCZOS)
    canvas.paste(fitted, ((canvas_sz - fit_w) // 2, (canvas_sz - fit_h) // 2))
    return canvas


def _build_dark_smoke_rgba(
    raw_smoke_img: Optional[Image.Image],
    fallback_plume_img: Optional[Image.Image],
    target_size: tuple[int, int] = (512, 512),
) -> Image.Image:
    """
    将灰度亮度直接转换为 Alpha 通道，RGB 统一填充暗炭灰 #1E1A18 保存透明底 PNG。
    若因配额受限暂未提供独立暗烟原图，则基于真实 Nano Banana 爆心火浪图提取柔和体积云团密度图。
    """
    if raw_smoke_img is not None:
        gray = raw_smoke_img.convert("L").resize(target_size, Image.Resampling.LANCZOS)
    elif fallback_plume_img is not None:
        # 从真实 Nano Banana 流体火浪图用中值滤波去除孤立火星，再轻度柔化保留细腻云团褶皱
        base = fallback_plume_img.convert("L").resize(target_size, Image.Resampling.LANCZOS)
        gray = base.filter(ImageFilter.MedianFilter(size=5)).filter(ImageFilter.GaussianBlur(radius=2.8))
    else:
        raise ValueError("必须提供 --dark-smoke 或 --fire-plume 原图路径")

    w, h = gray.size
    g_px = gray.load()
    max_val = 1
    for y in range(h):
        for x in range(w):
            v = g_px[x, y]
            if v > max_val:
                max_val = v

    wx = [_edge_weight_1d(x, w, 0.14) for x in range(w)]
    wy = [_edge_weight_1d(y, h, 0.14) for y in range(h)]
    cx = (w - 1) * 0.5
    cy = (h - 1) * 0.5
    inv_r = 1.0 / max(cx, cy, 1.0)

    out = Image.new("RGBA", (w, h), (CHARCOAL_RGB[0], CHARCOAL_RGB[1], CHARCOAL_RGB[2], 0))
    out_px = out.load()
    for y in range(h):
        ey = wy[y]
        dy = (y - cy) * inv_r
        for x in range(w):
            raw_v = float(g_px[x, y]) / float(max_val)
            if raw_v < LUMA_NOISE_FLOOR:
                out_px[x, y] = (CHARCOAL_RGB[0], CHARCOAL_RGB[1], CHARCOAL_RGB[2], 0)
                continue
            dx = (x - cx) * inv_r
            rad = math.sqrt(dx * dx + dy * dy)
            radial_fade = 1.0 - _smoothstep(0.68, 0.98, rad)
            denoise = _smoothstep(LUMA_NOISE_FLOOR, 0.12, raw_v)
            # 轻度压平高光峰，保持柔和体积雾感而不呈硬球
            density = pow(raw_v, 0.78) * denoise * wx[x] * ey * radial_fade
            alpha_i = max(0, min(255, int(round(density * 255.0))))
            out_px[x, y] = (CHARCOAL_RGB[0], CHARCOAL_RGB[1], CHARCOAL_RGB[2], alpha_i)
    return out


def main() -> None:
    parser = argparse.ArgumentParser(description="Loopbound Nano Banana VFX 纹理后处理工具")
    parser.add_argument("--out-dir", type=Path, default=Path("Loopbound/assets/vfx/nb_textures"))
    parser.add_argument("--fire-ribbon", type=Path, default=None)
    parser.add_argument("--fire-plume", type=Path, default=None)
    parser.add_argument("--lightning-02", type=Path, default=None)
    parser.add_argument("--lightning-01", type=Path, default=None)
    parser.add_argument("--dark-smoke", type=Path, default=None)
    parser.add_argument("--lightning-sky-strike", type=Path, default=None, help="Nano Banana 9:16 竖向主落雷原图")
    parser.add_argument("--lightning-blade-arc", type=Path, default=None, help="Nano Banana 16:9 横向极细刃弧电丝原图")
    parser.add_argument("--thor-column", type=Path, default=None, help="Nano Banana 1:1 纵向无缝高压电浆雷柱原图")
    parser.add_argument("--thor-bolt-01", type=Path, default=None, help="Nano Banana 9:16 大折角主雷形态 01 原图")
    parser.add_argument("--thor-bolt-02", type=Path, default=None, help="Nano Banana 9:16 大折角主雷形态 02 原图")
    parser.add_argument("--thor-bolt-03", type=Path, default=None, help="Nano Banana 9:16 大折角主雷形态 03 原图")
    parser.add_argument(
        "--derive-thor-bolts-from-01",
        action="store_true",
        help="当 Nano Banana 配额 429 受限时，基于真实 NB 原图 thor_bolt_01 派生过渡版 thor_bolt_02/03",
    )
    parser.add_argument(
        "--process-resonance-pack",
        action="store_true",
        help="对 out-dir 中已解压的 8 张火雷共鸣素材包 PNG 执行全套标准化后处理与熔岩地痕双图拆分",
    )
    parser.add_argument("--shockwave-torn", type=Path, default=None, help="Nano Banana 1:1 撕裂感放射气浪原图")
    parser.add_argument(
        "--derive-interim-lightning-from-nb",
        action="store_true",
        help="当 Nano Banana 配额 429 受限时，从已入库真实 NB 闪电贴图派生针尖极细过渡版",
    )
    args = parser.parse_args()

    out_dir: Path = args.out_dir
    out_dir.mkdir(parents=True, exist_ok=True)

    # 1. fire_ribbon_strip.png (1024x512, 仅上下 10% 羽化, 左右无缝循环；未传参时保持原文件不被破坏)
    if args.fire_ribbon is not None:
        ribbon_raw = Image.open(args.fire_ribbon)
        ribbon_seamless = _make_seamless_horizontal(ribbon_raw, blend_ratio=0.07)
        ribbon_out = _denoise_and_feather_black_bg(
            ribbon_seamless, (1024, 512), feather_x=0.0, feather_y=0.10, strip_purple=False
        )
        ribbon_path = out_dir / "fire_ribbon_strip.png"
        ribbon_out.save(ribbon_path, format="PNG", optimize=True)
        print(f"[OK] {ribbon_path} -> {ribbon_out.size} ({ribbon_out.mode})")

    # 2. fire_burst_plume.png (512x512, 四周 10% 羽化)
    plume_raw = None
    if args.fire_plume is not None:
        plume_raw = Image.open(args.fire_plume)
        plume_out = _denoise_and_feather_black_bg(
            plume_raw, (512, 512), feather_x=0.10, feather_y=0.10, strip_purple=False
        )
        plume_path = out_dir / "fire_burst_plume.png"
        plume_out.save(plume_path, format="PNG", optimize=True)
        print(f"[OK] {plume_path} -> {plume_out.size} ({plume_out.mode})")

    # 3 & 4. 旧版 lightning_bolt_02 / 01（仅在显式传参时更新）
    if args.lightning_02 is not None:
        bolt02_raw = Image.open(args.lightning_02)
        bolt02_out = _denoise_and_feather_black_bg(
            bolt02_raw, (512, 512), feather_x=0.10, feather_y=0.10, strip_purple=True
        )
        bolt02_path = out_dir / "lightning_bolt_02.png"
        bolt02_out.save(bolt02_path, format="PNG", optimize=True)
        print(f"[OK] {bolt02_path} -> {bolt02_out.size} ({bolt02_out.mode})")

        if args.lightning_01 is not None and args.lightning_01.exists():
            bolt01_src = Image.open(args.lightning_01)
            bolt01_tag = "direct-NB"
        else:
            bolt01_src = _derive_lightning_01_from_nb_arc(bolt02_raw)
            bolt01_tag = "NB-derived-interim(429)"
        bolt01_out = _denoise_and_feather_black_bg(
            bolt01_src, (512, 512), feather_x=0.10, feather_y=0.10, strip_purple=True
        )
        bolt01_path = out_dir / "lightning_bolt_01.png"
        bolt01_out.save(bolt01_path, format="PNG", optimize=True)
        print(f"[OK] {bolt01_path} -> {bolt01_out.size} ({bolt01_out.mode}) [{bolt01_tag}]")

    # 5. dark_smoke_wisp.png (512x512 RGBA 透明底)
    if args.dark_smoke is not None or plume_raw is not None:
        smoke_raw = Image.open(args.dark_smoke) if (args.dark_smoke is not None and args.dark_smoke.exists()) else None
        smoke_tag = "direct-NB" if smoke_raw is not None else "NB-derived-interim(429)"
        smoke_out = _build_dark_smoke_rgba(smoke_raw, plume_raw, (512, 512))
        smoke_path = out_dir / "dark_smoke_wisp.png"
        smoke_out.save(smoke_path, format="PNG", optimize=True)
        print(f"[OK] {smoke_path} -> {smoke_out.size} ({smoke_out.mode}) [{smoke_tag}]")

    # 6. 粗壮硬朗 9:16 竖向天降主雷柱：lightning_sky_strike.png (576x1024)
    sky_src: Optional[Image.Image] = None
    sky_tag: str = ""
    if args.lightning_sky_strike is not None and args.lightning_sky_strike.exists():
        sky_src = Image.open(args.lightning_sky_strike)
        sky_tag = "direct-NB"
    elif args.derive_interim_lightning_from_nb:
        src01 = out_dir / "lightning_bolt_01.png"
        if src01.exists():
            sky_src = _derive_sky_strike_from_nb_bolt(Image.open(src01))
            sky_tag = "NB-derived-interim(429)"
    if sky_src is not None:
        sky_out = _process_bold_lightning_texture(
            sky_src,
            (576, 1024),
            feather_x=0.08,
            feather_y=0.03,
        )
        sky_path = out_dir / "lightning_sky_strike.png"
        sky_out.save(sky_path, format="PNG", optimize=True)
        print(f"[OK] {sky_path} -> {sky_out.size} ({sky_out.mode}) [{sky_tag}]")
        _verify_lightning_texture(sky_out, "lightning_sky_strike.png")

    # 7. 粗壮饱满 16:9 横扫电弧刀光纹理：lightning_blade_arc.png (1024x576)
    arc_src: Optional[Image.Image] = None
    arc_tag: str = ""
    if args.lightning_blade_arc is not None and args.lightning_blade_arc.exists():
        arc_src = Image.open(args.lightning_blade_arc)
        arc_tag = "direct-NB"
    elif args.derive_interim_lightning_from_nb:
        src02 = out_dir / "lightning_bolt_02.png"
        if src02.exists():
            arc_src = _derive_blade_arc_from_nb_bolt(Image.open(src02))
            arc_tag = "NB-derived-interim(429)"
    if arc_src is not None:
        arc_out = _process_bold_lightning_texture(
            arc_src,
            (1024, 576),
            feather_x=0.04,
            feather_y=0.10,
        )
        arc_path = out_dir / "lightning_blade_arc.png"
        arc_out.save(arc_path, format="PNG", optimize=True)
        print(f"[OK] {arc_path} -> {arc_out.size} ({arc_out.mode}) [{arc_tag}]")
        _verify_lightning_texture(arc_out, "lightning_blade_arc.png")

    # 8. 雷神单道贯顶纵向无缝高压电浆雷柱：thor_lightning_column_seamless.png (1024x1024)
    if args.thor_column is not None and args.thor_column.exists():
        thor_raw = Image.open(args.thor_column)
        thor_out = _process_thor_column_seamless(thor_raw, (1024, 1024), feather_x=0.12)
        thor_path = out_dir / "thor_lightning_column_seamless.png"
        thor_out.save(thor_path, format="PNG", optimize=True)
        print(f"[OK] {thor_path} -> {thor_out.size} ({thor_out.mode}) [direct-NB]")
        # 校验左右边界纯黑度、零紫像素数与电浆占空比（上下为无缝循环边，仅统计左右边最大亮度）
        w, h = thor_out.size
        px = thor_out.load()
        side_max = 0
        purple_px = 0
        lit_px = 0
        seam_diff_sum = 0.0
        for y in range(h):
            for x in range(w):
                r, g, b = px[x, y]
                peak = max(r, g, b)
                if x == 0 or x == w - 1:
                    if peak > side_max:
                        side_max = peak
                if peak > 0:
                    lit_px += 1
                if r > g + 2 and b > g + 2:
                    purple_px += 1
        for x in range(w):
            r0, g0, b0 = px[x, 0]
            r1, g1, b1 = px[x, h - 1]
            seam_diff_sum += (abs(r0 - r1) + abs(g0 - g1) + abs(b0 - b1)) / 3.0
        avg_seam_diff = seam_diff_sum / float(w)
        print(
            f"[VERIFY] thor_lightning_column_seamless.png: size={w}x{h} mode={thor_out.mode} "
            f"lr_border_max={side_max} purple_px={purple_px} lit_area={(lit_px / float(w * h)) * 100.0:.2f}% "
            f"v_seam_avg_diff={avg_seam_diff:.2f}"
        )

    # 9. 撕裂感放射气浪纹理：shockwave_torn_radial.png (1024x1024)
    if args.shockwave_torn is not None and args.shockwave_torn.exists():
        torn_raw = Image.open(args.shockwave_torn)
        torn_out = _process_shockwave_torn_radial(torn_raw, (1024, 1024))
        torn_path = out_dir / "shockwave_torn_radial.png"
        torn_out.save(torn_path, format="PNG", optimize=True)
        print(f"[OK] {torn_path} -> {torn_out.size} ({torn_out.mode}) [direct-NB]")
        _verify_radial_texture(torn_out, "shockwave_torn_radial.png")

    # 10. 9:16 3 形态大折角主雷纹理：thor_bolt_01.png / 02.png / 03.png (576x1024)
    bolt01_raw_img: Optional[Image.Image] = None
    if args.thor_bolt_01 is not None and args.thor_bolt_01.exists():
        bolt01_raw_img = Image.open(args.thor_bolt_01)
        b01_out = _process_thor_bolt_9x16(bolt01_raw_img, (576, 1024), feather_x=0.10)
        b01_path = out_dir / "thor_bolt_01.png"
        b01_out.save(b01_path, format="PNG", optimize=True)
        print(f"[OK] {b01_path} -> {b01_out.size} ({b01_out.mode}) [direct-NB]")
        _verify_thor_bolt_texture(b01_out, "thor_bolt_01.png")

    for idx, arg_path in ((2, args.thor_bolt_02), (3, args.thor_bolt_03)):
        src_img: Optional[Image.Image] = None
        tag: str = ""
        if arg_path is not None and arg_path.exists():
            src_img = Image.open(arg_path)
            tag = "direct-NB"
        elif args.derive_thor_bolts_from_01:
            base_for_derive = bolt01_raw_img
            if base_for_derive is None and (out_dir / "thor_bolt_01.png").exists():
                base_for_derive = Image.open(out_dir / "thor_bolt_01.png")
            if base_for_derive is not None:
                src_img = _derive_thor_bolt_variant_from_nb(base_for_derive, idx)
                tag = "NB-derived-interim(429)"
        if src_img is not None:
            b_out = _process_thor_bolt_9x16(src_img, (576, 1024), feather_x=0.10)
            fname = f"thor_bolt_0{idx}.png"
            b_path = out_dir / fname
            b_out.save(b_path, format="PNG", optimize=True)
            print(f"[OK] {b_path} -> {b_out.size} ({b_out.mode}) [{tag}]")
            _verify_thor_bolt_texture(b_out, fname)


    # 11. 批处理解压后的全套 8 张火雷共鸣素材包 + 熔岩地痕双图拆分
    if args.process_resonance_pack:
        # (1) 3 张 9:16 大折角主雷：底噪 <14/255 归零，仅左右 8% 羽化（保持上下贯通），576x1024
        for idx in (1, 2, 3):
            fname = f"thor_bolt_0{idx}.png"
            fpath = out_dir / fname
            if fpath.exists():
                b_out = _process_thor_bolt_9x16(Image.open(fpath), (576, 1024), feather_x=0.08)
                b_out.save(fpath, format="PNG", optimize=True)
                print(f"[OK] {fpath} -> {b_out.size} ({b_out.mode}) [pack]")
                _verify_thor_bolt_texture(b_out, fname)

        # (2) lightning_target_wrap.png & fire_burst_plume.png：底噪 <14/255 归零，四周 8% 径向羽化，512x512
        wrap_path = out_dir / "lightning_target_wrap.png"
        if wrap_path.exists():
            wrap_out = _process_radial_black_bg(Image.open(wrap_path), (512, 512), radial_margin=0.08, strip_purple=True)
            wrap_out.save(wrap_path, format="PNG", optimize=True)
            print(f"[OK] {wrap_path} -> {wrap_out.size} ({wrap_out.mode}) [pack]")
            _verify_lightning_texture(wrap_out, "lightning_target_wrap.png")

        plume_path = out_dir / "fire_burst_plume.png"
        if plume_path.exists():
            plume_out = _process_radial_black_bg(Image.open(plume_path), (512, 512), radial_margin=0.08, strip_purple=False)
            plume_out.save(plume_path, format="PNG", optimize=True)
            print(f"[OK] {plume_path} -> {plume_out.size} ({plume_out.mode}) [pack]")
            _verify_radial_texture(plume_out, "fire_burst_plume.png")

        # (3) dark_smoke_wisp.png：亮度转 Alpha，RGB 统一填深炭黑 #1A1715，512x512 真透明 PNG
        smoke_path = out_dir / "dark_smoke_wisp.png"
        if smoke_path.exists():
            smoke_out = _build_luma_alpha_rgba(
                Image.open(smoke_path), CHARCOAL_RGB, (512, 512), radial_start=0.72, gamma=0.78
            )
            smoke_out.save(smoke_path, format="PNG", optimize=True)
            print(f"[OK] {smoke_path} -> {smoke_out.size} ({smoke_out.mode}) [pack]")
            _verify_rgba_texture(smoke_out, "dark_smoke_wisp.png")

        # (4) ground_dust_shockwave.png：亮度转 Alpha，RGB 统一填柔和冷灰白 #D8DDE6，四周径向羽化，512x512 真透明 PNG
        dust_path = out_dir / "ground_dust_shockwave.png"
        if dust_path.exists():
            dust_out = _build_luma_alpha_rgba(
                Image.open(dust_path), DUST_LIGHT_RGB, (512, 512), radial_start=0.78, gamma=0.84
            )
            dust_out.save(dust_path, format="PNG", optimize=True)
            print(f"[OK] {dust_path} -> {dust_out.size} ({dust_out.mode}) [pack]")
            _verify_rgba_texture(dust_out, "ground_dust_shockwave.png")

        # (5) ground_fissure_molten.png -> scorch_fissure_albedo.png (RGBA) + scorch_fissure_emission.png (RGB)
        fissure_path = out_dir / "ground_fissure_molten.png"
        if fissure_path.exists():
            f_alb, f_emi = _split_molten_fissure_decal(Image.open(fissure_path), (512, 512))
            alb_path = out_dir / "scorch_fissure_albedo.png"
            emi_path = out_dir / "scorch_fissure_emission.png"
            f_alb.save(alb_path, format="PNG", optimize=True)
            f_emi.save(emi_path, format="PNG", optimize=True)
            print(f"[OK] {alb_path} -> {f_alb.size} ({f_alb.mode}) [pack-split]")
            _verify_rgba_texture(f_alb, "scorch_fissure_albedo.png")
            print(f"[OK] {emi_path} -> {f_emi.size} ({f_emi.mode}) [pack-split]")
            _verify_radial_texture(f_emi, "scorch_fissure_emission.png")


if __name__ == "__main__":
    main()
