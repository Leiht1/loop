import math
import random
import bpy
import bmesh
from mathutils import Vector, Matrix

from courtyard_lib import (
    get_pbr_material,
    get_lantern_paper_material,
    create_mesh_obj,
    add_beveled_box_bm,
    add_cylinder_bm,
    apply_box_uv_obj,
    join_and_normalize_bottom_center,
)


def _eval_v_slash_depth(x, z, p0, p1, arc_bow, max_width, max_depth):
    """
    计算点 (x, z) 到带微弧度挥剑轨迹的 V 型剑痕凹陷深度：
    - 两头尖细平滑收敛至 0（sin(pi * t)^1.2）
    - 中段略深，横截面呈锐利 V 型（内壁平滑有法线受光，绝不死黑）
    """
    ax, az = p0
    bx, bz = p1
    dx, dz = bx - ax, bz - az
    seg_len = math.hypot(dx, dz)
    if seg_len < 1e-5:
        return 0.0
    ux, uz = dx / seg_len, dz / seg_len
    # 法向（垂直于线段）
    nx, nz = -uz, ux

    rx, rz = x - ax, z - az
    t = (rx * ux + rz * uz) / seg_len
    if t <= 0.0 or t >= 1.0:
        return 0.0

    # 带轻微弧度的挥剑中心线偏移
    bow_offset = math.sin(t * math.pi) * arc_bow
    perp_dist = abs((rx * nx + rz * nz) - bow_offset)

    # 两头尖细的包络曲线
    taper = math.sin(t * math.pi) ** 1.15
    local_half_w = max_width * 0.5 * taper
    if local_half_w < 1e-4 or perp_dist >= local_half_w:
        return 0.0

    # V 型锐利截面（中心最深，边缘略带微崩唇边）
    u = perp_dist / local_half_w
    depth = max_depth * taper * ((1.0 - u) ** 1.35)
    return depth


