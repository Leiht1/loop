import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler, noise


OUT_DIR = r"D:\codex项目\3D\Loopbound\assets\vfx\meshes"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_single_mesh_glb(obj, filename):
    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, filename)

    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    tri_count = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format='GLB',
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials='NONE',
    )
    print(f"EXPORTED: {out_path} | tris={tri_count} | verts={len(obj.data.vertices)}")
    return tri_count


def create_mesh_object(name, bm):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def add_faceted_crystal_pillar(bm, uv_layer, base_pos, tilt_euler, height, base_r, sides, seed):
    rng = random.Random(seed)
    rot_m = Euler(tilt_euler, 'XYZ').to_matrix()
    # 6 纵向截面环 (t = 0.0 -> 0.90) + 不规则斜切尖顶 (t = 1.0)
    rings_t = [0.0, 0.18, 0.38, 0.58, 0.78, 0.91]
    rings_r = [1.02, 1.09, 0.98, 0.80, 0.50, 0.20]
    ring_verts = []

    ang_offsets = [rng.uniform(-0.12, 0.12) for _ in range(sides)]
    rad_scales = [rng.uniform(0.76, 1.24) for _ in range(sides)]
    slant_dir = Vector((rng.uniform(-1.0, 1.0), rng.uniform(-1.0, 1.0), 0.0)).normalized()

    for r_idx, (tz, rs) in enumerate(zip(rings_t, rings_r)):
        ring = []
        for s in range(sides):
            ang = (s / sides) * math.tau + ang_offsets[s] + r_idx * 0.06
            rad = base_r * rs * rad_scales[s]
            lx = math.cos(ang) * rad
            ly = math.sin(ang) * rad
            lz = tz * height
            # 顶部不规则斜切 + 轻微 3D 噪点棱面扰动
            if r_idx >= 3:
                slant_bias = (Vector((lx, ly, 0.0)).dot(slant_dir)) * 0.42
                lz += slant_bias
            n_val = noise.noise(Vector((lx * 2.1 + seed, ly * 2.1 - seed, lz * 1.4)))
            if r_idx > 0:
                lx += math.cos(ang) * n_val * base_r * 0.16
                ly += math.sin(ang) * n_val * base_r * 0.16
            local_p = Vector((lx, ly, lz))
            world_p = base_pos + rot_m @ local_p
            if r_idx == 0:
                world_p.z = min(world_p.z, -0.04)
            ring.append(bm.verts.new(world_p))
        ring_verts.append(ring)

    tip_local = Vector((
        rng.uniform(-0.08, 0.08) * base_r,
        rng.uniform(-0.08, 0.08) * base_r,
        height
    ))
    tip_vert = bm.verts.new(base_pos + rot_m @ tip_local)
    bot_center = bm.verts.new(base_pos + Vector((0.0, 0.0, -0.05)))

    # 侧面棱面（三角化 + Flat Shading + 连续柱面 UV：V=0 底部，V=1 尖顶）
    for r_idx in range(len(ring_verts) - 1):
        v0_t = rings_t[r_idx]
        v1_t = rings_t[r_idx + 1]
        r0 = ring_verts[r_idx]
        r1 = ring_verts[r_idx + 1]
        for s in range(sides):
            ns = (s + 1) % sides
            u0 = s / sides
            u1 = (s + 1) / sides
            a, b, c, d = r0[s], r0[ns], r1[ns], r1[s]
            f1 = bm.faces.new((a, b, c))
            f1.smooth = False
            f1.loops[0][uv_layer].uv = (u0, v0_t)
            f1.loops[1][uv_layer].uv = (u1, v0_t)
            f1.loops[2][uv_layer].uv = (u1, v1_t)

            f2 = bm.faces.new((a, c, d))
            f2.smooth = False
            f2.loops[0][uv_layer].uv = (u0, v0_t)
            f2.loops[1][uv_layer].uv = (u1, v1_t)
            f2.loops[2][uv_layer].uv = (u0, v1_t)

    # 尖顶棱锥面
    top_ring = ring_verts[-1]
    top_v = rings_t[-1]
    for s in range(sides):
        ns = (s + 1) % sides
        u0 = s / sides
        u1 = (s + 1) / sides
        f = bm.faces.new((top_ring[s], top_ring[ns], tip_vert))
        f.smooth = False
        f.loops[0][uv_layer].uv = (u0, top_v)
        f.loops[1][uv_layer].uv = (u1, top_v)
        f.loops[2][uv_layer].uv = ((u0 + u1) * 0.5, 1.0)

    # 底部封口
    bot_ring = ring_verts[0]
    for s in range(sides):
        ns = (s + 1) % sides
        f = bm.faces.new((bot_ring[ns], bot_ring[s], bot_center))
        f.smooth = False
        for loop in f.loops:
            loop[uv_layer].uv = (0.5, 0.0)


