
"""Bake a Ranger candidate into a separate Blender file."""
import math
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

from blender_worker import open_asset, select_clip


def sample_source(job, row):
    profile = job["profile"]
    candidates = [item for item in profile["source_profiles"]
                  if row["pack"] in item["packs"] and row["skeleton"] in item["skeletons"]]
    if len(candidates) != 1:
        raise ValueError("No unique source profile for this pack")
    setup = candidates[0]
    mapping = setup["mapping"]
    if Path(job["path"]).suffix.lower() not in {".glb", ".gltf"}:
        raise ValueError("This source profile is calibrated for the glTF import orientation")
    source = select_clip(row)
    missing = set(mapping.values()) - set(source.pose.bones.keys())
    if missing:
        raise ValueError(f"Source profile mismatch: {sorted(missing)}")
    conversion = Matrix.Rotation(math.radians(setup["source_basis_z_degrees"]), 4, "Z")
    source_rest = {name: (conversion @ source.data.bones[name].matrix_local).to_quaternion()
                   for name in mapping.values()}
    first, last = row["frame_range"]
    fps = setup["fps"]
    frame_count = max(2, round(row["duration"] * fps) + 1)
    source_samples = []
    for index in range(frame_count):
        frame = first + (last - first) * index / (frame_count - 1)
        bpy.context.scene.frame_set(math.floor(frame), subframe=frame % 1)
        source_samples.append({name: (conversion @ source.pose.bones[name].matrix,
                               conversion.to_3x3() @ (source.pose.bones[name].tail - source.pose.bones[name].head))
                               for name in mapping.values()})
    rest_height = (conversion @ source.data.bones[setup["pelvis"]].head_local).z
    return setup, source_rest, source_samples, rest_height

def bake_clip(rig, scene, row, sample_data, neutral):
    setup, source_rest, source_samples, rest_height = sample_data
    mapping = setup["mapping"]
    fps = setup["fps"]
    frame_count = len(source_samples)
    target_rest = {bone.name: bone.matrix_local.to_quaternion() for bone in rig.data.bones}
    data = rig.animation_data
    action = bpy.data.actions.new("Ranger71 " + row["clip"])
    action.use_fake_user = True
    data.action = action
    ordered = sorted(mapping, key=lambda name: len(rig.pose.bones[name].parent_recursive))
    pelvis = setup["pelvis"]
    anchor = source_samples[0][pelvis][0].translation
    baseline = rest_height if setup.get("height_reference") == "rest" else anchor.z
    if baseline <= 0.01:
        raise ValueError("Unexpected source rest orientation or pelvis height")
    scale = rig.data.bones["Hip"].head_local.z / baseline
    previous_rotations = {}
    for frame, sample in enumerate(source_samples, 1):
        scene.frame_set(frame)
        for bone in rig.pose.bones:
            bone.rotation_mode = "QUATERNION"
            bone.matrix_basis = neutral[bone.name]
        bpy.context.view_layer.update()
        for name in ordered:
            bone = rig.pose.bones[name]
            source_name = mapping[name]
            matrix, direction = sample[source_name]
            rest = target_rest[name]
            rotation = matrix.to_quaternion() @ source_rest[source_name].inverted() @ rest
            if name in setup["leg_axis_bones"]:
                axis = (bone.bone.tail_local - bone.bone.head_local).normalized()
                if setup["preserve_leg_twist_for_turns"] and "Locomotion/Turn" in row["tags"]:
                    axis = rotation @ (rest.inverted() @ axis)
                    rotation = axis.rotation_difference(direction.normalized()) @ rotation
                else:
                    rotation = axis.rotation_difference(direction.normalized()) @ rest
            position = bone.head.copy()
            if name == "Hip":
                position.z = matrix.translation.z * scale
                if setup.get("horizontal") == "preserve_relative":
                    position.x += (matrix.translation.x - anchor.x) * scale
                    position.y += (matrix.translation.y - anchor.y) * scale
            bone.matrix = Matrix.Translation(position) @ rotation.to_matrix().to_4x4()
            bpy.context.view_layer.update()
        for bone in rig.pose.bones:
            if bone.name in previous_rotations:
                bone.rotation_quaternion.make_compatible(previous_rotations[bone.name])
            previous_rotations[bone.name] = bone.rotation_quaternion.copy()
            for key in ("location", "rotation_quaternion", "scale"):
                bone.keyframe_insert(key, frame=frame)
    return action, frame_count


