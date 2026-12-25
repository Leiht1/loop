import os
import json
import math
import random
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

PROJECT_ROOT = r"D:\codex项目\3D\Loopbound"
TEX_ROOT = os.path.join(PROJECT_ROOT, "assets", "environments", "courtyard", "textures")
MESH_OUT = os.path.join(PROJECT_ROOT, "assets", "environments", "courtyard", "meshes")
PREVIEW_OUT = os.path.join(PROJECT_ROOT, "assets", "environments", "courtyard", "previews")

os.makedirs(MESH_OUT, exist_ok=True)
os.makedirs(PREVIEW_OUT, exist_ok=True)

_MAT_CACHE = {}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _MAT_CACHE.clear()


def ensure_collection(name):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def link_obj(obj, col=None):
    target = col or bpy.context.scene.collection
    if obj.name not in target.objects:
        target.objects.link(obj)
    for c in list(obj.users_collection):
        if c != target:
            c.objects.unlink(obj)
    return obj


def _load_image(path, is_data=False):
    if not os.path.exists(path):
        return None
    img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = "Non-Color" if is_data else "sRGB"
    return img


def _load_manifest():
    manifest_path = os.path.join(TEX_ROOT, "manifest.json")
    with open(manifest_path, "r", encoding="utf-8") as f:
        return json.load(f)