def build_crystal_cluster():
    clear_scene()
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # 5 根不对称融合棱柱（总高 ~2.52m，底宽 ~1.2m）
    specs = [
        (Vector((0.00, 0.00, 0.0)), (math.radians(6), math.radians(-5), 0.15), 2.52, 0.34, 7, 101),
        (Vector((0.26, 0.16, 0.0)), (math.radians(-16), math.radians(14), 0.85), 1.94, 0.27, 6, 202),
        (Vector((-0.28, 0.14, 0.0)), (math.radians(-18), math.radians(-20), 2.10), 1.66, 0.24, 5, 303),
        (Vector((0.12, -0.32, 0.0)), (math.radians(28), math.radians(12), 4.05), 1.24, 0.21, 6, 404),
        (Vector((-0.22, -0.24, 0.0)), (math.radians(24), math.radians(-26), 5.30), 0.96, 0.18, 5, 505),
    ]
    for base_p, tilt, h, r, sides, sd in specs:
        add_faceted_crystal_pillar(bm, uv_layer, base_p, tilt, h, r, sides, sd)

    obj = create_mesh_object("vfx_mesh_crystal_cluster", bm)
    return export_single_mesh_glb(obj, "vfx_mesh_crystal_cluster.glb")


def build_shockwave_skirt():
    clear_scene()
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # 内径 0.6m -> 外径 2.4m，边缘自然起伏高度 0.35m ~ 0.85m，轻微螺旋扭曲与不规则浪峰
    seg_u = 36
    seg_v = 6
    r_inner = 0.60
    r_outer = 2.40

    grid = []
    for iv in range(seg_v + 1):
        v = iv / seg_v
        ring = []
        for iu in range(seg_u):
            u = iu / seg_u
            base_ang = u * math.tau
            # 轻微螺旋扭曲
            twist = v * 0.38
            ang = base_ang + twist
            # 多频不规则浪峰（外沿高度 0.35m ~ 0.85m）
            wave = (
                0.50
                + 0.26 * math.sin(base_ang * 3.0 + 0.4)
                + 0.16 * math.cos(base_ang * 5.0 - 0.9)
                + 0.08 * math.sin(base_ang * 7.0 + 1.7)
            )
            wave = max(0.0, min(1.0, wave))
            edge_h = 0.35 + wave * 0.50
            # 半径向外微弧扩展 + 浪峰略微外探
            r = r_inner + (r_outer - r_inner) * (v ** 0.92) + (wave - 0.5) * 0.18 * (v ** 1.4)
            # 底部贴地、中段向外斜上方翻卷抬起，外沿微微回卷形成立体气浪裙摆
            lift_curve = math.sin(v * math.pi * 0.62)
            z = 0.02 + edge_h * lift_curve
            ring.append(bm.verts.new(Vector((math.cos(ang) * r, math.sin(ang) * r, z))))
        grid.append(ring)

    for iv in range(seg_v):
        v0 = iv / seg_v
        v1 = (iv + 1) / seg_v
        for iu in range(seg_u):
            nu = (iu + 1) % seg_u
            u0 = iu / seg_u
            u1 = (iu + 1) / seg_u
            a = grid[iv][iu]
            b = grid[iv][nu]
            c = grid[iv + 1][nu]
            d = grid[iv + 1][iu]
            f1 = bm.faces.new((a, b, c))
            f1.smooth = True
            f1.loops[0][uv_layer].uv = (u0, v0)
            f1.loops[1][uv_layer].uv = (u1, v0)
            f1.loops[2][uv_layer].uv = (u1, v1)

            f2 = bm.faces.new((a, c, d))
            f2.smooth = True
            f2.loops[0][uv_layer].uv = (u0, v0)
            f2.loops[1][uv_layer].uv = (u1, v1)
            f2.loops[2][uv_layer].uv = (u0, v1)

    obj = create_mesh_object("vfx_mesh_shockwave_skirt", bm)
    return export_single_mesh_glb(obj, "vfx_mesh_shockwave_skirt.glb")


