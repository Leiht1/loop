import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler
import numpy as np

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", "..", ".."))
PREVIEW_DIR = os.path.join(REPO_ROOT, "local_previews", "ranger_jian")
GODOT_GLB_PATH = os.path.join(REPO_ROOT, "Loopbound", "assets", "weapons", "ranger_jian.glb")
BLEND_PATH = os.path.join(SCRIPT_DIR, "ranger_jian.blend")
TEX_DIR = os.path.join(SCRIPT_DIR, "textures")

os.makedirs(PREVIEW_DIR, exist_ok=True)
os.makedirs(os.path.dirname(GODOT_GLB_PATH), exist_ok=True)
os.makedirs(TEX_DIR, exist_ok=True)

# ---------------------------------------------------------------------------
# Reset Scene
# ---------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1.0

sword_col = bpy.data.collections.new("RangerJian")
scene.collection.children.link(sword_col)
studio_col = bpy.data.collections.new("Studio")
scene.collection.children.link(studio_col)


def link_obj(obj, col=sword_col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)
    return obj


# ---------------------------------------------------------------------------
# Procedural PBR Textures (Damascus Tempered Steel, Patina Bronze, Vermilion Cord, Cyan Jade)
# ---------------------------------------------------------------------------
def save_rgba_image(name: str, rgba: np.ndarray, colorspace: str = "sRGB") -> bpy.types.Image:
    h, w, _ = rgba.shape
    img = bpy.data.images.new(name=name, width=w, height=h, alpha=True, float_buffer=False)
    img.colorspace_settings.name = colorspace
    img.pixels.foreach_set(rgba.astype(np.float32).ravel())
    filepath = os.path.join(TEX_DIR, f"{name}.png")
    img.filepath_raw = filepath
    img.file_format = 'PNG'
    img.save()
    img.pack()
    return img


def height_to_normal(height: np.ndarray, strength: float = 1.5) -> np.ndarray:
    gx = np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)
    gy = np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)
    nx = -gx * strength
    ny = -gy * strength
    nz = np.ones_like(height)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-8
    out = np.zeros((height.shape[0], height.shape[1], 4), dtype=np.float32)
    out[..., 0] = (nx / norm) * 0.5 + 0.5
    out[..., 1] = (ny / norm) * 0.5 + 0.5
    out[..., 2] = (nz / norm) * 0.5 + 0.5
    out[..., 3] = 1.0
    return out


def fbm2d(u: np.ndarray, v: np.ndarray, seed: int = 0, octaves: int = 4) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros_like(u, dtype=np.float32)
    amp = 0.55
    freq = 4.0
    for _ in range(octaves):
        p1 = rng.uniform(0, math.tau)
        p2 = rng.uniform(0, math.tau)
        ang = rng.uniform(0, math.tau)
        ru = u * math.cos(ang) - v * math.sin(ang)
        rv = u * math.sin(ang) + v * math.cos(ang)
        wave = (
            np.sin(ru * freq * math.tau + p1) * np.cos(rv * freq * math.tau + p2)
            + 0.5 * np.sin((ru + rv) * freq * 1.41 * math.tau + p1 * 1.7)
        ) * 0.35 + 0.5
        acc += wave * amp
        amp *= 0.5
        freq *= 2.0
    acc = (acc - acc.min()) / (acc.max() - acc.min() + 1e-6)
    return acc


