#!/usr/bin/env python3
"""
长刀 2 技能纯火标杆重构 —— Nano Banana 专属灰度贴图轻量后处理脚本
职责：
1. 强制转为纯黑白无色灰度（R=G=B，零色相饱和度），压平 JPEG 暗部压缩噪底至纯黑 #000000；
2. fire_slash_flow.png：横向 U 无缝循环融合 + 上下 V 边界纯黑平滑羽化（零裁边）；
3. fire_slash_erosion.png：双向 2D 无缝循环融合 + 全动态范围平滑归一（供 UV 扰动与 smoothstep 侵蚀溶解）；
4. fire_slash_smoke.png：四周宽安全黑边径向归零羽化（确保边界 100% 为 #000000 无硬切边）。
"""

from __future__ import annotations

import argparse
from pathlib import Path
import numpy as np
from PIL import Image


def smoothstep_np(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    denom = edge1 - edge0
    if abs(denom) < 1e-6:
        return np.where(x >= edge1, 1.0, 0.0).astype(np.float32)
    t = np.clip((x - edge0) / denom, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def make_seamless_x(arr: np.ndarray, blend_ratio: float = 0.12) -> np.ndarray:
    h, w = arr.shape
    half = w // 2
    shifted = np.roll(arr, half, axis=1)
    band = max(8, int(round(w * blend_ratio)))
    xs = np.arange(w, dtype=np.float32)
    dist = np.abs(xs - float(w - half))
    t = smoothstep_np(0.0, float(band), dist)[None, :]
    return arr * (1.0 - t) + shifted * t


def make_seamless_y(arr: np.ndarray, blend_ratio: float = 0.12) -> np.ndarray:
    h, w = arr.shape
    half = h // 2
    shifted = np.roll(arr, half, axis=0)
    band = max(8, int(round(h * blend_ratio)))
    ys = np.arange(h, dtype=np.float32)
    dist = np.abs(ys - float(h - half))
    t = smoothstep_np(0.0, float(band), dist)[:, None]
    return arr * (1.0 - t) + shifted * t


def clean_luma(path: Path, size: tuple[int, int], floor_val: float, gamma: float = 1.0) -> np.ndarray:
    img = Image.open(path).convert("L").resize(size, Image.Resampling.LANCZOS)
    arr = np.asarray(img, dtype=np.float32) / 255.0
    arr = np.clip((arr - floor_val) / max(1.0 - floor_val, 1e-5), 0.0, 1.0)
    if abs(gamma - 1.0) > 1e-4:
        arr = np.power(arr, gamma)
    p998 = float(np.percentile(arr, 99.8))
    if p998 > 0.15:
        arr = np.clip(arr / p998, 0.0, 1.0)
    return arr


def save_pure_grayscale_rgb(arr: np.ndarray, out_path: Path) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    u8 = np.clip(np.round(arr * 255.0), 0, 255).astype(np.uint8)
    rgb = np.stack([u8, u8, u8], axis=-1)
    Image.fromarray(rgb, mode="RGB").save(out_path, format="PNG", optimize=True)


def process_all(flow_src: Path, erosion_src: Path, smoke_src: Path, out_dir: Path) -> None:
    # 1. 主火浪横向流火灰度图：U 轴无缝循环，V 轴上下边缘纯黑 #000000 零裁边
    flow = clean_luma(flow_src, (1024, 1024), floor_val=12.0 / 255.0, gamma=1.02)
    flow = make_seamless_x(flow, blend_ratio=0.14)
    v = np.linspace(0.0, 1.0, flow.shape[0], dtype=np.float32)[:, None]
    v_guard = smoothstep_np(0.015, 0.12, v) * smoothstep_np(0.985, 0.86, v)
    flow = flow * v_guard
    flow[0, :] = 0.0
    flow[-1, :] = 0.0
    flow_out = out_dir / "fire_slash_flow.png"
    save_pure_grayscale_rgb(flow, flow_out)

    # 2. 火焰湍流侵蚀噪波灰度图：U/V 双向 2D 无缝循环，保留纯黑底穴与连续灰度梯度
    erosion = clean_luma(erosion_src, (1024, 1024), floor_val=10.0 / 255.0, gamma=0.96)
    erosion = make_seamless_x(erosion, blend_ratio=0.14)
    erosion = make_seamless_y(erosion, blend_ratio=0.14)
    # 再次压实纯黑谷底（确保存在真实 #000000 黑底且动态跨度饱满）
    e_min = float(np.percentile(erosion, 6.0))
    e_max = float(np.percentile(erosion, 99.6))
    erosion = np.clip((erosion - e_min) / max(e_max - e_min, 1e-5), 0.0, 1.0)
    erosion_out = out_dir / "fire_slash_erosion.png"
    save_pure_grayscale_rgb(erosion, erosion_out)

    # 3. 暗烟托底体积云团灰度图：四周纯黑 #000000 宽边距，杜绝任何矩形裁边
    smoke = clean_luma(smoke_src, (512, 512), floor_val=11.0 / 255.0, gamma=0.95)
    yy, xx = np.mgrid[0:smoke.shape[0], 0:smoke.shape[1]].astype(np.float32)
    nx = (xx / float(smoke.shape[1] - 1)) - 0.5
    ny = (yy / float(smoke.shape[0] - 1)) - 0.5
    rad = np.sqrt(nx * nx + ny * ny)
    radial_guard = smoothstep_np(0.47, 0.33, rad)
    smoke = smoke * radial_guard
    smoke[0, :] = 0.0
    smoke[-1, :] = 0.0
    smoke[:, 0] = 0.0
    smoke[:, -1] = 0.0
    smoke_out = out_dir / "fire_slash_smoke.png"
    save_pure_grayscale_rgb(smoke, smoke_out)

    for name, p in [("flow", flow_out), ("erosion", erosion_out), ("smoke", smoke_out)]:
        im = Image.open(p)
        a = np.asarray(im)
        max_chroma = int(np.max(np.abs(a[:, :, 0].astype(int) - a[:, :, 1].astype(int))) +
                         np.max(np.abs(a[:, :, 1].astype(int) - a[:, :, 2].astype(int))))
        black_pct = float(np.mean(a[:, :, 0] == 0) * 100.0)
        border_top_bot = int(max(a[0, :, 0].max(), a[-1, :, 0].max()))
        border_all = int(max(border_top_bot, a[:, 0, 0].max(), a[:, -1, 0].max()))
        print(
            f"[{name}] path={p} size={im.size} max_chroma_diff={max_chroma} "
            f"pure_black_px={black_pct:.1f}% top_bot_max={border_top_bot} all_border_max={border_all} peak={int(a.max())}"
        )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--flow", type=Path, required=True)
    parser.add_argument("--erosion", type=Path, required=True)
    parser.add_argument("--smoke", type=Path, required=True)
    parser.add_argument("--out-dir", type=Path, required=True)
    args = parser.parse_args()
    process_all(args.flow, args.erosion, args.smoke, args.out_dir)


if __name__ == "__main__":
    main()