def build_sword_stele(col=None):
    """
    东侧厚重沧桑藏武古石碑（总高 3.05m、碑身宽 1.18m、厚 0.38m）
    - 三层粗凿冷青灰花岗岩底座（与碑身浑然一体）
    - 碑身正面雕刻 4 道两头尖细、中段略深、带微弧度的 V 型斜劈剑痕（内壁正常受光不死黑）
    - 碑身边缘做轻微自然崩缺，整体厚重稳实
    """
    mat_granite = get_pbr_material(
        "02_granite_moss",
        mat_name="Mat_Stele_Granite",
        uv_scale=0.55,
        tint=(0.66, 0.72, 0.76),
        saturation=0.25,
        value_mult=0.72,
        rough_min=0.80,
        rough_max=0.92,
        specular=0.26,
        normal_strength=1.18,
        top_moss=True,
    )
    mat_base = get_pbr_material(
        "02_granite_moss",
        mat_name="Mat_Stele_BaseGranite",
        uv_scale=0.58,
        tint=(0.58, 0.64, 0.68),
        saturation=0.22,
        value_mult=0.66,
        rough_min=0.82,
        rough_max=0.94,
        specular=0.24,
        normal_strength=1.20,
        top_moss=True,
    )

    # 1. 三层粗凿冷青灰花岗岩底座
    bm_base = bmesh.new()
    add_beveled_box_bm(bm_base, (1.76, 1.02, 0.24), (0, 0, 0.12), bevel_width=0.032, subdiv=2, chip_amp=0.011, seed=801)
    add_beveled_box_bm(bm_base, (1.52, 0.84, 0.18), (0, 0, 0.33), bevel_width=0.026, subdiv=2, chip_amp=0.009, seed=802)
    add_beveled_box_bm(bm_base, (1.38, 0.72, 0.22), (0, 0, 0.53), bevel_width=0.026, subdiv=2, chip_amp=0.009, seed=803)
    obj_base = create_mesh_obj("Stele_Base", bm_base, mat_base, col, uv_scale=0.55)

    # 2. 高密细分流形石碑身（直接几何雕刻 V 型弧形剑痕，保证法线连贯、受光自然）
    bm_body = bmesh.new()
    # 使用高密三维网格盒（X=24, Y=6, Z=44）确保剑痕锋利顺滑
    nx, ny, nz = 28, 6, 48
    w, d, h = 1.18, 0.38, 2.44
    z0 = 0.61

    # 构造 4 道长短错落、两头尖细、略带弧度的 V 型斜劈剑痕
    # (p0, p1, arc_bow, max_width, max_depth)
    slashes = [
        ((-0.44, 2.38), (0.48, 2.02), 0.055, 0.115, 0.048),   # 上方主斜劈大剑痕（弧形利落）
        ((-0.46, 1.56), (0.38, 1.92), -0.045, 0.095, 0.040),  # 中部交叉反手剑痕
        ((-0.18, 1.48), (0.46, 1.24), 0.032, 0.082, 0.034),   # 中右短挑剑痕
        ((-0.38, 0.96), (0.14, 1.22), -0.025, 0.070, 0.028),  # 左下凌厉收剑痕
    ]

    # 生成外表面网格（通过创建细分立方体并重塑顶点位置）
    bmesh.ops.create_cube(bm_body, size=1.0)
    # 沿各轴切分以达到高分辨率
    bmesh.ops.subdivide_edges(bm_body, edges=list(bm_body.edges), cuts=14, use_grid_fill=True)
    # 再对正面 (-Y) 与边缘局部细分一次，让 V 型剑痕更锋利
    front_edges = [e for e in bm_body.edges if all(v.co.y < -0.35 for v in e.verts)]
    bmesh.ops.subdivide_edges(bm_body, edges=front_edges, cuts=1, use_grid_fill=True)

    rng = random.Random(812)
    for v in bm_body.verts:
        # 归一化原始立方体坐标 [-0.5, 0.5]
        ux, uy, uz = v.co.x, v.co.y, v.co.z
        x = ux * w
        y = uy * d
        z = z0 + (uz + 0.5) * h

        # 1. 顶部古碑圆拱弧顶（平滑收弧）
        if z > 2.52:
            t_top = min(1.0, (z - 2.52) / 0.53)
            arch_drop = (1.0 - math.sqrt(max(0.0, 1.0 - min(1.0, (abs(x) / 0.61) ** 2)))) * 0.34 * t_top
            z -= arch_drop
            x *= (1.0 - 0.05 * t_top)

        # 2. 古碑向上微收分 + 倒角圆润化边角
        h_ratio = max(0.0, (z - z0) / h)
        x *= (1.0 - 0.045 * h_ratio)
        y *= (1.0 - 0.09 * h_ratio)

        # 3. 碑身边缘仅做轻微自然局部崩缺（右上角与左侧边缘小块风化崩落）
        d_chip1 = math.hypot(x - 0.54, z - 2.66)
        if d_chip1 < 0.24:
            k = (1.0 - d_chip1 / 0.24) ** 1.6
            x -= 0.095 * k
            z -= 0.055 * k
            y += 0.03 * k if uy < 0 else -0.02 * k
        d_chip2 = math.hypot(x + 0.57, z - 1.54)
        if d_chip2 < 0.18:
            k = (1.0 - d_chip2 / 0.18) ** 1.7
            x += 0.065 * k

        # 4. 正面 (-Y) 雕刻 4 道两头尖细 V 型弧形剑痕
        if uy < -0.35:
            total_slash = 0.0
            for p0, p1, bow, sw, sd in slashes:
                total_slash = max(total_slash, _eval_v_slash_depth(x, z, p0, p1, bow, sw, sd))
            y += total_slash

        # 5. 自然粗凿石面微起伏
        n_val = math.sin(x * 12.1 + z * 6.8) * math.cos(y * 14.3 - z * 5.7)
        x += n_val * 0.006 + rng.uniform(-0.002, 0.002)
        y += n_val * 0.007 + rng.uniform(-0.002, 0.002)

        v.co = Vector((x, y, z))

    obj_body = create_mesh_obj("Stele_Body", bm_body, mat_granite, col, uv_scale=0.58, smooth=True)
    apply_box_uv_obj(obj_body, scale=0.58)
    return join_and_normalize_bottom_center([obj_base, obj_body], "prop_sword_stele", col)


