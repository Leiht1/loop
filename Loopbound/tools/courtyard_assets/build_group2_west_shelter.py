import math
import random
import bpy
import bmesh
from mathutils import Vector

from courtyard_lib import (
    get_pbr_material,
    get_ember_material,
    create_mesh_obj,
    add_beveled_box_bm,
    add_cylinder_bm,
    add_tile_roof_slope_bm,
    join_and_normalize_bottom_center,
)


def build_west_eave_shelter(col=None):
    """
    西侧青瓦木构挑檐雨棚（宽 5.2m、深 2.6m、檐口高 2.55m、后脊高 3.75m）
    - 三根粗壮深色老木檐柱 + 雕花青石鼓墩柱础
    - 完整木构榫卯：主额枋、穿插枋、雀替斜撑、檩条、密集屋檐椽子
    - 上方完整立体叠压青灰筒瓦屋面与瓦当檐口
    """
    mat_wood = get_pbr_material(
        "05_dark_wood",
        mat_name="Mat_West_DarkWood",
        uv_scale=0.75,
        tint=(0.46, 0.43, 0.40),
        saturation=0.22,
        value_mult=0.40,
        rough_min=0.78,
        rough_max=0.88,
        specular=0.24,
        normal_strength=1.15,
    )
    mat_stone = get_pbr_material(
        "02_granite_moss",
        mat_name="Mat_West_StoneBase",
        uv_scale=0.65,
        tint=(0.66, 0.72, 0.76),
        saturation=0.26,
        value_mult=0.68,
        rough_min=0.80,
        rough_max=0.92,
        specular=0.26,
        normal_strength=1.15,
        top_moss=True,
    )
    mat_roof = get_pbr_material(
        "06_roof_tiles",
        mat_name="Mat_West_RoofTile",
        uv_scale=1.05,
        tint=(0.46, 0.52, 0.58),
        saturation=0.10,
        value_mult=0.62,
        rough_min=0.74,
        rough_max=0.86,
        specular=0.26,
        normal_strength=1.15,
    )

    bm_wood = bmesh.new()
    bm_stone = bmesh.new()
    bm_roof = bmesh.new()

    width = 5.20
    depth = 2.60
    front_y = 0.85
    back_y = -1.05
    front_h = 2.62
    back_h = 3.55

    # 1. 前排 3 根圆木主柱 + 后排 3 根靠墙立柱 + 石鼓墩柱础
    pillar_xs = [-2.20, 0.0, 2.20]
    for px in pillar_xs:
        # 前柱石鼓墩
        add_beveled_box_bm(bm_stone, (0.44, 0.44, 0.14), (px, front_y, 0.07), bevel_width=0.02)
        add_cylinder_bm(bm_stone, 0.19, 0.16, 0.22, segments=14, center=(px, front_y, 0.25), bevel_width=0.015)
        # 前主圆木柱
        add_cylinder_bm(bm_wood, 0.125, 0.115, front_h - 0.34, segments=16, center=(px, front_y, 0.34 + (front_h - 0.34) * 0.5))

        # 后柱石座 + 后方柱（较高，贴靠西墙）
        add_beveled_box_bm(bm_stone, (0.38, 0.38, 0.18), (px, back_y, 0.09), bevel_width=0.018)
        add_beveled_box_bm(bm_wood, (0.20, 0.20, back_h - 0.18), (px, back_y, 0.18 + (back_h - 0.18) * 0.5), bevel_width=0.015)

        # 前后贯通挑梁（托住屋面斜桁）
        add_beveled_box_bm(bm_wood, (0.16, depth + 0.15, 0.20), (px, (front_y + back_y) * 0.5 + 0.12, front_h - 0.06), bevel_width=0.014)
        # 斜向承重桁架梁
        pitch = math.atan2(back_h - front_h, front_y - back_y)
        rafter_len = math.hypot(front_y - back_y, back_h - front_h) + 0.85
        add_beveled_box_bm(
            bm_wood,
            (0.14, rafter_len, 0.16),
            (px, (front_y + back_y) * 0.5 + 0.10, (front_h + back_h) * 0.5 + 0.02),
            rot=(-pitch, 0, 0),
            bevel_width=0.012,
        )
        # 柱顶雀替斜撑（左右 + 前方挑檐斜撑）
        for dx in (-0.36, 0.36):
            if abs(px + dx) < 2.45:
                add_beveled_box_bm(
                    bm_wood,
                    (0.42, 0.10, 0.14),
                    (px + dx, front_y, front_h - 0.28),
                    rot=(0, -math.copysign(0.35, dx), 0),
                    bevel_width=0.01,
                )
        add_beveled_box_bm(
            bm_wood,
            (0.10, 0.44, 0.12),
            (px, front_y + 0.22, front_h - 0.24),
            rot=(0.45, 0, 0),
            bevel_width=0.01,
        )

    # 2. 横向额枋、花板、前后檩条与密集椽子
    add_beveled_box_bm(bm_wood, (width - 0.20, 0.18, 0.22), (0, front_y, front_h - 0.08), bevel_width=0.014)
    add_beveled_box_bm(bm_wood, (width - 0.35, 0.12, 0.12), (0, front_y, front_h - 0.42), bevel_width=0.01)
    # 额枋间竖向矮木格（东方檐廊花格）
    for gx in [x * 0.44 for x in range(-5, 6)]:
        if all(abs(gx - px) > 0.22 for px in pillar_xs):
            add_beveled_box_bm(bm_wood, (0.06, 0.08, 0.26), (gx, front_y, front_h - 0.25), bevel_width=0.006)

    # 4 道横向圆檩条
    pitch = math.atan2(back_h - front_h, front_y - back_y)
    for t in (0.0, 0.33, 0.66, 1.0):
        py = back_y + t * (front_y - back_y + 0.42) - 0.10
        pz = back_h - t * (back_h - front_h + 0.18) + 0.12
        add_cylinder_bm(bm_wood, 0.075, 0.075, width + 0.18, segments=12, center=(0, py, pz), rot=(0, math.pi * 0.5, 0))

    # 密集檐口椽子（17 根）
    num_rafters = 17
    rafter_len = math.hypot(front_y - back_y + 0.65, back_h - front_h + 0.28)
    for i in range(num_rafters):
        rx = -width * 0.48 + i * (width * 0.96 / (num_rafters - 1))
        add_beveled_box_bm(
            bm_wood,
            (0.065, rafter_len, 0.075),
            (rx, (front_y + back_y) * 0.5 + 0.16, (front_h + back_h) * 0.5 + 0.14),
            rot=(-pitch, 0, 0),
            bevel_width=0.006,
        )

    # 3. 立体青瓦单坡屋顶（朝 +Y 倾斜向庭院）
    ridge_y = back_y - 0.22
    ridge_z = back_h + 0.28
    slope_len = 2.95
    add_tile_roof_slope_bm(
        bm_roof,
        width=width + 0.35,
        slope_len=slope_len,
        pitch_rad=pitch,
        origin=(0, ridge_y, ridge_z),
        facing_y=1,
        tile_spacing=0.19,
        curve_up=0.07,
    )
    # 后脊压顶瓦脊
    add_beveled_box_bm(bm_roof, (width + 0.42, 0.24, 0.20), (0, ridge_y, ridge_z + 0.09), bevel_width=0.02)

    o1 = create_mesh_obj("WestShelter_Wood", bm_wood, mat_wood, col, uv_scale=0.65)
    o2 = create_mesh_obj("WestShelter_Stone", bm_stone, mat_stone, col, uv_scale=0.70)
    o3 = create_mesh_obj("WestShelter_Roof", bm_roof, mat_roof, col, uv_scale=0.90)
    return join_and_normalize_bottom_center([o1, o2, o3], "env_west_eave_shelter", col)


