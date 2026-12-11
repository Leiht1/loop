import math
import os
import random
import bpy
import bmesh
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "Loopbound", "assets", "vfx", "moon_cleave")
os.makedirs(OUT_DIR, exist_ok=True)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_single_mesh(bm: bmesh.types.BMesh, name: str, filename: str, smooth: bool = True):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", [smooth] * len(me.polygons))
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    me.calc_loop_triangles()
    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format='GLB',
        use_selection=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials='NONE',
        export_yup=True,
    )
    print(f"EXPORTED {filename} tris={len(me.loop_triangles)}")


# ---------------------------------------------------------------------------
# 1. Sculpted 3D Crescent Wave Shell (forward = -Z in Godot => +Y in Blender)
#    UV.x: 0..1 along arc left-to-right, UV.y: 0 (razor outer edge) -> 1 (trailing nebula wake)
# ---------------------------------------------------------------------------
def build_crescent_wave():
    reset_scene()
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    arc_segs = 44
    prof_rings = 7
    outer_radius = 4.6
    max_depth = 2.15
    max_thick = 0.24

    # Build top + bottom sculpted airfoil-like blade shell along a 165-deg crescent arc
    top_grid = []
    bot_grid = []
    for i in range(arc_segs + 1):
        u = i / arc_segs  # 0..1 along arc
        ang = (u - 0.5) * math.radians(168.0)
        taper = math.sin(u * math.pi) ** 0.58  # razor tips at both crescent horns!
        dir_r = Vector((math.sin(ang), math.cos(ang), 0.0))

        t_row = []
        b_row = []
        for j in range(prof_rings):
            v = j / (prof_rings - 1)  # 0 = leading edge, 1 = trailing wake edge
            # Swept-back crescent profile
            rad = outer_radius - v * max_depth * taper
            # Slight graceful wing-camber twist near tips
            z_camber = 0.26 * (1.0 - taper) * (0.5 - v)
            # Airfoil thickness: zero at leading edge (v=0) and trailing edge (v=1), thickest near v=0.22
            thick = max_thick * taper * (math.sin(v * math.pi) ** 0.72) * (1.15 - 0.45 * v)
            base_p = dir_r * rad + Vector((0.0, -outer_radius * 0.62, z_camber))
            if j == 0 or j == prof_rings - 1:
                vert = bm.verts.new(base_p)
                t_row.append((vert, u, v))
                b_row.append((vert, u, v))
            else:
                vt = bm.verts.new(base_p + Vector((0.0, 0.0, thick)))
                vb = bm.verts.new(base_p - Vector((0.0, 0.0, thick)))
                t_row.append((vt, u, v))
                b_row.append((vb, u, v))
        top_grid.append(t_row)
        bot_grid.append(b_row)

    def add_quad_uv(a, b, c, d):
        verts = [a[0], b[0], c[0], d[0]]
        uvs = [(a[1], a[2]), (b[1], b[2]), (c[1], c[2]), (d[1], d[2])]
        # Deduplicate degenerate tip vertices cleanly into triangles
        uniq_v, uniq_uv = [], []
        for v_item, uv_item in zip(verts, uvs):
            if not uniq_v or v_item != uniq_v[-1]:
                uniq_v.append(v_item)
                uniq_uv.append(uv_item)
        if len(uniq_v) > 1 and uniq_v[0] == uniq_v[-1]:
            uniq_v.pop()
            uniq_uv.pop()
        if len(uniq_v) < 3:
            return
        try:
            f = bm.faces.new(uniq_v)
            for loop, uv_val in zip(f.loops, uniq_uv):
                loop[uv_layer].uv = uv_val
        except ValueError:
            pass

    for i in range(arc_segs):
        for j in range(prof_rings - 1):
            add_quad_uv(top_grid[i][j], top_grid[i + 1][j], top_grid[i + 1][j + 1], top_grid[i][j + 1])
            add_quad_uv(bot_grid[i][j + 1], bot_grid[i + 1][j + 1], bot_grid[i + 1][j], bot_grid[i][j])

    export_single_mesh(bm, "MoonCrescentWave", "moon_crescent_wave.glb", smooth=True)


