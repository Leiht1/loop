import os
import sys
import math
import random
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from courtyard_lib import (
    TEX_ROOT,
    clear_scene,
    get_pbr_material,
    create_mesh_obj,
    apply_box_uv_obj,
    join_and_normalize_bottom_center,
    export_glb,
)

PINE_TEX_PATH = os.path.join(TEX_ROOT, "tex_pine_branch_alpha.png")


def _catmull_rom(pts, steps_per_seg=8):
    """生成平滑 3D 苍劲枝干曲线采样点与归一化参数 t"""
    if len(pts) < 2:
        return [(pts[0], 0.0)]
    ext = [pts[0]] + list(pts) + [pts[-1]]
    out = []
    n_seg = len(pts) - 1
    for i in range(n_seg):
        p0, p1, p2, p3 = ext[i], ext[i + 1], ext[i + 2], ext[i + 3]
        for s in range(steps_per_seg):
            u = s / steps_per_seg
            u2 = u * u
            u3 = u2 * u
            pos = 0.5 * (
                (2.0 * p1)
                + (-p0 + p2) * u
                + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2
                + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3
            )
            t = (i + u) / n_seg
            out.append((pos, t))
    out.append((pts[-1], 1.0))
    return out


def _add_curved_branch_bm(bm, ctrl_pts, r_start, r_end, radial_segs=10, steps_per_seg=6, bark_amp=0.025, seed=0):
    """沿 3D 曲线扫掠渐细管状树干/枝条，带苍劲树皮微起伏"""
    samples = _catmull_rom(ctrl_pts, steps_per_seg=steps_per_seg)
    rng = random.Random(seed)
    rings = []
    prev_up = Vector((0.0, 0.0, 1.0))

    for idx, (pos, t) in enumerate(samples):
        if idx == 0:
            tan = (samples[1][0] - pos).normalized()
        elif idx == len(samples) - 1:
            tan = (pos - samples[-2][0]).normalized()
        else:
            tan = (samples[idx + 1][0] - samples[idx - 1][0]).normalized()

        if abs(tan.dot(prev_up)) > 0.96:
            ref = Vector((1.0, 0.0, 0.0))
        else:
            ref = prev_up
        side = tan.cross(ref).normalized()
        up = side.cross(tan).normalized()
        prev_up = up

        # 渐细半径（底部略外张形成古松苍老树基）
        base_flare = 1.0 + 0.38 * math.exp(-t * 9.0) if r_start > 0.22 else 1.0
        rad = (r_start * (1.0 - t) + r_end * t) * base_flare

        ring = []
        for k in range(radial_segs):
            ang = k * (2.0 * math.pi / radial_segs) + t * 1.2
            knurl = 1.0 + bark_amp * (math.sin(ang * 3.0 + t * 14.0 + seed) + rng.uniform(-0.3, 0.3))
            offset = (side * math.cos(ang) + up * math.sin(ang)) * (rad * knurl)
            ring.append(bm.verts.new(pos + offset))
        rings.append(ring)

    for i in range(len(rings) - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        for k in range(radial_segs):
            kn = (k + 1) % radial_segs
            bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
    # 封闭树根与梢端
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])


def _add_foliage_card_bm(bm, uv_layer, center, size_w, size_h, yaw, pitch, roll, arch=0.14):
    """
    生成一片微微拱起弧度（3×3 网格穹顶弯曲）的 Alpha 松针枝簇面片，
    严禁使用球体/圆锥；UV 精确映射 [0,1] 完整松针枝簇贴图。
    """
    rot_m = Euler((pitch, roll, yaw), "XYZ").to_matrix()
    grid = []
    for iy in range(3):
        v_coord = iy / 2.0
        row = []
        for ix in range(3):
            u_coord = ix / 2.0
            lx = (u_coord - 0.5) * size_w
            ly = (v_coord - 0.5) * size_h
            # 微微向下垂拱的迎客松云片弧度
            r2 = ((u_coord - 0.5) * 2.0) ** 2 + ((v_coord - 0.5) * 2.0) ** 2
            lz = arch * (1.0 - 0.5 * r2)
            world_p = center + rot_m @ Vector((lx, ly, lz))
            row.append((bm.verts.new(world_p), (u_coord, v_coord)))
        grid.append(row)

    for iy in range(2):
        for ix in range(2):
            v00, uv00 = grid[iy][ix]
            v10, uv10 = grid[iy][ix + 1]
            v11, uv11 = grid[iy + 1][ix + 1]
            v01, uv01 = grid[iy + 1][ix]
            f = bm.faces.new((v00, v10, v11, v01))
            uvs = (uv00, uv10, uv11, uv01)
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv


