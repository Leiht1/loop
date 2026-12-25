import os
import math
import random
import bpy
import bmesh
from mathutils import Vector, Matrix

from courtyard_lib import (
    TEX_ROOT,
    get_pbr_material,
    get_dark_soil_material,
    create_mesh_obj,
    add_beveled_box_bm,
    add_tile_roof_slope_bm,
    apply_box_uv_obj,
    join_and_normalize_bottom_center,
)


def build_courtyard_flagstone_tile(col=None):
    """
    4.0m × 4.0m 雨后深青灰青石板模块化地面单元（阶段 1.5 精修）
    - 冷暗青灰风化青石（干燥哑光 0.80~0.92，仅低频局部积水洼 0.16，绝不偏棕不打蜡）
    - 单块石板增加更明显的自然崩角、不规则宽窄错缝与高低微差 (±2.2cm)，彻底告别规整瓷砖感
    """
    mat_flagstone = get_pbr_material(
        "01_flagstone",
        mat_name="Mat_Courtyard_Flagstone",
        uv_scale=0.52,
        tint=(0.42, 0.48, 0.56),
        saturation=0.12,
        value_mult=0.56,
        rough_min=0.80,
        rough_max=0.92,
        specular=0.28,
        normal_strength=1.25,
        wet_puddle=True,
    )
    mat_soil = get_dark_soil_material("Mat_Courtyard_SeamSoil")

    bm_stones = bmesh.new()
    bm_soil = bmesh.new()
    rng = random.Random(109)

    tile_size = 4.0
    add_beveled_box_bm(bm_soil, (tile_size - 0.02, tile_size - 0.02, 0.08), (0, 0, 0.04), bevel_width=0.008)

    # 5 行不规则错缝古青石板
    num_rows = 5
    row_weights = [rng.uniform(0.74, 1.32) for _ in range(num_rows)]
    rw_sum = sum(row_weights)
    y_cursor = -tile_size * 0.5
    gap = 0.032

    for r in range(num_rows):
        rh = (row_weights[r] / rw_sum) * tile_size
        cy = y_cursor + rh * 0.5
        y_cursor += rh

        num_cols = 4 if r % 2 == 0 else 5
        col_weights = [rng.uniform(0.68, 1.38) for _ in range(num_cols)]
        cw_sum = sum(col_weights)
        x_cursor = -tile_size * 0.5

        for c in range(num_cols):
            cw = (col_weights[c] / cw_sum) * tile_size
            cx = x_cursor + cw * 0.5
            x_cursor += cw

            stone_h = 0.072 + rng.uniform(-0.018, 0.020)
            cz = 0.056 + stone_h * 0.5
            tilt_x = rng.uniform(-0.018, 0.018)
            tilt_y = rng.uniform(-0.018, 0.018)
            yaw = rng.uniform(-0.016, 0.016)

            add_beveled_box_bm(
                bm_stones,
                (max(0.22, cw - gap), max(0.22, rh - gap), stone_h),
                (cx, cy, cz),
                rot=(tilt_x, tilt_y, yaw),
                bevel_width=0.024,
                bevel_segments=2,
                subdiv=2,
                chip_amp=0.014,
                seed=1150 + r * 20 + c,
            )

    o1 = create_mesh_obj("Flagstone_Blocks", bm_stones, mat_flagstone, col, uv_scale=0.50)
    o2 = create_mesh_obj("Flagstone_SoilBed", bm_soil, mat_soil, col, uv_scale=0.75)
    return join_and_normalize_bottom_center([o1, o2], "env_courtyard_flagstone_tile", col)


