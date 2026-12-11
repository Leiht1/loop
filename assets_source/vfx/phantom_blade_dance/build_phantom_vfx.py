import bpy
import bmesh
import math
import os
from mathutils import Vector

OUT_DIR = r"D:\codex项目\3D\Loopbound\assets\vfx\phantom_blade_dance"
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_glb(objs, filename):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_texcoords=True,
        export_attributes=True,
        export_materials='NONE',
    )
    tri_count = 0
    for o in objs:
        if o.type == 'MESH':
            o.data.calc_loop_triangles()
            tri_count += len(o.data.loop_triangles)
    print(f"EXPORTED {filename}: {tri_count} tris")


def build_crimson_slash_arc():
    """
    Sculpted 3D Sweeping 240-deg Crimson-Ink Blade Slash Ribbon!
    Blender XY plane (becomes horizontal XZ in Godot!), facing +Y (Godot -Z).
    UV.x = 0..1 along arc; UV.y = 0 (razor outer cutting edge) -> 1 (trailing ink wake).
    """
    clear_scene()
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    arc_segs = 44
    rad_segs = 7
    half_angle = math.radians(122.0)  # sweeping 244-degree grand crescent blade!
    outer_r = 2.65
    inner_r = 1.15

    grid = []
    for i in range(arc_segs + 1):
        u = i / arc_segs
        ang = -half_angle + u * (2.0 * half_angle)
        # Taper horns crisply at both ends, swell dramatically at the cutting apex!
        taper = math.sin(u * math.pi)
        width_scale = 0.12 + 0.88 * pow(taper, 0.58)
        row = []
        for j in range(rad_segs + 1):
            v = j / rad_segs  # 0 = razor outer rim, 1 = inner trailing wake
            r = outer_r - v * (outer_r - inner_r) * width_scale
            # Subtle graceful 3D bevel ridge & slight wave lift along the blade plane
            z = (0.14 * math.sin(v * math.pi) * taper) + 0.06 * math.sin(u * math.pi * 3.0) * v
            x = math.sin(ang) * r
            y = math.cos(ang) * r
            row.append(bm.verts.new(Vector((x, y, z))))
        grid.append(row)

    for i in range(arc_segs):
        for j in range(rad_segs):
            v00 = grid[i][j]
            v10 = grid[i + 1][j]
            v11 = grid[i + 1][j + 1]
            v01 = grid[i][j + 1]
            f = bm.faces.new((v00, v10, v11, v01))
            f.smooth = True
            uvs = [
                (i / arc_segs, j / rad_segs),
                ((i + 1) / arc_segs, j / rad_segs),
                ((i + 1) / arc_segs, (j + 1) / rad_segs),
                (i / arc_segs, (j + 1) / rad_segs),
            ]
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv

    mesh = bpy.data.meshes.new("CrimsonSlashArcMesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("CrimsonSlashArc", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb([obj], "crimson_slash_arc.glb")


def build_crimson_petal():
    """Sculpted Curved 3D Crimson Blossom / Autumn Maple Petal for 260 fluttering MultiMesh petals!"""
    clear_scene()
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    # Graceful organic curved petal with subtle central cup & notched crimson tip (16 tris)
    p_base = bm.verts.new(Vector((0.0, -0.18, 0.02)))
    p_l1 = bm.verts.new(Vector((-0.11, -0.05, 0.04)))
    p_r1 = bm.verts.new(Vector((0.11, -0.05, 0.04)))
    p_l2 = bm.verts.new(Vector((-0.14, 0.11, -0.01)))
    p_r2 = bm.verts.new(Vector((0.14, 0.11, -0.01)))
    p_tl = bm.verts.new(Vector((-0.06, 0.22, -0.05)))
    p_tr = bm.verts.new(Vector((0.06, 0.22, -0.05)))
    p_notch = bm.verts.new(Vector((0.0, 0.17, -0.03)))
    p_mid = bm.verts.new(Vector((0.0, 0.03, 0.00)))

    ring = [p_base, p_r1, p_r2, p_tr, p_notch, p_tl, p_l2, p_l1]
    for i in range(len(ring)):
        v0 = ring[i]
        v1 = ring[(i + 1) % len(ring)]
        f = bm.faces.new((v0, v1, p_mid))
        f.smooth = True
        for l in f.loops:
            c = l.vert.co
            l[uv_layer].uv = (c.x * 3.0 + 0.5, (c.y + 0.18) / 0.42)

    mesh = bpy.data.meshes.new("CrimsonPetalMesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("CrimsonPetal", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb([obj], "crimson_petal.glb")


def build_hexagram_blade_pillar():
    """Sculpted Sleek 3D Crimson-Gold Hexagram Seal Spire marking each Phantom Vertex!"""
    clear_scene()
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    # Tapered 6-faceted ceremonial blade-seal spire extending upward along Blender +Z (Godot +Y!)
    levels = [
        (0.0,  0.14),
        (0.45, 0.22),
        (1.60, 0.14),
        (2.85, 0.07),
        (3.60, 0.008),
    ]
    sides = 6
    rings = []
    for (z, r) in levels:
        ring = []
        for s in range(sides):
            a = 2.0 * math.pi * s / sides
            ring.append(bm.verts.new(Vector((math.cos(a) * r, math.sin(a) * r, z))))
        rings.append(ring)

    for i in range(len(rings) - 1):
        for s in range(sides):
            sn = (s + 1) % sides
            f = bm.faces.new((rings[i][s], rings[i][sn], rings[i + 1][sn], rings[i + 1][s]))
            f.smooth = False
            for l in f.loops:
                p = l.vert.co
                l[uv_layer].uv = (math.atan2(p.y, p.x) / (2.0 * math.pi) + 0.5, p.z / 3.6)

    mesh = bpy.data.meshes.new("HexagramBladePillarMesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("HexagramBladePillar", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb([obj], "hexagram_blade_pillar.glb")


if __name__ == "__main__":
    build_crimson_slash_arc()
    build_crimson_petal()
    build_hexagram_blade_pillar()
    print("ALL_PHANTOM_VFX_BUILT_OK")
