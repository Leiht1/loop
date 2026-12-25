import os
import sys
import json
import math
import bpy
from mathutils import Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from courtyard_lib import (
    PROJECT_ROOT,
    MESH_OUT,
    PREVIEW_OUT,
    clear_scene,
    get_pbr_material,
    create_mesh_obj,
    add_beveled_box_bm,
    export_glb,
)
import bmesh

from build_group1_portal_stairs import build_north_portal_gate, build_stone_stairs
from build_group2_west_shelter import build_west_eave_shelter, build_weapon_rack, build_iron_brazier
from build_group3_east_stele_lantern import build_sword_stele, build_stone_lantern
from build_group4_se_archway import build_training_archway, build_hanging_lantern
from build_group5_ground_wall_rocks import (
    build_courtyard_flagstone_tile,
    build_courtyard_wall,
    build_cliff_rock_kit,
)


def setup_render_engine(samples=48):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.025
    scene.cycles.use_denoising = True
    try:
        scene.cycles.denoiser = "OPENIMAGEDENOISE"
    except Exception:
        pass
    scene.cycles.max_bounces = 6
    scene.cycles.diffuse_bounces = 3
    scene.cycles.glossy_bounces = 3

    scene.render.resolution_x = 1024
    scene.render.resolution_y = 768
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"

    try:
        scene.view_settings.view_transform = "AgX"
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        scene.view_settings.view_transform = "Filmic"
    scene.view_settings.exposure = 0.40


def setup_moonlit_stage(cam_loc, target_loc, warm_lights=None, lens=40.0, add_ground=True):
    """月夜冷主光 + 局部暖补光 + 轮廓背光，舞台地面使用冷青灰哑光+局部水洼青石"""
    scene = bpy.context.scene

    world = bpy.data.worlds.new("MoonlitWorld")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.045, 0.072, 0.125, 1.0)
    bg.inputs["Strength"].default_value = 0.90
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    sun_data = bpy.data.lights.new("Moon_Key", type="SUN")
    sun_data.energy = 3.4
    sun_data.color = (0.66, 0.80, 1.0)
    sun_data.angle = math.radians(3.5)
    sun_obj = bpy.data.objects.new("Moon_Key", sun_data)
    scene.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = (math.radians(52), math.radians(18), math.radians(-38))

    rim_data = bpy.data.lights.new("Moon_Rim", type="AREA")
    rim_data.energy = 680.0
    rim_data.size = 6.5
    rim_data.color = (0.52, 0.74, 1.0)
    rim_obj = bpy.data.objects.new("Moon_Rim", rim_data)
    scene.collection.objects.link(rim_obj)
    rim_pos = Vector(target_loc) + Vector((-6.0, 7.0, 6.0))
    rim_obj.location = rim_pos
    rim_dir = Vector(target_loc) - rim_pos
    rim_obj.rotation_euler = rim_dir.to_track_quat("-Z", "Y").to_euler()

    if warm_lights:
        for idx, (loc, energy, radius) in enumerate(warm_lights):
            pt_data = bpy.data.lights.new(f"Warm_Fill_{idx}", type="POINT")
            pt_data.energy = energy
            pt_data.color = (1.0, 0.60, 0.24)
            pt_data.shadow_soft_size = radius
            pt_obj = bpy.data.objects.new(f"Warm_Fill_{idx}", pt_data)
            scene.collection.objects.link(pt_obj)
            pt_obj.location = Vector(loc)

    if add_ground:
        bm_g = bmesh.new()
        add_beveled_box_bm(bm_g, (48.0, 48.0, 0.10), (0, 0, -0.05), bevel_width=0.0)
        mat_g = get_pbr_material(
            "01_flagstone",
            mat_name="Mat_Stage_Ground",
            uv_scale=0.45,
            tint=(0.38, 0.44, 0.52),
            saturation=0.10,
            value_mult=0.52,
            rough_min=0.82,
            rough_max=0.94,
            specular=0.26,
            wet_puddle=True,
        )
        create_mesh_obj("Stage_Ground", bm_g, mat_g, scene.collection, uv_scale=0.45)

    cam_data = bpy.data.cameras.new("RenderCam")
    cam_data.lens = lens
    cam_data.clip_end = 250.0
    cam_obj = bpy.data.objects.new("RenderCam", cam_data)
    scene.collection.objects.link(cam_obj)
    cam_obj.location = Vector(cam_loc)
    direction = Vector(target_loc) - Vector(cam_loc)
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam_obj