def build_weapon_rack(col=None):
    """
    三层古木兵械架（宽 1.72m、高 1.56m、深 0.58m）
    - 精确匹配已有三把武器尺寸：直剑 1.21m、唐横刀 1.56m、斩马刀 1.83m
    - 宽大稳固八字底座 + 雕花牙板 + 双立柱穿插横梁 + 三层带弧形托槽与锻铁加固包角
    """
    mat_wood = get_pbr_material(
        "05_dark_wood",
        mat_name="Mat_Rack_DarkWood",
        uv_scale=1.1,
        tint=(0.44, 0.41, 0.38),
        saturation=0.20,
        value_mult=0.38,
        rough_min=0.78,
        rough_max=0.88,
        specular=0.24,
        normal_strength=1.1,
    )
    mat_iron = get_pbr_material(
        "07_rusted_iron",
        mat_name="Mat_Rack_Iron",
        uv_scale=1.5,
        tint=(0.42, 0.40, 0.38),
        saturation=0.35,
        value_mult=0.55,
        metallic=0.82,
        rough_min=0.58,
        rough_max=0.78,
        normal_strength=1.0,
    )

    bm_wood = bmesh.new()
    bm_iron = bmesh.new()

    post_x = 0.52  # 双立柱间距 1.04m，完美承托 1.21m~1.83m 三把长兵器
    rack_h = 1.52

    # 1. 左右八字稳固脚座 + 底部连接横梁
    for side in (-1, 1):
        px = side * post_x
        # 落地长脚木
        add_beveled_box_bm(bm_wood, (0.11, 0.58, 0.085), (px, 0, 0.0425), bevel_width=0.012)
        # 前后雕花垫脚块
        for sy in (-0.23, 0.23):
            add_beveled_box_bm(bm_wood, (0.13, 0.10, 0.045), (px, sy, 0.0225), bevel_width=0.008)
        # 立柱（略带微倾斜稳重感，或笔直粗壮方柱配斜撑）
        add_beveled_box_bm(bm_wood, (0.095, 0.095, rack_h - 0.08), (px, 0, 0.08 + (rack_h - 0.08) * 0.5), bevel_width=0.012)
        # 前后斜撑稳固脚
        for sy in (-1, 1):
            add_beveled_box_bm(
                bm_wood,
                (0.065, 0.26, 0.07),
                (px, sy * 0.14, 0.18),
                rot=(sy * 0.72, 0, 0),
                bevel_width=0.008,
            )
        # 柱脚与柱头锻铁包角箍
        add_beveled_box_bm(bm_iron, (0.112, 0.112, 0.075), (px, 0, 0.14), bevel_width=0.006)
        add_beveled_box_bm(bm_iron, (0.112, 0.112, 0.065), (px, 0, rack_h - 0.06), bevel_width=0.006)

    # 2. 底部与顶部穿插榫卯横梁（出头榫头）
    add_beveled_box_bm(bm_wood, (post_x * 2 + 0.36, 0.075, 0.11), (0, 0, 0.26), bevel_width=0.01)
    add_beveled_box_bm(bm_wood, (post_x * 2 + 0.44, 0.085, 0.11), (0, 0, rack_h - 0.05), bevel_width=0.012)
    # 顶梁两端翘头卷云收尾
    for side in (-1, 1):
        add_beveled_box_bm(
            bm_wood,
            (0.14, 0.095, 0.13),
            (side * (post_x + 0.24), 0, rack_h - 0.02),
            rot=(0, -side * 0.25, 0),
            bevel_width=0.014,
        )
        # 顶梁下方雕花牙板
        add_beveled_box_bm(
            bm_wood,
            (0.22, 0.055, 0.14),
            (side * (post_x - 0.14), 0, rack_h - 0.16),
            rot=(0, side * 0.35, 0),
            bevel_width=0.008,
        )
        # 锻铁穿榫铁箍
        add_beveled_box_bm(bm_iron, (0.04, 0.105, 0.13), (side * (post_x + 0.09), 0, 0.26), bevel_width=0.004)

    # 3. 三层兵器水平承托爪（错落高度：0.58m 斩马刀, 0.92m 唐横刀, 1.24m 直剑）
    tier_heights = [0.58, 0.92, 1.24]
    for z_t in tier_heights:
        # 背后加固细横木
        add_beveled_box_bm(bm_wood, (post_x * 2 + 0.16, 0.05, 0.06), (0, -0.04, z_t - 0.04), bevel_width=0.007)
        for side in (-1, 1):
            px = side * post_x
            # 向前伸出的木托臂
            add_beveled_box_bm(bm_wood, (0.065, 0.22, 0.055), (px, 0.11, z_t), bevel_width=0.008)
            # 前端翘起的限位挡钩（防止兵器滚落）
            add_beveled_box_bm(
                bm_wood,
                (0.065, 0.05, 0.10),
                (px, 0.21, z_t + 0.045),
                rot=(-0.22, 0, 0),
                bevel_width=0.008,
            )
            # 托臂锻铁固定夹片
            add_beveled_box_bm(bm_iron, (0.082, 0.09, 0.07), (px, 0.02, z_t), bevel_width=0.005)

    o1 = create_mesh_obj("WeaponRack_Wood", bm_wood, mat_wood, col, uv_scale=1.1)
    o2 = create_mesh_obj("WeaponRack_Iron", bm_iron, mat_iron, col, uv_scale=1.6)
    return join_and_normalize_bottom_center([o1, o2], "prop_weapon_rack", col)