def retarget(job):
    profile = job["profile"]
    rows = job.get("clips") or [job["clip"]]
    open_asset(Path(job["path"]))
    samples = [sample_source(job, row) for row in rows]
    open_asset(Path(job["root"]) / profile["target"])
    scene = bpy.context.scene
    rigs = [obj for obj in scene.objects if obj.type == "ARMATURE" and len(obj.data.bones) == profile["bone_count"]]
    if len(rigs) != 1:
        raise ValueError("Target rig does not match the profile")
    rig = rigs[0]
    if any(set(setup["mapping"]) - set(rig.pose.bones.keys()) for setup, *_ in samples):
        raise ValueError("Target bone names do not match the profile")
    for track in rig.animation_data.nla_tracks:
        track.mute = track.name != profile["neutral_clip"]
    scene.frame_set(1)
    neutral = {bone.name: bone.matrix_basis.copy() for bone in rig.pose.bones}
    rig.animation_data_clear()
    data = rig.animation_data_create()
    for other in list(bpy.data.actions):
        bpy.data.actions.remove(other)
    meshes = [obj for obj in scene.objects if obj.type == "MESH" and
              any(mod.type == "ARMATURE" and mod.object == rig for mod in obj.modifiers)]
    if not meshes:
        raise ValueError("No target skinned mesh to calibrate the floor")
    results = []
    for row, sample_data in zip(rows, samples):
        setup = sample_data[0]
        action, frame_count = bake_clip(rig, scene, row, sample_data, neutral)
        floor = align_floor(scene, rig, meshes, frame_count)
        results.append({"source": row["id"], "clip": action.name, "bone_count": len(rig.data.bones),
                        "frames": frame_count, "fps": setup["fps"], "mapping": len(setup["mapping"]),
                        "floor_offset": round(-floor, 5)})
        print(f"Baked {len(results)}/{len(rows)}: {row['clip']} ({frame_count} frames)", flush=True)
    # NLA strips preserve the rig and slot association for multi-clip exports.
    for record in results:
        action = bpy.data.actions[record["clip"]]
        track = data.nla_tracks.new()
        track.name = action.name
        strip = track.strips.new(action.name, 1, action)
        strip.action_slot = action.slots[0]
        track.mute = True
    data.action = bpy.data.actions[results[0]["clip"]]
    scene.render.fps, scene.render.fps_base = results[0]["fps"], 1.0
    scene.frame_start, scene.frame_end = 1, results[0]["frames"]
    scene.frame_set(1)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=job["output"])
    return {"clips": results} if "clips" in job else results[0]


def align_floor(scene, rig, meshes, frame_count):
    floor = math.inf
    for frame in range(1, frame_count + 1):
        scene.frame_set(frame)
        graph = bpy.context.evaluated_depsgraph_get()
        for obj in meshes:
            evaluated = obj.evaluated_get(graph)
            mesh = evaluated.to_mesh()
            try:
                floor = min(floor, min((evaluated.matrix_world @ vertex.co).z for vertex in mesh.vertices))
            finally:
                evaluated.to_mesh_clear()
    for frame in range(1, frame_count + 1):
        scene.frame_set(frame)
        root = rig.pose.bones["Root"]
        matrix = root.matrix.copy()
        matrix.translation += rig.matrix_world.to_3x3().inverted() @ Vector((0, 0, -floor))
        root.matrix = matrix
        root.keyframe_insert("location", frame=frame)
    return floor
