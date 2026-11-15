
"""Blender background worker. Inputs are opened read-only, with auto-run disabled."""
import json
import math
import re
import struct
import sys
import tempfile
from pathlib import Path

import bpy
from mathutils import Vector


def open_asset(path):
    if path.suffix.lower() == ".blend":
        bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if path.suffix.lower() == ".glb" and open_unskinned_glb(path):
        return
    operators = {
        ".glb": "import_scene.gltf", ".gltf": "import_scene.gltf",
        ".fbx": "import_scene.fbx", ".bvh": "import_anim.bvh",
        ".dae": "wm.collada_import",
    }
    # Some Blender installations ship only the native ufbx importer.
    candidates = [operators[path.suffix.lower()]]
    if path.suffix.lower() == ".fbx":
        candidates.append("wm.fbx_import")
    for candidate in candidates:
        group, name = candidate.split(".")
        operator = getattr(getattr(bpy.ops, group), name)
        try:
            operator.get_rna_type()
        except KeyError:
            continue
        if "FINISHED" in operator(filepath=str(path)):
            return
        raise RuntimeError(f"Import cancelled: {path}")
    raise RuntimeError(f"No importer installed for {path.suffix}")


def open_unskinned_glb(path):
    # glTF permits animated joint-shaped node hierarchies without an attached skin.
    # Reconstruct the explicit joint set in a temporary import copy.
    with path.open("rb") as stream:
        magic, version, _ = struct.unpack("<4sII", stream.read(12))
        size, kind = struct.unpack("<I4s", stream.read(8))
        if magic != b"glTF" or version != 2 or kind != b"JSON":
            return False
        document = json.loads(stream.read(size))
        if document.get("skins") or not document.get("animations"):
            return False
        nodes = document.get("nodes", [])
        names = {node.get("name"): index for index, node in enumerate(nodes)}
        # Require identifiable skeletal anatomy. Generic transform animation
        # on props or cameras must remain outside the skeletal catalog.
        if not {"root", "pelvis", "Head", "upperarm_l", "upperarm_r", "thigh_l", "thigh_r"} <= names.keys():
            return False
        root = names["root"]
        joints = []
        pending = [root]
        while pending:
            index = pending.pop()
            joints.append(index)
            pending.extend(reversed(nodes[index].get("children", [])))
        if any("mesh" in nodes[index] or "camera" in nodes[index] for index in joints):
            return False
        binary = stream.read()
    document["skins"] = [{"name": "Animation joints", "joints": joints, "skeleton": root}]
    serialized = json.dumps(document, ensure_ascii=False).encode("utf-8")
    serialized += b" " * (-len(serialized) % 4)
    with tempfile.TemporaryDirectory(prefix="animation-joints-") as temporary:
        copy = Path(temporary) / path.name
        copy.write_bytes(struct.pack("<4sIII4s", b"glTF", 2, 20 + len(serialized) + len(binary),
                                     len(serialized), b"JSON") + serialized + binary)
        if "FINISHED" not in bpy.ops.import_scene.gltf(filepath=str(copy)):
            raise RuntimeError(f"Joint hierarchy import failed: {path}")
    return True


def bindings():
    result = {}
    for rig in bpy.context.scene.objects:
        data = rig.animation_data
        if rig.type != "ARMATURE" or not data:
            continue
        pairs = [(data.action, data.action_slot)]
        pairs.extend((strip.action, strip.action_slot) for track in data.nla_tracks
                     for strip in track.strips if strip.type == "CLIP")
        for action, slot in pairs:
            if action and slot:
                result.setdefault((action.name, slot.identifier), rig)
    # Blender files can store reusable actions without an active/NLA assignment.
    # Match orphan slots only if their animated bone names identify one rig.
    for action in bpy.data.actions:
        for slot in action.slots:
            key = action.name, slot.identifier
            if key in result:
                continue
            names = {re.findall(r'pose\.bones\["([^"]+)"\]', curve.data_path)[0]
                     for curve in curves(action, slot) if curve.data_path.startswith('pose.bones["')}
            candidates = [rig for rig in bpy.context.scene.objects if rig.type == "ARMATURE"
                          and names and all(name in rig.data.bones for name in names)]
            if len(candidates) == 1:
                result[key] = candidates[0]
    return result


def curves(action, slot):
    return [curve for layer in action.layers for strip in layer.strips
            for bag in strip.channelbags if bag.slot == slot for curve in bag.fcurves]


def clip_range(curve_list):
    frames = [point.co.x for curve in curve_list for point in curve.keyframe_points]
    return (min(frames), max(frames)) if frames else (0.0, 0.0)


def skeleton(rig):
    return {"name": rig.name, "bones": [{"name": bone.name,
             "parent": bone.parent.name if bone.parent else None,
             "rest": [[round(value, 7) for value in row] for row in bone.matrix_local]}
            for bone in rig.data.bones]}