def build_iron_brazier(col=None):
    """
    锻铁炭火盆（高 0.86m、口径 0.78m）
    - 四足兽蹄弯曲锻铁架 + 下层交叉铁环稳固架
    - 厚重锻铁火盆体 + 镂空透气铁格 + 铆钉箍圈 + 双环铁耳
    - 盆内堆叠 28 块不规则立体灼热炭块与暗红余烬
    """
    mat_iron = get_pbr_material(
        "07_rusted_iron",
        mat_name="Mat_Brazier_Iron",
        uv_scale=1.6,
        tint=(0.38, 0.36, 0.35),
        saturation=0.32,
        value_mult=0.50,
        metallic=0.84,
        rough_min=0.58,
        rough_max=0.80,
        normal_strength=1.15,
    )
    mat_ember = get_ember_material("Mat_Brazier_Ember")

    bm_iron = bmesh.new()
    bm_ember = bmesh.new()
    rng = random.Random(77)

    # 1. 四足锻铁支脚（带微弯外展与兽蹄脚垫）
    num_legs = 4
    for i in range(num_legs):
        ang = i * (2 * math.pi / num_legs) + math.pi * 0.25
        ca, sa = math.cos(ang), math.sin(ang)
        # 脚垫
        add_cylinder_bm(bm_iron, 0.055, 0.042, 0.05, segments=10, center=(ca * 0.34, sa * 0.34, 0.025))
        # 下段斜脚
        add_beveled_box_bm(
            bm_iron,
            (0.055, 0.055, 0.38),
            (ca * 0.30, sa * 0.30, 0.21),
            rot=(-sa * 0.22, ca * 0.22, ang),
            bevel_width=0.008,
        )
        # 上段抱盆立柱
        add_beveled_box_bm(
            bm_iron,
            (0.058, 0.058, 0.42),
            (ca * 0.32, sa * 0.32, 0.56),
            rot=(sa * 0.16, -ca * 0.16, ang),
            bevel_width=0.008,
        )
        # 铆钉饰扣
        add_cylinder_bm(bm_iron, 0.022, 0.018, 0.03, segments=8, center=(ca * 0.36, sa * 0.36, 0.64), rot=(math.pi * 0.5, 0, ang))

    # 2. 下层交叉稳固铁环与拉杆
    ring_segs = 20
    for k in range(ring_segs):
        a0 = k * (2 * math.pi / ring_segs)
        a1 = (k + 1) * (2 * math.pi / ring_segs)
        am = (a0 + a1) * 0.5
        seg_l = 2 * 0.28 * math.sin(math.pi / ring_segs) + 0.015
        add_beveled_box_bm(
            bm_iron,
            (0.035, seg_l, 0.042),
            (math.cos(am) * 0.28, math.sin(am) * 0.28, 0.24),
            rot=(0, 0, am),
            bevel_width=0.005,
        )
    # 十字交叉底撑
    add_beveled_box_bm(bm_iron, (0.56, 0.04, 0.035), (0, 0, 0.24), rot=(0, 0, math.pi * 0.25), bevel_width=0.004)
    add_beveled_box_bm(bm_iron, (0.56, 0.04, 0.035), (0, 0, 0.24), rot=(0, 0, -math.pi * 0.25), bevel_width=0.004)

    # 3. 锻铁火盆碗体（实底盘 + 镂空栅格侧壁 + 厚重外翻盆沿）
    # 碗底托盘
    add_cylinder_bm(bm_iron, 0.22, 0.31, 0.14, segments=16, center=(0, 0, 0.51), bevel_width=0.01)
    # 镂空透气铁栅栏侧壁（16 根倾斜扁铁肋条）
    num_ribs = 16
    for i in range(num_ribs):
        ang = i * (2 * math.pi / num_ribs)
        ca, sa = math.cos(ang), math.sin(ang)
        add_beveled_box_bm(
            bm_iron,
            (0.032, 0.055, 0.22),
            (ca * 0.335, sa * 0.335, 0.67),
            rot=(sa * 0.26, -ca * 0.26, ang),
            bevel_width=0.005,
        )
    # 中箍与顶沿厚重外翻盆口（16 边形粗铁环）
    for r_rad, r_z, r_w, r_h in [(0.34, 0.66, 0.04, 0.045), (0.385, 0.78, 0.075, 0.052)]:
        for k in range(16):
            am = (k + 0.5) * (2 * math.pi / 16)
            seg_l = 2 * r_rad * math.sin(math.pi / 16) + 0.025
            add_beveled_box_bm(
                bm_iron,
                (r_w, seg_l, r_h),
                (math.cos(am) * r_rad, math.sin(am) * r_rad, r_z),
                rot=(0, 0, am),
                bevel_width=0.007,
            )

    # 两侧铁环耳（方便搬运的古风细节）
    for side in (-1, 1):
        add_beveled_box_bm(bm_iron, (0.06, 0.06, 0.06), (side * 0.41, 0, 0.72), bevel_width=0.008)
        for k in range(10):
            ang = k * (2 * math.pi / 10)
            add_beveled_box_bm(
                bm_iron,
                (0.02, 0.022, 0.042),
                (side * 0.435, math.cos(ang) * 0.055, 0.66 + math.sin(ang) * 0.055),
                rot=(ang, 0, 0),
                bevel_width=0.003,
            )

    # 4. 盆内立体炭块堆（底层炭床 + 28 块棱角分明的灼热木炭）
    add_cylinder_bm(bm_ember, 0.26, 0.32, 0.14, segments=14, center=(0, 0, 0.63))
    for idx in range(28):
        rad = rng.uniform(0.0, 0.27)
        ang = rng.uniform(0, 2 * math.pi)
        cx = math.cos(ang) * rad
        cy = math.sin(ang) * rad
        cz = 0.70 + (0.28 - rad) * 0.36 + rng.uniform(-0.02, 0.035)
        sx = rng.uniform(0.065, 0.13)
        sy = rng.uniform(0.055, 0.11)
        sz = rng.uniform(0.045, 0.085)
        add_beveled_box_bm(
            bm_ember,
            (sx, sy, sz),
            (cx, cy, cz),
            rot=(rng.uniform(0, 3.14), rng.uniform(0, 3.14), rng.uniform(0, 3.14)),
            bevel_width=0.012,
            subdiv=1,
            chip_amp=0.012,
            seed=700 + idx,
        )

    o1 = create_mesh_obj("Brazier_Iron", bm_iron, mat_iron, col, uv_scale=1.5)
    o2 = create_mesh_obj("Brazier_Embers", bm_ember, mat_ember, col, uv_scale=1.2)
    return join_and_normalize_bottom_center([o1, o2], "prop_iron_brazier", col)