def get_pbr_material(
    cat_key,
    mat_name=None,
    uv_scale=1.0,
    tint=(1.0, 1.0, 1.0),
    saturation=1.0,
    value_mult=1.0,
    rough_min=0.72,
    rough_max=0.90,
    metallic=0.0,
    specular=0.35,
    normal_strength=1.0,
    wet_puddle=False,
    top_moss=False,
    plaster_weathering=False,
):
    """
    统一 3A 写实 PBR 材质构建器（阶段 1.5 精修版）：
    - 支持 Hue/Saturation 去饱和，彻底消除贴图偏棕/偏黄/红木色偏
    - Roughness 严格通过 Map Range 钳制在 [rough_min, rough_max]，根绝塑料油亮反光
    - wet_puddle: 干燥石面锁定 0.78~0.92，仅低频局部水洼压至 0.12~0.22
    - top_moss: 沉稳青灰风化花岗岩 + 朝上面/底部渐变深青苔（降噪点）
    - plaster_weathering: 斑驳旧白灰墙 + 纵向雨水流挂暗渍 + 墙根返潮青苔
    """
    name = mat_name or f"Mat_{cat_key}"
    if name in _MAT_CACHE and name in bpy.data.materials:
        return bpy.data.materials[name]

    manifest = _load_manifest()
    info = manifest[cat_key]
    cat_dir = os.path.join(TEX_ROOT, cat_key)
    files = info["files"]

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (900, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (550, 0)
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    tex_coord.location = (-1100, 0)
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.location = (-880, 0)
    mapping.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
    nt.links.new(tex_coord.outputs["UV"], mapping.inputs["Vector"])

    # === 1. Albedo + Saturation/Value 校准 + AO + Tint ===
    albedo_img = _load_image(os.path.join(cat_dir, files["albedo"]), is_data=False)
    albedo_node = nt.nodes.new("ShaderNodeTexImage")
    albedo_node.image = albedo_img
    albedo_node.location = (-620, 320)
    nt.links.new(mapping.outputs["Vector"], albedo_node.inputs["Vector"])

    color_out = albedo_node.outputs["Color"]

    if saturation != 1.0 or value_mult != 1.0:
        hsv = nt.nodes.new("ShaderNodeHueSaturation")
        hsv.location = (-340, 320)
        hsv.inputs["Saturation"].default_value = saturation
        hsv.inputs["Value"].default_value = value_mult
        nt.links.new(color_out, hsv.inputs["Color"])
        color_out = hsv.outputs["Color"]

    if "ao" in files:
        ao_img = _load_image(os.path.join(cat_dir, files["ao"]), is_data=True)
        ao_node = nt.nodes.new("ShaderNodeTexImage")
        ao_node.image = ao_img
        ao_node.location = (-620, 580)
        nt.links.new(mapping.outputs["Vector"], ao_node.inputs["Vector"])

        mix_ao = nt.nodes.new("ShaderNodeMix")
        mix_ao.data_type = "RGBA"
        mix_ao.blend_type = "MULTIPLY"
        mix_ao.inputs["Factor"].default_value = 0.55
        mix_ao.location = (-140, 360)
        nt.links.new(color_out, mix_ao.inputs[6])
        nt.links.new(ao_node.outputs["Color"], mix_ao.inputs[7])
        color_out = mix_ao.outputs[2]

    if tint != (1.0, 1.0, 1.0):
        mix_tint = nt.nodes.new("ShaderNodeMix")
        mix_tint.data_type = "RGBA"
        mix_tint.blend_type = "MULTIPLY"
        mix_tint.inputs["Factor"].default_value = 1.0
        mix_tint.inputs[7].default_value = (tint[0], tint[1], tint[2], 1.0)
        mix_tint.location = (40, 320)
        nt.links.new(color_out, mix_tint.inputs[6])
        color_out = mix_tint.outputs[2]

    # === 1B. 风化花岗岩：压制高频斑点 + 朝上面/低处青苔自然渐变 ===
    if top_moss:
        # 用沉稳青灰石色柔和混合 42%，压低 lichen_rock 原始高频白斑噪点
        mix_calm = nt.nodes.new("ShaderNodeMix")
        mix_calm.data_type = "RGBA"
        mix_calm.blend_type = "MIX"
        mix_calm.inputs["Factor"].default_value = 0.48
        mix_calm.inputs[7].default_value = (0.11, 0.13, 0.145, 1.0)  # 沉稳深冷青灰花岗岩底
        mix_calm.location = (180, 340)
        nt.links.new(color_out, mix_calm.inputs[6])
        color_out = mix_calm.outputs[2]

        # 法线 Z 轴（朝上面）+ 低频噪点混合深青苔
        geom = nt.nodes.new("ShaderNodeNewGeometry")
        geom.location = (-620, 820)
        sep_n = nt.nodes.new("ShaderNodeSeparateXYZ")
        sep_n.location = (-400, 820)
        nt.links.new(geom.outputs["Normal"], sep_n.inputs["Vector"])

        moss_noise = nt.nodes.new("ShaderNodeTexNoise")
        moss_noise.location = (-400, 1020)
        moss_noise.inputs["Scale"].default_value = 1.25
        moss_noise.inputs["Detail"].default_value = 4.0
        nt.links.new(tex_coord.outputs["Object"], moss_noise.inputs["Vector"])

        # 结合朝上面与噪点
        mul_m = nt.nodes.new("ShaderNodeMath")
        mul_m.operation = "MULTIPLY"
        mul_m.location = (-160, 880)
        nt.links.new(sep_n.outputs["Z"], mul_m.inputs[0])
        nt.links.new(moss_noise.outputs["Fac"], mul_m.inputs[1])

        moss_ramp = nt.nodes.new("ShaderNodeValToRGB")
        moss_ramp.location = (40, 880)
        moss_ramp.color_ramp.elements[0].position = 0.28
        moss_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
        moss_ramp.color_ramp.elements[1].position = 0.56
        moss_ramp.color_ramp.elements[1].color = (0.72, 0.72, 0.72, 1.0)
        nt.links.new(mul_m.outputs["Value"], moss_ramp.inputs["Fac"])

        mix_moss = nt.nodes.new("ShaderNodeMix")
        mix_moss.data_type = "RGBA"
        mix_moss.blend_type = "MIX"
        mix_moss.inputs[7].default_value = (0.065, 0.105, 0.068, 1.0)  # 深暗冷青苔
        mix_moss.location = (340, 360)
        nt.links.new(moss_ramp.outputs["Color"], mix_moss.inputs["Factor"])
        nt.links.new(color_out, mix_moss.inputs[6])
        color_out = mix_moss.outputs[2]

    # === 1C. 斑驳老墙灰：纵向雨水流挂暗渍 + 墙根返潮青苔 + 剥落斑块 ===
    if plaster_weathering:
        sep_pos = nt.nodes.new("ShaderNodeSeparateXYZ")
        sep_pos.location = (-620, 840)
        nt.links.new(tex_coord.outputs["Object"], sep_pos.inputs["Vector"])

        # 纵向拉伸坐标制造屋檐雨水流挂竖纹
        streak_map = nt.nodes.new("ShaderNodeMapping")
        streak_map.location = (-620, 1080)
        streak_map.inputs["Scale"].default_value = (3.8, 3.8, 0.45)
        nt.links.new(tex_coord.outputs["Object"], streak_map.inputs["Vector"])

        streak_noise = nt.nodes.new("ShaderNodeTexNoise")
        streak_noise.location = (-400, 1080)
        streak_noise.inputs["Scale"].default_value = 1.6
        streak_noise.inputs["Detail"].default_value = 6.0
        streak_noise.inputs["Roughness"].default_value = 0.65
        nt.links.new(streak_map.outputs["Vector"], streak_noise.inputs["Vector"])

        streak_ramp = nt.nodes.new("ShaderNodeValToRGB")
        streak_ramp.location = (-160, 1080)
        streak_ramp.color_ramp.elements[0].position = 0.42
        streak_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
        streak_ramp.color_ramp.elements[1].position = 0.68
        streak_ramp.color_ramp.elements[1].color = (0.72, 0.72, 0.72, 1.0)
        nt.links.new(streak_noise.outputs["Fac"], streak_ramp.inputs["Fac"])

        # 叠加暗灰雨水流挂渍
        mix_streak = nt.nodes.new("ShaderNodeMix")
        mix_streak.data_type = "RGBA"
        mix_streak.blend_type = "MIX"
        mix_streak.inputs[7].default_value = (0.09, 0.105, 0.115, 1.0)
        mix_streak.location = (200, 360)
        nt.links.new(streak_ramp.outputs["Color"], mix_streak.inputs["Factor"])
        nt.links.new(color_out, mix_streak.inputs[6])
        color_out = mix_streak.outputs[2]

        # 墙根返潮暗青苔（Z < 1.15m 渐强）
        damp_map = nt.nodes.new("ShaderNodeMapRange")
        damp_map.location = (-380, 820)
        damp_map.inputs["From Min"].default_value = 0.55
        damp_map.inputs["From Max"].default_value = 1.35
        damp_map.inputs["To Min"].default_value = 0.75
        damp_map.inputs["To Max"].default_value = 0.0
        damp_map.clamp = True
        nt.links.new(sep_pos.outputs["Z"], damp_map.inputs["Value"])

        mix_damp = nt.nodes.new("ShaderNodeMix")
        mix_damp.data_type = "RGBA"
        mix_damp.blend_type = "MIX"
        mix_damp.inputs[7].default_value = (0.065, 0.095, 0.070, 1.0)
        mix_damp.location = (360, 360)
        nt.links.new(damp_map.outputs["Result"], mix_damp.inputs["Factor"])
        nt.links.new(color_out, mix_damp.inputs[6])
        color_out = mix_damp.outputs[2]

    nt.links.new(color_out, bsdf.inputs["Base Color"])

    # === 2. Roughness（严格范围钳制 + 局部水洼反差）===
    if "roughness" in files:
        r_img = _load_image(os.path.join(cat_dir, files["roughness"]), is_data=True)
        r_node = nt.nodes.new("ShaderNodeTexImage")
        r_node.image = r_img
        r_node.location = (-620, -40)
        nt.links.new(mapping.outputs["Vector"], r_node.inputs["Vector"])

        # 先将干燥材质 Roughness 映射到 [rough_min, rough_max]
        r_range = nt.nodes.new("ShaderNodeMapRange")
        r_range.location = (-280, -40)
        r_range.inputs["From Min"].default_value = 0.0
        r_range.inputs["From Max"].default_value = 1.0
        r_range.inputs["To Min"].default_value = rough_min
        r_range.inputs["To Max"].default_value = rough_max
        r_range.clamp = True
        nt.links.new(r_node.outputs["Color"], r_range.inputs["Value"])
        rough_out = r_range.outputs["Result"]

        if wet_puddle:
            # 低频大块积水遮罩：75%+ 为干燥哑光石面 (0.78~0.92)，仅局部低洼水洼压至 0.12~0.22
            puddle_noise = nt.nodes.new("ShaderNodeTexNoise")
            puddle_noise.location = (-620, -280)
            puddle_noise.inputs["Scale"].default_value = 0.55
            puddle_noise.inputs["Detail"].default_value = 4.0
            puddle_noise.inputs["Roughness"].default_value = 0.55
            nt.links.new(tex_coord.outputs["Object"], puddle_noise.inputs["Vector"])

            puddle_ramp = nt.nodes.new("ShaderNodeValToRGB")
            puddle_ramp.location = (-320, -280)
            puddle_ramp.color_ramp.elements[0].position = 0.54
            puddle_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)  # 干燥区
            puddle_ramp.color_ramp.elements[1].position = 0.68
            puddle_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)  # 局部积水洼
            nt.links.new(puddle_noise.outputs["Fac"], puddle_ramp.inputs["Fac"])

            mix_r = nt.nodes.new("ShaderNodeMix")
            mix_r.data_type = "FLOAT"
            mix_r.location = (180, -80)
            mix_r.inputs[3].default_value = 0.16  # 水洼处低粗糙度 (0.12~0.22)
            nt.links.new(puddle_ramp.outputs["Color"], mix_r.inputs["Factor"])
            nt.links.new(rough_out, mix_r.inputs[2])
            rough_out = mix_r.outputs[0]

            # 水洼处略微压暗石色（湿石变深物理效果）
            mix_wet_col = nt.nodes.new("ShaderNodeMix")
            mix_wet_col.data_type = "RGBA"
            mix_wet_col.blend_type = "MULTIPLY"
            mix_wet_col.inputs[7].default_value = (0.62, 0.66, 0.72, 1.0)
            mix_wet_col.location = (380, 260)
            nt.links.new(puddle_ramp.outputs["Color"], mix_wet_col.inputs["Factor"])
            nt.links.new(color_out, mix_wet_col.inputs[6])
            nt.links.new(mix_wet_col.outputs[2], bsdf.inputs["Base Color"])

        nt.links.new(rough_out, bsdf.inputs["Roughness"])
    else:
        bsdf.inputs["Roughness"].default_value = (rough_min + rough_max) * 0.5

    # === 3. Normal ===
    if "normal_gl" in files:
        n_img = _load_image(os.path.join(cat_dir, files["normal_gl"]), is_data=True)
        n_node = nt.nodes.new("ShaderNodeTexImage")
        n_node.image = n_img
        n_node.location = (-620, -480)
        nt.links.new(mapping.outputs["Vector"], n_node.inputs["Vector"])

        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.location = (-140, -480)
        nmap.inputs["Strength"].default_value = normal_strength
        nt.links.new(n_node.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    _MAT_CACHE[name] = mat
    return mat


def get_ember_material(mat_name="Mat_Charcoal_Ember"):
    """深焦黑炭灰 (#141518) + 仅底层炭隙保留暗红炽热余烬自发光（绝不发灰发白）"""
    if mat_name in _MAT_CACHE and mat_name in bpy.data.materials:
        return bpy.data.materials[mat_name]
    mat = bpy.data.materials.new(name=mat_name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    # sRGB #141518 -> linear ~(0.007, 0.0075, 0.009)
    bsdf.inputs["Base Color"].default_value = (0.007, 0.0075, 0.009, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.97
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.06
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])

    # 高度遮罩：顶层炭块保持纯粹焦黑，仅炭堆底层炭隙发出暗红炽热余烬
    z_mask = nt.nodes.new("ShaderNodeMapRange")
    z_mask.inputs["From Min"].default_value = 0.60
    z_mask.inputs["From Max"].default_value = 0.72
    z_mask.inputs["To Min"].default_value = 1.0
    z_mask.inputs["To Max"].default_value = 0.0
    z_mask.clamp = True
    nt.links.new(sep.outputs["Z"], z_mask.inputs["Value"])

    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 14.0
    noise.inputs["Detail"].default_value = 8.0
    nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])

    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    nt.links.new(noise.outputs["Fac"], mul.inputs[0])
    nt.links.new(z_mask.outputs["Result"], mul.inputs[1])

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.36
    ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    e1 = ramp.color_ramp.elements.new(0.58)
    e1.color = (0.58, 0.04, 0.004, 1.0)
    ramp.color_ramp.elements[2].position = 0.80
    ramp.color_ramp.elements[2].color = (0.95, 0.18, 0.015, 1.0)
    nt.links.new(mul.outputs["Value"], ramp.inputs["Fac"])

    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 3.2
    _MAT_CACHE[mat_name] = mat
    return mat


