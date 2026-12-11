import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix, Euler

OUT_DIR = r"D:\codex项目\3D\Loopbound\assets\vfx\azure_dragon"
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def ensure_uv_and_vcol(mesh, color_fn):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    uv_layer = bm.loops.layers.uv.verify()
    col_layer = bm.loops.layers.color.verify()

    # Compute bounding box for clean procedural UVs
    verts = [v.co for v in bm.verts]
    if not verts:
        bm.free()
        return
    min_x = min(v.x for v in verts)
    max_x = max(v.x for v in verts)
    min_y = min(v.y for v in verts)
    max_y = max(v.y for v in verts)
    min_z = min(v.z for v in verts)
    max_z = max(v.z for v in verts)
    dx = max(max_x - min_x, 1e-4)
    dy = max(max_y - min_y, 1e-4)
    dz = max(max_z - min_z, 1e-4)

    for face in bm.faces:
        face.smooth = True
        for loop in face.loops:
            p = loop.vert.co
            u = (p.y - min_y) / dy
            ang = math.atan2(p.z, p.x) / (2.0 * math.pi) + 0.5
            loop[uv_layer].uv = (u, ang)
            rgba = color_fn(p, (min_x, max_x, min_y, max_y, min_z, max_z))
            loop[col_layer] = rgba

    bm.to_mesh(mesh)
    bm.free()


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