def generate_textures():
    res = 512
    lin = np.linspace(0.0, 1.0, res, endpoint=False, dtype=np.float32)
    u, v = np.meshgrid(lin, lin)

    # 1. Folded Eastern Tempered Steel (subtle Damascus ripples + cool blue-silver polish)
    warp = fbm2d(u * 1.5, v * 0.6, seed=19, octaves=4)
    damascus = 0.5 + 0.5 * np.sin((u * 18.0 + warp * 5.2) * math.tau)
    micro = fbm2d(u * 4.0, v * 12.0, seed=41, octaves=3)
    steel_h = np.clip(damascus * 0.45 + micro * 0.55, 0.0, 1.0)

    steel_alb = np.zeros((res, res, 4), dtype=np.float32)
    steel_alb[..., 0] = 0.60 + 0.14 * damascus
    steel_alb[..., 1] = 0.66 + 0.14 * damascus
    steel_alb[..., 2] = 0.72 + 0.15 * damascus
    steel_alb[..., 3] = 1.0
    img_steel_alb = save_rgba_image("ranger_steel_albedo", steel_alb, "sRGB")

    steel_rgh = np.zeros((res, res, 4), dtype=np.float32)
    sr = np.clip(0.16 + (1.0 - damascus) * 0.10 + micro * 0.06, 0.12, 0.34)
    steel_rgh[..., :3] = sr[..., None]
    steel_rgh[..., 3] = 1.0
    img_steel_rgh = save_rgba_image("ranger_steel_roughness", steel_rgh, "Non-Color")
    img_steel_nrm = save_rgba_image("ranger_steel_normal", height_to_normal(steel_h, strength=0.32), "Non-Color")

    # 2. Dark Antiqued Iron-Bronze (subtle hammered metal grain)
    br_n = fbm2d(u * 3.0, v * 3.0, seed=88, octaves=4)
    bronze_alb = np.zeros((res, res, 4), dtype=np.float32)
    bronze_alb[..., 0] = 0.14 + 0.07 * br_n
    bronze_alb[..., 1] = 0.17 + 0.08 * br_n
    bronze_alb[..., 2] = 0.21 + 0.09 * br_n
    bronze_alb[..., 3] = 1.0
    img_bronze_alb = save_rgba_image("ranger_iron_albedo", bronze_alb, "sRGB")
    bronze_rgh = np.zeros((res, res, 4), dtype=np.float32)
    br = np.clip(0.28 + br_n * 0.18, 0.22, 0.48)
    bronze_rgh[..., :3] = br[..., None]
    bronze_rgh[..., 3] = 1.0
    img_bronze_rgh = save_rgba_image("ranger_iron_roughness", bronze_rgh, "Non-Color")
    img_bronze_nrm = save_rgba_image("ranger_iron_normal", height_to_normal(br_n, strength=0.48), "Non-Color")

    # 3. Terracotta / Vermilion Woven Silk Cord (matches Ranger's signature red accent!)
    wu = np.sin(u * 52.0 * math.tau)
    wv = np.sin(v * 52.0 * math.tau)
    twill = 0.5 + 0.5 * np.sin((u * 36.0 + v * 36.0) * math.tau)
    cloth_h = np.clip(0.5 + 0.22 * wu * wv + 0.28 * twill, 0.0, 1.0)
    cord_alb = np.zeros((res, res, 4), dtype=np.float32)
    # Restrained Eastern terracotta / cinnabar-red (not neon)
    cord_alb[..., 0] = 0.36 + 0.16 * cloth_h
    cord_alb[..., 1] = 0.09 + 0.05 * cloth_h
    cord_alb[..., 2] = 0.07 + 0.04 * cloth_h
    cord_alb[..., 3] = 1.0
    img_cord_alb = save_rgba_image("ranger_cord_albedo", cord_alb, "sRGB")
    img_cord_nrm = save_rgba_image("ranger_cord_normal", height_to_normal(cloth_h, strength=2.4), "Non-Color")

    # 4. Deep Azure-Teal Spirit Jade (matches Ranger's deep cyan-blue scarf!)
    jn = fbm2d(u * 2.0, v * 2.0, seed=107, octaves=4)
    jade_alb = np.zeros((res, res, 4), dtype=np.float32)
    jade_alb[..., 0] = 0.06 + 0.14 * jn
    jade_alb[..., 1] = 0.38 + 0.30 * jn
    jade_alb[..., 2] = 0.44 + 0.28 * jn
    jade_alb[..., 3] = 1.0
    img_jade_alb = save_rgba_image("ranger_jade_albedo", jade_alb, "sRGB")

    return {
        "steel_alb": img_steel_alb,
        "steel_rgh": img_steel_rgh,
        "steel_nrm": img_steel_nrm,
        "bronze_alb": img_bronze_alb,
        "bronze_rgh": img_bronze_rgh,
        "bronze_nrm": img_bronze_nrm,
        "cord_alb": img_cord_alb,
        "cord_nrm": img_cord_nrm,
        "jade_alb": img_jade_alb,
    }