def add_twisted_hollow_tube(bm, uv_layer, seg_u, seg_v, height, r_bot, r_top,
                            twist_turns, zig_amp, ripple_amp, seed):
    rng = random.Random(seed)
    # 完整漏斗倒锥龙卷中心轴（底部锚定地面，中上段轻微螺旋摆动）
    axis_offsets = []
    for iv in range(seg_v + 1):
        v = iv / seg_v
        env = math.sin(v * math.pi) * (0.4 + 0.6 * v)
        ox = math.sin(v * math.tau * 1.15 + seed) * zig_amp * env
        oy = math.cos(v * math.tau * 1.15 + seed) * zig_amp * env
        axis_offsets.append(Vector((ox, oy, v * height)))

    grid = []
    for iv in range(seg_v + 1):
        v = iv / seg_v
        center = axis_offsets[iv]
        # 底部紧凑、中段收腰、向上平滑张开成漏斗龙卷，顶部自然微卷蒸汽云冠
        funnel_t = (v ** 1.38)
        crown_flare = 0.16 * max(0.0, (v - 0.72) / 0.28) ** 2
        base_r = r_bot + (r_top - r_bot) * funnel_t + crown_flare * r_top
        ring = []
        for iu in range(seg_u):
            u = iu / seg_u
            ang = u * math.tau + v * twist_turns * math.tau
            rip = 1.0 + ripple_amp * math.sin(u * math.tau * 3.0 - v * 4.5 + seed)
            r = base_r * rip
            ring.append(bm.verts.new(center + Vector((math.cos(ang) * r, math.sin(ang) * r, 0.0))))
        grid.append(ring)

    for iv in range(seg_v):
        v0 = iv / seg_v
        v1 = (iv + 1) / seg_v
        for iu in range(seg_u):
            nu = (iu + 1) % seg_u
            u0 = iu / seg_u
            u1 = (iu + 1) / seg_u
            a = grid[iv][iu]
            b = grid[iv][nu]
            c = grid[iv + 1][nu]
            d = grid[iv + 1][iu]
            f1 = bm.faces.new((a, b, c))
            f1.smooth = True
            f1.loops[0][uv_layer].uv = (u0, v0)
            f1.loops[1][uv_layer].uv = (u1, v0)
            f1.loops[2][uv_layer].uv = (u1, v1)

            f2 = bm.faces.new((a, c, d))
            f2.smooth = True
            f2.loops[0][uv_layer].uv = (u0, v0)
            f2.loops[1][uv_layer].uv = (u1, v1)
            f2.loops[2][uv_layer].uv = (u0, v1)


def build_vortex_column():
    clear_scene()
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # 双层倒锥漏斗龙卷（总高 4.5m：底部紧凑 0.55m -> 顶部张开 1.95m，顶部自然云冠）
    # 内层紧致浓汽芯：14 x 12 x 2 = 336 tris
    add_twisted_hollow_tube(bm, uv_layer, 14, 12, 4.5, 0.26, 0.96, 1.15, 0.14, 0.07, 701)
    # 外层柔和螺旋气纱：18 x 12 x 2 = 432 tris
    add_twisted_hollow_tube(bm, uv_layer, 18, 12, 4.5, 0.55, 1.92, 1.35, 0.18, 0.09, 802)

    obj = create_mesh_object("vfx_mesh_vortex_column", bm)
    return export_single_mesh_glb(obj, "vfx_mesh_vortex_column.glb")