def render_preview(out_name):
    out_path = os.path.join(PREVIEW_OUT, out_name)
    bpy.context.scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    print(f"[RENDER] Saved {out_path}")


def place_weapon_horizontally_on_rack(glb_name, target_center):
    """
    导入已有武器并精确自动计算世界包围盒最长轴，强制水平横放到兵械架托爪凹槽上（100% 零竖插零穿模）
    仅用于 02 预览渲染，不写入 prop_weapon_rack.glb
    """
    w_path = os.path.join(PROJECT_ROOT, "assets", "weapons", glb_name)
    if not os.path.exists(w_path):
        return
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=w_path)
    added = [o for o in bpy.data.objects if o not in before]
    mesh_objs = [o for o in added if o.type == "MESH"]
    if not mesh_objs:
        return

    # 创建临时父空物体统一控制导入的全部子节点
    holder = bpy.data.objects.new(f"PreviewHolder_{glb_name}", None)
    bpy.context.scene.collection.objects.link(holder)
    roots = [o for o in added if o.parent is None]
    for r in roots:
        r.parent = holder

    bpy.context.view_layer.update()

    # 计算当前世界包围盒
    def get_world_bbox():
        pts = []
        for m in mesh_objs:
            for corner in m.bound_box:
                pts.append(m.matrix_world @ Vector(corner))
        xs = [p.x for p in pts]
        ys = [p.y for p in pts]
        zs = [p.z for p in pts]
        return Vector((min(xs), min(ys), min(zs))), Vector((max(xs), max(ys), max(zs)))

    bmin, bmax = get_world_bbox()
    dims = bmax - bmin
    # 找出最长轴并将其旋转至 X 轴水平方向
    if dims.z >= dims.x and dims.z >= dims.y:
        holder.rotation_euler = Euler((0.0, math.pi * 0.5, 0.0), "XYZ")
    elif dims.y >= dims.x and dims.y >= dims.z:
        holder.rotation_euler = Euler((0.0, 0.0, math.pi * 0.5), "XYZ")
    bpy.context.view_layer.update()

    # 重新计算旋转后的包围盒中心，精准平移至托爪凹槽处
    bmin, bmax = get_world_bbox()
    cur_center = (bmin + bmax) * 0.5
    holder.location += Vector(target_center) - cur_center
    bpy.context.view_layer.update()