def build_stone_lantern(col=None):
    """
    东方古建雕刻石灯笼（几何锁死不动，仅升级为沉稳降噪点风化花岗岩材质）
    """
    mat_granite = get_pbr_material(
        "02_granite_moss",
        mat_name="Mat_Lantern_Granite",
        uv_scale=0.75,
        tint=(0.66, 0.72, 0.76),
        saturation=0.25,
        value_mult=0.72,
        rough_min=0.80,
        rough_max=0.92,
        specular=0.26,
        normal_strength=1.15,
        top_moss=True,
    )
    mat_paper = get_lantern_paper_material("Mat_StoneLantern_Core")

    bm_stone = bmesh.new()
    bm_core = bmesh.new()

    # 1. 六角基座
    add_cylinder_bm(bm_stone, 0.44, 0.40, 0.14, segments=6, center=(0, 0, 0.07), bevel_width=0.015)
    add_cylinder_bm(bm_stone, 0.34, 0.28, 0.14, segments=6, center=(0, 0, 0.21), bevel_width=0.014)
    add_cylinder_bm(bm_stone, 0.24, 0.26, 0.10, segments=6, center=(0, 0, 0.33), bevel_width=0.012)

    # 2. 束腰六角石柱
    add_cylinder_bm(bm_stone, 0.155, 0.135, 0.62, segments=6, center=(0, 0, 0.69), bevel_width=0.012)
    add_cylinder_bm(bm_stone, 0.18, 0.18, 0.07, segments=6, center=(0, 0, 0.68), bevel_width=0.01)

    # 3. 仰莲中台托盘
    add_cylinder_bm(bm_stone, 0.19, 0.34, 0.16, segments=6, center=(0, 0, 1.08), bevel_width=0.014)
    add_cylinder_bm(bm_stone, 0.36, 0.36, 0.08, segments=6, center=(0, 0, 1.20), bevel_width=0.012)

    # 4. 镂空火袋灯室
    chamber_z0 = 1.24
    chamber_h = 0.38
    chamber_r = 0.24
    for i in range(6):
        ang = i * (2 * math.pi / 6)
        px = math.cos(ang) * chamber_r
        py = math.sin(ang) * chamber_r
        add_beveled_box_bm(
            bm_stone,
            (0.062, 0.062, chamber_h),
            (px, py, chamber_z0 + chamber_h * 0.5),
            rot=(0, 0, ang),
            bevel_width=0.008,
        )
        ang_next = (i + 1) * (2 * math.pi / 6)
        mx = (math.cos(ang) + math.cos(ang_next)) * 0.5 * (chamber_r - 0.01)
        my = (math.sin(ang) + math.sin(ang_next)) * 0.5 * (chamber_r - 0.01)
        am = (ang + ang_next) * 0.5
        add_beveled_box_bm(bm_stone, (0.04, 0.22, 0.055), (mx, my, chamber_z0 + 0.03), rot=(0, 0, am), bevel_width=0.006)
        add_beveled_box_bm(bm_stone, (0.04, 0.22, 0.055), (mx, my, chamber_z0 + chamber_h - 0.03), rot=(0, 0, am), bevel_width=0.006)

    add_cylinder_bm(bm_core, 0.095, 0.095, 0.24, segments=12, center=(0, 0, chamber_z0 + chamber_h * 0.5))

    # 5. 飞檐翘角六角石笠顶
    roof_z0 = chamber_z0 + chamber_h
    add_cylinder_bm(bm_stone, 0.34, 0.48, 0.08, segments=6, center=(0, 0, roof_z0 + 0.04), bevel_width=0.012)
    add_cylinder_bm(bm_stone, 0.52, 0.24, 0.20, segments=6, center=(0, 0, roof_z0 + 0.18), bevel_width=0.015)
    add_cylinder_bm(bm_stone, 0.25, 0.11, 0.10, segments=6, center=(0, 0, roof_z0 + 0.33), bevel_width=0.012)
    for i in range(6):
        ang = i * (2 * math.pi / 6)
        rx = math.cos(ang) * 0.34
        ry = math.sin(ang) * 0.34
        add_beveled_box_bm(
            bm_stone,
            (0.38, 0.055, 0.06),
            (rx, ry, roof_z0 + 0.18),
            rot=(0, 0.42, ang),
            bevel_width=0.008,
        )
        add_beveled_box_bm(
            bm_stone,
            (0.08, 0.065, 0.075),
            (math.cos(ang) * 0.52, math.sin(ang) * 0.52, roof_z0 + 0.12),
            rot=(0, -0.28, ang),
            bevel_width=0.008,
        )

    # 6. 莲花宝珠刹顶
    add_cylinder_bm(bm_stone, 0.12, 0.06, 0.07, segments=12, center=(0, 0, roof_z0 + 0.41))
    bmesh.ops.create_uvsphere(
        bm_stone,
        u_segments=14,
        v_segments=10,
        radius=0.072,
        matrix=Matrix.Translation((0, 0, roof_z0 + 0.50)),
    )

    o1 = create_mesh_obj("StoneLantern_Body", bm_stone, mat_granite, col, uv_scale=0.75)
    o2 = create_mesh_obj("StoneLantern_Core", bm_core, mat_paper, col, uv_scale=1.0, smooth=True)
    return join_and_normalize_bottom_center([o1, o2], "prop_stone_lantern", col)
