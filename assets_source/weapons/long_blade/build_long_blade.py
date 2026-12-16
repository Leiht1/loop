# -*- coding: utf-8 -*-
"""
Handcrafted Eastern Fantasy Tang Hengdao (玄铁唐横刀) for Loopbound.
Follows the exact procedural bmesh + NumPy PBR + EdgeSplit + Cycles studio pipeline of ranger_jian.

Coordinate Convention (Blender -> Godot glTF export_yup=True):
  - Origin (0, 0, 0) : Right-hand grip center
  - +Z (Godot +Y)    : Blade length direction (tip at z = 1.180m; pommel end at z = -0.355m)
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
PREVIEW_DIR = os.path.join(REPO_ROOT, "local_previews", "long_blade")
GODOT_GLB_PATH = os.path.join(REPO_ROOT, "Loopbound", "assets", "weapons", "long_blade.glb")
BLEND_PATH = os.path.join(SCRIPT_DIR, "long_blade.blend")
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

weapon_col = bpy.data.collections.new("TangHengdao")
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

    # 1. Refined Tang Folded Gunmetal-Steel (fine longitudinal grain + subtle Damascus water-pattern)
    warp = fbm2d(u * 1.6, v * 0.55, seed=31, octaves=4)
    damascus = 0.5 + 0.5 * np.sin((u * 18.0 + warp * 4.2) * math.tau)
    brush = fbm2d(u * 14.0, v * 2.5, seed=53, octaves=3)
    steel_h = np.clip(damascus * 0.42 + brush * 0.58, 0.0, 1.0)

    steel_alb = np.zeros((res, res, 4), dtype=np.float32)
    steel_alb[..., 0] = 0.44 + 0.12 * damascus + 0.03 * brush
    steel_alb[..., 1] = 0.48 + 0.13 * damascus + 0.03 * brush
    steel_alb[..., 2] = 0.54 + 0.14 * damascus + 0.04 * brush
    steel_alb[..., 3] = 1.0
    img_steel_alb = save_rgba_image("tang_steel_albedo", steel_alb, "sRGB")

    steel_rgh = np.zeros((res, res, 4), dtype=np.float32)
    sr = np.clip(0.18 + (1.0 - damascus) * 0.11 + brush * 0.05, 0.13, 0.36)
    steel_rgh[..., :3] = sr[..., None]
    steel_rgh[..., 3] = 1.0
    img_steel_rgh = save_rgba_image("tang_steel_roughness", steel_rgh, "Non-Color")
    img_steel_nrm = save_rgba_image("tang_steel_normal", height_to_normal(steel_h, strength=0.30), "Non-Color")

    # 2. Tempered Bright Cutting Edge with Subtle Hamon (烧刃云纹冷锋)
    hamon_wave = 0.5 + 0.5 * np.sin((v * 8.0 + fbm2d(u * 3.0, v * 3.0, seed=71, octaves=3) * 2.4) * math.tau)
    edge_alb = np.zeros((res, res, 4), dtype=np.float32)
    edge_alb[..., 0] = 0.80 + 0.11 * hamon_wave
    edge_alb[..., 1] = 0.84 + 0.10 * hamon_wave
    edge_alb[..., 2] = 0.89 + 0.09 * hamon_wave
    edge_alb[..., 3] = 1.0
    img_edge_alb = save_rgba_image("tang_edge_albedo", edge_alb, "sRGB")

    edge_rgh = np.zeros((res, res, 4), dtype=np.float32)
    er = np.clip(0.11 + (1.0 - hamon_wave) * 0.09, 0.09, 0.22)
    edge_rgh[..., :3] = er[..., None]
    edge_rgh[..., 3] = 1.0
    img_edge_rgh = save_rgba_image("tang_edge_roughness", edge_rgh, "Non-Color")

    # 3. Blackened Tang玄铁 (dark charcoal-slate hammered metal)
    ir_n = fbm2d(u * 3.5, v * 3.5, seed=97, octaves=4)
    iron_alb = np.zeros((res, res, 4), dtype=np.float32)
    iron_alb[..., 0] = 0.11 + 0.06 * ir_n
    iron_alb[..., 1] = 0.13 + 0.07 * ir_n
    iron_alb[..., 2] = 0.17 + 0.08 * ir_n
    iron_alb[..., 3] = 1.0
    img_iron_alb = save_rgba_image("tang_iron_albedo", iron_alb, "sRGB")

    iron_rgh = np.zeros((res, res, 4), dtype=np.float32)
    ir_r = np.clip(0.28 + ir_n * 0.18, 0.22, 0.48)
    iron_rgh[..., :3] = ir_r[..., None]
    iron_rgh[..., 3] = 1.0
    img_iron_rgh = save_rgba_image("tang_iron_roughness", iron_rgh, "Non-Color")
    img_iron_nrm = save_rgba_image("tang_iron_normal", height_to_normal(ir_n, strength=0.45), "Non-Color")

    # 4. Deep Indigo-Slate Woven Silk Cord (distinct from Straight Sword's vermilion cord!)
    wu = np.sin(u * 56.0 * math.tau)
    wv = np.sin(v * 56.0 * math.tau)
    twill = 0.5 + 0.5 * np.sin((u * 40.0 + v * 40.0) * math.tau)
    cloth_h = np.clip(0.5 + 0.20 * wu * wv + 0.30 * twill, 0.0, 1.0)
    cord_alb = np.zeros((res, res, 4), dtype=np.float32)
    cord_alb[..., 0] = 0.07 + 0.05 * cloth_h
    cord_alb[..., 1] = 0.13 + 0.08 * cloth_h
    cord_alb[..., 2] = 0.22 + 0.11 * cloth_h
    cord_alb[..., 3] = 1.0
    img_cord_alb = save_rgba_image("tang_indigo_cord_albedo", cord_alb, "sRGB")
    img_cord_nrm = save_rgba_image("tang_indigo_cord_normal", height_to_normal(cloth_h, strength=2.4), "Non-Color")

    # 5. Subtle Smoked Sharkskin / Pebbled Charcoal Leather Grip Core
    pebble = fbm2d(u * 16.0, v * 16.0, seed=131, octaves=3)
    lea_alb = np.zeros((res, res, 4), dtype=np.float32)
    lea_alb[..., 0] = 0.09 + 0.06 * pebble
    lea_alb[..., 1] = 0.07 + 0.04 * pebble
    lea_alb[..., 2] = 0.065 + 0.04 * pebble
    lea_alb[..., 3] = 1.0
    img_lea_alb = save_rgba_image("tang_leather_albedo", lea_alb, "sRGB")
    img_lea_nrm = save_rgba_image("tang_leather_normal", height_to_normal(pebble, strength=1.6), "Non-Color")

    return {
        "steel_alb": img_steel_alb,
        "steel_rgh": img_steel_rgh,
        "steel_nrm": img_steel_nrm,
        "edge_alb": img_edge_alb,
        "edge_rgh": img_edge_rgh,
        "iron_alb": img_iron_alb,
        "iron_rgh": img_iron_rgh,
        "iron_nrm": img_iron_nrm,
        "cord_alb": img_cord_alb,
        "cord_nrm": img_cord_nrm,
        "lea_alb": img_lea_alb,
        "lea_nrm": img_lea_nrm,
    }


def make_materials(tex):
    mats = {}

    # 1. Tang Folded Forged Steel (upper blade flats & fuller)
    m = bpy.data.materials.new("Mat_TangSteel")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.96
    t_alb = nt.nodes.new("ShaderNodeTexImage"); t_alb.image = tex["steel_alb"]
    t_rgh = nt.nodes.new("ShaderNodeTexImage"); t_rgh.image = tex["steel_rgh"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage"); t_nrm.image = tex["steel_nrm"]
    nmap = nt.nodes.new("ShaderNodeNormalMap"); nmap.inputs["Strength"].default_value = 0.11
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["steel"] = m

    # 2. Bright Mirror Cutting Edge Steel (crisp specular catch along the Tang bevels & kissaki)
    m = bpy.data.materials.new("Mat_TangEdge")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.86, 0.90, 0.95, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.98
    bsdf.inputs["Roughness"].default_value = 0.12
    mats["edge"] = m

    # 3. Blackened Tang Dark Iron (guard, ferrules, pommel)
    m = bpy.data.materials.new("Mat_TangIron")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.88
    t_alb = nt.nodes.new("ShaderNodeTexImage"); t_alb.image = tex["iron_alb"]
    t_rgh = nt.nodes.new("ShaderNodeTexImage"); t_rgh.image = tex["iron_rgh"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage"); t_nrm.image = tex["iron_nrm"]
    nmap = nt.nodes.new("ShaderNodeNormalMap"); nmap.inputs["Strength"].default_value = 0.14
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["iron"] = m

    # 4. Brushed Champagne / Antique Tang Brass-Gold (habaki, rims, rings, menuki)
    m = bpy.data.materials.new("Mat_TangGold")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.76, 0.63, 0.36, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.94
    bsdf.inputs["Roughness"].default_value = 0.25
    mats["gold"] = m

    # 5. Deep Indigo-Slate Woven Silk Cord Wrap
    m = bpy.data.materials.new("Mat_TangIndigoCord")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.03
    bsdf.inputs["Roughness"].default_value = 0.74
    t_alb = nt.nodes.new("ShaderNodeTexImage"); t_alb.image = tex["cord_alb"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage"); t_nrm.image = tex["cord_nrm"]
    nmap = nt.nodes.new("ShaderNodeNormalMap"); nmap.inputs["Strength"].default_value = 0.85
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["cord"] = m

    # 6. Restrained Vermilion Silk Accent Trim (echoes Ranger's red sash at collar junctions)
    m = bpy.data.materials.new("Mat_TangVermilionTrim")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.42, 0.10, 0.08, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.02
    bsdf.inputs["Roughness"].default_value = 0.70
    mats["vermilion"] = m

    # 7. Charcoal-Brown Textured Leather Core
    m = bpy.data.materials.new("Mat_TangLeather")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.05
    bsdf.inputs["Roughness"].default_value = 0.62
    t_alb = nt.nodes.new("ShaderNodeTexImage"); t_alb.image = tex["lea_alb"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage"); t_nrm.image = tex["lea_nrm"]
    nmap = nt.nodes.new("ShaderNodeNormalMap"); nmap.inputs["Strength"].default_value = 0.55
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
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
# 1. Sleek Tang Hengdao Blade (唐横刀直脊镐造单刃, tip at z = 1.180m)
#    Edge faces -Y (Godot +Z), Spine faces +Y (Godot -Z), Thickness +/-X
# ---------------------------------------------------------------------------
def build_blade(mats):
    bm_body = bmesh.new()
    bm_gold = bmesh.new()

    z_start = 0.145
    z_yokote = 1.025  # Yokote (横手) kissaki shoulder
    z_tip = 1.180     # Balanced Tang Hengdao length: zero walk/idle clipping!

    rings = []
    steps = 36
    for i in range(steps):
        t = i / (steps - 1)
        z = z_start + (z_yokote - z_start) * t

        # Authentic Tang Hengdao: taut straight spine with whisper of distal taper
        y_spine_peak = 0.0230 - 0.0040 * (t ** 1.15)
        y_spine_sh = y_spine_peak - 0.0028
        y_edge = -0.0255 + 0.0055 * (t ** 1.25)

        # Spine-to-shinogi thickness & crisp Shinogi ridge (镐筋)
        t_spine = 0.0068 * (1.0 - 0.30 * t)
        t_shinogi = 0.0086 * (1.0 - 0.28 * t)
        y_shinogi = y_spine_peak - (y_spine_peak - y_edge) * 0.36
        y_bevel_mid = y_shinogi * 0.35 + y_edge * 0.65
        t_bevel_mid = t_shinogi * 0.48

        # Narrow Tang fuller (樋 / 血槽) nestled between spine shoulder and shinogi
        fuller_mask = 0.0
        if 0.215 <= z <= 0.910:
            ft = (z - 0.215) / (0.910 - 0.215)
            fuller_mask = math.sin(ft * math.pi) ** 0.35
        y_f_hi = y_spine_sh - 0.0025
        y_f_mid = (y_f_hi + y_shinogi) * 0.5 + 0.0010
        y_f_lo = y_shinogi + 0.0022
        t_fuller = t_shinogi * (1.0 - 0.42 * fuller_mask)

        # 12-vertex single-edged Tang blade ring (ordered CCW looking from +Z)
        ring = [
            Vector((0.0, y_edge, z)),               # 0: Razor cutting edge (-Y)
            Vector((t_bevel_mid, y_bevel_mid, z)),  # 1: +X lower cutting bevel
            Vector((t_shinogi, y_shinogi, z)),      # 2: +X crisp Shinogi ridge
            Vector((t_shinogi * 0.96, y_f_lo, z)),  # 3: +X fuller lower lip
            Vector((t_fuller, y_f_mid, z)),         # 4: +X recessed fuller trough
            Vector((t_spine, y_spine_sh, z)),       # 5: +X spine shoulder
            Vector((0.0, y_spine_peak, z)),         # 6: Pitched spine ridge (+Y, 栋)
            Vector((-t_spine, y_spine_sh, z)),      # 7: -X spine shoulder
            Vector((-t_fuller, y_f_mid, z)),        # 8: -X recessed fuller trough
            Vector((-t_shinogi * 0.96, y_f_lo, z)), # 9: -X fuller lower lip
            Vector((-t_shinogi, y_shinogi, z)),     # 10: -X crisp Shinogi ridge
            Vector((-t_bevel_mid, y_bevel_mid, z)), # 11: -X lower cutting bevel
        ]
        rings.append(ring)

    # Sharp Tang Hengdao Kissaki / 切先 (straight spine, brisk diagonal edge sweep to point)
    base_ysp = 0.0230 - 0.0040
    base_yed = -0.0255 + 0.0055
    base_tsp = 0.0068 * 0.70
    base_tsh = 0.0086 * 0.72
    tip_steps = 12
    for i in range(1, tip_steps):
        u = i / tip_steps
        z = z_yokote + (z_tip - z_yokote) * u
        # Straight Tang spine drops very subtly only in the last 30% to sharpen the needle point
        ysp = base_ysp - 0.0022 * (u ** 2.2)
        # Edge curves briskly upward toward the spine (classic Tang 横刀切先)
        edge_sweep = 1.0 - (1.0 - u) ** 1.38
        yed = base_yed + (ysp - 0.0020 - base_yed) * edge_sweep
        # Thickness tapers smoothly to zero
        tsp = max(0.0005, base_tsp * (1.0 - u * 0.92))
        tsh = max(0.0006, base_tsh * (1.0 - u * 0.90))
        ysh = ysp - (ysp - yed) * (0.34 - 0.10 * u)
        ybm = ysh * 0.35 + yed * 0.65
        tbm = tsh * 0.48
        ysh_sp = ysp - max(0.0006, 0.0024 * (1.0 - u * 0.75))
        yf_lo = ysh + (ysh_sp - ysh) * 0.25
        yf_mid = (ysh_sp + ysh) * 0.5

        rings.append([
            Vector((0.0, yed, z)),
            Vector((tbm, ybm, z)),
            Vector((tsh, ysh, z)),
            Vector((tsh * 0.92, yf_lo, z)),
            Vector((tsh * 0.85, yf_mid, z)),
            Vector((tsp, ysh_sp, z)),
            Vector((0.0, ysp, z)),
            Vector((-tsp, ysh_sp, z)),
            Vector((-tsh * 0.85, yf_mid, z)),
            Vector((-tsh * 0.92, yf_lo, z)),
            Vector((-tsh, ysh, z)),
            Vector((-tbm, ybm, z)),
        ])

    bm_rings = loft_rings(bm_body, rings, closed_ring=True, cap_start=True, cap_end=False)
    tip_v = bm_body.verts.new(Vector((0.0, base_ysp - 0.0025, z_tip)))
    last_r = bm_rings[-1]
    for i in range(len(last_r)):
        bm_body.faces.new((last_r[i], last_r[(i + 1) % len(last_r)], tip_v))

    # Restrained gilded Tang cloud-bar inlay nestled inside the lower fuller (both faces)
    for sx in (-1.0, 1.0):
        pts = [Vector((sx * (0.0063 - 0.0008 * (k / 10.0)), 0.0115 - 0.0005 * (k / 10.0), 0.228 + 0.23 * (k / 10.0))) for k in range(11)]
        ws = [0.0014 * (1.0 - 0.45 * (k / 10.0)) for k in range(11)]
        ts = [0.0016 * (1.0 - 0.45 * (k / 10.0)) for k in range(11)]
        add_swept_ribbon(bm_gold, pts, ws, ts, profile_type="diamond", cap_ends=True)
        for idx in range(3):
            zc = 0.246 + idx * 0.036
            bmesh.ops.create_icosphere(
                bm_gold, subdivisions=1, radius=0.0026,
                matrix=Matrix.Translation((sx * 0.0068, 0.0114, zc)) @ Matrix.Scale(1.85, 4, (0, 0, 1)) @ Matrix.Scale(0.45, 4, (1, 0, 0))
            )

    # Assign bright mirror edge material to cutting bevel faces (y < y_shinogi) and kissaki
    obj_blade = finish_mesh(bm_body, "Blade_TangSteel", mats["steel"], sharp_angle_deg=24.0, box_uv_scale=2.2)
    obj_blade.data.materials.append(mats["edge"])
    for poly in obj_blade.data.polygons:
        cy = sum(obj_blade.data.vertices[v].co.y for v in poly.vertices) / len(poly.vertices)
        cz = sum(obj_blade.data.vertices[v].co.z for v in poly.vertices) / len(poly.vertices)
        t_est = max(0.0, min(1.0, (cz - z_start) / (z_yokote - z_start)))
        ysp_est = 0.0230 - 0.0040 * (t_est ** 1.15)
        yed_est = -0.0255 + 0.0055 * (t_est ** 1.25)
        ysh_est = ysp_est - (ysp_est - yed_est) * 0.36
        if cy < ysh_est - 0.0005 or cz > z_yokote + 0.015:
            poly.material_index = 1

    finish_mesh(bm_gold, "Blade_TangGoldInlay", mats["gold"], sharp_angle_deg=34.0, box_uv_scale=5.0)


# ---------------------------------------------------------------------------
# 2. Tang Habaki (吞口/鎺) & Scalloped Cloud-Shield Guard (唐刀菱瓣云盾镡)
# ---------------------------------------------------------------------------
def build_guard_and_collar(mats):
    bm_iron = bmesh.new()
    bm_gold = bmesh.new()
    bm_red = bmesh.new()

    # A. Stepped Brushed-Gold Tang Habaki (刀鎺 / 吞口, hugs single-edged blade profile)
    habaki_rings = []
    habaki_specs = [
        (0.132, 0.0140, 0.0278, -0.0308),
        (0.144, 0.0148, 0.0285, -0.0315),
        (0.178, 0.0124, 0.0260, -0.0290),
        (0.194, 0.0102, 0.0244, -0.0272),
    ]
    for z, hx, y_sp, y_ed in habaki_specs:
        y_mid = (y_sp + y_ed) * 0.5
        y_sh = y_sp - (y_sp - y_ed) * 0.34
        # Slight upward chevron along the spine/edge faces
        z_sp = z + (0.008 if z > 0.185 else 0.0)
        z_ed = z + (0.005 if z > 0.185 else 0.0)
        ring = [
            Vector((0.0, y_ed, z_ed)),
            Vector((hx * 0.72, y_ed * 0.60 + y_sh * 0.40, z)),
            Vector((hx, y_sh, z)),
            Vector((hx * 0.92, y_sp - 0.0035, z)),
            Vector((0.0, y_sp, z_sp)),
            Vector((-hx * 0.92, y_sp - 0.0035, z)),
            Vector((-hx, y_sh, z)),
            Vector((-hx * 0.72, y_ed * 0.60 + y_sh * 0.40, z)),
        ]
        habaki_rings.append(ring)
    loft_rings(bm_gold, habaki_rings, closed_ring=True, cap_start=True, cap_end=True)

    # Dark iron collar sleeve clamping habaki base (吞口下箍)
    sleeve_rings = []
    for z, sc in [(0.129, 1.04), (0.139, 1.07), (0.148, 1.01)]:
        ring = []
        for s in range(20):
            ang = (s / 20.0) * math.tau
            rx = 0.0175 * sc
            ry = (0.0350 if math.sin(ang) < 0 else 0.0315) * sc
            ring.append(Vector((math.cos(ang) * rx, math.sin(ang) * ry, z)))
        sleeve_rings.append(ring)
    loft_rings(bm_iron, sleeve_rings, closed_ring=True, cap_start=True, cap_end=True)

    # B. Sculpted Tang Cloud-Shield Guard (菱瓣云盾护手: compact, asymmetric toward -Y edge)
    def guard_contour(ang, scale=1.0):
        # Asymmetric: extends further along -Y (cutting edge) than +Y (spine)
        c = math.cos(ang)
        s = math.sin(ang)
        ry_base = 0.068 if s < 0.0 else 0.050
        rx_base = 0.043
        # Classic Tang 4-lobe quatrefoil / cloud-petal scallop + crisp diamond accent on Y axis
        petal = 1.0 + 0.085 * math.cos(4.0 * ang) + 0.055 * (abs(s) ** 2.6)
        x = c * rx_base * petal * scale
        y = s * ry_base * petal * scale
        # Subtle forward tilt along -Y cutting edge for heroic Tang swordsmith feel
        z_tilt = 0.0055 * (-s) * scale
        return x, y, z_tilt

    # Dark forged iron inner guard body (beveled plate)
    n_g = 48
    guard_layers = [
        (0.109, 0.74),
        (0.112, 0.96),
        (0.117, 1.00),
        (0.124, 1.00),
        (0.129, 0.94),
        (0.132, 0.74),
    ]
    g_rings = []
    for z_base, sc in guard_layers:
        ring = []
        for i in range(n_g):
            ang = (i / n_g) * math.tau
            x, y, zt = guard_contour(ang, sc)
            ring.append(Vector((x, y, z_base + zt)))
        g_rings.append(ring)
    loft_rings(bm_iron, g_rings, closed_ring=True, cap_start=True, cap_end=True)

    # Raised antique-gold outer rim molding tracing the entire scalloped cloud-shield perimeter
    rim_pts = []
    for i in range(n_g + 1):
        ang = (i / n_g) * math.tau
        x, y, zt = guard_contour(ang, 1.015)
        rim_pts.append(Vector((x, y, 0.1205 + zt)))
    add_swept_ribbon(bm_gold, rim_pts, [0.0038] * len(rim_pts), [0.0068] * len(rim_pts), profile_type="bevel", cap_ends=False)

    # Sculpted gilded corner cloud-claws flanking the front (-Y) and back (+Y) guard crests
    for sy, y_reach, z_lift in [(-1.0, 0.068, 0.012), (1.0, 0.050, -0.003)]:
        for sx in (-1.0, 1.0):
            p0 = Vector((sx * 0.014, sy * (y_reach * 0.42), 0.122 + z_lift * 0.3))
            p1 = Vector((sx * 0.022, sy * (y_reach * 0.76), 0.124 + z_lift * 0.7))
            p2 = Vector((sx * 0.015, sy * (y_reach * 1.04), 0.128 + z_lift))
            p3 = Vector((sx * 0.003, sy * (y_reach * 1.09), 0.133 + z_lift * 1.15))
            pts = [eval_cubic_bezier(p0, p1, p2, p3, k / 10.0) for k in range(11)]
            ws = [max(0.0014, 0.0042 * (1.0 - 0.55 * (k / 10.0))) for k in range(11)]
            ts = [max(0.0016, 0.0052 * (1.0 - 0.40 * (k / 10.0))) for k in range(11)]
            add_swept_ribbon(bm_gold, pts, ws, ts, profile_type="diamond", cap_ends=True)

    # C. Stepped Seppa (切羽) spacer washers above & below guard + subtle vermilion lacquer inset ring
    for z_sep, rx, ry in [(0.132, 0.0185, 0.036), (0.107, 0.0185, 0.034)]:
        rgs = [
            [Vector((math.cos(s / 20.0 * math.tau) * rx * sc, math.sin(s / 20.0 * math.tau) * ry * sc, z_sep + dz)) for s in range(20)]
            for dz, sc in [(-0.0022, 0.96), (0.0, 1.02), (0.0022, 0.96)]
        ]
        loft_rings(bm_gold, rgs, closed_ring=True, cap_start=True, cap_end=True)

    # Thin vermilion accent silk collar right under upper ferrule (echoes Ranger's red accent!)
    r_trim = [
        [Vector((math.cos(s / 18.0 * math.tau) * 0.0172 * sc, math.sin(s / 18.0 * math.tau) * 0.0242 * sc, 0.075 + dz)) for s in range(18)]
        for dz, sc in [(-0.004, 0.98), (0.0, 1.03), (0.004, 0.98)]
    ]
    loft_rings(bm_red, r_trim, closed_ring=True, cap_start=True, cap_end=True)

    finish_mesh(bm_iron, "Guard_TangIron", mats["iron"], sharp_angle_deg=30.0, box_uv_scale=4.0)
    finish_mesh(bm_gold, "Guard_TangGold", mats["gold"], sharp_angle_deg=34.0, box_uv_scale=4.8)
    finish_mesh(bm_red, "Guard_VermilionAccent", mats["vermilion"], sharp_angle_deg=42.0, box_uv_scale=6.0)


# ---------------------------------------------------------------------------
# 3. Long Two-Hand Tang Grip + Indigo Silk Wrap + Menuki + Tang Pommel
# ---------------------------------------------------------------------------
def build_grip_and_pommel(mats):
    bm_core = bmesh.new()
    bm_cord = bmesh.new()
    bm_iron = bmesh.new()
    bm_gold = bmesh.new()
    bm_red = bmesh.new()

    z_top = 0.106
    z_bot = -0.305

    # A. Ergonomic Elongated Oval Tang Grip Core (wider along Y to feel blade edge alignment)
    core_rings = []
    for i in range(20):
        t = i / 19.0
        z = z_bot + (z_top - z_bot) * t
        # Subtle twin-hand ergonomic waist curve
        waist = 1.0 - 0.075 * math.sin(t * math.pi)
        rx = 0.0148 * waist
        ry = 0.0212 * waist
        core_rings.append([Vector((math.cos(s / 18.0 * math.tau) * rx, math.sin(s / 18.0 * math.tau) * ry, z)) for s in range(18)])
    loft_rings(bm_core, core_rings, closed_ring=True, cap_start=True, cap_end=True)

    # B. True 3D Deep Indigo-Slate Criss-Cross Silk Cord Wrap (8.5 turns)
    wrap_z0 = -0.268
    wrap_z1 = 0.068
    turns = 8.5
    total_samples = int(turns * 22)
    for direction_sign in (-1.0, 1.0):
        rings = []
        for i in range(total_samples + 1):
            t = i / total_samples
            z = wrap_z0 + (wrap_z1 - wrap_z0) * t
            angle = direction_sign * t * turns * math.tau
            u_core = (z - z_bot) / (z_top - z_bot)
            waist = 1.0 - 0.075 * math.sin(u_core * math.pi)
            # Raised diamond overlap on the +/-X flat sides (authentic ito-maki / Tang cord weave)
            lift = 0.0014 * (0.5 + 0.5 * math.cos(angle * 2.0 + (0.0 if direction_sign > 0 else math.pi)))
            rx = 0.0158 * waist + lift
            ry = 0.0222 * waist + lift * 0.75
            center = Vector((math.cos(angle) * rx, math.sin(angle) * ry, z))
            out_n = Vector((math.cos(angle) / rx, math.sin(angle) / ry, 0.0)).normalized()
            dz = (wrap_z1 - wrap_z0) / total_samples
            da = direction_sign * (turns * math.tau) / total_samples
            tan_v = Vector((-math.sin(angle) * rx * da, math.cos(angle) * ry * da, dz)).normalized()
            binorm = out_n.cross(tan_v).normalized()
            bw, bt = 0.0062, 0.0022
            rings.append([
                center + binorm * bw - out_n * (bt * 0.2),
                center + binorm * (bw * 0.72) + out_n * bt,
                center - binorm * (bw * 0.72) + out_n * bt,
                center - binorm * bw - out_n * (bt * 0.2),
                center - binorm * (bw * 0.85) - out_n * (bt * 0.65),
                center + binorm * (bw * 0.85) - out_n * (bt * 0.65),
            ])
        loft_rings(bm_cord, rings, closed_ring=True, cap_start=True, cap_end=True)

    # C. Stepped Upper & Lower Dark-Iron Tang Ferrules (缘/箍) + Brushed-Gold Beaded Rings
    ferrule_blocks = [
        # Upper ferrule (below guard)
        [(0.070, 0.0172, 0.0242), (0.076, 0.0192, 0.0265), (0.098, 0.0204, 0.0282), (0.106, 0.0192, 0.0272)],
        # Lower ferrule (above pommel)
        [(-0.306, 0.0188, 0.0256), (-0.296, 0.0196, 0.0268), (-0.274, 0.0182, 0.0252), (-0.268, 0.0168, 0.0238)],
    ]
    for block in ferrule_blocks:
        rgs = [[Vector((math.cos(s / 18.0 * math.tau) * rx, math.sin(s / 18.0 * math.tau) * ry, z)) for s in range(18)] for z, rx, ry in block]
        loft_rings(bm_iron, rgs, closed_ring=True, cap_start=True, cap_end=True)

    # Fine antique-gold collar rings
    for gz, rx, ry in [(0.071, 0.0194, 0.0268), (0.103, 0.0205, 0.0285), (-0.270, 0.0188, 0.0258), (-0.304, 0.0196, 0.0268)]:
        rgs = [
            [Vector((math.cos(s / 18.0 * math.tau) * rx * sc, math.sin(s / 18.0 * math.tau) * ry * sc, gz + dz)) for s in range(18)]
            for dz, sc in [(-0.0024, 0.96), (0.0, 1.04), (0.0024, 0.96)]
        ]
        loft_rings(bm_gold, rgs, closed_ring=True, cap_start=True, cap_end=True)

    # Lower vermilion silk collar accent band
    r_trim = [
        [Vector((math.cos(s / 18.0 * math.tau) * 0.0174 * sc, math.sin(s / 18.0 * math.tau) * 0.0244 * sc, -0.265 + dz)) for s in range(18)]
        for dz, sc in [(-0.0038, 0.98), (0.0, 1.03), (0.0038, 0.98)]
    ]
    loft_rings(bm_red, r_trim, closed_ring=True, cap_start=True, cap_end=True)

    # D. Sculpted Gold Tang Menuki / Side Cloud-Knot Medallions (flush on +/-X sides of grip)
    for sx, zc in [(1.0, -0.025), (-1.0, -0.165)]:
        bmesh.ops.create_icosphere(
            bm_gold, subdivisions=2, radius=0.0072,
            matrix=Matrix.Translation((sx * 0.0168, 0.0, zc))
            @ Matrix.Scale(0.32, 4, (1, 0, 0))
            @ Matrix.Scale(0.85, 4, (0, 1, 0))
            @ Matrix.Scale(2.15, 4, (0, 0, 1))
        )

    # E. Authentic Tang Slanted Faceted Pommel Cap (唐刀斜切八棱凤尾柄首) + Compact Ring Loop
    p_rings = []
    for z, rx, ry, y_shift in [
        (-0.305, 0.0185, 0.0255, 0.0),
        (-0.318, 0.0205, 0.0285, -0.0020),
        (-0.334, 0.0215, 0.0300, -0.0042),
        (-0.346, 0.0155, 0.0220, -0.0052),
        (-0.353, 0.0085, 0.0120, -0.0056),
    ]:
        ring = []
        for s in range(10):
            ang = (s / 10.0) * math.tau
            # Subtle slanted angle toward -Y cutting edge
            z_slant = -0.0045 * math.sin(ang) if z < -0.320 else 0.0
            ring.append(Vector((math.cos(ang) * rx, math.sin(ang) * ry + y_shift, z + z_slant)))
        p_rings.append(ring)
    loft_rings(bm_iron, p_rings, closed_ring=True, cap_start=True, cap_end=True)

    # Gilded crown band wrapping the pommel ridge
    g_pom = [
        [Vector((math.cos(s / 10.0 * math.tau) * 0.0222 * sc, math.sin(s / 10.0 * math.tau) * 0.0308 * sc - 0.0040,
                 -0.332 + dz - 0.0040 * math.sin(s / 10.0 * math.tau))) for s in range(10)]
        for dz, sc in [(-0.0032, 0.96), (0.0, 1.04), (0.0032, 0.96)]
    ]
    loft_rings(bm_gold, g_pom, closed_ring=True, cap_start=True, cap_end=True)

    # Compact Tang ring-pommel loop (环首小环, aligned in YZ plane cleanly at tail)
    ring_pts = [
        Vector((0.0, -0.0056 + math.cos(s / 18.0 * math.tau) * 0.0115, -0.362 + math.sin(s / 18.0 * math.tau) * 0.0115))
        for s in range(19)
    ]
    add_swept_ribbon(bm_gold, ring_pts, [0.0024] * 19, [0.0026] * 19, profile_type="bevel", cap_ends=False)

    finish_mesh(bm_core, "Grip_CharcoalLeather", mats["leather"], sharp_angle_deg=45.0, box_uv_scale=4.5)
    finish_mesh(bm_cord, "Grip_IndigoCord", mats["cord"], sharp_angle_deg=42.0, box_uv_scale=8.5)
    finish_mesh(bm_iron, "Grip_TangFerrulesAndPommel", mats["iron"], sharp_angle_deg=30.0, box_uv_scale=4.0)
    finish_mesh(bm_gold, "Grip_TangGoldFittings", mats["gold"], sharp_angle_deg=34.0, box_uv_scale=5.0)
    finish_mesh(bm_red, "Grip_VermilionTrim", mats["vermilion"], sharp_angle_deg=42.0, box_uv_scale=6.0)


# ---------------------------------------------------------------------------
# Build, Save .blend, Export GLB, and Render Cycles Studio Previews
# ---------------------------------------------------------------------------
textures = generate_textures()
materials = make_materials(textures)

build_blade(materials)
build_guard_and_collar(materials)
build_grip_and_pommel(materials)

root_empty = bpy.data.objects.new("TangHengdao_Root", None)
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
print(f"TANG_HENGDAO_TOTAL_TRIS={total_tris}")
print(f"TANG_HENGDAO_BLENDER_BOUNDS min={mn} max={mx} length_z={round(mx[2]-mn[2], 4)}")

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
print(f"EXPORTED_LONG_BLADE_GLB={GODOT_GLB_PATH}")


# ---------------------------------------------------------------------------
# Studio Lighting & Cycles Renders
# ---------------------------------------------------------------------------
def setup_studio():
    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.032, 0.038, 0.048, 1.0)
    bg.inputs["Strength"].default_value = 0.88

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

    # Side-lit studio setup tailored for blade lying in Y-Z plane (broad side facing +/-X)
    add_area_light("KeyLight", (1.9, -1.35, 1.15), (0.0, 0.0, 0.42), 155.0, (1.0, 0.96, 0.91), 1.4, 2.4)
    add_area_light("CoolRim", (-1.4, 1.35, 0.85), (0.0, 0.0, 0.42), 155.0, (0.58, 0.86, 1.0), 1.0, 2.4)
    add_area_light("WarmFill", (1.3, 1.05, -0.20), (0.0, 0.0, 0.05), 75.0, (1.0, 0.84, 0.62), 1.1, 1.5)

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
render_shot(cam, (2.68, -0.92, 0.40), (0.0, 0.0, 0.40), "01_tang_hero_full.png", lens=52.0, roll_deg=-52.0)
# 2. Close-up of Tang cloud-shield guard, gold habaki, and indigo criss-cross cord wrap
render_shot(cam, (0.58, -0.34, 0.12), (0.0, -0.005, 0.10), "02_tang_closeup_guard_hilt.png", lens=64.0, roll_deg=0.0)
# 3. Close-up of Shinogi ridge, narrow fuller, gold inlay, and sharp Tang kissaki tip
render_shot(cam, (0.78, -0.42, 0.94), (0.0, 0.0, 0.96), "03_tang_closeup_blade_tip.png", lens=60.0, roll_deg=-35.0)