def build_courtyard_wall(col=None):
    """
    4.0m 长 × 2.60m 高模块化斑驳古驿院墙段（阶段 1.5 精修）
    - 底部 0.58m 冷青灰粗凿花岗岩墙基
    - 中段泛灰旧白灰墙，叠加明显纵向雨水流挂暗渍 + 墙根返潮青苔 + 局部剥落斑块
    - 顶部哑光风化深青灰双坡立体筒瓦压顶
    """
    mat_plaster = get_pbr_material(
        "04_weathered_plaster",
        mat_name="Mat_Wall_Plaster",
        uv_scale=0.55,
        tint=(0.64, 0.68, 0.70),
        saturation=0.14,
        value_mult=0.68,
        rough_min=0.84,
        rough_max=0.95,
        specular=0.18,
        normal_strength=1.40,
        plaster_weathering=True,
    )
    mat_granite = get_pbr_material(
        "02_granite_moss",
        mat_name="Mat_Wall_StoneBase",
        uv_scale=0.58,
        tint=(0.62, 0.68, 0.72),
        saturation=0.24,
        value_mult=0.68,
        rough_min=0.82,
        rough_max=0.94,
        specular=0.24,
        normal_strength=1.20,
        top_moss=True,
    )
    mat_brick = get_pbr_material(
        "03_ancient_brick",
        mat_name="Mat_Wall_BrickPier",
        uv_scale=0.68,
        tint=(0.60, 0.65, 0.70),
        saturation=0.28,
        value_mult=0.74,
        rough_min=0.82,
        rough_max=0.94,
        specular=0.24,
        normal_strength=1.25,
    )
    mat_roof = get_pbr_material(
        "06_roof_tiles",
        mat_name="Mat_Wall_RoofTile",
        uv_scale=1.10,
        tint=(0.46, 0.52, 0.58),
        saturation=0.10,
        value_mult=0.62,
        rough_min=0.74,
        rough_max=0.86,
        specular=0.26,
        normal_strength=1.15,
    )

    bm_plaster = bmesh.new()
    bm_stone = bmesh.new()
    bm_brick = bmesh.new()
    bm_roof = bmesh.new()

    wall_len = 4.0
    wall_t = 0.42
    base_h = 0.56
    body_h = 1.54

    # 1. 底部粗凿青石墙基
    for row in range(2):
        rz = row * 0.28 + 0.14
        cols = 4 if row == 0 else 5
        bw = wall_len / cols
        for c in range(cols):
            bx = -wall_len * 0.5 + (c + 0.5) * bw
            add_beveled_box_bm(
                bm_stone,
                (bw - 0.016, wall_t + 0.10, 0.275),
                (bx, 0, rz),
                bevel_width=0.022,
                subdiv=1,
                chip_amp=0.009,
                seed=1400 + row * 10 + c,
            )
    add_beveled_box_bm(bm_stone, (wall_len + 0.04, wall_t + 0.14, 0.07), (0, 0, base_h + 0.02), bevel_width=0.014)

    # 2. 斑驳雨渍老墙灰主墙体 + 两端古砖柱墩 + 局部墙皮剥落露砖补丁
    add_beveled_box_bm(
        bm_plaster,
        (wall_len - 0.52, wall_t, body_h),
        (0, 0, base_h + body_h * 0.5),
        bevel_width=0.02,
        subdiv=3,
        chip_amp=0.009,
        seed=1450,
    )
    # 局部墙皮剥落露出的古砖小补丁（轻微凸凹层次）
    add_beveled_box_bm(bm_brick, (0.68, wall_t + 0.015, 0.42), (-0.78, 0, base_h + 0.34), bevel_width=0.012, subdiv=1, chip_amp=0.008, seed=1452)
    add_beveled_box_bm(bm_brick, (0.52, wall_t + 0.015, 0.34), (0.92, 0, base_h + 0.92), bevel_width=0.012, subdiv=1, chip_amp=0.008, seed=1453)

    for side in (-1, 1):
        px = side * (wall_len * 0.5 - 0.18)
        add_beveled_box_bm(
            bm_brick,
            (0.42, wall_t + 0.10, body_h + 0.06),
            (px, 0, base_h + body_h * 0.5 + 0.02),
            bevel_width=0.02,
            subdiv=1,
            chip_amp=0.008,
            seed=1460 + side,
        )
    add_beveled_box_bm(bm_brick, (wall_len + 0.08, wall_t + 0.18, 0.12), (0, 0, base_h + body_h + 0.05), bevel_width=0.016)

    # 3. 顶部双坡立体青瓦压顶
    ridge_z = base_h + body_h + 0.36
    pitch = math.radians(26.0)
    slope_l = 0.56
    add_tile_roof_slope_bm(bm_roof, wall_len + 0.24, slope_l, pitch, origin=(0, 0, ridge_z), facing_y=1, tile_spacing=0.19, curve_up=0.025)
    add_tile_roof_slope_bm(bm_roof, wall_len + 0.24, slope_l, pitch, origin=(0, 0, ridge_z), facing_y=-1, tile_spacing=0.19, curve_up=0.025)
    add_beveled_box_bm(bm_roof, (wall_len + 0.28, 0.18, 0.16), (0, 0, ridge_z + 0.07), bevel_width=0.018)

    o1 = create_mesh_obj("Wall_Plaster", bm_plaster, mat_plaster, col, uv_scale=0.50)
    o2 = create_mesh_obj("Wall_StoneBase", bm_stone, mat_granite, col, uv_scale=0.55)
    o3 = create_mesh_obj("Wall_BrickPiers", bm_brick, mat_brick, col, uv_scale=0.60)
    o4 = create_mesh_obj("Wall_RoofTiles", bm_roof, mat_roof, col, uv_scale=0.95)
    return join_and_normalize_bottom_center([o1, o2, o3, o4], "env_courtyard_wall", col)


