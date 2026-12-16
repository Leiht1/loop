# -*- coding: utf-8 -*-
"""
Handcrafted Eastern Fantasy Zanbato (玄铁灵玉斩马刀) for Loopbound.
Follows the exact procedural bmesh + NumPy PBR + EdgeSplit + Cycles studio pipeline of ranger_jian.

Coordinate Convention (Blender -> Godot glTF export_yup=True):
  - Origin (0, 0, 0) : Right-hand grip center
  - +Z (Godot +Y)    : Blade length direction (tip at z = 1.280m — tuned to prevent floor clipping during idle/walk!)
  - -Y (Godot +Z)    : Cutting edge direction (刃口朝 Godot +Z)
  - +Y (Godot -Z)    : Blade spine direction (刀背朝 Godot -Z)
  - +/-X (Godot +/-X): Blade thickness direction
"""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix
import numpy as np

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", "..", ".."))
PREVIEW_DIR = os.path.join(REPO_ROOT, "local_previews", "zanbato")
GODOT_GLB_PATH = os.path.join(REPO_ROOT, "Loopbound", "assets", "weapons", "zanbato.glb")
BLEND_PATH = os.path.join(SCRIPT_DIR, "zanbato.blend")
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

weapon_col = bpy.data.collections.new("FantasyZanbato")
scene.collection.children.link(weapon_col)
studio_col = bpy.data.collections.new("Studio")
scene.collection.children.link(studio_col)


def link_obj(obj, col=weapon_col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)
    return obj


# ---------------------------------------------------------------------------
# Procedural PBR Textures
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

    # 1. Heavy Forged Obsidian-Damascus Blade Steel (bolder, deeper contrast than Sword & Tang)
    warp = fbm2d(u * 1.8, v * 0.8, seed=17, octaves=4)
    damascus = 0.5 + 0.5 * np.sin((u * 14.0 + warp * 5.8) * math.tau)
    forge_pits = fbm2d(u * 5.0, v * 5.0, seed=67, octaves=4)
    steel_h = np.clip(damascus * 0.50 + forge_pits * 0.50, 0.0, 1.0)

    steel_alb = np.zeros((res, res, 4), dtype=np.float32)
    steel_alb[..., 0] = 0.30 + 0.19 * damascus + 0.05 * forge_pits
    steel_alb[..., 1] = 0.34 + 0.20 * damascus + 0.05 * forge_pits
    steel_alb[..., 2] = 0.40 + 0.22 * damascus + 0.06 * forge_pits
    steel_alb[..., 3] = 1.0
    img_steel_alb = save_rgba_image("zanbato_steel_albedo", steel_alb, "sRGB")

    steel_rgh = np.zeros((res, res, 4), dtype=np.float32)
    sr = np.clip(0.22 + (1.0 - damascus) * 0.14 + forge_pits * 0.08, 0.16, 0.44)
    steel_rgh[..., :3] = sr[..., None]
    steel_rgh[..., 3] = 1.0
    img_steel_rgh = save_rgba_image("zanbato_steel_roughness", steel_rgh, "Non-Color")
    img_steel_nrm = save_rgba_image("zanbato_steel_normal", height_to_normal(steel_h, strength=0.45), "Non-Color")

    # 2. Heavy Hammered玄铁 (deep charcoal-obsidian iron for spine armor, guard, pommel)
    ir_n = fbm2d(u * 3.8, v * 3.8, seed=103, octaves=4)
    hammer = fbm2d(u * 10.0, v * 10.0, seed=149, octaves=3)
    iron_h = np.clip(ir_n * 0.60 + hammer * 0.40, 0.0, 1.0)
    iron_alb = np.zeros((res, res, 4), dtype=np.float32)
    iron_alb[..., 0] = 0.09 + 0.06 * iron_h
    iron_alb[..., 1] = 0.105 + 0.065 * iron_h
    iron_alb[..., 2] = 0.135 + 0.08 * iron_h
    iron_alb[..., 3] = 1.0
    img_iron_alb = save_rgba_image("zanbato_iron_albedo", iron_alb, "sRGB")

    iron_rgh = np.zeros((res, res, 4), dtype=np.float32)
    ir_r = np.clip(0.32 + iron_h * 0.20, 0.26, 0.54)
    iron_rgh[..., :3] = ir_r[..., None]
    iron_rgh[..., 3] = 1.0
    img_iron_rgh = save_rgba_image("zanbato_iron_roughness", iron_rgh, "Non-Color")
    img_iron_nrm = save_rgba_image("zanbato_iron_normal", height_to_normal(iron_h, strength=0.68), "Non-Color")

    # 3. Heavy Oxblood-Crimson Crossed Leather-Cord Strap (darker & heavier than Straight Sword)
    wu = np.sin(u * 38.0 * math.tau)
    wv = np.sin(v * 38.0 * math.tau)
    grain = fbm2d(u * 12.0, v * 12.0, seed=211, octaves=3)
    strap_h = np.clip(0.5 + 0.16 * wu * wv + 0.32 * grain, 0.0, 1.0)
    strap_alb = np.zeros((res, res, 4), dtype=np.float32)
    strap_alb[..., 0] = 0.24 + 0.12 * strap_h
    strap_alb[..., 1] = 0.055 + 0.035 * strap_h
    strap_alb[..., 2] = 0.050 + 0.030 * strap_h
    strap_alb[..., 3] = 1.0
    img_strap_alb = save_rgba_image("zanbato_strap_albedo", strap_alb, "sRGB")
    img_strap_nrm = save_rgba_image("zanbato_strap_normal", height_to_normal(strap_h, strength=2.2), "Non-Color")

    # 4. Luminous Spirit Jade / Arcane Core Crystal (rich teal-cyan echoing Eastern fantasy world)
    jn = fbm2d(u * 2.5, v * 2.5, seed=251, octaves=4)
    vein = 0.5 + 0.5 * np.sin((u * 6.0 + v * 4.0 + jn * 3.0) * math.tau)
    jade_alb = np.zeros((res, res, 4), dtype=np.float32)
    jade_alb[..., 0] = 0.05 + 0.14 * jn + 0.06 * vein
    jade_alb[..., 1] = 0.44 + 0.30 * jn + 0.12 * vein
    jade_alb[..., 2] = 0.48 + 0.28 * jn + 0.12 * vein
    jade_alb[..., 3] = 1.0
    img_jade_alb = save_rgba_image("zanbato_jade_albedo", jade_alb, "sRGB")

    return {
        "steel_alb": img_steel_alb,
        "steel_rgh": img_steel_rgh,
        "steel_nrm": img_steel_nrm,
        "iron_alb": img_iron_alb,
        "iron_rgh": img_iron_rgh,
        "iron_nrm": img_iron_nrm,
        "strap_alb": img_strap_alb,
        "strap_nrm": img_strap_nrm,
        "jade_alb": img_jade_alb,
    }