def get_lantern_paper_material(mat_name="Mat_Lantern_Paper"):
    if mat_name in _MAT_CACHE and mat_name in bpy.data.materials:
        return bpy.data.materials[mat_name]
    mat = bpy.data.materials.new(name=mat_name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (0.95, 0.72, 0.36, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.80
    bsdf.inputs["Emission Color"].default_value = (1.0, 0.62, 0.20, 1.0)
    bsdf.inputs["Emission Strength"].default_value = 5.5
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    _MAT_CACHE[mat_name] = mat
    return mat


def get_dark_soil_material(mat_name="Mat_Mortar_Soil"):
    if mat_name in _MAT_CACHE and mat_name in bpy.data.materials:
        return bpy.data.materials[mat_name]
    return get_pbr_material(
        "02_granite_moss",
        mat_name=mat_name,
        uv_scale=1.5,
        tint=(0.24, 0.28, 0.24),
        saturation=0.25,
        value_mult=0.55,
        rough_min=0.88,
        rough_max=0.96,
        normal_strength=1.1,
    )


def apply_box_uv_bmesh(bm, scale=0.5):
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay and ax >= az:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            loop[uv_layer].uv = (u, v)


def apply_box_uv_obj(obj, scale=0.5):
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv_bmesh(bm, scale=scale)
    bm.to_mesh(me)
    bm.free()
    me.update()


def create_mesh_obj(name, bm, mat=None, col=None, uv_scale=0.5, smooth=False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv_bmesh(bm, scale=uv_scale)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    obj = bpy.data.objects.new(name, me)
    link_obj(obj, col)
    if mat is not None:
        if len(obj.data.materials) == 0:
            obj.data.materials.append(mat)
        else:
            obj.data.materials[0] = mat
    return obj


def add_beveled_box_bm(
    bm,
    size,
    center=(0, 0, 0),
    rot=(0, 0, 0),
    bevel_width=0.02,
    bevel_segments=2,
    subdiv=0,
    chip_amp=0.0,
    seed=0,
):
    sx, sy, sz = size
    mat = (
        Matrix.Translation(Vector(center))
        @ Euler(rot, "XYZ").to_matrix().to_4x4()
        @ Matrix.Diagonal((sx, sy, sz, 1.0))
    )
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0, matrix=mat)

    if subdiv > 0:
        bmesh.ops.subdivide_edges(tmp, edges=list(tmp.edges), cuts=subdiv, use_grid_fill=True)

    if bevel_width > 0.0:
        sharp_edges = [e for e in tmp.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.5]
        if sharp_edges:
            bmesh.ops.bevel(
                tmp,
                geom=sharp_edges,
                offset=bevel_width,
                offset_type="OFFSET",
                segments=bevel_segments,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )

    if chip_amp > 0.0:
        rng = random.Random(seed)
        for v in tmp.verts:
            co = v.co
            h = math.sin(co.x * 13.7 + seed) * math.cos(co.y * 11.3 - seed * 0.7) * math.sin(co.z * 9.1 + 1.3)
            v.co += Vector((
                (rng.uniform(-0.5, 0.5) + h * 0.5) * chip_amp,
                (rng.uniform(-0.5, 0.5) + h * 0.5) * chip_amp,
                (rng.uniform(-0.4, 0.4) + h * 0.4) * chip_amp,
            ))

    v_map = {}
    for v in tmp.verts:
        v_map[v.index] = bm.verts.new(v.co)
    for f in tmp.faces:
        try:
            bm.faces.new([v_map[v.index] for v in f.verts])
        except ValueError:
            pass
    tmp.free()


def add_cylinder_bm(
    bm,
    radius_bottom,
    radius_top,
    depth,
    segments=16,
    center=(0, 0, 0),
    rot=(0, 0, 0),
    bevel_width=0.0,
):
    mat = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
    ret = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=radius_bottom,
        radius2=radius_top,
        depth=depth,
        matrix=mat,
    )
    if bevel_width > 0.0:
        verts = ret["verts"]
        edges = list({e for v in verts for e in v.link_edges})
        sharp = [e for e in edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.7]
        if sharp:
            bmesh.ops.bevel(
                bm,
                geom=sharp,
                offset=bevel_width,
                segments=2,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )


def add_tile_roof_slope_bm(
    bm,
    width,
    slope_len,
    pitch_rad,
    origin=(0, 0, 0),
    facing_y=1,
    tile_spacing=0.19,
    curve_up=0.06,
):
    ox, oy, oz = origin
    steps_s = 6
    prev_ring = None
    half_w = width * 0.5
    thick = 0.055
    for i in range(steps_s + 1):
        t = i / steps_s
        s = t * slope_len
        sag = -math.sin(t * math.pi) * curve_up
        ly = oy + facing_y * (s * math.cos(pitch_rad))
        lz = oz - s * math.sin(pitch_rad) + sag
        v0 = bm.verts.new((ox - half_w, ly, lz))
        v1 = bm.verts.new((ox + half_w, ly, lz))
        v2 = bm.verts.new((ox + half_w, ly, lz - thick))
        v3 = bm.verts.new((ox - half_w, ly, lz - thick))
        ring = (v0, v1, v2, v3)
        if prev_ring is not None:
            for k in range(4):
                kn = (k + 1) % 4
                bm.faces.new((prev_ring[k], prev_ring[kn], ring[kn], ring[k]))
        else:
            bm.faces.new((v0, v3, v2, v1))
        prev_ring = ring
    bm.faces.new((prev_ring[0], prev_ring[1], prev_ring[2], prev_ring[3]))

    num_cols = max(3, int(round(width / tile_spacing)) + 1)
    real_sp = width / (num_cols - 1)
    tile_r = min(0.055, real_sp * 0.30)
    rows = max(3, int(round(slope_len / 0.28)))

    for c in range(num_cols):
        tx = ox - half_w + c * real_sp
        for r in range(rows):
            t0 = r / rows
            t1 = (r + 1) / rows
            tm = (t0 + t1) * 0.5
            seg_len = (slope_len / rows) * 1.06
            s = tm * slope_len
            sag = -math.sin(tm * math.pi) * curve_up
            ly = oy + facing_y * (s * math.cos(pitch_rad))
            lz = oz - s * math.sin(pitch_rad) + sag + tile_r * 0.65
            rot_x = facing_y * (math.pi * 0.5 - pitch_rad + 0.04)
            add_cylinder_bm(
                bm,
                radius_bottom=tile_r * 0.96,
                radius_top=tile_r * 1.04,
                depth=seg_len,
                segments=8,
                center=(tx, ly, lz),
                rot=(rot_x, 0, 0),
            )
        s_end = slope_len + 0.015
        ly_e = oy + facing_y * (s_end * math.cos(pitch_rad))
        lz_e = oz - s_end * math.sin(pitch_rad) + tile_r * 0.55
        add_cylinder_bm(
            bm,
            radius_bottom=tile_r * 1.18,
            radius_top=tile_r * 1.18,
            depth=0.035,
            segments=10,
            center=(tx, ly_e, lz_e),
            rot=(facing_y * (math.pi * 0.5 - pitch_rad), 0, 0),
        )


def add_dougong_bm(bm, center=(0, 0, 0), scale=1.0):
    cx, cy, cz = center
    s = scale
    add_beveled_box_bm(bm, (0.26 * s, 0.26 * s, 0.14 * s), (cx, cy, cz + 0.07 * s), bevel_width=0.012 * s)
    add_beveled_box_bm(bm, (0.62 * s, 0.14 * s, 0.11 * s), (cx, cy, cz + 0.19 * s), bevel_width=0.01 * s)
    add_beveled_box_bm(bm, (0.14 * s, 0.56 * s, 0.11 * s), (cx, cy, cz + 0.19 * s), bevel_width=0.01 * s)
    for dx in (-0.24 * s, 0.24 * s):
        add_beveled_box_bm(bm, (0.14 * s, 0.16 * s, 0.09 * s), (cx + dx, cy, cz + 0.28 * s), bevel_width=0.008 * s)
    for dy in (-0.22 * s, 0.22 * s):
        add_beveled_box_bm(bm, (0.16 * s, 0.14 * s, 0.09 * s), (cx, cy + dy, cz + 0.28 * s), bevel_width=0.008 * s)
    add_beveled_box_bm(bm, (0.82 * s, 0.16 * s, 0.12 * s), (cx, cy, cz + 0.37 * s), bevel_width=0.01 * s)
    add_beveled_box_bm(bm, (0.16 * s, 0.72 * s, 0.12 * s), (cx, cy, cz + 0.37 * s), bevel_width=0.01 * s)


def join_and_normalize_bottom_center(objs, final_name, col=None):
    bpy.ops.object.select_all(action="DESELECT")
    valid = [o for o in objs if o is not None and o.type == "MESH"]
    assert len(valid) > 0, f"No mesh objects to join for {final_name}"

    for o in valid:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        for mod in list(o.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception:
                pass
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        o.select_set(False)

    for o in valid:
        o.select_set(True)
    bpy.context.view_layer.objects.active = valid[0]
    if len(valid) > 1:
        bpy.ops.object.join()
    merged = bpy.context.view_layer.objects.active
    merged.name = final_name
    merged.data.name = final_name + "_Mesh"

    me = merged.data
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    cx = (min(xs) + max(xs)) * 0.5
    cy = (min(ys) + max(ys)) * 0.5
    min_z = min(zs)
    offset = Vector((-cx, -cy, -min_z))
    for v in me.vertices:
        v.co += offset
    me.update()
    merged.location = (0.0, 0.0, 0.0)
    merged.rotation_euler = (0.0, 0.0, 0.0)
    merged.scale = (1.0, 1.0, 1.0)

    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.update()

    if col is not None:
        link_obj(merged, col)
    return merged


def get_mesh_stats(obj):
    me = obj.data
    me.calc_loop_triangles()
    tris = len(me.loop_triangles)
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    size = (round(max(xs) - min(xs), 2), round(max(ys) - min(ys), 2), round(max(zs) - min(zs), 2))
    return tris, size


def export_glb(obj, filename):
    out_path = os.path.join(MESH_OUT, filename)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_jpeg_quality=88,
    )
    tris, size = get_mesh_stats(obj)
    kb = os.path.getsize(out_path) // 1024
    print(f"[EXPORT] {filename:34s} | tris={tris:6d} | size={size} | {kb} KB")
    return {"file": filename, "path": out_path, "tris": tris, "size_m": list(size), "size_kb": kb}