# ---------------------------------------------------------------------------
# 2. Sculpted 3D Jagged Torn Spatial Rift Lens (along local X = -5.5..+5.5)
#    UV.x: 0..1 along length, UV.y: 0 (bottom rim) -> 0.5 (void core) -> 1 (top rim)
# ---------------------------------------------------------------------------
def build_space_rift():
    reset_scene()
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    rng = random.Random(4091)
    segs = 48
    half_len = 5.4
    max_half_h = 0.72
    max_depth = 0.22

    # 8-point closed lens cross-section per slice (front/back faces + jagged upper/lower torn rims)
    slices = []
    for i in range(segs + 1):
        u = i / segs
        x = (u * 2.0 - 1.0) * half_len
        env = math.sin(u * math.pi) ** 0.72
        # Irregular crackling lightning jaggedness along top & bottom edges
        jag_top = (1.0 + 0.28 * math.sin(u * 29.0) + 0.16 * math.cos(u * 53.0) + rng.uniform(-0.10, 0.10)) * env
        jag_bot = (1.0 + 0.26 * math.cos(u * 31.0 + 1.2) + 0.15 * math.sin(u * 59.0) + rng.uniform(-0.10, 0.10)) * env
        z_wave = 0.14 * math.sin(u * 9.0) * env

        h_top = max_half_h * max(0.02, jag_top)
        h_bot = -max_half_h * max(0.02, jag_bot)
        d = max_depth * env

        if i == 0 or i == segs:
            v_tip = bm.verts.new(Vector((x, 0.0, 0.0)))
            slices.append([(v_tip, u, 0.5)] * 6)
        else:
            # Cross-section around the torn dimensional lens:
            # 0: top razor rim, 1: front-upper, 2: front-lower, 3: bottom razor rim, 4: back-lower, 5: back-upper
            pts = [
                (Vector((x, 0.0, z_wave + h_top)), 1.0),
                (Vector((x, -d, z_wave + h_top * 0.42)), 0.72),
                (Vector((x, -d, z_wave + h_bot * 0.42)), 0.28),
                (Vector((x, 0.0, z_wave + h_bot)), 0.0),
                (Vector((x, d, z_wave + h_bot * 0.42)), 0.28),
                (Vector((x, d, z_wave + h_top * 0.42)), 0.72),
            ]
            slices.append([(bm.verts.new(p), u, v_coord) for (p, v_coord) in pts])

    for i in range(segs):
        a = slices[i]
        b = slices[i + 1]
        for k in range(6):
            nk = (k + 1) % 6
            verts = [a[k][0], b[k][0], b[nk][0], a[nk][0]]
            uvs = [(a[k][1], a[k][2]), (b[k][1], b[k][2]), (b[nk][1], b[nk][2]), (a[nk][1], a[nk][2])]
            uniq_v, uniq_uv = [], []
            for vv, uu in zip(verts, uvs):
                if not uniq_v or vv != uniq_v[-1]:
                    uniq_v.append(vv)
                    uniq_uv.append(uu)
            if len(uniq_v) > 1 and uniq_v[0] == uniq_v[-1]:
                uniq_v.pop()
                uniq_uv.pop()
            if len(uniq_v) < 3:
                continue
            try:
                f = bm.faces.new(uniq_v)
                for loop, uv_val in zip(f.loops, uniq_uv):
                    loop[uv_layer].uv = uv_val
            except ValueError:
                pass

    export_single_mesh(bm, "SpaceRiftMesh", "space_rift_mesh.glb", smooth=False)


# ---------------------------------------------------------------------------
# 3. Faceted 3D Obsidian Dimensional Glass Shard (for 200+ shattering pieces)
# ---------------------------------------------------------------------------
def build_space_shard():
    reset_scene()
    bm = bmesh.new()
    # Asymmetric razor-sharp shattered glass prism
    v_top = bm.verts.new(Vector((0.03, 0.0, 0.42)))
    v_bot = bm.verts.new(Vector((-0.02, 0.0, -0.34)))
    ring = [
        bm.verts.new(Vector((0.14, 0.02, 0.08))),
        bm.verts.new(Vector((0.03, 0.055, 0.04))),
        bm.verts.new(Vector((-0.12, 0.015, -0.04))),
        bm.verts.new(Vector((-0.04, -0.05, 0.06))),
        bm.verts.new(Vector((0.09, -0.035, -0.06))),
    ]
    for i in range(len(ring)):
        j = (i + 1) % len(ring)
        bm.faces.new((ring[i], ring[j], v_top))
        bm.faces.new((ring[j], ring[i], v_bot))
    export_single_mesh(bm, "SpaceShardMesh", "space_shard.glb", smooth=False)


build_crescent_wave()
build_space_rift()
build_space_shard()
print("MOON_VFX_MESHES_DONE")