def scan(path):
    open_asset(path)
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    rigs = {}
    clips = []
    for (name, slot_name), rig in sorted(bindings().items()):
        action = bpy.data.actions[name]
        slot = next(slot for slot in action.slots if slot.identifier == slot_name)
        channels = curves(action, slot)
        first, last = clip_range(channels)
        if last <= first or not any(curve.data_path.startswith("pose.bones") for curve in channels):
            continue
        roots = [bone.name for bone in rig.data.bones if bone.parent is None]
        candidates = {"location", "rotation_euler", "rotation_quaternion", "rotation_axis_angle"}
        candidates |= {f'pose.bones["{bone}"].{prop}' for bone in roots for prop in tuple(candidates)}
        motion = set()
        for curve in channels:
            if curve.data_path in candidates:
                values = [curve.evaluate(first + (last - first) * sample / 32) for sample in range(33)]
                if max(values) - min(values) > 0.0001:
                    motion.add(curve.data_path)
        rigs.setdefault(rig.name, skeleton(rig))
        clips.append({"clip": name, "slot": slot_name, "rig": rig.name,
                      "duration": round((last - first) / fps, 6), "sample_fps": round(fps, 4),
                      "frame_range": [round(first, 5), round(last, 5)],
                      "root_motion": bool(motion), "root_channels": sorted(motion)})
    return {"clips": clips, "rigs": rigs, "armatures": [obj.name for obj in scene.objects if obj.type == "ARMATURE"]}


def select_clip(row):
    rig = bpy.context.scene.objects[row["rig"]]
    data = rig.animation_data_create()
    for track in data.nla_tracks:
        track.mute = True
    action = bpy.data.actions[row["clip"]]
    data.action = action
    data.action_slot = next(slot for slot in action.slots if slot.identifier == row["slot"])
    return rig


def render_preview(path, row, directory, views):
    open_asset(path)
    scene = bpy.context.scene
    rig = select_clip(row)
    directory.mkdir(parents=True, exist_ok=True)
    meshes = [obj for obj in scene.objects if obj.type == "MESH" and
              any(mod.type == "ARMATURE" and mod.object == rig for mod in obj.modifiers)]
    for obj in scene.objects:
        if obj.type == "MESH" and obj not in meshes:
            obj.hide_render = True
    proxies = []
    if not meshes:
        for bone in rig.pose.bones:
            if not bone.parent or not bone.children or bone.length < 0.015:
                continue
            bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=4)
            proxy = bpy.context.object
            proxy.color = (0.32, 0.69, 0.96, 1)
            proxies.append((bone, proxy))

    camera_data = bpy.data.cameras.new("Animation review")
    camera = bpy.data.objects.new("Animation review", camera_data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera_data.type = "ORTHO"
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "OBJECT"
    shading.show_cavity = True
    shading.background_type = "WORLD"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("Review world")
    scene.world.color = (0.09, 0.09, 0.09)
    if scene.sequence_editor:
        scene.sequence_editor_clear()
    scene.use_nodes = False
    scene.render.resolution_x = scene.render.resolution_y = 320
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    first, last = row["frame_range"]
    count = max(2, math.ceil(row["duration"] * 24) + 1)
    offsets = {"front": (0, -1, 0.12), "side": (1, 0, 0.12),
               "back": (0, 1, 0.12), "diagonal": (1, -1, 0.18)}
    for index in range(count):
        frame = first + (last - first) * index / (count - 1)
        scene.frame_set(math.floor(frame), subframe=frame % 1)
        for bone, proxy in proxies:
            head, tip = rig.matrix_world @ bone.head, rig.matrix_world @ bone.tail
            delta = tip - head
            proxy.location = (tip + head) / 2
            proxy.rotation_euler = delta.to_track_quat("Z", "Y").to_euler()
            radius = min(0.04, max(0.012, delta.length * 0.19))
            proxy.scale = (radius, radius, delta.length / 2)
        depsgraph = bpy.context.evaluated_depsgraph_get()
        points = [obj.matrix_world @ Vector(point) for mesh in meshes
                  for obj in [mesh.evaluated_get(depsgraph)] for point in obj.bound_box]
        if not points:
            points = [rig.matrix_world @ point for b in rig.pose.bones for point in (b.head, b.tail)]
        low = Vector(tuple(min(p[i] for p in points) for i in range(3)))
        high = Vector(tuple(max(p[i] for p in points) for i in range(3)))
        center = (low + high) / 2
        camera_data.ortho_scale = max(0.2, (high - low).length * 1.08)
        for view in views:
            camera.location = center + Vector(offsets[view]).normalized() * 5
            camera.rotation_euler = (center - camera.location).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = str(directory / f"{view}_{index:04d}.png")
            bpy.ops.render.render(write_still=True)
    return {"frames": count, "views": views, "mesh": bool(meshes)}


def main():
    job = json.loads(Path(sys.argv[sys.argv.index("--") + 1]).read_text(encoding="utf-8"))
    result_path = Path(job["result"])
    if job["mode"] == "preview":
        result = render_preview(Path(job["path"]), job["clip"], Path(job["directory"]), job["views"])
    elif job["mode"] == "retarget":
        from retarget import retarget
        result = retarget(job)
    else:
        result = {}
        for key, filename in job["assets"].items():
            try:
                result[key] = scan(Path(filename))
            except Exception as error:
                result[key] = {"error": str(error)}
    result_path.write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    main()