def make_materials(tex):
    mats = {}

    # 1. Heavy Forged Obsidian-Damascus Steel (blade flats & fuller)
    m = bpy.data.materials.new("Mat_ZanbatoSteel")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.94
    t_alb = nt.nodes.new("ShaderNodeTexImage"); t_alb.image = tex["steel_alb"]
    t_rgh = nt.nodes.new("ShaderNodeTexImage"); t_rgh.image = tex["steel_rgh"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage"); t_nrm.image = tex["steel_nrm"]
    nmap = nt.nodes.new("ShaderNodeNormalMap"); nmap.inputs["Strength"].default_value = 0.14
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["steel"] = m

    # 2. Blazing Cold-Steel Mirror Cutting Edge (high contrast against dark玄铁 spine)
    m = bpy.data.materials.new("Mat_ZanbatoEdge")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.86, 0.90, 0.96, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.98
    bsdf.inputs["Roughness"].default_value = 0.13
    mats["edge"] = m

    # 3. Heavy Hammered Obsidian Iron (guard, spine armor, collar, braces, pommel)
    m = bpy.data.materials.new("Mat_ZanbatoIron")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.86
    t_alb = nt.nodes.new("ShaderNodeTexImage"); t_alb.image = tex["iron_alb"]
    t_rgh = nt.nodes.new("ShaderNodeTexImage"); t_rgh.image = tex["iron_rgh"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage"); t_nrm.image = tex["iron_nrm"]
    nmap = nt.nodes.new("ShaderNodeNormalMap"); nmap.inputs["Strength"].default_value = 0.18
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["iron"] = m

    # 4. Weathered Antique Bronze-Gold (heavier, warmer than Sword/Tang gold)
    m = bpy.data.materials.new("Mat_ZanbatoBronzeGold")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.72, 0.53, 0.25, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.93
    bsdf.inputs["Roughness"].default_value = 0.29
    mats["gold"] = m

    # 5. Eastern Fantasy Spirit Jade Core & Rune Channels (luminous teal-cyan glow)
    m = bpy.data.materials.new("Mat_ZanbatoSpiritJade")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.08
    bsdf.inputs["Roughness"].default_value = 0.10
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = 0.90
        bsdf.inputs["Coat Roughness"].default_value = 0.05
    if "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (0.12, 0.78, 0.84, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 2.05
    t_alb = nt.nodes.new("ShaderNodeTexImage"); t_alb.image = tex["jade_alb"]
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["jade"] = m

    # 6. Heavy Oxblood-Crimson Crossed Leather Strap
    m = bpy.data.materials.new("Mat_ZanbatoStrap")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.04
    bsdf.inputs["Roughness"].default_value = 0.68
    t_alb = nt.nodes.new("ShaderNodeTexImage"); t_alb.image = tex["strap_alb"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage"); t_nrm.image = tex["strap_nrm"]
    nmap = nt.nodes.new("ShaderNodeNormalMap"); nmap.inputs["Strength"].default_value = 0.80
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["strap"] = m

    # 7. Deep Obsidian Charcoal Leather Core
    m = bpy.data.materials.new("Mat_ZanbatoCoreLeather")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.024, 0.028, 0.036, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.72
    bsdf.inputs["Metallic"].default_value = 0.04
    mats["leather"] = m

    return mats


# ---------------------------------------------------------------------------
# Geometry Helpers
# ---------------------------------------------------------------------------
def finish_mesh(bm: bmesh.types.BMesh, name: str, mat: bpy.types.Material,
                sharp_angle_deg: float = 34.0, box_uv_scale: float = 2.2) -> bpy.types.Object:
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
        ref = Vector((1.0, 0.0, 0.0))
        if abs(tan.dot(ref)) > 0.95:
            ref = Vector((0.0, 1.0, 0.0))
        nx = ref.cross(tan).normalized()
        ny = tan.cross(nx).normalized()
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
        rings.append([p + nx * ox + ny * oy for (ox, oy) in offsets])
    loft_rings(bm, rings, closed_ring=True, cap_start=cap_ends, cap_end=cap_ends)


# ---------------------------------------------------------------------------
# 1. Broad Heavy Eastern Fantasy Zanbato Blade (tip at z = 1.280m!)
#    Edge faces -Y (Godot +Z), Spine faces +Y (Godot -Z), Thickness +/-X
# ---------------------------------------------------------------------------
def build_blade(mats):
    bm_body = bmesh.new()
    bm_spine_armor = bmesh.new()
    bm_gold = bmesh.new()
    bm_jade = bmesh.new()

    z_start = 0.150
    z_shoulder = 1.045
    z_tip = 1.280  # Heroic heavy silhouette without dragging into ground!

    rings = []
    steps = 36
    for i in range(steps):
        t = i / (steps - 1)
        z = z_start + (z_shoulder - z_start) * t

        # Subtle heroic forward flare: narrowest near waist, widest in chopping belly (~0.116m wide!)
        belly_flare = math.sin(t * math.pi) * 0.008 + (t ** 1.35) * 0.015
        y_spine = 0.040 + 0.009 * (t ** 1.1)
        y_edge = -0.048 - belly_flare

        # Bold thick chamfered spine & crisp primary cutting bevel
        t_spine = 0.0112 * (1.0 - 0.18 * t)
        t_ridge = 0.0132 * (1.0 - 0.20 * t)
        y_spine_cham = y_spine - 0.0075
        y_ridge = y_spine - (y_spine - y_edge) * 0.56
        y_bevel_mid = y_ridge * 0.40 + y_edge * 0.60
        t_bevel_mid = t_ridge * 0.50

        # Wide, deep sculpted fuller (z = 0.25 .. 0.96)
        fuller_mask = 0.0
        if 0.250 <= z <= 0.960:
            ft = (z - 0.250) / (0.960 - 0.250)
            fuller_mask = math.sin(ft * math.pi) ** 0.32
        y_f_hi = y_spine_cham - 0.0065
        y_f_mid = (y_f_hi + y_ridge) * 0.5
        y_f_lo = y_ridge + 0.0065
        t_fuller = t_ridge * (1.0 - 0.48 * fuller_mask)

        ring = [
            Vector((0.0, y_edge, z)),               # 0: Razor cutting edge (-Y)
            Vector((t_bevel_mid, y_bevel_mid, z)),  # 1: +X lower bevel
            Vector((t_ridge, y_ridge, z)),          # 2: +X bold primary ridge
            Vector((t_ridge * 0.96, y_f_lo, z)),    # 3: +X fuller lower lip
            Vector((t_fuller, y_f_mid, z)),         # 4: +X deep fuller trough
            Vector((t_spine, y_spine_cham, z)),     # 5: +X spine shoulder
            Vector((0.0, y_spine, z)),              # 6: Heavy chamfered spine peak (+Y)
            Vector((-t_spine, y_spine_cham, z)),    # 7: -X spine shoulder
            Vector((-t_fuller, y_f_mid, z)),        # 8: -X deep fuller trough
            Vector((-t_ridge * 0.96, y_f_lo, z)),   # 9: -X fuller lower lip
            Vector((-t_ridge, y_ridge, z)),         # 10: -X bold primary ridge
            Vector((-t_bevel_mid, y_bevel_mid, z)), # 11: -X lower bevel
        ]
        rings.append(ring)

    # Aggressive Eastern Fantasy Swept Tip with Clipped Reverse False-Edge (反刃斜切重锋)
    base_ysp = 0.049
    base_yed = -0.063
    base_tsp = 0.0112 * 0.82
    base_trd = 0.0132 * 0.80
    y_tip_final = 0.018
    tip_steps = 14
    for i in range(1, tip_steps):
        u = i / tip_steps
        z = z_shoulder + (z_tip - z_shoulder) * u
        # Clipped reverse bevel on the spine side (+Y drops sharply toward y_tip_final)
        ysp = base_ysp + (y_tip_final - base_ysp) * (u ** 1.18)
        # Dramatic sweeping upward curve on the cutting edge (-Y)
        edge_curve = 1.0 - (1.0 - u) ** 1.55
        yed = base_yed + (y_tip_final - 0.002 - base_yed) * edge_curve

        tsp = max(0.0007, base_tsp * (1.0 - u * 0.92))
        trd = max(0.0009, base_trd * (1.0 - u * 0.88))
        y_sp_ch = ysp - max(0.0010, 0.0070 * (1.0 - u * 0.85))
        y_rd = ysp - (ysp - yed) * 0.46
        y_bm = y_rd * 0.40 + yed * 0.60
        t_bm = trd * 0.50
        y_fl = y_rd + (y_sp_ch - y_rd) * 0.28
        y_fm = (y_sp_ch + y_rd) * 0.5

        rings.append([
            Vector((0.0, yed, z)),
            Vector((t_bm, y_bm, z)),
            Vector((trd, y_rd, z)),
            Vector((trd * 0.92, y_fl, z)),
            Vector((trd * 0.82, y_fm, z)),
            Vector((tsp, y_sp_ch, z)),
            Vector((0.0, ysp, z)),
            Vector((-tsp, y_sp_ch, z)),
            Vector((-trd * 0.82, y_fm, z)),
            Vector((-trd * 0.92, y_fl, z)),
            Vector((-trd, y_rd, z)),
            Vector((-t_bm, y_bm, z)),
        ])

    bm_rings = loft_rings(bm_body, rings, closed_ring=True, cap_start=True, cap_end=False)
    tip_v = bm_body.verts.new(Vector((0.0, y_tip_final, z_tip)))
    last_r = bm_rings[-1]
    for i in range(len(last_r)):
        bm_body.faces.new((last_r[i], last_r[(i + 1) % len(last_r)], tip_v))

    # A. Heavy Forged Obsidian-Iron Spine Armor Clamp (护背玄铁强化脊, z = 0.19 .. 0.64)
    armor_rings = []
    armor_specs = [
        (0.190, 0.0155, 0.047, 0.017),
        (0.220, 0.0168, 0.052, 0.020),
        (0.420, 0.0158, 0.053, 0.024),
        (0.560, 0.0142, 0.052, 0.028),
        (0.625, 0.0124, 0.050, 0.036),
        (0.665, 0.0098, 0.048, 0.044),
    ]
    for z, ax, y_hi, y_lo in armor_specs:
        # Subtle notched spine fin profile on +Y
        z_fin = z + (0.012 if z > 0.60 else 0.0)
        armor_rings.append([
            Vector((0.0, y_lo, z)),
            Vector((ax * 0.88, y_lo + 0.005, z)),
            Vector((ax, (y_hi + y_lo) * 0.5, z)),
            Vector((ax * 0.82, y_hi - 0.004, z)),
            Vector((0.0, y_hi + 0.004, z_fin)),
            Vector((-ax * 0.82, y_hi - 0.004, z)),
            Vector((-ax, (y_hi + y_lo) * 0.5, z)),
            Vector((-ax * 0.88, y_lo + 0.005, z)),
        ])
    loft_rings(bm_spine_armor, armor_rings, closed_ring=True, cap_start=True, cap_end=True)

    # Flush antique-bronze hexagonal rivets & gilded spine ridge bar along spine armor
    for idx, zr in enumerate([0.265, 0.365, 0.465, 0.560]):
        for sx in (-1.0, 1.0):
            bmesh.ops.create_icosphere(
                bm_gold, subdivisions=1, radius=0.0045,
                matrix=Matrix.Translation((sx * 0.0155, 0.036 + idx * 0.001, zr)) @ Matrix.Scale(0.45, 4, (1, 0, 0))
            )

    # B. Eastern Fantasy Luminous Spirit Jade Rune Vein + Gilded Cloud-Thunder Channel inside the fuller!
    for sx in (-1.0, 1.0):
        # Outer gilded frame rails flanking the glowing jade vein
        for y_off in (-0.0085, 0.0085):
            pts = [Vector((sx * 0.0102, 0.006 + y_off, 0.270 + 0.34 * (k / 12.0))) for k in range(13)]
            ws = [0.0022 * (1.0 - 0.35 * (k / 12.0)) for k in range(13)]
            ts = [0.0020 * (1.0 - 0.35 * (k / 12.0)) for k in range(13)]
            add_swept_ribbon(bm_gold, pts, ws, ts, profile_type="diamond", cap_ends=True)

        # Glowing segmented Spirit Jade core channel (3 crisp diamond-elongated crystal bars!)
        for idx, (z0, z1, rad) in enumerate([(0.295, 0.405, 0.0052), (0.435, 0.530, 0.0045), (0.555, 0.620, 0.0036)]):
            zc = (z0 + z1) * 0.5
            hlen = (z1 - z0) * 0.5
            bmesh.ops.create_icosphere(
                bm_jade, subdivisions=1, radius=1.0,
                matrix=Matrix.Translation((sx * 0.0092, 0.006, zc))
                @ Matrix.Scale(0.0028, 4, (1, 0, 0))
                @ Matrix.Scale(rad, 4, (0, 1, 0))
                @ Matrix.Scale(hlen, 4, (0, 0, 1))
            )
            # Small gilded diamond bridge clasp between crystal bars
            bmesh.ops.create_icosphere(
                bm_gold, subdivisions=1, radius=0.0042,
                matrix=Matrix.Translation((sx * 0.0108, 0.006, z0 - 0.014))
                @ Matrix.Scale(0.45, 4, (1, 0, 0))
                @ Matrix.Scale(1.6, 4, (0, 1, 0))
            )

    # Assign high-contrast mirror steel to cutting bevel faces & clipped reverse false-edge tip
    obj_blade = finish_mesh(bm_body, "Blade_ZanbatoSteel", mats["steel"], sharp_angle_deg=24.0, box_uv_scale=2.0)
    obj_blade.data.materials.append(mats["edge"])
    for poly in obj_blade.data.polygons:
        cy = sum(obj_blade.data.vertices[v].co.y for v in poly.vertices) / len(poly.vertices)
        cz = sum(obj_blade.data.vertices[v].co.z for v in poly.vertices) / len(poly.vertices)
        t_est = max(0.0, min(1.0, (cz - z_start) / (z_shoulder - z_start)))
        belly = math.sin(t_est * math.pi) * 0.008 + (t_est ** 1.35) * 0.015
        ysp_est = 0.040 + 0.009 * (t_est ** 1.1)
        yed_est = -0.048 - belly
        yrd_est = ysp_est - (ysp_est - yed_est) * 0.56
        if cy < yrd_est - 0.001 or cz > z_shoulder + 0.025:
            poly.material_index = 1

    finish_mesh(bm_spine_armor, "Blade_SpineArmorIron", mats["iron"], sharp_angle_deg=28.0, box_uv_scale=3.2)
    finish_mesh(bm_gold, "Blade_FantasyGoldInlay", mats["gold"], sharp_angle_deg=34.0, box_uv_scale=4.5)
    finish_mesh(bm_jade, "Blade_SpiritJadeRunes", mats["jade"], sharp_angle_deg=24.0, box_uv_scale=4.0)


# ---------------------------------------------------------------------------
# 2. Heavy Eastern Fantasy Armored Throat Collar + Asymmetric Guard + Spirit Jade Core
# ---------------------------------------------------------------------------
def build_guard(mats):
    bm_iron = bmesh.new()
    bm_gold = bmesh.new()
    bm_jade = bmesh.new()

    # A. Massive Stepped Armored Throat Collar (重铁吞口, clamps high onto broad blade root)
    collar_rings = []
    collar_specs = [
        (0.095, 0.024, 0.046, -0.052),
        (0.118, 0.032, 0.062, -0.070),
        (0.148, 0.033, 0.064, -0.072),
        (0.186, 0.026, 0.054, -0.060),
        (0.236, 0.019, 0.048, -0.054),
        (0.264, 0.015, 0.044, -0.048),
    ]
    for z, rx, y_sp, y_ed in collar_specs:
        y_mid = (y_sp + y_ed) * 0.5
        ry_hi = y_sp - y_mid
        ry_lo = y_mid - y_ed
        ring = []
        for s in range(20):
            ang = (s / 20.0) * math.tau
            c = math.cos(ang)
            sn = math.sin(ang)
            y_val = y_mid + (sn * ry_hi if sn >= 0 else sn * ry_lo)
            x_val = c * rx * (1.0 + 0.08 * abs(c))
            # Aggressive upward fang-chevron on the blade root collar
            z_fang = 0.020 * (abs(sn) ** 2.2) if z > 0.22 else 0.0
            ring.append(Vector((x_val, y_val, z + z_fang)))
        collar_rings.append(ring)
    loft_rings(bm_iron, collar_rings, closed_ring=True, cap_start=True, cap_end=True)

    # Antique-bronze armored collar trim rim
    trim_rings = []
    for dz, sc in [(-0.004, 0.97), (0.0, 1.05), (0.004, 0.97)]:
        ring = []
        for s in range(20):
            ang = (s / 20.0) * math.tau
            c, sn = math.cos(ang), math.sin(ang)
            y_val = -0.002 + (sn * 0.047 if sn >= 0 else sn * 0.051) * sc
            x_val = c * 0.018 * sc
            z_fang = 0.019 * (abs(sn) ** 2.2)
            ring.append(Vector((x_val, y_val, 0.254 + z_fang + dz)))
        trim_rings.append(ring)
    loft_rings(bm_gold, trim_rings, closed_ring=True, cap_start=True, cap_end=True)

    # B. Asymmetric Heavy Eastern Fantasy Guard Wings
    #    Edge side (-Y): Long dramatic sweeping armored wing + downward talon hook
    e0 = Vector((0.0, -0.045, 0.132))
    e1 = Vector((0.0, -0.095, 0.120))
    e2 = Vector((0.0, -0.132, 0.148))
    e3 = Vector((0.0, -0.118, 0.192))
    epts = [eval_cubic_bezier(e0, e1, e2, e3, k / 18.0) for k in range(19)]
    ews = [max(0.0025, 0.024 * (1.0 - (k / 18.0) ** 1.30) + 0.006 * math.sin((k / 18.0) * math.pi)) for k in range(19)]
    ets = [max(0.0022, 0.020 * (1.0 - (k / 18.0) ** 1.25)) for k in range(19)]
    add_swept_ribbon(bm_iron, epts, ews, ets, profile_type="diamond", cap_ends=True)

    # Gilded armor ridge tracing the edge-side guard wing (flush with iron horn tip)
    epts_trim = [eval_cubic_bezier(e0, e1, e2, e3, 0.91 * (k / 16.0)) for k in range(17)]
    for sx in (-1.0, 1.0):
        gpts = [p + Vector((sx * 0.0145 * (1.0 - 0.62 * (k / 16.0)), 0.0, 0.0055)) for k, p in enumerate(epts_trim)]
        add_swept_ribbon(bm_gold, gpts, [max(0.0012, 0.0046 * (1.0 - 0.72 * (k / 16.0))) for k in range(17)],
                         [max(0.0012, 0.0044 * (1.0 - 0.72 * (k / 16.0))) for k in range(17)], profile_type="diamond", cap_ends=True)

    # Secondary downward gilded talon hook on edge side
    h0 = Vector((0.0, -0.056, 0.116))
    h1 = Vector((0.0, -0.090, 0.098))
    h2 = Vector((0.0, -0.096, 0.078))
    h3 = Vector((0.0, -0.072, 0.082))
    hpts = [eval_cubic_bezier(h0, h1, h2, h3, k / 12.0) for k in range(13)]
    add_swept_ribbon(bm_gold, hpts, [max(0.0016, 0.0095 * (1.0 - 0.80 * (k / 12.0))) for k in range(13)],
                     [max(0.0016, 0.0085 * (1.0 - 0.80 * (k / 12.0))) for k in range(13)], profile_type="diamond", cap_ends=True)

    #    Spine side (+Y): Shorter, stockier angled heavy shoulder wing (strong single-edge contrast!)
    s0 = Vector((0.0, 0.042, 0.132))
    s1 = Vector((0.0, 0.076, 0.125))
    s2 = Vector((0.0, 0.092, 0.142))
    s3 = Vector((0.0, 0.076, 0.168))
    spts = [eval_cubic_bezier(s0, s1, s2, s3, k / 14.0) for k in range(15)]
    sws = [max(0.0028, 0.022 * (1.0 - (k / 14.0) ** 1.3)) for k in range(15)]
    sts = [max(0.0024, 0.019 * (1.0 - (k / 14.0) ** 1.2)) for k in range(15)]
    add_swept_ribbon(bm_iron, spts, sws, sts, profile_type="diamond", cap_ends=True)

    spts_trim = [eval_cubic_bezier(s0, s1, s2, s3, 0.88 * (k / 12.0)) for k in range(13)]
    for sx in (-1.0, 1.0):
        sgpts = [p + Vector((sx * 0.0135 * (1.0 - 0.65 * (k / 12.0)), 0.0, 0.0045)) for k, p in enumerate(spts_trim)]
        add_swept_ribbon(bm_gold, sgpts, [max(0.0012, 0.0042 * (1.0 - 0.72 * (k / 12.0))) for k in range(13)],
                         [max(0.0012, 0.0040 * (1.0 - 0.72 * (k / 12.0))) for k in range(13)], profile_type="diamond", cap_ends=True)

    # C. Centerpiece Faceted Spirit Jade Crystal Core + Clawed Bronze-Gold Bezel on BOTH +/-X faces!
    for sx in (-1.0, 1.0):
        bezel_rings = []
        for r_off, x_off in [(0.018, 0.027), (0.024, 0.035), (0.019, 0.0395), (0.014, 0.0355)]:
            ring = []
            for s in range(6):
                ang = (s / 6.0) * math.tau + math.pi / 6.0
                # Bold elongated hexagonal arcane housing
                ring.append(Vector((sx * x_off, -0.004 + math.cos(ang) * r_off * 1.15, 0.146 + math.sin(ang) * r_off * 1.65)))
            bezel_rings.append(ring)
        loft_rings(bm_gold, bezel_rings, closed_ring=True, cap_start=False, cap_end=False)

        # Sharp-faceted hexagonal Spirit Jade core crystal
        j_ring = [
            bm_jade.verts.new(Vector((sx * 0.035, -0.004 + math.cos(s / 6.0 * math.tau + math.pi / 6.0) * 0.016,
                                      0.146 + math.sin(s / 6.0 * math.tau + math.pi / 6.0) * 0.024)))
            for s in range(6)
        ]
        v_top = bm_jade.verts.new(Vector((sx * 0.044, -0.004, 0.146)))
        v_bot = bm_jade.verts.new(Vector((sx * 0.025, -0.004, 0.146)))
        for s in range(6):
            ns = (s + 1) % 6
            if sx > 0:
                bm_jade.faces.new((j_ring[s], j_ring[ns], v_top))
                bm_jade.faces.new((j_ring[ns], j_ring[s], v_bot))
            else:
                bm_jade.faces.new((j_ring[ns], j_ring[s], v_top))
                bm_jade.faces.new((j_ring[s], j_ring[ns], v_bot))

    finish_mesh(bm_iron, "Guard_ZanbatoIron", mats["iron"], sharp_angle_deg=30.0, box_uv_scale=3.5)
    finish_mesh(bm_gold, "Guard_ZanbatoBronzeGold", mats["gold"], sharp_angle_deg=34.0, box_uv_scale=4.2)
    finish_mesh(bm_jade, "Guard_ZanbatoSpiritCore", mats["jade"], sharp_angle_deg=20.0, box_uv_scale=4.0)


# ---------------------------------------------------------------------------
# 3. Segmented Heavy Two-Hand Long Grip + Mid Brace + Heavy Counterweight Pommel
# ---------------------------------------------------------------------------
def build_grip_and_pommel(mats):
    bm_core = bmesh.new()
    bm_strap = bmesh.new()
    bm_iron = bmesh.new()
    bm_gold = bmesh.new()
    bm_jade = bmesh.new()

    z_top = 0.105
    z_bot = -0.435

    # A. Heavy Two-Hand Oval-Octagonal Obsidian Leather Core
    core_rings = []
    for i in range(24):
        t = i / 23.0
        z = z_bot + (z_top - z_bot) * t
        # Subtle two-zone ergonomic waist for front & rear hands
        waist = 1.0 - 0.06 * math.sin(t * math.pi * 2.0) ** 2
        rx = 0.0185 * waist
        ry = 0.0245 * waist
        core_rings.append([Vector((math.cos(s / 16.0 * math.tau) * rx, math.sin(s / 16.0 * math.tau) * ry, z)) for s in range(16)])
    loft_rings(bm_core, core_rings, closed_ring=True, cap_start=True, cap_end=True)

    # B. Two-Zone Bold Oxblood-Crimson Crossed Leather Strap Wraps (cleanly tucked inside collars)
    for (wz0, wz1, turns) in [(-0.106, 0.062, 4.0), (-0.392, -0.194, 4.5)]:
        total_samples = int(turns * 22)
        for direction_sign in (-1.0, 1.0):
            rings = []
            for i in range(total_samples + 1):
                t = i / total_samples
                z = wz0 + (wz1 - wz0) * t
                angle = direction_sign * t * turns * math.tau
                u_core = (z - z_bot) / (z_top - z_bot)
                waist = 1.0 - 0.06 * math.sin(u_core * math.pi * 2.0) ** 2
                lift = 0.0018 * (0.5 + 0.5 * math.cos(angle * 2.0 + (0.0 if direction_sign > 0 else math.pi)))
                rx = 0.0198 * waist + lift
                ry = 0.0258 * waist + lift * 0.8
                center = Vector((math.cos(angle) * rx, math.sin(angle) * ry, z))
                out_n = Vector((math.cos(angle) / rx, math.sin(angle) / ry, 0.0)).normalized()
                dz = (wz1 - wz0) / total_samples
                da = direction_sign * (turns * math.tau) / total_samples
                tan_v = Vector((-math.sin(angle) * rx * da, math.cos(angle) * ry * da, dz)).normalized()
                binorm = out_n.cross(tan_v).normalized()
                bw, bt = 0.0076, 0.0028
                rings.append([
                    center + binorm * bw - out_n * (bt * 0.2),
                    center + binorm * (bw * 0.72) + out_n * bt,
                    center - binorm * (bw * 0.72) + out_n * bt,
                    center - binorm * bw - out_n * (bt * 0.2),
                    center - binorm * (bw * 0.85) - out_n * (bt * 0.65),
                    center + binorm * (bw * 0.85) - out_n * (bt * 0.65),
                ])
            loft_rings(bm_strap, rings, closed_ring=True, cap_start=True, cap_end=True)

    # C. Heavy Forged Iron Collars: Upper Ferrule + Central Grip Brace (中段护箍) + Lower Ferrule
    collar_blocks = [
        # Upper ferrule
        [(0.066, 0.0215, 0.0282), (0.074, 0.0245, 0.0315), (0.098, 0.0260, 0.0340), (0.108, 0.0245, 0.0325)],
        # Central forged iron brace (signature Zanbato segmented pole-hilt!)
        [(-0.192, 0.0212, 0.0278), (-0.182, 0.0242, 0.0312), (-0.122, 0.0242, 0.0312), (-0.110, 0.0212, 0.0278)],
        # Lower ferrule
        [(-0.436, 0.0235, 0.0300), (-0.424, 0.0252, 0.0322), (-0.402, 0.0232, 0.0298), (-0.395, 0.0210, 0.0275)],
    ]
    for block in collar_blocks:
        rgs = [[Vector((math.cos(s / 12.0 * math.tau) * rx, math.sin(s / 12.0 * math.tau) * ry, z)) for s in range(12)] for z, rx, ry in block]
        loft_rings(bm_iron, rgs, closed_ring=True, cap_start=True, cap_end=True)

    # Antique-bronze armored rings & central brace studs
    for gz, rx, ry in [(0.069, 0.0245, 0.0318), (-0.114, 0.0240, 0.0312), (-0.188, 0.0240, 0.0312), (-0.400, 0.0248, 0.0320)]:
        rgs = [
            [Vector((math.cos(s / 12.0 * math.tau) * rx * sc, math.sin(s / 12.0 * math.tau) * ry * sc, gz + dz)) for s in range(12)]
            for dz, sc in [(-0.0036, 0.95), (0.0, 1.05), (0.0036, 0.95)]
        ]
        loft_rings(bm_gold, rgs, closed_ring=True, cap_start=True, cap_end=True)

    for s in range(4):
        ang = (s / 4.0) * math.tau
        bmesh.ops.create_icosphere(
            bm_gold, subdivisions=1, radius=0.0046,
            matrix=Matrix.Translation((math.cos(ang) * 0.0245, math.sin(ang) * 0.0312, -0.152))
        )

    # D. Heavy Octagonal Counterweight Pommel (八棱玄铁重配重锤首) + Spirit Jade Tail Core + Heavy Ring
    p_rings = []
    for z, rx, ry in [
        (-0.435, 0.024, 0.030),
        (-0.450, 0.034, 0.041),
        (-0.474, 0.037, 0.044),
        (-0.494, 0.027, 0.033),
        (-0.506, 0.017, 0.021),
    ]:
        p_rings.append([Vector((math.cos(s / 8.0 * math.tau) * rx, math.sin(s / 8.0 * math.tau) * ry, z)) for s in range(8)])
    loft_rings(bm_iron, p_rings, closed_ring=True, cap_start=True, cap_end=True)

    # Bronze-gold armored crown band around counterweight pommel
    g_pom = [
        [Vector((math.cos(s / 8.0 * math.tau) * 0.0385 * sc, math.sin(s / 8.0 * math.tau) * 0.0455 * sc, -0.472 + dz)) for s in range(8)]
        for dz, sc in [(-0.0055, 0.95), (0.0, 1.04), (0.0055, 0.95)]
    ]
    loft_rings(bm_gold, g_pom, closed_ring=True, cap_start=True, cap_end=True)

    # Recessed Spirit Jade counterweight orb at pommel base
    bmesh.ops.create_icosphere(
        bm_jade, subdivisions=2, radius=0.018,
        matrix=Matrix.Translation((0.0, 0.0, -0.508)) @ Matrix.Scale(1.15, 4, (0, 0, 1))
    )

    # Thick heavy bronze-gold pommel ring (clean compact heavy ring)
    ring_pts = [
        Vector((0.0, math.cos(s / 18.0 * math.tau) * 0.016, -0.534 + math.sin(s / 18.0 * math.tau) * 0.016))
        for s in range(19)
    ]
    add_swept_ribbon(bm_gold, ring_pts, [0.0038] * 19, [0.0038] * 19, profile_type="bevel", cap_ends=False)

    finish_mesh(bm_core, "Grip_ObsidianLeather", mats["leather"], sharp_angle_deg=45.0, box_uv_scale=4.0)
    finish_mesh(bm_strap, "Grip_OxbloodStraps", mats["strap"], sharp_angle_deg=42.0, box_uv_scale=7.0)
    finish_mesh(bm_iron, "Grip_HeavyIronFittings", mats["iron"], sharp_angle_deg=30.0, box_uv_scale=3.8)
    finish_mesh(bm_gold, "Grip_BronzeGoldTrim", mats["gold"], sharp_angle_deg=34.0, box_uv_scale=4.5)
    finish_mesh(bm_jade, "Pommel_SpiritJadeOrb", mats["jade"], sharp_angle_deg=45.0, box_uv_scale=4.0)


# ---------------------------------------------------------------------------
# Build, Save .blend, Export GLB, and Render Cycles Studio Previews
# ---------------------------------------------------------------------------
textures = generate_textures()
materials = make_materials(textures)

build_blade(materials)
build_guard(materials)
build_grip_and_pommel(materials)

root_empty = bpy.data.objects.new("FantasyZanbato_Root", None)
link_obj(root_empty)
for obj in list(weapon_col.objects):
    if obj != root_empty:
        obj.parent = root_empty

depsgraph = bpy.context.evaluated_depsgraph_get()
total_tris = 0
all_pts = []
for obj in weapon_col.objects:
    if obj.type == 'MESH':
        ev = obj.evaluated_get(depsgraph)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        total_tris += len(me.loop_triangles)
        for v in me.vertices:
            all_pts.append(obj.matrix_world @ v.co)
        ev.to_mesh_clear()

mn = [round(min(p[i] for p in all_pts), 4) for i in range(3)]
mx = [round(max(p[i] for p in all_pts), 4) for i in range(3)]
print(f"ZANBATO_TOTAL_TRIS={total_tris}")
print(f"ZANBATO_BLENDER_BOUNDS min={mn} max={mx} length_z={round(mx[2]-mn[2], 4)}")

bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)

bpy.ops.object.select_all(action='DESELECT')
for obj in weapon_col.objects:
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
print(f"EXPORTED_ZANBATO_GLB={GODOT_GLB_PATH}")


# ---------------------------------------------------------------------------
# Studio Lighting & Cycles Renders
# ---------------------------------------------------------------------------
def setup_studio():
    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.028, 0.034, 0.044, 1.0)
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

    add_area_light("KeyLight", (2.1, -1.45, 1.25), (0.0, 0.0, 0.40), 175.0, (1.0, 0.95, 0.89), 1.5, 2.6)
    add_area_light("CoolRim", (-1.5, 1.45, 0.90), (0.0, 0.0, 0.40), 170.0, (0.52, 0.86, 1.0), 1.0, 2.6)
    add_area_light("WarmFill", (1.4, 1.15, -0.25), (0.0, 0.0, 0.00), 85.0, (1.0, 0.82, 0.58), 1.2, 1.6)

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


def render_shot(cam, loc, target, filename, lens=64.0, roll_deg=0.0):
    cam.data.lens = lens
    cam.location = Vector(loc)
    direction = (Vector(target) - Vector(loc)).normalized()
    rot_m = direction.to_track_quat('-Z', 'Y').to_matrix().to_4x4()
    if abs(roll_deg) > 1e-3:
        rot_m = rot_m @ Matrix.Rotation(math.radians(roll_deg), 4, 'Z')
    cam.rotation_euler = rot_m.to_euler()
    scene.render.filepath = os.path.join(PREVIEW_DIR, filename)
    bpy.ops.render.render(write_still=True)
    print(f"RENDERED={filename}")


cam = setup_studio()
# 1. Full diagonal hero showcase (cleanly framing tip to pommel ring)
render_shot(cam, (3.08, -1.04, 0.36), (0.0, 0.0, 0.36), "01_zanbato_hero_full.png", lens=50.0, roll_deg=-52.0)
# 2. Close-up of armored throat collar, asymmetric fantasy guard, glowing Spirit Jade core & oxblood strap grip
render_shot(cam, (0.64, -0.34, 0.14), (0.0, -0.01, 0.12), "02_zanbato_closeup_guard_hilt.png", lens=68.0, roll_deg=0.0)
# 3. Close-up of forged spine armor, glowing rune channel & heavy swept clipped tip
render_shot(cam, (0.98, -0.45, 0.78), (0.0, 0.0, 0.78), "03_zanbato_closeup_blade_tip.png", lens=54.0, roll_deg=-35.0)
