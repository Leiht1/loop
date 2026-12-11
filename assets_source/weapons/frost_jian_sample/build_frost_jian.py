import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler
import numpy as np

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", "..", ".."))
PREVIEW_DIR = os.path.join(REPO_ROOT, "local_previews", "frost_jian_sample")
GODOT_GLB_PATH = os.path.join(REPO_ROOT, "Loopbound", "assets", "weapons", "frost_jian_sample.glb")
BLEND_PATH = os.path.join(SCRIPT_DIR, "frost_jian_sample.blend")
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

sword_col = bpy.data.collections.new("FrostJian")
scene.collection.children.link(sword_col)
studio_col = bpy.data.collections.new("Studio")
scene.collection.children.link(studio_col)


def link_obj(obj, col=sword_col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)
    return obj


# ---------------------------------------------------------------------------
# Procedural Texture Generators (NumPy -> Blender packed PNGs for glTF PBR)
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


def height_to_normal(height: np.ndarray, strength: float = 2.5) -> np.ndarray:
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

    # 1. Ice crystal internal fracture + frosted roughness + albedo gradient
    n1 = fbm2d(u, v, seed=11, octaves=5)
    n2 = fbm2d(u * 2.0, v * 1.5, seed=37, octaves=4)
    # Sharp crystalline fracture veins via ridged transform
    ridge1 = np.power(1.0 - np.abs(n1 * 2.0 - 1.0), 5.0)
    ridge2 = np.power(1.0 - np.abs(n2 * 2.0 - 1.0), 6.0)
    cracks = np.clip(ridge1 * 0.75 + ridge2 * 0.65, 0.0, 1.0)

    ice_alb = np.zeros((res, res, 4), dtype=np.float32)
    # Deep glacial teal-blue base with bright aurora-cyan veins and frost mist
    base_r, base_g, base_b = 0.16, 0.58, 0.88
    vein_r, vein_g, vein_b = 0.78, 0.96, 1.00
    frost = np.clip(n1 * 0.35 + cracks * 0.85, 0.0, 1.0)
    ice_alb[..., 0] = base_r * (1.0 - frost) + vein_r * frost
    ice_alb[..., 1] = base_g * (1.0 - frost) + vein_g * frost
    ice_alb[..., 2] = base_b * (1.0 - frost) + vein_b * frost
    ice_alb[..., 3] = 1.0
    img_ice_alb = save_rgba_image("frost_ice_albedo", ice_alb, "sRGB")

    ice_rough = np.zeros((res, res, 4), dtype=np.float32)
    r_val = np.clip(0.08 + n2 * 0.16 + cracks * 0.22, 0.05, 0.42)
    ice_rough[..., 0] = r_val
    ice_rough[..., 1] = r_val
    ice_rough[..., 2] = r_val
    ice_rough[..., 3] = 1.0
    img_ice_rough = save_rgba_image("frost_ice_roughness", ice_rough, "Non-Color")

    ice_nrm = height_to_normal(n1 * 0.4 + cracks * 0.9, strength=3.4)
    img_ice_nrm = save_rgba_image("frost_ice_normal", ice_nrm, "Non-Color")

    # 2. Ultra-fine satin forged cold silver (subtle micro-grain, no zebra banding)
    grain = fbm2d(u * 3.0, v * 14.0, seed=73, octaves=4)
    metal_nrm = height_to_normal(grain, strength=0.35)
    img_metal_nrm = save_rgba_image("frost_silver_normal", metal_nrm, "Non-Color")
    metal_rough = np.zeros((res, res, 4), dtype=np.float32)
    mr = np.clip(0.18 + grain * 0.11, 0.14, 0.30)
    metal_rough[..., :3] = mr[..., None]
    metal_rough[..., 3] = 1.0
    img_metal_rough = save_rgba_image("frost_silver_roughness", metal_rough, "Non-Color")

    # 3. Woven dark azure silk-cord texture for the 3D grip wraps
    weave_u = np.sin(u * 48.0 * math.tau)
    weave_v = np.sin(v * 48.0 * math.tau)
    twill = 0.5 + 0.5 * np.sin((u * 36.0 + v * 36.0) * math.tau)
    cloth_h = np.clip(0.5 + 0.22 * weave_u * weave_v + 0.28 * twill, 0.0, 1.0)
    cord_alb = np.zeros((res, res, 4), dtype=np.float32)
    cord_alb[..., 0] = 0.05 + 0.05 * cloth_h
    cord_alb[..., 1] = 0.13 + 0.10 * cloth_h
    cord_alb[..., 2] = 0.24 + 0.14 * cloth_h
    cord_alb[..., 3] = 1.0
    img_cord_alb = save_rgba_image("frost_cord_albedo", cord_alb, "sRGB")
    img_cord_nrm = save_rgba_image("frost_cord_normal", height_to_normal(cloth_h, strength=2.6), "Non-Color")

    return {
        "ice_alb": img_ice_alb,
        "ice_rough": img_ice_rough,
        "ice_nrm": img_ice_nrm,
        "metal_nrm": img_metal_nrm,
        "metal_rough": img_metal_rough,
        "cord_alb": img_cord_alb,
        "cord_nrm": img_cord_nrm,
    }


