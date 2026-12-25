import math
import bpy
import bmesh

from courtyard_lib import (
    get_pbr_material,
    get_lantern_paper_material,
    create_mesh_obj,
    add_beveled_box_bm,
    add_cylinder_bm,
    add_tile_roof_slope_bm,
    add_dougong_bm,
    join_and_normalize_bottom_center,
)


def build_training_archway(col=None):
    """
    东南侧「演武场侧门」（总宽 4.8m、总高 4.45m）
    - 门洞净宽 2.25m、净高 2.72m（宽敞通透可直接通行）
    - 两侧风化青灰古砖厚重砖垛 + 青石墙基与门枕石
    - 深色老木门框、粗大门楣、微敞双扇木门扉（带锻铁门钉与门环，保留开阔通道）
    - 上方双坡立体青瓦门楼、斗拱与雀替
    """
    mat_brick = get_pbr_material(
        "03_ancient_brick",
        mat_name="Mat_Arch_Brick",
        uv_scale=0.65,
        tint=(0.62, 0.66, 0.70),
        saturation=0.30,
        value_mult=0.76,
        rough_min=0.80,
        rough_max=0.92,
        specular=0.25,
        normal_strength=1.25,
    )
    mat_stone = get_pbr_material(
        "02_granite_moss",
        mat_name="Mat_Arch_Stone",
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
    mat_wood = get_pbr_material(
        "05_dark_wood",
        mat_name="Mat_Arch_DarkWood",
        uv_scale=0.80,
        tint=(0.44, 0.40, 0.38),
        saturation=0.20,
        value_mult=0.36,
        rough_min=0.78,
        rough_max=0.88,
        specular=0.22,
        normal_strength=1.15,
    )
    mat_roof = get_pbr_material(
        "06_roof_tiles",
        mat_name="Mat_Arch_RoofTile",
        uv_scale=1.05,
        tint=(0.46, 0.52, 0.58),
        saturation=0.10,
        value_mult=0.64,
        rough_min=0.74,
        rough_max=0.86,
        specular=0.26,
        normal_strength=1.15,
    )
    mat_iron = get_pbr_material(
        "07_rusted_iron",
        mat_name="Mat_Arch_Iron",
        uv_scale=1.5,
        tint=(0.40, 0.38, 0.36),
        saturation=0.30,
        value_mult=0.48,
        metallic=0.85,
        rough_min=0.58,
        rough_max=0.78,
    )

    bm_brick = bmesh.new()
    bm_stone = bmesh.new()
    bm_wood = bmesh.new()
    bm_roof = bmesh.new()
    bm_iron = bmesh.new()

    door_w = 2.24
    door_h = 2.74
    pier_w = 1.05
    pier_d = 0.82
    pier_h = 3.22

    # 1. 两侧厚重古砖垛柱 + 青石墙基与门枕石
    for side in (-1, 1):
        px = side * (door_w * 0.5 + pier_w * 0.5)
        # 底部青石墙基
        add_beveled_box_bm(bm_stone, (pier_w + 0.14, pier_d + 0.14, 0.48), (px, 0, 0.24), bevel_width=0.028, subdiv=1, chip_amp=0.008, seed=600 + side)
        # 古砖主墙垛
        add_beveled_box_bm(bm_brick, (pier_w, pier_d, pier_h - 0.48), (px, 0, 0.48 + (pier_h - 0.48) * 0.5), bevel_width=0.025, subdiv=2, chip_amp=0.008, seed=610 + side)
        # 砖垛顶部石压檐线条
        add_beveled_box_bm(bm_stone, (pier_w + 0.16, pier_d + 0.16, 0.14), (px, 0, pier_h + 0.07), bevel_width=0.02)
        # 门洞脚部雕石门枕石
        add_beveled_box_bm(
            bm_stone,
            (0.28, 0.64, 0.34),
            (side * (door_w * 0.5 + 0.02), 0, 0.17),
            bevel_width=0.025,
        )

    # 2. 门洞上方青砖过梁墙体（高度 2.86m ~ 3.40m）
    add_beveled_box_bm(bm_brick, (door_w + 0.30, pier_d - 0.08, 0.54), (0, 0, 3.13), bevel_width=0.02)
    # 门洞门槛石（低矮易跨越）
    add_beveled_box_bm(bm_stone, (door_w + 0.16, 0.48, 0.08), (0, 0, 0.04), bevel_width=0.016)

    # 3. 深色老木门框、粗大门楣、雀替、悬山挑梁与敞开双扇木门
    # 左右木门框立柱
    for side in (-1, 1):
        add_beveled_box_bm(bm_wood, (0.16, 0.34, door_h), (side * (door_w * 0.5 - 0.06), 0, door_h * 0.5 + 0.06), bevel_width=0.014)
        # 门洞角部雕木雀替
        add_beveled_box_bm(
            bm_wood,
            (0.38, 0.14, 0.24),
            (side * (door_w * 0.5 - 0.26), 0, door_h - 0.12),
            rot=(0, side * 0.32, 0),
            bevel_width=0.01,
        )
    # 粗大木门楣 + 门簪（4 枚方形古建门簪，极具东方识别度）
    add_beveled_box_bm(bm_wood, (door_w + 0.42, 0.42, 0.24), (0, 0, door_h + 0.12), bevel_width=0.016)
    for mx in (-0.72, -0.24, 0.24, 0.72):
        add_beveled_box_bm(bm_wood, (0.12, 0.56, 0.14), (mx, 0, door_h + 0.12), bevel_width=0.012)

    # 门楼上方木构斗拱与挑檐檩条
    add_beveled_box_bm(bm_wood, (door_w + pier_w * 2 + 0.40, 0.92, 0.18), (0, 0, pier_h + 0.22), bevel_width=0.014)
    for dx in (-1.55, -0.52, 0.52, 1.55):
        add_dougong_bm(bm_wood, center=(dx, 0, pier_h + 0.24), scale=0.62)

    # 两扇向外大幅敞开的厚重木门扉（展开约 115 度，保留完整宽敞通行门洞！）
    leaf_w = 0.96
    leaf_h = 2.52
    for side in (-1, 1):
        hinge_x = side * (door_w * 0.5 - 0.14)
        hinge_y = 0.14
        open_ang = side * math.radians(65.0)  # 向外敞开
        cx = hinge_x - side * math.sin(abs(open_ang)) * (leaf_w * 0.12)
        cy = hinge_y + math.cos(open_ang) * (leaf_w * 0.5)
        rot_z = side * math.radians(78.0)
        # 门板主体
        add_beveled_box_bm(bm_wood, (leaf_w, 0.075, leaf_h), (hinge_x + side * 0.10, 0.58, 0.10 + leaf_h * 0.5), rot=(0, 0, rot_z), bevel_width=0.01)
        # 上下铁包角与横铁带
        for hz in (0.38, 1.35, 2.32):
            add_beveled_box_bm(bm_iron, (leaf_w + 0.01, 0.092, 0.065), (hinge_x + side * 0.10, 0.58, hz), rot=(0, 0, rot_z), bevel_width=0.005)

    # 4. 门楼双坡立体青瓦屋顶（总宽 5.1m，脊高 4.42m）
    roof_w = 5.10
    ridge_z = 4.35
    pitch = math.radians(28.0)
    slope_l = 1.42
    add_tile_roof_slope_bm(bm_roof, roof_w, slope_l, pitch, origin=(0, 0, ridge_z), facing_y=1, tile_spacing=0.19, curve_up=0.07)
    add_tile_roof_slope_bm(bm_roof, roof_w, slope_l, pitch, origin=(0, 0, ridge_z), facing_y=-1, tile_spacing=0.19, curve_up=0.07)
    # 正脊与两端翘角脊饰
    add_beveled_box_bm(bm_roof, (roof_w + 0.16, 0.24, 0.22), (0, 0, ridge_z + 0.10), bevel_width=0.022)
    for side in (-1, 1):
        add_beveled_box_bm(
            bm_roof,
            (0.24, 0.24, 0.34),
            (side * (roof_w * 0.5 - 0.06), 0, ridge_z + 0.26),
            rot=(0, -side * 0.16, 0),
            bevel_width=0.02,
        )
        # 山花木板封堵
        add_beveled_box_bm(bm_wood, (0.16, 1.55, 0.44), (side * (roof_w * 0.5 - 0.42), 0, ridge_z - 0.36), bevel_width=0.012)

    o1 = create_mesh_obj("Arch_Brick", bm_brick, mat_brick, col, uv_scale=0.55)
    o2 = create_mesh_obj("Arch_Stone", bm_stone, mat_stone, col, uv_scale=0.55)
    o3 = create_mesh_obj("Arch_Wood", bm_wood, mat_wood, col, uv_scale=0.70)
    o4 = create_mesh_obj("Arch_Roof", bm_roof, mat_roof, col, uv_scale=0.90)
    o5 = create_mesh_obj("Arch_Iron", bm_iron, mat_iron, col, uv_scale=1.5)
    return join_and_normalize_bottom_center([o1, o2, o3, o4, o5], "env_training_archway", col)


def build_hanging_lantern(col=None):
    """
    檐下镂空暖光提灯（总高 0.68m、直径 0.30m）
    - 锻铁吊环与短铁链
    - 六角飞檐深木顶盖与底座
    - 六角镂空木窗格框架 + 内置暖黄透光宣纸灯罩 + 底部锻铁坠饰
    """
    mat_wood = get_pbr_material(
        "05_dark_wood",
        mat_name="Mat_HangLantern_Wood",
        uv_scale=1.6,
        tint=(0.42, 0.38, 0.36),
        saturation=0.20,
        value_mult=0.36,
        rough_min=0.78,
        rough_max=0.88,
        specular=0.22,
    )
    mat_iron = get_pbr_material(
        "07_rusted_iron",
        mat_name="Mat_HangLantern_Iron",
        uv_scale=1.8,
        tint=(0.38, 0.36, 0.35),
        saturation=0.30,
        value_mult=0.45,
        metallic=0.86,
        rough_min=0.58,
        rough_max=0.76,
    )
    mat_paper = get_lantern_paper_material("Mat_HangLantern_Paper")

    bm_wood = bmesh.new()
    bm_iron = bmesh.new()
    bm_paper = bmesh.new()

    # 1. 底部坠饰与底座
    add_cylinder_bm(bm_iron, 0.012, 0.025, 0.09, segments=8, center=(0, 0, 0.045))
    add_cylinder_bm(bm_wood, 0.09, 0.13, 0.045, segments=6, center=(0, 0, 0.115), bevel_width=0.005)
    add_cylinder_bm(bm_wood, 0.145, 0.145, 0.025, segments=6, center=(0, 0, 0.148), bevel_width=0.004)

    # 2. 六角镂空木框灯身（6 根木棱柱 + 横向细窗棂）
    body_z0 = 0.16
    body_h = 0.30
    rad = 0.132
    for i in range(6):
        ang = i * (2 * math.pi / 6)
        add_beveled_box_bm(
            bm_wood,
            (0.022, 0.022, body_h),
            (math.cos(ang) * rad, math.sin(ang) * rad, body_z0 + body_h * 0.5),
            rot=(0, 0, ang),
            bevel_width=0.003,
        )
        ang_n = (i + 1) * (2 * math.pi / 6)
        am = (ang + ang_n) * 0.5
        mx = (math.cos(ang) + math.cos(ang_n)) * 0.5 * (rad - 0.004)
        my = (math.sin(ang) + math.sin(ang_n)) * 0.5 * (rad - 0.004)
        # 上下与中腰细棂条
        for z_bar in (body_z0 + 0.05, body_z0 + body_h - 0.05):
            add_beveled_box_bm(bm_wood, (0.014, 0.12, 0.014), (mx, my, z_bar), rot=(0, 0, am), bevel_width=0.002)

    # 内置暖黄透光六角宣纸灯罩
    add_cylinder_bm(bm_paper, 0.105, 0.112, body_h - 0.02, segments=6, center=(0, 0, body_z0 + body_h * 0.5))

    # 3. 顶部六角飞檐帽盖 + 铁环挂钩
    top_z = body_z0 + body_h
    add_cylinder_bm(bm_wood, 0.165, 0.11, 0.055, segments=6, center=(0, 0, top_z + 0.028), bevel_width=0.005)
    add_cylinder_bm(bm_iron, 0.06, 0.025, 0.04, segments=8, center=(0, 0, top_z + 0.075))
    # 铁挂环与短链条
    for k in range(3):
        cz = top_z + 0.115 + k * 0.042
        rot_z = (math.pi * 0.5) if (k % 2 == 1) else 0.0
        add_beveled_box_bm(bm_iron, (0.010, 0.032, 0.048), (0, 0, cz), rot=(0, 0, rot_z), bevel_width=0.002)

    o1 = create_mesh_obj("HangLantern_Wood", bm_wood, mat_wood, col, uv_scale=1.6)
    o2 = create_mesh_obj("HangLantern_Iron", bm_iron, mat_iron, col, uv_scale=1.8)
    o3 = create_mesh_obj("HangLantern_Paper", bm_paper, mat_paper, col, uv_scale=1.0)
    return join_and_normalize_bottom_center([o1, o2, o3], "prop_hanging_lantern", col)
