# -*- coding: utf-8 -*-
"""
Calibrate the CC0 1.0 Katana model (by Pichuliru, sourced from Poly Pizza) into a
heavy, elongated Eastern Long Blade (Odachi / MiaoDao silhouette) aligned with Loopbound's
RightHandWeaponSocket convention (grip centered at origin, blade extending along +Z in Blender -> +Y in Godot).
"""
from pathlib import Path
import bpy
from mathutils import Vector

ROOT = Path(r"D:/codex项目/3D")
SRC_GLB = ROOT / "assets_source/weapons/long_blade/katana_pichuliru_cc0.glb"
OUT_GLB = ROOT / "Loopbound/assets/weapons/long_blade.glb"
OUT_GLB.parent.mkdir(parents=True, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(SRC_GLB))

meshes = [o for o in bpy.data.objects if o.type == "MESH"]
assert meshes, "No mesh found in source katana GLB"
obj = meshes[0]
obj.name = "LongBladeMesh"

# Apply transforms first
bpy.context.view_layer.objects.active = obj
obj.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# Original bounds: min=[-0.028, -0.030, -0.159], max=[0.028, 0.065, 0.675], size=[0.056, 0.095, 0.835]
# Stretch into a commanding ~1.54m heavy long blade (blade tip ~+1.30m, long two-hand hilt down to ~-0.26m)
# with thicker spine and broader profile so it reads unmistakably distinct from StraightSword (1.02m).
scale_vec = Vector((1.55, 1.42, 1.88))
obj.scale = scale_vec
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
obj.location = Vector((0.0, 0.0, 0.04))
bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
bpy.context.view_layer.update()

# Enhance PBR materials to neutral cold-steel / dark-iron / matte-black wrap (no elemental tint)
for mat in obj.data.materials:
    if not mat or not mat.use_nodes:
        continue
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        continue
    low = mat.name.lower()
    if "white" in low or "grey" in low:
        # Cold forged steel blade
        bsdf.inputs["Base Color"].default_value = (0.72, 0.76, 0.81, 1.0)
        bsdf.inputs["Metallic"].default_value = 0.92
        bsdf.inputs["Roughness"].default_value = 0.22
    elif "yellow" in low or "brass" in low:
        # Brushed antique steel-bronze guard collar
        bsdf.inputs["Base Color"].default_value = (0.48, 0.44, 0.36, 1.0)
        bsdf.inputs["Metallic"].default_value = 0.85
        bsdf.inputs["Roughness"].default_value = 0.32
    else:
        # Dark iron guard & charcoal cord wrap
        bsdf.inputs["Base Color"].default_value = (0.11, 0.12, 0.14, 1.0)
        bsdf.inputs["Metallic"].default_value = 0.25
        bsdf.inputs["Roughness"].default_value = 0.62

bb = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
mn = [round(min(v[i] for v in bb), 3) for i in range(3)]
mx = [round(max(v[i] for v in bb), 3) for i in range(3)]
sz = [round(mx[i] - mn[i], 3) for i in range(3)]
print(f"CALIBRATED LONG BLADE: min={mn} max={mx} size={sz}", flush=True)

bpy.ops.export_scene.gltf(
    filepath=str(OUT_GLB),
    export_format="GLB",
    use_selection=True,
    export_materials="EXPORT",
)
print(f"EXPORTED {OUT_GLB}", flush=True)
