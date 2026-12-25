import math
import random
import bpy
import bmesh
from mathutils import Vector

from courtyard_lib import (
    get_pbr_material,
    create_mesh_obj,
    add_beveled_box_bm,
    add_cylinder_bm,
    add_tile_roof_slope_bm,
    add_dougong_bm,
    join_and_normalize_bottom_center,
)


def build_north_portal_gate(col=None):
    """
    北侧宏伟风化古遗址石牌坊/石门（高约 7.2m、宽约 8.6m）
    - 三间四柱结构：中央主门洞净宽 3.2m、净高 4.4m（完全留空挂冷蓝银裂隙特效）
    - 两侧次间配雕石栏板/残缺石窗格与厚重抱鼓石柱础
    - 多层石雕额枋、牌匾框、东方石斗拱、三叠飞檐翘角立体石瓦顶
    """
    mat_granite = get_pbr_material(
        "02_granite_moss",
        mat_name="Mat_Portal_Granite",
        uv_scale=0.50,
        tint=(0.68, 0.74, 0.78),
        saturation=0.28,
        value_mult=0.72,
        rough_min=0.80,
        rough_max=0.92,
        specular=0.28,
        normal_strength=1.15,
        top_moss=True,
    )
    mat_dark_stone = get_pbr_material(
        "01_flagstone",
        mat_name="Mat_Portal_DarkStone",
        uv_scale=0.60,
        tint=(0.46, 0.52, 0.58),
        saturation=0.14,
        value_mult=0.62,
        rough_min=0.80,
        rough_max=0.92,
        specular=0.25,
        normal_strength=1.05,
    )
    mat_roof = get_pbr_material(
        "06_roof_tiles",
        mat_name="Mat_Portal_RoofTile",
        uv_scale=1.1,
        tint=(0.48, 0.54, 0.60),
        saturation=0.14,
        value_mult=0.68,
        rough_min=0.74,
        rough_max=0.86,
        specular=0.28,
        normal_strength=1.15,
    )

    bm_stone = bmesh.new()
    bm_trim = bmesh.new()
    bm_roof = bmesh.new()

    # 1. 四根主柱坐标（中门洞净宽 3.2m -> 内柱中心在 ±1.92m，外柱中心在 ±3.82m）
    inner_x = 1.92
    outer_x = 3.82
    pillar_specs = [
        (-outer_x, 0.54, 4.75, 11),
        (-inner_x, 0.64, 5.85, 22),
        (inner_x, 0.64, 5.85, 33),
        (outer_x, 0.54, 4.75, 44),
    ]

    for px, pw, ph, seed in pillar_specs:
        # 须弥石座（三层台阶式底座）
        add_beveled_box_bm(bm_stone, (pw * 2.15, pw * 2.25, 0.28), (px, 0, 0.14), bevel_width=0.035, subdiv=2, chip_amp=0.012, seed=seed)
        add_beveled_box_bm(bm_trim, (pw * 1.75, pw * 1.85, 0.22), (px, 0, 0.39), bevel_width=0.028, subdiv=1, chip_amp=0.008, seed=seed + 1)
        add_beveled_box_bm(bm_stone, (pw * 1.45, pw * 1.55, 0.30), (px, 0, 0.65), bevel_width=0.025, subdiv=1, chip_amp=0.009, seed=seed + 2)

        # 前后夹柱抱鼓石（东方石牌坊灵魂特征）
        for sy in (-1, 1):
            add_beveled_box_bm(
                bm_stone,
                (pw * 0.62, 0.68, 0.92),
                (px, sy * (pw * 0.5 + 0.34), 0.74),
                bevel_width=0.04,
                subdiv=2,
                chip_amp=0.01,
                seed=seed + (3 if sy > 0 else 4),
            )
            # 抱鼓圆雕石鼓
            add_cylinder_bm(
                bm_trim,
                radius_bottom=0.26,
                radius_top=0.26,
                depth=pw * 0.52,
                segments=14,
                center=(px, sy * (pw * 0.5 + 0.52), 1.12),
                rot=(0, math.pi * 0.5, 0),
                bevel_width=0.02,
            )

        # 柱身（分三段粗凿巨石垒砌，带真实拼缝与风化崩边）
        z_cur = 0.80
        seg_count = 4
        seg_h = (ph - z_cur) / seg_count
        for s_idx in range(seg_count):
            taper = 1.0 - s_idx * 0.03
            w_s = pw * taper
            add_beveled_box_bm(
                bm_stone,
                (w_s, w_s, seg_h - 0.015),
                (px, 0, z_cur + seg_h * 0.5),
                bevel_width=0.032,
                subdiv=2,
                chip_amp=0.011,
                seed=seed + 10 + s_idx,
            )
            # 柱身凹槽石环
            if s_idx > 0:
                add_beveled_box_bm(
                    bm_trim,
                    (w_s + 0.05, w_s + 0.05, 0.06),
                    (px, 0, z_cur),
                    bevel_width=0.012,
                )
            z_cur += seg_h

        # 柱头石斗
        add_beveled_box_bm(bm_trim, (pw * 1.32, pw * 1.32, 0.22), (px, 0, ph + 0.11), bevel_width=0.025)

    # 2. 两侧次间矮石槛与石雕栏板（保留通透感，烘托中门宏伟）
    for side in (-1, 1):
        cx = side * (inner_x + outer_x) * 0.5
        span = (outer_x - inner_x) - 0.58
        # 底部石槛
        add_beveled_box_bm(bm_stone, (span, 0.44, 0.34), (cx, 0, 0.17), bevel_width=0.025, subdiv=1, chip_amp=0.008, seed=100 + side)
        # 上部次间双层额枋 + 透雕花格
        add_beveled_box_bm(bm_stone, (span + 0.3, 0.42, 0.36), (cx, 0, 3.65), bevel_width=0.025, subdiv=1, chip_amp=0.009, seed=105 + side)
        add_beveled_box_bm(bm_stone, (span + 0.3, 0.46, 0.38), (cx, 0, 4.35), bevel_width=0.025, subdiv=1, chip_amp=0.009, seed=108 + side)
        # 额枋间短石柱（字牌格）
        for k in (-0.38, 0.0, 0.38):
            add_beveled_box_bm(bm_trim, (0.14, 0.24, 0.34), (cx + k, 0, 4.00), bevel_width=0.014)
        # 次间斗拱
        for dx in (-0.42, 0.42):
            add_dougong_bm(bm_trim, center=(cx + dx, 0, 4.52), scale=0.72)

    # 3. 中央主间（门洞净高 4.42m 完全留空！上方重檐石梁与巨型牌匾）
    main_span = inner_x * 2.0 + 0.36
    # 下层大额枋（底面在 Z = 4.42m）
    add_beveled_box_bm(bm_stone, (main_span, 0.62, 0.48), (0, 0, 4.66), bevel_width=0.032, subdiv=2, chip_amp=0.012, seed=201)
    # 雀替斜撑（门洞两侧角部，勾勒东方古门弧度）
    for side in (-1, 1):
        add_beveled_box_bm(
            bm_trim,
            (0.62, 0.34, 0.36),
            (side * (inner_x - 0.48), 0, 4.34),
            rot=(0, side * 0.28, 0),
            bevel_width=0.02,
        )
    # 牌匾框与厚重石匾（古遗址铭文石匾）
    add_beveled_box_bm(bm_trim, (2.35, 0.50, 0.72), (0, 0, 5.26), bevel_width=0.025)
    add_beveled_box_bm(bm_stone, (1.92, 0.56, 0.52), (0, 0, 5.26), bevel_width=0.018, subdiv=1, chip_amp=0.006, seed=205)
    # 牌匾两侧透雕花板柱
    for side in (-1, 1):
        add_beveled_box_bm(bm_trim, (0.18, 0.36, 0.68), (side * 1.48, 0, 5.26), bevel_width=0.015)
    # 上层大额枋
    add_beveled_box_bm(bm_stone, (main_span + 0.25, 0.66, 0.42), (0, 0, 5.82), bevel_width=0.028, subdiv=2, chip_amp=0.01, seed=210)
    # 主楼斗拱排（5 朵恢弘石斗拱）
    for dx in (-1.6, -0.8, 0.0, 0.8, 1.6):
        add_dougong_bm(bm_trim, center=(dx, 0, 6.00), scale=0.88)

    # 4. 立体石瓦重檐屋顶（主楼高顶 + 两侧次楼翼顶，总高约 7.25m）
    # 主楼屋顶（宽 4.75m，脊高 7.12m）
    main_roof_w = 4.75
    main_ridge_z = 7.10
    pitch = math.radians(27.0)
    slope_l = 1.45
    add_tile_roof_slope_bm(bm_roof, main_roof_w, slope_l, pitch, origin=(0, 0, main_ridge_z), facing_y=1, tile_spacing=0.20, curve_up=0.08)
    add_tile_roof_slope_bm(bm_roof, main_roof_w, slope_l, pitch, origin=(0, 0, main_ridge_z), facing_y=-1, tile_spacing=0.20, curve_up=0.08)
    # 主正脊 + 两端厚重石雕鸱吻
    add_beveled_box_bm(bm_trim, (main_roof_w + 0.16, 0.26, 0.24), (0, 0, main_ridge_z + 0.11), bevel_width=0.025)
    for side in (-1, 1):
        add_beveled_box_bm(
            bm_trim,
            (0.32, 0.30, 0.44),
            (side * (main_roof_w * 0.5 - 0.08), 0, main_ridge_z + 0.32),
            rot=(0, -side * 0.14, 0),
            bevel_width=0.028,
        )
    # 山墙封檐板
    for side in (-1, 1):
        add_beveled_box_bm(bm_stone, (0.24, 1.85, 0.46), (side * (main_roof_w * 0.5 - 0.32), 0, main_ridge_z - 0.34), bevel_width=0.02)

    # 两侧次楼檐顶（脊高 5.55m）
    side_roof_w = 2.65
    side_ridge_z = 5.55
    side_slope = 1.15
    for side in (-1, 1):
        cx = side * 3.12
        add_tile_roof_slope_bm(bm_roof, side_roof_w, side_slope, math.radians(26.0), origin=(cx, 0, side_ridge_z), facing_y=1, tile_spacing=0.19, curve_up=0.06)
        add_tile_roof_slope_bm(bm_roof, side_roof_w, side_slope, math.radians(26.0), origin=(cx, 0, side_ridge_z), facing_y=-1, tile_spacing=0.19, curve_up=0.06)
        add_beveled_box_bm(bm_trim, (side_roof_w + 0.12, 0.22, 0.20), (cx, 0, side_ridge_z + 0.09), bevel_width=0.02)
        # 外端翘角脊兽
        add_beveled_box_bm(
            bm_trim,
            (0.24, 0.24, 0.32),
            (cx + side * (side_roof_w * 0.5 - 0.06), 0, side_ridge_z + 0.25),
            rot=(0, -side * 0.16, 0),
            bevel_width=0.022,
        )

    o1 = create_mesh_obj("Portal_Stone", bm_stone, mat_granite, col, uv_scale=0.45)
    o2 = create_mesh_obj("Portal_Trim", bm_trim, mat_dark_stone, col, uv_scale=0.55)
    o3 = create_mesh_obj("Portal_Roof", bm_roof, mat_roof, col, uv_scale=0.85)
    return join_and_normalize_bottom_center([o1, o2, o3], "env_north_portal_gate", col)


