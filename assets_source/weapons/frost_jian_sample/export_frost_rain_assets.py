import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", "..", ".."))
BLEND_PATH = os.path.join(SCRIPT_DIR, "frost_jian_sample.blend")
WEAPONS_DIR = os.path.join(REPO_ROOT, "Loopbound", "assets", "weapons")
GIANT_GLB = os.path.join(WEAPONS_DIR, "frost_jian_giant.glb")
RAIN_LOD_GLB = os.path.join(WEAPONS_DIR, "frost_jian_rain_lod.glb")

os.makedirs(WEAPONS_DIR, exist_ok=True)

# ---------------------------------------------------------------------------
# 1. Load hero Frost Jian .blend and export tip-down normalized Giant GLB
#    Coordinate frame matches frost_sword_rain_effects.gd:
#      tip at (0, 0, 0), pommel tip at +Z = 1.05 (+Y in Godot glTF)
# ---------------------------------------------------------------------------
bpy.ops.wm.open_mainfile(filepath=BLEND_PATH)
scene = bpy.context.scene
sword_col = bpy.data.collections["FrostJian"]

# Bake transform into every mesh of the Giant Frost Jian:
# Old bounds: z_tip = +1.12, z_pendant = -0.296 (height = 1.416)
SCALE_NORM = 1.05 / 1.416
FLIP_MAT = (
    Matrix.Scale(SCALE_NORM, 4)
    @ Matrix.Translation((0.0, 0.0, 1.12))
    @ Matrix.Rotation(math.pi, 4, 'X')
)

# Duplicate FrostJian meshes into a clean export collection for the Giant Sword
giant_col = bpy.data.collections.new("ExportGiant")
scene.collection.children.link(giant_col)
giant_objs = []
for obj in sword_col.objects:
    if obj.type != 'MESH':
        continue
    dup = obj.copy()
    dup.data = obj.data.copy()
    dup.parent = None
    dup.matrix_world = FLIP_MAT @ obj.matrix_world
    giant_col.objects.link(dup)
    giant_objs.append(dup)

bpy.ops.object.select_all(action='DESELECT')
for o in giant_objs:
    o.select_set(True)
bpy.context.view_layer.objects.active = giant_objs[0]
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

bpy.ops.export_scene.gltf(
    filepath=GIANT_GLB,
    export_format='GLB',
    use_selection=True,
    export_apply=True,
    export_texcoords=True,
    export_normals=True,
    export_materials='EXPORT',
    export_yup=True,
)
print(f"EXPORTED_GIANT={GIANT_GLB}")


# ---------------------------------------------------------------------------
# 2. Build hand-crafted, super-clean ~1,200-tri Single-Mesh Rain LOD Sword
#    Matching the exact Frost Celestial Jian silhouette & materials!
# ---------------------------------------------------------------------------
mat_ice = bpy.data.materials["Mat_FrostCrystal"]
mat_silver = bpy.data.materials["Mat_FrostSilver"]
mat_glow = bpy.data.materials["Mat_FrostCoreGlow"]


def loft_rings(bm, rings, cap_start=False, cap_end=False):
    bm_rings = [[bm.verts.new(p) for p in ring] for ring in rings]
    n_seg = len(rings[0])
    for r in range(len(bm_rings) - 1):
        a, b = bm_rings[r], bm_rings[r + 1]
        for i in range(n_seg):
            j = (i + 1) % n_seg
            try:
                bm.faces.new((a[i], a[j], b[j], b[i]))
            except ValueError:
                pass
    if cap_start:
        try:
            bm.faces.new(list(reversed(bm_rings[0])))
        except ValueError:
            pass
    if cap_end:
        try:
            bm.faces.new(bm_rings[-1])
        except ValueError:
            pass
    return bm_rings


def add_shard(bm, origin, direction, length, rx, ry, sides=4):
    d = direction.normalized()
    up_ref = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
    ax = up_ref.cross(d).normalized()
    ay = d.cross(ax).normalized()
    rings = []
    for frac, sc in [(0.0, 0.72), (0.35, 1.0)]:
        c = origin + d * (length * frac)
        rings.append([
            c + ax * (math.cos(s / sides * math.tau) * rx * sc) + ay * (math.sin(s / sides * math.tau) * ry * sc)
            for s in range(sides)
        ])
    bm_r = loft_rings(bm, rings, cap_start=True, cap_end=False)
    apex = bm.verts.new(origin + d * length)
    for i in range(sides):
        bm.faces.new((bm_r[-1][i], bm_r[-1][(i + 1) % sides], apex))