def make_materials(tex):
    mats = {}

    # 1. Forged Cool Blue-Silver Jian Steel (blade body)
    m = bpy.data.materials.new("Mat_RangerSteel")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.96
    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = tex["steel_alb"]
    t_rgh = nt.nodes.new("ShaderNodeTexImage")
    t_rgh.image = tex["steel_rgh"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = tex["steel_nrm"]
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.10
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["steel"] = m

    # 2. Bright Mirror Cutting Edge Steel (crisp specular catch along the blade bevels)
    m = bpy.data.materials.new("Mat_RangerEdge")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.86, 0.90, 0.95, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.98
    bsdf.inputs["Roughness"].default_value = 0.14
    mats["edge"] = m

    # 3. Dark Indigo-Iron Guard Body (deep metallic slate-teal echoing Ranger's indigo cloth)
    m = bpy.data.materials.new("Mat_DarkIron")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.88
    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = tex["bronze_alb"]
    t_rgh = nt.nodes.new("ShaderNodeTexImage")
    t_rgh.image = tex["bronze_rgh"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = tex["bronze_nrm"]
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.14
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["iron"] = m

    # 4. Warm Antique Oriental Brass / Gilded Gold Trim
    m = bpy.data.materials.new("Mat_AntiqueGold")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.78, 0.62, 0.32, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.94
    bsdf.inputs["Roughness"].default_value = 0.26
    mats["gold"] = m

    # 5. Deep Azure-Teal Spirit Jade (subtle mystical glow so it breathes gently in Godot)
    m = bpy.data.materials.new("Mat_SpiritJade")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.08
    bsdf.inputs["Roughness"].default_value = 0.12
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = 0.85
        bsdf.inputs["Coat Roughness"].default_value = 0.05
    if "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (0.14, 0.72, 0.78, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 1.65
    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = tex["jade_alb"]
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["jade"] = m

    # 6. Terracotta / Vermilion Silk Cord Wrap
    m = bpy.data.materials.new("Mat_VermilionCord")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.02
    bsdf.inputs["Roughness"].default_value = 0.76
    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = tex["cord_alb"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = tex["cord_nrm"]
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.85
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["cord"] = m

    # 7. Deep Indigo Leather Grip Under-Wrap
    m = bpy.data.materials.new("Mat_IndigoLeather")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.05, 0.09, 0.14, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.62
    bsdf.inputs["Metallic"].default_value = 0.06
    mats["leather"] = m

    return mats


# ---------------------------------------------------------------------------
# Geometry Helpers
# ---------------------------------------------------------------------------
def finish_mesh(bm: bmesh.types.BMesh, name: str, mat: bpy.types.Material,
                sharp_angle_deg: float = 34.0, box_uv_scale: float = 2.4) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            u, v = (co.x, co.y) if (az >= ax and az >= ay) else ((co.x, co.z) if ay >= ax else (co.y, co.z))
            loop[uv_layer].uv = (u * box_uv_scale + 0.5, v * box_uv_scale + 0.5)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    obj = bpy.data.objects.new(name, mesh)
    link_obj(obj)
    obj.data.materials.append(mat)
    mod = obj.modifiers.new("EdgeSplit", 'EDGE_SPLIT')
    mod.split_angle = math.radians(sharp_angle_deg)
    mod.use_edge_angle = True
    return obj


def loft_rings(bm, rings, closed_ring=True, cap_start=False, cap_end=False):
    bm_rings = [[bm.verts.new(p) for p in ring] for ring in rings]
    n_seg = len(rings[0])
    for r in range(len(bm_rings) - 1):
        a, b = bm_rings[r], bm_rings[r + 1]
        count = n_seg if closed_ring else n_seg - 1
        for i in range(count):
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


def eval_cubic_bezier(p0, p1, p2, p3, t):
    u = 1.0 - t
    return (u ** 3) * p0 + 3 * (u ** 2) * t * p1 + 3 * u * (t ** 2) * p2 + (t ** 3) * p3


def add_swept_ribbon(bm, pts, widths, thicknesses, profile_type="diamond", cap_ends=True):
    rings = []
    n = len(pts)
    for i, p in enumerate(pts):
        tan = (pts[1] - pts[0]) if i == 0 else ((pts[-1] - pts[-2]) if i == n - 1 else (pts[i + 1] - pts[i - 1]))
        tan.normalize()
        sy = Vector((0.0, 1.0, 0.0))
        nx = sy.cross(tan)
        if nx.length < 1e-4:
            nx = Vector((1.0, 0.0, 0.0))
        nx.normalize()
        sy = tan.cross(nx).normalized()
        w, th = widths[i], thicknesses[i]
        if profile_type == "diamond":
            offsets = [
                (w, 0.0), (w * 0.45, th * 0.82), (0.0, th), (-w * 0.45, th * 0.82),
                (-w, 0.0), (-w * 0.45, -th * 0.82), (0.0, -th), (w * 0.45, -th * 0.82),
            ]
        else:
            offsets = [
                (w, th * 0.48), (w * 0.65, th), (-w * 0.65, th), (-w, th * 0.48),
                (-w, -th * 0.48), (-w * 0.65, -th), (w * 0.65, -th), (w, -th * 0.48),
            ]
        rings.append([p + nx * ox + sy * oy for (ox, oy) in offsets])
    loft_rings(bm, rings, closed_ring=True, cap_start=cap_ends, cap_end=cap_ends)


# ---------------------------------------------------------------------------
# 1. Eight-Faceted Han/Tang Jian Steel Blade (Exact tip at z = 1.02m!)
# ---------------------------------------------------------------------------
def build_blade(mats):
    bm_body = bmesh.new()
    bm_gold_inlay = bmesh.new()

    z_start = 0.135
    z_shoulder = 0.855
    z_tip = 1.020  # Matches BLADE_TIP = Vector3(0, 1.02, 0) in weapon/combat scripts!
    steps = 32
    rings = []

    for i in range(steps):
        t = i / (steps - 1)
        z = z_start + (z_shoulder - z_start) * t
        # Sleek classical Eastern Jian taper: crisp narrow silhouette with graceful balance
        taper = 1.0 - 0.10 * math.sin(t * math.pi) - 0.22 * (t ** 1.4)
        half_w = 0.0345 * taper
        spine_t = 0.0118 * (1.0 - 0.34 * t)
        bevel_x = half_w * 0.44
        bevel_y = spine_t * 0.88

        # Recessed double fuller (z = 0.175 .. 0.72)
        fuller_mask = 0.0
        if 0.175 <= z <= 0.72:
            ft = (z - 0.175) / (0.72 - 0.175)
            fuller_mask = math.sin(ft * math.pi) ** 0.42
        fuller_w = half_w * 0.23
        fuller_y = spine_t * (1.0 - 0.44 * fuller_mask)

        ring = [
            Vector((half_w, 0.0, z)),
            Vector((bevel_x, bevel_y, z)),
            Vector((fuller_w, spine_t, z)),
            Vector((0.0, fuller_y, z)),
            Vector((-fuller_w, spine_t, z)),
            Vector((-bevel_x, bevel_y, z)),
            Vector((-half_w, 0.0, z)),
            Vector((-bevel_x, -bevel_y, z)),
            Vector((-fuller_w, -spine_t, z)),
            Vector((0.0, -fuller_y, z)),
            Vector((fuller_w, -spine_t, z)),
            Vector((bevel_x, -bevel_y, z)),
        ]
        rings.append(ring)

    # Sharp Jian ogive tip (z_shoulder -> z_tip = 1.02)
    base_hw = 0.0345 * (1.0 - 0.22)
    base_st = 0.0118 * 0.66
    tip_steps = 10
    for i in range(1, tip_steps):
        u = i / tip_steps
        z = z_shoulder + (z_tip - z_shoulder) * u
        curve = math.cos(u * math.pi * 0.5) ** 0.74
        hw = max(0.0010, base_hw * curve)
        st = max(0.0007, base_st * (1.0 - u * 0.90))
        bx, by, fw = hw * 0.44, st * 0.86, hw * 0.18
        rings.append([
            Vector((hw, 0.0, z)), Vector((bx, by, z)), Vector((fw, st, z)), Vector((0.0, st * 1.05, z)),
            Vector((-fw, st, z)), Vector((-bx, by, z)), Vector((-hw, 0.0, z)), Vector((-bx, -by, z)),
            Vector((-fw, -st, z)), Vector((0.0, -st * 1.05, z)), Vector((fw, -st, z)), Vector((bx, -by, z)),
        ])

    bm_rings = loft_rings(bm_body, rings, closed_ring=True, cap_start=True, cap_end=False)
    tip_v = bm_body.verts.new(Vector((0.0, 0.0, z_tip)))
    last_r = bm_rings[-1]
    for i in range(len(last_r)):
        bm_body.faces.new((last_r[i], last_r[(i + 1) % len(last_r)], tip_v))

    # Subtle gilded cloud-knot brass inlay in the base of the fuller (classic Han Jian motif!)
    for sy in (-1.0, 1.0):
        pts = [Vector((0.0, sy * (0.0085 - 0.0018 * (k / 10.0)), 0.185 + 0.34 * (k / 10.0))) for k in range(11)]
        ws = [0.0020 * (1.0 - 0.50 * (k / 10.0)) for k in range(11)]
        ts = [0.0016 * (1.0 - 0.40 * (k / 10.0)) for k in range(11)]
        add_swept_ribbon(bm_gold_inlay, pts, ws, ts, profile_type="diamond", cap_ends=True)
        # 3 small geometric diamond studs near the throat
        for idx in range(3):
            zc = 0.215 + idx * 0.048
            yc = sy * (0.0094 - idx * 0.0003)
            bmesh.ops.create_icosphere(
                bm_gold_inlay, subdivisions=1, radius=0.0036,
                matrix=Matrix.Translation((0.0, yc, zc)) @ Matrix.Scale(1.8, 4, (0, 0, 1)) @ Matrix.Scale(0.55, 4, (0, 1, 0))
            )

    # Assign bright mirror-edge material to the outer cutting bevel faces!
    obj_blade = finish_mesh(bm_body, "Blade_TemperedSteel", mats["steel"], sharp_angle_deg=26.0, box_uv_scale=2.2)
    obj_blade.data.materials.append(mats["edge"])
    for poly in obj_blade.data.polygons:
        cx = sum(obj_blade.data.vertices[v].co.x for v in poly.vertices) / len(poly.vertices)
        cz = sum(obj_blade.data.vertices[v].co.z for v in poly.vertices) / len(poly.vertices)
        t_est = max(0.0, min(1.0, (cz - z_start) / (z_shoulder - z_start)))
        hw_est = 0.0345 * (1.0 - 0.10 * math.sin(t_est * math.pi) - 0.22 * (t_est ** 1.4))
        if abs(cx) > hw_est * 0.46 or cz > z_shoulder + 0.04:
            poly.material_index = 1

    finish_mesh(bm_gold_inlay, "Blade_GoldInlay", mats["gold"], sharp_angle_deg=34.0, box_uv_scale=5.0)


# ---------------------------------------------------------------------------
# 2. Refined Eastern Jian Crossguard (墨铁鎏金祥云吞口 + 青玉心核 - 简洁利落)
# ---------------------------------------------------------------------------
def build_crossguard(mats):
    bm_iron = bmesh.new()
    bm_gold = bmesh.new()
    bm_jade = bmesh.new()

    # A. Sleek Sculpted Jian Throat Collar (吞口 - fits seamlessly around blade root)
    collar_rings = []
    collar_specs = [
        (0.098, 0.028, 0.0175),
        (0.112, 0.046, 0.0225),
        (0.132, 0.048, 0.0230),
        (0.158, 0.039, 0.0175),
        (0.192, 0.036, 0.0135),  # crisp pointed throat collar hugging the blade!
    ]
    for z, rx, ry in collar_specs:
        ring = []
        for s in range(24):
            ang = (s / 24.0) * math.tau
            diamond = 1.0 + 0.11 * abs(math.cos(ang)) ** 2.2
            # Subtle chevron notch pointing upward along the blade spine
            z_off = 0.014 * (abs(math.sin(ang)) ** 2.0) if z > 0.17 else 0.0
            ring.append(Vector((math.cos(ang) * rx * diamond, math.sin(ang) * ry, z + z_off)))
        collar_rings.append(ring)
    loft_rings(bm_iron, collar_rings, closed_ring=True, cap_start=True, cap_end=True)

    # B. Clean Sweeping Winged Jian Guard Arms (刚劲利落的微扬云纹护手, total span ~0.22m)
    for sx in (-1.0, 1.0):
        # Primary dark-iron blade-winged guard arm (sweeps gracefully outward & slightly upward)
        p0 = Vector((0.028 * sx, 0.0, 0.124))
        p1 = Vector((0.078 * sx, 0.0, 0.114))
        p2 = Vector((0.116 * sx, 0.0, 0.134))
        p3 = Vector((0.104 * sx, 0.0, 0.166))
        pts = [eval_cubic_bezier(p0, p1, p2, p3, k / 18.0) for k in range(19)]
        ws = [max(0.0014, 0.0165 * (1.0 - (k / 18.0) ** 1.35) + 0.004 * math.sin((k / 18.0) * math.pi)) for k in range(19)]
        ts = [max(0.0012, 0.0125 * (1.0 - (k / 18.0) ** 1.25)) for k in range(19)]
        add_swept_ribbon(bm_iron, pts, ws, ts, profile_type="diamond", cap_ends=True)

        # Refined antique-gold cloud-scroll rim tracing the outer ridge
        g0 = Vector((0.032 * sx, 0.0, 0.131))
        g1 = Vector((0.078 * sx, 0.0, 0.122))
        g2 = Vector((0.108 * sx, 0.0, 0.138))
        g3 = Vector((0.098 * sx, 0.0, 0.162))
        gpts = [eval_cubic_bezier(g0, g1, g2, g3, k / 16.0) for k in range(17)]
        for sy in (-1.0, 1.0):
            shifted = [p + Vector((0.0, sy * 0.0082, 0.0)) for p in gpts]
            gws = [max(0.0009, 0.0034 * (1.0 - (k / 16.0) ** 1.2)) for k in range(17)]
            gts = [max(0.0009, 0.0030 * (1.0 - (k / 16.0) ** 1.2)) for k in range(17)]
            add_swept_ribbon(bm_gold, shifted, gws, gts, profile_type="diamond", cap_ends=True)

        # Crisp short downward gold guard hook (recalls classic Song/Ming Jian silhouette)
        h0 = Vector((0.044 * sx, 0.0, 0.114))
        h1 = Vector((0.072 * sx, 0.0, 0.100))
        h2 = Vector((0.080 * sx, 0.0, 0.088))
        h3 = Vector((0.062 * sx, 0.0, 0.090))
        hpts = [eval_cubic_bezier(h0, h1, h2, h3, k / 12.0) for k in range(13)]
        add_swept_ribbon(bm_gold, hpts, [max(0.0010, 0.0062 * (1.0 - k / 12.0)) for k in range(13)],
                         [max(0.0010, 0.0052 * (1.0 - k / 12.0)) for k in range(13)], profile_type="diamond", cap_ends=True)

    # C. Gold Throat Collar Trim Ring (upper edge of collar)
    trim_rings = []
    for dz, sc in [(-0.003, 0.98), (0.0, 1.05), (0.003, 0.98)]:
        ring = []
        for s in range(24):
            ang = (s / 24.0) * math.tau
            diamond = 1.0 + 0.11 * abs(math.cos(ang)) ** 2.2
            z_off = 0.014 * (abs(math.sin(ang)) ** 2.0)
            ring.append(Vector((math.cos(ang) * 0.037 * diamond * sc, math.sin(ang) * 0.0145 * sc, 0.190 + z_off + dz)))
        trim_rings.append(ring)
    loft_rings(bm_gold, trim_rings, closed_ring=True, cap_start=True, cap_end=True)

    # D. Front & Back Azure-Teal Spirit Jade Inlay + Octagonal Gold Bezel (温润青玉心核)
    for sy in (-1.0, 1.0):
        bezel_rings = []
        for r_off, y_off in [(0.014, 0.019), (0.018, 0.025), (0.014, 0.0285), (0.010, 0.025)]:
            ring = []
            for s in range(8):
                ang = (s / 8.0) * math.tau + math.pi / 8.0
                ring.append(Vector((math.cos(ang) * r_off, sy * y_off, 0.134 + math.sin(ang) * r_off * 1.38)))
            bezel_rings.append(ring)
        loft_rings(bm_gold, bezel_rings, closed_ring=True, cap_start=False, cap_end=False)

        # Smooth cabochon-faceted spirit jade stone
        j_ring = [
            bm_jade.verts.new(Vector((math.cos(s / 8.0 * math.tau + math.pi / 8.0) * 0.011,
                                      sy * 0.025, 0.134 + math.sin(s / 8.0 * math.tau + math.pi / 8.0) * 0.016)))
            for s in range(8)
        ]
        v_top = bm_jade.verts.new(Vector((0.0, sy * 0.032, 0.134)))
        v_bot = bm_jade.verts.new(Vector((0.0, sy * 0.018, 0.134)))
        for s in range(8):
            ns = (s + 1) % 8
            if sy > 0:
                bm_jade.faces.new((j_ring[s], j_ring[ns], v_top))
                bm_jade.faces.new((j_ring[ns], j_ring[s], v_bot))
            else:
                bm_jade.faces.new((j_ring[ns], j_ring[s], v_top))
                bm_jade.faces.new((j_ring[s], j_ring[ns], v_bot))

    finish_mesh(bm_iron, "Guard_DarkIron", mats["iron"], sharp_angle_deg=34.0, box_uv_scale=3.8)
    finish_mesh(bm_gold, "Guard_AntiqueGold", mats["gold"], sharp_angle_deg=36.0, box_uv_scale=4.5)
    finish_mesh(bm_jade, "Guard_SpiritJade", mats["jade"], sharp_angle_deg=24.0, box_uv_scale=4.0)


# ---------------------------------------------------------------------------
# 3. Ergonomic Oval Grip + True 3D Vermilion Cord Wrap + Gold/Iron Ferrules
# ---------------------------------------------------------------------------
def build_grip(mats):
    bm_core = bmesh.new()
    bm_cord = bmesh.new()
    bm_iron = bmesh.new()
    bm_gold = bmesh.new()

    z_bot = -0.105
    z_top = 0.100  # Grip center sits right at z = 0.00!

    # A. Subtle ergonomic waisted oval leather core
    core_rings = []
    for i in range(16):
        t = i / 15.0
        z = z_bot + (z_top - z_bot) * t
        waist = 1.0 - 0.09 * math.sin(t * math.pi)
        rx = 0.0178 * waist
        ry = 0.0132 * waist
        core_rings.append([Vector((math.cos(s / 16.0 * math.tau) * rx, math.sin(s / 16.0 * math.tau) * ry, z)) for s in range(16)])
    loft_rings(bm_core, core_rings, closed_ring=True, cap_start=True, cap_end=True)

    # B. True 3D Criss-Cross Terracotta/Vermilion Cord Wrap (赭红交错缠绳)
    wrap_z0 = -0.084
    wrap_z1 = 0.076
    turns = 5.0
    total_samples = int(turns * 24)
    for direction_sign in (-1.0, 1.0):
        rings = []
        for i in range(total_samples + 1):
            t = i / total_samples
            z = wrap_z0 + (wrap_z1 - wrap_z0) * t
            angle = direction_sign * t * turns * math.tau
            waist = 1.0 - 0.09 * math.sin(((z - z_bot) / (z_top - z_bot)) * math.pi)
            lift = 0.0013 * (0.5 + 0.5 * math.sin(angle * 2.0 + (0.0 if direction_sign > 0 else math.pi)))
            rx = 0.0188 * waist + lift
            ry = 0.0142 * waist + lift
            center = Vector((math.cos(angle) * rx, math.sin(angle) * ry, z))
            out_n = Vector((math.cos(angle) / rx, math.sin(angle) / ry, 0.0)).normalized()
            dz = (wrap_z1 - wrap_z0) / total_samples
            da = direction_sign * (turns * math.tau) / total_samples
            tan_v = Vector((-math.sin(angle) * rx * da, math.cos(angle) * ry * da, dz)).normalized()
            binorm = out_n.cross(tan_v).normalized()
            bw, bt = 0.0060, 0.0021
            rings.append([
                center + binorm * bw - out_n * (bt * 0.2),
                center + binorm * (bw * 0.72) + out_n * bt,
                center - binorm * (bw * 0.72) + out_n * bt,
                center - binorm * bw - out_n * (bt * 0.2),
                center - binorm * (bw * 0.85) - out_n * (bt * 0.65),
                center + binorm * (bw * 0.85) - out_n * (bt * 0.65),
            ])
        loft_rings(bm_cord, rings, closed_ring=True, cap_start=True, cap_end=True)

    # C. Stepped Dark-Iron Ferrules & Fine Antique-Gold Accent Rings
    for block in [
        [(0.072, 0.021, 0.016), (0.076, 0.0235, 0.0185), (0.094, 0.025, 0.0195), (0.102, 0.0235, 0.018)],
        [(-0.110, 0.023, 0.018), (-0.103, 0.0245, 0.019), (-0.086, 0.0225, 0.0175), (-0.081, 0.0205, 0.016)],
    ]:
        rgs = [[Vector((math.cos(s / 16.0 * math.tau) * rx, math.sin(s / 16.0 * math.tau) * ry, z)) for s in range(16)] for z, rx, ry in block]
        loft_rings(bm_iron, rgs, closed_ring=True, cap_start=True, cap_end=True)

    for gz in (0.073, -0.082, -0.108):
        rgs = [
            [Vector((math.cos(s / 16.0 * math.tau) * 0.0242 * sc, math.sin(s / 16.0 * math.tau) * 0.0188 * sc, gz + dz)) for s in range(16)]
            for dz, sc in [(-0.0028, 0.96), (0.0, 1.04), (0.0028, 0.96)]
        ]
        loft_rings(bm_gold, rgs, closed_ring=True, cap_start=True, cap_end=True)

    finish_mesh(bm_core, "Grip_IndigoLeather", mats["leather"], sharp_angle_deg=45.0, box_uv_scale=4.0)
    finish_mesh(bm_cord, "Grip_VermilionCord", mats["cord"], sharp_angle_deg=42.0, box_uv_scale=8.0)
    finish_mesh(bm_iron, "Grip_IronFerrules", mats["iron"], sharp_angle_deg=34.0, box_uv_scale=4.0)
    finish_mesh(bm_gold, "Grip_GoldRings", mats["gold"], sharp_angle_deg=36.0, box_uv_scale=5.0)


# ---------------------------------------------------------------------------
# 4. Crisp Octagonal Eastern Jian Pommel + Spirit Jade End-Cap + Small Brass Ring
# ---------------------------------------------------------------------------
def build_pommel(mats):
    bm_iron = bmesh.new()
    bm_gold = bmesh.new()
    bm_jade = bmesh.new()

    # Flared octagonal Jian pommel cap (clean, weighty, combat-ready)
    p_rings = []
    for z, rx, ry in [
        (-0.108, 0.021, 0.017),
        (-0.118, 0.028, 0.022),
        (-0.134, 0.031, 0.024),
        (-0.148, 0.024, 0.019),
        (-0.156, 0.015, 0.012),
    ]:
        p_rings.append([Vector((math.cos(s / 8.0 * math.tau) * rx, math.sin(s / 8.0 * math.tau) * ry, z)) for s in range(8)])
    loft_rings(bm_iron, p_rings, closed_ring=True, cap_start=True, cap_end=True)

    # Gold crown band around pommel widest ridge
    g_rings = [
        [Vector((math.cos(s / 8.0 * math.tau) * 0.0322 * sc, math.sin(s / 8.0 * math.tau) * 0.0252 * sc, -0.133 + dz)) for s in range(8)]
        for dz, sc in [(-0.004, 0.96), (0.0, 1.03), (0.004, 0.96)]
    ]
    loft_rings(bm_gold, g_rings, closed_ring=True, cap_start=True, cap_end=True)

    # Recessed spirit-jade cabochon orb nestled at the pommel end
    bmesh.ops.create_icosphere(
        bm_jade, subdivisions=2, radius=0.0145,
        matrix=Matrix.Translation((0.0, 0.0, -0.158)) @ Matrix.Scale(1.12, 4, (0, 0, 1))
    )

    # Compact brass pommel ring (no dangling tassel clutter during combat)
    ring_pts = [Vector((math.cos(s / 16.0 * math.tau) * 0.012, 0.0, -0.178 + math.sin(s / 16.0 * math.tau) * 0.012)) for s in range(17)]
    add_swept_ribbon(bm_gold, ring_pts, [0.0024] * 17, [0.0024] * 17, profile_type="bevel", cap_ends=False)

    finish_mesh(bm_iron, "Pommel_OctagonIron", mats["iron"], sharp_angle_deg=30.0, box_uv_scale=4.0)
    finish_mesh(bm_gold, "Pommel_GoldTrim", mats["gold"], sharp_angle_deg=34.0, box_uv_scale=5.0)
    finish_mesh(bm_jade, "Pommel_JadeOrb", mats["jade"], sharp_angle_deg=45.0, box_uv_scale=4.0)


# ---------------------------------------------------------------------------
# Build, Save .blend, Export GLB to Godot, and Render Studio Shots
# ---------------------------------------------------------------------------
textures = generate_textures()
materials = make_materials(textures)

build_blade(materials)
build_crossguard(materials)
build_grip(materials)
build_pommel(materials)

root_empty = bpy.data.objects.new("RangerJian_Root", None)
link_obj(root_empty)
for obj in list(sword_col.objects):
    if obj != root_empty:
        obj.parent = root_empty

depsgraph = bpy.context.evaluated_depsgraph_get()
total_tris = 0
for obj in sword_col.objects:
    if obj.type == 'MESH':
        ev = obj.evaluated_get(depsgraph)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        total_tris += len(me.loop_triangles)
        ev.to_mesh_clear()
print(f"RANGER_JIAN_TOTAL_TRIS={total_tris}")

bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)

bpy.ops.object.select_all(action='DESELECT')
for obj in sword_col.objects:
    obj.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=GODOT_GLB_PATH,
    export_format='GLB',
    use_selection=True,
    export_apply=True,
    export_texcoords=True,
    export_normals=True,
    export_materials='EXPORT',
    export_yup=True,
)
print(f"EXPORTED_RANGER_GLB={GODOT_GLB_PATH}")


# ---------------------------------------------------------------------------
# Studio Lighting & Cycles Renders
# ---------------------------------------------------------------------------
def setup_studio():
    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.032, 0.038, 0.048, 1.0)
    bg.inputs["Strength"].default_value = 0.85

    def add_area_light(name, loc, target, energy, color, sx, sy):
        ldata = bpy.data.lights.new(name, type='AREA')
        ldata.energy = energy
        ldata.color = color
        ldata.shape = 'RECTANGLE'
        ldata.size = sx
        ldata.size_y = sy
        lobj = bpy.data.objects.new(name, ldata)
        link_obj(lobj, studio_col)
        lobj.location = loc
        direction = (Vector(target) - Vector(loc)).normalized()
        lobj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
        return lobj

    add_area_light("KeyLight", (1.6, -1.7, 1.25), (0.0, 0.0, 0.42), 130.0, (1.0, 0.96, 0.90), 1.4, 2.2)
    add_area_light("CoolRim", (-1.5, 0.7, 0.85), (0.0, 0.0, 0.42), 145.0, (0.55, 0.85, 1.0), 0.9, 2.2)
    add_area_light("WarmFill", (1.2, 0.8, -0.1), (0.0, 0.0, 0.15), 65.0, (1.0, 0.82, 0.58), 1.1, 1.4)

    cam_data = bpy.data.cameras.new("StudioCam")
    cam_data.lens = 64.0
    cam_obj = bpy.data.objects.new("StudioCam", cam_data)
    link_obj(cam_obj, studio_col)
    scene.camera = cam_obj

    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'
    return cam_obj