def _create_craggy_cliff_pillar(name, width, depth, height, seed, mat_rock, col):
    """
    重做：高耸、棱角锐利、带纵向崖壁断层切面与层理折角的悬崖峭壁巨岩（绝非圆土豆！）
    - 由多座交错耸立的陡峭棱柱断层岩峰 + 刀削平面切削构成
    - 保持 Sharp/Flat 锐利岩面折角质感，顶部覆青苔
    """
    rng = random.Random(seed)
    bm = bmesh.new()

    # 1. 主悬崖岩柱 + 3~4 座错落副崖峰/阶梯岩台，模拟真实东方峭壁层理
    sub_peaks = [
        # (ox, oy, rx, ry, h_frac, lean_x, lean_y)
        (0.0, 0.0, width * 0.42, depth * 0.44, 1.00, rng.uniform(-0.18, 0.18), rng.uniform(-0.14, 0.14)),
        (-width * 0.28, depth * 0.08, width * 0.34, depth * 0.36, 0.72, -0.22, 0.10),
        (width * 0.26, -depth * 0.10, width * 0.32, depth * 0.34, 0.62, 0.20, -0.12),
        (rng.uniform(-0.2, 0.2) * width, depth * 0.22, width * 0.28, depth * 0.28, 0.45, 0.05, 0.18),
    ]

    for p_idx, (ox, oy, rx, ry, hf, lx, ly) in enumerate(sub_peaks):
        ph = height * hf
        rings = 7
        segs = 7 + (p_idx % 2)
        # 为每个角预生成不规则尖锐棱角半径与垂直裂脊
        ang_offsets = [rng.uniform(-0.18, 0.18) for _ in range(segs)]
        rad_factors = [rng.uniform(0.72, 1.24) for _ in range(segs)]

        ring_verts = []
        for r_i in range(rings + 1):
            t = r_i / rings  # 0=底, 1=顶
            z = t * ph
            # 阶梯式陡崖收束（底宽稳固，中上段陡峭如刀削，局部外凸形成岩层折角）
            step_ledge = 0.12 * math.sin(t * math.pi * 3.0 + p_idx) if 0.15 < t < 0.88 else 0.0
            taper = (1.12 - 0.56 * (t ** 1.25)) + step_ledge
            if r_i == rings:
                taper *= 0.62  # 顶部陡峭斜切岩顶

            # 顶部斜切崖面倾角
            top_tilt_z = 0.0
            ring = []
            for s_i in range(segs):
                ang = s_i * (2 * math.pi / segs) + ang_offsets[s_i] + t * 0.12
                rf = rad_factors[s_i] * (1.0 + 0.14 * math.sin(t * 7.5 + s_i * 2.1 + seed))
                vx = ox + math.cos(ang) * rx * taper * rf + lx * z * 0.28
                vy = oy + math.sin(ang) * ry * taper * rf + ly * z * 0.28
                vz = z
                if r_i == rings:
                    # 顶部不平整斜切面
                    vz += (math.cos(ang + p_idx) * 0.35 + rng.uniform(-0.15, 0.25)) * (ph * 0.08)
                elif r_i > 0:
                    vz += rng.uniform(-0.12, 0.12) * (ph / rings)
                ring.append(bm.verts.new((vx, vy, max(0.0, vz))))
            ring_verts.append(ring)

        # 侧面缝合
        for r_i in range(rings):
            r0 = ring_verts[r_i]
            r1 = ring_verts[r_i + 1]
            for s_i in range(segs):
                sn = (s_i + 1) % segs
                bm.faces.new((r0[s_i], r0[sn], r1[sn], r1[s_i]))

        # 封闭顶面与底面
        bm.faces.new(ring_verts[0][::-1])
        bm.faces.new(ring_verts[-1])

    # 2. 对整体施加 5 道纵向/斜向刀削断层硬切面（制造鲜明的崖壁裂面棱角）
    bmesh.ops.triangulate(bm, faces=bm.faces)
    cut_planes = [
        (Vector((0.82, -0.52, 0.22)).normalized(), width * 0.44),
        (Vector((-0.78, -0.58, 0.25)).normalized(), width * 0.46),
        (Vector((0.15, -0.95, 0.26)).normalized(), depth * 0.42),
        (Vector((0.35, 0.88, 0.32)).normalized(), depth * 0.44),
    ]
    for n, d_lim in cut_planes:
        for v in bm.verts:
            proj = v.co.x * n.x + v.co.y * n.y + (v.co.z - height * 0.45) * n.z
            if proj > d_lim:
                v.co -= n * (proj - d_lim) * 0.88

    # 高细分 + 多级 3D 岩层置换 + Smooth Shading，彻底消除低模三角折面，保留高耸险峻崖壁剪影
    obj = create_mesh_obj(name, bm, mat_rock, col, uv_scale=0.30, smooth=True)

    # 1. Simple Subdivision 保留硬朗峭壁轮廓但大幅加密网格
    sub1 = obj.modifiers.new("Sub_Simple", type="SUBSURF")
    sub1.subdivision_type = "SIMPLE"
    sub1.levels = 2
    sub1.render_levels = 2

    # 2. Catmull-Clark 1 级柔化生硬低模折角
    sub2 = obj.modifiers.new("Sub_Smooth", type="SUBSURF")
    sub2.subdivision_type = "CATMULL_CLARK"
    sub2.levels = 1
    sub2.render_levels = 1

    # 3. 3D 岩层噪点置换（塑造真实自然崖壁起伏与层理）
    tex_clouds = bpy.data.textures.new(f"Tex_CliffNoise_{seed}", type="CLOUDS")
    tex_clouds.noise_scale = 0.85
    tex_clouds.noise_depth = 4
    tex_clouds.noise_type = "HARD_NOISE"
    disp1 = obj.modifiers.new("Disp_Strata", type="DISPLACE")
    disp1.texture = tex_clouds
    disp1.texture_coords = "LOCAL"
    disp1.strength = 0.26
    disp1.mid_level = 0.5

    # 4. 2K 苔岩细节置换贴图叠加微起伏
    disp_path = os.path.join(TEX_ROOT, "02_granite_moss", "lichen_rock_displacement_2k.jpg")
    if os.path.exists(disp_path):
        tex_img = bpy.data.textures.new(f"Tex_CliffImg_{seed}", type="IMAGE")
        img = bpy.data.images.load(disp_path, check_existing=True)
        img.colorspace_settings.name = "Non-Color"
        tex_img.image = img
        disp2 = obj.modifiers.new("Disp_Detail", type="DISPLACE")
        disp2.texture = tex_img
        disp2.texture_coords = "UV"
        disp2.strength = 0.14
        disp2.mid_level = 0.5

    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    for m_name in ("Sub_Simple", "Sub_Smooth", "Disp_Strata", "Disp_Detail"):
        if m_name in obj.modifiers:
            bpy.ops.object.modifier_apply(modifier=m_name)

    apply_box_uv_obj(obj, scale=0.30)
    obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))

    me = obj.data
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    cx, cy, min_z = (min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, min(zs)
    for v in me.vertices:
        v.co += Vector((-cx, -cy, -min_z))
    me.update()
    return obj


def build_cliff_rock_kit(col=None):
    """
    3 款高耸、棱角锐利、带纵向崖壁断层切面与顶部覆苔的悬崖峭壁巨岩套件
    - CliffPeak_A：高约 8.6m 巍峨主峭壁巨岩
    - CliffPeak_B：高约 6.4m 陡峭断层崖岩
    - CliffPeak_C：高约 4.8m 阶梯棱角崖石
    """
    mat_rock = get_pbr_material(
        "02_granite_moss",
        mat_name="Mat_Cliff_CraggyRock",
        uv_scale=0.32,
        tint=(0.60, 0.66, 0.70),
        saturation=0.22,
        value_mult=0.66,
        rough_min=0.84,
        rough_max=0.95,
        specular=0.22,
        normal_strength=1.35,
        top_moss=True,
    )

    r1 = _create_craggy_cliff_pillar("CliffPeak_A", width=5.6, depth=4.4, height=8.6, seed=3021, mat_rock=mat_rock, col=col)
    r2 = _create_craggy_cliff_pillar("CliffPeak_B", width=4.8, depth=3.8, height=6.4, seed=3022, mat_rock=mat_rock, col=col)
    r3 = _create_craggy_cliff_pillar("CliffPeak_C", width=4.0, depth=3.2, height=4.8, seed=3023, mat_rock=mat_rock, col=col)

    r1.location = (-4.8, 0.3, 0.0)
    r2.location = (1.2, -0.4, 0.0)
    r3.location = (6.2, 0.4, 0.0)

    return join_and_normalize_bottom_center([r1, r2, r3], "env_cliff_rock_kit", col)