def eval_bezier(p0, p1, p2, p3, t):
    u = 1.0 - t
    return (u ** 3) * p0 + 3 * (u ** 2) * t * p1 + 3 * u * (t ** 2) * p2 + (t ** 3) * p3


def add_wing(bm, pts, ws, ts):
    rings = []
    n = len(pts)
    for i, p in enumerate(pts):
        tan = (pts[1] - pts[0]) if i == 0 else ((pts[-1] - pts[-2]) if i == n - 1 else (pts[i + 1] - pts[i - 1]))
        tan.normalize()
        sy = Vector((0, 1, 0))
        nx = sy.cross(tan)
        if nx.length < 1e-4:
            nx = Vector((1, 0, 0))
        nx.normalize()
        sy = tan.cross(nx).normalized()
        w, th = ws[i], ts[i]
        rings.append([p + nx * w, p + sy * th, p - nx * w, p - sy * th])
    loft_rings(bm, rings, cap_start=True, cap_end=True)


def make_lod_part(bm, name, mat):
    bmesh.ops.transform(bm, matrix=FLIP_MAT, verts=bm.verts)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            u, v = (co.x, co.y) if (az >= ax and az >= ay) else ((co.x, co.z) if ay >= ax else (co.y, co.z))
            loop[uv_layer].uv = (u * 2.4 + 0.5, v * 2.4 + 0.5)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", [False] * len(me.polygons))
    obj = bpy.data.objects.new(name, me)
    obj.data.materials.append(mat)
    return obj


# Build LOD Ice Crystal part (6-ring faceted blade + 6 crystal spurs + crystal pendant)
bm_ice = bmesh.new()
blade_rings = []
for i, (z, hw, st) in enumerate([
    (0.14, 0.044, 0.0155),
    (0.38, 0.040, 0.0140),
    (0.66, 0.039, 0.0120),
    (0.90, 0.036, 0.0102),
    (1.02, 0.021, 0.0062),
]):
    bx, by = hw * 0.42, st * 0.85
    blade_rings.append([
        Vector((hw, 0, z)), Vector((bx, by, z)), Vector((0, st * 0.72, z)), Vector((-bx, by, z)),
        Vector((-hw, 0, z)), Vector((-bx, -by, z)), Vector((0, -st * 0.72, z)), Vector((bx, -by, z)),
    ])
bm_br = loft_rings(bm_ice, blade_rings, cap_start=True, cap_end=False)
tip_v = bm_ice.verts.new(Vector((0, 0, 1.12)))
for i in range(8):
    bm_ice.faces.new((bm_br[-1][i], bm_br[-1][(i + 1) % 8], tip_v))

for sx in (-1.0, 1.0):
    add_shard(bm_ice, Vector((0.042 * sx, 0, 0.16)), Vector((0.24 * sx, 0, 0.97)), 0.155, 0.015, 0.012, 4)
    add_shard(bm_ice, Vector((0.056 * sx, 0, 0.148)), Vector((0.46 * sx, 0, 0.89)), 0.112, 0.012, 0.009, 4)
    add_shard(bm_ice, Vector((0.095 * sx, 0, 0.142)), Vector((0.86 * sx, 0, 0.50)), 0.088, 0.011, 0.008, 4)
add_shard(bm_ice, Vector((0, 0, -0.22)), Vector((0, 0, -1.0)), 0.072, 0.011, 0.0085, 4)

# Build LOD Silver Guard + Grip + Pommel Claws
bm_sil = bmesh.new()
collar_rings = []
for z, rx, ry in [(0.096, 0.032, 0.020), (0.142, 0.058, 0.027), (0.200, 0.042, 0.015)]:
    collar_rings.append([Vector((math.cos(s / 8.0 * math.tau) * rx, math.sin(s / 8.0 * math.tau) * ry, z)) for s in range(8)])