def create_tube_along_points(bm, points, radii, segments=10, cap_start=True, cap_end=True, oval_xy=(1.0, 1.0)):
    rings = []
    n_pts = len(points)
    for i, (pt, rad) in enumerate(zip(points, radii)):
        if i == 0:
            tan = (points[1] - points[0]).normalized()
        elif i == n_pts - 1:
            tan = (points[-1] - points[-2]).normalized()
        else:
            tan = (points[i + 1] - points[i - 1]).normalized()
        ref = Vector((0, 0, 1)) if abs(tan.z) < 0.92 else Vector((1, 0, 0))
        side = tan.cross(ref).normalized()
        up = side.cross(tan).normalized()
        ring = []
        for s in range(segments):
            a = 2.0 * math.pi * s / segments
            offset = (side * math.cos(a) * oval_xy[0] + up * math.sin(a) * oval_xy[1]) * rad
            ring.append(bm.verts.new(pt + offset))
        rings.append(ring)

    for i in range(n_pts - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        for s in range(segments):
            sn = (s + 1) % segments
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    if cap_start and len(rings[0]) >= 3:
        center = bm.verts.new(points[0])
        for s in range(segments):
            sn = (s + 1) % segments
            bm.faces.new((rings[0][sn], rings[0][s], center))
    if cap_end and len(rings[-1]) >= 3:
        center = bm.verts.new(points[-1])
        for s in range(segments):
            sn = (s + 1) % segments
            bm.faces.new((rings[-1][s], rings[-1][sn], center))
    return rings


def add_fin_blade(bm, base_pts, tip_pts, thickness=0.045):
    # Creates a sculpted 3D double-sided fin blade with beveled ridge
    n = len(base_pts)
    left_base = []
    right_base = []
    mid_tip = []
    for i in range(n):
        bp = base_pts[i]
        tp = tip_pts[i]
        t = i / max(n - 1, 1)
        thick = thickness * math.sin(t * math.pi) * 0.85 + thickness * 0.15
        left_base.append(bm.verts.new(bp + Vector((-thick, 0.0, 0.0))))
        right_base.append(bm.verts.new(bp + Vector((thick, 0.0, 0.0))))
        mid_tip.append(bm.verts.new(tp))
    for i in range(n - 1):
        bm.faces.new((left_base[i], left_base[i + 1], mid_tip[i + 1], mid_tip[i]))
        bm.faces.new((right_base[i + 1], right_base[i], mid_tip[i], mid_tip[i + 1]))
        bm.faces.new((left_base[i + 1], left_base[i], right_base[i], right_base[i + 1]))


def build_dragon_head():
    """
    Hand-sculpted Majestic Eastern Loong Head!
    Blender coords: +Y = FORWARD (becomes Godot -Z after glTF export_yup=True!),
                    +Z = UP (becomes Godot +Y!), +X = RIGHT!
    Vertex color encoding:
      R = 1.0 -> Liquid Imperial Gold (Antlers, Whiskers, Brow Ridges, Fangs, Mane Tips)
      G = 1.0 -> Translucent Jade-Emerald Dragon Scales (Cranium, Snout, Jaw)
      B = 1.0 -> Blinding White-Gold Dragon Breath / Roaring Eyes & Throat Core
    """
    clear_scene()
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.verify()
    uv_layer = bm.loops.layers.uv.verify()

    def paint_new_faces(prev_count, rgba, uv_mode="head"):
        bm.faces.ensure_lookup_table()
        for f in bm.faces[prev_count:]:
            f.smooth = True
            for l in f.loops:
                p = l.vert.co
                l[col_layer] = rgba
                if uv_mode == "head":
                    l[uv_layer].uv = (p.y * 0.45 + 0.5, math.atan2(p.z, p.x) / (2.0 * math.pi) + 0.5)
                else:
                    l[uv_layer].uv = (p.y * 0.7 + 0.5, p.z * 0.7 + 0.5)

    # 1. Upper Cranium & Fierce Elongated Eastern Snout (+Y forward, +Z up)
    prev = len(bm.faces)
    upper_profile = [
        # (y, z_center, rx, rz, arch_bias)
        (-0.88, 0.02, 0.58, 0.50, 0.0),   # neck socket
        (-0.45, 0.14, 0.66, 0.56, 0.08),  # back skull
        (0.05,  0.22, 0.62, 0.52, 0.14),  # brow peak
        (0.48,  0.14, 0.46, 0.36, 0.06),  # snout bridge
        (0.95,  0.12, 0.38, 0.30, 0.04),  # mid snout
        (1.38,  0.18, 0.43, 0.31, 0.08),  # flared eastern dragon nostrils!
        (1.68,  0.16, 0.28, 0.20, 0.04),  # snout tip
        (1.82,  0.12, 0.08, 0.07, 0.0),   # tapered nose ridge
    ]
    seg = 16
    rings = []
    for (y, zc, rx, rz, arch) in upper_profile:
        ring = []
        for s in range(seg):
            a = 2.0 * math.pi * s / seg
            ca = math.cos(a)
            sa = math.sin(a)
            # Flatten underside of upper jaw cleanly so roaring mouth opens cleanly
            x = ca * rx
            if sa < 0.0:
                z = zc + sa * rz * 0.38
            else:
                # Sculpted dorsal ridge crest along top center
                ridge = pow(max(0.0, sa), 4.0) * arch
                z = zc + sa * rz + ridge
            ring.append(bm.verts.new(Vector((x, y, z))))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for s in range(seg):
            sn = (s + 1) % seg
            bm.faces.new((rings[i][s], rings[i][sn], rings[i + 1][sn], rings[i + 1][s]))
    # Cap nose & back
    nose_c = bm.verts.new(Vector((0.0, 1.88, 0.11)))
    for s in range(seg):
        sn = (s + 1) % seg
        bm.faces.new((rings[-1][s], rings[-1][sn], nose_c))
    paint_new_faces(prev, (0.18, 1.0, 0.08, 1.0))

    # 2. Roaring Open Lower Jaw (angled boldly downward -26 deg!)
    prev = len(bm.faces)
    jaw_pts = [
        Vector((0.0, -0.35, -0.18)),
        Vector((0.0, 0.15, -0.32)),
        Vector((0.0, 0.72, -0.50)),
        Vector((0.0, 1.24, -0.62)),
        Vector((0.0, 1.54, -0.56)),
    ]
    jaw_rads = [0.42, 0.36, 0.30, 0.24, 0.10]
    create_tube_along_points(bm, jaw_pts, jaw_rads, segments=12, oval_xy=(1.25, 0.58))
    paint_new_faces(prev, (0.24, 0.95, 0.10, 1.0))

    # 3. Blazing White-Gold Roaring Dragon Throat / Breath Core inside the open mouth!
    prev = len(bm.faces)
    throat_pts = [
        Vector((0.0, -0.10, -0.04)),
        Vector((0.0, 0.45, -0.12)),
        Vector((0.0, 1.02, -0.16)),
    ]
    create_tube_along_points(bm, throat_pts, [0.30, 0.26, 0.14], segments=10, oval_xy=(1.1, 0.75))
    paint_new_faces(prev, (0.65, 0.35, 1.0, 1.0))

    # 4. Sculpted Fierce Golden Fangs (4 prominent upper + lower canine fangs)
    prev = len(bm.faces)
    for sx in (-1.0, 1.0):
        # Upper front fangs
        create_tube_along_points(bm, [
            Vector((sx * 0.26, 1.32, 0.02)),
            Vector((sx * 0.27, 1.35, -0.14)),
            Vector((sx * 0.24, 1.33, -0.30)),
        ], [0.075, 0.045, 0.008], segments=6)
        # Upper mid fangs
        create_tube_along_points(bm, [
            Vector((sx * 0.34, 0.88, -0.02)),
            Vector((sx * 0.35, 0.90, -0.22)),
        ], [0.06, 0.008], segments=6)
        # Lower front fangs curving upward
        create_tube_along_points(bm, [
            Vector((sx * 0.20, 1.28, -0.52)),
            Vector((sx * 0.22, 1.32, -0.34)),
            Vector((sx * 0.20, 1.31, -0.22)),
        ], [0.065, 0.038, 0.008], segments=6)
    paint_new_faces(prev, (1.0, 0.40, 0.85, 1.0))

    # 5. Glowing Imperial Golden Eyes + Fierce Sculpted Flame Brow Ridges
    prev = len(bm.faces)
    for sx in (-1.0, 1.0):
        eye_c = Vector((sx * 0.46, 0.24, 0.30))
        ret = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.145)
        for v in ret['verts']:
            v.co = Vector((v.co.x * 0.85, v.co.y * 1.25, v.co.z * 0.85)) + eye_c
    paint_new_faces(prev, (1.0, 0.25, 1.0, 1.0))

    prev = len(bm.faces)
    for sx in (-1.0, 1.0):
        brow_pts = [
            Vector((sx * 0.32, 0.62, 0.32)),
            Vector((sx * 0.56, 0.32, 0.48)),
            Vector((sx * 0.68, -0.12, 0.56)),
            Vector((sx * 0.82, -0.58, 0.62)),
        ]
        create_tube_along_points(bm, brow_pts, [0.08, 0.13, 0.10, 0.02], segments=7)
    paint_new_faces(prev, (1.0, 0.35, 0.15, 1.0))

    # 6. MAJESTIC BRANCHED EASTERN STAG ANTLERS (分叉鹿角 sweeping grandly back & up!)
    prev = len(bm.faces)
    for sx in (-1.0, 1.0):
        main_antler = [
            Vector((sx * 0.34, -0.18, 0.54)),
            Vector((sx * 0.56, -0.64, 0.96)),
            Vector((sx * 0.78, -1.24, 1.38)),
            Vector((sx * 0.92, -1.86, 1.72)),
            Vector((sx * 0.88, -2.32, 1.98)),
        ]
        create_tube_along_points(bm, main_antler, [0.115, 0.095, 0.075, 0.048, 0.012], segments=8)
        # Upper branch tine 1
        tine1 = [
            Vector((sx * 0.60, -0.78, 1.06)),
            Vector((sx * 0.54, -0.96, 1.48)),
            Vector((sx * 0.46, -1.04, 1.82)),
        ]
        create_tube_along_points(bm, tine1, [0.068, 0.042, 0.010], segments=6)
        # Outer branch tine 2
        tine2 = [
            Vector((sx * 0.82, -1.42, 1.48)),
            Vector((sx * 1.18, -1.68, 1.66)),
            Vector((sx * 1.38, -1.96, 1.88)),
        ]
        create_tube_along_points(bm, tine2, [0.058, 0.036, 0.010], segments=6)
    paint_new_faces(prev, (1.0, 0.25, 0.20, 1.0))

    # 7. LONG FLOWING SINUOUS DRAGON WHISKERS (飘逸双龙须 curving dramatically back!)
    prev = len(bm.faces)
    for sx in (-1.0, 1.0):
        whisker = [
            Vector((sx * 0.38, 1.36, 0.14)),
            Vector((sx * 0.92, 1.42, 0.24)),
            Vector((sx * 1.48, 0.98, 0.06)),
            Vector((sx * 1.62, 0.18, -0.18)),
            Vector((sx * 1.34, -0.78, 0.12)),
            Vector((sx * 1.56, -1.75, 0.36)),
            Vector((sx * 1.28, -2.45, 0.22)),
        ]
        create_tube_along_points(bm, whisker, [0.052, 0.046, 0.040, 0.034, 0.026, 0.018, 0.006], segments=6)
    paint_new_faces(prev, (1.0, 0.32, 0.40, 1.0))

    # 8. Flowing Imperial Mane & Cheek Whisker-Plumes (飘逸龙鬃)
    prev = len(bm.faces)
    mane_specs = [
        (0.0,  -0.38, 0.56,  0.0,  -1.55, 0.95, 0.14),
        (0.28, -0.42, 0.48,  0.52, -1.48, 0.72, 0.12),
        (-0.28,-0.42, 0.48, -0.52, -1.48, 0.72, 0.12),
        (0.55, -0.32, 0.18,  0.96, -1.35, 0.25, 0.11),
        (-0.55,-0.32, 0.18, -0.96, -1.35, 0.25, 0.11),
        (0.42, -0.25,-0.20,  0.78, -1.25,-0.38, 0.10),
        (-0.42,-0.25,-0.20, -0.78, -1.25,-0.38, 0.10),
        (0.0,  -0.22,-0.42,  0.0,  -1.15,-0.75, 0.11),
    ]
    for (x0, y0, z0, x1, y1, z1, rad) in mane_specs:
        mid = Vector(((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5 + 0.12))
        create_tube_along_points(bm, [Vector((x0, y0, z0)), mid, Vector((x1, y1, z1))], [rad, rad * 0.72, 0.012], segments=6)
    paint_new_faces(prev, (0.85, 0.75, 0.15, 1.0))

    mesh = bpy.data.meshes.new("DragonHeadMesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("DragonHead", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb([obj], "dragon_head.glb")


def build_dragon_body_segment():
    """
    Sculpted Muscular Armored Dragon Body Segment with Imperial Golden Dorsal Flame Fin!
    Extends along Blender Y = -0.62..+0.62 (overlaps cleanly across adjacent spline segments!).
    """
    clear_scene()
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.verify()
    uv_layer = bm.loops.layers.uv.verify()

    # Muscular overlapping armored scale ring along Y
    seg_u = 16
    rings_y = [-0.62, -0.36, -0.05, 0.28, 0.62]
    rings_r = [0.46, 0.56, 0.60, 0.55, 0.45]
    rings = []
    for y, r in zip(rings_y, rings_r):
        ring = []
        for s in range(seg_u):
            a = 2.0 * math.pi * s / seg_u
            ca = math.cos(a)
            sa = math.sin(a)
            # Slightly taller diamond-oval dragon torso with subtle dorsal spine & armored belly ribs
            scale_bump = 1.0 + 0.05 * math.cos(a * 8.0)
            x = ca * r * 0.96 * scale_bump
            z = sa * r * (1.06 if sa > 0 else 0.88) * scale_bump
            ring.append(bm.verts.new(Vector((x, y, z))))
        rings.append(ring)

    for i in range(len(rings) - 1):
        for s in range(seg_u):
            sn = (s + 1) % seg_u
            f = bm.faces.new((rings[i][s], rings[i][sn], rings[i + 1][sn], rings[i + 1][s]))
            f.smooth = True
            for l in f.loops:
                p = l.vert.co
                l[uv_layer].uv = ((p.y + 0.62) / 1.24, math.atan2(p.z, p.x) / (2.0 * math.pi) + 0.5)
                # Belly gold ribbing & dorsal ridge highlight
                belly = 1.0 if p.z < -0.34 else 0.0
                dorsal = 1.0 if p.z > 0.46 else 0.0
                l[col_layer] = (0.12 + belly * 0.65 + dorsal * 0.72, 1.0 - belly * 0.35, 0.06, 1.0)

    # Sculpted Flame-Curved Imperial Golden Dorsal Fin along top spine (+Z)!
    prev = len(bm.faces)
    base_pts = [
        Vector((0.0, 0.42, 0.50)),
        Vector((0.0, 0.14, 0.56)),
        Vector((0.0, -0.18, 0.54)),
        Vector((0.0, -0.52, 0.44)),
    ]
    tip_pts = [
        Vector((0.0, 0.30, 0.74)),
        Vector((0.0, -0.10, 1.08)),
        Vector((0.0, -0.46, 1.18)),
        Vector((0.0, -0.82, 0.86)),
    ]
    add_fin_blade(bm, base_pts, tip_pts, thickness=0.065)
    bm.faces.ensure_lookup_table()
    for f in bm.faces[prev:]:
        f.smooth = True
        for l in f.loops:
            p = l.vert.co
            l[uv_layer].uv = (p.y * 0.6 + 0.5, p.z * 0.6)
            l[col_layer] = (1.0, 0.42, 0.25, 1.0)

    mesh = bpy.data.meshes.new("DragonBodySegMesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("DragonBodySeg", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb([obj], "dragon_body_seg.glb")


def build_dragon_tail():
    """Sweeping Imperial Jade-Gold Caudal Tail Plume (+Y attaches to body, sweeps back to -Y)"""
    clear_scene()
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.verify()
    uv_layer = bm.loops.layers.uv.verify()

    # Tapered tail core
    pts = [
        Vector((0.0, 0.45, 0.0)),
        Vector((0.0, -0.25, 0.04)),
        Vector((0.0, -1.05, 0.14)),
        Vector((0.0, -1.95, 0.02)),
        Vector((0.0, -2.75, -0.06)),
    ]
    create_tube_along_points(bm, pts, [0.38, 0.28, 0.18, 0.09, 0.015], segments=10)
    for f in bm.faces:
        f.smooth = True
        for l in f.loops:
            p = l.vert.co
            l[uv_layer].uv = (p.y * 0.35 + 0.5, math.atan2(p.z, p.x) / (2.0 * math.pi) + 0.5)
            l[col_layer] = (0.25, 1.0, 0.12, 1.0)

    # Sweeping 5-plume golden-jade tail flame fan
    prev = len(bm.faces)
    plumes = [
        (0.0,  0.0,  0.0,  0.0, -3.55, 0.72, 0.11),
        (0.0,  0.0,  0.0,  0.48, -3.25, 0.34, 0.095),
        (0.0,  0.0,  0.0, -0.48, -3.25, 0.34, 0.095),
        (0.0,  0.0,  0.0,  0.28, -3.10, -0.45, 0.09),
        (0.0,  0.0,  0.0, -0.28, -3.10, -0.45, 0.09),
    ]
    for (_, _, _, tx, ty, tz, rad) in plumes:
        p0 = Vector((0.0, -1.15, 0.10))
        p1 = Vector((tx * 0.55, (p0.y + ty) * 0.5, tz * 0.55 + 0.16))
        p2 = Vector((tx, ty, tz))
        create_tube_along_points(bm, [p0, p1, p2], [rad, rad * 0.78, 0.012], segments=6)
    bm.faces.ensure_lookup_table()
    for f in bm.faces[prev:]:
        f.smooth = True
        for l in f.loops:
            p = l.vert.co
            l[uv_layer].uv = (p.y * 0.35 + 0.5, p.z * 0.5 + 0.5)
            l[col_layer] = (1.0, 0.45, 0.35, 1.0)

    mesh = bpy.data.meshes.new("DragonTailMesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("DragonTail", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb([obj], "dragon_tail.glb")


def build_dragon_claw():
    """Sculpted 4-Toed Eastern Dragon Talon (mirrorable left/right via scale.x!)"""
    clear_scene()
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.verify()
    uv_layer = bm.loops.layers.uv.verify()

    # Muscular upper limb + forearm reaching outward (+X) & downward (-Z) & slightly forward (+Y)
    arm_pts = [
        Vector((0.0, 0.0, 0.0)),
        Vector((0.46, 0.12, -0.26)),
        Vector((0.86, 0.48, -0.58)),
        Vector((1.06, 0.78, -0.74)),
    ]
    create_tube_along_points(bm, arm_pts, [0.24, 0.19, 0.15, 0.14], segments=9)
    for f in bm.faces:
        f.smooth = True
        for l in f.loops:
            l[uv_layer].uv = (l.vert.co.x * 0.6, l.vert.co.y * 0.6)
            l[col_layer] = (0.20, 1.0, 0.08, 1.0)

    # 4 Curved Razor-Sharp Golden Dragon Talons + Elbow Flame Tuft
    prev = len(bm.faces)
    wrist = Vector((1.06, 0.78, -0.74))
    talon_dirs = [
        Vector((0.36, 0.42, -0.18)),
        Vector((0.16, 0.54, -0.12)),
        Vector((-0.08, 0.46, -0.22)),
        Vector((-0.26, 0.18, -0.34)),
    ]
    for d in talon_dirs:
        p1 = wrist + d * 0.55 + Vector((0, 0, 0.06))
        p2 = wrist + d * 1.05 + Vector((0, 0, -0.18))
        create_tube_along_points(bm, [wrist, p1, p2], [0.065, 0.042, 0.008], segments=6)

    # Flowing elbow spirit-flame tuft sweeping backward
    elbow = Vector((0.52, 0.10, -0.30))
    create_tube_along_points(bm, [
        elbow,
        elbow + Vector((0.28, -0.45, 0.08)),
        elbow + Vector((0.42, -1.05, 0.26)),
    ], [0.11, 0.075, 0.012], segments=6)

    bm.faces.ensure_lookup_table()
    for f in bm.faces[prev:]:
        f.smooth = True
        for l in f.loops:
            l[uv_layer].uv = (l.vert.co.x * 0.6, l.vert.co.z * 0.6)
            l[col_layer] = (1.0, 0.35, 0.35, 1.0)

    mesh = bpy.data.meshes.new("DragonClawMesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("DragonClaw", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb([obj], "dragon_claw.glb")


def build_cloud_ring():
    """
    Sculpted 3D Eastern Auspicious Billowing Cloud Ring (立体东方祥云冲击环)!
    Unit radius ~2.0m in XY plane (becomes XZ horizontal plane in Godot!) with organically undulating
    curled cloud puffs around the perimeter so it looks genuinely volumetric and Eastern!
    """
    clear_scene()
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.verify()
    uv_layer = bm.loops.layers.uv.verify()

    major_segs = 48
    minor_segs = 14
    base_R = 2.0
    rings = []
    for i in range(major_segs):
        u = i / major_segs
        ang = u * 2.0 * math.pi
        # Organic billowing cloud puffs (harmonic waves of Eastern cloud scrolls!)
        puff = 1.0 + 0.24 * math.sin(ang * 7.0) + 0.16 * math.cos(ang * 11.0 + 0.8) + 0.10 * math.sin(ang * 17.0)
        R = base_R + 0.16 * math.sin(ang * 7.0 + 0.5)
        r_tube = 0.34 * puff
        z_wave = 0.14 * math.sin(ang * 5.0 + 0.3)
        center = Vector((math.cos(ang) * R, math.sin(ang) * R, z_wave))
        radial = Vector((math.cos(ang), math.sin(ang), 0.0))
        up = Vector((0.0, 0.0, 1.0))
        ring = []
        for j in range(minor_segs):
            v = j / minor_segs
            b = v * 2.0 * math.pi
            # Flatten bottom slightly and puff top outward like rolling thunder clouds
            rx = math.cos(b) * r_tube * 1.25
            rz = math.sin(b) * r_tube * (0.95 if math.sin(b) > 0 else 0.55)
            ring.append(bm.verts.new(center + radial * rx + up * rz))
        rings.append(ring)

    for i in range(major_segs):
        inext = (i + 1) % major_segs
        for j in range(minor_segs):
            jnext = (j + 1) % minor_segs
            f = bm.faces.new((rings[i][j], rings[inext][j], rings[inext][jnext], rings[i][jnext]))
            f.smooth = True
            for l in f.loops:
                p = l.vert.co
                a = math.atan2(p.y, p.x) / (2.0 * math.pi) + 0.5
                l[uv_layer].uv = (a * 3.0, (p.z + 0.5))
                l[col_layer] = (1.0, 1.0, 1.0, 1.0)

    mesh = bpy.data.meshes.new("DragonCloudRingMesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("DragonCloudRing", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb([obj], "dragon_cloud_ring.glb")


def build_jade_scale_shard():
    """Crisp Diamond Jade-Gold Dragon Scale for 240 tumbling MultiMesh shards!"""
    clear_scene()
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.verify()
    uv_layer = bm.loops.layers.uv.verify()

    # Sculpted curved hexagonal-diamond dragon scale (12 tris)
    top = bm.verts.new(Vector((0.0, 0.34, 0.03)))
    bot = bm.verts.new(Vector((0.0, -0.30, 0.02)))
    l1 = bm.verts.new(Vector((-0.20, 0.08, -0.02)))
    r1 = bm.verts.new(Vector((0.20, 0.08, -0.02)))
    l2 = bm.verts.new(Vector((-0.14, -0.16, -0.02)))
    r2 = bm.verts.new(Vector((0.14, -0.16, -0.02)))
    c_front = bm.verts.new(Vector((0.0, 0.02, 0.07)))
    c_back = bm.verts.new(Vector((0.0, 0.02, -0.05)))

    rim = [top, r1, r2, bot, l2, l1]
    for i in range(len(rim)):
        v0 = rim[i]
        v1 = rim[(i + 1) % len(rim)]
        bm.faces.new((v0, v1, c_front))
        bm.faces.new((v1, v0, c_back))

    for f in bm.faces:
        f.smooth = False
        for l in f.loops:
            p = l.vert.co
            l[uv_layer].uv = (p.x * 2.5 + 0.5, p.y * 1.5 + 0.5)
            l[col_layer] = (1.0, 1.0, 1.0, 1.0)

    mesh = bpy.data.meshes.new("JadeScaleShardMesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("JadeScaleShard", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb([obj], "jade_scale_shard.glb")


if __name__ == "__main__":
    build_dragon_head()
    build_dragon_body_segment()
    build_dragon_tail()
    build_dragon_claw()
    build_cloud_ring()
    build_jade_scale_shard()
    print("ALL_DRAGON_VFX_BUILT_OK")