def build_burst_shards():
    clear_scene()
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # 原点在正中心，16 根长短不一、向三维空间各个角度不规则炸开的细长多面体晶刃（半径 ~1.8m）
    rng = random.Random(909)
    shard_count = 16
    golden_angle = math.pi * (3.0 - math.sqrt(5.0))

    for i in range(shard_count):
        y = 1.0 - (i / float(shard_count - 1)) * 2.0
        r_xy = math.sqrt(max(0.0, 1.0 - y * y))
        theta = golden_angle * i + rng.uniform(-0.28, 0.28)
        d = Vector((math.cos(theta) * r_xy, math.sin(theta) * r_xy, y + rng.uniform(-0.18, 0.18))).normalized()

        # 构建局部正交基（z_axis = d）
        ref = Vector((0.0, 0.0, 1.0)) if abs(d.z) < 0.9 else Vector((1.0, 0.0, 0.0))
        x_ax = d.cross(ref).normalized()
        y_ax = d.cross(x_ax).normalized()

        # 长短错落：主刺 1.45~1.82m，次刺 0.92~1.38m
        length = rng.uniform(1.42, 1.82) if (i % 2 == 0) else rng.uniform(0.92, 1.38)
        mid_r = length * rng.uniform(0.095, 0.145)
        sides = 6 if (i % 2 == 0) else 5

        root_v = bm.verts.new(d * rng.uniform(0.04, 0.12))
        tip_v = bm.verts.new(d * length)

        ring_a = []
        ring_b = []
        for s in range(sides):
            ang = (s / sides) * math.tau + rng.uniform(-0.16, 0.16)
            ecc = 1.25 if (s % 2 == 0) else 0.72
            offset_dir = x_ax * math.cos(ang) + y_ax * math.sin(ang)
            pa = d * (length * 0.24) + offset_dir * (mid_r * ecc)
            pb = d * (length * 0.62) + offset_dir * (mid_r * 0.68 * ecc)
            ring_a.append(bm.verts.new(pa))
            ring_b.append(bm.verts.new(pb))

        for s in range(sides):
            ns = (s + 1) % sides
            u0 = s / sides
            u1 = (s + 1) / sides

            # 中心根部 -> ring_a (V: 0.0 -> 0.28)
            f0 = bm.faces.new((root_v, ring_a[ns], ring_a[s]))
            f0.smooth = False
            f0.loops[0][uv_layer].uv = ((u0 + u1) * 0.5, 0.0)
            f0.loops[1][uv_layer].uv = (u1, 0.28)
            f0.loops[2][uv_layer].uv = (u0, 0.28)

            # ring_a -> ring_b (V: 0.28 -> 0.68)
            f1 = bm.faces.new((ring_a[s], ring_a[ns], ring_b[ns]))
            f1.smooth = False
            f1.loops[0][uv_layer].uv = (u0, 0.28)
            f1.loops[1][uv_layer].uv = (u1, 0.28)
            f1.loops[2][uv_layer].uv = (u1, 0.68)

            f2 = bm.faces.new((ring_a[s], ring_b[ns], ring_b[s]))
            f2.smooth = False
            f2.loops[0][uv_layer].uv = (u0, 0.28)
            f2.loops[1][uv_layer].uv = (u1, 0.68)
            f2.loops[2][uv_layer].uv = (u0, 0.68)

            # ring_b -> 尖端 (V: 0.68 -> 1.0)
            f3 = bm.faces.new((ring_b[s], ring_b[ns], tip_v))
            f3.smooth = False
            f3.loops[0][uv_layer].uv = (u0, 0.68)
            f3.loops[1][uv_layer].uv = (u1, 0.68)
            f3.loops[2][uv_layer].uv = ((u0 + u1) * 0.5, 1.0)

    obj = create_mesh_object("vfx_mesh_burst_shards", bm)
    return export_single_mesh_glb(obj, "vfx_mesh_burst_shards.glb")


if __name__ == "__main__":
    build_crystal_cluster()
    build_shockwave_skirt()
    build_vortex_column()
    build_burst_shards()