loft_rings(bm_sil, collar_rings, cap_start=True, cap_end=True)

for sx in (-1.0, 1.0):
    pts = [eval_bezier(Vector((0.032 * sx, 0, 0.136)), Vector((0.112 * sx, 0, 0.118)),
                       Vector((0.168 * sx, 0, 0.178)), Vector((0.142 * sx, 0, 0.228)), k / 7.0) for k in range(8)]
    ws = [max(0.0014, 0.021 * (1.0 - (k / 7.0) ** 1.3)) for k in range(8)]
    ts = [max(0.0012, 0.014 * (1.0 - (k / 7.0) ** 1.2)) for k in range(8)]
    add_wing(bm_sil, pts, ws, ts)
    qpts = [eval_bezier(Vector((0.038 * sx, 0, 0.120)), Vector((0.096 * sx, 0, 0.096)),
                        Vector((0.124 * sx, 0, 0.068)), Vector((0.084 * sx, 0, 0.072)), k / 5.0) for k in range(6)]
    add_wing(bm_sil, qpts, [max(0.0012, 0.0105 * (1.0 - k / 5.0)) for k in range(6)],
             [max(0.0012, 0.0085 * (1.0 - k / 5.0)) for k in range(6)])

grip_rings = []
for z, rx, ry in [(-0.140, 0.030, 0.024), (-0.120, 0.024, 0.019), (0.0, 0.020, 0.015), (0.096, 0.025, 0.019)]:
    grip_rings.append([Vector((math.cos(s / 8.0 * math.tau) * rx, math.sin(s / 8.0 * math.tau) * ry, z)) for s in range(8)])
loft_rings(bm_sil, grip_rings, cap_start=True, cap_end=True)

# Build LOD Glowing Core (central fuller spine + guard gem + pommel orb)
bm_glw = bmesh.new()
for sy in (-1.0, 1.0):
    pts = [Vector((0.0, sy * (0.0125 - 0.003 * (k / 5.0)), 0.18 + 0.66 * (k / 5.0))) for k in range(6)]
    add_wing(bm_glw, pts, [0.0055 * (1.0 - 0.55 * (k / 5.0)) for k in range(6)], [0.003] * 6)
bmesh.ops.create_icosphere(bm_glw, subdivisions=1, radius=0.022, matrix=Matrix.Translation((0.0, 0.0, 0.142)) @ Matrix.Scale(1.3, 4, (0, 0, 1)) @ Matrix.Scale(1.6, 4, (0, 1, 0)))
bmesh.ops.create_icosphere(bm_glw, subdivisions=1, radius=0.026, matrix=Matrix.Translation((0.0, 0.0, -0.174)) @ Matrix.Scale(1.18, 4, (0, 0, 1)))

lod_col = bpy.data.collections.new("ExportRainLOD")
scene.collection.children.link(lod_col)
o_ice = make_lod_part(bm_ice, "LOD_Ice", mat_ice)
o_sil = make_lod_part(bm_sil, "LOD_Silver", mat_silver)
o_glw = make_lod_part(bm_glw, "LOD_Glow", mat_glow)
for o in (o_ice, o_sil, o_glw):
    lod_col.objects.link(o)

# Join all 3 parts into ONE single multi-material mesh object for minimal draw calls!
bpy.ops.object.select_all(action='DESELECT')
for o in (o_ice, o_sil, o_glw):
    o.select_set(True)
bpy.context.view_layer.objects.active = o_ice
bpy.ops.object.join()
o_ice.name = "FrostJian_RainLOD"
o_ice.data.name = "FrostJian_RainLOD_Mesh"
o_ice.data.calc_loop_triangles()
print(f"RAIN_LOD_TRIS={len(o_ice.data.loop_triangles)}")

bpy.ops.export_scene.gltf(
    filepath=RAIN_LOD_GLB,
    export_format='GLB',
    use_selection=True,
    export_apply=True,
    export_texcoords=True,
    export_normals=True,
    export_materials='EXPORT',
    export_yup=True,
)
print(f"EXPORTED_RAIN_LOD={RAIN_LOD_GLB}")