def build_stone_stairs(col=None):
    """
    宽约 4.6m、逐级磨损风化的古石阶（7 级台阶 + 两侧厚重石垂带与低矮望柱）
    每级台阶由多块错缝拼砌的独立条石组成，含磨损倒角与微小沉降起伏
    """
    mat_granite = get_pbr_material(
        "02_granite_moss",
        mat_name="Mat_Stairs_Granite",
        uv_scale=0.60,
        tint=(0.66, 0.72, 0.76),
        saturation=0.26,
        value_mult=0.70,
        rough_min=0.80,
        rough_max=0.92,
        specular=0.26,
        normal_strength=1.15,
        top_moss=True,
    )
    mat_tread = get_pbr_material(
        "01_flagstone",
        mat_name="Mat_Stairs_Tread",
        uv_scale=0.70,
        tint=(0.44, 0.50, 0.58),
        saturation=0.12,
        value_mult=0.58,
        rough_min=0.80,
        rough_max=0.92,
        specular=0.30,
        normal_strength=1.15,
        wet_puddle=True,
    )

    bm_tread = bmesh.new()
    bm_side = bmesh.new()
    rng = random.Random(42)

    num_steps = 7
    stair_w = 4.20  # 踏面净宽 4.2m，含两侧垂带总宽 4.8m
    step_d = 0.42
    step_h = 0.175

    # 实体底层承托石基
    total_d = num_steps * step_d
    total_h = num_steps * step_h

    for i in range(num_steps):
        z_top = (i + 1) * step_h
        y_center = (i + 0.5) * step_d - total_d * 0.5
        # 下方垫层（防悬空）
        if i > 0:
            add_beveled_box_bm(
                bm_side,
                (stair_w - 0.04, step_d + 0.04, z_top - step_h + 0.02),
                (0, y_center, (z_top - step_h) * 0.5),
                bevel_width=0.015,
            )

        # 每级由 4~5 块错缝独立条石拼成
        cols = 5 if i % 2 == 0 else 4
        # 生成不均匀宽度切分
        weights = [rng.uniform(0.78, 1.25) for _ in range(cols)]
        w_sum = sum(weights)
        x_cursor = -stair_w * 0.5
        for c in range(cols):
            bw = (weights[c] / w_sum) * stair_w
            bx = x_cursor + bw * 0.5
            x_cursor += bw
            # 中心区域略微踩踏下凹磨损
            wear_dip = -0.012 * math.exp(-((bx / 1.4) ** 2))
            dz = rng.uniform(-0.006, 0.006) + wear_dip
            add_beveled_box_bm(
                bm_tread,
                (bw - 0.018, step_d + 0.025, step_h + 0.015),
                (bx, y_center, z_top - step_h * 0.5 + dz),
                rot=(rng.uniform(-0.008, 0.008), rng.uniform(-0.008, 0.008), rng.uniform(-0.005, 0.005)),
                bevel_width=0.022,
                bevel_segments=2,
                subdiv=1,
                chip_amp=0.008,
                seed=300 + i * 10 + c,
            )

    # 两侧厚重阶梯式青石垂带（护栏石墙）+ 首尾古拙石望柱
    cheek_w = 0.32
    slope_angle = math.atan2(total_h, total_d)
    cheek_len = math.hypot(total_d, total_h) + 0.18
    for side in (-1, 1):
        cx = side * (stair_w * 0.5 + cheek_w * 0.5)
        # 斜向主垂带石梁
        add_beveled_box_bm(
            bm_side,
            (cheek_w, cheek_len, 0.42),
            (cx, 0.0, total_h * 0.5 + 0.16),
            rot=(slope_angle, 0, 0),
            bevel_width=0.028,
            subdiv=2,
            chip_amp=0.01,
            seed=500 + side,
        )
        # 垂带下方填充块
        for i in range(num_steps):
            z_h = (i + 1) * step_h + 0.12
            y_c = (i + 0.5) * step_d - total_d * 0.5
            add_beveled_box_bm(
                bm_side,
                (cheek_w - 0.02, step_d + 0.02, z_h),
                (cx, y_c, z_h * 0.5),
                bevel_width=0.018,
            )
        # 前端低矮望柱（石蹲柱）
        add_beveled_box_bm(
            bm_side,
            (0.42, 0.42, 0.62),
            (cx, -total_d * 0.5 - 0.14, 0.31),
            bevel_width=0.03,
            subdiv=1,
            chip_amp=0.009,
            seed=520 + side,
        )
        add_beveled_box_bm(
            bm_side,
            (0.36, 0.36, 0.14),
            (cx, -total_d * 0.5 - 0.14, 0.68),
            bevel_width=0.025,
        )
        # 顶端望柱
        add_beveled_box_bm(
            bm_side,
            (0.42, 0.42, total_h + 0.48),
            (cx, total_d * 0.5 + 0.14, (total_h + 0.48) * 0.5),
            bevel_width=0.03,
            subdiv=1,
            chip_amp=0.009,
            seed=540 + side,
        )
        add_beveled_box_bm(
            bm_side,
            (0.36, 0.36, 0.14),
            (cx, total_d * 0.5 + 0.14, total_h + 0.54),
            bevel_width=0.025,
        )

    o1 = create_mesh_obj("Stairs_Treads", bm_tread, mat_tread, col, uv_scale=0.55)
    o2 = create_mesh_obj("Stairs_Cheeks", bm_side, mat_granite, col, uv_scale=0.50)
    return join_and_normalize_bottom_center([o1, o2], "env_stone_stairs", col)