def run_all():
    report = []

    # === 组 1：北侧宏伟石牌坊 + 古石阶 ===
    clear_scene()
    gate = build_north_portal_gate()
    report.append(export_glb(gate, "env_north_portal_gate.glb"))
    stairs = build_stone_stairs()
    report.append(export_glb(stairs, "env_stone_stairs.glb"))

    gate.location = (0.0, 2.2, 1.22)
    stairs.location = (0.0, -0.4, 0.0)
    bm_plinth = bmesh.new()
    add_beveled_box_bm(bm_plinth, (10.5, 4.2, 1.22), (0.0, 3.0, 0.61), bevel_width=0.04)
    mat_p = get_pbr_material(
        "02_granite_moss",
        mat_name="Mat_Preview_Plinth",
        uv_scale=0.5,
        tint=(0.62, 0.68, 0.72),
        saturation=0.24,
        value_mult=0.68,
        rough_min=0.82,
        rough_max=0.94,
        top_moss=True,
    )
    create_mesh_obj("Preview_Plinth", bm_plinth, mat_p, bpy.context.scene.collection, uv_scale=0.5)

    setup_render_engine(samples=48)
    setup_moonlit_stage(
        cam_loc=(6.4, -10.8, 4.3),
        target_loc=(0.0, 1.8, 4.1),
        warm_lights=[((-2.6, -1.8, 1.4), 150.0, 0.35), ((2.6, -1.8, 1.4), 150.0, 0.35)],
        lens=34.0,
    )
    render_preview("01_portal_gate_and_stairs.png")

    # === 组 2：西侧青瓦挑檐雨棚 + 三层古木兵械架 + 锻铁炭火盆 ===
    clear_scene()
    shelter = build_west_eave_shelter()
    report.append(export_glb(shelter, "env_west_eave_shelter.glb"))
    rack = build_weapon_rack()
    report.append(export_glb(rack, "prop_weapon_rack.glb"))
    brazier = build_iron_brazier()
    report.append(export_glb(brazier, "prop_iron_brazier.glb"))

    shelter.location = (0.0, 0.0, 0.0)
    rack.location = (-0.85, 0.15, 0.0)
    brazier.location = (1.55, 1.15, 0.0)

    # 精准水平横放三把已有武器到兵械架三层托爪凹槽 (rack.x=-0.85, 托槽 y=0.15+0.13=0.28)
    place_weapon_horizontally_on_rack("zanbato.glb", (-0.85, 0.28, 0.64))
    place_weapon_horizontally_on_rack("long_blade.glb", (-0.85, 0.28, 0.98))
    place_weapon_horizontally_on_rack("ranger_jian.glb", (-0.85, 0.28, 1.30))

    setup_render_engine(samples=48)
    setup_moonlit_stage(
        cam_loc=(2.8, 5.4, 2.25),
        target_loc=(-0.15, 0.35, 1.45),
        warm_lights=[((1.55, 1.15, 0.95), 220.0, 0.22), ((-0.8, 1.2, 1.5), 75.0, 0.4)],
        lens=36.0,
    )
    render_preview("02_west_eave_rack_brazier.png")

    # === 组 3：东侧剑痕古石碑 + 东方雕刻石灯笼 ===
    clear_scene()
    stele = build_sword_stele()
    report.append(export_glb(stele, "prop_sword_stele.glb"))
    lantern = build_stone_lantern()
    report.append(export_glb(lantern, "prop_stone_lantern.glb"))

    stele.location = (-0.68, 0.0, 0.0)
    stele.rotation_euler = (0, 0, math.radians(14))
    lantern.location = (1.18, -0.30, 0.0)

    setup_render_engine(samples=56)
    setup_moonlit_stage(
        cam_loc=(1.4, -5.6, 2.05),
        target_loc=(0.10, -0.1, 1.52),
        warm_lights=[((1.18, -0.30, 1.44), 220.0, 0.14)],
        lens=40.0,
    )
    render_preview("03_east_stele_and_lantern.png")

    # === 组 4：东南侧演武场拱门 + 檐下暖光提灯 ===
    clear_scene()
    arch = build_training_archway()
    report.append(export_glb(arch, "env_training_archway.glb"))
    hang_l = build_hanging_lantern()
    report.append(export_glb(hang_l, "prop_hanging_lantern.glb"))

    arch.location = (0.0, 0.0, 0.0)
    hang_l.location = (-1.45, 0.72, 2.38)
    hang_l2 = hang_l.copy()
    hang_l2.data = hang_l.data
    bpy.context.scene.collection.objects.link(hang_l2)
    hang_l2.location = (1.45, 0.72, 2.38)

    setup_render_engine(samples=48)
    setup_moonlit_stage(
        cam_loc=(3.8, 7.2, 2.55),
        target_loc=(0.0, 0.0, 2.35),
        warm_lights=[((-1.45, 0.72, 2.62), 180.0, 0.16), ((1.45, 0.72, 2.62), 180.0, 0.16)],
        lens=36.0,
    )
    render_preview("04_se_training_archway.png")

    # === 组 5：雨后青石板地面模块 + 斑驳青瓦院墙 + 高耸悬崖峭壁巨岩套件 ===
    clear_scene()
    tile = build_courtyard_flagstone_tile()
    report.append(export_glb(tile, "env_courtyard_flagstone_tile.glb"))
    wall = build_courtyard_wall()
    report.append(export_glb(wall, "env_courtyard_wall.glb"))
    rocks = build_cliff_rock_kit()
    report.append(export_glb(rocks, "env_cliff_rock_kit.glb"))

    tile.location = (-2.0, -3.2, 0.0)
    tile2 = tile.copy()
    tile2.data = tile.data
    bpy.context.scene.collection.objects.link(tile2)
    tile2.location = (2.0, -3.2, 0.0)
    wall.location = (-3.4, 0.4, 0.0)
    rocks.location = (1.6, 5.8, 0.0)

    setup_render_engine(samples=48)
    setup_moonlit_stage(
        cam_loc=(3.4, -12.6, 4.4),
        target_loc=(0.4, 1.8, 2.6),
        warm_lights=[((-2.8, -1.6, 1.6), 130.0, 0.45)],
        lens=30.0,
        add_ground=True,
    )
    render_preview("05_flagstone_wall_and_rocks.png")

    report_path = os.path.join(MESH_OUT, "export_manifest.json")
    with open(report_path, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2, ensure_ascii=False)
    print(f"\n[DONE] Exported {len(report)} GLB assets -> {report_path}")


if __name__ == "__main__":
    run_all()