def render_shot(cam, loc, target, filename, lens=64.0):
    cam.data.lens = lens
    cam.location = Vector(loc)
    direction = (Vector(target) - Vector(loc)).normalized()
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    scene.render.filepath = os.path.join(PREVIEW_DIR, filename)
    bpy.ops.render.render(write_still=True)
    print(f"RENDERED={filename}")


cam = setup_studio()

# Shot 1: Hero full-sword diagonal beauty shot
root_empty.rotation_euler = Euler((0.0, math.radians(-62.0), math.radians(14.0)))
root_empty.location = Vector((0.36, 0.0, 0.22))
render_shot(cam, (0.0, -2.25, 0.40), (0.0, 0.0, 0.40), "01_ranger_hero_full.png", lens=62.0)

# Shot 2: Guard, Spirit Jade, Gold Scroll & Vermilion Cord Wrap Close-Up
root_empty.rotation_euler = Euler((math.radians(6.0), math.radians(-14.0), math.radians(24.0)))
root_empty.location = Vector((0.0, 0.0, 0.0))
render_shot(cam, (0.12, -0.68, 0.08), (0.0, 0.0, 0.06), "02_ranger_closeup_guard_hilt.png", lens=74.0)

# Shot 3: Tempered Damascus Steel Blade, Fuller & Gold Inlay Close-Up
root_empty.rotation_euler = Euler((0.0, math.radians(-64.0), math.radians(18.0)))
root_empty.location = Vector((0.60, 0.0, 0.04))
render_shot(cam, (0.0, -1.12, 0.40), (0.0, 0.0, 0.40), "03_ranger_closeup_blade.png", lens=68.0)

root_empty.rotation_euler = Euler((0.0, 0.0, 0.0))
root_empty.location = Vector((0.0, 0.0, 0.0))
bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
print("RANGER_JIAN_DONE")