def get_pine_foliage_material():
    mat = bpy.data.materials.new("Mat_Pine_FoliageCards")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.88
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.12
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(PINE_TEX_PATH, check_existing=True)
    img.colorspace_settings.name = "sRGB"
    tex.image = img

    # 轻微压暗墨绿以自然融入月夜（同时保留绿意层次）
    mix_col = nt.nodes.new("ShaderNodeMix")
    mix_col.data_type = "RGBA"
    mix_col.blend_type = "MULTIPLY"
    mix_col.inputs["Factor"].default_value = 1.0
    mix_col.inputs[7].default_value = (0.58, 0.68, 0.62, 1.0)
    nt.links.new(tex.outputs["Color"], mix_col.inputs[6])
    nt.links.new(mix_col.outputs[2], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])

    # Alpha Clip/Scissor 模式，确保 glTF 导出为 MASK 模式 (alphaCutoff = 0.45)
    try:
        mat.blend_method = "CLIP"
        mat.alpha_threshold = 0.45
    except Exception:
        pass
    mat.use_backface_culling = False
    return mat


def build_cliff_pine():
    """
    3A 东方悬崖苍劲迎客古松（高约 7.0m，横向探枝约 6.8m）
    - S 形盘曲苍老主干 + 4 条抓岩粗根 + 5 根向 -X（中庭方向）斜探的粗壮横枝与分叉
    - 约 115 片微微拱起的交叉 Alpha 松针面片，分层摊开成黄山迎客松云片松冠
    """
    clear_scene()

    mat_bark = get_pbr_material(
        "05_dark_wood",
        mat_name="Mat_Pine_OldBark",
        uv_scale=1.2,
        tint=(0.40, 0.36, 0.33),
        saturation=0.22,
        value_mult=0.42,
        rough_min=0.84,
        rough_max=0.95,
        specular=0.16,
        normal_strength=1.4,
    )
    mat_foliage = get_pine_foliage_material()

    bm_bark = bmesh.new()

    # 1. S 形盘曲主干（向 -X 倾斜探出再昂首回折，极具东方盆景苍劲气势）
    trunk_pts = [
        Vector((0.0, 0.0, 0.0)),
        Vector((0.25, -0.15, 0.95)),
        Vector((-0.35, 0.12, 2.05)),
        Vector((-1.25, -0.18, 3.25)),
        Vector((-0.75, 0.15, 4.45)),
        Vector((-1.35, -0.05, 5.45)),
        Vector((-1.85, 0.08, 6.10)),
    ]
    _add_curved_branch_bm(bm_bark, trunk_pts, r_start=0.38, r_end=0.11, radial_segs=12, steps_per_seg=7, bark_amp=0.06, seed=101)

    # 2. 底部 4 条抓岩粗根（向外下探咬紧悬崖岩石）
    roots = [
        [Vector((0.05, 0.0, 0.45)), Vector((-0.65, -0.35, 0.08)), Vector((-1.35, -0.58, -0.42))],
        [Vector((0.12, 0.08, 0.50)), Vector((0.72, 0.38, 0.05)), Vector((1.28, 0.65, -0.38))],
        [Vector((-0.08, 0.12, 0.40)), Vector((-0.45, 0.78, 0.02)), Vector((-0.82, 1.25, -0.35))],
        [Vector((0.10, -0.15, 0.42)), Vector((0.55, -0.72, 0.05)), Vector((0.95, -1.18, -0.32))],
    ]
    for idx, rpts in enumerate(roots):
        _add_curved_branch_bm(bm_bark, rpts, r_start=0.22, r_end=0.06, radial_segs=8, steps_per_seg=5, bark_amp=0.08, seed=200 + idx)

    # 3. 5 根苍劲横探主枝 + 二级分支（重点向 -X 中庭方向水平优雅舒展，对标图 2！）
    main_branches = [
        # 主迎客长枝（低层大幅向左探向中庭夜空）
        ([Vector((-0.95, -0.12, 2.95)), Vector((-2.45, -0.35, 3.35)), Vector((-4.15, -0.15, 3.55)), Vector((-5.55, 0.10, 3.72))], 0.19, 0.045),
        # 中层左前舒展枝
        ([Vector((-0.92, 0.05, 4.10)), Vector((-2.25, 0.68, 4.55)), Vector((-3.65, 0.95, 4.78)), Vector((-4.65, 0.72, 4.92))], 0.16, 0.04),
        # 中层右侧平衡回枝（向 +X 伸展）
        ([Vector((-0.78, 0.10, 4.35)), Vector((0.45, -0.25, 4.65)), Vector((1.55, -0.10, 4.78)), Vector((2.35, 0.15, 4.88))], 0.15, 0.04),
        # 上层左探华盖枝
        ([Vector((-1.25, -0.04, 5.25)), Vector((-2.55, -0.45, 5.65)), Vector((-3.75, -0.30, 5.82))], 0.13, 0.035),
        # 顶冠平展云盖枝
        ([Vector((-1.55, 0.05, 5.85)), Vector((-0.65, 0.35, 6.25)), Vector((0.45, 0.15, 6.42))], 0.11, 0.032),
    ]

    canopy_pads = []  # (center_vec, pad_radius_x, pad_radius_y, card_count)
    for b_idx, (bpts, r0, r1) in enumerate(main_branches):
        _add_curved_branch_bm(bm_bark, bpts, r_start=r0, r_end=r1, radial_segs=9, steps_per_seg=6, bark_amp=0.05, seed=300 + b_idx)
        # 在每根主枝中段与梢端长出 2 根小侧枝，并记录分层松冠云片中心
        tip = bpts[-1]
        mid = bpts[-2]
        canopy_pads.append((tip + Vector((0.0, 0.0, 0.22)), 1.55, 1.25, 18))
        canopy_pads.append((mid + Vector((0.0, 0.0, 0.28)), 1.35, 1.15, 14))
        for side_s in (-1, 1):
            sub_end = mid + Vector((-0.55 if b_idx != 2 else 0.45, side_s * 0.95, 0.32))
            _add_curved_branch_bm(bm_bark, [mid, (mid + sub_end) * 0.5 + Vector((0, 0, 0.12)), sub_end], r_start=r1 * 1.4, r_end=0.025, radial_segs=6, steps_per_seg=4, seed=400 + b_idx * 10 + side_s)
            canopy_pads.append((sub_end + Vector((0.0, 0.0, 0.18)), 1.05, 0.95, 8))

    # 顶冠中心云片补满华盖轮廓
    canopy_pads.append((Vector((-1.65, 0.05, 6.45)), 2.05, 1.55, 20))

    obj_bark = create_mesh_obj("Pine_TrunkAndBranches", bm_bark, mat_bark, uv_scale=0.85, smooth=True)
    apply_box_uv_obj(obj_bark, scale=0.85)

    # 4. 生成 ~120 片微微拱起弧度的交叉 Alpha 松针面片（水平分层摊开成云片松冠，零球体！）
    bm_cards = bmesh.new()
    uv_layer = bm_cards.loops.layers.uv.verify()
    rng = random.Random(2026)
    total_cards = 0

    for pad_center, rx, ry, count in canopy_pads:
        for _ in range(count):
            ang = rng.uniform(0.0, 2.0 * math.pi)
            dist = math.sqrt(rng.uniform(0.0, 1.0))
            cx = pad_center.x + math.cos(ang) * rx * dist
            cy = pad_center.y + math.sin(ang) * ry * dist
            # 水平扁平云片层：Z 高度略带拱形穹顶起伏，确保横向分层清晰
            cz = pad_center.z + (1.0 - dist * dist) * 0.34 + rng.uniform(-0.16, 0.18)

            size_w = rng.uniform(1.15, 1.85)
            size_h = size_w * rng.uniform(0.88, 1.08)
            yaw = rng.uniform(0.0, 2.0 * math.pi)
            # 微微向外倾斜，避免所有面片完全水平导致平视消失
            pitch = rng.uniform(-0.34, 0.34)
            roll = rng.uniform(-0.30, 0.30)
            _add_foliage_card_bm(bm_cards, uv_layer, Vector((cx, cy, cz)), size_w, size_h, yaw, pitch, roll, arch=rng.uniform(0.10, 0.20))
            total_cards += 1

    bmesh.ops.recalc_face_normals(bm_cards, faces=bm_cards.faces)
    me_cards = bpy.data.meshes.new("Pine_FoliageCards")
    bm_cards.to_mesh(me_cards)
    bm_cards.free()
    me_cards.polygons.foreach_set("use_smooth", [True] * len(me_cards.polygons))
    obj_cards = bpy.data.objects.new("Pine_FoliageCards", me_cards)
    bpy.context.scene.collection.objects.link(obj_cards)
    obj_cards.data.materials.append(mat_foliage)

    # 合并并以 PNG(AUTO) 保留 Alpha 通道导出 env_cliff_pine.glb
    pine = join_and_normalize_bottom_center([obj_bark, obj_cards], "env_cliff_pine")
    out_path = os.path.join(os.path.dirname(TEX_ROOT), "meshes", "env_cliff_pine.glb")
    bpy.ops.object.select_all(action="DESELECT")
    pine.select_set(True)
    bpy.context.view_layer.objects.active = pine
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    print(f"[PINE] Re-exported RGBA GLB ({total_cards} cards) -> {out_path}")


if __name__ == "__main__":
    build_cliff_pine()