def make_materials(tex):
    mats = {}

    # 1. Sculpted Glacial Ice Crystal (Outer Blade, Crystal Spurs, Lotus Petals)
    m = bpy.data.materials.new("Mat_FrostCrystal")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.12
    bsdf.inputs["IOR"].default_value = 1.34
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.85
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = 0.75
        bsdf.inputs["Coat Roughness"].default_value = 0.06
    if "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (0.14, 0.68, 1.0, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 0.55

    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = tex["ice_alb"]
    t_rgh = nt.nodes.new("ShaderNodeTexImage")
    t_rgh.image = tex["ice_rough"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = tex["ice_nrm"]
    nrm_map = nt.nodes.new("ShaderNodeNormalMap")
    nrm_map.inputs["Strength"].default_value = 0.20

    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(t_nrm.outputs["Color"], nrm_map.inputs["Color"])
    nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["ice"] = m

    # 2. Cold Celestial Silver (Cloud-Scroll Guard, Spine, Ferrules, Lotus Claws)
    m = bpy.data.materials.new("Mat_FrostSilver")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (0.70, 0.79, 0.88, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.94
    t_rgh = nt.nodes.new("ShaderNodeTexImage")
    t_rgh.image = tex["metal_rough"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = tex["metal_nrm"]
    nrm_map = nt.nodes.new("ShaderNodeNormalMap")
    nrm_map.inputs["Strength"].default_value = 0.08
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(t_nrm.outputs["Color"], nrm_map.inputs["Color"])
    nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["silver"] = m

    # 3. Pale Champagne Gold Trim (Oriental filigree accents)
    m = bpy.data.materials.new("Mat_CelestialGold")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (0.86, 0.72, 0.42, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.95
    bsdf.inputs["Roughness"].default_value = 0.24
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["gold"] = m

    # 4. Luminous Frost Core & Rune Inlays (Rich Deep-Cyan to Electric-Ice HDR Glow)
    m = bpy.data.materials.new("Mat_FrostCoreGlow")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (0.14, 0.72, 1.0, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.06
    bsdf.inputs["Metallic"].default_value = 0.05
    if "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (0.10, 0.70, 1.0, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 4.2
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["glow"] = m

    # 5. Deep Azure Wrapped Cord Grip
    m = bpy.data.materials.new("Mat_AzureCord")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.04
    bsdf.inputs["Roughness"].default_value = 0.72
    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = tex["cord_alb"]
    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = tex["cord_nrm"]
    nrm_map = nt.nodes.new("ShaderNodeNormalMap")
    nrm_map.inputs["Strength"].default_value = 0.85
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t_nrm.outputs["Color"], nrm_map.inputs["Color"])
    nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mats["cord"] = m

    # 6. Dark Indigo Under-Grip Core
    m = bpy.data.materials.new("Mat_GripCore")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.04, 0.06, 0.11, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.58
    bsdf.inputs["Metallic"].default_value = 0.18
    mats["dark"] = m

    return mats


# ---------------------------------------------------------------------------
# Geometry Helpers
# ---------------------------------------------------------------------------
def finish_mesh(bm: bmesh.types.BMesh, name: str, mat: bpy.types.Material,
                sharp_angle_deg: float = 38.0, box_uv_scale: float = 1.8) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv_layer = bm.loops.layers.uv.verify()
    # Tri-planar box projection UVs for clean crisp texture mapping on all faces
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x, co.y
            elif ay >= ax:
                u, v = co.x, co.z
            else:
                u, v = co.y, co.z
            loop[uv_layer].uv = (u * box_uv_scale + 0.5, v * box_uv_scale + 0.5)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    # Smooth shading with sharp edge creases for faceted crispness
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    obj = bpy.data.objects.new(name, mesh)
    link_obj(obj)
    obj.data.materials.append(mat)

    # Edge Split modifier for crisp faceted highlights that export 100% faithfully to glTF!
    mod = obj.modifiers.new("EdgeSplit", 'EDGE_SPLIT')
    mod.split_angle = math.radians(sharp_angle_deg)
    mod.use_edge_angle = True
    return obj


def loft_rings(bm: bmesh.types.BMesh, rings: list, closed_ring: bool = True,
               cap_start: bool = False, cap_end: bool = False):
    bm_rings = [[bm.verts.new(p) for p in ring] for ring in rings]
    n_seg = len(rings[0])
    for r in range(len(bm_rings) - 1):
        a = bm_rings[r]
        b = bm_rings[r + 1]
        count = n_seg if closed_ring else n_seg - 1
        for i in range(count):
            j = (i + 1) % n_seg
            try:
                bm.faces.new((a[i], a[j], b[j], b[i]))
            except ValueError:
                pass
    if cap_start and len(bm_rings[0]) >= 3:
        try:
            bm.faces.new(list(reversed(bm_rings[0])))
        except ValueError:
            pass
    if cap_end and len(bm_rings[-1]) >= 3:
        try:
            bm.faces.new(bm_rings[-1])
        except ValueError:
            pass
    return bm_rings


def add_swept_ribbon(bm: bmesh.types.BMesh, pts: list, widths: list, thicknesses: list,
                     profile_type: str = "diamond", cap_ends: bool = True):
    """Sweep a 6-point or 8-point beveled profile smoothly along a 3D centerline."""
    rings = []
    n = len(pts)
    for i, p in enumerate(pts):
        if i == 0:
            tangent = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            tangent = (pts[-1] - pts[-2]).normalized()
        else:
            tangent = (pts[i + 1] - pts[i - 1]).normalized()
        # Local frame: keep Y (blade thickness normal) stable along world Y
        side_y = Vector((0.0, 1.0, 0.0))
        normal_x = side_y.cross(tangent)
        if normal_x.length < 1e-4:
            normal_x = Vector((1.0, 0.0, 0.0))
        normal_x.normalize()
        side_y = tangent.cross(normal_x).normalized()

        w = widths[i]
        th = thicknesses[i]
        if profile_type == "diamond":
            # Crisp 6-sided faceted blade/wing profile
            offsets = [
                (w, 0.0),
                (w * 0.45, th * 0.82),
                (0.0, th),
                (-w * 0.45, th * 0.82),
                (-w, 0.0),
                (-w * 0.45, -th * 0.82),
                (0.0, -th),
                (w * 0.45, -th * 0.82),
            ]
        else:
            # Beveled rectangular band (for filigree / cord wraps)
            offsets = [
                (w, th * 0.45),
                (w * 0.65, th),
                (-w * 0.65, th),
                (-w, th * 0.45),
                (-w, -th * 0.45),
                (-w * 0.65, -th),
                (w * 0.65, -th),
                (w, -th * 0.45),
            ]
        ring = [p + normal_x * ox + side_y * oy for (ox, oy) in offsets]
        rings.append(ring)
    loft_rings(bm, rings, closed_ring=True, cap_start=cap_ends, cap_end=cap_ends)


def eval_cubic_bezier(p0, p1, p2, p3, t):
    u = 1.0 - t
    return (u ** 3) * p0 + 3 * (u ** 2) * t * p1 + 3 * u * (t ** 2) * p2 + (t ** 3) * p3


# ---------------------------------------------------------------------------
# 1. Sculpted Eight-Faceted Crystal Blade with Recessed Fuller & Entasis Taper
# ---------------------------------------------------------------------------
def build_blade(mats):
    bm_ice = bmesh.new()
    bm_rune = bmesh.new()

    z_start = 0.14
    z_shoulder = 0.90
    z_tip = 1.12
    steps = 34
    rings = []

    for i in range(steps):
        t = i / (steps - 1)
        z = z_start + (z_shoulder - z_start) * t
        # Classic Eastern Jian graceful entasis: slight waist near middle, gentle swell before tip
        entasis = 1.0 - 0.14 * math.sin(t * math.pi) - 0.18 * (t ** 1.6)
        half_w = 0.044 * entasis
        spine_t = 0.0155 * (1.0 - 0.36 * t)
        bevel_x = half_w * 0.42
        bevel_y = spine_t * 0.86

        # Recessed fuller groove (z = 0.19 .. 0.78)
        fuller_mask = 0.0
        if 0.19 <= z <= 0.78:
            ft = (z - 0.19) / (0.78 - 0.19)
            fuller_mask = math.sin(ft * math.pi) ** 0.45
        fuller_w = half_w * 0.24
        fuller_y = spine_t * (1.0 - 0.42 * fuller_mask)

        # 12-point symmetric eight-faceted profile with recessed central fuller!
        ring = [
            Vector((half_w, 0.0, z)),            # right cutting edge
            Vector((bevel_x, bevel_y, z)),       # right outer bevel ridge
            Vector((fuller_w, spine_t, z)),      # right fuller lip (front)
            Vector((0.0, fuller_y, z)),          # central fuller trough (front)
            Vector((-fuller_w, spine_t, z)),     # left fuller lip (front)
            Vector((-bevel_x, bevel_y, z)),      # left outer bevel ridge (front)
            Vector((-half_w, 0.0, z)),           # left cutting edge
            Vector((-bevel_x, -bevel_y, z)),     # left outer bevel ridge (back)
            Vector((-fuller_w, -spine_t, z)),    # left fuller lip (back)
            Vector((0.0, -fuller_y, z)),         # central fuller trough (back)
            Vector((fuller_w, -spine_t, z)),     # right fuller lip (back)
            Vector((bevel_x, -bevel_y, z)),      # right outer bevel ridge (back)
        ]
        rings.append(ring)

    # Graceful curved Jian tip (z_shoulder -> z_tip)
    tip_steps = 10
    base_hw = 0.044 * (1.0 - 0.18)
    base_st = 0.0155 * 0.64
    for i in range(1, tip_steps):
        u = i / tip_steps
        z = z_shoulder + (z_tip - z_shoulder) * u
        # Ogive curve (pointed gothic/Jian arch)
        curve = math.cos(u * math.pi * 0.5) ** 0.78
        hw = max(0.0012, base_hw * curve)
        st = max(0.0008, base_st * (1.0 - u * 0.92))
        bx = hw * 0.42
        by = st * 0.84
        fw = hw * 0.18
        ring = [
            Vector((hw, 0.0, z)),
            Vector((bx, by, z)),
            Vector((fw, st, z)),
            Vector((0.0, st * 1.04, z)),
            Vector((-fw, st, z)),
            Vector((-bx, by, z)),
            Vector((-hw, 0.0, z)),
            Vector((-bx, -by, z)),
            Vector((-fw, -st, z)),
            Vector((0.0, -st * 1.04, z)),
            Vector((fw, -st, z)),
            Vector((bx, -by, z)),
        ]
        rings.append(ring)

    bm_rings = loft_rings(bm_ice, rings, closed_ring=True, cap_start=True, cap_end=False)
    tip_v = bm_ice.verts.new(Vector((0.0, 0.0, z_tip)))
    last_ring = bm_rings[-1]
    for i in range(len(last_ring)):
        j = (i + 1) % len(last_ring)
        bm_ice.faces.new((last_ring[i], last_ring[j], tip_v))

    # Glowing Frost Rune Core inlaid cleanly inside the fuller groove (front & back)
    for seg in range(7):
        z0 = 0.23 + seg * 0.078
        z1 = z0 + 0.056
        zm = (z0 + z1) * 0.5
        w_mid = 0.0052 * (1.0 - seg * 0.07)
        for sign in (-1.0, 1.0):
            y_base = sign * (0.0112 - seg * 0.00045)
            y_peak = sign * (0.0148 - seg * 0.00050)
            v_bot = bm_rune.verts.new(Vector((0.0, y_base, z0)))
            v_top = bm_rune.verts.new(Vector((0.0, y_base, z1)))
            v_l = bm_rune.verts.new(Vector((-w_mid, y_base, zm)))
            v_r = bm_rune.verts.new(Vector((w_mid, y_base, zm)))
            v_pk = bm_rune.verts.new(Vector((0.0, y_peak, zm)))
            if sign > 0:
                bm_rune.faces.new((v_bot, v_r, v_pk))
                bm_rune.faces.new((v_r, v_top, v_pk))
                bm_rune.faces.new((v_top, v_l, v_pk))
                bm_rune.faces.new((v_l, v_bot, v_pk))
            else:
                bm_rune.faces.new((v_bot, v_pk, v_r))
                bm_rune.faces.new((v_r, v_pk, v_top))
                bm_rune.faces.new((v_top, v_pk, v_l))
                bm_rune.faces.new((v_l, v_pk, v_bot))

    # Thin continuous luminous spine filament running through the fuller
    for sign in (-1.0, 1.0):
        pts = [Vector((0.0, sign * (0.0108 - 0.003 * (k / 14.0)), 0.20 + 0.62 * (k / 14.0))) for k in range(15)]
        ws = [0.0022 * (1.0 - 0.55 * (k / 14.0)) for k in range(15)]
        ts = [0.0020 * (1.0 - 0.45 * (k / 14.0)) for k in range(15)]
        add_swept_ribbon(bm_rune, pts, ws, ts, profile_type="diamond", cap_ends=True)

    finish_mesh(bm_ice, "Blade_FrostCrystal", mats["ice"], sharp_angle_deg=28.0, box_uv_scale=2.2)
    finish_mesh(bm_rune, "Blade_FrostRunes", mats["glow"], sharp_angle_deg=35.0, box_uv_scale=3.0)


# ---------------------------------------------------------------------------
# 2. Root Crystal Collar (吞口冰晶簇 - dramatic crystalline growth at blade base)
# ---------------------------------------------------------------------------
def add_faceted_crystal_shard(bm: bmesh.types.BMesh, origin: Vector, direction: Vector,
                              length: float, radius_x: float, radius_y: float, sides: int = 6):
    d = direction.normalized()
    up_ref = Vector((0.0, 1.0, 0.0)) if abs(d.y) < 0.9 else Vector((1.0, 0.0, 0.0))
    rx = up_ref.cross(d).normalized()
    ry = d.cross(rx).normalized()

    rings = []
    profiles = [(0.0, 0.72), (0.28, 1.0), (0.76, 0.62)]
    for frac, scale in profiles:
        c = origin + d * (length * frac)
        ring = []
        for s in range(sides):
            ang = (s / sides) * math.tau + 0.25
            asym = 1.0 + 0.14 * math.sin(s * 2.0)
            p = c + rx * (math.cos(ang) * radius_x * scale * asym) + ry * (math.sin(ang) * radius_y * scale)
            ring.append(p)
        rings.append(ring)
    bm_rings = loft_rings(bm, rings, closed_ring=True, cap_start=True, cap_end=False)
    apex = bm.verts.new(origin + d * length)
    top_r = bm_rings[-1]
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((top_r[i], top_r[j], apex))


def build_crystal_collar(mats):
    bm = bmesh.new()
    # Symmetric sculpted blade-hugging crystal spurs growing upward from guard
    spur_specs = [
        # (x_off, y_off, z_off, dir, length, rx, ry)
        (0.042, 0.000, 0.160, Vector((0.24, 0.00, 0.97)), 0.155, 0.015, 0.012),
        (0.056, 0.000, 0.148, Vector((0.46, 0.00, 0.89)), 0.112, 0.012, 0.009),
        (0.024, 0.017, 0.165, Vector((0.12, 0.16, 0.98)), 0.095, 0.010, 0.008),
        (0.095, 0.000, 0.142, Vector((0.86, 0.00, 0.50)), 0.088, 0.011, 0.008),
        (0.082, 0.000, 0.125, Vector((0.92, 0.00, -0.38)), 0.068, 0.009, 0.007),
    ]
    for x, y, z, d, l, rx, ry in spur_specs:
        for sx in (-1.0, 1.0):
            y_signs = (-1.0, 1.0) if abs(y) > 1e-4 else (1.0,)
            for sy in y_signs:
                add_faceted_crystal_shard(
                    bm,
                    Vector((x * sx, y * sy, z)),
                    Vector((d.x * sx, d.y * sy, d.z)),
                    l, rx, ry, sides=6
                )
    finish_mesh(bm, "Guard_CrystalSpurs", mats["ice"], sharp_angle_deg=22.0, box_uv_scale=3.0)


# ---------------------------------------------------------------------------
# 3. Sculpted Eastern Cloud-Scroll & Lotus Crossguard (云纹双翼剑格)
# ---------------------------------------------------------------------------
def build_crossguard(mats):
    bm_silver = bmesh.new()
    bm_gold = bmesh.new()
    bm_gem = bmesh.new()

    # A. Sleek Sculpted Diamond-Shield Jian Collar (精致八棱吞口剑格中枢)
    collar_rings = []
    collar_specs = [
        (0.096, 0.032, 0.020),
        (0.114, 0.054, 0.026),
        (0.142, 0.058, 0.027),
        (0.172, 0.048, 0.021),
        (0.205, 0.042, 0.015),
    ]
    for z, rx, ry in collar_specs:
        ring = []
        for s in range(24):
            ang = (s / 24.0) * math.tau
            # Crisp diamond-pointed sides with smooth arched face
            diamond = 1.0 + 0.12 * abs(math.cos(ang)) ** 2.5
            ring.append(Vector((math.cos(ang) * rx * diamond, math.sin(ang) * ry, z)))
        collar_rings.append(ring)
    loft_rings(bm_silver, collar_rings, closed_ring=True, cap_start=True, cap_end=True)

    # B. Soaring Oriental Winged Cloud-Scroll Arms (锋锐展翼祥云剑格 - 渐收尖锋)
    for sx in (-1.0, 1.0):
        # Upper primary sweeping frost-phoenix wing (tapers cleanly to a sharp blade tip)
        p0 = Vector((0.032 * sx, 0.0, 0.136))
        p1 = Vector((0.112 * sx, 0.0, 0.118))
        p2 = Vector((0.168 * sx, 0.0, 0.178))
        p3 = Vector((0.142 * sx, 0.0, 0.228))
        pts = [eval_cubic_bezier(p0, p1, p2, p3, k / 22.0) for k in range(23)]
        ws = [max(0.0012, (0.021 * (1.0 - (k / 22.0) ** 1.35) + 0.006 * math.sin((k / 22.0) * math.pi))) for k in range(23)]
        ts = [max(0.0010, 0.0145 * (1.0 - (k / 22.0) ** 1.25)) for k in range(23)]
        add_swept_ribbon(bm_silver, pts, ws, ts, profile_type="diamond", cap_ends=True)

        # Lower counter-scroll flourish (sharp tapered cloud hook)
        q0 = Vector((0.038 * sx, 0.0, 0.120))
        q1 = Vector((0.096 * sx, 0.0, 0.096))
        q2 = Vector((0.124 * sx, 0.0, 0.068))
        q3 = Vector((0.084 * sx, 0.0, 0.072))
        qpts = [eval_cubic_bezier(q0, q1, q2, q3, k / 18.0) for k in range(19)]
        qws = [max(0.0010, 0.0105 * (1.0 - (k / 18.0) ** 1.2)) for k in range(19)]
        qts = [max(0.0010, 0.0085 * (1.0 - (k / 18.0) ** 1.2)) for k in range(19)]
        add_swept_ribbon(bm_silver, qpts, qws, qts, profile_type="diamond", cap_ends=True)

        # Delicate champagne-gold inner rim inlay tracing the cloud curve to a sharp point
        g0 = Vector((0.038 * sx, 0.0, 0.144))
        g1 = Vector((0.102 * sx, 0.0, 0.130))
        g2 = Vector((0.144 * sx, 0.0, 0.174))
        g3 = Vector((0.128 * sx, 0.0, 0.208))
        gpts = [eval_cubic_bezier(g0, g1, g2, g3, k / 18.0) for k in range(19)]
        for sy in (-1.0, 1.0):
            shifted = [p + Vector((0.0, sy * 0.0095, 0.0)) for p in gpts]
            gws = [max(0.0008, 0.0038 * (1.0 - (k / 18.0) ** 1.15)) for k in range(19)]
            gts = [max(0.0008, 0.0032 * (1.0 - (k / 18.0) ** 1.15)) for k in range(19)]
            add_swept_ribbon(bm_gold, shifted, gws, gts, profile_type="diamond", cap_ends=True)

    # C. Sculpted 6-Petal Frost Lotus Medallion + Faceted Glowing Gem (正反莲托宝石)
    for sy in (-1.0, 1.0):
        # Gold bezel ring around the central gem
        bezel_rings = []
        for r_off, y_off in [(0.018, 0.022), (0.022, 0.029), (0.017, 0.033), (0.013, 0.029)]:
            ring = []
            for s in range(8):
                ang = (s / 8.0) * math.tau + math.pi / 8.0
                scale_z = 1.32
                ring.append(Vector((math.cos(ang) * r_off, sy * y_off, 0.142 + math.sin(ang) * r_off * scale_z)))
            bezel_rings.append(ring)
        loft_rings(bm_gold, bezel_rings, closed_ring=True, cap_start=False, cap_end=False)

        # Faceted octagonal cut ice-core gemstone
        gem_center = Vector((0.0, sy * 0.039, 0.142))
        gem_ring = []
        for s in range(8):
            ang = (s / 8.0) * math.tau + math.pi / 8.0
            rx = 0.0135
            rz = 0.0195
            gem_ring.append(bm_gem.verts.new(Vector((math.cos(ang) * rx, sy * 0.029, 0.142 + math.sin(ang) * rz))))
        v_apex = bm_gem.verts.new(gem_center)
        v_back = bm_gem.verts.new(Vector((0.0, sy * 0.021, 0.142)))
        for s in range(8):
            ns = (s + 1) % 8
            if sy > 0:
                bm_gem.faces.new((gem_ring[s], gem_ring[ns], v_apex))
                bm_gem.faces.new((gem_ring[ns], gem_ring[s], v_back))
            else:
                bm_gem.faces.new((gem_ring[ns], gem_ring[s], v_apex))
                bm_gem.faces.new((gem_ring[s], gem_ring[ns], v_back))

        # 6 sculpted silver lotus petals framing the bezel
        for p_idx in range(6):
            ang = (p_idx / 6.0) * math.tau + math.pi / 6.0
            dir_v = Vector((math.cos(ang) * 0.85, sy * 0.22, math.sin(ang) * 1.05)).normalized()
            orig = Vector((math.cos(ang) * 0.015, sy * 0.023, 0.142 + math.sin(ang) * 0.020))
            add_faceted_crystal_shard(bm_silver, orig, dir_v, 0.024, 0.0075, 0.0040, sides=6)

    finish_mesh(bm_silver, "Guard_CloudSilver", mats["silver"], sharp_angle_deg=34.0, box_uv_scale=3.2)
    finish_mesh(bm_gold, "Guard_GoldFiligree", mats["gold"], sharp_angle_deg=36.0, box_uv_scale=4.0)
    finish_mesh(bm_gem, "Guard_FrostGem", mats["glow"], sharp_angle_deg=20.0, box_uv_scale=4.0)


# ---------------------------------------------------------------------------
# 4. Ergonomic Oval Grip + True 3D Criss-Cross Cord Wrap + Sculpted Ferrules
# ---------------------------------------------------------------------------
def build_grip(mats):
    bm_core = bmesh.new()
    bm_cord = bmesh.new()
    bm_ferrule = bmesh.new()
    bm_gold = bmesh.new()

    z_bot = -0.125
    z_top = 0.100

    # A. Ergonomic subtly waisted oval grip core
    core_rings = []
    for i in range(18):
        t = i / 17.0
        z = z_bot + (z_top - z_bot) * t
        waist = 1.0 - 0.10 * math.sin(t * math.pi)
        rx = 0.0185 * waist
        ry = 0.0135 * waist
        ring = [Vector((math.cos(s / 16.0 * math.tau) * rx, math.sin(s / 16.0 * math.tau) * ry, z)) for s in range(16)]
        core_rings.append(ring)
    loft_rings(bm_core, core_rings, closed_ring=True, cap_start=True, cap_end=True)

    # B. True 3D Criss-Cross Oriental Cord Wrap (立体交错菱格缠绳)
    wrap_z0 = -0.098
    wrap_z1 = 0.076
    turns = 5.5
    samples_per_turn = 26
    total_samples = int(turns * samples_per_turn)

    for direction_sign in (-1.0, 1.0):
        rings = []
        for i in range(total_samples + 1):
            t = i / total_samples
            z = wrap_z0 + (wrap_z1 - wrap_z0) * t
            angle = direction_sign * t * turns * math.tau
            waist = 1.0 - 0.10 * math.sin(((z - z_bot) / (z_top - z_bot)) * math.pi)
            # Subtle overlap lift so criss-cross straps weave cleanly over one another
            lift = 0.0014 * (0.5 + 0.5 * math.sin(angle * 2.0 + (0.0 if direction_sign > 0 else math.pi)))
            rx = 0.0195 * waist + lift
            ry = 0.0145 * waist + lift
            center = Vector((math.cos(angle) * rx, math.sin(angle) * ry, z))
            out_n = Vector((math.cos(angle) / rx, math.sin(angle) / ry, 0.0)).normalized()
            # Approximate tangent along helix
            dz = (wrap_z1 - wrap_z0) / total_samples
            da = direction_sign * (turns * math.tau) / total_samples
            tan_v = Vector((-math.sin(angle) * rx * da, math.cos(angle) * ry * da, dz)).normalized()
            binorm = out_n.cross(tan_v).normalized()

            bw = 0.0062  # ribbon half-width
            bt = 0.0022  # ribbon thickness
            ring = [
                center + binorm * bw - out_n * (bt * 0.2),
                center + binorm * (bw * 0.72) + out_n * bt,
                center - binorm * (bw * 0.72) + out_n * bt,
                center - binorm * bw - out_n * (bt * 0.2),
                center - binorm * (bw * 0.85) - out_n * (bt * 0.7),
                center + binorm * (bw * 0.85) - out_n * (bt * 0.7),
            ]
            rings.append(ring)
        loft_rings(bm_cord, rings, closed_ring=True, cap_start=True, cap_end=True)

    # C. Upper & Lower Stepped Silver Ferrules + Gold Accent Rings (上下剑箍)
    ferrule_blocks = [
        # Upper ferrule below guard
        [(0.072, 0.022, 0.017), (0.076, 0.025, 0.0195), (0.094, 0.027, 0.0205), (0.102, 0.025, 0.019)],
        # Lower ferrule above pommel
        [(-0.130, 0.024, 0.0185), (-0.122, 0.026, 0.020), (-0.102, 0.024, 0.0185), (-0.095, 0.0215, 0.0165)],
    ]
    for block in ferrule_blocks:
        rgs = []
        for z, rx, ry in block:
            rgs.append([Vector((math.cos(s / 16.0 * math.tau) * rx, math.sin(s / 16.0 * math.tau) * ry, z)) for s in range(16)])
        loft_rings(bm_ferrule, rgs, closed_ring=True, cap_start=True, cap_end=True)

    # Fine gold separator rings
    for gz in (0.073, -0.096, -0.127):
        rgs = []
        for dz, sc in [(-0.0032, 0.96), (0.0, 1.04), (0.0032, 0.96)]:
            rgs.append([Vector((math.cos(s / 16.0 * math.tau) * 0.0255 * sc, math.sin(s / 16.0 * math.tau) * 0.0198 * sc, gz + dz)) for s in range(16)])
        loft_rings(bm_gold, rgs, closed_ring=True, cap_start=True, cap_end=True)

    finish_mesh(bm_core, "Grip_Core", mats["dark"], sharp_angle_deg=45.0, box_uv_scale=4.0)
    finish_mesh(bm_cord, "Grip_CordWrap", mats["cord"], sharp_angle_deg=42.0, box_uv_scale=8.0)
    finish_mesh(bm_ferrule, "Grip_SilverFerrules", mats["silver"], sharp_angle_deg=34.0, box_uv_scale=4.0)
    finish_mesh(bm_gold, "Grip_GoldRings", mats["gold"], sharp_angle_deg=36.0, box_uv_scale=5.0)


# ---------------------------------------------------------------------------
# 5. Lotus Claw Pommel + Faceted Frost Orb + Pendant Crystal (莲瓣晶首与冰穗坠)
# ---------------------------------------------------------------------------
def build_pommel(mats):
    bm_silver = bmesh.new()
    bm_gold = bmesh.new()
    bm_orb = bmesh.new()
    bm_crystal = bmesh.new()

    # Flared octagonal lotus base collar
    base_rings = []
    for z, r in [(-0.128, 0.022), (-0.140, 0.032), (-0.152, 0.036), (-0.162, 0.026)]:
        base_rings.append([Vector((math.cos(s / 8.0 * math.tau) * r, math.sin(s / 8.0 * math.tau) * r * 0.85, z)) for s in range(8)])
    loft_rings(bm_silver, base_rings, closed_ring=True, cap_start=True, cap_end=True)

    # 4 gracefully curved silver lotus claws cradling the frost crystal orb
    for i in range(4):
        ang = i * math.pi * 0.5 + math.pi * 0.25
        dir_r = Vector((math.cos(ang), math.sin(ang), 0.0))
        p0 = dir_r * 0.022 + Vector((0.0, 0.0, -0.138))
        p1 = dir_r * 0.046 + Vector((0.0, 0.0, -0.156))
        p2 = dir_r * 0.044 + Vector((0.0, 0.0, -0.184))
        p3 = dir_r * 0.016 + Vector((0.0, 0.0, -0.204))
        pts = [eval_cubic_bezier(p0, p1, p2, p3, k / 12.0) for k in range(13)]
        ws = [0.0085 * (1.0 - 0.65 * (k / 12.0)) for k in range(13)]
        ts = [0.0055 * (1.0 - 0.55 * (k / 12.0)) for k in range(13)]
        add_swept_ribbon(bm_silver, pts, ws, ts, profile_type="diamond", cap_ends=True)

    # Faceted glowing frost crystal orb inside the lotus cradle
    bmesh.ops.create_icosphere(bm_orb, subdivisions=1, radius=0.025, matrix=Matrix.Translation((0.0, 0.0, -0.174)) @ Matrix.Scale(1.18, 4, (0, 0, 1)))

    # Hanging gold tassel ring + sleek crystal pendant drop
    ring_pts = []
    for s in range(17):
        ang = (s / 16.0) * math.tau
        ring_pts.append(Vector((math.cos(ang) * 0.016, 0.0, -0.214 + math.sin(ang) * 0.016)))
    add_swept_ribbon(bm_gold, ring_pts, [0.0028] * 17, [0.0028] * 17, profile_type="bevel", cap_ends=False)

    # Sleek diamond ice pendant hanging below the pommel ring
    add_faceted_crystal_shard(bm_crystal, Vector((0.0, 0.0, -0.224)), Vector((0.0, 0.0, -1.0)), 0.072, 0.011, 0.0085, sides=6)

    finish_mesh(bm_silver, "Pommel_LotusClaws", mats["silver"], sharp_angle_deg=32.0, box_uv_scale=4.0)
    finish_mesh(bm_gold, "Pommel_GoldRing", mats["gold"], sharp_angle_deg=36.0, box_uv_scale=5.0)
    finish_mesh(bm_orb, "Pommel_FrostOrb", mats["glow"], sharp_angle_deg=18.0, box_uv_scale=4.0)
    finish_mesh(bm_crystal, "Pommel_CrystalDrop", mats["ice"], sharp_angle_deg=22.0, box_uv_scale=4.0)


# ---------------------------------------------------------------------------
# Build Sword + Parent to Root Empty + Export Clean GLB
# ---------------------------------------------------------------------------
textures = generate_textures()
materials = make_materials(textures)

build_blade(materials)
build_crystal_collar(materials)
build_crossguard(materials)
build_grip(materials)
build_pommel(materials)

root_empty = bpy.data.objects.new("FrostJian_Root", None)
link_obj(root_empty)
for obj in list(sword_col.objects):
    if obj != root_empty:
        obj.parent = root_empty

# Evaluate total triangle count for reporting
depsgraph = bpy.context.evaluated_depsgraph_get()
total_tris = 0
for obj in sword_col.objects:
    if obj.type == 'MESH':
        eval_obj = obj.evaluated_get(depsgraph)
        me = eval_obj.to_mesh()
        me.calc_loop_triangles()
        total_tris += len(me.loop_triangles)
        eval_obj.to_mesh_clear()
print(f"FROST_JIAN_TOTAL_TRIS={total_tris}")

# Save .blend file (before adding studio lights, or keep studio in separate collection)
bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)

# Export ONLY the sword collection to Godot GLB!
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
print(f"EXPORTED_GLB={GODOT_GLB_PATH}")


# ---------------------------------------------------------------------------
# Studio Lighting & Multi-Angle High-Quality Render Verification (EEVEE Next / Cycles)
# ---------------------------------------------------------------------------
def setup_studio():
    # Dark dramatic slate-indigo studio backdrop to showcase crystal facets & metallic rim
    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.025, 0.038, 0.065, 1.0)
    bg.inputs["Strength"].default_value = 0.85

    # Curved dark studio pedestal / cyclorama plane behind
    bpy.ops.mesh.primitive_plane_add(size=8.0, location=(0.0, 1.6, 0.45), rotation=(math.radians(90), 0.0, 0.0))
    backdrop = bpy.context.active_object
    backdrop.name = "StudioBackdrop"
    link_obj(backdrop, studio_col)
    bm_mat = bpy.data.materials.new("Mat_Backdrop")
    bm_mat.use_nodes = True
    bsdf = bm_mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.018, 0.028, 0.050, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.88
    backdrop.data.materials.append(bm_mat)

    def add_area_light(name, loc, target, energy, color, size_x, size_y):
        ldata = bpy.data.lights.new(name, type='AREA')
        ldata.energy = energy
        ldata.color = color
        ldata.shape = 'RECTANGLE'
        ldata.size = size_x
        ldata.size_y = size_y
        lobj = bpy.data.objects.new(name, ldata)
        link_obj(lobj, studio_col)
        lobj.location = loc
        direction = (Vector(target) - Vector(loc)).normalized()
        lobj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
        return lobj

    # 3-point + dramatic cyan frost rim studio lighting
    add_area_light("KeyLight", (1.6, -1.8, 1.3), (0.0, 0.0, 0.45), 110.0, (0.94, 0.97, 1.0), 1.4, 2.2)
    add_area_light("CoolRim", (-1.5, 0.7, 0.85), (0.0, 0.0, 0.45), 160.0, (0.35, 0.82, 1.0), 0.8, 2.4)
    add_area_light("WarmAccent", (1.2, 0.9, -0.2), (0.0, 0.0, 0.25), 55.0, (1.0, 0.84, 0.62), 1.0, 1.4)
    add_area_light("TopGlint", (0.0, -0.7, 2.1), (0.0, 0.0, 0.55), 75.0, (0.78, 0.92, 1.0), 1.6, 0.6)

    cam_data = bpy.data.cameras.new("StudioCam")
    cam_data.lens = 68.0
    cam_obj = bpy.data.objects.new("StudioCam", cam_data)
    link_obj(cam_obj, studio_col)
    scene.camera = cam_obj

    # Use Cycles CPU/GPU with denoiser for crisp photoreal crystal/metal studio showcase
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'
    return cam_obj


def render_shot(cam, loc, target, filename, lens=68.0, roll_deg=0.0):
    cam.data.lens = lens
    cam.location = Vector(loc)
    direction = (Vector(target) - Vector(loc)).normalized()
    q = direction.to_track_quat('-Z', 'Y')
    if abs(roll_deg) > 1e-3:
        q = q @ Euler((0.0, 0.0, math.radians(roll_deg))).to_quaternion()
    cam.rotation_euler = q.to_euler()
    scene.render.filepath = os.path.join(PREVIEW_DIR, filename)
    bpy.ops.render.render(write_still=True)
    print(f"RENDERED={filename}")


cam = setup_studio()

# Shot 1: Hero full-sword diagonal beauty composition (entire sword tip-to-pendant cleanly framed!)
root_empty.rotation_euler = Euler((0.0, math.radians(-62.0), math.radians(14.0)))
root_empty.location = Vector((0.38, 0.0, 0.22))
render_shot(cam, (0.0, -2.55, 0.42), (0.0, 0.0, 0.42), "01_blender_hero_full.png", lens=62.0)

# Shot 2: Guard, Lotus Gem, Crystal Spurs & 3D Cord Wrap Macro Close-Up!
root_empty.rotation_euler = Euler((math.radians(6.0), math.radians(-14.0), math.radians(22.0)))
root_empty.location = Vector((0.0, 0.0, 0.0))
render_shot(cam, (0.14, -0.78, 0.14), (0.0, 0.0, 0.10), "02_blender_closeup_guard_hilt.png", lens=72.0)

# Shot 3: Blade Fuller, Facets, Frost Runes & Ogive Tip Close-Up!
root_empty.rotation_euler = Euler((0.0, math.radians(-64.0), math.radians(18.0)))
root_empty.location = Vector((0.68, 0.0, 0.04))
render_shot(cam, (0.0, -1.25, 0.42), (0.0, 0.0, 0.42), "03_blender_closeup_blade.png", lens=68.0)

# Shot 4: Pommel Lotus Claws, Orb & Pendant Close-Up!
root_empty.rotation_euler = Euler((math.radians(8.0), math.radians(10.0), math.radians(26.0)))
root_empty.location = Vector((0.0, 0.0, 0.0))
render_shot(cam, (0.12, -0.58, -0.17), (0.0, 0.0, -0.18), "04_blender_closeup_pommel.png", lens=72.0)

# Reset root transform and save final .blend with studio ready
root_empty.rotation_euler = Euler((0.0, 0.0, 0.0))
root_empty.location = Vector((0.0, 0.0, 0.0))
bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
print("ALL_BLENDER_RENDERS_DONE")
